// 원본: Tests/checkTests/V03xxYutRulesTests.swift @ 9c3e0f9f(feat/aing-yut) — 아잉 윷놀이 1:1 Android
package com.yehsung.aingcheck.core.rules.yut

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

/** 시험용 고정 난수(맥 시험 YRRNG 와 같은 splitmix 꼴 — 같은 씨앗이면 기기마다 같은 판). */
private class YRRng(seed: Long) {
    private var state: ULong = seed.toULong()
    fun next(): ULong {
        state = state * 6364136223846793005uL + 1442695040888963407uL
        var z = state
        z = (z xor (z shr 30)) * 0xbf58476d1ce4e5b9uL
        z = (z xor (z shr 27)) * 0x94d049bb133111ebuL
        return z xor (z shr 31)
    }
    fun roll(): Int = (next() % 16uL).toInt()
    fun below(n: Int): Int = (next() % n.toULong()).toInt()
}

/**
 * 아잉 윷놀이 규칙(YUT/SPEC.md §2 Y-01 ~ Y-16). 전수 표 `Tests/checkTests/Fixtures/yut/dest.tsv` 는 서버 하네스 t_00_dest.sql · 맥 시험과
 * **같은 파일**이다 — 셋 중 하나가 갈리면 연습판과 서버 판이 다른 자리로 말을 보낸다.
 */
class YutRulesTableTest {
    private fun GameRef.mv(result: YutThrow, piece: Int): YutMoveOutcome {
        val (next, outcome) = g.applyMove(result, piece) ?: fail("규칙에 없는 움직임 $result / $piece")
        g = next
        return outcome
    }

    private fun GameRef.th(t: YutThrow) {
        g = g.applyThrow(t) ?: fail("던질 수 없는 단계 ${g.phase}")
    }

    private class GameRef(var g: YutGameState)

    @Test
    fun destinationTableMatchesServerFixture() {
        val rows = RepoFiles.readText("Tests/checkTests/Fixtures/yut/dest.tsv").split("\n").filter { it.isNotEmpty() }.map { it.split("\t") }
        assertEquals(198, rows.size)
        for (row in rows) {
            val pos = row[0].toInt()
            val prev = row[1].toInt()
            val t = assertNotNull(YutThrow.of(row[2].toInt()))
            val got = YutBoard.destination(pos, prev, t)
            if (row[3] == "nil") {
                assertNull(got, "$pos/$prev $t 는 못 움직여야 한다")
            } else {
                assertEquals(YutStep(row[3].toInt(), row[4].toInt()), got, "$pos/$prev $t")
            }
        }
    }

    @Test
    fun throwTable() {
        assertEquals(listOf(-1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 4, 5), (0 until 16).map { YutThrow.fromRoll(it).rawValue })
        assertEquals(16, YutThrow.entries.sumOf { it.ways })
        assertEquals(listOf(YutThrow.yut, YutThrow.mo), YutThrow.entries.filter { it.throwsAgain })
        assertTrue(YutThrow.entries.all { it.sticksFlat.size == 4 })
        assertTrue(YutThrow.geol.sticksFlat.count { it } == 3 && YutThrow.mo.sticksFlat.count { it } == 0)
    }

    @Test
    fun shortcutsOnlyFromStandingCorners() {
        assertEquals(22, YutBoard.destination(5, -1, YutThrow.geol)?.pos, "오른쪽 위 모서리에서 걸 = 방")
        assertEquals(7, YutBoard.destination(4, -1, YutThrow.geol)?.pos, "4 에서 걸 = 모서리를 지나 7")
        assertEquals(23, YutBoard.destination(5, -1, YutThrow.yut)?.pos, "방을 지나면 첫 대각 그대로 23")
        assertEquals(27, YutBoard.destination(10, -1, YutThrow.yut)?.pos, "둘째 대각은 방을 지나 27")
        assertEquals(27, YutBoard.destination(22, 21, YutThrow.do_)?.pos, "방에 서면 참먹이 쪽(27)")
        assertEquals(YutBoard.out, YutBoard.destination(22, 21, YutThrow.yut)?.pos, "방에서 윷 = 남")
    }

    @Test
    fun startPointRules() {
        assertEquals(YutStep(0, 19), YutBoard.destination(19, -1, YutThrow.do_))
        assertEquals(YutBoard.out, YutBoard.destination(0, 19, YutThrow.do_)?.pos)
        assertEquals(19, YutBoard.destination(0, 19, YutThrow.backDo)?.pos)
        assertEquals(28, YutBoard.destination(0, 28, YutThrow.backDo)?.pos)
        assertEquals(YutStep(0, 19), YutBoard.destination(1, -1, YutThrow.backDo))
        assertNull(YutBoard.destination(YutBoard.home, -1, YutThrow.backDo), "대기 말은 빽도로 못 움직인다")
    }

    @Test
    fun stackingCaptureBonusAndWaste() {
        val r = GameRef(YutGameState.initial(YutSetup(2), firstSeat = 0))
        // 빽도뿐인데 말판에 말이 없으면 버리고 넘긴다.
        r.th(YutThrow.backDo)
        assertTrue(r.g.turnSeat == 1 && r.g.pending.isEmpty() && r.g.phase == YutPhase.throwing)
        // 1번: 도 → 1.
        r.th(YutThrow.do_)
        r.mv(YutThrow.do_, 0)
        assertTrue(r.g.pieces[1][0].pos == 1 && r.g.turnSeat == 0)
        // 0번: 윷(한 번 더) · 도 → 줄 [4, 1]. 도로 새 말 1 → 1번 말 잡음 → 덤 던지기.
        r.th(YutThrow.yut)
        assertTrue(r.g.phase == YutPhase.throwing && r.g.throwsLeft == 1)
        r.th(YutThrow.do_)
        assertEquals(listOf(YutThrow.yut, YutThrow.do_), r.g.pending)
        assertEquals(YutPhase.moving, r.g.phase)
        val capture = r.mv(YutThrow.do_, 3)
        assertEquals(0, capture.move.piece, "대기 말 아무 번호 → 가장 작은 대기 말")
        assertTrue(capture.bonusThrow && r.g.pieces[1][0].isHome && r.g.pieces[0][0].pos == 1)
        assertTrue(r.g.phase == YutPhase.throwing && r.g.throwsLeft == 1 && r.g.pending == listOf(YutThrow.yut))
        // 덤 던지기 개 → 줄 [4, 2]. 개로 새 말 2 … 윷으로 1 → 5.
        r.th(YutThrow.gae)
        r.mv(YutThrow.gae, 1)
        val toCorner = r.mv(YutThrow.yut, 0)
        assertTrue(toCorner.move.to == 5 && r.g.turnSeat == 1)
        // 1번 차례 넘김 → 0번: 걸 — 2 에 선 말을 5 로 → 업힘.
        r.th(YutThrow.backDo)
        r.th(YutThrow.geol)
        val stack = assertNotNull(r.g.legalMoves().firstOrNull { it.group == listOf(1) })
        assertTrue(stack.to == 5 && stack.stacksWith == listOf(0))
        r.mv(YutThrow.geol, 1)
        assertTrue(r.g.pieces[0][0].pos == 5 && r.g.pieces[0][1].pos == 5)
        // 업힌 묶음은 함께 움직이고 함께 잡힌다.
        r.th(YutThrow.do_) // 1번: 새 말 1
        r.mv(YutThrow.do_, 0)
        r.th(YutThrow.do_) // 0번: 업힌 묶음 5 → 20
        val pair = assertNotNull(r.g.legalMoves().firstOrNull { it.group == listOf(0, 1) })
        r.mv(YutThrow.do_, pair.piece)
        assertTrue(r.g.pieces[0][0].pos == 20 && r.g.pieces[0][1].pos == 20)
    }

    @Test
    fun teamsSharePieces() {
        val r = GameRef(YutGameState.initial(YutSetup(4), firstSeat = 0))
        assertTrue(r.g.setup.teams && r.g.setup.sides == 2 && r.g.pieces.size == 2)
        r.th(YutThrow.do_)
        r.mv(YutThrow.do_, 0)
        r.th(YutThrow.do_) // 1번 자리(편 1)
        r.mv(YutThrow.do_, 0) // 편 0 의 말을 잡는다
        assertTrue(r.g.pieces[0][0].isHome)
        r.th(YutThrow.gae) // 1번 덤
        r.mv(YutThrow.gae, 0)
        assertTrue(r.g.turnSeat == 2 && r.g.turnSide == 0, "2번 자리는 편 0")
        assertEquals(4, YutSetup(4, teams = false).sides)
        assertFalse(YutSetup(3, teams = true).teams, "3명은 편 없음")
    }

    /** 1:1(대표 결정) 앱 판은 언제나 두 자리 · 두 편 · 말 넷이다 — 맥 연습판 · 서버 1:1 방과 같은 꾸밈. */
    @Test
    fun oneOnOneSetup() {
        val s = YutSetup(2)
        assertTrue(s.players == 2 && !s.teams && s.sides == 2 && s.piecesPerSide == YutRules.piecesPerSide)
        assertEquals(listOf(0), s.seats(0))
        assertEquals(listOf(1), s.seats(1))
    }

    @Test
    fun randomGamesTerminate() {
        for (setup in listOf(YutSetup(2), YutSetup(3), YutSetup(4), YutSetup(4, teams = false))) {
            for (seed in 0 until 500) {
                val rng = YRRng(seed.toLong() * 7919 + (setup.players * 31 + if (setup.teams) 1 else 0))
                var g = YutGameState.initial(setup, firstSeat = seed % setup.players)
                var steps = 0
                while (g.winnerSide == null) {
                    steps += 1
                    if (steps > 20_000) fail("끝나지 않는다 $setup $seed")
                    g = when (g.phase) {
                        YutPhase.throwing -> g.applyThrow(YutThrow.fromRoll(rng.roll())) ?: fail("던질 수 없다")
                        YutPhase.moving -> {
                            val moves = g.legalMoves()
                            if (moves.isEmpty()) fail("움직임 없는 moving")
                            val m = moves[rng.below(moves.size)]
                            g.applyMove(m.result, m.piece)?.first ?: fail("legal 이 적용 안 된다 $m")
                        }
                        YutPhase.finished -> g
                    }
                    for (pos in 0 until YutBoard.stationCount) {
                        if (g.occupants(pos).size > 1) fail("한 자리에 두 편 $pos")
                    }
                }
                assertTrue(g.pieces.all { it.size == setup.piecesPerSide })
                assertTrue(g.pieces[g.winnerSide ?: 0].all { it.isOut })
            }
        }
    }

    @Test
    fun botBeatsRandom() {
        var wins = 0
        for (seed in 0 until 400) {
            val rng = YRRng(seed.toLong() + 99)
            var g = YutGameState.initial(YutSetup(2), firstSeat = seed % 2)
            while (g.winnerSide == null) {
                g = when (g.phase) {
                    YutPhase.throwing -> g.applyThrow(YutThrow.fromRoll(rng.roll()))!!
                    YutPhase.moving -> {
                        val moves = g.legalMoves()
                        val m = if (g.turnSide == 0) YutBot.choose(g)!! else moves[rng.below(moves.size)]
                        g.applyMove(m.result, m.piece)!!.first
                    }
                    YutPhase.finished -> g
                }
            }
            if (g.winnerSide == 0) wins += 1
        }
        assertTrue(wins > 280, "컴퓨터 승 $wins/400")
    }
}
