package com.duyingg.fiveflavordictionary

import android.graphics.*
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

/** Pixel preprocessing shared by production OCR and its independent benchmark. */
internal object OcrImagePreprocessor {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { task ->
        Thread({ android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND); task.run() },
            "dictionary-ocr-image").apply { isDaemon = true }
    }
    /** The caller owns source; a returned bitmap is always independent. */
    fun prepare(source: Bitmap, enhanced: Boolean, repeat: Boolean = false, result: (Bitmap?) -> Unit) {
        worker.execute {
            val prepared = try { prepareImage(source, enhanced, repeat) }
                catch (_: RuntimeException) { null }
            main.post { result(prepared) }
        }
    }

    fun prepareLines(source: Bitmap, result: (List<Bitmap>?) -> Unit) {
        worker.execute {
            val lines = try { splitLines(prepareImage(source,true,false)) }
                catch (_: RuntimeException) { null }
            main.post { result(lines) }
        }
    }

    private fun splitLines(bitmap: Bitmap): List<Bitmap> {
        val width=bitmap.width; val height=bitmap.height
        val pixels=IntArray(width*height)
        bitmap.getPixels(pixels,0,width,0,0,width,height)
        val rows=IntArray(height)
        for (i in pixels.indices) if (Color.red(pixels[i])<190) rows[i/width]++
        val firstInk=rows.indexOfFirst {it>0}
        val lastInk=rows.indexOfLast {it>0}
        if(firstInk<0 || (firstInk..lastInk).all {rows[it]>0}) return listOf(bitmap)
        // Component dimensions estimate glyph height even for disconnected
        // strokes such as 三. A fixed row gap would split those into fake lines.
        val queue=IntArray(pixels.size)
        val dimensions=ArrayList<Int>()
        for (seed in pixels.indices) {
            if (Color.red(pixels[seed])>=190) continue
            var head=0; var tail=1; queue[0]=seed; pixels[seed]=Color.WHITE
            var left=seed%width; var right=left; var top=seed/width; var bottom=top
            while(head<tail) {
                val p=queue[head++]; val x=p%width; val y=p/width
                left=min(left,x);right=max(right,x);top=min(top,y);bottom=max(bottom,y)
                for (ny in max(0,y-1)..min(height-1,y+1))
                    for (nx in max(0,x-1)..min(width-1,x+1)) {
                        val n=ny*width+nx
                        if (Color.red(pixels[n])<190) {pixels[n]=Color.WHITE;queue[tail++]=n}
                    }
            }
            if (tail>=4) dimensions.add(max(right-left+1,bottom-top+1))
        }
        if (dimensions.isEmpty()) return listOf(bitmap)
        val largest=dimensions.maxOrNull()!!
        val substantial=dimensions.filter {it>=largest*.35f}.sorted()
        val gap=max(3,max(largest*.45f,substantial[substantial.size/2]*.55f).toInt())
        val bands=ArrayList<IntRange>()
        var start=-1;var end=-1
        for(y in rows.indices) if(rows[y]>0) {
            if(start<0) start=y
            else if(y-end-1>gap) {bands.add(start..end);start=y}
            end=y
        }
        if(start>=0) bands.add(start..end)
        if(bands.size<=1) return listOf(bitmap)
        val lines=ArrayList<Bitmap>()
        try {
            bands.forEach {band ->
                val top=max(0,band.first-2);val bottom=min(height,band.last+3)
                lines.add(Bitmap.createBitmap(bitmap,0,top,width,bottom-top))
            }
            return lines
        } catch(error:RuntimeException) { lines.forEach {it.recycle()};throw error }
        finally { bitmap.recycle() }
    }

    private fun prepareImage(source: Bitmap, enhanced: Boolean, repeat: Boolean): Bitmap {
        // Preserve native glyph detail. Enlarge only genuinely tiny selections.
        val shortSide = min(source.width, source.height)
        val longSide = max(source.width, source.height)
        val scale = (48f / shortSide).coerceIn(1f, 3f).coerceAtMost(1280f / longSide)
        val width = max(1, (source.width * scale).toInt())
        val height = max(1, (source.height * scale).toInt())
        val margin = max(6, (min(width, height) * .14f).toInt()).coerceAtMost(24)
        val border = backgroundColor(source)
        val output = Bitmap.createBitmap(width + margin * 2, height + margin * 2, Bitmap.Config.ARGB_8888)
        Canvas(output).apply {
            drawColor(border)
            drawBitmap(source, null, Rect(margin, margin, margin + width, margin + height),
                Paint(Paint.FILTER_BITMAP_FLAG))
        }
        if (enhanced) enhanceContrast(output, border)
        if (!repeat || source.width > source.height * 1.6f || source.height > source.width * 1.8f) return output
        // Evaluate a short repeated line for detectors trained primarily on text lines.
        // The source glyph stays unchanged; this is not model training.
        val repeated = Bitmap.createBitmap(output.width * 3, output.height, Bitmap.Config.ARGB_8888)
        Canvas(repeated).apply { for (index in 0..2) drawBitmap(output, (index * output.width).toFloat(), 0f, null) }
        output.recycle()
        return repeated
    }

    private fun enhanceContrast(output: Bitmap, border: Int) {
        // Contrast stretch keeps antialiasing and thin strokes; no hard threshold.
        val pixels = IntArray(output.width * output.height)
        output.getPixels(pixels, 0, output.width, 0, 0, output.width, output.height)
        val histogram = IntArray(256)
        for (index in pixels.indices) {
            val value = luma(pixels[index])
            pixels[index] = value
            histogram[value]++
        }
        val tail = max(1, pixels.size / 100)
        var low = 0; var count = 0
        while (low < 255 && count + histogram[low] < tail) { count += histogram[low]; low++ }
        var high = 255; count = 0
        while (high > low && count + histogram[high] < tail) { count += histogram[high]; high-- }
        val span = max(24, high - low)
        val invert = luma(border) < (low + high) / 2
        for (index in pixels.indices) {
            var value = ((pixels[index] - low) * 255 / span).coerceIn(0, 255)
            if (invert) value = 255 - value
            pixels[index] = Color.rgb(value, value, value)
        }
        output.setPixels(pixels, 0, output.width, 0, 0, output.width, output.height)
    }

    private fun luma(color: Int) =
        (Color.red(color) * 77 + Color.green(color) * 150 + Color.blue(color) * 29) shr 8

    private fun backgroundColor(bitmap: Bitmap): Int {
        // Median of edge samples avoids letting one character stroke set padding color.
        val values = ArrayList<Int>(32)
        for (step in 0..7) {
            val x = step * (bitmap.width - 1) / 7
            val y = step * (bitmap.height - 1) / 7
            values.add(bitmap.getPixel(x, 0)); values.add(bitmap.getPixel(x, bitmap.height - 1))
            values.add(bitmap.getPixel(0, y)); values.add(bitmap.getPixel(bitmap.width - 1, y))
        }
        return values.sortedBy(::luma)[values.size / 2]
    }

}
