package dev.personal.lockin

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.widget.*
import java.util.Locale

/** Temporary home and intention screens. System gestures remain available. */
class FocusPanel(private val context: Context) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private val pm = context.packageManager
    private var root: ScrollView? = null
    private lateinit var timer: TextView
    private lateinit var action: Button
    private var key = ""
    private var chosen = false
    private var ink = 0
    private var accent = 0
    private var bg = 0
    val showing get() = root != null
    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

    private fun line(parent: LinearLayout, label: String, size: Float, color: Int = ink) =
        TextView(context).apply {
            text = label
            gravity = Gravity.CENTER
            textSize = size
            setTextColor(color)
            setPadding(0,dp(8),0,dp(8))
            parent.addView(this,-1,-2)
        }

    private fun button(parent: LinearLayout, title: String, onTap: () -> Unit) =
        Button(context).apply {
            text = title
            isAllCaps = false
            textSize = 16f
            setTextColor(ink)
            background = GradientDrawable().apply {
                setColor(accent and 0xffffff or 0x19000000)
                cornerRadius = dp(18).toFloat()
            }
            setOnClickListener { onTap() }
            parent.addView(this, LinearLayout.LayoutParams(-1,-2).apply {topMargin=dp(10)})
        }

    private fun render(id: String, theme: String, content: (LinearLayout)->Unit) {
        if (showing && id == key) return
        hide()
        val night = context.resources.configuration.uiMode and
            Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        val dark = theme=="dark" || (theme=="system" && night)
        ink=Color.parseColor(if(dark) "#E5F4EB" else "#182E27")
        accent=Color.parseColor(if(dark) "#A8D5BA" else "#155544")
        bg=Color.parseColor(if(dark) "#101915" else "#F7F9F7")
        val scroll = ScrollView(context).apply { setBackgroundColor(bg); isFillViewport=true }
        val column = LinearLayout(context).apply {
            orientation=LinearLayout.VERTICAL
            gravity=Gravity.CENTER
            setPadding(dp(24),dp(40),dp(24),dp(40))
        }
        scroll.addView(column)
        column.addView(ImageView(context).apply {
            setImageResource(R.mipmap.lockin)
        },dp(66),dp(66))
        line(column,"L O C K I N",14f,accent).typeface=Typeface.DEFAULT_BOLD
        content(column)
        val params = WindowManager.LayoutParams(-1,-1,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,PixelFormat.OPAQUE)
        params.title="LockIn panel"
        try {
            manager.addView(scroll,params)
            root=scroll
            key=id
        } catch (_: WindowManager.BadTokenException) {
            hide()
        }
    }

    private fun open(intent: Intent?) {
        try {
            context.startActivity(requireNotNull(intent).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            Toast.makeText(context,"App unavailable",Toast.LENGTH_SHORT).show()
        }
    }

    fun home(apps: Set<String>, catalog: AppCatalog, until: Long, now: Long, theme: String) {
        render("home:$apps:$theme",theme) { parent ->
            line(parent,"Full phone",22f)
            timer=line(parent,"",40f,accent).apply { fontFeatureSettings="tnum" }
            line(parent,"Available apps",16f)
            button(parent,"Phone") { open(Intent(Intent.ACTION_DIAL)) }
            for(pkg in apps.sortedBy { catalog.label(it) }) {
                val label=catalog.label(pkg) ?: continue
                button(parent,label) { open(pm.getLaunchIntentForPackage(pkg)) }.apply {
                    val icon=runCatching { pm.getApplicationIcon(pkg) }.getOrNull()
                    icon?.setBounds(0,0,dp(28),dp(28))
                    setPadding(dp(14),dp(8),dp(42),dp(8))
                    setCompoundDrawablesRelative(icon,null,null,null)
                }
            }
            button(parent,"Open LockIn") { open(pm.getLaunchIntentForPackage(context.packageName)) }
            button(parent,"Android settings") { open(Intent(Settings.ACTION_SETTINGS)) }
        }
        val s=(until-now+999)/1000
        timer.text=String.format(Locale.ROOT,"%02d:%02d:%02d",s/3600,s/60%60,s%60)
    }

    fun intention(pkg: String, label: String, seconds: Long, theme: String, proceed: ()->Unit, back: ()->Unit) {
        render("intent:$pkg",theme) { parent ->
            chosen=false
            line(parent,"Why open $label?",25f).typeface=Typeface.DEFAULT_BOLD
            val group=RadioGroup(context)
            for (answer in listOf("Reply to a message","Check something specific","Learn something","I am just bored")) {
                group.addView(RadioButton(context).apply {
                    text=answer
                    textSize=16f
                    setTextColor(ink)
                    minHeight=dp(52)
                })
            }
            parent.addView(group,-1,-2)
            action=button(parent,"Continue",proceed)
            group.setOnCheckedChangeListener { _, id ->
                chosen=id!=-1
                if(seconds<=0) action.isEnabled=chosen
            }
            button(parent,"Back to Home",back)
        }
        action.text=if(seconds>0) "Continue in ${seconds}s" else "Continue"
        action.isEnabled=seconds<=0 && chosen
        action.alpha=if(action.isEnabled) 1f else .5f
    }

    fun hide() {
        root?.let { manager.removeViewImmediate(it) }
        root=null
        key=""
    }
}
