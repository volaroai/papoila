package app.babymonitor.night_test

import android.util.Log
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.pow

/**
 * Runs recorded clips through the app's own windows, model and rule, on a real
 * Android system. tool/fetch_cry_clips.sh puts the clips in place.
 */
class CryClipsTest {
    @Test
    fun findsCryingAndLittleElse() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val clips = instrumentation.context.assets
        val names = clips.list("clips")!!.sorted()
        assertTrue("No clips. Run tool/fetch_cry_clips.sh", names.isNotEmpty())
        val model = CryModel(instrumentation.targetContext)
        val found = mutableMapOf<String, Int>()
        for (name in names) {
            val kind = name.substringBefore('.')
            val wav = clips.open("clips/$name").use { it.readBytes() }
            for (quieter in listOf(0, 40)) {
                val score = listen(model, wav, 10f.pow(-quieter / 20f))
                Log.i("CryClips", "$name -$quieter ${"%.2f".format(score)}")
                if (score >= .3f) found.merge("$kind -$quieter", 1, Int::plus)
            }
        }
        model.close()
        Log.i("CryClips", "found ${found.toSortedMap()}")
        // Measured on a computer: 37 of 40, and 28 when 40 dB quieter.
        assertTrue("$found", (found["crying_baby -0"] ?: 0) >= 36)
        assertTrue("$found", (found["crying_baby -40"] ?: 0) >= 26)
        for (kind in listOf("cat", "door_wood_creaks", "breathing")) {
            assertTrue("$found", (found["$kind -0"] ?: 0) <= 3)
        }
    }

    private fun listen(model: CryModel, wav: ByteArray, gain: Float): Float {
        val bytes = ByteBuffer.wrap(wav).order(ByteOrder.LITTLE_ENDIAN)
        var at = 12
        var rate = 0
        while (String(wav, at, 4) != "data") {
            if (String(wav, at, 4) == "fmt ") rate = bytes.getInt(at + 12)
            at += 8 + bytes.getInt(at + 4)
        }
        val windows = CryWindows(rate)
        val scores = CryScores()
        for (i in 0 until bytes.getInt(at + 4) / 2) {
            val sample = bytes.getShort(at + 8 + 2 * i) * gain / 32768f
            windows.add(sample)?.let { scores.add(windows.prepare(it)?.let(model::score) ?: 0f) }
        }
        return scores.take() ?: 0f
    }
}
