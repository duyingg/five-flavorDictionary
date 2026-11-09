package com.duyingg.fiveflavordictionary

import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.Toast
import org.json.JSONObject

/** One dictionary engine per picking session; querying never replaces the picking window. */
internal class ScreenTextLookupUi(private val host: FrameLayout, private val exit: () -> Unit) {
    private val context = host.context
    private val appearance = runCatching {
        JSONObject(context.getSharedPreferences(ScreenOcrConfiguration.PREFERENCES, 0)
            .getString("appearance", "{}") ?: "{}")
    }.getOrDefault(JSONObject())
    private val surface = appearance.optLong("background", 0xfff5f0e6).toInt()
    private var panel: FloatingDictionaryPanel? = null
    private var panelParams: FrameLayout.LayoutParams? = null
    private var originX = 0
    private var originY = 0
    private var disposed = false
    private var dispatcher: android.window.OnBackInvokedDispatcher? = null
    private var backCallback: android.window.OnBackInvokedCallback? = null
    val showing: Boolean get() = panel?.visibility == View.VISIBLE
    private val exitButton = Button(context).apply {
        text = "退出"
        contentDescription = "退出取字查询"
        setTextColor(if (Color.red(surface) + Color.green(surface) + Color.blue(surface) < 380)
            Color.WHITE else Color.rgb(30, 35, 32))
        setBackgroundColor(surface)
        elevation = dp(16).toFloat()
        setOnClickListener { exit() }
    }

    init {
        host.addView(exitButton, FrameLayout.LayoutParams(dp(80), dp(48), Gravity.TOP or Gravity.RIGHT))
        host.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) {
                host.post {
                    if (!disposed && host.isAttachedToWindow && Build.VERSION.SDK_INT >= 33 && dispatcher == null) {
                        val callback = android.window.OnBackInvokedCallback { exit() }
                        host.findOnBackInvokedDispatcher()?.let {
                            it.registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_OVERLAY, callback)
                            dispatcher = it
                            backCallback = callback
                        }
                    }
                }
            }
            override fun onViewDetachedFromWindow(v: View) { unregisterBack() }
        })
        host.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            updateExitInsets()
        }
    }

    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

    @Suppress("DEPRECATION")
    private fun updateExitInsets() {
        val params = exitButton.layoutParams as FrameLayout.LayoutParams
        val top = (host.rootWindowInsets?.systemWindowInsetTop ?: 0) + dp(8)
        val right = (host.rootWindowInsets?.systemWindowInsetRight ?: 0) + dp(8)
        if (params.topMargin != top || params.rightMargin != right) {
            params.topMargin = top
            params.rightMargin = right
            exitButton.layoutParams = params
        }
    }

    fun show(query: String) {
        if (disposed) return
        panel?.let {
            it.visibility = View.VISIBLE
            it.queryOcr(query)
            it.requestFocus()
            host.invalidate()
            return
        }
        lateinit var view: FloatingDictionaryPanel
        view = FloatingDictionaryPanel(context,
            configuration = { FloatingSearchService.configurationPayload() +
                mapOf("query" to query, "clipboardChecked" to true) },
            beginMove = {
                originX = panelParams?.leftMargin ?: 0
                originY = panelParams?.topMargin ?: 0
            },
            move = { dx, dy ->
                panelParams?.let {
                    it.leftMargin = (originX + dx.toInt()).coerceIn(0, (host.width - it.width).coerceAtLeast(0))
                    it.topMargin = (originY + dy.toInt()).coerceIn(minimumTop(),
                        (host.height - it.height).coerceAtLeast(minimumTop()))
                    view.layoutParams = it
                }
            },
            observeClipboard = false,
            command = { command, _ ->
                when (command) {
                    "collapse", "dismiss" -> hide()
                    "openApp" -> Toast.makeText(context, "请先退出取字，再打开主程序", Toast.LENGTH_SHORT).show()
                    "failed" -> {
                        Toast.makeText(context, "释义加载失败，可重新点字查询", Toast.LENGTH_LONG).show()
                        releasePanel()
                    }
                }
            })
        val width = (host.width * appearance.optDouble("windowWidth", 1.0).coerceIn(.3, 1.0)).toInt().coerceAtLeast(1)
        val height = (host.height * appearance.optDouble("windowHeight", .4).coerceIn(.35, .8)).toInt()
            .coerceIn(1, (host.height - minimumTop()).coerceAtLeast(1))
        val params = FrameLayout.LayoutParams(width, height, Gravity.TOP or Gravity.LEFT).apply {
            leftMargin = (host.width - width) / 2
            topMargin = minimumTop()
        }
        view.background = GradientDrawable().apply {
            setColor(surface)
            cornerRadius = dp(18).toFloat()
        }
        view.clipToOutline = true
        view.elevation = dp(8).toFloat()
        panel = view
        panelParams = params
        host.addView(view, params)
        exitButton.bringToFront()
        view.start()
        host.invalidate()
    }

    @Suppress("DEPRECATION")
    private fun minimumTop() = (host.rootWindowInsets?.systemWindowInsetTop ?: 0) + dp(64)

    fun hide() {
        panel?.visibility = View.GONE
        host.requestFocus()
        host.invalidate()
    }

    private fun releasePanel() {
        panel?.let { it.dispose(); host.removeView(it) }
        panel = null
        panelParams = null
        host.requestFocus()
        host.invalidate()
    }

    private fun unregisterBack() {
        if (Build.VERSION.SDK_INT >= 33) backCallback?.let { dispatcher?.unregisterOnBackInvokedCallback(it) }
        dispatcher = null
        backCallback = null
    }

    fun dispose() {
        disposed = true
        try { unregisterBack() }
        catch (error: RuntimeException) { android.util.Log.e("DictionaryLookup", "Back callback cleanup failed", error) }
        finally { releasePanel() }
    }
}
