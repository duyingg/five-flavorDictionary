<#
.SYNOPSIS
Build one Android ABI and reject missing Flutter executable payloads.
.NOTES
This checks packaging, not signing identity, runtime or physical-device acceptance.
Uses locked dependencies (--no-pub); does not install or publish the result.
#>
[CmdletBinding()]
param(
    [ValidateSet('debug', 'release')]
    [string]$Mode = 'debug',
    [ValidateSet('android-x64', 'android-arm64', 'android-arm')]
    [string]$TargetPlatform = 'android-x64',
    [string]$FlutterPath,
    [string]$PythonPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
if (-not $FlutterPath) {
    $candidates = @(
        'D:\ChatGPT\dependence\flutter\bin\flutter.bat',
        'D:\ChatGPT\dependence\sdks\flutter\bin\flutter.bat'
    )
    $properties = Join-Path $repositoryRoot 'android\local.properties'
    if (Test-Path -LiteralPath $properties) {
        $match = [regex]::Match((Get-Content -LiteralPath $properties -Raw), '(?m)^flutter.sdk=(.+)$')
        if ($match.Success) {
            $candidates += Join-Path $match.Groups[1].Value.Trim().Replace('\\', '\') 'bin\flutter.bat'
        }
    }
    $command = Get-Command flutter -ErrorAction SilentlyContinue
    if ($command) { $candidates += $command.Source }
    $FlutterPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (-not $PythonPath) {
    $candidates = @(
        'D:\ChatGPT\dependence\python\python.exe',
        'D:\ChatGPT\dependence\sdks\python\python.exe'
    )
    $command = Get-Command python -ErrorAction SilentlyContinue
    if ($command) { $candidates += $command.Source }
    $PythonPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
foreach ($entry in @(@('FlutterPath', $FlutterPath), @('PythonPath', $PythonPath))) {
    if (-not $entry[1] -or -not (Test-Path -LiteralPath $entry[1] -PathType Leaf)) {
        throw "Missing executable: supply -$($entry[0])."
    }
}
$abi = @{'android-x64' = 'x86_64'; 'android-arm64' = 'arm64-v8a'; 'android-arm' = 'armeabi-v7a'}[$TargetPlatform]
$logs = Join-Path $repositoryRoot '.buildlog'
$null = New-Item -ItemType Directory -Path $logs -Force
$prefix = Join-Path $logs ("apk-$(Get-Date -Format 'yyyyMMdd-HHmmss')-$Mode-$abi")
Push-Location $repositoryRoot
try {
    & $FlutterPath build apk "--$Mode" --target-platform $TargetPlatform --no-pub 2>&1 | Tee-Object -FilePath "$prefix-build.log"
    if ($LASTEXITCODE -ne 0) { throw "Build failed; see $prefix-build.log" }
    $apk = Join-Path $repositoryRoot "build\app\outputs\flutter-apk\app-$Mode.apk"
    & $PythonPath -B (Join-Path $PSScriptRoot 'verify_android_package.py') $apk --mode $Mode --abi $abi 2>&1 | Tee-Object -FilePath "$prefix-package.json"
    if ($LASTEXITCODE -ne 0) { throw "APK rejected; do not install/distribute $apk. See $prefix-package.json" }
    Write-Host "Package payloads verified: $apk. Runtime/device acceptance remains separate."
} finally {
    Pop-Location
}
