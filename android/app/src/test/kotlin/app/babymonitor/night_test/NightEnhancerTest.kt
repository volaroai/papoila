package app.babymonitor.night_test

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.abs
import kotlin.math.sqrt

class NightEnhancerTest {
    private val width = 160
    private val height = 96
    private val random = Random(1)
    private val enhancer = NightEnhancer(width, height)
    private val u = ByteArray(width * height / 4)
    private val v = ByteArray(width * height / 4)

    /** A sheet with a darker blanket, and a hand on the sheet. All with grain. */
    private fun room(sheet: Int, blanket: Int, grain: Double, hand: Int? = null): ByteArray {
        val y = ByteArray(width * height)
        for (i in y.indices) {
            val x = i % width
            val line = i / width
            val level = when {
                hand != null && x in hand until hand + 16 && line in 20 until 36 -> sheet + 12
                line >= height / 2 -> blanket
                else -> sheet
            }
            y[i] = (level + grain * random.nextGaussian()).toInt().coerceIn(0, 255).toByte()
        }
        return y
    }

    private fun shown(y: ByteArray): ByteArray {
        u.fill(128.toByte())
        v.fill(128.toByte())
        enhancer.enhance(y, u, v)
        return y
    }

    private fun mean(y: ByteArray, left: Int, top: Int): Double {
        var sum = 0
        for (line in top until top + 16) {
            for (x in left until left + 16) sum += y[line * width + x].toInt() and 255
        }
        return sum / 256.0
    }

    private fun grain(y: ByteArray, left: Int, top: Int): Double {
        val mean = mean(y, left, top)
        var sum = 0.0
        for (line in top until top + 16) {
            for (x in left until left + 16) {
                val off = (y[line * width + x].toInt() and 255) - mean
                sum += off * off
            }
        }
        return sqrt(sum / 256)
    }

    @Test
    fun aDarkRoomBecomesReadable() {
        val before = room(sheet = 32, blanket = 24, grain = 3.0)
        val contrastBefore = mean(before, 100, 10) - mean(before, 100, 70)
        val clearBefore = contrastBefore / grain(before, 100, 10)
        var after = before
        repeat(60) { after = shown(room(sheet = 32, blanket = 24, grain = 3.0)) }
        val contrast = mean(after, 100, 10) - mean(after, 100, 70)
        assertTrue("contrast $contrast", contrast > 3 * contrastBefore)
        // Brightening alone would lift the grain as much as the contrast.
        val clear = contrast / grain(after, 100, 10)
        assertTrue("$clearBefore to $clear", clear > 3 * clearBefore)
    }

    @Test
    fun aLitRoomStaysAsItIs() {
        var after = ByteArray(0)
        repeat(30) { after = shown(room(sheet = 170, blanket = 110, grain = 1.0)) }
        assertEquals(1f, enhancer.gain, .01f)
        assertEquals(170.0, mean(after, 100, 10), 1.5)
        assertEquals(110.0, mean(after, 100, 70), 1.5)
    }

    @Test
    fun aHandThatMovedIsGoneFromWhereItWas() {
        repeat(40) { shown(room(sheet = 40, blanket = 28, grain = 2.0, hand = 24)) }
        val resting = shown(room(sheet = 40, blanket = 28, grain = 2.0, hand = 24))
        val visible = mean(resting, 24, 20) - mean(resting, 64, 20)
        // A fifth of a second.
        var after = resting
        repeat(3) { after = shown(room(sheet = 40, blanket = 28, grain = 2.0, hand = 104)) }
        val left = mean(after, 24, 20) - mean(after, 64, 20)
        val arrived = mean(after, 104, 20) - mean(after, 64, 20)
        assertTrue("$left of $visible is left", abs(left) < .15 * visible)
        assertTrue("$arrived of $visible is there", arrived > .85 * visible)
    }

    @Test
    fun totalDarknessStaysDark() {
        var after = ByteArray(0)
        repeat(60) { after = shown(room(sheet = 16, blanket = 16, grain = 0.0)) }
        assertTrue(mean(after, 100, 10) < 40)
    }

    @Test
    fun aPauseForgetsWhatWasThere() {
        repeat(40) { shown(room(sheet = 40, blanket = 28, grain = 0.0)) }
        enhancer.reset()
        val after = shown(room(sheet = 150, blanket = 150, grain = 0.0))
        assertEquals(150.0, mean(after, 100, 70), 1.0)
    }
}
