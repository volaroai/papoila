package app.babymonitor.night_test

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Settings

/**
 * The alarm that rings unless someone keeps postponing it.
 *
 * It is held by Android, not by this app, and uses the alarm-clock kind
 * because that is the one Doze never delays.
 */
object DeadManAlarm {
    private const val PLANNED = "planned"
    private const val MONITORING = "monitoring"
    private const val BOOT = "boot"

    fun arm(context: Context, seconds: Int) {
        val planned = System.currentTimeMillis() + seconds * 1000L
        val screen = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        context.getSystemService(AlarmManager::class.java)
            .setAlarmClock(AlarmManager.AlarmClockInfo(planned, screen), pending(context, planned))
        state(context).edit()
            .putBoolean(MONITORING, true)
            .putInt(BOOT, bootCount(context))
            .apply()
        NightLog.write(context, "deadman_armed", mapOf("for" to planned))
    }

    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(pending(context, 0))
        state(context).edit().putBoolean(MONITORING, false).apply()
    }

    /** True if monitoring was on and nobody turned it off. */
    fun wasMonitoring(context: Context) = state(context).getBoolean(MONITORING, false)

    /** True if the phone has restarted since the alarm was last set. */
    fun restartedSince(context: Context) =
        state(context).getInt(BOOT, 0) != bootCount(context)

    private fun bootCount(context: Context) =
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)

    fun planned(intent: Intent) = intent.getLongExtra(PLANNED, 0)

    private fun state(context: Context) = context.createDeviceProtectedStorageContext()
        .getSharedPreferences("dead_man", Context.MODE_PRIVATE)

    private fun pending(context: Context, planned: Long) = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, DeadManReceiver::class.java).putExtra(PLANNED, planned),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

class DeadManReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val late = System.currentTimeMillis() - DeadManAlarm.planned(intent)
        NightLog.write(context, "deadman_fired", mapOf("lateMs" to late))
        context.startForegroundService(Intent(context, AlarmService::class.java))
    }
}

/**
 * A restart or an app update clears every alarm and ends monitoring. Neither
 * can be undone from the background, so the only honest response is to ring.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!DeadManAlarm.wasMonitoring(context)) return
        // Android can deliver the boot message minutes late, when a new night
        // has already started.
        val updated = intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        if (!updated && !DeadManAlarm.restartedSince(context)) return
        NightLog.write(context, "monitoring_lost", mapOf("cause" to intent.action))
        // Through the alarm clock, because Android limits what a service may
        // do when a boot broadcast starts it.
        DeadManAlarm.arm(context, 5)
    }
}

class SilenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = MonitorService.silence(context)
}
