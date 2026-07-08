[CmdletBinding()]
param(
  [string]$PluginRoot = "",
  [string]$InstallRoot = ""
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

function Test-IsBelow {
  param(
    [string]$Path,
    [string]$Parent
  )

  $fullPath = [System.IO.Path]::GetFullPath($Path)
  $fullParent = [System.IO.Path]::GetFullPath($Parent).TrimEnd('\', '/')
  return $fullPath.Equals($fullParent, [System.StringComparison]::OrdinalIgnoreCase) -or
    $fullPath.StartsWith($fullParent + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)
}

if ([string]::IsNullOrWhiteSpace($PluginRoot)) {
  $PluginRoot = Join-Path $PSScriptRoot ".."
}
$PluginRoot = (Resolve-Path -LiteralPath $PluginRoot).Path
$AppName = -join ([char[]](0x5C0F, 0x5C0F, 0x7206, 0x5355))
if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
  $InstallRoot = Join-Path $env:LOCALAPPDATA "Programs\$AppName"
}
$buildRoot = Join-Path $PluginRoot "dist\$AppName"
if (-not (Test-Path -LiteralPath $buildRoot -PathType Container)) {
  throw "Build output not found. Run scripts\build_desktop.ps1 first."
}

$programsRoot = Join-Path $env:LOCALAPPDATA "Programs"
$InstallRoot = [System.IO.Path]::GetFullPath($InstallRoot)
if (-not (Test-IsBelow -Path $InstallRoot -Parent $programsRoot)) {
  throw "InstallRoot must be inside $programsRoot"
}

if (Test-Path -LiteralPath $InstallRoot) {
  Remove-Item -LiteralPath $InstallRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $InstallRoot | Out-Null
Copy-Item -Path (Join-Path $buildRoot "*") -Destination $InstallRoot -Recurse -Force

$exePath = Join-Path $InstallRoot "$AppName.exe"
if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
  throw "Installed executable not found: $exePath"
}

$desktop = [Environment]::GetFolderPath("DesktopDirectory")
$shortcutPath = Join-Path $desktop "$AppName.lnk"
$iconPath = Join-Path $InstallRoot "_internal\assets\xiaoxiao-baodan.ico"
if (-not (Test-Path -LiteralPath $iconPath -PathType Leaf)) {
  $iconPath = Join-Path $PluginRoot "assets\xiaoxiao-baodan.ico"
}

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $exePath
$shortcut.Arguments = "--plugin-root `"$PluginRoot`""
$shortcut.WorkingDirectory = $InstallRoot
$shortcut.IconLocation = "$iconPath,0"
$shortcut.Description = "$AppName desktop plugin workbench"
$shortcut.Save()

Write-Output "Installed: $exePath"
Write-Output "Shortcut: $shortcutPath"
