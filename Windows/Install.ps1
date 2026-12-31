# SPDX-License-Identifier: LicenseRef-PineJetty-1.2
# See LICENSES.txt for the original MIT grant on earlier code.
# Per-user installer. Portable copies remain under the user's control.
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:LOCALAPPDATA 'Programs'
$target = Join-Path $root 'AgentSweep'
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$link = Join-Path $desktop 'PineJetty.lnk'
$runtime = @('CommonApps.json','UsageLog.ps1','MonitorRuntime.ps1','pinejetty_license.dll','LicenseNotices.txt','PineJetty.cmd','PineJetty.ps1','PineJetty.ico','Registration.ps1','Safety.ps1','Workspace.ps1','agentsweep-core.exe','build.txt')
$licenses = @('LICENSE','NOTICE.md','LICENSES.txt','RustNotices.txt')
$required = $runtime + $licenses
$docs = @('README.md','PRIVACY.md','SECURITY.md','WORKSPACE.md','LLVM-LICENSE.txt')
$guard = New-Object System.Threading.Mutex($false,'Local\org.agentsweep.desktop')
try { $owned = $guard.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (!$owned) { throw '请先从托盘退出 PineJetty。Quit PineJetty from the tray first.' }
$stage = Join-Path $root ('PineJetty-stage-' + [Guid]::NewGuid())
$previous = Join-Path $root ('PineJetty-old-' + [Guid]::NewGuid())
try {
    $running = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" |
        Where-Object { $_.CommandLine -match '(?i)[\\/](?:AgentSweep|PineJetty)\.ps1(?:["\s]|$)' }
    if ($running) { throw '请先退出便携版。Quit the portable copy first.' }
    foreach ($name in $required) {
        if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)) { throw "Missing $name" }
    }
    $build = [int](Get-Content -LiteralPath (Join-Path $PSScriptRoot 'build.txt') -Raw)
    $existing = Test-Path -LiteralPath $target
    if ($existing) {
        $marker = Join-Path $target '.agentsweep-install'
        if (((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            !(Test-Path -LiteralPath $marker) -or
            (Get-Content -LiteralPath $marker -Raw).Trim() -ne 'org.agentsweep.desktop') {
            throw "Unrecognized installation folder $target"
        }
        if ([int](Get-Content -LiteralPath (Join-Path $target 'build.txt') -Raw) -gt $build) {
            throw 'A newer version is installed.'
        }
        foreach ($entry in Get-ChildItem -LiteralPath $target -Force) {
            if ($entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                $entry.Name -notin ($required + $docs + @('.agentsweep-install','AgentSweep.cmd','AgentSweep.ico','AgentSweep.ps1'))) {
                throw "Unknown file in installation folder $($entry.Name)"
            }
        }
    }
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($link)
    $launcher = Join-Path $target 'PineJetty.cmd'
    if ((Test-Path -LiteralPath $link) -and $shortcut.TargetPath -ne $launcher) {
        throw "Existing shortcut points elsewhere $link"
    }
    [void](New-Item -Type Directory -Path $stage -Force)
    foreach ($name in ($required + $docs)) {
        $from = Join-Path $PSScriptRoot $name
        if ($name -in $required -or (Test-Path -LiteralPath $from -PathType Leaf)) {
            Copy-Item -LiteralPath $from -Destination $stage
            if ((Get-FileHash -LiteralPath $from).Hash -ne (Get-FileHash -LiteralPath (Join-Path $stage $name)).Hash) {
                throw "Copy failed $name"
            }
        }
    }
    Set-Content -LiteralPath (Join-Path $stage '.agentsweep-install') -Value 'org.agentsweep.desktop' -Encoding ASCII
    if ($existing) { [IO.Directory]::Move($target,$previous) }
    $placed = $false
    try {
        [IO.Directory]::Move($stage,$target)
        $placed = $true
        $shortcut.TargetPath = $launcher
        $shortcut.WorkingDirectory = $target
        $shortcut.IconLocation = (Join-Path $target 'PineJetty.ico') + ',0'
        $shortcut.Save()
        $oldLink = Join-Path $desktop 'AgentSweep.lnk'
        if ((Test-Path -LiteralPath $oldLink) -and ($shell.CreateShortcut($oldLink).TargetPath -eq (Join-Path $target 'AgentSweep.cmd'))) {
            Remove-Item -LiteralPath $oldLink -ErrorAction SilentlyContinue
        }
    } catch {
        if ($placed) { [IO.Directory]::Move($target,$stage) }
        if ($existing) { [IO.Directory]::Move($previous,$target) }
        throw
    }
    if ($existing) { Remove-Item -LiteralPath $previous -Recurse -Force }
} finally {
    $guard.ReleaseMutex()
    $guard.Dispose()
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
Start-Process -FilePath $link
