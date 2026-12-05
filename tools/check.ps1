<#
.SYNOPSIS
  Format, analyze and test zinwe-business. Optionally build both flavours.

.EXAMPLE
  .\tools\check.ps1          # format + analyze + test
  .\tools\check.ps1 -Build   # ...then debug APKs for dev and prod, one at a time
  .\tools\check.ps1 -Fix     # apply formatting instead of failing on it

.NOTES
  Uses pubspec_overrides.yaml (sibling ../zinwe-member) when it exists.
  Shared packages are checked in zinwe-member (tools\check.ps1 there).
#>
param(
  [switch]$Build,
  [switch]$Fix
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$failed = New-Object System.Collections.Generic.List[string]

function Invoke-Step([string]$Name, [scriptblock]$Command) {
  Write-Host "==> $Name" -ForegroundColor Cyan
  & $Command
  if ($LASTEXITCODE -ne 0) { $failed.Add($Name) }
}

Push-Location $root
try {
  Invoke-Step 'pub get' { flutter pub get }
  if ($Fix) {
    Invoke-Step 'format (fix)' { dart format . }
  } else {
    Invoke-Step 'format' { dart format --set-exit-if-changed . }
  }
  Invoke-Step 'analyze' { flutter analyze --fatal-infos }
  Invoke-Step 'test' { flutter test }
  if ($Build) {
    foreach ($flavor in @('dev', 'prod')) {
      Invoke-Step "build apk debug $flavor" { flutter build apk --debug --flavor $flavor }
    }
  }
} finally {
  Pop-Location
}

if ($failed.Count -gt 0) {
  Write-Host ''
  Write-Host "FAILED: $($failed -join ', ')" -ForegroundColor Red
  exit 1
}
Write-Host ''
Write-Host 'All checks passed.' -ForegroundColor Green
