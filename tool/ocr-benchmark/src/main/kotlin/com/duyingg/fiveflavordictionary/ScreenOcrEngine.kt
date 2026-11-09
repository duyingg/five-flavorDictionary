package com.duyingg.fiveflavordictionary

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import com.google.android.gms.tasks.Task
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

/** Main-thread model ownership; preprocessing runs off the UI thread. */
internal object ScreenOcrEngine {
    private val main = Handler(Looper.getMainLooper())
    private var client: TextRecognizer? = null
    private var pending = 0
    private val expire = Runnable {
        if (pending == 0) { client?.close(); client = null }
    }

    fun warmUp() {
        check(Looper.myLooper() == Looper.getMainLooper())
        if (client != null) { scheduleRelease(); return }
        try {
            // Uses the device's default rendering only to load the model early.
            // This does not train ML Kit or identify a third-party app's font.
            val bitmap = Bitmap.createBitmap(112, 56, Bitmap.Config.ARGB_8888)
            Canvas(bitmap).apply {
                drawColor(Color.WHITE)
                drawText("汉字", 12f, 40f, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.BLACK; textSize = 32f; typeface = Typeface.DEFAULT
                })
            }
            try { process(bitmap).addOnCompleteListener { bitmap.recycle() } }
            catch (_: RuntimeException) { bitmap.recycle() }
        } catch (_: RuntimeException) { /* Actual recognition can retry initialization. */ }
    }

    fun process(bitmap: Bitmap): Task<Text> {
        check(Looper.myLooper() == Looper.getMainLooper())
        main.removeCallbacks(expire)
        val recognizer = client ?: TextRecognition.getClient(
            ChineseTextRecognizerOptions.Builder().build()).also { client = it }
        pending++
        return try {
            recognizer.process(InputImage.fromBitmap(bitmap, 0)).also {
                it.addOnCompleteListener { pending--; scheduleRelease() }
            }
        } catch (error: RuntimeException) {
            pending--; scheduleRelease(); throw error
        }
    }

    private fun scheduleRelease() {
        main.removeCallbacks(expire)
        if (pending == 0) main.postDelayed(expire, 90_000)
    }

    fun prepare(source: Bitmap, enhanced: Boolean, repeat: Boolean = false, result: (Bitmap?) -> Unit) =
        OcrImagePreprocessor.prepare(source, enhanced, repeat, result)


    fun candidates(text: Text): List<OcrCandidate> {
        val values = linkedMapOf<String, Float>()
        fun collect(value: String, confidence: Float) {
            value.codePoints().forEach { code ->
                if (code in 0x3400..0x4DBF || code in 0x4E00..0x9FFF || code in 0xF900..0xFAFF ||
                    code in 0x20000..0x2EE5F || code in 0x2F800..0x2FA1F || code in 0x30000..0x323AF) {
                    val character = String(Character.toChars(code))
                    val score = if (confidence.isFinite()) confidence.coerceIn(0f, 1f) else 0f
                    values[character] = max(values[character] ?: 0f, score)
                }
            }
        }
        text.textBlocks.forEach { block -> block.lines.forEach { line -> line.elements.forEach { element ->
            if (element.symbols.isEmpty()) collect(element.text, element.confidence)
            else element.symbols.forEach { collect(it.text, it.confidence) }
        } } }
        if (values.isEmpty()) collect(text.text, 0f)
        return values.entries.take(32).map { OcrCandidate(it.key, it.value) }
    }
}
