package nl.stijn.snowfall

import org.junit.Assert.*
import org.junit.Test

class DetectorTest {
    private val up = Vec(0.0, 0.0, 9.81)
    private val side = Vec(9.81, 0.0, 0.0)
    private val zero = Vec(0.0, 0.0, 0.0)

    private fun run(config: Config = Config(), frame: (Long) -> Sample): List<Fall> {
        val detector = Detector(config)
        return (0L..18000L step 20).mapNotNull { detector.push(frame(it)) }
    }

    private fun crash(t: Long, gps: Boolean = true, hit: Long = 4000L): Sample {
        val a =
            when {
                t == hit -> Vec(0.0, 0.0, 40.0)
                t > hit -> side
                else -> up
            }
        val fix = if (gps) Fix(t, 51.0, 5.0, 3.0, if (t < hit) 23.0 else 0.0, null) else null
        return Sample(t, a, if (t == hit) side else zero, fix)
    }

    @Test
    fun fallWithSpeedLoss() {
        val f = run { crash(it) }.single()
        assertEquals(4000L, f.time)
        assertEquals(23.0, f.speed!!, .01)
        assertTrue(f.samples.first().t < f.time && f.samples.last().t >= f.time + 5000)
        assertEquals(100, f.confidence)
    }

    @Test
    fun missingGps() {
        val f = run { crash(it, false) }.single()
        assertNull(f.speed)
        assertNull(f.position)
    }

    @Test
    fun lowSpeed() {
        assertEquals(1, run { crash(it).let { s -> s.copy(fix = s.fix!!.copy(speed = 2.0)) } }.size)
    }

    @Test
    fun cooldown() {
        assertEquals(1, run { crash(it, hit = if (it < 10000) 4000 else 11000) }.size)
    }

    @Test
    fun jumpLandingWhileMoving() {
        assertTrue(
            run { t -> crash(t).let { it.copy(fix = it.fix!!.copy(speed = 25.0)) } }.isEmpty()
        )
    }

    @Test
    fun sharpTurns() {
        assertTrue(run { Sample(it, side, side, null) }.isEmpty())
    }

    @Test
    fun standing() {
        assertTrue(run { Sample(it, up, zero, null) }.isEmpty())
    }

    @Test
    fun riding() {
        assertTrue(
            run { Sample(it, Vec(1.0, 0.0, 9.81 + kotlin.math.sin(it.toDouble())), zero, null) }
                .isEmpty()
        )
    }

    @Test
    fun impactOnly() {
        assertTrue(
            run { Sample(it, if (it == 4000L) Vec(0.0, 0.0, 36.0) else up, zero, null) }.isEmpty()
        )
    }

    @Test
    fun replayThreshold() {
        val data = run { crash(it) }.single().samples
        val strict = Detector(Config(mapOf("impact" to 5)))
        assertTrue(data.mapNotNull(strict::push).isEmpty())
        assertEquals(1, data.mapNotNull(Detector(Config())::push).size)
    }

    @Test
    fun airborneLandingWithoutGps() {
        assertTrue(
            run { t ->
                    when (t) {
                        in 3700..3980 -> Sample(t, zero, zero, null)
                        4000L -> crash(t, false)
                        else -> Sample(t, up, zero, null)
                    }
                }
                .isEmpty()
        )
    }

    @Test
    fun sensorGapInvalidatesCandidate() {
        val d = Detector(Config())
        assertTrue(
            (0L..12000 step 20)
                .filterNot { it in 4100..6200 }
                .mapNotNull { d.push(crash(it)) }
                .isEmpty()
        )
    }

    @Test
    fun rotatedPocket() {
        val f =
            run { t ->
                    val s = crash(t)
                    s.copy(a = Vec(-s.a.z, s.a.y, s.a.x))
                }
                .single()
        assertEquals(4000L, f.time)
    }
}
