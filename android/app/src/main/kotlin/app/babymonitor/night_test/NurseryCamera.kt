package app.babymonitor.night_test

import android.content.Context
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.os.Build
import android.os.Handler
import android.util.Range
import android.view.Surface
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * What flutter_webrtc can't ask of the camera: to gather more light, and to
 * use the flash as a dimmable lamp, whichever camera is filming.
 *
 * While the rear camera films, Android only lets that camera's own session
 * light the flash. The plugin keeps the session private, so it is reached by
 * name. At any other time the flash is a torch of its own.
 */
object NurseryCamera {
    /** Brightness steps of the flash: 0 without one, 1 when it is only on or off. */
    fun flashLevels(context: Context, rearFilms: Boolean): Int {
        val (_, camera) = rear(context.cameras) ?: return 0
        if (camera[CameraCharacteristics.FLASH_INFO_AVAILABLE] != true) return 0
        val levels = when {
            rearFilms && Build.VERSION.SDK_INT >= 35 ->
                camera[CameraCharacteristics.FLASH_TORCH_STRENGTH_MAX_LEVEL]
            !rearFilms && Build.VERSION.SDK_INT >= 33 ->
                camera[CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL]
            else -> null
        }
        return levels ?: 1
    }

    /** The flash while the rear camera isn't filming. Null puts it out. */
    fun torch(context: Context, brightness: Double?) {
        val (id, _) = rear(context.cameras) ?: error("No rear camera")
        val highest = flashLevels(context, rearFilms = false)
        if (brightness != null && highest > 1 && Build.VERSION.SDK_INT >= 33) {
            context.cameras.turnOnTorchWithStrengthLevel(id, step(brightness, highest))
        } else {
            context.cameras.setTorchMode(id, brightness != null)
        }
    }

    /**
     * Sets up the camera that is filming [trackId]. A [flash] brightness is
     * only for the rear one. [night] lets it take longer over each picture.
     */
    fun film(context: Context, trackId: String, flash: Double?, night: Boolean) {
        val media = FlutterWebRTCPlugin.sharedSingleton
            .read("methodCallHandler").read("getUserMediaImpl")
        val track = media.javaClass.getMethod("getCapturerInfo", String::class.java)
            .invoke(media, trackId) ?: error("No camera for track $trackId")
        val session = track.read("capturer").read("currentSession")
        val device = session.read("cameraDevice") as CameraDevice
        val camera = context.cameras.getCameraCharacteristics(device.id)
        // Android's own low light mode, on phones from about 2025. It isn't
        // meant for use with the flash.
        val lowLight = night && flash == null && Build.VERSION.SDK_INT >= 35 &&
            camera.offers(
                CameraCharacteristics.CONTROL_AE_AVAILABLE_MODES,
                CameraMetadata.CONTROL_AE_MODE_ON_LOW_LIGHT_BOOST_BRIGHTNESS_PRIORITY,
            )
        val template =
            if (lowLight) CameraDevice.TEMPLATE_PREVIEW else CameraDevice.TEMPLATE_RECORD
        val rates = (if (night) slowest(camera) else null) ?: usual(session)
        val request = device.createCaptureRequest(template).apply {
            set(
                CaptureRequest.CONTROL_AE_MODE,
                if (lowLight) {
                    CameraMetadata.CONTROL_AE_MODE_ON_LOW_LIGHT_BOOST_BRIGHTNESS_PRIORITY
                } else {
                    CameraMetadata.CONTROL_AE_MODE_ON
                },
            )
            set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, rates)
            val focus = CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_VIDEO
            if (camera.offers(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES, focus)) {
                set(CaptureRequest.CONTROL_AF_MODE, focus)
            }
            if (flash != null) {
                set(CaptureRequest.FLASH_MODE, CameraMetadata.FLASH_MODE_TORCH)
                val highest = flashLevels(context, rearFilms = true)
                if (highest > 1 && Build.VERSION.SDK_INT >= 35) {
                    set(CaptureRequest.FLASH_STRENGTH_LEVEL, step(flash, highest))
                }
            }
            addTarget(session.read("surface") as Surface)
        }
        (session.read("captureSession") as CameraCaptureSession).setRepeatingRequest(
            request.build(),
            if (night) Witness(context.applicationContext, lowLight, rates) else null,
            session.read("cameraThreadHandler") as Handler,
        )
    }

    /**
     * The range of picture rates that lets the camera take longest over one.
     * It still moves to a faster rate by itself when there is light. Below 5 a
     * second, the parent phone could take the picture for a frozen one.
     */
    private fun slowest(camera: CameraCharacteristics): Range<Int>? =
        camera[CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES]
            ?.filter { it.lower >= 5 && it.upper in 10..30 }
            ?.minWithOrNull(compareBy({ it.lower }, { abs(it.upper - 15) }))

    /** What flutter_webrtc chose when it opened the camera. */
    private fun usual(session: Any): Range<Int> {
        val rate = session.read("captureFormat").read("framerate")
        val unit = session.read("fpsUnitFactor") as Int
        return Range(rate.read("min") as Int / unit, rate.read("max") as Int / unit)
    }

    private fun step(brightness: Double, highest: Int) =
        1 + (brightness * (highest - 1)).roundToInt()

    /** The first rear camera is also the one flutter_webrtc opens. */
    private fun rear(cameras: CameraManager) = cameras.cameraIdList
        .map { it to cameras.getCameraCharacteristics(it) }
        .firstOrNull { (_, camera) ->
            camera[CameraCharacteristics.LENS_FACING] == CameraMetadata.LENS_FACING_BACK
        }

    private val Context.cameras get() = getSystemService(CameraManager::class.java)

    private fun CameraCharacteristics.offers(
        modes: CameraCharacteristics.Key<IntArray>, mode: Int,
    ) = get(modes)?.contains(mode) == true

    private fun Any.read(name: String): Any {
        val field = generateSequence<Class<*>>(javaClass) { it.superclass }
            .firstNotNullOfOrNull { type -> type.declaredFields.find { it.name == name } }
            ?: error("No $name in ${javaClass.name}")
        field.isAccessible = true
        return field.get(this) ?: error("$name is not ready")
    }

    /**
     * Notes once what the camera really did, after it has had time to adapt.
     * No emulator can tell how a phone behaves in a dark room.
     */
    private class Witness(
        private val app: Context,
        private val lowLight: Boolean,
        private val rates: Range<Int>,
    ) : CameraCaptureSession.CaptureCallback() {
        private var pictures = 0

        override fun onCaptureCompleted(
            session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult,
        ) {
            if (++pictures != 45) return
            NightLog.write(
                app,
                "night_camera",
                mapOf(
                    "lowLightMode" to lowLight,
                    "rates" to rates.toString(),
                    "exposureMs" to result[CaptureResult.SENSOR_EXPOSURE_TIME]?.div(1_000_000),
                    "iso" to result[CaptureResult.SENSOR_SENSITIVITY],
                ),
            )
        }
    }
}
