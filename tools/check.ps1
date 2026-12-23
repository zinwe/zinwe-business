<#
.SYNOPSIS
  Format, analyze and test zinwe-business. Optionally build both flavours.

.EXAMPLE
  .\tools\check.ps1          # format + analyze + test
  .\tools\check.ps1 -Build   # ...then debug APKs for dev and prod, one at a time
  .\tools\check.ps1 -Fix     # apply formatting instead of failing on it
  .\tools\check.ps1 -Release # ...plus a prod release APK and its permissions (aapt2)
  .\tools\check.ps1 -Pinned  # ...plus a clean clone of HEAD analyzed on the pinned tag

.NOTES
  Uses pubspec_overrides.yaml (sibling ../zinwe-member) when it exists.
  Shared packages are checked in zinwe-member (tools\check.ps1 there).
  -Pinned (also run by -Release) clones the COMMITTED HEAD into a temp folder,
  where the untracked override does not exist, and runs pub get + analyze
  there: the committed pubspec.yaml / pubspec.lock must build on their own
  core-vX.Y.Z tag (L75(2), L78(5), review a1c #1 #11). Needs network access
  to github.com/zinwe/zinwe-member.
#>
param(
  [switch]$Build,
  [switch]$Fix,
  [switch]$Release,
  [switch]$Pinned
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

# local_auth's BiometricPrompt (the app lock) needs Theme.AppCompat parents on
# LaunchTheme and NormalTheme, day and night, or it can crash on Android 8.1
# and below (minSdk 24; review wave 16 #1 #10).
function Test-AppCompatThemes([string]$ResDir) {
  Write-Host "==> themes (Theme.AppCompat parents for the app lock)" -ForegroundColor Cyan
  foreach ($folder in @('values', 'values-night')) {
    $path = Join-Path $ResDir "$folder\styles.xml"
    if (-not (Test-Path $path)) { Write-Host "    $folder\styles.xml missing" -ForegroundColor Red; $failed.Add('themes'); continue }
    [xml]$xml = Get-Content -Raw -Path $path
    foreach ($name in @('LaunchTheme', 'NormalTheme')) {
      $style = $xml.resources.style | Where-Object { $_.name -eq $name }
      $parent = if ($null -eq $style) { '' } else { [string]$style.parent }
      if ($parent -notmatch '^(@style/)?Theme\.AppCompat(\.|$)') {
        Write-Host "    $folder/$name parent '$parent' is not Theme.AppCompat*" -ForegroundColor Red
        $failed.Add('themes')
      }
    }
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

# A clean clone of HEAD: no pubspec_overrides.yaml, so the shared packages
# resolve from the core-vX.Y.Z tag the committed pubspec pins. Analyze must
# pass there and pub get must not change the committed lock.
function Test-PinnedClone([string]$Root) {
  Write-Host "==> clean clone of HEAD on the pinned tag (pub get + analyze)" -ForegroundColor Cyan
  $ErrorActionPreference = 'Continue'
  $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("zinwe-business-pinned-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
  git clone --quiet --no-hardlinks $Root $tmp
  if ($LASTEXITCODE -ne 0) { $failed.Add('pinned clone'); return }
  Push-Location $tmp
  try {
    if (Test-Path 'pubspec_overrides.yaml') {
      Write-Host '    pubspec_overrides.yaml is committed: it must stay untracked' -ForegroundColor Red
      $failed.Add('pinned: override committed')
      return
    }
    flutter pub get
    if ($LASTEXITCODE -ne 0) { $failed.Add('pinned pub get'); return }
    git diff --quiet -- pubspec.lock
    if ($LASTEXITCODE -ne 0) {
      Write-Host '    pub get changed the committed pubspec.lock: bump the lock with the tag' -ForegroundColor Red
      $failed.Add('pinned lock')
    }
    flutter analyze --fatal-infos
    if ($LASTEXITCODE -ne 0) { $failed.Add('pinned analyze') }
  } finally {
    Pop-Location
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  }
}

Push-Location $root
try {
  Invoke-Step 'pub get' { flutter pub get }
  Test-MainManifest (Join-Path $root 'android\app\src\main\AndroidManifest.xml')
  Test-AppCompatThemes (Join-Path $root 'android\app\src\main\res')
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

if ($Pinned -or $Release) {
  Test-PinnedClone $root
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
