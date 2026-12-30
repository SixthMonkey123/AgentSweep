# The packaged module must match the client. Never search PATH for it.
$modulePath = Join-Path $PSScriptRoot 'pinejetty_license.dll'
if (![IO.File]::Exists($modulePath)) {
    $modulePath = Join-Path $PSScriptRoot '..\Runtime\pinejetty_license.dll'
}
$modulePath = [IO.Path]::GetFullPath($modulePath)
if ((Get-FileHash -LiteralPath $modulePath -Algorithm SHA256 -ErrorAction Stop).Hash -ne '627a0071b23db243950c43bc4d114ce3eea832156906312eeda13ffac1726d24') {
    throw 'PineJetty monitor module mismatch. Reinstall the full package.'
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class PineScheduler {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    static extern IntPtr LoadLibraryExW(string file, IntPtr reserved, uint flags);
    [DllImport("kernel32.dll", ExactSpelling=true)]
    static extern IntPtr GetProcAddress(IntPtr module, string name);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int Schedule([In] byte[] input, UIntPtr n, [Out] byte[] output, UIntPtr size);
    static Schedule schedule;
    public static void Load(string path) {
        IntPtr module = LoadLibraryExW(path, IntPtr.Zero, 0x800);
        if (module == IntPtr.Zero) throw new System.ComponentModel.Win32Exception();
        IntPtr fn = GetProcAddress(module, "pj_schedule_v1");
        schedule = (Schedule)Marshal.GetDelegateForFunctionPointer(fn, typeof(Schedule));
    }
    public static string Request(string json) {
        byte[] input = Encoding.UTF8.GetBytes(json);
        UIntPtr n = new UIntPtr((uint)input.Length);
        int count = schedule(input,n,null,UIntPtr.Zero);
        if (count <= 0 || count > 33554432) return null;
        byte[] output = new byte[count];
        if (schedule(input,n,output,new UIntPtr((uint)count)) != count) return null;
        return Encoding.UTF8.GetString(output);
    }
}
'@ -ErrorAction Stop
[PineScheduler]::Load($modulePath)
function Invoke-PinePlan([string]$Token,[object[]]$Items=@()) {
    $json = ConvertTo-Json -InputObject @{token=$Token;items=$Items} -Depth 6 -Compress
    $reply = [PineScheduler]::Request($json)
    if ($reply) { ConvertFrom-Json -InputObject $reply }
}
function Get-PineTarget($root) {
    if ($root.Agent -eq (Get-SweepText '自选目录' 'Custom')) {
        $path = [IO.Path]::GetFullPath($root.Path).ToUpperInvariant()
        return @{id=('path:'+$path);folder=$true;extra=@($path)}
    }
    return @{id=(Get-MonitorGroup $root.Agent);folder=$false;extra=@()}
}
function Get-PineSchedule($addition=$null) {
    $items = [ordered]@{}
    foreach ($r in $roots) {
        $target = Get-PineTarget $r
        $items[$target.id] = $target
    }
    if ($addition) { $items[$addition.id] = $addition }
    $token = [IO.File]::ReadAllText($pineFile).Trim()
    Invoke-PinePlan -Token $token -Items @($items.Values)
}
function Confirm-PineAddition($target) {
    if ((Get-PineSchedule $target).complete) { return $true }
    $answer = [Windows.Forms.MessageBox]::Show((Get-SweepText '当前监控名额不足。选择“是”管理监控，“否”打开 Pro 授权。' 'No slots available. Yes to manage monitors, No for Pro licensing.'),'PineJetty','YesNoCancel')
    if ($answer -eq 'Yes') { Set-MonitorEditing $true }
    if ($answer -eq 'No' -and (Show-PineRegistration)) { Show-SweepFolders }
    return $false
}
function Update-PineSchedule {
    $plan = Get-PineSchedule
    $script:allowed = @{}
    $active = @{}
    foreach ($item in $plan.active) { $active[$item.id]=$true }
    for ($i=0; $i -lt $roots.Count; $i++) {
        $target = Get-PineTarget $roots[$i]
        $row = $list.Items[$i]
        if ($active[$target.id]) {
            $script:allowed[$roots[$i].Path]=$true
            $row.SubItems[1].Text='…'
            $row.ForeColor=$list.ForeColor
        } else {
            $row.SubItems[1].Text=Get-SweepText '已暂停' 'Paused'
            $row.ForeColor=[Drawing.Color]::Gray
        }
    }
    $limit = if ($null -eq $plan.limit) { '∞ · Pro' } else { [string]$plan.limit }
    $quotaLabel.Text = if (!$plan) { Get-SweepText '监控组件不可用' 'Monitor unavailable' }
        elseif ($plan.state -in 'expired','invalid') { Get-SweepText '请验证授权' 'Check license' }
        else { (Get-SweepText '监控项 ' 'Monitors ') + $plan.used + ' / ' + $limit }
}
