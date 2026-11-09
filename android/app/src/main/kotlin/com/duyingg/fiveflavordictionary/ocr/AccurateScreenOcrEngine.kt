package com.duyingg.fiveflavordictionary

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.SystemClock
import android.os.Looper
import java.io.File
import kotlin.math.exp
import kotlin.math.ln

/** Experimental two-model review. Fusion scores rank candidates; they are not calibrated probabilities. */
internal class AccurateScreenOcrEngine(directory: File, private val warmupPasses: Int = 2,
    cacheDirectory: File? = null, cpuArena: Boolean = false,
    private val allowText: Boolean = false) : AutoCloseable {
    enum class State { COLD, WARMING, READY, CLOSED }
    data class Snapshot(val state: State, val busy: Boolean, val warmupExecutions: Int,
        val lastWarmupMs: Double, val lastRecognitionMs: Double, val queries: Int, val rejected: Int)
    private var state = State.COLD
    private var active = false
    private var warmupExecutions = 0
    private var lastWarmupMs = 0.0
    private var lastRecognitionMs = 0.0
    private var queries = 0
    private var rejected = 0
    private var warmupStarted = 0L
    private var warmingFromQuery = false
    private val warmupCallbacks = mutableListOf<(Double, String?) -> Unit>()
    init { require(warmupPasses in 1..3) }
    private val primary = OnnxGlyphRecognizer(File(directory, "ch_PP-OCRv5_rec_mobile.onnx"), singleGlyph = true, cacheDirectory = cacheDirectory, cpuArena = cpuArena, allowText = allowText)
    private val reviewer = OnnxGlyphRecognizer(File(directory, "PP-OCRv6_rec_small.onnx"), singleGlyph = true, cacheDirectory = cacheDirectory, cpuArena = cpuArena, allowText = allowText)
    fun modelLoads() = listOfNotNull(primary.loadSnapshot(), reviewer.loadSnapshot())

    fun recognize(source: Bitmap, complete: (OcrRecognitionResult) -> Unit) {
        checkMainThread()
        val error = when {
            state == State.CLOSED -> "OCR session closed"
            state == State.WARMING -> "OCR session warming"
            active -> "OCR session busy"
            else -> null
        }
        if (error != null) {
            rejected++
            source.recycle()
            complete(failure(error))
            return
        }
        active = true
        recognizeRaw(source) { raw ->
            active = false
            queries++
            lastRecognitionMs = raw.elapsedMs
            if (state == State.COLD && raw.error == null) state = State.READY
            complete(if (state == State.CLOSED) failure("OCR session closed", raw.elapsedMs) else raw)
            if (state == State.WARMING && warmingFromQuery) finishWarmup(raw.error)
        }
    }

    private fun recognizeRaw(source: Bitmap, complete: (OcrRecognitionResult) -> Unit) {
        val start = SystemClock.elapsedRealtimeNanos()
        val ready: (List<Bitmap>?) -> Unit = ready@ { lines ->
            source.recycle()
            if (state == State.CLOSED) {
                lines?.forEach {it.recycle()}
                complete(failure("OCR session closed"))
                return@ready
            }
            if (lines == null || lines.isEmpty()) {
                complete(OcrRecognitionResult(emptyList(), null, false,
                    (SystemClock.elapsedRealtimeNanos() - start) / 1_000_000.0, "Preprocessing failed"))
                return@ready
            }
            var beam=listOf(OcrCandidate("",1f))
            var automatic=true
            val automaticText=StringBuilder()
            fun line(index:Int) {
                if(state==State.CLOSED) {
                    for(i in index until lines.size) lines[i].recycle()
                    complete(failure("OCR session closed"));return
                }
                if(index==lines.size) {
                    val text=automaticText.toString()
                    complete(OcrRecognitionResult(beam,
                        text.takeIf {automatic && it.codePointCount(0,it.length) in 1..16},true,
                        (SystemClock.elapsedRealtimeNanos()-start)/1_000_000.0))
                    return
                }
                val prepared=lines[index]
                recognizePair(prepared) pair@ { first,second ->
                        prepared.recycle()
                        if(state==State.CLOSED) {
                            for(i in index+1 until lines.size) lines[i].recycle()
                            complete(failure("OCR session closed"));return@pair
                        }
                        val error=listOfNotNull(first.error,second.error).joinToString("\n").ifEmpty {null}
                        if(error!=null) {
                            for(i in index+1 until lines.size) lines[i].recycle()
                            complete(failure(error,(SystemClock.elapsedRealtimeNanos()-start)/1_000_000.0))
                            return@pair
                        }
                        val candidates=fuse(first,second)
                        val agreed=first.automaticQuery?.takeIf {
                            it==second.automaticQuery && it==candidates.firstOrNull()?.value}
                        automatic=automatic && agreed!=null
                        if(agreed!=null) automaticText.append(agreed)
                        beam=beam.flatMap {prefix -> candidates.map {candidate ->
                            OcrCandidate(prefix.value+candidate.value,minOf(prefix.confidence,candidate.confidence))
                        }}.sortedByDescending {it.confidence}.distinctBy {it.value}.take(3)
                        // Do not silently skip a blank/unreadable line and query
                        // the remaining text as though the whole frame matched.
                        if(beam.isEmpty()) automatic=false
                        line(index+1)
                }
            }
            line(0)
        }
        if(allowText) OcrImagePreprocessor.prepareLines(source,ready)
        else OcrImagePreprocessor.prepare(source,enhanced=true) {ready(it?.let(::listOf))}
    }

    private fun recognizePair(prepared:Bitmap, complete:(OcrRecognitionResult,OcrRecognitionResult)->Unit) {
        if(!allowText || Runtime.getRuntime().availableProcessors()<2) {
            primary.recognizePrepared(prepared) {first ->
                reviewer.recognizePrepared(prepared) {second -> complete(first,second)}
            }
            return
        }
        // Both readers borrow the same immutable bitmap. Release it only after
        // both callbacks, including cancellation, have returned to the main thread.
        var first:OcrRecognitionResult?=null
        var second:OcrRecognitionResult?=null
        fun deliver() {val a=first;val b=second;if(a!=null && b!=null) complete(a,b)}
        primary.recognizePrepared(prepared) {first=it;deliver()}
        reviewer.recognizePrepared(prepared) {second=it;deliver()}
    }

    private fun fuse(first:OcrRecognitionResult, second:OcrRecognitionResult): List<OcrCandidate> {
        val a=first.candidates.associate {it.value to it.confidence.toDouble()}
        val b=second.candidates.associate {it.value to it.confidence.toDouble()}
        val floorA=((a.values.minOrNull()?:0.0)*.01).coerceAtLeast(1e-30)
        val floorB=((b.values.minOrNull()?:0.0)*.01).coerceAtLeast(1e-30)
        return (a.keys+b.keys).map {value ->
            OcrCandidate(value,exp(.65*ln((a[value]?:floorA).coerceAtLeast(1e-30))+
                .35*ln((b[value]?:floorB).coerceAtLeast(1e-30))).toFloat())
        }.sortedWith(compareByDescending<OcrCandidate> {it.confidence}.thenBy {it.value}).take(3)
    }

    /** Explicit setup cost, recorded separately from recognition; never consumes clipboard data. */
    fun warmUp(complete: (Double, String?) -> Unit) {
        checkMainThread()
        when (state) {
            State.CLOSED -> { complete(0.0, "OCR session closed"); return }
            State.READY -> { complete(0.0, null); return }
            State.WARMING -> { warmupCallbacks.add(complete); return }
            State.COLD -> Unit
        }
        warmupCallbacks.add(complete)
        state = State.WARMING
        warmupStarted = SystemClock.elapsedRealtimeNanos()
        warmingFromQuery = active
        if (active) return
        active = true
        warmupExecutions++
        fun pass(remaining: Int) {
            if (state != State.WARMING) return
            val bitmap = Bitmap.createBitmap(80, 80, Bitmap.Config.ARGB_8888)
            Canvas(bitmap).apply {
                drawColor(Color.WHITE)
                drawText("永", 10f, 64f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 56f })
            }
            recognizeRaw(bitmap) { result ->
                if (state != State.WARMING) return@recognizeRaw
                if (result.error != null || remaining == 1)
                    finishWarmup(result.error)
                else pass(remaining - 1)
            }
        }
        pass(warmupPasses)
    }

    private fun finishWarmup(error: String?) {
        if (state != State.WARMING) return
        active = false
        warmingFromQuery = false
        lastWarmupMs = (SystemClock.elapsedRealtimeNanos() - warmupStarted) / 1_000_000.0
        state = if (error == null) State.READY else State.COLD
        val callbacks = warmupCallbacks.toList()
        warmupCallbacks.clear()
        callbacks.forEach { it(lastWarmupMs, error) }
    }

    fun snapshot(): Snapshot {
        checkMainThread()
        return Snapshot(state, active, warmupExecutions, lastWarmupMs, lastRecognitionMs, queries, rejected)
    }

    override fun close() {
        checkMainThread()
        if (state == State.CLOSED) return
        state = State.CLOSED
        active = false
        warmingFromQuery = false
        primary.close()
        reviewer.close()
        val callbacks = warmupCallbacks.toList()
        warmupCallbacks.clear()
        callbacks.forEach { it(0.0, "OCR session closed") }
    }

    private fun failure(error: String, elapsed: Double = 0.0) =
        OcrRecognitionResult(emptyList(), null, false, elapsed, error)
    private fun checkMainThread() = check(Looper.myLooper() == Looper.getMainLooper())
}
