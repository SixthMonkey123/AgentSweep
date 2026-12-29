# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# Windows PowerShell 5.1, STA. Read-only cache preview.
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
$form.Icon = New-Object Drawing.Icon((Join-Path $PSScriptRoot 'PineJetty.ico'))
$sweepVersion = '1.2.0'
 . (Join-Path $PSScriptRoot 'Registration.ps1')
if (!(Test-PineRegistration) -and !(Show-PineRegistration)) { exit 0 }
$form.Text = (Get-SweepText '青松坞 ' '') + "PineJetty $sweepVersion · " + (Get-SweepText 'Windows 只读预览' 'Windows read-only preview')
$form.ClientSize = New-Object System.Drawing.Size(930,530)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI',10)
$bar = New-Object System.Windows.Forms.FlowLayoutPanel
$bar.Dock = 'Top'
$bar.Height = 52
$bar.Padding = New-Object System.Windows.Forms.Padding(6)
$list = New-Object System.Windows.Forms.ListView
$list.Dock = 'Fill'
$list.View = 'Details'
$list.FullRowSelect = $true
$list.MultiSelect = $false
$list.HideSelection = $false
[void]$list.Columns.Add('Agent',180)
[void]$list.Columns.Add((Get-SweepText '大小 (MB)' 'Size (MB)'),135)
[void]$list.Columns.Add((Get-SweepText '双击打开文件夹' 'Double-click to open folder'),590)
$form.Controls.Add($list)
$form.Controls.Add($bar)
$custom = [Collections.Generic.List[string]]::new()
$roots = [Collections.Generic.List[object]]::new()
function Add-SweepRoot([string]$AgentName,[string]$FolderPath) {
    if (![IO.Directory]::Exists($FolderPath)) { return }
    $full = [IO.Path]::GetFullPath($FolderPath)
    if ($roots.Path -contains $full) { return }
    $roots.Add([pscustomobject]@{Agent=$AgentName;Path=$full})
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
function Show-SweepFolders {
    $list.Items.Clear()
    $roots.Clear()
    foreach ($product in 'WorkBuddy','WorkBuddy AI','Doubao','Codex','Antigravity','Antigravity IDE','@deepseek-ai\dsh-desktop','DeepSeek Harness') {
        foreach ($base in $env:APPDATA,$env:LOCALAPPDATA) {
            foreach ($kind in 'Cache','GPUCache','Code Cache','CachedData','logs','GraphiteDawnCache') {
                Add-SweepRoot $product (Join-Path $base "$product\$kind")
            }
        }
    }
    foreach ($product in '.workbuddy','.workbuddy-ai','.codex','.gemini\antigravity') {
        foreach ($kind in 'cache','logs','log') {Add-SweepRoot $product (Join-Path $env:USERPROFILE "$product\$kind")}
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
        $codex = Join-Path $base 'Codex'
        if (Test-SweepDirectory $codex) { Add-SweepBrowserCaches 'Codex' (Join-Path $codex 'Default') }
    }
    foreach ($dir in $custom) {Add-SweepRoot (Get-SweepText '自选目录' 'Custom') $dir}
    foreach ($r in $roots) {
        $entry = $list.Items.Add($r.Agent)
        [void]$entry.SubItems.Add('…')
        [void]$entry.SubItems.Add($r.Path)
        $entry.Tag = $r.Path
    }
    $script:usedByAgent = @{}
    $script:index = 0
    $script:pending = $null
}
function Open-SweepFolder {
    if ($list.SelectedItems.Count -ne 1) {return}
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
$script:usageSamples=@{}
$list.ShowItemToolTips=$true
function Get-UsageLevel([long]$size,[long]$delta) {
    if($size -ge 5000000000L){return 2}
    if($size -ge 3000000000L -or $delta -ge 500000000L){return 1}
    return 0
}
function Update-UsageSignals {
    $now=[datetime]::UtcNow
    foreach($key in $script:usedByAgent.Keys) {
        $amount=$script:usedByAgent[$key]
        $recent=@($script:usageSamples[$key] | Where-Object {$_ -and $_.time -ge $now.AddHours(-24)})
        $diff=if($recent.Count){$amount-$recent[0].size}else{0}
        $script:usageSamples[$key]=@($recent + [pscustomobject]@{time=$now;size=$amount} | Select-Object -Last 2200)
        $signal=Get-UsageLevel $amount $diff
        foreach($line in $list.Items) {
            if ($line.Text -ne $key) {continue}
            if ($signal -eq 2) {$line.ForeColor=[Drawing.Color]::Firebrick}
            elseif ($signal -eq 1) {$line.ForeColor=[Drawing.Color]::DarkOrange}
            $line.ToolTipText=("{0}: {1:N2} GB · 24h {2:+0;-0;0} MB" -f $key,($amount/1e9),($diff/1e6))
        }
    }
}
Add-SweepButton (Get-SweepText '深度复核' 'Deep review') { Show-DeepReview }
Add-SweepButton (Get-SweepText '刷新' 'Refresh') { Show-SweepFolders }
Add-SweepButton (Get-SweepText '添加目录' 'Add folder') {
    $dialog=New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.ShowNewFolderButton = $false
    if ($dialog.ShowDialog() -eq 'OK') {
        $custom.Add($dialog.SelectedPath)
        Show-SweepFolders
    }
    $dialog.Dispose()
}
Add-SweepButton (Get-SweepText '打开文件夹' 'Open folder') {Open-SweepFolder}
$list.Add_DoubleClick({Open-SweepFolder})
# Process small batches to keep the window responsive. Never traverse junctions.
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 40
$timer.Add_Tick({
    if ($script:index -ge $list.Items.Count) {return}
    $row = $list.Items[$script:index]
    if ($null -eq $script:pending) {
        $script:pending = [Collections.Generic.Stack[string]]::new()
        $script:pending.Push($row.Tag)
        $script:total = [long]0
        $script:partial = $false
    }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($script:pending.Count -gt 0 -and $clock.ElapsedMilliseconds -lt 20) {
        $p = $script:pending.Pop()
        try {
            $attrs = [IO.File]::GetAttributes($p)
            if ($attrs -band [IO.FileAttributes]::ReparsePoint) { $script:partial=$true; continue }
            if ($attrs -band [IO.FileAttributes]::Directory) {
                foreach ($child in [IO.Directory]::EnumerateFileSystemEntries($p)) { $script:pending.Push($child) }
            } else { $script:total += [IO.FileInfo]::new($p).Length }
        } catch { $script:partial=$true }
    }
    if ($script:pending.Count -eq 0) {
        $value = '{0:N1}' -f ($script:total / 1000000)
        if ($script:partial) {$value += ' *'}
        $row.SubItems[1].Text = $value
        $script:usedByAgent[$row.Text]=[long]$script:usedByAgent[$row.Text]+$script:total
        $script:index++
        if ($script:index -ge $list.Items.Count) { Update-UsageSignals }
        $script:pending=$null
    }
})
. (Join-Path $PSScriptRoot 'Workspace.ps1')
Show-SweepFolders
$timer.Start()
$storageRefresh=New-Object System.Windows.Forms.Timer
$storageRefresh.Interval=600000
$storageRefresh.Add_Tick({ if($script:index -ge $list.Items.Count){Show-SweepFolders} })
$storageRefresh.Start()
[Windows.Forms.Application]::Run($form)
$storageRefresh.Dispose()
$timer.Dispose()
$form.Dispose()
} finally {
    $guard.ReleaseMutex()
    $guard.Dispose()
}
