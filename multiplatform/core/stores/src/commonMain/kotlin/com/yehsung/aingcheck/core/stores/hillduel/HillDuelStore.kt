// 원본: Sources/CheckCore/HillDuelStore.swift @ bb540cd4 · 42bf9774(feat/hill-drive-1206 — 맥 1:1 언덕 드라이브 · 검토 고침 · 상대 끝 표 앞 값 들기 포함) — Android
//
// 아잉 언덕 드라이브 1:1 유령 경주 스토어 — 로비 · 신청/수락 · 판 상태 · 판 구동(HillDuelStoreGame.kt) · 방송(같은 파일) · 순위.
// 규약(맥 · 줄다리기 · 1:1 길건너와 같다 — 메모리 duel-store-alert-doorbell-rules 다섯 규칙):
//  · 서버가 권위(승패 · 루비 · 거리 판정은 보고 응답만) · 서버 시계 보정 · 판 밖 폴링은 화면이 보이고 안 가려졌을 때만 ·
//    늦은 응답 버리기(두 세대 + 보고 번호표) · 신호 합치기(signalRunning/signalAgain) · 한 판 한 기기(서버 `my_device`).
//  · 말풍선 문 = isWindowVisible && !isWindowOccluded · windowDidShow 는 가림 기록을 안 지움 · lobbyAgain 합치기 ·
//    폴링 걸음은 [outsidePolling] · 취소로 접힌 로비는 [handOffLobby].
//  · 판 시계 = 단조 시계([uptime]). 벽시계([clock])는 로비 스로틀 · 서버 시각 환산에만.
//  · 문(능력 협상 — 규칙 5): 서버 `hill_duel_android_min_build()` ≤ 이 앱 versionCode 일 때만 [doorOpen]. 닫혀 있으면 입구 · 받은 신청 ·
//    배지 · 알림 표면이 **함께** 숨는다([visibleInvites] 가 빈 목록 · [onInviteArrived] 안 부름 — 게임 탭 카드 · 배지 · 방 칸은 이 둘만 읽는다).
//
// Kotlin 이식(줄다리기 · 길건너 Kotlin 스토어와 같다): Swift `@MainActor` = [scope] 한 곳 · `Task {}` = [scope] launch · `@Observable` = mutableStateOf ·
// `weak var host` = 강한 참조(세대로 늦은 응답을 버린다). 엔진(`HillGame`)은 클래스라 맥의 소유 넘기기(`game = nil` · defer)가 필요 없다.
package com.yehsung.aingcheck.core.stores.hillduel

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
import com.yehsung.aingcheck.core.net.hillDuelAndroidMinBuild
import com.yehsung.aingcheck.core.net.hillDuelCancel
import com.yehsung.aingcheck.core.net.hillDuelChallenge
import com.yehsung.aingcheck.core.net.hillDuelLobby
import com.yehsung.aingcheck.core.net.hillDuelRanking
import com.yehsung.aingcheck.core.net.hillDuelResign
import com.yehsung.aingcheck.core.net.hillDuelRespond
import com.yehsung.aingcheck.core.net.hillDuelState
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCourse
import com.yehsung.aingcheck.core.stores.games.DuelGroupState
import com.yehsung.aingcheck.core.stores.games.DuelStakes
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.HillDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.wire.games.HillDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.HillDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus
import com.yehsung.aingcheck.core.wire.games.HillDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.games.HillDuelUserRow
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.abs
import kotlin.time.TimeSource

enum class HillDuelScreen { lobby, waiting, countdown, playing, finished }

enum class HillDuelOutcome { win, loss, draw }

sealed interface HillDuelAttention {
    data class MatchStarted(val matchID: String, val opponentName: String) : HillDuelAttention
}

/** 들고 있는 판 한 개(서버 state 를 앱 값으로 옮긴 것). id 는 소문자. */
data class HillDuelMatch(
    val id: String,
    val stake: Long = 0,
    val opponentID: String,
    val opponentName: String,
    val opponentCharacter: String? = null,
    val opponentAvatarURL: String? = null,
    val seed: Long? = null,
    val goalM: Int = 1_000,
    val limitS: Int = 180,
    val versionsMatchApp: Boolean = true,
    val startAtServerMs: Double? = null,
    val endAtServerMs: Double? = null,
    /**
     * 판이 끝난 시각(서버 ms — `finished_at_ms`, 없으면 이 앱이 끝을 처음 본 서버 지금). 끝난 판의 남은 시간은 이 시각의 판 시계에 멈춘다(H3 · G1).
     * 같은 판이면 앞 값을 들고 간다(끝난 판 state 가 여러 번 와도 시계가 안 움직이게).
     */
    val finishedAtServerMs: Double? = null,
    val readyDeadlineServerMs: Double? = null,
    val meReady: Boolean = false,
    val opponentReady: Boolean = false,
    val mySeq: Long = 0,
    val myServerDist: Int = 0,
    val myServerOut: Boolean = false,
    val myServerGoal: Boolean = false,
    val opponentServerDist: Int = 0,
    /** 서버에 굳은 상대 끝(goal_at · out_at). 서버에서 한 번 서면 안 지워진다 — 같은 판이면 앞 값을 들고 간다(늦게 온 옛 state 가 끄지 않게). */
    val opponentGoal: Boolean = false,
    val opponentOut: Boolean = false,
    val reportMs: Long = 1_000,
    val checkpointMs: Long = 3_000,
    val frameMs: Long = 200,
    val isFinished: Boolean = false,
    val outcome: HillDuelOutcome? = null,
    val endReason: HillDuelEndReason? = null,
    val finalMe: Int? = null,
    val finalOpponent: Int? = null,
    val rubyDelta: Long? = null,
    val otherDevice: Boolean = false,
    val frameTopic: String? = null,
) {
    val limitTicks: Int get() = limitS * HillGame.stepsPerSecond
}

/** 화면 한 장(판 화면 · 진행 막대 · 상대 카드가 같은 값을 읽는다). */
data class HillDuelSnapshot(
    val screen: HillDuelScreen,
    val countdown: Double? = null,
    /**
     * 남은 시간(초) = **판 시계**(H3 — 서버 출발 시각 + 제한 시간 − 지금, 서버 시계 보정). 엔진 시각이 아니다 — 다시 켠 판 · 내 판이 먼저 끝난 판에서도
     * 상대가 달리는 동안 흐른다. 끝난 판은 판이 끝난 시각의 판 시계(3분 끝이면 0). 출발 전 · 출발 모름은 제한 시간. 판이 없으면(로비) null.
     */
    val remainingSeconds: Int? = null,
    val myDistance: Int = 0,
    val opponentDistance: Int = 0,
    val goal: Int = 1_000,
    val myStatus: HillGame.DuelStatus = HillGame.DuelStatus.running,
    val opponentStatus: HillGame.DuelStatus? = null,
    val respawnSeconds: Int? = null,
    val myCrashes: Int = 0,
    val opponentCrashes: Int = 0,
    val waitingForResult: Boolean = false,
    val hasGhost: Boolean = false,
    /** 프레임이 1초 넘게 안 온다 — 유령 흐리게 + '연결 확인 중'. 상대 판이 끝났으면(결승 · 커피 끝 · 3분 끝) 거짓(방송이 멎는 것이 정상). */
    val ghostStale: Boolean = false,
    /** 내 판이 **다시 켠 자리**에서 끝났다(G2 — [HillDuelStore.stoppedByRestart]). 끝 · 결과 문구가 '커피가 떨어졌어요' 대신 다시 켬을 말한다. */
    val stoppedByRestart: Boolean = false,
    /** 3분이 이미 지난 뒤(판정 기다림) 앱을 다시 켰다(H4 — [HillDuelStore.resumedAfterTimeUp]). 끝 알약은 다시 켬 글이 아니라 3분 끝 글. */
    val resumedAfterTimeUp: Boolean = false,
) {
    val gap: Int get() = myDistance - opponentDistance
}

class HillDuelStore(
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

    var lobby: HillDuelLobbyResponse? by mutableStateOf(null)
        internal set
    /** 결과가 뜬 뒤 1초 잠금([다시 신청] — `games/DuelRematch.kt`). */
    val resultLock: com.yehsung.aingcheck.core.stores.games.DuelResultLock = com.yehsung.aingcheck.core.stores.games.DuelResultLock()

    private var matchCell: HillDuelMatch? by mutableStateOf(null)
    var match: HillDuelMatch?
        get() = matchCell
        internal set(value) {
            matchCell = value
            resultLock.note(value?.id, value?.isFinished == true)
        }
    var ranking: HillDuelRankingResponse? by mutableStateOf(null)
        internal set
    var rankingUnavailable: Boolean by mutableStateOf(false)
        internal set
    /** 〔판 14 · 그룹 게임 잠그기〕 조립이 채우는 막힘 문(서버 거절의 그룹 이름 · 다시 읽기 · 받은 신청 수락 막기). 없으면 판 13 그대로. */
    var gameBlockHook: GameBlockHook? = null

    private var noticeText: String? by mutableStateOf(null)

    /** 안내 한 줄. 〔판 14〕 서버 `game_blocked` 글은 쓰는 순간 내 그룹 이름으로 바뀌고 막힘을 다시 읽는다(다른 게임의 setNotice 와 같은 문). */
    var notice: String?
        get() = noticeText
        internal set(value) { noticeText = gameBlockHook.resolveNotice(GameBlockKeys.hill, value) }

    /** 〔판 14 · GGL v2〕 수락하다 서버가 `game_blocked`(같은 그룹 사람끼리)로 거절한 받은 신청(소문자 id) — 그 카드는 까닭 + [거절]만 그린다. */
    var acceptRefusedIDs: Set<String> by mutableStateOf(emptySet())
    /** 〔판 15 · 게임 스위치〕 수락했다가 서버가 `game_off`(쉬는 중인 게임)로 거절한 신청 — 카드를 감춘다(같은 거절 되풀이 방지). 로그아웃 때 비운다. */
    var switchedOffInviteIDs: Set<String> by mutableStateOf(emptySet())
        private set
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

    /** 보고가 두 번 잇달아 실패했다(또는 멎었다) — 판 화면이 '연결 확인 중' 을 띄운다. */
    var connectionTrouble: Boolean by mutableStateOf(false)
        internal set

    /** 서버 문이 이 앱에 열렸다(규칙 5 — 능력 협상). 닫혀 있으면 입구 · 받은 신청 · 배지 · 알림 표면이 함께 숨는다. */
    var doorOpen: Boolean by mutableStateOf(false)
        internal set
    var serverClockOffsetMs: Double = 0.0
        internal set
    var hiddenPeerIDs: Set<String> by mutableStateOf(emptySet())
    var selectedStake: Long by mutableStateOf(3L)

    /** 그룹 축(판돈 0 · 순위 범위 — 다른 1:1 과 같은 한 벌). */
    val duelGroup: DuelGroupState = DuelGroupState()

    // MARK: 조립 지점이 잇는 것

    var presentWindow: (() -> Unit)? = null
    var dismissWindow: (() -> Unit)? = null
    var onMatchFinished: (() -> Unit)? = null
    var onInviteArrived: ((HillDuelInviteRow) -> Unit)? = null
    var onMatchStarted: ((HillDuelMatch) -> Unit)? = null
    var onAttention: ((HillDuelAttention) -> Unit)? = null
    var onHoldingActivityChange: ((Boolean) -> Unit)? = null

    // MARK: 시험 손잡이

    private val monotonic = TimeSource.Monotonic.markNow()
    var uptime: () -> Double = { monotonic.elapsedNow().inWholeNanoseconds / 1e9 }
    var lobbyPollSeconds: Double = 20.0
    var outgoingPollSeconds: Double = 3.0
    var pollStepSeconds: Double = 1.0
    var loopStepSeconds: Double = 0.02

    /**
     * 판을 세울 코스. 앱은 늘 [HillCourse.current](12-18 묘기 코스). 와이어 · 서버 왕복 시험만 고전 코스로 돌린다
     * (가속만 밟는 대본이 1,000 m 를 가는 판 — 묘기 코스는 `HillStuntGoldenTest` 가 잰다). 맥 · 아이폰 `HillDuelStore.course` 와 같다.
     */
    var course: HillGame.Course = HillCourse.current
    var doorRecheckSeconds: Double = 600.0

    /** 이 앱 build(versionCode). 기본은 서비스 머리 `x-aing-client: android/<versionCode>` 에서 읽는다 — 모르면 문은 닫힌다. */
    var appBuild: () -> Long? = { parseClientBuild(this.host?.service?.clientHeader) }
    var makeFrameChannel: () -> HillDuelFrameChannel? = { null }

    // MARK: 판 구동(HillDuelStoreGame.kt 가 쓴다)

    var game: HillGame? = null
        internal set
    var ghost: HillDuelGhost = HillDuelGhost()
        internal set
    var startUptime: Double? = null
        internal set
    var fedUnits: Long = 0
        internal set
    var gasHeld: Boolean = false
        internal set
    var brakeHeld: Boolean = false
        internal set
    internal var loopJob: Job? = null
    var reportInFlight: Boolean = false
        internal set
    internal var reportSentUptime: Double? = null
    internal var reportTicket: Int = 0
    internal var reportInFlightIsReady: Boolean = false
    internal var statePollSentUptime: Double? = null
    internal var statePollTicket: Int = 0
    internal var readySent: Boolean = false
    var lastSentSeq: Long = 0
        internal set
    var lastReportUptime: Double = Double.NEGATIVE_INFINITY
        internal set
    internal var endReportSent: Boolean = false
    internal var reportFailures: Int = 0
    internal var lastFinalPollUptime: Double = Double.NEGATIVE_INFINITY
    var frameSeq: Int = 0
        internal set
    internal var lastFrameUptime: Double = Double.NEGATIVE_INFINITY
    internal var endedUptime: Double? = null

    /**
     * 다시 켬 표시(G2) — 엔진을 지을 때 이 앱은 이 판에 보고를 하나도 안 냈는데 서버에는 내 보고가 있다(`me.seq > 0` — 첫 보고가 준비)
     * · 내 판이 서버에서 아직 안 끝났다(결승 · 커피 끝 없음) = 판 중에 앱이 다시 켜졌다. 새 엔진은 출발선부터 손 뗀 채 다시 구른다
     * (엔진을 이어 붙일 수 없다 — 규칙은 그대로). 보고 번호가 `me.seq + 1` 부터 잇는 것과 같은 사실이다.
     */
    var resumedRun: Boolean = false
        internal set

    /** 다시 켠 엔진이 처음 따라잡은 목표(단위) = 다시 켠 자리. 다시 켠 판이 아니면 null. */
    internal var resumeUnits: Long? = null
    internal var resumeJudged: Boolean = false

    /**
     * 내 판이 **다시 켠 자리에서** 끝났다(G2 — 대표 결정 '출발 30초가 지난 판에서 앱을 다시 켜면 그 판은 다시 켠 자리(서버 거리 그대로)에서 끝난다').
     * 다시 켠 엔진이 다시 켠 자리까지 따라잡는 사이에 커피가 떨어졌을 때만 참 — 손 뗀 엔진은 출발 30초에 커피가 떨어지므로 그 뒤에 다시 켜면
     * 엔진은 다시 켠 순간 이미 끝나 있고, 보고는 서버 거리 그대로 `p_out` 으로 굳는다. 다시 켠 뒤 달리다 떨어진 커피는 여느 커피 끝이다.
     * 다시 켠 자리가 3분 끝 뒤면 거짓이다([resumedAfterTimeUp] — 판은 다시 켬이 아니라 3분으로 끝났다).
     */
    var stoppedByRestart: Boolean = false
        internal set

    /**
     * 3분이 지나 판정을 기다리는 사이 앱을 다시 켰다(H4 — 대표 결정): 다시 켠 자리(판 시계)가 출발 + 제한 시간 뒤. 새 엔진은 따라잡는 사이 커피가
     * 떨어지지만 판은 다시 켬이 아니라 3분 끝으로 끝났다 — 끝 알약이 '다시 켬' 글이 아니라 3분 끝 글이다. 규칙(보고)은 그대로.
     */
    var resumedAfterTimeUp: Boolean = false
        internal set
    internal var frameChannel: HillDuelFrameChannel? = null
    var frameTopicOpen: String? = null
        internal set
    var framesJoined: Boolean = false
        internal set
    internal var frameRetries: Int = 0

    /**
     * 방송을 접은 토큰 — null 이 아니면 이 판에서 방송을 다시 열지 않는다(정책 거절 · 잇단 실패 세 번). 거절 뒤에도 보고 응답마다
     * [applyState] 가 [openFramesIfNeeded] 를 불러 1초마다 다시 붙고 다시 거절당하던 길을 막는다. 로그인 토큰이 바뀌거나 ·
     * 서버가 방송을 껐다 켜거나(frames null) · 새 판이면 풀린다.
     */
    var framesGaveUpToken: String? = null
        internal set
    var frameAccessToken: String? = null
        internal set
    private var lastHoldingActivity = false
    var resetGeneration: Int = 0
        internal set
    private var pollJob: Job? = null
    private var pollToken = 0
    private var signalRunning = false
    private var signalAgain = false
    private var lobbyInFlight = false
    private var lobbyAgain = false
    private var lobbyAgainWantsUsers = false
    private var seenInviteIDs: Set<String> = emptySet()
    private var finishedSeen: Set<String> = emptySet()
    private var startedSeen: Set<String> = emptySet()
    private var dismissedMatchIDs: Set<String> = emptySet()
    internal var lastLobbyAt: SwiftDate? = null
    private var lastOutgoingPollAt: SwiftDate? = null
    private var lastDoorCheckAt: SwiftDate? = null
    private var inviteExpiryJob: Job? = null
    private var hasClockOffset = false
    private var rankingInFlight = false

    companion object {
        internal const val TAG = "hill-duel"

        /** `android/123` → 123(모르면 null). */
        fun parseClientBuild(header: String?): Long? {
            val raw = header?.substringAfter('/', "")?.trim() ?: return null
            return raw.toLongOrNull()?.takeIf { it > 0 }
        }

        fun outcome(result: String?, winner: String?, myID: String?): HillDuelOutcome? {
            if (result == null) return null
            if (result == "draw") return HillDuelOutcome.draw
            if (winner == null || myID == null) return null
            return if (winner.lowercase() == myID) HillDuelOutcome.win else HillDuelOutcome.loss
        }
    }

    internal fun log(message: String) {
        (logger ?: host?.logger)?.log(LogLevel.INFO, TAG, message, null)
    }

    // MARK: 파생 값

    val myUserID: String? get() = host?.session?.userID?.lowercase()

    /** 판돈 대결 빌드 깃발(§8-17 #1) — 꺼진 빌드는 신청 · 수락이 잠긴다(다른 1:1 과 같다). */
    val duelsEnabled: Boolean get() = host?.appConfig?.duelsEnabled ?: false
    val stakeFreeOpen: Boolean get() = host?.groupGates?.stakeFree == true
    val isGroupMode: Boolean get() = host?.groupGates?.isGroupMode == true

    /** 받은 신청(규칙 5 — 문이 닫혀 있으면 **빈 목록**: 카드 칩 · 탭 배지 · 방 칸 · 알림이 모두 이 값을 읽는다). 차단한 사람 · 지금 판은 뺀다. */
    val visibleInvites: List<HillDuelInviteRow>
        get() {
            if (!doorOpen) return emptyList()
            val current = match?.id
            return (lobby?.me?.incoming ?: emptyList()).filter { row ->
                val id = row.matchId?.lowercase() ?: return@filter false
                if (current != null && id == current) return@filter false
                if (id in switchedOffInviteIDs) return@filter false
                !hiddenPeerIDs.contains((row.from?.id ?: "").lowercase())
            }
        }
    val hasIncomingInvite: Boolean get() = visibleInvites.isNotEmpty()
    val outgoing: HillDuelInviteRow? get() = lobby?.me?.outgoing
    val visibleUsers: List<HillDuelUserRow>
        get() = (lobby?.users ?: emptyList()).filter { row -> val id = row.id; id != null && !hiddenPeerIDs.contains(id.lowercase()) }
            .sortedBy { it.gameBlocked == true } // 〔판 14 · §6-1〕 이 게임을 못 하는 사람은 빼지 않고 맨 뒤로(나머지 차례는 서버 그대로)

    /**
     * 〔판 14 · GGL v2〕 받은 신청 카드의 막힘 까닭 — 이 신청을 수락하다 서버가 `game_blocked`(같은 그룹 사람끼리 — 함께 든 그룹이 언덕을 막음)로
     * 거절했을 때만(내 그룹 막힘만으로는 잠그지 않는다). 그룹 이름은 조립 문이 아는 만큼(모르면 이름 없는 글). 있으면 카드는 까닭 + [거절]만.
     */
    fun inviteBlockReason(matchID: String): String? {
        if (matchID.lowercase() !in acceptRefusedIDs) return null
        return gameBlockHook?.reason(GameBlockKeys.hill) ?: GameBlockText.blockedFallback
    }

    /** 고를 수 있는 판돈(서버 목록 — 그룹 모드면 0 이 끼고, 옛 서버면 3 · 5 · 10). */
    val stakes: List<Long> get() = DuelStakes.offered(lobby?.stakes, stakeFreeOpen)
    val estimatedServerNowMs: Double get() = clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs
    val screen: HillDuelScreen get() = snapshot(uptime()).screen
    val defersMegaphoneBanner: Boolean get() = screen == HillDuelScreen.countdown || screen == HillDuelScreen.playing

    /** 이 기기가 두는 안 끝난 판 — 화면 켜 두기(자동잠금이 닿으면 보고가 멎어 15초 침묵 패). */
    val holdsActivity: Boolean
        get() {
            val m = match ?: return false
            return !m.isFinished && !m.otherDevice
        }

    internal fun syncHoldingActivity() {
        val holding = holdsActivity
        if (holding == lastHoldingActivity) return
        lastHoldingActivity = holding
        onHoldingActivityChange?.invoke(holding)
    }

    // MARK: 화면 수명

    fun openWindow() {
        presentWindow?.invoke()
        windowDidShow()
    }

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
        releasePedals()
        stopPolling()
    }

    /** 화면이 닫혔다. **닫기는 기권이 아니다** — 진행 중 판은 그대로 흐르고(손 뗀 차가 서서 시간이 흐른다), 끝난 판(결과 카드)은 접는다. */
    fun windowDidClose() {
        if (isWindowVisible) isWindowVisible = false
        if (isWindowOccluded) isWindowOccluded = false
        releasePedals()
        stopPolling()
        if (match?.isFinished == true) backToLobby()
    }

    fun windowOcclusionDidChange(visible: Boolean) {
        if (isWindowOccluded != !visible) isWindowOccluded = !visible
        if (visible) startPolling() else stopPolling()
    }

    /**
     * Android ON_PAUSE · 창 초점 잃음 — 누르고 있던 페달을 놓고(페달 굳음 막기) **지금 거리를 곧바로 한 번** 보고한다(프로세스 ON_STOP 은 700ms
     * 늦다 — 그 사이 앱을 쓸어 올려 죽여도 서버가 마지막 자리를 안다). 판은 멈추지 않는다.
     */
    fun sceneWillResignActive() {
        releasePedals()
        flushReportNow()
    }

    /**
     * Android ON_STOP(앱이 뒤로) — 가림 + **곧바로 보고 한 번**(진행 판이면 지금 거리를 서버에 남긴다 — OS 가 판 루프를 재우기 전에).
     * 판은 멈추지 않는다: 서버 시계가 흐르고 15초 넘게 보고가 없으면 서버가 침묵 패로 닫는다(화면을 가려 이득을 보는 길이 없어야 한다).
     */
    fun appDidEnterBackground() {
        releasePedals()
        if (isWindowVisible) windowOcclusionDidChange(visible = false)
        flushReportNow()
    }

    /** 앱이 앞으로 돌아왔다 — 화면이 떠 있으면 가림을 풀고, 판 · 로비를 다시 읽는다(돌아오면 상태 다시). */
    fun appDidBecomeActive(screenVisible: Boolean) {
        if (screenVisible) {
            if (isWindowVisible) windowOcclusionDidChange(visible = true) else windowDidShow()
        }
        handleSignal()
    }

    // MARK: 호출 몸통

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
        notice = HillDuelNoticeText.checkConnection
    }

    internal fun noteServerNow(ms: Double?) {
        if (ms == null) return
        val fresh = ms - clock().timeIntervalSince1970 * 1000
        if (!hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startUptime == null) {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    internal fun noteRuby(ruby: Long?) {
        val host = host ?: return
        if (ruby != null && host.rubyBalance != ruby) host.rubyBalance = ruby
    }

    internal fun handle(result: DuelCall<HillDuelActionResponse>?): HillDuelActionResponse? {
        result ?: return null
        return when (result) {
            is DuelCall.Failure -> {
                noteFailure(result.error)
                null
            }
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.serverNowMs ?: response.state?.serverNowMs)
                if (response.status == HillDuelRPCStatus.unsupportedClient) {
                    updateRequired = true
                    doorOpen = false
                }
                if (response.status == HillDuelRPCStatus.versionMismatch) updateRequired = true
                val line = HillDuelNoticeText.status(response.status)
                if (line != null) notice = line else if (response.status == HillDuelRPCStatus.ok) notice = null
                response.state?.let { applyState(it) }
                noteRuby(response.state?.rubyBalance)
                response
            }
        }
    }

    internal suspend fun act(operation: suspend (SupabaseWorkService, String) -> HillDuelActionResponse): HillDuelActionResponse? {
        isWorking = true
        try {
            return handle(perform(operation))
        } finally {
            isWorking = false
        }
    }

    // MARK: 문(규칙 5)

    /** 서버 문을 묻는다(10분 스로틀 — [force] 면 바로). 실패는 문을 건드리지 않는다(PGRST202 만 닫는다 — 서버에 함수가 없다). */
    suspend fun refreshDoor(force: Boolean = false) {
        if (host?.session == null) return
        val now = clock()
        val last = lastDoorCheckAt
        if (!force && last != null && now.timeIntervalSince(last) < doorRecheckSeconds) return
        lastDoorCheckAt = now
        val result = perform { service, token -> service.hillDuelAndroidMinBuild(token) } ?: return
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
                    perform { service, token -> service.hillDuelLobby(token, full) }
                } catch (e: CancellationException) {
                    // 취소로 접힌 로비 — 빚진 다시 읽기는 새 일에 넘긴다(handOffLobby).
                    handOff = owed || lobbyAgain
                    handOffUsers = lobbyAgainWantsUsers || full
                    throw e
                }
                if (result == null) {
                    handOff = owed || lobbyAgain
                    handOffUsers = lobbyAgainWantsUsers || full
                    return
                }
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

    suspend fun applyLobby(response: HillDuelLobbyResponse, users: Boolean) {
        lastLobbyAt = clock()
        noteServerNow(response.serverNowMs)
        if (response.status == HillDuelRPCStatus.unsupportedClient) {
            updateRequired = true
            doorOpen = false
            return
        }
        if (response.status != HillDuelRPCStatus.ok) {
            HillDuelNoticeText.status(response.status)?.let { notice = it }
            return
        }
        serverMissing = false
        if (lobbyLoadFailed) lobbyLoadFailed = false
        if (notice == HillDuelNoticeText.checkConnection) notice = null
        // 맞으면 내리기도 한다 — 앱이 서버보다 먼저 나가면 번호가 잠시 다르고, 서버가 따라온 뒤에도 켜 둔 앱이 잠긴 채 남는다.
        updateRequired = !response.versionsMatchApp
        var next = response
        val previous = lobby
        if (!users && previous != null) {
            // 가벼운 로비(p_users=false)는 사람 · 전적을 싣지 않는다 — 들고 있던 값을 지킨다.
            next = next.copy(
                users = previous.users,
                me = next.me?.copy(wins = previous.me?.wins, losses = previous.me?.losses, draws = previous.me?.draws),
            )
        }
        lobby = next
        duelGroup.noteServerStakes(next.stakes)
        val offered = stakes
        if (offered.isNotEmpty() && selectedStake !in offered) selectedStake = offered.firstOrNull { it > 0 } ?: offered[0]
        noteRuby(next.me?.rubyBalance)
        pruneExpiredInvites()
        for (row in next.me?.incoming ?: emptyList()) {
            val id = row.matchId?.lowercase() ?: continue
            if (id in seenInviteIDs) continue
            // 알림 표면(규칙 5): 문이 닫혀 있거나 차단한 사람이면 부르지 않고 **본 것으로도 안 친다** — 문이 열린 뒤 다음 로비에서 한 번 알린다.
            if (visibleInvites.none { it.matchId == row.matchId }) continue
            seenInviteIDs = seenInviteIDs + id
            onInviteArrived?.invoke(row)
        }
        val active = next.me?.activeMatchId
        if ((match == null || match?.isFinished == true) && active != null && active.lowercase() !in dismissedMatchIDs) {
            refreshState(active)
        }
    }

    /** 만료된 받은 · 보낸 신청을 걷고, 다음 만료에 다시 걷는 타이머를 건다. */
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

    // MARK: 순위

    suspend fun loadRanking() {
        if (host?.session == null || rankingInFlight) return
        if (duelGroup.rankNeedsOptIn) return
        rankingInFlight = true
        val generation = resetGeneration
        val query = duelGroup.rankQuery
        try {
            val result = perform { service, token -> service.hillDuelRanking(token, query) } ?: return
            if (!duelGroup.isCurrentRankQuery(query)) return
            when (result) {
                is DuelCall.Success -> if (result.value.status == HillDuelRPCStatus.ok) {
                    if (rankingUnavailable) rankingUnavailable = false
                    if (ranking != result.value) ranking = result.value
                }
                is DuelCall.Failure -> if (result.error == SupabaseWorkServiceError.DatabaseSchemaMissing) rankingUnavailable = true
            }
        } finally {
            if (generation == resetGeneration) {
                rankingInFlight = false
                if (!duelGroup.isCurrentRankQuery(query)) scope.launch { loadRanking() }
            }
        }
    }

    // MARK: 신청 · 수락

    /** [chosen] 은 [다시 신청]이 넘긴다 — 끝난 판의 판돈(내가 마지막에 고른 값이 아니다). */
    suspend fun challenge(userID: String, chosen: Long? = null) {
        val m = match
        if (m != null && !m.isFinished) return
        if (!doorOpen || !duelsEnabled) return
        val stake = chosen ?: selectedStake
        val response = act { service, token -> service.hillDuelChallenge(token, userID, stake) }
        if (response?.status == HillDuelRPCStatus.ok) loadLobby(users = false)
    }

    suspend fun cancelChallenge() {
        val id = outgoing?.matchId ?: return
        act { service, token -> service.hillDuelCancel(token, id) }
        loadLobby(users = false)
    }

    suspend fun respond(matchID: String, accept: Boolean) {
        if (accept && (!doorOpen || !duelsEnabled)) return
        // 〔판 14 · GGL v2〕 서버가 이미 같은 그룹 사람끼리라 거절한 신청은 수락을 다시 보내지 않는다 — 까닭 한 줄(카드도 [거절]만 그린다).
        if (accept) inviteBlockReason(matchID)?.let { notice = it; return }
        val response = act { service, token -> service.hillDuelRespond(token, matchID, accept) }
        if (accept && response?.status == HillDuelRPCStatus.ok) openWindow()
        if (accept && response?.status == HillDuelRPCStatus.gameBlocked) acceptRefusedIDs = acceptRefusedIDs + matchID.lowercase()
        if (accept && response?.status == HillDuelRPCStatus.gameOff) switchedOffInviteIDs = switchedOffInviteIDs + matchID.lowercase()
        loadLobby(users = false)
    }

    // MARK: 판 상태

    suspend fun refreshState(matchID: String? = null) {
        val id = matchID ?: match?.id ?: return
        val result = perform { service, token -> service.hillDuelState(token, id) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.state?.serverNowMs ?: response.serverNowMs)
                if (response.status == HillDuelRPCStatus.notFound && match?.id == id.lowercase()) {
                    clearMatch()
                    return
                }
                response.state?.let { applyState(it) }
                noteRuby(response.state?.rubyBalance)
            }
        }
    }

    enum class ApplyOutcome { applied, ignored }

    /** 서버 state 한 장을 들인다. 끝난 판은 되살리지 않고, 낮은 seq(늦은 응답)는 버린다 — 끝난 판의 결과는 언제나 받는다. */
    fun applyState(state: HillDuelStatePayload): ApplyOutcome {
        val id = state.matchId?.lowercase() ?: return ApplyOutcome.ignored
        if (id in dismissedMatchIDs) return ApplyOutcome.ignored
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
        val previous = if (current?.id == id) current else null
        // 새 판(규칙 7): 앞 판의 엔진 · 유령 · 보고 · **페달**을 걷는다 — 앞 판에서 누르던 손가락이 새 판 출발에 실리지 않게.
        if (previous == null) resetRun()
        val myID = myUserID
        val seed = state.seed
        val versionsMatch = HillDuelWire.versionsMatchApp(state.terrainVersion, state.physicsVersion)
        var next = HillDuelMatch(
            id = id, stake = state.stake ?: 0, opponentID = (state.opponent?.id ?: "").lowercase(),
            opponentName = HillDuelNoticeText.displayName(state.opponent?.displayName), opponentCharacter = state.opponent?.character,
            opponentAvatarURL = state.opponent?.avatarUrl, seed = seed,
            goalM = state.goalM?.toInt() ?: previous?.goalM ?: 1_000, limitS = state.limitS?.toInt() ?: previous?.limitS ?: 180,
            versionsMatchApp = versionsMatch, startAtServerMs = state.startAtMs, endAtServerMs = state.endAtMs,
            readyDeadlineServerMs = state.readyDeadlineMs, meReady = state.me?.ready ?: false, opponentReady = state.opponent?.ready ?: false,
            mySeq = maxOf(state.me?.seq ?: 0, previous?.mySeq ?: 0), myServerDist = (state.me?.distM ?: 0).toInt(),
            myServerOut = state.me?.outAtMs != null, myServerGoal = state.me?.goalAtMs != null,
            opponentServerDist = maxOf((state.opponent?.distM ?: 0).toInt(), previous?.opponentServerDist ?: 0),
            // 상대 끝은 줄지 않는다(거리처럼) — 결승 직후 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)가 끝을 지우면 끝 장을 놓친 판에서
            // 상대가 '달림'으로 돌아가 '연결 확인 중'이 다시 떴다(12-07 검토 F1 경계 · 맥 42bf9774).
            opponentGoal = state.opponent?.goalAtMs != null || (previous?.opponentGoal ?: false),
            opponentOut = state.opponent?.outAtMs != null || (previous?.opponentOut ?: false),
            reportMs = state.reportMs ?: 1_000, checkpointMs = state.checkpointMs ?: 3_000, frameMs = state.frameMs ?: 200,
            isFinished = state.isFinished, otherDevice = state.isOtherDevice, frameTopic = state.frames?.activeTopic,
        )
        if (state.isFinished) {
            val outcome = outcome(state.result, state.winner, myID)
            val stake = state.stake ?: 0
            next = next.copy(
                outcome = outcome, endReason = state.endReason,
                // H3: 끝난 판의 남은 시간은 판이 끝난 시각의 판 시계 — 서버 finished_at, 없으면 이 앱이 끝을 처음 본 서버 지금(같은 판이면 앞 값).
                finishedAtServerMs = state.finishedAtMs ?: previous?.finishedAtServerMs ?: estimatedServerNowMs,
                finalMe = (state.final?.meM ?: state.me?.distM)?.toInt(),
                finalOpponent = (state.final?.opponentM ?: state.opponent?.distM)?.toInt(),
                rubyDelta = if (outcome != null && state.endReason?.isVoidLike != true) {
                    when (outcome) {
                        HillDuelOutcome.win -> stake
                        HillDuelOutcome.loss -> -stake
                        HillDuelOutcome.draw -> 0
                    }
                } else 0,
            )
        }
        match = next
        if (game == null && state.isActive && seed != null && versionsMatch && !next.otherDevice) {
            val engine = HillGame(seed.toULong(), HillGame.Mode.Duel(goalMeters = next.goalM, limitTicks = next.limitTicks), course)
            fedUnits = 0
            engine.setControls(gasHeld, brakeHeld)
            game = engine
            // 다시 켬 표시(G2) — 이 앱은 아직 보고를 안 냈는데(번호 0) 서버엔 내 보고가 있고 내 판이 안 끝났다.
            resumedRun = next.mySeq > 0 && lastSentSeq == 0L && !next.myServerOut && !next.myServerGoal
            resumeUnits = null
            resumeJudged = false
            stoppedByRestart = false
            resumedAfterTimeUp = false
        }
        val start = state.startAtMs
        if (start != null && startUptime == null) {
            val localStartMs = start - serverClockOffsetMs
            startUptime = uptime() + (localStartMs - clock().timeIntervalSince1970 * 1000) / 1000
        }
        if (state.isActive && id !in startedSeen) {
            startedSeen = startedSeen + id
            val windowWasCurrent = isWindowVisible && !isWindowOccluded
            onMatchStarted?.invoke(next)
            if (!windowWasCurrent) onAttention?.invoke(HillDuelAttention.MatchStarted(id, next.opponentName))
        }
        if (state.isFinished) {
            // G1: 끝난 판은 이 뒤로 뒤의 판 그림(엔진 · 유령) · 남은 시간이 멈춘다([catchUpEngine] · [advanceGhost] 가 끝난 판을 더 밀지 않는다).
            closeFrames()
            releasePedals()
            if (previous?.isFinished != true && id !in finishedSeen) {
                finishedSeen = finishedSeen + id
                if (state.endReason != HillDuelEndReason.void) onMatchFinished?.invoke()
            }
        } else {
            // 규칙 4: 서버가 방송을 끄면(frames null) 채널을 닫는다 — 다시 켜면 [openFramesIfNeeded] 가 연다.
            // 접어 둔 방송(정책 거절 · 잇단 실패)도 서버가 한 번 끄면 풀린다 — 다시 켜졌을 때 열어 본다.
            if (next.frameTopic == null) {
                if (frameTopicOpen != null) closeFrames() else clearFramesGiveUp()
            }
            openFramesIfNeeded()
            ensureLoop()
        }
        syncHoldingActivity()
        return ApplyOutcome.applied
    }

    suspend fun resign() {
        val m = match ?: return
        if (m.isFinished) return
        val id = m.id
        act { service, token -> service.hillDuelResign(token, id) }
    }

    fun backToLobby() {
        match?.let { dismissedMatchIDs = dismissedMatchIDs + it.id }
        clearMatch()
        scope.launch { loadLobby(users = true) }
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

    internal fun resetRun() {
        game = null
        ghost = HillDuelGhost()
        startUptime = null
        fedUnits = 0
        gasHeld = false
        brakeHeld = false
        reportTicket += 1
        reportInFlight = false
        reportSentUptime = null
        reportInFlightIsReady = false
        statePollTicket += 1
        statePollSentUptime = null
        readySent = false
        lastSentSeq = 0
        lastReportUptime = Double.NEGATIVE_INFINITY
        endReportSent = false
        reportFailures = 0
        lastFinalPollUptime = Double.NEGATIVE_INFINITY
        frameSeq = 0
        lastFrameUptime = Double.NEGATIVE_INFINITY
        endedUptime = null
        resumedRun = false
        resumeUnits = null
        resumeJudged = false
        stoppedByRestart = false
        resumedAfterTimeUp = false
        connectionTrouble = false
        closeFrames()
    }

    // MARK: 신호(초인종) · 폴링

    /** 'hill_duel' 초인종 — 판이면 state, 그다음 로비(문이 열렸거나 판이 있거나 화면이 보일 때만), 보낸 신청이 있으면 그 판 state. 겹치면 하나로 모은다. */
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

    /** 실시간이 (다시) 붙었다 — 문을 다시 묻고 신호 한 번(끊긴 사이 온 신청 · 시작을 따라잡는다). */
    fun realtimeDidJoin() {
        if (host?.session == null) return
        scope.launch {
            refreshDoor()
            handleSignal()
        }
    }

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
    private suspend fun outsidePolling(body: suspend HillDuelStore.() -> Unit) {
        scope.launch { body() }.join()
    }

    /** 판 밖 폴링 한 걸음: 보낸 신청 state(3초) · 로비(20초). 판 중에는 판 루프가 맡는다. */
    suspend fun pollTick(now: SwiftDate) {
        if (!isWindowVisible || isWindowOccluded || host?.session == null) return
        val m = match
        if (m != null && !m.isFinished) return
        val out = outgoing
        val lastOut = lastOutgoingPollAt
        if (out?.matchId != null && (lastOut == null || now.timeIntervalSince(lastOut) >= outgoingPollSeconds)) {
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

    fun reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        clearMatch()
        releasePedals()
        lobby = null
        ranking = null
        rankingUnavailable = false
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
        rankingInFlight = false
        seenInviteIDs = emptySet()
        finishedSeen = emptySet()
        startedSeen = emptySet()
        dismissedMatchIDs = emptySet()
        lastLobbyAt = null
        lastOutgoingPollAt = null
        lastDoorCheckAt = null
        hasClockOffset = false
        duelGroup.reset()
    }
}
