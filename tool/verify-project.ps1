[CmdletBinding()]
param(
    [ValidateSet('Full', 'Architecture')]
    [string]$Suite = 'Full',
    [string]$FlutterPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot

if (-not $FlutterPath) {
    $candidates = @(
        'D:\ChatGPT\dependence\flutter\bin\flutter.bat',
        'D:\ChatGPT\dependence\sdks\flutter\bin\flutter.bat'
    )
    $localProperties = Join-Path $repositoryRoot 'android\local.properties'
    if (Test-Path -LiteralPath $localProperties) {
        $match = [regex]::Match((Get-Content -LiteralPath $localProperties -Raw), '(?m)^flutter.sdk=(.+)$')
        if ($match.Success) {
            $sdk = $match.Groups[1].Value.Trim().Replace('\\', '\')
            $candidates += Join-Path $sdk 'bin\flutter.bat'
        }
    }
    $command = Get-Command flutter -ErrorAction SilentlyContinue
    if ($command) { $candidates += $command.Source }
    $FlutterPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
        Select-Object -First 1
}
if (-not $FlutterPath -or -not (Test-Path -LiteralPath $FlutterPath -PathType Leaf)) {
    throw 'Flutter SDK not found. Supply -FlutterPath or configure android/local.properties.'
}
if (-not (Test-Path -LiteralPath (Join-Path $repositoryRoot '.dart_tool\package_config.json'))) {
    throw 'Package configuration is missing. Resolve locked dependencies before running verification.'
}

$tests = @('test')
if ($Suite -eq 'Architecture') {
    $tests = @(
        'test/unit/architecture_test.dart',
        'test/unit/app_version_test.dart',
        'test/unit/user_state_test.dart',
        'test/unit/user_state_recovery_test.dart',
        'test/unit/preferences_test.dart',
        'test/unit/preference_transactions_test.dart',
        'test/unit/versioned_record_test.dart',
        'test/unit/user_storage_migration_test.dart',
        'test/unit/legacy_collection_diagnostics_test.dart',
        'test/unit/owned_preferences_test.dart',
        'test/unit/guess_progress_storage_test.dart',
        'test/unit/guess_game_test.dart',
        'test/unit/polyphonic_session_test.dart',
        'test/widget/polyphonic_session_test.dart',
        'test/widget/learning_scope_test.dart',
        'test/widget/learning_resource_failure_test.dart',
        'test/widget/primary_school_characters_page_test.dart',
        'test/unit/rhyme_book_boundary_test.dart',
        'test/unit/import_skin_test.dart',
        'test/widget/closure_failure_test.dart',
        'test/widget/platform_resource_failure_test.dart',
        'test/widget/rhyme_books_test.dart',
        'test/unit/skin_archive_gc_test.dart',
        'test/widget/privacy_storage_test.dart',
        'test/widget/storage_status_test.dart',
        'test/unit/reading_document_test.dart',
        'test/unit/passage_reading_session_test.dart',
        'test/unit/culture_reading_providers_test.dart',
        'test/unit/poetry_reading_test.dart',
        'test/widget/poetry_reading_failure_test.dart',
        'test/widget/reading_pronunciation_failure_test.dart',
        'test/unit/query_controller_test.dart',
        'test/unit/word_search_use_case_test.dart',
        'test/unit/poetry_browse_use_case_test.dart',
        'test/unit/poetry_browse_repository_test.dart',
        'test/widget/lookup_failure_test.dart',
        'test/widget/floating_application_test.dart',
        'test/widget/reading_document_view_test.dart',
        'test/unit/repository_lifecycle_test.dart',
        'test/widget/settings_updates_test.dart',
        'test/widget/settings_failure_test.dart',
        'test/widget/sentence_page_test.dart',
        'test/widget/classical_dictionary_page_test.dart'
    )
}
$logDirectory = Join-Path $repositoryRoot '.buildlog'
$null = New-Item -ItemType Directory -Path $logDirectory -Force
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

function Invoke-Verification([string]$Phase, [string[]]$FlutterArguments) {
    $logPath = Join-Path $logDirectory "verify-$stamp-$Phase.log"
    & $FlutterPath @FlutterArguments 2>&1 | Tee-Object -FilePath $logPath
    if ($LASTEXITCODE -ne 0) {
        throw "$Phase failed (exit $LASTEXITCODE). See $logPath"
    }
}

Push-Location $repositoryRoot
try {
    Invoke-Verification 'analyze' @('analyze', '--no-pub', 'lib', 'test')
    Invoke-Verification 'tests' (@('test', '--no-pub', '--reporter', 'expanded') + $tests)
    $gaps = Get-Content -LiteralPath 'test/fixtures/known_content_gaps.json' -Raw | ConvertFrom-Json
    Write-Host "Verification passed: $Suite. Known data gaps remain: $(@($gaps.missingWubi).Count) Wubi entries; see test/fixtures/known_content_gaps.json."
} finally {
    Pop-Location
}
