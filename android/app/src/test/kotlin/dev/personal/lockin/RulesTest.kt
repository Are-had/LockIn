package dev.personal.lockin

import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

class RulesTest {
    private val video = Selection(false, setOf("video"))
    private val sunday = Schedule(video, setOf(7), 22*60, 7*60, "Sleep")
    private val utc = ZoneId.of("UTC")
    private fun time(iso: String) = Instant.parse(iso).toEpochMilli()
    private val start = time("2026-01-04T22:00:00Z")
    private val end = time("2026-01-05T07:00:00Z")
    private val rules = Rules(video, 0, listOf(sunday), "Focus", "system")

    @Test fun overnightAndBoundary() {
        assertEquals(start, rules.decide("video", start-1, utc).nextChange)
        assertNull(rules.decide("video", start-1, utc).until)
        assertEquals(end, rules.decide("video", start, utc).until)
        assertEquals("Sleep", rules.decide("video", end-1, utc).message)
        assertNull(rules.decide("video", end, utc).until)
        assertNull(rules.decide("maps", start, utc).until)
    }

    @Test fun overlapAndAdjacentSchedulesExtendBlock() {
        val morning = Schedule(video, setOf(1), 420, 540, "Study")
        val merged = rules.copy(until=start+5000, schedules=listOf(sunday,morning))
        assertEquals(end+7200000, merged.decide("video", start-1000, utc).until)
        assertEquals("Study", merged.decide("video", end, utc).message)
    }

    @Test fun fullPhoneDoesNotCancelAnotherRule() {
        val full = rules.copy(quick=Selection(true,setOf("video","maps")), until=end+2000)
        assertEquals(end, full.decide("video", start, utc).until)
        assertNull(full.decide("maps", start, utc).until)
        assertEquals(end+2000, full.decide("games", start, utc).until)
        assertNull(full.decide("games", end+2000, utc).until)
    }

    @Test fun daylightSavingUsesLocalWallTime() {
        val sat = sunday.copy(days=setOf(6))
        val now = time("2026-03-28T22:00:00Z")
        val result = rules.copy(schedules=listOf(sat)).decide("video",now,ZoneId.of("Europe/Paris"))
        assertEquals(time("2026-03-29T05:00:00Z"),result.until)
    }
}
