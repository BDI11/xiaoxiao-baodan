[CmdletBinding()]
param(
  [string]$CodexHome = (Join-Path $env:USERPROFILE ".codex"),
  [string]$AgentsHome = (Join-Path $env:USERPROFILE ".agents"),
  [switch]$Json
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

function Get-FullPath {
  param([string]$Path)
  return [System.IO.Path]::GetFullPath($Path)
}

function Test-IsBelow {
  param(
    [string]$Path,
    [string]$Parent
  )

  if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Parent)) {
    return $false
  }

  $fullPath = Get-FullPath $Path
  $fullParent = (Get-FullPath $Parent).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
  return $fullPath.Equals($fullParent, [System.StringComparison]::OrdinalIgnoreCase) -or
    $fullPath.StartsWith($fullParent + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-PluginManifestCandidates {
  param([string[]]$Roots)

  $seen = @{}

  foreach ($root in $Roots) {
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
      continue
    }

    Get-ChildItem -LiteralPath $root -Recurse -Filter "plugin.json" -ErrorAction SilentlyContinue | ForEach-Object {
      if ($_.Directory -and $_.Directory.Name -eq ".codex-plugin") {
        $pluginRoot = Split-Path -Parent $_.Directory.FullName
        $key = (Get-FullPath $pluginRoot).ToLowerInvariant()

        if (-not $seen.ContainsKey($key)) {
          $seen[$key] = $true
          [pscustomobject]@{
            PluginRoot = $pluginRoot
            ManifestPath = $_.FullName
          }
        }
      }
    }
  }
}

function Get-SourceType {
  param(
    [string]$PluginRoot,
    [string]$CodexHome,
    [string]$AgentsHome
  )

  $cacheRoot = Join-Path (Join-Path $CodexHome "plugins") "cache"
  $vendorRoot = Join-Path $CodexHome "vendor_imports"
  $personalMarketplaceRoot = Join-Path (Join-Path $CodexHome "marketplaces") "personal"
  $agentsPluginsRoot = Join-Path $AgentsHome "plugins"
  $fullRoot = Get-FullPath $PluginRoot

  if ((Test-IsBelow -Path $fullRoot -Parent $cacheRoot) -and ($fullRoot -match "\\openai-[^\\]+\\")) {
    return "OfficialCache"
  }

  if (Test-IsBelow -Path $fullRoot -Parent $agentsPluginsRoot) {
    return "PersonalLocal"
  }

  if (Test-IsBelow -Path $fullRoot -Parent $vendorRoot) {
    return "ImportedLocalReview"
  }

  if (Test-IsBelow -Path $fullRoot -Parent $personalMarketplaceRoot) {
    return "MarketplaceManagedReview"
  }

  return "UnknownReview"
}

function Get-PackageDecision {
  param([string]$SourceType)

  switch ($SourceType) {
    "OfficialCache" {
      return [pscustomobject]@{
        Packageable = $false
        Reason = "Official cache; do not copy or bypass authentication."
      }
    }
    "PersonalLocal" {
      return [pscustomobject]@{
        Packageable = $true
        Reason = "Personal local plugin; package if you own the content."
      }
    }
    "ImportedLocalReview" {
      return [pscustomobject]@{
        Packageable = $false
        Reason = "Imported content; review license and source before packaging."
      }
    }
    "MarketplaceManagedReview" {
      return [pscustomobject]@{
        Packageable = $false
        Reason = "Marketplace-managed copy; prefer original source and license review."
      }
    }
    default {
      return [pscustomobject]@{
        Packageable = $false
        Reason = "Unknown source; review ownership and license before packaging."
      }
    }
  }
}

function Get-SkillCount {
  param([string]$PluginRoot)

  $skillsRoot = Join-Path $PluginRoot "skills"
  if (-not (Test-Path -LiteralPath $skillsRoot -PathType Container)) {
    return 0
  }

  return @(
    Get-ChildItem -LiteralPath $skillsRoot -Directory -ErrorAction SilentlyContinue |
      Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "SKILL.md") -PathType Leaf }
  ).Count
}

function Escape-MarkdownCell {
  param([object]$Value)

  if ($null -eq $Value) {
    return ""
  }

  return ([string]$Value).Replace("|", "/").Replace("`r", " ").Replace("`n", " ")
}

function Get-JsonPropertyValue {
  param(
    [object]$Object,
    [string]$Name,
    [object]$DefaultValue = $null
  )

  if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
    return $Object.$Name
  }

  return $DefaultValue
}

function Read-PluginManifest {
  param([string]$ManifestPath)

  try {
    return [pscustomobject]@{
      Manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
      Error = ""
    }
  } catch {
    return [pscustomobject]@{
      Manifest = $null
      Error = $_.Exception.Message
    }
  }
}

$roots = @(
  (Join-Path $AgentsHome "plugins"),
  (Join-Path (Join-Path $CodexHome "plugins") "cache"),
  (Join-Path $CodexHome "vendor_imports"),
  (Join-Path (Join-Path $CodexHome "marketplaces") "personal")
)

$results = @(
  Get-PluginManifestCandidates -Roots $roots | ForEach-Object {
    $manifestResult = Read-PluginManifest -ManifestPath $_.ManifestPath
    $manifest = $manifestResult.Manifest
    $manifestError = $manifestResult.Error
    $sourceType = Get-SourceType -PluginRoot $_.PluginRoot -CodexHome $CodexHome -AgentsHome $AgentsHome
    $decision = Get-PackageDecision -SourceType $sourceType
    $manifestName = Get-JsonPropertyValue -Object $manifest -Name "name"
    $manifestVersion = Get-JsonPropertyValue -Object $manifest -Name "version" -DefaultValue ""
    $manifestMcpServers = Get-JsonPropertyValue -Object $manifest -Name "mcpServers"
    $manifestApps = Get-JsonPropertyValue -Object $manifest -Name "apps"
    $name = if ($manifestName) { [string]$manifestName } else { Split-Path -Leaf $_.PluginRoot }
    $version = if ($manifestVersion) { [string]$manifestVersion } else { "" }
    $hasManifestError = -not [string]::IsNullOrWhiteSpace($manifestError)
    $status = if ($hasManifestError) { "ManifestError" } elseif ([bool]$decision.Packageable) { "Ready" } else { "ReviewOnly" }
    $reason = if ($hasManifestError) {
      "Manifest could not be parsed; fix plugin.json before packaging."
    } else {
      $decision.Reason
    }

    [pscustomobject]@{
      name = $name
      version = $version
      sourceType = $sourceType
      status = $status
      packageable = ([bool]$decision.Packageable -and -not $hasManifestError)
      reason = $reason
      error = $manifestError
      path = Get-FullPath $_.PluginRoot
      skillsCount = Get-SkillCount -PluginRoot $_.PluginRoot
      hasMcp = [bool]($manifestMcpServers -or (Test-Path -LiteralPath (Join-Path $_.PluginRoot ".mcp.json") -PathType Leaf))
      hasApps = [bool]($manifestApps -or (Test-Path -LiteralPath (Join-Path $_.PluginRoot ".app.json") -PathType Leaf))
    }
  } | Sort-Object sourceType, name, path
)

if ($Json) {
  $results | ConvertTo-Json -Depth 8
  exit 0
}

if ($results.Count -eq 0) {
  Write-Output "No local Codex plugin manifests found."
  exit 0
}

Write-Output "| source | name | status | packageable | skills | mcp | apps | path | reason | error |"
Write-Output "| --- | --- | --- | --- | ---: | --- | --- | --- | --- | --- |"

foreach ($result in $results) {
  $cells = @(
    (Escape-MarkdownCell $result.sourceType),
    (Escape-MarkdownCell $result.name),
    (Escape-MarkdownCell $result.status),
    (Escape-MarkdownCell $result.packageable),
    (Escape-MarkdownCell $result.skillsCount),
    (Escape-MarkdownCell $result.hasMcp),
    (Escape-MarkdownCell $result.hasApps),
    (Escape-MarkdownCell $result.path),
    (Escape-MarkdownCell $result.reason),
    (Escape-MarkdownCell $result.error)
  )
  Write-Output ("| " + ($cells -join " | ") + " |")
}
