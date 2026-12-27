package nl.stijn.snowfall

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import org.json.JSONObject

typealias Row = Map<String, Any?>

fun encode(data: List<Sample>): String {
    val result = JSONArray()
    for (s in data) {
        val p = s.fix
        result.put(
            JSONArray(
                listOf(
                    s.t,
                    s.a.x,
                    s.a.y,
                    s.a.z,
                    s.w?.x,
                    s.w?.y,
                    s.w?.z,
                    p?.t,
                    p?.lat,
                    p?.lon,
                    p?.accuracy,
                    p?.speed,
                    p?.altitude,
                )
            )
        )
    }
    return result.toString()
}

fun decode(raw: String): List<Sample> {
    val data = JSONArray(raw)
    return List(data.length()) { i ->
        val s = data.getJSONArray(i)
        fun optional(n: Int) = if (s.isNull(n)) null else s.getDouble(n)
        fun vec(n: Int) = Vec(s.getDouble(n), s.getDouble(n + 1), s.getDouble(n + 2))
        Sample(
            s.getLong(0),
            vec(1),
            if (s.isNull(4)) null else vec(4),
            if (s.isNull(7)) null
            else
                Fix(
                    s.getLong(7),
                    s.getDouble(8),
                    s.getDouble(9),
                    s.getDouble(10),
                    optional(11),
                    optional(12),
                ),
        )
    }
}

class Store private constructor(context: Context) : SQLiteOpenHelper(context, "snow.db", null, 2) {
    companion object {
        @Volatile private var instance: Store? = null

        fun get(context: Context): Store =
            instance
                ?: synchronized(this) {
                    instance ?: Store(context.applicationContext).also { instance = it }
                }
    }

    override fun onConfigure(db: SQLiteDatabase) {
        db.setForeignKeyConstraintsEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE rides(id INTEGER PRIMARY KEY, start INTEGER, end INTEGER,
            state TEXT, duration INTEGER DEFAULT 0, moving INTEGER DEFAULT 0, still INTEGER DEFAULT 0,
            distance REAL DEFAULT 0, top REAL, gain REAL DEFAULT 0, loss REAL DEFAULT 0, config TEXT)"""
        )
        db.execSQL(
            """CREATE TABLE points(ride INTEGER REFERENCES rides ON DELETE CASCADE,
            t INTEGER, lat REAL, lon REAL, accuracy REAL, speed REAL, altitude REAL, segment INTEGER,
            PRIMARY KEY(ride,t))"""
        )
        db.execSQL(
            """CREATE TABLE falls(id INTEGER PRIMARY KEY, ride INTEGER REFERENCES rides ON DELETE CASCADE,
            t INTEGER, lat REAL, lon REAL, accuracy REAL, speed REAL, peak REAL, spin REAL,
            impact INTEGER, confidence INTEGER, status TEXT, version TEXT, config TEXT, raw TEXT)"""
        )
        db.execSQL("CREATE INDEX moments ON falls(ride,t)")
        db.execSQL(
            "CREATE TABLE gaps(ride INTEGER REFERENCES rides ON DELETE CASCADE,t INTEGER, reason TEXT)"
        )
        db.execSQL("CREATE TABLE settings(id INTEGER PRIMARY KEY, config TEXT)")
        onUpgrade(db, 1, 2)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2)
            db.execSQL(
                """CREATE TABLE heart(ride INTEGER REFERENCES rides ON DELETE CASCADE,
            t INTEGER, bpm INTEGER, PRIMARY KEY(ride,t))"""
            )
    }

    override fun onOpen(db: SQLiteDatabase) {
        // Singleton opens once per process. Never silently resume a stale recording.
        db.beginTransaction()
        try {
            db.execSQL(
                "INSERT INTO gaps SELECT id,end,'Proces gestopt • laatste opslag' FROM rides WHERE state IN ('live','pauze')"
            )
            db.execSQL("UPDATE rides SET state='onderbroken' WHERE state IN ('live','pauze')")
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun rows(sql: String, vararg args: Long): List<Row> =
        readableDatabase.rawQuery(sql, args.map { it.toString() }.toTypedArray()).use { c ->
            val names = c.columnNames
            buildList {
                while (c.moveToNext()) add(
                    names.indices.associate { i ->
                        names[i] to
                            when (c.getType(i)) {
                                Cursor.FIELD_TYPE_INTEGER -> c.getLong(i)
                                Cursor.FIELD_TYPE_FLOAT -> c.getDouble(i)
                                Cursor.FIELD_TYPE_NULL -> null
                                else -> c.getString(i)
                            }
                    }
                )
            }
        }

    fun config(): Config {
        val json =
            JSONObject(
                rows("SELECT config FROM settings").firstOrNull()?.get("config") as? String ?: "{}"
            )
        return Config(json.keys().asSequence().associateWith { json.getDouble(it) })
    }

    fun save(c: Config) =
        writableDatabase.execSQL(
            "REPLACE INTO settings VALUES(1,?)",
            arrayOf<Any?>(JSONObject(c.map()).toString()),
        )

    fun start(t: Long, c: Config) =
        writableDatabase.insertOrThrow(
            "rides",
            null,
            ContentValues().apply {
                put("start", t)
                put("end", t)
                put("state", "live")
                put("config", JSONObject(c.map()).toString())
            },
        )

    fun gap(id: Long, t: Long, reason: String) =
        writableDatabase.execSQL("INSERT INTO gaps VALUES(?,?,?)", arrayOf<Any?>(id, t, reason))

    fun point(id: Long, p: Fix, segment: Int) =
        writableDatabase.execSQL(
            "INSERT OR IGNORE INTO points VALUES(?,?,?,?,?,?,?,?)",
            arrayOf<Any?>(id, p.t, p.lat, p.lon, p.accuracy, p.speed, p.altitude, segment),
        )

    fun fall(id: Long, f: Fall, c: Config) {
        writableDatabase.execSQL(
            """INSERT INTO falls(ride,t,lat,lon,accuracy,speed,peak,spin,impact,
            confidence,status,version,config,raw) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
            arrayOf<Any?>(
                id,
                f.time,
                f.position?.lat,
                f.position?.lon,
                f.position?.accuracy,
                f.speed,
                f.peak,
                f.spin,
                f.impact,
                f.confidence,
                "automatisch",
                VERSION,
                JSONObject(c.map()).toString(),
                encode(f.samples),
            ),
        )
    }

    fun manual(id: Long, t: Long) {
        val r = rows("SELECT * FROM rides WHERE id=? AND start<=? AND end>=?", id, t, t).single()
        val p =
            rows(
                    "SELECT * FROM points WHERE ride=? AND abs(t-?)<=3000 ORDER BY abs(t-?) LIMIT 1",
                    id,
                    t,
                    t,
                )
                .firstOrNull()
        val v =
            rows(
                    "SELECT speed FROM points WHERE ride=? AND t<? AND t>=? ORDER BY t DESC LIMIT 1",
                    id,
                    t,
                    t - (JSONObject(r["config"] as String).getDouble("before") * 1000).toLong(),
                )
                .firstOrNull()
        writableDatabase.execSQL(
            "INSERT INTO falls(ride,t,lat,lon,accuracy,speed,status) VALUES(?,?,?,?,?,?,'handmatig')",
            arrayOf<Any?>(id, t, p?.get("lat"), p?.get("lon"), p?.get("accuracy"), v?.get("speed")),
        )
    }

    fun review(id: Long, status: String) {
        if (status == "verwijder") writableDatabase.delete("falls", "id=?", arrayOf(id.toString()))
        else {
            require(status in listOf("bevestigd", "onjuist"))
            writableDatabase.execSQL(
                "UPDATE falls SET status=? WHERE id=?",
                arrayOf<Any?>(status, id),
            )
        }
    }

    fun replay(id: Long): Row {
        val data = decode(rows("SELECT raw FROM falls WHERE id=?", id).single()["raw"] as String)
        val detector = Detector(config())
        val f = data.firstNotNullOfOrNull(detector::push)
        return mapOf(
            "confidence" to f?.confidence,
            "time" to f?.time,
            "span" to data.last().t - data.first().t,
        )
    }

    fun rides() =
        rows(
            """SELECT r.*,count(f.id) AS falls,max(f.peak) AS peak,max(f.speed) AS fastest
        FROM rides r LEFT JOIN falls f ON r.id=f.ride AND f.status!='onjuist'
        GROUP BY r.id ORDER BY start DESC"""
        )

    fun falls(id: Long) =
        rows(
            """SELECT id,t,lat,lon,accuracy,speed,peak,spin,impact,confidence,status,
        version,config FROM falls WHERE ride=? ORDER BY t""",
            id,
        )

    fun details(id: Long): Row =
        mapOf(
            "points" to rows("SELECT * FROM points WHERE ride=? ORDER BY t", id),
            "falls" to falls(id),
            "gaps" to rows("SELECT * FROM gaps WHERE ride=? ORDER BY t", id),
            "heart" to rows("SELECT t,bpm FROM heart WHERE ride=? ORDER BY t", id),
        )

    fun heart(id: Long, samples: Map<Long, Int>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete("heart", "ride=?", arrayOf(id.toString()))
            for ((t, bpm) in samples) db.execSQL(
                "INSERT INTO heart VALUES(?,?,?)",
                arrayOf<Any?>(id, t, bpm),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}
