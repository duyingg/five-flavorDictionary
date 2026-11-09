package com.duyingg.fiveflavordictionary

import java.util.UUID

internal enum class LookupMode { OCR, ACCESSIBILITY }
internal enum class LookupPhase {
    AWAITING_PERMISSION, STARTING_CAPTURE, CAPTURING, SELECTING, RECOGNIZING,
    POINT_SELECTING, CLOSING
}
internal enum class LookupResource { PERMISSION, CAPTURE, POINT_OVERLAY }
internal data class BallPlacement(
    val x: Int, val y: Int, val sleeping: Boolean, val dockLeft: Boolean, val areaHeight: Int
)
internal data class LookupReturnTarget(val keepBall: Boolean, val ball: BallPlacement?)
internal sealed interface LookupOutcome {
    data object Cancelled : LookupOutcome
    data object BlackScreen : LookupOutcome
    data class Query(val value: String) : LookupOutcome
    data class Failed(val message: String) : LookupOutcome
}
internal data class LookupSnapshot(
    val id: String, val mode: LookupMode, val phase: LookupPhase,
    val target: LookupReturnTarget
)
internal data class LookupCompletion(val session: LookupSnapshot, val outcome: LookupOutcome)

/**
 * One process-wide user lookup. Android owners retain their own resources and
 * acknowledge release through a lease. CLOSING blocks another lookup until all
 * leases are closed; a late callback can neither complete nor cancel a successor.
 * All methods run on the injected owner thread (Android's main thread in production).
 */
internal class LookupSessionCoordinator(
    private val checkThread: () -> Unit = {},
    private val cleanupFailure: (Throwable) -> Unit = {}
) {
    private class Active(
        var snapshot: LookupSnapshot, val owner: Any,
        var complete: ((LookupCompletion) -> Unit)?
    ) {
        val resources = linkedMapOf<LookupResource, Lease>()
        var outcome: LookupOutcome? = null
    }

    internal class Lease internal constructor(
        internal val cancel: () -> Unit, private val release: (Lease) -> Unit
    ) : AutoCloseable {
        override fun close() = release(this)
    }

    private var active: Active? = null
    private val idleObservers = mutableSetOf<() -> Unit>()
    val snapshot: LookupSnapshot? get() { checkThread(); return active?.snapshot }

    /** A replacement floating service can resume once the old owner has drained. */
    fun observeIdle(observer: () -> Unit): AutoCloseable {
        checkThread()
        idleObservers.add(observer)
        return AutoCloseable { checkThread(); idleObservers.remove(observer) }
    }

    fun begin(owner: Any, mode: LookupMode, target: LookupReturnTarget,
        complete: (LookupCompletion) -> Unit): String? {
        checkThread()
        if (active != null) return null
        val phase = if (mode == LookupMode.OCR) LookupPhase.AWAITING_PERMISSION else LookupPhase.POINT_SELECTING
        val session = LookupSnapshot(UUID.randomUUID().toString(), mode, phase, target)
        active = Active(session, owner, complete)
        return session.id
    }

    fun isIn(id: String?, vararg phases: LookupPhase): Boolean {
        checkThread()
        val session = active?.snapshot ?: return false
        return id != null && session.id == id && session.phase in phases
    }

    fun advance(id: String?, next: LookupPhase): Boolean {
        checkThread()
        val session = active ?: return false
        if (id == null || id != session.snapshot.id) return false
        val allowed = when (session.snapshot.phase) {
            LookupPhase.AWAITING_PERMISSION -> next == LookupPhase.STARTING_CAPTURE
            LookupPhase.STARTING_CAPTURE -> next == LookupPhase.CAPTURING
            LookupPhase.CAPTURING -> next == LookupPhase.SELECTING
            LookupPhase.SELECTING -> next == LookupPhase.RECOGNIZING
            LookupPhase.RECOGNIZING -> next == LookupPhase.SELECTING
            else -> false
        }
        if (!allowed) return false
        session.snapshot = session.snapshot.copy(phase = next)
        return true
    }

    fun attach(id: String?, resource: LookupResource, cancel: () -> Unit): Lease? {
        checkThread()
        val session = active ?: return null
        if (id == null || session.snapshot.id != id || session.outcome != null ||
            resource in session.resources) return null
        val valid = when (resource) {
            LookupResource.PERMISSION -> session.snapshot.phase == LookupPhase.AWAITING_PERMISSION
            LookupResource.CAPTURE -> session.snapshot.phase == LookupPhase.STARTING_CAPTURE
            LookupResource.POINT_OVERLAY -> session.snapshot.phase == LookupPhase.POINT_SELECTING
        }
        if (!valid) return null
        return Lease(cancel) { lease ->
            checkThread()
            if (active === session && session.resources[resource] === lease) {
                session.resources.remove(resource)
                publishIfReleased(session)
            }
        }.also { session.resources[resource] = it }
    }

    fun finish(id: String?, outcome: LookupOutcome = LookupOutcome.Cancelled): Boolean {
        checkThread()
        val session = active ?: return false
        if (id == null || id != session.snapshot.id || session.outcome != null) return false
        session.outcome = outcome
        session.snapshot = session.snapshot.copy(phase = LookupPhase.CLOSING)
        // A cancellation callback may synchronously close its lease. Iterate a
        // snapshot, and never acknowledge a resource on its owner's behalf.
        session.resources.values.toList().forEach { lease ->
            try { lease.cancel() } catch (failure: RuntimeException) { cleanupFailure(failure) }
        }
        publishIfReleased(session)
        return true
    }

    /** Forget a destroyed UI owner before cancellation can invoke any callbacks. */
    fun detach(owner: Any) {
        checkThread()
        val session = active?.takeIf { it.owner === owner } ?: return
        session.complete = null
        finish(session.snapshot.id)
    }

    private fun publishIfReleased(session: Active) {
        if (active !== session || session.resources.isNotEmpty()) return
        val outcome = session.outcome ?: return
        active = null
        val complete = session.complete
        session.complete = null
        try { complete?.invoke(LookupCompletion(session.snapshot, outcome)) }
        finally {
            // Completion may have immediately started a black-screen fallback.
            for (observer in idleObservers.toList()) {
                if (active == null && observer in idleObservers) {
                    try { observer() } catch (failure: RuntimeException) { cleanupFailure(failure) }
                }
            }
        }
    }
}
