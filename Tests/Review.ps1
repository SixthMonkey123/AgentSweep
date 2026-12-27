$ErrorActionPreference='Stop'
foreach ($file in Get-ChildItem Windows/*.ps1) {
    $errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$null,[ref]$errors)
    if ($errors) {throw $errors}
}
$viewer=Get-Content -Raw Windows/AgentSweep.ps1
$start=$viewer.IndexOf('function Add-SweepRoot')
Invoke-Expression $viewer.Substring($start,$viewer.IndexOf('function Show-SweepFolders')-$start)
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
    if ([IO.Directory]::Exists($fakeProfile)) { [IO.Directory]::Delete($fakeProfile,$true) }
}
$signalStart=$viewer.IndexOf('function Get-UsageLevel')
Invoke-Expression $viewer.Substring($signalStart,$viewer.IndexOf('function Update-UsageSignals')-$signalStart)
if((Get-UsageLevel 5000000000L 0) -ne 2 -or (Get-UsageLevel 3000000000L 0) -ne 1 -or
   (Get-UsageLevel 0 500000000L) -ne 1 -or (Get-UsageLevel 2999999999L 499999999L) -ne 0){throw 'Usage threshold'}
$source=Get-Content -Raw Windows/Workspace.ps1
$begin=$source.IndexOf('function Invoke-SweepOllama')
Invoke-Expression $source.Substring($begin,$source.IndexOf('function Show-SweepReview')-$begin)
$script:writePaths=@('sample copy.txt')
$h=@(Get-SweepHints @(@{path='sample.txt'},@{path='sample copy.txt'}))
if (!$h[1].copy -or !$h[1].agentWrite -or $h[0].agentWrite) {throw 'Synthetic hints'}
if ((Get-SweepAdvice '{"keep":1,"reason":"ok"}' @(1,2)).keep -ne 1) {throw 'Advice'}
foreach ($bad in @('{"keep":3,"reason":"x"}','{"keep":1,"reason":""}','{"keep":1,"reason":"ok","delete":4}','invalid')) {
    $blocked=$false
    try {[void](Get-SweepAdvice $bad @(1,2))} catch {$blocked=$true}
    if (!$blocked){throw 'Unsafe recommendation'}
}
$rows=@(
    @{group=1;size=900;path='/fake/x/a'},
    @{group=1;size=900;path='/fake/x/b'},
    @{group=2;size=600;path='/fake/y/a'},
    @{group=2;size=600;path='/fake/x/c'},
    @{group=2;size=600;path='/fake/y/a copy'})
$ranked=@(Get-SweepRanking ($rows | ForEach-Object {[pscustomobject]$_}))
if ($ranked.Count -ne 2 -or $ranked[0].id -ne 2 -or $ranked[0].extra -ne 1200 -or
    $ranked[0].folders -ne 2 -or $ranked[0].fact -notmatch 'copy=True' -or $ranked[0].fact -match 'fake') {throw 'Ranking'}
'PASS Windows scripts, synthetic hints and advice validation'
if ($args -contains 'local') {
    $models=@(Get-SweepModels)
    if (!$models.Count){throw 'No models'}
    $body=@{model=$models[0];stream=$false;think=$false;format='json';prompt='From synthetic candidates #1 original and #2 copy suggest one file to keep. Only JSON {"keep":1,"reason":"original"}'}
    Get-SweepAdvice (Invoke-SweepOllama 'generate' $body).response @(1,2)
}
