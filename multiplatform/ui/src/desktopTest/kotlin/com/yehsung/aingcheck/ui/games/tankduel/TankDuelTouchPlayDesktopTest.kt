@file:OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
// 원본 없음 — 12-21 22:57 대표 판(아이폰 대 맥)에서 드러난 '폰 탱크 1:1 이 안 움직인다(쏘기는 된다)' 고장을 **손가락으로** 잰다(#d_QTeHg0KMNYRG).
//
// 왜 그동안 못 잡았나: 왕복 시험(TankDuelRoundTripTest)의 봇은 스토어 `setMove(bit, down)` 를 바로 불렀고(맥 키보드 길), 화면 시험
// (TankDuelScreenDesktopTest ④)은 화면이 쥔 비트(`heldMoves`)만 쟀다. 막대 → `TankDuelFacts.setMoves` → 코어 걸쇠 → 엔진 탱크 자리까지
// 이어 잰 시험이 없었다. 그 사이 `setMoves` 는 `syncMoves`(안 눌린 비트를 놓기만 하는 안전망)만 불러 누름이 한 번도 들어가지 않았다.
//
// 여기서는 진짜 화면(TankDuelPhoneScreen · 프레임 시계 켬)에 **터치를 넣고**(performTouchInput: down · moveBy · moveTo · up), 진짜 스토어 둘
// (나 = 화면 · 상대 = 화면 없는 맥 흉내)이 메모리 입력 채널(Phoenix 봉투 글자 그대로)로 판을 두게 한 뒤 **엔진의 내 탱크 자리**를 잰다
// (내 예측 · 내 확정 · 상대 기기의 확정 — 누름이 망을 건너 상대에게도 닿았는가).
//  ① 3-2-1 동안 이동 막대를 끌어 쥔 채 판이 열리면 탱크가 그 쪽으로 간다 → 떼지 않고 방향을 바꾸면 바뀐 쪽으로 간다 → 쥔 채 겨눔 막대를 톡
//     치면 쏘고 이동은 이어진다 → 떼면 선다. 두 자리(L · R — R 은 판이 180° 돌아 화면 위 = 엔진 아래).
//  ② 준비 기다림(키를 안 듣는 단계)에 흐린 이동 막대를 손가락으로 쥐고 떼지 않으면, 3-2-1 첫 장에 다시 건네져 판이 열리면 탱크가 간다
//     (12-22 입력 연결 검토 F1 — 전에는 흐린 띠 덮개가 손가락을 먹었다). 겨눔 · 지뢰는 기다리는 동안 막힌다.
//  ③ ★ 기준선: 같은 판 · 같은 손가락 길로 겨눔 막대(떼면 발사) · 지뢰 단추는 고장 전에도 된다 — 시험 틀이 엔진까지 닿는다는 대조.
//  ④ 한 판 끝까지 — 손가락만으로(이동 막대 끌기 · 방향 바꾸기 · 겨눔 끌었다 떼기 · 지뢰) 맥 흉내 상대와 판을 끝내고, 두 최종 보고가 같고,
//     결과 카드 · 결과 두 단추가 뜬다(대표 상시 규칙 #r_xIFgOU2arRYq 의 '모든 조작으로 한 판 끝까지'를 화면 시험으로).
package com.yehsung.aingcheck.ui.games.tankduel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepChannel
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.aim
import com.yehsung.aingcheck.core.stores.tankduel.pressFire
import com.yehsung.aingcheck.core.stores.tankduel.screen
import com.yehsung.aingcheck.core.stores.tankduel.setMove
import com.yehsung.aingcheck.core.stores.tankduel.takesKeys
import com.yehsung.aingcheck.core.stores.tankduel.tick
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TankDuelFrames
import com.yehsung.aingcheck.core.wire.games.TankDuelNet
import com.yehsung.aingcheck.core.wire.games.TankDuelPlayer
import com.yehsung.aingcheck.core.wire.games.TankDuelServerState
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import com.yehsung.aingcheck.core.wire.games.TankDuelWireRules
import com.yehsung.aingcheck.ui.games.gomoku.FakeBoardHost
import com.yehsung.aingcheck.ui.games.gomoku.RpcStub
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.test.TestScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlin.math.hypot
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen as DuelStage

/** 손가락 번호(한 화면에 여러 손가락 — 이동 막대를 쥔 채 겨눔 막대를 친다). */
internal const val MOVE = 0
internal const val AIM = 1
internal const val MINE_FINGER = 2

/**
 * 두 기기 판 한 벌 — 나(진짜 화면 · 손가락) · 상대(화면 없음 · 맥 키보드 길 `setMove`). 시계는 화면 시험 시계 하나([DesktopComposeUiTest.mainClock])가
 * 두 스토어의 단조 시계 · 벽시계를 함께 민다. 서버는 스텁 — 보고 · 조회를 받고, 두 최종 보고가 오면 판을 닫는다(④).
 */
internal class TouchDuel(val ui: DesktopComposeUiTest, val meSide: Int, val seed: Long = 20_261_221L) {
    companion object {
        const val ME = "0000000a-0000-4000-8000-0000000000a1"
        const val PEER = "0000000b-0000-4000-8000-0000000000b2"
        const val MATCH = "7a7c0000-0000-4000-8000-000000001221"
        const val SERVER_MS = 1_900_000_000_000.0
        val NET = TankDuelNet(
            inputDelay = 2, edgeDelay = 4, rollbackMax = 10, sendHz = 20, heartbeatMs = 3_000, reportFloorMs = 250,
            finalGraceMs = 10_000, awayBudgetMs = 15_000, stallMs = 15_000, slowLinkRttMs = 300,
        )
    }

    data class Spot(val x: Int, val y: Int)

    val testScope = TestScope()
    val hub = MemoryLockstepHub()
    val seat = TankDuelSeat(meSide)
    val art = TankArt(null)

    /** 사람 → 최종 보고(`p_final`). 둘 다 오면 조회가 끝난 판을 돌려준다. */
    val finals = mutableMapOf<String, JsonObject>()
    val reportKinds = mutableListOf<Pair<String, String>>()

    fun up(): Double = 5_000.0 + ui.mainClock.currentTime / 1_000.0
    fun serverNowMs(): Double = SERVER_MS + ui.mainClock.currentTime

    /** 사람 → 그 기기의 서버 스텁(조작 훑기 시험이 기권 · 결과 단추가 보낸 부름을 센다). */
    val stubs = mutableMapOf<String, RpcStub>()

    val me: TankDuelStore = store(ME)
    val peer: TankDuelStore = store(PEER)
    val facts = TankDuelFacts(me, rubyBalance = { 10L }, myUserID = { ME })

    private fun store(user: String): TankDuelStore {
        val stub = RpcStub(testScope).also { stubs[user] = it }
        stub.respondWith(TankDuelWire.RPC.report) { body, _ ->
            val kind = (body["p_kind"] as? JsonPrimitive)?.content ?: "-"
            reportKinds += user to kind
            if (kind == "final") (body["p_final"] as? JsonObject)?.let { finals[user] = it }
            """{"status":"ok"}"""
        }
        stub.respondWith(TankDuelWire.RPC.state) { _, _ -> finishedStateJson(user) ?: """{"status":"ok"}""" }
        val wall = { SwiftDate(serverNowMs() / 1_000.0) }
        val host = FakeBoardHost(stub.service(wall), user, AppConfig(duelsEnabled = true), wall)
        val s = TankDuelStore(host, CoroutineScope(testScope.coroutineContext + SupervisorJob()), wall)
        s.uptime = { up() }
        s.loopStepSeconds = 3_600.0
        s.pollStepSeconds = 3_600.0
        s.outgoingPollSeconds = 3_600.0
        s.lobbyPollSeconds = 3_600.0
        s.makeChannel = { MemoryLockstepChannel(hub, LockstepWireFrame.wideVersion) }
        return s
    }

    private val leftUser: String get() = if (meSide == 0) ME else PEER

    /** 지금 서버 판 번호([newMatch] 가 바꾼다 — [다시 하기] 뒤 새 판). */
    var matchID: String = MATCH
        private set

    /** 서버가 새 판을 연다(다시 하기 신청을 상대가 받았다) — 판 번호를 바꾸고 최종 보고 장부를 비운다. 두 기기에 건네는 것은 [apply]. */
    fun newMatch(id: String) {
        matchID = id
        finals.clear()
    }

    /** 서버 판 한 장(부르는 사람 시점). [startInMs] = 지금부터 시작까지(null = 시작 시각이 아직 없다 — 준비 기다림). */
    fun state(user: String, startInMs: Double?, finished: Boolean = false): TankDuelServerState {
        val now = serverNowMs()
        val other = if (user == ME) PEER else ME
        fun person(id: String) = TankDuelPlayer(
            id, if (id == ME) "나" else "맥사람", platform = if (id == ME) "android" else "mac", ready = true, seq = 1,
            finalSent = finals.containsKey(id),
        )
        var st = TankDuelServerState(
            matchId = matchID, status = if (finished) "finished" else "active", stake = 0, mode = "group", seed = seed, leftUser = leftUser,
            mySeat = if (user == leftUser) "L" else "R", engineVersion = TankDuelWire.engineVersion, netProtocol = TankDuelWire.netProtocol,
            rules = TankDuelWireRules.standard, net = NET, serverNowMs = now, acceptedAtMs = now - 2_000, readyDeadlineMs = now + 28_000,
            startAtMs = startInMs?.let { now + it }, capAtMs = startInMs?.let { now + it + 235_000 }, countdownMs = 3_000,
            me = person(user), opponent = person(other), myDevice = "this",
            frames = if (finished) null else TankDuelFrames(on = true, topic = "ls:tank_duel:$matchID", event = LockstepWireFrame.event, sendHz = 20),
        )
        if (finished) {
            val f = finals.getValue(ME)
            val scores = (f["scores"] as JsonArray).map { (it as JsonPrimitive).longOrNull ?: 0 }
            val winner = when ((f["winner_side"] as? JsonPrimitive)?.content) {
                "L" -> leftUser
                "R" -> if (leftUser == ME) PEER else ME
                else -> null
            }
            st = st.copy(
                result = if (winner == null) "draw" else if (winner == ME) "challenger_win" else "opponent_win", winner = winner,
                endReason = (f["reason"] as? JsonPrimitive)?.content, scoreL = scores[0], scoreR = scores[1], startAtMs = now - 100_000,
            )
        }
        return st
    }

    /** 두 최종 보고가 같으면(늦음 값 빼고) 끝난 판 · 아니면 null(아직 진행). */
    private fun finishedStateJson(user: String): String? {
        val a = finals[ME] ?: return null
        val b = finals[PEER] ?: return null
        check(a - "late_p50" - "late_p95" == b - "late_p50" - "late_p95") { "두 최종 보고가 다르다: $a / $b" }
        val st = Json.encodeToString(TankDuelServerState.serializer(), state(user, startInMs = null, finished = true))
        return """{"status":"ok","state":$st}"""
    }

    /** 서버가 두 기기에 판을 건넨다(초인종 → state 와 같은 자리). */
    fun apply(startInMs: Double?) {
        me.applyState(state(ME, startInMs), up())
        peer.applyState(state(PEER, startInMs), up())
        testScope.testScheduler.runCurrent()
    }

    fun show(widthDp: Int = 390, heightDp: Int = 844) {
        ui.mainClock.autoAdvance = false
        ui.setContent {
            AingTheme(dark = true) {
                Box(Modifier.size(widthDp.dp, heightDp.dp)) {
                    TankDuelPhoneScreen(facts, art, onBack = { backs += 1 }, frameLoop = true)
                }
            }
        }
    }

    /** 화면이 나가기를 부른 횟수. */
    var backs = 0

    /** 상대 기기 한 걸음(맥 흉내 — 키보드 길). 기본은 가만히 있는다. */
    var peerBot: ((step: Int) -> Unit)? = null
    var step = 0

    /**
     * 한 장(1/60초 남짓): 화면 시계 한 장(내 화면의 프레임 루프가 resync · pump) → 내 스토어 루프 한 걸음(보고) → 상대 기기 한 걸음 →
     * 허브 건넴 → 스토어 일(보고 · 조회 답).
     */
    fun frame() {
        ui.mainClock.advanceTimeByFrame()
        me.tick()
        peerBot?.invoke(step)
        peer.tick()
        hub.deliver()
        testScope.testScheduler.runCurrent()
        step += 1
    }

    fun frames(n: Int) = repeat(n) { frame() }

    fun runUntil(limit: Int, what: String, cond: () -> Boolean) {
        repeat(limit) {
            if (cond()) return
            frame()
        }
        check(cond()) { "$what — ${limit}장 안에 안 됐다" }
    }

    private fun spot(e: TankDuelEngine, side: Int): Spot = e.tanks[side].let { Spot(seat.screenX(it.x), seat.screenY(it.y)) }
    val predicted: TankDuelEngine get() = assertNotNull(me.session, "세션이 없다").engine.engine
    val confirmed: TankDuelEngine get() = assertNotNull(me.session, "세션이 없다").confirmedState.engine
    val onPeer: TankDuelEngine get() = assertNotNull(peer.session, "상대 세션이 없다").confirmedState.engine

    /** 내 탱크(화면 좌표) — 예측 · 확정 · 상대 기기의 확정. */
    val mine: Spot get() = spot(predicted, meSide)
    val mineConfirmed: Spot get() = spot(confirmed, meSide)
    val mineOnPeer: Spot get() = spot(onPeer, meSide)
    val theirs: Spot get() = spot(predicted, 1 - meSide)
    val phase: TankDuelPhase? get() = me.session?.engine?.engine?.phase
    val held: List<Int> get() = me.latch.move.held

    val moveStick: SemanticsNodeInteraction get() = ui.onNodeWithTag(TankDuelTags.MOVE_STICK, useUnmergedTree = true)
    val aimStick: SemanticsNodeInteraction get() = ui.onNodeWithTag(TankDuelTags.AIM_STICK, useUnmergedTree = true)
    val mineButton: SemanticsNodeInteraction get() = ui.onNodeWithTag(TankDuelTags.MINE, useUnmergedTree = true)

    fun close() {
        testScope.testScheduler.runCurrent()
    }
}

/** 화면 방향 비트 → 막대 끌 자리(막대 반지름의 0.8 — 죽은 띠 30% 밖). */
internal fun stickOffset(bits: Int, width: Float): Offset {
    var dx = 0f
    var dy = 0f
    if (bits and TankInput.up != 0) dy -= 1f
    if (bits and TankInput.down != 0) dy += 1f
    if (bits and TankInput.left != 0) dx -= 1f
    if (bits and TankInput.right != 0) dx += 1f
    val len = hypot(dx, dy).takeIf { it > 0f } ?: 1f
    return Offset(dx / len * width * 0.4f, dy / len * width * 0.4f)
}

class TankDuelTouchPlayDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
    }

    // MARK: ① 이동 막대 — 끌면 가고 · 방향 바꾸면 바뀌고 · 쥔 채 쏘고 · 떼면 선다

    @Test
    fun dragMoveStickDrivesMyTankTurnsAndStopsOnRelease() {
        for (side in 0..1) runDesktopComposeUiTest(W, H) {
            val d = TouchDuel(this, side)
            d.apply(startInMs = 3_000.0)
            d.show()
            d.runUntil(30, "[$side] 3-2-1") { d.me.screen == DuelStage.countdown }
            assertTrue(d.me.takesKeys, "[$side] 3-2-1 은 키를 듣는다")
            d.frames(30)
            // 손가락: 3-2-1 동안 이동 막대 가운데를 누르고 위로 끈다 — 쥔 채로 판이 열린다.
            d.moveStick.performTouchInput {
                down(MOVE, center)
                moveBy(MOVE, stickOffset(TankInput.up, width.toFloat()))
            }
            d.frames(2)
            assertEquals(TankInput.up, d.facts.heldMoves, "[$side] 막대가 위를 쥐었다고 화면에 알렸다")
            d.runUntil(600, "[$side] 판 열림(엔진 놀이)") { d.phase == TankDuelPhase.playing }
            val start = d.mine
            val startOnPeer = d.mineOnPeer
            d.frames(45)
            val afterUp = d.mine
            assertTrue(
                afterUp.y < start.y - 4,
                "[$side] 위로 끈 이동 막대 — 탱크가 위로 안 갔다: $start → $afterUp (코어 걸쇠 ${d.held} · 화면 쥔 비트 ${d.facts.heldMoves})",
            )
            assertEquals(d.seat.engineMove(TankInput.up), d.confirmed.tanks[side].facing, "[$side] 확정 엔진이 본 마지막 이동이 위가 아니다")

            // 손가락을 떼지 않고 오른쪽으로 옮긴다.
            d.moveStick.performTouchInput { moveTo(MOVE, center + stickOffset(TankInput.right, width.toFloat())) }
            d.frames(45)
            val afterRight = d.mine
            assertEquals(listOf(TankInput.right), d.held, "[$side] 방향을 바꾸면 위는 놓이고 오른쪽만 쥔다")
            assertTrue(afterRight.x > afterUp.x + 4, "[$side] 오른쪽으로 옮긴 막대 — 탱크가 오른쪽으로 안 갔다: $afterUp → $afterRight")

            // 쥔 채 다른 손가락으로 겨눔 막대를 톡(떼면 발사) — 이동은 이어진다.
            val shellsBefore = d.confirmed.nextShellId
            d.aimStick.performTouchInput { down(AIM, center) }
            d.frames(3)
            d.aimStick.performTouchInput { up(AIM) }
            d.frames(20)
            assertTrue(d.confirmed.nextShellId > shellsBefore, "[$side] 이동 막대를 쥔 채 겨눔 막대를 톡 — 안 쏘았다")
            assertEquals(listOf(TankInput.right), d.held, "[$side] 겨눔 막대를 친 뒤에도 이동은 쥔 그대로")
            assertTrue(d.mine.x > afterRight.x, "[$side] 쏘는 동안 이동이 멈췄다")

            // 뗀다 → 선다.
            d.moveStick.performTouchInput { up(MOVE) }
            d.frames(10)
            assertTrue(d.held.isEmpty(), "[$side] 떼면 코어 걸쇠가 빈다: ${d.held}")
            val stopped = d.mine
            d.frames(40)
            assertEquals(stopped, d.mine, "[$side] 손가락을 뗐는데 탱크가 계속 간다")
            // 누름이 망을 건너 상대 기기 엔진에서도 내 탱크가 움직였다.
            assertEquals(d.mineConfirmed, d.mineOnPeer, "[$side] 두 기기의 확정 엔진이 내 탱크 자리를 다르게 본다")
            assertFalse(d.mineOnPeer == startOnPeer, "[$side] 상대 기기에서 본 내 탱크가 그대로다")
            d.close()
        }
    }

    // MARK: ② 준비 기다림에 쥔 막대(손가락) — 판이 열리면 간다

    /**
     * 12-22 입력 연결 검토 F1: 준비 기다림(흐린 막대)에 엄지를 올려 두고 떼지 않은 채 3-2-1 · 판이 열리면 탱크가 가야 한다(떼고 다시 누르지 않아도).
     * 전에는 흐린 띠 위 덮개가 첫 누름을 먹었고, Compose 는 누를 때만 맞힘을 고르므로 덮개가 사라져도 그 손가락은 막대에 닿지 않았다.
     * 이 시험은 **손가락**으로만 넣는다(전에는 손가락 대신 `setMoves` 를 바로 불러 이 길을 못 봤다). 겨눔 · 지뢰는 기다리는 동안 그대로 막힌다.
     */
    @Test
    fun stickHeldWhileWaitingIsPressedOnTheFirstLiveFrame() {
        for (side in 0..1) runDesktopComposeUiTest(W, H) {
            val d = TouchDuel(this, side)
            d.apply(startInMs = null)
            d.show()
            d.frames(5)
            assertEquals(DuelStage.waiting, d.me.screen, "[$side]")
            assertFalse(d.me.takesKeys, "[$side] 준비 기다림은 키를 안 듣는다")
            // 손가락: 흐린 이동 막대를 눌러 오른쪽으로 끌고 떼지 않는다.
            d.moveStick.performTouchInput {
                down(MOVE, center)
                moveBy(MOVE, stickOffset(TankInput.right, width.toFloat()))
            }
            d.frames(3)
            assertEquals(TankInput.right, d.facts.heldMoves, "[$side] 흐린 막대도 손가락을 따라가 쥔 비트를 기억해야 한다(덮개가 손가락을 먹었다)")
            assertTrue(d.held.isEmpty(), "[$side] 키를 안 듣는 단계 누름은 코어 걸쇠에 안 들어간다: ${d.held}")
            // 겨눔 · 지뢰는 기다리는 동안 막힌다(둘째 · 셋째 손가락 — 이동 손가락은 쥔 그대로).
            d.aimStick.performTouchInput {
                down(AIM, center)
                moveBy(AIM, stickOffset(TankInput.down, width.toFloat()))
            }
            d.frames(2)
            d.aimStick.performTouchInput { up(AIM) }
            d.mineButton.performTouchInput { down(MINE_FINGER, center) }
            d.frames(2)
            d.mineButton.performTouchInput { up(MINE_FINGER) }
            d.frames(2)
            assertEquals(null, d.me.latch.aimScreenDirection, "[$side] 기다리는 동안 겨눔 막대가 포탑을 돌렸다")
            assertEquals(0, d.me.latch.pendingFire, "[$side] 기다리는 동안 겨눔 막대가 쏘기를 넣었다")
            assertEquals(0, d.me.latch.pendingMine, "[$side] 기다리는 동안 지뢰 단추가 지뢰를 넣었다")
            // 서버가 시작 시각을 준다 — 손가락은 그대로(사람 손이라 3-2-1 동안 조금 움직인다 · 여전히 오른쪽).
            d.apply(startInMs = 3_000.0)
            d.runUntil(60, "[$side] 3-2-1") { d.me.screen == DuelStage.countdown }
            d.frames(3)
            assertEquals(listOf(TankInput.right), d.held, "[$side] 3-2-1 첫 장에 쥔 막대(손가락 그대로)를 코어에 건네야 한다(누름)")
            d.moveStick.performTouchInput { moveBy(MOVE, Offset(0f, 3f)) }
            d.frames(3)
            d.runUntil(600, "[$side] 판 열림") { d.phase == TankDuelPhase.playing }
            val start = d.mine
            val startOnPeer = d.mineOnPeer
            d.moveStick.performTouchInput { moveBy(MOVE, Offset(0f, -3f)) }
            d.frames(45)
            assertTrue(
                d.mine.x > start.x + 4,
                "[$side] 준비 중 쥔 오른쪽(손가락 그대로) — 판이 열렸는데 탱크가 안 갔다: $start → ${d.mine} (걸쇠 ${d.held} · 화면 쥔 비트 ${d.facts.heldMoves})",
            )
            assertEquals(d.mineConfirmed, d.mineOnPeer, "[$side] 두 기기의 확정 엔진이 내 탱크 자리를 다르게 본다")
            assertFalse(d.mineOnPeer == startOnPeer, "[$side] 상대 기기에서 본 내 탱크가 그대로다")
            d.moveStick.performTouchInput { up(MOVE) }
            d.frames(5)
            assertTrue(d.held.isEmpty(), "[$side] 떼면 코어 걸쇠가 빈다: ${d.held}")
            d.close()
        }
    }

    // MARK: ③ ★ 기준선 — 겨눔 막대(떼면 발사) · 지뢰 단추

    @Test
    fun aimStickFiresOnReleaseAndMineButtonLaysAMine() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(10)
        val shellsBefore = d.confirmed.nextShellId
        val aimBefore = d.confirmed.tanks[0].aimTarget
        // 겨눔 막대를 아래로 끌어 쥐고(포탑이 돈다) 뗀다(발사).
        d.aimStick.performTouchInput {
            down(AIM, center)
            moveBy(AIM, stickOffset(TankInput.down, width.toFloat()))
        }
        d.frames(20)
        val aimDown = d.seat.engineAim(TankMath.index(0, 1024, 0))
        assertEquals(aimDown, d.confirmed.tanks[0].aimTarget, "겨눔 막대를 아래로 — 포탑 목표가 아래가 아니다(앞 $aimBefore)")
        assertEquals(shellsBefore, d.confirmed.nextShellId, "쥐고 있는 동안은 안 쏜다")
        d.aimStick.performTouchInput { up(AIM) }
        d.frames(20)
        assertTrue(d.confirmed.nextShellId > shellsBefore, "겨눔 막대를 떼면 쏜다")
        assertTrue(d.onPeer.nextShellId > shellsBefore, "내가 쏜 탄이 상대 기기 엔진에도 있다")

        val minesBefore = d.confirmed.nextMineId
        d.mineButton.performTouchInput { down(MINE_FINGER, center) }
        d.frames(10)
        d.mineButton.performTouchInput { up(MINE_FINGER) }
        d.frames(10)
        assertTrue(d.confirmed.nextMineId > minesBefore, "지뢰 단추를 누르면 지뢰가 놓인다")
        assertTrue(d.confirmed.mines.any { it.owner == 0 }, "놓인 지뢰가 내 것이 아니다")
        d.close()
    }

    // MARK: ④ 한 판 끝까지 — 손가락만으로

    @Test
    fun aWholeMatchPlayedOnlyWithFingersReachesTheResultCard() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 1)
        // 상대(맥 흉내 — 키보드 길): 내 쪽으로 포탑을 돌리고, 60장마다 축을 바꿔 움직이며, 50장마다 쏜다.
        d.peerBot = bot@{ step ->
            val p = d.peer
            if (!p.takesKeys) return@bot
            val s = p.session ?: return@bot
            val seat = TankDuelSeat(1 - d.meSide)
            val e = s.engine.engine
            val me = e.tanks[seat.side]
            val them = e.tanks[1 - seat.side]
            val dx = seat.screenX(them.x) - seat.screenX(me.x)
            val dy = seat.screenY(them.y) - seat.screenY(me.y)
            p.aim(screenDirection = TankMath.index(dx, dy, seat.screenAim(me.aimTarget)))
            val bits = when ((step / 60) % 4) {
                0 -> if (dy > 0) TankInput.down else TankInput.up
                1 -> if (dx > 0) TankInput.right else TankInput.left
                2 -> if (dy > 0) TankInput.up else TankInput.down
                else -> if (dx > 0) TankInput.left else TankInput.right
            }
            for (bit in listOf(TankInput.up, TankInput.down, TankInput.left, TankInput.right)) p.setMove(bit, bit == bits)
            if (step % 50 == 0) p.pressFire()
        }
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }

        // 손가락 사람: 45장마다 이동 막대를 다른 쪽으로 옮겨 쥐고(판 내내 떼지 않는다 — 점수 뒤 멈춤에서만 뗐다 다시 쥔다),
        // 40장마다 겨눔 막대를 상대 쪽으로 끌었다 6장 뒤 뗀다(발사), 판마다 한 번 지뢰를 누른다.
        var moved = 0
        var lastSpot = d.mine
        val myShells = mutableSetOf<Int>()
        var minesLaid = 0
        var moveDown = false
        var aimDownAt: Int? = null
        var mineAtRound = -1
        var frame = 0
        val limit = 60 * 150
        while (frame < limit && d.me.session?.final == null) {
            val e = d.predicted
            val playing = e.phase == TankDuelPhase.playing
            if (playing) {
                val me = d.mine
                val them = d.theirs
                val dx = them.x - me.x
                val dy = them.y - me.y
                if (frame % 45 == 0 || !moveDown) {
                    val bits = when ((frame / 45) % 4) {
                        0 -> if (dx > 0) TankInput.right else TankInput.left
                        1 -> if (dy > 0) TankInput.down else TankInput.up
                        2 -> if (dx > 0) TankInput.left else TankInput.right
                        else -> if (dy > 0) TankInput.up else TankInput.down
                    }
                    d.moveStick.performTouchInput {
                        val to = center + stickOffset(bits, width.toFloat())
                        if (!moveDown) down(MOVE, to) else moveTo(MOVE, to)
                    }
                    moveDown = true
                }
                if (aimDownAt == null && frame % 40 == 7) {
                    val len = hypot(dx.toFloat(), dy.toFloat()).takeIf { it > 0f } ?: 1f
                    d.aimStick.performTouchInput {
                        down(AIM, center)
                        moveTo(AIM, center + Offset(dx / len * width * 0.4f, dy / len * width * 0.4f))
                    }
                    aimDownAt = frame
                }
                if (mineAtRound != e.round && frame % 97 == 50) {
                    d.mineButton.performTouchInput { down(MINE_FINGER, center) }
                    d.frames(2)
                    d.mineButton.performTouchInput { up(MINE_FINGER) }
                    mineAtRound = e.round
                    minesLaid += 1
                }
            } else if (moveDown) {
                d.moveStick.performTouchInput { up(MOVE) }
                moveDown = false
            }
            val at = aimDownAt
            if (at != null && frame - at >= 6) {
                d.aimStick.performTouchInput { up(AIM) }
                aimDownAt = null
            }
            d.frame()
            frame += 1
            val now = d.mine
            moved += kotlin.math.abs(now.x - lastSpot.x) + kotlin.math.abs(now.y - lastSpot.y)
            lastSpot = now
            d.confirmed.shells.filter { it.owner == d.meSide }.forEach { myShells += it.id }
        }
        if (moveDown) d.moveStick.performTouchInput { up(MOVE) }
        aimDownAt?.let { d.aimStick.performTouchInput { up(AIM) } }
        val fin = assertNotNull(d.me.session?.final, "한 판이 ${limit}장 안에 안 끝났다")
        // 결과 받기: 두 최종 보고 → 조회가 끝난 판을 준다(1.5초마다).
        d.runUntil(60 * 20, "결과 받기") { d.me.match?.isFinished == true && d.peer.match?.isFinished == true }
        d.frames(5)
        val peerFin = assertNotNull(d.peer.session?.final)
        assertTrue(fin.fingerprint == peerFin.fingerprint && fin.endTick == peerFin.endTick, "두 기기가 다른 판을 두었다")
        assertTrue(moved > 200, "손가락으로 움직인 거리가 너무 적다: $moved")
        assertTrue(myShells.size >= 3, "손가락으로 쏜 탄이 너무 적다: ${myShells.size}")
        assertTrue(minesLaid >= 1, "지뢰를 한 번도 안 눌렀다")
        val m = assertNotNull(d.me.match)
        val pm = assertNotNull(d.peer.match)
        val mirror = (m.outcome to pm.outcome) in listOf(
            TankDuelOutcome.win to TankDuelOutcome.loss, TankDuelOutcome.loss to TankDuelOutcome.win, TankDuelOutcome.draw to TankDuelOutcome.draw,
        )
        assertTrue(mirror, "두 결과가 거울이 아니다 — ${m.outcome} · ${pm.outcome}")
        onNodeWithTag(TankDuelTags.RESULT_CARD, useUnmergedTree = true).assertExists()
        onNodeWithTag(TankDuelTags.REMATCH, useUnmergedTree = true).assertExists()
        onNodeWithTag(TankDuelTags.TO_LOBBY, useUnmergedTree = true).assertExists()
        println(
            "TOUCH-MATCH side=${d.meSide} result=${m.outcome} score=${m.myFinalGoals}:${m.theirFinalGoals} reason=${m.endReason} " +
                "endTick=${fin.endTick} moved=$moved shells=${myShells.size} mines=$minesLaid reports=${d.reportKinds.groupingBy { it }.eachCount()}",
        )
        d.close()
    }
}
