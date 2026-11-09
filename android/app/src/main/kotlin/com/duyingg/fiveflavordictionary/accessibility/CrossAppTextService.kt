package com.duyingg.fiveflavordictionary

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.widget.Toast
import java.util.concurrent.Executors
import org.json.JSONObject

/** Idle until explicitly invoked by a center drop or black-screen fallback. */
class CrossAppTextService : AccessibilityService() {
    companion object {
        private var connected: CrossAppTextService? = null
        fun isConnected() = connected != null
        fun isEnabled(context: Context): Boolean {
            val manager=context.getSystemService(ACCESSIBILITY_SERVICE) as AccessibilityManager
            val target=ComponentName(context,CrossAppTextService::class.java)
            return manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).any {
                ComponentName(it.resolveInfo.serviceInfo.packageName,it.resolveInfo.serviceInfo.name)==target
            }
        }
        fun openSettings(context:Context):Boolean {
            return try {
                context.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));true
            } catch(_:RuntimeException) {false}
        }
        internal fun begin(requestId: String):Boolean {
            val service=connected ?: return false
            return service.show(requestId)
        }
    }

    private val main=Handler(Looper.getMainLooper())
    private val worker=Executors.newSingleThreadExecutor()
    private val windowManager by lazy {getSystemService(WINDOW_SERVICE) as WindowManager}
    private var overlay:CrossAppTextOverlay?=null
    private var overlayRelease: LookupOverlayRelease? = null
    private val lookups = LookupSessions.current
    private var requestId: String? = null
    private var lease: LookupSessionCoordinator.Lease? = null
    @Volatile private var generation=0
    private var sourcePackage:String?=null
    private var reading=false
    private var refreshPending=false
    private val refresh=Runnable {readPage()}

    private fun extractionEnabled():Boolean = runCatching {
        val prefs=getSharedPreferences(ScreenOcrConfiguration.PREFERENCES,MODE_PRIVATE)
        prefs.getBoolean("requested",false) && JSONObject(prefs.getString("appearance","{}") ?: "{}")
            .optBoolean("textExtractionEnabled",true)
    }.getOrDefault(false)

    override fun onServiceConnected() {super.onServiceConnected();connected=this}

    private fun show(id: String):Boolean {
        if(lease!=null || overlayRelease!=null || !extractionEnabled()) return false
        lease = lookups.attach(id, LookupResource.POINT_OVERLAY, ::releaseLookup) ?: return false
        requestId = id
        generation++
        sourcePackage=null
        try {
            val view=CrossAppTextOverlay(this,{overlay?.showLookup(it)},{finish()},{scheduleRefresh()})
            overlay=view
            overlayRelease = LookupOverlayRelease(windowManager, view)
            @Suppress("DEPRECATION")
            val params=WindowManager.LayoutParams(-1,-1,WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT).apply {
                gravity=Gravity.TOP or Gravity.LEFT
                if(Build.VERSION.SDK_INT>=28) layoutInDisplayCutoutMode=
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                if(Build.VERSION.SDK_INT>=30) setFitInsetsTypes(0)
                title="五味字典点字查询"
            }
            windowManager.addView(view,params)
            view.requestFocus()
            scheduleRefresh()
            return true
        } catch(_:RuntimeException) {
            lookups.finish(id, LookupOutcome.Failed("无法打开点字查询，请确认无障碍服务已开启"))
            return false
        }
    }

    private fun scheduleRefresh() {
        if(lease==null) return
        generation++
        main.removeCallbacks(refresh)
        main.postDelayed(refresh,120)
    }

    private data class PageRoot(val node:AccessibilityNodeInfo,val covered:List<Rect>)

    @Suppress("DEPRECATION")
    private fun externalRoot():PageRoot? {
        val available=windows
        try {
            for(window in available.sortedWith(compareByDescending<AccessibilityWindowInfo> {it.isActive || it.isFocused}
                .thenByDescending {it.layer})) {
                if(window.type!=AccessibilityWindowInfo.TYPE_APPLICATION) continue
                val root=window.root ?: continue
                if(root.packageName?.toString()!=packageName) {
                    val covered=available.filter {it.layer>window.layer &&
                        it.type!=AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY}.map {
                        Rect().also(it::getBoundsInScreen)
                    }
                    return PageRoot(root,covered)
                }
                root.recycle()
            }
        } finally {available.forEach {it.recycle()}}
        return rootInActiveWindow?.let {root ->
            if(root.packageName?.toString()==packageName) {root.recycle();null} else PageRoot(root,emptyList())
        }
    }

    private fun readPage() {
        if(lease==null) return
        if(!extractionEnabled()) {finish();return}
        if(reading) {refreshPending=true;return}
        reading=true
        val token=generation
        worker.execute {
            val page=runCatching {
                val screen=if(Build.VERSION.SDK_INT>=30) Rect(windowManager.currentWindowMetrics.bounds) else {
                    @Suppress("DEPRECATION")
                    val metrics=android.util.DisplayMetrics().also {windowManager.defaultDisplay.getRealMetrics(it)}
                    Rect(0,0,metrics.widthPixels,metrics.heightPixels)
                }
                externalRoot()?.let {root ->
                    val text=AccessiblePageTextReader.read(root.node,screen) {token!=generation}
                    text.copy(glyphs=text.glyphs.filter {glyph ->
                        root.covered.none {RectF.intersects(glyph.bounds,RectF(it))}
                    })
                }
            }.getOrNull()
            main.post {
                reading=false
                if(lease==null) return@post
                if(token==generation) {
                    if(page!=null) sourcePackage=page.packageName
                    overlay?.showPage(page)
                }
                if(refreshPending || token!=generation) {
                    refreshPending=false
                    main.removeCallbacks(refresh)
                    main.post(refresh)
                }
            }
        }
    }

    override fun onAccessibilityEvent(event:AccessibilityEvent?) {
        if(lease==null || event==null) return
        // Overlay focus/layout notifications may have no package. React only to
        // the underlying application's own changes, never our Flutter renderer.
        val changedPackage=event.packageName?.toString() ?: return
        if(changedPackage==packageName) return
        if(sourcePackage!=null && changedPackage!=sourcePackage &&
            event.eventType!=AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        if(!extractionEnabled()) {finish();return}
        when(event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,AccessibilityEvent.TYPE_WINDOWS_CHANGED,
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED,AccessibilityEvent.TYPE_VIEW_SCROLLED -> scheduleRefresh()
        }
    }

    private fun finish(query:String?=null) {
        if (lease == null) return
        lookups.finish(requestId, query?.let { LookupOutcome.Query(it) } ?: LookupOutcome.Cancelled)
    }

    private fun releaseLookup() {
        val owned = lease ?: return
        lease = null
        requestId = null
        generation++
        refreshPending=false
        // Keep a worker's completion callback: it clears reading before a new
        // session can start. Removing that callback can permanently stall refresh.
        main.removeCallbacks(refresh)
        runCatching { overlay?.clear() }.onFailure {
            android.util.Log.e("DictionaryLookup", "Point lookup content cleanup failed", it)
        }
        sourcePackage=null
        val window = overlayRelease
        overlay = null
        if (window == null) owned.close() else window.close {
            overlayRelease = null
            owned.close()
        }
    }

    override fun onInterrupt() {finish()}
    override fun onUnbind(intent:Intent?):Boolean {
        if(connected===this) connected=null
        finish()
        return super.onUnbind(intent)
    }
    override fun onConfigurationChanged(config:android.content.res.Configuration) {
        super.onConfigurationChanged(config);finish()
    }
    override fun onDestroy() {
        if(connected===this) connected=null
        finish();generation++;worker.shutdown()
        super.onDestroy()
    }
}
