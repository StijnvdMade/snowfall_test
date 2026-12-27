package nl.stijn.snowfall

import android.database.sqlite.SQLiteDatabase
import java.io.ByteArrayOutputStream
import java.io.File
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config as TestConfig

@RunWith(RobolectricTestRunner::class)
@TestConfig(sdk = [34])
class StoreTest {
    @Test
    fun databaseAndExportsSurviveReopen() {
        val ctx = RuntimeEnvironment.getApplication()
        val db = Store.get(ctx)
        val c = Config(mapOf("impact" to 3.1))
        db.save(c)
        val id = db.start(1000, c)
        val p = Fix(2000, 45.0, 6.0, 3.0, 12.0, 1000.0)
        db.point(id, p, 0)
        db.writableDatabase.execSQL("UPDATE rides SET end=5000")
        db.manual(id, 3000)
        val data =
            listOf(
                Sample(2000, Vec(1.0, 2.0, 3.0), null, p),
                Sample(3000, Vec(4.0, 5.0, 6.0), null, null),
            )
        assertEquals(data, decode(encode(data)))
        db.fall(id, Fall(2200, p, 12.0, 4.0, null, 45, 75, data), c)
        db.heart(id, mapOf(2500L to 98))
        db.close()
        assertEquals("onderbroken", db.rides().single()["state"])
        assertEquals(2L, db.rides().single()["falls"])
        assertEquals(3.1, db.config().impact, 0.01)
        assertEquals(1, (db.details(id)["heart"] as List<*>).size)
        val export = Export(db, ctx.cacheDir)
        fun text(kind: String) =
            ByteArrayOutputStream().also { export.write(id, kind, it) }.toString("UTF-8")
        assertTrue(text("gpx").contains("<ele>1000.0</ele>"))
        assertTrue(text("csv").contains("handmatig"))
        assertTrue(text("json").contains("automatisch"))
        val raw = text("raw").lines()[1].split(",")
        assertEquals(listOf(1.0, 2.0, 3.0), raw.slice(2..4).map { it.toDouble() })
        assertEquals("", raw[5])
        val file = File(ctx.cacheDir, "test.sqlite")
        file.outputStream().use { export.write(id, "sqlite", it) }
        SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { copy ->
            copy.rawQuery("SELECT count(*) FROM falls", null).use {
                it.moveToFirst()
                assertEquals(2, it.getInt(0))
            }
        }
        val f = db.falls(id).first()["id"] as Long
        db.review(f, "onjuist")
        assertEquals(1L, db.rides().single()["falls"])
        db.review(f, "bevestigd")
        assertEquals(2L, db.rides().single()["falls"])
        db.review(f, "verwijder")
        assertEquals(1, db.falls(id).size)
    }
}
