package app.babymonitor.night_test

import android.app.ActivityManager
import android.app.Application
import android.os.Build

class NightTestApp : Application() {
    override fun onCreate() {
        super.onCreate()
        if (getProcessName() != packageName) return
        NightLog.write(this, "process_started", lastExit())
    }

    /** Android remembers why it, or anyone else, ended the previous process. */
    private fun lastExit(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 30) return emptyMap()
        val exits = getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(null, 0, 10)
        val exit = exits.firstOrNull { it.processName == packageName } ?: return emptyMap()
        return mapOf(
            "exitAt" to exit.timestamp,
            "exitReason" to exit.reason,
            "exitDetail" to exit.description,
        )
    }
}
