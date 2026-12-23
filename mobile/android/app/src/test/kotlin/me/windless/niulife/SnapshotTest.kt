package me.windless.niulife

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test
import java.time.LocalDate

/** The snapshot Flutter sends (schedule_gateway.dart), parsed and queried as the widgets do. */
class SnapshotTest {
    private fun block(id: String, weekday: Int, start: Int, end: Int, lastDay: String? = null) =
        JSONObject().put("id", id).put("title", "課 $id").put("room", "A101")
            .put("weekday", weekday).put("startMinute", start).put("endMinute", end)
            .apply { if (lastDay != null) put("lastDay", lastDay) }

    private fun snapshot(vararg blocks: JSONObject) = JSONObject()
        .put("version", 1).put("timeZone", "Asia/Taipei")
        .put("semesterStart", "2026-09-07").put("semesterEnd", "2027-01-15")
        .put("blocks", JSONArray(blocks.toList()))

    @Test fun parsesAndOrdersADay() {
        val parsed = Snapshot.parse(snapshot(block("b", 1, 600, 650), block("a", 1, 490, 540), block("c", 2, 490, 540)))
        val monday = LocalDate.of(2026, 9, 14)
        assertEquals(listOf("a", "b"), parsed.on(monday).map { it.id })
        assertEquals(emptyList<Block>(), parsed.on(LocalDate.of(2027, 2, 1)))
    }

    @Test fun customCoursesStopAfterTheirLastDay() {
        val parsed = Snapshot.parse(snapshot(block("x", 1, 490, 540, lastDay = "2026-09-14")))
        assertEquals(1, parsed.on(LocalDate.of(2026, 9, 14)).size)
        assertEquals(0, parsed.on(LocalDate.of(2026, 9, 21)).size)
    }

    @Test fun rejectsWhatFlutterNeverSends() {
        assertThrows(IllegalArgumentException::class.java) {
            Snapshot.parse(snapshot(block("a", 8, 490, 540)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            Snapshot.parse(snapshot(block("a", 1, 540, 490)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            Snapshot.parse(snapshot(block("a", 1, 490, 540), block("a", 2, 490, 540)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            Snapshot.parse(snapshot().put("timeZone", "UTC"))
        }
    }

    @Test fun coloursAreOpaqueHex() {
        assertEquals(0xFF336699.toInt(), hexColor("#336699"))
        assertNull(hexColor("336699"))
        assertNull(hexColor("#33669"))
    }
}
