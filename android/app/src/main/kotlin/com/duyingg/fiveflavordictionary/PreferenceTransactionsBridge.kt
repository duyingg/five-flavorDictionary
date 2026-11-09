package com.duyingg.fiveflavordictionary

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import android.os.Looper
import android.util.Log

/** All handlers run on the platform thread; ownership is tied to an engine. */
class PreferenceTransactionsBridge(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger,
        "com.duyingg.fiveflavordictionary/preference_transactions")
    companion object {
        private val coordinator = PreferenceTransactionCoordinator(
            checkAccess = { check(Looper.myLooper() == Looper.getMainLooper()) },
            failure = { Log.e("PreferenceTransactions", "Engine transaction callback failed", it) },
        )
    }
    private val client = coordinator.connect { channel.invokeMethod("changed", it) }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> {
                    val group = call.arguments as? String
                    if (group.isNullOrBlank()) {
                        result.error("INVALID_GROUP", "缺少数据分组", null)
                        return@setMethodCallHandler
                    }
                    client.acquire(group, { result.success(it) }, {
                        result.error("DETACHED", "窗口已关闭", null)
                    })
                }
                "release" -> {
                    call.argument<Number>("token")?.toLong()?.let(client::release)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun closeWhenIdle(done: () -> Unit) {
        client.closeWhenIdle {
            try { channel.setMethodCallHandler(null) }
            finally { done() }
        }
    }

    fun dispose() {
        try { channel.setMethodCallHandler(null) }
        finally { client.detach() }
    }
}
