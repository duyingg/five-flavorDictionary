package com.duyingg.fiveflavordictionary

import android.graphics.Bitmap
import android.os.SystemClock

/** UI-independent pipeline shared by the floating window and the OCR benchmark. */
internal object ScreenOcrPipeline {
    const val AUTO_CONFIDENCE = .75f
    enum class Policy { PADDED, REPEAT_FALLBACK, REPEAT_LINE, FAST_LINE }
    /** Takes ownership of source; completes exactly once on the main thread. */
    fun recognize(source: Bitmap, policy: Policy = Policy.PADDED, result: (OcrRecognitionResult) -> Unit) {
        val start = SystemClock.elapsedRealtimeNanos()
        fun complete(current: List<OcrCandidate>, previous: List<OcrCandidate>,
            enhanced: Boolean, error: String? = null) {
            source.recycle()
            val candidates = (previous + current).groupBy { it.value }
                .map { (_, values) -> values.maxBy { it.confidence } }.sortedByDescending { it.confidence }.take(32)
            val automatic = candidates.singleOrNull()?.takeIf { it.confidence >= AUTO_CONFIDENCE }?.value
            result(OcrRecognitionResult(candidates, automatic, enhanced,
                (SystemClock.elapsedRealtimeNanos() - start) / 1_000_000.0, error))
        }
        fun pass(enhanced: Boolean, previous: List<OcrCandidate>) {
            val normalize = if (policy == Policy.FAST_LINE) !enhanced else enhanced
            val repeated = if (enhanced) policy != Policy.PADDED
                else policy == Policy.REPEAT_LINE || policy == Policy.FAST_LINE
            ScreenOcrEngine.prepare(source, normalize, repeat = repeated) { prepared ->
                if (prepared == null) {
                    complete(emptyList(), previous, enhanced, "图像处理失败，请重新框选")
                    return@prepare
                }
                try {
                    ScreenOcrEngine.process(prepared).addOnCompleteListener { task ->
                        prepared.recycle()
                        val current = if (task.isSuccessful) ScreenOcrEngine.candidates(task.result) else emptyList()
                        val retryConfidence = if (policy == Policy.FAST_LINE) .45f else AUTO_CONFIDENCE
                        if (!enhanced && (current.isEmpty() || current.any { it.confidence < retryConfidence }))
                            pass(true, current)
                        else complete(current, previous, enhanced,
                            if (!task.isSuccessful) "识别失败，请重新框选" else null)
                    }
                } catch (_: RuntimeException) {
                    prepared.recycle()
                    complete(emptyList(), previous, enhanced, "识别暂不可用，请重新框选")
                }
            }
        }
        pass(false, emptyList())
    }
}
