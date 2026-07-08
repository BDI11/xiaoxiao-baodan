[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$Version,

  [string]$Owner = "BDI11",
  [string]$Repo = "xiaoxiao-baodan",
  [string]$PluginRoot = ""
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($PluginRoot)) {
  $PluginRoot = Join-Path $PSScriptRoot ".."
}
$PluginRoot = (Resolve-Path -LiteralPath $PluginRoot).Path

$AppName = -join ([char[]](0x5C0F, 0x5C0F, 0x7206, 0x5355))
$buildRoot = Join-Path $PluginRoot "dist\$AppName"
if (-not (Test-Path -LiteralPath $buildRoot -PathType Container)) {
  throw "Build output not found. Run scripts\build_desktop.ps1 first."
}

$releaseRoot = Join-Path $PluginRoot "release"
New-Item -ItemType Directory -Path $releaseRoot -Force | Out-Null

$zipPath = Join-Path $releaseRoot "xiaoxiao-baodan-$Version.zip"
if (Test-Path -LiteralPath $zipPath) {
  Remove-Item -LiteralPath $zipPath -Force
}

Compress-Archive -LiteralPath $buildRoot -DestinationPath $zipPath -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$assetUrl = "https://github.com/$Owner/$Repo/releases/download/v$Version/xiaoxiao-baodan-$Version.zip"

$update = [ordered]@{
  version = $Version
  url = $assetUrl
  sha256 = $hash
  notes = "$AppName $Version"
  publishedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
}
$updatePath = Join-Path $releaseRoot "update.json"
$update | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $updatePath -Encoding UTF8

Write-Output "Release zip: $zipPath"
Write-Output "SHA256: $hash"
Write-Output "Update manifest: $updatePath"
