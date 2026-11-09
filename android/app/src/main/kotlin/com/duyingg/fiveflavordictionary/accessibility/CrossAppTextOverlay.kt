package com.duyingg.fiveflavordictionary

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import android.text.Spannable
import android.text.SpannableString
import android.text.TextPaint
import android.text.method.LinkMovementMethod
import android.text.style.ClickableSpan
import android.view.View
import android.view.KeyEvent

/** Transparent click targets over the real application; the original text is not redrawn. */
internal class CrossAppTextOverlay(context:Context, private val query:(String)->Unit,
    private val exit:()->Unit, private val refresh:()->Unit):FrameLayout(context) {
    private val appearance=runCatching {JSONObject(context.getSharedPreferences(
        ScreenOcrConfiguration.PREFERENCES,Context.MODE_PRIVATE).getString("appearance","{}") ?: "{}")}
        .getOrDefault(JSONObject())
    private val primary=appearance.optLong("primary",0xff326655).toInt()
    private val surface=appearance.optLong("background",0xfff5f0e6).toInt()
    private val textColor=if(android.graphics.Color.red(surface)+android.graphics.Color.green(surface)+
        android.graphics.Color.blue(surface)<380) android.graphics.Color.WHITE else 0xff202520.toInt()
    private val scale=appearance.optDouble("fontScale",1.0).toFloat().coerceIn(.5f,3f)
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    private val location=IntArray(2)
    private val toolbar=LinearLayout(context)
    private val message=TextView(context)
    private val extracted=LinearLayout(context)
    private var glyphs=emptyList<AccessibleGlyph>()
    private var down:AccessibleGlyph?=null
    private var downX=0f
    private var downY=0f
    private val slop=ViewConfiguration.get(context).scaledTouchSlop
    private lateinit var lookup:ScreenTextLookupUi
    private var displayedPage:AccessiblePageText?=null
    private var pageShown=false

    init {
        isFocusableInTouchMode=true
        setWillNotDraw(false)
        importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO
        toolbar.orientation=LinearLayout.VERTICAL
        toolbar.setPadding(dp(10),dp(8),dp(10),dp(8))
        toolbar.setBackgroundColor(surface)
        toolbar.layoutDirection=if(appearance.optBoolean("leftHanded",false)) LAYOUT_DIRECTION_RTL else LAYOUT_DIRECTION_LTR
        message.setTextColor(textColor)
        message.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX,16f*scale*resources.displayMetrics.density)
        toolbar.addView(message)
        val actions=LinearLayout(context)
        fun action(label:String, run:()->Unit) {
            actions.addView(Button(context).apply {text=label;setTextColor(textColor);setOnClickListener {run()}},
                LinearLayout.LayoutParams(0,-2,1f))
        }
        action("刷新",refresh)
        action("移位") {
            val params=toolbar.layoutParams as LayoutParams
            params.gravity=if((params.gravity and Gravity.VERTICAL_GRAVITY_MASK)==Gravity.BOTTOM) Gravity.TOP else Gravity.BOTTOM
            toolbar.layoutParams=params
            applySafeMargins()
        }
        toolbar.addView(actions)
        extracted.orientation=LinearLayout.VERTICAL
        toolbar.addView(object:ScrollView(context) {
            override fun onMeasure(w:Int,h:Int) {
                val available=if(MeasureSpec.getMode(h)==MeasureSpec.UNSPECIFIED)
                    resources.displayMetrics.heightPixels else MeasureSpec.getSize(h)
                super.onMeasure(w,MeasureSpec.makeMeasureSpec((available*.3f).toInt().coerceAtLeast(1),MeasureSpec.AT_MOST))
            }
        }.apply {addView(extracted,LayoutParams(-1,-2))})
        addView(toolbar,LayoutParams(-1,-2,Gravity.BOTTOM))
        lookup=ScreenTextLookupUi(this,exit)
        setOnApplyWindowInsetsListener {_,insets ->applySafeMargins();insets}
        loading()
    }

    private fun dp(value:Int)=(value*resources.displayMetrics.density).toInt()
    @Suppress("DEPRECATION")
    private fun applySafeMargins() {
        val params=toolbar.layoutParams as? LayoutParams ?: return
        val insets=rootWindowInsets
        params.topMargin=(insets?.systemWindowInsetTop ?: 0)+dp(8)
        params.bottomMargin=(insets?.systemWindowInsetBottom ?: 0)+dp(8)
        params.leftMargin=insets?.systemWindowInsetLeft ?: 0
        params.rightMargin=insets?.systemWindowInsetRight ?: 0
        toolbar.layoutParams=params
    }

    fun loading() {
        pageShown=false
        glyphs=emptyList();down=null
        extracted.removeAllViews()
        message.text="正在提取当前页面文字…"
        invalidate()
    }

    fun showPage(page:AccessiblePageText?) {
        // Focus/content events from a lookup must not rebuild unchanged targets
        // or reset a long fallback paragraph's scroll position.
        if(pageShown && displayedPage==page) return
        displayedPage=page
        pageShown=true
        down=null
        glyphs=page?.glyphs.orEmpty()
        extracted.removeAllViews()
        if(page==null || (glyphs.isEmpty() && page.fallback.isEmpty())) {
            message.text="此页面未提供可用汉字；可退出后使用 OCR 框选取字"
        } else {
            message.text=if(page.fallback.isEmpty()) "点击原页面上标出的汉字查询；退出后可滚动页面"
                else "有些文字未提供逐字位置，可从下方文字点选"
            if(page.limited) message.append("（本次提取受限，可刷新）")
            for(text in page.fallback) {
                val displayed=SpannableString(text)
                var offset=0
                while(offset<text.length) {
                    val code=text.codePointAt(offset)
                    val value=String(Character.toChars(code))
                    val end=offset+Character.charCount(code)
                    if(AccessiblePageTextReader.isLookupHan(code)) displayed.setSpan(object:ClickableSpan() {
                        override fun onClick(widget:View) {query(value)}
                        override fun updateDrawState(ds:TextPaint) {ds.color=primary;ds.isUnderlineText=true}
                    },offset,end,Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
                    offset=end
                }
                extracted.addView(TextView(context).apply {
                    this.text=displayed;movementMethod=LinkMovementMethod.getInstance()
                    setTextColor(textColor)
                    setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX,20f*scale*resources.displayMetrics.density)
                    setPadding(dp(4),dp(6),dp(4),dp(6))
                    textDirection=TEXT_DIRECTION_FIRST_STRONG_LTR
                },LinearLayout.LayoutParams(-1,-2))
            }
        }
        invalidate()
    }

    override fun onDraw(canvas:Canvas) {
        super.onDraw(canvas)
        getLocationOnScreen(location)
        for(glyph in glyphs) {
            val rect=RectF(glyph.bounds).apply {offset(-location[0].toFloat(),-location[1].toFloat())}
            paint.color=(primary and 0xffffff) or 0x18000000
            paint.style=Paint.Style.FILL
            canvas.drawRect(rect,paint)
            paint.color=primary;paint.style=Paint.Style.STROKE;paint.strokeWidth=dp(1).toFloat().coerceAtLeast(1f)
            canvas.drawRect(rect,paint)
        }
        paint.style=Paint.Style.FILL
    }

    private fun hit(x:Float,y:Float):AccessibleGlyph? = glyphs.filter {it.bounds.contains(x,y)}
        .minByOrNull {val dx=it.bounds.centerX()-x;val dy=it.bounds.centerY()-y;dx*dx+dy*dy}

    override fun onTouchEvent(event:MotionEvent):Boolean {
        if(event.x>=toolbar.left && event.x<toolbar.right && event.y>=toolbar.top && event.y<toolbar.bottom) {
            down=null
            return true
        }
        when(event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {downX=event.rawX;downY=event.rawY;down=hit(downX,downY)}
            MotionEvent.ACTION_MOVE -> if(kotlin.math.abs(event.rawX-downX)>slop ||
                kotlin.math.abs(event.rawY-downY)>slop) down=null
            MotionEvent.ACTION_UP -> {
                val selected=down;down=null
                if(selected!=null && selected==hit(event.rawX,event.rawY)) {performClick();query(selected.value)}
            }
            MotionEvent.ACTION_CANCEL -> down=null
            MotionEvent.ACTION_POINTER_DOWN,MotionEvent.ACTION_POINTER_UP -> down=null
        }
        return true
    }
    override fun performClick():Boolean {super.performClick();return true}
    fun showLookup(value:String) {lookup.show(value)}
    override fun dispatchKeyEvent(event:KeyEvent):Boolean {
        if(event.keyCode==KeyEvent.KEYCODE_BACK) {
            if(event.action==KeyEvent.ACTION_UP) exit()
            return true
        }
        return super.dispatchKeyEvent(event)
    }
    fun clear() {lookup.dispose();glyphs=emptyList();down=null;extracted.removeAllViews()}
}
