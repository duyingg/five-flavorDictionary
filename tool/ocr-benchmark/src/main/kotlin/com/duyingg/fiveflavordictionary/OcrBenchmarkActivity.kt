package com.duyingg.fiveflavordictionary

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Standalone test host, deliberately excluded from the dictionary application's sources. */
class OcrBenchmarkActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var status: TextView
    private lateinit var root: File
    private lateinit var cases: JSONArray
    private val fonts = mutableMapOf<String, Typeface>()
    private var index = 0
    private var runStart = 0L
    private var runName = "results"
    private var warmupMs = 0.0
    private var renderedFonts = emptyList<String>()
    private val accuracy by lazy { AccurateScreenOcrEngine(filesDir,
        warmupPasses = intent.getIntExtra("warmupPasses", 2),
        cacheDirectory = if (intent.getBooleanExtra("graphCache",false))
            File(filesDir,"graph-cache-v1/${android.os.Build.SUPPORTED_ABIS.first()}") else null,
        cpuArena = intent.getBooleanExtra("cpuArena",false)) }
    private val lifecycleProbe by lazy { OcrLifecycleProbe() }
    private val isPaddle get() = intent.getStringExtra("backend") in setOf("ppocrv5", "ppocrv6", "ppocrv5glyph")
    private val paddle by lazy {
        val model = if (intent.getStringExtra("backend") == "ppocrv6") "PP-OCRv6_rec_small.onnx"
            else "ch_PP-OCRv5_rec_mobile.onnx"
        OnnxGlyphRecognizer(File(filesDir, model), intent.getIntExtra("width", 320),
            intent.getBooleanExtra("adaptive", false), intent.getStringExtra("backend") == "ppocrv5glyph",
            cpuArena = intent.getBooleanExtra("cpuArena",false))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        status = TextView(this).apply { textSize = 20f; setPadding(24, 60, 24, 24) }
        setContentView(status)
        root = getExternalFilesDir(null)!!
        runName = intent.getStringExtra("run")?.takeIf { it.matches(Regex("[a-zA-Z0-9_-]+")) } ?: "results"
        try {
            if (intent.getStringExtra("backend") in setOf("ppocrv5glyph", "accuracy")) SingleGlyphCtcOracle.verify()
            cases = JSONArray(File(root, "cases.json").readText())
            File(root, "$runName.jsonl").writeText("")
            File(root, "$runName.done.json").delete()
            File(root, "failures").mkdirs()
            memory("beforeWarmup")
            runStart = SystemClock.elapsedRealtimeNanos()
            if (intent.getBooleanExtra("warmup", false) && intent.getStringExtra("backend") == "accuracy") {
                status.text = "正在预热 OCR 模型"
                val warmed: (Double, String?) -> Unit = { elapsed, error ->
                    warmupMs = elapsed
                    memory("afterWarmup")
                    if (error == null) next()
                    else { status.text = error; File(root, "$runName.error.txt").writeText(error) }
                }
                if (intent.getBooleanExtra("lifecycle", false)) lifecycleProbe.warm(accuracy, warmed)
                else accuracy.warmUp(warmed)
            } else next()
        } catch (error: Exception) {
            status.text = error.stackTraceToString()
            File(root, "$runName.error.txt").writeText(error.stackTraceToString())
        }
    }

    private fun render(sample: JSONObject): Bitmap {
        if (sample.has("image")) {
            val name = sample.getString("image")
            require(name.matches(Regex("[a-zA-Z0-9_.-]+"))) { "Invalid image filename" }
            renderedFonts = emptyList()
            val bitmap = android.graphics.BitmapFactory.decodeFile(File(filesDir, "images/$name").path)
                ?: error("Image unavailable: $name")
            val crop = sample.optJSONArray("crop") ?: return bitmap
            val result = Bitmap.createBitmap(bitmap, crop.getInt(0), crop.getInt(1), crop.getInt(2), crop.getInt(3))
            if (result !== bitmap) bitmap.recycle()
            return result
        }
        val font = sample.getString("font")
        val typeface = fonts.getOrPut(font) {
            if (font == "device-default") Typeface.DEFAULT
            else {
                val local = File(filesDir, "fonts/$font")
                Typeface.Builder(local).setTtcIndex(0).build()
                    ?: error("Font rejected: $font (${local.length()} bytes)")
            }
        }
        val text = sample.getString("expected")
        val size = sample.getDouble("size").toFloat()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            this.typeface = typeface; textSize = size
            color = Color.parseColor(sample.getString("foreground"))
        }
        val pad = sample.optInt("padding", 6)
        renderedFonts = if (android.os.Build.VERSION.SDK_INT >= 31) {
            val glyphs = android.graphics.text.TextRunShaper.shapeTextRun(
                text, 0, text.length, 0, text.length, 0f, 0f, false, paint)
            (0 until glyphs.glyphCount()).map { glyphs.getFont(it).file?.path ?: "memory-font" }.distinct()
        } else emptyList()
        val metrics = paint.fontMetrics
        val width = ceil(paint.measureText(text)).toInt() + pad * 2
        val height = ceil(metrics.descent - metrics.ascent).toInt() + pad * 2
        return Bitmap.createBitmap(max(1, width), max(1, height), Bitmap.Config.ARGB_8888).also {
            Canvas(it).apply {
                drawColor(Color.parseColor(sample.getString("background")))
                drawText(text, pad.toFloat(), pad - metrics.ascent, paint)
            }
        }
    }

    private fun next() {
        if (isFinishing || isDestroyed) return
        if (index >= cases.length()) {
            if (intent.getBooleanExtra("lifecycle", false)) lifecycleProbe.shutdown(accuracy, filesDir) { report ->
                File(root, "$runName.lifecycle.json").writeText(report.toString(2))
                if (report.getBoolean("passed")) completeBenchmark()
                else File(root, "$runName.error.txt").writeText(report.toString(2))
            } else completeBenchmark()
            return
        }
        runCase()
    }

    private fun completeBenchmark() {
              memory("afterRecognition")
            val result = JSONObject().put("samples", index)
                .put("warmupMs", warmupMs)
                .put("elapsedMs", (SystemClock.elapsedRealtimeNanos() - runStart) / 1_000_000.0)
                .put("device", android.os.Build.FINGERPRINT)
            if (intent.getStringExtra("backend") == "accuracy") {
                val snapshot = accuracy.snapshot()
                result.put("engine", JSONObject().put("state", snapshot.state.name).put("busy", snapshot.busy)
                    .put("warmupExecutions", snapshot.warmupExecutions).put("queries", snapshot.queries)
                    .put("rejected", snapshot.rejected).put("lastWarmupMs", snapshot.lastWarmupMs)
                    .put("lastRecognitionMs", snapshot.lastRecognitionMs))
                result.put("modelLoads", JSONArray().apply {
                    accuracy.modelLoads().forEach { put(JSONObject().put("model",it.model)
                        .put("milliseconds",it.milliseconds).put("optimizedCache",it.optimizedCache)) }
                })
            }
            File(root, "$runName.done.json").writeText(result.toString(2))
            status.text = "完成 $index 个样本\n结果位于 $root"
    }

    private fun runCase() {
        val sample = cases.getJSONObject(index)
        status.text = "OCR 独立验证 ${index + 1}/${cases.length()}\n${sample.getString("font")} ${sample.getString("expected")}"
        try {
            val bitmap = render(sample)
            // Reproduce the initial application's 128-pixel enlargement, rather than
            // passing sub-32-pixel images which ML Kit rejects before inference.
            val scale = (128f / min(bitmap.width, bitmap.height)).coerceIn(1f, 4f)
                .coerceAtMost(2048f / max(bitmap.width, bitmap.height))
            val resized = Bitmap.createScaledBitmap(bitmap, max(1, (bitmap.width * scale).toInt()),
                max(1, (bitmap.height * scale).toInt()), true)
            val baseline = if (resized === bitmap) bitmap.copy(Bitmap.Config.ARGB_8888, false) else resized
            val record = JSONObject(sample.toString()).put("index", index).put("baselineMode", "original128")
                .put("renderedFonts", JSONArray(renderedFonts))
                .put("backend", intent.getStringExtra("backend") ?: "mlkit")
                .put("inputWidth", intent.getIntExtra("width", 320))
                .put("warmupMs", warmupMs)
                .put("adaptive", intent.getBooleanExtra("adaptive", false))
                .put("autoThreshold", .95)
            fun raw(done: () -> Unit) {
                if (intent.getBooleanExtra("ocrOnly", false)) {
                    record.put("rawMs",0.0).put("raw",JSONArray()).put("baselineMode","skipped")
                        .put("rawError",JSONObject.NULL)
                    baseline.recycle(); done(); return
                }
                val rawStart = SystemClock.elapsedRealtimeNanos()
                ScreenOcrEngine.process(baseline).addOnCompleteListener { task ->
                val raw = if (task.isSuccessful) ScreenOcrEngine.candidates(task.result) else emptyList()
                record.put("rawMs", (SystemClock.elapsedRealtimeNanos() - rawStart) / 1_000_000.0)
                    .put("raw", asJson(raw))
                    .put("rawError", task.exception?.toString() ?: JSONObject.NULL)
                    baseline.recycle()
                    done()
                }
            }
            fun optimized(done: () -> Unit) {
                val policy = ScreenOcrPipeline.Policy.valueOf(intent.getStringExtra("policy") ?: "PADDED")
                val completed: (OcrRecognitionResult) -> Unit = { result ->
                    record.put("optimized", asJson(result.candidates)).put("optimizedMs", result.elapsedMs)
                        .put("policy", policy.name)
                        .put("automatic", result.automaticQuery ?: JSONObject.NULL)
                        .put("enhanced", result.enhanced).put("error", result.error ?: JSONObject.NULL)
                    val expected = sample.getString("expected")
                    if (result.candidates.firstOrNull()?.value != expected ||
                        (result.automaticQuery != null && result.automaticQuery != expected)) {
                        val failure = render(sample)
                        FileOutputStream(File(root, "failures/${runName}_$index.png")).use {
                            failure.compress(Bitmap.CompressFormat.PNG, 100, it)
                        }
                        failure.recycle()
                    }
                    done()
                }
                if (intent.getStringExtra("backend") == "accuracy") accuracy.recognize(bitmap, completed)
                else if (isPaddle) paddle.recognize(bitmap, completed)
                else ScreenOcrPipeline.recognize(bitmap, policy = policy, result = completed)
            }
            fun complete() { append(record); index++; handler.post { next() } }
            // Alternate ordering; omit the first sample from warm-latency summaries.
            if (index % 2 == 0) raw { optimized { complete() } }
            else optimized { raw { complete() } }
        } catch (error: Exception) {
            append(JSONObject(sample.toString()).put("index", index).put("error", error.stackTraceToString()))
            index++; handler.post { next() }
        }
    }

    private fun asJson(candidates: List<OcrCandidate>) = JSONArray().apply {
        candidates.forEach { put(JSONObject().put("text", it.value).put("confidence", it.confidence)) }
    }
    private fun append(value: JSONObject) { File(root, "$runName.jsonl").appendText(value.toString() + "\n") }

    private fun memory(stage: String) {
        val info = android.os.Debug.MemoryInfo()
        android.os.Debug.getMemoryInfo(info)
        File(root,"$runName.memory.jsonl").appendText(JSONObject().put("stage",stage)
            .put("totalPssKb",info.totalPss).put("nativeHeapAllocatedBytes",android.os.Debug.getNativeHeapAllocatedSize())
            .put("javaUsedBytes",Runtime.getRuntime().totalMemory()-Runtime.getRuntime().freeMemory()).toString()+"\n")
    }

    override fun onDestroy() {
        if (isPaddle) paddle.close()
        if (intent.getStringExtra("backend") == "accuracy") accuracy.close()
        super.onDestroy()
    }
}
