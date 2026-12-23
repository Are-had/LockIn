package dev.personal.lockin

import android.content.Intent
import android.os.SystemClock
import java.time.LocalDate
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var requestedAt: Long? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun pause() {
        val now = System.currentTimeMillis()
        val rules = runtimeRules()
        check(rules.active(now).isNotEmpty())
        if (configData().optBoolean("strict",true)) {
            val age = SystemClock.elapsedRealtime() - (requestedAt ?: error("Wait first"))
            check(age in 60000L..300000L)
        }
        val state = breakState().begin(LocalDate.now().toString(),now)
        requestedAt = null
        preferences().edit().putString("pauseDay",state.usedOn).putLong("pauseEnd",state.end).apply()
    }

    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lockin/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connected" -> result.success(FocusService.connected)
                    "state" -> result.success(stateMap())
                    "focusPage" -> {
                        val page = intent.getStringExtra("focusPage")
                        intent.removeExtra("focusPage")
                        result.success(page)
                    }
                    "resumeFocus" -> {
                        // Only the expiry changes. Keep pauseDay even after a restart.
                        preferences().edit().remove("pauseEnd").apply()
                        result.success(stateMap())
                    }
                    "beginPause" -> {
                        requestedAt = SystemClock.elapsedRealtime()
                        result.success(null)
                    }
                    "pause" -> try {
                        pause()
                        result.success(stateMap())
                    } catch (e: Exception) {
                        result.error("pause","The pause is unavailable or has expired.",null)
                    }
                    "open" -> try {
                        val pkg = call.arguments as String
                        val now = System.currentTimeMillis()
                        val intent = when(pkg) {
                            "@phone" -> Intent(Intent.ACTION_DIAL)
                            "@settings" -> Intent(Settings.ACTION_SETTINGS)
                            else -> {
                                check(runtimeRules().allowedAt(now)?.contains(pkg) == true)
                                packageManager.getLaunchIntentForPackage(pkg) ?: error("Not installed")
                            }
                        }
                        startActivity(intent)
                        result.success(null)
                    } catch(e: Exception) {
                        result.error("open","App unavailable",null)
                    }
                    "permissions", "usageSettings" -> try {
                        startActivity(Intent(if (call.method=="permissions") Settings.ACTION_ACCESSIBILITY_SETTINGS else Settings.ACTION_USAGE_ACCESS_SETTINGS))
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("settings", e.message, null)
                    }
                    "load", "save", "apps", "available", "report", "reset" -> worker.execute {
                        try {
                            val value: Any? = when (call.method) {
                                "reset" -> {
                                    check(runtimeRules().active(System.currentTimeMillis()).isEmpty())
                                    getSharedPreferences("history",MODE_PRIVATE).edit().clear().commit()
                                    // Retain today's consumed pause and morning trigger to prevent a second one.
                                    preferences().edit().remove(KEY).remove("morningSelection")
                                        .remove("morningEnd").remove("pauseEnd").commit()
                                    null
                                }
                                "available" -> {
                                    val now=System.currentTimeMillis()
                                    val allowed=runtimeRules().allowedAt(now).orEmpty()
                                    AppCatalog(applicationContext).list(allowed - Usage.exhausted(this,now), shortcuts = true)
                                }
                                "report" -> Usage.report(applicationContext)
                                "load" -> preferences().getString(KEY, "{}")
                                "save" -> {
                                    // Also reject edits from dialogs opened before a scheduled lock.
                                    if (runtimeRules().copy(pauseUntil = 0).allowedAt(System.currentTimeMillis()) != null) {
                                        runOnUiThread { result.error("locked","Full phone in progress",null) }
                                        return@execute
                                    }
                                    val raw = call.arguments as String
                                    readRules(raw)
                                    check(preferences().edit().putString(KEY, raw).commit())
                                    null
                                }
                                else -> AppCatalog(applicationContext).list(shortcuts = call.arguments == true)
                            }
                            runOnUiThread { result.success(value) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error(call.method, e.message, null) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
