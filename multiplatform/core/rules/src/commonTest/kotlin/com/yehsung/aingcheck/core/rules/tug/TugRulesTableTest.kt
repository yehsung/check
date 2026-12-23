// 원본: Tests/checkTests/V03xxTugRulesTests.swift @ 1774ac72(feat/aing-tug) — 아잉 줄다리기 1:1 Android
package com.yehsung.aingcheck.core.rules.tug

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 아잉 줄다리기 판 규칙 — **맥 · 서버와 같은 표**(Tests/checkTests/Fixtures/tug/ 의 tsv 셋). 표는 tug/fixtures/gen_judge.py(세 번째 구현 —
 * 기준)가 만들고 서버 하네스 t_00_rules.sql 이 같은 표를 서버 `tug__judge` · `tug__bound` 로 잰다. 기기마다 판정이 다르면 여기서 빨개진다.
 */
class TugRulesTableTest {
    private fun rows(name: String): List<List<String>> =
        RepoFiles.readText("Tests/checkTests/Fixtures/tug/$name").split("\n")
            .filter { it.isNotEmpty() && !it.startsWith("#") }
            .map { it.split("\t") }

    private fun ints(field: String): List<Int> = if (field == "-") emptyList() else field.split(",").map { it.toInt() }
    private fun optionals(field: String): List<Int?> = if (field == "-") emptyList() else field.split(",").map { if (it == "n") null else it.toInt() }

    /** 세 판 두 판(12-11 · #d_6SQBVdnxN5ur · #d_kH9fVK4xqz7l) — rounds.tsv 40 줄을 서버 `tug__rounds_judge` · 맥과 같이 잰다. */
    @Test
    fun roundsMatchTable() {
        val rows = rows("rounds.tsv")
        assertEquals(40, rows.size)
        for (row in rows) {
            val results = if (row[0] == "-") emptyList() else row[0].map {
                when (it) { 'c' -> TugRules.Result.challengerWin; 'o' -> TugRules.Result.opponentWin; else -> TugRules.Result.draw }
            }
            assertEquals(row[1], TugRules.roundsResult(results).rawValue, row[0])
        }
        assertTrue(TugRules.rounds == 3 && TugRules.roundBreakMs == 4_000)
        assertEquals(TugRules.Result.draw, TugRules.roundsResult(listOf(TugRules.Result.challengerWin, TugRules.Result.opponentWin, TugRules.Result.draw)), "1승 1패 1무 = 비김")
    }

    @Test
    fun scheduleMatchesTable() {
        val rows = rows("schedule.tsv")
        assertEquals(TugRules.beats, rows.size)
        for (row in rows) {
            val k = row[0].toInt()
            assertEquals(row[1].toInt(), TugRules.beatAt(k), "t($k)")
            assertEquals(row[2].toInt(), TugRules.bound(k), "m($k)")
        }
        assertTrue(TugRules.bound(-1) == 250 && TugRules.beatAt(40) == 19_250 && TugRules.bound(40) == 19_500)
        assertTrue(TugRules.durationMs == 20_000 && TugRules.line == 15 && TugRules.beats == 41)
    }

    @Test
    fun judgeMatchesTable() {
        val rows = rows("judge.tsv")
        assertTrue(rows.size >= 70, "판정 표가 짧다: ${rows.size}")
        for (row in rows) {
            val v = TugRules.judge(optionals(row[2]), ints(row[3]), optionals(row[4]), ints(row[5]), final = row[1] == "1")
            assertEquals(listOf(row[6], row[7], row[8], row[9]), listOf(v.result.rawValue, v.reason.rawValue, v.beat.toString(), v.pos.toString()), row[0])
        }
    }

    @Test
    fun pressAssignmentMatchesTable() {
        for (row in rows("assign.tsv")) {
            val r = TugRules.resolve(ints(row[0]))
            assertEquals(optionals(row[1]), r.hits, "presses ${row[0].take(60)}")
            assertEquals(ints(row[2]), r.extras, "presses ${row[0].take(60)}")
        }
    }

    @Test
    fun powerAndGrades() {
        assertTrue(TugRules.power(60, 0) == 3 && TugRules.power(-61, 0) == 2)
        assertTrue(TugRules.power(120, 0) == 2 && TugRules.power(121, 0) == 1)
        assertTrue(TugRules.power(200, 0) == 1 && TugRules.power(201, 0) == 0 && TugRules.power(null, 0) == 0)
        assertTrue(TugRules.power(0, 2) == 1 && TugRules.power(0, 5) == 0)
        assertEquals(TugRules.Grade.great, TugRules.grade(10, 0))
        assertEquals(TugRules.Grade.good, TugRules.grade(100, 0))
        assertEquals(TugRules.Grade.ok, TugRules.grade(180, 0))
        assertEquals(TugRules.Grade.miss, TugRules.grade(null, 0))
        assertEquals(TugRules.Grade.slip, TugRules.grade(0, 1))
    }

    @Test
    fun pressLog() {
        var log = TugPressLog()
        val taken = mutableListOf<Boolean>()
        for (ms in listOf(495, 520, 1_010, 100, 19_600)) {
            val next = log.press(ms)
            taken += next != null
            if (next != null) log = next
        }
        // 25ms 뒤 = 자동 누르기로 보고 버림 · 첫 박자 창 앞 · 마지막 박자 창 뒤는 안 셈.
        assertEquals(listOf(true, false, true, false, false), taken)
        assertEquals(listOf(495, 1_010), log.presses)
        val early = log.closed(1_100)
        assertEquals(listOf<Int?>(-5), early.hits, "박자 1(1000)의 창은 1250 까지 열려 있다")
        assertEquals(listOf(0), early.extras)
        assertEquals(listOf<Int?>(-5, 10), log.open(1_100).hits, "화면은 열린 박자의 누름도 곧바로 그린다")
        assertEquals(listOf<Int?>(-5, 10), log.closed(1_250).hits)
        assertNull(TugRules.beatIndex(100))
        assertNotNull(TugRules.beatIndex(251))
    }

    @Test
    fun displayPosition() {
        val mine = List<Int?>(8) { 0 }
        val none = List(8) { 0 }
        assertEquals(15, TugRules.displayPosition(mine, none, emptyList(), emptyList()))
        assertEquals(-6, TugRules.displayPosition(listOf(null), listOf(0), listOf(0, 0), listOf(0, 0)))
    }

    @Test
    fun botLevels() {
        assertEquals(TugBot.presses(TugBotLevel.normal, 42uL), TugBot.presses(TugBotLevel.normal, 42uL))
        assertNotEquals(TugBot.presses(TugBotLevel.normal, 42uL), TugBot.presses(TugBotLevel.normal, 43uL))
        fun power(level: TugBotLevel, seed: ULong): Int {
            val r = TugRules.resolve(TugBot.presses(level, seed))
            return r.hits.indices.sumOf { TugRules.power(r.hits[it], r.extras[it]) }
        }
        var easy = 0
        var normal = 0
        var hard = 0
        for (seed in 1uL..40uL) {
            easy += power(TugBotLevel.easy, seed)
            normal += power(TugBotLevel.normal, seed)
            hard += power(TugBotLevel.hard, seed)
            for (p in TugBot.presses(TugBotLevel.hard, seed)) assertNotNull(TugRules.beatIndex(p))
        }
        assertTrue(easy < normal && normal < hard, "쉬움 $easy · 보통 $normal · 어려움 $hard")
        assertTrue(hard / 40 < TugRules.beats * 3, "어려움도 41박자 모두 영차는 아니다")
        assertEquals(1, TugBot.roundHalfAway(0.5))
        assertEquals(-1, TugBot.roundHalfAway(-0.5))
    }
}
