// 원본: Tests/CheckMobileKitTests/V1030YutPickRuleTests.swift — Android(판 20). 대표 확정 #d_w4LHqlxyiRT0.
package com.yehsung.aingcheck.core.rules.yut

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class YutPickRuleTest {
    private val g = YutGeometry(360f)
    private val home = YutBoard.home
    private val none = listOf(-1, -1, -1, -1)

    private fun game(mine: List<Int>, theirs: List<Int> = none, pending: List<YutThrow>) = YutGameState.initial(YutSetup(2, teams = false), 0)
        .copy(pieces = listOf(mine.map { YutPiece(it) }, theirs.map { YutPiece(it) }), phase = YutPhase.moving, pending = pending, throwsLeft = 0)

    /** 화면이 하는 그대로 한 점을 누른다. */
    private fun press(p: Pair<Float, Float>, s: YutGameState, picked: Int?, opacity: Double = 1.0): YutPickRule.Tap {
        val legal = s.legalMoves()
        val sources = YutPickRule.sources(legal, s, opacity)
        val pick = YutPickRule.effectivePick(picked, legal, s, sources)
        return YutPickRule.tap(p.first, p.second, pick, sources, YutPickRule.targets(pick, legal, s, g), g)
    }

    private fun targets(s: YutGameState, pick: Int) = YutPickRule.targets(pick, s.legalMoves(), s, g)
    private fun body(source: Int) = g.pieceCenter(YutPickRule.foot(source, g))

    @Test
    fun anyOrder() {
        val s = game(listOf(3, 8, -1, -1), pending = listOf(YutThrow.yut, YutThrow.mo, YutThrow.geol))
        val t = targets(s, 3)
        assertEquals(setOf(7, 8, 6), t.map { it.move.to }.toSet())
        val geol = t.first { it.move.result == YutThrow.geol }
        assertEquals(YutPickRule.Tap.Move(geol.move), press(g.pieceCenter(geol.foot), s, 3))
        assertEquals(listOf(YutThrow.yut, YutThrow.mo), s.applyMove(geol.move.result, geol.move.piece)!!.first.pending)
    }

    @Test
    fun newPieceSwitchCancel() {
        assertTrue(g.newPieceFoot.second > g.point(YutBoard.center).second + 20 && g.newPieceFoot.second < g.point(17).second - 20)
        val s = game(listOf(2, -1, -1, -1), pending = listOf(YutThrow.geol))
        assertEquals(YutPickRule.Tap.Pick(home), press(body(home), s, null))
        val label = g.newPieceFoot.first to g.newPieceFoot.second - g.pieceHeight * 1.2f
        assertEquals(YutPickRule.Tap.Pick(home), press(label, s, null), "'새 말' 글자를 눌러도 새 말이다")
        assertEquals(YutPickRule.Tap.Pick(2), press(body(2), s, home))
        assertEquals(YutPickRule.Tap.Cancel, press(body(home), s, home))
        assertEquals(YutPickRule.Tap.Cancel, press(100f to 180f, s, home))
        val crowded = game(listOf(17, 18, -1, -1), pending = listOf(YutThrow.do_))
        for (p in listOf(home, 17, 18)) assertEquals(YutPickRule.Tap.Pick(p), press(body(p), crowded, null))
    }

    @Test
    fun newPieceWaitsForTheSticks() {
        val landed = YutPickRule.newPieceOpacity(YutEvent.Thrown(YutThrow.geol), YutThrowMotion.landed)
        assertEquals(0.0, landed)
        assertEquals(1.0, YutPickRule.newPieceOpacity(YutEvent.Thrown(YutThrow.geol), YutThrowMotion.end))
        assertEquals(1.0, YutPickRule.newPieceOpacity(null, 0.0))
        val s = game(none, pending = listOf(YutThrow.geol))
        assertEquals(YutPickRule.Tap.Cancel, press(body(home), s, null, landed))
        assertEquals(YutPickRule.Tap.Move(s.legalMoves().first()), press(g.pieceCenter(g.point(3)), s, null), "하나뿐인 말은 저절로 골라진다")
        val two = game(listOf(2, -1, -1, -1), pending = listOf(YutThrow.geol))
        assertNull(YutPickRule.effectivePick(null, two.legalMoves(), two, setOf(2)), "새 말이 아직 안 섰을 뿐인데 하나뿐이라고 골랐다")
    }

    @Test
    fun occupiedShortcutAndExit() {
        val capture = game(listOf(6, 2, -1, -1), listOf(9, 9, -1, -1), listOf(YutThrow.yut, YutThrow.geol))
        val c = targets(capture, 6).first { it.move.captures.isNotEmpty() }
        assertEquals(2, c.move.captures.size)
        assertEquals(YutPickRule.Tap.Move(c.move), press(g.pieceCenter(c.foot), capture, 6))
        assertEquals(YutPickRule.Tap.Move(c.move), press(body(9), capture, 6))
        val stack = game(listOf(3, 5, -1, -1), pending = listOf(YutThrow.gae))
        val t = targets(stack, 3).single()
        assertEquals(YutPickRule.Tap.Move(t.move), press(body(5), stack, 3))
        assertEquals(YutPickRule.Tap.Pick(5), press(body(5), stack, null), "아직 안 골랐으면 그 말을 고른다")
        val corner = targets(game(listOf(5, 5, -1, -1), pending = listOf(YutThrow.geol)), 5).single()
        assertTrue(corner.move.to == YutBoard.center && corner.move.group == listOf(0, 1))
        val out = game(listOf(28, 18, 99, 99), pending = listOf(YutThrow.yut, YutThrow.geol))
        val exit = targets(out, 28).single()
        assertTrue(exit.move.exits && exit.move.result == YutThrow.geol && exit.foot.second > g.side * 0.99f)
        assertEquals(YutPickRule.Tap.Move(exit.move), press(g.pieceCenter(exit.foot), out, 28))
    }

    /**
     * 대표 12-22 "그냥 완전 겹쳐도 되거나 살짝만 틀고 거의 겹쳐도 되니 … 지금은 이동하는 칸이 어딘지 헷갈릴정도야".
     * 말이 있는 칸의 잔상은 높이 그대로 · 옆으로 말 폭의 5분의 1 안 · 서 있는 말과의 한가운데가 그 칸이다. 위로 띄우던 것으로 되돌리면 빨강이다.
     */
    @Test
    fun ghostStaysOnItsStation() {
        var checked = 0
        for (to in 0 until YutBoard.stationCount) for (from in listOf(home) + (0 until YutBoard.stationCount)) for (t in YutThrow.entries) {
            if (from == to || YutBoard.destination(from, -1, t)?.pos != to) continue
            val boards = listOf(
                game(listOf(from, -1, -1, -1), listOf(to, -1, -1, -1), listOf(t)), game(listOf(from, -1, -1, -1), listOf(to, to, to, -1), listOf(t)),
                game(listOf(from, to, -1, -1), pending = listOf(t)), game(listOf(from, to, to, -1), pending = listOf(t)),
            )
            for (s in boards) {
                val ts = targets(s, from)
                val ghost = ts.firstOrNull { !it.move.exits && it.move.to == to } ?: continue
                val cell = g.point(to)
                val standing = YutPickRule.standingFoot(to, ts, g)
                assertTrue(ghost.foot.second == cell.second && standing.second == cell.second, "$from→$to: 위아래로 떴다")
                assertTrue(abs(ghost.foot.first - cell.first) <= g.pieceWidth * 0.2f && abs((ghost.foot.first + standing.first) / 2 - cell.first) < 0.01f)
                assertTrue(ghost.foot.first - standing.first >= g.pieceWidth * 0.3f, "둘이 완전히 포개졌다")
                for (p in listOf(cell, g.pieceCenter(standing), g.pieceCenter(ghost.foot))) assertEquals(YutPickRule.Tap.Move(ghost.move), press(p, s, from), "$from→$to ${s.pieces}")
                checked += 1
            }
        }
        assertTrue(checked > 300, "$checked")
        assertEquals(g.point(9), YutPickRule.standingFoot(9, emptyList(), g))
    }

    /** 붙은 칸에 말이 여럿 서 있고 갈 곳이 여럿이어도 칸마다 그 칸으로 간다. */
    @Test
    fun crowdedNeighbours() {
        for ((from, cells) in listOf(1 to listOf(2, 3, 4), 5 to listOf(6, 7, 8), 12 to listOf(13, 14, 15), 15 to listOf(16, 17, 18))) {
            val three = listOf(YutThrow.do_, YutThrow.gae, YutThrow.geol)
            for (s in listOf(game(listOf(from, -1, -1, -1), cells + -1, three), game(listOf(from) + cells, pending = three))) {
                val ts = targets(s, from).filter { it.move.to in cells }
                assertTrue(from == 5 || from == 15 || ts.size == 3)
                for (t in ts) for (p in listOf(g.point(t.move.to), g.pieceCenter(t.foot), g.pieceCenter(YutPickRule.standingFoot(t.move.to, ts, g)))) {
                    assertEquals(YutPickRule.Tap.Move(t.move), press(p, s, from))
                }
            }
        }
    }

    /** 아무 판에서나 보이는 잔상을 누르면 늘 그 잔상의 수가 간다. */
    @Test
    fun everyTargetIsReachable() {
        var seed = 1_222uL
        fun rnd(n: Int): Int { seed = seed * 6364136223846793005uL + 1442695040888963407uL; return ((seed shr 33) % n.toULong()).toInt() }
        var pressed = 0
        repeat(3_000) {
            fun side(avoid: Set<Int>) = List(4) { val r = rnd(34); val p = if (r < 29) r else if (r < 32) -1 else 99; if (p in 0..28 && p in avoid) -1 else p }
            val mine = side(emptySet())
            val s = game(mine, side(mine.toSet()), List(rnd(3) + 1) { YutThrow.fromRoll(rnd(16)) })
            val sources = YutPickRule.sources(s.legalMoves(), s)
            for (source in sources) {
                if (sources.size > 1) assertEquals(YutPickRule.Tap.Pick(source), press(body(source), s, null))
                for (t in targets(s, source)) {
                    pressed += 1
                    assertEquals(YutPickRule.Tap.Move(t.move), press(g.pieceCenter(t.foot), s, source), "${s.pieces} ${s.pending} $source")
                }
            }
        }
        assertTrue(pressed > 5_000)
    }

    @Test
    fun entryStartsWhereItStood() {
        val m = YutMotionMove(0, listOf(0), home, listOf(1, 2, 3), emptyList(), null)
        val f = m.foot(0.0, g, g.newPieceFoot)
        assertEquals(g.newPieceFoot, f.x to f.y)
        val b = m.foot(0.0, g)
        assertEquals(g.point(YutBoard.start), b.x to b.y)
    }
}
