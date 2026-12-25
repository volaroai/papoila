package app.babymonitor.night_test

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.SystemClock
import io.flutter.plugin.common.MethodCall
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/**
 * What the lock screen says about the room.
 *
 * The app sends the words for now and for each later moment at which silence
 * changes their meaning. This moves on to them by the clock, on its own thread,
 * so a frozen app cannot leave "Listening" on the lock screen.
 */
class StatusCard(
    private val context: Context,
    private val id: Int,
    private val base: () -> Notification.Builder,
) {
    /** One thing to say, from [after] milliseconds onwards. */
    data class Stage(val after: Long, val look: String, val title: String, val detail: String)

    class Content(val contactAt: Long?, val stages: List<Stage>) {
        fun stage(age: Long): Stage = stages.last { it.after <= age || it === stages.first() }

        /** Milliseconds until the words change, or null if they never do. */
        fun untilNext(age: Long): Long? =
            stages.firstOrNull { it.after > age }?.let { it.after - age }

        companion object {
            fun from(call: MethodCall) = Content(
                contactAt = call.argument<Number>("contactAt")?.toLong(),
                stages = call.argument<List<Map<String, Any>>>("stages")!!.map {
                    Stage(
                        after = (it["after"] as Number).toLong(),
                        look = it["look"] as String,
                        title = it["title"] as String,
                        detail = it["detail"] as String,
                    )
                },
            )
        }
    }

    private val clock = Executors.newSingleThreadScheduledExecutor()
    private var next: ScheduledFuture<*>? = null
    private var content: Content? = null
    private var receivedAt = 0L
    private var shown: List<Any?>? = null
    private var remembered: Long? = null
    private var lost = false
    private var closed = false

    init {
        LastContact.forget(context)
    }

    @Synchronized
    fun show(content: Content) {
        if (closed) return
        this.content = content
        receivedAt = SystemClock.elapsedRealtime()
        refresh()
    }

    /** After this nothing is drawn, so no card can outlive the monitoring. */
    @Synchronized
    fun close() {
        closed = true
        clock.shutdownNow()
        LastContact.forget(context)
    }

    // An exception here must not end the monitoring, on whichever thread.
    @Synchronized
    private fun refresh() {
        if (closed) return
        try {
            val content = content ?: return
            val age = SystemClock.elapsedRealtime() - receivedAt
            next?.cancel(false)
            next = content.untilNext(age)?.let {
                clock.schedule(::refresh, it, TimeUnit.MILLISECONDS)
            }
            draw(content.stage(age), content.contactAt)
        } catch (error: Exception) {
            NightLog.write(context, "card_error", mapOf("error" to error.toString()))
        }
    }

    private fun draw(stage: Stage, contactAt: Long?) {
        val minute = contactAt?.div(60_000)
        if (contactAt != null && minute != remembered) {
            LastContact.remember(context, contactAt)
            remembered = minute
        }
        val now = listOf(stage.look, stage.title, stage.detail, minute)
        if (now == shown) return
        val yellow = stage.look == LOST
        context.getSystemService(NotificationManager::class.java).notify(
            id,
            base()
                .setContentTitle(stage.title)
                .setContentText(stage.detail)
                .setStyle(Notification.BigTextStyle().bigText(stage.detail))
                .setLargeIcon(picture(stage.look))
                .setColor(context.getColor(if (yellow) R.color.lost_contact else R.color.night_card))
                .setColorized(true)
                // Android shows how long ago this was, and keeps counting even
                // if this whole process is frozen.
                .setShowWhen(contactAt != null)
                .setWhen(contactAt ?: 0)
                .build(),
        )
        shown = now
        val lostNow = yellow || stage.look == LOST_DIM
        if (lost && !lostNow) {
            context.sendBroadcast(Intent(AlarmActivity.HEARD_AGAIN).setPackage(context.packageName))
        }
        lost = lostNow
    }

    /** The same shapes as in the app: only a room that is heard has a circle. */
    private fun picture(look: String): Bitmap {
        val bitmap = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val middle = SIZE / 2f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        when (look) {
            LISTENING, LOUD -> {
                paint.color = context.getColor(if (look == LOUD) R.color.loud else R.color.listening)
                paint.alpha = 71
                canvas.drawCircle(middle, middle, middle, paint)
                paint.alpha = 255
                // Louder fills more of the picture.
                canvas.drawCircle(middle, middle, middle * if (look == LOUD) .92f else .76f, paint)
            }
            LOST, LOST_DIM -> context.getDrawable(R.drawable.not_hearing)!!.run {
                setTint(
                    context.getColor(
                        if (look == LOST) R.color.lost_contact_ink else R.color.lost_contact,
                    ),
                )
                setBounds(0, 0, SIZE, SIZE)
                draw(canvas)
            }
            // Also anything unknown: a card in doubt must not reassure.
            else -> {
                paint.color = context.getColor(R.color.lost_contact)
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = SIZE * .1f
                val ring = RectF(0f, 0f, SIZE.toFloat(), SIZE.toFloat())
                ring.inset(paint.strokeWidth, paint.strokeWidth)
                repeat(6) { canvas.drawArc(ring, it * 60f, 34f, false, paint) }
            }
        }
        return bitmap
    }

    companion object {
        private const val SIZE = 192
        private const val LISTENING = "listening"
        private const val LOUD = "loud"
        private const val LOST = "lost"
        private const val LOST_DIM = "lostDim"
    }
}
