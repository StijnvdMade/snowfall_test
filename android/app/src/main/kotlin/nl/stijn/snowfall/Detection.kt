package nl.stijn.snowfall

import kotlin.math.*

const val VERSION = "1.0.0"

class Config(private val input: Map<*, *> = emptyMap<String, Double>()) {
    private val values = mutableMapOf<String, Double>()

    private fun read(key: String, default: Double, low: Double, high: Double): Double {
        val n = (input[key] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: default
        return n.coerceIn(low, high).also { values[key] = it }
    }

    val impact = read("impact", 2.4, 1.3, 6.0)
    val spin = read("spin", 3.0, 0.5, 10.0)
    val drop = read("drop", 7.0, 1.0, 35.0)
    val rest = read("rest", 1.5, 0.5, 5.0)
    val cooldown = read("cooldown", 10.0, 3.0, 60.0)
    val sensitivity = read("sensitivity", 1.0, 0.7, 1.3)
    val hz = read("hz", 50.0, 10.0, 100.0)
    val gps = read("gps", 1.0, 1.0, 10.0)
    val before = read("before", 4.0, 1.0, 15.0)
    val buffer = read("buffer", 5.0, 3.0, 15.0)
    val minimum = read("minimum", 70.0, 50.0, 100.0)

    fun map() = values.toMap()
}

data class Vec(val x: Double, val y: Double, val z: Double) {
    val length = sqrt(x * x + y * y + z * z)

    fun dot(b: Vec) = x * b.x + y * b.y + z * b.z
}

data class Fix(
    val t: Long,
    val lat: Double,
    val lon: Double,
    val accuracy: Double,
    val speed: Double?,
    val altitude: Double?,
)

data class Sample(val t: Long, val a: Vec, val w: Vec?, val fix: Fix?) {
    val g = a.length / 9.80665
}

data class Fall(
    val time: Long,
    val position: Fix?,
    val speed: Double?,
    val peak: Double,
    val spin: Double?,
    val impact: Int,
    val confidence: Int,
    val samples: List<Sample>,
)

class Detector(private val c: Config) {
    private val ring = ArrayDeque<Sample>()
    private var trigger: Long? = null
    private var blockedUntil = 0L
    private val pre = (1000 * max(c.buffer, c.before)).toLong()
    private val post = (1000 * max(c.buffer, c.rest + 1)).toLong()
    private val maxGap = max(250.0, 3000 / c.hz)
    private val threshold = 1 + (c.impact - 1) / c.sensitivity

    fun push(s: Sample): Fall? {
        val last = ring.lastOrNull()
        if (last != null && s.t - last.t > maxGap) {
            ring.clear()
            trigger = null
        }
        ring.addLast(s)
        val start = trigger ?: s.t
        while (ring.first().t < start - pre) ring.removeFirst()
        if (trigger == null && s.t >= blockedUntil && s.g >= threshold) trigger = s.t
        val t = trigger ?: return null
        if (s.t - t < post) return null
        trigger = null
        return evaluate(t, ring.toList())?.also {
            blockedUntil = it.time + (1000 * c.cooldown).toLong()
        }
    }

    private fun evaluate(t: Long, data: List<Sample>): Fall? {
        val hit = data.filter { it.t in t..t + 600 }.maxBy { it.g }
        val spin = data.filter { abs(it.t - hit.t) <= 900 }.mapNotNull { it.w?.length }.maxOrNull()
        val rotating = spin != null && spin >= c.spin / c.sensitivity
        val fixes = data.mapNotNull { it.fix }.distinctBy { it.t }
        val pos = fixes.minByOrNull { abs(it.t - hit.t) }?.takeIf { abs(it.t - hit.t) <= 3000 }
        val speed =
            fixes.lastOrNull { it.speed != null && it.t < t && t - it.t <= c.before * 1000 }?.speed
        val after = fixes.filter { it.t > hit.t }.mapNotNull { it.speed }.lastOrNull()
        val slowdown = speed != null && after != null && speed - after >= c.drop
        // A rider may already be getting up at the end of the sensor window.
        var quietStart: Long? = null
        var quiet = false
        for (frame in data) {
            if (frame.t <= hit.t) continue
            if (abs(frame.g - 1) >= .16 || (frame.w?.length ?: 0.0) >= .55) {
                quietStart = null
                continue
            }
            if (quietStart == null) quietStart = frame.t
            if (frame.t - quietStart >= c.rest * 1000 && (after == null || after < 6)) {
                quiet = true
                break
            }
        }
        fun gravity(samples: List<Sample>): Vec? {
            if (samples.size < 3) return null
            return Vec(samples.sumOf { it.a.x }, samples.sumOf { it.a.y }, samples.sumOf { it.a.z })
                .takeIf { it.length > 6 * samples.size }
        }
        val a = gravity(data.filter { t - it.t in 200..1100 })
        val b = gravity(data.takeLastWhile { it.t > data.last().t - 600 })
        val tilted = a != null && b != null && a.dot(b) < .65 * a.length * b.length
        // Airborne phase followed by an upright landing without braking.
        val airborne = data.count { t - it.t in 1..700 && it.g < .45 } >= max(2.0, c.hz * .12)
        if (airborne && !tilted && !slowdown) return null
        if (!(quiet || slowdown && tilted) || !(rotating || tilted || slowdown)) return null
        var score = 25
        if (rotating) score += 20
        if (tilted) score += 20
        if (quiet) score += 25
        if (slowdown) score += 15
        if (hit.g >= threshold * 1.4) score += 5
        val confidence = score.coerceAtMost(100)
        if (confidence < c.minimum) return null
        return Fall(
            hit.t,
            pos,
            speed,
            hit.g,
            spin,
            ((hit.g - 1) * 15).roundToInt().coerceIn(0, 100),
            confidence,
            data,
        )
    }
}
