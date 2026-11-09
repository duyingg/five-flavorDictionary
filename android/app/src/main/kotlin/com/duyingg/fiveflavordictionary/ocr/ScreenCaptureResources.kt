package com.duyingg.fiveflavordictionary

import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.os.Handler
import android.util.Log

/** A single capture's resources, retained independently until each release succeeds. */
internal class ScreenCaptureResources(main: Handler, private val callback: MediaProjection.Callback) {
    var projection: MediaProjection? = null
    var display: VirtualDisplay? = null
    var reader: ImageReader? = null
    private val reported = mutableSetOf<String>()
    private val release = DeferredRelease(::releaseAll,
        scheduleRetry = { retry -> main.postDelayed({ retry() }, 500) },
        failure = { report("capture", it) })

    private fun report(resource: String, error: RuntimeException) {
        if (reported.add(resource)) Log.e("DictionaryLookup", "Capture cleanup failed: $resource", error)
    }

    private fun releaseAll(): Boolean {
        reader?.let { runCatching { it.setOnImageAvailableListener(null, null) } }
        display?.let {
            try { it.release(); display = null }
            catch (error: RuntimeException) { report("display", error) }
        }
        reader?.let {
            try { it.close(); reader = null }
            catch (error: RuntimeException) { report("reader", error) }
        }
        projection?.let {
            runCatching { it.unregisterCallback(callback) }
            try { it.stop(); projection = null }
            catch (error: RuntimeException) { report("projection", error) }
        }
        return display == null && reader == null && projection == null
    }

    fun close(complete: () -> Unit = {}) = release.close(complete)
}
