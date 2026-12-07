// 원본 없음 — 아잉 탱크 폰 모델(TankPlayModel)을 화면 없이 잰다. 설계서 tank/SPEC-v0.1.md §6 · §7.2 · §8.1~8.2 · ART-UPLOAD.md.
//
//  ① 이어하기 자리는 계정별 칸(`aing.minigame.tank.checkpoint.<uid>`) · 6 · 11 · 16 만 · 앞으로만. 로그아웃은 그 계정의 칸(이어하기 · 최고)을 지운다.
//  ② 판을 켜는 길은 판 톡 · 카드 단추뿐 — 막대 · 지뢰 단추로는 켜지 않는다. 기본 = 이어하기 자리, [처음부터] = 1.
//  ③ 겨눔 막대: 25% 밖에서 떼면 그 쪽으로 발사 · 톡 = 지금 포탑으로 발사 · 밖에 나갔다 가운데로 와서 떼면 취소. 이동 막대 = 8방향 비트.
//  ④ 정지 = 막대 놓음 · 시간 멈춤 · 이어하기 3-2-1 동안도 멈춤. 그만두기 = 그때까지의 점수로 결과(최고는 오를 때만 저장).
//  ⑤ 그룹 잠금 자리 · 그림 받기 판정(16~4096px · 이름별 비율 · 8MB · 404/400+not_found = 벡터로).
package com.yehsung.aingcheck.core.stores.tank

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEvents
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tank.TankPhase
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreenNote
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

private class TankPrefs : KeyValueStore {
    val map = mutableMapOf<String, Any>()
    override fun getString(key: String): String? = map[key] as? String
    override fun putString(key: String, value: String) { map[key] = value }
    override fun getLong(key: String): Long? = map[key] as? Long
    override fun putLong(key: String, value: Long) { map[key] = value }
    override fun getBoolean(key: String): Boolean? = map[key] as? Boolean
    override fun putBoolean(key: String, value: Boolean) { map[key] = value }
    override fun remove(key: String) { map.remove(key) }
}

class TankPlayModelTest {
    private val frame = 1.0 / 60.0
    private val r = 52.0

    private fun model(prefs: KeyValueStore? = TankPrefs(), uid: () -> String? = { "u1" }, lock: String? = null) =
        TankPlayModel(prefs, userID = uid, seed = { 20261207uL }, lockReason = { lock })

    /** 판 소개(1.5초)를 지나 놀이까지. */
    private fun TankPlayModel.toPlaying() {
        start(TankStartChoice.Button.FROM_START)
        repeat(120) { frame(frame) }
        assertEquals(TankPhase.PLAYING, screen.phase, "기준선: 판 소개 뒤 놀이가 아니다")
    }

    @Test
    fun checkpointIsPerAccountAndOnlyMovesForward() {
        val prefs = TankPrefs()
        var uid: String? = "u1"
        val m = model(prefs, { uid })
        assertEquals(1, m.checkpoint)
        m.dispatch(listOf(TankScreenNote.Checkpoint(6)))
        assertEquals(6, m.checkpoint)
        assertEquals(6L, prefs.getLong("aing.minigame.tank.checkpoint.u1"))
        m.dispatch(listOf(TankScreenNote.Checkpoint(3)))
        assertEquals(6, m.checkpoint, "이어하기 자리가 아닌 판(3)이 자리를 바꿨다")
        m.dispatch(listOf(TankScreenNote.Checkpoint(11)))
        m.dispatch(listOf(TankScreenNote.Checkpoint(6)))
        assertEquals(11, m.checkpoint, "이어하기 자리가 뒤로 갔다")
        uid = "u2"
        m.refreshAccount()
        assertEquals(1, m.checkpoint, "다른 계정이 앞 계정의 이어하기 자리를 물려받았다")
        uid = "u1"
        m.refreshAccount()
        assertEquals(11, m.checkpoint)
    }

    @Test
    fun signOutClearsThatAccountsCheckpointAndBest() {
        val prefs = TankPrefs()
        prefs.putLong("aing.minigame.tank.checkpoint.u2", 16L)
        var uid: String? = "u1"
        val m = model(prefs, { uid })
        m.dispatch(listOf(TankScreenNote.Checkpoint(11), TankScreenNote.Finished(1_399_165)))
        assertEquals(1_399_165, m.best)
        assertEquals(1_399_165L, prefs.getLong("aing.minigame.tank.best.u1"), "기준선: 최고가 저장되지 않았다")
        m.toPlaying()
        uid = null
        m.sessionDidSignOut()
        assertNull(prefs.getLong("aing.minigame.tank.checkpoint.u1"), "로그아웃 뒤 이어하기 자리가 남았다")
        assertNull(prefs.getLong("aing.minigame.tank.best.u1"), "로그아웃 뒤 최고가 남았다")
        assertEquals(16L, prefs.getLong("aing.minigame.tank.checkpoint.u2"), "다른 계정의 칸까지 지웠다")
        assertEquals(1, m.checkpoint)
        assertEquals(0, m.best)
        assertEquals(TankPlayModel.Phase.ready, m.phase, "로그아웃 뒤 돌던 판이 남았다")
    }

    @Test
    fun defaultStartIsTheCheckpointAndFromStartIsOne() {
        val prefs = TankPrefs()
        prefs.putLong(TankPlayModel.checkpointKey("u1"), 6L)
        val m = model(prefs)
        assertEquals(6, m.checkpoint)
        m.tapBoard()
        assertEquals(6, m.screen.engine.stage, "판 톡(기본)이 이어하기 자리에서 시작하지 않았다")
        m.quit()
        assertEquals(TankPlayModel.Phase.result, m.phase)
        m.start(TankStartChoice.Button.FROM_START)
        assertEquals(1, m.screen.engine.stage)
    }

    @Test
    fun sticksAndMineButtonNeverStartTheGame() {
        val m = model()
        m.moveStick(40.0, 0.0, r)
        m.aimStick(40.0, 0.0, r)
        m.aimStickEnd(40.0, 0.0, r)
        m.aimStick(0.0, 0.0, r)
        m.aimStickEnd(0.0, 0.0, r)
        m.mineButton()
        repeat(10) { m.frame(frame) }
        assertEquals(TankPlayModel.Phase.ready, m.phase, "막대 · 지뢰 단추가 판을 켰다")
        assertEquals(0, m.moveBits)
        m.tapBoard()
        assertEquals(TankPlayModel.Phase.playing, m.phase, "기준선: 판 톡이 판을 켜지 않았다")
        // 결과 카드에서도 같다.
        m.quit()
        m.mineButton()
        assertEquals(TankPlayModel.Phase.result, m.phase, "결과 카드에서 지뢰 단추가 판을 켰다")
    }

    /** 프레임 [n] 개를 돌리며 **내** 발사(엔진 사건 fire — 적 발사는 enemyFire 로 따로)를 센다. 포탄 번호는 적과 같이 쓰므로 세지 않는다. */
    private fun TankPlayModel.myFires(n: Int): Int {
        var count = 0
        repeat(n) {
            frame(frame)
            if (TankEvents.has(screen.game.frameEvents, TankEvents.fire)) count += 1
        }
        return count
    }

    @Test
    fun aimStickReleaseFiresTapFiresAndReturningToCenterCancels() {
        val m = model()
        m.toPlaying()
        // 위로 끌어 겨눔 → 떼면 발사.
        m.aimStick(0.0, -40.0, r)
        assertEquals(0, m.myFires(3), "끌기만 했는데 쐈다")
        assertEquals(192, m.screen.engine.tanks[0].aim, "위로 끈 겨눔 막대가 포탑을 위(192)로 돌리지 않았다")
        m.aimStickEnd(0.0, -40.0, r)
        assertEquals(1, m.myFires(30), "밖에서 뗀 겨눔 막대가 쏘지 않았다")
        // 밖에 나갔다 가운데로 와서 떼면 취소.
        m.aimStick(40.0, 0.0, r)
        m.aimStick(4.0, 0.0, r)
        m.aimStickEnd(4.0, 0.0, r)
        assertEquals(0, m.myFires(30), "가운데로 돌아와 뗀 겨눔 막대가 쐈다")
        // 끌지 않은 톡 = 지금 포탑으로 발사.
        m.aimStick(0.0, 0.0, r)
        m.aimStickEnd(0.0, 0.0, r)
        assertEquals(1, m.myFires(30), "톡이 쏘지 않았다")
    }

    @Test
    fun moveStickGivesEightWayBitsWithDeadZone() {
        val m = model()
        m.toPlaying()
        m.moveStick(10.0, 0.0, r)
        assertEquals(0, m.moveBits, "30% 안이 움직였다")
        m.moveStick(40.0, 0.0, r)
        assertEquals(TankInput.right, m.moveBits)
        m.moveStick(30.0, 30.0, r)
        assertEquals(TankInput.right or TankInput.down, m.moveBits)
        val x0 = m.screen.engine.tanks[0].x
        m.moveStick(-40.0, 0.0, r)
        repeat(20) { m.frame(frame) }
        assertTrue(m.screen.engine.tanks[0].x < x0, "왼쪽 막대가 탱크를 왼쪽으로 옮기지 않았다")
    }

    @Test
    fun pauseReleasesSticksAndFreezesUntilCountdownEnds() {
        val m = model()
        m.toPlaying()
        m.moveStick(40.0, 0.0, r)
        m.aimStick(40.0, 0.0, r)
        m.pause()
        assertEquals(TankPlayModel.Phase.paused, m.phase)
        assertEquals(0, m.moveBits, "정지가 이동 막대를 놓지 않았다")
        assertFalse(m.aimOut, "정지가 겨눔 막대를 놓지 않았다")
        val tick = m.screen.engine.tickNo
        repeat(60) { m.frame(frame) }
        assertEquals(tick, m.screen.engine.tickNo, "정지 중 판이 흘렀다")
        m.aimStickEnd(40.0, 0.0, r)
        m.resume()
        assertEquals(TankPlayModel.Phase.countdown, m.phase)
        repeat(170) { m.frame(frame) }
        assertEquals(tick, m.screen.engine.tickNo, "3-2-1 동안 판이 흘렀다")
        repeat(20) { m.frame(frame) }
        assertEquals(TankPlayModel.Phase.playing, m.phase)
        assertNotEquals(tick, m.screen.engine.tickNo, "기준선: 3-2-1 뒤에도 판이 멈췄다")
    }

    @Test
    fun quitKeepsTheScoreAndBestOnlyRises() {
        val prefs = TankPrefs()
        val m = model(prefs)
        m.toPlaying()
        m.quit()
        assertEquals(TankPlayModel.Phase.result, m.phase, "그만두기가 결과로 가지 않았다")
        assertEquals(TankPhase.RESULT, m.screen.phase)
        m.dispatch(listOf(TankScreenNote.Finished(1_399_165)))
        m.dispatch(listOf(TankScreenNote.Finished(899_000)))
        assertEquals(1_399_165, m.best, "낮은 점수가 최고를 덮었다")
        assertEquals(1_399_165L, prefs.getLong(TankPlayModel.bestKey("u1")))
    }

    @Test
    fun lockedModelDoesNotStart() {
        val m = model(lock = "내 그룹이 막아 둔 게임이에요")
        m.tapBoard()
        m.start(TankStartChoice.Button.FROM_START)
        assertEquals(TankPlayModel.Phase.ready, m.phase, "막힌 게임이 시작했다")
        val open = model()
        open.tapBoard()
        assertEquals(TankPlayModel.Phase.playing, open.phase, "기준선: 열린 게임이 시작하지 않았다")
    }

    @Test
    fun artRulesCheckSizeAspectAndMissingObjects() {
        assertEquals(33, TankArtKind.entries.size)
        assertEquals("tank/hull_me@3x.png", TankArtKind.hullMe.remotePath)
        assertTrue(TankArtRules.isAcceptable(TankArtKind.blockSolid, 66, 66))
        assertFalse(TankArtRules.isAcceptable(TankArtKind.blockSolid, 66, 132), "칸 그림이 세로로 두 배인데 받았다")
        assertTrue(TankArtRules.isAcceptable(TankArtKind.hullMe, 66, 132), "도는 그림은 0.4~2.5 를 받는다")
        assertFalse(TankArtRules.isAcceptable(TankArtKind.hullMe, 15, 15))
        assertFalse(TankArtRules.isAcceptable(TankArtKind.floor, 858, 900), "바닥은 0.7~1.0")
        assertTrue(TankArtRules.isAcceptable(TankArtKind.floor, 858, 726))
        val png = ByteArray(10)
        assertEquals(TankArtOutcome.replace, TankArtRules.outcome(200, png, 66 to 66, TankArtKind.blockSolid))
        assertEquals(TankArtOutcome.keep, TankArtRules.outcome(200, png, null, TankArtKind.blockSolid))
        assertEquals(TankArtOutcome.keep, TankArtRules.outcome(304, png, null, TankArtKind.blockSolid))
        assertEquals(TankArtOutcome.revert, TankArtRules.outcome(404, png, null, TankArtKind.blockSolid))
        assertEquals(TankArtOutcome.revert, TankArtRules.outcome(400, """{"statusCode":"404","error":"not_found"}""".encodeToByteArray(), null, TankArtKind.blockSolid))
        assertEquals(TankArtOutcome.keep, TankArtRules.outcome(503, png, null, TankArtKind.blockSolid))
    }
}
