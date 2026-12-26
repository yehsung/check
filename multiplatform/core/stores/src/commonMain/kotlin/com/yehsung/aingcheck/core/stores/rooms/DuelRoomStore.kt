// 원본: Sources/CheckCore/DuelRooms.swift(DuelRoomStore · DuelRoomLiveService) · DuelRoomAdoption.swift @ main 341eb4e3 — 판 9 1:1 대기방
//       · Sources/CheckMobileKit/Games/GamesDuelRooms.swift(GamesDuelRoomsRules) @ 9774e23b
//
// 이 스토어가 지키는 것(맥 · 아이폰과 같다):
//  ① 방장 기기는 방이 열려 있는 동안 화면과 상관없이 숨(duel_room_ping)을 쉰다(20초 · 게임 초인종이 오면 바로 · 1초에 한 번).
//  ② 숨이 '시작됨 + 판 id' 를 돌려주면 그 방마다 **한 번** onRoomStarted — 앱이 그 판을 그 게임 스토어로 받아 원래 길로 판 화면을 연다.
//     참가자는 join 이 ok 면 onJoined.
//  ③ 응답 상태는 모르는 값이 와도 죽지 않는다. 문이 닫혀 있으면(unsupported_client) 방 칸을 감춘다.
package com.yehsung.aingcheck.core.stores.rooms

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelText
import com.yehsung.aingcheck.core.stores.games.DuelStakes
import com.yehsung.aingcheck.core.stores.games.resolveNotice
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.wire.rooms.DuelRoom
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomCall
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomText
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomsResponse
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** 방 RPC 한 번(시험이 바꿔 낀다). */
fun interface DuelRoomServing {
    suspend fun call(call: DuelRoomCall): DuelRoomsResponse

    /** 〔판 10 · WP-05〕 서버 문(모드 · `features.stake_free`). 기본 legacy(시험 가짜 · Windows) — 폰은 [DuelRoomLiveService] 가 세션의 서버 문을 빌린다. */
    val groupGates: GroupGates get() = GroupGates.legacyFallback
}

/** 실제 서버 — 1:1 대결 RPC 공용 몸통(duelRPC)으로 부른다. 세션이 바뀌면 결과를 버린다. */
class DuelRoomLiveService(private val context: SessionContext) : DuelRoomServing {
    override val groupGates: GroupGates get() = context.serverGate.state.gates

    override suspend fun call(call: DuelRoomCall): DuelRoomsResponse {
        val userID = context.sessionStore.userID ?: throw kotlinx.coroutines.CancellationException("로그인 전")
        val generation = context.generation
        val service = context.service
        val body = service.encode(com.yehsung.aingcheck.core.wire.rooms.DuelRoomBody.serializer(), call.body)
        val response = context.withSessionRetry { session ->
            if (context.generation != generation || session.userID != userID) throw kotlinx.coroutines.CancellationException("세션이 바뀌었다")
            service.duelRPC(call.rpcName, body, session.accessToken, DuelRoomsResponse.serializer())
        }
        if (context.generation != generation || context.sessionStore.userID != userID) throw kotlinx.coroutines.CancellationException("세션이 바뀌었다")
        return response
    }
}

/** 대기방 절의 순수 판정(시험이 값으로 잰다 — 아이폰 GamesDuelRoomsRules). */
object DuelRoomsRules {
    /** 목록을 다시 읽는 주기(초) — 맥 DuelRoomsTab 과 같은 15초. */
    const val refreshSeconds = 15.0
    /** 이 방에 들어갈 루비가 있는가(잔액을 모르면 막지 않는다 — 서버가 다시 잰다). 판돈 없는 방(0)은 언제나 참. */
    fun affordable(stake: Long, balance: Long?): Boolean = DuelStakes.affordable(stake, balance)
    /** [참가]를 누를 수 있는가: 루비 · 걸린 일 없음 · 이 게임에 내 방이 열려 있지 않음. */
    fun canJoin(room: DuelRoom, store: DuelRoomStore, game: DuelRoomGame): Boolean =
        affordable(room.stake, store.rubyBalance) && !store.isBusy && store.myOpenRoom(game) == null
}

class DuelRoomStore(
    parentScope: CoroutineScope,
    private var service: DuelRoomServing? = null,
    /** 1970 기준 밀리초(벽시계). */
    private val clockMs: () -> Double,
    private val pingSeconds: Double = PING_SECONDS,
    /** 기다리기(가상 시간 위에서 도는 delay). */
    var sleep: suspend (Double) -> Unit = { seconds -> delay((seconds * 1000).toLong()) },
) {
    companion object {
        /** 방장 숨 간격(서버는 75초 안 본 방을 목록에서 뺀다). */
        const val PING_SECONDS = 20.0
    }

    private val work = SupervisorJob(parentScope.coroutineContext[Job])
    private val scope = CoroutineScope(parentScope.coroutineContext + work)

    var rooms: Map<DuelRoomGame, List<DuelRoom>> by mutableStateOf(emptyMap())
        private set
    var loadedGames: Set<DuelRoomGame> by mutableStateOf(emptySet())
        private set
    /** 내 방(열림 · 막 시작). */
    var myRoom: DuelRoom? by mutableStateOf(null)
        private set
    /** 문(서버 duel__capable). null = 아직 모름. 거짓이면 방 칸을 감춘다. */
    var doorOpen: Boolean? by mutableStateOf(null)
        private set
    var stakes: List<Long> by mutableStateOf(listOf(3L, 5L, 10L))
        private set
    var isBusy: Boolean by mutableStateOf(false)
        private set
    var notice: String? by mutableStateOf(null)
    var selectedStake: Long by mutableStateOf(5L)

    /** 〔판 14 · 그룹 게임 잠그기〕 조립이 채우는 막힘 문(거절의 그룹 이름 · 다시 읽기). 없으면 이름 없는 한 줄. */
    var gameBlockHook: com.yehsung.aingcheck.core.stores.games.GameBlockHook? = null

    /**
     * 열기 · 들어가기 거절 한 줄. 〔판 14 · GGL v2〕 같은 그룹 사람끼리라 거절(`game_blocked`) = 그룹 이름 붙은 글 + 그룹 목록 다시 읽기 ·
     * v1 의 방장 막힘(`room_gone` + `host_game_blocked` — v2 서버는 보내지 않는다) = 이름 · 까닭 없는 상대 글.
     */
    private fun refusal(game: DuelRoomGame, response: DuelRoomsResponse, stake: Long): String? = when {
        // 〔판 15 · 게임 끄고 켜기〕 꺼진 게임의 방 열기 · 들어가기 — 안내 한 줄 + 스위치 곧바로 다시 읽기(받으면 그 게임 칸이 숨는다).
        isSwitchedOff(response) -> {
            gameBlockHook?.switchedOff()
            com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        }
        response.status == DuelRoomStatus.gameBlocked -> {
            gameBlockHook?.serverRefused()
            gameBlockHook?.reason(blockKey(game)) ?: DuelRoomText.gameBlocked
        }
        response.status == DuelRoomStatus.roomGone && response.reason == "host_game_blocked" -> DuelRoomText.hostGameBlocked
        else -> DuelRoomText.notice(response.status, response.need ?: stake)
    }

    /** 서버가 `game_off` 로 거절했다(status — 축구 몫이 `room_gone` + reason 으로 와도 같다). */
    private fun isSwitchedOff(response: DuelRoomsResponse): Boolean =
        response.status == DuelRoomStatus.gameOff || response.reason == com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.status

    /** 방 참가 실패가 '방이 닫힘'인가(`host_…` 또는 사유 없음) — 게임을 가리지 않는 공용 규칙. */
    private fun roomGoneClosesRoom(reason: String?): Boolean = reason.isNullOrEmpty() || reason.startsWith("host_")

    /** 그 게임 몫 거절(`room_gone` + `reason`)의 한 줄 — 글은 그 게임의 상태 글 한 곳에서 읽는다. null = 띄울 글 없음(공용 한 줄로). */
    private fun ownRefusalLine(game: DuelRoomGame, reason: String?): String? = when (game) {
        DuelRoomGame.tankDuel -> TankDuelText.roomGoneReason(reason)
        DuelRoomGame.bumpSoccer -> if (shipsBumpSoccer()) BumpSoccerDuelText.roomGoneReason(reason) else null
        else -> null
    }

    private fun blockKey(game: DuelRoomGame): String = when (game) {
        DuelRoomGame.crossyDuel -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.crossy
        // 〔12-18〕 탱크 1:1 은 그룹 잠금 키 'tank'(혼자 · 1:1 한 키 — GameBlockKeys.keyOf("tank_duel")).
        DuelRoomGame.tankDuel -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.tank
        else -> game.rawValue
    }
    /** 화면이 그리는 시각(대기 시간 줄) — 목록을 다시 읽을 때마다 바뀐다. */
    var tickMs: Double by mutableStateOf(0.0)
        private set

    /** 루비 잔액(앱 미러). [참가] · 판돈 버튼을 미리 막는 데만 쓴다(서버가 다시 잰다). */
    var rubyBalanceSource: (() -> Long?)? = null
    val rubyBalance: Long? get() = rubyBalanceSource?.invoke()

    /** 방장 기기 — 내 방에 사람이 들어와 판이 섰다(방마다 한 번). */
    var onRoomStarted: ((DuelRoomGame, String) -> Unit)? = null
    /** 참가자 — 참가 ok(그 게임 판 id). */
    var onJoined: ((DuelRoomGame, String) -> Unit)? = null

    private var serverOffsetMs = 0.0
    private val handledStarts = HashSet<String>()
    private var pingTask: Job? = null
    private var generation = 0
    private var lastSignalPingAt = Double.NEGATIVE_INFINITY

    val isAvailable: Boolean get() = service != null && doorOpen == true

    /** 〔판 10 · WP-05〕 '판돈 없이' 기능 문(`features.stake_free`). */
    val stakeFreeOpen: Boolean get() = service?.groupGates?.stakeFree == true

    /** group 모드인가(신고 길 · 로비 글). */
    val isGroupMode: Boolean get() = service?.groupGates?.isGroupMode == true

    /** 방 만들기 판돈 칸 — 서버 `stakes`. 0 '판돈 없이'는 서버 목록에 0 + 문이 열렸을 때만 맨 앞(대결 8종과 같은 규칙). */
    val offeredStakes: List<Long> get() = DuelStakes.offered(stakes, stakeFreeOpen)
    val serverNowMs: Double get() = clockMs() + serverOffsetMs

    fun rooms(game: DuelRoomGame): List<DuelRoom> = rooms[game] ?: emptyList()
    fun myOpenRoom(game: DuelRoomGame): DuelRoom? = myRoom?.takeIf { it.isOpen && it.game == game }
    /** 다른 게임에 열어 둔 내 방(이 게임 로비에 한 줄로 알린다). */
    fun myOpenRoomOtherThan(game: DuelRoomGame): DuelRoom? = myRoom?.takeIf { it.isOpen && it.game != null && it.game != game }
    fun waitedSeconds(room: DuelRoom): Long = maxOf(0L, ((serverNowMs - room.createdMs) / 1000).toLong())

    // ---------------------------------------------------------------- 부르기

    // 〔판 20 · 전체 점검 12-23〕 방 열기 · 닫기 · 들어가기는 부른 화면이 사라져도 끝까지 간다(로비의 화면 범위에서 부른다). 끊기면 서버는 판을 세웠는데
    // 앱은 그 판을 모른다 — 판돈이 걸린 판이 화면 없이 흘러간다. 도는 동안 [isBusy] 가 남으므로 두 번 가지 않는다.

    suspend fun refresh(game: DuelRoomGame) {
        val response = perform(DuelRoomCall.list(game)) ?: return
        if (response.status != DuelRoomStatus.ok) return
        rooms = rooms + (game to (response.rooms ?: emptyList()))
        loadedGames = loadedGames + game
        response.stakes?.takeIf { it.isNotEmpty() }?.let { stakes = it }
        tickMs = serverNowMs
        applyMyRoom(response.myRoom)
    }

    suspend fun open(game: DuelRoomGame, stake: Long) = outlivingTheScreen { openRoom(game, stake) }

    private suspend fun openRoom(game: DuelRoomGame, stake: Long) {
        if (isBusy) return
        isBusy = true
        val gen = generation
        try {
            val response = perform(DuelRoomCall.open(game, stake)) ?: return
            if (response.status != DuelRoomStatus.ok) {
                notice = refusal(game, response, stake)
                return
            }
            notice = null
            selectedStake = stake
            applyMyRoom(response.myRoom)
        } finally {
            if (gen == generation) isBusy = false // 그사이 로그인이 바뀌었으면 다음 사람의 자리다
        }
    }

    suspend fun closeMyRoom() = outlivingTheScreen { closeRoom() }

    private suspend fun closeRoom() {
        val room = myRoom ?: return
        if (!room.isOpen || isBusy) return
        isBusy = true
        val gen = generation
        var refreshGame: DuelRoomGame? = null
        try {
            val response = perform(DuelRoomCall.close(room.id)) ?: return
            if (response.status == DuelRoomStatus.ok || response.status == DuelRoomStatus.notFound) {
                applyMyRoom(response.myRoom)
                refreshGame = room.game
            }
        } finally {
            if (gen == generation) isBusy = false // 그사이 로그인이 바뀌었으면 다음 사람의 자리다
        }
        refreshGame?.let { refresh(it) }
    }

    suspend fun join(room: DuelRoom) = outlivingTheScreen { joinRoom(room) }

    private suspend fun joinRoom(room: DuelRoom) {
        val game = room.game ?: return
        if (isBusy) return
        isBusy = true
        val gen = generation
        val response = try {
            perform(DuelRoomCall.join(room.id))
        } finally {
            if (gen == generation) isBusy = false // 그사이 로그인이 바뀌었으면 다음 사람의 자리다
        } ?: return
        val matchID = response.matchID
        if (response.status == DuelRoomStatus.ok && !matchID.isNullOrEmpty()) {
            notice = null
            rooms = rooms + (game to rooms(game).filter { it.id != room.id })
            onJoined?.invoke(game, matchID.lowercase())
            return
        }
        // 〔판 15 · 게임 끄고 켜기〕 꺼진 게임 방 — 그 방 줄을 지우고 끝(다시 읽으면 꺼진 방이 또 보인다 · 계약 §5).
        if (isSwitchedOff(response)) {
            notice = refusal(game, response, room.stake)
            rooms = rooms + (game to rooms(game).filter { it.id != room.id })
            return
        }
        // 박치기 축구 몫 거절(server_busy · dispute_hold · pair_hold …)은 공용 바꿈표에 없어 `room_gone` + `reason` 으로 온다 — **방은 그대로
        // 열려 있다**(계약 §9 · 아이폰 DuelRoomStore.join). 그 까닭 문구를 띄우고 방 줄은 지우지 않는다. `host_…` 이면 방이 닫혔다(공용 '방이 닫혔어요').
        // 〔12-18〕 탱크 1:1 도 같은 문(서버 tank_duel 몫 거절도 `room_gone` + `reason` — 아이폰 DuelRoomStore.join 과 같은 조건).
        if (response.status == DuelRoomStatus.roomGone && (game == DuelRoomGame.bumpSoccer || game == DuelRoomGame.tankDuel) &&
            !roomGoneClosesRoom(response.reason)
        ) {
            // 〔판 14 · GGL v2〕 축구 몫 `game_blocked` 도 같은 문 — 그룹 이름을 붙이고 그룹 목록을 다시 읽는다(이름 없는 줄로 남지 않게).
            notice = gameBlockHook.resolveNotice(blockKey(game), ownRefusalLine(game, response.reason))
                ?: DuelRoomText.notice(DuelRoomStatus.invalid, room.stake)
            refresh(game)
            return
        }
        notice = refusal(game, response, room.stake)
        if (response.status == DuelRoomStatus.roomGone || response.status == DuelRoomStatus.hostBusy) {
            rooms = rooms + (game to rooms(game).filter { it.id != room.id })
        }
        refresh(game)
    }

    suspend fun ping() {
        val response = perform(DuelRoomCall.ping) ?: return
        if (response.status != DuelRoomStatus.ok) return
        applyMyRoom(response.myRoom)
    }

    /** 게임 초인종이 왔다 — 내 방이 열려 있으면 바로 숨을 쉰다(방에 사람이 들어온 신호일 수 있다). 1초에 한 번. */
    fun handleGameSignal() {
        if (myRoom?.isOpen != true) return
        val now = clockMs()
        if (now - lastSignalPingAt < 1000) return
        lastSignalPingAt = now
        scope.launch { ping() }
    }

    fun attach(service: DuelRoomServing) {
        reset()
        this.service = service
    }

    /** 로그아웃 · 계정 바뀜(서비스 배선은 그대로). */
    fun reset() {
        generation += 1
        pingTask?.cancel()
        pingTask = null
        rooms = emptyMap()
        loadedGames = emptySet()
        myRoom = null
        doorOpen = null
        notice = null
        isBusy = false
        handledStarts.clear()
    }

    // ---------------------------------------------------------------- 안쪽

    private fun applyMyRoom(room: DuelRoom?) {
        myRoom = room
        val game = room?.game
        val matchID = room?.matchID
        if (room != null && room.isStarted && game != null && matchID != null && handledStarts.add(room.id)) {
            onRoomStarted?.invoke(game, matchID.lowercase())
        }
        updatePing()
    }

    private fun updatePing() {
        if (myRoom?.isOpen != true) {
            pingTask?.cancel()
            pingTask = null
            return
        }
        if (pingTask != null) return
        val gen = generation
        pingTask = scope.launch {
            while (isActive) {
                sleep(pingSeconds)
                if (gen != generation) return@launch
                if (myRoom?.isOpen != true) {
                    pingTask = null
                    return@launch
                }
                ping()
            }
        }
    }

    private suspend fun perform(call: DuelRoomCall): DuelRoomsResponse? {
        val service = service ?: return null
        val gen = generation
        val sentMs = clockMs()
        return try {
            val response = service.call(call)
            if (gen != generation) return null
            val now = response.serverNowMs
            if (now != null && now.isFinite() && now > 0) serverOffsetMs = now - (sentMs + clockMs()) / 2
            when (response.status) {
                DuelRoomStatus.unsupportedClient -> doorOpen = false
                DuelRoomStatus.ok -> doorOpen = true
                else -> Unit
            }
            response
        } catch (e: Throwable) {
            if (gen != generation || AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return null
            notice = DuelRoomText.notice(DuelRoomStatus.unknown)
            null
        }
    }
}
