# Storage messages stay in this window. Never open a dialog or activate the window on scan.
function Read-UsageLog {
    $script:usageMessages = @()
    $script:usageUnread = $false
    $script:usageChanged = $false
    if (![IO.File]::Exists($script:usageFile)) { return }
    try {
        $saved = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($script:usageFile))
        $script:usageMessages = @($saved.entries | Where-Object { $_.agent -and $_.ticks } | Select-Object -First 100)
        $script:usageUnread = [bool]$saved.unread
    } catch { Write-Warning 'Could not read storage activity.' }
}

function Add-UsageMessage([string]$agent,[long]$size,[long]$delta,[datetime]$now) {
    $level = Get-UsageLevel $size $delta
    if (!$level) { return }
    $growth = $delta -ge 500000000L
    foreach ($entry in $script:usageMessages) {
        if ($entry.agent -eq $agent -and $entry.level -eq $level -and $entry.growth -eq $growth -and
            $entry.ticks -ge $now.AddHours(-4).Ticks -and $entry.ticks -le $now.Ticks) { return }
    }
    $record = [pscustomobject]@{ticks=$now.Ticks;agent=$agent;size=$size;delta=$delta;level=$level;growth=$growth}
    $script:usageMessages = @(@($record) + $script:usageMessages | Select-Object -First 100)
    $script:usageChanged = $true
    $script:usageUnread = $true
}

function Save-UsageLog {
    if (!$script:usageChanged) { return }
    try {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($script:usageFile))
        $json = ConvertTo-Json -InputObject @{entries=$script:usageMessages;unread=$script:usageUnread} -Depth 4 -Compress
        [IO.File]::WriteAllText($script:usageFile,$json)
        $script:usageChanged = $false
    } catch { Write-Warning 'Could not save storage activity.' }
}

function Update-UsageLog {
    if ($usagePanel.Visible) {
        $usageRows.BeginUpdate()
        try {
            $usageRows.Items.Clear()
            foreach ($entry in $script:usageMessages) {
                $time = [datetime]::new([long]$entry.ticks,[DateTimeKind]::Utc).ToLocalTime()
                $item = $usageRows.Items.Add($time.ToString('MM-dd HH:mm'))
                [void]$item.SubItems.Add([string]$entry.agent)
                [void]$item.SubItems.Add(('{0:N2} GB' -f ($entry.size/1e9)))
                [void]$item.SubItems.Add(('{0:+0;-0;0} MB' -f ($entry.delta/1e6)))
            }
            $usageEmpty.Visible = !$usageRows.Items.Count
        } finally { $usageRows.EndUpdate() }
        if ($script:usageUnread) {
            $script:usageUnread = $false
            $script:usageChanged = $true
        }
    }
    $usageButton.Text = $(if ($script:usageUnread) { '● ' } else { '' }) + (Get-SweepText '占用增长日志' 'Storage activity')
    Save-UsageLog
}

function Initialize-UsageLog {
    $script:usageFile = Join-Path $env:LOCALAPPDATA 'PineJetty\usage-log.json'
    Read-UsageLog
    $script:usageButton = New-Object Windows.Forms.Button
    $usageButton.SetBounds(($form.ClientSize.Width-178),0,170,27)
    $usageButton.Anchor = 'Top,Right'
    $usageButton.FlatStyle = 'Flat'
    $usageButton.FlatAppearance.BorderSize = 0
    $form.Controls.Add($usageButton)
    $usageButton.BringToFront()
    $script:usagePanel = New-Object Windows.Forms.Panel
    $usagePanel.Visible = $false
    $usagePanel.SetBounds(($form.ClientSize.Width-532),30,524,320)
    $usagePanel.Anchor = 'Top,Right'
    $usagePanel.BorderStyle = 'FixedSingle'
    $form.Controls.Add($usagePanel)
    $script:usageRows = New-Object Windows.Forms.ListView
    $usageRows.Dock = 'Fill'
    $usageRows.View = 'Details'
    $usageRows.FullRowSelect = $true
    [void]$usageRows.Columns.Add((Get-SweepText '时间' 'Time'),116)
    [void]$usageRows.Columns.Add((Get-SweepText '应用' 'App'),165)
    [void]$usageRows.Columns.Add((Get-SweepText '占用' 'Usage'),99)
    [void]$usageRows.Columns.Add((Get-SweepText '24h 变化' '24h change'),113)
    $usagePanel.Controls.Add($usageRows)
    $script:usageEmpty = New-Object Windows.Forms.Label
    $usageEmpty.Text = Get-SweepText '暂无监控消息' 'No storage activity yet'
    $usageEmpty.Dock = 'Fill'
    $usageEmpty.TextAlign = 'MiddleCenter'
    $usagePanel.Controls.Add($usageEmpty)
    $usageEmpty.BringToFront()
    $usageButton.Add_Click({
        $usagePanel.Visible = !$usagePanel.Visible
        $usagePanel.BringToFront()
        Update-UsageLog
    })
    $tabs.Add_SelectedIndexChanged({ $usagePanel.Hide() })
    $form.Add_VisibleChanged({ if (!$form.Visible) { $usagePanel.Hide() } })
    Update-UsageLog
}
