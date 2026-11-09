package com.duyingg.fiveflavordictionary

import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.view.WindowManager

/** Owns one WindowManager registration, including an addView that failed partway. */
internal class LookupOverlayRelease(private val windows: WindowManager, private val view: View) {
    private val main = Handler(Looper.getMainLooper())
    private var reported = false
    private val release = DeferredRelease(
        release = ::remove,
        scheduleRetry = { retry -> main.postDelayed({ retry() }, 500) },
        failure = { report(it) }
    )

    private fun report(error: RuntimeException) {
        if (!reported) Log.e("DictionaryLookup", "Retaining lookup window until removal succeeds", error)
        reported = true
    }

    private fun remove(): Boolean {
        // Registration can precede onAttachedToWindow. Always ask WindowManager.
        val removed = try {
            windows.removeViewImmediate(view)
            !view.isAttachedToWindow && view.parent == null
        } catch (error: IllegalArgumentException) {
            !view.isAttachedToWindow && view.parent == null
        } catch (error: RuntimeException) { report(error); false }
        if (!removed) {
            view.visibility = View.GONE
            runCatching {
                val params = view.layoutParams as WindowManager.LayoutParams
                params.flags = params.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                windows.updateViewLayout(view, params)
            }
        }
        return removed
    }

    fun close(complete: () -> Unit = {}) = release.close(complete)
}
