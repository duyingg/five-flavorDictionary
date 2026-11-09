package com.duyingg.fiveflavordictionary

import android.os.Looper
import android.util.Log

/** Composition root shared by the floating service, consent activity and resource owners. */
internal object LookupSessions {
    const val EXTRA_REQUEST_ID = "ocrRequestId"
    val current = LookupSessionCoordinator(
        checkThread = { check(Looper.myLooper() == Looper.getMainLooper()) },
        cleanupFailure = { Log.e("DictionaryLookup", "Lookup resource cancellation failed", it) }
    )
}
