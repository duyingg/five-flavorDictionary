package com.duyingg.fiveflavordictionary

import android.graphics.RectF
import android.graphics.Rect
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.abs

/** View-pixel geometry; screenshot mapping is applied only when submitting the final crop. */
internal object OcrSelectionGeometry {
    const val MOVE = 16
    const val NEW = 32
    const val LEFT = 1
    const val TOP = 2
    const val RIGHT = 4
    const val BOTTOM = 8

    fun hit(rect: RectF, x: Float, y: Float, radius: Float): Int {
        if (rect.isEmpty) return NEW
        var mask = 0
        if (y >= rect.top-radius && y <= rect.bottom+radius) {
            val left = abs(x-rect.left)
            val right = abs(x-rect.right)
            if (minOf(left,right) <= radius) mask = mask or if (left <= right) LEFT else RIGHT
        }
        if (x >= rect.left-radius && x <= rect.right+radius) {
            val top = abs(y-rect.top)
            val bottom = abs(y-rect.bottom)
            if (minOf(top,bottom) <= radius) mask = mask or if (top <= bottom) TOP else BOTTOM
        }
        return if (mask != 0) mask else if (rect.contains(x,y)) MOVE else NEW
    }

    fun magnifierBounds(bounds: RectF, x: Float, y: Float, requestedSize: Float,
        gap: Float, toolbar: RectF, selection: RectF = RectF(), previous: RectF? = null): RectF {
        val size = minOf(requestedSize,bounds.width(),bounds.height()).coerceAtLeast(1f)
        fun at(left: Float, top: Float): RectF {
            val clampedX = left.coerceIn(bounds.left, maxOf(bounds.left,bounds.right-size))
            val clampedY = top.coerceIn(bounds.top, maxOf(bounds.top,bounds.bottom-size))
            return RectF(clampedX,clampedY,clampedX+size,clampedY+size)
        }
        fun overlap(a: RectF, b: RectF): Float =
            maxOf(0f,minOf(a.right,b.right)-maxOf(a.left,b.left)) *
                maxOf(0f,minOf(a.bottom,b.bottom)-maxOf(a.top,b.top))
        val selected = RectF(selection).apply { if (!isEmpty) inset(-gap/4,-gap/4) }
        // A changing touch position must never move the lens. Keep its last
        // position until a real obstacle or screen/layout change invalidates it.
        if (previous != null && bounds.contains(previous) && previous.width()==size &&
            overlap(previous,selected)==0f && overlap(previous,toolbar)==0f) return RectF(previous)
        return listOf(at(bounds.right-size,bounds.top),at(bounds.left,bounds.top),
            at(bounds.right-size,bounds.bottom-size),at(bounds.left,bounds.bottom-size),
            at(x-size/2,selected.top-size), at(x-size/2,selected.bottom),
            at(selected.left-size,y-size/2), at(selected.right,y-size/2))
            .minWith(compareBy<RectF> { if (overlap(it,selected)>0) 1 else 0 }
                .thenBy { overlap(it,toolbar) }
                .thenBy { overlap(it,selected) })
    }

    /** The preview and the recognizer consume this exact source rectangle. */
    fun cropBounds(selection: RectF, viewWidth: Int, viewHeight: Int,
        imageWidth: Int, imageHeight: Int): Rect {
        require(viewWidth>0 && viewHeight>0 && imageWidth>0 && imageHeight>0)
        val sx=imageWidth.toFloat()/viewWidth
        val sy=imageHeight.toFloat()/viewHeight
        val left=floor(selection.left*sx).toInt().coerceIn(0,imageWidth-1)
        val top=floor(selection.top*sy).toInt().coerceIn(0,imageHeight-1)
        val right=ceil(selection.right*sx).toInt().coerceIn(left+1,imageWidth)
        val bottom=ceil(selection.bottom*sy).toInt().coerceIn(top+1,imageHeight)
        val padding=maxOf(2,(minOf(right-left,bottom-top)*.08f).toInt()).coerceAtMost(12)
        return Rect((left-padding).coerceAtLeast(0),(top-padding).coerceAtLeast(0),
            (right+padding).coerceAtMost(imageWidth),(bottom+padding).coerceAtMost(imageHeight))
    }

    fun adjust(original: RectF, mode: Int, dx: Float, dy: Float, width: Float, height: Float, minimum: Float): RectF {
        val result = RectF(original)
        if (mode == MOVE) {
            result.offset(dx.coerceIn(-result.left, width-result.right), dy.coerceIn(-result.top, height-result.bottom))
        } else {
            val minWidth = minimum.coerceAtMost(width)
            val minHeight = minimum.coerceAtMost(height)
            if (mode and LEFT != 0) result.left = (original.left+dx).coerceIn(0f, (original.right-minWidth).coerceAtLeast(0f))
            if (mode and RIGHT != 0) result.right = (original.right+dx).coerceIn((original.left+minWidth).coerceAtMost(width), width)
            if (mode and TOP != 0) result.top = (original.top+dy).coerceIn(0f, (original.bottom-minHeight).coerceAtLeast(0f))
            if (mode and BOTTOM != 0) result.bottom = (original.bottom+dy).coerceIn((original.top+minHeight).coerceAtMost(height), height)
        }
        return result
    }
}
