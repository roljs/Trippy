# Builds the Android app bundle and uploads it to Google Play (Windows).
# On a Mac use tool/publish_android.sh. Setup and options: docs/android-release.md
param(
    # internal, alpha (closed testing), beta (open testing) or production
    [string]$Track = 'internal',
    # Uploads and checks everything, then discards it: nothing is published.
    [switch]$DryRun,
    # Uses the bundle already in build/app/outputs/bundle/release.
    [switch]$SkipBuild,
    # Stores this Google Play key file in secure storage, then stops.
    [string]$SaveKey,
    # Removes the stored key, then stops.
    [switch]$ForgetKey
)
$ErrorActionPreference = 'Stop'

# Encrypted with Windows' data protection (DPAPI): only this Windows user on
# this computer can read it.
$keyStore = Join-Path $HOME '.trippy\google-play-key.dpapi'

if ($SaveKey) {
    $json = Get-Content -Raw -LiteralPath $SaveKey
    if (($json | ConvertFrom-Json).type -ne 'service_account') {
        throw "$SaveKey is not a Google service account key."
    }
    New-Item -ItemType Directory -Force (Split-Path $keyStore) | Out-Null
    ConvertTo-SecureString $json -AsPlainText -Force |
        ConvertFrom-SecureString |
        Set-Content -LiteralPath $keyStore -Encoding ascii
    Write-Host "Key stored. You can now delete $SaveKey."
    exit 0
}
if ($ForgetKey) {
    Remove-Item -LiteralPath $keyStore -ErrorAction SilentlyContinue
    Write-Host 'Stored key removed.'
    exit 0
}

$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

if (Test-Path -LiteralPath $keyStore) {
    $secure = Get-Content -LiteralPath $keyStore | ConvertTo-SecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try {
        # Only for this run and the programs it starts; never written to disk.
        $env:ANDROID_PUBLISHER_CREDENTIALS =
            [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
} elseif (-not (Select-String -Quiet -Pattern '^playServiceAccountKey=' `
        -Path (Join-Path $root 'android\key.properties') -ErrorAction SilentlyContinue) -and
        -not $env:PLAY_SERVICE_ACCOUNT_KEY) {
    throw 'No Google Play key. Store one first: .\tool\publish_android.ps1 -SaveKey C:\path\to\key.json'
}

# Flutter would otherwise create symlinks for the desktop apps, which Windows
# allows only to administrators or in Developer Mode. Only for this run.
$desktop = $env:FLUTTER_WINDOWS, $env:FLUTTER_LINUX
$env:FLUTTER_WINDOWS = 'false'
$env:FLUTTER_LINUX = 'false'

try {
    # Build tools write warnings to stderr; their exit codes decide.
    $ErrorActionPreference = 'Continue'
    if (-not $SkipBuild) {
        flutter build appbundle --release
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    $gradleArgs = @(
        'publishReleaseBundle',
        # Otherwise Gradle skips the upload after an interrupted run
        '--rerun',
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
} finally {
    Remove-Item Env:ANDROID_PUBLISHER_CREDENTIALS -ErrorAction SilentlyContinue
    $env:FLUTTER_WINDOWS, $env:FLUTTER_LINUX = $desktop
}
