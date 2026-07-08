$ErrorActionPreference = 'Stop'

$pluginRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$appName = -join ([char[]](0x5C0F, 0x5C0F, 0x7206, 0x5355))
$desktopExe = Join-Path $env:LOCALAPPDATA "Programs\$appName\$appName.exe"

if (Test-Path -LiteralPath $desktopExe -PathType Leaf) {
  Start-Process -FilePath $desktopExe -ArgumentList @('--plugin-root', "`"$pluginRoot`"") -WindowStyle Hidden
  exit 0
}

Start-Process 'codex://plugins/xiaoxiao-baodan?marketplacePath=C%3A%5CUsers%5C%E7%88%86%E7%88%86%E7%88%86%E7%88%86%5C.agents%5Cplugins%5Cmarketplace.json'
