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
import kotlin.time.DurationUnit
import kotlin.time.TimeSource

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

/** 자리 카드에 잠깐 뜨는 이모지 하나. */
data class YutReactionBubble(val id: Int, val face: String)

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
        private const val REACTION_STALE_MS = 6_000.0
        private const val NOTICE_HOLD_MS = 1_500.0

        /** [comeBack] 이 `stale` 을 받은 뒤 다시 보내기까지(세 기기 같은 값). */
        private const val COME_BACK_RETRY_MS = 300L

        /** 서버 `yut_seats.away_reason` — [나가기]를 누른 사람('timeouts' 는 시간을 세 번 넘긴 사람). */
        private const val AWAY_BY_LEAVING = "leave"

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
    private var matchState: YutMatchState? by mutableStateOf(null)
    var match: YutMatchState?
        get() = matchState
        internal set(value) {
            matchState = value
            syncMatchPlayback()
        }
    private var practiceState: YutPracticeSession? by mutableStateOf(null)
    var practice: YutPracticeSession?
        get() = practiceState
        internal set(value) {
            practiceState = value
            syncPracticePlayback()
        }

    /** 화면이 보여 주는 판과 움직임(한 번에 하나씩 — [YutPlayback]). 화면은 [table] · [playing] 만 읽는다. */
    var playback: YutPlayback by mutableStateOf(YutPlayback())
        internal set
    private val monotonic = TimeSource.Monotonic.markNow()

    /**
     * 움직임 재생 시계 — 뒤로 가지 않는 단조 시계(초). 벽시계로 재면 기기 시각이 뒤로 바뀌거나 멈춘 동안 움직임이 안 끝나 판이 선다
     * (12-22 에뮬레이터 손가락 한 판에서 잡음 — 계측 앱은 벽시계를 세워 둔다).
     */
    var playNow: () -> Double = { monotonic.elapsedNow().toDouble(DurationUnit.SECONDS) }

    /** 재생기에 이미 넣은 서버 사건 번호. */
    private var playedSeq: Long = 0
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
    /** 자리마다 지금 떠 있는 이모지([reactionBubble] 로 읽는다). 새로 오면 갈아 끼우고 [reactionShowSeconds] 뒤 걷는다. */
    private var reactionBubbles: Map<Int, YutReactionBubble> by mutableStateOf(emptyMap())
    /** 이모지를 지금 보낼 수 있나 — 서버가 2초 안의 두 번째를 안 받으므로 그동안 단추를 흐리게 끈다. */
    var canReact: Boolean by mutableStateOf(true)
        private set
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
    /** 컴퓨터가 앞 움직임이 **다 끝난 뒤** 쉬는 짧은 사이(움직임 시간은 여기 없다 — 재생기가 잰다). */
    var practiceDelaySeconds: Double = 0.35
    var practiceRoll: () -> Int = { Random.nextInt(0, 16) }
    /** 이모지가 떠 있는 시간. */
    var reactionShowSeconds: Double = 2.5
    /** 서버 쿨다운(2초)에 오가는 시간의 흔들림을 더한 값 — 딱 2초면 두 번째가 서버에서 버려질 수 있다. */
    var reactionCooldownSeconds: Double = 2.3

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
    private var reactionMatchID: String? = null
    private val seenReactions = mutableSetOf<String>()
    private var reactionSerial = 0
    /** 답을 기다리는 이모지 수 · 판에서 [나가기]를 누른 수 — [comeBack] 이 다시 보내도 되는지 볼 때만 쓴다. */
    private var reactionsInFlight = 0
    private var actsInFlight = 0

    /** 내가 [나가기]로 나온 진행 중 판 — 저절로도, 늦게 온 답으로도 다시 열지 않는다. 앱을 껐다 켜면 서버의 `away_reason` 으로 다시 안다. */
    private var leftMatchID: String? by mutableStateOf(null)
    /** 새로 받은 로비 답에 그 판이 없었다 = 끝났다. 나가는 순간에는 로비가 옛 답이거나 비어 있을 수 있어 이것만 본다. */
    private var leftMatchEnded: Boolean by mutableStateOf(false)
    /** 그 판의 상대(로비 줄의 얼굴 · 이름 — 로비 조회에는 판 id 만 온다). */
    private var leftOpponent: YutPerson? by mutableStateOf(null)
    /** 로비의 돌아가기를 눌러 여는 중인 판 — 자리가 아직 '나감'이어도 연다. */
    private var returningMatchID: String? = null
    /** 로그아웃 · 로비로 나감 · 방을 나감마다 오른다 — 그 앞에 보낸 요청의 늦은 답은 [actsInFlight] 를 건드리지 않는다. */
    private var actsEpoch = 0
    private var leavePresses = 0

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

    /** 지금 그릴 판 — 보이는 화면이면 재생기가 보여 주는 판(움직임이 끝나야 다음 판으로 간다), 아니면 진짜 판. */
    val table: YutTable?
        get() {
            val actual = actualTable ?: return null
            val shown = playback.shown
            return if (isWindowVisible && shown != null && shown.matchID == actual.matchID) shown else actual
        }

    /** 지금 보여 주는 움직임(없으면 null). */
    val playing: YutPlaying? get() = if (isWindowVisible) playback.playing else null

    /** 결과 덮개를 띄워도 되나 — 마지막 말이 다 나간 뒤. */
    val showsResult: Boolean get() = table?.isFinished == true && (!isWindowVisible || playback.isIdle)

    /** 지금 누를 수 있나(줄 선 걸음이 없고 움직임이 멈췄다). */
    val acceptsInput: Boolean get() = !isWindowVisible || playback.acceptsInput(playNow())

    /** 진짜 판(연습판이 있으면 연습판) — 규칙 · 서버의 지금 값. */
    val actualTable: YutTable?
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

    /** 로비에 '돌아가기'를 세울 판 — 나가는 순간부터 서고(끊긴 채 나가도), 새 로비 답에 그 판이 없으면 걷힌다. */
    val matchToReturn: String? get() = leftMatchID?.takeIf { match == null && practice == null && !leftMatchEnded }

    /** [matchToReturn] 의 상대. 계정을 지운 사람이면 null. */
    val opponentToReturnTo: YutPerson? get() = if (matchToReturn == null) null else leftOpponent

    private fun rememberLeft(m: YutMatchState) {
        leftMatchID = m.id
        leftMatchEnded = false
        leftOpponent = m.seats?.firstOrNull { it.seatNo != m.mySeat }?.user
    }

    private fun isSame(a: String?, b: String?): Boolean = a != null && b != null && a.equals(b, ignoreCase = true)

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
        val wasPaused = !isWindowVisible
        isWindowVisible = true
        if (!reshownWhileOccluded) isWindowOccluded = false
        startPolling()
        scope.launch { refreshAll() }
        if (wasPaused) resumePlayback() else startPlaybackIfNeeded()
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
        val was = isWindowOccluded
        isWindowOccluded = isWindowVisible && !visible
        if (visible && isWindowVisible) startPolling() else stopPolling()
        // 가려진 동안(앱을 나간 동안) 움직임은 멈춘다. 돌아오면 하던 것을 처음부터 — 못 본 채 지나가지 않게.
        if (isWindowOccluded) stopPlayback() else if (was) resumePlayback()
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

    /** 판 중 안내를 켠 때 — 판을 다시 받으면 읽을 새([NOTICE_HOLD_MS])가 지난 안내를 끈다. */
    private var noticeAtMs = 0.0

    private fun noteFailure(error: Throwable) {
        noticeAtMs = clock().timeIntervalSince1970 * 1000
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
                if (line != null) {
                    noticeAtMs = clock().timeIntervalSince1970 * 1000
                    notice = line
                } else if (response.status == YutRPCStatus.ok) {
                    notice = null
                }
                response.state?.let { applyState(it) }
                response
            }
        }
    }

    private suspend fun act(operation: suspend (SupabaseWorkService, String) -> YutActionResponse): YutActionResponse? {
        val epoch = actsEpoch
        actsInFlight += 1
        isWorking = true
        try {
            return handle(perform(operation))
        } finally {
            // 겹친 요청은 둘 다 끝나야 풀린다.
            if (epoch == actsEpoch) {
                actsInFlight -= 1
                isWorking = actsInFlight > 0
            }
        }
    }

    /** 떠난 화면의 요청은 더 기다리지 않는다 — 늦은 답(길면 30초) 때문에 다음 화면의 단추가 잠겨 있지 않게. */
    private fun forgetActs() {
        actsEpoch += 1
        actsInFlight = 0
        isWorking = false
    }

    // MARK: 로비

    suspend fun refreshAll() {
        refreshLobby()
        val id = match?.id ?: lobby?.me?.room?.id ?: lobby?.me?.activeMatchId?.takeUnless { isSame(it, leftMatchID) }
        if (id != null && practice == null) refreshState(id)
    }

    /** 가벼운 로비([users] 거짓)는 받은 초대 · 내 방과 판만 읽는다 — 사람 목록 · 공개 방 · 전적은 들고 있던 값을 이어 붙인다(없으면 null = 아직 모름). */
    suspend fun refreshLobby(users: Boolean = true) {
        val result = perform { service, token -> service.yutLobby(token, users) } ?: return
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
                val before = lobby
                lobby = if (users) response else response.copy(
                    users = before?.users, publicRooms = before?.publicRooms, me = response.me?.copy(record = before?.me?.record),
                )
                pruneExpiredInvites()
                // 처음 본 초대만 알린다(살아 있는 것만 — 만료 · 내가 앉은 방은 본 것으로만 적는다).
                for (room in response.invites ?: emptyList()) {
                    if (seenInviteIDs.add(room.id.lowercase()) && visibleInvites.any { it.id == room.id }) onInviteArrived?.invoke(room)
                }
                leftMatchEnded = !isSame(response.me?.activeMatchId, leftMatchID)
                val active = response.me?.activeMatchId ?: response.me?.room?.id
                if (match == null && practice == null && active != null && !isSame(active, leftMatchID)) refreshState(active)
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

    /** 허브가 열릴 때(20초 스로틀) — 받은 초대를 가벼운 로비로 따라잡는다. 화면이 떠 있으면 사람 목록까지 읽는다. */
    fun refreshLobbyIfStale() {
        if (host?.session == null) return
        val last = lastLobbyAt
        if (last != null && clock().timeIntervalSince(last) <= lobbyPollSeconds) return
        lastLobbyAt = clock()
        val users = isWindowVisible
        scope.launch { refreshLobby(users) }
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
        forgetActs()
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
        leavePresses += 1
        rememberLeft(m)
        returningMatchID = null
        act { service, token -> service.yutLeave(token, id) }
    }

    suspend fun comeBack() {
        val m = match ?: return
        if (!m.isActive) return
        sendBack(m.id)
    }

    /** 로비에서 내가 나온 판으로 돌아간다. 답을 기다리는 동안에도, 못 열었을 때도(연결 끊김) 로비의 돌아가기는 그대로 남는다. */
    suspend fun returnToMatch() {
        val id = matchToReturn ?: return
        if (isSame(returningMatchID, id)) return
        returningMatchID = id
        sendBack(id)
        // 기다리는 사이 로그아웃했거나 다시 나갔다.
        if (!isSame(returningMatchID, id)) return
        if (match != null) leftMatchID = null else returningMatchID = null
    }

    private suspend fun sendBack(id: String) {
        val generation = resetGeneration
        val leaves = leavePresses
        val response = act { service, token -> service.yutBack(token, id) }
        // 서버가 그 순간 다른 요청으로 판을 잡고 있으면 기다리지 않고 `stale` 을 준다(두 사람이 함께 누른 때) — 말없이 안 풀리므로 한 번만 더 보낸다.
        // 그래도 안 풀리면 [돌아왔어요]가 그대로 남아 다시 누를 수 있다.
        if (response?.status != YutRPCStatus.stale) return
        delay(COME_BACK_RETRY_MS)
        // 그 사이 나간 사람도 '자리 비움'이라 자리만 보고 보내면 판으로 되돌려 놓는다. 답을 기다리는 요청이 있으면 그것(방금 누른 던지기)을 밀어내지 않는다.
        if (generation != resetGeneration || leaves != leavePresses || isWorking || reactionsInFlight > 0) return
        if (!isWindowVisible || isWindowOccluded) return
        val now = match ?: return
        val seat = now.mySeat?.toInt() ?: return
        // 움직임을 보여 주는 중인 [table] 이 아니라 방금 받은 판으로 본다.
        if (now.id != id || !now.isActive || actualTable?.isAway(seat) != true) return
        act { service, token -> service.yutBack(token, id) }
    }

    // MARK: 이모지 — 누른 사람 자리 카드에 잠깐 뜬다(내 것은 누르자마자, 상대 것은 초인종 · 폴링 조회로 · 맥 `YutStore.react` 와 같다)

    /** `act` 로 보내지 않는다 — 이모지를 보내는 동안 [윷 던지기]가 꺼지면 안 된다. */
    suspend fun react(key: String) {
        val m = match ?: return
        val seat = m.mySeat?.toInt() ?: return
        val face = YutWire.reactionFaces[key] ?: return
        if (!canReact || !m.isActive) return
        val id = m.id
        val generation = resetGeneration
        canReact = false
        val cooldownMs = (reactionCooldownSeconds * 1000).toLong()
        val sincePress = scope.launch { delay(cooldownMs) }
        adoptReactions(id)
        val shown = showReaction(face, seat)
        reactionsInFlight += 1
        val result = try {
            perform { service, token -> service.yutReact(token, id, key) }
        } finally {
            reactionsInFlight -= 1
        }
        // 누른 뒤 2.3초와 답을 받은 뒤 2초 가운데 늦은 쪽에 켠다 — 서버는 받은 때부터 2초를 재서, 늦게 닿은 첫 것 뒤의 두 번째를 버린다.
        scope.launch {
            delay((cooldownMs - 300).coerceAtLeast(0))
            sincePress.join()
            if (generation == resetGeneration) canReact = true
        }
        handle(result)
        if (result is DuelCall.Success && result.value.status == YutRPCStatus.ok) return
        // 안 갔으면 내 화면에만 남겨 두지 않는다. 까닭은 안내 한 줄로 잠깐 — 차례 글을 계속 덮지 않게 걷는다.
        dropReaction(seat, shown)
        val failed = notice ?: return
        scope.launch {
            delay((reactionShowSeconds * 1000).toLong())
            if (generation == resetGeneration && notice == failed) notice = null
        }
    }

    /** 그 편 카드에 띄울 이모지(같은 편이 둘이면 나중 것). 연습판에는 없다. */
    fun reactionBubble(side: Int, table: YutTable): YutReactionBubble? {
        if (table.isPractice || reactionMatchID != table.matchID) return null
        return table.game.setup.seats(side).mapNotNull { reactionBubbles[it] }.maxByOrNull { it.id }
    }

    /** 서버 판에 실린 최근 이모지에서 처음 보는 상대 것만 띄운다(내 것은 누를 때 이미 띄웠다). */
    private fun noteReactions(state: YutMatchState) {
        adoptReactions(state.id)
        val serverNow = clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs
        for (row in (state.reactions ?: emptyList()).sortedBy { it.atMs ?: 0.0 }) {
            val seat = row.seatNo ?: continue
            val face = YutWire.reactionFaces[row.key] ?: continue
            if (seat == state.mySeat || !seenReactions.add("$seat#${row.key}#${(row.atMs ?: 0.0).toLong()}")) continue
            // 처음 볼 때 이미 오래된 것은 안 띄운다(서버는 최근 10초를 싣는다 — 늦게 연 화면에 지난 것이 뜨지 않게).
            if (row.atMs?.let { serverNow - it > REACTION_STALE_MS } == true) continue
            showReaction(face, seat.toInt())
        }
    }

    private fun adoptReactions(matchID: String) {
        if (reactionMatchID == matchID) return
        reactionMatchID = matchID
        seenReactions.clear()
        reactionBubbles = emptyMap()
    }

    private fun showReaction(face: String, seat: Int): Int {
        reactionSerial += 1
        val id = reactionSerial
        reactionBubbles = reactionBubbles + (seat to YutReactionBubble(id, face))
        scope.launch {
            delay((reactionShowSeconds * 1000).toLong())
            dropReaction(seat, id)
        }
        return id
    }

    private fun dropReaction(seat: Int, id: Int) {
        if (reactionBubbles[seat]?.id == id) reactionBubbles = reactionBubbles - seat
    }

    /** 끝난 판 화면에서 로비로. */
    fun backToLobby() {
        botJob?.cancel()
        botJob = null
        practice = null
        if (match?.isForming != true) match = null
        forgetActs()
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
                // 판을 다시 받았으면 지난 안내(연결 확인 등)를 걷는다 — 이 줄이 차례 글을 덮는다. 새 판이 필요하다는 안내는 남긴다.
                val held = clock().timeIntervalSince1970 * 1000 - noticeAtMs
                if (notice != null && !updateRequired && match?.isActive == true && held >= NOTICE_HOLD_MS) notice = null
            }
        }
    }

    /** 윷 던지기(연습판이면 로컬). */
    suspend fun throwSticks() {
        if (!acceptsInput) return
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
        if (!acceptsInput) return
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
        // 내가 나온 판은 로비의 돌아가기로만 연다. 늦게 온 답 · 폴링 · 앱을 다시 켠 뒤의 첫 조회가 모두 이 문을 지난다(끝난 판의 늦은 답도 결과 화면을 열지 않는다).
        if (current?.id != state.id && !state.isForming && !isSame(state.id, returningMatchID)) {
            val awayReason = state.mySeat?.let { state.seat(it.toInt())?.awayReason }
            if (state.isActive && awayReason == AWAY_BY_LEAVING) rememberLeft(state)
            if (isSame(state.id, leftMatchID)) return ApplyOutcome.ignored
        }
        val old = if (current?.id == state.id) current else null
        val wasFinished = old?.isFinished == true
        if (old == null) invitedUserIDs = emptySet()
        match = state
        noteReactions(state)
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

    /** 컴퓨터가 둘 차례인가. */
    private val practiceBotShouldPlay: Boolean
        get() = practice?.let { it.game.winnerSide == null && it.game.turnSeat != it.mySeat } ?: false

    /** 컴퓨터 차례면 한 걸음씩 둔다 — 앞 움직임이 다 끝난 뒤에([startPlaybackIfNeeded]). */
    internal fun resumePracticeBotIfNeeded() = startPlaybackIfNeeded()

    // MARK: 재생 — 한 번에 한 움직임


    /** 화면이 알려 주는 '애니메이션 삭제' 설정. */
    fun setReducesMotion(on: Boolean) {
        if (playback.reducesMotion != on) playback = playback.copy(reducesMotion = on)
    }

    /** 화면에서 말을 골랐다 — 깔린 윷가락을 바로 걷는다. */
    fun didPickPiece() {
        playback = playback.finishedReading(playNow())
    }

    private fun syncPracticePlayback() {
        if (practice == null) {
            if (playback.target?.isPractice == true) playback = playback.reset(null)
            return
        }
        actualTable?.let { feed(listOf(it)) }
    }

    private fun syncMatchPlayback() {
        if (practice != null) return
        val m = match
        val now = actualTable
        if (m == null || now == null) {
            playback = playback.reset(null)
            playedSeq = 0
            return
        }
        val base = playback.target
        if (base != null && base.matchID == now.matchID) {
            feed(YutPlayback.steps(base, now, m.events ?: emptyList(), playedSeq))
        } else {
            playback = playback.reset(now)
        }
        playedSeq = m.seq
    }

    private fun feed(tables: List<YutTable>) {
        playback = playback.push(tables, playNow())
        startPlaybackIfNeeded()
    }

    private fun resumePlayback() {
        playback = playback.restarted(playNow())
        startPlaybackIfNeeded()
    }

    private fun stopPlayback() {
        botJob?.cancel()
        botJob = null
    }

    /**
     * 재생 박자 하나 — 움직임이 끝날 때까지 기다렸다 다음 것을, 다 보여 줬으면 컴퓨터의 다음 걸음을 시작한다(이미 돌고 있으면 그대로).
     * 안 보이는 화면은 재생하지 않는다(`practiceDelaySeconds == 0` 은 시험의 빠른 판).
     */
    private fun startPlaybackIfNeeded() {
        if (botJob != null) return
        if ((!isWindowVisible || isWindowOccluded) && practiceDelaySeconds != 0.0) return
        if (playback.isIdle && !practiceBotShouldPlay) return
        val generation = resetGeneration
        botJob = scope.launch {
            val mine = coroutineContext[Job]
            try {
                while (isActive && generation == resetGeneration) {
                    val left = if (isWindowVisible) playback.secondsLeft(playNow()) else null
                    if (left != null) {
                        // 밀리초로 올려 기다린다 — 내리면 끝 바로 앞에서 헛돈다.
                        if (left > 0) delay(max(1L, ceil(left * 1000 - 1e-6).toLong()))
                        playback = playback.advanced(playNow())
                        continue
                    }
                    if (!practiceBotShouldPlay) break
                    delay((practiceDelaySeconds * 1000).toLong())
                    if (generation != resetGeneration) break
                    // 쉬는 사이 새 움직임이 들어왔으면 그것부터.
                    if (isWindowVisible && !playback.isIdle) continue
                    practiceBotStep()
                }
            } finally {
                // 멈췄다 새로 선 박자를 지우지 않는다.
                if (botJob === mine) botJob = null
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
                    if (m != null && (m.isForming || m.isActive)) refreshState() else refreshLobby(users = isWindowVisible)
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
        forgetActs()
        leftMatchID = null
        leftOpponent = null
        returningMatchID = null
        updateRequired = false
        serverMissing = false
        invitedUserIDs = emptySet()
        seenInviteIDs.clear()
        finishedSeen.clear()
        lastLobbyAt = null
        playback = playback.reset(null)
        playedSeq = 0
        reactionMatchID = null
        seenReactions.clear()
        reactionBubbles = emptyMap()
        canReact = true
        isWindowOccluded = false
    }
}
