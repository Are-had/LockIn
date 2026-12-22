package dev.personal.lockin

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lockin/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connected" -> result.success(FocusService.connected)
                    "permissions" -> try {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("settings", e.message, null)
                    }
                    "load", "save", "apps" -> worker.execute {
                        try {
                            val value: Any? = when (call.method) {
                                "load" -> preferences().getString(KEY, "{}")
                                "save" -> {
                                    val raw = call.arguments as String
                                    readRules(raw)
                                    check(preferences().edit().putString(KEY, raw).commit())
                                    null
                                }
                                else -> AppCatalog(applicationContext).list()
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
