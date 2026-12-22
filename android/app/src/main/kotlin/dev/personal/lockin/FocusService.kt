package dev.personal.lockin

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.*
import android.os.*
import android.view.accessibility.AccessibilityEvent
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.Executors
import org.json.JSONObject

class FocusService : AccessibilityService(), SharedPreferences.OnSharedPreferenceChangeListener {
    companion object {
        @Volatile var connected = false
            private set
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val handler = Handler(Looper.getMainLooper())
    private var foreground = ""
    private var onHome = false
    private lateinit var rules: Rules
    private lateinit var config: JSONObject
    private lateinit var catalog: AppCatalog
    private lateinit var curtain: BlockScreen
    private lateinit var panel: FocusPanel
    private lateinit var history: History
    private val refresh = Runnable { evaluate() }
    private var approved = false
    private var intentAt = 0L
    private var generation = 0
    private var limitDay = LocalDate.now()
    private var limitAt = Long.MAX_VALUE
    private var exhausted = emptySet<String>()
    private var counted = false

    private val changes = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    generation++
                    approved=false
                    counted=false
                    handler.removeCallbacks(refresh)
                    hide()
                    return
                }
                Intent.ACTION_USER_PRESENT -> {
                    history.count("unlocks")
                    morning()
                }
                Intent.ACTION_PACKAGE_ADDED, Intent.ACTION_PACKAGE_REMOVED,
                Intent.ACTION_PACKAGE_CHANGED, "android.telecom.action.DEFAULT_DIALER_CHANGED" ->
                    catalog = AppCatalog(context)
            }
            checkLimit()
            evaluate()
        }
    }

    private fun morning() {
        val today=LocalDate.now().toString()
        val p=preferences()
        val minute=LocalTime.now().toSecondOfDay()/60
        val apps=config.optJSONArray("morningApps").strings()
        if (!config.optBoolean("morning") || apps.isEmpty() ||
            minute !in config.optInt("from",360) until config.optInt("to",600) ||
            p.getString("morningDay","")==today) return
        val end=System.currentTimeMillis()+config.optInt("morningMinutes",60).coerceIn(1,720)*60000L
        p.edit().putString("morningDay",today).putStringSet("morningSelection",apps)
            .putLong("morningEnd",end).apply()
    }

    override fun onServiceConnected() {
        if (connected) return
        curtain = BlockScreen(this,::goHome)
        panel = FocusPanel(this)
        history = History(this)
        catalog = AppCatalog(this)
        connected = true
        preferences().registerOnSharedPreferenceChangeListener(this)
        onSharedPreferenceChanged(preferences(), KEY)
        listen(IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
            addAction("android.telecom.action.DEFAULT_DIALER_CHANGED")
        })
        listen(IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addDataScheme("package")
        })
    }

    private fun listen(filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(changes, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(changes, filter)
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences, key: String?) {
        config=configData()
        rules=runtimeRules()
        hide()
        checkLimit()
        evaluate()
    }

    private fun hide() {
        panel.hide()
        curtain.hide()
        intentAt=0L
    }

    private fun goHome() {
        if (performGlobalAction(GLOBAL_ACTION_HOME)) {
            foreground=""
            generation++
            hide()
            evaluate()
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (!connected || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg=event.packageName?.toString() ?: return
        val cls=event.className?.toString().orEmpty()
        if (pkg==packageName && (curtain.showing || panel.showing) && cls!=MainActivity::class.java.name) return
        if (!unlocked()) {
            hide()
            return
        }
        val home=catalog.isHome(pkg) && !cls.contains("recents",ignoreCase=true)
        if (foreground!=pkg || onHome!=home) {
            hide()
            foreground=pkg
            onHome=home
            approved=false
            counted=false
            checkLimit()
        }
        evaluate()
    }

    // Only read usage when entering an app with a configured limit. Schedule the
    // next check at the deadline, rather than continuously polling the system.
    private fun checkLimit() {
        val request=++generation
        limitDay=LocalDate.now()
        limitAt=Long.MAX_VALUE
        val pkg=foreground
        if (onHome && (config.optJSONObject("limits")?.length() ?: 0) > 0) {
            worker.execute {
                val reached=runCatching { Usage.exhausted(this,System.currentTimeMillis()) }.getOrDefault(emptySet())
                handler.post {
                    if (connected && generation==request) {
                        exhausted=reached
                        evaluate()
                    }
                }
            }
            return
        }
        val minutes=config.optJSONObject("limits")?.optInt(pkg) ?: 0
        if (minutes<=0 || catalog.label(pkg)==null || !unlocked() || !Usage.access(this)) return
        val date=limitDay
        worker.execute {
            val now=System.currentTimeMillis()
            val used=runCatching { Usage.read(this,date,now).times[pkg] ?: 0L }.getOrNull()
            handler.post {
                if (connected && generation==request && used!=null) {
                    limitAt=limitDeadline(now,used,minutes,date.plusDays(1).epoch())
                    evaluate()
                }
            }
        }
    }

    private fun unlocked() = getSystemService(PowerManager::class.java).isInteractive &&
        !getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private fun evaluate() {
        handler.removeCallbacks(refresh)
        val now=System.currentTimeMillis()
        history.update(rules,now)
        if (!unlocked()) {
            hide()
            return
        }
        if (LocalDate.now()!=limitDay) {
            exhausted=emptySet()
            checkLimit()
        }
        val midnight=limitDay.plusDays(1).epoch()
        var next=minOf(rules.boundary(now) ?: Long.MAX_VALUE,midnight)
        val label=catalog.label(foreground)
        val allowed=if (onHome) rules.allowedAt(now) else null
        if (allowed!=null) {
            curtain.hide()
            val focus=rules.decide("",now)
            panel.home(allowed - exhausted,catalog,focus.until ?: next,now,rules.theme,focus.message)
        } else if (label!=null) {
            val decision=rules.decide(foreground,now)
            val limited=limitAt<=now
            if (!limited) next=minOf(next,limitAt)
            if (limited || decision.until!=null) {
                approved=false
                panel.hide()
                intentAt=0L
                if (!counted) history.count("attempts")
                counted=true
                val end=maxOf(decision.until ?: 0, if(limited) midnight else 0L)
                curtain.show(label,end,if(limited) "Daily limit reached. Time for a break." else decision.message,rules.theme)
            } else if (!approved && foreground in config.optJSONArray("intentional").strings()) {
                curtain.hide()
                val elapsed=SystemClock.elapsedRealtime()
                if (intentAt==0L) intentAt=elapsed+10000
                val seconds=((intentAt-elapsed+999)/1000).coerceAtLeast(0)
                panel.intention(foreground,label,seconds,rules.theme,{
                    if (SystemClock.elapsedRealtime()>=intentAt) {
                        approved=true
                        evaluate()
                    }
                },::goHome)
            } else hide()
        } else hide()
        val delay=(next-now).coerceAtLeast(1L)
        handler.postDelayed(refresh,if(curtain.showing || panel.showing) minOf(delay,1000L) else delay)
    }

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        cleanup()
        return false
    }

    override fun onDestroy() {
        cleanup()
        worker.shutdownNow()
        super.onDestroy()
    }

    private fun cleanup() {
        if (!connected) return
        generation++
        connected=false
        handler.removeCallbacksAndMessages(null)
        preferences().unregisterOnSharedPreferenceChangeListener(this)
        unregisterReceiver(changes)
        hide()
    }
}
