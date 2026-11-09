package com.duyingg.fiveflavordictionary

/** Screen lookup starts only inside a bounded zone around the screen center. */
internal object ScreenOcrLaunchPolicy {
    fun isCenterDrop(left:Int, top:Int, ballWidth:Int, ballHeight:Int,
        availableWidth:Int, availableHeight:Int, radius:Int):Boolean {
        if(availableWidth<=0 || availableHeight<=0) return false
        val dx=kotlin.math.abs(left+ballWidth/2f-availableWidth/2f)
        val dy=kotlin.math.abs(top+ballHeight/2f-availableHeight/2f)
        return dx<=minOf(radius.toFloat(),availableWidth*.2f) &&
            dy<=minOf(radius.toFloat(),availableHeight*.2f)
    }
}
