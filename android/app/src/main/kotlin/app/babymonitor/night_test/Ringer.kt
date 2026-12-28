package app.babymonitor.night_test

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Vibrator
import android.os.VibrationEffect
import kotlin.math.PI
import kotlin.math.sin

/** Alarm sound, vibration and the notification that opens over the lock screen. */
class Ringer(private val context: Context) {
    private var track: AudioTrack? = null

    val isRinging get() = track != null

    @Synchronized
    fun start() {
        if (track != null) return
        val samples = tone()
        track = AudioTrack.Builder()
            .setAudioAttributes(ALARM)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(samples.size * 2)
            .build()
            .apply {
                write(samples, 0, samples.size)
                setLoopPoints(0, samples.size, -1)
                play()
            }
        context.getSystemService(Vibrator::class.java)
            .vibrate(VibrationEffect.createWaveform(longArrayOf(0, 600, 400), 0), ALARM)
        val audio = context.getSystemService(AudioManager::class.java)
        NightLog.write(
            context,
            "ringing",
            mapOf(
                "volume" to audio.getStreamVolume(AudioManager.STREAM_ALARM),
                "maxVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_ALARM),
            ),
        )
    }

    @Synchronized
    fun stop() {
        track?.release()
        track = null
        context.getSystemService(Vibrator::class.java).cancel()
    }

    companion object {
        const val NOTIFICATION = 2
        private const val CHANNEL = "alarm"
        private const val RATE = 44100
        private val ALARM = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        /** The alarm waits for this, so the look must never cost the sound. */
        fun notification(context: Context): Notification {
            val plain = builder(context)
            return try {
                builder(context)
                    .setColor(context.getColor(R.color.lost_contact))
                    .setColorized(true)
                    .build()
            } catch (error: Throwable) {
                plain.build()
            }
        }

        private fun builder(context: Context): Notification.Builder {
            // Silent, because Ringer makes the sound itself and loops it.
            val channel = NotificationChannel(CHANNEL, Words.get(context, R.string.alarm), NotificationManager.IMPORTANCE_HIGH)
            channel.setSound(null, null)
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
            val screen = PendingIntent.getActivity(
                context, 1, Intent(context, AlarmActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
            )
            val alarm = Notification.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification_alarm)
                .setContentTitle(Words.get(context, R.string.alarm_title))
                .setContentText(Words.get(context, R.string.alarm_text))
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setFullScreenIntent(screen, true)
                .setContentIntent(screen)
                .setOngoing(true)
            // Android 12 and later hold a service's notification back for ten
            // seconds, and the alarm screen with it.
            if (Build.VERSION.SDK_INT >= 31) {
                alarm.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return alarm
        }

        /** Two rising beeps and a pause, one second long. */
        private fun tone() = ShortArray(RATE) { i ->
            val time = i.toDouble() / RATE
            val pitch = when {
                time < 0.2 -> 880.0
                time in 0.25..0.45 -> 1320.0
                else -> 0.0
            }
            (sin(2 * PI * pitch * time) * 0.9 * Short.MAX_VALUE).toInt().toShort()
        }
    }
}
