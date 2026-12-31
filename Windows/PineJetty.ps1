# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# Windows PowerShell 5.1, STA. PineJetty desktop workbench.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$zh = [Globalization.CultureInfo]::CurrentUICulture.Name.StartsWith("zh")
function Get-SweepText([string]$Chinese, [string]$English) {
    if ($zh) { return $Chinese }
    return $English
}
$guard = New-Object System.Threading.Mutex($false,'Local\org.agentsweep.desktop')
try { $owned = $guard.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (!$owned) {
    [void][Windows.Forms.MessageBox]::Show((Get-SweepText '已在运行或升级，请检查系统托盘。' 'Already running or upgrading. Check the system tray.'),'PineJetty')
    exit 0
}
try {
[System.Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object System.Windows.Forms.Form
try { . (Join-Path $PSScriptRoot 'MonitorRuntime.ps1') } catch {
    [void][Windows.Forms.MessageBox]::Show((Get-SweepText '无法加载监控组件，请重新安装完整软件包。' 'Cannot load monitor module. Reinstall the full package.'),'PineJetty')
    exit 1
}
$form.Icon = New-Object Drawing.Icon((Join-Path $PSScriptRoot 'PineJetty.ico'))
$sweepVersion = '1.5.5'
 . (Join-Path $PSScriptRoot 'Registration.ps1')
 . (Join-Path $PSScriptRoot 'Safety.ps1')
if (!(Test-PineRegistration) -and !(Show-PineRegistration)) { exit 0 }
$form.Text = (Get-SweepText '青松坞 ' '') + "PineJetty $sweepVersion"
$form.ClientSize = New-Object System.Drawing.Size(1100,685)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI',9.5)
$bar = New-Object System.Windows.Forms.FlowLayoutPanel
$bar.Dock = 'Top'
$bar.Height = 52
$bar.AutoSize = $true
$bar.AutoSizeMode = 'GrowAndShrink'
$bar.Padding = New-Object System.Windows.Forms.Padding(6)
$list = New-Object System.Windows.Forms.ListView
$list.Dock = 'Fill'
$list.View = 'Details'
$list.FullRowSelect = $true
$list.MultiSelect = $false
$list.HideSelection = $false
[void]$list.Columns.Add('Agent',180)
[void]$list.Columns.Add((Get-SweepText '大小 (MB)' 'Size (MB)'),135)
[void]$list.Columns.Add((Get-SweepText '双击打开文件夹' 'Double-click to open folder'),545)
# Keep the existing subitem indices stable for size, path and modification time.
$script:editingMonitors = $false
$stopColumn = $list.Columns.Add('', 0)
$stopColumn.TextAlign = 'Center'
$stopColumn.DisplayIndex = 1
$cacheColumn = $list.Columns.Add((Get-SweepText '其中缓存 (MB)' 'Cache (MB)'),135)
$cacheColumn.DisplayIndex = 3

$trendPanel = New-Object System.Windows.Forms.Panel
$trendPanel.Dock = 'Bottom'
$trendPanel.Height = 86
$trendPanel.BackColor = [Drawing.Color]::FromArgb(245, 248, 246)
$trendLabel = New-Object System.Windows.Forms.Label
$trendLabel.Dock = 'Top'
$trendLabel.Height = 22
$trendLabel.Padding = New-Object System.Windows.Forms.Padding(8, 3, 8, 0)
$trendLabel.Text = Get-SweepText '7 天缓存趋势：正在采样…' '7-day cache trend: sampling…'
$trendChart = New-Object System.Windows.Forms.PictureBox
$trendChart.Dock = 'Fill'
$trendPanel.Controls.Add($trendChart)
$trendPanel.Controls.Add($trendLabel)
$form.Controls.Add($list)
$form.Controls.Add($trendPanel)
$form.Controls.Add($bar)
$quotaLabel = New-Object Windows.Forms.Label
$quotaLabel.AutoSize = $true
$quotaLabel.Padding = New-Object Windows.Forms.Padding(4,7,4,0)
$bar.Controls.Add($quotaLabel)
$custom = [Collections.Generic.List[string]]::new()
$roots = [Collections.Generic.List[object]]::new()
$script:historySamples = @(Load-SweepHistory)
$script:agentSizes = @{}
function Add-SweepRoot([string]$AgentName,[string]$FolderPath,[switch]$WatchOnly) {
    if (![IO.Directory]::Exists($FolderPath)) { return }
    $full = [IO.Path]::GetFullPath($FolderPath)
    if ($roots.Path -contains $full) { return }
    $roots.Add([pscustomobject]@{Agent=$AgentName;Path=$full;WatchOnly=[bool]$WatchOnly})
}
function Test-SweepDirectory([string]$Path) {
    try {
        $flags = [IO.File]::GetAttributes($Path)
        return (($flags -band [IO.FileAttributes]::Directory) -and !($flags -band [IO.FileAttributes]::ReparsePoint))
    } catch { return $false }
}
function Add-SweepBrowserCaches([string]$AgentName,[string]$ProfilePath) {
    if (!(Test-SweepDirectory $ProfilePath)) { return }
    $profiles = @($ProfilePath)
    $parts = Join-Path $ProfilePath 'Partitions'
    if (Test-SweepDirectory $parts) {
        foreach ($child in Get-ChildItem -LiteralPath $parts -Directory -Force -ErrorAction SilentlyContinue) {
            if (Test-SweepDirectory $child.FullName) { $profiles += $child.FullName }
        }
    }
    foreach ($folder in $profiles) {
        foreach ($leaf in 'Cache','Code Cache','GPUCache','CachedData','DawnWebGPUCache','DawnGraphiteCache','GraphiteDawnCache') {
            $cache = Join-Path $folder $leaf
            if (Test-SweepDirectory $cache) { Add-SweepRoot $AgentName $cache }
        }
        $worker = Join-Path $folder 'Service Worker'
        if (Test-SweepDirectory $worker) {
            $offline = Join-Path $worker 'CacheStorage'
            if (Test-SweepDirectory $offline) { Add-SweepRoot $AgentName $offline }
        }
    }
}
# Filter whole applications after resolving overlapping roots. Keep the
# stopped list separate from per-app overrides; standalone folders are session-only.
$script:monitorFile = Join-Path $env:LOCALAPPDATA 'PineJetty\stopped-monitors.txt'
$script:stoppedAgents = @()
if ([IO.File]::Exists($script:monitorFile)) {
    try { $script:stoppedAgents = @([IO.File]::ReadAllLines($script:monitorFile)) }
    catch { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'PineJetty') }
}
function Read-CommonApps([string]$dir) {
    $file = Join-Path $dir 'CommonApps.json'
    if (![IO.File]::Exists($file)) { $file = Join-Path $dir '..\Resources\CommonApps.json' }
    try {
        $entries = [IO.File]::ReadAllText($file) | ConvertFrom-Json -ErrorAction Stop
        foreach ($app in $entries) { if ($app.win.Count) { $app } }
    } catch { Write-Warning 'CommonApps.json unavailable' }
}
function Get-AppLabel([string]$group) {
    if ($zh -and $group -eq 'JianyingPro') { return '剪映专业版' }
    foreach ($app in $script:commonApps) {
        if ($app.name -eq $group -and $app.zh -and $zh) { return $app.zh }
    }
    return $group
}
function Get-CachePattern {
    return [regex]::new('(?i)(?:^|[\\/])(?:cache|caches|cache2|cachestorage|code cache|codecache|gpucache|cacheddata|shadercache|grshadercache|graphitedawncache|dawnwebgpucache|dawngraphitecache|media cache|media cache files|diskcache|imagecache|webcache|htmlcache|appcache|deriveddata)[\\/]')
}
function Add-CommonDefaults($apps, [string]$documents = [Environment]::GetFolderPath('MyDocuments')) {
    $bases = @{r=$env:APPDATA; l=$env:LOCALAPPDATA; d=$documents}
    foreach ($app in $apps) {
        if ($script:appPaths -and $script:appPaths.ContainsKey($app.name)) { continue }
        foreach ($spec in $app.win) {
            if ($spec -notmatch '^([rld]):([^\\:*?"<>|]+)$') { continue }
            $basePath = $bases[$Matches[1]]
            $relative = $Matches[2]
            if (!$basePath -or $basePath.StartsWith('\\') -or $relative -match '(^|/)([.]{0,2})(/|$)') { continue }
            $dir = [IO.Path]::GetFullPath((Join-Path $basePath $relative))
            if (![IO.Directory]::Exists($dir) -or !(Test-AppLocation $dir)) { continue }
            # Preserve existing narrow cleanup rules and count each subtree once.
            $excluded = @{}
            $covered = $false
            foreach ($root in $roots) {
                if (!(Test-PathOverlap $dir $root.Path)) { continue }
                if ($root.Path.Length -le $dir.Length -or (Get-MonitorGroup $root.Agent) -ne $app.name) {
                    $covered = $true
                    break
                }
                $excluded[$root.Path] = $true
            }
            if ($covered) { continue }
            $roots.Add([pscustomobject]@{Agent=(Get-AppLabel $app.name);Path=$dir;WatchOnly=$true;DirectOnly=$false;AppStorage=$true;Excluded=$excluded})
        }
    }
}
function Get-MonitorGroup([string]$agent) {
    $name = $agent -replace ' · (直属文件|Files only)$',''
    foreach ($app in $script:commonApps) {
        if ($app.zh -and $app.zh -eq $name) { return $app.name }
    }
    if ($name -eq 'Visual Studio Code') { return 'Code' }
    switch ($name) {
        'Chrome' { return 'Google Chrome' }
        'Edge' { return 'Microsoft Edge' }
        '剪映专业版' { return 'JianyingPro' }
        '剪映' { return 'JianyingPro' }
        'Jianying Pro' { return 'JianyingPro' }
        'VideoFusion-macOS' { return 'JianyingPro' }
        '.workbuddy' { return 'WorkBuddy' }
        'WorkBuddy 国内版' { return 'WorkBuddy' }
        '.workbuddy-ai' { return 'WorkBuddy AI' }
        'WorkBuddy 国际版' { return 'WorkBuddy AI' }
        '.codex' { return 'Codex' }
        'Codex / ChatGPT' { return 'Codex' }
        '豆包' { return 'Doubao' }
        '.gemini\antigravity' { return 'Antigravity' }
        'Antigravity IDE' { return 'Antigravity' }
        '@deepseek-ai\dsh-desktop' { return 'DeepSeek Harness' }
        '.deepseek' { return 'DeepSeek Harness' }
        '.claude' { return 'Claude' }
        '.cursor' { return 'Cursor' }
        '.windsurf' { return 'Windsurf' }
        default { return $name }
    }
}
function Set-StoppedAgents([string[]]$names, [switch]$Editing) {
    try {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($script:monitorFile))
        [IO.File]::WriteAllLines($script:monitorFile, $names)
        $script:stoppedAgents = @($names)
    } catch {
        [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'PineJetty')
    }
    if ($Editing) { Update-MonitorRows -Editing } else { Show-SweepFolders }
}
# A saved location replaces the app's ordinary roots, never its cleanup rules.
function Test-AppLocation([string]$folder) {
    try {
        if (!$folder -or ![IO.Path]::IsPathRooted($folder) -or $folder.StartsWith('\\')) { return $false }
        if ([IO.Path]::DirectorySeparatorChar -eq '\' -and $folder -notmatch '^[A-Za-z]:[\\/]') { return $false }
        $dir = [IO.DirectoryInfo]::new($folder)
        if (!$dir.Parent -or $dir.FullName.TrimEnd('\','/') -in @($env:USERPROFILE,$env:WINDIR,$env:APPDATA,$env:LOCALAPPDATA,$env:ProgramFiles,$env:ProgramData)) { return $false }
        while ($dir) {
            if (!(Test-SweepDirectory $dir.FullName)) { return $false }
            $dir = $dir.Parent
        }
        return $true
    } catch { return $false }
}
function Get-EditorLeaves([string]$base) {
    if (!(Test-AppLocation $base)) { return }
    foreach ($leaf in 'Cache','Log','Logs','Proxy','SupplysStore','CEF\Cache','CEF\Code Cache','CEF\GPUCache','CEF\GrShaderCache','CEF\GraphiteDawnCache','CEF\ShaderCache') {
        $dir = Join-Path $base $leaf
        if ((Test-SweepDirectory $dir) -and (Test-AppLocation $dir)) { [IO.Path]::GetFullPath($dir) }
    }
}
function Get-EditorLocations([string]$appName) {
    $bases = @($env:LOCALAPPDATA,$env:APPDATA,$env:ProgramFiles,${env:ProgramFiles(x86)},[Environment]::GetFolderPath('MyVideos'))
    foreach ($parent in $bases) {
        if (!$parent) { continue }
        Join-Path $parent "$appName\User Data"
    }
    if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA "Programs\$appName\User Data" }
    if ([IO.Path]::DirectorySeparatorChar -ne '\') { return }
    foreach ($uninstall in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall') {
        foreach ($entry in Get-ItemProperty -Path "$uninstall\*" -Name DisplayName,InstallLocation -ErrorAction SilentlyContinue) {
            $pattern = if ($appName -eq 'JianyingPro') { '^(剪映专业版|Jianying ?Pro)(\s|$)' } else { '^CapCut(\s|$)' }
            if ($entry.DisplayName -notmatch $pattern -or !(Test-AppLocation $entry.InstallLocation)) { continue }
            Join-Path $entry.InstallLocation 'User Data'
            $parent = [IO.Directory]::GetParent($entry.InstallLocation)
            if ($parent -and $parent.Name -eq $appName) { Join-Path $parent.FullName 'User Data' }
        }
    }
}
function Add-EditorDefaults {
    foreach ($product in 'JianyingPro','CapCut') {
        $label = if ($product -eq 'JianyingPro') { Get-SweepText '剪映专业版' 'JianyingPro' } else { $product }
        foreach ($base in (Get-EditorLocations $product | Sort-Object -Unique)) {
            foreach ($leaf in Get-EditorLeaves $base) { Add-SweepRoot $label $leaf -WatchOnly }
        }
    }
}
function Read-AppPaths([string]$file) {
    $paths = @{}
    if ([IO.File]::Exists($file)) {
        $saved = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file)) -ErrorAction Stop
        foreach ($item in $saved.entries) {
            if ($item.name -and $item.path) { $paths[(Get-MonitorGroup ([string]$item.name))] = [string]$item.path }
        }
    }
    return $paths
}
function Write-AppPaths([string]$file,[hashtable]$paths) {
    $entries = @(foreach ($name in $paths.Keys) { @{name=$name;path=$paths[$name]} })
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    $tempFile = $file + '.' + [guid]::NewGuid().ToString('N')
    try {
        [IO.File]::WriteAllText($tempFile,(ConvertTo-Json -InputObject @{entries=$entries} -Depth 4 -Compress))
        if ([IO.File]::Exists($file)) { [IO.File]::Replace($tempFile,$file,$file+'.bak') }
        else { [IO.File]::Move($tempFile,$file) }
    } finally { if ([IO.File]::Exists($tempFile)) { [IO.File]::Delete($tempFile) } }
}
function Get-AppOverrideRoots([string]$group,[string]$folder) {
    if (!(Test-AppLocation $folder)) { return }
    $folder = [IO.Path]::GetFullPath($folder).TrimEnd('\','/')
    if ($group -in 'JianyingPro','CapCut') {
        if ([IO.Path]::GetFileName($folder) -in 'Cache','SupplysStore','Log','Logs','Proxy') { return $folder }
        $base = Join-Path $folder 'User Data'
        if (Test-SweepDirectory $base) { Get-EditorLeaves $base; return }
        $leaves = @(Get-EditorLeaves $folder)
        if ($leaves.Count -or [IO.Path]::GetFileName($folder) -eq 'User Data') { $leaves; return }
        # An installation by itself is not a cache directory.
        if ([IO.File]::Exists((Join-Path $folder ($group+'.exe')))) { return }
    }
    [IO.Path]::GetFullPath($folder).TrimEnd('\','/')
}
function Test-PathOverlap([string]$one,[string]$two) {
    $sep = [IO.Path]::DirectorySeparatorChar
    $a = $one.TrimEnd('\','/') + $sep
    $b = $two.TrimEnd('\','/') + $sep
    return ($a.StartsWith($b,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a,[StringComparison]::OrdinalIgnoreCase))
}
function Test-AppConflict([string]$group,[string[]]$folders) {
    foreach ($root in $roots) {
        if ((Get-MonitorGroup $root.Agent) -eq $group) { continue }
        foreach ($folder in $folders) {
            if (Test-PathOverlap $folder $root.Path) { return $true }
        }
    }
    return $false
}
function Apply-AppPaths([hashtable]$paths) {
    foreach ($group in ($paths.Keys | Sort-Object)) {
        $index = $roots.Count
        for ($i=$roots.Count-1; $i -ge 0; $i--) {
            if ((Get-MonitorGroup $roots[$i].Agent) -eq $group) {
                $index = $i
                $roots.RemoveAt($i)
            }
        }
        $folders = @(Get-AppOverrideRoots $group $paths[$group])
        $missing = (!$folders.Count -or (Test-AppConflict $group $folders))
        if ($missing) { $folders = @($paths[$group]) }
        $label = Get-AppLabel $group
        foreach ($dir in $folders) {
            $roots.Insert($index,[pscustomobject]@{Agent=$label;Path=$dir;WatchOnly=$true;DirectOnly=$false;Unavailable=$missing;AppStorage=$true})
            $index++
        }
    }
}

function Show-SweepFolders {
    $roots.Clear()
    foreach ($product in 'WorkBuddy','WorkBuddy AI','Doubao','Codex','Antigravity','Antigravity IDE','@deepseek-ai\dsh-desktop','DeepSeek Harness','Claude','Cursor','Windsurf','Code') {
        foreach ($base in $env:APPDATA,$env:LOCALAPPDATA) {
            if (!$base) { continue }
            foreach ($kind in 'Cache','GPUCache','Code Cache','CachedData','logs','GraphiteDawnCache') {
                Add-SweepRoot $product (Join-Path $base "$product\$kind")
            }
        }
    }
    foreach ($product in '.workbuddy','.workbuddy-ai','.codex','.gemini\antigravity','.gemini','.claude','.cursor','.windsurf','.deepseek') {
        foreach ($kind in 'cache','logs','log','tmp') {
            Add-SweepRoot $product (Join-Path $env:USERPROFILE "$product\$kind")
        }
    }
    Add-SweepRoot 'WorkBuddy PPT' (Join-Path $env:TEMP 'workbuddy-editor-sdk-sandbox\tmp\slide')
    Add-SweepRoot 'WorkBuddy PPT' (Join-Path $env:TEMP 'slidep-file-snapshots')
    foreach ($product in '.workbuddy','.workbuddy-ai') {
        $base = Join-Path $env:USERPROFILE $product
        if (!(Test-SweepDirectory $base)) { continue }
        $appPath = Join-Path $base 'app'
        if (!(Test-SweepDirectory $appPath)) { continue }
        Add-SweepBrowserCaches $product (Join-Path $appPath 'session')
        Add-SweepRoot $product (Join-Path $appPath 'CodeCache')
    }
    foreach ($base in $env:APPDATA,$env:LOCALAPPDATA) {
        if (!$base) { continue }
        $codex = Join-Path $base 'Codex'
        if (Test-SweepDirectory $codex) { Add-SweepBrowserCaches 'Codex' (Join-Path $codex 'Default') }
    }
    Add-EditorDefaults
    foreach ($dir in $custom) { Add-SweepRoot (Get-SweepText '自选目录' 'Custom') $dir -WatchOnly }
    Apply-AppPaths $script:appPaths
    Add-CommonDefaults $script:commonApps
    Update-MonitorRows
}
function Update-MonitorRows([switch]$Editing) {
    if (!$Editing) { $list.Items.Clear() }
    for ($i = $roots.Count - 1; $i -ge 0; $i--) {
        if ($script:stoppedAgents -contains (Get-MonitorGroup $roots[$i].Agent)) {
            if ($Editing) { $list.Items.RemoveAt($i) }
            $roots.RemoveAt($i)
        }
    }
    foreach ($r in $roots) {
        if ($Editing) { break }
        $entry = $list.Items.Add($r.Agent)
        [void]$entry.SubItems.Add('…')
        [void]$entry.SubItems.Add($r.Path)
        $entry.Tag = $r.Path
        [void]$entry.SubItems.Add('×')
        [void]$entry.SubItems.Add('—')
    }
    Update-PineSchedule
    if (!$list.Items.Count) { Set-MonitorEditing $false }
    $script:usedByAgent = @{}
    if (!$roots.Count) { $trendLabel.Text = Get-SweepText '暂无监控项' 'No monitors' }
    $script:folderBytes = @{}
    $script:index = 0
    $script:pending = $null
}
function Open-SweepFolder {
    if ($list.SelectedItems.Count -ne 1 -or $roots[$list.SelectedItems[0].Index].Unavailable) { return }
    $target = [string]$list.SelectedItems[0].Tag
    if ([IO.Directory]::Exists($target)) {
        Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('"'+$target+'"')
    }
}
function Add-SweepButton([string]$Label,[scriptblock]$Action) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Label
    $button.AutoSize = $true
    $button.Add_Click($Action)
    $bar.Controls.Add($button)
}
$script:usageSamples = @{}
$list.ShowItemToolTips = $true
function Get-UsageLevel([long]$size,[long]$delta) {
    if($size -ge 5000000000L){return 2}
    if($size -ge 3000000000L -or $delta -ge 500000000L){return 1}
    return 0
}
$trendChart.Add_Paint({
    param($sender, $e)
    $g = $e.Graphics
    $w = $sender.ClientSize.Width
    $h = $sender.ClientSize.Height
    $g.Clear([Drawing.Color]::FromArgb(245, 248, 246))
    $samples = @($script:historySamples | Where-Object { $null -ne $_ })
    if ($samples.Count -eq 0) { return }
    $drawSamples = @($samples | Select-Object -Last 48)
    $maxBytes = 1L
    foreach ($s in $drawSamples) {
        if ([long]$s.bytes -gt $maxBytes) { $maxBytes = [long]$s.bytes }
    }
    $padX = 8
    $padY = 6
    $usableW = [Math]::Max(1, $w - ($padX * 2))
    $usableH = [Math]::Max(1, $h - ($padY * 2))
    $barW = [Math]::Max(2, [int][Math]::Floor($usableW / [Math]::Max(1, $drawSamples.Count)) - 2)
    $brush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(21, 78, 66))
    try {
        for ($i = 0; $i -lt $drawSamples.Count; $i++) {
            $b = [long]$drawSamples[$i].bytes
            $bh = [Math]::Max(2, [int][Math]::Round(($b / [double]$maxBytes) * $usableH))
            $x = $padX + [int][Math]::Round(($i / [double][Math]::Max(1, $drawSamples.Count)) * $usableW)
            $y = $padY + ($usableH - $bh)
            $g.FillRectangle($brush, $x, $y, $barW, $bh)
        }
    } finally {
        $brush.Dispose()
    }
})
function Update-UsageSignals {
    $now = [datetime]::UtcNow
    $grandTotal = [long]0
    foreach($key in $script:usedByAgent.Keys) {
        $amount = [long]$script:usedByAgent[$key]
        $grandTotal += $amount
        $recent = @($script:usageSamples[$key] | Where-Object {$_ -and $_.time -ge $now.AddHours(-24)})
        $diff = if($recent.Count){$amount-$recent[0].size}else{0}
        $script:usageSamples[$key] = @($recent + [pscustomobject]@{time=$now;size=$amount} | Select-Object -Last 2200)
        $signal = Get-UsageLevel $amount $diff
        if ($signal) { Add-UsageMessage $key $amount $diff $now }
        foreach($line in $list.Items) {
            if (!$script:allowed[$line.Tag] -or $line.Text -ne $key) {continue}
            if ($signal -eq 2) {$line.ForeColor=[Drawing.Color]::Firebrick}
            elseif ($signal -eq 1) {$line.ForeColor=[Drawing.Color]::DarkOrange}
            else {$line.ForeColor=[Drawing.SystemColors]::WindowText}
            $line.ToolTipText = ("{0}: {1:N2} GB · 24h {2:+0;-0;0} MB" -f $key,($amount/1e9),($diff/1e6))
        }
    }
    $script:historySamples = @(Save-SweepHistory -Samples $script:historySamples -AddBytes $grandTotal)
    $delta = Get-SweepGrowthDelta -Samples $script:historySamples -CurrentBytes $grandTotal
    $trendLabel.Text = (Get-SweepText '当前监控合计 {0:N2} GB · 1h {1:+0;-0;0} MB · 24h {2:+0;-0;0} MB · 历史样本 {3} 条（保留 7 天）' 'Monitored total {0:N2} GB · 1h {1:+0;-0;0} MB · 24h {2:+0;-0;0} MB · {3} samples (7d)') -f ($grandTotal/1e9),($delta.Delta1h/1e6),($delta.Delta24h/1e6),$script:historySamples.Count
    $trendChart.Invalidate()
    if ($script:usageChanged) { Update-UsageLog }
}
function Test-SweepRunningProcess([string]$AgentName) {
    $pat = switch -Regex ($AgentName) {
        'WorkBuddy' { 'workbuddy' }
        'Codex' { 'codex' }
        'Antigravity' { 'antigravity' }
        'DeepSeek|deepseek' { 'deepseek' }
        'Claude' { 'claude' }
        'Cursor' { 'cursor' }
        'Windsurf' { 'windsurf' }
        'Code' { '^code$' }
        'Doubao' { 'doubao' }
        default { '' }
    }
    if (!$pat) { return $false }
    try {
        $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $pat }
        return ($null -ne $procs -and @($procs).Count -gt 0)
    } catch { return $false }
}
function Show-CacheReview {
    if (!$roots.Count) { return }
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = Get-SweepText '常规缓存清理复核（默认不勾选）' 'Regular cache cleanup review (none checked)'
    $dlg.StartPosition = 'CenterParent'
    $dlg.ClientSize = New-Object Drawing.Size(920, 520)
    $dlg.Font = $form.Font
    $notice = New-Object System.Windows.Forms.Label
    $notice.Dock = 'Top'
    $notice.Height = 46
    $notice.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 2)
    $notice.Text = Get-SweepText '勾选后点击「移入回收站…」执行安全回收；运行中的应用建议先退出再清缓存。不会永久删除。' 'Check items to move to Recycle Bin. Exit running agents before cleaning their caches.'
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'
    $lv.View = 'Details'
    $lv.CheckBoxes = $true
    $lv.FullRowSelect = $true
    $lv.HideSelection = $false
    [void]$lv.Columns.Add('Agent', 160)
    [void]$lv.Columns.Add((Get-SweepText '大小 (MB)' 'Size (MB)'), 105)
    [void]$lv.Columns.Add((Get-SweepText '状态提示' 'Status'), 140)
    [void]$lv.Columns.Add((Get-SweepText '目录路径' 'Path'), 485)
    $bottom = New-Object System.Windows.Forms.FlowLayoutPanel
    $bottom.Dock = 'Bottom'
    $bottom.Height = 48
    $bottom.Padding = New-Object System.Windows.Forms.Padding(6)
    $selLabel = New-Object System.Windows.Forms.Label
    $selLabel.AutoSize = $true
    $selLabel.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 0)
    $updateSel = {
        $cnt = 0
        $sum = [long]0
        foreach ($it in $lv.CheckedItems) {
            $cnt++
            $sum += [long]$it.Tag.size
        }
        $selLabel.Text = (Get-SweepText '已勾选 {0} 项 · 约 {1:N1} MB' 'Checked {0} · ~{1:N1} MB') -f $cnt, ($sum / 1e6)
    }
    foreach ($r in $roots) {
        if ($r.WatchOnly -or !$script:allowed[$r.Path]) { continue }
        $bytes = if ($script:folderBytes -and $script:folderBytes.ContainsKey($r.Path)) { [long]$script:folderBytes[$r.Path] } else { 0L }
        $running = Test-SweepRunningProcess $r.Agent
        $item = $lv.Items.Add($r.Agent)
        [void]$item.SubItems.Add(('{0:N1}' -f ($bytes / 1e6)))
        [void]$item.SubItems.Add($(if ($running) { Get-SweepText '运行中 · 建议先退' 'Running · close first' } else { Get-SweepText '可复核' 'Ready' }))
        [void]$item.SubItems.Add($r.Path)
        $item.Tag = [pscustomobject]@{ agent = $r.Agent; path = $r.Path; size = $bytes; running = $running }
        if ($running) { $item.ForeColor = [Drawing.Color]::DarkOrange }
    }
    $lv.Add_ItemChecked({ & $updateSel })
    $lv.Add_DoubleClick({
        if ($lv.SelectedItems.Count -eq 1) {
            $p = [string]$lv.SelectedItems[0].Tag.path
            if ([IO.Directory]::Exists($p)) {
                Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('"'+$p+'"')
            }
        }
    })
    $btnOpen = New-Object System.Windows.Forms.Button
    $btnOpen.Text = Get-SweepText '打开位置' 'Open folder'
    $btnOpen.AutoSize = $true
    $btnOpen.Add_Click({
        if ($lv.SelectedItems.Count -eq 1) {
            $p = [string]$lv.SelectedItems[0].Tag.path
            if ([IO.Directory]::Exists($p)) {
                Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('"'+$p+'"')
            }
        }
    })
    $btnTrash = New-Object System.Windows.Forms.Button
    $btnTrash.Text = Get-SweepText '移入回收站…' 'Move to Recycle Bin…'
    $btnTrash.AutoSize = $true
    $btnTrash.Add_Click({
        $picked = @($lv.CheckedItems | ForEach-Object { $_.Tag })
        if (!$picked.Count) { return }
        $runningHits = @($picked | Where-Object { $_.running })
        $totalBytes = 0L
        foreach ($x in $picked) { $totalBytes += [long]$x.size }
        $preview = (@($picked | Select-Object -First 5 | ForEach-Object { $_.path }) -join [Environment]::NewLine)
        if ($picked.Count -gt 5) {
            $preview += [Environment]::NewLine + ((Get-SweepText '… 以及其余 {0} 项' '… and {0} more') -f ($picked.Count - 5))
        }
        $msg = (Get-SweepText '将所选 {0} 个缓存目录（约 {1:N1} MB）移入 Windows 回收站？' 'Move {0} selected cache folders (~{1:N1} MB) to the Windows Recycle Bin?') -f $picked.Count, ($totalBytes / 1e6)
        if ($runningHits.Count) {
            $msg += [Environment]::NewLine + (Get-SweepText '⚠ 其中包含正在运行应用的缓存，建议先退出对应应用。' '⚠ Includes caches for running apps; closing them first is safer.')
        }
        $msg += [Environment]::NewLine + [Environment]::NewLine + $preview
        if ([Windows.Forms.MessageBox]::Show($msg, (Get-SweepText '确认移入回收站' 'Confirm Recycle Bin'), 'OKCancel', 'Warning') -ne 'OK') { return }
        $moved = 0
        $failed = New-Object Collections.Generic.List[string]
        foreach ($x in $picked) {
            try {
                [void](Move-SweepToRecycleBin -Path $x.path)
                $moved++
            } catch {
                $failed.Add("$($x.path): $($_.Exception.Message)")
            }
        }
        $doneMsg = (Get-SweepText '已移入回收站 {0} 项 · 跳过/失败 {1} 项。可从回收站还原。' 'Moved {0} to Recycle Bin · skipped/failed {1}.') -f $moved, $failed.Count
        if ($failed.Count) {
            $doneMsg += [Environment]::NewLine + (($failed | Select-Object -First 3) -join [Environment]::NewLine)
        }
        [void][Windows.Forms.MessageBox]::Show($doneMsg, 'PineJetty')
        $dlg.Close()
        Show-SweepFolders
    })
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = Get-SweepText '关闭' 'Close'
    $btnClose.AutoSize = $true
    $btnClose.Add_Click({ $dlg.Close() })
    $bottom.Controls.Add($btnTrash)
    $bottom.Controls.Add($btnOpen)
    $bottom.Controls.Add($btnClose)
    $bottom.Controls.Add($selLabel)
    $dlg.Controls.Add($lv)
    $dlg.Controls.Add($bottom)
    $dlg.Controls.Add($notice)
    & $updateSel
    try { [void]$dlg.ShowDialog($form) } finally { $dlg.Dispose() }
}
Add-SweepButton (Get-SweepText '常规清理…' 'Clean caches…') { Show-CacheReview }
Add-SweepButton (Get-SweepText '深度复核…' 'Deep review…') { Show-DeepReview }
Add-SweepButton (Get-SweepText '刷新' 'Refresh') { Show-SweepFolders }
function Show-AppPaths {
    $editor = New-Object Windows.Forms.Form
    $editor.Text = Get-SweepText '应用监控路径' 'App paths'
    $editor.Font = $form.Font
    $editor.StartPosition = 'CenterParent'
    $editor.FormBorderStyle = 'FixedDialog'
    $editor.MinimizeBox = $editor.MaximizeBox = $false
    $editor.ClientSize = [Drawing.Size]::new(596,276)
    $prompt = New-Object Windows.Forms.Label
    $prompt.SetBounds(18,14,560,24)
    $prompt.Text = Get-SweepText '选择应用或输入应用名' 'Select an app or type its name'
    $names = New-Object Windows.Forms.ComboBox
    $names.SetBounds(18,40,560,30)
    $names.DropDownStyle = 'DropDown'
    $options = @('JianyingPro','CapCut','WorkBuddy','WorkBuddy AI','Doubao','Codex','Claude','Cursor','DeepSeek Harness','Antigravity','Windsurf','Code') + @($script:appPaths.Keys)
    $options += @($script:commonApps.name)
    $options += @($roots | ForEach-Object { Get-MonitorGroup $_.Agent })
    $customLabel = Get-SweepText '自选目录' 'Custom'
    foreach ($name in ($options | Sort-Object -Unique)) {
        if ($name -eq $customLabel) { continue }
        $display = Get-AppLabel $name
        [void]$names.Items.Add($display)
    }
    $note = New-Object Windows.Forms.Label
    $note.SetBounds(18,82,560,45)
    $note.Text = Get-SweepText '保存后将替换此应用的自动监控路径，仅统计占用。请选择实际数据或缓存目录；剪映也可选择含 User Data 的文件夹。' 'Replaces auto-detected paths. Watch only. Select a data or cache folder or, for Jianying and CapCut, the folder containing User Data.'
    $folder = New-Object Windows.Forms.TextBox
    $folder.SetBounds(18,131,460,30)
    $browse = New-Object Windows.Forms.Button
    $browse.SetBounds(486,128,92,32)
    $browse.Text = Get-SweepText '浏览…' 'Browse…'
    $feedback = New-Object Windows.Forms.Label
    $feedback.SetBounds(18,170,560,42)
    $feedback.ForeColor = [Drawing.Color]::Firebrick
    $reset = New-Object Windows.Forms.Button
    $reset.SetBounds(18,224,170,33)
    $reset.Text = Get-SweepText '恢复默认' 'Restore defaults'
    $savePath = New-Object Windows.Forms.Button
    $savePath.SetBounds(368,224,100,33)
    $savePath.Text = Get-SweepText '保存' 'Save'
    $cancel = New-Object Windows.Forms.Button
    $cancel.SetBounds(478,224,100,33)
    $cancel.Text = Get-SweepText '取消' 'Cancel'
    $cancel.DialogResult = 'Cancel'
    $editor.CancelButton = $cancel
    $editor.AcceptButton = $savePath
    $editor.Controls.AddRange([Windows.Forms.Control[]]@($prompt,$names,$note,$folder,$browse,$feedback,$reset,$savePath,$cancel))
    $names.Add_TextChanged({
        $group = Get-MonitorGroup $names.Text.Trim()
        $folder.Text = [string]$script:appPaths[$group]
        $reset.Enabled = $script:appPaths.ContainsKey($group)
        $feedback.ForeColor = [Drawing.Color]::DimGray
        $feedback.Text = if ($reset.Enabled) { Get-SweepText '已使用自定义路径' 'Using a custom path' } else { Get-SweepText '当前为自动查找' 'Automatic discovery' }
    })
    $selected = if ($list.SelectedItems.Count) { Get-MonitorGroup $list.SelectedItems[0].Text } else { 'JianyingPro' }
    if ($selected -eq $customLabel) { $selected = 'JianyingPro' }
    $names.Text = Get-AppLabel $selected
    $browse.Add_Click({
        $choose = New-Object Windows.Forms.FolderBrowserDialog
        $choose.ShowNewFolderButton = $false
        if ($folder.Text) { $choose.SelectedPath = $folder.Text }
        try { if ($choose.ShowDialog($editor) -eq 'OK') { $folder.Text = $choose.SelectedPath } }
        finally { $choose.Dispose() }
    })
    $commitPath = {
        $group = Get-MonitorGroup $names.Text.Trim()
        $feedback.ForeColor = [Drawing.Color]::Firebrick
        $next = $script:appPaths.Clone()
        if ($this -eq $reset) {
            $next.Remove($group)
        } else {
            if (!$group -or $group.Length -gt 64 -or $group -in '自选目录','Custom' -or $group -match '[:\x00-\x1f]') {
                $feedback.Text = Get-SweepText '请输入有效的应用名。' 'Enter a valid app name.'
                return
            }
            if ($script:stoppedAgents -contains $group) {
                $feedback.Text = Get-SweepText '此应用已停止监控，请先点击「恢复监控」。' 'Use Restore monitoring for this app first.'
                return
            }
            $targetPath = [Environment]::ExpandEnvironmentVariables($folder.Text.Trim().Trim('"'))
            $dirs = @(Get-AppOverrideRoots $group $targetPath)
            if (!$dirs.Count) {
                $feedback.Text = Get-SweepText '请选择可读取的缓存目录。仅含程序文件的安装目录、磁盘根目录、用户主目录和链接不可用。' 'Choose an accessible local folder, not a drive root, home or link.'
                return
            }
            if (Test-AppConflict $group $dirs) {
                $feedback.Text = Get-SweepText '与其他监控路径重叠，请先移除重复项或选更具体的目录。' 'Overlaps another monitor. Remove it or select a different folder.'
                return
            }
            $existing = @($roots | Where-Object { (Get-MonitorGroup $_.Agent) -eq $group })
            if (!$existing.Count -and !(Confirm-PineAddition @{id=$group;folder=$false;extra=@()})) { return }
            $next[$group] = [IO.Path]::GetFullPath($targetPath).TrimEnd('\','/')
        }
        try { Write-AppPaths $script:appPathFile $next }
        catch { $feedback.Text = Get-SweepText '保存失败，请检查目录写入权限。' 'Cannot save. Check write access.'; return }
        $script:appPaths = $next
        foreach ($r in $roots) {
            if ((Get-MonitorGroup $r.Agent) -eq $group) { $script:usageSamples.Remove($r.Agent) }
        }
        $editor.DialogResult = 'OK'
    }
    $reset.Add_Click($commitPath)
    $savePath.Add_Click($commitPath)
    try { if ($editor.ShowDialog($form) -eq 'OK') { Show-SweepFolders } }
    finally { $editor.Dispose() }
}

$script:commonApps = @(Read-CommonApps $PSScriptRoot)
$script:stoppedAgents = @($script:stoppedAgents | ForEach-Object { Get-MonitorGroup $_ } | Select-Object -Unique)
$script:cacheMatch = Get-CachePattern
$script:appPathFile = Join-Path $env:LOCALAPPDATA 'PineJetty\app-paths.json'
try { $script:appPaths = Read-AppPaths $script:appPathFile }
catch { $script:appPaths = @{}; Write-Warning 'Cannot read saved application locations.' }
Add-SweepButton (Get-SweepText '应用路径…' 'App paths…') { Show-AppPaths }
Add-SweepButton (Get-SweepText '添加目录' 'Add folder') {
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.ShowNewFolderButton = $false
    if ($dialog.ShowDialog() -eq 'OK') {
        if ($custom -notcontains $dialog.SelectedPath -and $roots.Path -notcontains $dialog.SelectedPath) {
            $target = Get-PineTarget ([pscustomobject]@{Agent=(Get-SweepText '自选目录' 'Custom');Path=$dialog.SelectedPath})
            if (Confirm-PineAddition $target) {
                $custom.Add($dialog.SelectedPath)
                Show-SweepFolders
            }
        }
    }
    $dialog.Dispose()
}
$editMonitors = New-Object Windows.Forms.Button
$editMonitors.AutoSize = $true
$bar.Controls.Add($editMonitors)
function Set-MonitorEditing([bool]$active) {
    $script:editingMonitors = $active
    $editMonitors.Text = if ($active) { Get-SweepText '完成' 'Done' } else { Get-SweepText '− 编辑' '− Edit' }
    $stopColumn.Width = if ($active) { 36 } else { 0 }
}
Set-MonitorEditing $false
$editMonitors.Add_Click({ Set-MonitorEditing (!$script:editingMonitors) })
$list.Add_MouseClick({
    param($sender, $e)
    if (!$script:editingMonitors -or $e.Button -ne 'Left') { return }
    $hit = $sender.HitTest($e.Location)
    $selected = $hit.Item
    if (!$selected -or $hit.SubItem -ne $selected.SubItems[$stopColumn.Index]) { return }
    $group = Get-MonitorGroup $selected.Text
    $folder = [string]$selected.Tag
    $isFolder = $group -eq (Get-SweepText '自选目录' 'Custom')
    if ($isFolder) {
        [void]$custom.Remove($folder)
        $roots.RemoveAt($selected.Index)
        $list.Items.Remove($selected)
        Update-MonitorRows -Editing
    } else {
        Set-StoppedAgents ($script:stoppedAgents + $group) -Editing
    }
})
Add-SweepButton (Get-SweepText '恢复监控' 'Restore monitoring') {
    if (!$script:stoppedAgents.Count) {
        [void][Windows.Forms.MessageBox]::Show((Get-SweepText '暂无已停止的应用。自选目录请通过“添加目录”恢复。' 'No stopped apps. Use Add folder for custom folders.'), 'PineJetty')
        return
    }
    $menu = New-Object Windows.Forms.ContextMenuStrip
    foreach ($group in $script:stoppedAgents) {
        $option = $menu.Items.Add($group)
        $option.Tag = $group
        $option.Add_Click({
            $restore = $this.Tag
            if (!(Confirm-PineAddition @{id=$restore;folder=$false;extra=@()})) { return }
            Set-StoppedAgents @($script:stoppedAgents | Where-Object { $_ -ne $restore })
        })
    }
    $menu.Show([Windows.Forms.Cursor]::Position)
}
Add-SweepButton (Get-SweepText '打开文件夹' 'Open folder') { Open-SweepFolder }
$list.Add_DoubleClick({ if (!$script:editingMonitors) { Open-SweepFolder } })
# Process small batches to keep the window responsive. Never traverse junctions.
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 40
$timer.Add_Tick({
    if ($script:editingMonitors -or $script:index -ge $list.Items.Count) { return }
    $row = $list.Items[$script:index]
    $scanRoot = $roots[$script:index]
    if ($roots[$script:index].Unavailable -or !$script:allowed[$row.Tag]) {
        if ($roots[$script:index].Unavailable) {
            $row.SubItems[1].Text = Get-SweepText '路径不可用' 'Unavailable'
            $row.ForeColor = [Drawing.Color]::DarkOrange
        }
        $script:index++
        if ($script:index -ge $list.Items.Count) { Update-UsageSignals }
        return
    }
    if ($null -eq $script:pending) {
        $script:pending = [Collections.Generic.Stack[string]]::new()
        $script:pending.Push($row.Tag)
        $script:total = [long]0
        $script:cacheBytes = [long]0
        $script:appPrefix = $row.Tag.LastIndexOf([IO.Path]::DirectorySeparatorChar) + 1
        $script:classifyCache = $scanRoot.AppStorage -or $script:cacheMatch.IsMatch($row.Tag.Substring($script:appPrefix) + '/')
        $script:partial = $false
    }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($script:pending.Count -gt 0 -and $clock.ElapsedMilliseconds -lt 20) {
        $p = $script:pending.Pop()
        if ($scanRoot.Excluded -and $scanRoot.Excluded.ContainsKey($p)) { continue }
        try {
            $attrs = [IO.File]::GetAttributes($p)
            if ($attrs -band [IO.FileAttributes]::ReparsePoint) { $script:partial=$true; continue }
            if ($attrs -band [IO.FileAttributes]::Offline) { $script:partial=$true; continue }
            if ($attrs -band [IO.FileAttributes]::Directory) {
                foreach ($child in [IO.Directory]::EnumerateFileSystemEntries($p)) { $script:pending.Push($child) }
            } else {
                $info = [IO.FileInfo]::new($p)
                $script:total += $info.Length
                if ($script:classifyCache -and $script:cacheMatch.IsMatch($p.Substring($script:appPrefix))) {
                    $script:cacheBytes += $info.Length
                }
            }
        } catch { $script:partial=$true }
    }
    if ($script:pending.Count -eq 0) {
        $value = '{0:N1}' -f ($script:total / 1000000)
        if ($script:partial) { $value += ' *' }
        $row.SubItems[1].Text = $value
        if ($script:classifyCache) {
            $cacheValue = '{0:N1}' -f ($script:cacheBytes / 1000000)
            if ($script:partial) { $cacheValue += ' *' }
            $row.SubItems[$cacheColumn.Index].Text = $cacheValue
        }
        $script:usedByAgent[$row.Text] = [long]$script:usedByAgent[$row.Text] + $script:total
        $script:folderBytes[$row.Tag] = [long]$script:total
        $script:index++
        if ($script:index -ge $list.Items.Count) { Update-UsageSignals }
        $script:pending = $null
    }
})
. (Join-Path $PSScriptRoot 'Workspace.ps1')
. (Join-Path $PSScriptRoot 'UsageLog.ps1')
Initialize-UsageLog
Show-SweepFolders
$timer.Start()
$storageRefresh = New-Object System.Windows.Forms.Timer
$storageRefresh.Interval = 600000
$storageRefresh.Add_Tick({ if(!$script:editingMonitors -and $script:index -ge $list.Items.Count){ Show-SweepFolders } })
$storageRefresh.Start()
[Windows.Forms.Application]::Run($form)
$storageRefresh.Dispose()
$timer.Dispose()
$form.Dispose()
} finally {
    $guard.ReleaseMutex()
    $guard.Dispose()
}
