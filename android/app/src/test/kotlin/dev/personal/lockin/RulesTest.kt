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

    @Test fun homeShowsOnlyEffectiveExceptions() {
        val evening = sunday.copy(selection=Selection(true, setOf("maps","video","chat")))
        val full = rules.copy(quick=Selection(true,setOf("video","maps","rail")),
            until=end, schedules=listOf(sunday,evening))
        assertEquals(setOf("maps"),full.allowedAt(start,utc))
        assertNull(full.allowedAt(end,utc))
        assertNull(rules.allowedAt(start,utc))
        assertEquals(emptySet<String>(),full.copy(quick=Selection(true, emptySet())).allowedAt(start,utc))
    }

    @Test fun pauseSpansMidnightWithoutAllowingStacking() {
        val pause=BreakState("",0).begin("Sunday",start)
        assertFalse(pause.available("Sunday",pause.end+1))
        assertFalse(pause.available("Monday",pause.end-1))
        assertTrue(pause.available("Monday",pause.end))
        assertEquals(1800000L,pause.end-start)
        val paused=rules.copy(pauseUntil=pause.end,quick=Selection(true,emptySet()),until=end)
        assertNull(paused.decide("video",start,utc).until)
        assertNull(paused.allowedAt(start,utc))
        assertEquals(end,paused.decide("video",pause.end,utc).until)
    }

    @Test fun limitsRemainIndependentAndResetAtMidnight() {
        assertEquals(start,limitDeadline(start,15*60000L,15,end))
        assertEquals(start+60000,limitDeadline(start,14*60000L,15,end))
        assertEquals(end,limitDeadline(end-500,0,15,end))
    }

    @Test fun detoxAndAllowListIntersect() {
        val focus=rules.copy(quick=Selection(true,setOf("maps","chat")), until=end,
            morning=Selection(false,setOf("chat")),morningEnd=start+90000)
        assertEquals(setOf("maps"),focus.allowedAt(start,utc))
        assertEquals(start+90000,focus.decide("chat",start,utc).until)
        assertNull(focus.decide("chat",start+90000,utc).until)
    }
}
