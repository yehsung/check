// 원본: Tests/checkTests/V04xxHillDuelWireTests.swift(와이어 · 방송 프레임 · 유령) @ bb540cd4 — Android
//
// 아잉 언덕 드라이브 1:1 와이어 · 방송 프레임 · 유령(규칙 9 — 250ms 늦춘 보간 · 1초 흐림 · 순서 늦은 프레임 버림). 순수 값만 잰다.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.rules.minigame.hill.HillCar
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCourse
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillTerrain
import com.yehsung.aingcheck.core.wire.games.HillDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class HillDuelWireGhostTest {
    // MARK: 와이어

    /** 판 번호 둘은 엔진 상수와 같아야 한다 — 엔진 표를 바꾸고 번호를 안 올리면 서로 다른 길에서 겨룬다. */
    @Test
    fun versionsFollowTheEngineAndTheDoorIsTheAndroidOne() {
        // 12-18 묘기 코스(#d_PZX2vbgQZGea): 앱이 쓰는 코스(HillCourse.current)의 번호 — 고전 1 · 1 → 묘기 2 · 2 → 넘어진 뒤 다시 서는 자리 2 · 3.
        assertEquals(HillCourse.terrainVersion.toLong(), HillDuelWire.terrainVersion)
        assertEquals(HillCourse.physicsVersion.toLong(), HillDuelWire.physicsVersion)
        assertEquals(2L, HillDuelWire.terrainVersion)
        assertTrue(HillDuelWire.versionsMatchApp(2, HillDuelWire.physicsVersion))
        assertFalse(HillDuelWire.versionsMatchApp(2, HillDuelWire.physicsVersion - 1), "착지 각으로도 넘어지던 옛 앱과는 한 판을 못 한다")
        assertFalse(HillDuelWire.versionsMatchApp(2, 2), "점프대에 갇히는 옛 앱과는 한 판을 못 한다")
        assertTrue(!HillDuelWire.versionsMatchApp(1, 1), "고전 코스 판(옛 앱)과는 한 판을 못 한다")
        assertTrue(HillDuelWire.versionsMatchApp(null, null), "비었으면 이 앱 값으로 본다")
        assertFalse(HillDuelWire.versionsMatchApp(2, 1))
        assertFalse(HillDuelWire.versionsMatchApp(1, HillDuelWire.physicsVersion))
        assertEquals("hill_duel_android_min_build", HillDuelWire.doorRPC, "안드로이드 문(맥 문을 읽으면 맥 build 로 잰다)")
        assertTrue(HillDuelWire.RPC.all.all { it.startsWith("hill_duel_") })
        assertTrue(HillDuelWire.isFrameTopic("hill_duel:$HD_MATCH"))
        assertFalse(HillDuelWire.isFrameTopic("hill_duel:"))
        assertFalse(HillDuelWire.isFrameTopic("tug:$HD_MATCH"))
    }

    @Test
    fun stateDecodesActiveFinishedAndFrames() {
        val active = hdDecodeState(hdState(startMs = 1_800_000_003_000.0, frames = true))
        assertTrue(active.isActive)
        assertEquals(HD_SEED, active.seed)
        assertEquals("hill_duel:$HD_MATCH", active.frames?.activeTopic)
        assertEquals(1_800_000_183_000.0, active.endAtMs)
        val off = hdDecodeState(hdState(startMs = 1_800_000_003_000.0, frames = false))
        assertNull(off.frames?.activeTopic, "frames null 은 방송 꺼짐")
        val foreign = hdDecodeState(hdState().replace("\"frames\": null", "\"frames\": {\"on\": true, \"topic\": \"tug:x\"}"))
        assertNull(foreign.frames?.activeTopic, "hill_duel: 밖 토픽은 열지 않는다")
        val finished = hdDecodeState(hdState(status = "finished", result = "opponent_win", winner = HD_PEER, reason = "disconnect", finalMe = 120, finalOp = 340))
        assertTrue(finished.isFinished)
        assertEquals(HillDuelEndReason.disconnect, finished.endReason)
        assertEquals(120L, finished.final?.meM)
        assertEquals(HillDuelOutcome.loss, HillDuelStore.outcome(finished.result, finished.winner, HD_ME))
        assertEquals(HillDuelOutcome.win, HillDuelStore.outcome("opponent_win", HD_ME.uppercase(), HD_ME), "winner 대소문자 무시")
        assertEquals(HillDuelOutcome.draw, HillDuelStore.outcome("draw", null, HD_ME))
        assertEquals(HillDuelEndReason.unknown, hdDecodeState(hdState(reason = "brand_new")).endReason)
        assertTrue(hdDecodeState(hdState(myDevice = "other")).isOtherDevice)
        val stale = SwiftJson.decode(HillDuelActionResponse.serializer(), """{"status":"stale"}""")
        assertEquals(HillDuelRPCStatus.stale, stale.status)
        assertEquals(HillDuelRPCStatus.unknown, SwiftJson.decode(HillDuelActionResponse.serializer(), """{"status":"brand_new"}""").status)
        assertNull(HillDuelNoticeText.status(HillDuelRPCStatus.stale), "stale 은 사용자 문구가 없다")
        assertEquals(HillDuelNoticeText.updateRequired, HillDuelNoticeText.status(HillDuelRPCStatus.unsupportedClient))
    }

    @Test
    fun lobbyDecodesInvitesUsersAndLightRecord() {
        val lobby = hdDecodeLobby(hdLobby(incoming = 2, outgoingTo = HD_PEER))
        assertEquals(listOf(3L, 5L, 10L), lobby.stakes)
        assertEquals(2, lobby.me?.incoming?.size)
        assertEquals(HD_PEER, lobby.me?.outgoing?.to?.id)
        assertTrue(lobby.users!!.single().canBeChallenged)
        assertTrue(lobby.versionsMatchApp)
        val light = hdDecodeLobby(hdLobby().replace("\"wins\": 1", "\"wins\": null"))
        assertNull(light.me?.wins)
    }

    // MARK: 방송 프레임

    @Test
    fun frameFromGameRoundTripsAndDiffersAtAnotherStep() {
        val game = HillGame(HD_SEED.toULong(), HillGame.Mode.duelStandard)
        game.setControls(gas = true, brake = false)
        game.action()
        repeat(600) { game.step() }
        val frame = HillDuelFrame.of(game, 9)
        assertEquals(600, frame.tick)
        assertEquals(9, frame.seq)
        assertEquals(game.score, frame.distance)
        assertEquals(HillGame.DuelStatus.running, frame.status)
        assertEquals((game.car.cx * 100) shr 24, frame.xCentimeters)
        assertTrue(frame.angle4096 in 0 until 4_096)
        val decoded = assertIs<HillDuelFrame.Decoded.Ok>(HillDuelFrame.decode(frame.payload))
        assertEquals(frame, decoded.frame)
        // ★ 기준선: 다른 걸음의 프레임은 다르다.
        repeat(120) { game.step() }
        assertNotEquals(frame, HillDuelFrame.of(game, 10))
    }

    @Test
    fun decodeRejectsBadFieldsAndIgnoresAnAddedID() {
        val good = mapOf<String, Any?>("v" to 1, "u" to 3, "t" to 240, "x" to 12_345, "y" to -88, "a" to 4_095, "d" to 31, "st" to 1)
        fun json(values: Map<String, Any?>): JsonObject = JsonObject(
            values.mapValues { (_, v) ->
                when (v) {
                    null -> JsonNull
                    is Boolean -> JsonPrimitive(v)
                    is Number -> JsonPrimitive(v)
                    else -> JsonPrimitive(v.toString())
                }
            },
        )
        assertEquals(HillGame.DuelStatus.respawning, assertIs<HillDuelFrame.Decoded.Ok>(HillDuelFrame.decode(json(good))).frame.status)
        assertIs<HillDuelFrame.Decoded.Ok>(HillDuelFrame.decode(json(good + ("id" to "realtime-added"))), "운영 realtime 이 id 를 덧붙인다 — 버리면 유령이 안 뜬다")
        fun rejected(key: String, value: Any?): HillDuelFrameRejection? =
            (HillDuelFrame.decode(json(if (value == null) good - key else good + (key to value))) as? HillDuelFrame.Decoded.Rejected)?.rejection
        assertEquals(HillDuelFrameRejection.unknownVersion, rejected("v", 2))
        assertEquals(HillDuelFrameRejection.malformed, rejected("u", true))
        assertEquals(HillDuelFrameRejection.malformed, rejected("t", 1.5))
        assertEquals(HillDuelFrameRejection.malformed, rejected("x", null))
        assertEquals(HillDuelFrameRejection.malformed, rejected("d", "31"))
        assertEquals(HillDuelFrameRejection.outOfRange, rejected("a", 4_096))
        assertEquals(HillDuelFrameRejection.outOfRange, rejected("st", 4))
        assertEquals(HillDuelFrameRejection.outOfRange, rejected("d", 100_001))
        assertEquals(HillDuelFrameRejection.outOfRange, rejected("t", 40_001))
        assertNull(rejected("t", 40_000), "★ 기준선: 경계 안은 받는다")
        assertNull(HillDuelFrameWire.event("not_frame", json(good)), "우리 이름이 아니면 버린다")
    }

    // MARK: 유령(규칙 9)

    private fun f(seq: Int, tick: Int, x: Long, st: HillGame.DuelStatus = HillGame.DuelStatus.running, a: Int = 0, d: Int? = null) =
        HillDuelFrame(seq, tick, x, 0, a, d ?: (x / 100).toInt(), st)

    @Test
    fun ghostInterpolatesTwoFramesWithA250msDelay() {
        val ghost = HillDuelGhost()
        ghost.receive(f(1, 0, 0), 10.0)
        ghost.receive(f(2, 24, 240), 10.2)
        ghost.advance(10.2)
        assertEquals(0.0, ghost.playhead, "목표 = 24 − 30 = −6 → 첫 장에 묶인다")
        ghost.advance(10.3)
        val head = assertNotNull(ghost.playhead)
        assertTrue(head > 0 && head <= 24)
        val pose = assertNotNull(ghost.pose())
        assertTrue(abs(pose.x - head / 24 * 2.4) < 0.001, "x 는 두 장 사이 직선 보간(cm → m)")
        assertTrue(head < 24, "★ 기준선: 늦춤이 없다면 머리는 24(최신) — 늦춘 머리는 그보다 뒤다")
        assertEquals(30, HillDuelGhost.DELAY_TICKS, "250ms × 120 = 30걸음")
        // 받은 지 오래면 목표가 최신에 닿는다 — 늦춤은 30걸음(250ms) 그대로다.
        val steady = HillDuelGhost()
        steady.receive(f(1, 0, 0), 0.0)
        steady.receive(f(2, 120, 1_200), 1.0)
        steady.advance(1.0)
        assertEquals(90.0, steady.playhead, "최신 120 − 30")
    }

    @Test
    fun ghostGoesStaleAfterOneSecondAndNeverExtrapolates() {
        val ghost = HillDuelGhost()
        ghost.receive(f(1, 0, 0), 0.0)
        ghost.receive(f(2, 24, 500), 0.2)
        assertFalse(ghost.isStale(1.2))
        assertTrue(ghost.isStale(1.21))
        var t = 0.2
        while (t <= 5.0) {
            ghost.advance(t)
            t += 0.05
        }
        assertEquals(24.0, ghost.playhead, "프레임이 끊기면 마지막 자리에 선다")
        ghost.receive(f(3, 48, 1_000), 5.0)
        assertFalse(ghost.isStale(5.5))
    }

    @Test
    fun ghostDropsLateFramesCountsCrashesAndDoesNotInterpolateAcrossAStatusChange() {
        val ghost = HillDuelGhost()
        val took = listOf(
            ghost.receive(f(5, 100, 10_000), 0.0),
            ghost.receive(f(4, 76, 9_800), 0.2),
            ghost.receive(f(6, 90, 9_000), 0.2),
            ghost.receive(f(7, 124, 10_400, HillGame.DuelStatus.respawning), 0.2),
            ghost.receive(f(8, 148, 10_400, HillGame.DuelStatus.respawning), 0.4),
            ghost.receive(f(9, 172, 10_000), 0.6),
            ghost.receive(f(10, 196, 10_100, HillGame.DuelStatus.respawning), 0.8),
        )
        assertEquals(listOf(true, false, false, true, true, true, true), took, "늦은 장 · 거꾸로 걸음만 버린다")
        assertEquals(2, ghost.crashCount)
        val probe = HillDuelGhost()
        probe.receive(f(1, 100, 10_000), 0.0)
        probe.receive(f(2, 124, 10_400, HillGame.DuelStatus.respawning), 0.25)
        probe.advance(0.25 + 18.0 / 120)
        val pose = assertNotNull(probe.pose())
        assertEquals(100.0, pose.x)
        assertEquals(HillGame.DuelStatus.running, pose.status)
        val smooth = HillDuelGhost()
        smooth.receive(f(1, 100, 10_000), 0.0)
        smooth.receive(f(2, 124, 10_400), 0.25)
        smooth.advance(0.25 + 18.0 / 120)
        assertTrue((smooth.pose()?.x ?: 0.0) > 100, "★ 기준선: 같은 상태 두 장은 보간된다")
    }

    /**
     * 없으면(12-07 안드로이드 1:1 검토): 상대 앱이 판 중에 죽었다 다시 켜지면 방송 번호(`u`)가 1 부터 다시 센다 — 번호만 보는 유령은 새 번호가
     * 앞 번호를 넘을 때까지(앞 프로세스가 산 만큼) 모든 장을 버려 '연결 확인 중'에 멈춘다. 걸음이 앞선 장은 번호가 작아도 받는다.
     * 순서 늦은 장(한 앱의 번호 · 걸음은 같이 는다)은 걸음이 뒤라 그대로 버린다.
     */
    @Test
    fun ghostTakesARestartedSendersFramesOnceItsStepMovesAhead() {
        val ghost = HillDuelGhost()
        // 앞 프로세스: 60초(7,200걸음) · 번호 300 까지 보내고 죽었다.
        assertTrue(ghost.receive(f(299, 7_176, 50_000), 0.0))
        assertTrue(ghost.receive(f(300, 7_200, 50_200), 0.2))
        // 다시 켠 앱이 엔진을 출발부터 따라잡는 동안의 장(걸음이 뒤)은 버린다.
        assertFalse(ghost.receive(f(1, 2_400, 0), 3.0), "따라잡는 중인 뒤 걸음 장을 받았다")
        assertTrue(ghost.isStale(3.0))
        // 걸음이 앞선 장은 번호가 작아도 받는다.
        assertTrue(ghost.receive(f(2, 7_560, 300), 3.2), "다시 켠 상대의 앞선 걸음 장을 버렸다")
        assertTrue(ghost.receive(f(3, 7_584, 320), 3.4))
        assertFalse(ghost.isStale(3.5), "유령이 '연결 확인 중'에서 풀려야 한다")
        assertEquals(3, ghost.latest?.seq)
        assertEquals(3, ghost.lastSeq, "번호표는 다시 켠 앱의 번호로 이어 간다")
        // 그 뒤로도 순서 늦은 장은 버린다 — 새 앱의 늦은 장(번호 · 걸음 둘 다 뒤) · 앞 프로세스의 늦은 장(번호는 커도 걸음이 뒤).
        assertFalse(ghost.receive(f(2, 7_560, 300), 3.5))
        assertFalse(ghost.receive(f(301, 7_224, 50_400), 3.6), "앞 프로세스의 늦게 온 장을 받았다")
        // ★ 기준선: 같은 걸음에 번호만 작은 장은 여전히 버린다(받는 것은 걸음이 앞설 때뿐).
        assertFalse(ghost.receive(f(1, 7_584, 320), 3.7))
        assertTrue(ghost.receive(f(4, 7_584, 320), 3.8), "끝난 엔진(걸음 멈춤)의 다음 번호 장은 받는다")
    }

    @Test
    fun ghostJumpsOnBigLagAndCatchesUpOnSmallLag() {
        val ghost = HillDuelGhost()
        ghost.receive(f(1, 0, 0), 0.0)
        ghost.receive(f(2, 600, 60_000), 0.1)
        ghost.advance(0.1)
        assertEquals(570.0, ghost.playhead)
        ghost.receive(f(3, 1_000, 100_000), 0.2)
        ghost.advance(0.2)
        assertEquals(970.0, ghost.playhead, "400걸음 어긋남 → 건너뜀")
        ghost.receive(f(4, 1_010, 101_000), 0.3)
        ghost.advance(0.3)
        assertTrue(abs((ghost.playhead ?: 0.0) - 988) < 0.001, "3걸음 넘게 뒤면 1.5배")
    }
}
