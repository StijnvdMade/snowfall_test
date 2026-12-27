package nl.stijn.snowfall

import android.Manifest.permission.*
import android.app.*
import android.content.Intent
import android.content.pm.PackageManager
import android.health.connect.HealthPermissions
import android.net.Uri
import android.os.*
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class PrivacyActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        AlertDialog.Builder(this)
            .setTitle("Snowfall · Privacy")
            .setMessage(
                "Alleen na jouw verzoek leest Snowfall hartslag uit Samsung Health via Health Connect voor de gekozen rit. Metingen worden lokaal bewaard bij je rit en in een volledige back-up. Er is geen server. Trek toegang in via Health Connect. Wis de appgegevens om alles te verwijderen."
            )
            .setPositiveButton("Sluiten") { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }
}

class MainActivity : FlutterActivity() {
    private val store by lazy { Store.get(this) }
    private val preferences by lazy { getSharedPreferences("views", MODE_PRIVATE) }
    private val io = Executors.newSingleThreadExecutor()
    private var probe: Motion? = null
    private var pending: MethodChannel.Result? = null
    private var selected = 0L
    private var format = ""
    private val heart = HealthPermissions.READ_HEART_RATE

    private fun allowed(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "snowfall")
            .setMethodCallHandler { call, result ->
                try {
                    handle(call, result)
                } catch (e: Exception) {
                    if (pending === result) pending = null
                    fail(result, e)
                }
            }
    }

    private fun fail(r: MethodChannel.Result, e: Exception) = runOnUiThread {
        r.error("snow", e.message ?: e.javaClass.simpleName, null)
    }

    private fun async(r: MethodChannel.Result, body: () -> Any?) {
        io.execute {
            try {
                val value = body()
                runOnUiThread { r.success(value) }
            } catch (e: Exception) {
                fail(r, e)
            }
        }
    }

    private fun handle(call: MethodCall, r: MethodChannel.Result) {
        val id = call.argument<Number>("id")?.toLong() ?: 0L
        when (val action = call.method) {
            "status" -> {
                val data = RideService.live
                val last = data["heartbeat"] as? Long
                r.success(
                    data +
                        mapOf(
                            "service" to (last != null && elapsed() - last < 7500),
                            "error" to RideService.error,
                            "notifications" to
                                getSystemService(NotificationManager::class.java)!!
                                    .areNotificationsEnabled(),
                        )
                )
            }
            "start",
            "health" -> {
                check(pending == null)
                selected = id
                pending = r
                if (action == "start") startRide(false)
                else if (allowed(heart)) sync() else requestPermissions(arrayOf(heart), 3)
            }
            "pause",
            "resume",
            "stop" -> {
                if (RideService.live.isNotEmpty())
                    startService(Intent(this, RideService::class.java).setAction(action))
                r.success(null)
            }
            "graph" -> {
                val running = RideService.live.isNotEmpty()
                if (!running && probe == null && hasWindowFocus()) {
                    probe =
                        Motion(this, Handler(mainLooper), store.config()) { _, _, _ -> }
                            .also { it.start() }
                }
                r.success((RideService.motion ?: probe)?.graph() ?: emptyList<Any>())
            }
            "closeGraph" -> {
                closeProbe()
                r.success(null)
            }
            "mapCredits" -> {
                startActivity(
                    Intent(Intent.ACTION_VIEW, Uri.parse("https://www.openstreetmap.org/copyright"))
                )
                r.success(null)
            }
            "mapEnabled" -> {
                preferences
                    .edit()
                    .putBoolean("mapEnabled", call.argument<Boolean>("enabled") == true)
                    .apply()
                r.success(null)
            }
            "battery" -> {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                r.success(null)
            }
            "export" -> {
                check(pending == null)
                format = call.argument<String>("kind")!!
                selected = id
                pending = r
                val ext = if (format == "raw") "csv" else format
                startActivityForResult(
                    Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        type =
                            when (ext) {
                                "json" -> "application/json"
                                "csv" -> "text/csv"
                                "gpx" -> "application/gpx+xml"
                                else -> "application/octet-stream"
                            }
                        addCategory(Intent.CATEGORY_OPENABLE)
                        putExtra(Intent.EXTRA_TITLE, "Snowfall-$id-$format.$ext")
                        putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                    },
                    4,
                )
            }
            else ->
                async(r) {
                    when (action) {
                        "config" -> store.config().map()
                        "save" -> {
                            store.save(Config(call.argument<Map<*, *>>("config")!!))
                            null
                        }
                        "rides" -> store.rides()
                        "details" ->
                            store.details(id) +
                                ("mapEnabled" to preferences.getBoolean("mapEnabled", false))
                        "manual" -> {
                            store.manual(id, call.argument<Number>("t")!!.toLong())
                            null
                        }
                        "review" -> {
                            store.review(id, call.argument<String>("status")!!)
                            null
                        }
                        "replay" -> store.replay(id)
                        else -> error("Onbekende actie")
                    }
                }
        }
    }

    private fun startRide(asked: Boolean) {
        val r = pending ?: return
        if (!allowed(ACCESS_FINE_LOCATION)) {
            if (!asked)
                return requestPermissions(arrayOf(ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION), 1)
            pending = null
            return r.error("gps", "Sta precieze locatie toe bij apprechten.", null)
        }
        if (!asked && !allowed(POST_NOTIFICATIONS))
            return requestPermissions(arrayOf(POST_NOTIFICATIONS), 2)
        pending = null
        try {
            closeProbe()
            startForegroundService(Intent(this, RideService::class.java).setAction("start"))
            r.success(null)
        } catch (e: Exception) {
            fail(r, e)
        }
    }

    private fun sync() {
        val r = pending ?: return
        pending = null
        if (!allowed(heart)) return r.error("health", "Geen toestemming voor hartslag.", null)
        val id = selected
        io.execute {
            try {
                val ride = store.rows("SELECT start,end FROM rides WHERE id=?", id).single()
                Health(this, io)
                    .read(
                        ride["start"] as Long,
                        ride["end"] as Long,
                        { samples ->
                            async(r) {
                                if (samples.isNotEmpty()) store.heart(id, samples)
                                samples.size
                            }
                        },
                        { fail(r, it) },
                    )
            } catch (e: Exception) {
                fail(r, e)
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, p: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, p, results)
        when (code) {
            1 -> startRide(!allowed(ACCESS_FINE_LOCATION))
            2 -> startRide(true)
            3 -> sync()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4) return
        val r = pending ?: return
        pending = null
        val uri = data?.data
        if (uri == null || resultCode != RESULT_OK) return r.success(false)
        val id = selected
        val kind = format
        async(r) {
            checkNotNull(contentResolver.openOutputStream(uri, "wt")).use {
                Export(store, cacheDir).write(id, kind, it)
            }
            true
        }
    }

    private fun closeProbe() {
        probe?.stop()
        probe = null
    }

    override fun onPause() {
        closeProbe()
        super.onPause()
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }
}
