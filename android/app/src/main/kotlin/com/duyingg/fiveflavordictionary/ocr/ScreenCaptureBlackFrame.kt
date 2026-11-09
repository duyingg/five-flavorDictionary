package com.duyingg.fiveflavordictionary

import android.graphics.Bitmap
import android.graphics.Rect

/** Pixel evidence only: a legitimate all-black page is indistinguishable from redaction. */
internal object ScreenCaptureBlackFrame {
    fun isBlack(bitmap:Bitmap,content:Rect):Boolean {
        val area=Rect(content)
        if(!area.intersect(0,0,bitmap.width,bitmap.height) || area.isEmpty) return false
        fun black(color:Int)=((color shr 16) and 255)<=3 &&
            ((color shr 8) and 255)<=3 && (color and 255)<=3
        // Most real pages are rejected here; only black candidates need a full scan.
        for(row in 0..31) for(column in 0..31) {
            val x=area.left+(area.width()-1)*column/31
            val y=area.top+(area.height()-1)*row/31
            if(!black(bitmap.getPixel(x,y))) return false
        }
        val pixels=IntArray(area.width())
        for(y in area.top until area.bottom) {
            bitmap.getPixels(pixels,0,pixels.size,area.left,y,pixels.size,1)
            if(pixels.any { !black(it) }) return false
        }
        return true
    }
}
