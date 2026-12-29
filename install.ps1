<#
.SYNOPSIS
  Install or uninstall the agy-progress-tracker Antigravity plugin for T3 Code and/or standalone Antigravity.

.EXAMPLE
  .\install.ps1
  .\install.ps1 -Target All
  .\install.ps1 -Target Standalone
  .\install.ps1 -Uninstall
#>
param(
  [ValidateSet("Auto", "T3Code", "Standalone", "All")]
  [string]$Target = "Auto",
  [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
$PluginName = "agy-progress-tracker"
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Get-TargetConfigDirs {
  param([string]$Mode)
  $dirs = New-Object System.Collections.Generic.List[string]

  $t3Root = Join-Path $env:USERPROFILE ".t3\userdata\providers\antigravity"
  $standaloneCfg = Join-Path $env:USERPROFILE ".gemini\config"

  if ($Mode -in @("Auto", "T3Code", "All")) {
    if (Test-Path $t3Root) {
      Get-ChildItem -Path $t3Root -Directory | ForEach-Object {
        $cfg = Join-Path $_.FullName "config"
        if (Test-Path $cfg) {
          $dirs.Add($cfg)
        }
      }
    }
  }

  if ($Mode -in @("Standalone", "All") -or ($Mode -eq "Auto" -and (Test-Path $standaloneCfg))) {
    if (-not $dirs.Contains($standaloneCfg)) {
      $dirs.Add($standaloneCfg)
    }
  }

  return $dirs
}

$targetDirs = Get-TargetConfigDirs -Mode $Target
if ($targetDirs.Count -eq 0) {
  Write-Error "No Antigravity config directory found. Sign in to Antigravity in T3 Code at least once, or pass -Target Standalone."
  exit 1
}

if ($Uninstall) {
  foreach ($cfg in $targetDirs) {
    $dest = Join-Path (Join-Path $cfg "plugins") $PluginName
    if (Test-Path $dest) {
      Remove-Item -Recurse -Force $dest
      Write-Host "[Removed] $dest" -ForegroundColor Yellow
    } else {
      Write-Host "[Skip] Not installed at $dest" -ForegroundColor DarkGray
    }
  }
  Write-Host "Done. Restart T3 Code or start a new Antigravity thread to apply." -ForegroundColor Green
  exit 0
}

# Verify Node.js runtime required by hooks.json
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if (-not $nodeCmd) {
  Write-Error "Node.js ('node') was not found in PATH. Please install Node.js 18+ first."
  exit 1
}
$nodeVer = & node -v
Write-Host "Detected Node.js: $nodeVer" -ForegroundColor Cyan

$filesToCopy = @(
  "plugin.json",
  "hooks.json",
  "hooks\progress-reminder.mjs",
  "rules\AGENTS.md"
)

foreach ($rel in $filesToCopy) {
  $srcPath = Join-Path $SourceDir $rel
  if (-not (Test-Path $srcPath)) {
    Write-Error "Missing plugin file: $srcPath"
    exit 1
  }
}

foreach ($cfg in $targetDirs) {
  $destRoot = Join-Path (Join-Path $cfg "plugins") $PluginName
  foreach ($rel in $filesToCopy) {
    $srcPath = Join-Path $SourceDir $rel
    $dstPath = Join-Path $destRoot $rel
    $dstParent = Split-Path -Parent $dstPath
    if (-not (Test-Path $dstParent)) {
      New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
    }
    Copy-Item -Path $srcPath -Destination $dstPath -Force
  }

  # Smoke test hook execution from the plugin root (matches Antigravity runtime cwd)
  Push-Location $destRoot
  try {
    $testOut = '{"invocationNum":2,"hookEventName":"PreInvocation"}' | cmd /c "node ./hooks/progress-reminder.mjs"
    if ($LASTEXITCODE -ne 0) {
      throw "Hook smoke test failed with exit code $LASTEXITCODE"
    }
    $parsed = $testOut | ConvertFrom-Json
    if (-not $parsed.injectSteps) {
      throw "Hook smoke test returned unexpected payload: $testOut"
    }
  } finally {
    Pop-Location
  }

  Write-Host "[Installed & Verified] $destRoot" -ForegroundColor Green
}

Write-Host ""
Write-Host "Installation complete! Restart T3 Code or open a new Antigravity thread to activate." -ForegroundColor Green
