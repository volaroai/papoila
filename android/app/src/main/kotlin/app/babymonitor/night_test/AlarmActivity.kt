package app.babymonitor.night_test

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.content.res.ColorStateList
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.util.Date
import kotlin.math.min

/**
 * The yellow screen of the alarm, for when the app itself may be gone.
 *
 * It only shows and silences. The sound belongs to [AlarmService], in another
 * process, and goes on whatever happens here.
 */
class AlarmActivity : Activity() {
    private val heardAgain = object : BroadcastReceiver() {
        // The sound has stopped, and "Not listening" is no longer true.
        override fun onReceive(context: Context, intent: Intent) = finishAndRemoveTask()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Until someone answers it, a dark screen would only hide the button.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        setContentView(
            try {
                designed()
            } catch (error: Throwable) {
                plain()
            },
        )
        val filter = IntentFilter(HEARD_AGAIN)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(heardAgain, filter, RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(heardAgain, filter)
        }
    }

    override fun onDestroy() {
        unregisterReceiver(heardAgain)
        super.onDestroy()
    }

    private fun silence() {
        stopService(Intent(this, AlarmService::class.java))
        sendBroadcast(Intent(this, SilenceReceiver::class.java))
        finishAndRemoveTask()
    }

    private fun designed(): View {
        val side = dp(24)
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(side, dp(20), side, dp(20))
            addView(headline(Words.get(context, R.string.not_listening)))
            addView(words(unheard(), 26f, 700).apply { setPadding(0, dp(20), 0, dp(24)) })
            addView(View(context), LinearLayout.LayoutParams(0, 0, 1f))
            addView(words(Words.get(context, R.string.go_to_nursery), 24f, 700))
            addView(words(Words.get(context, R.string.open_to_see), 19f, 400).apply { setPadding(0, dp(6), 0, 0) })
        }
        val button = words(Words.get(this, R.string.going), 21f, 700).apply {
            setTextColor(getColor(R.color.lost_contact))
            gravity = Gravity.CENTER
            minHeight = dp(88)
            setPadding(dp(20), dp(12), dp(20), dp(12))
            background = RippleDrawable(
                ColorStateList.valueOf(getColor(R.color.lost_contact)),
                GradientDrawable().apply {
                    setColor(getColor(R.color.lost_contact_ink))
                    cornerRadius = dp(28).toFloat()
                },
                null,
            )
            // Read out as a button, which its class does not say.
            accessibilityDelegate = object : View.AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(
                    host: View,
                    info: android.view.accessibility.AccessibilityNodeInfo,
                ) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = Button::class.java.name
                }
            }
            setOnClickListener { silence() }
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.lost_contact))
            // Only the words scroll. The button is always in reach.
            addView(
                ScrollView(context).apply {
                    isFillViewport = true
                    addView(column)
                },
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f),
            )
            addView(
                button,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { setMargins(side, 0, side, dp(24)) },
            )
            setOnApplyWindowInsetsListener { view, insets ->
                if (Build.VERSION.SDK_INT >= 30) {
                    val bars = insets.getInsets(
                        WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
                    )
                    view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                } else {
                    @Suppress("DEPRECATION")
                    view.setPadding(
                        insets.systemWindowInsetLeft,
                        insets.systemWindowInsetTop,
                        insets.systemWindowInsetRight,
                        insets.systemWindowInsetBottom,
                    )
                }
                insets
            }
        }
    }

    private fun unheard(): String {
        val at = LastContact.get(this) ?: return Words.get(this, R.string.unheard)
        return Words.get(this, R.string.unheard_since)
            .format(DateFormat.getTimeFormat(Words.speaking(this)).format(Date(at)))
    }

    /** As large as fits without breaking a word. */
    private fun headline(text: String) = words(text, 0f, 800).apply {
        val room = resources.displayMetrics.widthPixels - 2 * dp(24)
        val measure = Paint(paint).apply { textSize = 100f; letterSpacing = -.04f }
        val widest = text.split(' ').maxOf { measure.measureText(it) }
        letterSpacing = -.04f
        setLineSpacing(0f, .84f)
        setTextSize(TypedValue.COMPLEX_UNIT_PX, min(dp(82).toFloat(), room * .97f / widest * 100))
    }

    private fun words(text: String, size: Float, weight: Int) = TextView(this).apply {
        this.text = text
        textSize = size
        typeface = font(weight)
        setTextColor(getColor(R.color.lost_contact_ink))
    }

    /** The app's own font, from inside the app package. */
    private fun font(weight: Int): Typeface =
        runCatching {
            Typeface.Builder(assets, "flutter_assets/assets/fonts/AtkinsonHyperlegibleNext.ttf")
                .setFontVariationSettings("'wght' $weight")
                .build()
        }.getOrNull() ?: if (weight >= 700) Typeface.DEFAULT_BOLD else Typeface.DEFAULT

    private fun dp(size: Int) = (size * resources.displayMetrics.density).toInt()

    /** Nothing here that could fail. */
    private fun plain(): View {
        val message = TextView(this).apply {
            text = Words.get(context, R.string.not_listening)
            textSize = 40f
            setTextColor(BLACK)
            gravity = Gravity.CENTER
        }
        val silence = Button(this).apply {
            text = Words.get(context, R.string.silence)
            textSize = 28f
            setOnClickListener { silence() }
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(YELLOW)
            addView(message)
            addView(silence)
        }
    }

    companion object {
        /** Sent when contact is back while this may still be on screen. */
        const val HEARD_AGAIN = "app.babymonitor.night_test.HEARD_AGAIN"
        private const val BLACK = 0xFF000000.toInt()
        private const val YELLOW = 0xFFFFD92E.toInt()
    }
}
