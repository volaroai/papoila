package app.babymonitor.night_test

import android.content.Context
import android.os.SystemClock
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

/**
 * One JSON object per line. Every write opens the file and appends, so a kill
 * loses at most the line in flight and both processes can share the file.
 *
 * It lives in device-protected storage, which is readable before the first
 * unlock after a restart.
 */
object NightLog {
    @Volatile
    var listener: ((Map<String, Any?>) -> Unit)? = null

    fun file(context: Context): File =
        File(context.createDeviceProtectedStorageContext().filesDir, "night-log.jsonl")
            .apply { createNewFile() }

    /** Records something the native side noticed, and tells the screen. */
    fun write(context: Context, event: String, data: Map<String, Any?> = emptyMap()) {
        // Written first and on its own line: inside `listener?.invoke(...)` it
        // would be skipped whenever no screen is listening.
        val entry = append(context, event, data)
        listener?.invoke(entry)
    }

    fun append(context: Context, event: String, data: Map<String, Any?>): Map<String, Any?> {
        val entry = mapOf(
            "t" to System.currentTimeMillis(),
            "up" to SystemClock.elapsedRealtime(),
            "e" to event,
        ) + data
        val line = JSONObject(entry).toString() + "\n"
        FileOutputStream(file(context), true).use { it.write(line.toByteArray()) }
        return entry
    }
}
