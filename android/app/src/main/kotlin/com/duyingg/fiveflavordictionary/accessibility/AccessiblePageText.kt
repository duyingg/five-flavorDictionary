package com.duyingg.fiveflavordictionary

import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.accessibility.AccessibilityNodeInfo
import java.util.ArrayDeque

internal data class AccessibleGlyph(val value: String, val bounds: RectF)
internal data class AccessiblePageText(val packageName: String, val windowId: Int,
    val glyphs: List<AccessibleGlyph>, val fallback: List<String>, val limited: Boolean)

/** Reads provider-supplied character rectangles only. Never guesses glyph geometry. */
internal object AccessiblePageTextReader {
    fun isLookupHan(code:Int):Boolean = code in 0x3400..0x4DBF || code in 0x4E00..0x9FFF ||
        code in 0xF900..0xFAFF || code in 0x20000..0x2EE5F || code in 0x2F800..0x2FA1F ||
        code in 0x30000..0x323AF
    @Suppress("DEPRECATION")
    fun read(root: AccessibilityNodeInfo, screen: Rect, cancelled: () -> Boolean): AccessiblePageText {
        val owner=root.packageName?.toString().orEmpty()
        val windowId=root.windowId
        val glyphs=ArrayList<AccessibleGlyph>()
        val fallback=LinkedHashSet<String>()
        val seen=HashSet<String>()
        val sourceText=HashMap<RectF,String>()
        val nodes=ArrayDeque<AccessibilityNodeInfo>()
        nodes.add(root)
        val deadline=SystemClock.uptimeMillis()+1800
        var visited=0
        var limited=false
        try {
            while(nodes.isNotEmpty()) {
                if(cancelled() || SystemClock.uptimeMillis()>deadline || visited++>=1200 || glyphs.size>=1200) {
                    limited=true;break
                }
                val node=nodes.removeFirst()
                try {
                    if(!node.isVisibleToUser || node.isPassword) continue
                    val bounds=Rect().also {node.getBoundsInScreen(it)}
                    if(!Rect.intersects(bounds,screen)) continue
                    val nodeText=node.text?.toString().orEmpty()
                    val text=nodeText.ifBlank {node.contentDescription?.toString().orEmpty()}
                    if(text.isNotBlank()) {
                        var length=minOf(text.length,2048)
                        if(length<text.length && Character.isHighSurrogate(text[length-1])) length--
                        if(length<text.length) limited=true
                        val sourceSnippet=text.take(length)
                        var start=0
                        while(start<length) {
                            if(cancelled() || SystemClock.uptimeMillis()>deadline || glyphs.size>=1200) {limited=true;break}
                            var end=minOf(length,start+100)
                            if(end<length && Character.isHighSurrogate(text[end-1])) end--
                            val key=AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY
                            val exact=nodeText.isNotBlank() && Build.VERSION.SDK_INT>=26 && node.availableExtraData.contains(key) &&
                                node.refreshWithExtraData(key,Bundle().apply {
                                    putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX,start)
                                    putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH,end-start)
                                })
                            check(!exact || node.text?.toString()==nodeText) {"Page text changed during extraction"}
                            check(!node.isPassword) {"Field became protected during extraction"}
                            val locations=if(exact) node.extras.getParcelableArray(key) else null
                            var offset=start
                            while(offset<end) {
                                val code=text.codePointAt(offset)
                                val units=Character.charCount(code)
                                if(isLookupHan(code)) {
                                    val value=String(Character.toChars(code))
                                    val box=(locations?.getOrNull(offset-start) as? RectF)?.let(::RectF)
                                    if(box!=null && box.width()>0 && box.height()>0 &&
                                        box.intersect(RectF(bounds)) && box.intersect(RectF(screen))) {
                                        val identity="$value:${box.left}:${box.top}:${box.right}:${box.bottom}"
                                        if(seen.add(identity)) {
                                            glyphs.add(AccessibleGlyph(value,box))
                                            sourceText[box]=sourceSnippet
                                        }
                                    }
                                }
                                offset+=units
                            }
                            if(locations==null) {
                                if(fallback.sumOf {it.length}<2048) fallback.add(text.substring(start,end))
                                else limited=true
                            }
                            start=end
                        }
                    }
                    val capacity=(1200-visited-nodes.size).coerceAtLeast(0)
                    val childCount=node.childCount
                    if(childCount>capacity) limited=true
                    for(index in 0 until minOf(childCount,capacity)) {
                        if(cancelled() || SystemClock.uptimeMillis()>deadline) {limited=true;break}
                        node.getChild(index)?.let(nodes::addLast)
                    }
                } finally {node.recycle()}
            }
        } finally {while(nodes.isNotEmpty()) nodes.removeFirst().recycle()}
        val ambiguous=glyphs.groupBy {it.bounds}.filterValues {group ->group.map {it.value}.distinct().size>1}
        for((box,group) in ambiguous) if(fallback.sumOf {it.length}<2048)
            fallback.add(sourceText[box] ?: group.joinToString("") {it.value})
        return AccessiblePageText(owner,windowId,glyphs.filter {it.bounds !in ambiguous},fallback.toList(),limited)
    }
}
