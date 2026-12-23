package dev.personal.lockin

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.provider.AlarmClock
import android.provider.Settings
import android.telecom.TelecomManager
import java.io.ByteArrayOutputStream
import java.text.Collator

@Suppress("DEPRECATION")
class AppCatalog(private val context: Context) {
    private val pm = context.packageManager
    private val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
    private val homes = pm.queryIntentActivities(
        Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0
    ).map { it.activityInfo.packageName }.toSet()
    private val labels = mutableMapOf<String,String>()
    private val protected = mutableSetOf(
        context.packageName, "android", "com.android.systemui", "com.android.settings",
        "com.android.phone", "com.android.server.telecom", "com.android.emergency",
        "com.google.android.apps.safetyhub", "com.android.cellbroadcastreceiver",
        "com.google.android.cellbroadcastreceiver", "com.android.dialer", "com.google.android.dialer",
        "com.android.contacts", "com.samsung.android.dialer", "com.samsung.android.incallui",
        "com.android.incallui", "com.android.packageinstaller", "com.google.android.packageinstaller",
        "com.android.permissioncontroller", "com.google.android.permissioncontroller"
    )
    private val apps = mutableMapOf<String, String>()

    init {
        context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage?.let(protected::add)
        listOf(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), Intent(Intent.ACTION_DIAL),
            Intent(Settings.ACTION_SETTINGS), Intent(AlarmClock.ACTION_SHOW_ALARMS),
            Intent(AlarmClock.ACTION_SET_ALARM)).forEach { intent ->
            pm.queryIntentActivities(intent, PackageManager.MATCH_ALL).forEach {
                protected.add(it.activityInfo.packageName)
            }
        }
        for (action in listOf("android.telecom.InCallService", "android.view.InputMethod")) {
            pm.queryIntentServices(Intent(action), PackageManager.MATCH_ALL).forEach {
                protected.add(it.serviceInfo.packageName)
            }
        }
        pm.queryIntentActivities(launcher, 0).forEach {
            val pkg = it.activityInfo.packageName
            if (pkg !in homes) labels[pkg] = it.loadLabel(pm).toString()
            if (pkg !in protected && !pkg.contains("emergency", ignoreCase = true)) {
                apps[pkg] = it.loadLabel(pm).toString()
            }
        }
    }

    fun label(pkg: String) = apps[pkg]

    fun visibleLabel(pkg: String) = labels[pkg]
    fun isHome(pkg: String) = pkg in homes

    fun list(only: Set<String>? = null, shortcuts: Boolean = false): List<Map<String, Any?>> {
        val collator = Collator.getInstance().apply { strength = Collator.PRIMARY }
        // A protected app (e.g. Clock) can still have a shortcut in Full phone.
        val entries = if (shortcuts) labels.filterKeys { it != context.packageName } else apps
        return entries.entries.filter { only == null || it.key in only }.sortedWith { a, b -> collator.compare(a.value, b.value) }.map {
            val icon = runCatching {
                val drawable = pm.getApplicationIcon(it.key)
                val image = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
                drawable.setBounds(0, 0, 96, 96)
                drawable.draw(Canvas(image))
                ByteArrayOutputStream().use { output ->
                    image.compress(Bitmap.CompressFormat.PNG, 100, output)
                    output.toByteArray()
                }
            }.getOrNull()
            mapOf("id" to it.key, "name" to it.value, "icon" to icon, "protected" to (it.key !in apps))
        }
    }
}
