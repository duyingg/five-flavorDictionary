package com.duyingg.fiveflavordictionary

/** Sum CTC paths whose collapsed output is exactly one label: blank* label+ blank*. */
internal object SingleGlyphCtcDecoder {
    data class Label(val index: Int, val probability: Float)
    class Workspace {
        var active = DoubleArray(0)
            private set
        var ended = DoubleArray(0)
            private set
        fun reset(classes: Int) {
            if (active.size != classes) {
                active = DoubleArray(classes)
                ended = DoubleArray(classes)
            } else {
                active.fill(0.0)
                ended.fill(0.0)
            }
        }
    }

    fun decode(scores: FloatArray, steps: Int, characters: List<String>, workspace: Workspace = Workspace()): List<Label> {
        val classes = characters.size
        require(scores.size == steps * classes)
        workspace.reset(classes)
        val active = workspace.active
        val ended = workspace.ended
        var prefixBlank = 1.0
        for (step in 0 until steps) {
            val offset = step * classes
            val blank = scores[offset].toDouble()
            for (label in 1 until classes) {
                val before = active[label]
                ended[label] = (ended[label] + before) * blank
                active[label] = (before + prefixBlank) * scores[offset + label]
            }
            prefixBlank *= blank
        }
        val best = mutableListOf<Label>()
        for (label in 1 until classes) {
            val value = characters[label]
            if (value.isEmpty() || value.codePointCount(0, value.length) != 1 ||
                Character.UnicodeScript.of(value.codePointAt(0)) != Character.UnicodeScript.HAN) continue
            val probability = (active[label] + ended[label]).toFloat()
            if (probability <= 0f || !probability.isFinite()) continue
            val position = best.indexOfFirst { probability > it.probability }
            if (position >= 0) best.add(position, Label(label, probability))
            else if (best.size < 3) best.add(Label(label, probability))
            if (best.size > 3) best.removeAt(3)
        }
        return best
    }
}
