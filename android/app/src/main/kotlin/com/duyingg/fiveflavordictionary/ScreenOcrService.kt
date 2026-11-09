package com.duyingg.fiveflavordictionary

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Rect
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Display
import android.view.Gravity
import android.view.WindowManager
import android.view.WindowInsets
import java.util.concurrent.Executors
import org.json.JSONObject

/** Screenshots stay in memory; recognition uses the bundled Chinese model. */
class ScreenOcrService : Service() {
    companion object {
        private const val STOP = "screen_ocr_stop"
    }

    private val handler = Handler(Looper.getMainLooper())
    private val lookups = LookupSessions.current
    private var lease: LookupSessionCoordinator.Lease? = null
    private var picker: ScreenOcrSelectionView? = null
    private var pickerRelease: LookupOverlayRelease? = null
    private var lookup: ScreenTextLookupUi? = null
    private var screenshot: Bitmap? = null
    private var finished = false
    private var started = false
    private var requestId: String? = null
    private val frameWorker=Executors.newSingleThreadExecutor()
    private var frameChecking=false
    private var blackPending=false
    private var confirmAfterFrame=false
    private var captureContent=Rect()
    private val confirmBlack=object:Runnable {
        override fun run() {
            if(finished || !blackPending) return
            if(frameChecking) {confirmAfterFrame=true;return}
            finish(outcome = LookupOutcome.BlackScreen)
        }
    }
    private var initialSelection: android.graphics.Rect? = null
    private val timeout = Runnable { finish("屏幕取字已超时，请重试") }
    private val capture = Runnable { startCapture() }
    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            if (screenshot == null && !finished) finish("屏幕共享已停止")
        }
    }
    private val captureResources = ScreenCaptureResources(handler, projectionCallback)
    private val overlayContext by lazy {
        if (Build.VERSION.SDK_INT >= 30) {
            val screen = (getSystemService(DISPLAY_SERVICE) as DisplayManager)
                .getDisplay(Display.DEFAULT_DISPLAY) ?: error("没有可用屏幕")
            createDisplayContext(screen).createWindowContext(
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else this
    }
    private val windows by lazy { overlayContext.getSystemService(WINDOW_SERVICE) as WindowManager }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            if (started && intent.getStringExtra(LookupSessions.EXTRA_REQUEST_ID) == requestId) finish()
            else if (!started) stopSelf(startId)
            return START_NOT_STICKY
        }
        if (started) return START_NOT_STICKY
        requestId = intent?.getStringExtra(LookupSessions.EXTRA_REQUEST_ID)
        lease = lookups.attach(requestId, LookupResource.CAPTURE, ::releaseAndStop)
        if (lease == null) { stopSelf(startId); return START_NOT_STICKY }
        started = true
        if (!lookups.advance(requestId, LookupPhase.CAPTURING) ||
            !getSharedPreferences(FloatingSearchService.PREFS, MODE_PRIVATE).getBoolean("requested", false) ||
            !runCatching {JSONObject(getSharedPreferences(FloatingSearchService.PREFS,MODE_PRIVATE)
                .getString("appearance","{}") ?: "{}").optBoolean("ocrRecognitionEnabled",true)}.getOrDefault(false) ||
            !Settings.canDrawOverlays(this)) {
            finish()
            return START_NOT_STICKY
        }
        if (intent?.hasExtra("selectionLeft") == true) initialSelection = android.graphics.Rect(
            intent.getIntExtra("selectionLeft",0), intent.getIntExtra("selectionTop",0),
            intent.getIntExtra("selectionRight",0), intent.getIntExtra("selectionBottom",0))
        try {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                NotificationChannel("screen_ocr", "屏幕取字", NotificationManager.IMPORTANCE_LOW))
            val cancel = PendingIntent.getService(this, 3103,
                Intent(this, ScreenOcrService::class.java).setAction(STOP)
                    .putExtra(LookupSessions.EXTRA_REQUEST_ID, requestId),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "screen_ocr")
                else { @Suppress("DEPRECATION") Notification.Builder(this) }
            val notification = builder.setSmallIcon(R.drawable.ic_floating_dictionary)
                .setContentTitle("五味字典屏幕取字").setContentText("框选汉字或词语，识别后查询")
                .setOngoing(true).addAction(Notification.Action.Builder(null, "取消", cancel).build()).build()
            if (Build.VERSION.SDK_INT >= 29) startForeground(3103, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
            else startForeground(3103, notification)
            @Suppress("DEPRECATION")
            val data = intent?.getParcelableExtra<Intent>("captureData")
                ?: throw IllegalArgumentException("缺少截屏授权")
            captureResources.projection = (getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager)
                .getMediaProjection(intent.getIntExtra("resultCode", Activity.RESULT_CANCELED), data)
            captureResources.projection?.registerCallback(projectionCallback, handler)
            // Let the transparent permission Activity and system consent sheet disappear.
            handler.postDelayed(capture, 450)
            handler.postDelayed(timeout, 8_000)
        } catch (_: RuntimeException) { finish("无法截取屏幕，请重新授权后重试") }
        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun startCapture() {
        if (finished) return
        try {
            val metrics = android.util.DisplayMetrics()
            windows.defaultDisplay.getRealMetrics(metrics)
            // Keep normal FHD/QHD screens at native resolution to retain small glyph strokes.
            val pixels = metrics.widthPixels.toDouble() * metrics.heightPixels
            val scale = kotlin.math.sqrt(4_800_000.0 / pixels).coerceAtMost(1.0)
            val width = (metrics.widthPixels * scale).toInt().coerceAtLeast(1)
            val height = (metrics.heightPixels * scale).toInt().coerceAtLeast(1)
            captureContent=Rect(0,0,width,height)
            if(Build.VERSION.SDK_INT>=30) {
                val insets=windows.currentWindowMetrics.windowInsets.getInsetsIgnoringVisibility(
                    WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                captureContent=Rect((insets.left*scale).toInt(),(insets.top*scale).toInt(),
                    width-(insets.right*scale).toInt(),height-(insets.bottom*scale).toInt())
            }
            val source = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
            captureResources.reader = source
            source.setOnImageAvailableListener({ stream ->
                val image=try {stream.acquireLatestImage()}
                    catch(_:RuntimeException) {
                        if(!finished) finish("屏幕图像读取失败，请重试")
                        null
                    } ?: return@setOnImageAvailableListener
                var captured:Bitmap?=null
                try {
                    if (!finished && screenshot == null && !frameChecking) {
                        val plane = image.planes[0]
                        val paddedWidth = plane.rowStride / plane.pixelStride
                        val padded = Bitmap.createBitmap(paddedWidth, image.height, Bitmap.Config.ARGB_8888)
                        try {
                            padded.copyPixelsFromBuffer(plane.buffer)
                            captured = Bitmap.createBitmap(padded, 0, 0, image.width, image.height)
                        } finally { if (padded !== captured) padded.recycle() }
                    }
                } catch (_: RuntimeException) { finish("屏幕图像读取失败，请重试") }
                finally { image.close() }
                captured?.let(::checkFrame)
            }, handler)
            captureResources.display = captureResources.projection?.createVirtualDisplay("dictionary-single-character", width, height,
                metrics.densityDpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, source.surface, null, handler)
        } catch (_: RuntimeException) { finish("无法截取当前屏幕，请重试") }
    }

    private fun checkFrame(bitmap:Bitmap) {
        if(finished) {bitmap.recycle();return}
        frameChecking=true
        val content=Rect(captureContent)
        frameWorker.execute {
            val black=runCatching {ScreenCaptureBlackFrame.isBlack(bitmap,content)}.getOrDefault(false)
            handler.post {
                frameChecking=false
                if(finished) {bitmap.recycle();return@post}
                if(black) {
                    bitmap.recycle()
                    if(!blackPending) {
                        blackPending=true
                        // Wait for startup/transition frames to settle. A later
                        // nonblack frame cancels this fallback before it fires.
                        handler.postDelayed(confirmBlack,450)
                    } else if(confirmAfterFrame) {
                        confirmAfterFrame=false
                        finish(outcome = LookupOutcome.BlackScreen)
                    }
                } else {
                    blackPending=false
                    confirmAfterFrame=false
                    handler.removeCallbacks(confirmBlack)
                    screenshot=bitmap
                    captureResources.close { if (!finished) showSelection() }
                }
            }
        }
    }

    private fun showSelection() {
        if (!lookups.advance(requestId, LookupPhase.SELECTING)) { finish(); return }
        handler.removeCallbacks(timeout)
        try {
            val bitmap = screenshot ?: return
            val view = ScreenOcrSelectionView(overlayContext, bitmap,
                onCrop = ::recognize, onCharacter = { lookup?.show(it) }, onCancel = { finish() },
                initialSelection = initialSelection, isLookupShowing = { lookup?.showing == true },
                onBackgroundTouch = { lookup?.hide() })
            picker = view
            pickerRelease = LookupOverlayRelease(windows, view)
            lookup = ScreenTextLookupUi(view) { finish() }
            val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                else { @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE }
            val params = WindowManager.LayoutParams(-1, -1, type,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED or
                    WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM, PixelFormat.OPAQUE).apply {
                gravity = Gravity.TOP or Gravity.LEFT
                if (Build.VERSION.SDK_INT >= 28) layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                if (Build.VERSION.SDK_INT >= 30) setFitInsetsTypes(0)
            }
            windows.addView(view, params)
            view.requestFocus()
        } catch (_: RuntimeException) { finish("无法显示框选界面，请检查悬浮窗权限") }
    }

    private fun recognize(crop: Bitmap) {
        if (finished || !lookups.advance(requestId, LookupPhase.RECOGNIZING)) { crop.recycle(); return }
        ScreenOcrRuntime.recognize(this, crop) callback@ { result ->
            if (finished || !lookups.advance(requestId, LookupPhase.SELECTING)) return@callback
            if (result.error != null) picker?.showError("识别暂不可用，请稍后重试")
            else {
                // Keep the recognized list available for the next lookup, including
                // the confident single-character path. Never end the session here.
                picker?.showCharacters(result.candidates.map { it.value })
                result.automaticQuery?.takeIf { it.codePointCount(0, it.length) == 1 }
                    ?.let { lookup?.show(it) }
            }
        }
    }

    private fun removePicker() {
        runCatching { lookup?.dispose() }.onFailure {
            android.util.Log.e("DictionaryLookup", "Lookup panel cleanup failed", it)
        }
        lookup = null
        pickerRelease?.close()
        picker = null
    }

    private fun finish(message: String? = null, outcome: LookupOutcome = LookupOutcome.Cancelled) {
        if (finished) return
        lookups.finish(requestId, if (message != null) LookupOutcome.Failed(message) else outcome)
    }

    private fun releaseAndStop() {
        if (finished) return
        finished = true
        handler.removeCallbacks(capture)
        handler.removeCallbacks(timeout)
        handler.removeCallbacks(confirmBlack)
        captureResources.close()
        removePicker()
        stopSelf()
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        finish("屏幕方向或尺寸已改变，请重新取字")
    }

    override fun onDestroy() {
        // Unexpected system teardown follows the same close/acknowledge path.
        if (lease != null) lookups.finish(requestId)
        handler.removeCallbacks(capture)
        handler.removeCallbacks(timeout)
        handler.removeCallbacks(confirmBlack)
        captureResources.close()
        removePicker()
        screenshot?.recycle(); screenshot = null
        // The shared model expires after inactivity. A pending request owns its bitmaps.
        // Restore only after all capture/window resources are gone, so a new
        // user request cannot be delivered to this still-stopping service.
        finished = true
        frameWorker.shutdown()
        val owned = lease
        lease = null
        val window = pickerRelease
        pickerRelease = null
        captureResources.close {
            if (window == null) owned?.close() else window.close { owned?.close() }
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
