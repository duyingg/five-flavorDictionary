package com.duyingg.fiveflavordictionary

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

/** One OCR owner per process; Flutter windows and capture services share its warmed sessions. */
internal object ScreenOcrRuntime {
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor { Thread(it, "dictionary-ocr-models").apply { isDaemon = true } }
    private var engine: AccurateScreenOcrEngine? = null
    private var preparing = false
    private var generation = 0
    private val waiters = mutableListOf<(String?) -> Unit>()
    private val expire = object : Runnable {
        override fun run() {
            if (engine?.snapshot()?.busy == true || preparing) main.postDelayed(this, 30_000)
            else release()
        }
    }

    fun warmUp(context: Context, complete: (String?) -> Unit = {}) {
        checkMain()
        main.removeCallbacks(expire)
        waiters.add(complete)
        if (preparing) return
        val existing = engine
        if (existing != null) {
            preparing = true
            val token = generation
            existing.warmUp { _, error -> if (token == generation) finishPreparation(error) }
            return
        }
        preparing = true
        val token = generation
        val application = context.applicationContext
        io.execute {
            var error: String? = null
            val location = try { ScreenOcrModelStore.prepare(application) }
                catch (failure: Exception) { error = failure.message ?: "OCR models unavailable"; null }
            main.post {
                if (token != generation) return@post
                if (location == null) { finishPreparation(error); return@post }
                val created = AccurateScreenOcrEngine(location.models, cacheDirectory = location.graphCache, allowText = true)
                engine = created
                created.warmUp { _, failure -> if (token == generation) finishPreparation(failure) }
            }
        }
    }

    private fun finishPreparation(error: String?) {
        preparing = false
        if (error != null) { engine?.close(); engine = null }
        val callbacks = waiters.toList()
        waiters.clear()
        callbacks.forEach { it(error) }
        scheduleExpiry()
    }

    /** Owns source until the engine consumes it, including model preparation failures. */
    fun recognize(context: Context, source: Bitmap, complete: (OcrRecognitionResult) -> Unit) {
        checkMain()
        val token = generation
        warmUp(context) { error ->
            val ready = engine
            if (error != null || token != generation || ready == null) {
                source.recycle()
                complete(OcrRecognitionResult(emptyList(), null, false, 0.0, error ?: "OCR request cancelled"))
            } else ready.recognize(source) { result ->
                complete(if (token == generation) result else
                    OcrRecognitionResult(emptyList(), null, false, result.elapsedMs, "OCR request cancelled"))
                scheduleExpiry()
            }
        }
    }

    private fun scheduleExpiry() { main.removeCallbacks(expire); main.postDelayed(expire, 300_000) }

    fun release() {
        checkMain()
        generation++
        main.removeCallbacks(expire)
        preparing = false
        engine?.close()
        engine = null
        val callbacks = waiters.toList()
        waiters.clear()
        callbacks.forEach { it("OCR request cancelled") }
    }

    private fun checkMain() = check(Looper.myLooper() == Looper.getMainLooper())
}
