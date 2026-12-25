package app.babymonitor.night_test

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.math.PI
import kotlin.math.sin
import kotlin.math.sqrt

class CryWindowsTest {
    private fun tone(rate: Int, hertz: Double, size: Float = 0.5f) =
        FloatArray((CryWindows.SIZE.toLong() * rate / CryWindows.RATE).toInt()) {
            (size * sin(2 * PI * hertz * it / rate)).toFloat()
        }

    /** Away from the ends, where the filter runs out of sound. */
    private fun level(sound: FloatArray) =
        sqrt(sound.drop(100).dropLast(100).sumOf { it.toDouble() * it } / (sound.size - 200))

    @Test
    fun `keeps what a voice needs and drops what would fold back`() {
        for (rate in listOf(16000, 44100, 48000)) {
            assertEquals(0.3535, level(Resampler(rate).run(tone(rate, 3000.0))), 0.01)
        }
        for (rate in listOf(44100, 48000)) {
            assertEquals(0.0, level(Resampler(rate).run(tone(rate, 10_000.0))), 0.005)
        }
    }

    @Test
    fun `resampling keeps the sound in time`() {
        val expected = tone(16000, 440.0)
        val actual = Resampler(44100).run(tone(44100, 440.0))
        for (i in 100 until expected.size - 100) assertEquals(expected[i], actual[i], 0.01f)
    }

    @Test
    fun `windows overlap by half`() {
        val cutter = CryWindows(16000)
        val due = (0 until 16000 * 5).filter { cutter.add(0f) != null }
        assertEquals(listOf(15599, 23399, 31199), due.take(3))
    }

    @Test
    fun `makes faint sound louder, leaves loud sound, and skips a quiet room`() {
        val cutter = CryWindows(16000)
        assertEquals(0.0316, level(cutter.prepare(tone(16000, 440.0, 0.004f))!!), 0.001)
        assertEquals(0.3535, level(cutter.prepare(tone(16000, 440.0))!!), 0.01)
        assertNull(cutter.prepare(tone(16000, 440.0, 0.001f)))
        assertNotNull(cutter.prepare(tone(16000, 440.0, 0.002f)))
    }

    @Test
    fun `one odd window is not crying, and no sound is not silence`() {
        val scores = CryScores()
        assertNull(scores.take())
        scores.add(0.1f)
        scores.add(0.9f)
        scores.add(0f)
        assertEquals(0.1f, scores.take())
        scores.add(0.9f)
        scores.add(0.7f)
        assertEquals(0.7f, scores.take())
        assertNull(scores.take())
    }
}
