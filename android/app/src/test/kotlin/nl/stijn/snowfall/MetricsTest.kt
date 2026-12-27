package nl.stijn.snowfall

import org.junit.Assert.*
import org.junit.Test

class MetricsTest {
    private fun fix(t: Long, lon: Double, v: Double?, alt: Double = 1000.0) =
        Fix(t, 0.0, lon, 3.0, v, alt)

    @Test
    fun routeSkipsPausesGapsAndBadFixes() {
        val m = Metrics(Config())
        m.add(fix(1000, 0.0, 36.0))
        m.add(fix(2000, 0.00009, 36.0))
        assertFalse(m.add(fix(3000, 1.0, 36.0)))
        m.split()
        m.add(fix(4000, 2.0, 0.0))
        m.add(fix(5000, 2.0, 0.0))
        m.add(fix(20000, 3.0, 18.0))
        assertEquals(10.0, m.distance, .1)
        assertEquals(1000L, m.moving)
        assertEquals(1000L, m.still)
        assertEquals(2, m.segment)
    }

    @Test
    fun unknownSpeedAndElevationNoise() {
        val m = Metrics(Config())
        m.add(fix(1000, 0.0, null))
        m.add(fix(2000, 0.0, null, 1004.0))
        m.add(fix(3000, 0.0, null, 985.0))
        assertEquals(0L, m.still)
        assertNull(m.top)
        assertEquals(0.0, m.gain, .01)
        assertEquals(15.0, m.loss, .01)
    }
}
