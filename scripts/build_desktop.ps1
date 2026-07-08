[CmdletBinding()]
param(
  [string]$PluginRoot = "",
  [string]$RuntimeRoot = (Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\dependencies")
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

function Resolve-ExistingFile {
  param(
    [string]$Primary,
    [string]$FallbackCommand
  )

  if (Test-Path -LiteralPath $Primary -PathType Leaf) {
    return (Resolve-Path -LiteralPath $Primary).Path
  }

  $fallback = Get-Command $FallbackCommand -ErrorAction SilentlyContinue
  if ($fallback) {
    return $fallback.Source
  }

  throw "Missing required executable: $Primary or $FallbackCommand"
}

if ([string]::IsNullOrWhiteSpace($PluginRoot)) {
  $PluginRoot = Join-Path $PSScriptRoot ".."
}
$PluginRoot = (Resolve-Path -LiteralPath $PluginRoot).Path
$AppName = -join ([char[]](0x5C0F, 0x5C0F, 0x7206, 0x5355))
$nodeBin = Join-Path $RuntimeRoot "node\bin"
$pnpm = Resolve-ExistingFile -Primary (Join-Path $RuntimeRoot "bin\pnpm.cmd") -FallbackCommand "pnpm"
$python = Resolve-ExistingFile -Primary (Join-Path $RuntimeRoot "python\python.exe") -FallbackCommand "python"
$env:PATH = "$nodeBin;$(Join-Path $RuntimeRoot "bin");$env:PATH"

$frontendRoot = Join-Path $PluginRoot "frontend"
$desktopRoot = Join-Path $PluginRoot "desktop"
$venvRoot = Join-Path $PluginRoot ".venv-desktop"
$venvPython = Join-Path $venvRoot "Scripts\python.exe"

Push-Location $frontendRoot
try {
  & $pnpm install
  & $pnpm build
} finally {
  Pop-Location
}

if (-not (Test-Path -LiteralPath $venvPython -PathType Leaf)) {
  & $python -m venv $venvRoot
}

& $venvPython -m pip install --upgrade pip
& $venvPython -m pip install -r (Join-Path $desktopRoot "requirements.txt")

$iconPath = Join-Path $PluginRoot "assets\xiaoxiao-baodan.ico"
$appPath = Join-Path $desktopRoot "app.py"
$distPath = Join-Path $PluginRoot "dist"
$workPath = Join-Path $PluginRoot "build\pyinstaller"

& $venvPython -m PyInstaller `
  --noconfirm `
  --clean `
  --windowed `
  --name $AppName `
  --icon $iconPath `
  --distpath $distPath `
  --workpath $workPath `
  --paths $desktopRoot `
  --hidden-import xiaoxiao_api `
  --add-data "$(Join-Path $PluginRoot "frontend\dist");frontend\dist" `
  --add-data "$(Join-Path $PluginRoot "assets");assets" `
  --add-data "$(Join-Path $PluginRoot "scripts");scripts" `
  --add-data "$(Join-Path $PluginRoot "modules");modules" `
  $appPath

$analysisPath = Join-Path $workPath "$AppName\Analysis-00.toc"
if (-not (Test-Path -LiteralPath $analysisPath -PathType Leaf)) {
  throw "PyInstaller analysis output not found: $analysisPath"
}
if (-not (Select-String -LiteralPath $analysisPath -Pattern "xiaoxiao_api" -Quiet)) {
  throw "PyInstaller did not bundle xiaoxiao_api."
}

Write-Output "Built desktop app: $(Join-Path $distPath "$AppName\$AppName.exe")"
