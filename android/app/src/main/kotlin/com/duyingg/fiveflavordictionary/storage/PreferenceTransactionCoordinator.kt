package com.duyingg.fiveflavordictionary

import java.util.ArrayDeque

/** A process-wide, FIFO write lease. All entrypoints belong to the platform thread.
 * Groups are change topics, not independent locks: settings can gate history writes.
 * Graceful close drains admitted writes; detach is only for an already lost engine.
 */
class PreferenceTransactionCoordinator(
    private val checkAccess: () -> Unit = {},
    private val failure: (Throwable) -> Unit = {},
) {
    private enum class Phase { OPEN, CLOSING, CLOSED }
    private data class Request(
        val owner: Client,
        val group: String,
        val granted: (Long) -> Unit,
        val rejected: () -> Unit,
        var token: Long = 0,
    )

    private val clients = linkedSetOf<Client>()
    private val waiting = ArrayDeque<Request>()
    private var current: Request? = null
    private var nextToken = 0L
    private var mutationDepth = 0
    private var pumping = false

    inner class Client internal constructor(private val changed: (String) -> Unit) {
        private var phase = Phase.OPEN
        private val completions = mutableListOf<() -> Unit>()

        fun acquire(group: String, granted: (Long) -> Unit, rejected: () -> Unit) = mutate {
            if (phase != Phase.OPEN) safely(rejected)
            else waiting.addLast(Request(this, group, granted, rejected))
        }

        /** Only the client holding this exact token can finish a write. */
        fun release(token: Long) = mutate {
            if (current?.owner === this && current?.token == token) releaseCurrent()
        }

        fun closeWhenIdle(done: () -> Unit) = mutate {
            if (phase == Phase.CLOSED) safely(done)
            else {
                phase = Phase.CLOSING
                completions.add(done)
                completeIfIdle()
            }
        }

        /** The engine has already gone away; no further Dart work can be admitted. */
        fun detach() = mutate {
            if (phase != Phase.CLOSED) {
                phase = Phase.CLOSED
                clients.remove(this)
                val rejected = waiting.filter { it.owner === this }
                waiting.removeAll(rejected.toSet())
                rejected.forEach { safely(it.rejected) }
                if (current?.owner === this) releaseCurrent()
                completeCallbacks()
            }
        }

        internal fun notifyChanged(group: String) {
            if (phase != Phase.CLOSED) safely { changed(group) }
        }

        internal fun completeIfIdle() {
            if (phase != Phase.CLOSING || current?.owner === this || waiting.any { it.owner === this }) return
            phase = Phase.CLOSED
            clients.remove(this)
            completeCallbacks()
        }

        private fun completeCallbacks() {
            val callbacks = completions.toList()
            completions.clear()
            callbacks.forEach(::safely)
        }
    }

    fun connect(changed: (String) -> Unit): Client {
        checkAccess()
        return Client(changed).also(clients::add)
    }

    private fun releaseCurrent() {
        val previous = current ?: return
        current = null
        // Snapshot before callbacks: a callback can attach or dispose an engine.
        clients.toList().filter { it !== previous.owner }.forEach { it.notifyChanged(previous.group) }
        previous.owner.completeIfIdle()
    }

    private fun mutate(action: () -> Unit) {
        checkAccess()
        mutationDepth++
        try { action() }
        finally {
            mutationDepth--
            if (mutationDepth == 0) pump()
        }
    }

    private fun pump() {
        if (pumping) return
        pumping = true
        try {
            while (current == null && waiting.isNotEmpty()) {
                val request = waiting.removeFirst()
                request.token = ++nextToken
                current = request
                try { request.granted(request.token) }
                catch (error: Throwable) {
                    report(error)
                    // A dead messenger must not keep every other engine locked.
                    if (current === request) current = null
                    request.owner.completeIfIdle()
                }
                // A synchronous release may have cleared current. The loop, not
                // recursive callbacks, admits the next owner even under stress.
            }
        } finally { pumping = false }
    }

    private fun safely(action: () -> Unit) {
        try { action() } catch (error: Throwable) { report(error) }
    }

    private fun report(error: Throwable) {
        try { failure(error) } catch (_: Throwable) { /* Diagnostics cannot own a lease. */ }
    }
}
