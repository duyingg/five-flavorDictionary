package com.duyingg.fiveflavordictionary

import android.app.Activity
import android.graphics.*
import android.os.*
import android.view.*
import android.widget.Button
import android.widget.ToggleButton
import org.json.*
import java.io.File

/** Runs the actual production picker, installer and process owner in the standalone APK. */
class OcrIntegrationProbeActivity : Activity() {
    private val checks = JSONArray()
    private lateinit var root: File
    private var query = ""
    private var cancelled = 0
    private var crops = 0
    private var crop: Bitmap? = null
    private var image: Bitmap? = null
    private val main = Handler(Looper.getMainLooper())
    private var started = 0L
    private fun verify(name: String, value: Boolean) {
        check(value) { name }
        checks.put(JSONObject().put("name", name).put("passed", true))
    }
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        root = getExternalFilesDir(null)!!
        File(root,"integration.done.json").delete()
        File(root,"integration.error.txt").delete()
        File(root,"text.done.json").delete()
        started = SystemClock.elapsedRealtimeNanos()
        try {
            geometry()
            magnifierPixels()
            magnifierStability()
            textSelection()
            picker(true) { picker(false) {
                if(intent.getBooleanExtra("textProbe",false)) textRuntime()
                else if (intent.getBooleanExtra("pickerOnly",false)) {
                    File(root,"integration.done.json").writeText(JSONObject().put("checks",checks).toString(2))
                } else runtime()
            } }
        } catch (error: Throwable) { failure(error) }
    }
    private fun failure(error: Throwable) {
        File(root,"integration.error.txt").writeText(error.stackTraceToString())
    }
    private fun geometry() {
        verify("center drop starts screen lookup", ScreenOcrLaunchPolicy.isCenterDrop(154,374,52,52,360,800,72))
        verify("left edge does not start screen lookup", !ScreenOcrLaunchPolicy.isCenterDrop(0,374,52,52,360,800,72))
        verify("corner does not start screen lookup", !ScreenOcrLaunchPolicy.isCenterDrop(0,0,52,52,360,800,72))
        verify("top edge does not start screen lookup", !ScreenOcrLaunchPolicy.isCenterDrop(154,0,52,52,360,800,72))
        verify("off-center interior drop only moves ball", !ScreenOcrLaunchPolicy.isCenterDrop(154,200,52,52,360,800,72))
        verify("opposite corner does not start screen lookup", !ScreenOcrLaunchPolicy.isCenterDrop(308,748,52,52,360,800,72))
        val session=LookupSessionCoordinator()
        val owner=Any()
        fun begin()=session.begin(owner,LookupMode.OCR,LookupReturnTarget(true,null)) {}
        val first=begin()!!
        verify("capture rejects concurrent launch",begin()==null)
        verify("capture rejects missing request",!session.finish(null) && session.snapshot?.id==first)
        verify("capture rejects foreign result",!session.finish("stale") && session.snapshot?.id==first)
        verify("capture accepts matching result once",session.finish(first) && !session.finish(first))
        val cancelled=begin()!!
        session.detach(owner)
        val current=begin()!!
        verify("cancelled capture cannot restore newer window",!session.finish(cancelled) && session.snapshot?.id==current)
        verify("new capture still completes",session.finish(current) && session.snapshot==null)
        val box = RectF(100f,200f,300f,400f)
        verify("center moves", OcrSelectionGeometry.hit(box,200f,300f,14f)==OcrSelectionGeometry.MOVE)
        verify("top left resizes", OcrSelectionGeometry.hit(box,100f,200f,14f)==3)
        verify("bottom right resizes", OcrSelectionGeometry.hit(box,300f,400f,14f)==12)
        verify("outside draws", OcrSelectionGeometry.hit(box,500f,700f,14f)==OcrSelectionGeometry.NEW)
        val moved=OcrSelectionGeometry.adjust(box,16,-999f,999f,600f,900f,8f)
        verify("moving keeps dimensions and clamps", moved==RectF(0f,700f,200f,900f))
        val resized=OcrSelectionGeometry.adjust(box,3,999f,999f,600f,900f,8f)
        verify("resize minimum", resized.width()==8f && resized.height()==8f)
        verify("scaled source crop has exact padded bounds",
            OcrSelectionGeometry.cropBounds(RectF(120f,200f,340f,480f),720,1200,360,600)==Rect(52,92,178,248))
        verify("source crop clamps screen corner",
            OcrSelectionGeometry.cropBounds(RectF(0f,0f,8f,8f),720,1200,360,600)==Rect(0,0,6,6))
        verify("small box picks nearest corner instead of always top left",
            OcrSelectionGeometry.hit(RectF(100f,200f,108f,208f),108f,208f,14f)==12)
        for (point in listOf(PointF(20f,40f),PointF(340f,40f),PointF(20f,580f),PointF(340f,580f))) {
            val safe=RectF(12f,24f,348f,628f)
            val toolbar=RectF(0f,640f,360f,800f)
            val lens=OcrSelectionGeometry.magnifierBounds(safe,point.x,point.y,112f,32f,toolbar,
                RectF(point.x-1,point.y-1,point.x+1,point.y+1))
            verify("lens stays in safe screen at $point",safe.contains(lens) && !RectF.intersects(lens,toolbar))
            verify("lens does not cover adjusted point at $point",!lens.contains(point.x,point.y))
        }
        val safe=RectF(12f,24f,348f,780f)
        val toolbar=RectF(0f,640f,360f,800f)
        val firstLens=OcrSelectionGeometry.magnifierBounds(safe,140f,250f,112f,32f,toolbar,RectF(100f,200f,180f,300f))
        val relocated=OcrSelectionGeometry.magnifierBounds(safe,firstLens.centerX(),firstLens.centerY(),112f,32f,toolbar,firstLens)
        verify("overlapping selection moves persistent lens to free space",
            relocated!=firstLens && !RectF.intersects(relocated,firstLens) && !RectF.intersects(relocated,toolbar))
    }
    private fun allButtons(view: View): List<Button> =
        (if(view is Button) listOf(view) else emptyList()) +
            (if(view is ViewGroup) (0 until view.childCount).flatMap { allButtons(view.getChildAt(it)) } else emptyList())
    private fun textSelection() {
        getSharedPreferences(ScreenOcrConfiguration.PREFERENCES,MODE_PRIVATE).edit()
            .putString("appearance",JSONObject().put("fontScale",1.25).toString()).commit()
        val bitmap=Bitmap.createBitmap(200,200,Bitmap.Config.ARGB_8888)
        var selected=""
        val view=ScreenOcrSelectionView(this,bitmap,{it.recycle()},{selected=it},{})
        view.showCharacters(listOf("人人"))
        val expectedSize=32.5f*resources.displayMetrics.density
        val whole=allButtons(view).first {it.text=="人人"}
        verify("OCR text size follows floating font scale",kotlin.math.abs(whole.textSize-expectedSize)<.1f)
        whole.performClick()
        verify("whole recognized word queries intact",selected=="人人")
        val toggles=allButtons(view).filterIsInstance<ToggleButton>()
        verify("repeated characters have independent selection positions",toggles.size==2)
        toggles.forEach {it.performClick()}
        allButtons(view).first {it.text.startsWith("查询所选")}.performClick()
        verify("multi selection preserves repeats and reading order",selected=="人人")
        toggles[0].performClick()
        allButtons(view).first {it.text.startsWith("查询所选")}.performClick()
        verify("selection can query only one of repeated glyphs",selected=="人")
        verify("glyph chips follow floating font scale",toggles.all {kotlin.math.abs(it.textSize-expectedSize)<.1f})
        val enlargedContext=createConfigurationContext(android.content.res.Configuration(resources.configuration)
            .apply {fontScale=1.8f})
        val enlarged=ScreenOcrSelectionView(enlargedContext,bitmap,{it.recycle()},{},{})
        enlarged.showCharacters(listOf("汉"))
        verify("system font scale does not double floating font size",
            kotlin.math.abs(allButtons(enlarged).first {it.text=="汉"}.textSize-
                32.5f*enlargedContext.resources.displayMetrics.density)<.1f)
        view.showCharacters(listOf("一".repeat(17)))
        val many=allButtons(view).filterIsInstance<ToggleButton>()
        many.forEach {it.performClick()}
        verify("query selection never exceeds existing sixteen character limit",many.count {it.isChecked}==16)
        view.measure(View.MeasureSpec.makeMeasureSpec(720,View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1200,View.MeasureSpec.EXACTLY))
        view.layout(0,0,720,1200)
        val selectedButton=allButtons(view).first {it.text.startsWith("查询所选")}
        verify("long glyph row does not stretch query button off screen",
            selectedButton.width in 1..view.width)
        val scroller=many[0].parent.parent as View
        verify("long glyph row scrolls inside screen width",scroller.width in 1..view.width)
        verify("query selected remains visible for a long recognition result",
            selectedButton.getGlobalVisibleRect(Rect()))
        val toolbarRect=Rect().also {view.getChildAt(0).getHitRect(it)}
        verify("large text leaves room for the recognition frame",toolbarRect.height()<view.height*.7f)
        verify("large text toolbar does not hide magnifier",
            !RectF.intersects(RectF(toolbarRect),view.magnifierBounds()))
        val frame=Bitmap.createBitmap(720,1200,Bitmap.Config.ARGB_8888)
        view.draw(Canvas(frame))
        File(root,"text-selection-font-125.png").outputStream()
            .use {frame.compress(Bitmap.CompressFormat.PNG,100,it)}
        frame.recycle()
        bitmap.recycle()
    }

    private fun textRuntime() {
        data class Sample(val lines:List<String>,val font:Typeface,val size:Float,val dark:Boolean=false)
        val samples=listOf(
            Sample(listOf("漢"),Typeface.DEFAULT,56f),
            Sample(listOf("中国"),Typeface.DEFAULT,56f),
            Sample(listOf("人人"),Typeface.DEFAULT,56f),
            Sample(listOf("明明"),Typeface.SERIF,56f),
            Sample(listOf("文化"),Typeface.MONOSPACE,48f),
            Sample(listOf("汉字"),Typeface.DEFAULT,40f,true),
            Sample(listOf("繁體字"),Typeface.SERIF,64f),
            Sample(listOf("中华人民共和国"),Typeface.DEFAULT,56f),
            Sample(listOf("三"),Typeface.DEFAULT,56f),
            Sample(listOf("川"),Typeface.DEFAULT,56f),
            Sample(listOf("一二三"),Typeface.DEFAULT,56f),
            Sample(listOf("学习","中文"),Typeface.DEFAULT,56f),
            Sample(listOf("人人","明明"),Typeface.SERIF,56f))
        val results=JSONArray()
        val started=SystemClock.elapsedRealtimeNanos()
        ScreenOcrRuntime.warmUp(this) {error ->
            if(error!=null) {failure(IllegalStateException(error));return@warmUp}
            val warmMs=(SystemClock.elapsedRealtimeNanos()-started)/1e6
            fun next(index:Int) {
                if(index==samples.size) {
                    File(root,"text.done.json").writeText(JSONObject().put("checks",checks)
                        .put("warmupIncludingInstallMs",warmMs).put("samples",results)
                        .put("device",Build.FINGERPRINT).toString(2))
                    ScreenOcrRuntime.release();return
                }
                val sample=samples[index]
                val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface=sample.font;textSize=sample.size;color=if(sample.dark) Color.WHITE else Color.BLACK
                }
                val width=(sample.lines.maxOf {paint.measureText(it)}+32).toInt()
                val pitch=(sample.size*1.6f).toInt()
                val bitmap=Bitmap.createBitmap(width,pitch*sample.lines.size+16,Bitmap.Config.ARGB_8888)
                Canvas(bitmap).apply {
                    drawColor(if(sample.dark) Color.BLACK else Color.WHITE)
                    sample.lines.forEachIndexed {line,text->drawText(text,16f,sample.size+line*pitch,paint)}
                }
                val backup=bitmap.copy(Bitmap.Config.ARGB_8888,false)
                val expected=sample.lines.joinToString("")
                ScreenOcrRuntime.recognize(this,bitmap) {result ->
                    try {
                        val top=result.candidates.firstOrNull()?.value
                        val hit=result.candidates.any {it.value==expected}
                        val row=JSONObject().put("expected",expected).put("first",top)
                            .put("candidateHit",hit).put("automaticQuery",result.automaticQuery)
                            .put("incorrectAutomaticQuery",result.automaticQuery!=null && result.automaticQuery!=expected)
                            .put("elapsedMs",result.elapsedMs).put("over300Ms",result.elapsedMs>300)
                            .put("error",result.error)
                            .put("candidates",JSONArray(result.candidates.map {it.value}))
                        results.put(row)
                        if(top!=expected) File(root,"text-failed-$index.png").outputStream()
                            .use {backup.compress(Bitmap.CompressFormat.PNG,100,it)}
                        backup.recycle()
                        next(index+1)
                    } catch(error:Throwable) {backup.recycle();failure(error)}
                }
            }
            next(0)
        }
    }
    private fun magnifierPixels() {
        val cases=listOf(
            floatArrayOf(126f,270f,146f,310f),
            floatArrayOf(190f,206f,220f,226f),
            floatArrayOf(334f,410f,354f,440f),
            floatArrayOf(260f,474f,290f,494f))
        val expectedSources=listOf(Rect(62,92,178,248),Rect(52,102,178,248),
            Rect(51,91,189,249),Rect(52,92,178,258))
        getSharedPreferences(ScreenOcrConfiguration.PREFERENCES,MODE_PRIVATE).edit()
            .putString("appearance",JSONObject().put("ocrMagnifierEnabled",true).toString()).commit()
        cases.forEachIndexed { index, p ->
            // Half-resolution screenshot in a full-size view exercises the
            // actual bitmap transform, not just the geometry helper.
            val bitmap=Bitmap.createBitmap(360,600,Bitmap.Config.ARGB_8888)
            bitmap.eraseColor(Color.WHITE)
            var confirmed: Bitmap?=null
            val view=ScreenOcrSelectionView(this,bitmap,{confirmed=it},{},{},Rect(120,200,340,480))
            view.measure(View.MeasureSpec.makeMeasureSpec(720,View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(1200,View.MeasureSpec.EXACTLY))
            view.layout(0,0,720,1200)
            Canvas(bitmap).drawRect(111f,166f,119f,174f,Paint().apply {color=Color.BLUE})
            val entryFrame=Bitmap.createBitmap(720,1200,Bitmap.Config.ARGB_8888)
            view.draw(Canvas(entryFrame))
            val entryLens=view.magnifierBounds()
            verify("persistent lens visible on entry $index",
                entryFrame.getPixel(entryLens.centerX().toInt(),entryLens.centerY().toInt())==Color.BLUE)
            verify("persistent lens avoids full selection $index",
                !RectF.intersects(entryLens,RectF(120f,200f,340f,480f)))
            entryFrame.recycle()
            fun event(action:Int,x:Float,y:Float) {
                val now=SystemClock.uptimeMillis()
                MotionEvent.obtain(now,now,action,x,y,0).also {view.onTouchEvent(it);it.recycle()}
            }
            event(MotionEvent.ACTION_DOWN,p[0],p[1])
            event(MotionEvent.ACTION_MOVE,p[2],p[3])
            val source=expectedSources[index]
            Canvas(bitmap).drawRect(source.exactCenterX()-4,source.exactCenterY()-4,
                source.exactCenterX()+4,source.exactCenterY()+4,Paint().apply {color=Color.GREEN})
            val frame=Bitmap.createBitmap(720,1200,Bitmap.Config.ARGB_8888)
            view.draw(Canvas(frame))
            val lens=view.magnifierBounds()
            val actual=frame.getPixel(lens.centerX().toInt(),lens.centerY().toInt())
            if(actual!=Color.GREEN) File(root,"magnifier-edge-failed-$index.png").outputStream()
                .use {frame.compress(Bitmap.CompressFormat.PNG,100,it)}
            verify("edge $index preview shows selected region in scaled screenshot",actual==Color.GREEN)
            verify("edge $index resizing does not move lens",lens==entryLens)
            verify("edge $index preview source matches expected crop",view.magnifierSource()==source)
            event(MotionEvent.ACTION_UP,p[2],p[3])
            verify("edge $index release keeps lens fixed",view.magnifierBounds()==lens)
            allButtons(view).first {it.text=="确认"}.performClick()
            val output=confirmed!!
            verify("edge $index actual OCR bitmap matches preview bounds",
                output.width==source.width() && output.height==source.height() &&
                    output.getPixel(output.width/2,output.height/2)==Color.GREEN)
            output.recycle();frame.recycle();bitmap.recycle()
        }
    }

    private fun magnifierStability() {
        val bitmap=Bitmap.createBitmap(360,600,Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.WHITE)
        val view=ScreenOcrSelectionView(this,bitmap,{it.recycle()},{},{},Rect(120,200,340,480))
        view.measure(View.MeasureSpec.makeMeasureSpec(720,View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1200,View.MeasureSpec.EXACTLY))
        view.layout(0,0,720,1200)
        fun event(action:Int,x:Float,y:Float) {
            val now=SystemClock.uptimeMillis()
            MotionEvent.obtain(now,now,action,x,y,0).also {view.onTouchEvent(it);it.recycle()}
        }
        val initial=RectF(view.magnifierBounds())
        event(MotionEvent.ACTION_DOWN,230f,340f)
        val travel=initial.centerX()-230f
        event(MotionEvent.ACTION_MOVE,230f+travel,340f)
        val selected=RectF(120f+travel,200f,340f+travel,480f)
        verify("overlap fixture actually touches original lens",RectF.intersects(initial,selected))
        val relocated=RectF(view.magnifierBounds())
        verify("overlap relocates lens outside entire selection",
            relocated!=initial && !RectF.intersects(relocated,selected))
        for(step in 1..12) {
            event(MotionEvent.ACTION_MOVE,230f+travel-step,340f+step)
            verify("continuous movement keeps relocated lens stable $step",view.magnifierBounds()==relocated)
        }
        event(MotionEvent.ACTION_UP,230f+travel-12,352f)
        verify("release does not snap lens back",view.magnifierBounds()==relocated)
        bitmap.recycle()
    }
    private fun picker(magnifier: Boolean, done: () -> Unit) {
        getSharedPreferences(ScreenOcrConfiguration.PREFERENCES,MODE_PRIVATE).edit()
            .putString("appearance",JSONObject().put("ocrMagnifierEnabled",magnifier).toString()).commit()
        val metrics=resources.displayMetrics
        val bitmap=Bitmap.createBitmap(metrics.widthPixels,metrics.heightPixels,Bitmap.Config.ARGB_8888)
        Canvas(bitmap).apply { drawColor(Color.WHITE); drawText("漢",150f,500f,
            Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize=130f; color=Color.BLACK }) }
        image?.recycle(); image=bitmap
        val view=ScreenOcrSelectionView(this,bitmap,onCrop={ crops++; crop=it },
            onCharacter={query=it},onCancel={cancelled++},initialSelection=Rect(130,350,320,540))
        setContentView(view)
        view.post {
            try {
                val initialCrops=crops
                fun event(action:Int,x:Float,y:Float) {
                    val now=SystemClock.uptimeMillis()
                    MotionEvent.obtain(now,now,action,x,y,0).also { view.onTouchEvent(it); it.recycle() }
                }
                // An off-center corner grab must still preview the actual crop.
                event(MotionEvent.ACTION_DOWN,332f,552f)
                event(MotionEvent.ACTION_MOVE,382f,602f)
                val source=view.magnifierSource()
                val sampleX=source.exactCenterX()
                val sampleY=source.exactCenterY()
                Canvas(bitmap).drawRect(sampleX-3,sampleY-3,sampleX+3,sampleY+3,
                    Paint().apply {color=Color.GREEN})
                val frame=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                view.draw(Canvas(frame))
                if(magnifier) {
                    val lens=view.magnifierBounds()
                    verify("magnifier shows actual OCR crop",
                        frame.getPixel(lens.centerX().toInt(),lens.centerY().toInt())==Color.GREEN)
                }
                File(root,"picker-magnifier-$magnifier.png").outputStream().use {frame.compress(Bitmap.CompressFormat.PNG,100,it)}
                frame.recycle()
                event(MotionEvent.ACTION_UP,382f,602f)
                if(magnifier) {
                    val released=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                    view.draw(Canvas(released))
                    val lens=view.magnifierBounds()
                    verify("magnifier remains visible after release",
                        released.getPixel(lens.centerX().toInt(),lens.centerY().toInt())==Color.GREEN)
                    released.recycle()
                }
                verify("release waits for confirmation $magnifier",crops==initialCrops)
                allButtons(view).first {it.text=="确认"}.performClick()
                verify("explicit confirm submits once $magnifier",crops==initialCrops+1)
                // The crop must come from the original screenshot, not the tinted frame or its controls.
                verify("crop excludes selection border $magnifier",crop!!.getPixel(0,0)==Color.WHITE)
                crop!!.recycle(); crop=null
                view.showCharacters(listOf("漢","汉"))
                allButtons(view).first {it.text=="漢"}.performClick()
                verify("uncertain candidate requires explicit choice $magnifier",query=="漢")
                val before=cancelled
                allButtons(view).first {it.text=="取消"}.performClick()
                verify("cancel is delivered $magnifier",cancelled==before+1)
                done()
            } catch(error:Throwable) {failure(error)}
        }
    }
    private fun sample():Bitmap=Bitmap.createBitmap(120,120,Bitmap.Config.ARGB_8888).also {
        Canvas(it).apply {drawColor(Color.WHITE);drawText("漢",8f,95f,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {textSize=96f;color=Color.BLACK})}
    }
    private fun runtime() {
        val start=SystemClock.elapsedRealtimeNanos()
        val nativeBefore=Debug.getNativeHeapAllocatedSize()
        var warmed=0
        ScreenOcrRuntime.warmUp(this) { error ->
            if(error!=null) {failure(IllegalStateException(error));return@warmUp}
            warmed++
        }
        ScreenOcrRuntime.warmUp(this) { error ->
            try {
                verify("coalesced warmup completes",error==null && warmed==1)
                val warmMs=(SystemClock.elapsedRealtimeNanos()-start)/1e6
                ScreenOcrRuntime.recognize(this,sample()) { result ->
                    try {
                        verify("bundled offline model query",result.error==null && result.candidates.firstOrNull()?.value=="漢")
                        val latency=result.elapsedMs
                        val nativeActive=Debug.getNativeHeapAllocatedSize()
                        val pending=sample()
                        ScreenOcrRuntime.recognize(this,pending) { cancelledResult ->
                            try {
                                verify("release blocks stale automatic query",cancelledResult.automaticQuery==null && cancelledResult.error!=null)
                                main.postDelayed({
                                  try {
                                    val nativeAfter=Debug.getNativeHeapAllocatedSize()
                                    verify("release frees native model buffers",nativeAfter<nativeActive-20_000_000)
                                    File(root,"integration.done.json").writeText(JSONObject()
                                    .put("checks",checks).put("warmupIncludingInstallMs",warmMs)
                                    .put("firstRecognitionMs",latency)
                                    .put("nativeBeforeBytes",nativeBefore).put("nativeActiveBytes",nativeActive)
                                    .put("nativeAfterReleaseBytes",nativeAfter)
                                    .put("totalMs",(SystemClock.elapsedRealtimeNanos()-started)/1e6)
                                    .put("device",Build.FINGERPRINT).toString(2))
                                  } catch(error:Throwable) {failure(error)}
                                },750)
                            } catch(error:Throwable) {failure(error)}
                        }
                        ScreenOcrRuntime.release()
                    } catch(error:Throwable) {failure(error)}
                }
            } catch(error:Throwable) {failure(error)}
        }
    }
    override fun onDestroy() {
        ScreenOcrRuntime.release()
        image?.recycle(); crop?.recycle()
        super.onDestroy()
    }
}
