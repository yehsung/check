// 원본: Sources/CheckCore/BumpSoccerDuelStore.swift @ 4cec2889(ios-soccer-1206) + 맥 5dbb33d8(scoreUnknown 넓힘) — Android
//
// 아잉 박치기 축구 1:1 스토어(서버 이름 bump_soccer — 계약 CONTRACT-bump-soccer.md · NET.md · RULES.md).
// 1:1 언덕 Kotlin 스토어(HillDuelStore — xplat/c-hilldrive)의 틀 그대로 — 다섯 규칙 · 문 · 신청 줄 · 초인종 · 멎은 보고 3초 · 문 닫히면 신청
// 표면 숨김 · 다른 기기 판 조회. 판 구동만 다르다: 유령 경주 대신 **되감기 입력 채널**(BumpSoccerDuelSession + [LockstepChannel]).
//
//  ① 서버 권위 — 승패 · 루비 · 판 규칙 값(씨앗 · 자리 · 규칙 · D/De/W/Hz)은 서버 state 만. 엔진 · 세션은 그 값으로 만든다(계약 §2).
//  ② 판 시계는 단조 시계([uptime]). 서버 `start_at_ms` 를 처음 안 순간 [LockstepStartClock] 으로 한 번 굳힌다(걸음 0 = start_at).
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 끝난 판의 진행 중 응답은 버린다([applyState]).
//  ④ 판 밖 폴링은 화면이 보이고 안 가려졌을 때만(로비 20초 · 보낸 신청 3초). 판 중 조회는 판 루프가 한다.
//  ⑤ 창 밖 표면(게임 탭 점 · 알림 · 배너)은 [visibleInvites] 하나만 읽는다. 문이 닫히면 비어 있다.
//  ⑥ 문(능력 협상) — 서버 `bump_soccer_android_min_build()` ≤ 이 앱 versionCode 일 때만 [doorOpen].
//  ⑦ 문구는 [BumpSoccerDuelText] 한 곳. 그룹 게임 막기는 [gameBlockHook](판 14 공용 문 — 거절 글을 내 그룹 이름으로 바꾸고 막힘을 다시 읽는다).
//
// Kotlin 이식(언덕 · 줄다리기 Kotlin 스토어와 같다): Swift `@MainActor` = [scope] 한 곳 · `Task {}` = [scope] launch · `@Observable` = mutableStateOf ·
// `weak var host` = 강한 참조(세대로 늦은 응답을 버린다). 세션(LockstepSession)은 클래스라 맥의 `var current = session; …; session = current` 가 필요 없다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.stores.games.resolveNotice
import com.yehsung.aingcheck.core.foundation.platform.LogLevel
import com.yehsung.aingcheck.core.foundation.platform.Logger
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.net.bumpSoccerCancel
import com.yehsung.aingcheck.core.net.bumpSoccerChallenge
import com.yehsung.aingcheck.core.net.bumpSoccerLobby
import com.yehsung.aingcheck.core.net.bumpSoccerMinBuild
import com.yehsung.aingcheck.core.net.bumpSoccerRanking
import com.yehsung.aingcheck.core.net.bumpSoccerResign
import com.yehsung.aingcheck.core.net.bumpSoccerRespond
import com.yehsung.aingcheck.core.net.bumpSoccerState
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelSession
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstep
import com.yehsung.aingcheck.core.rules.lockstep.LockstepStartClock
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWaitLevel
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInputLatch
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannel
import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelNet
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRTClose
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelReportKind
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRules
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelSlowLink
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelState
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelUserRow
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelWire
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.abs
import kotlin.time.TimeSource

/** 화면 단계. */
enum class BumpSoccerDuelScreen {
    lobby,

    /** 수락 뒤 · 핑 · 준비 기다림(시작 시각 없음). */
    waiting,

    /** 느린 연결 카드(둘 다 [계속]이어야 시작). */
    slowLink,
    countdown,
    playing,
    finished,
}

/** 판 시작 주의(화면이 안 보이거나 가려졌을 때만 — 규칙 1). */
sealed interface BumpSoccerDuelAttention {
    data class MatchStarted(val matchID: String, val opponentName: String) : BumpSoccerDuelAttention
}

/** 서버 판 하나(굵은 값 — 프레임마다 안 바뀐다). id 는 소문자. */
data class BumpSoccerDuelMatch(
    val id: String,
    val stake: Long = 0,
    val opponentID: String = "",
    val opponentName: String = BumpSoccerDuelText.someone,
    val opponentCharacter: String? = null,
    val opponentAvatarURL: String? = null,
    /** 상대 기기(`mac` · `ios` · `android` · `windows`). 상대 카드의 기기 글자(RULES §2.9). 모르면 null. */
    val opponentPlatform: String? = null,
    val seed: Long? = null,
    val seat: BumpSoccerSeat? = null,
    val rules: BumpSoccerDuelRules? = null,
    val net: BumpSoccerDuelNet? = null,
    val versionsMatchApp: Boolean = true,
    val startAtServerMs: Double? = null,
    val readyDeadlineServerMs: Double? = null,
    val capAtServerMs: Double? = null,
    val meReady: Boolean = false,
    val opponentReady: Boolean = false,
    val mySeq: Long = 0,
    val slowLink: BumpSoccerDuelSlowLink? = null,
    val slowLinkOK: Boolean = false,
    val myAwayLeftMs: Long? = null,
    val opponentAwayLeftMs: Long? = null,
    /** 서버 남은 자리 비움이 앞 답보다 줄었다 = 지금 열린 틈이 서버에서 세어지는 중(가림막 N 을 답 사이에도 줄인다). */
    val myAwayAccruing: Boolean = false,
    val opponentAwayAccruing: Boolean = false,
    val meFinalSent: Boolean = false,
    val opponentFinalSent: Boolean = false,
    val isFinished: Boolean = false,
    val outcome: BumpSoccerOutcome? = null,
    val endReason: BumpSoccerEndReason? = null,
    val endNote: String? = null,
    /** 서버 확정 점수(L · R). 끝난 판의 정본. */
    val goalsL: Long? = null,
    val goalsR: Long? = null,
    val rubyDelta: Long? = null,
    val otherDevice: Boolean = false,
    /** 입력 채널 토픽(서버가 켰을 때만 · 이 기기 판일 때만). */
    val frameTopic: String? = null,
) {
    /** 하늘(두 기기 같게 — 판 씨앗). */
    val backdrop: BumpSoccerBackdrop get() = BumpSoccerBackdrop.duel(seed ?: 0)
    val heartbeatSeconds: Double get() = (net?.heartbeatMs ?: 3_000L) / 1_000.0
    val reportFloorSeconds: Double get() = (net?.reportFloorMs ?: 250L) / 1_000.0
    val awayBudgetSeconds: Double get() = (net?.awayBudgetMs ?: 15_000L) / 1_000.0

    /** 끝난 판의 내 골 · 상대 골(서버 값, 자리 기준). */
    val myFinalGoals: Long? get() = if (seat == BumpSoccerSeat.right) goalsR else goalsL
    val theirFinalGoals: Long? get() = if (seat == BumpSoccerSeat.right) goalsL else goalsR
    val isVoid: Boolean get() = endReason?.isVoid ?: false

    /** 이 판 규칙(판 행 — 없거나 틀리면 1:1 본판 값). 머리 소개 글 · 끝 사유 숫자가 읽는다. */
    val engineRulesOrDuel: BumpSoccerRules get() = rules?.engineRules ?: BumpSoccerRules.duel
}

/** 확정된 골 하나(골! 연출 — 확정 걸음 뒤에만). */
data class BumpSoccerDuelGoalFlash(
    /** 골 걸음. */
    val tick: Long,
    /** 넣은 자리(화면 기준 — 0 = 나 · 1 = 상대). */
    val screenScorer: Int,
    val own: Boolean,
)

class BumpSoccerDuelStore(
    host: GomokuStoreHost? = null,
    /** 이 스토어의 일이 도는 곳(Swift `@MainActor`). 앱은 메인, 시험은 시험 디스패처. */
    val scope: CoroutineScope,
    /** 벽시계(로비 스로틀 · 서버 시각 환산). */
    var clock: () -> SwiftDate,
    var logger: Logger? = null,
) {
    var host: GomokuStoreHost? = host
        private set

    fun attach(host: GomokuStoreHost) {
        this.host = host
    }

    // MARK: 화면이 읽는 값

    var lobby: BumpSoccerDuelLobbyResponse? by mutableStateOf(null)
        internal set
    var match: BumpSoccerDuelMatch? by mutableStateOf(null)
        internal set
    var ranking: BumpSoccerDuelRankingResponse? by mutableStateOf(null)
        internal set
    /** 〔판 14 · 그룹 게임 잠그기〕 조립이 채우는 막힘 문(서버 거절의 그룹 이름 · 다시 읽기 · 받은 신청 수락 막기). 없으면 판 13 그대로. */
    var gameBlockHook: GameBlockHook? = null

    private var noticeText: String? by mutableStateOf(null)

    /** 안내 한 줄. 〔판 14〕 서버 `game_blocked` 글은 쓰는 순간 내 그룹 이름으로 바뀌고 막힘을 다시 읽는다(언덕 · 다른 게임과 같은 문). */
    var notice: String?
        get() = noticeText
        internal set(value) { noticeText = gameBlockHook.resolveNotice(GameBlockKeys.bumpSoccer, value) }

    /** 〔판 14 · CONTRACT-GGL §4-2〕 수락하다 서버가 `game_blocked` 로 거절한 받은 신청(소문자 id) — 그 카드는 까닭 + [거절]만 그린다. */
    var acceptRefusedIDs: Set<String> by mutableStateOf(emptySet())
    /** 〔판 15 · 게임 스위치〕 수락했다가 서버가 `game_off`(쉬는 중인 게임)로 거절한 신청 — 카드를 감춘다(같은 거절 되풀이 방지). 로그아웃 때 비운다. */
    var switchedOffInviteIDs: Set<String> by mutableStateOf(emptySet())
        internal set
    var isWorking: Boolean by mutableStateOf(false)
        internal set
    var updateRequired: Boolean by mutableStateOf(false)
        internal set
    var serverMissing: Boolean by mutableStateOf(false)
        internal set
    var lobbyLoadFailed: Boolean by mutableStateOf(false)
        internal set
    var isWindowVisible: Boolean by mutableStateOf(false)
        internal set
    var isWindowOccluded: Boolean by mutableStateOf(false)
        internal set
    var connectionTrouble: Boolean by mutableStateOf(false)
        internal set

    /** 문(능력 협상 ⑥). 모르면 거짓. */
    var doorOpen: Boolean by mutableStateOf(false)
        internal set

    /** 서버 시계 − 기기 시계(ms). */
    var serverClockOffsetMs: Double = 0.0
        internal set

    /** 차단해서 걷어낸 사람(소문자 id). */
    var hiddenPeerIDs: Set<String> by mutableStateOf(emptySet())
    var selectedStake: Long by mutableStateOf(0L)

    // 판 화면 굵은 값(바뀔 때만 쓴다 — 캔버스는 [session] 을 프레임마다 읽는다).
    var myGoals: Long by mutableStateOf(0L)
        internal set
    var theirGoals: Long by mutableStateOf(0L)
        internal set
    var goalFlash: BumpSoccerDuelGoalFlash? by mutableStateOf(null)
        internal set

    /** '연장!' 이 확정된 걸음. */
    var goldenTick: Long? by mutableStateOf(null)
        internal set
    var waitLevel: LockstepWaitLevel by mutableStateOf(LockstepWaitLevel.none)
        internal set

    /** 준비에 실은 왕복(ms) — 느린 연결 카드 · 진단. */
    var readyRTTMs: Long? by mutableStateOf(null)
        internal set

    /** 내 최종 보고가 나갔다(결과를 기다리는 중). */
    var finalSent: Boolean by mutableStateOf(false)
        internal set

    /** 결과 단추가 살아났는가(결과가 뜬 뒤 1초). */
    var resultUnlocked: Boolean by mutableStateOf(false)
        internal set

    /** 느린 연결 카드에서 고른 답(서버에 적히기 전까지 — 단추를 다시 못 누르게). */
    var slowAnswer: Boolean? by mutableStateOf(null)
        internal set

    // MARK: 조립 지점이 잇는 것

    var presentWindow: (() -> Unit)? = null
    var dismissWindow: (() -> Unit)? = null
    var onMatchFinished: (() -> Unit)? = null
    var onInviteArrived: ((BumpSoccerDuelInviteRow) -> Unit)? = null
    var onMatchStarted: ((BumpSoccerDuelMatch) -> Unit)? = null
    var onAttention: ((BumpSoccerDuelAttention) -> Unit)? = null

    /** 화면 켜 두기 붙들기 신호(값이 바뀔 때만 — 맥 App Nap 자리). */
    var onHoldingActivityChange: ((Boolean) -> Unit)? = null

    // MARK: 시험 손잡이

    private val monotonic = TimeSource.Monotonic.markNow()
    var uptime: () -> Double = { monotonic.elapsedNow().inWholeNanoseconds / 1e9 }
    var lobbyPollSeconds: Double = 20.0
    var outgoingPollSeconds: Double = 3.0
    var pollStepSeconds: Double = 1.0

    /** 판 루프 박자 — 세션은 프레임 한 번에 최대 4걸음이라 120Hz 걸음을 따라가려면 초당 30번 넘게 불러야 한다. */
    var loopStepSeconds: Double = 1.0 / 120.0
    var doorRecheckSeconds: Double = 600.0
    var frameRetryDelaySeconds: Double = 1.0

    /** 문 RPC 이름(⑥). 기본 안드로이드 문. */
    var doorRPCName: String = BumpSoccerDuelWire.doorRPC

    /** 신청 · 수락 · 준비 보고에 싣는 기기 이름(`p_platform`). */
    var platformName: String = BumpSoccerDuelWire.platform

    /** 이 앱 build(versionCode). 기본은 서비스 머리 `x-aing-client: android/<versionCode>` 에서 읽는다 — 모르면 문은 닫힌다. */
    var appBuild: () -> Long? = { parseClientBuild(this.host?.service?.clientHeader) }

    /** 입력 채널 소켓 문(조립 지점이 [com.yehsung.aingcheck.core.stores.lockstep.SocketLockstepChannel] 을, 시험이 메모리 채널을 끼운다). */
    var makeChannel: () -> LockstepChannel? = { null }

    // MARK: 판 장부(화면이 관찰하지 않는다)

    var session: BumpSoccerDuelSession? = null
        internal set
    var startClock: LockstepStartClock? = null
        internal set
    var latch: BumpSoccerInputLatch = BumpSoccerInputLatch()
        internal set
    var pinger: LockstepPinger? = null
        internal set

    /** 세션이 서기 전에 온 상대 장(시작 직후 상대가 조금 앞선 때) — 세션이 서면 첫 프레임에 넣는다. */
    internal var pendingInbox: MutableList<LockstepWireFrame> = mutableListOf()
    internal var inbox: MutableList<LockstepWireFrame> = mutableListOf()
    var effects: MutableList<BumpSoccerEffect> = mutableListOf()
        internal set
    var heldLeftKeys: MutableSet<Int> = mutableSetOf()
        internal set
    var heldRightKeys: MutableSet<Int> = mutableSetOf()
        internal set
    internal var loopJob: Job? = null
    var reportInFlight: Boolean = false
        internal set
    internal var reportSentUptime: Double? = null
    internal var reportTicket: Int = 0
    internal var reportInFlightKind: BumpSoccerDuelReportKind? = null
    var statePollSentUptime: Double? = null
        internal set
    internal var statePollTicket: Int = 0
    internal var readySent: Boolean = false
    var lastSentSeq: Long = 0
        internal set
    var lastBeatUptime: Double = Double.NEGATIVE_INFINITY
        internal set
    var beatsSent: Int = 0
        internal set
    internal var desyncReported: Boolean = false
    internal var reportFailures: Int = 0
    internal var lastPollUptime: Double = Double.NEGATIVE_INFINITY
    internal val lostStateResigned: MutableSet<String> = mutableSetOf()

    /** 〔판 20〕 판 중에 [나가기]로 떠난 판([leaveMatch]). 다시 둘 수 없다 — 기권이 닿거나 서버가 자리 비움으로 끝낸다. */
    internal val leftMatchIDs: MutableSet<String> = mutableSetOf()
    private var leaveResignInFlight = false
    private var leaveResignJob: Job? = null

    /** 못 간 기권을 다시 보내기까지 쉬는 시간(초 · 모두 1분쯤 — 아이폰 `leftResignDelays` 와 같은 값). 시험이 바꾼다. */
    internal var leftResignDelays: List<Double> = listOf(2.0, 4.0, 8.0, 15.0, 30.0)

    /** 이번 실행에서 **시작 전**으로 본 판. 시작 시각을 늦게 알아도 판 상태를 잃은 것이 아니다(다시 켠 앱만 lost_state). */
    internal val preStartSeen: MutableSet<String> = mutableSetOf()

    /** 이번 실행에서 세션을 세운 판(세션이 사라진 채 다시 오면 판 상태를 잃은 것이다). */
    internal val sessionStartedIDs: MutableSet<String> = mutableSetOf()

    /** 상대가 끝 걸음까지 받았다고 한 때(그 뒤 1초까지만 장을 보낸다). */
    internal var caughtUpUptime: Double? = null

    /** 마지막 입력 채널 닫힘(다음 하트비트에 한 번 싣는다 — `p_rt_close`). */
    var pendingRTClose: BumpSoccerDuelRTClose? = null
        internal set
    internal var channel: LockstepChannel? = null
    var frameTopicOpen: String? = null
        internal set
    var framesJoined: Boolean = false
        internal set
    var frameRetries: Int = 0
        internal set
    var framesGaveUpToken: String? = null
        internal set
    var frameAccessToken: String? = null
        internal set
    private var lastHoldingActivity = false
    var resultShownUptime: Double? = null
        internal set

    /** 마지막으로 서버 `away_left_ms` 를 받은 단조 시각(가림막 N 을 답 사이에 줄이는 기준). */
    var awayLeftUptime: Double? = null
        internal set
    internal var resultUnlockJob: Job? = null
    internal var slowAnswerSent: Boolean = false

    var resetGeneration: Int = 0
        internal set
    private var pollJob: Job? = null
    private var pollToken = 0
    private var signalRunning = false
    private var signalAgain = false
    private var lobbyInFlight = false
    private var lobbyAgain = false
    private var lobbyAgainWantsUsers = false
    private val seenInviteIDs: MutableSet<String> = mutableSetOf()
    private val finishedSeen: MutableSet<String> = mutableSetOf()
    private val startedSeen: MutableSet<String> = mutableSetOf()
    internal val dismissedMatchIDs: MutableSet<String> = mutableSetOf()
    var lastLobbyAt: SwiftDate? = null
        private set
    private var lastOutgoingPollAt: SwiftDate? = null
    private var lastDoorCheckAt: SwiftDate? = null
    private var inviteExpiryJob: Job? = null
    private var hasClockOffset = false

    companion object {
        internal const val TAG = "bump-soccer-duel"

        /** 결과가 뜬 뒤 누름을 버리는 시간(초). */
        const val RESULT_LOCK_SECONDS: Double = 1.0

        /** 판 도중 다시 켜진 앱으로 보는 시작 뒤 여유(초). */
        const val LOST_STATE_GRACE_SECONDS: Double = 5.0

        /** `android/123` → 123(모르면 null). */
        fun parseClientBuild(header: String?): Long? {
            val raw = header?.substringAfter('/', "")?.trim() ?: return null
            return raw.toLongOrNull()?.takeIf { it > 0 }
        }

        fun outcome(result: String?, winner: String?, myID: String?): BumpSoccerOutcome? {
            if (result == null) return null
            if (result == "draw") return BumpSoccerOutcome.draw
            if (winner == null || myID == null) return null
            return if (winner.lowercase() == myID) BumpSoccerOutcome.win else BumpSoccerOutcome.loss
        }

        /** 서버 남은 자리 비움이 줄고 있는가(앞 답보다 작다). */
        fun awayAccruing(new: Long?, old: Long?): Boolean = new != null && old != null && new < old

        /**
         * 세션 없는 진행 판에 시작 시각이 왔을 때(순수 판정):
         *  · 내 최종 보고가 이미 서버에 있음(`me.final_sent`) → **결과만 기다린다**(기권하지 않고 상태 조회 — 판정 전 기권은 이긴 판을 넘긴다).
         *  · 이번 실행에서 시작 전부터 본 판(세션을 세운 적 없음) → 늦게 알아도 **세운다**(카운트다운 중 망이 몇 초 멎은 것뿐).
         *  · 그 밖(다시 켜진 앱 · 이번 실행의 세션을 잃음) → 시작 뒤 여유를 넘었으면 기권(`lost_state`), 아니면 세운다.
         */
        fun lateStart(sinceStartMs: Double, sawPreStart: Boolean, hadSession: Boolean, finalSent: Boolean): LateStart {
            if (finalSent) return LateStart.waitResult
            if (sawPreStart && !hadSession) return LateStart.start
            return if (sinceStartMs > LOST_STATE_GRACE_SECONDS * 1_000) LateStart.resign else LateStart.start
        }
    }

    enum class LateStart { start, waitResult, resign }
    enum class ApplyOutcome { applied, ignored }

    internal fun log(message: String) {
        (logger ?: host?.logger)?.log(LogLevel.INFO, TAG, message, null)
    }

    // MARK: 파생

    val myUserID: String? get() = host?.session?.userID?.lowercase()

    /** 받은 신청(게임 탭 카드 · 점 · 알림이 모두 이것 하나). 지금 내 판 · 차단한 사람은 뺀다. **문이 닫혀 있으면 비어 있다**. */
    val visibleInvites: List<BumpSoccerDuelInviteRow>
        get() {
            if (!doorOpen) return emptyList()
            val current = match?.id?.lowercase()
            return (lobby?.me?.incoming ?: emptyList()).filter { row ->
                if (current != null && row.matchId.lowercase() == current) return@filter false
                if (row.matchId.lowercase() in switchedOffInviteIDs) return@filter false
                !hiddenPeerIDs.contains((row.from?.id ?: "").lowercase())
            }
        }
    val hasIncomingInvite: Boolean get() = visibleInvites.isNotEmpty()
    val outgoing: BumpSoccerDuelInviteRow? get() = lobby?.me?.outgoing
    val visibleUsers: List<BumpSoccerDuelUserRow>
        get() = (lobby?.users ?: emptyList()).filter { !hiddenPeerIDs.contains(it.id.lowercase()) }
            .sortedBy { it.gameBlocked == true } // 〔판 14 · §6-1〕 이 게임을 못 하는 사람은 빼지 않고 맨 뒤로(나머지 차례는 서버 그대로)

    /**
     * 〔판 14 · GGL v2〕 받은 신청 카드의 막힘 까닭 — 이 신청을 수락하다 서버가 `game_blocked`(같은 그룹 사람끼리 — 함께 든 그룹이 축구를 막음)로
     * 거절했을 때만(내 그룹 막힘만으로는 잠그지 않는다). 그룹 이름은 조립 문이 아는 만큼(모르면 이름 없는 글). 있으면 카드는 까닭 + [거절]만.
     */
    fun inviteBlockReason(matchID: String): String? {
        if (matchID.lowercase() !in acceptRefusedIDs) return null
        return gameBlockHook?.reason(GameBlockKeys.bumpSoccer) ?: GameBlockText.blockedFallback
    }

    /** 판돈 목록 — 서버 값 그대로(처음 `[0]`). 다툼 잠금이면 0 만. */
    val stakes: List<Long>
        get() {
            val all = lobby?.stakes ?: listOf(0L)
            return if (lobby?.me?.disputeHold == true) all.filter { it == 0L } else all
        }
    val estimatedServerNowMs: Double get() = clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs

    /** 확성기 배너를 미룬다(카운트다운 · 판 중). */
    val defersMegaphoneBanner: Boolean get() = screen.let { it == BumpSoccerDuelScreen.countdown || it == BumpSoccerDuelScreen.playing }

    /** 화면을 켜 두어야 하는가 — **이 기기가 두는** 진행 중 판이 있는 동안(준비 · 3-2-1 · 판 · 결과 기다림). */
    val holdsActivity: Boolean
        get() {
            val m = match ?: return false
            return !m.isFinished && !m.otherDevice && !leftMatchIDs.contains(m.id)
        }

    internal fun syncHoldingActivity() {
        val holding = holdsActivity
        if (holding == lastHoldingActivity) return
        lastHoldingActivity = holding
        onHoldingActivityChange?.invoke(holding)
    }

    /**
     * 점수를 모르는가 — 판은 시작됐는데 이 실행에 판 세션이 없다(내 최종 보고 뒤 다시 켠 앱 · 판 도중 다시 켜져 기권한 앱 · 다른 기기 판 — 맥 5dbb33d8).
     *  · 끝난 판은 서버 점수가 있으면 안다(점수판은 서버 점수 · 시계만 '—'). 무효 · 기권 · 자리 비움 패는 서버 점수가 없어 '—'.
     *  · 시작 전에 끝난 판(준비 안 함 · 느린 연결 — 시작 시각 없음)은 0:0 이 맞다.
     *  · 진행 판은 시작 시각이 있는데 세션이 없으면 모른다(12-08 맥 4fc44ba5 · 아이폰 c8f9640c 와 같게 넓힘 — 다시 켠 앱이 결과를 기다리는 동안,
     *    `lost_state` 기권 답을 기다리는 몇 초 포함, 점수판이 '0:0 · 1:00' 이었다). 세션은 시작 시각을 받은 그 state 적용 안에서 바로 서니
     *    시작 시각 + 세션 없음은 결과 기다림 · 기권 답 기다림 · 다른 기기 판 · 판 번호 다름뿐이다.
     */
    val scoreUnknown: Boolean
        get() {
            val m = match ?: return false
            if (session != null) return false
            if (m.isFinished) return m.startAtServerMs != null && m.myFinalGoals == null
            return m.meFinalSent || m.startAtServerMs != null
        }

    /**
     * 이 기기 판이 **결과만 기다리는가**(12-08 세 기기 글 ①) — 세션 없이: 내 최종 보고가 서버에 있음(`me.final_sent` — 앞 실행이 냈다) 또는 판 도중
     * 다시 켜져 `lost_state` 기권을 낸 판(답을 기다리는 몇 초 — 답이 `final_sent` 면 앞 갈래로 이어진다 · 계약 §6-9). 가운데 카드는 '곧 시작해요'가
     * 아니라 [BumpSoccerDuelText.resultChecking] 이고 점수판 · 시계는 [scoreUnknown] 의 '—' 다.
     */
    val awaitingResult: Boolean
        get() {
            val m = match ?: return false
            if (m.isFinished || m.otherDevice || session != null) return false
            return m.meFinalSent || lostStateResigned.contains(m.id) || leftMatchIDs.contains(m.id)
        }

    /** 〔판 20〕 내 쪽 판은 끝까지 두었고 결과만 남았다 — 최종 보고를 냈거나, 끊겨 아직 못 냈다(1초마다 다시 낸다). 이때의 기권은 이미 정해진 결과를 바꾼다. */
    val playedOut: Boolean get() = finalSent || match?.meFinalSent == true || session?.final != null

    /**
     * 기권 단추를 켜는가 — 끝난 판 · 다른 기기 판 · **내 최종 보고 뒤**(이 실행이 냈든 앞 실행이 냈든)는 끈다.
     * 12-08 세 기기 같은 규칙: 다시 켠 앱이 `lost_state` 기권 답을 기다리는 동안도 끈다 — 가운데 카드가 '결과 확인 중…' ·
     * '판이 끝났어요 · 결과가 곧 나와요'인데 [기권]이 켜져 있으면 글과 단추가 어긋난다([awaitingResult] 와 같은 때).
     */
    val canResign: Boolean
        get() {
            val m = match ?: return false
            if (m.isFinished || m.otherDevice) return false
            return !playedOut && !lostStateResigned.contains(m.id) && !leftMatchIDs.contains(m.id)
        }

    // MARK: 화면(창) — 안드로이드는 1:1 화면이 앞에 보일 때 · 가려질 때를 같은 이름으로 부른다

    fun openWindow() {
        presentWindow?.invoke()
        windowDidShow()
    }

    /** 화면이 실제로 보이기 시작했다. 폴링 시작 · 로비 재조회 · **준비 보고의 문이 열린다**. */
    fun windowDidShow() {
        val reshownWhileOccluded = isWindowVisible && isWindowOccluded
        if (!isWindowVisible) isWindowVisible = true
        if (!reshownWhileOccluded && isWindowOccluded) isWindowOccluded = false
        startPolling()
        if (match != null) tick()
        if (host?.session == null) return
        scope.launch {
            refreshDoor()
            refreshAll()
        }
        ensureLoop()
    }

    fun windowDidHide() {
        if (isWindowVisible) isWindowVisible = false
        if (isWindowOccluded) isWindowOccluded = false
        releaseKeys()
        stopPolling()
    }

    /** 화면을 닫았다 — **닫기는 기권이 아니다**(판은 계속 흐르고 장 · 보고도 간다). 끝난 판은 접는다. */
    fun windowDidClose() {
        if (isWindowVisible) isWindowVisible = false
        if (isWindowOccluded) isWindowOccluded = false
        releaseKeys()
        stopPolling()
        if (match?.isFinished == true) backToLobby()
    }

    fun windowOcclusionDidChange(visible: Boolean) {
        if (isWindowOccluded != !visible) isWindowOccluded = !visible
        if (visible) startPolling() else stopPolling()
    }

    // MARK: 공용 호출

    suspend fun <T> perform(operation: suspend (SupabaseWorkService, String) -> T): DuelCall<T>? {
        val host = host ?: return null
        if (host.session == null) return null
        val sessionGeneration = host.sessionGeneration
        val generation = resetGeneration
        val service = host.service
        return try {
            val value = host.withSessionRetry { session -> operation(service, session.accessToken) }
            if (host.sessionGeneration != sessionGeneration || generation != resetGeneration) null else DuelCall.Success(value)
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            if (host.sessionGeneration != sessionGeneration || generation != resetGeneration) return null
            if (host.classifyAuthError(e) == AuthErrorDisposition.cancelled) return null
            DuelCall.Failure(e)
        }
    }

    internal fun noteFailure(error: Throwable) {
        if (error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
            serverMissing = true
            doorOpen = false
        }
        notice = BumpSoccerDuelText.checkConnection
    }

    /** 서버 시계 보정 — 판 시계를 굳힌 뒤에는 250ms 넘게 어긋날 때만 다시 잰다. */
    internal fun noteServerNow(ms: Double?) {
        if (ms == null) return
        val fresh = ms - clock().timeIntervalSince1970 * 1000
        if (!hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startClock == null) {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    internal fun noteRuby(ruby: Long?) {
        val host = host ?: return
        if (ruby != null && host.rubyBalance != ruby) host.rubyBalance = ruby
    }

    /** 상태 → 안내 한 줄(문 닫힘 · 판 번호 다름도 여기서). */
    internal fun noteStatus(status: BumpSoccerDuelStatus) {
        if (status == BumpSoccerDuelStatus.unsupportedClient) {
            updateRequired = true
            doorOpen = false
        }
        if (status == BumpSoccerDuelStatus.updateRequired) updateRequired = true
        val line = BumpSoccerDuelText.status(status)
        if (line != null) notice = line else if (status == BumpSoccerDuelStatus.ok) notice = null
    }

    internal fun handle(result: DuelCall<BumpSoccerDuelActionResponse>?, sentAt: Double? = null): BumpSoccerDuelActionResponse? {
        result ?: return null
        return when (result) {
            is DuelCall.Failure -> {
                noteFailure(result.error)
                null
            }
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.serverNowMs ?: response.state?.serverNowMs)
                noteStatus(response.status)
                response.state?.let { applyState(it, sentAt) }
                noteRuby(response.state?.rubyBalance)
                response
            }
        }
    }

    internal suspend fun act(operation: suspend (SupabaseWorkService, String) -> BumpSoccerDuelActionResponse): BumpSoccerDuelActionResponse? {
        isWorking = true
        try {
            val sentAt = uptime()
            return handle(perform(operation), sentAt)
        } finally {
            isWorking = false
        }
    }

    // MARK: 문(능력 협상)

    /** 서버 문을 묻는다(10분 스로틀 — [force] 면 바로). 실패는 문을 건드리지 않는다(PGRST202 만 닫는다). */
    suspend fun refreshDoor(force: Boolean = false) {
        if (host?.session == null) return
        val now = clock()
        val last = lastDoorCheckAt
        if (!force && last != null && now.timeIntervalSince(last) < doorRecheckSeconds) return
        lastDoorCheckAt = now
        val rpc = doorRPCName
        val result = perform { service, token -> service.bumpSoccerMinBuild(token, rpc) } ?: return
        when (result) {
            is DuelCall.Success -> {
                val build = appBuild()
                val open = build != null && build >= result.value
                if (doorOpen != open) doorOpen = open
                if (open && serverMissing) serverMissing = false
            }
            is DuelCall.Failure -> if (result.error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
                serverMissing = true
                if (doorOpen) doorOpen = false
            }
        }
    }

    // MARK: 로비

    suspend fun refreshAll() {
        loadLobby(users = true)
        val m = match
        if (m != null && !m.isFinished) refreshState(m.id)
    }

    suspend fun refreshLobby() = loadLobby(users = true)

    /** 로비를 읽는다(규칙 3 · 5). */
    suspend fun loadLobby(users: Boolean) {
        if (host?.session == null) return
        if (lobbyInFlight) {
            lobbyAgain = true
            if (users) lobbyAgainWantsUsers = true
            return
        }
        lobbyInFlight = true
        val generation = resetGeneration
        val sessionGeneration = host?.sessionGeneration
        var handOff = false
        var handOffUsers = false
        try {
            var owed = false
            var wants = users
            do {
                if (owed) wants = lobbyAgainWantsUsers
                lobbyAgain = false
                lobbyAgainWantsUsers = false
                val full = wants
                val result = try {
                    perform { service, token -> service.bumpSoccerLobby(token, full) }
                } catch (e: CancellationException) {
                    handOff = owed || lobbyAgain
                    handOffUsers = lobbyAgainWantsUsers || full
                    throw e
                } ?: return
                when (result) {
                    is DuelCall.Failure -> {
                        noteFailure(result.error)
                        if (!lobbyLoadFailed) lobbyLoadFailed = true
                    }
                    is DuelCall.Success -> applyLobby(result.value, full)
                }
                owed = true
            } while (lobbyAgain && generation == resetGeneration)
        } finally {
            if (generation == resetGeneration) lobbyInFlight = false
            if (handOff) handOffLobby(handOffUsers, generation, sessionGeneration)
        }
    }

    private fun handOffLobby(users: Boolean, generation: Int, sessionGeneration: Int?) {
        scope.launch {
            if (generation != resetGeneration || host?.sessionGeneration != sessionGeneration || lobbyInFlight) return@launch
            loadLobby(users)
        }
    }

    /** 로비 응답을 옮긴다. 가벼운 로비(`p_users` false)는 사람 목록 · 전적을 덮지 않는다. */
    suspend fun applyLobby(response: BumpSoccerDuelLobbyResponse, users: Boolean) {
        lastLobbyAt = clock()
        noteServerNow(response.serverNowMs)
        if (response.status == BumpSoccerDuelStatus.unsupportedClient) {
            updateRequired = true
            doorOpen = false
            return
        }
        if (response.status != BumpSoccerDuelStatus.ok) {
            noteStatus(response.status)
            return
        }
        serverMissing = false
        if (lobbyLoadFailed) lobbyLoadFailed = false
        if (notice == BumpSoccerDuelText.checkConnection) notice = null
        if (!response.versionsMatchApp) updateRequired = true
        val previous = lobby
        val next = if (!users && previous != null) {
            response.copy(
                users = previous.users,
                me = response.me?.copy(wins = previous.me?.wins, losses = previous.me?.losses, draws = previous.me?.draws),
            )
        } else {
            response
        }
        lobby = next
        val allowed = stakes
        if (allowed.isNotEmpty() && !allowed.contains(selectedStake)) selectedStake = allowed[0]
        noteRuby(next.me?.rubyBalance)
        pruneExpiredInvites()
        for (row in next.me?.incoming ?: emptyList()) {
            if (seenInviteIDs.add(row.matchId.lowercase()) && visibleInvites.any { it.matchId == row.matchId }) onInviteArrived?.invoke(row)
        }
        val active = next.me?.activeMatchId
        if ((match == null || match?.isFinished == true) && active != null && !dismissedMatchIDs.contains(active.lowercase())) {
            refreshState(active)
        }
    }

    fun pruneExpiredInvites() {
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        val current = lobby ?: return
        val me = current.me ?: return
        val nowMs = estimatedServerNowMs
        val incoming = me.incoming ?: emptyList()
        val alive = incoming.filter { (it.expiresAtMs ?: Double.POSITIVE_INFINITY) > nowMs }
        var changed = alive != incoming
        var out = me.outgoing
        if (out != null && (out.expiresAtMs ?: Double.POSITIVE_INFINITY) <= nowMs) {
            out = null
            changed = true
        }
        if (changed) lobby = current.copy(me = me.copy(incoming = alive, outgoing = out))
        val deadlines = alive.mapNotNull { it.expiresAtMs } + listOfNotNull(out?.expiresAtMs)
        val next = deadlines.minOrNull() ?: return
        val wait = maxOf(0.05, (next - nowMs) / 1000 + 0.25)
        val generation = resetGeneration
        inviteExpiryJob = scope.launch {
            delay(delayMillis(wait))
            if (resetGeneration != generation) return@launch
            pruneExpiredInvites()
        }
    }

    /** 게임 탭 첫 화면 · 앱이 앞으로 — 가벼운 로비(20초 스로틀). 문부터 묻고, 닫혀 있으면 로비를 부르지 않는다. */
    fun refreshLobbyIfStale() {
        if (host?.session == null) return
        val last = lastLobbyAt
        if (last != null && clock().timeIntervalSince(last) <= lobbyPollSeconds) return
        lastLobbyAt = clock()
        scope.launch {
            refreshDoor()
            if (!doorOpen) return@launch
            loadLobby(users = false)
        }
    }

    suspend fun loadRanking(scope: String? = null, teamID: String? = null) {
        val result = perform { service, token -> service.bumpSoccerRanking(token, scope, teamID) } ?: return
        if (result is DuelCall.Success && result.value.status == BumpSoccerDuelStatus.ok) ranking = result.value
    }

    // MARK: 신청

    /** [chosen] 은 [다시 신청]이 넘긴다 — 끝난 판의 판돈(내가 마지막에 고른 값이 아니다). */
    suspend fun challenge(userID: String, chosen: Long? = null) {
        if (match != null && match?.isFinished != true) return
        val stake = chosen ?: selectedStake
        val platform = platformName
        val response = act { service, token -> service.bumpSoccerChallenge(token, userID, stake, platform) }
        val s = response?.status
        val offered = response?.stakes
        if (offered != null && (s == BumpSoccerDuelStatus.disputeHold || s == BumpSoccerDuelStatus.pairHold || s == BumpSoccerDuelStatus.invalid) &&
            offered.isNotEmpty() && !offered.contains(selectedStake)
        ) {
            selectedStake = offered[0]
        }
        if (s == BumpSoccerDuelStatus.ok) loadLobby(users = false)
    }

    suspend fun cancelChallenge() {
        val id = outgoing?.matchId ?: return
        act { service, token -> service.bumpSoccerCancel(token, id) }
        loadLobby(users = false)
    }

    /** 받은 신청 수락 · 거절. 수락이면 화면을 연다(배너 · 알림 경로도 이것 하나). */
    suspend fun respond(matchID: String, accept: Boolean) {
        // 〔판 14 · GGL v2〕 서버가 이미 같은 그룹 사람끼리라 거절한 신청은 수락을 다시 보내지 않는다 — 까닭 한 줄(카드도 [거절]만 그린다). [거절]은 늘 간다.
        if (accept) inviteBlockReason(matchID)?.let { notice = it; return }
        val platform = platformName
        val response = act { service, token -> service.bumpSoccerRespond(token, matchID, accept, platform) }
        if (accept && response?.status == BumpSoccerDuelStatus.ok) openWindow()
        if (accept && response?.status == BumpSoccerDuelStatus.gameBlocked) acceptRefusedIDs = acceptRefusedIDs + matchID.lowercase()
        if (accept && response?.status == BumpSoccerDuelStatus.gameOff) switchedOffInviteIDs = switchedOffInviteIDs + matchID.lowercase()
        loadLobby(users = false)
    }

    // MARK: 판

    suspend fun refreshState(matchID: String? = null) {
        val id = matchID ?: match?.id ?: return
        val sentAt = uptime()
        val result = perform { service, token -> service.bumpSoccerState(token, id) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.state?.serverNowMs ?: response.serverNowMs)
                if (response.status == BumpSoccerDuelStatus.notFound && match?.id == id.lowercase()) {
                    clearMatch()
                    return
                }
                response.state?.let { applyState(it, sentAt) }
                noteRuby(response.state?.rubyBalance)
            }
        }
    }

    /** 서버 state 적용(③). 닫힌 신청 · 보낸 신청(pending)은 판으로 받지 않는다. [sentAt] = 그 요청을 낸 단조 시각(시작 시계 왕복). */
    fun applyState(state: BumpSoccerDuelState, sentAt: Double? = null): ApplyOutcome {
        val id = state.matchId.lowercase()
        if (dismissedMatchIDs.contains(id)) return ApplyOutcome.ignored
        if (state.isPending || state.isClosedInvite) {
            if (match?.id == id && state.isClosedInvite) clearMatch()
            return ApplyOutcome.ignored
        }
        val current = match
        if (current != null && current.id == id) {
            if (current.isFinished && !state.isFinished) return ApplyOutcome.ignored
            if ((state.me?.seq ?: 0) < current.mySeq && !state.isFinished) return ApplyOutcome.ignored
        } else if (current != null && !current.isFinished && !state.isFinished && !state.isActive) {
            return ApplyOutcome.ignored
        }
        val previous = if (match?.id == id) match else null
        if (previous == null) resetRun()
        val myID = myUserID
        val myAwayLeft = state.me?.awayLeftMs
        val opAwayLeft = state.opponent?.awayLeftMs
        if (myAwayLeft != null || opAwayLeft != null) awayLeftUptime = uptime()
        var next = BumpSoccerDuelMatch(
            id = id,
            stake = state.stake ?: previous?.stake ?: 0,
            opponentID = (state.opponent?.id ?: previous?.opponentID ?: "").lowercase(),
            opponentName = state.opponent?.let { BumpSoccerDuelText.displayName(it.displayName) } ?: previous?.opponentName ?: BumpSoccerDuelText.someone,
            opponentCharacter = state.opponent?.character ?: previous?.opponentCharacter,
            opponentAvatarURL = state.opponent?.avatarUrl ?: previous?.opponentAvatarURL,
            opponentPlatform = state.opponent?.platform ?: previous?.opponentPlatform,
            seed = state.seed ?: previous?.seed,
            seat = state.seat(myID) ?: previous?.seat,
            rules = state.rules ?: previous?.rules,
            net = state.net ?: previous?.net,
            versionsMatchApp = state.versionsMatchApp,
            startAtServerMs = state.startAtMs ?: previous?.startAtServerMs,
            readyDeadlineServerMs = state.readyDeadlineMs,
            capAtServerMs = state.capAtMs,
            meReady = state.me?.ready ?: false,
            opponentReady = state.opponent?.ready ?: false,
            mySeq = maxOf(state.me?.seq ?: 0, previous?.mySeq ?: 0),
            slowLink = state.slowLink,
            slowLinkOK = state.slowLinkOk ?: false,
            myAwayLeftMs = myAwayLeft,
            opponentAwayLeftMs = opAwayLeft,
            myAwayAccruing = awayAccruing(myAwayLeft, previous?.myAwayLeftMs),
            opponentAwayAccruing = awayAccruing(opAwayLeft, previous?.opponentAwayLeftMs),
            meFinalSent = state.me?.finalSent ?: false,
            opponentFinalSent = state.opponent?.finalSent ?: false,
            isFinished = state.isFinished,
            otherDevice = state.isOtherDevice,
            frameTopic = if (state.isOtherDevice) null else state.frames?.activeTopic,
            goalsL = state.goalsL,
            goalsR = state.goalsR,
        )
        if (state.isFinished) {
            val reason = BumpSoccerEndReason.server(state.endReason)
            val outcome = outcome(state.result, state.winner, myID)
            val delta = if (outcome != null && !reason.isVoid && reason != BumpSoccerEndReason.noShow) {
                when (outcome) {
                    BumpSoccerOutcome.win -> next.stake
                    BumpSoccerOutcome.loss -> -next.stake
                    BumpSoccerOutcome.draw -> 0L
                }
            } else {
                0L
            }
            next = next.copy(endReason = reason, endNote = state.endNote, outcome = outcome, rubyDelta = delta)
        }
        match = next
        if (state.isActive && !next.otherDevice) {
            val seat = next.seat
            if (pinger == null && seat != null) pinger = LockstepPinger(seat.side)
            startSessionIfReady(state, sentAt)
        }
        if (state.isActive && startedSeen.add(id)) {
            val windowWasCurrent = isWindowVisible && !isWindowOccluded
            onMatchStarted?.invoke(next)
            if (!windowWasCurrent) onAttention?.invoke(BumpSoccerDuelAttention.MatchStarted(id, next.opponentName))
        }
        if (state.isFinished) {
            closeFrames()
            releaseKeys()
            if (previous?.isFinished != true) markResult()
            val r = next.endReason
            if (previous?.isFinished != true && finishedSeen.add(id) && r?.isVoid != true && r != BumpSoccerEndReason.noShow) {
                onMatchFinished?.invoke()
            }
        } else {
            // 계약 §5 "`frames` 가 null 이 되면 판 채널을 닫는다"(되돌리기 · 다른 기기). 접어 둔 채널도 서버가 한 번 끄면 풀린다.
            if (next.frameTopic == null) {
                if (frameTopicOpen != null) closeFrames() else clearFramesGiveUp()
            }
            openFramesIfNeeded()
            ensureLoop()
        }
        syncHoldingActivity()
        return ApplyOutcome.applied
    }

    /**
     * 세션을 세운다 — 진행 중 · 이 기기 판 · 시작 시각 · 규칙 · 통신 값 · 자리가 다 왔을 때 한 번. 판 도중 다시 켜진 앱은 판 상태를 잃었으니
     * 곧바로 `resign(lost_state)`(계약 §6-9). 내 최종 보고가 서버에 있으면 기권하지 않고 결과만 기다린다(판 루프가 state 를 부른다). 갈래는 [lateStart].
     */
    internal fun startSessionIfReady(state: BumpSoccerDuelState, sentAt: Double?) {
        val m = match ?: return
        if (m.isFinished || m.otherDevice) return
        val serverNow = state.serverNowMs ?: estimatedServerNowMs
        val startMs = state.startAtMs
        if (startMs == null || serverNow <= startMs) preStartSeen.add(m.id)
        if (leftMatchIDs.contains(m.id)) {
            if (!m.meFinalSent) resignLeftMatch()
            return
        }
        if (session != null || startMs == null) return
        val seat = m.seat ?: return
        when (lateStart(serverNow - startMs, preStartSeen.contains(m.id), sessionStartedIDs.contains(m.id), m.meFinalSent)) {
            LateStart.start -> Unit
            LateStart.waitResult -> return
            LateStart.resign -> {
                if (lostStateResigned.add(m.id)) {
                    log("lost state — resign lost_state")
                    scope.launch { resign("lost_state") }
                }
                return
            }
        }
        val rules = m.rules?.engineRules
        val config = m.net?.lockstepConfig
        if (!m.versionsMatchApp || rules == null || config == null) {
            updateRequired = true
            notice = BumpSoccerDuelText.updateRequired
            return
        }
        val now = uptime()
        val roundTrip = sentAt?.let { maxOf(0.0, now - it) } ?: 0.0
        val clock = LockstepStartClock(startMs.toLong(), serverNow.toLong(), now, roundTrip)
        startClock = clock
        val s = BumpSoccerLockstep.session(seat, rules, config) ?: return
        session = s
        sessionStartedIDs.add(m.id)
        s.setLink(framesJoined, clock.seconds(now))
        inbox = pendingInbox
        pendingInbox = mutableListOf()
    }

    /** 기권(판 중 · 카운트다운 · 느린 연결 대기 중에도 된다). [reason] = null 또는 `lost_state`. 내 최종 보고가 서버에 있으면 내지 않는다. */
    /** 서버가 답했으면 참(기권할 것이 없어도 참). 거짓 = 서버에 닿지 못했다 — 판은 그대로라 화면이 까닭을 말한다. */
    suspend fun resign(reason: String? = null): Boolean {
        val m = match ?: return true
        if (m.isFinished || playedOut) return true
        val id = m.id
        return act { service, token -> service.bumpSoccerResign(token, id, reason) } != null || match?.isFinished != false
    }

    /**
     * 〔판 20〕 판 중에 떠난다('판을 나갈까요? · 지금 나가면 이 판은 져요'의 [나가기]) — 기권을 한 번 보내고 **답은 기다리지 않는다**. 닿았든 못 닿았든 이
     * 기기는 그 판을 더 돌리지 않는다(장 · 보고를 멈춘다) — 계속 보내면 못 닿았을 때 서버가 자리 비움으로도 끝내지 못한다. 못 닿은 기권은 1분쯤
     * 쉬엄쉬엄, 그리고 이 판을 다시 볼 때(다시 붙음 · 화면을 엶) 다시 낸다([resignLeftMatch]). 이미 끝까지 둔 판([playedOut])이면 아무 일도 안 한다 — 결과를 바꾸지 않는다.
     */
    fun leaveMatch() {
        val m = match ?: return
        if (m.isFinished || m.otherDevice || playedOut || !leftMatchIDs.add(m.id)) return
        loopJob?.cancel()
        loopJob = null
        releaseKeys()
        resetRun()
        syncHoldingActivity()
        resignLeftMatch()
    }

    /**
     * 〔판 22 · 아이폰 cdbb5a243 과 같은 규칙〕 못 갔으면 잠깐씩 쉬며 다시 보낸다 — 나간 사람은 게임 탭에 그대로 있어, 판을 다시 읽을 때만 기다리면
     * 이어져도 안 가고 그동안 '대결 중'이 다른 1:1 을 막는다. 쉬는 사이 판을 다시 읽어 불리면 기다리지 않고 바로 한 번 더(처음부터 센다).
     * 판이 끝났거나 접혔거나 로그인이 바뀌었으면 그만둔다(남의 계정으로 나가지 않게).
     */
    private fun resignLeftMatch() {
        if (leaveResignInFlight) return
        val id = match?.id ?: return
        val generation = resetGeneration
        fun owed(): Boolean = generation == resetGeneration && match.let { it != null && it.id == id && !it.isFinished && !it.meFinalSent }
        leaveResignInFlight = true
        leaveResignJob?.cancel()
        leaveResignJob = scope.launch {
            for (wait in listOf(0.0) + leftResignDelays) {
                if (wait > 0) delay(delayMillis(wait))
                if (!owed()) return@launch
                leaveResignInFlight = true
                try {
                    // 답은 왔는데 판이 안 닫혔으면(판 상태 없는 답) 한 번 읽어 본다 — 이미 끝난 판이면 여기서 풀린다.
                    if (resign() && owed()) refreshState(id)
                } finally {
                    if (generation == resetGeneration) leaveResignInFlight = false
                }
                if (!owed()) return@launch
            }
        }
    }

    /** 느린 연결 카드의 [계속] · [그만두기]. 한 번만. 보고가 나가 있으면 다음 걸음에 낸다. */
    fun answerSlowLink(continuePlay: Boolean) {
        val m = match ?: return
        if (m.isFinished || m.slowLink == null || m.slowLink.me != null || slowAnswer != null) return
        slowAnswer = continuePlay
        slowAnswerSent = false
        sendSlowAnswerIfNeeded()
    }

    internal fun sendSlowAnswerIfNeeded() {
        val answer = slowAnswer ?: return
        if (slowAnswerSent || reportInFlight) return
        val m = match ?: return
        if (m.isFinished) return
        slowAnswerSent = true
        sendReport(if (answer) BumpSoccerDuelReportKind.slowOK else BumpSoccerDuelReportKind.slowNo)
    }

    /** 결과 카드 [로비로](뜬 뒤 1초 안이면 버린다). */
    fun leaveResult(): Boolean {
        if (!acceptsResultButton) return false
        backToLobby()
        return true
    }

    /** 결과 단추를 받아도 되는가(뜬 뒤 1초). */
    val acceptsResultButton: Boolean
        get() {
            if (match?.isFinished != true) return false
            val shown = resultShownUptime ?: return false
            return uptime() - shown >= RESULT_LOCK_SECONDS
        }

    internal fun markResult() {
        resultShownUptime = uptime()
        if (resultUnlocked) resultUnlocked = false
        resultUnlockJob?.cancel()
        val generation = resetGeneration
        resultUnlockJob = scope.launch {
            delay(delayMillis(RESULT_LOCK_SECONDS))
            if (resetGeneration != generation || match?.isFinished != true) return@launch
            resultUnlocked = true
        }
    }

    /** 끝난 판 화면 → 로비. */
    fun backToLobby() {
        match?.let { dismissedMatchIDs.add(it.id) }
        clearMatch()
        scope.launch { loadLobby(users = true) }
    }

    /** 끝난 판 → 같은 상대에게 다시 신청(로비로 돌아가며). */
    suspend fun rematch() {
        val m = match ?: return
        if (!m.isFinished || !acceptsResultButton) return
        val opponent = m.opponentID
        // 그 판의 판돈으로 — 상대의 신청을 받아서 둔 판이면 내가 고른 판돈은 없거나 예전 값이다.
        val stake = m.stake
        backToLobby()
        if (opponent.isEmpty()) return
        challenge(opponent, stake)
    }

    internal fun clearMatch() {
        loopJob?.cancel()
        loopJob = null
        closeFrames()
        match = null
        resetRun()
        connectionTrouble = false
        syncHoldingActivity()
    }

    /** 판 하나의 장부를 비운다(새 판 · 판 접기). */
    internal fun resetRun() {
        session = null
        startClock = null
        latch = BumpSoccerInputLatch()
        pinger = null
        pendingInbox = mutableListOf()
        inbox = mutableListOf()
        effects = mutableListOf()
        heldLeftKeys = mutableSetOf()
        heldRightKeys = mutableSetOf()
        reportTicket += 1
        reportInFlight = false
        reportSentUptime = null
        reportInFlightKind = null
        statePollTicket += 1
        statePollSentUptime = null
        readySent = false
        lastSentSeq = 0
        lastBeatUptime = Double.NEGATIVE_INFINITY
        beatsSent = 0
        desyncReported = false
        reportFailures = 0
        lastPollUptime = Double.NEGATIVE_INFINITY
        pendingRTClose = null
        caughtUpUptime = null
        if (myGoals != 0L) myGoals = 0
        if (theirGoals != 0L) theirGoals = 0
        if (goalFlash != null) goalFlash = null
        if (goldenTick != null) goldenTick = null
        if (waitLevel != LockstepWaitLevel.none) waitLevel = LockstepWaitLevel.none
        if (readyRTTMs != null) readyRTTMs = null
        if (finalSent) finalSent = false
        if (resultUnlocked) resultUnlocked = false
        if (slowAnswer != null) slowAnswer = null
        slowAnswerSent = false
        resultShownUptime = null
        awayLeftUptime = null
        resultUnlockJob?.cancel()
        resultUnlockJob = null
        connectionTrouble = false
        closeFrames()
    }

    // MARK: 초인종 · 폴링

    /** 실시간 'bump_soccer' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더). */
    fun handleSignal() {
        if (host?.session == null) return
        if (signalRunning) {
            signalAgain = true
            return
        }
        signalRunning = true
        val generation = resetGeneration
        scope.launch {
            try {
                do {
                    signalAgain = false
                    val m = match
                    if (m != null && !m.isFinished) refreshState()
                    if (doorOpen || match != null || isWindowVisible) loadLobby(users = isWindowVisible)
                    val out = lobby?.me?.outgoing?.matchId
                    if (out != null && (match == null || match?.isFinished == true)) refreshState(out)
                } while (signalAgain && generation == resetGeneration)
            } finally {
                if (generation == resetGeneration) signalRunning = false
            }
        }
    }

    /** 실시간이 (다시) 붙었다 — 문을 다시 묻고 신호 한 번. */
    fun realtimeDidJoin() {
        if (host?.session == null) return
        scope.launch {
            refreshDoor()
            handleSignal()
        }
    }

    fun systemDidWake() = handleSignal()

    fun startPolling() {
        if (pollJob != null || !isWindowVisible || isWindowOccluded) return
        pollToken += 1
        val token = pollToken
        pollJob = scope.launch {
            while (true) {
                delay(delayMillis(pollStepSeconds))
                if (token != pollToken || !isWindowVisible || isWindowOccluded) {
                    if (token == pollToken) pollJob = null
                    return@launch
                }
                pollTick(clock())
            }
        }
    }

    fun stopPolling() {
        pollToken += 1
        pollJob?.cancel()
        pollJob = null
    }

    /** 폴링 걸음은 따로 띄운 일에서 돈다 — 폴링이 멈춰 걸음이 취소돼도 이미 나간 조회는 끝까지 간다(다섯 규칙). */
    private suspend fun outsidePolling(body: suspend BumpSoccerDuelStore.() -> Unit) {
        scope.launch { body() }.join()
    }

    /** 판 밖 폴링 한 걸음(규칙 4) — 보낸 신청이 있으면 3초마다 그 판, 로비를 보고 있으면 20초마다 로비. */
    suspend fun pollTick(now: SwiftDate) {
        if (!isWindowVisible || isWindowOccluded || host?.session == null) return
        val m = match
        if (m != null && !m.isFinished) return
        val out = outgoing
        val lastOut = lastOutgoingPollAt
        if (out != null && (lastOut == null || now.timeIntervalSince(lastOut) >= outgoingPollSeconds)) {
            lastOutgoingPollAt = now
            val id = out.matchId
            outsidePolling { refreshState(id) }
        }
        if (!isWindowVisible || isWindowOccluded) return
        val last = lastLobbyAt
        if ((match == null || match?.isFinished == true) && (last == null || now.timeIntervalSince(last) >= lobbyPollSeconds)) {
            outsidePolling { loadLobby(users = true) }
        }
    }

    /** 로그아웃 · 계정 바꿈. **배선 값**(시계 · 주기 · UI 문)은 건드리지 않는다. */
    fun reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        clearMatch()
        releaseKeys()
        lobby = null
        ranking = null
        notice = null
        acceptRefusedIDs = emptySet()
        switchedOffInviteIDs = emptySet()
        isWorking = false
        updateRequired = false
        serverMissing = false
        lobbyLoadFailed = false
        doorOpen = false
        lobbyInFlight = false
        lobbyAgain = false
        lobbyAgainWantsUsers = false
        signalRunning = false
        signalAgain = false
        seenInviteIDs.clear()
        finishedSeen.clear()
        startedSeen.clear()
        dismissedMatchIDs.clear()
        lostStateResigned.clear()
        leftMatchIDs.clear()
        leaveResignJob?.cancel()
        leaveResignJob = null
        leaveResignInFlight = false
        preStartSeen.clear()
        sessionStartedIDs.clear()
        lastLobbyAt = null
        lastOutgoingPollAt = null
        lastDoorCheckAt = null
        hasClockOffset = false
        selectedStake = 0
    }
}
