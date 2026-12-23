// 원본: Sources/CheckCore/TugWire.swift @ 4df0b18a(feat/aing-tug — 아잉 줄다리기 1:1) — Android
//
// 아잉 줄다리기 서버 와이어(tug/SPEC.md §2 · 서버 초안 tug/server/20261201130000_tug.sql §6). 규약은 1:1 길건너 와이어(CrossyDuelWire.kt)와 같다:
//  ① status 만 필수이고 나머지는 전부 null 가능 — 서버가 키를 더해도 옛 앱이 깨지지 않게(계약 §0-4).
//  ② 모르는 status · end_reason 은 unknown 으로 접는다.
//  ③ 시각은 전부 epoch **밀리초**(Double). 기기 시계 보정은 스토어 몫이다.
//  ④ 요청 본문은 빈 `{}` 가 아니다 — `p_protocol` 을 언제나 싣는다.
// 보고의 `p_hits` 는 **배열 안 null 을 지우지 않고** 싣는다(그 박자는 안 누름 — 서버 판정이 null 을 0 힘으로 센다).
package com.yehsung.aingcheck.core.wire.games

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.json.SwiftRawEnumSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftRawValued
import com.yehsung.aingcheck.core.wire.json.swiftTry
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

object TugWire {
    const val protocolVersion: Long = 2

    object RPC {
        const val lobby = "tug_lobby"
        const val challenge = "tug_challenge"
        const val cancel = "tug_cancel"
        const val respond = "tug_respond"
        const val report = "tug_report"
        const val state = "tug_state"
        const val resign = "tug_resign"
        const val ranking = "tug_ranking"
        val all = listOf(lobby, challenge, cancel, respond, report, state, resign, ranking)

        /** 쓰기 · 판정을 돌리는 조회는 교착을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다). */
        fun retriesDeadlockOnce(rpc: String): Boolean = rpc != lobby && rpc != ranking
    }

    /** 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'tug', poke_topic(…), true)` 와 같은 글자). */
    const val broadcastEvent = "tug"
    /** 판 방송 토픽 접두사(서버 `'tug:' || 판 id`). */
    const val frameTopicPrefix = "tug:"
}

@Serializable(with = TugRPCStatus.Serializer::class)
enum class TugRPCStatus(override val rawValue: String) : SwiftRawValued {
    ok("ok"), notSignedIn("not_signed_in"), suspended("suspended"), unsupportedClient("unsupported_client"), invalid("invalid"),
    blackout("blackout"), targetFocused("target_focused"), targetOutdated("target_outdated"), busy("busy"), targetBusy("target_busy"),
    alreadyPending("already_pending"), insufficient("insufficient"), notFound("not_found"), notPending("not_pending"),
    expired("expired"), notActive("not_active"), stale("stale"), otherDevice("other_device"),
    /** 〔판 14 · CONTRACT-GGL §4-1〕 내가 든 그룹이 이 게임을 막았다 · 상대가 이 게임을 할 수 없다(옛 판은 unknown 으로 접었다). */
    gameBlocked("game_blocked"), gameOff("game_off"), targetGameBlocked("target_game_blocked"),
    unknown("unknown");

    object Serializer : SwiftRawEnumSerializer<TugRPCStatus>("TugRPCStatus", entries, unknown)
}

/** 판이 끝난 사유(서버 `end_reason`). 모르는 글자는 unknown. */
@Serializable(with = TugEndReason.Serializer::class)
enum class TugEndReason(override val rawValue: String) : SwiftRawValued {
    /** rounds = 세 판 두 판 승부로 끝남(승 · 패 · 비김 셋 다 — 프로토콜 2). */
    pull("pull"), time("time"), resign("resign"), noShow("no_show"), abandoned("abandoned"), void("void"), rounds("rounds"), unknown("unknown");

    object Serializer : SwiftRawEnumSerializer<TugEndReason>("TugEndReason", entries, unknown)
}

// MARK: 요청 본문

@Serializable
data class TugLobbyRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_users") val pUsers: Boolean,
)

@Serializable
data class TugChallengeRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_opponent") val pOpponent: String,
    @SerialName("p_stake") val pStake: Long,
)

@Serializable
data class TugMatchRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
)

@Serializable
data class TugRespondRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_accept") val pAccept: Boolean,
)

/** 보고 — 박자 0 부터의 누계 배열(같은 길이). null = 그 박자는 안 누름(배열 안 null 은 그대로 null 로 실린다). */
@Serializable
data class TugReportRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_seq") val pSeq: Long,
    @SerialName("p_hits") val pHits: List<Long?>,
    @SerialName("p_extras") val pExtras: List<Long>,
    /** 지금 판 번호(프로토콜 2 — 서버는 다른 판의 보고를 쓰지 않는다). */
    @SerialName("p_round") val pRound: Long = 1,
)

/** 순위 — 범위 · 그룹은 값이 있을 때만 키(계약 §13-6 F · SwiftJson `explicitNulls = false`). */
@Serializable
data class TugRankingRequest(
    @SerialName("p_protocol") val pProtocol: Long = TugWire.protocolVersion,
    @SerialName("p_scope") val pScope: String? = null,
    @SerialName("p_team_id") val pTeamId: String? = null,
)

// MARK: 로비

@Serializable
data class TugPeerRow(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("character") val character: String? = null,
    /** 서버 초안의 신청 줄은 아직 사진 주소를 싣지 않는다 — 실으면 그대로 쓰고, 없으면 화면이 로비 사람 목록에서 찾는다. */
    @SerialName("avatar_url") val avatarUrl: String? = null,
)

/** 신청 한 건(받은 것은 `from`, 보낸 것은 `to`). */
@Serializable
data class TugInviteRow(
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("from") val from: TugPeerRow? = null,
    @SerialName("to") val to: TugPeerRow? = null,
    @SerialName("stake") val stake: Long? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
) {
    val peer: TugPeerRow? get() = from ?: to
}

@Serializable
data class TugUserRow(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("is_working") val isWorking: Boolean? = null,
    @SerialName("in_match") val inMatch: Boolean? = null,
    @SerialName("capable") val capable: Boolean? = null,
    @SerialName("focus_mode") val focusMode: Boolean? = null,
    /** 〔판 14 · CONTRACT-GGL §6-1〕 이 사람은 줄다리기를 못 한다(그 사람 그룹이 막음 — 이름 · 까닭은 없다). 켜짐일 때만 온다. */
    @SerialName("game_blocked") val gameBlocked: Boolean? = null,
) {
    val canBeChallenged: Boolean get() = (capable ?: false) && !(inMatch ?: false) && !(focusMode ?: false) && gameBlocked != true
}

@Serializable
data class TugLobbyMe(
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("active_match_id") val activeMatchId: String? = null,
    @SerialName("incoming") val incoming: List<TugInviteRow>? = null,
    @SerialName("outgoing") val outgoing: TugInviteRow? = null,
)

@Serializable
data class TugLobbyResponse(
    @SerialName("status") val status: TugRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("beats") val beats: Long? = null,
    @SerialName("line") val line: Long? = null,
    @SerialName("duration_ms") val durationMs: Long? = null,
    @SerialName("me") val me: TugLobbyMe? = null,
    @SerialName("users") val users: List<TugUserRow>? = null,
)

// MARK: 판

@Serializable
data class TugPlayerPayload(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("ready") val ready: Boolean? = null,
    @SerialName("seq") val seq: Long? = null,
    @SerialName("hits") val hits: List<Long?>? = null,
    @SerialName("extras") val extras: List<Long>? = null,
    @SerialName("last_seen_ms") val lastSeenMs: Double? = null,
)

/** 끝난 판 줄 자리 — **내 쪽이 +**. */
@Serializable
data class TugFinalPayload(
    @SerialName("pos") val pos: Long? = null,
    @SerialName("decided_beat") val decidedBeat: Long? = null,
)

/** 판 방송 칸. 칸 하나가 틀려도 통째로 버리지 않는다(Swift 의 try? 디코드와 같다). [activeTopic] = 켜져 있고 주제가 `tug:` 로 시작할 때만. */
@Serializable(with = TugFramesRow.Serializer::class)
data class TugFramesRow(val on: Boolean? = null, val topic: String? = null) {
    val activeTopic: String?
        get() {
            val t = topic ?: return null
            return if (on == true && t.startsWith(TugWire.frameTopicPrefix) && t.length > TugWire.frameTopicPrefix.length) t else null
        }

    object Serializer : SwiftDecodableSerializer<TugFramesRow>("TugFramesRow") {
        override fun deserialize(decoder: Decoder): TugFramesRow {
            val c = swiftTry { SwiftDecoding.keyed(decoder) } ?: return TugFramesRow()
            return TugFramesRow(on = swiftTry { c.boolIfPresent("on") }, topic = swiftTry { c.stringIfPresent("topic") })
        }
    }
}

@Serializable
data class TugStatePayload(
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("status") val status: String? = null,
    @SerialName("stake") val stake: Long? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("accepted_at_ms") val acceptedAtMs: Double? = null,
    @SerialName("ready_deadline_ms") val readyDeadlineMs: Double? = null,
    @SerialName("start_at_ms") val startAtMs: Double? = null,
    @SerialName("end_at_ms") val endAtMs: Double? = null,
    @SerialName("grace_end_ms") val graceEndMs: Double? = null,
    @SerialName("finished_at_ms") val finishedAtMs: Double? = null,
    @SerialName("beats") val beats: Long? = null,
    @SerialName("line") val line: Long? = null,
    @SerialName("duration_ms") val durationMs: Long? = null,
    @SerialName("report_ms") val reportMs: Long? = null,
    @SerialName("countdown_ms") val countdownMs: Long? = null,
    @SerialName("me") val me: TugPlayerPayload? = null,
    @SerialName("opponent") val opponent: TugPlayerPayload? = null,
    @SerialName("result") val result: String? = null,
    @SerialName("winner") val winner: String? = null,
    @SerialName("end_reason") val endReason: TugEndReason? = null,
    @SerialName("final") val final: TugFinalPayload? = null,
    @SerialName("my_device") val myDevice: String? = null,
    @SerialName("frames") val frames: TugFramesRow? = null,
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
    // 세 판 두 판(프로토콜 2) — 판 수(옛 판 1) · 지금 판(1 부터) · 판 사이 쉼 · 끝난 판들(보는 사람 쪽: me · op · draw) · 사유 · 결판 박자 · 줄 자리(내 쪽 +).
    @SerialName("rounds") val rounds: Long? = null,
    @SerialName("round_no") val roundNo: Long? = null,
    @SerialName("round_break_ms") val roundBreakMs: Long? = null,
    @SerialName("round_results") val roundResults: List<String>? = null,
    @SerialName("round_reasons") val roundReasons: List<String>? = null,
    @SerialName("round_beats") val roundBeats: List<Long>? = null,
    @SerialName("round_pos") val roundPos: List<Long>? = null,
) {
    /** 지금 판 번호(옛 판 · 모르면 1). */
    val currentRound: Int get() = maxOf(1L, roundNo ?: 1L).toInt()
    val isPending: Boolean get() = status == "pending"
    val isActive: Boolean get() = status == "active"
    val isFinished: Boolean get() = status == "finished"
    val isClosedInvite: Boolean get() = status in setOf("declined", "cancelled", "expired")
    val isOtherDevice: Boolean get() = myDevice == "other"
}

/** 쓰기 · 조회 공용 응답(challenge · cancel · respond · report · state · resign). */
@Serializable
data class TugActionResponse(
    @SerialName("status") val status: TugRPCStatus,
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("need") val need: Long? = null,
    @SerialName("have") val have: Long? = null,
    @SerialName("side") val side: String? = null,
    @SerialName("accepted") val accepted: Boolean? = null,
    @SerialName("match_status") val matchStatus: String? = null,
    @SerialName("state") val state: TugStatePayload? = null,
)

// MARK: 순위

@Serializable
data class TugRankingRow(
    @SerialName("rank") val rank: Long? = null,
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("points") val points: Long? = null,
)

@Serializable
data class TugRankingMe(
    @SerialName("rank") val rank: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("points") val points: Long? = null,
)

@Serializable
data class TugRankingResponse(
    @SerialName("status") val status: TugRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("record_since_ms") val recordSinceMs: Double? = null,
    @SerialName("me") val me: TugRankingMe? = null,
    @SerialName("rows") val rows: List<TugRankingRow>? = null,
)
