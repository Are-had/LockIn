package dev.personal.lockin

import android.content.Context
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// Persist only totals and the current focus interval. Overlaps count once for time.
class History(context: Context) {
    private val p = context.getSharedPreferences("history", Context.MODE_PRIVATE)

    fun count(kind: String, date: LocalDate = LocalDate.now(), amount: Int = 1) {
        val key = "$kind.$date"
        p.edit().putInt(key,p.getInt(key,0)+amount).apply()
    }

    fun update(rules: Rules, now: Long) {
        val active = rules.active(now)
        val endings = active.map { it.end }.sorted()
        val planned = if (now < rules.pauseUntil) 0L else endings.lastOrNull() ?: 0L
        val ids = endings.joinToString(",")
        val previous = p.getString("ends","").orEmpty()
        if (previous == ids && planned == p.getLong("planned",0)) return
        val zone = ZoneId.systemDefault()
        previous.split(",").mapNotNull { it.toLongOrNull() }.filter { it <= now }
            .groupingBy { Instant.ofEpochMilli(it - 1).atZone(zone).toLocalDate() }
            .eachCount().forEach { (date,n) -> count("completed",date,n) }
        var start = p.getLong("since",now)
        val end = minOf(now,p.getLong("planned",0))
        val edit = p.edit()
        while (start < end) {
            val date = Instant.ofEpochMilli(start).atZone(zone).toLocalDate()
            val until = minOf(end,date.plusDays(1).epoch())
            val key = "focus.$date"
            edit.putLong(key,p.getLong(key,0) + until - start)
            start = until
        }
        edit.putLong("since",now).putLong("planned",planned).putString("ends",ids).apply()
    }
}
