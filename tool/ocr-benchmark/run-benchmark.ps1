param(
    [ValidateSet('mlkit', 'ppocrv5', 'ppocrv6', 'ppocrv5glyph', 'accuracy')][string]$Backend = 'ppocrv5',
    [ValidateSet('development', 'validation', 'real', 'holdout', 'accuracy', 'preflight')][string]$Dataset = 'validation',
    [ValidateSet(64, 96, 160, 320)][int]$InputWidth = 320,
    [switch]$Adaptive,
    [switch]$Warmup,
    [switch]$GraphCache,
    [switch]$OcrOnly,
    [switch]$DisableArena,
    [switch]$EnableArena,
    [ValidateSet(1,2,3)][int]$WarmupPasses = 2,
    [switch]$LifecycleProbe,
    [string]$Serial = 'emulator-5580',
    [string]$RunName = ('ocr_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [switch]$Setup,
    [int]$TimeoutSeconds = 1800
)
$ErrorActionPreference = 'Stop'
if ($RunName -notmatch '^[A-Za-z0-9_-]+$') { throw 'RunName 只能包含字母、数字、下划线和短横线。' }
if ($DisableArena -and $EnableArena) { throw 'DisableArena 和 EnableArena 不可同时使用。' }
if ($LifecycleProbe -and ($Backend -ne 'accuracy' -or !$Warmup)) { throw '生命周期检查需要 Backend=accuracy 和 Warmup。' }
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$cache = 'D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark'
$sdk = 'C:/Users/duyin/AppData/Local/Android/sdk'
$adb = Join-Path $sdk 'platform-tools/adb.exe'
$python = 'D:/download/Python/3.10.6/python.exe'
$package = 'com.duyingg.ocrbenchmark'
$remote = "/sdcard/Android/data/$package/files"
$env:PYTHONPYCACHEPREFIX = Join-Path $cache 'python-cache'
Push-Location $repo
try {
    $resultFile = Join-Path $repo "output/ocr-benchmark/$RunName.jsonl"
    if (Test-Path -LiteralPath $resultFile) { throw '结果文件已存在，请使用新的 RunName，避免覆盖测试证据。' }
    & $adb -s $Serial get-state
    if ($LASTEXITCODE -ne 0) { throw '请先启动模拟器，或通过 Serial 指定已经授权的 Android 设备。' }
    if ($Setup) {
        & $python tool/ocr-benchmark/prepare_maven.py
        if ($LASTEXITCODE -ne 0) { throw 'OCR 依赖准备失败。' }
        $env:JAVA_HOME = 'C:/Program Files/Java/jdk-21.0.11'
        $env:ANDROID_HOME = $sdk
        $gradle = Get-ChildItem -LiteralPath 'C:/Users/duyin/.gradle/wrapper/dists/gradle-8.14.1-bin' -Filter gradle.bat -Recurse |
            Select-Object -First 1 -ExpandProperty FullName
        & $gradle --offline --daemon --project-dir tool/ocr-benchmark --project-cache-dir "$cache/project-cache" assembleDebug
        if ($LASTEXITCODE -ne 0) { throw '独立测试程序构建失败；主程序未参与构建。' }
        & $adb -s $Serial install -r "$cache/build/outputs/apk/debug/DictionaryOcrBenchmark-debug.apk"
        if ($LASTEXITCODE -ne 0) { throw '独立测试程序安装失败。' }
        & $python tool/ocr-benchmark/prepare_cases.py
        & $python tool/ocr-benchmark/push_fonts.py --serial $Serial
        if ($LASTEXITCODE -ne 0) { throw '测试字体准备失败。' }
    }
    if ($Backend -in @('ppocrv5', 'ppocrv6', 'ppocrv5glyph')) {
        $modelBackend = if ($Backend -eq 'ppocrv5glyph') { 'ppocrv5' } else { $Backend }
        & $python tool/ocr-benchmark/prepare_model.py --backend $modelBackend
        if ($LASTEXITCODE -ne 0) { throw 'OCR 模型下载或完整性校验失败。' }
        & $python tool/ocr-benchmark/push_model.py --serial $Serial --backend $modelBackend
        if ($LASTEXITCODE -ne 0) { throw '已校验的 OCR 模型不可用。' }
    }
    if ($Backend -eq 'accuracy') {
        foreach ($modelBackend in @('ppocrv5', 'ppocrv6')) {
            & $python tool/ocr-benchmark/prepare_model.py --backend $modelBackend
            if ($LASTEXITCODE -ne 0) { throw '复核模型校验失败。' }
            & $python tool/ocr-benchmark/push_model.py --serial $Serial --backend $modelBackend
            if ($LASTEXITCODE -ne 0) { throw '复核模型传入失败。' }
        }
    }
    $casesFile = if ($Dataset -eq 'real') { 'output/ocr-benchmark/real-cases.json' }
        else { "output/ocr-benchmark/$Dataset-cases.json" }
    if (!(Test-Path -LiteralPath $casesFile)) { throw '样本标签文件不存在，请先准备测试图片与人工标签。' }
    if ($Dataset -eq 'real') {
        & $python tool/ocr-benchmark/push_screenshots.py --serial $Serial
        if ($LASTEXITCODE -ne 0) { throw '真实截图准备失败。' }
    }
    & $adb -s $Serial push $casesFile "$remote/cases.json"
    if ($LASTEXITCODE -ne 0) { throw '样本标签传入失败。' }
    & $adb -s $Serial shell am force-stop $package
    $adaptiveValue = $Adaptive.IsPresent.ToString().ToLowerInvariant()
    $warmupValue = $Warmup.IsPresent.ToString().ToLowerInvariant()
    $lifecycleValue = $LifecycleProbe.IsPresent.ToString().ToLowerInvariant()
    $graphCacheValue = $GraphCache.IsPresent.ToString().ToLowerInvariant()
    $ocrOnlyValue = $OcrOnly.IsPresent.ToString().ToLowerInvariant()
    $arenaValue = $EnableArena.IsPresent.ToString().ToLowerInvariant()
    & $adb -s $Serial shell am start -n "$package/com.duyingg.fiveflavordictionary.OcrBenchmarkActivity" --es run $RunName --es backend $Backend --es policy FAST_LINE --ei width $InputWidth --ez adaptive $adaptiveValue --ez warmup $warmupValue --ez lifecycle $lifecycleValue --ez graphCache $graphCacheValue --ez ocrOnly $ocrOnlyValue --ez cpuArena $arenaValue --ei warmupPasses $WarmupPasses
    if ($LASTEXITCODE -ne 0) { throw '无法启动测试。' }
    $started = Get-Date
    do {
        Start-Sleep -Seconds 10
        & $adb -s $Serial shell test -f "$remote/$RunName.done.json"
        $complete = $LASTEXITCODE -eq 0
        if (!$complete) {
            & $adb -s $Serial shell test -f "$remote/$RunName.error.txt"
            if ($LASTEXITCODE -eq 0) {
                & $adb -s $Serial pull "$remote/$RunName.error.txt" "output/ocr-benchmark/$RunName.error.txt"
                throw 'OCR 测试报告错误，已保留 error.txt。'
            }
            & $adb -s $Serial shell wc -l "$remote/$RunName.jsonl"
            if (((Get-Date) - $started).TotalSeconds -gt $TimeoutSeconds) { throw '测试超时，已完成的记录仍保存在测试应用中。' }
        }
    } while (!$complete)
    & $adb -s $Serial pull "$remote/$RunName.jsonl" $resultFile
    & $adb -s $Serial pull "$remote/$RunName.done.json" "output/ocr-benchmark/$RunName.done.json"
    if ($LifecycleProbe) {
        & $adb -s $Serial pull "$remote/$RunName.lifecycle.json" "output/ocr-benchmark/$RunName.lifecycle.json"
    }
    & $python tool/ocr-benchmark/summarize.py $resultFile
    if ($LASTEXITCODE -ne 0) { throw '测试结果汇总失败。' }
    & $python tool/ocr-benchmark/pull_evidence.py --run $RunName --serial $Serial
    if ($LASTEXITCODE -ne 0) { throw '内存或失败样本证据未完整取回。' }
} finally { Pop-Location }
