package dev.personal.lockin

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.os.Process
import java.time.LocalDate
import java.time.ZoneId

fun LocalDate.epoch() = atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()

object Usage {
    @Suppress("DEPRECATION")
    fun access(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java)
        return ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(),
            context.packageName) == AppOpsManager.MODE_ALLOWED
    }

    data class Day(val times: MutableMap<String, Long> = mutableMapOf(),
        val opens: MutableMap<String, Int> = mutableMapOf(), var unlocks: Int = 0)

    // One foreground package at a time. Seed the midnight boundary with earlier events.
    @Suppress("DEPRECATION")
    fun read(context: Context, date: LocalDate, now: Long): Day {
        val day = Day()
        if (!access(context)) return day
        val from = date.epoch()
        val end = minOf(now, date.plusDays(1).epoch())
        val service = context.getSystemService(UsageStatsManager::class.java)
        val events = service.queryEvents(from - 6*3600000L, end) ?: return day
        val e = UsageEvents.Event()
        var pkg: String? = null
        var since = from
        var interactive = true
        fun close(t: Long) {
            val name = pkg ?: return
            if (t > since) day.times[name] = (day.times[name] ?: 0L) + (t - since)
            pkg = null
        }
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            val t = e.timeStamp
            when (e.eventType) {
                UsageEvents.Event.MOVE_TO_FOREGROUND -> {
                    if (!interactive || pkg == e.packageName) continue
                    close(t)
                    pkg = e.packageName
                    since = maxOf(t, from)
                    if (t >= from) day.opens[e.packageName] = (day.opens[e.packageName] ?: 0) + 1
                }
                UsageEvents.Event.MOVE_TO_BACKGROUND -> if (pkg == e.packageName) close(t)
                UsageEvents.Event.SCREEN_NON_INTERACTIVE, UsageEvents.Event.DEVICE_SHUTDOWN -> {
                    close(t)
                    interactive = false
                }
                UsageEvents.Event.SCREEN_INTERACTIVE, UsageEvents.Event.DEVICE_STARTUP ->
                    interactive = true
                UsageEvents.Event.KEYGUARD_HIDDEN -> if (t >= from) day.unlocks++
            }
        }
        close(end)
        return day
    }

    fun exhausted(context: Context, now: Long): Set<String> {
        val limits = context.configData().optJSONObject("limits") ?: return emptySet()
        if (limits.length()==0 || !access(context)) return emptySet()
        val used = read(context,LocalDate.now(),now).times
        return limits.keys().asSequence().filter {
            (used[it] ?: 0L) >= limits.getInt(it)*60000L
        }.toSet()
    }

    fun report(context: Context): Map<String,Any> {
        val now = System.currentTimeMillis()
        val today = LocalDate.now()
        val catalog = AppCatalog(context)
        val p = context.getSharedPreferences("history",Context.MODE_PRIVATE)
        val days = (6L downTo 0L).map { offset ->
            val date = today.minusDays(offset)
            val stats = read(context,date,now)
            val visible = stats.times.filterKeys { catalog.visibleLabel(it) != null }
            val focus = p.getLong("focus.$date",0)
            val elapsed = maxOf(0L, minOf(now,p.getLong("planned",0),date.plusDays(1).epoch()) -
                maxOf(p.getLong("since",0), date.epoch()))
            mapOf<String, Any>(
                "day" to date.dayOfWeek.value,
                "screen" to visible.values.sum(),
                "focus" to focus + elapsed,
                "unlocks" to maxOf(stats.unlocks,p.getInt("unlocks.$date",0)),
                "attempts" to p.getInt("attempts.$date",0),
                "completed" to p.getInt("completed.$date",0),
                "apps" to if (offset > 0) emptyList<Map<String, Any?>>() else visible.entries.sortedByDescending { it.value }.map {
                    mapOf("id" to it.key, "name" to catalog.visibleLabel(it.key),
                        "ms" to it.value, "opens" to (stats.opens[it.key] ?: 0))
                })
        }
        val limits = context.configData().optJSONObject("limits")
        val names = limits?.keys()?.asSequence()?.associateWith { catalog.visibleLabel(it) ?: it }.orEmpty()
        return mapOf("days" to days, "access" to access(context), "names" to names)
    }
}
