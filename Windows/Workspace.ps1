# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# PineJetty native task and search panels. Windows PowerShell 5.1
$engine = Join-Path $PSScriptRoot 'agentsweep-core.exe'
$tabs = New-Object Windows.Forms.TabControl
$tabs.Dock = 'Fill'
$form.Controls.Add($tabs)
$cache = $tabs.TabPages.Add((Get-SweepText '缓存监控' 'Storage'))
$cache.Controls.Add($list)
$cache.Controls.Add($bar)
$board = $tabs.TabPages.Add((Get-SweepText '任务看板' 'Tasks'))
$files = $tabs.TabPages.Add((Get-SweepText '磁盘管理' 'Disk Management'))
$form.MinimumSize = New-Object Drawing.Size(950,580)
$form.ClientSize = New-Object Drawing.Size(1100,685)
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
        $header = New-SweepBar $about 115
        $header.AutoSize = $true
        $summaryLabel = New-Object Windows.Forms.Label
        $summaryLabel.AutoSize = $true
        $summaryLabel.Text = @(
            ("PineJetty $sweepVersion · " + (Get-SweepText '维护与发布' 'Maintained and published by') + ' SixthMonkey123')
            'Copyright (c) 2026 AgentSweep contributors'
            (Get-SweepText '仅个人非商用免费；任何商用、企业内部使用或转售须先付费授权。' 'Free for personal noncommercial use only. Commercial, enterprise, or resale use requires a paid license.')
        ) -join [Environment]::NewLine
        $header.Controls.Add($summaryLabel)
        $header.SetFlowBreak($summaryLabel,$true)
        $sourceLink = New-Object Windows.Forms.LinkLabel
        $sourceLink.AutoSize = $true
        $sourceLink.Text = (Get-SweepText '对应源代码' 'Corresponding source') + " · GitHub / SixthMonkey123 / PineJetty / v$sweepVersion"
        $sourceLink.Add_LinkClicked({ Start-Process -FilePath "https://github.com/SixthMonkey123/PineJetty/tree/v$sweepVersion" })
        $header.Controls.Add($sourceLink)
        foreach ($name in 'LICENSE','NOTICE.md','LICENSES.txt','RustNotices.txt','LLVM-LICENSE.txt') {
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
Add-SweepButton (Get-SweepText '许可与授权' 'License') { [void](Show-PineRegistration) }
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
    if($pending.Count){$tray.ShowBalloonTip(6000,'PineJetty',(($pending | Select-Object -First 3) -join ' / '),'Info')}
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
$tools=New-SweepBar $files 200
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
    Reset-SweepReview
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
# Only a locally verified group can be reviewed. No model result is treated as a path.
function Invoke-SweepOllama([string]$route,$payload) {
    if ($route -notin @('tags','generate')) { throw 'Invalid endpoint' }
    $req=[Net.HttpWebRequest]::Create("http://127.0.0.1:11434/api/$route")
    $req.Proxy=$null
    $req.AllowAutoRedirect=$false
    $req.UseDefaultCredentials=$false
    $req.Timeout=3000
    if ($payload) {
        $req.Timeout=90000
        $req.Method='POST'
        $req.ContentType='application/json'
        $data=[Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 4 -Compress))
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
    if (!$script:verifiedRows -or $modeBox.SelectedIndex -ne 1 -or $script:scanJob) {return}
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
        $purpose=Get-SweepText '选择优先复核的组号。bytes 是留一份后的副本总字节数，copies 是副本数，folders 是目录数。优先看体积大、同目录、有疑似副本名 copy 的组。agentWrite 仅代表写入记录。' 'Pick one group to review first. bytes and copies exclude one retained file. Favor large groups, fewer folders and copy-like names. agentWrite indicates recorded writes only.'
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
        $purpose=Get-SweepText '文件已逐字节核验相同。sameFolder 表示同目录还有相同文件。跨目录时请考虑不同用途。根据副本名 copy、写入记录 agentWrite 建议保留一个文件编号。' 'sameFolder means another match in this folder. Suggest one byte-identical file to keep based on copy names and recorded agent writes.'
    }
    if (!$ids.Count){return}
    $prompt=$purpose+(Get-SweepText '只使用以下数据，不调用工具。无法判断填 0。一句话说明理由，只返回 JSON ' 'Use only the data below and no tools. Use 0 if unsure. Explain briefly. Return only JSON ')+'{"keep":1,"reason":"…"}'+[Environment]::NewLine+($facts -join [Environment]::NewLine)
    $dialog=New-Object Windows.Forms.Form
    $dialog.Text=Get-SweepText '智能查找与复核 · 只读' 'Find and review · Read only'
    $dialog.ClientSize=New-Object Drawing.Size(740,540)
    $dialog.StartPosition='CenterParent'
    $dialog.Font=$form.Font
    $dialog.FormBorderStyle='FixedDialog'
    $dialog.MaximizeBox=$false
    $panel=New-SweepBar $dialog 540
    function Make-SweepTextBox($height,$locked) {
        $box=New-Object Windows.Forms.TextBox
        $box.Multiline=$true
        $box.ScrollBars='Vertical'
        $box.ReadOnly=$locked
        $box.Width=695
        $box.Height=$height
        $panel.Controls.Add($box)
        return $box
    }
    $localOnly=Make-SweepTextBox 96 $true
    $localOnly.Text=(Get-SweepText '本机复核区（不发送）。关闭后可双击列表在资源管理器定位。' 'Local only. Double-click a result in Explorer after closing.')+[Environment]::NewLine+($paths -join [Environment]::NewLine)
    $chooser=New-Object Windows.Forms.ComboBox
    $chooser.DropDownStyle='DropDownList'
    $chooser.Width=360
    $panel.Controls.Add($chooser)
    $manual=Get-SweepText '手动交接' 'manual'
    foreach ($a in (@('Codex') + @($script:agents) | Sort-Object -Unique)) {
        if ($a) {[void]$chooser.Items.Add("Agent: $a · $manual")}
    }
    New-SweepAction $panel (Get-SweepText '检测本机模型' 'Find local models') {
        try {
            foreach ($model in Get-SweepModels) {
                $key="Ollama: $model"
                if (!$chooser.Items.Contains($key)){[void]$chooser.Items.Add($key)}
                $chooser.SelectedItem=$key
            }
            if ($chooser.SelectedIndex -lt 0){$note.Text='No local models'}
        } catch {$note.Text='Ollama unavailable'}
    }
    $note=Make-SweepTextBox 54 $true
    $note.Text=Get-SweepText '请选择接收方或检测本机 Ollama。以下为完整提示。' 'Choose a recipient or find local models. Full prompt below.'
    $preview=Make-SweepTextBox 106 $true
    $preview.Text=$prompt
    $inputBox=Make-SweepTextBox 46 $false
    $outputBox=Make-SweepTextBox 68 $true
    $chooser.Add_SelectedIndexChanged({
        $outputBox.Clear()
        $inputBox.Clear()
        if ($chooser.Text.StartsWith('Ollama: ')) {
            $note.Text="$($chooser.Text) · http://127.0.0.1:11434/api/generate"
        } else {
            $note.Text=$chooser.Text+(Get-SweepText ' · 剪贴板可能同步，手动粘贴后可能由云端处理。将 JSON 粘贴至下方。' ' · Clipboard sync and cloud processing may apply. Paste JSON below.')
        }
    })
    New-SweepAction $panel (Get-SweepText '同意调用本机模型 / 复制给 Agent' 'Allow local call / copy for Agent') {
        if ($chooser.SelectedIndex -lt 0){return}
        if ($chooser.Text.StartsWith('Agent: ')){[Windows.Forms.Clipboard]::SetText($prompt);return}
        $model=$chooser.Text.Substring(8)
        try {
            $dialog.UseWaitCursor=$true
            if (@(Get-SweepModels) -notcontains $model){throw 'Unavailable'}
            $payload=@{model=$model;prompt=$prompt;stream=$false;think=$false;format='json';options=@{temperature=0;num_predict=256}}
            $inputBox.Text=(Invoke-SweepOllama 'generate' $payload).response
            $readButton.PerformClick()
        } catch {$outputBox.Text=Get-SweepText '请求未完成，可继续手动核对。' 'Call failed. Review manually.'}
        finally {$dialog.UseWaitCursor=$false}
    }
    New-SweepAction $panel (Get-SweepText '读取建议' 'Read advice') {
        try {
            $advice=Get-SweepAdvice $inputBox.Text $ids
            $prefix=if (!$advice.keep){Get-SweepText '未确定' 'Uncertain'}elseif ($find){Get-SweepText '优先复核组' 'Review group'}else{Get-SweepText '建议保留' 'Keep'}
            $outputBox.Text="$prefix #$($advice.keep) · $($advice.reason)"
        } catch {$outputBox.Text=Get-SweepText '无效的建议，请人工复核' 'Invalid advice. Review manually.'}
    }
    $readButton=$panel.Controls[$panel.Controls.Count-1]
    [void]$dialog.ShowDialog($form)
    $dialog.Dispose()
}
New-SweepAction $tools (Get-SweepText '智能查找…' 'Find with AI…') {Show-SweepReview $true}
$findWithAI=$tools.Controls[$tools.Controls.Count-1]
New-SweepAction $tools (Get-SweepText '复核选中组…' 'Review group…') {Show-SweepReview $false}
$reviewGroup=$tools.Controls[$tools.Controls.Count-1]
$tools.SetFlowBreak($reviewGroup,$true)
function Reset-SweepReview {
    $script:verifiedRows=$null
    $reviewGroup.Enabled=$false
    $findWithAI.Enabled=$false
}
Reset-SweepReview
$rootsBox.Add_SelectedIndexChanged({Reset-SweepReview})
$modeBox.Add_SelectedIndexChanged({Reset-SweepReview;$fileList.Items.Clear()})
$searchBox.Add_TextChanged({Reset-SweepReview})
$fileList.Add_SelectedIndexChanged({$reviewGroup.Enabled=($null -ne $script:verifiedRows -and $fileList.SelectedItems.Count -gt 0)})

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
function Show-DeepReview {
    $reviewForm=New-Object Windows.Forms.Form
    $reviewForm.Text=Get-SweepText '深度复核 · 只读' 'Deep review · read-only'
    $reviewForm.StartPosition='CenterParent'
    $reviewForm.ClientSize=New-Object Drawing.Size(960,515)
    $reviewForm.Font=$form.Font
    $rows=New-SweepTable $reviewForm @('Agent',(Get-SweepText '类别' 'Kind'),'MB',(Get-SweepText '路径' 'Path')) @(135,152,88,550)
    $notice=New-Object Windows.Forms.Label
    $notice.Dock='Top'
    $notice.Height=48
    $notice.Text=Get-SweepText '正在复核，关闭窗口可停止。' 'Scanning. Close to cancel.'
    $reviewForm.Controls.Add($notice)
    $rows.Add_DoubleClick({
        if($rows.SelectedItems.Count -eq 1){
            $p=[string]$rows.SelectedItems[0].Tag
            if([IO.Directory]::Exists($p) -or [IO.File]::Exists($p)){
                Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('/select,"'+$p+'"')
            }
        }
    })
    $labels=@{offline='离线资源 · 慎选';cache='普通缓存';recovery='快照 · 受保护';extension='旧扩展包';tools='工具输出 · 慎选';logs='日志';crash='崩溃记录'}
    $state=@{job=$null}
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
                    $line.Tag=$item.path
                }
            }
        } finally {$rows.EndUpdate()}
        $notice.Text=(Get-SweepText '双击定位。网页缓存不限时间，其他项按 45 天未用筛选。移走离线资源或工具输出可能影响离线页面或旧会话。跳过 ' 'Double-click to reveal. Caches of all ages, others inactive 45 days. Removing offline data or tool results may affect pages or older chats. Skipped ') + $answer.skipped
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
        if ($reply.error){$summary.Text=$reply.error}
        else {
            $summary.Text=(Get-SweepText '匹配 / 显示 / 跳过 ' 'Matches / shown / skipped ')+"$($reply.total) / $($reply.rows.Count) / $($reply.skipped)"
            if ($modeBox.SelectedIndex -eq 1 -and $reply.rows.Count -gt 1){
                $script:verifiedRows=@($reply.rows)
                $findWithAI.Enabled=$true
            }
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
