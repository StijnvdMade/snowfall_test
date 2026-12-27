package nl.stijn.snowfall

import java.io.File
import java.io.OutputStream
import java.time.Instant
import org.json.JSONArray

class Export(private val db: Store, private val cache: File) {
    fun write(id: Long, kind: String, output: OutputStream) {
        if (kind == "sqlite") {
            val file = File.createTempFile("snow", ".db", cache)
            try {
                db.writableDatabase.execSQL("VACUUM INTO ?", arrayOf(file.absolutePath))
                file.inputStream().use { it.copyTo(output) }
            } finally {
                file.delete()
            }
            return
        }
        output.bufferedWriter().use { writer ->
            fun line(value: String) = writer.appendLine(value)
            val falls = db.falls(id)
            when (kind) {
                "json" -> line(JSONArray(falls).toString())
                "csv" -> {
                    val keys =
                        "id,t,lat,lon,accuracy,speed,peak,spin,impact,confidence,status,version,config"
                    line(keys)
                    for (f in falls) line(
                        keys.split(",").joinToString(",") {
                            val value = f[it]?.toString().orEmpty().replace("\"", "\"\"")
                            "\"$value\""
                        }
                    )
                }
                "raw" -> {
                    line("fall,t,ax,ay,az,wx,wy,wz,gps_t,lat,lon,accuracy,speed,altitude")
                    for (f in falls) {
                        val raw =
                            db.rows("SELECT raw FROM falls WHERE id=?", f["id"] as Long)
                                .single()["raw"] ?: continue
                        val samples = JSONArray(raw as String)
                        for (i in 0 until samples.length()) {
                            val row = samples.getJSONArray(i)
                            line(
                                "${f["id"]}," +
                                    (0 until row.length()).joinToString(",") {
                                        if (row.isNull(it)) "" else row.get(it).toString()
                                    }
                            )
                        }
                    }
                }
                "gpx" -> {
                    line("""<?xml version="1.0" encoding="UTF-8"?>""")
                    line(
                        """<gpx version="1.1" creator="Snowfall" xmlns="http://www.topografix.com/GPX/1/1">"""
                    )
                    for (f in falls) if (f["lat"] != null && f["status"] != "onjuist")
                        line(
                            """<wpt lat="${f["lat"]}" lon="${f["lon"]}"><time>${Instant.ofEpochMilli(f["t"] as Long)}</time><name>Val ${f["id"]}</name></wpt>"""
                        )
                    line("<trk><name>Snowfall $id</name>")
                    var segment: Any? = null
                    for (p in db.rows("SELECT * FROM points WHERE ride=? ORDER BY t", id)) {
                        if (segment != p["segment"]) {
                            if (segment != null) line("</trkseg>")
                            line("<trkseg>")
                            segment = p["segment"]
                        }
                        line("""<trkpt lat="${p["lat"]}" lon="${p["lon"]}">""")
                        p["altitude"]?.let { line("<ele>$it</ele>") }
                        line("<time>${Instant.ofEpochMilli(p["t"] as Long)}</time></trkpt>")
                    }
                    if (segment != null) line("</trkseg>")
                    line("</trk></gpx>")
                }
                else -> error("Onbekend formaat")
            }
        }
    }
}
