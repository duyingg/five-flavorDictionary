package com.duyingg.fiveflavordictionary

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Path
import android.graphics.Rect
import android.graphics.Matrix
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.widget.Button
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.ToggleButton
import android.widget.ScrollView
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min

/** Selection uses the displayed frame's coordinates, not live-screen OCR boxes. */
class ScreenOcrSelectionView(
    context: Context,
    private val image: Bitmap,
    private val onCrop: (Bitmap) -> Unit,
    private val onCharacter: (String) -> Unit,
    private val onCancel: () -> Unit,
    private val initialSelection: Rect? = null,
    private val isLookupShowing: () -> Boolean = { false },
    private val onBackgroundTouch: () -> Unit = {},
) : FrameLayout(context) {
    private val selection = RectF()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private var startX = 0f
    private var startY = 0f
    private var busy = false
    private var dragMode = OcrSelectionGeometry.NEW
    private val original = RectF()
    private val confirm = Button(context)
    private var initialApplied = false
    private var magnifierFrame: RectF? = null
    private val message = TextView(context)
    private val candidates = LinearLayout(context)
    private val toolbar = LinearLayout(context)
    private val appearance = runCatching {
        JSONObject(context.getSharedPreferences(ScreenOcrConfiguration.PREFERENCES, Context.MODE_PRIVATE)
            .getString("appearance", "{}") ?: "{}")
    }.getOrDefault(JSONObject())
    private val magnifierEnabled = appearance.optBoolean("ocrMagnifierEnabled", true)
    private val candidateFontScale = appearance.optDouble("fontScale",1.0).toFloat().coerceIn(.5f,3f)
    private val surface = appearance.optLong("background", 0xfff5f0e6).toInt()
    private val accent = appearance.optLong("primary", 0xff326655).toInt()
    private val textColor = if (Color.red(surface) + Color.green(surface) + Color.blue(surface) < 380)
        Color.WHITE else Color.rgb(30, 35, 32)

    init {
        isFocusableInTouchMode = true
        setWillNotDraw(false)
        toolbar.orientation = LinearLayout.VERTICAL
        toolbar.layoutDirection = if (appearance.optBoolean("leftHanded", false))
            android.view.View.LAYOUT_DIRECTION_RTL else android.view.View.LAYOUT_DIRECTION_LTR
        toolbar.setBackgroundColor(surface)
        toolbar.setPadding(dp(12), dp(8), dp(12), dp(8))
        val heading = LinearLayout(context).apply { gravity = Gravity.CENTER_VERTICAL }
        message.setTextColor(textColor)
        message.textSize = 16f
        message.text = "拖动方框覆盖汉字或词语，点击确认识别"
        toolbar.addView(message)
        confirm.text = "确认"
        confirm.setTextColor(textColor)
        confirm.contentDescription = "确认框选并识别字词"
        confirm.setOnClickListener {
            if (!busy && !selection.isEmpty) {
                busy = true
                confirm.isEnabled = false
                message.text = "正在识别…"
                submitCrop()
            }
        }
        heading.addView(confirm, LinearLayout.LayoutParams(0,-2,1f))
        heading.addView(Button(context).apply {
            text = "移位"
            setTextColor(textColor)
            contentDescription = "将工具栏移到顶部或底部，避开要识别的文字"
            setOnClickListener {
                val params = toolbar.layoutParams as LayoutParams
                val toTop = (params.gravity and Gravity.VERTICAL_GRAVITY_MASK) == Gravity.BOTTOM
                params.gravity = if (toTop) Gravity.TOP else Gravity.BOTTOM
                params.topMargin = if (toTop) dp(32) else 0
                params.bottomMargin = if (toTop) 0 else dp(32)
                toolbar.layoutParams = params
            }
        }, LinearLayout.LayoutParams(0,-2,1f))
        toolbar.addView(heading)
        candidates.orientation = LinearLayout.VERTICAL
        toolbar.addView(object: ScrollView(context) {
            override fun onMeasure(widthMeasureSpec:Int,heightMeasureSpec:Int) {
                val available=if(MeasureSpec.getMode(heightMeasureSpec)==MeasureSpec.UNSPECIFIED)
                    resources.displayMetrics.heightPixels else MeasureSpec.getSize(heightMeasureSpec)
                val maximum=(available*.35f).toInt().coerceAtLeast(1)
                super.onMeasure(widthMeasureSpec,MeasureSpec.makeMeasureSpec(maximum,MeasureSpec.AT_MOST))
            }
        }.apply {addView(candidates,LayoutParams(-1,-2))})
        addView(toolbar, LayoutParams(-1, -2, Gravity.BOTTOM).apply { bottomMargin = dp(32) })
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun candidateFont(view: TextView, baseSize: Float = 26f) {
        // Flutter's floating window replaces the system text scaler with its
        // own fontScale. Use the same scale here, without a second OS multiplier.
        view.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX,
            baseSize*candidateFontScale*resources.displayMetrics.density)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w,h,oldw,oldh)
        magnifierFrame = null
        if (!initialApplied && w > 0 && h > 0) {
            initialApplied = true
            val initial = initialSelection
            if (initial != null) selection.set(initial) else {
                val half = dp(28).toFloat()
                selection.set(w/2f-half,h/2f-half,w/2f+half,h/2f+half)
            }
            if (!selection.intersect(0f,0f,w.toFloat(),h.toFloat())) selection.setEmpty()
            confirm.isEnabled = !selection.isEmpty
        }
    }

    override fun onDraw(canvas: Canvas) {
        canvas.drawBitmap(image, null, RectF(0f, 0f, width.toFloat(), height.toFloat()), null)
        paint.color = 0x66000000
        if (selection.isEmpty) canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
        else {
            canvas.drawRect(0f, 0f, width.toFloat(), selection.top, paint)
            canvas.drawRect(0f, selection.bottom, width.toFloat(), height.toFloat(), paint)
            canvas.drawRect(0f, selection.top, selection.left, selection.bottom, paint)
            canvas.drawRect(selection.right, selection.top, width.toFloat(), selection.bottom, paint)
            paint.color = accent
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = dp(2).toFloat()
            canvas.drawRect(selection, paint)
            paint.style = Paint.Style.FILL
            for (x in listOf(selection.left, selection.centerX(), selection.right))
                for (y in listOf(selection.top, selection.centerY(), selection.bottom))
                    if (x != selection.centerX() || y != selection.centerY()) canvas.drawCircle(x,y,dp(4).toFloat(),paint)
        }
    }

    override fun dispatchDraw(canvas: Canvas) {
        if (magnifierEnabled && !isLookupShowing()) drawMagnifier(canvas)
        // Native controls (especially Exit) always remain above the preview.
        super.dispatchDraw(canvas)
    }

    @Suppress("DEPRECATION")
    internal fun magnifierBounds(): RectF {
        val insets = rootWindowInsets
        val margin = dp(12).toFloat()
        val safe = RectF(margin + (insets?.systemWindowInsetLeft ?: 0),
            margin + (insets?.systemWindowInsetTop ?: 0),
            width-margin-(insets?.systemWindowInsetRight ?: 0),
            height-margin-(insets?.systemWindowInsetBottom ?: 0))
        val toolbarRect = Rect().also { toolbar.getHitRect(it) }
        return OcrSelectionGeometry.magnifierBounds(safe,selection.centerX(),selection.centerY(),
            dp(112).toFloat(),dp(32).toFloat(),RectF(toolbarRect),selection,magnifierFrame)
            .also { magnifierFrame = it }
    }

    internal fun magnifierSource(): Rect = OcrSelectionGeometry.cropBounds(
        selection,width,height,image.width,image.height)

    private fun drawMagnifier(canvas: Canvas) {
        val lens = magnifierBounds()
        paint.color = surface
        canvas.drawRoundRect(lens,dp(12).toFloat(),dp(12).toFloat(),paint)
        val save = canvas.save()
        canvas.clipPath(Path().apply { addRoundRect(lens,dp(12).toFloat(),dp(12).toFloat(),Path.Direction.CW) })
        val source = RectF(magnifierSource())
        val content = RectF(lens).apply { inset(dp(6).toFloat(),dp(6).toFloat()) }
        val transform = Matrix().apply { setRectToRect(source,content,Matrix.ScaleToFit.CENTER) }
        val drawn = RectF(source).also { transform.mapRect(it) }
        canvas.clipRect(drawn)
        canvas.drawBitmap(image,transform,bitmapPaint)
        // Show the exact user-selected boundary inside the source margin.
        val outline = RectF(selection.left*image.width/width,selection.top*image.height/height,
            selection.right*image.width/width,selection.bottom*image.height/height)
        transform.mapRect(outline)
        paint.color = accent
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = dp(1).toFloat().coerceAtLeast(1f)
        canvas.drawRect(outline,paint)
        canvas.restoreToCount(save)
        paint.color = accent
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = dp(2).toFloat()
        canvas.drawRoundRect(lens,dp(12).toFloat(),dp(12).toFloat(),paint)
        paint.style = Paint.Style.FILL
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (busy) return true
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                onBackgroundTouch()
                startX = event.x; startY = event.y
                original.set(selection)
                dragMode = OcrSelectionGeometry.hit(selection,event.x,event.y,dp(14).toFloat())
                candidates.removeAllViews()
                updateSelection(event.x,event.y)
            }
            MotionEvent.ACTION_MOVE -> updateSelection(event.x,event.y)
            MotionEvent.ACTION_UP -> {
                updateSelection(event.x,event.y)
                if (selection.width() < dp(4) || selection.height() < dp(4)) {
                    val radius = dp(28).toFloat()
                    selection.set(event.x-radius,event.y-radius,event.x+radius,event.y+radius)
                    selection.intersect(0f,0f,width.toFloat(),height.toFloat())
                }
                confirm.isEnabled = !selection.isEmpty
                message.text = "调整方框后，点击确认识别"
                invalidate()
                performClick()
            }
            MotionEvent.ACTION_CANCEL -> {
                selection.set(original)
                invalidate()
            }
        }
        return true
    }

    private fun updateSelection(x: Float, y: Float) {
        val touchX = x.coerceIn(0f,width.toFloat())
        val touchY = y.coerceIn(0f,height.toFloat())
        if (dragMode == OcrSelectionGeometry.NEW) selection.set(min(startX,touchX),min(startY,touchY),max(startX,touchX),max(startY,touchY))
        else selection.set(OcrSelectionGeometry.adjust(original,dragMode,touchX-startX,touchY-startY,
            width.toFloat(),height.toFloat(),dp(8).toFloat()))
        invalidate()
    }

    private fun submitCrop() {
        try {
            val source = magnifierSource()
            val crop = Bitmap.createBitmap(image, source.left, source.top, source.width(), source.height())
            onCrop(if (crop === image) image.copy(Bitmap.Config.ARGB_8888, false) else crop)
        } catch (_: RuntimeException) { showError("框选范围无效，请重新选择") }
    }

    fun showCharacters(values: List<String>) {
        busy = false
        confirm.isEnabled = true
        message.text = if (values.isEmpty()) "未识别到汉字，请重新框选；受保护页面可能无法截屏"
            else if (values.size == 1) "识别结果不够确定，请确认后点选，或重新框选"
            else "请点选要查询的汉字，或重新框选"
        candidates.removeAllViews()
        values.forEach { character ->
            val glyphs=ArrayList<String>()
            var offset=0
            while(offset<character.length) {
                val code=character.codePointAt(offset)
                glyphs.add(String(Character.toChars(code)))
                offset+=Character.charCount(code)
            }
            if(glyphs.size>64) {message.text="识别内容较多，请缩小框选范围后重试";return@forEach}
            val group=LinearLayout(context).apply {orientation=LinearLayout.VERTICAL}
            if(glyphs.size in 1..16) group.addView(Button(context).apply {
                text=character
                maxLines=2
                ellipsize=android.text.TextUtils.TruncateAt.END
                candidateFont(this)
                setTextColor(textColor)
                contentDescription="查询$character"
                setOnClickListener {onCharacter(character)}
            })
            if(glyphs.size>1) {
                message.text="点文字查询整词，或勾选汉字后查询所选（最多16字）"
                val selected=BooleanArray(glyphs.size)
                val querySelected=Button(context).apply {
                    text="查询所选";candidateFont(this,16f);setTextColor(textColor);isEnabled=false
                    setOnClickListener {
                        onCharacter(glyphs.filterIndexed {index,_->selected[index]}.joinToString(""))
                    }
                }
                val row=LinearLayout(context).apply {orientation=LinearLayout.HORIZONTAL}
                glyphs.forEachIndexed {index,glyph ->
                    row.addView(ToggleButton(context).apply {
                        textOn=glyph;textOff=glyph;isChecked=false
                        candidateFont(this);setTextColor(textColor)
                        contentDescription="选择第${index+1}个字：$glyph"
                        setOnCheckedChangeListener {button,checked ->
                            if(checked && selected.count {it}>=16) {
                                button.isChecked=false
                                message.text="一次最多选择16个汉字查询"
                            } else {
                                selected[index]=checked
                                val count=selected.count {it}
                                querySelected.isEnabled=count>0
                                querySelected.text=if(count==0) "查询所选" else "查询所选（${count}字）"
                            }
                        }
                    })
                }
                group.addView(HorizontalScrollView(context).apply {addView(row)})
                group.addView(querySelected)
            }
            candidates.addView(group,LinearLayout.LayoutParams(-1,-2))
        }
    }

    fun showError(value: String) { busy = false; confirm.isEnabled = true; message.text = value }


    override fun performClick(): Boolean { super.performClick(); return true }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_BACK) {
            if (event.action == KeyEvent.ACTION_UP) onCancel()
            return true
        }
        return super.dispatchKeyEvent(event)
    }
}
