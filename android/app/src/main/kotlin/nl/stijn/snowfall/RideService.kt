package nl.stijn.snowfall

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.*
import android.os.*
import java.util.Locale

class RideService : Service(), LocationListener {
    companion object {
        @Volatile var live: Row = emptyMap()
        @Volatile var motion: Motion? = null
        @Volatile var error: String? = null
        const val CHANNEL = "ride"
    }

    private val thread = HandlerThread("Snowfall")
    private lateinit var worker: Handler
    private val store by lazy { Store.get(this) }
    private val gps by lazy { getSystemService(LocationManager::class.java)!! }
    private val notices by lazy { getSystemService(NotificationManager::class.java)!! }
    private val lock by lazy {
        getSystemService(PowerManager::class.java)!!
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Snowfall:motion")
            .apply { setReferenceCounted(false) }
    }
    private lateinit var c: Config
    private lateinit var metrics: Metrics
    private lateinit var detector: Detector
    private var id = 0L
    private var paused = false
    private var count = 0
    private var previousTick = 0L
    private var lastSave = 0L
    private var lastLock = 0L
    private var offset = 0L
    private var lastAccel = 0L
    private var lastSpin = 0L
    private val missing = mutableSetOf<String>()
    private var started = 0L
    private var ended = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        thread.start()
        worker = Handler(thread.looper)
        notices.createNotificationChannel(
            NotificationChannel(CHANNEL, "Opname", NotificationManager.IMPORTANCE_LOW)
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val command = intent?.action
        if (command == "start") {
            try {
                startForeground(
                    1,
                    notification("Opstarten…"),
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } catch (e: Exception) {
                error = e.message ?: "Geen locatietoegang"
                stopSelf()
                return START_NOT_STICKY
            }
        }
        worker.post {
            safely {
                if (id == 0L) {
                    if (command != "start") {
                        stopSelf()
                        return@safely
                    }
                    error = null
                    c = store.config()
                    metrics = Metrics(c)
                    offset = System.currentTimeMillis() - elapsed()
                    id = store.start(now(), c)
                    listen()
                    tick()
                } else
                    when (command) {
                        "pause" ->
                            if (!paused) {
                                advance()
                                paused = true
                                releaseSensors()
                                metrics.split()
                                store.gap(id, now(), "Pauze")
                                snapshot(true)
                            }
                        "resume" ->
                            if (paused) {
                                paused = false
                                store.gap(id, now(), "Hervat")
                                listen()
                                snapshot(true)
                            }
                        "stop" -> finish("klaar")
                    }
            }
        }
        return START_NOT_STICKY
    }

    private fun now() = offset + elapsed()

    private fun listen() {
        started = elapsed()
        previousTick = started
        missing.clear()
        lastAccel = 0
        lastSpin = 0
        detector = Detector(c)
        // Pocket use needs continuous non-wake-up MEMS samples while the screen sleeps.
        motion =
            Motion(this, worker, c) { t, a, w ->
                    safely {
                        if (paused || t < started) return@safely
                        if (lastAccel > 0 && t - lastAccel > 1000 && "Accelerometer" !in missing)
                            store.gap(id, offset + t, "Sensorpauze ${t-lastAccel} ms")
                        lastAccel = t
                        if (w != null) lastSpin = t
                        val fix =
                            metrics.previous?.takeIf { offset + t - it.t in 0..metrics.timeout }
                        detector.push(Sample(offset + t, a, w, fix))?.let {
                            store.fall(id, it, c)
                            count++
                            snapshot(true)
                        }
                    }
                }
                .also { it.start() }
        if (motion?.needsCpu == true) renew()
        gps.requestLocationUpdates(
            LocationManager.GPS_PROVIDER,
            (1000 * c.gps).toLong(),
            0f,
            this,
            thread.looper,
        )
    }

    private fun renew() {
        lock.acquire(10 * 60_000L)
        lastLock = elapsed()
    }

    private fun releaseSensors() {
        motion?.stop()
        motion = null
        try {
            gps.removeUpdates(this)
        } finally {
            if (lock.isHeld) lock.release()
        }
    }

    override fun onLocationChanged(p: Location) = safely {
        val t = p.elapsedRealtimeNanos / 1_000_000
        if (
            paused ||
                t < started ||
                elapsed() - t > metrics.timeout ||
                !p.hasAccuracy() ||
                p.accuracy > 30 ||
                p.accuracy <= 0
        )
            return@safely
        val v =
            (p.speed * 3.6).takeIf {
                p.hasSpeed() &&
                    it in 0.0..180.0 &&
                    (!p.hasSpeedAccuracy() || p.speedAccuracyMetersPerSecond <= 2)
            }
        val alt =
            p.altitude.takeIf {
                p.hasAltitude() &&
                    it.isFinite() &&
                    (!p.hasVerticalAccuracy() || p.verticalAccuracyMeters <= 20)
            }
        val fix = Fix(offset + t, p.latitude, p.longitude, p.accuracy.toDouble(), v, alt)
        if (metrics.add(fix)) store.point(id, fix, metrics.segment)
    }

    private fun advance() {
        val t = elapsed()
        if (!paused) {
            if (t - previousTick > 5000)
                store.gap(id, now(), "Service vertraagd ${t-previousTick} ms")
            metrics.duration += t - previousTick
        }
        previousTick = t
    }

    private fun tick() {
        safely {
            advance()
            if (!paused) {
                if (motion?.needsCpu == true && elapsed() - lastLock > 480_000) renew()
                if (
                    checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) !=
                        PackageManager.PERMISSION_GRANTED
                )
                    error("Precieze locatie ingetrokken")
            }
            snapshot(elapsed() - lastSave >= 4000)
            worker.postDelayed({ tick() }, if (paused) 4000L else 1000L)
        }
    }

    private fun signal(name: String, last: Long, limit: Long): Boolean {
        if (paused) return false
        val ok = last > 0 && elapsed() - last <= limit
        if (!ok && elapsed() - started > limit && missing.add(name))
            store.gap(id, now(), "Geen $name")
        if (ok && missing.remove(name)) store.gap(id, now(), "$name hersteld")
        return ok
    }

    private fun save(state: String) =
        with(metrics) {
            store.writableDatabase.execSQL(
                """UPDATE rides SET end=?,state=?,duration=?,moving=?,still=?,
            distance=?,top=?,gain=?,loss=? WHERE id=?""",
                arrayOf<Any?>(now(), state, duration, moving, still, distance, top, gain, loss, id),
            )
            lastSave = elapsed()
        }

    private fun snapshot(persist: Boolean) =
        with(metrics) {
            val gpsOk = signal("GPS", previous?.let { it.t - offset } ?: 0L, timeout)
            val p = previous?.takeIf { gpsOk }
            live =
                mapOf(
                    "id" to id,
                    "paused" to paused,
                    "duration" to duration,
                    "distance" to distance,
                    "moving" to moving,
                    "still" to still,
                    "top" to top,
                    "hasAlt" to (previous?.altitude != null || gain > 0 || loss > 0),
                    "gain" to gain,
                    "loss" to loss,
                    "speed" to p?.speed,
                    "altitude" to p?.altitude,
                    "falls" to count,
                    "gps" to (p != null),
                    "acc" to signal("Accelerometer", lastAccel, 2000),
                    "gyro" to signal("Gyroscoop", lastSpin, 2000),
                    "heartbeat" to elapsed(),
                )
            if (persist) {
                save(if (paused) "pauze" else "live")
                val speed = p?.speed?.toInt()?.toString() ?: "—"
                val time =
                    String.format(
                        Locale.ROOT,
                        "%02d:%02d:%02d",
                        duration / 3600000,
                        duration / 60000 % 60,
                        duration / 1000 % 60,
                    )
                notices.notify(1, notification("$time   •   $speed km/u   •   $count vallen"))
            }
        }

    private fun notification(text: String): Notification {
        fun action(cmd: String, label: String) =
            Notification.Action.Builder(
                    null,
                    label,
                    PendingIntent.getService(
                        this,
                        0,
                        Intent(this, RideService::class.java).setAction(cmd),
                        PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
                .build()
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(if (paused) "Snowfall · Pauze" else "Snowfall · Opname")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(
                PendingIntent.getActivity(
                    this,
                    0,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE,
                )
            )
            .addAction(if (paused) action("resume", "Hervat") else action("pause", "Pauze"))
            .addAction(action("stop", "Stop"))
            .build()
    }

    private fun safely(task: () -> Unit) {
        if (ended) return
        try {
            task()
        } catch (e: Exception) {
            error = e.message ?: e.javaClass.simpleName
            finish("onderbroken")
        }
    }

    private fun finish(state: String) {
        if (ended) return
        ended = true
        worker.removeCallbacksAndMessages(null)
        runCatching { releaseSensors() }
        if (id != 0L)
            runCatching {
                    advance()
                    save(state)
                    if (state == "onderbroken") store.gap(id, now(), error ?: "Service gestopt")
                }
                .onFailure { error = "Opslag mislukt: ${it.message}" }
        live = emptyMap()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        worker.post {
            finish("onderbroken")
            thread.quitSafely()
        }
        super.onDestroy()
    }
}
