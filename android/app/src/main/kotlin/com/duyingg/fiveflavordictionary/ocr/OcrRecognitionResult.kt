package com.duyingg.fiveflavordictionary

internal object ScreenOcrConfiguration { const val PREFERENCES = "floating_search" }

internal data class OcrCandidate(val value: String, val confidence: Float)

/** Candidates contain ordered Han text; automaticQuery has passed the two-model gate. */
internal data class OcrRecognitionResult(
    val candidates: List<OcrCandidate>,
    val automaticQuery: String?,
    val enhanced: Boolean,
    val elapsedMs: Double,
    val error: String? = null,
)
