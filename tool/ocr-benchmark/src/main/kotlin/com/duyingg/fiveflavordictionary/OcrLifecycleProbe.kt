package com.duyingg.fiveflavordictionary

import android.graphics.Bitmap
import java.io.File
import org.json.JSONObject

/** Exercises actual async callbacks and bitmap ownership, independent of recognition labels. */
internal class OcrLifecycleProbe {
    private val checks = linkedMapOf<String, Boolean>()
    private fun bitmap() = Bitmap.createBitmap(80, 80, Bitmap.Config.ARGB_8888)

    fun warm(engine: AccurateScreenOcrEngine, complete: (Double, String?) -> Unit) {
        var callbacks = 0
        fun ready(elapsed: Double, error: String?) {
            callbacks++
            checks["warm_callbacks_succeeded"] = error == null &&
                checks.getOrDefault("warm_callbacks_succeeded", true)
            if (callbacks != 2) return
            checks["coalesced_one_execution"] = engine.snapshot().warmupExecutions == 1
            engine.warmUp { cached, cachedError ->
                checks["ready_warmup_is_cached"] = cached == 0.0 && cachedError == null &&
                    engine.snapshot().warmupExecutions == 1
                complete(elapsed, error ?: if (checks.values.all { it }) null else "Lifecycle warmup probe failed")
            }
        }
        engine.warmUp(::ready)
        engine.warmUp(::ready)
        val rejected = bitmap()
        var rejectedCallbacks = 0
        engine.recognize(rejected) { result ->
            rejectedCallbacks++
            checks["warming_rejects_without_query"] = result.error != null && result.automaticQuery == null
        }
        checks["warming_recycles_source_once"] = rejected.isRecycled && rejectedCallbacks == 1
    }

    fun shutdown(engine: AccurateScreenOcrEngine, directory: File, complete: (JSONObject) -> Unit) {
        engine.close()
        engine.close()
        checks["close_is_idempotent"] = engine.snapshot().state == AccurateScreenOcrEngine.State.CLOSED &&
            !engine.snapshot().busy
        engine.warmUp { _, error -> checks["closed_warmup_rejected"] = error != null }
        val rejected = bitmap()
        engine.recognize(rejected) { result ->
            checks["closed_query_rejected"] = result.error != null && result.candidates.isEmpty() &&
                result.automaticQuery == null
        }
        checks["closed_query_releases_source"] = rejected.isRecycled

        val cancelled = AccurateScreenOcrEngine(directory)
        val pending = bitmap()
        var cancelledWarmups = 0
        cancelled.recognize(pending) { result ->
            checks["cancelled_preprocessing_no_query"] = result.error != null && result.automaticQuery == null &&
                result.candidates.isEmpty() && pending.isRecycled
            checks["close_cancels_pending_warmups"] = cancelledWarmups == 2
            checkSingleModel(directory, complete)
        }
        repeat(2) { cancelled.warmUp { _, error -> if (error != null) cancelledWarmups++ } }
        cancelled.close()
        cancelled.close()
    }

    private fun checkSingleModel(directory: File, complete: (JSONObject) -> Unit) {
        val model = File(directory, "ch_PP-OCRv5_rec_mobile.onnx")
        val cancelled = OnnxGlyphRecognizer(model, singleGlyph = true)
        val pending = bitmap()
        cancelled.recognize(pending) { result ->
            checks["single_cancelled_returns_error"] = result.error != null && result.automaticQuery == null &&
                result.candidates.isEmpty() && pending.isRecycled
            val closed = OnnxGlyphRecognizer(model, singleGlyph = true)
            closed.close()
            closed.close()
            val borrowed = bitmap()
            closed.recognizePrepared(borrowed) { value ->
                checks["closed_model_preserves_borrowed_bitmap"] = value.error != null && !borrowed.isRecycled
            }
            borrowed.recycle()
            complete(JSONObject().put("checks", JSONObject(checks as Map<*, *>))
                .put("passed", checks.values.all { it }).put("count", checks.size))
        }
        cancelled.close()
        cancelled.close()
    }
}
