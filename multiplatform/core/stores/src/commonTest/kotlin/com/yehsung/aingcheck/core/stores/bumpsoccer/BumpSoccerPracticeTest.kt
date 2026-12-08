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

    /**
     * 끝난 판은 걸음이 없고, 승패 · 결과 줄은 **실제 점수에서** 나온다(맥 V04xxBumpSoccerMacTests `aFinishedMatchStopsTheLoopAndReportsTheOutcome` 와 같은 씨앗 ·
     * 같은 1/30초 프레임 — 엔진이 비트 같으니 같은 판들이다). 12-07: 씨앗 하나의 승패를 박아 두면 코어가 AI 를 다듬을 때마다 깨진다(K2 뒤 가만히 선 사람이
     * 어려움을 이기는 씨앗이 있다 — 어려움 컴퓨터의 자책골). 기준선: 가만히 선 사람(어려움 한 판 + 쉬움 씨앗 열여섯)에서 이김 · 짐이 둘 다 나온다 —
     * 결과를 하나로 박는 결함(늘 짐 · 늘 이김 · 자리 뒤집힘)이면 점수와 어긋나거나 둘 중 하나가 빈다.
     */
    @Test
    fun finishedMatchOutcomeFollowsTheScore() {
        val frame30: Long = 33_333_333
        val seed: ULong = 20_261_206u
        fun play(level: BumpSoccerPracticeLevel, seed: ULong): BumpSoccerPracticeRun {
            val run = BumpSoccerPracticeRun(level, seed)
            var frames = 0
            while (!run.isFinished && frames++ < 20_000) run.advance(frame30)
            return run
        }
        val first = play(BumpSoccerPracticeLevel.hard, seed)
        assertTrue(first.isFinished && first.game.isOver)
        assertEquals(0, first.advance(frame30))
        assertFalse(first.runsFrameLoop)
        assertFalse(first.showsMeMarker)
        val seen = mutableSetOf<BumpSoccerOutcome>()
        val games = listOf(BumpSoccerPracticeLevel.hard to seed) + (0 until 16).map { BumpSoccerPracticeLevel.easy to seed + it.toULong() }
        for ((level, s) in games) {
            val done = play(level, s)
            val expected = when {
                done.myGoals > done.theirGoals -> BumpSoccerOutcome.win
                done.myGoals < done.theirGoals -> BumpSoccerOutcome.loss
                else -> BumpSoccerOutcome.draw
            }
            val tag = "${level.rawValue} $s: ${done.myGoals}:${done.theirGoals} ${done.outcome}"
            assertTrue(done.isFinished, tag)
            assertEquals(expected, done.outcome, tag)
            assertTrue(done.resultLine.startsWith(BumpSoccerNoticeText.headline(expected)), "$tag — ${done.resultLine}")
            done.outcome?.let(seen::add)
        }
        // ★ 기준선: 결과를 하나로 박는 결함이면 둘 중 하나가 빈다.
        assertTrue(BumpSoccerOutcome.win in seen && BumpSoccerOutcome.loss in seen, "이김 · 짐이 둘 다 안 나왔다 — $seen")
    }

    /**
     * 앱 내림 · 창 초점 잃음 · 화면 떠남(BumpSoccerRoute 가 부른다): 쥔 ◀ ▶ 를 놓고 판을 정지한다. [이어하기] → 3-2-1 뒤에도 놓기 소식 없이
     * 몸이 계속 가지 않는다. 기준선: 부르지 않으면 판은 흐르고 쥔 단추가 몸을 계속 민다. 로비 · 결과에서는 판이 그대로다.
     */
    @Test
    fun sceneResignPausesAndReleasesHeldButtons() {
        fun playing(): BumpSoccerPracticeModel {
            val model = BumpSoccerPracticeModel(null) { 11u }
            model.start(BumpSoccerPracticeLevel.easy)
            repeat(120) { model.advance(frame60) }
            model.setButton(BumpSoccerButton.right, true)
            repeat(10) { model.advance(frame60) }
            return model
        }
        // 기준선: 부르지 않으면 판이 흐르고 쥔 오른쪽이 몸을 민다.
        val control = playing()
        val c0 = control.run!!.game.bodyL.x
        repeat(30) { control.advance(frame60) }
        assertEquals(BumpSoccerPracticeModel.Phase.playing, control.phase)
        assertTrue(control.run!!.game.bodyL.x > c0, "기준선: 쥔 오른쪽이 몸을 밀지 않는다")

        val model = playing()
        model.sceneWillResignActive()
        assertEquals(BumpSoccerPracticeModel.Phase.paused, model.phase, "앱을 내렸는데 판이 멈추지 않았다")
        val tick = model.run!!.game.tickNo
        repeat(60) { assertEquals(0, model.advance(frame60)) }
        assertEquals(tick, model.run!!.game.tickNo)
        // 이어하기 → 3-2-1 → 30 프레임: 손을 뗀 판(직접 놓고 정지)과 같은 판이어야 한다(몸 관성은 둘 다 같다 — 지문으로 잰다).
        fun afterResume(m: BumpSoccerPracticeModel, pressAgain: Boolean): String {
            m.resume()
            var guard = 0
            while (m.phase == BumpSoccerPracticeModel.Phase.countdown && guard++ < 1_000) m.advance(frame60)
            assertEquals(BumpSoccerPracticeModel.Phase.playing, m.phase)
            if (pressAgain) m.setButton(BumpSoccerButton.right, true)
            repeat(30) { m.advance(frame60) }
            return m.run!!.game.fingerprint().toString()
        }
        val resigned = afterResume(model, pressAgain = false)
        val released = playing().also { it.setButton(BumpSoccerButton.right, false); it.pause() }
        assertEquals(afterResume(released, pressAgain = false), resigned, "앱 내림 전에 쥔 오른쪽이 이어하기 뒤에도 남았다")
        // 기준선: 이어하기 뒤 오른쪽을 다시 쥐면 판이 달라진다(지문이 입력을 본다).
        val pressed = playing().also { it.pause() }
        assertNotEquals(afterResume(pressed, pressAgain = true), resigned)

        // 로비(판 없음) · 결과: 그대로.
        val lobby = BumpSoccerPracticeModel(null) { 11u }
        lobby.sceneWillResignActive()
        assertNull(lobby.run)
        val finished = BumpSoccerPracticeModel(null) { 11u }
        finished.start(BumpSoccerPracticeLevel.easy)
        var guard = 0
        while (finished.phase != BumpSoccerPracticeModel.Phase.finished && guard++ < 20_000) finished.advance(frame60)
        finished.sceneWillResignActive()
        assertEquals(BumpSoccerPracticeModel.Phase.finished, finished.phase)
    }

    @Test
    fun modelRemembersLevelAndLocks() {
        val prefs = MemoryPrefs()
        val model = BumpSoccerPracticeModel(prefs) { 3u }
        assertEquals(BumpSoccerPracticeLevel.normal, model.level)
        model.choose(BumpSoccerPracticeLevel.hard)
        assertEquals("hard", prefs.getString(BumpSoccerPracticeModel.LEVEL_KEY))
        assertEquals(BumpSoccerPracticeLevel.hard, BumpSoccerPracticeModel(prefs).level)

        model.lockReason = { blocks(true, "bump_soccer").reason(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.bumpSoccer) }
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

    private fun blocks(on: Boolean, key: String) = com.yehsung.aingcheck.core.rules.groupgames.GameBlocks.of(
        on, listOf(com.yehsung.aingcheck.core.wire.models.GroupBlockedGame(key, listOf("t1"), listOf("콩이네"))),
    )

    // 〔판 14 합침〕 임시 자리(BumpSoccerLock)를 걷고 판 14 GameBlocks 한 벌로 — 같은 글 · 스위치 꺼짐 · 다른 키는 열림.
    @Test
    fun lockText() {
        val key = com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.bumpSoccer
        assertEquals("bump_soccer", key)
        assertNull(blocks(false, "bump_soccer").reason(key))
        assertNull(blocks(true, "hill").reason(key))
        assertEquals("콩이네 그룹이 막아 둔 게임이에요", blocks(true, "bump_soccer").reason(key))
        assertEquals("콩이네 그룹이 막아 둔 게임이에요", blocks(true, "bump_soccer").reason("bump_soccer_duel"), "1:1 · 대기방도 같은 키")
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
