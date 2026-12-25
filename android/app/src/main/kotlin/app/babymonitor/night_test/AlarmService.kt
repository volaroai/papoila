package app.babymonitor.night_test

import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.PowerManager

/** Rings for the backup alarm, whatever state the monitoring process is in. */
class AlarmService : Service() {
    private lateinit var ringer: Ringer
    private lateinit var wakeLock: PowerManager.WakeLock

    override fun onCreate() {
        super.onCreate()
        ringer = Ringer(this)
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "night_test:alarm")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(
            Ringer.NOTIFICATION,
            Ringer.notification(this),
            if (Build.VERSION.SDK_INT >= 34) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED
            } else {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST
            },
        )
        if (!wakeLock.isHeld) wakeLock.acquire()
        ringer.start()
        return START_REDELIVER_INTENT
    }

    override fun onDestroy() {
        ringer.stop()
        if (wakeLock.isHeld) wakeLock.release()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = null
}
