package app.avet

import org.junit.Assert.assertEquals
import org.junit.Test

class StallTest {
    private fun waiting(n: Int, down: Long = 4000) = (1..n).map { Line("c$it", 900, down) }

    /** Looks every 20 s, as the service does; the answer of the last look. */
    private fun run(vararg looks: List<Line>): Int {
        val stall = Stall()
        var out = 0
        looks.forEachIndexed { i, lines -> out = stall.look(lines, i * 20_000L) }
        return out
    }

    @Test
    fun fiveNewConnectionsStandingStillAreAStall() {
        assertEquals(5, run(waiting(5), waiting(5)))
    }

    @Test
    fun theFirstLookSaysNothing() {
        assertEquals(0, run(waiting(8)))
    }

    @Test
    fun fourAreTheAppsOrdinaryWaiting() {
        assertEquals(0, run(waiting(4), waiting(4)))
    }

    @Test
    fun anythingFlowingIsNoStall() {
        val before = waiting(6) + Line("big", 10, 100_000)
        val after = waiting(6) + Line("big", 10, 200_000)
        assertEquals(0, run(before, after))
    }

    @Test
    fun oldConnectionsAreNotCounted() {
        val same = waiting(6)
        assertEquals(0, run(same, same, same, same, same))
    }

    @Test
    fun whatWasSeenBeforeAPauseIsForgotten() {
        val stall = Stall()
        stall.look(waiting(6), 0)
        stall.forget()
        assertEquals(0, stall.look(waiting(6), 20_000))
    }
}
