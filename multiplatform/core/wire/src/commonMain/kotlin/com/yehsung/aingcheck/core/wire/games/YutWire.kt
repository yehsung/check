// 원본: Sources/CheckCore/YutWire.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 서버 와이어(YUT/SPEC.md §3.2 · 서버 초안 yut/server/20261201120000_yut.sql §6 · §7). 규약은 1:1 길건너 · 줄다리기 와이어와 같다:
//  ① status 만 필수이고 나머지는 전부 null 가능 — 방(forming) · 판(active) · 끝난 판이 같은 state 모양을 쓰고, 서버가 키를 더해도 옛 앱이 깨지지 않게(계약 §0-4).
//  ② 모르는 status 는 unknown 으로 접는다.
//  ③ 시각은 전부 epoch **밀리초**(Double). 기기 시계 보정은 스토어 몫이다.
//  ④ 요청 본문은 빈 `{}` 가 아니다 — `p_protocol` 을 언제나 싣는다.
// 방은 1:1(2자리)만 — 대표 #d_Z2rb2dQABrTX. 자리 수 · 편 인자는 서버에 없다. 루비 판돈 없음.
// 서버 state 를 규칙 모양(YutGameState)으로 옮기는 일은 스토어 몫이다(와이어는 규칙 모듈을 모른다).
package com.yehsung.aingcheck.core.wire.games

import com.yehsung.aingcheck.core.wire.json.SwiftRawEnumSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftRawValued
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

object YutWire {
    const val protocolVersion: Long = 1

    object RPC {
        const val lobby = "yut_lobby"
        const val create = "yut_create"
        const val invite = "yut_invite"
        const val join = "yut_join"
        const val decline = "yut_decline"
        const val leave = "yut_leave"
        const val start = "yut_start"
        const val state = "yut_state"
        const val throwSticks = "yut_throw"
        const val move = "yut_move"
        const val back = "yut_back"
        const val react = "yut_react"
        const val ranking = "yut_ranking"
        val all = listOf(lobby, create, invite, join, decline, leave, start, state, throwSticks, move, back, react, ranking)

        /** 쓰기 · 판정을 돌리는 조회는 교착을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다). */
        fun retriesDeadlockOnce(rpc: String): Boolean = rpc != lobby && rpc != ranking
    }

    /** 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'yut', poke_topic(…), true)` 와 같은 글자). */
    const val broadcastEvent = "yut"
    /** 반응 글쇠(서버 yut_reaction_keys 와 같은 순서). */
    val reactionKeys = listOf("joy", "heart", "sad", "angry", "sleepy", "surprised")
    /** 글쇠마다 보이는 이모지(단추 · 말풍선이 같은 것을 쓴다). 단추는 앞의 넷만 낸다. */
    val reactionFaces = mapOf("joy" to "😄", "heart" to "❤️", "sad" to "😢", "angry" to "😠", "sleepy" to "😴", "surprised" to "😮")
    val reactionButtons: List<Pair<String, String>> = reactionKeys.take(4).map { it to reactionFaces.getValue(it) }
}

@Serializable(with = YutRPCStatus.Serializer::class)
enum class YutRPCStatus(override val rawValue: String) : SwiftRawValued {
    ok("ok"), unauthorized("unauthorized"), suspended("suspended"), unsupportedClient("unsupported_client"), outdated("outdated"),
    invalid("invalid"), notFound("not_found"), notHost("not_host"), roomClosed("room_closed"), roomFull("room_full"),
    alreadyInRoom("already_in_room"), alreadyInvited("already_invited"), tooManyInvites("too_many_invites"), busy("busy"),
    targetBusy("target_busy"), targetOutdated("target_outdated"), targetFocused("target_focused"), blackout("blackout"),
    notInvited("not_invited"), notEnoughPlayers("not_enough_players"), seatsDropped("seats_dropped"), notActive("not_active"),
    notYourTurn("not_your_turn"), stale("stale"), illegal("illegal"), tooFast("too_fast"),
    /** 〔판 14 · CONTRACT-GGL §4-1〕 내가 든 그룹이 이 게임을 막았다 · 상대가 이 게임을 할 수 없다(옛 판은 unknown 으로 접었다). */
    gameBlocked("game_blocked"), gameOff("game_off"), targetGameBlocked("target_game_blocked"),
    unknown("unknown");

    object Serializer : SwiftRawEnumSerializer<YutRPCStatus>("YutRPCStatus", entries, unknown)
}

/** 사람 한 줄(서버 person__card — 그룹 밖이면 별명 · 캐릭터만, 나머지는 null). 로비 사람 목록은 근무 · 대국 · 문 칸이 더 붙는다. */
@Serializable
data class YutPerson(
    @SerialName("user_id") val userId: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("status_message") val statusMessage: String? = null,
    @SerialName("focus_mode") val focusMode: Boolean? = null,
    @SerialName("center") val center: String? = null,
    @SerialName("badge") val badge: String? = null,
    @SerialName("is_working") val isWorking: Boolean? = null,
    @SerialName("in_match") val inMatch: Boolean? = null,
    @SerialName("capable") val capable: Boolean? = null,
    /** 〔판 14 · CONTRACT-GGL §6-1〕 로비 사람 줄 — 이 사람은 윷놀이를 못 한다(그 사람 그룹이 막음). 켜짐일 때만 온다. */
    @SerialName("game_blocked") val gameBlocked: Boolean? = null,
) {
    /** 방장이 이 사람을 부를 수 있나(앱 · 대결 · 그룹 막힘 — 칸이 없으면 막지 않는다). 이미 부른 사람 · 자리 수는 화면이 따로 본다. */
    val canBeInvited: Boolean get() = capable != false && inMatch != true && gameBlocked != true
}

@Serializable
data class YutRoomMember(
    @SerialName("user") val user: YutPerson? = null,
    @SerialName("state") val state: String = "",
    @SerialName("is_host") val isHost: Boolean? = null,
)

/** 방 한 줄(로비의 받은 초대 · 공개 방 · 내 방). */
@Serializable
data class YutRoom(
    @SerialName("id") val id: String,
    @SerialName("status") val status: String = "forming",
    @SerialName("is_public") val isPublic: Boolean? = null,
    @SerialName("seats_max") val seatsMax: Long? = null,
    @SerialName("teams") val teams: Boolean? = null,
    @SerialName("host") val host: YutPerson? = null,
    @SerialName("joined_count") val joinedCount: Long? = null,
    @SerialName("created_at_ms") val createdAtMs: Double? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("members") val members: List<YutRoomMember>? = null,
)

@Serializable
data class YutSeatRow(
    @SerialName("seat_no") val seatNo: Long,
    @SerialName("side") val side: Long = 0,
    @SerialName("user") val user: YutPerson? = null,
    @SerialName("away") val away: Boolean? = null,
    @SerialName("away_reason") val awayReason: String? = null,
    @SerialName("timeout_streak") val timeoutStreak: Long? = null,
    @SerialName("final_rank") val finalRank: Long? = null,
    @SerialName("is_winner") val isWinner: Boolean? = null,
)

@Serializable
data class YutWirePiece(
    @SerialName("pos") val pos: Long,
    @SerialName("prev") val prev: Long? = null,
)

@Serializable
data class YutWireCapture(
    @SerialName("side") val side: Long,
    @SerialName("piece") val piece: Long,
)

/** 서버 legal 한 줄 · move 응답(yut__legal 모양). */
@Serializable
data class YutWireMove(
    @SerialName("result") val result: Long,
    @SerialName("piece") val piece: Long,
    @SerialName("from") val from: Long? = null,
    @SerialName("to") val to: Long,
    @SerialName("to_prev") val toPrev: Long? = null,
    @SerialName("group") val group: List<Long>? = null,
    @SerialName("captures") val captures: List<YutWireCapture>? = null,
    @SerialName("stacks") val stacks: List<Long>? = null,
    @SerialName("side") val side: Long? = null,
    @SerialName("auto") val auto: Boolean? = null,
)

/** 공개 사건(throw · move · turn · away · back · start · end). pub 칸은 종류마다 다르다 — 아는 칸만 null 가능으로 읽는다. */
@Serializable
data class YutEventPub(
    @SerialName("result") val result: Long? = null,
    @SerialName("roll") val roll: Long? = null,
    @SerialName("auto") val auto: Boolean? = null,
    @SerialName("piece") val piece: Long? = null,
    @SerialName("from") val from: Long? = null,
    @SerialName("to") val to: Long? = null,
    @SerialName("group") val group: List<Long>? = null,
    @SerialName("captures") val captures: List<YutWireCapture>? = null,
    @SerialName("side") val side: Long? = null,
    @SerialName("winner_side") val winnerSide: Long? = null,
    @SerialName("reason") val reason: String? = null,
)

@Serializable
data class YutEvent(
    @SerialName("seq") val seq: Long,
    @SerialName("kind") val kind: String,
    @SerialName("seat_no") val seatNo: Long? = null,
    @SerialName("pub") val pub: YutEventPub? = null,
    @SerialName("at_ms") val atMs: Double? = null,
)

@Serializable
data class YutReaction(
    @SerialName("seat_no") val seatNo: Long? = null,
    @SerialName("key") val key: String,
    @SerialName("at_ms") val atMs: Double? = null,
)

/** 방 · 판 state(yut__state). forming 이면 members 가, active · finished 면 seats · pieces 가 찬다. */
@Serializable
data class YutMatchState(
    @SerialName("id") val id: String,
    @SerialName("status") val status: String,
    @SerialName("is_public") val isPublic: Boolean? = null,
    @SerialName("seats_max") val seatsMax: Long? = null,
    @SerialName("teams") val teams: Boolean? = null,
    @SerialName("host") val host: YutPerson? = null,
    @SerialName("created_at_ms") val createdAtMs: Double? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("started_at_ms") val startedAtMs: Double? = null,
    @SerialName("finished_at_ms") val finishedAtMs: Double? = null,
    @SerialName("seq") val seq: Long = 0,
    @SerialName("players") val players: Long? = null,
    @SerialName("sides") val sides: Long? = null,
    @SerialName("team_play") val teamPlay: Boolean? = null,
    @SerialName("pieces_per_side") val piecesPerSide: Long? = null,
    @SerialName("phase") val phase: String? = null,
    @SerialName("turn_seat") val turnSeat: Long? = null,
    @SerialName("turn_index") val turnIndex: Long? = null,
    @SerialName("pending") val pending: List<Long>? = null,
    @SerialName("throws_left") val throwsLeft: Long? = null,
    @SerialName("last_throw") val lastThrow: Long? = null,
    @SerialName("decision_started_at_ms") val decisionStartedAtMs: Double? = null,
    @SerialName("due_at_ms") val dueAtMs: Double? = null,
    @SerialName("decision_ms") val decisionMs: Double? = null,
    @SerialName("winner_side") val winnerSide: Long? = null,
    @SerialName("end_reason") val endReason: String? = null,
    @SerialName("my_seat") val mySeat: Long? = null,
    @SerialName("my_side") val mySide: Long? = null,
    @SerialName("members") val members: List<YutRoomMember>? = null,
    @SerialName("seats") val seats: List<YutSeatRow>? = null,
    @SerialName("pieces") val pieces: List<List<YutWirePiece>>? = null,
    @SerialName("legal") val legal: List<YutWireMove>? = null,
    @SerialName("events") val events: List<YutEvent>? = null,
    @SerialName("reactions") val reactions: List<YutReaction>? = null,
) {
    val isForming: Boolean get() = status == "forming"
    val isActive: Boolean get() = status == "active"
    val isFinished: Boolean get() = status == "finished"
    val isClosedRoom: Boolean get() = status == "cancelled" || status == "expired"
    val isMyTurn: Boolean get() = isActive && mySeat != null && mySeat == turnSeat
    val isVoid: Boolean get() = isFinished && (endReason == "void" || endReason == "limit")

    fun seat(no: Int): YutSeatRow? = seats?.firstOrNull { it.seatNo == no.toLong() }
    val turnPlayer: YutPerson? get() = turnSeat?.let { seat(it.toInt())?.user }
}

@Serializable
data class YutRecord(
    @SerialName("games") val games: Long = 0,
    @SerialName("wins") val wins: Long = 0,
    /** 순위 응답의 내 등수(보이는 줄끼리 매김). 로비 전적 · 아직 판이 없으면 null. */
    @SerialName("rank") val rank: Long? = null,
)

@Serializable
data class YutLobbyMe(
    @SerialName("record") val record: YutRecord? = null,
    @SerialName("room") val room: YutRoom? = null,
    @SerialName("active_match_id") val activeMatchId: String? = null,
)

@Serializable
data class YutLobbyResponse(
    @SerialName("status") val status: YutRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("room_ttl_seconds") val roomTtlSeconds: Long? = null,
    @SerialName("max_invites") val maxInvites: Long? = null,
    @SerialName("decision_ms") val decisionMs: Double? = null,
    @SerialName("pieces_per_side") val piecesPerSide: Long? = null,
    @SerialName("me") val me: YutLobbyMe? = null,
    @SerialName("invites") val invites: List<YutRoom>? = null,
    @SerialName("public_rooms") val publicRooms: List<YutRoom>? = null,
    @SerialName("users") val users: List<YutPerson>? = null,
)

/** 쓰기 · state 응답 봉투. */
@Serializable
data class YutActionResponse(
    @SerialName("status") val status: YutRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("result") val result: Long? = null,
    @SerialName("move") val move: YutWireMove? = null,
    @SerialName("dropped") val dropped: List<String>? = null,
    @SerialName("state") val state: YutMatchState? = null,
)

@Serializable
data class YutRankRow(
    @SerialName("rank") val rank: Long,
    @SerialName("user") val user: YutPerson? = null,
    @SerialName("wins") val wins: Long = 0,
    @SerialName("games") val games: Long = 0,
    @SerialName("is_me") val isMe: Boolean? = null,
)

@Serializable
data class YutRankingResponse(
    @SerialName("status") val status: YutRPCStatus,
    @SerialName("rows") val rows: List<YutRankRow>? = null,
    @SerialName("me") val me: YutRecord? = null,
)

// MARK: 요청 본문(인자 이름 = SQL 인자 이름)

@Serializable
data class YutProtocolRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
)

@Serializable
data class YutCreateRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_public") val pPublic: Boolean,
)

@Serializable
data class YutMatchRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
)

@Serializable
data class YutInviteRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_user_id") val pUserId: String,
)

@Serializable
data class YutStateRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_since_seq") val pSinceSeq: Long,
)

@Serializable
data class YutThrowRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_seq") val pSeq: Long,
)

@Serializable
data class YutMoveRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_seq") val pSeq: Long,
    @SerialName("p_result") val pResult: Long,
    @SerialName("p_piece") val pPiece: Long,
)

@Serializable
data class YutReactRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_key") val pKey: String,
)

/** 순위 — 범위 · 그룹은 값이 있을 때만 키(계약 §13-6 F · SwiftJson `explicitNulls = false`). */
@Serializable
data class YutRankingRequest(
    @SerialName("p_protocol") val pProtocol: Long = YutWire.protocolVersion,
    @SerialName("p_scope") val pScope: String? = null,
    @SerialName("p_team_id") val pTeamId: String? = null,
)
