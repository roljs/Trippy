# Builds the Android app bundle and uploads it to Google Play.
# Setup and options: docs/android-release.md
param(
    # internal, alpha (closed testing), beta (open testing) or production
    [string]$Track = 'internal',
    # Uploads and checks everything, then discards it: nothing is published.
    [switch]$DryRun,
    # Uses the bundle already in build/app/outputs/bundle/release.
    [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

if (-not $SkipBuild) {
    flutter build appbundle --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

$gradleArgs = @(
    'publishReleaseBundle',
    '--artifact-dir', (Join-Path $root 'build\app\outputs\bundle\release'),
    '--track', $Track
)
if ($DryRun) { $gradleArgs += '-PplayCommit=false' }

Push-Location (Join-Path $root 'android')
try {
    .\gradlew.bat @gradleArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}
