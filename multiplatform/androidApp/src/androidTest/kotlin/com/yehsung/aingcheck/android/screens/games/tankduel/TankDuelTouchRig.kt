// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 탱크 1:1 '손가락으로 한 판' 기기 시험 판(아이폰 DEBUG 판 MobileDemoTankDuelTouchRig 와 같은 몫).
//
// 서버 · 두 번째 기기 없이 에뮬레이터 한 대에서 한 판을 끝까지 두려고 세운다:
//   - 진짜 TankDuelStore 둘 — 나(화면 TankDuelPhoneScreen 이 붙는다) · 상대(화면 없는 기기 안 봇 · 맥 키보드 길 setMove/aim/pressFire).
//   - 두 스토어는 메모리 입력 채널(MemoryLockstepHub — Phoenix 봉투 글자 그대로)로 장을 주고받는다.
//   - 보고(tank_duel_report) · 조회(tank_duel_state) · 로비(tank_duel_lobby)는 기기 안 스텁(Ktor MockEngine)이 받는다. 두 최종 보고가 같으면 끝난 판을 돌려준다.
//   - 시계는 진짜다(기기 단조 시계 · 벽시계). 스토어 판 루프 · 화면 프레임 루프 · 허브 건넴 · 상대 봇이 모두 메인 스레드에서 실제 시간으로 돈다.
// 손가락 → TankStick → TankDuelFacts.setMoves → 코어 걸쇠 → 엔진 길은 하나도 흉내 내지 않는다(시험은 화면 좌표에 시스템 터치를 넣는다).
//
// 출시 판에 없다: 이 파일은 androidApp/src/androidTest 소스셋에만 있다 → 계측 시험 APK(com.yehsung.aingcheck.test)에만 컴파일되고
// 앱 APK(debug · release) · AAB 에는 들어가지 않는다(앱 코드 · 매니페스트 · 빌드 파일은 바꾸지 않았다. 확인: 앱 APK dex 에 이 클래스 이름이 없다).
// 진짜 판과 다른 점: 상대가 기기 안 봇 · 망은 메모리(지연 · 잃음 없음) · 서버는 스텁 · 탱크 그림은 예비 모양(승인된 그림은 -e tankArtDir).
// 앱 셸 판(TankDuelShellTouchDeviceTest): [existingMe] 로 조립 앱의 진짜 스토어(GamesStore.tankDuel)를 '나'로 받는다 — 화면은 셸의 진짜 길
// (NavGraph → TankDuelRoute → TankDuelPhoneScreen)이 그리고, 그 스토어의 서버 부름은 기기 스텁 서버가 [reply] 로 넘긴다. 망만 메모리 채널로 바꾼다.
package com.yehsung.aingcheck.android.screens.games.tankduel

import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepChannel
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.aim
import com.yehsung.aingcheck.core.stores.tankduel.pressFire
import com.yehsung.aingcheck.core.stores.tankduel.screen
import com.yehsung.aingcheck.core.stores.tankduel.setMove
import com.yehsung.aingcheck.core.stores.tankduel.takesKeys
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TankDuelFrames
import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyMe
import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelNet
import com.yehsung.aingcheck.core.wire.games.TankDuelPlayer
import com.yehsung.aingcheck.core.wire.games.TankDuelServerState
import com.yehsung.aingcheck.core.wire.games.TankDuelStatus
import com.yehsung.aingcheck.core.wire.games.TankDuelUserRow
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import com.yehsung.aingcheck.core.wire.games.TankDuelWireRules
import com.yehsung.aingcheck.ui.games.gomoku.FakeBoardHost
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelFacts
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockEngineConfig
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.headersOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import java.util.Collections
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import android.os.SystemClock
import com.yehsung.aingcheck.core.session.app.SessionClock

/**
 * 기기 안 탱크 1:1 한 판. **메인 스레드에서 만들고 부른다**(스토어 · 허브는 메인 스레드 것이다 — 시험 스레드는 [look] 을 runOnMainSync 로 읽는다).
 * [meSide] 0 = 왼쪽(L) 자리. 상대 봇은 [peerMode] 로 고른다 — 조작 하나하나를 재는 동안은 [PeerMode.Calm](겨누기만), 판을 끝낼 때는 [PeerMode.Play].
 */
class TankDuelTouchRig(
    val meSide: Int = 0,
    val seed: Long = 20_261_222L,
    /** '나' 사용자 id(셸 판은 스텁 로그인 id). */
    val meID: String = ME,
    /** 셸 판 — 조립 앱의 진짜 탱크 1:1 스토어(없으면 여기서 만든다). */
    existingMe: TankDuelStore? = null,
) {
    companion object {
        const val ME = "0000000a-0000-4000-8000-0000000000a1"
        const val PEER = "0000000b-0000-4000-8000-0000000000b2"
        const val MATCH = "7a7c0000-0000-4000-8000-000000001222"
        val NET = TankDuelNet(
            inputDelay = 2, edgeDelay = 4, rollbackMax = 10, sendHz = 20, heartbeatMs = 3_000, reportFloorMs = 250,
            finalGraceMs = 10_000, awayBudgetMs = 15_000, stallMs = 15_000, slowLinkRttMs = 300,
        )
    }

    /** 상대 봇: Idle = 아무것도 안 함 · Calm = 나를 겨누기만(움직이지 않고 쏘지 않음) · Play = 움직이고 1.6초마다 쏜다. */
    enum class PeerMode { Idle, Calm, Play }

    data class Spot(val x: Int, val y: Int)

    /** 시험이 '눈'으로 읽는 한 장(조작 함수는 부르지 않는다). */
    data class Look(
        val screen: TankDuelScreen?,
        val phase: TankDuelPhase?,
        val round: Long?,
        val mine: Spot?,
        val mineConfirmed: Spot?,
        val mineOnPeer: Spot?,
        val theirs: Spot?,
        val held: List<Int>,
        val heldMoves: Int,
        val takesKeys: Boolean,
        val myShellIds: Set<Long>,
        val nextMineId: Long?,
        val myMines: Int,
        val myScore: Long,
        val theirScore: Long,
        val hasFinal: Boolean,
        val finished: Boolean,
        val peerFinished: Boolean,
        val resultUnlocked: Boolean,
        val matchGone: Boolean,
    )

    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    val hub = MemoryLockstepHub()
    val seat = TankDuelSeat(meSide)
    val art = TankArt(tankArtSourceFromArgs())
    @Volatile var peerMode: PeerMode = PeerMode.Calm

    /** 사람 → 최종 보고(`p_final`). 둘 다 오면 조회가 끝난 판을 돌려준다. */
    val finals: MutableMap<String, JsonObject> = ConcurrentHashMap()
    val reportKinds: MutableList<String> = Collections.synchronizedList(mutableListOf())
    val rpcCalls: MutableList<String> = Collections.synchronizedList(mutableListOf())
    @Volatile var finalMismatch: String? = null
    @Volatile private var startAtMs: Double? = null

    /** 가짜 서버 시계 = 데모 기준 시각 + 기기 단조 시계(구조 시험 R2: 벽시계는 앱 조립 지점에서만 — 언덕 증거 시험과 같은 꼴). 나·상대 스토어 · 서버가 이 하나를 같이 본다. */
    private val clockT0 = SystemClock.elapsedRealtime()
    fun serverNowMs(): Double = SessionClock.demoInstant.timeIntervalSince1970 * 1_000.0 + (SystemClock.elapsedRealtime() - clockT0)

    val me: TankDuelStore = existingMe?.also { s ->
        s.clock = { SwiftDate(serverNowMs() / 1_000.0) }
        s.makeChannel = { MemoryLockstepChannel(hub, LockstepWireFrame.wideVersion) }
    } ?: store(ME)
    val peer: TankDuelStore = store(PEER)
    val facts = TankDuelFacts(me, rubyBalance = { 10L }, myUserID = { meID })

    private fun store(user: String): TankDuelStore {
        val engine = MockEngine(
            MockEngineConfig().apply {
                addHandler { request ->
                    val rpc = request.url.encodedPath.removePrefix("/rest/v1/rpc/")
                    val text = (request.body as? OutgoingContent.ByteArrayContent)?.bytes()?.decodeToString() ?: ""
                    val body = if (text.isBlank()) JsonObject(emptyMap()) else Json.parseToJsonElement(text).jsonObject
                    rpcCalls += "$user:$rpc"
                    val reply = reply(user, rpc, body)
                    if (reply == null) {
                        respond("""{"message":"not scripted"}""", HttpStatusCode.InternalServerError, headersOf(HttpHeaders.ContentType, "application/json"))
                    } else {
                        respond(reply, HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json"))
                    }
                }
            },
        )
        val wall = { SwiftDate(serverNowMs() / 1_000.0) }
        val service = SupabaseWorkService(
            projectURL = "https://stub.invalid",
            anonKey = "stub-anon-key",
            client = HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
            clock = wall,
            text = RulesWireTextRules,
            newUUIDString = { UUID.randomUUID().toString().uppercase() },
        )
        val host = FakeBoardHost(service, user, AppConfig(duelsEnabled = true), wall)
        val s = TankDuelStore(host, scope, wall)
        s.makeChannel = { MemoryLockstepChannel(hub, LockstepWireFrame.wideVersion) }
        return s
    }

    /** 서버 스텁 답(셸 판은 기기 스텁 서버의 extra 가 '나'의 부름을 여기로 넘긴다). 모르는 부름은 null. */
    fun reply(user: String, rpc: String, body: JsonObject): String? = when (rpc) {
        TankDuelWire.RPC.report -> {
            val kind = (body["p_kind"] as? JsonPrimitive)?.content ?: "-"
            reportKinds += "$user:$kind"
            if (kind == "final") (body["p_final"] as? JsonObject)?.let { finals[user] = it }
            """{"status":"ok"}"""
        }
        TankDuelWire.RPC.state -> finishedStateJson(user) ?: """{"status":"ok"}"""
        TankDuelWire.RPC.lobby -> lobbyJson()
        TankDuelWire.RPC.resign -> {
            resigns += user
            """{"status":"ok"}"""
        }
        TankDuelWire.RPC.challenge -> {
            challenges += user
            """{"status":"ok"}"""
        }
        else -> null
    }

    /** 기권 부름을 보낸 사람(셸 판 — [기권] 확인이 서버까지 갔나). */
    val resigns: MutableList<String> = Collections.synchronizedList(mutableListOf())

    /** 신청 부름을 보낸 사람(결과 카드 [다시 하기] → 같은 상대에게 다시 신청). */
    val challenges: MutableList<String> = Collections.synchronizedList(mutableListOf())

    /** 지금 서버 판 번호([rematchAccepted] 가 새 판으로 바꾼다). */
    @Volatile var matchID: String = MATCH
        private set

    private val leftUser: String get() = if (meSide == 0) meID else PEER

    /** 서버 판 한 장(부르는 사람 시점). */
    fun state(user: String, finished: Boolean = false): TankDuelServerState {
        val now = serverNowMs()
        val start = startAtMs
        val other = if (user == meID) PEER else meID
        fun person(id: String) = TankDuelPlayer(
            id, if (id == meID) "나" else "맥사람", platform = if (id == meID) "android" else "mac", ready = true, seq = 1,
            finalSent = finals.containsKey(id),
        )
        var st = TankDuelServerState(
            matchId = matchID, status = if (finished) "finished" else "active", stake = 0, mode = "group", seed = seed, leftUser = leftUser,
            mySeat = if (user == leftUser) "L" else "R", engineVersion = TankDuelWire.engineVersion, netProtocol = TankDuelWire.netProtocol,
            rules = TankDuelWireRules.standard, net = NET, serverNowMs = now, acceptedAtMs = now - 2_000, readyDeadlineMs = now + 28_000,
            startAtMs = start, capAtMs = start?.let { it + 235_000 }, countdownMs = 3_000,
            me = person(user), opponent = person(other), myDevice = "this",
            frames = if (finished) null else TankDuelFrames(on = true, topic = "ls:tank_duel:$matchID", event = LockstepWireFrame.event, sendHz = 20),
        )
        if (finished) {
            val f = finals.getValue(meID)
            val scores = (f["scores"] as JsonArray).map { (it as JsonPrimitive).longOrNull ?: 0 }
            val winner = when ((f["winner_side"] as? JsonPrimitive)?.content) {
                "L" -> leftUser
                "R" -> if (leftUser == meID) PEER else meID
                else -> null
            }
            st = st.copy(
                result = if (winner == null) "draw" else if (winner == meID) "challenger_win" else "opponent_win", winner = winner,
                endReason = (f["reason"] as? JsonPrimitive)?.content, scoreL = scores[0], scoreR = scores[1],
            )
        }
        return st
    }

    /** 두 최종 보고가 같으면(늦음 값 빼고) 끝난 판 · 아니면 null(아직 진행). 다르면 [finalMismatch] 에 적는다. */
    private fun finishedStateJson(user: String): String? {
        val a = finals[meID] ?: return null
        val b = finals[PEER] ?: return null
        if (a - "late_p50" - "late_p95" != b - "late_p50" - "late_p95") {
            finalMismatch = "두 최종 보고가 다르다: $a / $b"
            return null
        }
        val st = Json.encodeToString(TankDuelServerState.serializer(), state(user, finished = true))
        return """{"status":"ok","state":$st}"""
    }

    private fun lobbyJson(): String = Json.encodeToString(
        TankDuelLobbyResponse.serializer(),
        TankDuelLobbyResponse(
            status = TankDuelStatus.ok, serverNowMs = serverNowMs(), stakes = listOf(0L), engineVersion = TankDuelWire.engineVersion,
            netProtocol = TankDuelWire.netProtocol, rules = TankDuelWireRules.standard,
            me = TankDuelLobbyMe(rubyBalance = 10, wins = 0, losses = 0, draws = 0, activeMatchId = null, incoming = emptyList(), outgoing = null),
            users = listOf(TankDuelUserRow(PEER, displayName = "맥사람", isWorking = true, inMatch = false, capable = true, platform = "mac")),
        ),
    )

    /** 서버가 두 기기에 판을 건넨다(수락 뒤 state 와 같은 자리) — [startInMs] 뒤 시작. 허브 건넴 · 상대 봇 고리를 돌린다. 메인 스레드. */
    fun start(startInMs: Double) {
        offer()
        begin(startInMs)
    }

    /** 준비 기다림 — 판은 섰는데 시작 시각이 아직 없다(흐린 막대). 허브 건넴 · 상대 봇 고리를 돌린다. 메인 스레드. */
    fun offer() {
        startAtMs = null
        me.applyState(state(meID), me.uptime())
        peer.applyState(state(PEER), peer.uptime())
        loops()
    }

    /** 서버가 시작 시각을 준다([startInMs] 뒤 시작 — 3-2-1 은 그 3초 앞). 메인 스레드. */
    fun begin(startInMs: Double) {
        startAtMs = serverNowMs() + startInMs
        me.applyState(state(meID), me.uptime())
        peer.applyState(state(PEER), peer.uptime())
    }

    /** 상대가 [다시 하기] 신청을 받았다 — 서버가 새 판(번호 [id])을 두 기기에 건넨다([startInMs] 뒤 시작). 메인 스레드. */
    fun rematchAccepted(id: String, startInMs: Double) {
        matchID = id
        finals.clear()
        finalMismatch = null
        begin(startInMs)
    }

    private var looping = false

    private fun loops() {
        if (looping) return
        looping = true
        scope.launch {
            while (isActive) {
                hub.deliver()
                delay(4)
            }
        }
        scope.launch {
            var step = 0
            while (isActive) {
                botStep(step)
                step += 1
                delay(16)
            }
        }
    }

    private val peerSeat = TankDuelSeat(1 - meSide)
    private val moveBits = intArrayOf(TankInput.up, TankInput.down, TankInput.left, TankInput.right)

    /** 상대 기기 한 걸음(맥 흉내 — 키보드 길). */
    private fun botStep(step: Int) {
        val p = peer
        val mode = peerMode
        if (mode == PeerMode.Idle || !p.takesKeys) {
            for (bit in moveBits) p.setMove(bit, false)
            return
        }
        val s = p.session ?: return
        val e = s.engine.engine
        val mine = e.tanks[peerSeat.side]
        val them = e.tanks[1 - peerSeat.side]
        val dx = peerSeat.screenX(them.x) - peerSeat.screenX(mine.x)
        val dy = peerSeat.screenY(them.y) - peerSeat.screenY(mine.y)
        p.aim(screenDirection = TankMath.index(dx, dy, peerSeat.screenAim(mine.aimTarget)))
        if (mode == PeerMode.Calm || e.phase != TankDuelPhase.playing) {
            for (bit in moveBits) p.setMove(bit, false)
            return
        }
        val bits = when ((step / 90) % 4) {
            0 -> if (dy > 0) TankInput.down else TankInput.up
            1 -> if (dx > 0) TankInput.right else TankInput.left
            2 -> if (dy > 0) TankInput.up else TankInput.down
            else -> if (dx > 0) TankInput.left else TankInput.right
        }
        for (bit in moveBits) p.setMove(bit, bit == bits)
        if (step % 100 == 50) p.pressFire()
    }

    private fun spot(e: TankDuelEngine, side: Int): Spot = e.tanks[side].let { Spot(seat.screenX(it.x), seat.screenY(it.y)) }

    /** 한 장 읽기(메인 스레드). */
    fun look(): Look {
        val s = me.session
        val predicted = s?.engine?.engine
        val confirmed = s?.confirmedState?.engine
        val onPeer = peer.session?.confirmedState?.engine
        return Look(
            screen = if (me.match == null) null else me.screen,
            phase = predicted?.phase,
            round = predicted?.round?.toLong(),
            mine = predicted?.let { spot(it, meSide) },
            mineConfirmed = confirmed?.let { spot(it, meSide) },
            mineOnPeer = onPeer?.let { spot(it, meSide) },
            theirs = predicted?.let { spot(it, 1 - meSide) },
            held = me.latch.move.held.toList(),
            heldMoves = facts.heldMoves,
            takesKeys = me.takesKeys,
            myShellIds = confirmed?.shells?.filter { it.owner == meSide }?.map { it.id.toLong() }?.toSet() ?: emptySet(),
            nextMineId = confirmed?.nextMineId?.toLong(),
            myMines = confirmed?.mines?.count { it.owner == meSide } ?: 0,
            myScore = me.myScore,
            theirScore = me.theirScore,
            hasFinal = s?.final != null,
            finished = me.match?.isFinished == true,
            peerFinished = peer.match?.isFinished == true,
            resultUnlocked = me.resultUnlocked,
            matchGone = me.match == null,
        )
    }

    /** 끝난 판 한 줄(메인 스레드). */
    fun resultLine(): String {
        val m = me.match
        val pm = peer.match
        val fin = me.session?.final
        val peerFin = peer.session?.final
        return "결과 ${m?.outcome} · 상대 기기 ${pm?.outcome} · 점수 ${m?.myFinalGoals}:${m?.theirFinalGoals} · 끝 까닭 ${m?.endReason} · " +
            "끝 걸음 ${fin?.endTick}/${peerFin?.endTick} · 같은 판 ${fin != null && peerFin != null && fin.fingerprint == peerFin.fingerprint && fin.endTick == peerFin.endTick} · " +
            "보고 ${reportKinds.toList().groupingBy { it }.eachCount()}"
    }

    fun sameFinal(): Boolean {
        val fin = me.session?.final ?: return false
        val peerFin = peer.session?.final ?: return false
        return fin.fingerprint == peerFin.fingerprint && fin.endTick == peerFin.endTick
    }

    fun close() {
        scope.cancel()
    }
}

/**
 * 〔대표 #r_A0I5 — 보여 드리는 화면은 승인된 그림으로〕 `-e tankArtDir <폴더>` 의 그림을 진짜 그림 자리([AndroidTankArtSource] 의 캐시)에 넣는다.
 * 인자가 없으면 null = 예비 모양(전과 같음). 받기는 끊김으로 두어 캐시를 지우지 않는다.
 */
internal fun tankArtSourceFromArgs(): com.yehsung.aingcheck.ui.games.tank.TankArtSource? {
    val dir = androidx.test.platform.app.InstrumentationRegistry.getArguments().getString("tankArtDir") ?: return null
    val cache = java.io.File(androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext.cacheDir, "tank-art-shots").also { it.mkdirs() }
    val copied = java.io.File(dir).listFiles { f -> f.name.endsWith("@3x.png") }.orEmpty().onEach { it.copyTo(java.io.File(cache, it.name), overwrite = true) }.size
    check(copied >= 20) { "탱크 그림이 $copied 장뿐이다($dir)" }
    return com.yehsung.aingcheck.android.screens.games.tank.AndroidTankArtSource(
        { io.ktor.client.HttpClient(io.ktor.client.engine.mock.MockEngine { throw java.io.IOException("sealed — 받기 없음") }) },
        "https://stub.invalid", cache,
    )
}
