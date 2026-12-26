// 원본: Sources/CheckCore/HillDuelWire.swift @ bb540cd4(feat/hill-drive-1206 — 맥 1:1 언덕 드라이브) — Android
//
// 아잉 언덕 드라이브 1:1 유령 경주(내부 이름 hill_duel) 서버 와이어 — 정본 계약 `.claude/minigames-1206/hill/server/CONTRACT-hill-duel.md`(v1).
// 규약(줄다리기 · 1:1 길건너 와이어 그대로):
//  ① status 만 필수, 나머지는 전부 null 가능 — 서버가 칸을 더해도 옛 앱이 깨지지 않게.
//  ② 모르는 status · end_reason 은 unknown 으로 접는다(문구는 스토어 `HillDuelNoticeText` 한 곳).
//  ③ 시각은 전부 epoch **밀리초**(Double). 판정 시각은 서버 시계다 — 기기 시계 보정은 스토어 몫.
//  ④ 요청 본문에 `p_protocol` 을 언제나 싣는다(PostgREST 는 본문의 키 집합으로 함수를 고른다).
//  ⑤ 판 규칙 값(씨앗 · 결승 · 판 길이 · 판 번호)은 서버가 판 행에 굳힌 값을 쓴다 — 앱 상수로 판정하지 않는다(계약 §2).
// 판 번호 둘([HillDuelWire.terrainVersion] · [HillDuelWire.physicsVersion])은 엔진(core:rules — 이 모듈이 못 본다) 값과 같아야 한다 —
// 스토어 시험 `HillDuelWireTest.versionsFollowEngine` 가 두 값을 엔진 상수와 잰다.
package com.yehsung.aingcheck.core.wire.games

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.json.SwiftRawEnumSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftRawValued
import com.yehsung.aingcheck.core.wire.json.swiftTry
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

object HillDuelWire {
    const val protocolVersion: Long = 1

    object RPC {
        const val lobby = "hill_duel_lobby"
        const val challenge = "hill_duel_challenge"
        const val cancel = "hill_duel_cancel"
        const val respond = "hill_duel_respond"
        const val report = "hill_duel_report"
        const val state = "hill_duel_state"
        const val resign = "hill_duel_resign"
        const val ranking = "hill_duel_ranking"
        val all = listOf(lobby, challenge, cancel, respond, report, state, resign, ranking)

        /** 쓰기 · 판정을 돌리는 조회는 교착(40P01)을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다). */
        fun retriesDeadlockOnce(rpc: String): Boolean = rpc != lobby && rpc != ranking
    }

    /**
     * 안드로이드 문(서버 `hill_duel_android_min_build()` — PUBLIC 실행 상수, 계약 §1 · §6-1). 이 앱 versionCode 가 이 값 이상이어야 입구가 선다(능력 협상).
     * 서버 초안은 2147483647(닫힘)으로 둔다 — 운영에서 문을 여는 날 그 값만 바꾼다. 맥은 `hill_duel_min_build`, 아이폰은 `hill_duel_ios_min_build`.
     */
    const val doorRPC = "hill_duel_android_min_build"

    /** 문이 닫혀 있을 때 서버가 주는 값. */
    const val doorClosed: Long = 2_147_483_647L

    /** 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'hill_duel', poke_topic(…), true)` 와 같은 글자). */
    const val broadcastEvent = "hill_duel"

    /** 판 방송 토픽 접두사(서버 `'hill_duel:' || 판 id`). */
    const val frameTopicPrefix = "hill_duel:"

    /** 대기방 게임 id(`duel_room_open('hill_duel', …)`). */
    const val roomGame = "hill_duel"

    /** 이 앱 엔진의 판 번호(신청 · 수락 인자) — `HillCourse.terrainVersion` 과 같은 값(12-18 묘기 코스 = 2). 서버 · 상대와 다르면 `version_mismatch`. */
    const val terrainVersion: Long = 2

    /** 이 앱 엔진의 물리 번호 — `HillCourse.physicsVersion` 과 같은 값(12-18 묘기 코스 = 2 · 12-24 넘어진 뒤 다시 서는 자리 = 3 · 12-25 머리가 닿을 때만 넘어짐 = 4). */
    const val physicsVersion: Long = 4

    /** 열어도 되는 토픽인가 — `hill_duel:` 로 시작하고 그 뒤가 비지 않았다. */
    fun isFrameTopic(topic: String): Boolean = topic.startsWith(frameTopicPrefix) && topic.length > frameTopicPrefix.length

    /** 비었으면 서버 지금 값 = 이 앱 값으로 본다(서버가 수락 때 다시 잰다). */
    fun versionsMatchApp(terrain: Long?, physics: Long?): Boolean =
        (terrain ?: terrainVersion) == terrainVersion && (physics ?: physicsVersion) == physicsVersion
}

/** 서버 상태값(계약 §3 표). 모르는 값은 unknown. */
@Serializable(with = HillDuelRPCStatus.Serializer::class)
enum class HillDuelRPCStatus(override val rawValue: String) : SwiftRawValued {
    ok("ok"), notSignedIn("not_signed_in"), suspended("suspended"), unsupportedClient("unsupported_client"),
    versionMismatch("version_mismatch"), invalid("invalid"), blackout("blackout"), targetFocused("target_focused"),
    targetOutdated("target_outdated"), busy("busy"), targetBusy("target_busy"), alreadyPending("already_pending"),
    insufficient("insufficient"), notPending("not_pending"), expired("expired"), notActive("not_active"), stale("stale"),
    otherDevice("other_device"), notFound("not_found"),
    /** 〔판 14 · CONTRACT-GGL §4-1〕 내가 든 그룹이 이 게임을 막았다 · 상대가 이 게임을 할 수 없다(옛 판은 unknown 으로 접었다). */
    gameBlocked("game_blocked"), gameOff("game_off"), targetGameBlocked("target_game_blocked"),
    unknown("unknown");

    object Serializer : SwiftRawEnumSerializer<HillDuelRPCStatus>("HillDuelRPCStatus", entries, unknown)
}

/** 판이 끝난 사유(서버 `end_reason`). 모르는 글자는 unknown. */
@Serializable(with = HillDuelEndReason.Serializer::class)
enum class HillDuelEndReason(override val rawValue: String) : SwiftRawValued {
    goal("goal"), time("time"), fuel("fuel"), resign("resign"), disconnect("disconnect"), noShow("no_show"),
    abandoned("abandoned"), void("void"), unknown("unknown");

    /** 전적 · 루비가 움직이지 않는 끝(무효 · 둘 다 안 옴). */
    val isVoidLike: Boolean get() = this == noShow || this == void

    object Serializer : SwiftRawEnumSerializer<HillDuelEndReason>("HillDuelEndReason", entries, unknown)
}

// MARK: 요청 본문

@Serializable
data class HillDuelLobbyRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_users") val pUsers: Boolean,
)

@Serializable
data class HillDuelChallengeRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_opponent") val pOpponent: String,
    @SerialName("p_stake") val pStake: Long,
    @SerialName("p_terrain_version") val pTerrainVersion: Long = HillDuelWire.terrainVersion,
    @SerialName("p_physics_version") val pPhysicsVersion: Long = HillDuelWire.physicsVersion,
)

@Serializable
data class HillDuelMatchRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
)

@Serializable
data class HillDuelRespondRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_accept") val pAccept: Boolean,
    @SerialName("p_terrain_version") val pTerrainVersion: Long = HillDuelWire.terrainVersion,
    @SerialName("p_physics_version") val pPhysicsVersion: Long = HillDuelWire.physicsVersion,
)

/** 보고 — 엔진 누적 거리(정수 m, 줄지 않음) + seq. `p_out` = 커피가 떨어져 내 판이 끝났다(계약 §4.5). */
@Serializable
data class HillDuelReportRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_match_id") val pMatchId: String,
    @SerialName("p_seq") val pSeq: Long,
    @SerialName("p_dist_m") val pDistM: Long,
    @SerialName("p_out") val pOut: Boolean,
)

/** 순위 — 범위 · 그룹은 값이 있을 때만 키(SwiftJson `explicitNulls = false`). */
@Serializable
data class HillDuelRankingRequest(
    @SerialName("p_protocol") val pProtocol: Long = HillDuelWire.protocolVersion,
    @SerialName("p_scope") val pScope: String? = null,
    @SerialName("p_team_id") val pTeamId: String? = null,
)

// MARK: 로비

@Serializable
data class HillDuelPeerRow(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
)

/** 신청 한 건(받은 것은 `from`, 보낸 것은 `to`). 판 번호 둘은 **신청한 앱의 엔진 값**이다. */
@Serializable
data class HillDuelInviteRow(
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("from") val from: HillDuelPeerRow? = null,
    @SerialName("to") val to: HillDuelPeerRow? = null,
    @SerialName("stake") val stake: Long? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("terrain_version") val terrainVersion: Long? = null,
    @SerialName("physics_version") val physicsVersion: Long? = null,
) {
    val peer: HillDuelPeerRow? get() = from ?: to

    /** 이 앱 엔진으로 받을 수 있는 신청인가(판 번호가 비었으면 이 앱 값으로 본다 — 서버가 수락 때 다시 잰다). */
    val matchesThisApp: Boolean get() = HillDuelWire.versionsMatchApp(terrainVersion, physicsVersion)
}

@Serializable
data class HillDuelUserRow(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("is_working") val isWorking: Boolean? = null,
    @SerialName("in_match") val inMatch: Boolean? = null,
    @SerialName("capable") val capable: Boolean? = null,
    @SerialName("focus_mode") val focusMode: Boolean? = null,
    /** 〔판 14 · CONTRACT-GGL §6-1〕 이 사람은 언덕 드라이브를 못 한다(그 사람 그룹이 막음 — 이름 · 까닭은 없다). 켜짐일 때만 온다. */
    @SerialName("game_blocked") val gameBlocked: Boolean? = null,
) {
    /** 서버 `capable` 이 null 이면 못 하는 사람으로 읽는다(옛 서버 · 빠진 칸). */
    val canBeChallenged: Boolean get() = (capable ?: false) && !(inMatch ?: false) && !(focusMode ?: false) && gameBlocked != true
}

@Serializable
data class HillDuelLobbyMe(
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("active_match_id") val activeMatchId: String? = null,
    @SerialName("incoming") val incoming: List<HillDuelInviteRow>? = null,
    @SerialName("outgoing") val outgoing: HillDuelInviteRow? = null,
)

@Serializable
data class HillDuelLobbyResponse(
    @SerialName("status") val status: HillDuelRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("goal_m") val goalM: Long? = null,
    @SerialName("limit_s") val limitS: Long? = null,
    @SerialName("terrain_version") val terrainVersion: Long? = null,
    @SerialName("physics_version") val physicsVersion: Long? = null,
    @SerialName("me") val me: HillDuelLobbyMe? = null,
    @SerialName("users") val users: List<HillDuelUserRow>? = null,
) {
    /** 서버 지금 판 번호가 이 앱 엔진과 같은가(다르면 신청 · 수락 단추가 "업데이트 필요" — 계약 §6-7). */
    val versionsMatchApp: Boolean get() = HillDuelWire.versionsMatchApp(terrainVersion, physicsVersion)
}

// MARK: 판

@Serializable
data class HillDuelPlayerPayload(
    @SerialName("id") val id: String? = null,
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("character") val character: String? = null,
    @SerialName("ready") val ready: Boolean? = null,
    @SerialName("seq") val seq: Long? = null,
    @SerialName("dist_m") val distM: Long? = null,
    @SerialName("goal_at_ms") val goalAtMs: Double? = null,
    @SerialName("out_at_ms") val outAtMs: Double? = null,
    @SerialName("last_seen_ms") val lastSeenMs: Double? = null,
)

/** 끝난 판의 굳은 거리(내 관점). 결과 카드는 이것만 쓴다. */
@Serializable
data class HillDuelFinalPayload(
    @SerialName("me_m") val meM: Long? = null,
    @SerialName("opponent_m") val opponentM: Long? = null,
)

/** 판 방송 칸. 칸 하나가 틀려도 통째로 버리지 않는다. [activeTopic] = 켜져 있고 주제가 `hill_duel:` 로 시작할 때만. */
@Serializable(with = HillDuelFramesRow.Serializer::class)
data class HillDuelFramesRow(val on: Boolean? = null, val topic: String? = null) {
    val activeTopic: String?
        get() {
            val t = topic ?: return null
            return if (on == true && HillDuelWire.isFrameTopic(t)) t else null
        }

    object Serializer : SwiftDecodableSerializer<HillDuelFramesRow>("HillDuelFramesRow") {
        override fun deserialize(decoder: Decoder): HillDuelFramesRow {
            val c = swiftTry { SwiftDecoding.keyed(decoder) } ?: return HillDuelFramesRow()
            return HillDuelFramesRow(on = swiftTry { c.boolIfPresent("on") }, topic = swiftTry { c.stringIfPresent("topic") })
        }
    }
}

@Serializable
data class HillDuelStatePayload(
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("status") val status: String? = null,
    @SerialName("stake") val stake: Long? = null,
    /** 씨앗(bigint — 0 이상 2^53 미만, 계약 §2). 엔진은 ULong 으로 받는다. */
    @SerialName("seed") val seed: Long? = null,
    @SerialName("terrain_version") val terrainVersion: Long? = null,
    @SerialName("physics_version") val physicsVersion: Long? = null,
    @SerialName("goal_m") val goalM: Long? = null,
    @SerialName("limit_s") val limitS: Long? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("accepted_at_ms") val acceptedAtMs: Double? = null,
    @SerialName("ready_deadline_ms") val readyDeadlineMs: Double? = null,
    @SerialName("start_at_ms") val startAtMs: Double? = null,
    @SerialName("end_at_ms") val endAtMs: Double? = null,
    @SerialName("grace_end_ms") val graceEndMs: Double? = null,
    @SerialName("finished_at_ms") val finishedAtMs: Double? = null,
    @SerialName("report_ms") val reportMs: Long? = null,
    @SerialName("checkpoint_ms") val checkpointMs: Long? = null,
    @SerialName("silence_ms") val silenceMs: Long? = null,
    @SerialName("countdown_ms") val countdownMs: Long? = null,
    @SerialName("frame_ms") val frameMs: Long? = null,
    @SerialName("me") val me: HillDuelPlayerPayload? = null,
    @SerialName("opponent") val opponent: HillDuelPlayerPayload? = null,
    @SerialName("result") val result: String? = null,
    @SerialName("winner") val winner: String? = null,
    @SerialName("end_reason") val endReason: HillDuelEndReason? = null,
    @SerialName("final") val final: HillDuelFinalPayload? = null,
    @SerialName("my_device") val myDevice: String? = null,
    @SerialName("frames") val frames: HillDuelFramesRow? = null,
    @SerialName("ruby_balance") val rubyBalance: Long? = null,
) {
    val isPending: Boolean get() = status == "pending"
    val isActive: Boolean get() = status == "active"
    val isFinished: Boolean get() = status == "finished"
    val isClosedInvite: Boolean get() = status in setOf("declined", "cancelled", "expired")
    val isOtherDevice: Boolean get() = myDevice == "other"
}

/** 쓰기 · 조회 공용 응답(challenge · cancel · respond · report · state · resign). */
@Serializable
data class HillDuelActionResponse(
    @SerialName("status") val status: HillDuelRPCStatus,
    @SerialName("match_id") val matchId: String? = null,
    @SerialName("expires_at_ms") val expiresAtMs: Double? = null,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("stakes") val stakes: List<Long>? = null,
    @SerialName("need") val need: Long? = null,
    @SerialName("have") val have: Long? = null,
    @SerialName("side") val side: String? = null,
    @SerialName("accepted") val accepted: Boolean? = null,
    @SerialName("match_status") val matchStatus: String? = null,
    /** `version_mismatch` 일 때 서버(신청) · 판 행(수락) 판 번호. */
    @SerialName("terrain_version") val terrainVersion: Long? = null,
    @SerialName("physics_version") val physicsVersion: Long? = null,
    @SerialName("state") val state: HillDuelStatePayload? = null,
)

// MARK: 순위

@Serializable
data class HillDuelRankingRow(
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
data class HillDuelRankingMe(
    @SerialName("rank") val rank: Long? = null,
    @SerialName("wins") val wins: Long? = null,
    @SerialName("losses") val losses: Long? = null,
    @SerialName("draws") val draws: Long? = null,
    @SerialName("points") val points: Long? = null,
)

@Serializable
data class HillDuelRankingResponse(
    @SerialName("status") val status: HillDuelRPCStatus,
    @SerialName("server_now_ms") val serverNowMs: Double? = null,
    @SerialName("record_since_ms") val recordSinceMs: Double? = null,
    @SerialName("me") val me: HillDuelRankingMe? = null,
    @SerialName("rows") val rows: List<HillDuelRankingRow>? = null,
)
