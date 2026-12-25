package app.babymonitor.night_test

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Keeps this phone's half of the monitor alive with the screen off. */
class MonitorService : Service() {
    private lateinit var ringer: Ringer
    private lateinit var wakeLock: PowerManager.WakeLock
    private lateinit var wifiLock: WifiManager.WifiLock

    // Not the main thread: a frozen app must still be able to ring.
    private val clock = Executors.newSingleThreadScheduledExecutor()
    private var watchdog: Watchdog? = null
    private var deadManSeconds = 0
    private var card: StatusCard? = null

    override fun onCreate() {
        super.onCreate()
        running = this
        ringer = Ringer(this)
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "night_test:monitor")
        @Suppress("DEPRECATION") // The low-latency mode only works with the screen on.
        wifiLock = applicationContext.getSystemService(WifiManager::class.java)
            .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "night_test:monitor")
        wakeLock.acquire()
        wifiLock.acquire()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val parent = intent!!.getBooleanExtra(PARENT, false)
        val type = when {
            Build.VERSION.SDK_INT < 30 -> ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST
            parent -> ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            intent.getBooleanExtra(CAMERA, false) ->
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
            else -> ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        } or if (!parent && needsLocationToMakeNetwork()) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
        } else {
            0
        }
        startForeground(NOTIFICATION, notification(parent), type)
        card = StatusCard(this, NOTIFICATION) { builder(parent) }
        if (parent) startWatching(intent)
        // Never restart quietly. If Android ends this, the backup alarm rings.
        return START_NOT_STICKY
    }

    /**
     * Up to Android 12, making a network counts as knowing the location. Without
     * this, [OwnNetwork] could not make it again while the screen is off. On
     * Android 10 the types in the manifest already say so.
     */
    private fun needsLocationToMakeNetwork() =
        Build.VERSION.SDK_INT in 30..32 &&
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    private fun startWatching(intent: Intent) {
        deadManSeconds = intent.getIntExtra(DEAD_MAN, 180)
        watchdog = Watchdog(
            appAlarmAfter = intent.getIntExtra(APP_ALARM, 45) * 1000L,
            rearmEvery = intent.getIntExtra(REARM, 60) * 1000L,
            now = SystemClock.elapsedRealtime(),
        )
        // Armed before the first heartbeat, so a failed start also rings.
        beat()
        clock.scheduleWithFixedDelay(::tick, 1, 1, TimeUnit.SECONDS)
    }

    private fun tick() {
        val silence = watchdog?.tick(SystemClock.elapsedRealtime()) ?: return
        NightLog.write(this, "app_alarm", mapOf("silenceMs" to silence))
        ring()
    }

    private fun ring() {
        ringer.start()
        getSystemService(NotificationManager::class.java)
            .notify(Ringer.NOTIFICATION, Ringer.notification(this))
    }

    private fun beat() {
        if (ringer.isRinging) {
            quiet()
            NightLog.write(this, "alarm_silenced", mapOf("cause" to "contact_restored"))
        }
        if (watchdog?.beat(SystemClock.elapsedRealtime()) == true) {
            DeadManAlarm.arm(this, deadManSeconds)
        }
    }

    private fun quiet() {
        ringer.stop()
        getSystemService(NotificationManager::class.java).cancel(Ringer.NOTIFICATION)
        stopService(Intent(this, AlarmService::class.java))
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        NightLog.write(this, "swiped_away")
    }

    override fun onDestroy() {
        clock.shutdownNow()
        card?.close()
        quiet()
        wifiLock.release()
        wakeLock.release()
        running = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = null

    /** Before the first card, which has to come from the app. */
    private fun notification(parent: Boolean) = builder(parent).build()

    private fun builder(parent: Boolean): Notification.Builder {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            // Not low: Android can hide those from the lock screen.
            NotificationChannel(CHANNEL, Words.get(this, R.string.monitoring), NotificationManager.IMPORTANCE_DEFAULT).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        val screen = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            // Shown whether or not there is contact, so it must not say that
            // anyone is listening.
            .setContentTitle(
                Words.get(this, if (parent) R.string.parent_on else R.string.nursery_on),
            )
            .setContentText(Words.get(this, R.string.open_to_see))
            .setContentIntent(screen)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_STATUS)
    }

    companion object {
        private const val NOTIFICATION = 1
        private const val CHANNEL = "room"
        private const val PARENT = "parent"
        private const val CAMERA = "camera"
        private const val APP_ALARM = "appAlarm"
        private const val DEAD_MAN = "deadMan"
        private const val REARM = "rearm"

        @Volatile
        private var running: MonitorService? = null
        val isRunning get() = running != null

        fun startNursery(context: Context, camera: Boolean) {
            context.startForegroundService(
                Intent(context, MonitorService::class.java).putExtra(CAMERA, camera),
            )
            NightLog.write(context, "nursery_started", mapOf("camera" to camera))
        }

        fun startParent(context: Context, appAlarm: Int, deadMan: Int, rearm: Int) {
            NightLog.write(
                context,
                "parent_started",
                mapOf(APP_ALARM to appAlarm, DEAD_MAN to deadMan, REARM to rearm),
            )
            context.startForegroundService(
                Intent(context, MonitorService::class.java)
                    .putExtra(PARENT, true)
                    .putExtra(APP_ALARM, appAlarm)
                    .putExtra(DEAD_MAN, deadMan)
                    .putExtra(REARM, rearm),
            )
        }

        fun stop(context: Context) {
            DeadManAlarm.cancel(context)
            context.stopService(Intent(context, MonitorService::class.java))
            context.stopService(Intent(context, AlarmService::class.java))
            NightLog.write(context, "stopped")
        }

        /** Does nothing once monitoring has stopped. */
        fun show(card: StatusCard.Content) {
            running?.card?.show(card)
        }

        fun beat() {
            running?.beat()
        }

        /** The parent is awake and knows. Alarms arm again at the next beat. */
        fun silence(context: Context) {
            DeadManAlarm.cancel(context)
            context.stopService(Intent(context, AlarmService::class.java))
            running?.run {
                quiet()
                watchdog?.disarmed()
            }
            NightLog.write(context, "alarm_silenced", mapOf("cause" to "parent"))
        }
    }
}
