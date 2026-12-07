// 원본: Sources/CheckCore/YutStore.swift · YutStorePractice.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 스토어(YUT/SPEC.md §4) — 로비 · 방 · 판(서버 권위) · 혼자 연습판(로컬 엔진 + YutBot).
// 규약(맥 YutStore 와 같다):
//  ① 서버 권위 — 온라인 판은 서버 state 를 그대로 그린다(낙관적 그림 없음). 연습판은 YutGameState 가 권위다.
//  ② [match] 는 서버 방 · 판 전용, 연습판은 [practice] 칸에만 산다. 화면은 [table] 한 길로 그린다.
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 판이 된 id 의 forming 응답은 버린다([applyState]).
//  ④ 화면이 보이고 안 가려졌을 때만 폴링(판 2초 · 방 3초 · 로비 20초). 초인종('yut')은 조회 한 번(도는 중 온 신호는 끝난 뒤 한 번 더).
//  ⑤ 문구는 [YutNoticeText] 한 곳.
//  ⑥ 화면 밖 표면(허브 배지)은 [visibleInvites] 하나만 읽는다. 만료(방 TTL 10분)는 스토어 타이머가 목록에서 걷는다.
// 폰에서 다른 점: 화면을 떠나는 것은 자리 비움이 아니다(앱 전환 · 뒤로가기가 흔하다 — 서버가 15초마다 대신 두고 3번이면 자리 비움으로 넘긴다).
// 판 중 [나가기] 단추만 자리 비움(yut_leave)을 보낸다. 루비는 걸지 않는다 — 판돈 깃발(duelsEnabled)과 상관없다.
// Kotlin 이식: Swift `@MainActor` = [scope] 한 곳 · `Task {}` = [scope] launch · `@Observable` = mutableStateOf.
package com.yehsung.aingcheck.core.stores.yut

import com.yehsung.aingcheck.core.stores.games.resolveNotice
import com.yehsung.aingcheck.core.stores.games.localBlock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.net.yutBack
import com.yehsung.aingcheck.core.net.yutCreate
import com.yehsung.aingcheck.core.net.yutDecline
import com.yehsung.aingcheck.core.net.yutInvite
import com.yehsung.aingcheck.core.net.yutJoin
import com.yehsung.aingcheck.core.net.yutLeave
import com.yehsung.aingcheck.core.net.yutLobby
import com.yehsung.aingcheck.core.net.yutMove
import com.yehsung.aingcheck.core.net.yutRanking
import com.yehsung.aingcheck.core.net.yutReact
import com.yehsung.aingcheck.core.net.yutStart
import com.yehsung.aingcheck.core.net.yutState
import com.yehsung.aingcheck.core.net.yutThrow
import com.yehsung.aingcheck.core.rules.yut.YutBot
import com.yehsung.aingcheck.core.rules.yut.YutCapturedPiece
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutMove
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutPiece
import com.yehsung.aingcheck.core.rules.yut.YutRules
import com.yehsung.aingcheck.core.rules.yut.YutSetup
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.YutActionResponse
import com.yehsung.aingcheck.core.wire.games.YutLobbyResponse
import com.yehsung.aingcheck.core.wire.games.YutMatchState
import com.yehsung.aingcheck.core.wire.games.YutPerson
import com.yehsung.aingcheck.core.wire.games.YutRPCStatus
import com.yehsung.aingcheck.core.wire.games.YutRankingResponse
import com.yehsung.aingcheck.core.wire.games.YutRoom
import com.yehsung.aingcheck.core.wire.games.YutWire
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.ceil
import kotlin.math.max
import kotlin.random.Random

/** 네트워크 · 세션을 빌리는 곳 — 다른 대결과 같은 문(Swift `typealias YutStoreHost = GomokuStoreHost`). */
typealias YutStoreHost = GomokuStoreHost

/** 화면 단계. */
enum class YutScreen { lobby, room, playing, finished }

/** 판 화면 한 장(연습판 · 서버 판 공통) — 화면은 이것만 그린다. */
data class YutTable(
    val matchID: String,
    val isPractice: Boolean,
    val game: YutGameState,
    val seatNames: List<String>,
    val seatCharacters: List<String?> = emptyList(),
    val seatAvatars: List<String?> = emptyList(),
    val seatAway: List<Boolean> = emptyList(),
    val mySeat: Int?,
    /** 내 차례 · 고르기 단계에서만 찬다. */
    val legal: List<YutMove>,
    /** 서버 판의 지금 결정 마감(서버 ms) — 연습판은 null. */
    val dueAtMs: Double? = null,
    val isVoid: Boolean = false,
    /** 자리 → 등수(끝난 판). */
    val ranks: Map<Int, Int> = emptyMap(),
) {
    val mySide: Int? get() = mySeat?.let { game.setup.side(it) }
    val isMyTurn: Boolean get() = game.winnerSide == null && !isVoid && mySeat != null && mySeat == game.turnSeat
    val isFinished: Boolean get() = game.winnerSide != null || isVoid
    fun seatName(seat: Int): String = seatNames.getOrNull(seat) ?: YutNoticeText.someone
    fun isAway(seat: Int): Boolean = seatAway.getOrNull(seat) ?: false

    /** 편 이름: 두 편이면 색 이름, 각자면 그 자리 사람 이름. */
    fun sideName(side: Int): String {
        if (game.setup.teams) return YutNoticeText.teamName(side)
        return seatName(game.setup.seats(side).firstOrNull() ?: side)
    }
}

/** 혼자 연습판(나 + 컴퓨터). 기록 · 서버 없음. */
data class YutPracticeSession(
    val matchID: String,
    val game: YutGameState,
    val mySeat: Int,
    val names: List<String>,
    /** 마지막 움직임(화면 강조). */
    val lastOutcome: YutMoveOutcomeSummary? = null,
) {
    companion object {
        const val idPrefix = "ai-"
    }
}

/** 화면 강조용 마지막 움직임 요약. */
data class YutMoveOutcomeSummary(val side: Int, val from: Int, val to: Int, val captured: Int, val bonus: Boolean)

class YutStore(
    host: YutStoreHost? = null,
    /** 이 스토어의 일이 도는 곳(Swift `@MainActor`). 앱은 메인, 시험은 시험 디스패처. */
    val scope: CoroutineScope,
    /** 벽시계(로비 스로틀 · 서버 시각 환산). 조립 지점이 넣는다. */
    var clock: () -> SwiftDate,
) {
    var host: YutStoreHost? = host
        private set

    fun attach(host: YutStoreHost) {
        this.host = host
    }

    companion object {
        /** 연습판을 화면 한 장으로(맥 `YutStore.table(practice:)` 와 같은 등수 매김). */
        fun table(practice: YutPracticeSession): YutTable {
            val g = practice.game
            val legal = if (g.winnerSide == null && g.turnSeat == practice.mySeat) g.legalMoves() else emptyList()
            val ranks = HashMap<Int, Int>()
            val w = g.winnerSide
            if (w != null) {
                val order = (0 until g.setup.sides).sortedWith { a, b ->
                    when {
                        (a == w) != (b == w) -> if (a == w) -1 else 1
                        g.outCount(a) != g.outCount(b) -> g.outCount(b) - g.outCount(a)
                        else -> g.progress(b).compareTo(g.progress(a))
                    }
                }
                for (seat in 0 until g.setup.players) ranks[seat] = order.indexOf(g.setup.side(seat)) + 1
            }
            return YutTable(
                matchID = practice.matchID, isPractice = true, game = g, seatNames = practice.names,
                seatCharacters = List(g.setup.players) { null }, seatAvatars = List(g.setup.players) { null },
                seatAway = List(g.setup.players) { false }, mySeat = practice.mySeat, legal = legal, ranks = ranks,
            )
        }

        /** 서버 판을 앱 규칙 모양으로 옮긴다(말판 그리기 · 화면 문구용). 방 단계면 null. */
        fun gameState(state: YutMatchState): YutGameState? {
            val players = state.players?.toInt() ?: return null
            val pieces = state.pieces ?: return null
            if (pieces.isEmpty()) return null
            val setup = YutSetup(players, teams = state.teamPlay ?: false, piecesPerSide = state.piecesPerSide?.toInt() ?: YutRules.piecesPerSide)
            val base = YutGameState.initial(setup, firstSeat = state.turnSeat?.toInt() ?: 0)
            val grid = base.pieces.mapIndexed { side, row ->
                row.mapIndexed { j, piece ->
                    val wire = pieces.getOrNull(side)?.getOrNull(j)
                    if (wire == null) piece else YutPiece(wire.pos.toInt(), wire.prev?.toInt() ?: -1)
                }
            }
            val phase = when {
                state.status == "active" && state.phase == "move" -> YutPhase.moving
                state.status == "active" -> YutPhase.throwing
                else -> YutPhase.finished
            }
            return base.copy(
                pieces = grid,
                turnSeat = state.turnSeat?.toInt() ?: 0,
                turnIndex = state.turnIndex?.toInt() ?: 0,
                pending = (state.pending ?: emptyList()).mapNotNull { YutThrow.of(it.toInt()) },
                throwsLeft = state.throwsLeft?.toInt() ?: 0,
                lastThrow = state.lastThrow?.let { YutThrow.of(it.toInt()) },
                winnerSide = state.winnerSide?.toInt(),
                phase = phase,
            )
        }

        fun table(match: YutMatchState, game: YutGameState): YutTable {
            val players = game.setup.players
            val names = ArrayList<String>()
            val chars = ArrayList<String?>()
            val avatars = ArrayList<String?>()
            val away = ArrayList<Boolean>()
            val ranks = HashMap<Int, Int>()
            for (seat in 0 until players) {
                val row = match.seat(seat)
                names += YutNoticeText.name(row?.user)
                chars += row?.user?.character
                avatars += row?.user?.avatarUrl
                away += row?.away ?: false
                row?.finalRank?.let { ranks[seat] = it.toInt() }
            }
            val legal = if (match.isMyTurn) {
                (match.legal ?: emptyList()).mapNotNull { w ->
                    val t = YutThrow.of(w.result.toInt()) ?: return@mapNotNull null
                    YutMove(
                        result = t, piece = w.piece.toInt(), to = w.to.toInt(), toPrev = w.toPrev?.toInt() ?: -1,
                        group = w.group?.map { it.toInt() } ?: listOf(w.piece.toInt()),
                        captures = w.captures?.map { YutCapturedPiece(it.side.toInt(), it.piece.toInt()) } ?: emptyList(),
                        stacksWith = w.stacks?.map { it.toInt() } ?: emptyList(),
                    )
                }
            } else {
                emptyList()
            }
            return YutTable(
                matchID = match.id, isPractice = false, game = game, seatNames = names, seatCharacters = chars, seatAvatars = avatars,
                seatAway = away, mySeat = match.mySeat?.toInt(), legal = legal, dueAtMs = if (match.isActive) match.dueAtMs else null,
                isVoid = match.isVoid, ranks = ranks,
            )
        }
    }

    // MARK: 관찰 상태

    var lobby: YutLobbyResponse? by mutableStateOf(null)
        internal set
    var match: YutMatchState? by mutableStateOf(null)
        internal set
    var practice: YutPracticeSession? by mutableStateOf(null)
        internal set
    var ranking: YutRankingResponse? by mutableStateOf(null)
        internal set
    /** 〔판 14 · 그룹 게임 잠그기〕 조립이 채우는 막힘 문(서버 거절의 그룹 이름 · 다시 읽기 · 연습판 가드). 없으면 판 13 그대로. */
    var gameBlockHook: com.yehsung.aingcheck.core.stores.games.GameBlockHook? = null

    private var noticeText: String? by mutableStateOf(null)

    /** 안내 한 줄. 〔판 14〕 서버 `game_blocked` 글은 쓰는 순간 내 그룹 이름으로 바뀌고 막힘을 다시 읽는다(다른 게임의 setNotice 와 같은 문). */
    var notice: String?
        get() = noticeText
        internal set(value) { noticeText = gameBlockHook.resolveNotice(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.yut, value) }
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
    /** 서버 시각 − 기기 시각(ms). */
    var serverClockOffsetMs: Double = 0.0
        internal set
    /** 차단해서 화면에서 걷어낸 사람(소문자 user id — 조립 지점이 거울로 넣는다). */
    var hiddenPeerIDs: Set<String> by mutableStateOf(emptySet())
    /** 방금 부른 사람(소문자 id) — 방 화면 줄의 [불렀어요]. 방이 바뀌면 비운다. */
    var invitedUserIDs: Set<String> by mutableStateOf(emptySet())
        internal set

    // 앱이 잇는 문
    var presentWindow: (() -> Unit)? = null
    var onMatchFinished: (() -> Unit)? = null
    var onInviteArrived: ((YutRoom) -> Unit)? = null

    // 시험이 바꾸는 박자
    var pollStepSeconds: Double = 2.0
    var lobbyPollSeconds: Double = 20.0
    var practiceDelaySeconds: Double = 0.9
    var practiceRoll: () -> Int = { Random.nextInt(0, 16) }

    var resetGeneration: Int = 0
        internal set
    private var pollJob: Job? = null
    internal var botJob: Job? = null
    private var signalRunning = false
    private var signalAgain = false
    private val seenInviteIDs = mutableSetOf<String>()
    private val finishedSeen = mutableSetOf<String>()
    private var lastLobbyAt: SwiftDate? = null
    private var inviteExpiryJob: Job? = null
    private var practiceCounter = 0

    // MARK: 파생

    val isPractice: Boolean get() = practice != null

    val screen: YutScreen
        get() {
            practice?.let { return if (it.game.winnerSide == null) YutScreen.playing else YutScreen.finished }
            val m = match ?: return YutScreen.lobby
            return when {
                m.isForming -> YutScreen.room
                m.isActive -> YutScreen.playing
                m.isFinished -> YutScreen.finished
                else -> YutScreen.lobby
            }
        }

    /** 지금 그릴 판(연습판이 있으면 연습판). */
    val table: YutTable?
        get() {
            practice?.let { return table(it) }
            val m = match ?: return null
            if (m.isForming || m.isClosedRoom) return null
            val game = gameState(m) ?: return null
            return table(m, game)
        }

    /** 받은 초대(로비 · 허브 배지가 모두 이것 하나). 지금 앉은 방 · 차단한 방장의 방은 뺀다. */
    val visibleInvites: List<YutRoom>
        get() {
            val seated = match?.id?.lowercase()
            return (lobby?.invites ?: emptyList()).filter { room ->
                if (seated != null && room.id.lowercase() == seated) return@filter false
                !isHiddenHost(room)
            }
        }

    /** 들어갈 수 있는 공개 방(차단한 방장의 방은 뺀다). */
    val visiblePublicRooms: List<YutRoom> get() = (lobby?.publicRooms ?: emptyList()).filter { !isHiddenHost(it) }

    /** 부를 사람(차단한 사람 · 나는 뺀다). */
    val visibleUsers: List<YutPerson>
        get() {
            val me = myUserID
            return (lobby?.users ?: emptyList()).filter { person ->
                val id = person.userId?.lowercase() ?: return@filter false
                id != me && !hiddenPeerIDs.contains(id)
            }.sortedBy { it.gameBlocked == true } // 〔판 14 · §6-1〕 이 게임을 못 하는 사람은 빼지 않고 맨 뒤로
        }

    private fun isHiddenHost(room: YutRoom): Boolean {
        if (hiddenPeerIDs.isEmpty()) return false
        val host = room.host?.userId?.lowercase() ?: return false
        return hiddenPeerIDs.contains(host)
    }

    val hasIncomingInvite: Boolean get() = visibleInvites.isNotEmpty()

    /** 서버 시계 추정(ms). */
    val estimatedServerNowMs: Double get() = clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs

    /** 내 자리가 있는 서버 판이 진행 중 — 다른 게임 입구를 막는 근거 · 화면 켜 두기. 연습판은 아니다. */
    val hasLiveMatch: Boolean get() = match?.let { it.isActive && it.mySeat != null } ?: false

    val myUserID: String? get() = host?.session?.userID?.lowercase()

    /** 방 화면의 방(forming state). */
    val shownRoom: YutMatchState? get() = match?.takeIf { it.isForming }

    val isHostOfRoom: Boolean
        get() {
            val room = shownRoom ?: return false
            val me = myUserID ?: return false
            return room.host?.userId?.lowercase() == me
        }

    /** 내 결정 마감까지 남은 초(서버 판 · 내 차례). */
    fun secondsLeft(now: SwiftDate): Int? {
        val t = table ?: return null
        if (!t.isMyTurn) return null
        val due = t.dueAtMs ?: return null
        val local = due - serverClockOffsetMs
        return max(0, ceil((local - now.timeIntervalSince1970 * 1000) / 1000).toInt())
    }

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
        resumePracticeBotIfNeeded()
    }

    /** 앱이 뒤로 갔다 — 폴링 · 컴퓨터만 멈춘다(판은 그대로). */
    fun windowDidHide() {
        isWindowVisible = false
        isWindowOccluded = false
        stopPolling()
        botJob?.cancel()
        botJob = null
    }

    /** 화면을 떠났다 — **떠나기는 자리 비움이 아니다**(서버가 대신 둔다). 끝난 판은 접는다. 연습판은 컴퓨터만 멈춘다. */
    fun windowDidClose() {
        windowDidHide()
        if (match?.isFinished == true || match?.isClosedRoom == true) match = null
        if (practice?.game?.winnerSide != null) practice = null
    }

    fun windowOcclusionDidChange(visible: Boolean) {
        isWindowOccluded = isWindowVisible && !visible
        if (visible && isWindowVisible) startPolling() else stopPolling()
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
            notice = YutNoticeText.serverMissing
        } else {
            notice = YutNoticeText.checkConnection
        }
    }

    internal fun noteServerNow(ms: Double?) {
        ms ?: return
        serverClockOffsetMs = ms - clock().timeIntervalSince1970 * 1000
    }

    /** 쓰기 응답 하나를 받는다: 상태 문구 · state 적용. */
    private fun handle(result: DuelCall<YutActionResponse>?): YutActionResponse? {
        return when (result) {
            null -> null
            is DuelCall.Failure -> {
                noteFailure(result.error)
                null
            }
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.serverNowMs)
                if (response.status == YutRPCStatus.unsupportedClient || response.status == YutRPCStatus.outdated) updateRequired = true
                val line = YutNoticeText.status(response.status)
                if (line != null) notice = line else if (response.status == YutRPCStatus.ok) notice = null
                response.state?.let { applyState(it) }
                response
            }
        }
    }

    private suspend fun act(operation: suspend (SupabaseWorkService, String) -> YutActionResponse): YutActionResponse? {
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
        val id = match?.id ?: lobby?.me?.room?.id ?: lobby?.me?.activeMatchId
        if (id != null && practice == null) refreshState(id)
    }

    suspend fun refreshLobby() {
        val result = perform { service, token -> service.yutLobby(token) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                lastLobbyAt = clock()
                noteServerNow(response.serverNowMs)
                if (response.status == YutRPCStatus.unsupportedClient || response.status == YutRPCStatus.outdated) {
                    updateRequired = true
                    return
                }
                if (response.status != YutRPCStatus.ok) return
                serverMissing = false
                lobby = response
                pruneExpiredInvites()
                // 처음 본 초대만 알린다(살아 있는 것만 — 만료 · 내가 앉은 방은 본 것으로만 적는다).
                for (room in response.invites ?: emptyList()) {
                    if (seenInviteIDs.add(room.id.lowercase()) && visibleInvites.any { it.id == room.id }) onInviteArrived?.invoke(room)
                }
                val active = response.me?.activeMatchId ?: response.me?.room?.id
                if (match == null && practice == null && active != null) refreshState(active)
            }
        }
    }

    /** 만료된 받은 초대를 목록에서 걷고, 남은 것 가운데 가장 이른 만료에 다시 깨어난다(화면이 닫혀 있어도 — 배지가 스스로 내려가게). */
    fun pruneExpiredInvites() {
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        val current = lobby ?: return
        val invites = current.invites ?: return
        if (invites.isEmpty()) return
        val nowMs = estimatedServerNowMs
        val alive = invites.filter { (it.expiresAtMs ?: Double.POSITIVE_INFINITY) > nowMs }
        if (alive != invites) lobby = current.copy(invites = alive)
        val next = alive.mapNotNull { it.expiresAtMs }.minOrNull() ?: return
        val wait = max(0.05, (next - nowMs) / 1000 + 0.25)
        val generation = resetGeneration
        inviteExpiryJob = scope.launch {
            delay((wait * 1000).toLong())
            if (resetGeneration == generation) pruneExpiredInvites()
        }
    }

    /** 허브가 열릴 때(20초 스로틀) — 받은 초대를 따라잡는다. */
    fun refreshLobbyIfStale() {
        if (host?.session == null) return
        val last = lastLobbyAt
        if (last != null && clock().timeIntervalSince(last) <= lobbyPollSeconds) return
        lastLobbyAt = clock()
        scope.launch { refreshLobby() }
    }

    suspend fun loadRanking(scope: String? = null) {
        val result = perform { service, token -> service.yutRanking(token, scope) } ?: return
        if (result is DuelCall.Success && result.value.status == YutRPCStatus.ok) ranking = result.value
    }

    suspend fun createRoom(isPublic: Boolean) {
        if (hasLiveMatch) return
        leavePractice()
        invitedUserIDs = emptySet()
        act { service, token -> service.yutCreate(token, isPublic) }
    }

    suspend fun invite(userID: String) {
        val id = shownRoom?.id ?: return
        val response = act { service, token -> service.yutInvite(token, id, userID) }
        if (response?.status == YutRPCStatus.ok || response?.status == YutRPCStatus.alreadyInvited) {
            invitedUserIDs = invitedUserIDs + userID.lowercase()
        }
    }

    suspend fun join(roomID: String) {
        leavePractice()
        invitedUserIDs = emptySet()
        act { service, token -> service.yutJoin(token, roomID) }
        refreshLobby()
    }

    suspend fun decline(roomID: String) {
        act { service, token -> service.yutDecline(token, roomID) }
        refreshLobby()
    }

    /** 방에서 나가기(방장이면 방 닫기). */
    suspend fun leaveRoom() {
        val id = shownRoom?.id ?: return
        act { service, token -> service.yutLeave(token, id) }
        match = null
        invitedUserIDs = emptySet()
        refreshLobby()
    }

    suspend fun start() {
        val id = shownRoom?.id ?: return
        act { service, token -> service.yutStart(token, id) }
    }

    /** 판 중 나가기 = 자리 비움(Y-15 — 기권 아님, 서버가 대신 둔다). */
    suspend fun leaveMatch() {
        val m = match ?: return
        if (!m.isActive) return
        val id = m.id
        act { service, token -> service.yutLeave(token, id) }
    }

    suspend fun comeBack() {
        val m = match ?: return
        if (!m.isActive) return
        val id = m.id
        act { service, token -> service.yutBack(token, id) }
    }

    suspend fun react(key: String) {
        val m = match ?: return
        if (!m.isActive || key !in YutWire.reactionKeys) return
        val id = m.id
        act { service, token -> service.yutReact(token, id, key) }
    }

    /** 끝난 판 화면에서 로비로. */
    fun backToLobby() {
        botJob?.cancel()
        botJob = null
        practice = null
        if (match?.isForming != true) match = null
        scope.launch { refreshLobby() }
    }

    // MARK: 판

    suspend fun refreshState(matchID: String? = null) {
        val id = matchID ?: match?.id ?: return
        if (id.startsWith(YutPracticeSession.idPrefix)) return
        val result = perform { service, token -> service.yutState(token, id, 0) } ?: return
        when (result) {
            is DuelCall.Failure -> noteFailure(result.error)
            is DuelCall.Success -> {
                val response = result.value
                noteServerNow(response.serverNowMs)
                if (response.status == YutRPCStatus.notFound && match?.id == id) {
                    match = null
                    return
                }
                response.state?.let { applyState(it) }
            }
        }
    }

    /** 윷 던지기(연습판이면 로컬). */
    suspend fun throwSticks() {
        if (practice != null) {
            practiceThrow()
            return
        }
        val m = match ?: return
        if (!m.isMyTurn || m.phase != "throw") return
        val id = m.id
        val seq = m.seq
        act { service, token -> service.yutThrow(token, id, seq) }
    }

    /** 움직임 하나(연습판이면 로컬). */
    suspend fun choose(move: YutMove) {
        if (practice != null) {
            practiceMove(move)
            return
        }
        val m = match ?: return
        if (!m.isMyTurn || m.phase != "move") return
        val id = m.id
        val seq = m.seq
        act { service, token -> service.yutMove(token, id, seq, move.result.rawValue.toLong(), move.piece.toLong()) }
    }

    enum class ApplyOutcome { applied, ignored }

    /** 서버 state 적용(가드 ③). 연습판 id 는 받지 않는다. */
    fun applyState(state: YutMatchState): ApplyOutcome {
        if (state.id.startsWith(YutPracticeSession.idPrefix)) return ApplyOutcome.ignored
        val current = match
        if (current != null && current.id == state.id) {
            if (state.seq < current.seq) return ApplyOutcome.ignored
            if (!current.isForming && state.isForming) return ApplyOutcome.ignored
        }
        val old = if (current?.id == state.id) current else null
        val wasFinished = old?.isFinished == true
        if (old == null) invitedUserIDs = emptySet()
        match = state
        if (state.isClosedRoom) {
            match = null
            scope.launch { refreshLobby() }
        }
        if (state.isFinished && !wasFinished && finishedSeen.add(state.id.lowercase())) {
            if (!state.isVoid) onMatchFinished?.invoke()
        }
        return ApplyOutcome.applied
    }

    // MARK: 연습판(맥 YutStorePractice)

    /** 연습판 시작 — 나와 컴퓨터 하나의 1:1(대표 #d_Z2rb2dQABrTX "1대1만"). */
    fun startPractice() {
        // 〔판 14 · 인계 §4 '컴퓨터 상대'〕 컴퓨터 연습판은 서버를 안 거친다 — 그룹이 윷놀이를 막았으면 까닭 한 줄만.
        gameBlockHook.localBlock(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.yut)?.let { notice = it; return }
        botJob?.cancel()
        botJob = null
        val count = 2
        val setup = YutSetup(count, teams = false)
        val first = ((practiceRoll() % count) + count) % count
        val names = listOf(YutNoticeText.me) + (1 until count).map { YutNoticeText.bot(it) }
        practiceCounter += 1
        val id = YutPracticeSession.idPrefix + clock().timeIntervalSince1970.toLong().toString(16) + "-" + practiceCounter
        practice = YutPracticeSession(id, YutGameState.initial(setup, first), mySeat = 0, names = names)
        notice = null
        resumePracticeBotIfNeeded()
    }

    /** 연습판을 접고 로비로. */
    fun leavePractice() {
        botJob?.cancel()
        botJob = null
        practice = null
    }

    internal fun practiceThrow() {
        val session = practice ?: return
        if (session.game.turnSeat != session.mySeat || session.game.phase != YutPhase.throwing) return
        val t = YutThrow.fromRoll(practiceRoll())
        val game = session.game.applyThrow(t) ?: return
        notice = when {
            t.throwsAgain && game.phase == YutPhase.throwing -> YutNoticeText.throwAgain
            game.turnSeat != session.mySeat -> YutNoticeText.wasted
            else -> null
        }
        practice = session.copy(game = game)
        resumePracticeBotIfNeeded()
    }

    internal fun practiceMove(move: YutMove) {
        val session = practice ?: return
        if (session.game.turnSeat != session.mySeat || session.game.phase != YutPhase.moving) return
        val (game, outcome) = session.game.applyMove(move.result, move.piece) ?: return
        notice = if (outcome.bonusThrow) YutNoticeText.captureAgain else null
        practice = session.copy(
            game = game,
            lastOutcome = YutMoveOutcomeSummary(outcome.side, outcome.from, outcome.move.to, outcome.move.captures.size, outcome.bonusThrow),
        )
        resumePracticeBotIfNeeded()
    }

    /** 컴퓨터 차례면 한 걸음씩 둔다(이미 돌고 있으면 그대로). 화면이 안 보이면 멈춘다. */
    internal fun resumePracticeBotIfNeeded() {
        if (botJob != null) return
        val session = practice ?: return
        if (session.game.winnerSide != null || session.game.turnSeat == session.mySeat) return
        val generation = resetGeneration
        botJob = scope.launch {
            try {
                while (isActive) {
                    delay((practiceDelaySeconds * 1000).toLong())
                    if (generation != resetGeneration) break
                    if (!isWindowVisible && practiceDelaySeconds != 0.0) break
                    if (!practiceBotStep()) break
                }
            } finally {
                botJob = null
            }
        }
    }

    /** 컴퓨터 한 걸음. 더 둘 차례가 남았으면 true. */
    fun practiceBotStep(): Boolean {
        val session = practice ?: return false
        if (session.game.winnerSide != null || session.game.turnSeat == session.mySeat) return false
        var next = session
        when (session.game.phase) {
            YutPhase.throwing -> {
                val g = session.game.applyThrow(YutThrow.fromRoll(practiceRoll())) ?: return false
                next = session.copy(game = g)
            }
            YutPhase.moving -> {
                val move = YutBot.choose(session.game)
                val applied = move?.let { session.game.applyMove(it.result, it.piece) }
                next = if (applied == null) {
                    session.copy(game = session.game.copy(pending = emptyList(), throwsLeft = 0).settledAfterAction())
                } else {
                    val (g, outcome) = applied
                    session.copy(
                        game = g,
                        lastOutcome = YutMoveOutcomeSummary(outcome.side, outcome.from, outcome.move.to, outcome.move.captures.size, outcome.bonusThrow),
                    )
                }
            }
            YutPhase.finished -> return false
        }
        practice = next
        return next.game.winnerSide == null && next.game.turnSeat != next.mySeat
    }

    // MARK: 초인종 · 폴링

    /** 실시간 'yut' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더). */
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
                    if (m != null && (m.isForming || m.isActive)) refreshState() else refreshLobby()
                } while (signalAgain)
            } finally {
                signalRunning = false
            }
        }
    }

    /** 소켓이 다시 붙었다 · 앱이 앞으로 왔다 — 끊긴 사이 온 초대와 넘어간 차례를 초인종과 같은 조회 한 번으로 따라잡는다. */
    fun realtimeDidJoin() = handleSignal()
    fun systemDidWake() = handleSignal()

    private fun startPolling() {
        pollJob?.cancel()
        val generation = resetGeneration
        pollJob = scope.launch {
            while (isActive) {
                val step = if (match?.isActive == true) pollStepSeconds else pollStepSeconds * 1.5
                delay((step * 1000).toLong())
                if (resetGeneration != generation || !isWindowVisible || isWindowOccluded) return@launch
                val m = match
                if (m != null && (m.isForming || m.isActive)) {
                    refreshState()
                } else if (practice == null) {
                    val last = lastLobbyAt
                    if (last == null || clock().timeIntervalSince(last) > lobbyPollSeconds) refreshLobby()
                }
            }
        }
    }

    private fun stopPolling() {
        pollJob?.cancel()
        pollJob = null
    }

    /** 로그아웃 · 계정 바꿈. */
    fun reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryJob?.cancel()
        inviteExpiryJob = null
        botJob?.cancel()
        botJob = null
        lobby = null
        match = null
        practice = null
        ranking = null
        notice = null
        isWorking = false
        updateRequired = false
        serverMissing = false
        invitedUserIDs = emptySet()
        seenInviteIDs.clear()
        finishedSeen.clear()
        lastLobbyAt = null
        isWindowOccluded = false
    }
}
