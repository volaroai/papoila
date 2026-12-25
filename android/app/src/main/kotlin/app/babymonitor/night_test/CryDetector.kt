package app.babymonitor.night_test

import android.content.Context
import android.os.Process
import android.os.SystemClock
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.LocalAudioTrack
import org.tensorflow.lite.Interpreter
import org.webrtc.AudioTrackSink
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Says how much the nursery sounds like crying, on this phone alone. No sound
 * is stored or sent for it.
 *
 * It listens beside the sound link and never in its way: the link's thread
 * only copies samples, and a window that comes while the last one is still
 * being judged is dropped.
 */
class CryDetector private constructor(context: Context, private val track: LocalAudioTrack) :
    AudioTrackSink {
    private val app = context.applicationContext
    private val worker = Executors.newSingleThreadExecutor { work ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            work.run()
        }, "cry-detector")
    }
    private val busy = AtomicBoolean(true)
    private val scores = CryScores()
    private val output = Array(1) { FloatArray(CLASSES) }
    private val input = ByteBuffer.allocateDirect(CryWindows.SIZE * 4).order(ByteOrder.nativeOrder())
    private var model: Interpreter? = null
    private var windows: CryWindows? = null
    private var rate = 0

    @Volatile
    private var failed = false

    private fun start() {
        worker.execute {
            attempt {
                load()
                track.addSink(this)
                busy.set(false)
            }
        }
    }

    private fun stop() {
        track.removeSink(this)
        worker.execute {
            model?.close()
            model = null
        }
        worker.shutdown()
    }

    /**
     * A crash in the model's native code would end the monitoring with it. So
     * the first run is counted before it starts and cleared once it is over.
     * After two that never came back, that version of the app leaves the model
     * alone. One may only have been a phone that was switched off.
     */
    private fun load() {
        val notes = app.getSharedPreferences("cry", Context.MODE_PRIVATE)
        val version = app.packageManager.getPackageInfo(app.packageName, 0).longVersionCode
        val key = "unfinished-$version"
        val unfinished = notes.getInt(key, 0)
        check(unfinished < 2) { "The model crashed this phone before" }
        notes.edit().putInt(key, unfinished + 1).commit()
        val bytes = app.assets.open("yamnet.tflite").use { it.readBytes() }
        val buffer = ByteBuffer.allocateDirect(bytes.size).order(ByteOrder.nativeOrder()).put(bytes)
        buffer.rewind()
        model = Interpreter(buffer, Interpreter.Options().setNumThreads(1))
        judge(FloatArray(CryWindows.SIZE))
        val began = SystemClock.elapsedRealtimeNanos()
        judge(FloatArray(CryWindows.SIZE))
        val took = (SystemClock.elapsedRealtimeNanos() - began) / 1_000_000
        notes.edit().remove(key).commit()
        NightLog.write(app, "cry_started", mapOf("ms" to took))
    }

    private fun judge(sound: FloatArray): Float {
        input.rewind()
        input.asFloatBuffer().put(sound)
        model!!.run(input, output)
        return maxOf(output[0][CRYING], output[0][BABY_CRY])
    }

    /** On the sound link's own thread, where an exception would end the sound. */
    override fun onData(
        data: ByteBuffer,
        bitsPerSample: Int,
        sampleRate: Int,
        channels: Int,
        frames: Int,
        timestamp: Long,
    ) {
        if (failed) return
        attempt {
            check(bitsPerSample == 16) { "Expected 16 bits, not $bitsPerSample" }
            if (sampleRate != rate) {
                rate = sampleRate
                windows = CryWindows(sampleRate)
            }
            val cutter = windows!!
            val samples = data.order(ByteOrder.nativeOrder()).asShortBuffer()
            repeat(samples.remaining() / channels) {
                var sum = 0f
                repeat(channels) { sum += samples.get() }
                cutter.add(sum / channels / 32768f)?.let { offer(cutter, it) }
            }
        }
    }

    private fun offer(cutter: CryWindows, window: FloatArray) {
        if (!busy.compareAndSet(false, true)) return
        worker.execute {
            attempt {
                if (model != null) scores.add(cutter.prepare(window)?.let(::judge) ?: 0f)
            }
            busy.set(false)
        }
    }

    private inline fun attempt(work: () -> Unit) {
        try {
            work()
        } catch (error: Throwable) {
            if (failed) return
            failed = true
            NightLog.write(app, "cry_error", mapOf("error" to error.toString()))
        }
    }

    companion object {
        private const val CLASSES = 521

        // Rows of YAMNet's class list: "Crying, sobbing" and "Baby cry, infant cry".
        private const val CRYING = 19
        private const val BABY_CRY = 20

        private var running: CryDetector? = null

        /** Listens to this microphone track. Null stops. */
        fun listen(context: Context, trackId: String?) {
            running?.stop()
            running = null
            if (trackId == null) return
            val track = FlutterWebRTCPlugin.sharedSingleton.getLocalTrack(trackId)
            running = CryDetector(context, track as LocalAudioTrack).also { it.start() }
        }

        /** From 0 to 1, or null when it cannot tell. */
        fun score(): Double? = running?.takeUnless { it.failed }?.scores?.take()?.toDouble()
    }
}
