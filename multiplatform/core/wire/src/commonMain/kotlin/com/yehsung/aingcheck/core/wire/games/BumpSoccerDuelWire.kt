// 원본: Sources/CheckCore/BumpSoccerDuelWire.swift @ 4cec2889(ios-soccer-1206 — 맥 · 아이폰 1:1 박치기 축구) — Android
//
// 아잉 박치기 축구 1:1(서버 이름 bump_soccer) 서버 와이어 — 정본 계약 `.claude/minigames-1206/soccer/server/CONTRACT-bump-soccer.md`
// (v1 12-07 초안 · 운영 미적용 · 문 넷 닫힘).
// 규약(길건너 · 줄다리기 · 언덕 1:1 와이어 그대로):
//  ① status 만 필수(+ Swift 가 필수로 읽는 id 칸), 나머지는 전부 null 가능 — 서버가 칸을 더해도 옛 앱이 깨지지 않게.
//  ② 모르는 status 는 unknown 으로 접는다(문구는 스토어 `BumpSoccerDuelText` 한 곳).
//  ③ 시각은 전부 epoch 밀리초(Double). 판정 시각은 서버 시계다 — 기기 시계 보정은 스토어 몫.
//  ④ 요청 본문에 `p_protocol` 을 언제나 싣는다(PostgREST 는 본문의 키 집합으로 함수를 고른다).
//  ⑤ 판 규칙 값(씨앗 · 자리 · 규칙 · D/De/W/Hz)은 서버가 판 행에 굳힌 값을 쓴다 — 앱 상수로 판정하지 않는다(계약 §2).
// 엔진(core:rules)을 이 모듈은 못 본다 — 판 행 → 엔진 규칙 · 되감기 설정 · 토픽 거름 · 자리는 core:stores `BumpSoccerDuelWireRules.kt` 가 맡고,
// 판 번호 둘([BumpSoccerDuelWire.engineVersion] · [BumpSoccerDuelWire.netProtocol])은 스토어 시험이 엔진 상수와 잰다.
package com.yehsung.aingcheck.core.wire.games

import com.yehsung.aingcheck.core.wire.json.SwiftRawEnumSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftRawValued
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

object BumpSoccerDuelWire {
    const val protocolVersion: Long = 1

    object RPC {
        const val lobby = "bump_soccer_lobby"
        const val challenge = "bump_soccer_challenge"
        const val cancel = "bump_soccer_cancel"
        const val respond = "bump_soccer_respond"
        const val report = "bump_soccer_report"
        const val state = "bump_soccer_state"
        const val resign = "bump_soccer_resign"
        const val ranking = "bump_soccer_ranking"
        val all = listOf(lobby, challenge, cancel, respond, report, state, resign, ranking)

        /** 쓰기 · 판정을 돌리는 조회는 교착(40P01)을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다). */
        fun retriesDeadlockOnce(rpc: String): Boolean = rpc != lobby && rpc != ranking
    }

    /** 맥 문(서버 `bump_soccer_min_build()`). */
    const val macDoorRPC = "bump_soccer_min_build"

    /** 아이폰 문(서버 `bump_soccer_ios_min_build()`). */
    const val iosDoorRPC = "bump_soccer_ios_min_build"

    /** 안드로이드 문(서버 `bump_soccer_android_min_build()` — 계약 §11 문 넷). 이 앱 versionCode 가 이 값 이상이어야 1:1 칸이 선다(능력 협상). */
    const val doorRPC = "bump_soccer_android_min_build"

    /** 문이 닫혀 있을 때 서버가 주는 값. */
    const val doorClosed: Long = 2_147_483_647L

    /** 실시간 초인종 이벤트 이름(서버 `realtime.send({v,m,s}, 'bump_soccer', poke_topic(…), true)` 와 같은 글자). */
    const val broadcastEvent = "bump_soccer"

    /** 대기방 게임 id(`duel_room_open('bump_soccer', …)`). */
    const val roomGame = "bump_soccer"

    /** 이 앱의 기기 이름(`p_platform` — 계약 §4: `mac` · `ios` · `android` · `windows`). */
    const val platform = "android"

    /** 이 앱 엔진 판 번호(`BumpSoccerConst.engineVersion`) · 통신 판 번호(`LockstepWireFrame.version`). 다르면 `update_required` / `target_outdated`. */
    const val engineVersion: Long = 1
    const val netProtocol: Long = 1

    /** 비었으면 서버 지금 값 = 이 앱 값으로 본다(서버가 수락 때 다시 잰다). */
    fun versionsMatchApp(engine: Long?, net: Long?): Boolean = (engine ?: engineVersion) == engineVersion && (net ?: netProtocol) == netProtocol
}

/** 서버 상태값(계약 §3 표). 모르는 값은 unknown. */
@Serializable(with = BumpSoccerDuelStatus.Serializer::class)
enum class BumpSoccerDuelStatus(override val rawValue: String) : SwiftRawValued {
    ok("ok"), notSignedIn("not_signed_in"), suspended("suspended"), unsupportedClient("unsupported_client"),
    updateRequired("update_required"), targetOutdated("target_outdated"), invalid("invalid"), blackout("blackout"),
    targetFocused("target_focused"), disputeHold("dispute_hold"), pairHold("pair_hold"),

    /** 내가 든 그룹이 박치기 축구를 막아 둠(그룹 게임 막기 스위치 켜짐 — 계약 §14). */
    gameBlocked("game_blocked"), gameOff("game_off"),

    /** 상대가 든 그룹이 막아 둠(상대 문구에 그룹 이름을 넣지 않는다). */
    targetGameBlocked("target_game_blocked"),
    serverBusy("server_busy"), busy("busy"), targetBusy("target_busy"), alreadyPending("already_pending"), insufficient("insufficient"),
    notPending("not_pending"), expired("expired"), notActive("not_active"), stale("stale"), otherDevice("other_device"),

    /** 기권하려는데 내 최종 보고가 이미 서버에 있음 — 서버가 기권을 받지 않고 state 를 그대로 돌려준다(12-07 K4 · 계약 §4.7 · §6-9). 문구 없음. */
    finalSent("final_sent"),
    notFound("not_found"),
    unknown("unknown");

    companion object {
        fun of(raw: String?): BumpSoccerDuelStatus = entries.firstOrNull { it.rawValue == raw } ?: unknown
    }

    object Serializer : SwiftRawEnumSerializer<BumpSoccerDuelStatus>("BumpSoccerDuelStatus", entries, unknown)
}

// MARK: 로비

@Serializable
data class BumpSoccerDuelPeerRow(
    @SerialName("id") val id: String,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("platform") val platform: String? = null,
)

/** 신청 한 건(받은 것은 `from`, 보낸 것은 `to`). 판 번호 둘은 **신청한 앱의 값**이다. */
@Serializable
data class BumpSoccerDuelInviteRow(
    @SerialName("match_id") val matchId: String,
    @SerialName("from") val from: BumpSoccerDuelPeerRow? = null,
    @SerialName("to") val to: BumpSoccerDuelPeerRow? = null,
    @SerialName("stake") val stake: Long,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("engine_version") val engineVersion: Long? = null,
    @SerialName("net_protocol") val netProtocol: Long? = null,
) {
    val peer: BumpSoccerDuelPeerRow? get() = from ?: to

    /** 이 앱으로 받을 수 있는 신청인가(판 번호가 비었으면 이 앱 값으로 본다). */
    val matchesThisApp: Boolean get() = BumpSoccerDuelWire.versionsMatchApp(engineVersion, netProtocol)
}

@Serializable
data class BumpSoccerDuelUserRow(
    @SerialName("id") val id: String,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("is_working") val isWorking: Boolean? = null,
    @SerialName("in_match") val inMatch: Boolean? = null,
    @SerialName("capable") val capable: Boolean? = null,
    @SerialName("platform") val platform: String? = null,
    @SerialName("focus_mode") val focusMode: Boolean? = null,
    /** 그룹 게임 막기 스위치가 켜졌을 때만 온다 — 참이면 그 사람은 박치기 축구를 못 한다(그룹 이름 없음 · 계약 §4.1). */
    @SerialName("game_blocked") val gameBlocked: Boolean? = null,
) {
    /** 서버 `capable` 이 null 이면 못 하는 사람으로 읽는다(옛 서버 · 빠진 칸). */
    val canBeChallenged: Boolean
        get() = (capable ?: false) && !(inMatch ?: false) && !(focusMode ?: false) && !(gameBlocked ?: false)
}

@Serializable
data class BumpSoccerDuelRules(
    @SerialName("tick_hz") val tickHz: Long? = null,
    @SerialName("live_ticks") val liveTicks: Long? = null,
    @SerialName("golden_ticks") val goldenTicks: Long? = null,
    @SerialName("win_goals") val winGoals: Long? = null,
    @SerialName("intro_ticks") val introTicks: Long? = null,
    @SerialName("golden_reset") val goldenReset: Boolean? = null,
    @SerialName("cap_seconds") val capSeconds: Long? = null,
) {
    companion object {
        /** 계약 §2 의 지금 값(시험 · 견본용). */
        val standard = BumpSoccerDuelRules(120, 7_200, 3_600, 5, 60, true, 180)
    }
}

@Serializable
data class BumpSoccerDuelLobbyMe(
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("active_match_id") val activeMatchId: String? = null,
    @SerialName("incoming") val incoming: List<BumpSoccerDuelInviteRow>? = null,
    @SerialName("outgoing") val outgoing: BumpSoccerDuelInviteRow? = null,
    @SerialName("dispute_hold") val disputeHold: Boolean? = null,
)

@Serializable
data class BumpSoccerDuelLobbyResponse(
    @SerialName("status") val status: BumpSoccerDuelStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("engine_version") val engineVersion: Long? = null,
    @SerialName("net_protocol") val netProtocol: Long? = null,
    @SerialName("rules") val rules: BumpSoccerDuelRules? = null,
    @SerialName("me") val me: BumpSoccerDuelLobbyMe? = null,
    @SerialName("users") val users: List<BumpSoccerDuelUserRow>? = null,
) {
    /** 서버 지금 판 번호가 이 앱과 같은가(다르면 신청 · 수락 단추가 '업데이트 필요' — 계약 §6-8). */
    val versionsMatchApp: Boolean get() = BumpSoccerDuelWire.versionsMatchApp(engineVersion, netProtocol)
}

// MARK: 판

@Serializable
data class BumpSoccerDuelNet(
    @SerialName("input_delay") val inputDelay: Long? = null,
    @SerialName("edge_delay") val edgeDelay: Long? = null,
    @SerialName("rollback_max") val rollbackMax: Long? = null,
    @SerialName("send_hz") val sendHz: Long? = null,
    @SerialName("heartbeat_ms") val heartbeatMs: Long? = null,
    @SerialName("report_floor_ms") val reportFloorMs: Long? = null,
    @SerialName("final_grace_ms") val finalGraceMs: Long? = null,
    @SerialName("away_budget_ms") val awayBudgetMs: Long? = null,
    @SerialName("stall_ms") val stallMs: Long? = null,
    @SerialName("slow_link_rtt_ms") val slowLinkRttMs: Long? = null,
)

@Serializable
data class BumpSoccerDuelSlowLink(
    @SerialName("rtt_ms") val rttMs: Long? = null,
    @SerialName("deadline_ms") val deadlineMs: Double? = null,
    /** null · "ok" · "no". */
    @SerialName("me") val me: String? = null,
    @SerialName("opponent") val opponent: String? = null,
)

@Serializable
data class BumpSoccerDuelPlayer(
    @SerialName("id") val id: String,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("platform") val platform: String? = null,
    @SerialName("ready") val ready: Boolean? = null,
    @SerialName("seq") val seq: Long? = null,
    @SerialName("away_ms") val awayMs: Long? = null,
    @SerialName("away_left_ms") val awayLeftMs: Long? = null,
    @SerialName("final_sent") val finalSent: Boolean? = null,
)

@Serializable
data class BumpSoccerDuelFrames(
    @SerialName("on") val on: Boolean? = null,
    @SerialName("topic") val topic: String? = null,
    @SerialName("event") val event: String? = null,
    @SerialName("send_hz") val sendHz: Long? = null,
)

@Serializable
data class BumpSoccerDuelState(
    @SerialName("match_id") val matchId: String,
    @SerialName("status") val status: String,
    @SerialName("stake") val stake: Long? = null,
    @SerialName("mode") val mode: String? = null,
    @SerialName("seed") val seed: Long? = null,
    @SerialName("left_user") val leftUser: String? = null,
    @SerialName("my_seat") val mySeat: String? = null,
    @SerialName("engine_version") val engineVersion: Long? = null,
    @SerialName("net_protocol") val netProtocol: Long? = null,
    @SerialName("rules") val rules: BumpSoccerDuelRules? = null,
    @SerialName("net") val net: BumpSoccerDuelNet? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("accepted_at_ms") val acceptedAtMs: Double? = null,
    @SerialName("ready_deadline_ms") val readyDeadlineMs: Double? = null,
    @SerialName("start_at_ms") val startAtMs: Double? = null,
    @SerialName("cap_at_ms") val capAtMs: Double? = null,
    @SerialName("finished_at_ms") val finishedAtMs: Double? = null,
    @SerialName("countdown_ms") val countdownMs: Long? = null,
    @SerialName("slow_link") val slowLink: BumpSoccerDuelSlowLink? = null,
    @SerialName("slow_link_ok") val slowLinkOk: Boolean? = null,
    @SerialName("me") val me: BumpSoccerDuelPlayer? = null,
    @SerialName("opponent") val opponent: BumpSoccerDuelPlayer? = null,
    @SerialName("result") val result: String? = null,
    @SerialName("winner") val winner: String? = null,
    @SerialName("end_reason") val endReason: String? = null,
    @SerialName("end_note") val endNote: String? = null,
    @SerialName("goals_l") val goalsL: Long? = null,
    @SerialName("goals_r") val goalsR: Long? = null,
    @SerialName("my_device") val myDevice: String? = null,
    @SerialName("frames") val frames: BumpSoccerDuelFrames? = null,
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
) {
    val isPending: Boolean get() = status == "pending"
    val isActive: Boolean get() = status == "active"
    val isFinished: Boolean get() = status == "finished"
    val isClosedInvite: Boolean get() = status == "declined" || status == "cancelled" || status == "expired"
    val isOtherDevice: Boolean get() = myDevice == "other"
    val versionsMatchApp: Boolean get() = BumpSoccerDuelWire.versionsMatchApp(engineVersion, netProtocol)
}

@Serializable
data class BumpSoccerDuelActionResponse(
    @SerialName("status") val status: BumpSoccerDuelStatus,
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("need") val need: Long? = null,
    @SerialName("have") val have: Long? = null,
    @SerialName("side") val side: String? = null,
    @SerialName("accepted") val accepted: Boolean? = null,
    @SerialName("match_status") val matchStatus: String? = null,
    @SerialName("engine_version") val engineVersion: Long? = null,
    @SerialName("net_protocol") val netProtocol: Long? = null,
    @SerialName("state") val state: BumpSoccerDuelState? = null,
)

// MARK: 순위

@Serializable
data class BumpSoccerDuelRankingRow(
    @SerialName("rank") val rank: Long,
    @SerialName("id") val id: String,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("wins") val wins: Long,
    @SerialName("losses") val losses: Long,
    @SerialName("draws") val draws: Long,
    @SerialName("points") val points: Long,
)

@Serializable
data class BumpSoccerDuelRankingMe(
    @SerialName("rank") val rank: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("points") val points: Long? = null,
)

@Serializable
data class BumpSoccerDuelRankingResponse(
    @SerialName("status") val status: BumpSoccerDuelStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("record_since_ms") val recordSinceMs: Double? = null,
    @SerialName("me") val me: BumpSoccerDuelRankingMe? = null,
    @SerialName("rows") val rows: List<BumpSoccerDuelRankingRow>? = null,
    /** 그룹 범위에서 그 그룹이 박치기 축구를 막아 뒀다(계약 §4.8 — `rows=[]`). */
    @SerialName("blocked") val blocked: Boolean? = null,
)

// MARK: 요청 몸 — 칸 순서 · null 싣기까지 Swift 인코더와 같게 손으로 만든다(늦음 둘 · 닫힘 code 는 없으면 **null 을 싣는다**).

/** 보고 종류(계약 §4.5). */
enum class BumpSoccerDuelReportKind(val rawValue: String) { ready("ready"), beat("beat"), away("away"), `final`("final"), slowOK("slow_ok"), slowNo("slow_no") }

/** 마지막 판 채널 닫힘(`p_rt_close` — 500바이트 이하). 서버 쪽 닫힘이면 `server: true` 만. */
data class BumpSoccerDuelRTClose(val code: Long? = null, val atMs: Long? = null, val reason: String? = null, val server: Boolean? = null) {
    /** 사유는 120자까지(Swift `reason.prefix(120)`). */
    val clippedReason: String? get() = reason?.take(120)

    val body: JsonObject
        get() {
            if (server == true) return JsonObject(linkedMapOf("server" to JsonPrimitive(true)))
            val m = linkedMapOf<String, JsonElement>("code" to (code?.let { JsonPrimitive(it) } ?: JsonNull))
            atMs?.let { m["at_ms"] = JsonPrimitive(it) }
            clippedReason?.let { m["reason"] = JsonPrimitive(it) }
            return JsonObject(m)
        }
}

/** 최종 보고 `p_final`(소문자 16진 · 늦음 둘은 없으면 null). */
data class BumpSoccerDuelFinalBody(
    val winnerSide: String,
    val goalsL: Long,
    val goalsR: Long,
    val endTick: Long,
    val fp: String,
    val chain: String,
    val reason: String,
    val lateP50: Long?,
    val lateP95: Long?,
) {
    val body: JsonObject
        get() = JsonObject(
            linkedMapOf(
                "winner_side" to JsonPrimitive(winnerSide), "goals" to JsonArray(listOf(JsonPrimitive(goalsL), JsonPrimitive(goalsR))),
                "end_tick" to JsonPrimitive(endTick), "fp" to JsonPrimitive(fp), "chain" to JsonPrimitive(chain), "reason" to JsonPrimitive(reason),
                "late_p50" to (lateP50?.let { JsonPrimitive(it) } ?: JsonNull), "late_p95" to (lateP95?.let { JsonPrimitive(it) } ?: JsonNull),
            ),
        )
}

/** 하트비트(`beat`) 칸 — 확정 걸음 · 확정 점수 · 최근 사슬 · 깃발. */
data class BumpSoccerDuelBeatFields(
    val confirmedTick: Long,
    val goalsL: Long,
    val goalsR: Long,
    val checkpointTick: Long?,
    val chain: String?,
    val flag: String?,
)

object BumpSoccerDuelRequests {
    private fun base(vararg pairs: Pair<String, JsonElement>): LinkedHashMap<String, JsonElement> =
        linkedMapOf<String, JsonElement>("p_protocol" to JsonPrimitive(BumpSoccerDuelWire.protocolVersion)).apply { putAll(pairs) }

    fun lobby(users: Boolean): JsonObject = JsonObject(base("p_users" to JsonPrimitive(users)))

    fun challenge(opponent: String, stake: Long, platform: String = BumpSoccerDuelWire.platform): JsonObject = JsonObject(
        base(
            "p_opponent" to JsonPrimitive(opponent), "p_stake" to JsonPrimitive(stake),
            "p_engine_version" to JsonPrimitive(BumpSoccerDuelWire.engineVersion), "p_net_protocol" to JsonPrimitive(BumpSoccerDuelWire.netProtocol),
            "p_platform" to JsonPrimitive(platform),
        ),
    )

    fun match(matchID: String): JsonObject = JsonObject(base("p_match_id" to JsonPrimitive(matchID)))

    fun respond(matchID: String, accept: Boolean, platform: String = BumpSoccerDuelWire.platform): JsonObject = JsonObject(
        base(
            "p_match_id" to JsonPrimitive(matchID), "p_accept" to JsonPrimitive(accept),
            "p_engine_version" to JsonPrimitive(BumpSoccerDuelWire.engineVersion), "p_net_protocol" to JsonPrimitive(BumpSoccerDuelWire.netProtocol),
            "p_platform" to JsonPrimitive(platform),
        ),
    )

    /** 기권 — 사유는 값이 있을 때만(`lost_state`). */
    fun resign(matchID: String, reason: String? = null): JsonObject = JsonObject(
        base("p_match_id" to JsonPrimitive(matchID)).apply { reason?.let { put("p_reason", JsonPrimitive(it)) } },
    )

    /** 순위 — 범위 · 그룹은 값이 있을 때만. */
    fun ranking(scope: String? = null, teamID: String? = null): JsonObject = JsonObject(
        base().apply {
            scope?.let { put("p_scope", JsonPrimitive(it)) }
            teamID?.let { put("p_team_id", JsonPrimitive(it)) }
        },
    )

    /** 보고 한 건(계약 §4.5). 종류마다 실을 칸이 다르다 — 빈 칸은 싣지 않는다(서버 기본값 null). 왕복은 0~60000 으로 자른다. */
    fun report(
        matchID: String,
        seq: Long,
        kind: BumpSoccerDuelReportKind,
        rttMs: Long? = null,
        platform: String? = null,
        beat: BumpSoccerDuelBeatFields? = null,
        rtClose: BumpSoccerDuelRTClose? = null,
        finalBody: BumpSoccerDuelFinalBody? = null,
    ): JsonObject {
        val m = base("p_match_id" to JsonPrimitive(matchID), "p_seq" to JsonPrimitive(seq), "p_kind" to JsonPrimitive(kind.rawValue))
        rttMs?.let { m["p_rtt_ms"] = JsonPrimitive(minOf(maxOf(it, 0L), 60_000L)) }
        platform?.let { m["p_platform"] = JsonPrimitive(it) }
        if (beat != null) {
            m["p_conf_tick"] = JsonPrimitive(beat.confirmedTick)
            m["p_goals_l"] = JsonPrimitive(beat.goalsL)
            m["p_goals_r"] = JsonPrimitive(beat.goalsR)
            beat.checkpointTick?.let { m["p_chk_tick"] = JsonPrimitive(it) }
            beat.chain?.let { m["p_chain"] = JsonPrimitive(it) }
            beat.flag?.let { m["p_flag"] = JsonPrimitive(it) }
        }
        rtClose?.let { m["p_rt_close"] = it.body }
        finalBody?.let { m["p_final"] = it.body }
        return JsonObject(m)
    }
}
