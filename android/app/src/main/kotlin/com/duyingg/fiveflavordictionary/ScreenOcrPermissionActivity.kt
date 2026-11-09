package com.duyingg.fiveflavordictionary

import android.app.Activity
import android.content.Intent
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle

/** A visible user action grants one capture, never a reusable background token. */
class ScreenOcrPermissionActivity : Activity() {
    private var handedOff = false
    private val lookups = LookupSessions.current
    private val requestId get() = intent.getStringExtra(LookupSessions.EXTRA_REQUEST_ID)
    private var lease: LookupSessionCoordinator.Lease? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handedOff = savedInstanceState?.getBoolean("handedOff") ?: false
        if (handedOff) { finish(); return }
        lease = lookups.attach(requestId, LookupResource.PERMISSION) { finish() }
        if (lease == null) { finish(); return }
        if (savedInstanceState != null) return
        ScreenOcrRuntime.warmUp(this)
        try {
            val manager = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val intent = if (Build.VERSION.SDK_INT >= 34) {
                manager.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
            } else manager.createScreenCaptureIntent()
            @Suppress("DEPRECATION")
            startActivityForResult(intent, 8702)
        } catch (_: RuntimeException) {
            lookups.finish(requestId, LookupOutcome.Failed("无法申请屏幕取字权限"))
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 8702) return
        if (lease == null || !lookups.isIn(requestId, LookupPhase.AWAITING_PERMISSION)) {
            finish()
            return
        }
        if (resultCode == RESULT_OK && data != null) {
            if (!lookups.advance(requestId, LookupPhase.STARTING_CAPTURE)) { finish(); return }
            try {
                val service = Intent(this, ScreenOcrService::class.java)
                    .putExtra("resultCode", resultCode).putExtra("captureData", data)
                    .putExtra(LookupSessions.EXTRA_REQUEST_ID, requestId)
                for (key in listOf("selectionLeft", "selectionTop", "selectionRight", "selectionBottom")) {
                    if (intent.hasExtra(key)) service.putExtra(key, intent.getIntExtra(key, 0))
                }
                if (Build.VERSION.SDK_INT >= 26) startForegroundService(service) else startService(service)
                handedOff = true
            } catch (_: RuntimeException) {
                lookups.finish(requestId, LookupOutcome.Failed("无法启动屏幕取字"))
            }
        }
        finish()
    }

    override fun onDestroy() {
        if (lease != null && isFinishing && !handedOff) lookups.finish(requestId)
        lease?.close()
        lease = null
        super.onDestroy()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("handedOff", handedOff)
        super.onSaveInstanceState(outState)
    }
}
