package dev.personal.lockin

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.*
import android.os.*
import android.view.accessibility.AccessibilityEvent

class FocusService : AccessibilityService(), SharedPreferences.OnSharedPreferenceChangeListener {
    companion object {
        @Volatile var connected = false
            private set
    }

    private val handler = Handler(Looper.getMainLooper())
    private var foreground = ""
    private lateinit var rules: Rules
    private lateinit var catalog: AppCatalog
    private lateinit var curtain: BlockScreen
    private val refresh = Runnable { evaluate() }

    private val changes = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    handler.removeCallbacks(refresh)
                    curtain.hide()
                    return
                }
                Intent.ACTION_PACKAGE_ADDED, Intent.ACTION_PACKAGE_REMOVED,
                Intent.ACTION_PACKAGE_CHANGED, "android.telecom.action.DEFAULT_DIALER_CHANGED" ->
                    catalog = AppCatalog(context)
            }
            evaluate()
        }
    }

    override fun onServiceConnected() {
        if (connected) return
        curtain = BlockScreen(this) {
            if (performGlobalAction(GLOBAL_ACTION_HOME)) {
                foreground = ""
                evaluate()
            }
        }
        catalog = AppCatalog(this)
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
        connected = true
    }

    private fun listen(filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(changes, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(changes, filter)
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences, key: String?) {
        rules = readRules(prefs.getString(KEY, "{}") ?: "{}")
        curtain.hide()
        evaluate()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (!connected || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        // Ignore the overlay's own window. A real LockIn activity remains accessible.
        if (pkg == packageName && curtain.showing && event.className != MainActivity::class.java.name) return
        if (!unlocked()) {
            curtain.hide()
            return
        }
        if (pkg != foreground) curtain.hide()
        foreground = pkg
        evaluate()
    }

    private fun unlocked() = getSystemService(PowerManager::class.java).isInteractive &&
        !getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private fun evaluate() {
        handler.removeCallbacks(refresh)
        val label = catalog.label(foreground)
        if (!unlocked() || label == null) {
            curtain.hide()
            return
        }
        val now = System.currentTimeMillis()
        val decision = rules.decide(foreground, now)
        if (decision.until == null) {
            curtain.hide()
        } else {
            curtain.show(label, decision.until, decision.message, rules.theme)
        }
        // Sleep until a rule boundary. Only a visible countdown needs second ticks.
        decision.nextChange?.let {
            val delay = (it - now).coerceAtLeast(1)
            handler.postDelayed(refresh, if (curtain.showing) minOf(delay, 1000L) else delay)
        }
    }

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        cleanup()
        return false
    }

    override fun onDestroy() {
        cleanup()
        super.onDestroy()
    }

    private fun cleanup() {
        if (!connected) return
        connected = false
        handler.removeCallbacksAndMessages(null)
        preferences().unregisterOnSharedPreferenceChangeListener(this)
        unregisterReceiver(changes)
        curtain.hide()
    }
}
