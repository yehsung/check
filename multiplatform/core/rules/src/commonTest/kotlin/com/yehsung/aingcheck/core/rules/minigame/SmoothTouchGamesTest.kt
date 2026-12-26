// 원본: Tests/CheckMobileKitTests/V1033SmoothGamesTests.swift — 순간에 맞춰 누르는 두 게임의 버벅임 · 늦은 반응(대표 "폰에서 할 땐 그게 더 심해. 반응도 늦고") · 피할 수 없던 기둥.
package com.yehsung.aingcheck.core.rules.minigame

import com.yehsung.aingcheck.core.foundation.rng.SplitMix64
import kotlin.math.abs
import kotlin.math.max
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class SmoothTouchGamesTest {
    private val frame = 1.0 / 60

    @Test
    fun theTimingBarJudgesTheMomentOfTouch() {
        val stops = mutableListOf<Double>()
        val old = mutableListOf<Double>()
        for (k in 0 until 8) {
            val phase = k / 8.0
            val game = TimingBarGame(3u)
            game.tap()
            game.step(phase * frame)
            repeat(17) { game.step(frame) }
            val drawn = (17 + phase) * frame
            old += game.copy().also { it.tap() }.markerPosition
            game.tap(0.3 - drawn)
            stops += game.markerPosition
        }
        assertTrue(stops.max() - stops.min() < 1e-9, "누른 때가 같은데 자리가 갈린다: $stops")
        assertTrue(old.max() - old.min() > 0.02, "대조가 헛돈다 — 예전 판정이 이미 같다")
    }

    @Test
    fun touchesFromBeforeTheRoundAreIgnoredAndWildClocksFallBack() {
        val game = TimingBarGame(3u)
        game.tap()
        game.step(0.01)
        val untouched = game.copy()
        game.tap(-0.02)
        assertEquals(untouched, game)
        val far = untouched.copy().also { it.tap(12.0) }
        val plain = untouched.copy().also { it.tap() }
        assertEquals(plain, far)
    }

    /** 120장 · 90장으로 그려도 판은 60장일 때와 똑같다(높이 · 기둥 · 점수 · 끝난 때) — 사이의 장은 그림만 앞당긴다. */
    @Test
    fun flappyFollowsTheSixtyPath() {
        var plainEndsApart = 0
        var pictures = 0
        var uneven = 0
        var best = 0
        for (seed in 1uL..60uL) {
            val fps = listOf(60, 90, 120)
            val games = fps.map { FlappyGame(seed) }
            val paces = MutableList(3) { FlappyPace() }
            val plain = FlappyGame(seed)
            (games + plain).forEach { it.flap() }
            var tick = 0
            while (tick < 30 * 60 && games[0].phase == FlappyGame.Phase.Running) {
                for ((i, g) in games.withIndex()) repeat(fps[i] / 30) {
                    val before = paces[i].shown(g).copy()
                    paces[i] = paces[i].step(g, 1.0 / fps[i])
                    val after = paces[i].shown(g)
                    if (before.phase == FlappyGame.Phase.Running && after.phase == FlappyGame.Phase.Running) {
                        val wanted = FlappyGame.speed(before.score) / fps[i]
                        pictures += 1
                        // 앞당긴 사본이 부딪히는 아슬아슬한 한 장만 멈춘다.
                        if (abs(after.scrolled - before.scrolled - wanted) > 0.06) uneven += 1
                    }
                }
                if (plain.phase == FlappyGame.Phase.Running) repeat(4) { plain.step(1.0 / 120, onSixtyPath = true) }
                tick += 1
                val lead = games[0]
                for (i in 1..2) {
                    val g = games[i]
                    assertEquals(lead.phase == FlappyGame.Phase.Running, g.phase == FlappyGame.Phase.Running, "${fps[i]}장: 씨앗 $seed 틱 $tick")
                    assertEquals(lead.score, g.score, "${fps[i]}장: 씨앗 $seed 틱 $tick")
                    assertEquals(lead.bird.y, g.bird.y, 1e-6, "${fps[i]}장: 씨앗 $seed 틱 $tick")
                    for ((p, q) in lead.pipes.zip(g.pipes)) assertEquals(p.x, q.x, 1e-6)
                }
                val next = lead.pipes.firstOrNull { it.x + FlappyGame.pipeWidth > lead.bird.x - 12 }
                if (lead.phase == FlappyGame.Phase.Running && lead.bird.y > (next?.center(lead.elapsed) ?: 151.0) + 16) {
                    games.forEach { it.flap() }
                    if (plain.phase == FlappyGame.Phase.Running) plain.flap()
                }
            }
            best = max(best, games[0].score)
            if (plain.phase == FlappyGame.Phase.Running || plain.score != games[0].score) plainEndsApart += 1
        }
        assertTrue(uneven * 1_000 < pictures, "사이의 장이 고르지 않다: $uneven / $pictures")
        assertTrue(best > 17, "기둥이 움직이는 구간까지 못 갔다")
        assertTrue(plainEndsApart > 0, "대조가 헛돈다 — 엔진을 120장으로 밀어도 점수가 같다")
    }

    /** 움직이는 기둥은 아잉이에게 닿기 전에 움직임을 마친다 — 비율 · 폭은 그대로. */
    @Test
    fun pipesSettleBeforeTheyArrive() {
        for (score in listOf(15, 17, 20, 25, 30, 34, 60, 200)) {
            val rng = SplitMix64(score.toULong())
            var shifting = 0
            var lateBefore = 0
            val total = 4_000
            repeat(total) {
                val pipe = FlappyGame.makePipe(FlappyGame.width, score, rng)
                val raw = pipe.shiftDelay ?: return@repeat
                shifting += 1
                assertEquals(FlappyGame.shiftJump, abs(pipe.shiftOffset))
                val arrival = (FlappyGame.width - FlappyGame.birdX - FlappyGame.hitboxSize / 2) / FlappyGame.speed(forScore = score + 2)
                val delay = FlappyGame.shiftDelay(raw, FlappyGame.width, score)
                assertTrue(delay >= FlappyGame.shiftDelayMin && delay <= raw + 1e-12)
                assertTrue(delay + FlappyGame.shiftDuration + FlappyGame.shiftClearance <= arrival + 1e-9, "$score 점: 닿은 뒤에 움직인다")
                if (raw + FlappyGame.shiftDuration > arrival) lateBefore += 1
            }
            assertTrue(abs(shifting.toDouble() / total - 0.30) < 0.03, "$score 점: 움직이는 비율이 바뀌었다")
            if (score >= 20) assertTrue(lateBefore > 0, "$score 점: 대조 — 예전 값으로는 닿은 뒤에 움직이는 기둥이 있었다")
        }
    }

    @Test
    fun quickGamesUseTheFastScreen() {
        assertEquals(listOf(60, 90, 120, 72, 120, 60), listOf(60, 90, 120, 144, 240, 0).map { MiniGameFrameRate.quickFPS(it) })
        assertEquals(60, MiniGameFrameRate.targetFPS(120), "다른 게임의 장 수는 그대로다")
        assertEquals((1 - MiniGameFrameRate.vsyncHeadroom) / 120, MiniGameFrameRate.minimumInterval(120, 120), 1e-12)
    }
}
