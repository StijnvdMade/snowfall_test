package nl.stijn.snowfall

import kotlin.math.*

class Metrics(private val c: Config) {
    var duration = 0L
    var moving = 0L
    var still = 0L
    var distance = 0.0
    var top: Double? = null
    var gain = 0.0
    var loss = 0.0
    var segment = 0
    var previous: Fix? = null
    private var level: Double? = null
    val timeout = max(6000L, (3000 * c.gps).toLong())

    fun split() {
        previous = null
        level = null
        segment++
    }

    fun add(p: Fix): Boolean {
        val old = previous
        if (old != null) {
            val dt = p.t - old.t
            if (dt <= 0) return false
            if (dt > timeout) split()
            else {
                val dy = Math.toRadians(p.lat - old.lat)
                val dx = Math.toRadians(p.lon - old.lon) * cos(Math.toRadians(p.lat))
                val meters = hypot(dx, dy) * 6371000
                if (meters > dt * .055 + old.accuracy + p.accuracy) return false
                val speed = p.speed
                if (speed != null && speed >= 3) {
                    moving += dt
                    distance += meters
                } else if (speed != null) still += dt
            }
        }
        p.speed?.let { top = max(it, top ?: it) }
        p.altitude?.let {
            val delta = it - (level ?: it)
            if (level == null || abs(delta) >= 8) {
                gain += max(delta, 0.0)
                loss += max(-delta, 0.0)
                level = it
            }
        }
        previous = p
        return true
    }
}
