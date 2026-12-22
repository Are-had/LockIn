package dev.personal.lockin

import java.time.Instant
import java.time.ZoneId

data class Selection(val full: Boolean, val apps: Set<String>) {
    fun blocks(pkg: String) = (pkg in apps) != full
}

data class Period(val start: Long, val end: Long, val message: String)

data class Schedule(
    val selection: Selection, val days: Set<Int>, val start: Int,
    val end: Int, val message: String
) {
    // ISO weekdays refer to the start date, even after midnight.
    fun periods(now: Long, zone: ZoneId): List<Period> {
        val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        return (-1L..8L).mapNotNull { offset ->
            val day = today.plusDays(offset)
            if (day.dayOfWeek.value !in days || start == end) return@mapNotNull null
            val finish = if (end < start) day.plusDays(1) else day
            val from = day.atTime(start / 60, start % 60).atZone(zone)
            val to = finish.atTime(end / 60, end % 60).atZone(zone)
            Period(from.toInstant().toEpochMilli(), to.toInstant().toEpochMilli(), message)
        }
    }
}

data class Decision(val until: Long?, val message: String, val nextChange: Long?)

data class Rules(
    val quick: Selection, val until: Long, val schedules: List<Schedule>,
    val message: String, val theme: String
) {
    fun decide(pkg: String, now: Long, zone: ZoneId = ZoneId.systemDefault()): Decision {
        val windows = schedules.filter { it.selection.blocks(pkg) }
            .flatMap { it.periods(now, zone) }.filter { it.end > now && it.end > it.start }
            .sortedBy { it.start }
        val quickActive = quick.blocks(pkg) && until > now
        var end = if (quickActive) until else now
        var reminder = message
        var change: Long? = if (quickActive) until else null
        for (window in windows) {
            val boundary = if (window.start > now) window.start else window.end
            change = minOf(change ?: boundary, boundary)
            if (window.start > end) break
            if (window.start <= now && window.message.isNotBlank()) reminder = window.message
            end = maxOf(end, window.end)
        }
        return Decision(end.takeIf { it > now }, reminder, change)
    }
}
