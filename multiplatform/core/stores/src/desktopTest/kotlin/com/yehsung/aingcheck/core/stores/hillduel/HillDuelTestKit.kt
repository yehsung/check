// 원본: Tests/checkTests/V04xxHillDuelStoreTests.swift · V04xxHillDuelWireTests.swift 의 도우미(hdwStateJSON · HDSSpyChannel · hdsMake) @ bb540cd4 — Android
//
// 아잉 언덕 드라이브 1:1 스토어 시험 도우미. 스텁 서버(DuelStubServer — rpc 별 처리기 · 가상 시간 응답) + 손에 쥔 두 시계(벽시계 · 단조 시계).
// state 한 장은 서버 `hill_duel__state` 의 칸 그대로 손으로 쓴다(계약 §4.7 — 맥 시험과 같은 글자). 시각은 서버 ms.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.HillDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.test.TestScope
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.longOrNull

internal const val HD_ME = "00000000-0000-4000-8000-0000000000e1"
internal const val HD_PEER = "00000000-0000-4000-8000-0000000000e2"
internal const val HD_MATCH = "dddddddd-0000-4000-8000-0000000000d1"
internal const val HD_SEED = 20_261_206L

/** 시험 시작 벽시계(초) — 서버 ms 로는 1_800_000_000_000. */
internal const val HD_WALL0 = 1_800_000_000.0

private fun str(v: String?): String = v?.let { "\"$it\"" } ?: "null"
private fun num(v: Double?): String = v?.toLong()?.toString() ?: "null"

/** 손으로 쓴 state 한 장(안쪽 객체). [frames] 참이면 방송 `hill_duel:<id>` 켜짐. */
internal fun hdState(
    status: String = "active",
    nowMs: Double = HD_WALL0 * 1000,
    startMs: Double? = null,
    meReady: Boolean = true,
    opReady: Boolean = true,
    meSeq: Long = 1,
    meDist: Int = 0,
    meGoalMs: Double? = null,
    meOutMs: Double? = null,
    opDist: Int = 0,
    opGoalMs: Double? = null,
    opOutMs: Double? = null,
    result: String? = null,
    winner: String? = null,
    reason: String? = null,
    finalMe: Int? = null,
    finalOp: Int? = null,
    frames: Boolean = false,
    myDevice: String = "this",
    goalM: Int = 1_000,
    limitS: Int = 180,
    matchID: String = HD_MATCH,
    stake: Long = 3,
    seed: Long? = HD_SEED,
    terrain: Long = 2,
    ruby: Long = 47,
): String {
    val end = startMs?.let { it + limitS * 1000.0 }
    val final = if (finalMe != null || finalOp != null) """{"me_m": ${finalMe ?: 0}, "opponent_m": ${finalOp ?: 0}}""" else "null"
    val framesRow = if (frames) """{"on": true, "topic": "hill_duel:$matchID"}""" else "null"
    return """
    {"match_id": "$matchID", "status": "$status", "stake": $stake, "seed": ${seed ?: "null"},
      "terrain_version": $terrain, "physics_version": 4, "goal_m": $goalM, "limit_s": $limitS, "server_now_ms": ${num(nowMs)},
      "accepted_at_ms": ${num(nowMs - 5_000)}, "ready_deadline_ms": ${num(nowMs + 25_000)}, "start_at_ms": ${num(startMs)},
      "end_at_ms": ${num(end)}, "grace_end_ms": ${num(end?.plus(3_000))}, "finished_at_ms": ${if (status == "finished") num(nowMs) else "null"},
      "report_ms": 1000, "checkpoint_ms": 3000, "silence_ms": 15000, "countdown_ms": 3000, "frame_ms": 200,
      "me": {"id": "$HD_ME", "display_name": "나", "avatar_url": null, "character": "aing", "ready": $meReady, "seq": $meSeq,
             "dist_m": $meDist, "goal_at_ms": ${num(meGoalMs)}, "out_at_ms": ${num(meOutMs)}, "last_seen_ms": null},
      "opponent": {"id": "$HD_PEER", "display_name": "비", "avatar_url": null, "character": "fox", "ready": $opReady, "seq": 1,
             "dist_m": $opDist, "goal_at_ms": ${num(opGoalMs)}, "out_at_ms": ${num(opOutMs)}, "last_seen_ms": null},
      "result": ${str(result)}, "winner": ${str(winner)}, "end_reason": ${str(reason)}, "final": $final,
      "my_device": "$myDevice", "frames": $framesRow, "ruby_balance": $ruby}
    """.trimIndent()
}

/** 쓰기 · 조회 응답 한 장(`{"status":"ok","state":…}`). */
internal fun hdAction(state: String, status: String = "ok"): String = """{"status": "$status", "state": $state}"""

internal fun hdDecodeState(json: String): HillDuelStatePayload = SwiftJson.decode(HillDuelStatePayload.serializer(), json)

/** 로비 한 장 — [incoming] 개의 받은 신청(보낸 사람 [HD_PEER]). */
internal fun hdLobby(incoming: Int = 0, nowMs: Double = HD_WALL0 * 1000, active: String? = null, outgoingTo: String? = null, physics: Long = 4): String {
    val rows = (0 until incoming).joinToString(",") { i ->
        """{"match_id": "eeeeeeee-0000-4000-8000-00000000000$i", "stake": 3, "expires_at_ms": ${num(nowMs + 60_000)},
            "terrain_version": 2, "physics_version": 4, "from": {"id": "$HD_PEER", "display_name": "비", "character": "fox"}}"""
    }
    val out = outgoingTo?.let {
        """{"match_id": "$HD_MATCH", "stake": 3, "expires_at_ms": ${num(nowMs + 60_000)}, "to": {"id": "$it", "display_name": "비"}}"""
    } ?: "null"
    return """
    {"status": "ok", "server_now_ms": ${num(nowMs)}, "stakes": [3, 5, 10], "goal_m": 1000, "limit_s": 180,
      "terrain_version": 2, "physics_version": $physics,
      "me": {"ruby_balance": 50, "wins": 1, "losses": 2, "draws": 0, "active_match_id": ${str(active)}, "incoming": [$rows], "outgoing": $out},
      "users": [{"id": "$HD_PEER", "display_name": "비", "avatar_url": null, "character": "fox", "is_working": true, "in_match": false,
                 "capable": true, "focus_mode": false}]}
    """.trimIndent()
}

internal fun hdDecodeLobby(json: String): HillDuelLobbyResponse = SwiftJson.decode(HillDuelLobbyResponse.serializer(), json)

internal fun JsonObject.hdLong(key: String): Long? = (this[key] as? JsonPrimitive)?.longOrNull
internal fun JsonObject.hdBool(key: String): Boolean? = (this[key] as? JsonPrimitive)?.booleanOrNull

/** 방송 채널 엿보개 — 연 토픽 · 닫은 수 · 민 토큰 · 보낸 장 수만 센다(소켓 없음). */
internal class HdSpyChannel : HillDuelFrameChannel {
    override var onEvent: ((HillDuelFrameChannelEvent) -> Unit)? = null
    val connects = mutableListOf<String>()
    val connectTokens = mutableListOf<String>()
    var disconnects = 0
    val pushedTokens = mutableListOf<String>()
    var sent = 0

    override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) {
        connects += topic
        connectTokens += accessToken
    }

    override fun send(event: String, payload: JsonObject) {
        sent += 1
    }

    override fun pushAccessToken(token: String) {
        pushedTokens += token
    }

    override fun disconnect() {
        disconnects += 1
    }
}

/** 스텁 서버 + 스토어 + 두 시계. 폴링 · 루프 박자는 1시간(시험이 [HillDuelStore.tick] 을 직접 부른다). */
internal class HdRig(val store: HillDuelStore, val server: DuelStubServer, val host: FakeDuelHost) {
    var up: Double = 5_000.0
    var wall: Double = HD_WALL0
    val wallMs: Double get() = wall * 1000

    fun advance(seconds: Double) {
        up += seconds
        wall += seconds
    }
}

internal fun TestScope.hdRig(me: String = HD_ME, build: Long? = 500, duels: Boolean = true): HdRig {
    val server = DuelStubServer(this)
    lateinit var rig: HdRig
    val clock = { SwiftDate(rig.wall) }
    val host = FakeDuelHost(server.service(clock), me, AppConfig(duelsEnabled = duels), clock)
    val store = HillDuelStore(host, storeScope(), clock)
    // 가속만 밟는 대본(1,000 m 결승 · 넘어짐 한 번)은 고전 코스 판에서 잰다 — 묘기 코스는 HillStuntGoldenTest.
    store.course = HillGame.Course.classic
    rig = HdRig(store, server, host)
    store.loopStepSeconds = 3_600.0
    store.pollStepSeconds = 3_600.0
    store.outgoingPollSeconds = 3_600.0
    store.lobbyPollSeconds = 3_600.0
    store.appBuild = { build }
    store.makeFrameChannel = { null }
    store.uptime = { rig.up }
    return rig
}
