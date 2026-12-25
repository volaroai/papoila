package app.babymonitor.night_test

import android.content.Context
import java.io.File

/**
 * When the nursery was last heard, to the minute, for the alarm screen to say.
 *
 * It outlives the monitoring process, whose death is what the alarm is about,
 * and is readable before the first unlock.
 */
object LastContact {
    private fun file(context: Context) =
        File(context.createDeviceProtectedStorageContext().filesDir, "last-contact")

    fun remember(context: Context, at: Long) = file(context).writeText(at.toString())

    fun forget(context: Context) {
        file(context).delete()
    }

    /** Null if there was none, or if it cannot be told. */
    fun get(context: Context): Long? =
        runCatching { file(context).readText().toLong() }.getOrNull()
}
