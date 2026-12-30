$ErrorActionPreference = 'Stop'
foreach ($file in Get-ChildItem Windows/*.ps1) {
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
    if ($errors) { throw $errors }
}

# --- Safety.ps1 unit tests (real Windows PowerShell 5.1) ---
. (Join-Path (Resolve-Path 'Windows').Path 'Safety.ps1')

$tmpRoot = Join-Path ([IO.Path]::GetTempPath()) ('pj-safety-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tmpRoot)
try {
    # 1. Protected parent guardrails (14 rules)
    $fakeHome = Join-Path $tmpRoot 'user'
    $fakeAppData = Join-Path $tmpRoot 'appdata'
    foreach ($sub in '.workbuddy', '.workbuddy-ai', '.workbuddy\projects', '.workbuddy\workspace', 'WorkBuddy', 'WorkBuddy AI', '.codex', '.codex\sessions', 'Documents\WeChat Files') {
        $p = Join-Path $fakeHome $sub
        if (!(Get-SweepProtectedParentReason -Path $p -UserHome $fakeHome -AppData $fakeAppData -Chinese)) {
            throw "Expected protected parent block for $p"
        }
    }
    if (!(Get-SweepProtectedParentReason -Path (Join-Path $fakeHome '.workbuddy\MEMORY.md') -UserHome $fakeHome -AppData $fakeAppData)) {
        throw 'Expected MEMORY.md protected'
    }
    if (!(Get-SweepProtectedParentReason -Path (Join-Path $fakeHome '.workbuddy\workbuddy.db') -UserHome $fakeHome -AppData $fakeAppData)) {
        throw 'Expected workbuddy.db protected'
    }
    if (!(Get-SweepProtectedParentReason -Path (Join-Path $fakeAppData 'LarkShell') -UserHome $fakeHome -AppData $fakeAppData)) {
        throw 'Expected LarkShell protected'
    }
    # Case-insensitive check & inner cache allowed
    if (!(Get-SweepProtectedParentReason -Path (Join-Path $fakeHome '.WORKBUDDY\PROJECTS') -UserHome $fakeHome -AppData $fakeAppData)) {
        throw 'Expected case-insensitive protection'
    }
    $innerCache = Join-Path $fakeHome '.workbuddy\workspace\sessions\s1\modify_backup_v2'
    if (Get-SweepProtectedParentReason -Path $innerCache -UserHome $fakeHome -AppData $fakeAppData) {
        throw 'Inner modify_backup_v2 should be allowed'
    }

    # 2. Duplicate group retain-at-least-one rule
    $grpRows = @(
        [pscustomobject]@{ path = 'C:\a\1.pdf'; group = 1; size = 100; detail = ''; tier = 'safe'; advice = '' },
        [pscustomobject]@{ path = 'C:\a\2.pdf'; group = 1; size = 100; detail = ''; tier = 'caution'; advice = '' }
    )
    if ((Test-SweepGroupRetainOne -AllRows $grpRows -SelectedRows $grpRows -Mode 1).Ok) {
        throw 'Expected retain-one to block deleting all copies in mode 1'
    }
    if (!(Test-SweepGroupRetainOne -AllRows $grpRows -SelectedRows @($grpRows[0]) -Mode 1).Ok) {
        throw 'Expected retain-one to allow deleting 1 of 2 copies'
    }
    if (!(Test-SweepGroupRetainOne -AllRows $grpRows -SelectedRows $grpRows -Mode 8).Ok) {
        throw 'Expected mode 8 to skip group retain-one'
    }

    # 3. 4-way composable filters + AI verdict override
    $fRows = @(
        [pscustomobject]@{ path = 'C:\d\report.pdf'; group = 0; size = 500; detail = ''; tier = 'keep'; advice = '' },
        [pscustomobject]@{ path = 'C:\d\old.log'; group = 0; size = 200; detail = '临时/日志'; tier = 'safe'; advice = '' },
        [pscustomobject]@{ path = 'C:\d\shot.png'; group = 0; size = 300; detail = ''; tier = 'caution'; advice = '' }
    )
    $aiMap = @{ 'C:\d\shot.png' = [pscustomobject]@{ path = 'C:\d\shot.png'; action = 'delete'; reason = 'dup' } }
    if (@(Filter-SweepRows -Rows $fRows -OnlySelected $true -SelectedPaths @('C:\d\report.pdf')).Count -ne 1) { throw 'OnlySelected filter' }
    if (@(Filter-SweepRows -Rows $fRows -TierFilter 'safe' -AIVerdicts $aiMap).Count -ne 2) { throw 'TierFilter with AI override' }
    if (@(Filter-SweepRows -Rows $fRows -CategoryFilter 'doc').Count -ne 1) { throw 'CategoryFilter doc' }
    if (@(Filter-SweepRows -Rows $fRows -CategoryFilter 'logCache').Count -ne 1) { throw 'CategoryFilter logCache' }
    if (@(Filter-SweepRows -Rows $fRows -ExtFilter 'png').Count -ne 1) { throw 'ExtFilter png' }

    # 4. 7-day persistent storage history & delta calculation
    $histFile = Join-Path $tmpRoot 'history.json'
    $nowUnix = 1798500000L
    $seed = @(
        [pscustomobject]@{ ts = ($nowUnix - 800000L); bytes = 100L },   # >7 days, must prune
        [pscustomobject]@{ ts = ($nowUnix - 50000L); bytes = 1000L },   # within 24h
        [pscustomobject]@{ ts = ($nowUnix - 1800L); bytes = 2500L }     # within 1h
    )
    $saved = @(Save-SweepHistory -Samples $seed -AddBytes 3000L -Path $histFile -NowUnix $nowUnix)
    if ($saved.Count -ne 3) { throw "Expected 3 history samples after 7d prune, got $($saved.Count)" }
    $loaded = @(Load-SweepHistory -Path $histFile -NowUnix $nowUnix)
    if ($loaded.Count -ne 3) { throw 'Load-SweepHistory mismatch' }
    $delta = Get-SweepGrowthDelta -Samples $loaded -CurrentBytes 3000L -NowUnix $nowUnix
    if ($delta.Delta1h -ne 500L -or $delta.Delta24h -ne 2000L) {
        throw "Unexpected growth delta: 1h=$($delta.Delta1h) 24h=$($delta.Delta24h)"
    }

    # 5. Universal Agent handoff bundle & verdict validation
    $bundlePath = Join-Path $tmpRoot 'handoff\latest-review.json'
    $bundleRes = Export-SweepAgentReviewBundle -Items $fRows -Mode 8 -OutputPath $bundlePath
    if (![IO.File]::Exists($bundlePath)) { throw 'Missing latest-review.json' }
    $bundleJson = [IO.File]::ReadAllText($bundlePath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if ($bundleJson.items.Count -ne 3 -or $bundleJson.mode -ne 8) { throw 'Bundle content mismatch' }
    $goodJson = '{"items":[{"path":"C:\\d\\old.log","action":"delete","reason":"stale log"}]}'
    $parsed = Parse-SweepBatchVerdict -JsonText $goodJson -AllowedPaths @('C:\d\old.log', 'C:\d\report.pdf')
    if ($parsed['C:\d\old.log'].action -ne 'delete') { throw 'Valid verdict failed' }
    foreach ($badV in @(
        '{"items":[{"path":"C:\\evil.exe","action":"delete","reason":"x"}]}',
        '{"items":[{"path":"C:\\d\\old.log","action":"nuke","reason":"x"}]}',
        'not json'
    )) {
        $failed = $false
        try { [void](Parse-SweepBatchVerdict -JsonText $badV -AllowedPaths @('C:\d\old.log')) } catch { $failed = $true }
        if (!$failed) { throw "Expected invalid verdict rejection: $badV" }
    }

    # 6. Deep cleanup batch safety: recovery locked, stamp mismatch blocked, restore.json written
    $cacheDir = Join-Path $tmpRoot 'deep-cache'
    [void][IO.Directory]::CreateDirectory($cacheDir)
    $sampleFile = Join-Path $cacheDir 'old.tmp'
    [IO.File]::WriteAllText($sampleFile, 'hello world')
    $recFile = Join-Path $cacheDir 'snapshot.json'
    [IO.File]::WriteAllText($recFile, '{}')
    $freshGroups = @(
        [pscustomobject]@{
            app = 'TestAgent'; kind = 'cache'; root = $cacheDir
            entries = @([pscustomobject]@{ path = $sampleFile; stamp = 's1'; size = 11 })
        },
        [pscustomobject]@{
            app = 'TestAgent'; kind = 'recovery'; root = $cacheDir
            entries = @([pscustomobject]@{ path = $recFile; stamp = 's2'; size = 2 })
        }
    )
    $recBlocked = $false
    try {
        [void](Invoke-SweepDeepCleanupBatch -Items @([pscustomobject]@{ path = $recFile; kind = 'recovery'; stamp = 's2'; size = 2 }) -FreshGroups $freshGroups -BatchRoot $tmpRoot -RecycleHandler { param($p) })
    } catch { $recBlocked = $true }
    if (!$recBlocked) { throw 'Recovery snapshot must be blocked' }

    $stampBlocked = $false
    try {
        [void](Invoke-SweepDeepCleanupBatch -Items @([pscustomobject]@{ path = $sampleFile; kind = 'cache'; stamp = 'WRONG'; size = 11 }) -FreshGroups $freshGroups -BatchRoot $tmpRoot -RecycleHandler { param($p) })
    } catch { $stampBlocked = $true }
    if (!$stampBlocked) { throw 'Stamp mismatch must be blocked' }

    $script:capturedStaging = ''
    $deepRes = Invoke-SweepDeepCleanupBatch -Items @([pscustomobject]@{ path = $sampleFile; kind = 'cache'; stamp = 's1'; size = 11 }) -FreshGroups $freshGroups -BatchRoot $tmpRoot -RecycleHandler { param($p) $script:capturedStaging = $p }
    if ($deepRes.Moved -ne 1 -or [IO.File]::Exists($sampleFile)) { throw 'Deep cleanup move failed' }
    if (![IO.File]::Exists($deepRes.ManifestPath)) { throw 'Missing restore.json manifest' }
    $manifest = [IO.File]::ReadAllText($deepRes.ManifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if ($manifest.items.Count -ne 1 -or $manifest.items[0].original -ne (Get-SweepNormalizedPath $sampleFile)) { throw 'restore.json content mismatch' }

    # Failed recycling must restore originals or preserve both versions for manual recovery.
    $rollbackFile = Join-Path $cacheDir 'retry.tmp'
    $candidate = [pscustomobject]@{ path=$rollbackFile; kind='cache'; stamp='r1'; size=3 }
    $group = [pscustomobject]@{ app='Demo'; kind='cache'; root=$cacheDir; entries=@($candidate) }
    foreach ($collision in @($false, $true)) {
        [IO.File]::WriteAllText($rollbackFile, 'old')
        $script:pendingFolder = ''
        $reason = ''
        try {
            [void](Invoke-SweepDeepCleanupBatch -Items @($candidate) -FreshGroups @($group) -BatchRoot $tmpRoot -RecycleHandler {
                param($p)
                $script:pendingFolder = $p
                if ($collision) { [IO.File]::WriteAllText($rollbackFile, 'new') }
                throw 'Simulated recycle failure'
            })
        } catch { $reason = $_.Exception.Message }
        if (!$script:pendingFolder -or $reason -notlike '*Simulated recycle failure*') { throw "Expected recycle failure: $reason" }
        if (!$collision) {
            if ([IO.File]::ReadAllText($rollbackFile) -ne 'old' -or [IO.Directory]::Exists($script:pendingFolder)) { throw 'Rollback failed' }
        } else {
            if (!$reason.Contains($script:pendingFolder)) { throw 'Missing recovery location' }
            $map = [IO.File]::ReadAllText((Join-Path $script:pendingFolder 'restore.json')) | ConvertFrom-Json
            $prior = Join-Path $script:pendingFolder $map.items[0].relative
            if ([IO.File]::ReadAllText($rollbackFile) -ne 'new' -or [IO.File]::ReadAllText($prior) -ne 'old') { throw 'Rollback collision lost data' }
        }
    }
    'PASS recycle failure, automatic rollback and same-name conflict recovery'
} finally {
    if ([IO.Directory]::Exists($tmpRoot)) { [IO.Directory]::Delete($tmpRoot, $true) }
}

# --- Original PineJetty.ps1 & Workspace.ps1 checks ---
$viewer = Get-Content -Raw Windows/PineJetty.ps1
$start = $viewer.IndexOf('function Add-SweepRoot')
Invoke-Expression $viewer.Substring($start, $viewer.IndexOf('function Show-SweepFolders') - $start)
# Stop and restore the last monitor without touching real user preferences.
if ((Get-MonitorGroup '.workbuddy') -ne 'WorkBuddy' -or
    (Get-MonitorGroup '.codex') -ne 'Codex' -or
    (Get-MonitorGroup 'WorkBuddy PPT') -eq 'WorkBuddy') { throw 'Monitor groups' }
function Show-SweepFolders {}
. (Join-Path (Resolve-Path 'Windows').Path 'MonitorRuntime.ps1')
$items = @(1..11 | ForEach-Object { @{id="app-$_";extra=@()} })
$plan = Invoke-PinePlan -Token personal -Items $items
if ($plan.used -ne 10 -or $plan.complete -or $plan.paused[0] -ne 'app-11') { throw 'Monitor admission' }
if ((Invoke-PinePlan -Token broken -Items $items).active.Count) { throw 'Invalid license' }
function Get-SweepText($a,$b) { return $b }
$pineFile = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($pineFile,'personal')
    $roots = @([pscustomobject]@{Agent='Codex'},[pscustomobject]@{Agent='.codex'},
        [pscustomobject]@{Agent='Custom';Path='C:\folder'})
    if ((Get-PineSchedule).used -ne 2) { throw 'Group and folder selection' }
} finally { [IO.File]::Delete($pineFile) }
# The edit test uses strings in place of WinForms rows.
function Update-PineSchedule {}
$script:monitorFile = [IO.Path]::GetTempFileName()
try {
    $beginRows = $viewer.IndexOf('function Update-MonitorRows')
    Invoke-Expression $viewer.Substring($beginRows, $viewer.IndexOf('function Open-SweepFolder') - $beginRows)
    $roots = [Collections.Generic.List[object]]::new()
    $list = [pscustomobject]@{ Items = [Collections.Generic.List[string]]::new() }
    foreach ($app in 'WorkBuddy','.workbuddy','Codex','Cursor') {
        $roots.Add([pscustomobject]@{Agent=$app})
        $list.Items.Add($app)
    }
    Set-StoppedAgents @('WorkBuddy') -Editing
    Set-StoppedAgents ($script:stoppedAgents + 'Codex') -Editing
    if ($list.Items.Count -ne 1 -or $list.Items[0] -ne 'Cursor' -or $roots.Count -ne 1) {
        throw 'Consecutive monitor removals must preserve the remaining rows'
    }
    if ([IO.File]::ReadAllLines($script:monitorFile).Length -ne 2) { throw 'Stop monitoring' }
    Set-StoppedAgents @()
    if ($script:stoppedAgents.Count -or [IO.File]::ReadAllLines($script:monitorFile).Length) { throw 'Restore monitoring' }
} finally {
    [IO.File]::Delete($script:monitorFile)
}
$roots = [Collections.Generic.List[object]]::new()
$fakeProfile = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
try {
    foreach ($child in 'Cache','Partitions/preview/Code Cache','Partitions/preview/Service Worker/CacheStorage','Partitions/preview/IndexedDB','Local Storage') {
        [void][IO.Directory]::CreateDirectory((Join-Path $fakeProfile $child))
    }
    Add-SweepBrowserCaches 'Test' $fakeProfile
    Add-SweepBrowserCaches 'Test' $fakeProfile
    if ($roots.Count -ne 3 -or ($roots.Path -match 'IndexedDB|Local Storage').Count -or
        !($roots.Path -match 'CacheStorage$')) { throw 'Browser cache coverage' }
} finally {
    if ([IO.Directory]::Exists($fakeProfile)) { [IO.Directory]::Delete($fakeProfile, $true) }
}
$signalStart = $viewer.IndexOf('function Get-UsageLevel')
Invoke-Expression $viewer.Substring($signalStart, $viewer.IndexOf('$trendChart.Add_Paint') - $signalStart)
if ((Get-UsageLevel 5000000000L 0) -ne 2 -or (Get-UsageLevel 3000000000L 0) -ne 1 -or
    (Get-UsageLevel 0 500000000L) -ne 1 -or (Get-UsageLevel 2999999999L 499999999L) -ne 0) { throw 'Usage threshold' }
$source = Get-Content -Raw Windows/Workspace.ps1
$begin = $source.IndexOf('function Invoke-SweepOllama')
Invoke-Expression $source.Substring($begin, $source.IndexOf('function Show-SweepReview') - $begin)
$script:writePaths = @('sample copy.txt')
$h = @(Get-SweepHints @(@{path='sample.txt'},@{path='sample copy.txt'}))
if (!$h[1].copy -or !$h[1].agentWrite -or $h[0].agentWrite) { throw 'Synthetic hints' }
if ((Get-SweepAdvice '{"keep":1,"reason":"ok"}' @(1,2)).keep -ne 1) { throw 'Advice' }
foreach ($bad in @('{"keep":3,"reason":"x"}','{"keep":1,"reason":""}','{"keep":1,"reason":"ok","delete":4}','invalid')) {
    $blocked = $false
    try { [void](Get-SweepAdvice $bad @(1,2)) } catch { $blocked = $true }
    if (!$blocked) { throw 'Unsafe recommendation' }
}
$rows = @(
    @{group=1;size=900;path='/fake/x/a'},
    @{group=1;size=900;path='/fake/x/b'},
    @{group=2;size=600;path='/fake/y/a'},
    @{group=2;size=600;path='/fake/x/c'},
    @{group=2;size=600;path='/fake/y/a copy'})
$ranked = @(Get-SweepRanking ($rows | ForEach-Object { [pscustomobject]$_ }))
if ($ranked.Count -ne 2 -or $ranked[0].id -ne 2 -or $ranked[0].extra -ne 1200 -or
    $ranked[0].folders -ne 2 -or $ranked[0].fact -notmatch 'copy=True' -or $ranked[0].fact -match 'fake') { throw 'Ranking' }
'PASS Windows scripts, Safety.ps1 parity suite, synthetic hints and advice validation'
if ($args -contains 'local') {
    $models = @(Get-SweepModels)
    if (!$models.Count) { throw 'No models' }
    $body = @{model=$models[0];stream=$false;think=$false;format='json';prompt='From synthetic candidates #1 original and #2 copy suggest one file to keep. Only JSON {"keep":1,"reason":"original"}'}
    Get-SweepAdvice (Invoke-SweepOllama 'generate' $body).response @(1,2)
}

. (Join-Path (Resolve-Path 'Windows').Path 'UsageLog.ps1')
$script:usageFile = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.json')
try {
    Read-UsageLog
    $now = [datetime]::UtcNow
    Add-UsageMessage 'quiet' 1 0 $now
    Add-UsageMessage 'demo' 5500000000L 0 $now
    Add-UsageMessage 'demo' 5500000000L 0 $now.AddMinutes(10)
    Add-UsageMessage 'second' 1200000000L 510000000L $now
    Save-UsageLog
    Read-UsageLog
    if (!$script:usageUnread -or $script:usageMessages.Count -ne 2) { throw 'Silent storage message persistence' }
    Add-UsageMessage 'demo' 5500000000L 0 $now.AddHours(5)
    if ($script:usageMessages.Count -ne 3) { throw 'Storage cooldown' }
    foreach ($i in 1..105) { Add-UsageMessage "app$i" 5500000000L 0 $now }
    if ($script:usageMessages.Count -ne 100 -or $script:usageMessages[0].agent -ne 'app105') { throw 'Storage log retention' }
    'PASS storage activity and cooldown'
} finally { [IO.File]::Delete($script:usageFile) }
