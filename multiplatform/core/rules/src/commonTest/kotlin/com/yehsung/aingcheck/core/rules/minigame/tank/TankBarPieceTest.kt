// 원본: Tests/checkTests/TankBarPieceTests.swift @ feat/tank-1206(막대 벽 조각 규칙 시험)
package com.yehsung.aingcheck.core.rules.minigame.tank

import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 아잉 탱크 — 막대 벽(K) 조각. 골든 `tank/bars` 는 맥 생성기가 냈고 파이썬 참조(지도 글자만 봄)와 같다 — 20판 막대 칸마다 조각을 Kotlin 이 다시 짓고 견준다.
 */
class TankBarPieceTest {
    @Test
    fun matchesGolden() {
        val file = Golden.load("tank/bars")
        assertEquals(TankStages.count, file.cases.size)
        for (def in TankStages.all) {
            val layout = requireNotNull(def.parse()) { "판 ${def.number} 지도" }
            val mine = layout.cells.indices.mapNotNull { c -> TankBarRule.piece(layout.cells, c)?.let { "$c:${it.code}" } }.joinToString(" ")
            val case = file.case("stage-${def.number}")
            assertEquals(def.number, case["number"]!!.jsonPrimitive.int)
            assertEquals(case.string("bars"), mine, "판 ${def.number} 막대 조각")
        }
    }

    @Test
    fun countsInTwentyStages() {
        val all = TankStages.all.flatMap { def ->
            val cells = def.parse()!!.cells
            cells.indices.mapNotNull { TankBarRule.piece(cells, it)?.code }
        }
        val counts = all.groupingBy { it }.eachCount()
        assertEquals(mapOf("end-h" to 25, "end-h-flip" to 25, "mid-h" to 17, "end-v" to 6, "end-v-flip" to 6, "mid-v" to 4), counts)
    }

    private fun cells(vararg rows: String): IntArray {
        val out = IntArray(TankConst.cellCount)
        rows.forEachIndexed { y, row -> row.forEachIndexed { x, ch -> if (ch == 'K') out[y * TankConst.cols + x] = 2 } }
        return out
    }

    @Test
    fun horizontalRun() {
        val c = cells("", ".KKK")
        val a = TankBarRule.piece(c, 14)!!
        val b = TankBarRule.piece(c, 15)!!
        val z = TankBarRule.piece(c, 16)!!
        assertEquals(listOf("end-h", "mid-h", "end-h-flip"), listOf(a.code, b.code, z.code))
        assertTrue(!a.joinsImageLeft && a.joinsImageRight)
        assertTrue(b.joinsImageLeft && b.joinsImageRight)
        assertTrue(!z.joinsImageLeft && z.joinsImageRight)
        assertNull(TankBarRule.piece(c, 13))
    }

    @Test
    fun verticalRun() {
        val c = cells("", "..K", "..K")
        val top = TankBarRule.piece(c, 15)!!
        val bottom = TankBarRule.piece(c, 28)!!
        assertEquals("end-v", top.code)
        assertEquals("end-v-flip", bottom.code)
        assertFalse(top.joinsImageLeft)
        assertTrue(top.joinsImageRight)
        assertFalse(bottom.joinsImageLeft)
        assertTrue(bottom.joinsImageRight)
    }

    @Test
    fun edges() {
        assertEquals("single", TankBarRule.piece(cells("K"), 0)?.code)
        val corner = cells("KK", "K.")
        assertEquals("end-h", TankBarRule.piece(corner, 0)?.code)
        assertEquals("end-v-flip", TankBarRule.piece(corner, 13)?.code)
        val wrap = cells("............K", "K")
        assertEquals("single", TankBarRule.piece(wrap, 12)?.code)
        assertEquals("single", TankBarRule.piece(wrap, 13)?.code)
    }
}
