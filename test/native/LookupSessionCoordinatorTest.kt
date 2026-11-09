package com.duyingg.fiveflavordictionary

private class Fixture {
    val failures = mutableListOf<Throwable>()
    val coordinator = LookupSessionCoordinator(cleanupFailure = failures::add)
    val owner = Any()
    val target = LookupReturnTarget(true, BallPlacement(2, 40, true, false, 800))
    val completions = mutableListOf<LookupCompletion>()
    fun begin(mode: LookupMode = LookupMode.OCR) =
        coordinator.begin(owner, mode, target, completions::add)!!
}

fun main() {
    var count = 0
    fun test(name: String, body: () -> Unit) {
        body()
        println("PASS: $name")
        count++
    }
    test("OCR and point lookup share one admission gate") {
        val f = Fixture()
        f.begin()
        check(f.coordinator.begin(Any(), LookupMode.ACCESSIBILITY, f.target) {} == null)
        check(f.coordinator.begin(f.owner, LookupMode.OCR, f.target) {} == null)
    }
    test("only legal capture transitions are accepted") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        check(!c.advance(id, LookupPhase.RECOGNIZING))
        check(c.advance(id, LookupPhase.STARTING_CAPTURE))
        check(!c.advance(id, LookupPhase.STARTING_CAPTURE))
        check(c.advance(id, LookupPhase.CAPTURING))
        check(c.advance(id, LookupPhase.SELECTING))
        repeat(30) {
            check(c.advance(id, LookupPhase.RECOGNIZING))
            check(!c.advance(id, LookupPhase.RECOGNIZING))
            check(c.advance(id, LookupPhase.SELECTING))
        }
        check(c.finish(id))
        check(!c.advance(id, LookupPhase.SELECTING))
    }
    test("permission rotation releases the old owner without ending consent") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        val old = c.attach(id, LookupResource.PERMISSION) { error("rotated owner cancelled") }!!
        old.close()
        check(c.isIn(id, LookupPhase.AWAITING_PERMISSION))
        var cancelled = 0
        val fresh = c.attach(id, LookupResource.PERMISSION) { cancelled++ }!!
        c.finish(id)
        old.close()
        check(cancelled == 1 && f.completions.isEmpty())
        fresh.close()
        check(f.completions.size == 1)
    }
    test("cancellation waits for both consent and capture owners") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        var stopPermission = 0; var stopCapture = 0
        val permission = c.attach(id, LookupResource.PERMISSION) { stopPermission++ }!!
        check(c.advance(id, LookupPhase.STARTING_CAPTURE))
        val capture = c.attach(id, LookupResource.CAPTURE) { stopCapture++ }!!
        check(c.advance(id, LookupPhase.CAPTURING))
        c.finish(id)
        check(c.isIn(id, LookupPhase.CLOSING))
        check(stopPermission == 1 && stopCapture == 1 && f.completions.isEmpty())
        permission.close()
        check(c.begin(f.owner, LookupMode.ACCESSIBILITY, f.target) {} == null)
        capture.close()
        check(c.snapshot == null && f.completions.single().outcome == LookupOutcome.Cancelled)
        capture.close()
        check(f.completions.size == 1)
    }
    test("late grants and resource attachments are rejected while closing") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        val permission = c.attach(id, LookupResource.PERMISSION) {}!!
        c.finish(id)
        check(!c.advance(id, LookupPhase.STARTING_CAPTURE))
        check(c.attach(id, LookupResource.CAPTURE) {} == null)
        check(c.attach(id, LookupResource.PERMISSION) {} == null)
        check(!c.finish(id, LookupOutcome.Query("旧")))
        permission.close()
    }
    test("lease identities reject duplicate and unrelated resource owners") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        check(c.attach(id, LookupResource.POINT_OVERLAY) {} == null)
        check(c.attach("stale", LookupResource.PERMISSION) {} == null)
        val lease = c.attach(id, LookupResource.PERMISSION) {}!!
        check(c.attach(id, LookupResource.PERMISSION) {} == null)
        lease.close(); c.finish(id)
    }
    test("stale completion cannot restore the window of a successor") {
        val f = Fixture(); val c = f.coordinator; val old = f.begin()
        val lease = c.attach(old, LookupResource.PERMISSION) {}!!
        c.finish(old); lease.close()
        val fresh = f.begin(LookupMode.ACCESSIBILITY)
        lease.close()
        check(!c.finish(old, LookupOutcome.Query("旧")))
        check(!c.finish(null))
        check(c.isIn(fresh, LookupPhase.POINT_SELECTING))
        c.finish(fresh, LookupOutcome.Query("新"))
        check(f.completions.last().outcome == LookupOutcome.Query("新"))
    }
    test("destroyed floating owner is forgotten before synchronous cancellation") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin(LookupMode.ACCESSIBILITY)
        lateinit var lease: LookupSessionCoordinator.Lease
        lease = c.attach(id, LookupResource.POINT_OVERLAY) { lease.close() }!!
        c.detach(Any())
        check(c.snapshot != null)
        c.detach(f.owner)
        check(c.snapshot == null && f.completions.isEmpty())
    }
    test("destroy during closing suppresses an already pending restoration") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        val lease = c.attach(id, LookupResource.PERMISSION) {}!!
        c.finish(id, LookupOutcome.Failed("启动失败"))
        c.detach(f.owner)
        lease.close()
        check(f.completions.isEmpty() && c.snapshot == null)
    }
    test("black-screen fallback begins only after capture destruction and preserves origin") {
        val f = Fixture(); val c = f.coordinator
        var next: String? = null
        val id = c.begin(f.owner, LookupMode.OCR, f.target) { result ->
            check(result.outcome == LookupOutcome.BlackScreen)
            next = c.begin(f.owner, LookupMode.ACCESSIBILITY, result.session.target, f.completions::add)
        }!!
        check(c.advance(id, LookupPhase.STARTING_CAPTURE))
        val capture = c.attach(id, LookupResource.CAPTURE) {}!!
        check(c.advance(id, LookupPhase.CAPTURING))
        c.finish(id, LookupOutcome.BlackScreen)
        check(next == null)
        capture.close()
        check(next != null && c.snapshot?.target == f.target && c.snapshot?.mode == LookupMode.ACCESSIBILITY)
        check(!c.finish(id))
        c.finish(next)
        check(f.completions.single().session.target == f.target)
    }
    test("one failing cancellation does not skip other resource owners") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        val permission = c.attach(id, LookupResource.PERMISSION) { error("window failure") }!!
        c.advance(id, LookupPhase.STARTING_CAPTURE)
        var captureStopped = false
        val capture = c.attach(id, LookupResource.CAPTURE) { captureStopped = true }!!
        c.finish(id)
        check(captureStopped && f.failures.size == 1 && c.snapshot?.phase == LookupPhase.CLOSING)
        permission.close(); capture.close()
        check(f.completions.size == 1)
    }
    test("completion may immediately start a successor without old cleanup touching it") {
        val f = Fixture(); val c = f.coordinator
        var next: String? = null
        val id = c.begin(f.owner, LookupMode.ACCESSIBILITY, f.target) { next = f.begin() }!!
        lateinit var lease: LookupSessionCoordinator.Lease
        lease = c.attach(id, LookupResource.POINT_OVERLAY) { lease.close() }!!
        c.finish(id)
        check(c.snapshot?.id == next && next != null)
        lease.close()
        check(c.snapshot?.id == next)
    }
    test("thread confinement is checked for reads, writes and release") {
        var permitted = true
        val c = LookupSessionCoordinator(checkThread = { check(permitted) })
        val id = c.begin(Any(), LookupMode.OCR, LookupReturnTarget(false, null)) {}!!
        val lease = c.attach(id, LookupResource.PERMISSION) {}!!
        permitted = false
        check(runCatching { c.snapshot }.isFailure)
        check(runCatching { c.finish(id) }.isFailure)
        check(runCatching { lease.close() }.isFailure)
        permitted = true
        c.finish(id); lease.close()
        check(c.snapshot == null)
    }
    test("repeated cancellation and resource release preserve exactly-once completion") {
        val f = Fixture(); val c = f.coordinator
        repeat(2000) { i ->
            val mode = if (i % 2 == 0) LookupMode.OCR else LookupMode.ACCESSIBILITY
            val resource = if (mode == LookupMode.OCR) LookupResource.PERMISSION else LookupResource.POINT_OVERLAY
            val id = f.begin(mode)
            val lease = c.attach(id, resource) {}!!
            check(c.finish(id))
            check(!c.finish(id))
            lease.close(); lease.close()
            check(c.snapshot == null && f.completions.size == i + 1)
        }
    }
    test("failed window removal retains the session until removal succeeds") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin(LookupMode.ACCESSIBILITY)
        val retries = ArrayDeque<() -> Unit>()
        var attempts = 0
        val release = DeferredRelease(
            release = { ++attempts >= 3 }, scheduleRetry = { retries.addLast(it) },
            failure = { error("unexpected exception") }
        )
        lateinit var lease: LookupSessionCoordinator.Lease
        lease = c.attach(id, LookupResource.POINT_OVERLAY) { release.close { lease.close() } }!!
        c.finish(id)
        check(attempts == 1 && retries.size == 1 && f.completions.isEmpty())
        check(c.begin(Any(), LookupMode.OCR, f.target) {} == null)
        retries.removeFirst()()
        check(attempts == 2 && f.completions.isEmpty())
        retries.removeFirst()()
        check(attempts == 3 && retries.isEmpty() && f.completions.size == 1)
    }
    test("release exceptions remain observable and duplicate close does not duplicate retries") {
        val retries = ArrayDeque<() -> Unit>()
        val errors = mutableListOf<Throwable>()
        var attempts = 0; var completions = 0
        val release = DeferredRelease(
            release = { if (++attempts == 1) error("remove failed"); true },
            scheduleRetry = { retries.addLast(it) }, failure = errors::add
        )
        release.close { completions++ }
        release.close { completions++ }
        check(errors.size == 1 && attempts == 1 && retries.size == 1 && completions == 0)
        retries.removeFirst()()
        check(completions == 2 && attempts == 2)
        release.close { completions++ }
        check(completions == 3 && attempts == 2 && retries.isEmpty())
    }
    test("one failed completion cannot skip another owner's acknowledgement") {
        val retries = ArrayDeque<() -> Unit>()
        val errors = mutableListOf<Throwable>()
        var ready = false; var acknowledged = false
        val release = DeferredRelease({ ready }, { retries.addLast(it) }, errors::add)
        release.close { error("completion failed") }
        release.close { acknowledged = true }
        ready = true
        retries.removeFirst()()
        check(acknowledged && errors.size == 1 && retries.isEmpty())
    }
    test("replacement floating owner resumes after detached predecessor releases its resources") {
        val f = Fixture(); val c = f.coordinator; val id = f.begin()
        val lease = c.attach(id, LookupResource.PERMISSION) {}!!
        c.detach(f.owner)
        var resumed = 0
        val observer = c.observeIdle { resumed++ }
        check(resumed == 0 && c.snapshot != null)
        lease.close()
        check(resumed == 1 && c.snapshot == null && f.completions.isEmpty())
        observer.close()
        c.finish(f.begin())
        check(resumed == 1)
    }
    test("black-screen transition does not publish a transient idle notification") {
        val f = Fixture(); val c = f.coordinator
        var idle = 0
        c.observeIdle { idle++ }
        val id = c.begin(f.owner, LookupMode.OCR, f.target) { f.begin(LookupMode.ACCESSIBILITY) }!!
        c.finish(id, LookupOutcome.BlackScreen)
        check(idle == 0 && c.snapshot?.mode == LookupMode.ACCESSIBILITY)
        c.finish(c.snapshot?.id)
        check(idle == 1)
    }
    println("$count native lookup tests passed")
}
