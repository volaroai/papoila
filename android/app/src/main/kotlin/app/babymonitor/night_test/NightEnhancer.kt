package app.babymonitor.night_test

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Makes a dark picture readable without any light in the room.
 *
 * Brightening alone mostly shows the camera's grain. So first each picture is
 * averaged with the ones before it, wherever nothing moves, which has the
 * effect of a longer exposure. Where something moves the new picture is taken
 * as it is, because a baby who moved must never be shown where it was. Only
 * then are the shadows lifted, and only as far as this room needs: in a lit
 * room this changes next to nothing.
 *
 * Every picture in gives one picture out, made from it. None is ever invented
 * or repeated, so a camera that stops still looks stopped.
 *
 * Plain arithmetic on the picture's three planes, so that it runs in a test.
 * Not safe for use from two threads.
 */
class NightEnhancer(val width: Int, val height: Int) {
    private val chromaWidth = (width + 1) / 2
    private val chromaHeight = (height + 1) / 2

    /** What is remembered, in [ONE]ths of a level: averages need the fractions. */
    private val luma = ShortArray(width * height)
    private val blue = ShortArray(chromaWidth * chromaHeight)
    private val red = ShortArray(chromaWidth * chromaHeight)
    private var empty = true

    private val columns = (width + BLOCK - 1) / BLOCK
    private val rows = (height + BLOCK - 1) / BLOCK
    private val shift = FloatArray(columns * rows)
    private val rough = FloatArray(columns * rows)
    private val level = IntArray(columns * rows)
    private val group = IntArray(columns * rows)
    private val groupOf = IntArray(256)
    private val sorted = FloatArray(columns * rows)
    private val moved = FloatArray(columns * rows)

    /** How much of the new picture each block takes, from 0 to 256. */
    private val fresh = IntArray(columns * rows)
    private val shiftNoise = FloatArray(GROUPS)
    private val roughNoise = FloatArray(GROUPS)
    private val smooth = ShortArray(width * height)

    private val counts = IntArray(LEVELS)
    private val brightness = ByteArray(LEVELS)
    private val colour = IntArray(LEVELS)
    private var black = 0f

    /** How many times brighter the deepest shadows are made. */
    var gain = 1f
        private set

    /** Forgets the pictures before, for example after a pause. */
    fun reset() {
        empty = true
    }

    /** Changes the three planes in place. They have no padding between rows. */
    fun enhance(y: ByteArray, u: ByteArray, v: ByteArray) {
        val first = empty
        if (first) {
            remember(y, luma)
            remember(u, blue)
            remember(v, red)
            shiftNoise.fill(0f)
            roughNoise.fill(0f)
            empty = false
        } else {
            findMovement(y)
            blend(y, luma, width, height, BLOCK, 256)
            blend(u, blue, chromaWidth, chromaHeight, BLOCK / 2, MOST_FRESH_COLOUR)
            blend(v, red, chromaWidth, chromaHeight, BLOCK / 2, MOST_FRESH_COLOUR)
        }
        chooseGain(atOnce = first)
        brighten(y, u, v)
    }

    private fun remember(plane: ByteArray, memory: ShortArray) {
        for (i in memory.indices) memory[i] = ((plane[i].toInt() and 255) * ONE).toShort()
    }

    /**
     * Grain cancels out over a block, and movement doesn't. How much grain is
     * left is read from the picture itself. Dark places have more of it than
     * bright ones, so a block is compared with others as bright as itself.
     */
    private fun findMovement(y: ByteArray) {
        for (row in 0 until rows) {
            val top = row * BLOCK
            val bottom = min(top + BLOCK, height)
            for (column in 0 until columns) {
                val left = column * BLOCK
                val right = min(left + BLOCK, width)
                var sum = 0
                var size = 0
                var total = 0
                for (line in top until bottom) {
                    for (i in line * width + left until line * width + right) {
                        val before = luma[i].toInt()
                        val change = (y[i].toInt() and 255) * ONE - before
                        total += before
                        sum += change
                        size += abs(change)
                    }
                }
                val pixels = (bottom - top) * (right - left)
                val block = row * columns + column
                shift[block] = abs(sum).toFloat() / pixels
                rough[block] = size.toFloat() / pixels
                level[block] = total / pixels shr ONE_BITS
            }
        }
        sortByLevel()
        for (it in 0 until GROUPS) {
            shiftNoise[it] = noise(shift, it, shiftNoise[it])
            roughNoise[it] = noise(rough, it, roughNoise[it])
        }
        for (block in moved.indices) {
            // It has to stand out clearly before it counts.
            val usualShift = shiftNoise[group[block]]
            val usualRough = roughNoise[group[block]]
            val byShift = (shift[block] - 5 * usualShift) / (4 * usualShift)
            val byRough = (rough[block] - 2 * usualRough) / usualRough
            moved[block] = max(byShift, byRough).coerceIn(0f, 1f)
        }
        for (row in 0 until rows) {
            for (column in 0 until columns) {
                var most = 0f
                // The edge of a moving arm lies in the block beside it.
                for (r in max(0, row - 1)..min(rows - 1, row + 1)) {
                    for (c in max(0, column - 1)..min(columns - 1, column + 1)) {
                        most = max(most, moved[r * columns + c])
                    }
                }
                fresh[row * columns + column] = (256 * (STILL + (1 - STILL) * most)).toInt()
            }
        }
    }

    /** Puts equally many blocks in each group, from the darkest up. */
    private fun sortByLevel() {
        groupOf.fill(0)
        for (it in level) groupOf[it]++
        var darker = 0
        for (it in groupOf.indices) {
            val here = groupOf[it]
            groupOf[it] = (darker + here / 2) * GROUPS / level.size
            darker += here
        }
        for (block in group.indices) group[block] = groupOf[level[block]]
    }

    /**
     * The middle block of a group. A picture that moves as a whole would pass for a noisy
     * one, so the estimate falls at once and rises only slowly.
     */
    private fun noise(values: FloatArray, of: Int, before: Float): Float {
        var size = 0
        for (block in values.indices) if (group[block] == of) sorted[size++] = values[block]
        if (size == 0) return max(before, QUIETEST)
        sorted.sort(0, size)
        val now = max(sorted[size / 2], QUIETEST)
        return if (before == 0f) now else min(now, before * 1.05f)
    }

    private fun blend(
        plane: ByteArray,
        memory: ShortArray,
        width: Int,
        height: Int,
        block: Int,
        most: Int,
    ) {
        val half = block / 2
        for (line in 0 until height) {
            // Between the middles of two blocks the share changes evenly.
            // Otherwise their edges would show.
            val down = max(0, line - half)
            val above = min(down / block, rows - 1)
            val below = min(above + 1, rows - 1)
            val low = if (line < half) 0 else down % block
            var i = line * width
            var left = mix(fresh[above * columns], fresh[below * columns], low, block)
            var column = 0
            var x = 0
            while (x < width) {
                val next = min(column + 1, columns - 1)
                val right = mix(fresh[above * columns + next], fresh[below * columns + next], low, block)
                // The first half block has no neighbour to its left.
                val end = min(width, if (x == 0) half else x + block)
                val steps = if (x == 0) 0 else right - left
                var share = left * block + steps / 2
                while (x < end) {
                    val old = memory[i].toInt()
                    val change = (plane[i].toInt() and 255) * ONE - old
                    memory[i] = (old + ((change * min(most, share / block) + 128) shr 8)).toShort()
                    share += steps
                    i++
                    x++
                }
                if (end > half) {
                    left = right
                    column = next
                }
            }
        }
    }

    private fun mix(a: Int, b: Int, step: Int, of: Int) = (a * (of - step) + b * step) / of

    private fun chooseGain(atOnce: Boolean) {
        counts.fill(0)
        for (value in luma) counts[value.toInt() shr FINE]++
        val middle = light(percentile(.5f))
        val darkest = light(percentile(.01f)).coerceIn(0f, min(.06f, middle / 3))
        val wanted = middle - darkest
        val gainNow = (GOAL * (1 - wanted) / (max(wanted, .001f) * (1 - GOAL)))
            .coerceIn(1f, MOST_GAIN)
        // Slowly, or the whole picture would flicker with every small change.
        val step = if (atOnce) 1f else .08f
        gain += (gainNow - gain) * step
        // A lit room keeps its blacks.
        val blackNow = darkest * ((gainNow - 1) / 2).coerceIn(0f, 1f)
        black += (blackNow - black) * step
        for (level in 0 until LEVELS) {
            val before = light(level)
            val x = max(0f, (before - black) / (1 - black))
            // Steep in the shadows and flat at the top, so a small lamp in the
            // room keeps its shape.
            val after = gain * x / (1 + (gain - 1) * x)
            brightness[level] = if (gain < 1.02f) {
                (level shr (ONE_BITS - FINE)).toByte()
            } else {
                (16.5f + 219 * after).toInt().coerceIn(0, 255).toByte()
            }
            // Colour needs the same lift, but in the dark most of it is grain.
            val lift = if (before <= 0f) 1f else (after / before).coerceIn(1f, MOST_COLOUR)
            colour[level] = (256 * lift).toInt()
        }
    }

    /** The level that this share of the picture lies below. */
    private fun percentile(share: Float): Int {
        var left = (luma.size * share).toInt()
        for (level in 0 until LEVELS) {
            left -= counts[level]
            if (left < 0) return level
        }
        return LEVELS - 1
    }

    /** From 0, black, to 1, white. Video keeps some room below and above. */
    private fun light(level: Int) = ((level + .5f) / (ONE shr FINE) - 16) / 219

    private fun brighten(y: ByteArray, u: ByteArray, v: ByteArray) {
        val seen = if (gain < SMOOTH_FROM) luma else smoothed()
        for (i in seen.indices) y[i] = brightness[seen[i].toInt() shr FINE]
        for (line in 0 until chromaHeight) {
            for (x in 0 until chromaWidth) {
                val i = line * chromaWidth + x
                val lift = colour[seen[2 * line * width + 2 * x].toInt() shr FINE]
                u[i] = lifted(blue[i].toInt(), lift)
                v[i] = lifted(red[i].toInt(), lift)
            }
        }
    }

    /**
     * What grain is left after averaging would be lifted with the shadows, and
     * fine detail is lost to it anyway.
     */
    private fun smoothed(): ShortArray {
        for (line in 0 until height) {
            val here = line * width
            val above = max(0, line - 1) * width
            val below = min(height - 1, line + 1) * width
            var left = luma[above] + 2 * luma[here] + luma[below]
            var middle = left
            for (x in 0 until width) {
                val next = min(x + 1, width - 1)
                val right = luma[above + next] + 2 * luma[here + next] + luma[below + next]
                smooth[here + x] = (left + 2 * middle + right shr 4).toShort()
                left = middle
                middle = right
            }
        }
        return smooth
    }

    private fun lifted(value: Int, lift: Int): Byte {
        val grey = 128 * ONE
        val level = (grey + ((value - grey) * lift shr 8) + ONE / 2) shr ONE_BITS
        return level.coerceIn(0, 255).toByte()
    }

    private companion object {
        const val BLOCK = 8

        /** Of blocks that are equally bright. */
        const val GROUPS = 8
        const val ONE_BITS = 6
        const val ONE = 1 shl ONE_BITS

        /** Levels are told apart in steps of a sixteenth when brightening. */
        const val FINE = 2
        const val LEVELS = 256 * ONE shr FINE

        /** How much of each new picture a still place takes. */
        const val STILL = .14f

        /** The least grain to expect, in [ONE]ths of a level. */
        const val QUIETEST = 3f

        /** Where the middle of a dark picture should end up, from 0 to 1. */
        const val GOAL = .42f
        const val MOST_GAIN = 16f
        const val SMOOTH_FROM = 2.5f
        const val MOST_COLOUR = 3f

        /** Coloured grain is the ugliest, and a colour that lags is hardly seen. */
        const val MOST_FRESH_COLOUR = 100
    }
}
