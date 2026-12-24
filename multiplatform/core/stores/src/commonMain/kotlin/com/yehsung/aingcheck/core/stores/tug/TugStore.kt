// 원본: Sources/CheckCore/TugStore.swift · TugStoreGame.swift @ 4df0b18a(feat/aing-tug — 아잉 줄다리기 1:1) — Android
//
// 아잉 줄다리기 스토어(tug/SPEC.md §3) — 로비 · 신청 · 서버 판(보고 · 방송) · 연습판(TugBot).
// 규약(1:1 대결 스토어 다섯 규칙 — 맥 TugStore 와 같다):
//  ① 서버 권위 — 승패 · 루비는 서버 state 만. 판 중 내 줄 힘은 내 누름 장부로 곧바로, 상대 힘은 방송(표시 전용) · 보고 응답 중 긴 쪽.
//  ② 판 시계는 **단조 시계**([uptime]). 시작 시각은 서버 `start_at_ms` 를 처음 안 순간 한 번 단조 시각으로 굳힌다.
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 끝난 판의 진행 중 응답은 버린다([applyState]).
//  ④ 화면이 보이고 안 가려졌을 때만 판 밖 폴링(로비 20초 · 보낸 신청 3초). 판 중 조회는 보고 응답이 대신한다. 초인종('tug')은 조회 한 번.
//  ⑤ 화면 밖 표면(허브 배지)은 [visibleInvites] 하나만 읽는다. 만료는 스토어 타이머가 걷는다.
//  ⑥ 문구는 [TugNoticeText] 한 곳.
// Kotlin 이식(1:1 길건너 Kotlin 스토어와 같다): Swift `@MainActor` = [scope] 한 곳 · `Task {}` = [scope] launch · `@Observable` = mutableStateOf.
// 판 장부(누름 · 시작 시각)는 관찰 대상이 아니다 — 판 화면은 프레임마다 [snapshot] 한 장을 다시 읽는다.
package com.yehsung.aingcheck.core.stores.tug

import com.yehsung.aingcheck.core.stores.games.resolveNotice
import com.yehsung.aingcheck.core.stores.games.localBlock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.net.realtime.RealtimeJoinRejection
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.net.tugCancel
import com.yehsung.aingcheck.core.net.tugChallenge
import com.yehsung.aingcheck.core.net.tugLobby
import com.yehsung.aingcheck.core.net.tugRanking
import com.yehsung.aingcheck.core.net.tugReport
import com.yehsung.aingcheck.core.net.tugResign
import com.yehsung.aingcheck.core.net.tugRespond
import com.yehsung.aingcheck.core.net.tugState
import com.yehsung.aingcheck.core.rules.tug.TugBot
import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.rules.tug.TugPressLog
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TugActionResponse
import com.yehsung.aingcheck.core.wire.games.TugEndReason
import com.yehsung.aingcheck.core.wire.games.TugInviteRow
import com.yehsung.aingcheck.core.wire.games.TugLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TugPeerRow
import com.yehsung.aingcheck.core.wire.games.TugRPCStatus
import com.yehsung.aingcheck.core.wire.games.TugRankingResponse
import com.yehsung.aingcheck.core.wire.games.TugStatePayload
import com.yehsung.aingcheck.core.wire.games.TugUserRow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random
import kotlin.time.TimeSource

/** 네트워크 · 세션 · 루비 미러를 빌리는 곳 — 다른 1:1 대결과 같은 문(Swift `typealias TugStoreHost = GomokuStoreHost`). */
typealias TugStoreHost = GomokuStoreHost

/** 화면 단계. */
enum class TugScreen { lobby, waiting, countdown, playing, finished }

enum class TugOutcome { win, loss, draw }

/** 판 하나(서버 판 · 연습판 공통) — 화면은 [TugStore.snapshot] 으로 읽는다. */
data class TugMatch(
    val id: String,
    val isPractice: Boolean = false,
    val practiceLevel: TugBotLevel? = null,
    val stake: Long = 0,
    val opponentID: String,
    val opponentName: String,
    val opponentCharacter: String? = null,
    val startAtServerMs: Double? = null,
    val readyDeadlineServerMs: Double? = null,
    val meReady: Boolean = false,
    val opponentReady: Boolean = false,
    val mySeq: Int = 0,
    val myServerHits: List<Int?> = emptyList(),
    val myServerExtras: List<Int> = emptyList(),
    val opponentHits: List<Int?> = emptyList(),
    val opponentExtras: List<Int> = emptyList(),
    val isFinished: Boolean = false,
    val outcome: TugOutcome? = null,
    val endReason: TugEndReason? = null,
    val finalPos: Int? = null,
    val decidedBeat: Int? = null,
    val rubyDelta: Long? = null,
    val otherDevice: Boolean = false,
    val frameTopic: String? = null,
    /** 세 판 두 판 — 판 수(옛 판 1) · 지금 판(1 부터) · 끝난 판들(내 쪽) · 그 판들의 줄 자리(내 쪽 +). */
    val rounds: Int = 1,
    val roundNo: Int = 1,
    val roundResults: List<TugOutcome> = emptyList(),
    val roundPos: List<Int> = emptyList(),
) {
    /** 이긴 판 · 진 판 수(점수 '1 : 0'). */
    val myRoundWins: Int get() = roundResults.count { it == TugOutcome.win }
    val opponentRoundWins: Int get() = roundResults.count { it == TugOutcome.loss }

    companion object {
        const val practicePrefix = "ai-"
    }
}

/** 화면 한 장(프레임마다). */
data class TugSnapshot(
    val screen: TugScreen = TugScreen.lobby,
    /** 카운트다운 남은 초(카운트다운 아니면 null). */
    val countdown: Double? = null,
    /** 판 시작 뒤 ms(시작 전 음수 · 모르면 null). */
    val elapsedMs: Int? = null,
    /** 남은 초(판 중). */
    val remainingSeconds: Int? = null,
    /** 지금 박자 번호와 그 박자까지의 가까움(0 = 먼 곳 · 1 = 박자 정각) — '영차' 원. */
    val beatIndex: Int? = null,
    val beatCloseness: Double = 0.0,
    /** 줄 자리(내 쪽 +, −15 … 15). */
    val position: Int = 0,
    val lastGrade: TugRules.Grade? = null,
    val lastGradeBeat: Int? = null,
    val myPower: Int = 0,
    val opponentPower: Int = 0,
    /** 시간이 끝났거나 결판이 보여 서버 결과를 기다린다. */
    val waitingForResult: Boolean = false,
    /** 세 판 두 판 — 판 수 · 지금 판 · 점수(내 쪽 · 상대 쪽) · 판 사이 쉼인가 · 방금 끝난 판(쉼 동안 '1 : 0' 과 함께 보인다). */
    val rounds: Int = 1,
    val roundNo: Int = 1,
    val myRoundWins: Int = 0,
    val opponentRoundWins: Int = 0,
    val isRoundBreak: Boolean = false,
    val lastRoundOutcome: TugOutcome? = null,
    /** 새 화면(디자인 확정 #d_GyLV4nDDYMBE ⑦) — 끝난 박자들의 내 이름표(박자 점 줄) · 마지막 박자의 힘 글(아잉이 머리 위). */
    val beatGrades: List<TugRules.Grade> = emptyList(),
    val myLastLabel: String? = null,
    val opponentLastLabel: String? = null,
    val opponentLastGrade: TugRules.Grade? = null,
)

/** (hits, extras) 한 벌. */
data class TugArrays(val hits: List<Int?>, val extras: List<Int>)

class TugStore(
    host: TugStoreHost? = null,
    /** 이 스토어의 일이 도는 곳(Swift `@MainActor`). 앱은 메인, 시험은 시험 디스패처. */
    val scope: CoroutineScope,
    /** 벽시계(로비 스로틀 · 서버 시각 환산). 조립 지점이 넣는다. */
    var clock: () -> SwiftDate,
) {
    var host: TugStoreHost? = host
        private set

    fun attach(host: TugStoreHost) {
        this.host = host
    }

    companion object {
        /** 보고 · 끝난 뒤 조회 간격(초) — 서버 `tug_report_ms` 와 같다. */
        const val reportSeconds: Double = 1.0
        /** 방송이 끊기면 다시 여는 횟수. */
        const val frameRetryLimit: Int = 3

        fun outcome(result: String?, winner: String?, myID: String?): TugOutcome? {
            result ?: return null
            if (result == "draw") return TugOutcome.draw
            val w = winner ?: return null
            myID ?: return null
            return if (w.lowercase() == myID) TugOutcome.win else TugOutcome.loss
        }

        /** 규칙 값이 이 앱의 TugRules 와 같은가(다르면 서버가 규칙을 바꾼 것 — 이 앱으로는 두지 않는다). */
        fun rulesMatchApp(response: TugLobbyResponse): Boolean =
            (response.beats ?: TugRules.beats.toLong()) == TugRules.beats.toLong() &&
                (response.line ?: TugRules.line.toLong()) == TugRules.line.toLong() &&
                (response.durationMs ?: TugRules.durationMs.toLong()) == TugRules.durationMs.toLong()

        private fun Long.clampedInt(): Int = coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt()
        internal fun ints(values: List<Long?>?): List<Int?> = values?.map { it?.clampedInt() } ?: emptyList()
        internal fun intsNonNull(values: List<Long>?): List<Int> = values?.map { it.clampedInt() } ?: emptyList()
    }

    // MARK: 관찰 상태

    var lobby: TugLobbyResponse? by mutableStateOf(null)
        internal set
    /** 결과가 뜬 뒤 1초 잠금([다시 신청] — `games/DuelRematch.kt`). */
    val resultLock: com.yehsung.aingcheck.core.stores.games.DuelResultLock = com.yehsung.aingcheck.core.stores.games.DuelResultLock()

    private var matchCell: TugMatch? by mutableStateOf(null)
    var match: TugMatch?
        get() = matchCell
        internal set(value) {
            matchCell = value
            resultLock.note(value?.id, value?.isFinished == true)
        }
    var ranking: TugRankingResponse? by mutableStateOf(null)
        internal set
    /** 〔판 14 · 그룹 게임 잠그기〕 조립이 채우는 막힘 문(서버 거절의 그룹 이름 · 다시 읽기 · 연습판 가드). 없으면 판 13 그대로. */
    var gameBlockHook: com.yehsung.aingcheck.core.stores.games.GameBlockHook? = null

    private var noticeText: String? by mutableStateOf(null)

    /** 안내 한 줄. 〔판 14〕 서버 `game_blocked` 글은 쓰는 순간 내 그룹 이름으로 바뀌고 막힘을 다시 읽는다(다른 게임의 setNotice 와 같은 문). */
    var notice: String?
        get() = noticeText
        internal set(value) { noticeText = gameBlockHook.resolveNotice(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.tug, value) }
    var isWorking: Boolean by mutableStateOf(false)
        internal set
    var updateRequired: Boolean by mutableStateOf(false)
        internal set
    var serverMissing: Boolean by mutableStateOf(false)
        internal set
    var isWindowVisible: Boolean by mutableStateOf(false)
        internal set
    var isWindowOccluded: Boolean by mutableStateOf(false)
        internal set
    var connectionTrouble: Boolean by mutableStateOf(false)
        internal set
    /** 서버 시각 − 기기 시각(ms). */
    var serverClockOffsetMs: Double = 0.0
        internal set

    var hiddenPeerIDs: Set<String> by mutableStateOf(emptySet())
    var selectedStake: Long by mutableStateOf(3)
    var practiceLevel: TugBotLevel by mutableStateOf(TugBotLevel.normal)

    // 앱이 잇는 문
    var presentWindow: (() -> Unit)? = null
    var onMatchFinished: (() -> Unit)? = null
    var onInviteArrived: ((TugInviteRow) -> Unit)? = null
    var onMatchStarted: ((TugMatch) -> Unit)? = null

    var lobbyPollSeconds: Double = 20.0
    var outgoingPollSeconds: Double = 3.0
    var loopStepSeconds: Double = 0.05
    var practiceSeed: () -> ULong = { Random.nextLong(1, Long.MAX_VALUE).toULong() }
    /** 방송 소켓 문(시험이 스텁을 끼운다 · 조립 지점이 실시간 스위치를 따라 넣는다). */
    var makeFrameChannel: () -> TugFrameChannel? = { null }

    private val monotonic = TimeSource.Monotonic.markNow()

    /** **단조 시계**(초). */
    var uptime: () -> Double = { monotonic.elapsedNow().inWholeNanoseconds / 1e9 }

    // 판 장부(관찰 대상 아님 — 화면은 snapshot 으로 읽는다)
    var pressLog: TugPressLog = TugPressLog()
        internal set
    /** 판 시작의 단조 시각(초). 처음 안 순간 굳힌다. */
    var startUptime: Double? = null
        internal set
    var practicePresses: List<Int> = emptyList()
        internal set
    private var loopJob: Job? = null
    var reportInFlight = false
        private set
    private var readySent = false
    var lastReportUptime: Double = Double.NEGATIVE_INFINITY
        internal set
    var lastReportedBeats: Int = -1
        internal set
    private var reportFailures = 0
    private var lastFinalPollUptime: Double = Double.NEGATIVE_INFINITY
    private var lastFrameBeats = -1
    /** 연습판 판 결과(신청자 = 나 쪽 · 서버 판정 꼴) — 세 판 승부를 앱이 혼자 센다. */
    private var practiceRoundResults: List<TugRules.Result> = emptyList()
    private var practiceBaseSeed: ULong = 0u
    private var frameChannel: TugFrameChannel? = null
    private var frameTopicOpen: String? = null
    private var frameRetries = 0

    var resetGeneration: Int = 0
        internal set
    private var pollJob: Job? = null
    private var signalRunning = false
    private var signalAgain = false
    private val seenInviteIDs = mutableSetOf<String>()
    private val finishedSeen = mutableSetOf<String>()
    private val startedSeen = mutableSetOf<String>()
    private val dismissedMatchIDs = mutableSetOf<String>()
    private var lastLobbyAt: SwiftDate? = null
    private var lastOutgoingPollAt: SwiftDate? = null
    private var inviteExpiryJob: Job? = null
    private var hasClockOffset = false

    // MARK: 파생

    val myUserID: String? get() = host?.session?.userID?.lowercase()

    /**
     * G §8-17 #1(Android): 이 빌드가 판돈 대결의 **신청 · 수락**을 내는가(앱 구성 깃발 `duelsEnabled`, 기본 꺼짐 — 다른 1:1 Kotlin 스토어와 같다).
     * 꺼진 빌드는 연습판 · 로비 · 순위 · 거절 · 취소만 된다.
     */
    val duelsEnabled: Boolean get() = host?.appConfig?.duelsEnabled ?: false

    /** 받은 신청(로비 · 허브 배지가 모두 이것 하나). 지금 내 판 · 차단한 사람은 뺀다. */
    val visibleInvites: List<TugInviteRow>
        get() {
            val current = match?.id?.lowercase()
            return (lobby?.me?.incoming ?: emptyList()).filter { row ->
                val id = row.matchId?.lowercase() ?: return@filter false
                if (current != null && id == current) return@filter false
                val from = row.from?.id?.lowercase()
                from == null || !hiddenPeerIDs.contains(from)
            }
        }
    val hasIncomingInvite: Boolean get() = visibleInvites.isNotEmpty()

    /**
     * 신청 줄 얼굴의 사진 주소 — 줄이 실었으면 그것, 아니면 로비 사람 목록의 같은 사람(게임 화면 얼굴은 사진을 넘긴다 — 같은 사람이 로비에선 사진,
     * 신청 줄에선 캐릭터로 갈리지 않게).
     */
    fun photoURL(peer: TugPeerRow?): String? {
        peer ?: return null
        peer.avatarUrl?.let { return it }
        val id = peer.id?.lowercase() ?: return null
        return lobby?.users?.firstOrNull { it.id?.lowercase() == id }?.avatarUrl
    }
    val outgoing: TugInviteRow? get() = lobby?.me?.outgoing

    /** 신청할 사람(차단한 사람은 뺀다). */
    val visibleUsers: List<TugUserRow>
        get() = (lobby?.users ?: emptyList()).filter { row ->
            val id = row.id?.lowercase() ?: return@filter false
            !hiddenPeerIDs.contains(id)
        }.sortedBy { it.gameBlocked == true } // 〔판 14 · §6-1〕 이 게임을 못 하는 사람은 빼지 않고 맨 뒤로(나머지 차례는 서버 그대로)
    val stakes: List<Long> get() = lobby?.stakes ?: listOf(3, 5, 10)
    val estimatedServerNowMs: Double get() = clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs
    /** 판 중(카운트다운 · 판)인가 — 앱이 다른 알림을 미룰 때 본다. */
    val isPlayingNow: Boolean
        get() {
            val screen = snapshot(uptime()).screen
            return screen == TugScreen.countdown || screen == TugScreen.playing
        }
    /** 사람과의 판을 들고 있다(한 사람 한 판 — 다른 게임 입구를 막는 근거). 연습판 · 끝난 판은 아니다. */
    val hasLiveMatch: Boolean get() = match?.let { !it.isPractice && !it.isFinished } ?: false

    // MARK: 화면(폰은 화면 = 창)

    fun openWindow() {
        presentWindow?.invoke()
        windowDidShow()
    }

    fun windowDidShow() {
        val reshownWhileOccluded = isWindowVisible && isWindowOccluded
        isWindowVisible = true
        if (!reshownWhileOccluded) isWindowOccluded = false
        startPolling()
        scope.launch { refreshAll() }
        ensureLoop()
    }

    fun windowDidHide() {
        isWindowVisible = false
        isWindowOccluded = false
        stopPolling()
    }

    /** 화면을 떠났다 — **떠나기는 기권이 아니다**(판은 계속 흐르고 보고도 간다). 끝난 판 · 연습판은 접는다. */
    fun windowDidClose() {
        isWindowVisible = false
        isWindowOccluded = false
        stopPolling()
        match?.let { if (it.isFinished || it.isPractice) backToLobby() }
    }

    fun windowOcclusionDidChange(visible: Boolean) {
        isWindowOccluded = !visible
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

    private fun noteFailure(error: Throwable) {
        if (error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
            serverMissing = true
            notice = TugNoticeText.serverMissing
        } else {
            notice = TugNoticeText.checkConnection
        }
    }

    /** 서버 시계 보정 — 판 시작을 굳힌 뒤에는 250ms 넘게 어긋날 때만 다시 잰다(박자를 흔들지 않게). */
    internal fun noteServerNow(ms: Double?) {
        ms ?: return
        val fresh = ms - clock().timeIntervalSince1970 * 1000
        if (!hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startUptime == null) {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    private fun handle(result: DuelCall<TugActionResponse>?): TugActionResponse? {
        return when (result) {
            null -> null
            is DuelCall.Failure -> {
                noteFailure(result.error)
                null
            }
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.serverNowMs ?: response.state?.serverNowMs)
                if (response.status == TugRPCStatus.unsupportedClient) updateRequired = true
                val line = TugNoticeText.status(response.status)
                if (line != null) notice = line else if (response.status == TugRPCStatus.ok) notice = null
                response.state?.let { applyState(it) }
                response.state?.rubyBalance?.let { ruby -> host?.let { if (it.rubyBalance != ruby) it.rubyBalance = ruby } }
                response
            }
        }
    }

    private suspend fun act(operation: suspend (SupabaseWorkService, String) -> TugActionResponse): TugActionResponse? {
        isWorking = true
        try {
            return handle(perform(operation))
        } finally {
            isWorking = false
        }
    }

    // MARK: 로비

    suspend fun refreshAll() {
        refreshLobby()
        val m = match
        if (m != null && !m.isPractice && !m.isFinished) refreshState(m.id)
    }

    suspend fun refreshLobby(users: Boolean = true) {
        val result = perform { service, token -> service.tugLobby(token, users) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                lastLobbyAt = clock()
                noteServerNow(response.serverNowMs)
                if (response.status == TugRPCStatus.unsupportedClient) {
                    updateRequired = true
                    return
                }
                if (response.status != TugRPCStatus.ok) return
                serverMissing = false
                if (!rulesMatchApp(response)) updateRequired = true
                var next = response
                // 가벼운 로비는 사람 목록 · 전적을 덮지 않는다.
                val previous = lobby
                if (!users && previous != null) {
                    next = next.copy(
                        users = previous.users,
                        me = next.me?.copy(wins = previous.me?.wins, losses = previous.me?.losses, draws = previous.me?.draws),
                    )
                }
                lobby = next
                next.stakes?.let { s -> if (!s.contains(selectedStake)) selectedStake = s.firstOrNull { it > 0 } ?: 3 }
                next.me?.rubyBalance?.let { ruby -> host?.let { if (it.rubyBalance != ruby) it.rubyBalance = ruby } }
                pruneExpiredInvites()
                for (row in next.me?.incoming ?: emptyList()) {
                    val id = row.matchId?.lowercase() ?: continue
                    if (seenInviteIDs.add(id) && visibleInvites.any { it.matchId == row.matchId }) onInviteArrived?.invoke(row)
                }
                val active = next.me?.activeMatchId
                if ((match == null || match?.isFinished == true) && active != null && !dismissedMatchIDs.contains(active.lowercase())) {
                    refreshState(active)
                }
            }
        }
    }

    /** 만료된 받은 신청을 목록에서 걷고, 남은 것 가운데 가장 이른 만료에 다시 깨어난다(화면이 닫혀 있어도). */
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
        val wait = max(0.05, (next - nowMs) / 1000 + 0.25)
        val generation = resetGeneration
        inviteExpiryJob = scope.launch {
            delay((wait * 1000).toLong())
            if (resetGeneration == generation) pruneExpiredInvites()
        }
    }

    /** 허브가 열릴 때(20초 스로틀) — 가벼운 로비로 받은 신청만 따라잡는다. */
    fun refreshLobbyIfStale() {
        if (host?.session == null) return
        val last = lastLobbyAt
        if (last != null && clock().timeIntervalSince(last) <= lobbyPollSeconds) return
        lastLobbyAt = clock()
        scope.launch { refreshLobby(users = false) }
    }

    suspend fun loadRanking(scope: String? = null) {
        val result = perform { service, token -> service.tugRanking(token, scope) } ?: return
        if (result is DuelCall.Success && result.value.status == TugRPCStatus.ok) ranking = result.value
    }

    // MARK: 신청

    /** [chosen] 은 [다시 신청]이 넘긴다 — 끝난 판의 판돈(내가 마지막에 고른 값이 아니다). */
    suspend fun challenge(userID: String, chosen: Long? = null) {
        if (!duelsEnabled) return
        val m = match
        if (!(m == null || m.isFinished || m.isPractice)) return
        val stake = chosen ?: selectedStake
        val response = act { service, token -> service.tugChallenge(token, userID, stake) }
        if (response?.status == TugRPCStatus.ok) refreshLobby(users = false)
    }

    suspend fun cancelChallenge() {
        val id = outgoing?.matchId ?: return
        act { service, token -> service.tugCancel(token, id) }
        refreshLobby(users = false)
    }

    /** 받은 신청 수락 · 거절. 수락이면 화면을 연다. */
    suspend fun respond(matchID: String, accept: Boolean) {
        if (accept && !duelsEnabled) return
        if (accept) {
            practicePresses = emptyList()
            if (match?.isPractice == true) clearMatch()
        }
        val response = act { service, token -> service.tugRespond(token, matchID, accept) }
        if (accept && response?.status == TugRPCStatus.ok) openWindow()
        refreshLobby(users = false)
    }

    // MARK: 판

    suspend fun refreshState(matchID: String? = null) {
        val id = matchID ?: match?.id ?: return
        if (id.startsWith(TugMatch.practicePrefix)) return
        val result = perform { service, token -> service.tugState(token, id) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.state?.serverNowMs)
                if (response.status == TugRPCStatus.notFound && match?.id == id) {
                    clearMatch()
                    return
                }
                response.state?.let { applyState(it) }
            }
        }
    }

    enum class ApplyOutcome { applied, ignored }

    /** 서버 state 적용(가드 ③). 연습판 · 닫힌 신청은 판으로 받지 않는다. */
    fun applyState(state: TugStatePayload): ApplyOutcome {
        val id = state.matchId?.lowercase() ?: return ApplyOutcome.ignored
        if (id.startsWith(TugMatch.practicePrefix) || dismissedMatchIDs.contains(id)) return ApplyOutcome.ignored
        if (state.isPending || state.isClosedInvite) {
            if (match?.id == id && state.isClosedInvite) clearMatch()
            return ApplyOutcome.ignored
        }
        val myID = myUserID
        val current = match
        val serverSeq = (state.me?.seq ?: 0).toInt()
        if (current != null && current.id == id) {
            if (current.isFinished && !state.isFinished) return ApplyOutcome.ignored
            if (serverSeq < current.mySeq && !state.isFinished) return ApplyOutcome.ignored
            // 세 판 두 판: 앞 판의 늦은 응답은 버린다(판 번호는 줄지 않는다).
            if (state.currentRound < current.roundNo && !state.isFinished) return ApplyOutcome.ignored
        } else if (current != null && !current.isFinished && !current.isPractice && !state.isFinished) {
            // 다른 진행 중 판이 이미 있다 — 늦게 온 옛 판 응답은 받지 않는다.
            if (current.id != id && !state.isActive) return ApplyOutcome.ignored
        }
        val previous = if (match?.id == id) match else null
        if (previous == null) {
            pressLog = TugPressLog()
            startUptime = null
            readySent = false
            lastReportedBeats = -1
            lastReportUptime = Double.NEGATIVE_INFINITY
            lastFrameBeats = -1
            reportFailures = 0
            connectionTrouble = false
            closeFrames()
        } else if (state.currentRound > previous.roundNo && !state.isFinished) {
            // 다음 판 — 누름 장부 · 시작 시각 · 보고 셈을 새로(방송 소켓은 같은 토픽이라 그대로 둔다). 준비는 첫 판만.
            pressLog = TugPressLog()
            startUptime = null
            lastReportedBeats = -1
            lastReportUptime = Double.NEGATIVE_INFINITY
            lastFrameBeats = -1
            lastFinalPollUptime = Double.NEGATIVE_INFINITY
        }
        val sameRound = previous != null && previous.roundNo == state.currentRound
        // 상대 박자: 응답 값과 이미 가진 값(방송) 가운데 앞부분이 맞는 긴 쪽 — 같은 판일 때만(다음 판은 응답 값부터).
        val serverHits = ints(state.opponent?.hits)
        val serverExtras = intsNonNull(state.opponent?.extras)
        val heldHits = if (sameRound) previous?.opponentHits ?: emptyList() else emptyList()
        val heldExtras = if (sameRound) previous?.opponentExtras ?: emptyList() else emptyList()
        val keepHeld = heldHits.size > serverHits.size && heldHits.take(serverHits.size) == serverHits
        var next = TugMatch(
            id = id, stake = state.stake ?: 0, opponentID = (state.opponent?.id ?: "").lowercase(),
            opponentName = TugNoticeText.displayName(state.opponent?.displayName), opponentCharacter = state.opponent?.character,
            startAtServerMs = state.startAtMs, readyDeadlineServerMs = state.readyDeadlineMs,
            meReady = state.me?.ready ?: false, opponentReady = state.opponent?.ready ?: false, mySeq = serverSeq,
            myServerHits = ints(state.me?.hits), myServerExtras = intsNonNull(state.me?.extras),
            opponentHits = if (keepHeld) heldHits else serverHits, opponentExtras = if (keepHeld) heldExtras else serverExtras,
            isFinished = state.isFinished, otherDevice = state.isOtherDevice, frameTopic = state.frames?.activeTopic,
            rounds = maxOf(1L, state.rounds ?: 1L).toInt(), roundNo = state.currentRound,
            roundResults = (state.roundResults ?: emptyList()).mapNotNull {
                when (it) { "me" -> TugOutcome.win; "op" -> TugOutcome.loss; "draw" -> TugOutcome.draw; else -> null }
            },
            roundPos = (state.roundPos ?: emptyList()).map { it.toInt() },
        )
        if (state.isFinished) {
            val outcome = outcome(state.result, state.winner, myID)
            val stake = state.stake ?: 0
            next = next.copy(
                outcome = outcome, endReason = state.endReason, finalPos = state.final?.pos?.toInt(),
                decidedBeat = state.final?.decidedBeat?.toInt(),
                rubyDelta = if (outcome != null && state.endReason != TugEndReason.noShow && state.endReason != TugEndReason.void) {
                    when (outcome) {
                        TugOutcome.win -> stake
                        TugOutcome.loss -> -stake
                        TugOutcome.draw -> 0
                    }
                } else {
                    0
                },
            )
        }
        match = next
        val start = state.startAtMs
        if (start != null && startUptime == null) {
            val localStartMs = start - serverClockOffsetMs
            startUptime = uptime() + (localStartMs - clock().timeIntervalSince1970 * 1000) / 1000
        }
        if (state.isActive && startedSeen.add(id)) onMatchStarted?.invoke(next)
        if (state.isFinished) {
            closeFrames()
            if (previous?.isFinished != true && finishedSeen.add(id) && state.endReason != TugEndReason.void) onMatchFinished?.invoke()
        } else {
            openFramesIfNeeded()
            ensureLoop()
        }
        return ApplyOutcome.applied
    }

    /** 거짓 = 서버에 닿지 못해 판이 그대로다 — 화면이 까닭을 말한다(탱크 · 아이폰 1.0.32 와 같은 규칙 · 기권할 것이 없으면 참). */
    suspend fun resign(): Boolean {
        val m = match ?: return true
        if (m.isFinished) return true
        if (m.isPractice) {
            finishPractice(TugOutcome.loss, TugEndReason.resign, snapshot(uptime()).position)
            return true
        }
        val id = m.id
        act { service, token -> service.tugResign(token, id) }
        val now = match ?: return true
        return now.id != id || now.isFinished || now.otherDevice
    }

    /** 끝난 판 화면 → 로비. */
    fun backToLobby() {
        match?.let { dismissedMatchIDs.add(it.id) }
        clearMatch()
        scope.launch { refreshLobby() }
    }

    internal fun clearMatch() {
        loopJob?.cancel()
        loopJob = null
        closeFrames()
        match = null
        pressLog = TugPressLog()
        startUptime = null
        practicePresses = emptyList()
        practiceRoundResults = emptyList()
        readySent = false
        connectionTrouble = false
    }

    // MARK: 초인종 · 폴링

    /** 실시간 'tug' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더). */
    fun handleSignal() {
        if (host?.session == null) return
        if (signalRunning) {
            signalAgain = true
            return
        }
        signalRunning = true
        scope.launch {
            try {
                do {
                    signalAgain = false
                    val m = match
                    if (m != null && !m.isPractice && !m.isFinished) refreshState()
                    refreshLobby(users = isWindowVisible)
                    val out = lobby?.me?.outgoing?.matchId
                    if (out != null && (match == null || match?.isFinished == true)) refreshState(out)
                } while (signalAgain)
            } finally {
                signalRunning = false
            }
        }
    }

    /** 소켓이 다시 붙었다 · 앱이 앞으로 왔다 — 끊긴 사이 온 신청과 시작된 판을 초인종과 같은 조회로 따라잡는다. */
    fun realtimeDidJoin() = handleSignal()
    fun systemDidWake() = handleSignal()

    private fun startPolling() {
        pollJob?.cancel()
        val generation = resetGeneration
        pollJob = scope.launch {
            while (isActive) {
                delay(1000)
                if (resetGeneration != generation || !isWindowVisible || isWindowOccluded) return@launch
                pollTick()
            }
        }
    }

    private fun stopPolling() {
        pollJob?.cancel()
        pollJob = null
    }

    /** 판 밖 폴링 한 걸음 — 보낸 신청이 있으면 3초마다 그 판, 아니면 20초마다 로비. */
    suspend fun pollTick() {
        val m = match
        if (m != null && !m.isPractice && !m.isFinished) return   // 판 중은 보고 루프가 읽는다
        val now = clock()
        val out = outgoing
        if (out != null) {
            val last = lastOutgoingPollAt
            if (last == null || now.timeIntervalSince(last) >= outgoingPollSeconds) {
                lastOutgoingPollAt = now
                val id = out.matchId ?: return
                refreshState(id)
                if (match?.id == id.lowercase()) refreshLobby(users = false)
            }
        } else {
            val last = lastLobbyAt
            if (last == null || now.timeIntervalSince(last) >= lobbyPollSeconds) refreshLobby()
        }
    }

    /** 로그아웃 · 계정 바꿈. */
    fun reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        clearMatch()
        lobby = null
        ranking = null
        notice = null
        isWorking = false
        updateRequired = false
        serverMissing = false
        seenInviteIDs.clear()
        finishedSeen.clear()
        startedSeen.clear()
        dismissedMatchIDs.clear()
        lastLobbyAt = null
        lastOutgoingPollAt = null
        hasClockOffset = false
    }

    // MARK: 화면 한 장

    private fun elapsedMs(now: Double, start: Double): Int = floor((now - start) * 1000).toInt()

    fun snapshot(now: Double): TugSnapshot {
        val m = match ?: return TugSnapshot()
        val start = startUptime
        val elapsed = start?.let { elapsedMs(now, it) }
        val mine = myArrays(elapsed ?: -1, open = true)
        val theirs = opponentArrays(elapsed ?: -1)
        val myPower = mine.hits.indices.sumOf { TugRules.power(mine.hits[it], mine.extras[it]) }
        val opponentPower = theirs.hits.indices.sumOf { TugRules.power(theirs.hits[it], theirs.extras[it]) }
        val position = TugRules.displayPosition(mine.hits, mine.extras, theirs.hits, theirs.extras)
        val base = TugSnapshot(
            position = position, myPower = myPower, opponentPower = opponentPower,
            rounds = m.rounds, roundNo = m.roundNo, myRoundWins = m.myRoundWins, opponentRoundWins = m.opponentRoundWins,
        )
        if (m.isFinished) {
            return base.copy(screen = TugScreen.finished, position = m.finalPos?.let { max(-TugRules.line, min(TugRules.line, it)) } ?: position)
        }
        elapsed ?: return base.copy(screen = TugScreen.waiting)
        if (elapsed < 0) {
            // 둘째 판부터의 카운트다운 = 판 사이 쉼(방금 끝난 판 · 점수를 함께 보인다).
            val inBreak = m.roundNo > 1 && m.roundResults.isNotEmpty()
            return base.copy(
                screen = TugScreen.countdown, elapsedMs = elapsed, countdown = -elapsed / 1000.0,
                isRoundBreak = inBreak, lastRoundOutcome = if (inBreak) m.roundResults.last() else null,
            )
        }
        val remaining = max(0, ceil((TugRules.durationMs - elapsed) / 1000.0).toInt())
        val k = TugRules.beatIndex(max(elapsed, TugRules.bound(-1) + 1)) ?: (TugRules.beats - 1)
        val closeness = max(0.0, 1 - abs(elapsed - TugRules.beatTimes[k]) / 250.0)
        val closed = myArrays(elapsed, open = false)
        val last = closed.hits.lastIndex.takeIf { it >= 0 }
        val decided = TugRules.judge(closed.hits, closed.extras, theirs.hits, theirs.extras, final = false).result != TugRules.Result.none
        return base.copy(
            screen = TugScreen.playing, elapsedMs = elapsed, remainingSeconds = remaining, beatIndex = k, beatCloseness = closeness,
            lastGradeBeat = last, lastGrade = last?.let { TugRules.grade(closed.hits[it], closed.extras[it]) },
            myLastLabel = last?.let { TugNoticeText.powerLabel(closed.hits[it], closed.extras[it]) },
            beatGrades = closed.hits.indices.map { TugRules.grade(closed.hits[it], closed.extras[it]) },
            opponentLastGrade = theirs.hits.lastIndex.takeIf { it >= 0 && it < theirs.extras.size }?.let { TugRules.grade(theirs.hits[it], theirs.extras[it]) },
            opponentLastLabel = theirs.hits.lastIndex.takeIf { it >= 0 && it < theirs.extras.size }?.let { TugNoticeText.powerLabel(theirs.hits[it], theirs.extras[it]) },
            waitingForResult = elapsed >= TugRules.durationMs || (decided && !m.isPractice),
        )
    }

    /** 내 박자 — 서버가 이미 가진 앞부분 + 장부의 그 뒤. [open] 이면 지금 열려 있는 박자까지(화면), 아니면 경계가 지난 박자까지(보고). */
    internal fun myArrays(elapsedMs: Int, open: Boolean): TugArrays {
        val local = if (open) pressLog.open(elapsedMs) else pressLog.closed(elapsedMs)
        val m = match
        if (m == null || m.myServerHits.isEmpty() || m.isPractice) return TugArrays(local.hits, local.extras)
        if (local.hits.size <= m.myServerHits.size) return TugArrays(m.myServerHits, m.myServerExtras)
        return TugArrays(m.myServerHits + local.hits.drop(m.myServerHits.size), m.myServerExtras + local.extras.drop(m.myServerExtras.size))
    }

    internal fun opponentArrays(elapsedMs: Int): TugArrays {
        val m = match ?: return TugArrays(emptyList(), emptyList())
        if (m.isPractice) {
            val r = TugPressLog(practicePresses).closed(elapsedMs)
            return TugArrays(r.hits, r.extras)
        }
        return TugArrays(m.opponentHits, m.opponentExtras)
    }

    // MARK: 누름

    /** 한 번 당기기(단추가 닿는 순간). 받았으면 true. */
    fun press(): Boolean {
        val m = match ?: return false
        if (m.isFinished || m.otherDevice) return false
        val start = startUptime ?: return false
        val elapsed = elapsedMs(uptime(), start)
        if (elapsed < 0) return false
        val next = pressLog.press(elapsed) ?: return false
        pressLog = next
        return true
    }

    // MARK: 판 루프

    internal fun ensureLoop() {
        if (loopJob != null) return
        val m = match ?: return
        if (m.isFinished) return
        val generation = resetGeneration
        loopJob = scope.launch {
            while (isActive) {
                if (resetGeneration != generation) return@launch
                val current = match
                if (current == null || current.isFinished) {
                    loopJob = null
                    return@launch
                }
                tick()
                delay((loopStepSeconds * 1000).toLong().coerceAtLeast(1))
            }
        }
    }

    /** 판 루프 한 걸음(시험이 직접 부른다). */
    fun tick() {
        val m = match ?: return
        if (m.isFinished) return
        val now = uptime()
        if (m.isPractice) {
            practiceTick(now)
            return
        }
        if (m.otherDevice) return
        if (!m.meReady) {
            // 준비 = 화면이 보일 때 첫 보고(빈 배열) — 받은 사람이 화면을 열지 않고 수락만 한 판이 저 혼자 시작되지 않게.
            if (!readySent && isWindowVisible && !reportInFlight) {
                readySent = true
                sendReport(emptyList(), emptyList())
            } else if (now - lastFinalPollUptime >= reportSeconds * 2) {
                lastFinalPollUptime = now
                scope.launch { refreshState() }
            }
            return
        }
        val start = startUptime
        if (start == null) {
            // 상대 준비를 기다린다 — 초인종이 끊긴 기기도 시작을 놓치지 않게 1초마다 조회.
            if (now - lastFinalPollUptime >= reportSeconds) {
                lastFinalPollUptime = now
                scope.launch { refreshState() }
            }
            return
        }
        val elapsed = elapsedMs(now, start)
        if (elapsed < 0) return
        val closed = myArrays(elapsed, open = false)
        if (closed.hits.size > lastFrameBeats) {
            lastFrameBeats = closed.hits.size
            sendFrame(closed.hits, closed.extras)
        }
        val decided = TugRules.judge(closed.hits, closed.extras, m.opponentHits, m.opponentExtras, final = false).result != TugRules.Result.none
        val fresh = closed.hits.size > lastReportedBeats
        val due = now - lastReportUptime >= reportSeconds
        if (fresh && (due || decided || closed.hits.size >= TugRules.beats)) {
            sendReport(closed.hits, closed.extras)
        } else if (!fresh && (elapsed >= TugRules.durationMs || decided) && due && now - lastFinalPollUptime >= reportSeconds) {
            // 다 보냈다 — 끝날 때까지 1초마다 결과를 묻는다(유예 끝이면 서버가 빠진 박자를 0 으로 닫는다).
            lastFinalPollUptime = now
            scope.launch { refreshState() }
        }
    }

    private fun sendReport(hits: List<Int?>, extras: List<Int>) {
        val m = match ?: return
        if (reportInFlight || m.isPractice) return
        reportInFlight = true
        lastReportUptime = uptime()
        val id = m.id
        val seq = (m.mySeq + 1).toLong()
        val count = hits.size
        val round = m.roundNo
        val wireHits = hits.map { it?.toLong() }
        val wireExtras = extras.map { it.toLong() }
        scope.launch {
            val result = try {
                perform { service, token -> service.tugReport(token, id, seq, wireHits, wireExtras, round.toLong()) }
            } finally {
                reportInFlight = false
            }
            when (result) {
                null -> Unit
                is DuelCall.Failure -> {
                    reportFailures += 1
                    if (reportFailures >= 2) connectionTrouble = true
                    if (count == 0) readySent = false
                }
                is DuelCall.Success -> {
                    val response = result.value
                    reportFailures = 0
                    connectionTrouble = false
                    noteServerNow(response.state?.serverNowMs)
                    // 보낸 판이 아직 지금 판일 때만 보고 셈을 올린다(판이 넘어간 뒤 온 앞 판 응답이 다음 판 보고를 막지 않게).
                    val stillSameRound = match?.id == id && match?.roundNo == round && (response.state?.currentRound ?: round) == round
                    if ((response.status == TugRPCStatus.ok || response.status == TugRPCStatus.stale) && stillSameRound) {
                        val acknowledged = if (response.status == TugRPCStatus.ok) count else (response.state?.me?.hits?.size ?: -1)
                        lastReportedBeats = max(lastReportedBeats, acknowledged)
                    }
                    if (response.status == TugRPCStatus.otherDevice) notice = TugNoticeText.otherDevice
                    if (response.status == TugRPCStatus.unsupportedClient) updateRequired = true
                    response.state?.let { applyState(it) }
                }
            }
        }
    }

    // MARK: 방송

    private fun openFramesIfNeeded() {
        val m = match ?: return
        if (m.isFinished || m.otherDevice) return
        val topic = m.frameTopic ?: return
        if (frameTopicOpen == topic) return
        val h = host ?: return
        val session = h.session ?: return
        val apiKey = h.service.anonKey ?: return
        if (frameChannel == null) frameChannel = makeFrameChannel()
        val channel = frameChannel ?: return
        frameTopicOpen = topic
        channel.onEvent = { event -> scope.launch { receiveFrameEvent(event) } }
        channel.connect(h.service.projectURL, apiKey, session.accessToken, topic)
    }

    private fun closeFrames() {
        frameChannel?.disconnect()
        frameTopicOpen = null
        frameRetries = 0
    }

    private fun sendFrame(hits: List<Int?>, extras: List<Int>) {
        if (frameTopicOpen == null) return
        val channel = frameChannel ?: return
        val me = myUserID ?: return
        val m = match ?: return
        channel.send(TugFrame.EVENT, TugFrame(me, m.mySeq, hits, extras, round = m.roundNo).payload)
    }

    fun receiveFrameEvent(event: TugFrameChannelEvent) {
        when (event) {
            is TugFrameChannelEvent.Frame -> applyFrame(event.frame)
            is TugFrameChannelEvent.Rejected -> Unit
            is TugFrameChannelEvent.Transport -> when (val transport = event.event) {
                is RealtimeTransportEvent.JoinRejected -> if (transport.rejection == RealtimeJoinRejection.Unauthorized) {
                    // 정책이 토픽을 거절했다 — 다시 열어도 안 낫는다(보고만으로 판은 끝까지 간다).
                    frameChannel?.disconnect()
                    frameTopicOpen = null
                    frameRetries = frameRetryLimit
                } else {
                    retryFrames()
                }
                is RealtimeTransportEvent.Closed, RealtimeTransportEvent.HeartbeatTimedOut -> retryFrames()
                else -> Unit
            }
        }
    }

    private fun retryFrames() {
        val topic = frameTopicOpen
        frameChannel?.disconnect()
        frameTopicOpen = null
        if (frameRetries >= frameRetryLimit || topic == null || match?.frameTopic != topic || match?.isFinished != false) return
        frameRetries += 1
        val generation = resetGeneration
        scope.launch {
            delay(1000)
            if (resetGeneration == generation) openFramesIfNeeded()
        }
    }

    /** 상대 방송 한 장 — 상대가 보낸 것 · 지금 가진 것보다 길고 앞부분이 같을 때만 받는다(표시 전용). */
    fun applyFrame(frame: TugFrame) {
        val current = match ?: return
        if (current.isFinished || current.isPractice || frame.round != current.roundNo) return
        if (frame.sender.lowercase() != current.opponentID || frame.hits.size <= current.opponentHits.size) return
        if (frame.hits.take(current.opponentHits.size) != current.opponentHits) return
        match = current.copy(opponentHits = frame.hits, opponentExtras = frame.extras)
    }

    // MARK: 연습판

    /** 컴퓨터와 연습(서버 없음 · 전적 · 루비 없음). 3초 카운트다운 뒤 시작. */
    fun startPractice() {
        // 〔판 14 · 인계 §4 '컴퓨터 상대'〕 컴퓨터 연습판은 서버를 안 거친다 — 그룹이 줄다리기를 막았으면 까닭 한 줄만.
        gameBlockHook.localBlock(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.tug)?.let { notice = it; return }
        clearMatch()
        val level = practiceLevel
        val seed = practiceSeed()
        practiceBaseSeed = seed
        practicePresses = TugBot.presses(level, seed)
        // 연습판도 세 판 두 판(#d_kH9fVK4xqz7l '함께 정하는 것' 4).
        match = TugMatch(
            id = TugMatch.practicePrefix + seed.toString(16), isPractice = true, practiceLevel = level,
            opponentID = "ai", opponentName = TugNoticeText.practiceOpponent(level), meReady = true, opponentReady = true,
            rounds = TugRules.rounds,
        )
        startUptime = uptime() + TugRules.countdownMs / 1000.0
        ensureLoop()
    }

    private fun practiceTick(now: Double) {
        val start = startUptime ?: return
        val elapsed = elapsedMs(now, start)
        if (elapsed < 0) return
        val mine = pressLog.closed(elapsed)
        val theirs = TugPressLog(practicePresses).closed(elapsed)
        val verdict = TugRules.judge(mine.hits, mine.extras, theirs.hits, theirs.extras, final = elapsed >= TugRules.durationMs)
        if (verdict.result == TugRules.Result.none) return
        val current = match ?: return
        if (!current.isPractice || current.isFinished) return
        val roundOutcome = when (verdict.result) {
            TugRules.Result.challengerWin -> TugOutcome.win
            TugRules.Result.opponentWin -> TugOutcome.loss
            else -> TugOutcome.draw
        }
        practiceRoundResults = practiceRoundResults + verdict.result
        val played = current.copy(roundResults = current.roundResults + roundOutcome, roundPos = current.roundPos + verdict.pos)
        val overall = TugRules.roundsResult(practiceRoundResults, played.rounds)
        if (overall == TugRules.Result.none) {
            // 다음 판 — 쉼(점수 · 3초 세기) 뒤 시작 · 컴퓨터 누름은 판마다 새 씨앗.
            val next = played.copy(roundNo = played.roundNo + 1)
            match = next
            pressLog = TugPressLog()
            practicePresses = TugBot.presses(next.practiceLevel ?: practiceLevel, practiceBaseSeed + next.roundNo.toULong())
            startUptime = now + TugRules.roundBreakMs / 1000.0
            return
        }
        match = played
        val outcome = when (overall) {
            TugRules.Result.challengerWin -> TugOutcome.win
            TugRules.Result.opponentWin -> TugOutcome.loss
            else -> TugOutcome.draw
        }
        val reason = if (played.rounds > 1) TugEndReason.rounds
        else if (verdict.reason == TugRules.Reason.pull) TugEndReason.pull else TugEndReason.time
        finishPractice(outcome, reason, verdict.pos, verdict.beat)
    }

    internal fun finishPractice(outcome: TugOutcome, reason: TugEndReason, pos: Int, beat: Int? = null) {
        val current = match ?: return
        if (!current.isPractice || current.isFinished) return
        match = current.copy(isFinished = true, outcome = outcome, endReason = reason, finalPos = pos, decidedBeat = beat, rubyDelta = 0)
        loopJob?.cancel()
        loopJob = null
    }
}
