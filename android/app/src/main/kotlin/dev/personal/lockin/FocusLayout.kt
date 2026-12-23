package dev.personal.lockin

import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.*
import java.text.SimpleDateFormat
import java.util.*

/** Shared timer, reminder and controls for the two system overlays. */
class FocusLayout(context: Context, theme: String, status: String) : ScrollView(context) {
    private val mint = Color.parseColor("#C7F5D9")
    private val evergreen = Color.parseColor("#103F34")
    private val content = LinearLayout(context)
    private val timer: TextView
    private val finish: TextView
    private val reminder: TextView
    private val date: TextView
    private val path = Path()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var lastMinute = -1L
    private var lastEnd = -1L
    private val timeFormat = SimpleDateFormat("HH:mm", Locale.getDefault())
    private val dateFormat = SimpleDateFormat("EEE · d MMM", Locale.getDefault())
    private val numberLocale = Locale.ROOT

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun rounded(fill: Int, radius: Int) = GradientDrawable().apply {
        setColor(fill)
        cornerRadius = dp(radius).toFloat()
    }

    private fun label(parent: LinearLayout, value: String, size: Float, color: Int = Color.WHITE) =
        TextView(context).apply {
            text = value
            textSize = size
            gravity = Gravity.CENTER
            setTextColor(color)
            parent.addView(this, -1, -2)
        }

    private fun gap(weight: Float) {
        content.addView(Space(context), LinearLayout.LayoutParams(-1, dp(18), weight))
    }

    init {
        val systemDark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
            Configuration.UI_MODE_NIGHT_YES
        val dark = theme == "dark" || (theme == "system" && systemDark)
        val colors = if (dark) listOf("#102F28","#143D34","#0A211C")
            else listOf("#155544","#237660","#0D493C")
        background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
            colors.map { Color.parseColor(it) }.toIntArray())
        isFillViewport = true
        setWillNotDraw(false)
        content.apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(22), dp(36), dp(22), dp(32))
        }
        addView(content)
        val header = LinearLayout(context).apply { gravity = Gravity.CENTER_VERTICAL }
        content.addView(header, -1, -2)
        header.addView(ImageView(context).apply { setImageResource(R.mipmap.lockin) },dp(44),dp(44))
        label(header,"LockIn",21f).apply {
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.START
            setPadding(dp(4),0,0,0)
            layoutParams = LinearLayout.LayoutParams(0,-2,1f)
        }
        label(header,status,13f,mint).apply {
            background = rounded(0x20FFFFFF,20)
            setPadding(dp(14),dp(7),dp(14),dp(7))
            layoutParams = LinearLayout.LayoutParams(-2,-2)
        }
        gap(1f)
        date = label(content,"",13f,mint).apply { letterSpacing = .13f }
        timer = label(content,"",75f).apply {
            typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
            fontFeatureSettings = "tnum"
            letterSpacing = -.04f
            maxLines = 1
            setAutoSizeTextTypeUniformWithConfiguration(18,84,1,TypedValue.COMPLEX_UNIT_SP)
            layoutParams = LinearLayout.LayoutParams(-1,dp(104))
        }
        finish = label(content,"",15f,mint)
        gap(1f)
        reminder = label(content,"",20f).apply {
            setLineSpacing(0f,1.25f)
            setPadding(dp(12),0,dp(12),0)
        }
        gap(1.25f)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        path.reset()
        path.moveTo(0f,h*.40f)
        path.cubicTo(w*.37f,h*.44f,w*.38f,h*.61f,w,h*.385f)
        path.lineTo(w,h)
        path.lineTo(0f,h)
        path.close()
        paint.color = 0x22052C25
        canvas.drawPath(path,paint)
        path.reset()
        path.moveTo(0f,h*.52f)
        path.cubicTo(w*.33f,h*.55f,w*.68f,h*.38f,w,h*.48f)
        path.lineTo(w,h)
        path.lineTo(0f,h)
        path.close()
        paint.color = 0x30072622
        canvas.drawPath(path,paint)
    }

    fun update(now: Long, end: Long, message: String, mode: String) {
        val s = ((end-now+999)/1000).coerceAtLeast(0)
        timer.text = String.format(numberLocale,"%02d:%02d:%02d",s/3600,s/60%60,s%60)
        if (lastMinute != now/60000 || lastEnd != end) {
            lastMinute = now/60000
            lastEnd = end
            date.text = dateFormat.format(Date(now)).uppercase(Locale.getDefault())
            val day = if (dateFormat.format(Date(now)) == dateFormat.format(Date(end))) ""
                else dateFormat.format(Date(end)) + " · "
            finish.text = "$mode  ·  $day" + timeFormat.format(Date(end))
        }
        if (reminder.text != message) reminder.text = message
    }

    private fun panel(title: String) = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded(0x24FFFFFF,26).apply { setStroke(dp(1),0x38FFFFFF) }
        setPadding(dp(14),dp(18),dp(14),dp(14))
        content.addView(this,-1,-2)
        label(this,title,17f).typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    }

    fun blocked(name: String, home: () -> Unit) {
        val card = panel("$name is blocked")
        label(card,"Stay focused.",15f,mint).setPadding(0,dp(6),0,dp(18))
        card.addView(Button(context).apply {
            text = "Back to Home"
            textSize = 17f
            isAllCaps = false
            background = rounded(Color.parseColor("#F4FFF5"),28)
            setTextColor(evergreen)
            setOnClickListener { home() }
        },-1,dp(56))
        gap(.45f)
    }

    private fun shortcut(row: LinearLayout, name: String, icon: Drawable?, action: () -> Unit) {
        val button = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            contentDescription = name
            isFocusable = true
            setOnClickListener { action() }
            setPadding(dp(2),dp(10),dp(2),dp(4))
        }
        row.addView(button,LinearLayout.LayoutParams(0,-2,1f))
        button.addView(ImageView(context).apply {
            setImageDrawable(icon)
            background = rounded(Color.parseColor("#F4FFF5"),26)
            setPadding(dp(8),dp(8),dp(8),dp(8))
        },dp(50),dp(50))
        label(button,name,13f).setPadding(0,dp(6),0,0)
    }

    fun home(apps: Set<String>, catalog: AppCatalog, open: (String)->Unit) {
        val pm = context.packageManager
        val names = apps.filter { catalog.visibleLabel(it)!=null }.sortedBy { catalog.visibleLabel(it) }
        if (names.isNotEmpty()) {
            val card = panel("Available apps")
            for (group in names.chunked(3)) {
                val row = LinearLayout(context)
                card.addView(row,-1,-2)
                for (pkg in group) {
                    val icon = runCatching { pm.getApplicationIcon(pkg) }.getOrNull()
                    shortcut(row,catalog.visibleLabel(pkg) ?: pkg,icon) { open(pkg) }
                }
            }
        }
        val controls = LinearLayout(context)
        controls.setPadding(0,dp(16),0,0)
        content.addView(controls,-1,-2)
        fun glyph(id: Int) = context.getDrawable(id)?.mutate()?.apply { setTint(evergreen) }
        shortcut(controls,"Phone",glyph(android.R.drawable.ic_menu_call)) { open("@phone") }
        shortcut(controls,"Settings",glyph(android.R.drawable.ic_menu_preferences)) { open("@settings") }
        shortcut(controls,"Statistics",glyph(R.drawable.ic_stats)) { open("@statistics") }
    }
}
