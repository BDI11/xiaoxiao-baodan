[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [string]$AgentsHome = (Join-Path $env:USERPROFILE ".agents")
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

$pluginName = "codex-local-toolkit"
$sourceRoot = Split-Path -Parent $PSScriptRoot
$manifestPath = Join-Path (Join-Path $sourceRoot ".codex-plugin") "plugin.json"

function Get-FullPath {
  param([string]$Path)
  return [System.IO.Path]::GetFullPath($Path)
}

function Set-ObjectProperty {
  param(
    [object]$Object,
    [string]$Name,
    [object]$Value
  )

  if ($Object.PSObject.Properties.Name -contains $Name) {
    $Object.$Name = $Value
  } else {
    $Object | Add-Member -MemberType NoteProperty -Name $Name -Value $Value
  }
}

function Copy-PathIfExists {
  param(
    [string]$Source,
    [string]$DestinationRoot
  )

  if (Test-Path -LiteralPath $Source) {
    Copy-Item -LiteralPath $Source -Destination $DestinationRoot -Recurse -Force
  }
}

function New-MarketplaceEntry {
  param([string]$Name)

  return [pscustomobject][ordered]@{
    name = $Name
    source = [pscustomobject][ordered]@{
      source = "local"
      path = "./plugins/$Name"
    }
    policy = [pscustomobject][ordered]@{
      installation = "AVAILABLE"
      authentication = "ON_INSTALL"
    }
    category = "Productivity"
  }
}

function Read-Marketplace {
  param([string]$Path)

  if (Test-Path -LiteralPath $Path -PathType Leaf) {
    return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
  }

  return [pscustomobject][ordered]@{
    name = "personal"
    interface = [pscustomobject][ordered]@{
      displayName = "Personal"
    }
    plugins = @()
  }
}

function Write-Utf8NoBom {
  param(
    [string]$Path,
    [string]$Content
  )

  $encoding = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
  throw "Missing plugin manifest: $manifestPath"
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if ($manifest.name -ne $pluginName) {
  throw "Plugin manifest name must be '$pluginName', found '$($manifest.name)'."
}

$pluginsRoot = Join-Path $AgentsHome "plugins"
$destinationRoot = Join-Path $pluginsRoot $pluginName
$pluginsRootFull = Get-FullPath $pluginsRoot
$destinationRootFull = Get-FullPath $destinationRoot

if (-not ($destinationRootFull.Equals($pluginsRootFull, [System.StringComparison]::OrdinalIgnoreCase) -or
    $destinationRootFull.StartsWith($pluginsRootFull.TrimEnd("\") + "\", [System.StringComparison]::OrdinalIgnoreCase))) {
  throw "Refusing to install outside plugin root: $destinationRootFull"
}

if ($PSCmdlet.ShouldProcess($destinationRootFull, "Install local Codex plugin")) {
  New-Item -ItemType Directory -Force -Path $destinationRootFull | Out-Null

  Copy-PathIfExists -Source (Join-Path $sourceRoot ".codex-plugin") -DestinationRoot $destinationRootFull
  Copy-PathIfExists -Source (Join-Path $sourceRoot "skills") -DestinationRoot $destinationRootFull
  Copy-PathIfExists -Source (Join-Path $sourceRoot "scripts") -DestinationRoot $destinationRootFull
  Copy-PathIfExists -Source (Join-Path $sourceRoot "assets") -DestinationRoot $destinationRootFull
  Copy-PathIfExists -Source (Join-Path $sourceRoot "README.md") -DestinationRoot $destinationRootFull
}

$marketplacePath = Join-Path $pluginsRoot "marketplace.json"
if ($PSCmdlet.ShouldProcess($marketplacePath, "Update personal plugin marketplace")) {
  New-Item -ItemType Directory -Force -Path $pluginsRoot | Out-Null

  $marketplace = Read-Marketplace -Path $marketplacePath
  if (-not ($marketplace.PSObject.Properties.Name -contains "name")) {
    Set-ObjectProperty -Object $marketplace -Name "name" -Value "personal"
  }
  if (-not ($marketplace.PSObject.Properties.Name -contains "interface") -or $null -eq $marketplace.interface) {
    Set-ObjectProperty -Object $marketplace -Name "interface" -Value ([pscustomobject][ordered]@{ displayName = "Personal" })
  }
  if (-not ($marketplace.PSObject.Properties.Name -contains "plugins") -or $null -eq $marketplace.plugins) {
    Set-ObjectProperty -Object $marketplace -Name "plugins" -Value @()
  }

  $entry = New-MarketplaceEntry -Name $pluginName
  $existingPlugins = @($marketplace.plugins)
  $updatedPlugins = @()
  $replaced = $false

  foreach ($plugin in $existingPlugins) {
    if ($plugin.name -eq $pluginName) {
      $updatedPlugins += $entry
      $replaced = $true
    } else {
      $updatedPlugins += $plugin
    }
  }

  if (-not $replaced) {
    $updatedPlugins += $entry
  }

  Set-ObjectProperty -Object $marketplace -Name "plugins" -Value $updatedPlugins
  $json = ($marketplace | ConvertTo-Json -Depth 20) + [Environment]::NewLine
  Write-Utf8NoBom -Path $marketplacePath -Content $json
}

Write-Output "Installed $pluginName to $destinationRootFull"
Write-Output "Updated marketplace $marketplacePath"
