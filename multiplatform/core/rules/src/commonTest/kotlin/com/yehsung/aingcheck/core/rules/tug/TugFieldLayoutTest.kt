// 원본: Tests/CheckMobileKitTests/V1026TugScreenTests.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
package com.yehsung.aingcheck.core.rules.tug

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** 줄다리기 새 판(디자인 확정 #d_GyLV4nDDYMBE ⑦) — 함께 끌리는 배치 · 위 막대 점 · 박자 점. */
class TugFieldLayoutTest {
    @Test
    fun ropeRibbonAndBothAingsMoveTogether() {
        val layout = TugFieldLayout(360f, 330f)
        assertEquals(180f, layout.ribbonX(0))
        val moved = listOf(layout.ribbonX(6) - layout.ribbonX(0), layout.myFigureX(6) - layout.myFigureX(0), layout.opponentFigureX(6) - layout.opponentFigureX(0))
        assertTrue(moved.all { abs(it - moved[0]) < 0.001f } && moved[0] < 0, "셋이 같은 거리로 왼쪽")
        assertTrue(abs(layout.ribbonX(TugRules.line) - layout.myLineX) < 0.001f, "다 끌면 리본이 내 선 위")
        assertEquals(layout.ribbonX(TugRules.line), layout.ribbonX(99))
        for (w in listOf(340f, 360f, 390f)) {
            val l = TugFieldLayout(w, 330f)
            for (p in listOf(-TugRules.line, 0, TugRules.line)) assertTrue(l.myFigureX(p) > 0 && l.opponentFigureX(p) < w, "w $w p $p")
            assertTrue(l.opponentFigureX(TugRules.line) < l.opponentLineX && l.myFigureX(-TugRules.line) > l.myLineX)
        }
        val bar = TugBarLayout(300f)
        assertEquals(150f, bar.dotX(0))
        assertEquals(150f - bar.reach, bar.dotX(TugRules.line))
        assertEquals(150f + bar.reach, bar.dotX(-TugRules.line))
    }

    @Test
    fun beatDots() {
        assertEquals(List(12) { TugBeatDots.Dot.upcoming }, TugBeatDots.dots(emptyList()))
        val five = listOf(TugRules.Grade.great, TugRules.Grade.miss, TugRules.Grade.good, TugRules.Grade.ok, TugRules.Grade.slip)
        assertEquals(listOf(TugBeatDots.Dot.hit, TugBeatDots.Dot.missed, TugBeatDots.Dot.hit, TugBeatDots.Dot.hit, TugBeatDots.Dot.hit) +
            List(7) { TugBeatDots.Dot.upcoming }, TugBeatDots.dots(five))
        val twenty = List(19) { TugRules.Grade.great } + TugRules.Grade.miss
        val mid = TugBeatDots.dots(twenty)
        assertEquals(12, mid.size)
        assertEquals(List(3) { TugBeatDots.Dot.upcoming }, mid.takeLast(3))
        assertEquals(TugBeatDots.Dot.missed, mid[8])
        assertEquals(List(12) { TugBeatDots.Dot.hit }, TugBeatDots.dots(List(TugRules.beats) { TugRules.Grade.good }))
        assertEquals(4, TugBeatDots.hitCount(five))
    }
}
