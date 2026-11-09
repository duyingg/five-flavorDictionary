package com.duyingg.fiveflavordictionary

/** Exhaustive path enumeration is independent of the decoder's dynamic program. */
internal object SingleGlyphCtcOracle {
    fun verify() {
        val alphabet = listOf("", "甲", "乙")
        val workspace = SingleGlyphCtcDecoder.Workspace()
        for (steps in (1..5) + (5 downTo 1)) {
            val matrix = FloatArray(steps * 3) { i ->
                val rows = arrayOf(floatArrayOf(.2f, .7f, .1f), floatArrayOf(.6f, .1f, .3f),
                    floatArrayOf(.1f, .4f, .5f))
                rows[(i / 3) % 3][i % 3]
            }
            val expected = DoubleArray(3)
            fun enumerate(t: Int, path: List<Int>, probability: Double) {
                if (t < steps) {
                    for (label in 0..2) enumerate(t + 1, path + label, probability * matrix[t * 3 + label])
                    return
                }
                val collapsed = path.filterIndexed { i, label -> label != 0 && (i == 0 || path[i - 1] != label) }
                if (collapsed.size == 1) expected[collapsed[0]] += probability
            }
            enumerate(0, emptyList(), 1.0)
            val actual = SingleGlyphCtcDecoder.decode(matrix, steps, alphabet, workspace).associate { it.index to it.probability }
            for (label in 1..2) check(kotlin.math.abs((actual[label] ?: 0f) - expected[label]) < 1e-6) {
                "Single-label CTC oracle mismatch at $steps steps, label $label"
            }
        }
    }
}
