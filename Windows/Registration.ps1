# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
$pineFile=Join-Path $env:LOCALAPPDATA 'PineJetty\PJ-1.2.txt'
$pineScopes=@('internal','freelance','service','distribution','integration','hosting')
function Test-PineToken([string]$token) {
    $invalid=[pscustomobject]@{State='invalid';Ref='';Expires='';Summary=''}
    if (!$token -or $token.Length -gt 1024) {return $invalid}
    $p=$token.Split('|')
    if ($p.Count -ne 6 -or $p[0] -cne 'PJ-1.2' -or $p[1] -cnotmatch '^PJ12-[0-9A-F]{20}$') {return $invalid}
    if ($p[2] -cnotmatch '^\d{4}-\d{2}-\d{2}$' -or $p[3] -cnotmatch '^\d{4}-\d{2}-\d{2}$') {return $invalid}
    $issued=[DateTime]::MinValue
    $expires=[DateTime]::MinValue
    $inv=[Globalization.CultureInfo]::InvariantCulture
    if (![DateTime]::TryParseExact($p[2],'yyyy-MM-dd',$inv,[Globalization.DateTimeStyles]::None,[ref]$issued)) {return $invalid}
    if (![DateTime]::TryParseExact($p[3],'yyyy-MM-dd',$inv,[Globalization.DateTimeStyles]::None,[ref]$expires)) {return $invalid}
    if ($issued -gt $expires) {return $invalid}
    $scopes=$p[4].Split(',')
    if ($scopes.Count -lt 1 -or $scopes.Count -gt 6) {return $invalid}
    $seen=@{}
    foreach ($sc in $scopes) {
        if ($pineScopes -cnotcontains $sc -or $seen.ContainsKey($sc)) {return $invalid}
        $seen[$sc]=$true
    }
    $rsa=[Security.Cryptography.RSA]::Create()
    try {
        $rsa.FromXmlString('<RSAKeyValue><Modulus>qBkkRnFl/uVnORsCHOtwyNxjYcDJHd1hWkOylAi+VrE+n8IVk6VJPqe+uySQFfDDQ9pfmcHzFpkD9v7TnHzm3KFgPLU0+kDOG147g0/v/KdrWBKevboB78VL0p4WSNaDcoBoBy0tSk2GEuSl16YqQx51xjIuv2IfzgvkFESFixZiVjJsYSZvoYmOqSizTQzmL6Nuchzs1T92XPjFxCzBltUyBhzTYSvrKwjqdKtTF1NVGeLQzlgGC7FJmSVUPLicDOhp0cyzb8MidM8F248oXpvJViRZHqvIsborvNAhlnnkeaYFyMn2g6CsZKvLAFZwi4CisDsmMWSGbsGTLtcJPQ==</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>')
        $body=[Text.Encoding]::UTF8.GetBytes(($p[0..4] -join '|'))
        if (!$rsa.VerifyData($body,[Convert]::FromBase64String($p[5]),[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
            return $invalid
        }
    } catch {return $invalid} finally {$rsa.Dispose()}
    if ([DateTime]::Today -gt $expires.Date) {
        return [pscustomobject]@{State='expired';Ref=$p[1];Expires=$p[3];Summary=(Get-SweepText ("商业授权已于 $($p[3]) 到期") ("License expired on $($p[3])"))}
    }
    return [pscustomobject]@{State='valid';Ref=$p[1];Expires=$p[3];Summary=($p[1]+' · '+(Get-SweepText '商业授权 · 有效期至' 'Commercial · Valid through')+' '+$p[3])}
}
function Get-PineReceipt([string]$token) {
    $res=Test-PineToken $token
    if ($res.State -eq 'valid') {return $res.Summary}
}
function Get-PineStatus {
    if ([IO.File]::Exists($pineFile)) {
        $saved=[IO.File]::ReadAllText($pineFile).Trim()
        if ($saved -ceq 'personal') {return (Get-SweepText '个人非商用' 'Personal use')}
        $res=Test-PineToken $saved
        if ($res.State -eq 'valid' -or $res.State -eq 'expired') {return $res.Summary}
    }
}
function Test-PineRegistration {
    if (![IO.File]::Exists($pineFile)) {return $false}
    $saved=[IO.File]::ReadAllText($pineFile).Trim()
    if ($saved -ceq 'personal') {return $true}
    return ((Test-PineToken $saved).State -eq 'valid')
}
function Show-PineRegistration {
    $dialog=New-Object Windows.Forms.Form
    try {
        $dialog.Text='PineJetty · TidyDock Lab'
        $dialog.StartPosition='CenterScreen'
        $dialog.Font=New-Object Drawing.Font('Microsoft YaHei UI',10)
        $dialog.AutoScaleMode='Font'
        $dialog.ClientSize=New-Object Drawing.Size(580,330)
        $dialog.FormBorderStyle='FixedDialog'
        $dialog.MaximizeBox=$false
        $info=New-Object Windows.Forms.Label
        $info.SetBounds(22,18,536,118)
        $status=Get-PineStatus
        if (!$status) {$status=(Get-SweepText '未选择' 'Not selected')}
        $info.Text=(Get-SweepText '青松坞 · 许可与授权' 'License')+'    '+$status+[Environment]::NewLine+(Get-SweepText '仅个人非商用免费。企业内部使用、个人接单、分发转售、嵌入集成与托管服务均须先申请并付费获取 1 年期商用授权码，离线验证。选择用途即同意使用许可。' 'Free for personal noncommercial use only. Any enterprise, freelance, distribution, resale, embedding, or hosting use requires a paid 1-year license code verified offline. Choosing a use accepts the terms.')
        $dialog.Controls.Add($info)
        $code=New-Object Windows.Forms.TextBox
        $code.SetBounds(22,145,536,32)
        $code.MaxLength=1200
        $dialog.Controls.Add($code)
        function Add-PineChoice($name,$x,$y,$handler) {
            $btn=New-Object Windows.Forms.Button
            $btn.SetBounds($x,$y,260,44)
            $btn.Text=$name
            $btn.Add_Click($handler)
            $dialog.Controls.Add($btn)
        }
        Add-PineChoice (Get-SweepText '个人非商用' 'Personal noncommercial') 22 194 {$dialog.Tag='personal';$dialog.DialogResult='OK'}
        Add-PineChoice (Get-SweepText '验证商用授权码' 'Verify license code') 298 194 {
            $res=Test-PineToken $code.Text.Trim()
            if ($res.State -eq 'valid') {$dialog.Tag=$code.Text.Trim();$dialog.DialogResult='OK'}
            elseif ($res.State -eq 'expired') {[void][Windows.Forms.MessageBox]::Show((Get-SweepText ("授权码已于 $($res.Expires) 到期，请续费获取新的 1.2 授权码，或切换为个人非商用。") ("License expired on $($res.Expires). Renew for a new 1.2 code or switch to personal use.")))}
            else {[void][Windows.Forms.MessageBox]::Show((Get-SweepText '授权码无效，请粘贴由 TidyDock Lab 签发的完整 1.2 商用授权码。' 'Invalid code. Paste a complete 1.2 commercial license code issued by TidyDock Lab.'))}
        }
        Add-PineChoice (Get-SweepText '申请商用/转售授权' 'Request commercial license') 22 252 {Start-Process -FilePath 'https://www.tidydocklab.com/register/'}
        Add-PineChoice (Get-SweepText '阅读许可' 'Read terms') 298 252 {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\notepad.exe') -ArgumentList ('"'+(Join-Path $PSScriptRoot 'LICENSE')+'"')
        }
        if ($dialog.ShowDialog() -ne 'OK') {return $false}
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($pineFile))
        [IO.File]::WriteAllText($pineFile,[string]$dialog.Tag)
        return (Test-PineRegistration)
    } finally {$dialog.Dispose()}
}
