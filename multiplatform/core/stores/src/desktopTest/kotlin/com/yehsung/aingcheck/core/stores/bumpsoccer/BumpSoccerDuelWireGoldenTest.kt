// 원본: Tests/checkTests/V04xxBumpSoccerDuelStoreTests.swift(와이어 · 토픽 · 보고 몸) + contract/golden/bump-soccer/{wire,lockstep}.json — Android
//
// 1:1 와이어 골든 대조:
//  · wire.json 의 받는 장 55건을 **Phoenix 봉투째**(outgoingText → event) 왕복 — 장은 그대로 풀리고 · 버릴 장은 같은 까닭으로 버린다.
//  · lockstep.json 의 토픽 · 판 행(net-*) · 핑 p90 — 판 상태의 frames/net 칸을 거친 값이 골든과 같다.
//  · 상수(엔진 · 망 판) · 보고 몸(rt_close · 늦음 null · 왕복 범위)과 판 상태 디코드.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.lockstep.LockstepDelays
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWire
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireDecoded
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireRejection
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannelEvent
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannelWire
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelFinalBody
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelFrames
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelNet
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRTClose
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelReportKind
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRequests
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelState
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelWire
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

class BumpSoccerDuelWireGoldenTest {
    private val lenient = Json { ignoreUnknownKeys = true; explicitNulls = false }

    private fun cases(file: String) =
        Json.parseToJsonElement(RepoFiles.readText("contract/golden/bump-soccer/$file")).jsonObject["cases"]!!.jsonArray.map { it.jsonObject }

    @Test
    fun wireGoldenSurvivesPhoenixEnvelope() {
        val topic = "ls:bump_soccer:$BSD_MATCH"
        var ok = 0
        var rejected = 0
        for (c in cases("wire.json")) {
            val id = c["id"]!!.jsonPrimitive.content
            val text = c["text"]!!.jsonPrimitive.content
            val reject = (c["reject"] as? JsonPrimitive)?.content?.takeIf { it != "accepted" }
            when (val d = LockstepWire.decode(text)) {
                is LockstepWireDecoded.Ok -> {
                    assertNull(reject, "$id: 골든은 버리는데 풀렸다")
                    val envelope = LockstepChannelWire.outgoingText(d.frame, topic, ref = "7", joinRef = "1")
                    val event = LockstepChannelWire.event(envelope, topic, joinRef = "1")
                    assertEquals(LockstepChannelEvent.Frame(d.frame), event, "$id: 봉투 왕복")
                    c["side"]?.let { assertEquals(it.jsonPrimitive.content.toLong(), d.frame.side, id) }
                    c["seq"]?.let { assertEquals(it.jsonPrimitive.content.toLong(), d.frame.seq, id) }
                    // 다른 토픽 · 다른 이벤트 이름은 우리 장이 아니다.
                    assertNull(LockstepChannelWire.event(envelope, "ls:bump_soccer:00000000-0000-4000-8000-000000000000", "1"), id)
                    assertNull(LockstepChannelWire.event("hill", LockstepChannelWire.payload(d.frame)), id)
                    ok += 1
                }
                is LockstepWireDecoded.Rejected -> {
                    assertEquals(reject, d.reason.name, "$id: 버린 까닭")
                    val payload = Json.parseToJsonElement(text) as? JsonObject ?: run {
                        rejected += 1
                        continue
                    }
                    val event = LockstepChannelWire.event(LockstepWireFrame.event, payload)
                    assertEquals(LockstepChannelEvent.Rejected(LockstepWireRejection.valueOf(reject!!)), event, id)
                    rejected += 1
                }
            }
        }
        assertTrue(ok >= 20 && rejected >= 10, "골든 건수 — 풀림 $ok · 버림 $rejected")
    }

    @Test
    fun lockstepGoldenTopicsRowsAndP90() {
        var checked = 0
        for (c in cases("lockstep.json")) {
            val id = c["id"]!!.jsonPrimitive.content
            when {
                id.startsWith("topic-") -> {
                    val game = c["game"]!!.jsonPrimitive.content
                    val want = c["topic"]!!.jsonPrimitive.content
                    val made = com.yehsung.aingcheck.core.rules.lockstep.LockstepTopic.make(game, c["matchID"]!!.jsonPrimitive.content) ?: ""
                    assertEquals(want, made, id)
                    // 서버가 준 토픽(대문자 그대로 포함)은 소문자 정본일 때만 연다.
                    val raw = "ls:$game:${c["matchID"]!!.jsonPrimitive.content}"
                    val opened = BumpSoccerDuelFrames(on = true, topic = raw, event = "in", sendHz = 30).activeTopic
                    assertEquals(if (want.isNotEmpty() && raw == want) want else null, opened, "$id: 판 상태 토픽")
                    assertNull(BumpSoccerDuelFrames(on = false, topic = want, event = "in").activeTopic, id)
                    assertNull(BumpSoccerDuelFrames(on = true, topic = want, event = "x").activeTopic, id)
                    checked += 1
                }
                id.startsWith("net-") -> {
                    val row = c["row"]!!.jsonPrimitive.content.split(" ").map { it.toLongOrNull() }
                    val net = BumpSoccerDuelNet(inputDelay = row[0], edgeDelay = row[1], rollbackMax = row[2], sendHz = row[3])
                    val cfg = net.lockstepConfig
                    assertEquals(c["accepted"]!!.jsonPrimitive.content.toBoolean(), cfg != null, id)
                    if (cfg != null) assertEquals(row[0], cfg.inputDelay, id)
                    checked += 1
                }
                id.startsWith("p90-") -> {
                    val samples = c["samples"]!!.jsonPrimitive.content.split(" ").map { it.toLong() }
                    assertEquals(c["p90"]!!.jsonPrimitive.content.toLong(), LockstepDelays.p90(samples), id)
                    checked += 1
                }
            }
        }
        assertEquals(15, checked, "골든 토픽 4 · 판 행 7 · p90 4")
    }

    @Test
    fun versionsAndNamesMatchEngine() {
        assertEquals(BumpSoccerConst.engineVersion, BumpSoccerDuelWire.engineVersion)
        assertEquals(LockstepWireFrame.version, BumpSoccerDuelWire.netProtocol)
        assertTrue(BumpSoccerDuelWire.versionsMatchApp(1, 1) && !BumpSoccerDuelWire.versionsMatchApp(2, 1) && !BumpSoccerDuelWire.versionsMatchApp(1, 2))
        assertEquals("bump_soccer_android_min_build", BumpSoccerDuelWire.doorRPC)
        assertEquals(BumpSoccerDuelStatus.gameBlocked, BumpSoccerDuelStatus.of("game_blocked"))
        assertEquals(BumpSoccerDuelStatus.targetGameBlocked, BumpSoccerDuelStatus.of("target_game_blocked"))
        assertEquals(BumpSoccerDuelStatus.unknown, BumpSoccerDuelStatus.of("새 상태"))
        assertEquals("같은 그룹 사람끼리는 할 수 없는 게임이에요", BumpSoccerDuelText.status(BumpSoccerDuelStatus.targetGameBlocked), "v2 — 옛 이름도 같은 글")
    }

    @Test
    fun reportBodyShape() {
        val close = BumpSoccerDuelRTClose(code = null, atMs = 1_900_000_000_123, reason = "closed")
        assertEquals(JsonNull, close.body["code"], "닫힘 코드가 없으면 명시적 null")
        val body = BumpSoccerDuelRequests.report(
            BSD_MATCH, seq = 3, kind = BumpSoccerDuelReportKind.`final`, rttMs = 90_000, platform = "android", rtClose = close,
            finalBody = BumpSoccerDuelFinalBody(winnerSide = "L", goalsL = 3, goalsR = 1, endTick = 1765, fp = "c9d4360dac235e1e", chain = "c7fcff4c70342f4b", reason = "goals", lateP50 = null, lateP95 = null),
        )
        assertEquals("final", body["p_kind"]!!.jsonPrimitive.content)
        assertEquals(close.body, body["p_rt_close"])
        assertEquals(60_000L, body["p_rtt_ms"]!!.jsonPrimitive.content.toLong(), "왕복은 0~60000 으로 자른다")
        val fin = body["p_final"]!!.jsonObject
        assertEquals(JsonNull, fin["late_p50"])
        assertEquals(JsonNull, fin["late_p95"])
        assertEquals(setOf("winner_side", "goals", "end_tick", "fp", "chain", "reason", "late_p50", "late_p95"), fin.keys)
        assertEquals(JsonObject(mapOf("server" to JsonPrimitive(true))), BumpSoccerDuelRTClose(server = true).body)
        assertEquals("slow_ok", BumpSoccerDuelReportKind.slowOK.rawValue)
    }

    @Test
    fun stateDecodesAndSeats() {
        val clock = BsdClock()
        val server = BsdServer(clock, seed = 20_261_208)
        server.handle(BSD_A, "bump_soccer_challenge", bsdJson(mapOf("p_opponent" to BSD_B, "p_stake" to 0)) as JsonObject)
        server.handle(BSD_B, "bump_soccer_respond", bsdJson(mapOf("p_match_id" to BSD_MATCH, "p_accept" to true)) as JsonObject)
        val text = server.handle(BSD_A, "bump_soccer_state", bsdJson(mapOf("p_match_id" to BSD_MATCH)) as JsonObject)!!
        val state = lenient.decodeFromJsonElement(BumpSoccerDuelState.serializer(), Json.parseToJsonElement(text).jsonObject["state"]!!)
        assertTrue(state.isActive && state.versionsMatchApp)
        assertEquals(BumpSoccerSeat.left, state.seat(BSD_A), "짝수 씨앗 → 신청자 왼쪽")
        assertEquals("ls:bump_soccer:$BSD_MATCH", state.frames?.activeTopic)
        assertEquals(4L, state.net?.lockstepConfig?.inputDelay ?: 4L)
        assertEquals(BumpSoccerSeat.right, state.copy(mySeat = null).seat(BSD_B), "my_seat 이 없으면 left_user 로")
    }
}
