// 원본: Tests/CheckMobileKitTests/V1026YutScreenTests.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
package com.yehsung.aingcheck.core.rules.yut

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

/** 윷놀이 새 판(디자인 확정 #d_GyLV4nDDYMBE ③ ~ ⑥) — 지나는 길 · 판 앞뒤로 알아낸 일 · 윷가락 배 수 · 던지기 끝 모습 · 말판 그림 자리. */
class YutMotionTest {
    private fun state(me: List<Int>, bot: List<Int>, phase: YutPhase = YutPhase.moving, pending: List<YutThrow> = listOf(YutThrow.gae)): YutGameState =
        YutGameState.initial(YutSetup(players = 2, teams = false), 0).copy(
            pieces = listOf(me.map { YutPiece(it) }, bot.map { YutPiece(it) }), phase = phase, pending = pending, throwsLeft = 0,
        )

    @Test
    fun pathsEndAtTheDestination() {
        assertEquals(listOf(4, 5), YutBoard.path(3, -1, YutThrow.gae))
        assertEquals(listOf(1, 2, 3), YutBoard.path(YutBoard.home, -1, YutThrow.geol))
        assertEquals(listOf(20, 21, 22), YutBoard.path(5, -1, YutThrow.geol), "모서리에서 꺾는다")
        assertEquals(listOf(19, 0, YutBoard.out), YutBoard.path(18, -1, YutThrow.yut))
        assertEquals(listOf(0), YutBoard.path(1, -1, YutThrow.backDo))
        assertTrue(YutBoard.path(YutBoard.home, -1, YutThrow.backDo).isEmpty())
        for (pos in listOf(YutBoard.home) + (0 until YutBoard.stationCount)) {
            for (t in YutThrow.entries) {
                assertEquals(YutBoard.destination(pos, -1, t)?.pos, YutBoard.path(pos, -1, t).lastOrNull(), "$pos $t")
            }
        }
    }

    @Test
    fun eventsThrowMoveCaptureStackEnter() {
        val before = state(listOf(3, -1, -1, -1), listOf(5, 13, 13, -1), YutPhase.throwing, emptyList())
        val thrown = before.copy(phase = YutPhase.moving, pending = listOf(YutThrow.gae), lastThrow = YutThrow.gae)
        assertEquals(YutEvent.Thrown(YutThrow.gae), YutEvent.diff(before, thrown))
        assertNull(YutEvent.diff(thrown, thrown))

        val captured = thrown.copy(
            pieces = listOf(listOf(YutPiece(5), YutPiece(), YutPiece(), YutPiece()), listOf(YutPiece(), YutPiece(13), YutPiece(13), YutPiece())),
            pending = emptyList(), phase = YutPhase.throwing,
        )
        val move = (YutEvent.diff(thrown, captured) as? YutEvent.Moved)?.move ?: fail("옮김이 아니다")
        assertEquals(listOf(0), move.pieces)
        assertEquals(3, move.from)
        assertEquals(listOf(4, 5), move.path)
        assertNull(move.stackedCount)
        assertEquals(listOf(YutCaught(1, 0, 5)), move.captured)

        val pair = state(listOf(16, 18, -1, -1), listOf(5, -1, -1, -1))
        val stacked = pair.copy(pieces = listOf(listOf(YutPiece(18), YutPiece(18), YutPiece(), YutPiece()), pair.pieces[1]))
        val s = (YutEvent.diff(pair, stacked) as? YutEvent.Moved)?.move ?: fail("업기가 아니다")
        assertEquals(listOf(17, 18), s.path)
        assertEquals(2, s.stackedCount)

        val fresh = state(listOf(-1, -1, -1, -1), listOf(5, -1, -1, -1), pending = listOf(YutThrow.do_))
        val entered = fresh.copy(pieces = listOf(listOf(YutPiece(), YutPiece(), YutPiece(1), YutPiece()), fresh.pieces[1]))
        val e = (YutEvent.diff(fresh, entered) as? YutEvent.Moved)?.move ?: fail("올리기가 아니다")
        assertEquals(YutBoard.home, e.from)
        assertEquals(listOf(1), e.path)
        assertEquals(listOf(2), e.pieces)
    }

    @Test
    fun hopsPassEachStation() {
        val g = YutGeometry(360f)
        val move = YutMotionMove(0, listOf(0), 3, listOf(4, 5), listOf(YutCaught(1, 0, 5)), null)
        val start = move.foot(0.0, g)
        assertEquals(g.point(3), start.x to start.y)
        val mid = move.foot(YutMotionMove.hop, g)
        assertTrue(abs(mid.x - g.point(4).first) < 0.01f && abs(mid.y - g.point(4).second) < 0.01f && mid.lift < 0.01f)
        assertTrue(move.foot(YutMotionMove.hop * 0.5, g).lift > 10f, "칸 사이에서 뛴다")
        val end = move.foot(10.0, g)
        assertEquals(g.point(5), end.x to end.y)
        assertEquals(0f, YutMotionMove(0, listOf(0), 19, listOf(0, YutBoard.out), emptyList(), null).foot(10.0, g).opacity)
        assertEquals(1f, move.flung(0.3, g).opacity)
        assertTrue(move.flung(2 * YutMotionMove.hop + YutMotionMove.fling, g).opacity < 0.01f)
    }

    @Test
    fun sticksShowTheBellyCount() {
        val counts = mapOf(YutThrow.do_ to 1, YutThrow.gae to 2, YutThrow.geol to 3, YutThrow.yut to 4, YutThrow.mo to 0, YutThrow.backDo to 1)
        for ((t, n) in counts) {
            val f = YutThrowMotion.flats(t)
            assertEquals(n, f.count { it }, "$t")
            if (t == YutThrow.backDo) assertEquals(listOf(false, false, true, false), f)
            if (t == YutThrow.do_ || t == YutThrow.gae) assertTrue(!f[YutThrowMotion.backStick], "$t: 빽 가락이 배면 빽도로 읽힌다")
        }
        val flats = YutThrowMotion.flats(YutThrow.gae)
        for (i in 0 until 4) {
            val s = YutThrowMotion.stick(i, YutThrowMotion.landed + 0.3, flats[i])
            assertTrue(abs(s.x - YutThrowMotion.sticks[i].x) < 0.001 && abs(s.y - YutThrowMotion.sticks[i].y) < 0.001 && s.height == 0.0)
            if (flats[i]) assertEquals(8, s.frame, "배 위 가락은 8장에 멈춘다 — $i")
            assertEquals(0.0, YutThrowMotion.stick(i, YutThrowMotion.end + 0.01, flats[i]).opacity)
            assertTrue(YutThrowMotion.stick(i, 0.3, flats[i]).height > 0, "날아오는 중")
        }
    }

    /** 윷가락은 결과 줄 앞에 그려진다 — 그래서 멈춘 뒤에는 말판 안에만 있어야 결과 글 · [윷 던지기]를 가리지 않는다. */
    @Test
    fun restingSticksStayInsideTheBoard() {
        val g = YutGeometry(1000f)
        for (i in 0 until 4) {
            var t = YutThrowMotion.landed
            while (t < YutThrowMotion.end) {
                val s = YutThrowMotion.stick(i, t, false)
                val at = g.board(s.x, s.y)
                val r = s.angle * PI / 180
                val halfW = g.stickWidth / 2 * abs(cos(r)) + g.stickHeight / 2 * abs(sin(r))
                val halfH = g.stickWidth / 2 * abs(sin(r)) + g.stickHeight / 2 * abs(cos(r))
                assertTrue(at.first - halfW > 50 && at.first + halfW < 950 && at.second - halfH > 50 && at.second + halfH < 900, "가락 $i 가 ${t}초에 말판 밖에 멈췄다")
                t += 0.05
            }
        }
    }

    @Test
    fun boardArtStations() {
        val g = YutGeometry(1000f)
        assertTrue(abs(g.point(YutBoard.start).first - 844.8f) < 0.2f && abs(g.point(YutBoard.start).second - 844.8f) < 0.2f)
        assertTrue(abs(g.point(YutBoard.cornerTop).first - 155.2f) < 0.2f)
        assertEquals(500f to 500f, g.point(YutBoard.center))
        assertEquals(g.point(YutBoard.start), g.point(YutBoard.home))
        assertEquals(g.point(YutBoard.start), g.board(0.4, -0.4))
    }
}
