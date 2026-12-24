# AgentSweep native task and search panels. Windows PowerShell 5.1
$engine = Join-Path $PSScriptRoot 'agentsweep-core.exe'
$tabs = New-Object Windows.Forms.TabControl
$tabs.Dock = 'Fill'
$form.Controls.Add($tabs)
$cache = $tabs.TabPages.Add((Get-SweepText '缓存监控' 'Storage'))
$cache.Controls.Add($list)
$cache.Controls.Add($bar)
$board = $tabs.TabPages.Add((Get-SweepText '任务看板' 'Tasks'))
$files = $tabs.TabPages.Add((Get-SweepText '文件搜索' 'Files'))
$form.MinimumSize = New-Object Drawing.Size(950,580)
$form.ClientSize = New-Object Drawing.Size(1100,685)
$form.Text = 'AgentSweep'
function New-SweepTable($parent,$headings,$widths) {
    $table=New-Object Windows.Forms.ListView
    $table.View='Details'
    $table.Dock='Fill'
    $table.FullRowSelect=$true
    $table.HideSelection=$false
    $table.MultiSelect=$false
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
}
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
$taskList=New-SweepTable $board @('Agent',(Get-SweepText '状态' 'Status'),(Get-SweepText '更新时间' 'Updated'),(Get-SweepText '依据' 'Signal'),(Get-SweepText '工作目录' 'Workspace')) @(130,142,149,180,445)
$buttons=New-SweepBar $board 154
$hint=New-Object Windows.Forms.Label
$hint.AutoSize=$true
$hint.Text=Get-SweepText '点击应用名接入，Codex 须审核 Hooks。关闭窗口后从托盘退出。' 'Click an agent to connect. Review hooks in Codex. Quit from tray.'
$buttons.Controls.Add($hint)
$buttons.SetFlowBreak($hint,$true)
$tray=New-Object Windows.Forms.NotifyIcon
$tray.Icon=$form.Icon
$tray.Text='AgentSweep'
$tray.Visible=$true
$tray.ContextMenuStrip=New-Object Windows.Forms.ContextMenuStrip
function Show-SweepWindow {$form.Show();$form.WindowState='Normal';$form.Activate()}
$tray.Add_DoubleClick({Show-SweepWindow})
$tray.Add_BalloonTipClicked({$filterBox.SelectedIndex=0;$tabs.SelectedTab=$board; Show-SweepWindow})
[void]$tray.ContextMenuStrip.Items.Add((Get-SweepText '打开' 'Show'),$null,{Show-SweepWindow})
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
    New-SweepAction $buttons $source {
        $src=$this.Tag
        if ($script:agents -contains $src) { Request-SweepBoard 'disable' $src;return }
        $note=Get-SweepText '合并用户任务回调。请审核后重启会话，卸载或移动前先关闭接入。' 'Merge user hooks. Review and restart sessions. Disconnect before moving or uninstalling.'
        if ($src -eq 'Codex') {$note+=Get-SweepText '同时从近期本地会话核对轮次起止。' ' Also check recent local session boundaries.'}
        if ($src -eq 'DeepSeek') {$note=Get-SweepText '只读检查近一天的会话日志以提取任务状态。' 'Read recent local session logs for task status.'}
        if ([Windows.Forms.MessageBox]::Show($note,$src,'OKCancel') -eq 'OK') {Request-SweepBoard 'enable' $src}
    }
    $actionMap[$source]=$buttons.Controls[$buttons.Controls.Count-1]
    $actionMap[$source].Tag=$source
}
$buttons.SetFlowBreak($actionMap['DeepSeek'],$true)
New-SweepAction $buttons (Get-SweepText '刷新' 'Refresh') {Request-SweepBoard}
New-SweepAction $buttons (Get-SweepText '打开工作目录' 'Open folder') {
    if($taskList.SelectedItems.Count){Open-SweepPath $taskList.SelectedItems[0].Tag.cwd}
}
New-SweepAction $buttons (Get-SweepText '写入记录' 'Writes') {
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
}
New-SweepAction $buttons (Get-SweepText '同期文件' 'Related files') {
    if(!$taskList.SelectedItems.Count -or $script:scanJob){return}
    $t=$taskList.SelectedItems[0].Tag
    if(!$t.cwd){return}
    if([Windows.Forms.MessageBox]::Show($t.cwd,(Get-SweepText '按时间查找，可能包含其他任务的文件' 'Search by time, may include unrelated files'),'OKCancel') -ne 'OK'){return}
    $rootsBox.Items.Clear();[void]$rootsBox.Items.Add($t.cwd)
    $tabs.SelectedTab=$files
    $searchBox.Text=''
    $modeBox.SelectedIndex=5
    $script:from=$t.start
    $script:until=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    if($t.status -in 'ended','failed','interrupted'){$script:until=$t.time+2}
    Start-SweepSearch
}
New-SweepAction $buttons (Get-SweepText '移出已结束或未知项' 'Dismiss inactive') {
    if($taskList.SelectedItems.Count){
        $t=$taskList.SelectedItems[0].Tag
        if($t.status -in 'ended','failed','interrupted','unknown'){Request-SweepBoard 'dismiss' $t.key}
    }
}
New-SweepAction $buttons (Get-SweepText '退出助手' 'Quit') {$script:quitting=$true;$form.Close()}
$filterBox=New-Object Windows.Forms.ComboBox
$filterBox.DropDownStyle='DropDownList'
$filterBox.Width=164
$filterBox.Items.AddRange([object[]]@((Get-SweepText '全部' 'All'),(Get-SweepText '需要你处理' 'Needs you'),(Get-SweepText '执行中' 'Active'),(Get-SweepText '待核实' 'Unconfirmed'),(Get-SweepText '已结束' 'Closed')))
$filterBox.SelectedIndex=0
$filterBox.Add_SelectedIndexChanged({Request-SweepBoard})
$buttons.Controls.Add($filterBox)
function Update-SweepBoard($reply) {
    $script:agents=@($reply.enabled)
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
        $state=Get-SweepText $states[$t.status] $t.status
        $group=switch ($t.status) {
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
            $pending+="$($t.source) · $state"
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
    if($pending.Count){$tray.ShowBalloonTip(6000,'AgentSweep',(($pending | Select-Object -First 3) -join ' / '),'Info')}
    $script:lastTasks=$current
}

function Open-SweepPath([string]$target) {
    if ($target -notmatch '^[A-Za-z]:\\' -or $target.Contains('"')) {return}
    $explorer=Join-Path $env:WINDIR 'explorer.exe'
    if([IO.Directory]::Exists($target)){Start-Process -FilePath $explorer -ArgumentList ('"'+$target+'"')}
    elseif([IO.File]::Exists($target)){Start-Process -FilePath $explorer -ArgumentList ('/select,"'+$target+'"')}
}
$fileList=New-SweepTable $files @('#',(Get-SweepText '文件名' 'File'),'MB',(Get-SweepText '比对 / 修改时间' 'Detail / Modified'),(Get-SweepText '路径' 'Path')) @(55,230,85,235,480)
$fileList.Add_DoubleClick({if($fileList.SelectedItems.Count){Open-SweepPath $fileList.SelectedItems[0].Tag}})
$tools=New-SweepBar $files 156
$rootsBox=New-Object Windows.Forms.ComboBox
$rootsBox.DropDownStyle='DropDownList'
$rootsBox.Width=420
$tools.Controls.Add($rootsBox)
New-SweepAction $tools (Get-SweepText '添加目录' 'Add folder') {
    $pick=New-Object Windows.Forms.FolderBrowserDialog
    $pick.ShowNewFolderButton=$false
    if($pick.ShowDialog() -eq 'OK' -and !$rootsBox.Items.Contains($pick.SelectedPath)){
        [void]$rootsBox.Items.Add($pick.SelectedPath)
        $rootsBox.SelectedItem=$pick.SelectedPath
    }
    $pick.Dispose()
}
New-SweepAction $tools (Get-SweepText '移除选中目录' 'Remove folder') {
    if($rootsBox.SelectedIndex -ge 0){$rootsBox.Items.RemoveAt($rootsBox.SelectedIndex)}
    if($rootsBox.Items.Count){$rootsBox.SelectedIndex=0}
}
$tools.SetFlowBreak($tools.Controls[$tools.Controls.Count-1],$true)
$modeBox=New-Object Windows.Forms.ComboBox
$modeBox.DropDownStyle='DropDownList'
$modeBox.Width=150
if ($zh){$modeBox.Items.AddRange(@('名称与路径','完全重复','相似图片','文档版本','相似视频','同期文件'))}
else {$modeBox.Items.AddRange(@('Path','Exact copies','Similar images','Documents','Similar videos','By task time'))}
$modeBox.SelectedIndex=0
$tools.Controls.Add($modeBox)
$searchBox=New-Object Windows.Forms.TextBox
$searchBox.Width=260
$tools.Controls.Add($searchBox)
$summary=New-Object Windows.Forms.Label
$summary.AutoSize=$true
$summary.Text=Get-SweepText '扫描所有已添加的目录，关键词可留空。双击结果定位文件。' 'All added folders are included. Keywords optional. Double-click to reveal.'
function Start-SweepSearch {
    if ($script:scanJob -or !$rootsBox.Items.Count){return}
    if ($modeBox.SelectedIndex -eq 5 -and !$script:from){
        $summary.Text=Get-SweepText '请从任务看板选择同期文件' 'Start from a task on the board'
        return
    }
    $rootsBox.SelectedIndex=0
    $fileList.Items.Clear()
    $params=@('scan',[string]$modeBox.SelectedIndex,$searchBox.Text,[string][long]$script:from,[string][long]$script:until)+@($rootsBox.Items)
    $script:scanJob=Invoke-SweepCore $params
    $summary.Text=Get-SweepText '正在扫描…' 'Scanning…'
    foreach($ctl in $tools.Controls){if($ctl -ne $stopSearch){$ctl.Enabled=$false}}
}
New-SweepAction $tools (Get-SweepText '开始查找' 'Search') {Start-SweepSearch}
New-SweepAction $tools (Get-SweepText '停止' 'Stop') {
    if($script:scanJob -and !$script:scanJob.process.HasExited){$script:scanJob.process.Kill()}
}
$stopSearch=$tools.Controls[$tools.Controls.Count-1]
New-SweepAction $tools (Get-SweepText '复制路径' 'Copy path') {
    if ($fileList.SelectedItems.Count){[Windows.Forms.Clipboard]::SetText([string]$fileList.SelectedItems[0].Tag)}
}
$tools.SetFlowBreak($tools.Controls[$tools.Controls.Count-1],$true)
$tools.Controls.Add($summary)
$tools.SetFlowBreak($summary,$true)
$tips=New-Object Windows.Forms.Label
$tips.AutoSize=$true
$tips.Text=Get-SweepText '仅供比对。文档 Δ 为文本差异位置。视频需要 FFmpeg，只比较前 60 秒的画面。' 'Read-only. Document Δ shows text positions. Video requires FFmpeg and samples the first minute.'
$tools.Controls.Add($tips)
function Receive-SweepJob($work) {
    try {
        $response=$work.output.GetAwaiter().GetResult() | ConvertFrom-Json
        if($null -eq $response){throw 'Stopped'}
        return $response
    }catch{return @{error=$_.Exception.Message}}
    finally{$work.process.Dispose()}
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
        if ($reply.error){$summary.Text=$reply.error}
        else {
            $summary.Text=(Get-SweepText '匹配 / 显示 / 跳过 ' 'Matches / shown / skipped ')+"$($reply.total) / $($reply.rows.Count) / $($reply.skipped)"
            $fileList.BeginUpdate()
            foreach($f in $reply.rows) {
                $row=$fileList.Items.Add([string]$f.group)
                $row.Tag=$f.path
                [void]$row.SubItems.Add([IO.Path]::GetFileName($f.path))
                [void]$row.SubItems.Add(('{0:N2}' -f ($f.size / 1000000)))
                $detail=$f.detail
                if($detail -match '^\d+$'){$detail=[DateTimeOffset]::FromUnixTimeSeconds([long]$detail).LocalDateTime.ToString('yyyy-MM-dd HH:mm')}
                [void]$row.SubItems.Add($detail)
                [void]$row.SubItems.Add($f.path)
            }
            $fileList.EndUpdate()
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
