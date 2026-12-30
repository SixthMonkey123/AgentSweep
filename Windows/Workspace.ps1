# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# PineJetty native task, disk management, deep review, and Agent review panels. Windows PowerShell 5.1
$engine = Join-Path $PSScriptRoot 'agentsweep-core.exe'
$tabs = New-Object Windows.Forms.TabControl
$tabs.Dock = 'Fill'
$form.Controls.Add($tabs)
$cache = $tabs.TabPages.Add((Get-SweepText '缓存监控' 'Storage'))
$cache.Controls.Add($list)
$cache.Controls.Add($trendPanel)
$cache.Controls.Add($bar)
$board = $tabs.TabPages.Add((Get-SweepText '任务看板' 'Tasks'))
$files = $tabs.TabPages.Add((Get-SweepText '磁盘管理' 'Disk Management'))
$form.MinimumSize = New-Object Drawing.Size(1020,640)
$form.ClientSize = New-Object Drawing.Size(1160,720)
function New-SweepTable($parent,$headings,$widths,[switch]$CheckBoxes) {
    $table=New-Object Windows.Forms.ListView
    $table.View='Details'
    $table.Dock='Fill'
    $table.FullRowSelect=$true
    $table.HideSelection=$false
    $table.MultiSelect=[bool]$CheckBoxes
    $table.CheckBoxes=[bool]$CheckBoxes
    foreach($h in $headings) {[void]$table.Columns.Add($h,$widths[$table.Columns.Count])}
    $parent.Controls.Add($table)
    return $table
}
function New-SweepBar($parent,$height) {
    $panel=New-Object Windows.Forms.FlowLayoutPanel
    $panel.Dock='Top'
    $panel.Height=$height
    $panel.AutoScroll=$true
    $panel.Padding=6
    $parent.Controls.Add($panel)
    return $panel
}
function New-SweepAction($panel,$title,$action) {
    $b=New-Object Windows.Forms.Button
    $b.Text=$title
    $b.AutoSize=$true
    $b.Add_Click($action)
    $panel.Controls.Add($b)
    return $b
}
$aboutTitle = Get-SweepText '关于与许可' 'About and license'
function Show-SweepAbout {
    if (!$form.Enabled) {return}
    $about = New-Object Windows.Forms.Form
    try {
        $about.Text = "$aboutTitle · PineJetty $sweepVersion"
        $about.Font = $form.Font
        $about.Icon = $form.Icon
        $about.StartPosition = 'CenterParent'
        $about.ClientSize = New-Object Drawing.Size(780,530)
        $about.MinimumSize = New-Object Drawing.Size(600,420)
        $pages = New-Object Windows.Forms.TabControl
        $pages.Dock = 'Fill'
        $about.Controls.Add($pages)
        $header = New-SweepBar $about 125
        $header.AutoSize = $true
        $summaryLabel = New-Object Windows.Forms.Label
        $summaryLabel.AutoSize = $true
        $summaryLabel.Text = @(
            ("PineJetty $sweepVersion · " + (Get-SweepText '维护与发布' 'Maintained and published by') + ' SixthMonkey123')
            'Copyright (c) 2026 AgentSweep contributors'
            (Get-SweepText 'macOS 与 Windows 核心功能对等：缓存监控（7天历史与回收站清理）、任务看板、9 模式磁盘管理、4 维筛选与通用 Agent 复核。' 'macOS & Windows feature parity: storage history & Recycle Bin cleanup, task board, 9-mode disk manager, 4-way filters, and Agent review.')
            (Get-SweepText '仅个人非商用免费；任何商用、企业内部使用或转售须先付费授权。' 'Free for personal noncommercial use only. Commercial, enterprise, or resale use requires a paid license.')
        ) -join [Environment]::NewLine
        $header.Controls.Add($summaryLabel)
        $header.SetFlowBreak($summaryLabel,$true)
        $sourceLink = New-Object Windows.Forms.LinkLabel
        $sourceLink.AutoSize = $true
        $sourceLink.Text = (Get-SweepText '对应源代码' 'Corresponding source') + " · GitHub / SixthMonkey123 / PineJetty / v$sweepVersion"
        $sourceLink.Add_LinkClicked({ Start-Process -FilePath "https://github.com/SixthMonkey123/PineJetty/tree/v$sweepVersion" })
        $header.Controls.Add($sourceLink)
        foreach ($name in 'LICENSE','NOTICE.md','LICENSES.txt','RustNotices.txt','LicenseNotices.txt','LLVM-LICENSE.txt') {
            $path = Join-Path $PSScriptRoot $name
            if ($name -eq 'LLVM-LICENSE.txt' -and ![IO.File]::Exists($path)) {continue}
            $page = $pages.TabPages.Add($name)
            $reader = New-Object Windows.Forms.RichTextBox
            $reader.Dock = 'Fill'
            $reader.ReadOnly = $true
            $reader.MaxLength = [int]::MaxValue
            $reader.DetectUrls = $false
            try { $reader.Text = [IO.File]::ReadAllText($path) }
            catch { $reader.Text = Get-SweepText '未能读取文件，请重新完整解压发行包。' 'Could not open this file. Extract the complete release archive again.' }
            $page.Controls.Add($reader)
        }
        [void]$about.ShowDialog($form)
    } finally { $about.Dispose() }
}
Add-SweepButton $aboutTitle {Show-SweepAbout}
Add-SweepButton (Get-SweepText '许可与授权' 'License') { if (Show-PineRegistration) { Show-SweepFolders } }
function Invoke-SweepCore([string[]]$argv) {
    $p=New-Object Diagnostics.Process
    $p.StartInfo.FileName=$engine
    # Escape CRT arguments without a shell, including drive roots and quotes.
    $p.StartInfo.Arguments=(($argv | ForEach-Object { '"'+(($_ -replace '(\\*)"','$1$1\"') -replace '(\\+)$','$1$1')+'"' }) -join ' ')
    $p.StartInfo.CreateNoWindow=$true
    $p.StartInfo.UseShellExecute=$false
    $p.StartInfo.RedirectStandardOutput=$true
    $p.StartInfo.StandardOutputEncoding=[Text.Encoding]::UTF8
    [void]$p.Start()
    return @{process=$p;output=$p.StandardOutput.ReadToEndAsync()}
}
function Invoke-SweepCoreSync([string[]]$argv,[int]$TimeoutMs=20000) {
    $job=Invoke-SweepCore $argv
    try {
        if(!$job.process.WaitForExit($TimeoutMs)){
            try{$job.process.Kill()}catch{}
            throw 'Core helper timed out.'
        }
        $raw=$job.output.GetAwaiter().GetResult()
        if([string]::IsNullOrWhiteSpace($raw)){return $null}
        return ($raw | ConvertFrom-Json -ErrorAction Stop)
    } finally {
        $job.process.Dispose()
    }
}
$taskList=New-SweepTable $board @('Agent',(Get-SweepText '任务 / 标题' 'Task / Title'),(Get-SweepText '状态' 'Status'),(Get-SweepText '更新时间' 'Updated'),(Get-SweepText '依据' 'Signal'),(Get-SweepText '工作目录' 'Workspace')) @(115,210,120,145,155,380)
$buttons=New-SweepBar $board 154
$hint=New-Object Windows.Forms.Label
$hint.AutoSize=$true
$hint.Text=Get-SweepText '点击应用名接入，Codex 须审核 Hooks。关闭窗口后从托盘退出。' 'Click an agent to connect. Review hooks in Codex. Quit from tray.'
$buttons.Controls.Add($hint)
$buttons.SetFlowBreak($hint,$true)
$tray=New-Object Windows.Forms.NotifyIcon
$tray.Icon=$form.Icon
$tray.Text="PineJetty $sweepVersion"
$tray.Visible=$true
$tray.ContextMenuStrip=New-Object Windows.Forms.ContextMenuStrip
function Show-SweepWindow {$form.Show();$form.WindowState='Normal';$form.Activate()}
$tray.Add_DoubleClick({Show-SweepWindow})
$tray.Add_BalloonTipClicked({$filterBox.SelectedIndex=0;$tabs.SelectedTab=$board; Show-SweepWindow})
[void]$tray.ContextMenuStrip.Items.Add((Get-SweepText '打开' 'Show'),$null,{Show-SweepWindow})
[void]$tray.ContextMenuStrip.Items.Add($aboutTitle,$null,{Show-SweepWindow; Show-SweepAbout})
[void]$tray.ContextMenuStrip.Items.Add((Get-SweepText '退出' 'Quit'),$null,{$script:quitting=$true;$form.Close()})
$form.Add_FormClosing({
    if (!$script:quitting -and $_.CloseReason -eq 'UserClosing') {$_.Cancel=$true;$form.Hide()}
})
$actionMap=@{}
$states=@{running='执行中';waiting='需要你处理';checking='权限检查中';verify='授权结果未知';ended='本轮结束';failed='执行失败';interrupted='已中断';unknown='状态未知'}
function Request-SweepBoard([string]$command='board',[string]$agent='') {
    if ($script:boardJob) {return}
    $script:boardJob=Invoke-SweepCore @($command,$agent)
    $script:refreshOnly=$command -eq 'board'
    $buttons.Enabled=$false
}
foreach($source in 'Codex','WorkBuddy','WorkBuddyAI','Antigravity','DeepSeek') {
    $btn = New-SweepAction $buttons $source {
        $src=$this.Tag
        if ($script:agents -contains $src) { Request-SweepBoard 'disable' $src;return }
        $note=Get-SweepText '合并用户任务回调。请审核后重启会话，卸载或移动前先关闭接入。' 'Merge user hooks. Review and restart sessions. Disconnect before moving or uninstalling.'
        if ($src -eq 'Codex') {$note+=Get-SweepText '同时从近期本地会话核对轮次起止。' ' Also check recent local session boundaries.'}
        if ($src -eq 'DeepSeek') {$note=Get-SweepText '只读检查近一天的会话日志以提取任务状态。' 'Read recent local session logs for task status.'}
        if ([Windows.Forms.MessageBox]::Show($note,$src,'OKCancel') -eq 'OK') {Request-SweepBoard 'enable' $src}
    }
    $actionMap[$source]=$btn
    $actionMap[$source].Tag=$source
}
$buttons.SetFlowBreak($actionMap['DeepSeek'],$true)
[void](New-SweepAction $buttons (Get-SweepText '刷新' 'Refresh') {Request-SweepBoard})
[void](New-SweepAction $buttons (Get-SweepText '打开工作目录' 'Open folder') {
    if($taskList.SelectedItems.Count){Open-SweepPath $taskList.SelectedItems[0].Tag.cwd}
})
[void](New-SweepAction $buttons (Get-SweepText '写入记录' 'Writes') {
    if (!$taskList.SelectedItems.Count){return}
    $writes=$taskList.SelectedItems[0].Tag.outputs
    if (!$writes.Count){[void][Windows.Forms.MessageBox]::Show((Get-SweepText '暂无写入路径' 'No recorded writes'));return}
    $menu=New-Object Windows.Forms.ContextMenuStrip
    foreach($path in $writes){
        $entry=$menu.Items.Add([IO.Path]::GetFileName($path))
        $entry.Tag=$path
        $entry.ToolTipText=$path
        $entry.Add_Click({Open-SweepPath $this.Tag})
    }
    $menu.Show([Windows.Forms.Cursor]::Position)
})
[void](New-SweepAction $buttons (Get-SweepText '同期文件' 'Related files') {
    if(!$taskList.SelectedItems.Count -or $script:scanJob){return}
    $t=$taskList.SelectedItems[0].Tag
    if(!$t.cwd){return}
    if([Windows.Forms.MessageBox]::Show($t.cwd,(Get-SweepText '按时间查找，可能包含其他任务的文件' 'Search by time, may include unrelated files'),'OKCancel') -ne 'OK'){return}
    $rootsBox.Items.Clear();[void]$rootsBox.Items.Add($t.cwd);$rootsBox.SelectedIndex=0
    $tabs.SelectedTab=$files
    $searchBox.Text=''
    Select-SweepMode 5
    $script:from=$t.start
    $script:until=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    if($t.status -in 'ended','failed','interrupted'){$script:until=$t.time+2}
    Start-SweepSearch
})
[void](New-SweepAction $buttons (Get-SweepText '移出已结束或未知项' 'Dismiss inactive') {
    if($taskList.SelectedItems.Count){
        $t=$taskList.SelectedItems[0].Tag
        if($t.status -in 'ended','failed','interrupted','unknown'){Request-SweepBoard 'dismiss' $t.key}
    }
})
[void](New-SweepAction $buttons (Get-SweepText '退出助手' 'Quit') {$script:quitting=$true;$form.Close()})
$filterBox=New-Object Windows.Forms.ComboBox
$filterBox.DropDownStyle='DropDownList'
$filterBox.Width=164
$filterBox.Items.AddRange([object[]]@((Get-SweepText '全部' 'All'),(Get-SweepText '需要你处理' 'Needs you'),(Get-SweepText '执行中' 'Active'),(Get-SweepText '待核实' 'Unconfirmed'),(Get-SweepText '已结束' 'Closed')))
$filterBox.SelectedIndex=0
$filterBox.Add_SelectedIndexChanged({Request-SweepBoard})
$buttons.Controls.Add($filterBox)
function Get-SweepTaskTitle($task) {
    if ($null -ne $task.PSObject.Properties['title'] -and ![string]::IsNullOrWhiteSpace([string]$task.title)) {
        return [string]$task.title
    }
    if (![string]::IsNullOrWhiteSpace([string]$task.cwd)) {
        try {
            $leaf = [IO.Path]::GetFileName(([string]$task.cwd).TrimEnd('\', '/'))
            if ($leaf) { return $leaf }
        } catch { }
    }
    return [string]$task.source
}
function Update-SweepBoard($reply) {
    $script:agents=@($reply.enabled)
    $script:writePaths=@($reply.tasks | ForEach-Object { $_.outputs })
    foreach($src in $actionMap.Keys){
        $actionMap[$src].Text=$(if($script:agents -contains $src){'✓ '}else{'+ '})+$src
    }
    $counts=@(0,0,0,0,0)
    $pending=@()
    $current=@{}
    $selected=if($taskList.SelectedItems.Count){$taskList.SelectedItems[0].Tag.key}
    $taskList.BeginUpdate()
    $taskList.Items.Clear()
    foreach($t in $reply.tasks){
        $title = Get-SweepTaskTitle $t
        $state = Get-SweepText $states[$t.status] $t.status
        $group = switch ($t.status) {
            'waiting' {1}
            'running' {2}
            'checking' {2}
            'verify' {3}
            'unknown' {3}
            default {4}
        }
        $counts[$group]++
        $id="$($t.key):$($t.turn):$($t.start):$($t.status):$($t.time)"
        $current[$id]=$true
        $age=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()-$t.time
        if($script:refreshOnly -and $null -ne $script:lastTasks -and !$script:lastTasks[$id] -and
            $t.status -in 'waiting','ended','interrupted','failed' -and $age -ge 0 -and $age -lt 60){
            $pending+="$($t.source) · $title · $state"
        }
        if($filterBox.SelectedIndex -gt 0 -and $group -ne $filterBox.SelectedIndex){continue}
        $signal=switch ([string]$t.evidence) {
            'session' {Get-SweepText '本地记录' 'Local log'}
            'stale' {Get-SweepText '30 分钟无更新' 'No update for 30 min'}
            '' {Get-SweepText '旧版记录' 'Legacy'}
            default {"Hook · $($t.evidence)"}
        }
        $row=$taskList.Items.Add($t.source)
        $row.Tag=$t
        $row.UseItemStyleForSubItems=$false
        [void]$row.SubItems.Add($title)
        $cell=$row.SubItems.Add($state)
        $cell.ForeColor=switch ($group) {
            1 {[Drawing.Color]::DarkOrange}
            2 {[Drawing.Color]::RoyalBlue}
            3 {[Drawing.Color]::DimGray}
            default {if($t.status -eq 'ended'){[Drawing.Color]::Teal}else{[Drawing.Color]::Firebrick}}
        }
        [void]$row.SubItems.Add([DateTimeOffset]::FromUnixTimeSeconds($t.time).LocalDateTime.ToString('MM-dd HH:mm:ss'))
        [void]$row.SubItems.Add($signal)
        [void]$row.SubItems.Add($t.cwd)
        if($t.key -eq $selected){$row.Selected=$true}
    }
    $taskList.EndUpdate()
    $hint.Text=(1..4 | ForEach-Object {"$($filterBox.Items[$_]) $($counts[$_])"}) -join '     '
    if($reply.skipped){$hint.Text+="  ⚠ $($reply.skipped)"}
    if($pending.Count){$tray.ShowBalloonTip(6000,'PineJetty',(($pending | Select-Object -First 3) -join ' / '),'Info')}
    $script:lastTasks=$current
}

function Open-SweepPath([string]$target) {
    if ($target -notmatch '^[A-Za-z]:\\' -or $target.Contains('"')) {return}
    $explorer=Join-Path $env:WINDIR 'explorer.exe'
    if([IO.Directory]::Exists($target)){Start-Process -FilePath $explorer -ArgumentList ('"'+$target+'"')}
    elseif([IO.File]::Exists($target)){Start-Process -FilePath $explorer -ArgumentList ('/select,"'+$target+'"')}
}

# --- Disk Management (9 modes, 4-way filters, multi-select Recycle Bin cleanup) ---
$script:modeDefs = @(
    [pscustomobject]@{ id = 0; zh = '名称与路径'; en = 'Path' },
    [pscustomobject]@{ id = 1; zh = '完全重复'; en = 'Exact copies' },
    [pscustomobject]@{ id = 7; zh = '相似重复'; en = 'Similar copies' },
    [pscustomobject]@{ id = 2; zh = '相似图片'; en = 'Similar images' },
    [pscustomobject]@{ id = 3; zh = '文档版本'; en = 'Documents' },
    [pscustomobject]@{ id = 4; zh = '相似视频'; en = 'Similar videos' },
    [pscustomobject]@{ id = 6; zh = '过程缓存'; en = 'Process cache' },
    [pscustomobject]@{ id = 8; zh = '长期未用'; en = 'Stale unopened' },
    [pscustomobject]@{ id = 5; zh = '同期文件'; en = 'By task time' }
)
$script:allRows = @()
$script:checkedPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$script:aiVerdicts = @{}
$script:suppressCheck = $false
$script:from = 0L
$script:until = 0L

$fileList = New-SweepTable $files @('#',(Get-SweepText '文件名' 'File'),'MB',(Get-SweepText '建议 / 复核' 'Advice / Review'),(Get-SweepText '比对 / 修改时间' 'Detail / Modified'),(Get-SweepText '路径' 'Path')) @(62,210,80,195,185,400) -CheckBoxes
$fileList.Add_DoubleClick({ if ($fileList.SelectedItems.Count -ge 1) { Open-SweepPath ([string]$fileList.SelectedItems[0].Tag.path) } })
$fileList.Add_ItemChecked({
    param($sender, $e)
    if ($script:suppressCheck -or $null -eq $e.Item -or $null -eq $e.Item.Tag) { return }
    $p = Get-SweepNormalizedPath ([string]$e.Item.Tag.path)
    if ($e.Item.Checked) { [void]$script:checkedPaths.Add($p) }
    else { [void]$script:checkedPaths.Remove($p) }
    Update-SweepSelectionSummary
    if ($onlySelectedBox.Checked) { Render-SweepFileRows }
})

$tools = New-SweepBar $files 215
$scopeLabel = New-Object Windows.Forms.Label
$scopeLabel.AutoSize = $true
$scopeLabel.Padding = New-Object Windows.Forms.Padding(2, 5, 2, 0)
$scopeLabel.Text = Get-SweepText '范围:' 'Scope:'
$tools.Controls.Add($scopeLabel)

$rootsBox = New-Object Windows.Forms.ComboBox
$rootsBox.DropDownStyle = 'DropDownList'
$rootsBox.Width = 360
$tools.Controls.Add($rootsBox)
if ($env:USERPROFILE -and [IO.Directory]::Exists($env:USERPROFILE)) {
    [void]$rootsBox.Items.Add($env:USERPROFILE)
    $rootsBox.SelectedIndex = 0
}
try {
    foreach ($drv in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | Where-Object { $_.Root })) {
        $drvRoot = [string]$drv.Root
        if ($drvRoot -and !$rootsBox.Items.Contains($drvRoot)) {
            [void]$rootsBox.Items.Add($drvRoot)
        }
    }
} catch { }
[void](New-SweepAction $tools (Get-SweepText '添加目录' 'Add folder') {
    $pick=New-Object Windows.Forms.FolderBrowserDialog
    $pick.ShowNewFolderButton=$false
    if($pick.ShowDialog() -eq 'OK' -and !$rootsBox.Items.Contains($pick.SelectedPath)){
        [void]$rootsBox.Items.Add($pick.SelectedPath)
        $rootsBox.SelectedItem=$pick.SelectedPath
    }
    $pick.Dispose()
})
[void](New-SweepAction $tools (Get-SweepText '移除' 'Remove') {
    if($rootsBox.SelectedIndex -ge 0){$rootsBox.Items.RemoveAt($rootsBox.SelectedIndex)}
    if($rootsBox.Items.Count){$rootsBox.SelectedIndex=0}
})
$btnDefaultScope = New-SweepAction $tools (Get-SweepText '用户目录' 'Home') {
    if ($env:USERPROFILE -and [IO.Directory]::Exists($env:USERPROFILE)) {
        if (!$rootsBox.Items.Contains($env:USERPROFILE)) { [void]$rootsBox.Items.Add($env:USERPROFILE) }
        $rootsBox.SelectedItem = $env:USERPROFILE
    }
}
$tools.SetFlowBreak($btnDefaultScope,$true)

$modeBox = New-Object Windows.Forms.ComboBox
$modeBox.DropDownStyle = 'DropDownList'
$modeBox.Width = 148
foreach ($md in $script:modeDefs) {
    [void]$modeBox.Items.Add($(if ($zh) { $md.zh } else { $md.en }))
}
$modeBox.SelectedIndex = 0
$tools.Controls.Add($modeBox)

function Get-SweepCurrentMode {
    $idx = $modeBox.SelectedIndex
    if ($idx -lt 0 -or $idx -ge $script:modeDefs.Count) { return 0 }
    return [int]$script:modeDefs[$idx].id
}
function Select-SweepMode([int]$ModeId) {
    for ($i = 0; $i -lt $script:modeDefs.Count; $i++) {
        if ([int]$script:modeDefs[$i].id -eq $ModeId) {
            $modeBox.SelectedIndex = $i
            return
        }
    }
}

$searchBox = New-Object Windows.Forms.TextBox
$searchBox.Width = 210
$tools.Controls.Add($searchBox)

$daysLabel = New-Object Windows.Forms.Label
$daysLabel.AutoSize = $true
$daysLabel.Padding = New-Object Windows.Forms.Padding(4, 5, 0, 0)
$daysLabel.Text = Get-SweepText '未用天数:' 'Days:'
$tools.Controls.Add($daysLabel)
$staleDays = New-Object Windows.Forms.NumericUpDown
$staleDays.Minimum = 1
$staleDays.Maximum = 3650
$staleDays.Value = 45
$staleDays.Width = 58
$tools.Controls.Add($staleDays)

$minMbLabel = New-Object Windows.Forms.Label
$minMbLabel.AutoSize = $true
$minMbLabel.Padding = New-Object Windows.Forms.Padding(4, 5, 0, 0)
$minMbLabel.Text = Get-SweepText '最小MB:' 'Min MB:'
$tools.Controls.Add($minMbLabel)
$staleMinMb = New-Object Windows.Forms.NumericUpDown
$staleMinMb.Minimum = 1
$staleMinMb.Maximum = 100000
$staleMinMb.Value = 10
$staleMinMb.Width = 62
$tools.Controls.Add($staleMinMb)

function Update-SweepModeControls {
    $isStale = ((Get-SweepCurrentMode) -eq 8)
    $daysLabel.Visible = $isStale
    $staleDays.Visible = $isStale
    $minMbLabel.Visible = $isStale
    $staleMinMb.Visible = $isStale
}

$btnSearch = New-SweepAction $tools (Get-SweepText '开始查找' 'Search') { Start-SweepSearch }
$stopSearch = New-SweepAction $tools (Get-SweepText '停止' 'Stop') {
    if ($script:scanJob -and !$script:scanJob.process.HasExited) { $script:scanJob.process.Kill() }
}
$tools.SetFlowBreak($stopSearch,$true)

# 4-dimensional composable filter bar
$onlySelectedBox = New-Object Windows.Forms.CheckBox
$onlySelectedBox.Text = Get-SweepText '仅看已选' 'Checked only'
$onlySelectedBox.AutoSize = $true
$onlySelectedBox.Add_CheckedChanged({ Render-SweepFileRows })
$tools.Controls.Add($onlySelectedBox)

$tierFilterBox = New-Object Windows.Forms.ComboBox
$tierFilterBox.DropDownStyle = 'DropDownList'
$tierFilterBox.Width = 128
$script:tierKeys = @('all','safe','caution','keep')
if ($zh) { $tierFilterBox.Items.AddRange([object[]]@('建议: 全部','建议可删','需复核','建议保留')) }
else { $tierFilterBox.Items.AddRange([object[]]@('Tier: All','Safe delete','Needs review','Keep')) }
$tierFilterBox.SelectedIndex = 0
$tierFilterBox.Add_SelectedIndexChanged({ Render-SweepFileRows })
$tools.Controls.Add($tierFilterBox)

$catFilterBox = New-Object Windows.Forms.ComboBox
$catFilterBox.DropDownStyle = 'DropDownList'
$catFilterBox.Width = 128
$script:catKeys = @('all','doc','image','video','audio','archive','code','logCache','folder','other')
if ($zh) { $catFilterBox.Items.AddRange([object[]]@('类别: 全部','文档','图片','视频','音频','压缩包','代码/数据','过程/日志缓存','目录','其他')) }
else { $catFilterBox.Items.AddRange([object[]]@('Category: All','Documents','Images','Videos','Audio','Archives','Code/Data','Process/Logs','Folders','Other')) }
$catFilterBox.SelectedIndex = 0
$catFilterBox.Add_SelectedIndexChanged({ Render-SweepFileRows })
$tools.Controls.Add($catFilterBox)

$extFilterBox = New-Object Windows.Forms.ComboBox
$extFilterBox.DropDownStyle = 'DropDownList'
$extFilterBox.Width = 112
[void]$extFilterBox.Items.Add((Get-SweepText '后缀: 全部' 'Ext: All'))
$extFilterBox.SelectedIndex = 0
$extFilterBox.Add_SelectedIndexChanged({ Render-SweepFileRows })
$tools.Controls.Add($extFilterBox)

$btnResetFilter = New-SweepAction $tools (Get-SweepText '重置筛选' 'Reset filters') {
    $onlySelectedBox.Checked = $false
    $tierFilterBox.SelectedIndex = 0
    $catFilterBox.SelectedIndex = 0
    $extFilterBox.SelectedIndex = 0
    Render-SweepFileRows
}
$tools.SetFlowBreak($btnResetFilter,$true)

# Multi-select & safe cleanup action bar
[void](New-SweepAction $tools (Get-SweepText '全选可见' 'Check visible') {
    $script:suppressCheck = $true
    try {
        foreach ($lvItem in $fileList.Items) {
            $lvItem.Checked = $true
            [void]$script:checkedPaths.Add((Get-SweepNormalizedPath ([string]$lvItem.Tag.path)))
        }
    } finally { $script:suppressCheck = $false }
    Update-SweepSelectionSummary
})
[void](New-SweepAction $tools (Get-SweepText '选建议可删' 'Check safe') {
    $script:suppressCheck = $true
    try {
        foreach ($lvItem in $fileList.Items) {
            $eff = Get-SweepEffectiveTier -Row $lvItem.Tag -AIVerdicts $script:aiVerdicts
            if ($eff -eq 'safe') {
                $lvItem.Checked = $true
                [void]$script:checkedPaths.Add((Get-SweepNormalizedPath ([string]$lvItem.Tag.path)))
            }
        }
    } finally { $script:suppressCheck = $false }
    Update-SweepSelectionSummary
})
[void](New-SweepAction $tools (Get-SweepText '取消全选' 'Clear checks') {
    $script:checkedPaths.Clear()
    $script:suppressCheck = $true
    try {
        foreach ($lvItem in $fileList.Items) { $lvItem.Checked = $false }
    } finally { $script:suppressCheck = $false }
    Update-SweepSelectionSummary
    if ($onlySelectedBox.Checked) { Render-SweepFileRows }
})
[void](New-SweepAction $tools (Get-SweepText '定位所选' 'Reveal') {
    if ($fileList.SelectedItems.Count -ge 1) { Open-SweepPath ([string]$fileList.SelectedItems[0].Tag.path) }
})
[void](New-SweepAction $tools (Get-SweepText '复制路径' 'Copy paths') {
    $targets = @(Get-SweepActionTargets)
    if ($targets.Count) {
        [Windows.Forms.Clipboard]::SetText((($targets | ForEach-Object { $_.path }) -join [Environment]::NewLine))
        $summary.Text = (Get-SweepText '已复制 {0} 条路径' 'Copied {0} paths') -f $targets.Count
    }
})
$btnBatchTrash = New-SweepAction $tools (Get-SweepText '移入回收站…' 'Move to Recycle Bin…') { Invoke-SweepSelectedTrash }
$btnBatchAI = New-SweepAction $tools (Get-SweepText 'Agent 深度复核…' 'Ask Agent…') { Show-BatchAgentJudge }

$summary = New-Object Windows.Forms.Label
$summary.AutoSize = $true
$summary.Padding = New-Object Windows.Forms.Padding(2, 4, 2, 0)
$summary.Text = Get-SweepText '默认扫描用户目录，支持切换盘符。勾选可批量操作，双击定位。' 'Defaults to user profile. Switch drives anytime. Check rows for batch actions; double-click to reveal.'
$tools.SetFlowBreak($btnBatchAI,$true)
$tools.Controls.Add($summary)
$tools.SetFlowBreak($summary,$true)
$tips = New-Object Windows.Forms.Label
$tips.AutoSize = $true
$tips.Text = Get-SweepText '提示：长期未用同时核对本地访问与 Agent 痕迹。核心父目录已受保护，重复组至少保留 1 份。视频对比需 FFmpeg。' 'Tip: Stale mode checks both local and Agent access traces. Protected parent folders and keep-one rules enforced. Video needs FFmpeg.'
$tools.Controls.Add($tips)

function Get-SweepActionTargets {
    $checked = @($script:allRows | Where-Object { $script:checkedPaths.Contains((Get-SweepNormalizedPath ([string]$_.path))) })
    if ($checked.Count) { return $checked }
    if ($fileList.SelectedItems.Count -ge 1) {
        return @($fileList.SelectedItems | ForEach-Object { $_.Tag })
    }
    return @()
}

function Update-SweepSelectionSummary {
    $cnt = 0
    $sum = [long]0
    foreach ($r in $script:allRows) {
        if ($script:checkedPaths.Contains((Get-SweepNormalizedPath ([string]$r.path)))) {
            $cnt++
            $sum += [Math]::Max(0L, [long]$r.size)
        }
    }
    $selPart = if ($cnt -gt 0) {
        (Get-SweepText ' · 已勾选 {0} 项 ({1:N1} MB)' ' · Checked {0} ({1:N1} MB)') -f $cnt, ($sum / 1e6)
    } else { '' }
    if ($script:lastSummaryBase) {
        $summary.Text = $script:lastSummaryBase + $selPart
    }
}

function Update-SweepExtChoices {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($e in $script:SweepCommonExtensions) { [void]$seen.Add($e) }
    foreach ($r in $script:allRows) {
        $ext = Get-SweepNormalizedExtension ([string]$r.path)
        if ($ext) { [void]$seen.Add($ext) }
    }
    $current = if ($extFilterBox.SelectedIndex -gt 0) { [string]$extFilterBox.SelectedItem } else { '' }
    $extFilterBox.BeginUpdate()
    $extFilterBox.Items.Clear()
    [void]$extFilterBox.Items.Add((Get-SweepText '后缀: 全部' 'Ext: All'))
    foreach ($ext in ($seen | Sort-Object)) { [void]$extFilterBox.Items.Add($ext) }
    if ($current -and $extFilterBox.Items.Contains($current)) { $extFilterBox.SelectedItem = $current }
    else { $extFilterBox.SelectedIndex = 0 }
    $extFilterBox.EndUpdate()
}

function Get-SweepAdviceDisplay($row) {
    $p = [string]$row.path
    if ($script:aiVerdicts -and $script:aiVerdicts.ContainsKey($p)) {
        $v = $script:aiVerdicts[$p]
        $tag = switch ($v.action) {
            'delete' { Get-SweepText '[AI] 建议删除' '[AI] Delete' }
            'review' { Get-SweepText '[AI] 需复核' '[AI] Review' }
            default  { Get-SweepText '[AI] 建议保留' '[AI] Keep' }
        }
        return "$tag · $($v.reason)"
    }
    $tier = if ($null -ne $row.PSObject.Properties['tier']) { [string]$row.tier } else { '' }
    $advice = if ($null -ne $row.PSObject.Properties['advice']) { [string]$row.advice } else { '' }
    $prefix = switch ($tier) {
        'safe'    { Get-SweepText '[规则] 建议可删' '[Rule] Safe' }
        'caution' { Get-SweepText '[规则] 需复核' '[Rule] Review' }
        'keep'    { Get-SweepText '[规则] 建议保留' '[Rule] Keep' }
        default   { '' }
    }
    if ($prefix -and $advice) { return "$prefix · $advice" }
    if ($prefix) { return $prefix }
    return $advice
}

function Render-SweepFileRows {
    $tierKey = if ($tierFilterBox.SelectedIndex -ge 0) { $script:tierKeys[$tierFilterBox.SelectedIndex] } else { 'all' }
    $catKey = if ($catFilterBox.SelectedIndex -ge 0) { $script:catKeys[$catFilterBox.SelectedIndex] } else { 'all' }
    $extKey = if ($extFilterBox.SelectedIndex -gt 0) { [string]$extFilterBox.SelectedItem } else { '' }
    $filtered = @(Filter-SweepRows -Rows $script:allRows -OnlySelected $onlySelectedBox.Checked -SelectedPaths @($script:checkedPaths) -TierFilter $tierKey -CategoryFilter $catKey -ExtFilter $extKey -AIVerdicts $script:aiVerdicts)
    $script:suppressCheck = $true
    $fileList.BeginUpdate()
    try {
        $fileList.Items.Clear()
        foreach ($f in $filtered) {
            $row = $fileList.Items.Add([string]$f.group)
            $row.Tag = $f
            $row.UseItemStyleForSubItems = $false
            $row.Checked = $script:checkedPaths.Contains((Get-SweepNormalizedPath ([string]$f.path)))
            [void]$row.SubItems.Add([IO.Path]::GetFileName([string]$f.path))
            [void]$row.SubItems.Add(('{0:N2}' -f ([long]$f.size / 1000000)))
            $advCell = $row.SubItems.Add((Get-SweepAdviceDisplay $f))
            $effTier = Get-SweepEffectiveTier -Row $f -AIVerdicts $script:aiVerdicts
            if ($effTier -eq 'safe') { $advCell.ForeColor = [Drawing.Color]::SeaGreen }
            elseif ($effTier -eq 'caution') { $advCell.ForeColor = [Drawing.Color]::DarkOrange }
            elseif ($effTier -eq 'keep') { $advCell.ForeColor = [Drawing.Color]::RoyalBlue }
            $detail = [string]$f.detail
            if ($detail -match '^\d+$') {
                $detail = [DateTimeOffset]::FromUnixTimeSeconds([long]$detail).LocalDateTime.ToString('yyyy-MM-dd HH:mm')
            }
            [void]$row.SubItems.Add($detail)
            [void]$row.SubItems.Add([string]$f.path)
        }
    } finally {
        $fileList.EndUpdate()
        $script:suppressCheck = $false
    }
    if ($script:lastScanStats) {
        $script:lastSummaryBase = (Get-SweepText '匹配 {0} / 筛选显示 {1} / 总 {2} / 跳过 {3}' 'Matches {0} / shown {1} / total {2} / skipped {3}') -f $script:lastScanStats.total, $filtered.Count, $script:allRows.Count, $script:lastScanStats.skipped
    }
    Update-SweepSelectionSummary
}

function Start-SweepSearch {
    if ($script:scanJob) { return }
    if (!$rootsBox.Items.Count) {
        if ($env:USERPROFILE -and [IO.Directory]::Exists($env:USERPROFILE)) {
            [void]$rootsBox.Items.Add($env:USERPROFILE)
            $rootsBox.SelectedIndex = 0
        } else { return }
    }
    $modeId = Get-SweepCurrentMode
    if ($modeId -eq 5 -and !$script:from) {
        $summary.Text = Get-SweepText '请从任务看板选择同期文件' 'Start from a task on the board'
        return
    }
    $arg4 = if ($modeId -eq 8) { [string][int]$staleDays.Value } else { [string][long]$script:from }
    $arg5 = if ($modeId -eq 8) { [string][int]$staleMinMb.Value } else { [string][long]$script:until }
    Reset-SweepReview
    $script:allRows = @()
    $script:checkedPaths.Clear()
    $script:aiVerdicts = @{}
    $fileList.Items.Clear()
    $targetRoots = if ($rootsBox.SelectedItem) { @([string]$rootsBox.SelectedItem) } else { @($rootsBox.Items | ForEach-Object { [string]$_ }) }
    $params = @('scan', [string]$modeId, $searchBox.Text, $arg4, $arg5) + $targetRoots
    $script:scanJob = Invoke-SweepCore $params
    $script:lastSummaryBase = Get-SweepText '正在扫描…' 'Scanning…'
    $summary.Text = $script:lastSummaryBase
    foreach ($ctl in $tools.Controls) { if ($ctl -ne $stopSearch) { $ctl.Enabled = $false } }
}

function Invoke-SweepSelectedTrash {
    $targets = @(Get-SweepActionTargets)
    if (!$targets.Count) {
        [void][Windows.Forms.MessageBox]::Show((Get-SweepText '请先勾选或选中需要移入回收站的项目。' 'Check or select items to move to the Recycle Bin.'), 'PineJetty')
        return
    }
    foreach ($r in $targets) {
        $reason = Get-SweepProtectedParentReason -Path ([string]$r.path)
        if ($reason) {
            [void][Windows.Forms.MessageBox]::Show(([string]$r.path + [Environment]::NewLine + [Environment]::NewLine + $reason), (Get-SweepText '已拦截：核心父目录保护' 'Protected parent folder'), 'OK', 'Stop')
            return
        }
    }
    $modeId = Get-SweepCurrentMode
    $retainCheck = Test-SweepGroupRetainOne -AllRows $script:allRows -SelectedRows $targets -Mode $modeId
    if (!$retainCheck.Ok) {
        [void][Windows.Forms.MessageBox]::Show($retainCheck.Reason, (Get-SweepText '至少需保留一份' 'Keep at least one'), 'OK', 'Warning')
        return
    }
    $valid = @($targets | Where-Object { Test-SweepSafePath ([string]$_.path) })
    if (!$valid.Count) {
        $summary.Text = Get-SweepText '所选路径无效或为符号链接，已跳过。' 'Selected paths are invalid or symlinks.'
        return
    }
    $totalBytes = 0L
    foreach ($v in $valid) { $totalBytes += [Math]::Max(0L, [long]$v.size) }
    $preview = (@($valid | Select-Object -First 5 | ForEach-Object { $_.path }) -join [Environment]::NewLine)
    if ($valid.Count -gt 5) {
        $preview += [Environment]::NewLine + ((Get-SweepText '… 以及其余 {0} 项' '… and {0} more') -f ($valid.Count - 5))
    }
    $msg = (Get-SweepText '将所选的 {0} 项（合计 {1:N2} MB）移入 Windows 回收站？' 'Move {0} selected items ({1:N2} MB) to the Windows Recycle Bin?') -f $valid.Count, ($totalBytes / 1e6)
    $msg += [Environment]::NewLine + $preview + [Environment]::NewLine + [Environment]::NewLine + (Get-SweepText '移入回收站后可随时还原，清空回收站才会释放磁盘空间。' 'Recoverable from the Recycle Bin until emptied.')
    if ([Windows.Forms.MessageBox]::Show($msg, (Get-SweepText '确认移入回收站' 'Confirm Recycle Bin'), 'OKCancel', 'Warning') -ne 'OK') { return }

    $movedSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $skipped = $targets.Count - $valid.Count
    foreach ($v in $valid) {
        try {
            [void](Move-SweepToRecycleBin -Path ([string]$v.path))
            [void]$movedSet.Add((Get-SweepNormalizedPath ([string]$v.path)))
        } catch {
            $skipped++
        }
    }
    $remaining = @($script:allRows | Where-Object { !$movedSet.Contains((Get-SweepNormalizedPath ([string]$_.path))) })
    if ($modeId -in @(1, 3, 7)) {
        $groupCounts = @{}
        foreach ($rem in $remaining) {
            $g = [int]$rem.group
            if ($g -gt 0) {
                if (!$groupCounts.ContainsKey($g)) { $groupCounts[$g] = 0 }
                $groupCounts[$g]++
            }
        }
        $remaining = @($remaining | Where-Object { [int]$_.group -eq 0 -or $groupCounts[[int]$_.group] -gt 1 })
    }
    $script:allRows = $remaining
    foreach ($mp in @($movedSet)) { [void]$script:checkedPaths.Remove($mp) }
    Render-SweepFileRows
    $summary.Text = (Get-SweepText '已批量移入回收站 {0} 项 · 跳过 {1} 项。可从回收站还原。' 'Moved {0} items to Recycle Bin · skipped {1}.') -f $movedSet.Count, $skipped
}

# Only a locally verified group can be reviewed. No model result is treated as a path.
function Invoke-SweepOllama([string]$route,$payload) {
    if ($route -notin @('tags','generate','chat')) { throw 'Invalid endpoint' }
    $req=[Net.HttpWebRequest]::Create("http://127.0.0.1:11434/api/$route")
    $req.Proxy=$null
    $req.AllowAutoRedirect=$false
    $req.UseDefaultCredentials=$false
    $req.Timeout=3000
    if ($payload) {
        $req.Timeout=90000
        $req.Method='POST'
        $req.ContentType='application/json'
        $data=[Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 6 -Compress))
        $req.ContentLength=$data.Length
        $stream=$req.GetRequestStream()
        try {$stream.Write($data,0,$data.Length)} finally {$stream.Dispose()}
    }
    $response=$req.GetResponse()
    try {
        if ([int]$response.StatusCode -ne 200) {throw 'Request refused'}
        $reader=New-Object IO.StreamReader($response.GetResponseStream(),[Text.Encoding]::UTF8)
        try {return ($reader.ReadToEnd()|ConvertFrom-Json)} finally {$reader.Dispose()}
    } finally {$response.Dispose()}
}
function Get-SweepModels {
    foreach ($m in (Invoke-SweepOllama 'tags' $null).models) {
        if (!$m.remote_model -and !$m.remote_host -and $m.name -notmatch 'cloud' -and $m.name -match '^[a-z0-9._:/-]{1,120}$') {$m.name}
    }
}
function Get-SweepAdvice([string]$text,[int[]]$allowed) {
    if ($text.Length -gt 8192) {throw 'Invalid reply'}
    $r=$text|ConvertFrom-Json -ErrorAction Stop
    if ($r -isnot [PSCustomObject] -or @($r.PSObject.Properties).Count -ne 2 -or ($r.keep -isnot [int] -and $r.keep -isnot [long]) -or ($r.keep -ne 0 -and $allowed -notcontains $r.keep) -or
        $r.reason -isnot [string] -or !$r.reason.Trim() -or $r.reason.Length -gt 360 -or $r.reason -match '\p{Cc}') {throw 'Invalid reply'}
    return $r
}
function Get-SweepHints($items) {
    foreach ($f in $items) {
        $name=[IO.Path]::GetFileNameWithoutExtension($f.path)
        [pscustomobject]@{copy=($name -match '(副本|拷贝|copy|duplicate|\([0-9]+\))($|[ _.-])');agentWrite=($script:writePaths -contains $f.path)}
    }
}
function Get-SweepRanking($rows) {
    $result = foreach ($g in ($rows | Group-Object group)) {
        $id=[int]$g.Name
        if ($g.Count -lt 2 -or $id -le 0) {continue}
        $size=[long]$g.Group[0].size
        if ($size -lt 0 -or @($g.Group | Where-Object {$_.size -ne $size}).Count) {continue}
        if (@($g.Group.path | Sort-Object -Unique).Count -ne $g.Count) {continue}
        $items=@(Get-SweepHints $g.Group)
        $copies=$g.Count-1
        $extra=[decimal]$copies*$size
        $dirs=@($g.Group | ForEach-Object {[IO.Path]::GetDirectoryName($_.path)} | Sort-Object -Unique).Count
        $fact="#$id bytes=$extra copies=$copies folders=$dirs copy=$($items.copy -contains $true) agentWrite=$($items.agentWrite -contains $true)"
        [pscustomobject]@{id=$id;copies=$copies;extra=$extra;folders=$dirs;fact=$fact}
    }
    $result | Sort-Object -Property @{Expression='extra';Descending=$true},id
}
function Show-SweepReview([bool]$find) {
    if (!$script:verifiedRows -or (Get-SweepCurrentMode) -ne 1 -or $script:scanJob) { return }
    $facts=@()
    $ids=@()
    $paths=@()
    if ($find) {
        $ranked=@(Get-SweepRanking $script:verifiedRows)
        foreach ($item in $ranked) {
            $ids+=$item.id
            $facts+=$item.fact
        }
        $paths=@($ranked | Select-Object -First 3 | ForEach-Object {
            (Get-SweepText '第 {0} 组 · {1} 份副本 · {2:N2} MB · {3} 个目录' 'Group {0} · {1} extra · {2:N2} MB · {3} folders') -f $_.id,$_.copies,($_.extra/1000000),$_.folders
        })
        $purpose=Get-SweepText '选择优先复核的组号。bytes 是留一份后的副本总字节数，copies 是副本数，folders 是目录数。' 'Pick one group to review first. bytes and copies exclude one retained file.'
    } else {
        if (!$fileList.SelectedItems.Count){return}
        $number=$fileList.SelectedItems[0].Text
        $group=@($script:verifiedRows | Where-Object {$_.group -eq [int]$number})
        if ($group.Count -lt 2){return}
        $i=0
        foreach ($hint in (Get-SweepHints $group)) {
            $i++
            $ids+=$i
            $dir=[IO.Path]::GetDirectoryName($group[$i-1].path)
            $same=@($group | Where-Object {[IO.Path]::GetDirectoryName($_.path) -eq $dir}).Count -gt 1
            $facts+="#$i copy=$($hint.copy) agentWrite=$($hint.agentWrite) sameFolder=$same"
            $paths+="#$i  "+$group[$i-1].path
        }
        $purpose=Get-SweepText '文件已逐字节核验相同。建议保留一个文件编号。' 'Suggest one byte-identical file to keep.'
    }
    if (!$ids.Count){return}
    $prompt=$purpose+(Get-SweepText '只返回 JSON ' 'Return only JSON ')+'{"keep":1,"reason":"…"}'+[Environment]::NewLine+($facts -join [Environment]::NewLine)
    [Windows.Forms.Clipboard]::SetText($prompt)
    [void][Windows.Forms.MessageBox]::Show((Get-SweepText '已复制复核提示词到剪贴板，也可使用「Agent 深度复核…」进行全模式批量分析。' 'Review prompt copied. Use Ask Agent for full multi-mode batch review.'), 'PineJetty')
}

function Show-BatchAgentJudge {
    $targets = @(Get-SweepActionTargets)
    if (!$targets.Count -and $script:allRows.Count) {
        $targets = @($script:allRows | Select-Object -First 30)
    }
    if (!$targets.Count) {
        [void][Windows.Forms.MessageBox]::Show((Get-SweepText '请先扫描并勾选需要 Agent 协助判断的文件。' 'Scan and check files for Agent review first.'), 'PineJetty')
        return
    }
    if ($targets.Count -gt 80) { $targets = @($targets | Select-Object -First 80) }
    $modeId = Get-SweepCurrentMode
    $allowedPaths = @($targets | ForEach-Object { [string]$_.path })
    $inspectMap = @{}
    $bundleInfo = Export-SweepAgentReviewBundle -Items $targets -Mode $modeId -InspectMap $inspectMap

    $dlg = New-Object Windows.Forms.Form
    $dlg.Text = Get-SweepText '通用 Agent 深度复核（BYOK · 只读分析）' 'Universal Agent Deep Review (BYOK · Read-only)'
    $dlg.StartPosition = 'CenterParent'
    $dlg.ClientSize = New-Object Drawing.Size(820, 620)
    $dlg.Font = $form.Font
    $panel = New-SweepBar $dlg 620
    $panel.Dock = 'Fill'

    $intro = New-Object Windows.Forms.Label
    $intro.Width = 780
    $intro.Height = 36
    $intro.Text = (Get-SweepText '已生成交接包（共 {0} 项）：{1}' 'Prepared handoff bundle ({0} items): {1}') -f $targets.Count, $bundleInfo.Path
    $panel.Controls.Add($intro)
    $panel.SetFlowBreak($intro, $true)

    $chooser = New-Object Windows.Forms.ComboBox
    $chooser.DropDownStyle = 'DropDownList'
    $chooser.Width = 360
    [void]$chooser.Items.Add((Get-SweepText '手动交接：WorkBuddy / Antigravity / Cursor / Claude 桌面版' 'Manual handoff: WorkBuddy / Antigravity / Cursor / Claude'))
    foreach ($cli in @('codex', 'claude', 'gemini')) {
        $cmd = Get-Command $cli -ErrorAction SilentlyContinue
        if ($cmd) { [void]$chooser.Items.Add("CLI: $cli") }
    }
    $chooser.SelectedIndex = 0
    $panel.Controls.Add($chooser)

    $makeBox = {
        param([int]$h, [bool]$ro)
        $b = New-Object Windows.Forms.TextBox
        $b.Multiline = $true
        $b.ScrollBars = 'Vertical'
        $b.ReadOnly = $ro
        $b.Width = 780
        $b.Height = $h
        $panel.Controls.Add($b)
        $panel.SetFlowBreak($b, $true)
        return $b
    }

    $btnDetect = New-SweepAction $panel (Get-SweepText '检测本地 Ollama' 'Find Ollama') {
        try {
            $found = 0
            foreach ($model in (Get-SweepModels)) {
                $key = "Ollama: $model"
                if (!$chooser.Items.Contains($key)) { [void]$chooser.Items.Add($key) }
                $chooser.SelectedItem = $key
                $found++
            }
            $statusBox.Text = if ($found) { (Get-SweepText '发现 {0} 个本地 Ollama 模型。' 'Found {0} local Ollama models.') -f $found } else { Get-SweepText '未检测到本地 Ollama 模型。' 'No local Ollama models found.' }
        } catch {
            $statusBox.Text = Get-SweepText '本机 Ollama 不可用（127.0.0.1:11434）。可使用 CLI 或手动交接。' 'Local Ollama unavailable. Use CLI or manual handoff.'
        }
    }
    $btnInspect = New-SweepAction $panel (Get-SweepText '提取包内摘要 (inspect)' 'Inspect metadata') {
        try {
            $dlg.UseWaitCursor = $true
            $inspectArgs = @('inspect') + @($allowedPaths | Select-Object -First 20)
            $res = Invoke-SweepCoreSync $inspectArgs 25000
            if ($res -and $res.items) {
                foreach ($it in $res.items) { $inspectMap[[string]$it.path] = $it }
            }
            $bundleInfo = Export-SweepAgentReviewBundle -Items $targets -Mode $modeId -InspectMap $inspectMap
            $promptBox.Text = $bundleInfo.Prompt
            $statusBox.Text = (Get-SweepText '已更新包内摘要并重写：{0}' 'Metadata inspected and bundle updated: {0}') -f $bundleInfo.Path
        } catch {
            $statusBox.Text = Get-SweepText '摘要提取失败：' 'Inspect failed: ' + $_.Exception.Message
        } finally { $dlg.UseWaitCursor = $false }
    }
    $panel.SetFlowBreak($btnInspect, $true)

    $lbl1 = New-Object Windows.Forms.Label
    $lbl1.AutoSize = $true
    $lbl1.Text = Get-SweepText '待发送指令预览（已包含交接包路径与 JSON 输出格式）：' 'Prompt preview (includes bundle path and strict JSON schema):'
    $panel.Controls.Add($lbl1)
    $panel.SetFlowBreak($lbl1, $true)
    $promptBox = & $makeBox 165 $true
    $promptBox.Text = $bundleInfo.Prompt

    $btnRun = New-SweepAction $panel (Get-SweepText '复制指令 / 运行所选 Agent' 'Copy prompt / Run Agent') {
        $sel = [string]$chooser.SelectedItem
        if ($sel.StartsWith('Ollama: ')) {
            $model = $sel.Substring(8)
            try {
                $dlg.UseWaitCursor = $true
                $statusBox.Text = Get-SweepText '正在请求本地 Ollama…' 'Calling local Ollama…'
                $payload = @{
                    model = $model
                    stream = $false
                    format = 'json'
                    messages = @(
                        @{ role = 'user'; content = $promptBox.Text }
                    )
                }
                $resp = Invoke-SweepOllama 'chat' $payload
                if ($resp.message -and $resp.message.content) {
                    $replyBox.Text = [string]$resp.message.content
                    $statusBox.Text = Get-SweepText '已收到 Ollama 返回，请点击「应用 JSON 裁决」。' 'Ollama replied. Click Apply JSON Verdicts.'
                } else {
                    $statusBox.Text = Get-SweepText 'Ollama 返回为空。' 'Ollama returned empty response.'
                }
            } catch {
                $statusBox.Text = Get-SweepText 'Ollama 调用失败：' 'Ollama failed: ' + $_.Exception.Message
            } finally { $dlg.UseWaitCursor = $false }
        } elseif ($sel.StartsWith('CLI: ')) {
            $cliName = $sel.Substring(5).Trim()
            try {
                $dlg.UseWaitCursor = $true
                $statusBox.Text = (Get-SweepText '正在只读调用 {0} CLI…' 'Running read-only {0} CLI…') -f $cliName
                $p = New-Object Diagnostics.Process
                $p.StartInfo.FileName = $cliName
                $p.StartInfo.Arguments = if ($cliName -eq 'codex') { 'exec --sandbox read-only -' } else { '-p -' }
                $p.StartInfo.UseShellExecute = $false
                $p.StartInfo.CreateNoWindow = $true
                $p.StartInfo.RedirectStandardInput = $true
                $p.StartInfo.RedirectStandardOutput = $true
                $p.StartInfo.StandardOutputEncoding = [Text.Encoding]::UTF8
                [void]$p.Start()
                $p.StandardInput.Write($promptBox.Text)
                $p.StandardInput.Close()
                if (!$p.WaitForExit(120000)) {
                    try { $p.Kill() } catch { }
                    throw 'CLI timed out.'
                }
                $replyBox.Text = $p.StandardOutput.ReadToEnd()
                $p.Dispose()
                $statusBox.Text = Get-SweepText 'CLI 返回已填入下方，请核对后点击「应用 JSON 裁决」。' 'CLI output loaded below. Review and click Apply JSON Verdicts.'
            } catch {
                $statusBox.Text = Get-SweepText 'CLI 调用未完成，已改用手动复制：' 'CLI failed; use manual copy: ' + $_.Exception.Message
                [Windows.Forms.Clipboard]::SetText($promptBox.Text)
            } finally { $dlg.UseWaitCursor = $false }
        } else {
            [Windows.Forms.Clipboard]::SetText($promptBox.Text)
            $statusBox.Text = Get-SweepText '已复制指令到剪贴板！请粘贴给任意 Agent，再把返回的 JSON 粘贴到下方。' 'Prompt copied! Paste into any Agent, then paste its JSON reply below.'
        }
    }
    $btnOpenBundle = New-SweepAction $panel (Get-SweepText '定位交接包' 'Reveal bundle') { Open-SweepPath $bundleInfo.Path }
    $panel.SetFlowBreak($btnOpenBundle, $true)

    $lbl2 = New-Object Windows.Forms.Label
    $lbl2.AutoSize = $true
    $lbl2.Text = Get-SweepText '粘贴 Agent 返回的 JSON 裁决：' 'Paste JSON verdict returned by Agent:'
    $panel.Controls.Add($lbl2)
    $panel.SetFlowBreak($lbl2, $true)
    $replyBox = & $makeBox 145 $false

    $statusBox = & $makeBox 62 $true
    $statusBox.Text = Get-SweepText '提示：AI 不会自动删除任何文件，裁决将以 [AI] 前缀标记到列表供你核对。' 'Note: AI never deletes files. Verdicts are shown with an [AI] prefix for your review.'

    [void](New-SweepAction $panel (Get-SweepText '应用 JSON 裁决' 'Apply JSON verdicts') {
        try {
            $parsed = Parse-SweepBatchVerdict -JsonText $replyBox.Text -AllowedPaths $allowedPaths
            foreach ($k in $parsed.Keys) { $script:aiVerdicts[$k] = $parsed[$k] }
            Render-SweepFileRows
            $statusBox.Text = (Get-SweepText '已成功应用 {0} 条 [AI] 裁决！关闭后可在列表中按建议分级筛选。' 'Applied {0} [AI] verdicts! Filter by tier in the list.') -f $parsed.Count
        } catch {
            $statusBox.Text = Get-SweepText 'JSON 校验未通过：' 'Invalid JSON verdict: ' + $_.Exception.Message
        }
    })
    [void](New-SweepAction $panel (Get-SweepText '关闭' 'Close') { $dlg.Close() })

    try { [void]$dlg.ShowDialog($form) } finally { $dlg.Dispose() }
}

function Reset-SweepReview {
    $script:verifiedRows = $null
}
$modeBox.Add_SelectedIndexChanged({
    Update-SweepModeControls
    Reset-SweepReview
    $script:allRows = @()
    $script:checkedPaths.Clear()
    $script:aiVerdicts = @{}
    $fileList.Items.Clear()
})
Update-SweepModeControls

function Receive-SweepJob($work) {
    try {
        $response=$work.output.GetAwaiter().GetResult() | ConvertFrom-Json
        if($null -eq $response){throw 'Stopped'}
        return $response
    }catch{return @{error=$_.Exception.Message}}
    finally{$work.process.Dispose()}
}

function Show-DeepReview {
    $reviewForm=New-Object Windows.Forms.Form
    $reviewForm.Text=Get-SweepText '深度复核 · 安全回收站清理（默认不勾选）' 'Deep review · Safe Recycle Bin cleanup (none checked)'
    $reviewForm.StartPosition='CenterParent'
    $reviewForm.ClientSize=New-Object Drawing.Size(1000,560)
    $reviewForm.Font=$form.Font

    $notice=New-Object Windows.Forms.Label
    $notice.Dock='Top'
    $notice.Height=46
    $notice.Padding=New-Object Windows.Forms.Padding(8,6,8,2)
    $notice.Text=Get-SweepText '正在复核（网页缓存与历史更新包不限时间，旧日志与过程备份按 7 天，工具输出与本地模型按 45 天未用筛选），关闭窗口可停止。' 'Scanning (caches/updates all ages, logs/backups 7d, tools/models 45d). Close to cancel.'

    $rows=New-SweepTable $reviewForm @('Agent',(Get-SweepText '类别' 'Kind'),'MB',(Get-SweepText '路径' 'Path')) @(135,165,90,560) -CheckBoxes
    $bottom=New-Object Windows.Forms.FlowLayoutPanel
    $bottom.Dock='Bottom'
    $bottom.Height=48
    $bottom.Padding=New-Object Windows.Forms.Padding(6)
    $selInfo=New-Object Windows.Forms.Label
    $selInfo.AutoSize=$true
    $selInfo.Padding=New-Object Windows.Forms.Padding(8,6,8,0)
    $selInfo.Text=Get-SweepText '已勾选 0 项' 'Checked 0'

    $reviewForm.Controls.Clear()
    $reviewForm.Controls.Add($rows)
    $reviewForm.Controls.Add($bottom)
    $reviewForm.Controls.Add($notice)

    $labels=@{offline='离线资源 · 慎选';cache='普通缓存';recovery='快照 · 只读锁定';extension='旧扩展包';tools='工具输出 · 慎选';logs='日志 (7天+)';updates='历史更新包';backups='过程备份 · 慎选';models='本地模型 · 慎选';crash='崩溃记录'}
    $state=@{job=$null;busy=$false}
    $updateDeepSel = {
        $c=0; $b=0L
        foreach ($it in $rows.CheckedItems) { $c++; $b += [long]$it.Tag.size }
        $selInfo.Text = (Get-SweepText '已勾选 {0} 项 · 约 {1:N2} MB' 'Checked {0} · ~{1:N2} MB') -f $c, ($b / 1e6)
    }
    $rows.Add_ItemCheck({
        param($sender, $e)
        $item = $rows.Items[$e.Index]
        if ($item -and $item.Tag -and [string]$item.Tag.kind -eq 'recovery' -and $e.NewValue -eq 'Checked') {
            $e.NewValue = 'Unchecked'
            [void][Windows.Forms.MessageBox]::Show((Get-SweepText '恢复快照已锁定为只读，不能通过深度复核清理。' 'Recovery snapshots are locked read-only and cannot be cleaned here.'), 'PineJetty')
        }
    })
    $rows.Add_ItemChecked({ & $updateDeepSel })
    $rows.Add_DoubleClick({
        if($rows.SelectedItems.Count -ge 1){ Open-SweepPath ([string]$rows.SelectedItems[0].Tag.path) }
    })

    $btnClean = New-Object Windows.Forms.Button
    $btnClean.Text = Get-SweepText '移入回收站（含还原清单）…' 'Move to Recycle Bin (with restore.json)…'
    $btnClean.AutoSize = $true
    $btnClean.Enabled = $false
    $btnClean.Add_Click({
        if ($state.busy) { return }
        $picked = @($rows.CheckedItems | ForEach-Object { $_.Tag })
        if (!$picked.Count) { return }
        $hasOffline = @($picked | Where-Object { $_.kind -eq 'offline' }).Count -gt 0
        $hasTools = @($picked | Where-Object { $_.kind -eq 'tools' }).Count -gt 0
        $hasModels = @($picked | Where-Object { $_.kind -eq 'models' }).Count -gt 0
        $hasBackups = @($picked | Where-Object { $_.kind -eq 'backups' }).Count -gt 0
        if ($hasOffline) {
            if ([Windows.Forms.MessageBox]::Show((Get-SweepText '你勾选了网页离线资源（CacheStorage），移走可能影响离线页面或需要重新缓存。确认包含离线资源？' 'You checked offline web data (CacheStorage). Moving it may affect offline pages. Continue?'), (Get-SweepText '离线资源确认' 'Offline data consent'), 'OKCancel', 'Warning') -ne 'OK') { return }
        }
        if ($hasTools) {
            if ([Windows.Forms.MessageBox]::Show((Get-SweepText '你勾选了 Agent 工具输出（tool-results），移走可能导致历史旧会话丢失工具返回详情。确认包含工具输出？' 'You checked Agent tool outputs (tool-results). Older chats may lose tool details. Continue?'), (Get-SweepText '工具输出确认' 'Tool output consent'), 'OKCancel', 'Warning') -ne 'OK') { return }
        }
        if ($hasModels) {
            if ([Windows.Forms.MessageBox]::Show((Get-SweepText '你勾选了长期未用的本地大模型权重（Ollama / HuggingFace / Whisper，可重新下载）。请先退出 Ollama 后确认继续。' 'You checked unused local model weights (re-downloadable). Quit Ollama first. Continue?'), (Get-SweepText '本地模型确认' 'Local model consent'), 'OKCancel', 'Warning') -ne 'OK') { return }
        }
        if ($hasBackups) {
            if ([Windows.Forms.MessageBox]::Show((Get-SweepText '你勾选了过程备份或旧工作树，移走后将无法回退对应历史改稿，但不会影响对话记录或已保存文件。确认继续？' 'You checked undo backups or worktrees. Chat history and saved files remain intact. Continue?'), (Get-SweepText '过程备份确认' 'Backup consent'), 'OKCancel', 'Warning') -ne 'OK') { return }
        }
        $totalBytes = 0L
        foreach ($x in $picked) { $totalBytes += [long]$x.size }
        $confirmMsg = (Get-SweepText '将二次校验并把 {0} 项（约 {1:N2} MB）连同 restore.json 移入 Windows 回收站。确认执行？' 'Re-verify and move {0} items (~{1:N2} MB) with restore.json to the Windows Recycle Bin?') -f $picked.Count, ($totalBytes / 1e6)
        if ([Windows.Forms.MessageBox]::Show($confirmMsg, (Get-SweepText '确认深度清理' 'Confirm deep cleanup'), 'OKCancel', 'Warning') -ne 'OK') { return }
        $state.busy = $true
        $btnClean.Enabled = $false
        $reviewForm.UseWaitCursor = $true
        try {
            $fresh = Invoke-SweepCoreSync @('deep-review','45') 45000
            if (!$fresh -or !$fresh.groups) { throw 'Fresh verification failed.' }
            $res = Invoke-SweepDeepCleanupBatch -Items $picked -FreshGroups @($fresh.groups)
            $movedPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($mi in $res.Items) { [void]$movedPaths.Add((Get-SweepNormalizedPath ([string]$mi.original))) }
            for ($i = $rows.Items.Count - 1; $i -ge 0; $i--) {
                if ($movedPaths.Contains((Get-SweepNormalizedPath ([string]$rows.Items[$i].Tag.path)))) {
                    $rows.Items.RemoveAt($i)
                }
            }
            & $updateDeepSel
            [void][Windows.Forms.MessageBox]::Show(((Get-SweepText '已安全移入回收站 {0} 项，并生成 restore.json 还原清单。' 'Safely moved {0} items to the Recycle Bin with restore.json.') -f $res.Moved), 'PineJetty')
        } catch {
            [void][Windows.Forms.MessageBox]::Show(((Get-SweepText '清理已中止（未造成永久删除）：' 'Cleanup aborted safely: ') + $_.Exception.Message), 'PineJetty', 'OK', 'Error')
        } finally {
            $state.busy = $false
            $btnClean.Enabled = $true
            $reviewForm.UseWaitCursor = $false
        }
    })
    $btnReveal = New-Object Windows.Forms.Button
    $btnReveal.Text = Get-SweepText '定位所选' 'Reveal'
    $btnReveal.AutoSize = $true
    $btnReveal.Add_Click({ if ($rows.SelectedItems.Count -ge 1) { Open-SweepPath ([string]$rows.SelectedItems[0].Tag.path) } })
    $btnClose = New-Object Windows.Forms.Button
    $btnClose.Text = Get-SweepText '关闭' 'Close'
    $btnClose.AutoSize = $true
    $btnClose.Add_Click({ $reviewForm.Close() })
    $bottom.Controls.Add($btnClean)
    $bottom.Controls.Add($btnReveal)
    $bottom.Controls.Add($btnClose)
    $bottom.Controls.Add($selInfo)

    $check=New-Object Windows.Forms.Timer
    $check.Interval=250
    $check.Add_Tick({
        if(!$state.job -or !$state.job.process.HasExited){return}
        $check.Stop()
        $answer=Receive-SweepJob $state.job
        $state.job=$null
        if($answer.error){$notice.Text=Get-SweepText '复核失败，请重试' 'Review failed. Retry.';return}
        $rows.BeginUpdate()
        try {
            foreach($g in $answer.groups){
                foreach($item in $g.entries){
                    $line=$rows.Items.Add($g.app)
                    $category=if($zh){$labels[$g.kind]}else{$g.kind}
                    [void]$line.SubItems.Add($category)
                    [void]$line.SubItems.Add(('{0:N2}' -f ($item.size/1e6)))
                    [void]$line.SubItems.Add($item.path)
                    $line.Tag=[pscustomobject]@{
                        app   = [string]$g.app
                        kind  = [string]$g.kind
                        root  = [string]$g.root
                        path  = [string]$item.path
                        stamp = [string]$item.stamp
                        size  = [long]$item.size
                    }
                    if ([string]$g.kind -eq 'recovery') { $line.ForeColor = [Drawing.Color]::DimGray }
                    elseif ([string]$g.kind -in @('offline','tools','models','backups')) { $line.ForeColor = [Drawing.Color]::DarkOrange }
                }
            }
        } finally {$rows.EndUpdate()}
        $btnClean.Enabled = ($rows.Items.Count -gt 0)
        $notice.Text=(Get-SweepText '勾选可清理项后移入回收站（快照已锁定只读，离线资源与工具输出需单独二次确认）。跳过 ' 'Check items to recycle (recovery locked; offline/tools ask separately). Skipped ') + $answer.skipped
        if($answer.limited){$notice.Text+=(Get-SweepText ' · 仅显示前 5 万项' ' · limited to 50,000')}
    })
    try {
        $state.job=Invoke-SweepCore @('deep-review','45')
        $check.Start()
        [void]$reviewForm.ShowDialog($form)
    } finally {
        $check.Dispose()
        if($state.job){
            if(!$state.job.process.HasExited){$state.job.process.Kill()}
            $state.job.process.Dispose()
        }
        $reviewForm.Dispose()
    }
}

$poll=New-Object Windows.Forms.Timer
$poll.Interval=250
$poll.Add_Tick({
    if ($script:boardJob -and $script:boardJob.process.HasExited) {
        $reply=Receive-SweepJob $script:boardJob
        $script:boardJob=$null
        $buttons.Enabled=$true
        if ($reply.error){$hint.Text=$reply.error}else{Update-SweepBoard $reply}
    }
    if ($script:scanJob -and $script:scanJob.process.HasExited) {
        $reply=Receive-SweepJob $script:scanJob
        $script:scanJob=$null
        foreach($ctl in $tools.Controls){$ctl.Enabled=$true}
        Reset-SweepReview
        if ($reply.error){
            $script:lastSummaryBase = [string]$reply.error
            $summary.Text = $script:lastSummaryBase
        } else {
            $script:allRows = @($reply.rows)
            $script:lastScanStats = [pscustomobject]@{ total = [int]$reply.total; skipped = [int]$reply.skipped }
            if ((Get-SweepCurrentMode) -eq 1 -and $script:allRows.Count -gt 1) {
                $script:verifiedRows = $script:allRows
            }
            Update-SweepExtChoices
            Render-SweepFileRows
        }
    }
    $script:ticks++
    if ($script:ticks -ge 16) {
        $script:ticks=0
        if ($script:agents.Count){Request-SweepBoard}
    }
})
Request-SweepBoard
$poll.Start()
$form.Add_FormClosed({
    $poll.Dispose()
    $tray.Visible=$false
    $tray.Dispose()
    if ($script:scanJob -and !$script:scanJob.process.HasExited){$script:scanJob.process.Kill()}
})
