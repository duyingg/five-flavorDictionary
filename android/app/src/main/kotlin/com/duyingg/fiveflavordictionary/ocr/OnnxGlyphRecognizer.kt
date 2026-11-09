package com.duyingg.fiveflavordictionary

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.io.File
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Serialized CPU recognizer; full input and exact single-glyph CTC decoding. */
internal class OnnxGlyphRecognizer(private val model: File, private val inputWidth: Int = 320,
    private val adaptive: Boolean = false, private val singleGlyph: Boolean = false,
    private val cacheDirectory: File? = null, private val cpuArena: Boolean = false,
    private val allowText: Boolean = false) : AutoCloseable {
    init { require(inputWidth in 48..320 && inputWidth % 16 == 0) }
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val environment by lazy { OrtEnvironment.getEnvironment() }
    private var session: OrtSession? = null
    private var characters = emptyList<String>()
    // Accessed only by this model's serialized worker; no score arrays escape a callback.
    private var scoreBuffer = FloatArray(0)
    private var inputBuffer = FloatArray(0)
    private var pixelBuffer = IntArray(0)
    private val glyphWorkspace = SingleGlyphCtcDecoder.Workspace()
    private var closed = false
    data class LoadSnapshot(val model: String, val milliseconds: Double, val optimizedCache: Boolean)
    @Volatile private var loadSnapshot: LoadSnapshot? = null
    fun loadSnapshot(): LoadSnapshot? = loadSnapshot
    private data class Decoded(val candidates: List<OcrCandidate>, val tokens: Int)

    fun recognize(source: Bitmap, complete: (OcrRecognitionResult) -> Unit) {
        checkMainThread()
        if (closed) { source.recycle(); complete(closedResult()); return }
        val start = SystemClock.elapsedRealtimeNanos()
        OcrImagePreprocessor.prepare(source, enhanced = true) { prepared ->
            source.recycle()
            if (prepared == null) {
                complete(OcrRecognitionResult(emptyList(), null, false, 0.0, "Preprocessing failed"))
                return@prepare
            }
            recognizePrepared(prepared, start, true, complete)
        }
    }

    fun recognizePrepared(prepared: Bitmap, complete: (OcrRecognitionResult) -> Unit) {
        recognizePrepared(prepared, SystemClock.elapsedRealtimeNanos(), false, complete)
    }

    private fun recognizePrepared(prepared: Bitmap, start: Long, ownsBitmap: Boolean,
        complete: (OcrRecognitionResult) -> Unit) {
        checkMainThread()
        if (closed) {
            if (ownsBitmap) prepared.recycle()
            complete(closedResult())
            return
        }
        worker.execute {
                var error: String? = null
                var enhanced = false
                val decoded = try {
                    val fast = run(prepared, inputWidth)
                    if (adaptive && inputWidth < 320 && (fast.tokens != 1 ||
                            (fast.candidates.singleOrNull()?.confidence ?: 0f) < .95f)) {
                        enhanced = true
                        run(prepared, 320)
                    } else fast
                }
                    catch (failure: Exception) { error = failure.stackTraceToString(); Decoded(emptyList(), 0) }
                    finally { if (ownsBitmap) prepared.recycle() }
                val automatic = decoded.candidates.firstOrNull()
                    ?.takeIf { (decoded.tokens == 1 || (allowText && decoded.tokens in 2..16)) &&
                        it.confidence >= .95f }?.value
                val elapsed = (SystemClock.elapsedRealtimeNanos() - start) / 1_000_000.0
                main.post {
                    complete(if (closed) closedResult(elapsed)
                        else OcrRecognitionResult(decoded.candidates, automatic, enhanced, elapsed, error))
                }
        }
    }

    private fun run(bitmap: Bitmap, inputWidth: Int): Decoded {
        val runtime = session ?: loadSession().also { session = it }
        val crop = trim(bitmap) ?: return Decoded(emptyList(), 0)
        val width = if (allowText) ((ceil(48.0*crop.width/crop.height/32).toInt()*32)
            .coerceIn(inputWidth,960)) else inputWidth
        return infer(runtime, crop, bitmap, width)
    }

    private fun loadSession(): OrtSession {
        val start = SystemClock.elapsedRealtimeNanos()
        val cached = cacheDirectory?.let { File(it, "${model.name}.optimized.onnx") }
        fun create(source: File, useCache: Boolean, persist: Boolean = true): OrtSession = OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(2)
            options.setInterOpNumThreads(1)
            options.setCPUArenaAllocator(cpuArena)
            options.setMemoryPatternOptimization(cpuArena)
            options.setOptimizationLevel(if (useCache) OrtSession.SessionOptions.OptLevel.NO_OPT
                else OrtSession.SessionOptions.OptLevel.ALL_OPT)
            val pending = if (persist && !useCache && cached != null && (cached.parentFile!!.isDirectory || cached.parentFile!!.mkdirs()))
                File(cached.parentFile, cached.name + ".pending") else null
            pending?.delete()
            if (pending != null) options.setOptimizedModelFilePath(pending.path)
            val loaded = try { environment.createSession(source.path, options) }
                catch (error: Exception) { pending?.delete(); throw error }
            try {
                val dictionary = loaded.metadata.customMetadata["character"] ?: error("Missing character dictionary")
                characters = listOf("") + dictionary.split('\n') + listOf(" ")
                if (pending?.isFile == true && !pending.renameTo(cached!!)) pending.delete()
                loadSnapshot = LoadSnapshot(model.name, (SystemClock.elapsedRealtimeNanos() - start) / 1_000_000.0, useCache)
                loaded
            } catch (error: Exception) {
                loaded.close()
                pending?.delete()
                throw error
            }
        }
        if (cached?.isFile == true) {
            try { return create(cached, true) }
            catch (_: Exception) { cached.delete() }
        }
        return try { create(model, false) }
            catch (error: Exception) {
                // An optional graph cache (full/read-only storage, interrupted write) cannot disable OCR.
                if (cached == null) throw error
                create(model, false, persist = false)
            }
    }

    private fun infer(runtime: OrtSession, crop: Bitmap, bitmap: Bitmap, inputWidth: Int): Decoded {
        val resizedWidth = ceil(48.0 * crop.width / crop.height).toInt().coerceIn(1, inputWidth)
        val resized = Bitmap.createScaledBitmap(crop, resizedWidth, 48, true)
        if (pixelBuffer.size < resizedWidth * 48) pixelBuffer = IntArray(resizedWidth * 48)
        val pixels = pixelBuffer
        resized.getPixels(pixels, 0, resizedWidth, 0, 0, resizedWidth, 48)
        if (resized !== crop && resized !== bitmap) resized.recycle()
        if (crop !== bitmap) crop.recycle()
        if (inputBuffer.size != 3 * 48 * inputWidth) inputBuffer = FloatArray(3 * 48 * inputWidth)
        else inputBuffer.fill(0f)
        val input = inputBuffer
        for (y in 0 until 48) for (x in 0 until resizedWidth) {
            val color = pixels[y * resizedWidth + x]
            val offset = y * inputWidth + x
            input[offset] = Color.blue(color) / 127.5f - 1f
            input[48 * inputWidth + offset] = Color.green(color) / 127.5f - 1f
            input[2 * 48 * inputWidth + offset] = Color.red(color) / 127.5f - 1f
        }
        OnnxTensor.createTensor(environment, FloatBuffer.wrap(input), longArrayOf(1, 3, 48, inputWidth.toLong())).use { tensor ->
            runtime.run(mapOf(runtime.inputNames.first() to tensor)).use { output ->
                val probabilities = output[0] as OnnxTensor
                val dimensions = probabilities.info.shape
                val steps = dimensions[1].toInt()
                val classes = dimensions[2].toInt()
                check(classes == characters.size) { "Dictionary mismatch: $classes != ${characters.size}" }
                if (scoreBuffer.size != steps * classes) scoreBuffer = FloatArray(steps * classes)
                val scores = scoreBuffer
                probabilities.floatBuffer.get(scores)
                val values = linkedMapOf<String, Float>()
                var previous = -1
                var tokens = 0
                val text = StringBuilder()
                var textScore = 1f
                for (step in 0 until steps) {
                    var bestIndex = 0
                    var bestScore = Float.NEGATIVE_INFINITY
                    for (label in 0 until classes) {
                        val score = scores[step * classes + label]
                        if (score > bestScore) { bestScore = score; bestIndex = label }
                    }
                    if (bestIndex != 0 && bestIndex != previous) {
                        tokens++
                        val character = characters[bestIndex]
                        val code = character.codePointAt(0)
                        if (Character.UnicodeScript.of(code) == Character.UnicodeScript.HAN) {
                            values[character] = max(values[character] ?: 0f, bestScore)
                            text.append(character)
                            textScore = min(textScore,bestScore)
                        }
                    }
                    previous = bestIndex
                }
                val greedy = values.map { OcrCandidate(it.key, it.value) }
                // Preserve reading order and repeated characters (e.g. 人人).
                // Keep exact single-glyph decoding for a one-character result.
                if (allowText && text.codePointCount(0,text.length)>1) {
                    val value=text.toString()
                    return Decoded(listOf(OcrCandidate(value,textScore)),
                        if (tokens==value.codePointCount(0,value.length)) tokens else 0)
                }
                if (!singleGlyph) return Decoded(greedy, tokens)
                val ranked = SingleGlyphCtcDecoder.decode(scores, steps, characters, glyphWorkspace).map {
                    OcrCandidate(characters[it.index], it.probability)
                }
                val agrees = tokens == 1 && greedy.singleOrNull()?.let {
                    it.value == ranked.firstOrNull()?.value && it.confidence >= .95f
                } == true
                return Decoded(ranked.ifEmpty { greedy }, if (agrees) 1 else 0)
            }
        }
    }

    private fun trim(source: Bitmap): Bitmap? {
        val pixels = IntArray(source.width * source.height)
        source.getPixels(pixels, 0, source.width, 0, 0, source.width, source.height)
        val background = Color.red(pixels[0])
        var left = source.width; var right = -1; var top = source.height; var bottom = -1
        for (y in 0 until source.height) for (x in 0 until source.width) {
            if (abs(Color.red(pixels[y * source.width + x]) - background) > 24) {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        if (right < left) return null
        val margin = max(2, (min(right - left + 1, bottom - top + 1) * .08f).toInt())
        left = (left - margin).coerceAtLeast(0); top = (top - margin).coerceAtLeast(0)
        right = (right + margin + 1).coerceAtMost(source.width); bottom = (bottom + margin + 1).coerceAtMost(source.height)
        return Bitmap.createBitmap(source, left, top, right - left, bottom - top)
    }

    override fun close() {
        checkMainThread()
        if (closed) return
        closed = true
        worker.execute {
            try { session?.close() }
            finally {
                session = null
                characters = emptyList()
                scoreBuffer = FloatArray(0)
                inputBuffer = FloatArray(0)
                pixelBuffer = IntArray(0)
                glyphWorkspace.reset(0)
            }
        }
        worker.shutdown()
    }

    private fun checkMainThread() = check(Looper.myLooper() == Looper.getMainLooper())
    private fun closedResult(elapsed: Double = 0.0) =
        OcrRecognitionResult(emptyList(), null, false, elapsed, "OCR session closed")
}
