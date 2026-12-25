package app.babymonitor.night_test

import android.content.Context
import android.content.res.Configuration
import java.io.File
import java.util.Locale

/**
 * The words in notifications and alarms, in the language chosen in the app.
 *
 * The backup alarm has its own process and may ring before the first unlock,
 * so the choice is a file in storage that both can always read.
 */
object Words {
    private fun file(context: Context) =
        File(context.createDeviceProtectedStorageContext().filesDir, "language")

    /** Null follows the phone. */
    fun choose(context: Context, code: String?) {
        if (code == null) file(context).delete() else file(context).writeText(code)
    }

    fun get(context: Context, id: Int): String = speaking(context).getString(id)

    /** The same context, in the chosen language. */
    fun speaking(context: Context): Context {
        // An alarm in the wrong language still wakes. One that crashes doesn't.
        val code = runCatching { file(context).readText().trim() }.getOrDefault("")
        if (code.isEmpty()) return context
        val chosen = Configuration(context.resources.configuration)
        chosen.setLocale(Locale.forLanguageTag(code))
        return context.createConfigurationContext(chosen)
    }
}
