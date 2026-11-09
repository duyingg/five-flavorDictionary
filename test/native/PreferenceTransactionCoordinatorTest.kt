package com.duyingg.fiveflavordictionary

fun main() {
    var passed = 0
    fun test(name: String, body: () -> Unit) {
        body(); passed++; println("PASS: $name")
    }
    test("different groups share one FIFO lease and only peers receive changes") {
        val coordinator = PreferenceTransactionCoordinator()
        val events = mutableListOf<String>()
        val a = coordinator.connect { events.add("a:$it") }
        val b = coordinator.connect { events.add("b:$it") }
        var first = 0L; var second = 0L
        a.acquire("settings", { first = it }, { error("rejected") })
        b.acquire("history", { second = it }, { error("rejected") })
        check(first > 0 && second == 0L)
        a.release(first)
        check(second > first && events == listOf("b:settings"))
        b.release(second)
        check(events == listOf("b:settings", "a:history"))
    }
    test("wrong owners stale tokens and repeated release never unlock another write") {
        val coordinator = PreferenceTransactionCoordinator()
        val a = coordinator.connect {}; val b = coordinator.connect {}
        var first = 0L; var second = 0L; var third = 0L
        a.acquire("notes", { first = it }, {})
        b.acquire("notes", { second = it }, {})
        b.release(first); a.release(first + 1)
        check(second == 0L)
        a.release(first)
        a.acquire("notes", { third = it }, {})
        a.release(first); b.release(first)
        check(third == 0L)
        b.release(second)
        check(third > second)
        a.release(third)
    }
    test("graceful close drains admitted queued work and rejects new writes") {
        val coordinator = PreferenceTransactionCoordinator()
        val a = coordinator.connect {}; val b = coordinator.connect {}
        var first = 0L; var second = 0L; var third = 0L
        var closed = false; var rejected = false
        a.acquire("a", { first = it }, {})
        b.acquire("b", { second = it }, {})
        a.acquire("c", { third = it }, {})
        a.closeWhenIdle { closed = true }
        a.acquire("late", { error("admitted during close") }, { rejected = true })
        a.release(first)
        check(rejected && !closed && second != 0L && third == 0L)
        b.release(second)
        check(!closed && third != 0L)
        a.release(third)
        check(closed)
    }
    test("all close acknowledgements run once even when one throws") {
        val failures = mutableListOf<Throwable>()
        val coordinator = PreferenceTransactionCoordinator(failure = failures::add)
        val a = coordinator.connect {}; var token = 0L; var completed = 0
        a.acquire("settings", { token = it }, {})
        a.closeWhenIdle { completed++; error("first callback failed") }
        a.closeWhenIdle { completed++ }
        check(completed == 0)
        a.release(token); a.release(token); a.detach()
        check(completed == 2 && failures.size == 1)
        a.closeWhenIdle { completed++ }
        check(completed == 3)
    }
    test("observer failures cannot prevent handing the lease to another engine") {
        val failures = mutableListOf<Throwable>()
        val coordinator = PreferenceTransactionCoordinator(failure = failures::add)
        val a = coordinator.connect {}; coordinator.connect { error("dead messenger") }
        var notified = 0
        val b = coordinator.connect { notified++ }
        var first = 0L; var second = 0L
        a.acquire("settings", { first = it }, {})
        b.acquire("history", { second = it }, {})
        a.release(first)
        check(second > first && notified == 1 && failures.size == 1)
        b.release(second)
    }
    test("a failed grant frees the queue even if diagnostic reporting also fails") {
        val coordinator = PreferenceTransactionCoordinator(failure = { error("logger failed") })
        val blocker = coordinator.connect {}; val lost = coordinator.connect {}; val b = coordinator.connect {}
        var first = 0L; var next = 0L; var closed = false
        blocker.acquire("first", { first = it }, {})
        lost.acquire("lost", { error("reply failed") }, {})
        lost.closeWhenIdle { closed = true }
        b.acquire("next", { next = it }, {})
        blocker.release(first)
        check(next > first && closed)
        b.release(next)
    }
    test("detach removes every queued request even when cancellation replies fail") {
        val failures = mutableListOf<Throwable>()
        val coordinator = PreferenceTransactionCoordinator(failure = failures::add)
        val a = coordinator.connect {}; val b = coordinator.connect {}
        var first = 0L; var next = 0L; var cancelled = 0; var closed = 0
        a.acquire("active", { first = it }, {})
        repeat(3) { a.acquire("queued", { error("lost engine admitted") }, { cancelled++; error("reply gone") }) }
        b.acquire("next", { next = it }, {})
        a.closeWhenIdle { closed++ }
        a.detach(); a.detach(); a.release(first)
        check(cancelled == 3 && failures.size == 3 && closed == 1 && next > first)
        b.release(next)
    }
    test("notification may detach another observer or connect a replacement safely") {
        val coordinator = PreferenceTransactionCoordinator()
        val writer = coordinator.connect {}; var token = 0L; var removedCalls = 0; var replacementCalls = 0
        lateinit var removed: PreferenceTransactionCoordinator.Client
        coordinator.connect { removed.detach(); coordinator.connect { replacementCalls++ } }
        removed = coordinator.connect { removedCalls++ }
        writer.acquire("one", { token = it }, {}); writer.release(token)
        check(removedCalls == 0 && replacementCalls == 0)
        writer.acquire("two", { token = it }, {}); writer.release(token)
        check(removedCalls == 0 && replacementCalls == 1)
    }
    test("ten thousand synchronous replies drain iteratively without recursion") {
        val coordinator = PreferenceTransactionCoordinator()
        val blocker = coordinator.connect {}; val writer = coordinator.connect {}
        var token = 0L; var completed = 0
        blocker.acquire("start", { token = it }, {})
        repeat(10_000) { writer.acquire("history", { completed++; writer.release(it) }, {}) }
        var closed = false
        writer.closeWhenIdle { closed = true }
        blocker.release(token)
        check(completed == 10_000 && closed)
    }
    test("all public mutations enforce the owning thread contract") {
        var allowed = true
        val coordinator = PreferenceTransactionCoordinator(checkAccess = { check(allowed) })
        val client = coordinator.connect {}
        allowed = false
        val operations = listOf<() -> Unit>(
            { coordinator.connect {} }, { client.acquire("a", {}, {}) },
            { client.release(1) }, { client.closeWhenIdle {} }, { client.detach() },
        )
        for (operation in operations) check(runCatching(operation).isFailure)
    }
    println("$passed native preference transaction tests passed")
}
