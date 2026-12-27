package nl.stijn.snowfall

import android.content.Context
import android.hardware.*
import android.os.Handler
import android.os.SystemClock

fun elapsed() = SystemClock.elapsedRealtime()

class Motion(
    context: Context,
    private val handler: Handler,
    private val c: Config,
    private val receive: (Long, Vec, Vec?) -> Unit,
) : SensorEventListener {
    private val manager = context.getSystemService(SensorManager::class.java)!!
    private var gyro: Vec? = null
    private var gyroTime = -1L
    private var active = false
    var needsCpu = false
        private set

    private var lastFrame = -1L
    private val trace = ArrayDeque<List<Number?>>()

    fun start() {
        active = true
        for (type in listOf(Sensor.TYPE_GYROSCOPE, Sensor.TYPE_ACCELEROMETER)) {
            manager.getDefaultSensor(type)?.let {
                if (
                    manager.registerListener(this, it, (1_000_000 / c.hz).toInt(), handler) &&
                        !it.isWakeUpSensor
                )
                    needsCpu = true
            }
        }
    }

    fun stop() {
        active = false
        manager.unregisterListener(this)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun onSensorChanged(e: SensorEvent) {
        if (!active) return
        val t = e.timestamp / 1_000_000
        val v = Vec(e.values[0].toDouble(), e.values[1].toDouble(), e.values[2].toDouble())
        if (!v.length.isFinite()) return
        if (e.sensor.type == Sensor.TYPE_GYROSCOPE) {
            gyro = v
            gyroTime = t
        } else {
            // A second sensor consumer may raise the delivery rate above our request.
            if (t - lastFrame < 800 / c.hz) return
            lastFrame = t
            val w = gyro?.takeIf { t - gyroTime in -50L..200L }
            synchronized(trace) {
                if (trace.isEmpty() || t - trace.last().first()!!.toLong() >= 50) {
                    trace.addLast(listOf(t, v.length / 9.80665, w?.length, v.x, v.y, v.z))
                    if (trace.size > 200) trace.removeFirst()
                }
            }
            receive(t, v, w)
        }
    }

    fun graph() =
        synchronized(trace) {
            if (trace.isNotEmpty() && elapsed() - trace.last().first()!!.toLong() > 2000)
                emptyList()
            else trace.toList()
        }
}
