package dev.personal.lockin

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.WindowManager
import android.widget.*
import java.text.SimpleDateFormat
import java.util.*

class BlockScreen(private val context: Context, private val home: () -> Unit) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private var root: ScrollView? = null
    private lateinit var countdown: TextView
    private lateinit var reminder: TextView
    private lateinit var finish: TextView
    val showing get() = root != null
    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

    fun show(label: String, end: Long, message: String, theme: String) {
        if (!showing) {
            val systemDark = context.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            val dark = theme == "dark" || (theme == "system" && systemDark)
            val bg = Color.parseColor(if (dark) "#101915" else "#F7F9F7")
            val ink = Color.parseColor(if (dark) "#E5F4EB" else "#182E27")
            val accent = Color.parseColor(if (dark) "#A8D5BA" else "#155544")
            val scroll = ScrollView(context).apply {
                setBackgroundColor(bg)
                isFillViewport = true
            }
            val column = LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                setPadding(dp(24), dp(48), dp(24), dp(48))
            }
            scroll.addView(column)
            fun line(value: String, size: Float, color: Int = ink) = TextView(context).apply {
                text = value
                textSize = size
                setTextColor(color)
                gravity = Gravity.CENTER
                setPadding(0, dp(8), 0, dp(8))
                column.addView(this)
            }
            column.addView(ImageView(context).apply {
                setImageResource(R.drawable.lockin)
                background = GradientDrawable().apply {
                    setColor(bg)
                    cornerRadius = dp(15).toFloat()
                }
                clipToOutline = true
            }, dp(60), dp(60))
            line("L O C K I N", 14f, accent).typeface = Typeface.DEFAULT_BOLD
            line("Stay focused.", 30f).typeface = Typeface.DEFAULT_BOLD
            line("$label is blocked", 18f)
            countdown = line("", 44f, accent).apply {
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                fontFeatureSettings = "tnum"
                maxLines = 1
                setAutoSizeTextTypeUniformWithConfiguration(18, 48, 1, android.util.TypedValue.COMPLEX_UNIT_SP)
                layoutParams = LinearLayout.LayoutParams(-1, dp(88))
            }
            finish = line("", 16f)
            reminder = line("", 18f).apply { setPadding(0, dp(28), 0, dp(32)) }
            column.addView(Button(context).apply {
                text = "Back to Home"
                isAllCaps = false
                textSize = 17f
                setTextColor(bg)
                background = GradientDrawable().apply {
                    setColor(accent)
                    cornerRadius = dp(28).toFloat()
                }
                setOnClickListener { home() }
            }, -1, dp(56))
            val params = WindowManager.LayoutParams(-1, -1,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.OPAQUE)
            params.title = "LockIn focus"
            try {
                manager.addView(scroll, params)
                root = scroll
            } catch (_: WindowManager.BadTokenException) {
                return
            }
        }
        val seconds = ((end - System.currentTimeMillis() + 999) / 1000).coerceAtLeast(0)
        countdown.text = String.format(Locale.ROOT, "%02d:%02d:%02d", seconds/3600, seconds/60%60, seconds%60)
        finish.text = "Available " + SimpleDateFormat("EEE, d MMM 'at' HH:mm", Locale.getDefault()).format(Date(end))
        reminder.text = message
    }

    fun hide() {
        root?.let { manager.removeViewImmediate(it) }
        root = null
    }
}
