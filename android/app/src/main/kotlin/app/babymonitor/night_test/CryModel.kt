package app.babymonitor.night_test

import android.content.Context
import org.tensorflow.lite.Interpreter
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** The YAMNet model that says how much a window of sound is like crying. */
class CryModel(context: Context) {
    private val output = Array(1) { FloatArray(CLASSES) }
    private val input = ByteBuffer.allocateDirect(CryWindows.SIZE * 4).order(ByteOrder.nativeOrder())
    private val interpreter: Interpreter

    init {
        val bytes = context.assets.open("yamnet.tflite").use { it.readBytes() }
        val buffer = ByteBuffer.allocateDirect(bytes.size).order(ByteOrder.nativeOrder()).put(bytes)
        buffer.rewind()
        interpreter = Interpreter(buffer, Interpreter.Options().setNumThreads(1))
    }

    /** From 0 to 1, for a window that [CryWindows.prepare] made ready. */
    fun score(sound: FloatArray): Float {
        input.rewind()
        input.asFloatBuffer().put(sound)
        interpreter.run(input, output)
        return maxOf(output[0][CRYING], output[0][BABY_CRY])
    }

    fun close() = interpreter.close()

    private companion object {
        const val CLASSES = 521

        // Rows of YAMNet's class list: "Crying, sobbing" and "Baby cry, infant cry".
        const val CRYING = 19
        const val BABY_CRY = 20
    }
}
