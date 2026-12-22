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
    val message: String, val theme: String,
    val pauseUntil: Long = 0, val morning: Selection? = null, val morningEnd: Long = 0
) {
    // Only the intersection of full-phone lists survives. A simultaneous
    // app-specific block still takes priority over an exception.
    fun allowedAt(now: Long, zone: ZoneId = ZoneId.systemDefault()): Set<String>? {
        if (now < pauseUntil) return null
        val active = schedules.filter { s ->
            s.periods(now, zone).any { now >= it.start && now < it.end }
        }.map { it.selection }.toMutableList()
        if (until > now) active.add(quick)
        if (morning != null && morningEnd > now) active.add(morning)
        val candidates = active.firstOrNull { it.full }?.apps ?: return null
        return candidates.filterTo(mutableSetOf()) { pkg -> active.none { it.blocks(pkg) } }
    }

    fun active(now: Long, zone: ZoneId = ZoneId.systemDefault()): List<Period> {
        val windows = schedules.flatMap { it.periods(now,zone) }
            .filter { now >= it.start && now < it.end }.toMutableList()
        if (until > now) windows.add(Period(0, until, message))
        if (morning != null && morningEnd > now) windows.add(Period(0, morningEnd, message))
        return windows
    }

    fun boundary(now: Long, zone: ZoneId = ZoneId.systemDefault()): Long? =
        (schedules.flatMap { it.periods(now, zone) }.flatMap { listOf(it.start,it.end) } +
            listOf(until, morningEnd, pauseUntil)).filter { it > now }.minOrNull()

    fun decide(pkg: String, now: Long, zone: ZoneId = ZoneId.systemDefault()): Decision {
        if (now < pauseUntil) return Decision(null, message, pauseUntil)
        val windows = schedules.filter { it.selection.blocks(pkg) }
            .flatMap { it.periods(now, zone) }.filter { it.end > now && it.end > it.start }
            .sortedBy { it.start }
        val quickActive = quick.blocks(pkg) && until > now
        var end = if (quickActive) until else now
        var reminder = message
        var change: Long? = if (quickActive) until else null
        if (morningEnd > now && morning?.blocks(pkg) == true) {
            end = maxOf(end, morningEnd)
            change = minOf(change ?: morningEnd, morningEnd)
        }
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


data class BreakState(val usedOn: String, val end: Long) {
    fun available(day: String, now: Long) = day != usedOn && now >= end
    fun begin(day: String, now: Long): BreakState {
        require(available(day, now))
        return BreakState(day, now + 30 * 60_000L)
    }
}

fun limitDeadline(now: Long, used: Long, limitMinutes: Int, midnight: Long): Long =
    minOf(midnight, now + (limitMinutes * 60_000L - used).coerceAtLeast(0))
