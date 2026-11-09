[CmdletBinding()]
param([string]$GradleHome, [string]$JavaPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repositoryRoot = Split-Path -Parent $PSScriptRoot
$sharedRoot = if ($env:CHATGPT_DEPENDENCE) { $env:CHATGPT_DEPENDENCE } else { 'D:/ChatGPT/dependence' }
if (!$GradleHome) {
    $distributions = Join-Path $sharedRoot 'cache/gradle/wrapper/dists'
    $compiler = Get-ChildItem -LiteralPath $distributions -Filter 'kotlin-compiler-embeddable-*.jar' -Recurse |
        Sort-Object FullName | Select-Object -Last 1
    if (!$compiler) { throw 'No shared Gradle Kotlin compiler found; supply -GradleHome.' }
    $GradleHome = Split-Path (Split-Path $compiler.FullName -Parent) -Parent
}
if (!$JavaPath) { $JavaPath = (Get-Command java -ErrorAction Stop).Source }
$libraryDirectory = Join-Path $GradleHome 'lib'
$stdlib = Get-ChildItem -LiteralPath $libraryDirectory -Filter 'kotlin-stdlib-*.jar' | Select-Object -First 1
if (!$stdlib) { throw 'The selected Gradle distribution does not contain Kotlin standard libraries.' }
$outputDirectory = Join-Path $sharedRoot 'cache/projects/wuwei_dictionary/native-lookup-tests'
$null = New-Item -ItemType Directory -Force -Path $outputDirectory
$outputJar = Join-Path $outputDirectory 'lookup-tests.jar'
$source = Join-Path $repositoryRoot 'android/app/src/main/kotlin/com/duyingg/fiveflavordictionary/lookup/LookupSessionCoordinator.kt'
$releaseSource = Join-Path $repositoryRoot 'android/app/src/main/kotlin/com/duyingg/fiveflavordictionary/lookup/DeferredRelease.kt'
$tests = Join-Path $repositoryRoot 'test/native/LookupSessionCoordinatorTest.kt'
$transactions = Join-Path $repositoryRoot 'android/app/src/main/kotlin/com/duyingg/fiveflavordictionary/storage/PreferenceTransactionCoordinator.kt'
$transactionTests = Join-Path $repositoryRoot 'test/native/PreferenceTransactionCoordinatorTest.kt'
# Reuse the compiler bundled in the shared Gradle installation. No downloads,
# Android stubs or replacement implementation of the production state machine.
& $JavaPath -cp "$libraryDirectory/*" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler `
    -no-stdlib -no-reflect -jvm-target 17 -classpath $stdlib.FullName -d $outputJar $source $releaseSource $transactions $tests $transactionTests
if ($LASTEXITCODE -ne 0) { throw 'Native lookup test compilation failed.' }
& $JavaPath -cp "$outputJar;$($stdlib.FullName)" com.duyingg.fiveflavordictionary.LookupSessionCoordinatorTestKt
if ($LASTEXITCODE -ne 0) { throw 'Native lookup state-machine tests failed.' }
& $JavaPath -cp "$outputJar;$($stdlib.FullName)" com.duyingg.fiveflavordictionary.PreferenceTransactionCoordinatorTestKt
if ($LASTEXITCODE -ne 0) { throw 'Native preference transaction tests failed.' }
