<#
.SYNOPSIS
  Format, analyze and test zinwe-business. Optionally build both flavours.

.EXAMPLE
  .\tools\check.ps1          # format + analyze + test
  .\tools\check.ps1 -Build   # ...then debug APKs for dev and prod, one at a time
  .\tools\check.ps1 -Fix     # apply formatting instead of failing on it
  .\tools\check.ps1 -Release # ...plus a prod release APK and its permissions (aapt2)

.NOTES
  Uses pubspec_overrides.yaml (sibling ../zinwe-member) when it exists.
  Shared packages are checked in zinwe-member (tools\check.ps1 there).
#>
param(
  [switch]$Build,
  [switch]$Fix,
  [switch]$Release
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$failed = New-Object System.Collections.Generic.List[string]

function Invoke-Step([string]$Name, [scriptblock]$Command) {
  Write-Host "==> $Name" -ForegroundColor Cyan
  & $Command
  if ($LASTEXITCODE -ne 0) { $failed.Add($Name) }
}

# The main manifest is what release builds get: debug/profile add INTERNET on
# their own, so a missing line only shows on a release (review a1a #1).
function Test-MainManifest([string]$Path) {
  Write-Host "==> manifest (release permissions, backup rules)" -ForegroundColor Cyan
  $text = Get-Content -Raw -Path $Path
  $missing = @()
  if ($text -notmatch 'android\.permission\.INTERNET') { $missing += 'INTERNET permission' }
  if ($text -notmatch 'android:dataExtractionRules=') { $missing += 'dataExtractionRules' }
  if ($missing.Count -gt 0) {
    Write-Host "    main manifest lacks: $($missing -join ', ')" -ForegroundColor Red
    $failed.Add('manifest')
  }
}

# A prod release APK (debug-signed when key.properties is missing, local
# only) and the permissions aapt2 reads from it.
function Test-ReleasePermissions([string]$AppDir) {
  Write-Host "==> release apk prod + aapt2 permissions" -ForegroundColor Cyan
  # Gradle writes warnings to stderr; under 'Stop' PowerShell 5.1 would turn
  # them into a terminating error. The exit code decides instead.
  $ErrorActionPreference = 'Continue'
  $hasKey = Test-Path (Join-Path $AppDir 'android\key.properties')
  if (-not $hasKey) { $env:ZINWE_ALLOW_DEBUG_SIGNING = 'true' }
  Push-Location $AppDir
  try {
    flutter build apk --release --flavor prod
    if ($LASTEXITCODE -ne 0) { $failed.Add('release apk prod'); return }
  } finally {
    Pop-Location
    Remove-Item Env:ZINWE_ALLOW_DEBUG_SIGNING -ErrorAction SilentlyContinue
  }
  $apk = Join-Path $AppDir 'build\app\outputs\flutter-apk\app-prod-release.apk'
  $aapt = Get-ChildItem -Path (Join-Path $env:ANDROID_HOME 'build-tools') -Filter 'aapt2.exe' -Recurse |
    Sort-Object FullName -Descending | Select-Object -First 1
  if ($null -eq $aapt) { Write-Host '    aapt2 not found' -ForegroundColor Red; $failed.Add('aapt2'); return }
  $perms = & $aapt.FullName dump permissions $apk
  $perms | ForEach-Object { Write-Host "    $_" }
  if (-not ($perms -match 'android\.permission\.INTERNET')) {
    Write-Host '    release APK has no INTERNET permission' -ForegroundColor Red
    $failed.Add('release permissions')
  }
}

Push-Location $root
try {
  Invoke-Step 'pub get' { flutter pub get }
  Test-MainManifest (Join-Path $root 'android\app\src\main\AndroidManifest.xml')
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

if ($Release) {
  Test-ReleasePermissions $root
}

if ($failed.Count -gt 0) {
  Write-Host ''
  Write-Host "FAILED: $($failed -join ', ')" -ForegroundColor Red
  exit 1
}
Write-Host ''
Write-Host 'All checks passed.' -ForegroundColor Green
