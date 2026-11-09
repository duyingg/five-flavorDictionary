package com.duyingg.fiveflavordictionary

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.ClipboardManager
import android.content.Intent
import android.content.res.Configuration
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Matrix
import android.graphics.drawable.GradientDrawable
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.IBinder
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.Display
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.ImageView
import android.widget.Toast
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.min

/** Explicitly enabled, user-visible overlay. No boot receiver or hidden restart. */
class FloatingSearchService : Service() {
    companion object {
        const val PREFS = "floating_search"
        const val CHANNEL = "com.duyingg.fiveflavordictionary/floating_search"
        const val ACTION_QUERY = "com.duyingg.fiveflavordictionary.FLOATING_QUERY"
        const val ACTION_SETTINGS = "com.duyingg.fiveflavordictionary.FLOATING_SETTINGS"
        private const val ACTION_STOP = "com.duyingg.fiveflavordictionary.FLOATING_STOP"
        private const val NOTIFICATION_CHANNEL = "floating_dictionary"
        private const val NOTIFICATION_ID = 3102
        var onDismissed: ((String?) -> Unit)? = null
        private var configuration = "{}"
        private var configurationVersion = 0
        fun updateConfiguration(value: String) {
            if (configuration != value) {
                configuration = value
                configurationVersion++
            }
        }
        internal fun configurationPayload(): Map<String, Any> = mapOf(
            "version" to configurationVersion, "configuration" to configuration)

    }

    private val prefs by lazy { getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val overlayContext: Context by lazy {
        if (Build.VERSION.SDK_INT >= 30) {
            val display = (getSystemService(DISPLAY_SERVICE) as DisplayManager)
                .getDisplay(Display.DEFAULT_DISPLAY)
                ?: throw IllegalStateException("没有可用的显示屏")
            createDisplayContext(display).createWindowContext(
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else this
    }
    private val windows by lazy { overlayContext.getSystemService(WINDOW_SERVICE) as WindowManager }
    private var ball: View? = null
    private var panel: FloatingDictionaryPanel? = null
    private val lookups = LookupSessions.current
    private var lookupIdle: AutoCloseable? = null
    private val lookupActive get() = lookups.snapshot != null
    private var dragOrigin: BallPlacement? = null
    private var cancelBallDrag: ((Boolean) -> Unit)? = null
    private var ballTouchActive = false
    private var stopping = false
    private var ballParams: WindowManager.LayoutParams? = null
    private var panelParams: WindowManager.LayoutParams? = null
    private var moveStartX = 0
    private var moveStartY = 0
    private var ballY = -1
    private val idleHandler = Handler(Looper.getMainLooper())
    private var ballSleeping = false
    private var checkingBallClipboard = false
    private var lastQueriedClipboard: String? = null
    private val clipboardCheckTimeout = Runnable { finishBallClipboardCheck(read = false) }
    private val clipboardCheckFocused = Runnable { finishBallClipboardCheck(read = true) }

    private fun ballClicked() {
        if (checkingBallClipboard || lookupActive) return
        if (panel != null) { collapse(); return }
        if (!appearance().optBoolean("clipboardSearchEnabled", false)) {
            if (ballSleeping) wakeBall() else showPanel()
        } else {
            // Android clipboard access requires a focused window. This brief
            // focus is requested only by a tap, never by background polling.
            val view = ball ?: return
            val params = ballParams ?: return
            checkingBallClipboard = true
            idleHandler.removeCallbacks(tuckBall)
            params.flags = (params.flags and WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE.inv()) or
                WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM
            updateBallLayout(view, params)
            view.requestFocus()
            idleHandler.postDelayed(clipboardCheckTimeout, 500L)
            if (view.hasWindowFocus()) idleHandler.post(clipboardCheckFocused)
        }
    }

    private fun cancelBallClipboardCheck() {
        checkingBallClipboard = false
        idleHandler.removeCallbacks(clipboardCheckTimeout)
        idleHandler.removeCallbacks(clipboardCheckFocused)
        val view = ball ?: return
        val params = ballParams ?: return
        params.flags = (params.flags or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE) and
            WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM.inv()
        updateBallLayout(view, params)
    }

    private fun finishBallClipboardCheck(read: Boolean) {
        if (!checkingBallClipboard) return
        val view = ball ?: return
        if (read && !view.hasWindowFocus()) return
        val query = if (read && appearance().optBoolean("clipboardSearchEnabled", false)) {
            try {
                val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.primaryClip?.takeIf { it.itemCount > 0 }
                    ?.getItemAt(0)?.text?.toString()?.trim()
            } catch (_: RuntimeException) { null }
        } else null
        val valid = query != null && isClipboardQuery(query)
        val changed = valid && query != lastQueriedClipboard
        val openPanel = changed || !ballSleeping
        if (query != null && !valid) lastQueriedClipboard = null
        cancelBallClipboardCheck()
        if (openPanel) {
            // Hand off the focused read; the new Flutter window must not read it again.
            showPanel(initialQuery = query?.takeIf { valid }, clipboardChecked = read)
            if (valid && panel != null) lastQueriedClipboard = query
        } else wakeBall()
    }

    // Same unified/compatibility Han ranges and variation selectors as the
    // Flutter query validator; never treat a URL or arbitrary text as a query.
    private fun isClipboardQuery(text: String): Boolean {
        var index = 0
        var count = 0
        while (index < text.length) {
            val code = text.codePointAt(index)
            val han = code in 0x3400..0x4DBF || code in 0x4E00..0x9FFF ||
                code in 0xF900..0xFAFF || code in 0x20000..0x2EE5F ||
                code in 0x2F800..0x2FA1F || code in 0x30000..0x323AF
            if (han) {
                if (++count > 16) return false
            } else if (count == 0 || !(code in 0xFE00..0xFE0F || code in 0xE0100..0xE01EF)) {
                return false
            }
            index += Character.charCount(code)
        }
        return count > 0
    }
    private var dockedLeft = false
    private val tuckBall = Runnable { tuckBallIntoEdge() }
    private var ballAnimation: ValueAnimator? = null
    private var ballFramePending = false
    private var ballAreaHeight = 0
    private var appearanceSource: String? = null
    private var cachedAppearance = JSONObject()
    private val ballFrame = Runnable {
        ballFramePending = false
        val view = ball
        val params = ballParams
        if (view != null && params != null && view.isAttachedToWindow) {
            updateBallLayout(view, params)
        }
    }

    // Touch streams may be faster than the display. Submit only the latest
    // coordinates once per frame instead of one WindowManager IPC per event.
    private fun requestBallFrame() {
        val view = ball ?: return
        if (!ballFramePending && view.isAttachedToWindow) {
            ballFramePending = true
            view.postOnAnimation(ballFrame)
        }
    }

    private fun cancelBallMotion() {
        val animation = ballAnimation
        ballAnimation = null
        animation?.cancel()
        ball?.removeCallbacks(ballFrame)
        ballFramePending = false
    }

    private fun saveBallPosition() {
        val params = ballParams ?: return
        val area = bounds()
        val travel = (area.height() - params.height).coerceAtLeast(1)
        dockedLeft = params.x + params.width / 2 < area.width() / 2
        ballY = params.y
        prefs.edit().putBoolean("ballDockLeft", dockedLeft)
            .putFloat("ballYFraction", (params.y.toFloat() / travel).coerceIn(0f, 1f)).apply()
    }

    private fun snapBallToEdge() {
        val view = ball ?: return
        val params = ballParams ?: return
        if (!view.isAttachedToWindow) return
        cancelBallMotion()
        val area = bounds()
        dockedLeft = params.x + params.width / 2 < area.width() / 2
        val destination = if (dockedLeft) 0 else (area.width() - params.width).coerceAtLeast(0)
        saveBallPosition()
        if (params.x == destination || !view.isEnabled ||
            (Build.VERSION.SDK_INT >= 26 && !ValueAnimator.areAnimatorsEnabled())) {
            params.x = destination
            updateBallLayout(view, params)
            scheduleBallIdle()
            return
        }
        ballAnimation = ValueAnimator.ofInt(params.x, destination).apply {
            duration = 180L
            interpolator = DecelerateInterpolator()
            addUpdateListener {
                if (ball === view) {
                    params.x = it.animatedValue as Int
                    requestBallFrame()
                }
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (ballAnimation === animation) {
                        ballAnimation = null
                        scheduleBallIdle()
                    }
                }
            })
            start()
        }
    }

    private fun scheduleBallIdle() {
        idleHandler.removeCallbacks(tuckBall)
        if (ball != null && !ballSleeping && !checkingBallClipboard && !ballTouchActive &&
            !lookupActive && !stopping) idleHandler.postDelayed(tuckBall, 5000L)
    }

    // Shrink the actual overlay window to the exposed edge tab. The hidden
    // part must not intercept touches intended for the application underneath.
    private fun tuckBallIntoEdge() {
        val view = ball as? ImageView ?: return
        val params = ballParams ?: return
        cancelBallMotion()
        dockedLeft = params.x + params.width / 2 < bounds().width() / 2
        ballSleeping = true
        params.width = dp(18)
        params.x = if (dockedLeft) 0 else bounds().width() - params.width
        val drawable = view.drawable
        view.scaleType = ImageView.ScaleType.MATRIX
        view.imageMatrix = Matrix().apply {
            val left = if (dockedLeft) (dp(18) - dp(52)).toFloat() else 0f
            setRectToRect(RectF(0f, 0f, drawable.intrinsicWidth.coerceAtLeast(1).toFloat(),
                drawable.intrinsicHeight.coerceAtLeast(1).toFloat()),
                RectF(left, 0f, left + dp(52), dp(52).toFloat()), Matrix.ScaleToFit.FILL)
        }
        view.contentDescription = if (appearance().optBoolean("clipboardSearchEnabled", false))
            "五味字典悬浮球已隐藏，点击查询新的剪切板字词或唤醒，再次点击搜索"
            else "五味字典悬浮球已隐藏，点击唤醒，再次点击搜索"
        updateBallLayout(view, params)
    }

    private fun wakeBall(schedule: Boolean = true) {
        val view = ball as? ImageView ?: return
        val params = ballParams ?: return
        ballSleeping = false
        params.width = dp(52)
        params.x = if (dockedLeft) 0 else bounds().width() - params.width
        view.scaleType = ImageView.ScaleType.FIT_CENTER
        view.contentDescription = "五味字典悬浮球，点击搜索，拖到屏幕中央取字查询"
        clamp(params)
        updateBallLayout(view, params)
        if (schedule) scheduleBallIdle()
    }

    private fun updateBallLayout(view: View, params: WindowManager.LayoutParams) {
        clamp(params)
        try { windows.updateViewLayout(view, params) }
        catch (_: RuntimeException) { fail("无法更新悬浮球，请检查悬浮窗权限") }
    }

    override fun onCreate() {
        super.onCreate()
        lookupIdle = lookups.observeIdle {
            if (!stopping && prefs.getBoolean("requested", false) && Settings.canDrawOverlays(this) &&
                ball == null && panel == null) showBall()
        }
        if (!prefs.getBoolean("requested", false) || !Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        try {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(
                    NOTIFICATION_CHANNEL, "悬浮球查询", NotificationManager.IMPORTANCE_LOW,
                ))
            }
            val settings = PendingIntent.getActivity(this, 0,
                Intent(this, MainActivity::class.java).setAction(ACTION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val stop = PendingIntent.getService(this, 1,
                Intent(this, FloatingSearchService::class.java).setAction(ACTION_STOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(this, NOTIFICATION_CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            val notification = builder.setSmallIcon(R.drawable.ic_floating_dictionary)
                .setContentTitle("五味字典悬浮查询")
                .setContentText("点击悬浮球搜索字词；拖到屏幕中央取字查询")
                .setContentIntent(settings).setOngoing(true)
                .addAction(Notification.Action.Builder(null, "关闭", stop).build())
                .build()
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIFICATION_ID, notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIFICATION_ID, notification, 0)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            // Load OCR only after an explicit screen-text action, not when restoring the ball.
        } catch (_: RuntimeException) {
            fail("无法启动悬浮查询，请检查系统悬浮窗设置")
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            dismiss()
        } else if (!prefs.getBoolean("requested", false) || !Settings.canDrawOverlays(this)) {
            stopSelf()
        } else try {
            if(!appearance().optBoolean("ocrRecognitionEnabled",true)) {
                lookups.snapshot?.takeIf { it.mode == LookupMode.OCR }?.let { lookups.finish(it.id) }
                ScreenOcrRuntime.release()
            }
            if(!appearance().optBoolean("textExtractionEnabled",true))
                lookups.snapshot?.takeIf { it.mode == LookupMode.ACCESSIBILITY }?.let { lookups.finish(it.id) }
            if (!lookupActive && ball == null && panel == null) {
                showBall()
            } else {
                if (checkingBallClipboard && !appearance().optBoolean("clipboardSearchEnabled", false)) {
                    finishBallClipboardCheck(read = false)
                }
                panel?.background = background(18)
                ballParams?.let { params ->
                    params.alpha = ballOpacity()
                    ball?.let {
                        try { windows.updateViewLayout(it, params) }
                        catch (_: RuntimeException) { fail("无法更新悬浮球，请检查悬浮窗权限") }
                    }
                }
                resizePanel()
                panel?.configure()
            }
        } catch (_: RuntimeException) {
            fail("无法创建悬浮窗口，请确认系统已允许五味字典显示在其他应用上层")
        }
        return START_NOT_STICKY
    }

    private fun dp(value: Int) = (overlayContext.resources.displayMetrics.density * value).toInt()
    private fun background(round: Int) = GradientDrawable().apply {
        setColor(appearance().optLong("background", Color.rgb(255, 250, 240).toLong()).toInt())
        cornerRadius = dp(round).toFloat()
        setStroke(dp(1), appearance().optLong("border", Color.rgb(174, 196, 175).toLong()).toInt())
    }

    private fun bounds(): Rect {
        if (Build.VERSION.SDK_INT >= 30) {
            val metrics = windows.currentWindowMetrics
            val insets = metrics.windowInsets.getInsetsIgnoringVisibility(
                WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            return Rect(0, 0, metrics.bounds.width() - insets.left - insets.right,
                metrics.bounds.height() - insets.top - insets.bottom)
        }
        @Suppress("DEPRECATION")
        val metrics = android.util.DisplayMetrics().also { windows.defaultDisplay.getMetrics(it) }
        return Rect(0, 0, metrics.widthPixels, metrics.heightPixels)
    }

    @Suppress("DEPRECATION")
    private fun parameters(width: Int, height: Int, focusable: Boolean) =
        WindowManager.LayoutParams(width, height,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                (if (focusable) WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH
                else WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE),
            PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
        }

    private fun clamp(params: WindowManager.LayoutParams) {
        val area = bounds()
        params.x = params.x.coerceIn(0, (area.width() - params.width).coerceAtLeast(0))
        params.y = params.y.coerceIn(0, (area.height() - params.height).coerceAtLeast(0))
    }

    private fun showBall() {
        if (ball != null || lookupActive || stopping) return
        val view = object : ImageView(overlayContext) {
            override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
                super.onWindowFocusChanged(hasWindowFocus)
                if (hasWindowFocus && checkingBallClipboard) idleHandler.post(clipboardCheckFocused)
            }
        }.apply {
            setImageDrawable(packageManager.getApplicationIcon(applicationInfo))
            // Keep the square application artwork intact. No round plate or
            // extra padding: the same 52dp image is cropped when edge-docked.
            setPadding(0, 0, 0, 0)
            scaleType = ImageView.ScaleType.FIT_CENTER
            elevation = dp(6).toFloat()
            isFocusable = true
            isFocusableInTouchMode = true
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
            contentDescription = "五味字典悬浮球，点击搜索，拖到屏幕中央取字查询，拖到其他位置移动悬浮球"
        }
        val params = parameters(dp(52), dp(52), false).apply {
            alpha = ballOpacity()
            val area = bounds()
            dockedLeft = prefs.getBoolean("ballDockLeft", appearance().optBoolean("leftHanded", false))
            x = if (dockedLeft) 0 else (area.width() - width).coerceAtLeast(0)
            val fraction = prefs.getFloat("ballYFraction", 1f / 3f).coerceIn(0f, 1f)
            y = ((area.height() - height).coerceAtLeast(0) * fraction).toInt()
            ballAreaHeight = area.height()
        }
        clamp(params)
        ballSleeping = false
        view.setOnClickListener { ballClicked() }
        installBallDrag(view, params)
        // Own the window before attachment can dispatch focus/touch callbacks.
        ball = view
        ballParams = params
        try {
            windows.addView(view, params)
            scheduleBallIdle()
        } catch (_: RuntimeException) {
            removeBall()
            fail("无法显示悬浮球，请重新授权显示在其他应用上层")
        }
    }

    private fun ballOpacity() = appearance().optDouble("opacity", 1.0).toFloat().coerceIn(0.2f, 1f)

    private fun appearance(): JSONObject {
        val source = prefs.getString("appearance", "{}") ?: "{}"
        if (source != appearanceSource) {
            cachedAppearance = try { JSONObject(source) }
                catch (_: RuntimeException) { JSONObject() }
            appearanceSource = source
        }
        return cachedAppearance
    }

    private fun panelWidth(area: Rect): Int {
        val available = area.width().coerceAtLeast(1)
        val ratio = appearance().optDouble("windowWidth", 1.0).coerceIn(.6, 1.0)
        return (available * ratio).toInt().coerceIn(min(dp(260), available), available)
    }

    private fun panelHeight(area: Rect): Int {
        val available = area.height().coerceAtLeast(1)
        val ratio = appearance().optDouble("windowHeight", .4).coerceIn(.35, .95)
        return (available * ratio).toInt().coerceIn(1, available)
    }

    private fun resizePanel() {
        val params = panelParams ?: return
        val area = bounds()
        params.width = panelWidth(area)
        params.height = panelHeight(area)
        params.alpha = 1f
        clamp(params)
        panel?.let { try { windows.updateViewLayout(it, params) } catch (_: RuntimeException) {} }
    }

    private fun savePanelPosition() {
        panelParams?.let { prefs.edit().putInt("panelX", it.x).putInt("panelY", it.y).apply() }
    }

    private fun showPanel(initialQuery: String? = null, keepBall: Boolean = false,
        clipboardChecked: Boolean = false) {
        if (panel != null || lookupActive || stopping) return
        idleHandler.removeCallbacks(tuckBall)
        if (checkingBallClipboard) cancelBallClipboardCheck()
        cancelBallMotion()
        saveBallPosition()
        if (!keepBall) {
            if (!removeBall()) { fail("无法移除悬浮球，请重新开启悬浮查询"); return }
        }
        lateinit var root: FloatingDictionaryPanel
        root = FloatingDictionaryPanel(overlayContext,
            { configurationPayload() +
                (if (initialQuery == null) emptyMap() else mapOf("query" to initialQuery)) +
                (if (clipboardChecked) mapOf("clipboardChecked" to true) else emptyMap()) },
            beginMove = {
                moveStartX = panelParams?.x ?: 0
                moveStartY = panelParams?.y ?: 0
            },
            move = { dx, dy ->
                panelParams?.let { params ->
                    params.x = moveStartX + dx.toInt()
                    params.y = moveStartY + dy.toInt()
                    clamp(params)
                    panel?.let { try { windows.updateViewLayout(it, params) } catch (_: RuntimeException) {} }
                }
            },
            command = command@ { name, query ->
                if (panel !== root || lookupActive || stopping) return@command
                when (name) {
                    "moved" -> savePanelPosition()
                    "clipboardQueried" -> lastQueriedClipboard = query
                    "collapse" -> collapse()
                    "dismiss" -> dismiss()
                    "openApp" -> if (query != null) openInApp(query)
                    "failed" -> {
                        if (clipboardChecked && lastQueriedClipboard == initialQuery) lastQueriedClipboard = null
                        Toast.makeText(this, "悬浮页面加载失败，请重新打开", Toast.LENGTH_LONG).show()
                        collapse()
                    }
                }
            }).apply {
            background = background(18)
            clipToOutline = true
            elevation = dp(8).toFloat()
        }
        val area = bounds()
        val params = parameters(panelWidth(area), panelHeight(area), true).apply {
            alpha = 1f
            x = prefs.getInt("panelX", (area.width() - width) / 2)
            y = prefs.getInt("panelY", ballY.coerceAtLeast(dp(12)).coerceAtMost(area.height() - height))
        }
        clamp(params)
        try {
            windows.addView(root, params)
            panel = root
            panelParams = params
            root.start()
            if (keepBall) raiseBall()
        } catch (_: RuntimeException) {
            root.dispose()
            if (!remove(root)) { panel = root; fail("无法清理悬浮窗口，请重新开启悬浮查询"); return }
            panel = null
            panelParams = null
            showBall()
        }
    }

    private fun openInApp(query: String) {
        collapse()
        try {
            startActivity(Intent(this, MainActivity::class.java)
                .setAction(ACTION_QUERY).putExtra("query", query)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    or Intent.FLAG_ACTIVITY_CLEAR_TOP))
        } catch (_: RuntimeException) {
            Toast.makeText(this, "无法打开应用，请从桌面进入五味字典", Toast.LENGTH_LONG).show()
        }
    }

    private fun beginPreferredLookup(initialSelection:Rect?=null) {
        if(stopping || lookupActive) return
        when {
            appearance().optBoolean("ocrRecognitionEnabled",true) -> beginScreenOcr(initialSelection)
            appearance().optBoolean("textExtractionEnabled",true) -> beginPointLookup()
            else -> Toast.makeText(this,"请在悬浮球设置中开启 OCR 识别文字或提取文字查询",Toast.LENGTH_LONG).show()
        }
    }

    private fun beginScreenOcr(initialSelection: Rect? = null) {
        if (stopping || lookupActive || !appearance().optBoolean("ocrRecognitionEnabled",true)) return
        val requestId = lookups.begin(this, LookupMode.OCR, lookupReturnTarget(initialSelection != null), ::lookupCompleted) ?: return
        if (checkingBallClipboard) cancelBallClipboardCheck()
        dragOrigin = null
        savePanelPosition()
        idleHandler.removeCallbacks(tuckBall)
        cancelBallMotion()
        ScreenOcrRuntime.warmUp(this)
        try {
            val permission = Intent(this, ScreenOcrPermissionActivity::class.java)
                .putExtra(LookupSessions.EXTRA_REQUEST_ID, requestId)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (initialSelection != null) permission.putExtra("selectionLeft",initialSelection.left)
                .putExtra("selectionTop",initialSelection.top).putExtra("selectionRight",initialSelection.right)
                .putExtra("selectionBottom",initialSelection.bottom)
            // Request the Activity while a user-touched overlay is still visible (Android 15 BAL rule).
            startActivity(permission)
            check(remove(panel)) { "Unable to remove floating panel" }
            check(removeBall()) { "Unable to remove floating ball" }
        } catch (_: RuntimeException) {
            lookups.finish(requestId, LookupOutcome.Failed("无法打开屏幕取字授权页"))
        }
    }

    private fun lookupReturnTarget(forceBall: Boolean = false) = LookupReturnTarget(
        forceBall || ball != null || dragOrigin != null,
        dragOrigin ?: ballParams?.let { BallPlacement(it.x,it.y,ballSleeping,dockedLeft,bounds().height()) }
    )

    private fun lookupCompleted(completion: LookupCompletion) {
        if (stopping) return
        if (!prefs.getBoolean("requested", false) || !Settings.canDrawOverlays(this)) {
            dismiss()
            return
        }
        try { restoreCompletedLookup(completion) }
        catch (_: RuntimeException) { fail("无法恢复悬浮窗口，请重新开启悬浮查询") }
    }

    private fun restoreCompletedLookup(completion: LookupCompletion) {
        val target = completion.session.target
        when (val outcome = completion.outcome) {
            LookupOutcome.BlackScreen -> {
                if (appearance().optBoolean("textExtractionEnabled",true)) {
                    ScreenOcrRuntime.release()
                    beginPointLookup(target, fromBlackScreen = true)
                    return
                }
                Toast.makeText(this,"截图内容为纯黑，OCR 无法识别；提取文字查询已关闭",Toast.LENGTH_LONG).show()
            }
            is LookupOutcome.Failed -> Toast.makeText(this, outcome.message, Toast.LENGTH_LONG).show()
            else -> Unit
        }
        val query = (completion.outcome as? LookupOutcome.Query)?.value?.takeIf(::isClipboardQuery)
        restoreAfterLookup(target, query)
    }

    private fun beginPointLookup(target: LookupReturnTarget = lookupReturnTarget(), fromBlackScreen:Boolean=false) {
        if(stopping || lookupActive) return
        if(!appearance().optBoolean("textExtractionEnabled",true)) {
            if(fromBlackScreen) restoreAfterLookup(target, null)
            return
        }
        if(!CrossAppTextService.isConnected()) {
            if(fromBlackScreen) restoreAfterLookup(target, null)
            else {dragOrigin=null;snapBallToEdge()}
            if(CrossAppTextService.isEnabled(this)) {
                Toast.makeText(this,"点字查询服务正在连接，请稍后重试",Toast.LENGTH_LONG).show()
            } else {
                Toast.makeText(this,"请先开启五味字典跨 APP 点字查询服务，返回目标 APP 后再拖到屏幕中央",Toast.LENGTH_LONG).show()
                if(!CrossAppTextService.openSettings(this))
                    Toast.makeText(this,"请从系统无障碍设置中开启跨 APP 点字查询",Toast.LENGTH_LONG).show()
            }
            return
        }
        val id = lookups.begin(this, LookupMode.ACCESSIBILITY, target, ::lookupCompleted) ?: return
        dragOrigin = null
        if(checkingBallClipboard) cancelBallClipboardCheck()
        savePanelPosition()
        idleHandler.removeCallbacks(tuckBall)
        cancelBallMotion()
        try {
            check(remove(panel))
            check(removeBall())
            val started=CrossAppTextService.begin(id)
            if(!started) error("Point lookup unavailable")
        } catch(_:RuntimeException) {
            lookups.finish(id, LookupOutcome.Failed("无法打开点字查询，请确认无障碍服务已开启"))
        }
    }

    private fun restoreBallOrigin(origin: BallPlacement? = dragOrigin) {
        if (lookupActive || stopping) return
        showBall()
        val view = ball as? ImageView
        val params = ballParams
        if (origin != null && view != null && params != null) {
            view.setImageDrawable(packageManager.getApplicationIcon(applicationInfo))
            view.background = null
            view.scaleType = ImageView.ScaleType.FIT_CENTER
            params.width = dp(52)
            params.alpha = ballOpacity()
            dockedLeft = origin.dockLeft
            ballSleeping = false
            val area = bounds()
            params.x = origin.x
            params.y = if (origin.areaHeight == area.height()) origin.y else
                (origin.y.toFloat() / (origin.areaHeight-dp(52)).coerceAtLeast(1) * (area.height()-dp(52)).coerceAtLeast(0)).toInt()
            updateBallLayout(view,params)
            if (origin.sleeping) tuckBallIntoEdge() else scheduleBallIdle()
            saveBallPosition()
        }
        dragOrigin = null
    }

    private fun raiseBall() {
        val view = ball ?: return
        val params = ballParams ?: return
        cancelBallDrag?.invoke(false)
        cancelBallMotion()
        if (!remove(view)) return // Keep ownership; never create a second ball.
        try { windows.addView(view,params) }
        catch (_: RuntimeException) {
            if (removeBall()) showBall()
            else fail("无法恢复悬浮球，请重新开启悬浮查询")
        }
    }

    private fun restoreAfterLookup(target: LookupReturnTarget, query: String?) {
        val keepBall = target.keepBall
        if (keepBall) restoreBallOrigin(target.ball)
        val root = panel
        val params = panelParams
        if (root == null || params == null) {
            if (query == null) showBall() else showPanel(query,keepBall)
            return
        }
        try {
            if (query != null) root.queryOcr(query)
            clamp(params)
            if (!root.isAttachedToWindow) windows.addView(root,params)
            if (keepBall) raiseBall()
        } catch (_: RuntimeException) {
            root.dispose()
            if (!remove(root)) { fail("无法清理悬浮窗口，请重新开启悬浮查询"); return }
            panel = null; panelParams = null
            if (query == null) showBall() else showPanel(query,keepBall)
        }
    }

    private fun collapse() {
        if (lookupActive || stopping) return
        savePanelPosition()
        panel?.dispose()
        if (!remove(panel)) { fail("无法收起悬浮窗口，请重新开启悬浮查询"); return }
        panel = null
        panelParams = null
        showBall()
    }

    private fun installBallDrag(view: View, params: WindowManager.LayoutParams) {
        var startX = 0
        var startY = 0
        var downX = 0f
        var downY = 0f
        var moved = false
        var pointerId = MotionEvent.INVALID_POINTER_ID
        var origin: BallPlacement? = null
        var screenOffsetX = 0f
        var screenOffsetY = 0f
        val slop = ViewConfiguration.get(overlayContext).scaledTouchSlop
        fun updatePosition(event: MotionEvent) {
            val index = event.findPointerIndex(pointerId)
            if (index < 0) return
            // rawX/Y refer to pointer zero on older Android versions.
            val rawX = event.getX(index) + event.rawX - event.x
            val rawY = event.getY(index) + event.rawY - event.y
            val dx = (rawX - downX).toInt()
            val dy = (rawY - downY).toInt()
            val firstMove = !moved && (abs(dx) > slop || abs(dy) > slop)
            moved = moved || firstMove
            if (!moved) return
            view.isPressed = false
            if (firstMove) {
                dragOrigin = origin
                if (ballSleeping) { wakeBall(schedule = false); startX = params.x }
            }
            params.x = startX + dx
            params.y = startY + dy
            requestBallFrame()
        }
        fun finish(cancelled: Boolean) {
            pointerId = MotionEvent.INVALID_POINTER_ID
            ballTouchActive = false
            view.isPressed = false
            if (!moved && !cancelled) view.performClick()
            else if (moved) {
                if (cancelled) restoreBallOrigin()
                else {
                    clamp(params)
                    val area=bounds()
                    val enabled=appearance().optBoolean("ocrRecognitionEnabled",true) ||
                        appearance().optBoolean("textExtractionEnabled",true)
                    if(enabled && ScreenOcrLaunchPolicy.isCenterDrop(params.x,params.y,params.width,params.height,
                            area.width(),area.height(),dp(72))) {
                        beginPreferredLookup(Rect((params.x+screenOffsetX).toInt(),(params.y+screenOffsetY).toInt(),
                            (params.x+screenOffsetX+params.width).toInt(),(params.y+screenOffsetY+params.height).toInt()))
                    } else {
                        dragOrigin = null
                        snapBallToEdge()
                    }
                }
            }
            if (ballAnimation == null) scheduleBallIdle()
        }
        cancelBallDrag = { restore ->
            if (pointerId != MotionEvent.INVALID_POINTER_ID) {
                pointerId = MotionEvent.INVALID_POINTER_ID
                ballTouchActive = false
                view.isPressed = false
                if (restore && moved && ball === view && !lookupActive && !stopping) restoreBallOrigin()
                moved = false
            }
        }
        view.setOnTouchListener { _, event ->
            // Removed/replaced windows may still deliver queued touch events.
            if (ball !== view || ballParams !== params || lookupActive || stopping) {
                return@setOnTouchListener true
            }
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    ballTouchActive = true
                    idleHandler.removeCallbacks(tuckBall)
                    if (checkingBallClipboard) cancelBallClipboardCheck()
                    cancelBallMotion()
                    startX = params.x; startY = params.y
                    origin = BallPlacement(params.x,params.y,ballSleeping,dockedLeft,bounds().height())
                    screenOffsetX = event.rawX-event.x-params.x
                    screenOffsetY = event.rawY-event.y-params.y
                    downX = event.rawX; downY = event.rawY; moved = false
                    pointerId = event.getPointerId(0)
                    view.isPressed = true
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    updatePosition(event)
                    true
                }
                MotionEvent.ACTION_POINTER_UP -> {
                    if (event.getPointerId(event.actionIndex) == pointerId) finish(cancelled = true)
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (pointerId != MotionEvent.INVALID_POINTER_ID) {
                        // The final event may have crossed the edge zone since
                        // the last MOVE or since the last rendered frame.
                        updatePosition(event)
                        finish(cancelled = false)
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    if (pointerId != MotionEvent.INVALID_POINTER_ID) finish(cancelled = true)
                    true
                }
                else -> true
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (!lookupActive) cancelBallDrag?.invoke(true)
        if (checkingBallClipboard) cancelBallClipboardCheck()
        cancelBallMotion()
        ballParams?.let { params ->
            val area = bounds()
            val oldTravel = (ballAreaHeight - params.height).coerceAtLeast(1)
            val fraction = (params.y.toFloat() / oldTravel).coerceIn(0f, 1f)
            params.x = if (dockedLeft) 0 else (area.width() - params.width).coerceAtLeast(0)
            params.y = ((area.height() - params.height).coerceAtLeast(0) * fraction).toInt()
            ballAreaHeight = area.height()
            ball?.let { updateBallLayout(it, params) }
            saveBallPosition()
            if (!ballSleeping) scheduleBallIdle()
        }
        panelParams?.let { params ->
            val area = bounds()
            params.width = panelWidth(area)
            params.height = panelHeight(area)
            clamp(params)
            panel?.let { try { windows.updateViewLayout(it, params) } catch (_: RuntimeException) {} }
        }
    }

    private fun remove(view: View?): Boolean {
        if (view == null) return true
        try {
            // A WindowManager entry can exist before View.onAttachedToWindow.
            // Always unregister it; attachment alone cannot prove it is gone.
            windows.removeViewImmediate(view)
        } catch (_: IllegalArgumentException) {
            return !view.isAttachedToWindow && view.parent == null
        } catch (_: RuntimeException) {
            return false
        }
        return !view.isAttachedToWindow && view.parent == null
    }

    private fun removeBall(): Boolean {
        idleHandler.removeCallbacks(tuckBall)
        cancelBallMotion()
        cancelBallDrag?.invoke(false)
        if (!remove(ball)) return false
        cancelBallDrag = null
        ballTouchActive = false
        ball = null
        ballParams = null
        return true
    }

    private fun fail(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        dismiss(message)
    }

    private fun dismiss(reason: String? = null) {
        stopping = true
        lookups.detach(this)
        idleHandler.removeCallbacks(tuckBall)
        prefs.edit().putBoolean("requested", false).putBoolean("dismissed", true)
            .putString("lastFailure", reason).apply()
        stopService(Intent(this, ScreenOcrService::class.java))
        onDismissed?.invoke(reason)
        stopSelf()
    }

    override fun onDestroy() {
        stopping = true
        lookupIdle?.close()
        lookupIdle = null
        lookups.detach(this)
        checkingBallClipboard = false
        idleHandler.removeCallbacks(clipboardCheckTimeout)
        idleHandler.removeCallbacks(clipboardCheckFocused)
        idleHandler.removeCallbacks(tuckBall)
        cancelBallMotion()
        saveBallPosition()
        panel?.dispose()
        remove(panel)
        removeBall()
        panel = null
        if (!prefs.getBoolean("requested", false)) {
            stopService(Intent(this, ScreenOcrService::class.java))
            updateConfiguration("{}")
            ScreenOcrRuntime.release()
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
