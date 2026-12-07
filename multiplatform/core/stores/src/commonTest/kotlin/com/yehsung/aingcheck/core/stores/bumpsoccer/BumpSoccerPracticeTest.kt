// 원본: Tests/checkTests/BumpSoccerPracticeRunTests.swift @ feat/bump-soccer-mac-1206 8da3fc60 꼴(구동 = 직접 엔진 · 정지 · 3-2-1 · 4걸음 상한)
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerGame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInput
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.stores.messages.MemoryPrefs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class BumpSoccerPracticeTest {
    private val frame60: Long = 16_666_667

    /** 1/60초 프레임 N 개 = 걸음 2N 개 — 같은 씨앗 · 같은 입력의 직접 엔진과 지문이 같다(보간 · 누적은 걸음 결과를 바꾸지 않는다). */
    @Test
    fun drivenRunMatchesDirectEngine() {
        for (level in BumpSoccerPracticeLevel.entries) {
            val run = BumpSoccerPracticeRun(level, 77u)
            var ticks = 0
            var frames = 0
            // 오른쪽으로 달리다 차기 · 점프(새 누름은 그 프레임 첫 걸음에만).
            val schedule = mutableListOf<Int>()
            while (frames < 900 && !run.isFinished) {
                val right = frames % 120 < 80
                run.setHeld(left = false, right = right)
                val jump = frames % 45 == 10
                val kick = frames % 30 == 5
                if (jump) run.pressJump()
                if (kick) run.pressKick()
                val n = run.advance(frame60)
                for (i in 0 until n) {
                    var bits = if (right) 2 else 0
                    if (i == 0) bits = bits or (if (jump) 4 else 0) or (if (kick) 8 else 0)
                    schedule += bits
                }
                ticks += n
                frames += 1
            }
            val direct = BumpSoccerGame.practice(level, 77u)
            for (bits in schedule) direct.tick(BumpSoccerInput.ofBits(bits), BumpSoccerInput.none)
            assertEquals(direct.fingerprint(), run.game.fingerprint(), "${level.rawValue}: 구동 판과 직접 판이 다르다")
            assertEquals(ticks.toLong(), run.ticksRun)
            assertTrue(ticks in 1_790..1_800, "1/60초 900 프레임 ≈ 1,800 걸음: $ticks")
        }
    }

    /** 기준선이 달라야 한다: 프레임마다 한 걸음만 돌렸다면 지문이 다르다(위 시험이 걸음 수를 실제로 잰다). */
    @Test
    fun pacingIsMeasured() {
        val run = BumpSoccerPracticeRun(BumpSoccerPracticeLevel.normal, 5u)
        repeat(300) { run.advance(frame60) }
        val half = BumpSoccerGame.practice(BumpSoccerPracticeLevel.normal, 5u)
        repeat(300) { half.tick(BumpSoccerInput.none, BumpSoccerInput.none) }
        val full = BumpSoccerGame.practice(BumpSoccerPracticeLevel.normal, 5u)
        repeat(600) { full.tick(BumpSoccerInput.none, BumpSoccerInput.none) }
        assertNotEquals(half.fingerprint(), run.game.fingerprint())
        assertEquals(full.fingerprint(), run.game.fingerprint())
    }

    /** 한 프레임은 1/30초로 자르고 최대 4걸음 — 1초 멈췄다 와도 4걸음. */
    @Test
    fun longFrameIsCapped() {
        val run = BumpSoccerPracticeRun(BumpSoccerPracticeLevel.easy, 1u)
        // 1/30초로 잘린 조각 = 3.99999996 걸음 → 3걸음(남은 조각은 다음 프레임으로). 다음 프레임에서 4걸음 상한.
        assertEquals(3, run.advance(1_000_000_000))
        assertEquals(4, run.advance(1_000_000_000))
        assertEquals(4, run.advance(33_333_333))
        assertEquals(11L, run.game.tickNo)
        assertEquals(0, run.advance(-5))
    }

    /** 정지 → 걸음 없음 · [이어하기] → 3-2-1(3초, 걸음 없음) → 판. 눌림은 놓인다. */
    @Test
    fun pauseAndCountdown() {
        val run = BumpSoccerPracticeRun(BumpSoccerPracticeLevel.normal, 9u)
        repeat(10) { run.advance(frame60) }
        val before = run.game.tickNo
        run.setHeld(left = false, right = true)
        assertTrue(run.pause())
        assertFalse(run.pause())
        repeat(100) { assertEquals(0, run.advance(frame60)) }
        assertEquals(before, run.game.tickNo)
        assertTrue(run.resume())
        val digits = mutableListOf<Int>()
        while (run.countdownDigit != null) {
            digits += run.countdownDigit!!
            assertEquals(0, run.advance(frame60))
        }
        assertEquals(listOf(3, 2, 1), digits.distinct())
        assertEquals(before, run.game.tickNo, "3-2-1 동안 걸음이 돌았다")
        val x0 = run.game.bodyL.x
        repeat(30) { run.advance(frame60) }
        assertTrue(run.game.tickNo > before)
        assertTrue(run.game.bodyL.x <= x0, "정지 전 오른쪽 누름이 이어하기 뒤에도 남았다")
    }

    /** 아무것도 안 하는 사람은 어려움에 진다 — 결과 줄 · 끝난 판은 걸음이 없다. */
    @Test
    fun idleHumanLosesAndResultLine() {
        val run = BumpSoccerPracticeRun(BumpSoccerPracticeLevel.hard, 20_261_208u)
        var guard = 0
        while (!run.isFinished && guard++ < 20_000) run.advance(frame60)
        assertTrue(run.isFinished)
        assertEquals(BumpSoccerOutcome.loss, run.outcome)
        assertEquals("졌어요 · ${run.myGoals} : ${run.theirGoals}", run.resultLine)
        assertEquals(0, run.advance(frame60))
        assertFalse(run.runsFrameLoop)
        assertFalse(run.showsMeMarker)
    }

    @Test
    fun modelRemembersLevelAndLocks() {
        val prefs = MemoryPrefs()
        val model = BumpSoccerPracticeModel(prefs) { 3u }
        assertEquals(BumpSoccerPracticeLevel.normal, model.level)
        model.choose(BumpSoccerPracticeLevel.hard)
        assertEquals("hard", prefs.getString(BumpSoccerPracticeModel.LEVEL_KEY))
        assertEquals(BumpSoccerPracticeLevel.hard, BumpSoccerPracticeModel(prefs).level)

        model.lockReason = { BumpSoccerLock.reason(true, listOf(BumpSoccerBlockedGame("bump_soccer", listOf("콩이네")))) }
        assertFalse(model.start())
        assertNull(model.run)
        model.lockReason = { null }
        assertTrue(model.start())
        assertEquals(BumpSoccerPracticeLevel.hard, model.run?.level)
    }

    @Test
    fun modelButtonsPauseAndResultLock() {
        val model = BumpSoccerPracticeModel(null) { 11u }
        model.start(BumpSoccerPracticeLevel.easy)
        repeat(200) { model.advance(frame60) }
        val x0 = model.run!!.game.bodyL.x
        model.setButton(BumpSoccerButton.right, true)
        repeat(30) { model.advance(frame60) }
        assertTrue(model.run!!.game.bodyL.x > x0, "◀ ▶ 누르고 있기가 몸을 옮기지 않는다")
        model.pause()
        assertEquals(BumpSoccerPracticeModel.Phase.paused, model.phase)
        model.resume()
        assertEquals(BumpSoccerPracticeModel.Phase.countdown, model.phase)
        var guard = 0
        while (model.phase != BumpSoccerPracticeModel.Phase.finished && guard++ < 20_000) model.advance(frame60)
        assertEquals(BumpSoccerPracticeModel.Phase.finished, model.phase)
        assertTrue(model.goalSerial > 0)
        assertFalse(model.again(), "결과 1초 안 누름은 버린다")
        model.unlockResult()
        assertTrue(model.again())
        assertEquals(BumpSoccerPracticeModel.Phase.playing, model.phase)
        assertEquals(0L, model.run!!.game.tickNo)
        model.quit()
        assertFalse(model.isActive)
    }

    @Test
    fun lockText() {
        assertNull(BumpSoccerLock.reason(false, listOf(BumpSoccerBlockedGame("bump_soccer", listOf("콩이네")))))
        assertNull(BumpSoccerLock.reason(true, listOf(BumpSoccerBlockedGame("hill", listOf("콩이네")))))
        assertEquals("콩이네 그룹이 막아 둔 게임이에요", BumpSoccerLock.reason(true, listOf(BumpSoccerBlockedGame("bump_soccer", listOf("콩이네")))))
        assertEquals("개발 그룹이 막아 둔 게임이에요", BumpSoccerLock.text(listOf("개발 그룹")))
        assertEquals("콩이네 그룹 외 1곳이 막아 둔 게임이에요", BumpSoccerLock.text(listOf("콩이네", "별")))
        assertEquals("내 그룹이 막아 둔 게임이에요", BumpSoccerLock.text(listOf(null)))
        assertEquals("내 그룹 2곳이 막아 둔 게임이에요", BumpSoccerLock.text(listOf(null, " ")))
    }

    @Test
    fun artRules() {
        val k = BumpSoccerArtKind.ball
        assertTrue(BumpSoccerArtRules.isAcceptable(k, 96, 96))
        assertTrue(BumpSoccerArtRules.isAcceptable(k, 100, 111))
        assertFalse(BumpSoccerArtRules.isAcceptable(k, 100, 113), "비 12% 넘음")
        assertFalse(BumpSoccerArtRules.isAcceptable(k, 15, 15))
        assertFalse(BumpSoccerArtRules.isAcceptable(k, 4097, 4097))
        assertTrue(BumpSoccerArtRules.isAcceptable(BumpSoccerArtKind.skyDusk, 1194, 1235))
        assertFalse(BumpSoccerArtRules.isAcceptable(BumpSoccerArtKind.goal, 240, 102), "골대는 세로로 길다")
        val png = ByteArray(10)
        assertEquals(BumpSoccerArtOutcome.replace, BumpSoccerArtRules.outcome(200, png, 70 to 70, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(200, png, 70 to 140, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(200, png, null, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(200, ByteArray(8 * 1024 * 1024 + 1), 70 to 70, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(304, png, null, k))
        assertEquals(BumpSoccerArtOutcome.revert, BumpSoccerArtRules.outcome(404, png, null, k))
        val notFound = """{"statusCode":"404","error":"not_found","message":"Object not found"}""".encodeToByteArray()
        val noBucket = """{"statusCode":"404","error":"Bucket not found","message":"Bucket not found"}""".encodeToByteArray()
        assertEquals(BumpSoccerArtOutcome.revert, BumpSoccerArtRules.outcome(400, notFound, null, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(400, """{"error":"InvalidJWT"}""".encodeToByteArray(), null, k))
        assertEquals(BumpSoccerArtOutcome.keep, BumpSoccerArtRules.outcome(500, notFound, null, k))
        assertEquals("bump_soccer/bg_prac_normal@3x.png", BumpSoccerArtKind.skyDusk.remotePath)
        // 버킷 없음도 statusCode 404 를 싣는다(맥 판정과 같다 — 받은 그림이 없으니 벡터로 그려도 잃는 것이 없다).
        assertEquals(BumpSoccerArtOutcome.revert, BumpSoccerArtRules.outcome(400, noBucket, null, k))
    }

    @Test
    fun clockText() {
        assertEquals("1:00", BumpSoccerPhoneText.clock(60, false))
        assertEquals("0:47", BumpSoccerPhoneText.clock(47, false))
        assertEquals("0:05", BumpSoccerPhoneText.clock(5, false))
        assertEquals("연장 0:30", BumpSoccerPhoneText.clock(30, true))
        assertEquals("0:00", BumpSoccerPhoneText.clock(-3, false))
        val g = BumpSoccerGame.practice(BumpSoccerPracticeLevel.normal, 1u)
        assertEquals("1:00", BumpSoccerPhoneText.clock(g.secondsLeft, g.golden))
    }
}
