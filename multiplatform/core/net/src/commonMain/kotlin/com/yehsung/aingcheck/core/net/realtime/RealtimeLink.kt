// 원본: Sources/CheckCore/RealtimeLink.swift @ 1b8260d
package com.yehsung.aingcheck.core.net.realtime

import com.yehsung.aingcheck.core.net.JWTClaims
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.math.pow

/** Swift `RealtimeState`(덤프 모양을 위해 갈래·칸 이름이 Swift 그대로다 — contract/README §2-3). */
sealed interface RealtimeState {
    data class Idle(val reason: IdleReason) : RealtimeState
    data class Connecting(val attempt: Long, val since: SwiftDate) : RealtimeState
    data class Subscribed(val since: SwiftDate, val lastHeardAt: SwiftDate) : RealtimeState
    data class Reconnecting(val backoff: Backoff) : RealtimeState
    /** Swift `case failed(Backoff, RealtimeFailure)` — 이름표 없는 둘 → v0·v1. */
    data class Failed(val v0: Backoff, val v1: RealtimeFailure) : RealtimeState

    val isSubscribed: Boolean get() = this is Subscribed
}

/** Swift `RealtimeState.IdleReason`. */
enum class IdleReason { signedOut, suspended, disabled }

/** Swift `RealtimeFailure`. */
enum class RealtimeFailure { unauthorized, topicDenied, exhausted }

/** Swift `Backoff`. */
data class Backoff(val attempt: Long, val retryAt: SwiftDate, val failingSince: SwiftDate)

/**
 * Swift `RealtimeLinkConstants`. INV-RealtimeLink-2dc4a615 이식: `notWorking`(근무 중에만 붙는다)은 v0.3.30 에 지웠다 —
 * 메시지·오목 신청의 근무 조건을 서버가 걷어 냈으므로 소켓은 로그인만 기준이다(IdleReason 에 근무 갈래가 없다).
 */
object RealtimeLinkConstants {
    /** 실패로 굳기까지(초) — reconnecting 이 이만큼 이어지면 failed(.exhausted). */
    const val failedAfterSeconds: Double = 45.0
    /** 실시간 하트비트 25초(근무 하트비트 30초와 이름도 값도 다르다 — C§4 #18). */
    const val heartbeatIntervalSeconds: Double = 25.0
    const val heartbeatMissesBeforeDead: Long = 2

    fun pokeChannel(userID: String): String = "poke:$userID"

    const val gomokuBroadcastEvent = "gomoku"
    const val messageReadBroadcastEvent = "message_read"
    const val chessBroadcastEvent = "chess"
    const val tetrisBroadcastEvent = "tetris"

    /**
     * 아잉 큐브 신호(원본 RealtimeLink.swift `rummyBroadcastEvent` @ 1a5eeca6 · 서버 `rummy__ring`). 이 이름이 없으면 큐브 초인종(작업 판은 끌기마다 울린다)이
     * '모르는 이름' 갈래로 떨어져 **울릴 때마다 메시지 조회가 한 번씩 더** 나간다. 판을 잇기 전까지 러너는 이 가지를 비워 둔다.
     */
    const val rummyBroadcastEvent = "rummy"

    /**
     * 아잉 뒤집기(1:1 리버시 — 내부 이름 reversi) 신호(원본 RealtimeLink.swift `reversiBroadcastEvent` @ 12624739 · 서버 `reversi__ring`). 와이어 상수
     * `ReversiWire.broadcastEvent` 와 **문자 그대로 같다**. 이 이름이 없으면 초인종(신청·수락·거절·취소·착수·기권·정산)이 '모르는 이름' 갈래로 떨어져
     * **수마다 메시지 조회가 한 번씩 더** 나가고 소켓은 판 상태를 한 번도 당기지 않는다.
     */
    const val reversiBroadcastEvent = "reversi"

    /**
     * 확성기 배너 신호(2026-10-30 — 원본 RealtimeLink.swift `megaphoneBroadcastEvent` @ a6791165). 서버 `send_megaphone` 이 받는 사람마다
     * `poke_ring` 다음에 보내는 `realtime.send({v:1, m:<megaphone_id>}, 'megaphone', poke_topic(…), true)` 와 **문자 그대로 같다**.
     * payload 는 믿지 않고 "배너 목록(`megaphone_inbox`)을 다시 받아라"로만 쓴다. **take_pokes 로 보내지 않는다** — 확성기 줄의 소비는
     * 같은 묶음의 `ring` 이 맡는다.
     */
    const val megaphoneBroadcastEvent = "megaphone"

    /**
     * 1:1 길건너 · 1:1 알까기 · 아잉 마작 신호(원본 RealtimeLink.swift @ 928d5562 — 폰 1.0.18 · Android 판 8). 서버 `crossy_duel__ring` ·
     * `alkkagi` · 마작 판 파일의 `realtime.send(…, '<이름>', poke_topic(…), true)` 와 **문자 그대로 같다**. 이 이름이 없으면 초인종이
     * '모르는 이름' 갈래(drain)로 떨어져 울릴 때마다 메시지 조회가 한 번 더 나가고 판 상태는 한 번도 당기지 않는다.
     */
    const val crossyDuelBroadcastEvent = "crossy_duel"
    const val alkkagiBroadcastEvent = "alkkagi"
    const val mahjongBroadcastEvent = "mahjong"

    /** 아잉 윷놀이 신호(서버 초안 `yut__ring` 의 `realtime.send(…, 'yut', poke_topic(…), true)` 와 문자 그대로 같다 — 맥 `YutWire.broadcastEvent`). */
    const val yutBroadcastEvent = "yut"

    /** 아잉 줄다리기 신호(서버 초안 `tug__ring` 의 `realtime.send(…, 'tug', poke_topic(…), true)` 와 문자 그대로 같다 — 맥 `TugWire.broadcastEvent`). */
    const val tugBroadcastEvent = "tug"

    /**
     * 아잉 언덕 드라이브 1:1 신호(2026-12-06 — 계약 CONTRACT-hill-duel.md §8). 서버 `hill_duel__ring` 의
     * `realtime.send({v:1,m:<판 id>,s:0}, 'hill_duel', poke_topic(…), true)` 와 **문자 그대로 같다**. 본문은 믿지 않고 "판 · 로비를 다시 읽어라"로만 쓴다.
     */
    const val hillDuelBroadcastEvent = "hill_duel"

    /**
     * 아잉 박치기 축구 1:1 초인종(2026-12-08 — 계약 CONTRACT-bump-soccer.md §8). 내 찌르기 채널의 broadcast 이벤트 `bump_soccer` ·
     * 내용 `{v:1, m:<판 uuid>, s:0}`. 본문은 믿지 않고 "판 · 로비를 다시 읽어라"로만 쓴다.
     */
    const val bumpSoccerBroadcastEvent = "bump_soccer"

    /** 아잉 탱크 1:1 초인종(12-18 — 탱크 계약 · 축구와 같은 꼴 `{v:1, m:<판 uuid>, s:0}`). 본문은 믿지 않고 "판 · 로비를 다시 읽어라"로만 쓴다. */
    const val tankDuelBroadcastEvent = "tank_duel"

    /**
     * 〔판 10〕 그룹 개편 신호 셋(계약 server-contract.md §5-1 · checkcore-group-layer.md §3-6). 새 채널 없이 개인 채널 `poke:<uid>` 에 더해진 이름이다.
     * 본문(`{v:1, team_id, message_id, at}` · `{v:1, team_id, change, user_id?}` · `{v:1, mode, gate}`)은 지금처럼 **버리고 이름만** 본다 —
     * 받는 쪽이 서버를 다시 읽는다. 이 이름들이 없으면 '모르는 이름'(drain)으로 떨어져 울릴 때마다 메시지 조회가 한 번 더 나간다.
     */
    const val teamChatBroadcastEvent = "team_chat"
    const val teamBroadcastEvent = "team"
    const val appConfigBroadcastEvent = "app_config"

    /**
     * 〔판 13 · 반응 · 가리기 REACTIONS-HIDE-contract §2-4 · §3-3〕 그룹 글 반응 · 가림이 바뀜(`{v:1, team_id, message_id, what}`) · 1:1 글 반응이 바뀜
     * (`{v:1, message_id, peer}`). 본문은 지금처럼 버리고 이름만 본다 — 받는 쪽이 보고 있는 방 · 대화의 받아 둔 글을 다시 읽는다. 이 이름들이 없으면
     * '모르는 이름'(drain)으로 떨어져 누를 때마다 메시지 조회가 한 번 더 나간다.
     */
    const val teamChatUpdateBroadcastEvent = "team_chat_update"
    const val messageReactionBroadcastEvent = "message_reaction"

    /** 〔판 16 다음 · A06 계약 §4〕 1:1 글이 바뀜(`{v:1, message_id, peer, what:"unsent"}`) — 이름만 본다. 열린 대화 · 목록을 다시 읽는다. */
    const val messageUpdateBroadcastEvent = "message_update"

    /** 〔판 16 다음 · A11 계약〕 서버 예약이 내 집중을 바꿈(`{v:1, focus_mode, by:"schedule", until}`) — 이름만 본다. 집중 · 예약을 다시 읽는다. */
    const val focusUpdateBroadcastEvent = "focus_update"
}

/** Swift `RealtimeTransportEvent`. */
sealed interface RealtimeTransportEvent {
    data object Opened : RealtimeTransportEvent
    data object Joined : RealtimeTransportEvent
    data class JoinRejected(val rejection: RealtimeJoinRejection) : RealtimeTransportEvent
    data class Broadcast(val event: String) : RealtimeTransportEvent
    data object HeartbeatAck : RealtimeTransportEvent
    data object HeartbeatTimedOut : RealtimeTransportEvent
    data class Closed(val code: Long?) : RealtimeTransportEvent
}

/** Swift `RealtimeJoinRejection`. */
sealed interface RealtimeJoinRejection {
    data object ExpiredToken : RealtimeJoinRejection
    data object Unauthorized : RealtimeJoinRejection
    data class Unknown(val reason: String) : RealtimeJoinRejection
}

/** Swift `RealtimeEvent`(링에 들어오는 사건). */
sealed interface RealtimeEvent {
    data class SignedIn(val accessToken: String) : RealtimeEvent
    data object SignedOut : RealtimeEvent
    data object WillSleep : RealtimeEvent
    data object DidWake : RealtimeEvent
    data class Transport(val event: RealtimeTransportEvent) : RealtimeEvent
    data object BackoffElapsed : RealtimeEvent
    data object Tick : RealtimeEvent
    data class TokenRefreshed(val accessToken: String) : RealtimeEvent
    data class TokenRefreshFailed(val fatal: Boolean) : RealtimeEvent
    data object UserRequestedRetry : RealtimeEvent
}

/** Swift `RealtimeEffect`(링이 내는 할 일). `drain` 은 모르는 방송 — 맥은 take_pokes, 폰은 메시지 활동 조회(C§4 #15, 처리는 플랫폼). */
sealed interface RealtimeEffect {
    data class Connect(val accessToken: String) : RealtimeEffect
    data object Disconnect : RealtimeEffect
    data class ScheduleRetry(val at: SwiftDate) : RealtimeEffect
    data object CancelRetry : RealtimeEffect
    data object CatchUp : RealtimeEffect
    data object Drain : RealtimeEffect
    data object GomokuSignal : RealtimeEffect
    data object ChessSignal : RealtimeEffect
    data object TetrisSignal : RealtimeEffect

    /** 아잉 큐브 신호('rummy')를 받았다 → 아잉 큐브 상태 재조회 1회. **take_pokes 가 아니다.** */
    data object RummySignal : RealtimeEffect

    /** 아잉 뒤집기 신호('reversi')를 받았다 → 아잉 뒤집기 상태 재조회 1회(직렬화는 스토어 `handleSignal` 이 한다). **take_pokes 가 아니다.** */
    data object ReversiSignal : RealtimeEffect

    /** 1:1 길건너 · 1:1 알까기 · 아잉 마작 신호(판 8). 스토어 `handleSignal` 이 직렬화한다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object CrossyDuelSignal : RealtimeEffect
    data object AlkkagiSignal : RealtimeEffect
    data object MahjongSignal : RealtimeEffect

    /** 아잉 윷놀이 신호('yut'). 스토어 `handleSignal` 이 직렬화한다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object YutSignal : RealtimeEffect

    /** 아잉 줄다리기 신호('tug'). 스토어 `handleSignal` 이 직렬화한다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object TugSignal : RealtimeEffect

    /** 아잉 언덕 드라이브 1:1 신호('hill_duel'). 스토어 `handleSignal` 이 직렬화한다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object HillDuelSignal : RealtimeEffect
    /** 아잉 박치기 축구 1:1 초인종('bump_soccer'). 스토어 `handleSignal` 이 받는다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object BumpSoccerSignal : RealtimeEffect
    /** 아잉 탱크 1:1 초인종('tank_duel'). 스토어 `handleSignal` 이 받는다. **take_pokes 가 아니다.** 받을 스토어가 없으면 빈 가지. */
    data object TankDuelSignal : RealtimeEffect
    data object MessageReadSignal : RealtimeEffect

    /** 확성기 신호('megaphone')를 받았다 → 배너 목록 재조회 1회(겹치면 배너 스토어 refresh 가 하나로 모은다). **take_pokes 가 아니다.** */
    data object MegaphoneSignal : RealtimeEffect

    /** 〔판 10〕 그룹 대화방 새 글('team_chat') → 열린 방이면 `team_chat_page`, 아니면 `team_chat_unread`(받는 스토어는 WP-12). **take_pokes 가 아니다.** */
    data object TeamChatSignal : RealtimeEffect

    /** 〔판 10〕 그룹 변화('team' — 들어옴 · 나감 · 역할 · 요청 · 해산 · 설정) → `team_mine`(+ 보고 있는 현황) 다시 읽기(WP-03). */
    data object TeamSignal : RealtimeEffect

    /** 〔판 13〕 그룹 글 반응 · 가림('team_chat_update') → 열린 방의 받아 둔 글 `team_chat_items` + 안 읽은 수. **take_pokes 가 아니다.** */
    data object TeamChatUpdateSignal : RealtimeEffect

    /** 〔판 13〕 1:1 글 반응('message_reaction') → 열린 대화의 받아 둔 글 `message_reactions`. **take_pokes 도 메시지 조회도 아니다.** */
    data object MessageReactionSignal : RealtimeEffect

    /** 〔판 16 다음 · A06〕 1:1 글 지움('message_update') → 열린 대화 · 목록 다시 읽기. **take_pokes 가 아니다.** */
    data object MessageUpdateSignal : RealtimeEffect

    /** 〔판 16 다음 · A11〕 서버 예약이 내 집중을 바꿈('focus_update') → 집중 · 예약 다시 읽기. **take_pokes 도 메시지 조회도 아니다.** */
    data object FocusUpdateSignal : RealtimeEffect

    /** 〔판 10〕 운영자 방송('app_config' — 켜는 날 · 되돌리는 날) → `client_release` + `app_bootstrap` 다시 묻기(세션 재확인). */
    data object AppConfigSignal : RealtimeEffect
    data class PushAccessToken(val token: String) : RealtimeEffect
    data class ScheduleTokenRefresh(val at: SwiftDate) : RealtimeEffect
    data class RefreshToken(val force: Boolean) : RealtimeEffect
    data object SendHeartbeat : RealtimeEffect
}

/** Swift `BackoffPolicy` — 지수 백오프(1 · 2 · 4 … 30초 상한, 하한 0.25초) + 지터 함수. */
data class BackoffPolicy(
    val base: Double = 1.0,
    val factor: Double = 2.0,
    val cap: Double = 30.0,
    val floor: Double = 0.25,
) {
    /** 정수 지수의 거듭제곱 — 기본(2.0)은 두 언어 모두 정확한 2의 거듭제곱이다(Java Math.pow 명세: 정수 인자 · 표현 가능하면 정확). */
    fun delay(attempt: Long, jitter: (Double) -> Double): Double {
        val ceiling = minOf(cap, base * factor.pow(maxOf(0L, attempt - 1).toDouble()))
        return maxOf(floor, jitter(ceiling))
    }

    companion object {
        val default = BackoffPolicy()
    }
}

/**
 * Swift `RealtimeLink` — 소켓 수명 순수 상태기계(시계·지터 주입). 골든: `contract/golden/realtime/link-walk.json`(10,000걸음, G4).
 * 값 타입이라 [apply] 가 자기를 바꾼다(Swift `mutating`).
 */
class RealtimeLink(transportAvailable: Boolean = false) {
    var state: RealtimeState = if (transportAvailable) RealtimeState.Idle(IdleReason.signedOut) else RealtimeState.Idle(IdleReason.disabled)
        private set
    var policy: BackoffPolicy = BackoffPolicy.default
    var accessToken: String? = null
        private set
    var failingSince: SwiftDate? = null
        private set
    var forcedRefreshUsedThisAttempt: Boolean = false
        private set
    var lastHeartbeatSentAt: SwiftDate? = null
        private set

    val retryAt: SwiftDate?
        get() = when (val s = state) {
            is RealtimeState.Reconnecting -> s.backoff.retryAt
            is RealtimeState.Failed -> s.v0.retryAt
            else -> null
        }

    val isFailed: Boolean get() = state is RealtimeState.Failed
    val isDisabled: Boolean get() = state == RealtimeState.Idle(IdleReason.disabled)

    companion object {
        const val tokenRefreshLeadSeconds: Double = 300.0
        const val tokenRefreshMinDelaySeconds: Double = 30.0
        const val tokenRefreshFallbackSeconds: Double = 3000.0
        const val joinTimeoutSeconds: Double = 15.0

        /** 만료 5분 전(최소 30초 뒤). exp 를 모르면 50분 폴백 — 모름을 만료로 읽지 않는다(C§4 #5). */
        fun tokenRefreshDate(accessToken: String, now: SwiftDate): SwiftDate {
            val expiry = JWTClaims.expiry(accessToken) ?: return now.addingTimeInterval(tokenRefreshFallbackSeconds)
            return maxOf(now.addingTimeInterval(tokenRefreshMinDelaySeconds), expiry.addingTimeInterval(-tokenRefreshLeadSeconds))
        }
    }

    fun apply(event: RealtimeEvent, now: SwiftDate, jitter: (Double) -> Double): List<RealtimeEffect> {
        if (state == RealtimeState.Idle(IdleReason.disabled)) {
            if (event is RealtimeEvent.SignedIn) accessToken = event.accessToken
            if (event is RealtimeEvent.SignedOut) accessToken = null
            return emptyList()
        }
        return when (event) {
            is RealtimeEvent.SignedIn -> {
                accessToken = event.accessToken
                beginConnecting(1, now, resetFailure = true)
            }
            RealtimeEvent.SignedOut -> {
                accessToken = null
                failingSince = null
                state = RealtimeState.Idle(IdleReason.signedOut)
                listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
            }
            RealtimeEvent.WillSleep -> {
                if (state == RealtimeState.Idle(IdleReason.signedOut)) return emptyList()
                failingSince = null
                state = RealtimeState.Idle(IdleReason.suspended)
                listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
            }
            RealtimeEvent.DidWake -> when (val s = state) {
                RealtimeState.Idle(IdleReason.suspended) -> {
                    if (accessToken == null) {
                        state = RealtimeState.Idle(IdleReason.signedOut)
                        listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
                    } else {
                        beginConnecting(1, now, resetFailure = true)
                    }
                }
                is RealtimeState.Reconnecting -> {
                    state = RealtimeState.Reconnecting(s.backoff.copy(retryAt = now))
                    listOf(RealtimeEffect.ScheduleRetry(now))
                }
                is RealtimeState.Failed -> {
                    state = RealtimeState.Failed(s.v0.copy(retryAt = now), s.v1)
                    listOf(RealtimeEffect.ScheduleRetry(now))
                }
                else -> emptyList()
            }
            is RealtimeEvent.Transport -> applyTransport(event.event, now, jitter)
            RealtimeEvent.UserRequestedRetry -> when (val s = state) {
                RealtimeState.Idle(IdleReason.suspended) -> {
                    if (accessToken == null) {
                        state = RealtimeState.Idle(IdleReason.signedOut)
                        listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
                    } else {
                        beginConnecting(1, now, resetFailure = true)
                    }
                }
                is RealtimeState.Reconnecting -> {
                    state = RealtimeState.Reconnecting(s.backoff.copy(retryAt = now))
                    listOf(RealtimeEffect.ScheduleRetry(now))
                }
                is RealtimeState.Failed -> {
                    state = RealtimeState.Failed(s.v0.copy(retryAt = now), s.v1)
                    listOf(RealtimeEffect.ScheduleRetry(now))
                }
                else -> emptyList()
            }
            RealtimeEvent.BackoffElapsed -> {
                val b = when (val s = state) {
                    is RealtimeState.Reconnecting -> s.backoff
                    is RealtimeState.Failed -> s.v0
                    else -> return emptyList()
                }
                if (accessToken == null) {
                    state = RealtimeState.Idle(IdleReason.signedOut)
                    listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
                } else {
                    beginConnecting(b.attempt, now, resetFailure = false)
                }
            }
            RealtimeEvent.Tick -> applyTick(now, jitter)
            is RealtimeEvent.TokenRefreshed -> {
                accessToken = event.accessToken
                val refreshAt = tokenRefreshDate(event.accessToken, now)
                when (val s = state) {
                    is RealtimeState.Subscribed ->
                        listOf(RealtimeEffect.PushAccessToken(event.accessToken), RealtimeEffect.ScheduleTokenRefresh(refreshAt))
                    is RealtimeState.Connecting -> {
                        state = RealtimeState.Connecting(s.attempt, now)
                        forcedRefreshUsedThisAttempt = false
                        listOf(RealtimeEffect.Disconnect, RealtimeEffect.Connect(event.accessToken), RealtimeEffect.ScheduleTokenRefresh(refreshAt))
                    }
                    is RealtimeState.Reconnecting -> {
                        state = RealtimeState.Reconnecting(s.backoff.copy(retryAt = now))
                        listOf(RealtimeEffect.ScheduleRetry(now), RealtimeEffect.ScheduleTokenRefresh(refreshAt))
                    }
                    is RealtimeState.Failed -> {
                        state = RealtimeState.Failed(s.v0.copy(retryAt = now), s.v1)
                        listOf(RealtimeEffect.ScheduleRetry(now), RealtimeEffect.ScheduleTokenRefresh(refreshAt))
                    }
                    is RealtimeState.Idle -> emptyList()
                }
            }
            is RealtimeEvent.TokenRefreshFailed -> {
                if (!event.fatal) return emptyList()
                accessToken = null
                failingSince = null
                state = RealtimeState.Idle(IdleReason.signedOut)
                listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
            }
        }
    }

    private fun applyTransport(event: RealtimeTransportEvent, now: SwiftDate, jitter: (Double) -> Double): List<RealtimeEffect> =
        when (event) {
            RealtimeTransportEvent.Opened -> emptyList()
            RealtimeTransportEvent.Joined -> {
                if (state !is RealtimeState.Connecting) return emptyList()
                failingSince = null
                forcedRefreshUsedThisAttempt = false
                lastHeartbeatSentAt = null
                state = RealtimeState.Subscribed(now, now)
                listOf(RealtimeEffect.CatchUp)
            }
            is RealtimeTransportEvent.JoinRejected -> {
                val attempt = (state as? RealtimeState.Connecting)?.attempt ?: return emptyList()
                when (event.rejection) {
                    RealtimeJoinRejection.ExpiredToken -> {
                        if (!forcedRefreshUsedThisAttempt) {
                            forcedRefreshUsedThisAttempt = true
                            listOf(RealtimeEffect.RefreshToken(force = true))
                        } else {
                            promote(RealtimeFailure.unauthorized, attempt, now, jitter)
                        }
                    }
                    RealtimeJoinRejection.Unauthorized -> promote(RealtimeFailure.topicDenied, attempt, now, jitter, forcedDelay = policy.cap)
                    is RealtimeJoinRejection.Unknown -> dropToReconnecting(attempt, now, jitter)
                }
            }
            is RealtimeTransportEvent.Broadcast -> {
                val s = state as? RealtimeState.Subscribed ?: return emptyList()
                state = RealtimeState.Subscribed(s.since, now)
                when (event.event) {
                    RealtimeLinkConstants.messageReadBroadcastEvent -> listOf(RealtimeEffect.MessageReadSignal)
                    // 확성기(2026-10-30)는 테트리스 가지 앞에 선다(Swift 와 같은 순서). 이 줄이 없으면 아래 기본값으로 떨어져 배너는 안 뜨고
                    // 메시지 조회만 한 번 더 나간다.
                    RealtimeLinkConstants.megaphoneBroadcastEvent -> listOf(RealtimeEffect.MegaphoneSignal)
                    // 〔판 10〕 그룹 개편 신호 셋은 확성기 줄 바로 뒤, 알까기 줄 앞(checkcore-group-layer.md §3-6 — Swift 와 같은 자리).
                    RealtimeLinkConstants.teamChatBroadcastEvent -> listOf(RealtimeEffect.TeamChatSignal)
                    RealtimeLinkConstants.teamChatUpdateBroadcastEvent -> listOf(RealtimeEffect.TeamChatUpdateSignal)
                    RealtimeLinkConstants.messageReactionBroadcastEvent -> listOf(RealtimeEffect.MessageReactionSignal)
                    RealtimeLinkConstants.messageUpdateBroadcastEvent -> listOf(RealtimeEffect.MessageUpdateSignal)
                    RealtimeLinkConstants.focusUpdateBroadcastEvent -> listOf(RealtimeEffect.FocusUpdateSignal)
                    RealtimeLinkConstants.teamBroadcastEvent -> listOf(RealtimeEffect.TeamSignal)
                    RealtimeLinkConstants.appConfigBroadcastEvent -> listOf(RealtimeEffect.AppConfigSignal)
                    // 알까기 · 1:1 길건너 · 마작은 뒤집기 줄 **앞**에 선다(Swift 1.0.18 과 같은 순서).
                    RealtimeLinkConstants.alkkagiBroadcastEvent -> listOf(RealtimeEffect.AlkkagiSignal)
                    RealtimeLinkConstants.crossyDuelBroadcastEvent -> listOf(RealtimeEffect.CrossyDuelSignal)
                    RealtimeLinkConstants.hillDuelBroadcastEvent -> listOf(RealtimeEffect.HillDuelSignal)
                    RealtimeLinkConstants.mahjongBroadcastEvent -> listOf(RealtimeEffect.MahjongSignal)
                    RealtimeLinkConstants.yutBroadcastEvent -> listOf(RealtimeEffect.YutSignal)
                    RealtimeLinkConstants.tugBroadcastEvent -> listOf(RealtimeEffect.TugSignal)
                    RealtimeLinkConstants.bumpSoccerBroadcastEvent -> listOf(RealtimeEffect.BumpSoccerSignal)
                    RealtimeLinkConstants.tankDuelBroadcastEvent -> listOf(RealtimeEffect.TankDuelSignal)
                    // 아잉 뒤집기는 큐브 줄 **앞**에 선다(Swift 와 같은 순서). 이 줄이 없으면 수마다 아래 기본값으로 떨어진다.
                    RealtimeLinkConstants.reversiBroadcastEvent -> listOf(RealtimeEffect.ReversiSignal)
                    RealtimeLinkConstants.rummyBroadcastEvent -> listOf(RealtimeEffect.RummySignal)
                    RealtimeLinkConstants.tetrisBroadcastEvent -> listOf(RealtimeEffect.TetrisSignal)
                    RealtimeLinkConstants.gomokuBroadcastEvent -> listOf(RealtimeEffect.GomokuSignal)
                    RealtimeLinkConstants.chessBroadcastEvent -> listOf(RealtimeEffect.ChessSignal)
                    else -> listOf(RealtimeEffect.Drain)
                }
            }
            RealtimeTransportEvent.HeartbeatAck -> {
                val s = state as? RealtimeState.Subscribed ?: return emptyList()
                state = RealtimeState.Subscribed(s.since, now)
                emptyList()
            }
            RealtimeTransportEvent.HeartbeatTimedOut, is RealtimeTransportEvent.Closed -> when (val s = state) {
                is RealtimeState.Connecting -> dropToReconnecting(s.attempt, now, jitter)
                is RealtimeState.Subscribed -> dropToReconnecting(0, now, jitter)
                else -> emptyList()
            }
        }

    /**
     * INV-RealtimeLink-e07f7abd 이식: 좀비 소켓(Wi-Fi 이탈·VPN 전환의 half-open TCP)은 닫힘 사건이 영영 안 온다 —
     * 하트비트 두 번(50초) 동안 아무 소리도 없으면 스스로 끊고 다시 붙는다(틱이 잰다).
     * INV-RealtimeLink-7987373f 이식: `workEnded`(근무가 끝나면 소켓을 내린다)는 지웠다 — 소켓 기준은 로그인뿐.
     */
    private fun applyTick(now: SwiftDate, jitter: (Double) -> Double): List<RealtimeEffect> = when (val s = state) {
        is RealtimeState.Subscribed -> {
            val silence = now.timeIntervalSince(s.lastHeardAt)
            if (silence > RealtimeLinkConstants.heartbeatIntervalSeconds * RealtimeLinkConstants.heartbeatMissesBeforeDead.toDouble()) {
                listOf<RealtimeEffect>(RealtimeEffect.Disconnect) + dropToReconnecting(0, now, jitter)
            } else {
                val sentAgo = lastHeartbeatSentAt?.let { now.timeIntervalSince(it) } ?: Double.MAX_VALUE
                if (sentAgo >= RealtimeLinkConstants.heartbeatIntervalSeconds) {
                    lastHeartbeatSentAt = now
                    state = RealtimeState.Subscribed(s.since, s.lastHeardAt)
                    listOf(RealtimeEffect.SendHeartbeat)
                } else {
                    emptyList()
                }
            }
        }
        is RealtimeState.Connecting -> {
            if (!(now.timeIntervalSince(s.since) > joinTimeoutSeconds)) emptyList()
            else listOf<RealtimeEffect>(RealtimeEffect.Disconnect) + dropToReconnecting(s.attempt, now, jitter)
        }
        is RealtimeState.Reconnecting -> {
            if (now.timeIntervalSince(s.backoff.failingSince) > RealtimeLinkConstants.failedAfterSeconds) {
                state = RealtimeState.Failed(s.backoff, RealtimeFailure.exhausted)
            }
            emptyList()
        }
        else -> emptyList()
    }

    private fun beginConnecting(attempt: Long, now: SwiftDate, resetFailure: Boolean): List<RealtimeEffect> {
        val token = accessToken
        if (token == null) {
            state = RealtimeState.Idle(IdleReason.signedOut)
            return listOf(RealtimeEffect.Disconnect, RealtimeEffect.CancelRetry)
        }
        if (resetFailure) failingSince = null
        forcedRefreshUsedThisAttempt = false
        lastHeartbeatSentAt = null
        state = RealtimeState.Connecting(maxOf(1L, attempt), now)
        return listOf(RealtimeEffect.Connect(token), RealtimeEffect.ScheduleTokenRefresh(tokenRefreshDate(token, now)))
    }

    private fun dropToReconnecting(failedAttempt: Long, now: SwiftDate, jitter: (Double) -> Double): List<RealtimeEffect> {
        val start = failingSince ?: now
        failingSince = start
        val delay = policy.delay(maxOf(1L, failedAttempt), jitter)
        val retryAt = now.addingTimeInterval(delay)
        state = RealtimeState.Reconnecting(Backoff(maxOf(1L, failedAttempt + 1), retryAt, start))
        return listOf(RealtimeEffect.ScheduleRetry(retryAt))
    }

    private fun promote(
        reason: RealtimeFailure,
        failedAttempt: Long,
        now: SwiftDate,
        jitter: (Double) -> Double,
        forcedDelay: Double? = null,
    ): List<RealtimeEffect> {
        val start = failingSince ?: now
        failingSince = start
        val delay = forcedDelay ?: policy.delay(maxOf(1L, failedAttempt), jitter)
        val retryAt = now.addingTimeInterval(delay)
        state = RealtimeState.Failed(Backoff(maxOf(1L, failedAttempt + 1), retryAt, start), reason)
        return listOf(RealtimeEffect.ScheduleRetry(retryAt))
    }
}
