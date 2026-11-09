package com.duyingg.fiveflavordictionary

/** A failed release retains ownership; callers are acknowledged only after a successful retry. */
internal class DeferredRelease(
    private val release: () -> Boolean,
    private val scheduleRetry: (() -> Unit) -> Unit,
    private val failure: (RuntimeException) -> Unit
) {
    private var released = false
    private var retryPending = false
    private val waiters = mutableListOf<() -> Unit>()

    fun close(complete: () -> Unit = {}) {
        if (released) { notify(complete); return }
        waiters.add(complete)
        if (!retryPending) attempt()
    }

    private fun attempt() {
        val done = try { release() } catch (error: RuntimeException) { failure(error); false }
        if (done) {
            released = true
            val callbacks = waiters.toList()
            waiters.clear()
            callbacks.forEach(::notify)
        } else {
            retryPending = true
            scheduleRetry { retryPending = false; attempt() }
        }
    }

    private fun notify(callback: () -> Unit) {
        try { callback() } catch (error: RuntimeException) { failure(error) }
    }
}
