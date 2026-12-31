$ErrorActionPreference='Stop'
$zh = $true
$entry = Join-Path $PSScriptRoot '../Windows/PineJetty.ps1'
$errors = $null
$tree = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $entry).Path,[ref]$null,[ref]$errors)
if ($errors) {throw $errors}
$functions = $tree.FindAll({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst]}, $false)
Invoke-Expression ($functions.Extent.Text -join [Environment]::NewLine)
$roots = [Collections.Generic.List[object]]::new()
$base = Join-Path ([IO.Path]::GetTempPath()) ('pj-paths-' + [guid]::NewGuid().ToString('N'))
$local = $env:LOCALAPPDATA
$roaming = $env:APPDATA
try {
    $env:LOCALAPPDATA = Join-Path $base 'Local'
    $env:APPDATA = Join-Path $base 'Roaming'
    $data = Join-Path $env:LOCALAPPDATA 'JianyingPro/User Data'
    $other = Join-Path $base 'D-其他盘/剪映 软件'
    $file = Join-Path $base 'settings/app-paths.json'
    foreach ($dir in 'Cache','CEF/Cache','SupplysStore','Log','Projects','Config','MMKV') {
        [void][IO.Directory]::CreateDirectory((Join-Path $data $dir))
    }
    [void][IO.Directory]::CreateDirectory((Join-Path $other 'User Data/Cache'))
    [void][IO.Directory]::CreateDirectory((Join-Path $other 'User Data/Projects'))
    function Get-EditorLocations([string]$appName) {
        Join-Path $env:LOCALAPPDATA "$appName\User Data"
        Join-Path $env:APPDATA "$appName\User Data"
    }
    Add-EditorDefaults
    if ($roots.Count -ne 4 -or @($roots | Where-Object { !$_.WatchOnly -or $_.Path -match 'Projects|Config|MMKV' }).Count) {throw 'Default detection or exclusions'}
    $program = Join-Path $base 'Install'
    [void][IO.Directory]::CreateDirectory($program)
    [IO.File]::WriteAllText((Join-Path $program 'JianyingPro.exe'),'sample')
    if (@(Get-AppOverrideRoots 'JianyingPro' $program).Count) { throw 'Installation counted as cache' }
    $explicit = Join-Path $other 'User Data/Cache'
    [void][IO.Directory]::CreateDirectory((Join-Path $explicit 'Proxy'))
    if ((Get-AppOverrideRoots 'JianyingPro' $explicit) -ne $explicit) { throw 'Explicit cache lost' }
    $paths = @{JianyingPro=$other}
    Write-AppPaths $file $paths
    $loaded = Read-AppPaths $file
    Apply-AppPaths $loaded
    if ($roots.Count -ne 1 -or $roots[0].Path -ne (Join-Path $other 'User Data/Cache') -or !$roots[0].WatchOnly) {throw 'Manual override'}
    if (!(Test-AppConflict 'Other' @($other)) -or (Test-AppConflict 'JianyingPro' @($other))) {throw 'Nested override'}
    $custom = Join-Path $base 'custom'
    [void][IO.Directory]::CreateDirectory($custom)
    $paths['MyApp']=$custom
    Write-AppPaths $file $paths
    Apply-AppPaths (Read-AppPaths $file)
    if ($roots.Count -ne 2 -or $roots[1].Agent -ne 'MyApp' -or $roots[1].Unavailable) {throw 'Independent saved paths'}
    [IO.Directory]::Delete($custom)
    Apply-AppPaths (Read-AppPaths $file)
    if (!$roots[1].Unavailable) {throw 'Disconnected directory'}
    if (Test-AppLocation ([IO.Path]::GetPathRoot($base))) {throw 'Disk root accepted'}
    Write-AppPaths $file @{}
    $roots.Clear()
    Add-EditorDefaults
    Apply-AppPaths (Read-AppPaths $file)
    if ($roots.Count -ne 4) {throw 'Reset to defaults'}
    'PASS automatic cache detection, exclusions, restart, replacement, overlap, offline path and reset'
} finally {
    $env:LOCALAPPDATA=$local
    $env:APPDATA=$roaming
    if ([IO.Directory]::Exists($base)) { [IO.Directory]::Delete($base,$true) }
}
