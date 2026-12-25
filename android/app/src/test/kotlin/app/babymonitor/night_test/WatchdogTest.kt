package app.babymonitor.night_test

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WatchdogTest {
    private val watchdog = Watchdog(appAlarmAfter = 45_000, rearmEvery = 60_000, now = 0)

    @Test
    fun `rings once when beats stop, and again after they return and stop`() {
        watchdog.beat(5_000)
        assertNull(watchdog.tick(49_999))
        assertEquals(45_000L, watchdog.tick(50_000))
        assertNull(watchdog.tick(51_000))
        watchdog.beat(60_000)
        assertEquals(45_000L, watchdog.tick(105_000))
    }

    @Test
    fun `rings when no beat ever arrives`() {
        assertEquals(45_000L, watchdog.tick(45_000))
    }

    @Test
    fun `postpones the backup alarm at most once per interval`() {
        assertTrue(watchdog.beat(0))
        assertFalse(watchdog.beat(59_999))
        assertTrue(watchdog.beat(60_000))
        watchdog.disarmed()
        assertTrue(watchdog.beat(61_000))
    }
}
