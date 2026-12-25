package app.babymonitor.night_test

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class StatusCardTest {
    private val card = StatusCard.Content(
        contactAt = 0,
        stages = listOf(
            StatusCard.Stage(0, "listening", "Listening", ""),
            StatusCard.Stage(7_001, "checking", "Checking", ""),
            StatusCard.Stage(42_000, "lost", "Not listening", ""),
        ),
    )

    @Test
    fun `silence moves the card on without the app`() {
        assertEquals("listening", card.stage(7_000).look)
        assertEquals("checking", card.stage(7_001).look)
        assertEquals("checking", card.stage(41_999).look)
        assertEquals("lost", card.stage(42_000).look)
        assertEquals("lost", card.stage(8 * 3_600_000).look)
    }

    @Test
    fun `it wakes exactly when the words change`() {
        assertEquals(7_001L, card.untilNext(0))
        assertEquals(34_999L, card.untilNext(7_001))
        assertNull(card.untilNext(42_000))
    }
}
