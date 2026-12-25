package app.babymonitor.night_test

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** Cuts microphone sound into the overlapping windows the model expects. */
class CryWindows(private val rate: Int) {
    private val source = FloatArray((SIZE.toLong() * rate / RATE).toInt())
    private val hop = source.size / 2
    private var filled = 0
    private val resampler = Resampler(rate)

    /** Takes one sample. Returns a full window of source sound when one is due. */
    fun add(sample: Float): FloatArray? {
        source[filled++] = sample
        if (filled < source.size) return null
        val window = source.copyOf()
        source.copyInto(source, 0, hop)
        filled = source.size - hop
        return window
    }

    /**
     * The window as the model wants it, or null when it is too quiet to judge.
     *
     * The model hears less in faint sound, so faint sound is made louder first.
     * That more than doubled the faint crying found in our measurements. See
     * docs/cry-detection.md.
     */
    fun prepare(window: FloatArray): FloatArray? {
        val sound = resampler.run(window)
        val mean = sound.average().toFloat()
        var energy = 0.0
        for (i in sound.indices) {
            sound[i] -= mean
            energy += sound[i] * sound[i]
        }
        val db = 20 * log10(sqrt(energy / sound.size) + 1e-9)
        if (db < TOO_QUIET) return null
        val gain = 10.0.pow((LIFT_TO - db).coerceAtLeast(0.0) / 20).toFloat()
        for (i in sound.indices) sound[i] = (sound[i] * gain).coerceIn(-1f, 1f)
        return sound
    }

    companion object {
        const val RATE = 16000
        const val SIZE = 15600

        /** Below this the model never runs, so a quiet night costs nothing. */
        private const val TOO_QUIET = -60.0
        private const val LIFT_TO = -30.0
    }
}

/** Brings sound from the microphone's rate to 16 kHz, without aliasing. */
class Resampler(rate: Int) {
    private val divisor = gcd(rate, CryWindows.RATE)
    private val step = rate / divisor
    private val phases = CryWindows.RATE / divisor
    private val ratio = maxOf(1.0, step.toDouble() / phases)
    private val half = (16 * ratio).toInt()
    private val filters = Array(phases) { phase ->
        val offset = phase.toDouble() / phases
        val taps = FloatArray(2 * half + 1) { tap ->
            val x = tap - half - offset
            val cut = 0.94 / ratio
            val sinc = if (x == 0.0) cut else sin(PI * cut * x) / (PI * x)
            val fade = 0.5 + 0.5 * cos(PI * (x / (half + 1)).coerceIn(-1.0, 1.0))
            (sinc * fade).toFloat()
        }
        val sum = taps.sum()
        FloatArray(taps.size) { taps[it] / sum }
    }

    fun run(source: FloatArray): FloatArray = FloatArray(CryWindows.SIZE) { i ->
        val at = i.toLong() * step
        val center = (at / phases).toInt()
        val filter = filters[(at % phases).toInt()]
        var sum = 0f
        for (tap in filter.indices) {
            val from = center + tap - half
            if (from in source.indices) sum += filter[tap] * source[from]
        }
        sum
    }

    private fun gcd(a: Int, b: Int): Int = if (b == 0) a else gcd(b, a % b)
}

/** What was heard since the last heartbeat. */
class CryScores {
    private var windows = 0
    private var best = 0f
    private var second = 0f

    @Synchronized
    fun add(score: Float) {
        windows++
        if (score > best) {
            second = best
            best = score
        } else if (score > second) {
            second = score
        }
    }

    /**
     * The second highest score, because one odd window is often a creak or a
     * cat. Null when no sound arrived to judge.
     */
    @Synchronized
    fun take(): Float? {
        val result = if (windows == 0) null else second
        windows = 0
        best = 0f
        second = 0f
        return result
    }
}
