package app.babymonitor.night_test

import android.content.Context
import android.os.SystemClock
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import org.webrtc.JavaI420Buffer
import org.webrtc.VideoFrame
import java.nio.ByteBuffer
import kotlin.math.max

/**
 * Puts a [NightEnhancer] between the camera and everyone who is looking.
 *
 * It runs on the camera's own thread, apart from the sound. If it is slow,
 * pictures are dropped before it. If it fails, the camera's picture goes
 * through as it is: an error here would otherwise end the whole monitoring.
 */
class NightPicture private constructor(context: Context) :
    LocalVideoTrack.ExternalVideoFrameProcessing {
    private val app = context.applicationContext
    private var enhancer: NightEnhancer? = null
    private var y = ByteArray(0)
    private var u = ByteArray(0)
    private var v = ByteArray(0)
    private var failed = false
    private var lastAt = 0L

    /** The longest side of the picture that is sent. */
    private var longest = 640
    private var pictures = 0
    private var spent = 0L

    override fun onFrame(frame: VideoFrame): VideoFrame {
        if (failed) return frame
        return try {
            val began = SystemClock.elapsedRealtimeNanos()
            brightened(frame).also { keepUp(SystemClock.elapsedRealtimeNanos() - began) }
        } catch (error: Throwable) {
            failed = true
            NightLog.write(app, "night_picture_error", mapOf("error" to error.toString()))
            frame
        }
    }

    /**
     * Smaller than the camera's picture. That already evens out some of the
     * grain, and saves this phone as much work as the brightening costs it.
     */
    private fun brightened(frame: VideoFrame): VideoFrame {
        val from = frame.buffer
        val shrink = max(1f, max(from.width, from.height).toFloat() / longest)
        val width = (from.width / shrink).toInt() and 1.inv()
        val height = (from.height / shrink).toInt() and 1.inv()
        val scaled = from.cropAndScale(0, 0, from.width, from.height, width, height)
        val picture = try {
            scaled.toI420() ?: error("The picture could not be read")
        } finally {
            scaled.release()
        }
        try {
            val now = SystemClock.elapsedRealtime()
            val same = enhancer?.takeIf { it.width == width && it.height == height }
            val enhancer = same ?: NightEnhancer(width, height).also {
                enhancer = it
                y = ByteArray(width * height)
                u = ByteArray(width * height / 4)
                v = ByteArray(width * height / 4)
            }
            if (now - lastAt > 1000) enhancer.reset()
            lastAt = now
            read(picture.dataY, picture.strideY, y, width)
            read(picture.dataU, picture.strideU, u, width / 2)
            read(picture.dataV, picture.strideV, v, width / 2)
            enhancer.enhance(y, u, v)
        } finally {
            picture.release()
        }
        val result = JavaI420Buffer.allocate(width, height)
        write(y, result.dataY, result.strideY, width)
        write(u, result.dataU, result.strideU, width / 2)
        write(v, result.dataV, result.strideV, width / 2)
        return VideoFrame(result, frame.rotation, frame.timestampNs)
    }

    private fun read(from: ByteBuffer, stride: Int, to: ByteArray, width: Int) {
        for (line in 0 until to.size / width) {
            from.position(line * stride)
            from.get(to, line * width, width)
        }
    }

    private fun write(from: ByteArray, to: ByteBuffer, stride: Int, width: Int) {
        for (line in 0 until from.size / width) {
            to.position(line * stride)
            to.put(from, line * width, width)
        }
    }

    /** An old phone that needs too long gets a smaller picture, not a hotter night. */
    private fun keepUp(nanos: Long) {
        spent += nanos
        if (++pictures % CHECK_EVERY != 0) return
        val each = spent / 1_000_000 / CHECK_EVERY
        spent = 0
        val slow = each > MOST_MS && longest > SMALLEST
        if (pictures == CHECK_EVERY || slow) {
            NightLog.write(
                app,
                "night_picture",
                mapOf("ms" to each, "longest" to longest, "gain" to enhancer?.gain),
            )
        }
        if (slow) longest -= 160
    }

    companion object {
        private const val CHECK_EVERY = 60
        private const val MOST_MS = 30
        private const val SMALLEST = 320
        private var running: Pair<LocalVideoTrack, NightPicture>? = null

        /** Brightens what this camera track sends. Null stops. */
        fun brighten(context: Context, trackId: String?) {
            running?.let { (track, picture) -> track.removeProcessor(picture) }
            running = null
            if (trackId == null) return
            val track = FlutterWebRTCPlugin.sharedSingleton.getLocalTrack(trackId)
            val picture = NightPicture(context)
            (track as LocalVideoTrack).addProcessor(picture)
            running = track to picture
        }
    }
}
