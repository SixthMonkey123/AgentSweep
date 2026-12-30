# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# Pure Windows PowerShell 5.1 safety, filtering, history, Recycle Bin, and Agent handoff helpers.

$script:SweepCommonExtensions = @(
    'pdf', 'pptx', 'docx', 'xlsx', 'zip', '7z', 'mp4', 'mov',
    'png', 'jpg', 'jpeg', 'log', 'jsonl', 'tmp', 'md', 'json'
)

function Get-SweepNormalizedPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $replaced = $Path.Trim().Replace('/', [IO.Path]::DirectorySeparatorChar)
    try {
        $full = [IO.Path]::GetFullPath($replaced)
    } catch {
        $full = $replaced
    }
    $root = ''
    try { $root = [IO.Path]::GetPathRoot($full) } catch { $root = '' }
    if ($root -and $full.Length -gt $root.Length) {
        $full = $full.TrimEnd('\')
    } elseif (!$root -and $full.Length -gt 1) {
        $full = $full.TrimEnd('\')
    }
    return $full
}

function Test-SweepSafePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($Path.Contains([char]0)) { return $false }
    try {
        if (![IO.Path]::IsPathRooted($Path)) { return $false }
        $full = Get-SweepNormalizedPath $Path
        if (!([IO.File]::Exists($full) -or [IO.Directory]::Exists($full))) { return $false }
        $current = $full
        $root = [IO.Path]::GetPathRoot($full)
        while ($current) {
            $attrs = [IO.File]::GetAttributes($current)
            if ($attrs -band [IO.FileAttributes]::ReparsePoint) { return $false }
            if ($root -and [string]::Equals($current, $root, [StringComparison]::OrdinalIgnoreCase)) { break }
            $parent = [IO.Path]::GetDirectoryName($current)
            if (!$parent -or [string]::Equals($parent, $current, [StringComparison]::OrdinalIgnoreCase)) { break }
            $current = $parent
        }
        return $true
    } catch {
        return $false
    }
}

function Get-SweepProtectedParentReason {
    param(
        [string]$Path,
        [string]$UserHome = $env:USERPROFILE,
        [string]$AppData = $env:APPDATA,
        [switch]$Chinese
    )
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $norm = Get-SweepNormalizedPath $Path
    $homeNorm = Get-SweepNormalizedPath $UserHome
    $appDataNorm = Get-SweepNormalizedPath $AppData
    if (!$homeNorm) { return $null }

    $rules = [ordered]@{}
    $pairs = @(
        @((Join-Path $homeNorm '.workbuddy'), '这是 WorkBuddy 顶层主目录（含记忆、数据库、登录态与运行本体）。请点进只清理 modify_backup_v2、editor-sdk-backup 或旧日志。', 'WorkBuddy root folder (contains memory, DB, auth & runtime). Open and clean only inner caches.'),
        @((Join-Path $homeNorm '.workbuddy-ai'), '这是 WorkBuddy AI 顶层主目录（含记忆、数据库、登录态与运行本体）。请点进只清理 modify_backup_v2 或旧日志。', 'WorkBuddy AI root folder. Open and clean only inner caches.'),
        @((Join-Path $homeNorm '.workbuddy\projects'), '这是 WorkBuddy 历史对话总目录，整删会清空所有对话记录。请打开文件夹，只删不需要的旧日期子目录。', 'Contains all WorkBuddy chat transcripts. Open and remove only obsolete subdirs.'),
        @((Join-Path $homeNorm '.workbuddy-ai\projects'), '这是 WorkBuddy AI 历史对话总目录，整删会清空所有对话记录。请打开文件夹，只删不需要的旧日期子目录。', 'Contains all WorkBuddy AI chat transcripts. Open and remove only obsolete subdirs.'),
        @((Join-Path $homeNorm '.workbuddy\workspace'), '这是 WorkBuddy 过程工作区父目录。请打开进 sessions\，只删各会话内的 modify_backup_v2 撤销快照。', 'WorkBuddy workspace parent. Open sessions\ and delete only modify_backup_v2.'),
        @((Join-Path $homeNorm '.workbuddy-ai\workspace'), '这是 WorkBuddy AI 过程工作区父目录。请打开进 sessions\，只删各会话内的 modify_backup_v2 撤销快照。', 'WorkBuddy AI workspace parent. Open sessions\ and delete only modify_backup_v2.'),
        @((Join-Path $homeNorm 'WorkBuddy'), '这是 WorkBuddy 历史任务总目录（含活跃监测脚本与数据）。切勿整目录删，请点进挑旧日期目录或浏览器 Cache 清理。', 'WorkBuddy tasks root (contains active monitor data). Open and remove only old subdirs or Cache.'),
        @((Join-Path $homeNorm 'WorkBuddy AI'), '这是 WorkBuddy AI 历史任务总目录。切勿整目录删，请点进挑废弃旧日期目录清理。', 'WorkBuddy AI tasks root. Open and remove only obsolete subdirs.'),
        @((Join-Path $homeNorm '.codex'), '这是 Codex 顶层主目录（含配置、登录与历史记录）。请点进只清理旧缓存或 worktrees。', 'Codex root folder. Open and clean only inner caches.'),
        @((Join-Path $homeNorm '.codex\sessions'), '这是 Codex 历史对话总目录。请打开按需删除旧日期会话，勿整目录删。', 'Codex sessions root. Open and remove only old sessions.'),
        @((Join-Path $homeNorm 'Documents\WeChat Files'), '这是微信聊天记录与 PDF 报告存储目录，已受保护禁止整目录删除。', 'WeChat messages & PDFs container; protected from deletion.'),
        @((Join-Path $homeNorm '.workbuddy\MEMORY.md'), '这是 WorkBuddy 长期记忆文件，已受保护禁止删除。', 'WorkBuddy long-term memory file; protected.'),
        @((Join-Path $homeNorm '.workbuddy\workbuddy.db'), '这是 WorkBuddy 核心索引数据库，已受保护禁止删除。', 'WorkBuddy core database; protected.')
    )
    if ($appDataNorm) {
        $pairs += ,@((Join-Path $appDataNorm 'LarkShell'), '这是飞书本地账号与数据目录，整删会导致数据异常。请在飞书设置内清缓存或只清本地缓存子目录。', 'Feishu data root. Clear caches via Feishu settings or only cache subdirectories.')
    }
    $useZh = $Chinese.IsPresent
    if (!$PSBoundParameters.ContainsKey('Chinese')) {
        $useZh = [Globalization.CultureInfo]::CurrentUICulture.Name.StartsWith('zh')
    }
    foreach ($entry in $pairs) {
        $key = Get-SweepNormalizedPath $entry[0]
        if ([string]::Equals($norm, $key, [StringComparison]::OrdinalIgnoreCase)) {
            if ($useZh) { return $entry[1] }
            return $entry[2]
        }
    }
    return $null
}

function Test-SweepGroupRetainOne {
    param(
        [object[]]$AllRows,
        [object[]]$SelectedRows,
        [int]$Mode,
        [switch]$Chinese
    )
    $useZh = $Chinese.IsPresent
    if (!$PSBoundParameters.ContainsKey('Chinese')) {
        $useZh = [Globalization.CultureInfo]::CurrentUICulture.Name.StartsWith('zh')
    }
    if ($Mode -notin @(1, 3, 7)) {
        return [pscustomobject]@{ Ok = $true; Group = 0; Reason = '' }
    }
    $allByGroup = @{}
    foreach ($row in @($AllRows)) {
        if ($null -eq $row) { continue }
        $g = [int]$row.group
        if ($g -le 0) { continue }
        if (!$allByGroup.ContainsKey($g)) { $allByGroup[$g] = 0 }
        $allByGroup[$g]++
    }
    $selByGroup = @{}
    foreach ($row in @($SelectedRows)) {
        if ($null -eq $row) { continue }
        $g = [int]$row.group
        if ($g -le 0) { continue }
        if (!$selByGroup.ContainsKey($g)) { $selByGroup[$g] = 0 }
        $selByGroup[$g]++
    }
    foreach ($g in ($selByGroup.Keys | Sort-Object)) {
        if ($allByGroup.ContainsKey($g) -and $selByGroup[$g] -ge $allByGroup[$g]) {
            $msg = if ($useZh) {
                "重复组 #$g 不能全部删除，请至少取消勾选 1 份保留为主版本。"
            } else {
                "Duplicate group #$g cannot be completely removed. Keep at least one copy."
            }
            return [pscustomobject]@{ Ok = $false; Group = [int]$g; Reason = $msg }
        }
    }
    return [pscustomobject]@{ Ok = $true; Group = 0; Reason = '' }
}

function Get-SweepNormalizedExtension {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '<none>' }
    $ext = ''
    try { $ext = [IO.Path]::GetExtension($Path) } catch { $ext = '' }
    if ($ext) { $ext = $ext.TrimStart('.').ToLowerInvariant() }
    if ([string]::IsNullOrEmpty($ext)) { return '<none>' }
    return $ext
}

function Get-SweepFileCategory {
    param($Row)
    $path = [string]$Row.path
    $detail = [string]$Row.detail
    $ext = Get-SweepNormalizedExtension $path
    if ($detail -match '过程缓存目录|process cache dir') { return 'logCache' }
    if ($ext -in @('log', 'tmp', 'temp', 'bak', 'swp', 'swo', 'part', 'crdownload') -or $detail -match '临时/日志|temp/log') {
        return 'logCache'
    }
    if ($ext -in @('pdf', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'key', 'pages', 'numbers', 'md', 'txt', 'rtf', 'csv', 'epub')) {
        return 'doc'
    }
    if ($ext -in @('jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif', 'bmp', 'tiff', 'tif', 'svg', 'psd')) {
        return 'image'
    }
    if ($ext -in @('mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v', 'flv', 'wmv', 'ts')) {
        return 'video'
    }
    if ($ext -in @('mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg', 'opus', 'wma')) {
        return 'audio'
    }
    if ($ext -in @('zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz', 'dmg', 'pkg', 'iso', 'apk', 'ipa')) {
        return 'archive'
    }
    if ($ext -in @('swift', 'rs', 'py', 'js', 'ts', 'tsx', 'jsx', 'json', 'jsonl', 'yaml', 'yml', 'toml', 'xml', 'html', 'htm', 'css', 'sql', 'sqlite', 'db', 'sh', 'zsh', 'ps1', 'c', 'cpp', 'h', 'java', 'go', 'kt', 'rb', 'php')) {
        return 'code'
    }
    if ($ext -eq '<none>' -and ($detail -match '目录|directory|folder' -or [IO.Directory]::Exists($path))) {
        return 'folder'
    }
    return 'other'
}

function Get-SweepEffectiveTier {
    param(
        $Row,
        [hashtable]$AIVerdicts = @{},
        [hashtable]$DupGuides = @{}
    )
    $path = [string]$Row.path
    if ($AIVerdicts -and $AIVerdicts.ContainsKey($path)) {
        $action = [string]$AIVerdicts[$path].action
        switch ($action) {
            'delete' { return 'safe' }
            'review' { return 'caution' }
            'keep' { return 'keep' }
        }
    }
    if ($null -ne $Row.PSObject.Properties['tier'] -and ![string]::IsNullOrWhiteSpace([string]$Row.tier)) {
        return ([string]$Row.tier).ToLowerInvariant()
    }
    if ($DupGuides -and $DupGuides.ContainsKey($path)) {
        return ([string]$DupGuides[$path].tier).ToLowerInvariant()
    }
    return ''
}

function Filter-SweepRows {
    param(
        [object[]]$Rows,
        [bool]$OnlySelected = $false,
        [string[]]$SelectedPaths = @(),
        [string]$TierFilter = 'all',
        [string]$CategoryFilter = 'all',
        [string]$ExtFilter = '',
        [hashtable]$AIVerdicts = @{},
        [hashtable]$DupGuides = @{}
    )
    $selSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($sp in @($SelectedPaths)) {
        if ($sp) { [void]$selSet.Add((Get-SweepNormalizedPath $sp)) }
    }
    $tierNorm = if ($TierFilter) { $TierFilter.ToLowerInvariant() } else { 'all' }
    $catNorm = if ($CategoryFilter) { $CategoryFilter } else { 'all' }
    $extNorm = if ($ExtFilter) { $ExtFilter.TrimStart('.').ToLowerInvariant() } else { '' }
    if ($extNorm -eq 'all') { $extNorm = '' }

    $output = New-Object Collections.Generic.List[object]
    foreach ($row in @($Rows)) {
        if ($null -eq $row) { continue }
        $pNorm = Get-SweepNormalizedPath ([string]$row.path)
        if ($OnlySelected -and !$selSet.Contains($pNorm)) { continue }
        if ($tierNorm -ne 'all') {
            $eff = Get-SweepEffectiveTier -Row $row -AIVerdicts $AIVerdicts -DupGuides $DupGuides
            if ($eff -ne $tierNorm) { continue }
        }
        if ($catNorm -ne 'all') {
            $cat = Get-SweepFileCategory $row
            if ($cat -ne $catNorm) { continue }
        }
        if ($extNorm) {
            $rowExt = Get-SweepNormalizedExtension ([string]$row.path)
            if ($rowExt -ne $extNorm) { continue }
        }
        $output.Add($row)
    }
    return $output.ToArray()
}

function Move-SweepToRecycleBin {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [switch]$AllowVerifiedDeepReview,
        [scriptblock]$RecycleHandler
    )
    if (!(Test-SweepSafePath $Path)) {
        throw "Invalid path or symlink/reparse point: $Path"
    }
    if (!$AllowVerifiedDeepReview) {
        $reason = Get-SweepProtectedParentReason -Path $Path
        if ($reason) { throw "Protected path: $reason" }
    }
    $full = Get-SweepNormalizedPath $Path
    if ($RecycleHandler) {
        & $RecycleHandler $full
        return $true
    }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $attrs = [IO.File]::GetAttributes($full)
    if ($attrs -band [IO.FileAttributes]::Directory) {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(
            $full,
            [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
            [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin
        )
    } else {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(
            $full,
            [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
            [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin
        )
    }
    return $true
}

function Invoke-SweepDeepCleanupBatch {
    param(
        [Parameter(Mandatory = $true)][object[]]$Items,
        [Parameter(Mandatory = $true)][object[]]$FreshGroups,
        [string]$BatchRoot = [IO.Path]::GetTempPath(),
        [scriptblock]$RecycleHandler
    )
    $selected = @($Items | Where-Object { $null -ne $_ })
    if (!$selected.Count) {
        throw 'No items selected.'
    }
    foreach ($it in $selected) {
        if ([string]$it.kind -eq 'recovery') {
            throw "Recovery snapshot is read-only and cannot be removed: $($it.path)"
        }
    }
    # Index fresh deep-review entries by normalized path
    $freshMap = @{}
    foreach ($g in @($FreshGroups)) {
        if ($null -eq $g) { continue }
        $gKind = [string]$g.kind
        $gApp = [string]$g.app
        $gRoot = Get-SweepNormalizedPath ([string]$g.root)
        foreach ($entry in @($g.entries)) {
            if ($null -eq $entry) { continue }
            $ep = Get-SweepNormalizedPath ([string]$entry.path)
            $freshMap[$ep.ToLowerInvariant()] = [pscustomobject]@{
                path  = $ep
                stamp = [string]$entry.stamp
                size  = [long]$entry.size
                kind  = $gKind
                app   = $gApp
                root  = $gRoot
            }
        }
    }
    $verified = New-Object Collections.Generic.List[object]
    foreach ($it in $selected) {
        $ip = Get-SweepNormalizedPath ([string]$it.path)
        $key = $ip.ToLowerInvariant()
        if (!$freshMap.ContainsKey($key)) {
            throw "Item changed or no longer in allowlist: $ip"
        }
        $fresh = $freshMap[$key]
        if ($fresh.kind -eq 'recovery') {
            throw "Recovery snapshot is read-only: $ip"
        }
        if ($fresh.kind -ne [string]$it.kind) {
            throw "Item kind mismatch: $ip"
        }
        if ($fresh.stamp -ne [string]$it.stamp) {
            throw "Item modified since scan (stamp mismatch): $ip"
        }
        if (!(Test-SweepSafePath $ip)) {
            throw "Item is missing or a reparse point: $ip"
        }
        $verified.Add($fresh)
    }

    $stampName = 'PineJetty-deep-' + [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss') + '-' + ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    $staging = Join-Path $BatchRoot $stampName
    [void][IO.Directory]::CreateDirectory($staging)
    $movedPairs = New-Object Collections.Generic.List[object]
    $manifestItems = New-Object Collections.Generic.List[object]
    $idx = 0
    try {
        foreach ($v in $verified) {
            $idx++
            $leaf = [IO.Path]::GetFileName($v.path)
            if (!$leaf) { $leaf = 'item' }
            $relDir = '{0:D4}-{1}-{2}' -f $idx, ($v.app -replace '[^a-zA-Z0-9._-]', '_'), ($v.kind -replace '[^a-zA-Z0-9._-]', '_')
            $destParent = Join-Path $staging $relDir
            [void][IO.Directory]::CreateDirectory($destParent)
            $dest = Join-Path $destParent $leaf
            $manifestItems.Add([pscustomobject]@{
                original = $v.path
                relative = (Join-Path $relDir $leaf)
                kind     = $v.kind
                app      = $v.app
                size     = $v.size
            })
        }
        $manifest = [pscustomobject]@{
            created = [DateTimeOffset]::UtcNow.ToString('o')
            batch   = $stampName
            items   = $manifestItems.ToArray()
        }
        $manifestPath = Join-Path $staging 'restore.json'
        $utf8NoBom = New-Object Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 6), $utf8NoBom)
        # Persist all original paths before the first move, even if a later move fails.
        foreach ($entry in $manifestItems) {
            $dest = Join-Path $staging $entry.relative
            if (!(Test-SweepSafePath $entry.original)) { throw 'Source path changed.' }
            $attrs = [IO.File]::GetAttributes($entry.original)
            if ($attrs -band [IO.FileAttributes]::Directory) {
                [IO.Directory]::Move($entry.original, $dest)
            } else {
                [IO.File]::Move($entry.original, $dest)
            }
            $movedPairs.Add([pscustomobject]@{ original = $entry.original; staged = $dest; isDir = [bool]($attrs -band [IO.FileAttributes]::Directory) })
        }
        [void](Move-SweepToRecycleBin -Path $staging -AllowVerifiedDeepReview -RecycleHandler $RecycleHandler)
        return [pscustomobject]@{
            Moved        = $manifestItems.Count
            Staging      = $staging
            ManifestPath = $manifestPath
            Items        = $manifestItems.ToArray()
        }
    } catch {
        $failure = $_
        $incomplete = $false
        # A new file may occupy the original location. Never overwrite it or discard a staged copy.
        for ($i = $movedPairs.Count - 1; $i -ge 0; $i--) {
            $pair = $movedPairs[$i]
            try {
                if ($pair.isDir) {
                    if ([IO.Directory]::Exists($pair.staged) -and ![IO.Directory]::Exists($pair.original)) {
                        [IO.Directory]::Move($pair.staged, $pair.original)
                    }
                } else {
                    if ([IO.File]::Exists($pair.staged) -and ![IO.File]::Exists($pair.original)) {
                        [IO.File]::Move($pair.staged, $pair.original)
                    }
                }
                if ([IO.File]::Exists($pair.staged) -or [IO.Directory]::Exists($pair.staged)) {
                    $incomplete = $true
                }
            } catch { $incomplete = $true }
        }
        if ($incomplete) {
            $hint = if ([Globalization.CultureInfo]::CurrentUICulture.Name.StartsWith('zh')) {
                '有项目未能放回。请保留以下目录并按 restore.json 核对恢复'
            } else { 'Some items could not be restored. Keep this folder and check restore.json' }
            throw "$hint — $staging ($($failure.Exception.Message))"
        }
        # Remove only our own empty folders. Never recursively delete staging on failure.
        try {
            foreach ($entry in $manifestItems) {
                $dir = [IO.Path]::GetDirectoryName((Join-Path $staging $entry.relative))
                [IO.Directory]::Delete($dir, $false)
            }
            [IO.File]::Delete((Join-Path $staging 'restore.json'))
            [IO.Directory]::Delete($staging, $false)
        } catch { }
        throw $failure
    }
}

function Get-SweepHistoryPath {
    param([string]$OverridePath = '')
    if ($OverridePath) { return $OverridePath }
    $base = $env:LOCALAPPDATA
    if (!$base) { $base = [IO.Path]::GetTempPath() }
    return (Join-Path $base 'PineJetty\history.json')
}

function Load-SweepHistory {
    param(
        [string]$Path = '',
        [long]$NowUnix = ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
    )
    $file = Get-SweepHistoryPath $Path
    $cutoff = $NowUnix - 604800L
    if (![IO.File]::Exists($file)) { return @() }
    try {
        $raw = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        $kept = New-Object Collections.Generic.List[object]
        foreach ($item in @($parsed)) {
            if ($null -eq $item) { continue }
            $ts = [long]$item.ts
            $bytes = [long]$item.bytes
            if ($ts -ge $cutoff -and $bytes -ge 0) {
                $kept.Add([pscustomobject]@{ ts = $ts; bytes = $bytes })
            }
        }
        return ($kept.ToArray() | Sort-Object ts)
    } catch {
        return @()
    }
}

function Save-SweepHistory {
    param(
        [object[]]$Samples,
        [long]$AddBytes = -1,
        [string]$Path = '',
        [long]$NowUnix = ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
    )
    $file = Get-SweepHistoryPath $Path
    $dir = [IO.Path]::GetDirectoryName($file)
    if ($dir -and ![IO.Directory]::Exists($dir)) {
        [void][IO.Directory]::CreateDirectory($dir)
    }
    $cutoff = $NowUnix - 604800L
    $list = New-Object Collections.Generic.List[object]
    foreach ($s in @($Samples)) {
        if ($null -eq $s) { continue }
        $ts = [long]$s.ts
        $bytes = [long]$s.bytes
        if ($ts -ge $cutoff -and $bytes -ge 0) {
            $list.Add([pscustomobject]@{ ts = $ts; bytes = $bytes })
        }
    }
    if ($AddBytes -ge 0) {
        $list.Add([pscustomobject]@{ ts = $NowUnix; bytes = $AddBytes })
    }
    $sorted = @($list.ToArray() | Sort-Object ts | Select-Object -Last 2500)
    $json = ConvertTo-Json -InputObject $sorted -Depth 4
    $tmp = $file + '.tmp.' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $utf8NoBom = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($tmp, $json, $utf8NoBom)
    if ([IO.File]::Exists($file)) {
        [IO.File]::Replace($tmp, $file, $null)
    } else {
        [IO.File]::Move($tmp, $file)
    }
    return $sorted
}

function Get-SweepGrowthDelta {
    param(
        [object[]]$Samples,
        [long]$CurrentBytes,
        [long]$NowUnix = ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
    )
    $oneHourCut = $NowUnix - 3600L
    $dayCut = $NowUnix - 86400L
    $base1h = $null
    $base24h = $null
    foreach ($s in (@($Samples) | Where-Object { $null -ne $_ } | Sort-Object ts)) {
        $ts = [long]$s.ts
        if ($ts -ge $dayCut -and $null -eq $base24h) { $base24h = [long]$s.bytes }
        if ($ts -ge $oneHourCut -and $null -eq $base1h) { $base1h = [long]$s.bytes }
    }
    $d1h = if ($null -ne $base1h) { $CurrentBytes - $base1h } else { 0L }
    $d24h = if ($null -ne $base24h) { $CurrentBytes - $base24h } else { 0L }
    return [pscustomobject]@{
        Delta1h  = [long]$d1h
        Delta24h = [long]$d24h
    }
}

function Export-SweepAgentReviewBundle {
    param(
        [Parameter(Mandatory = $true)][object[]]$Items,
        [int]$Mode = 0,
        [hashtable]$InspectMap = @{},
        [string]$OutputPath = ''
    )
    $file = $OutputPath
    if (!$file) {
        $handoffDir = Join-Path $env:USERPROFILE '.agentsweep\handoff'
        $file = Join-Path $handoffDir 'latest-review.json'
    }
    $dir = [IO.Path]::GetDirectoryName($file)
    if ($dir -and ![IO.Directory]::Exists($dir)) {
        [void][IO.Directory]::CreateDirectory($dir)
    }
    $reqId = 'pj-' + [DateTime]::UtcNow.ToString('yyyyMMddHHmmss') + '-' + ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    $bundleItems = New-Object Collections.Generic.List[object]
    foreach ($it in @($Items)) {
        if ($null -eq $it) { continue }
        $p = [string]$it.path
        $insp = $null
        if ($InspectMap -and $InspectMap.ContainsKey($p)) { $insp = $InspectMap[$p] }
        $bundleItems.Add([pscustomobject]@{
            path    = $p
            size    = [long]$it.size
            group   = if ($null -ne $it.PSObject.Properties['group']) { [int]$it.group } else { 0 }
            detail  = [string]$it.detail
            tier    = if ($null -ne $it.PSObject.Properties['tier']) { [string]$it.tier } else { '' }
            advice  = if ($null -ne $it.PSObject.Properties['advice']) { [string]$it.advice } else { '' }
            inspect = $insp
        })
    }
    $schema = '{"request_id":"' + $reqId + '","items":[{"path":"<exact path>","action":"delete|review|keep","reason":"<brief reason>"}]}'
    $prompt = "You are reviewing local files for PineJetty (read-only analysis, do NOT delete anything yourself). Return ONLY valid JSON matching: $schema`nMode: $Mode`nReview file bundle at: $file`nItems:`n" + (($bundleItems | ForEach-Object { "- $($_.path) ($($_.size) bytes) [$($_.tier)] $($_.detail)" }) -join "`n")
    $bundle = [pscustomobject]@{
        request_id = $reqId
        created_at = [DateTimeOffset]::UtcNow.ToString('o')
        mode       = $Mode
        items      = $bundleItems.ToArray()
        prompt     = $prompt
    }
    $utf8NoBom = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($file, ($bundle | ConvertTo-Json -Depth 8), $utf8NoBom)
    return [pscustomobject]@{
        Path      = $file
        RequestId = $reqId
        Prompt    = $prompt
        Bundle    = $bundle
    }
}

function Parse-SweepBatchVerdict {
    param(
        [Parameter(Mandatory = $true)][string]$JsonText,
        [Parameter(Mandatory = $true)][string[]]$AllowedPaths
    )
    if ([string]::IsNullOrWhiteSpace($JsonText) -or $JsonText.Length -gt 262144) {
        throw 'Empty or oversized verdict JSON.'
    }
    $trimmed = $JsonText.Trim()
    # Allow extracting a fenced JSON block or top-level object
    if ($trimmed -match '(?s)```(?:json)?\s*(\{.*\})\s*```') {
        $trimmed = $matches[1].Trim()
    }
    $parsed = $trimmed | ConvertFrom-Json -ErrorAction Stop
    if ($null -eq $parsed -or $parsed -isnot [PSCustomObject]) {
        throw 'Verdict must be a JSON object.'
    }
    $rawItems = $parsed.items
    if ($null -eq $rawItems) {
        throw 'Verdict JSON missing "items" array.'
    }
    $allowedSet = @{}
    foreach ($ap in @($AllowedPaths)) {
        if ($ap) {
            $norm = Get-SweepNormalizedPath $ap
            $allowedSet[$norm.ToLowerInvariant()] = $ap
        }
    }
    $verdicts = @{}
    foreach ($entry in @($rawItems)) {
        if ($null -eq $entry) { continue }
        $p = [string]$entry.path
        $action = ([string]$entry.action).Trim().ToLowerInvariant()
        $reason = [string]$entry.reason
        if ([string]::IsNullOrWhiteSpace($p)) { throw 'Verdict item missing path.' }
        if ($action -notin @('delete', 'review', 'keep')) { throw "Invalid verdict action: $action" }
        if ([string]::IsNullOrWhiteSpace($reason) -or $reason.Length -gt 500) { throw 'Invalid verdict reason.' }
        $pNorm = (Get-SweepNormalizedPath $p).ToLowerInvariant()
        if (!$allowedSet.ContainsKey($pNorm)) {
            throw "Verdict references unexpected path: $p"
        }
        $canonPath = $allowedSet[$pNorm]
        $verdicts[$canonPath] = [pscustomobject]@{
            path   = $canonPath
            action = $action
            reason = $reason.Trim()
        }
    }
    if (!$verdicts.Count) {
        throw 'Verdict contains no matching items.'
    }
    return $verdicts
}
