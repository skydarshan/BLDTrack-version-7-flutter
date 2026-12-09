# Windows: signed Play AAB against live API + optional Firebase defines.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $Root

$LiveApi = if ($env:API_BASE_URL) { $env:API_BASE_URL } else { "https://api.bldtrack.ai" }
$BuildName = if ($env:BUILD_NAME) { $env:BUILD_NAME } else { "1.0.11" }
$BuildNumber = if ($env:BUILD_NUMBER) { $env:BUILD_NUMBER } else { "29" }

if (-not (Test-Path "android\key.properties")) {
    Write-Error "Missing android\key.properties — copy from android\key.properties.example"
}

function Add-FirebaseDefines([System.Collections.Generic.List[string]]$Defines) {
    $propFile = Join-Path $Root "firebase_release.properties"
    $keys = @("FIREBASE_API_KEY", "FIREBASE_APP_ID", "FIREBASE_MESSAGING_SENDER_ID", "FIREBASE_PROJECT_ID")
    if (Test-Path $propFile) {
        Get-Content $propFile | ForEach-Object {
            $line = $_.Trim()
            if ($line -eq "" -or $line.StartsWith("#")) { return }
            $i = $line.IndexOf("=")
            if ($i -lt 1) { return }
            $k = $line.Substring(0, $i).Trim()
            $v = $line.Substring($i + 1).Trim()
            [Environment]::SetEnvironmentVariable($k, $v, "Process")
        }
    }
    foreach ($key in $keys) {
        $val = [Environment]::GetEnvironmentVariable($key)
        if ($val) { $Defines.Add("--dart-define=${key}=$val") }
    }
}

Write-Host "==> Live API: $LiveApi"
Write-Host "==> Version: ${BuildName}+${BuildNumber}"

if (-not (Test-Path "android\app\google-services.json")) {
    Write-Warning "android\app\google-services.json missing — download from Firebase Console for package ai.bldtrack.avidus_product"
}

flutter pub get

$defines = [System.Collections.Generic.List[string]]::new()
$defines.Add("--dart-define=API_BASE_URL=$LiveApi")
Add-FirebaseDefines $defines

$flutterArgs = @(
    "build", "appbundle",
    "--release",
    "--build-name=$BuildName",
    "--build-number=$BuildNumber"
) + $defines

flutter @flutterArgs

$Aab = "build\app\outputs\bundle\release\app-release.aab"
Write-Host ""
Write-Host "Done. Upload: $Aab"
Write-Host "Copy to ..\play-store-release\app-release.aab"