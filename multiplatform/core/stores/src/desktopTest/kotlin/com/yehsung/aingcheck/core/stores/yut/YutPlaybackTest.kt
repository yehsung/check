// 원본: Tests/CheckMobileKitTests/V1030YutPlaybackTests.swift — Android(판 20)
//
// 대표 12-22: "컴퓨터가 윷 굴릴때 윷결과 나오는거까지 모션 다 돌지도 않았는데 바로 다음 행동으로 넘어가버려".
// 움직임 하나를 끝까지 보여 준 뒤에만 다음 행동이 시작되는지 잰다. 고침을 되돌리면(고정 0.9초 박자) 빨강이다.
package com.yehsung.aingcheck.core.stores.yut

import com.yehsung.aingcheck.core.rules.yut.YutBoard
import com.yehsung.aingcheck.core.rules.yut.YutEvent
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutPiece
import com.yehsung.aingcheck.core.rules.yut.YutSetup
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.rules.yut.YutThrowMotion
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.YutEventPub
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import com.yehsung.aingcheck.core.wire.games.YutEvent as YutWireEvent

@OptIn(ExperimentalCoroutinesApi::class)
class YutPlaybackTest {
    private data class Seen(val event: YutEvent, val start: Double, val end: Double)

    private val t0 = 1_000.0
    private fun start(first: Int) = YutGameState.initial(YutSetup(2, teams = false), first)
    private fun table(game: YutGameState) = YutTable(
        matchID = "m-1", isPractice = false, game = game, seatNames = listOf("나", "상대"), mySeat = 0,
        legal = if (game.turnSeat == 0) game.legalMoves() else emptyList(),
    )

    private fun TestScope.store(vararg rolls: Int): YutStore {
        val left = ArrayDeque(rolls.toList())
        val store = YutStore(null, CoroutineScope(backgroundScope.coroutineContext + UnconfinedTestDispatcher(testScheduler))) {
            // 벽시계는 세워 둔다 — 멈춘 벽시계(계측 앱 · 기기 시각을 뒤로 돌림)에도 움직임은 끝나야 한다(12-22 에뮬레이터에서 선 판).
            SwiftDate(t0)
        }
        store.playNow = { t0 + testScheduler.currentTime / 1000.0 }
        store.practiceRoll = { left.removeFirstOrNull() ?: 1 }
        store.windowDidShow()
        store.startPractice()
        return store
    }

    /** 멈춘 뒤 말을 고르면 윷가락이 바로 비킨다(0.05초 안) · 도는 중에는 그대로 · 옮기는 움직임은 안 건드린다. */
    @Test
    fun pickingAPieceClearsTheSticks() {
        var g = start(0)
        g = g.copy(pieces = listOf(listOf(YutPiece(8), YutPiece(), YutPiece(), YutPiece()), g.pieces[1]))
        val thrown = g.applyThrow(YutThrow.geol)!!
        var p = YutPlayback().push(listOf(table(g)), t0).push(listOf(table(thrown)), t0)
        fun sticks(now: Double) = p.playing?.let { YutThrowMotion.stick(0, it.elapsed(now), true).opacity } ?: 0.0
        assertEquals(p, p.finishedReading(t0 + 0.6), "도는 중인데 걷었다")
        val settled = t0 + YutThrowMotion.landed + 0.05
        assertEquals(1.0, sticks(settled))
        val serial = p.playing?.serial
        p = p.finishedReading(settled)
        assertEquals(0.0, sticks(settled + 0.05))
        assertTrue(p.acceptsInput(settled) && p.playing?.serial == serial)
        assertTrue(p.advanced(settled + 0.21).isIdle)
        val moved = thrown.applyMove(YutThrow.geol, 0)!!.first
        p = p.push(listOf(table(moved)), settled + 1)
        assertEquals(p, p.finishedReading(settled + 1 + p.playing!!.event.settled + 0.01))
    }

    @Test
    fun queuedStepWaitsForTheEnd() {
        val g = start(1)
        val a = g.applyThrow(YutThrow.mo)!!
        val b = a.applyThrow(YutThrow.geol)!!
        var p = YutPlayback().push(listOf(table(g)), t0)
        assertTrue(p.isIdle)
        p = p.push(listOf(table(a), table(b)), t0)
        assertEquals<YutEvent?>(YutEvent.Thrown(YutThrow.mo), p.playing?.event)
        val end = YutThrowMotion.labelEnd
        assertEquals(p, p.advanced(t0 + end - 0.001), "결과를 읽기 전에 넘어갔다")
        assertFalse(p.acceptsInput(t0 + end))
        p = p.advanced(t0 + end)
        assertEquals<YutEvent?>(YutEvent.Thrown(YutThrow.geol), p.playing?.event)
        assertTrue(p.advanced(t0 + end * 2).isIdle)
    }

    @Test
    fun myOwnActionCutsOnlyTheReadingTail() {
        val g = start(0)
        val thrown = g.applyThrow(YutThrow.geol)!!
        var p = YutPlayback().push(listOf(table(g)), t0).push(listOf(table(thrown)), t0)
        assertFalse(p.acceptsInput(t0 + YutThrowMotion.landed - 0.01))
        val settled = t0 + YutThrowMotion.landed + 0.01
        assertTrue(p.acceptsInput(settled))
        p = p.push(listOf(table(thrown.applyMove(YutThrow.geol, 0)!!.first)), settled)
        assertTrue(p.playing?.event is YutEvent.Moved, "내 옮기기가 바로 시작하지 않았다")
        assertEquals(settled, p.playing?.startedAt)
    }

    @Test
    fun reducedMotionKeepsReadingTime() {
        val g = start(1)
        val p = YutPlayback(reducesMotion = true).push(listOf(table(g)), t0).push(listOf(table(g.applyThrow(YutThrow.do_)!!)), t0)
        assertTrue(assertNotNull(p.playing).isSettled(t0))
        assertTrue(assertNotNull(p.secondsLeft(t0)) >= YutPlayback.reducedReadSeconds)
    }

    @Test
    fun serverBurstIsReplayedStepByStep() {
        val base = start(1)
        val script = listOf(Triple("throw", YutThrow.mo, null), Triple("throw", YutThrow.geol, null), Triple("move", YutThrow.geol, 0), Triple("move", YutThrow.mo, 1))
        var g = base
        val events = script.mapIndexed { i, (kind, t, piece) ->
            g = if (piece == null) g.applyThrow(t)!! else g.applyMove(t, piece)!!.first
            YutWireEvent(seq = 11L + i, kind = kind, seatNo = 1, pub = YutEventPub(result = t.rawValue.toLong(), piece = piece?.toLong()))
        }
        assertEquals(0, g.turnSeat)
        val old = YutWireEvent(seq = 10, kind = "throw", pub = YutEventPub(result = 1))
        val steps = YutPlayback.steps(table(base), table(g), listOf(old) + events, after = 10)
        assertEquals(4, steps.size)
        assertEquals(g, steps.last().game)
        assertTrue(steps.dropLast(1).all { it.legal.isEmpty() })
        val kinds = (listOf(table(base)) + steps).zipWithNext { a, b ->
            when (val e = YutEvent.diff(a.game, b.game)) {
                is YutEvent.Thrown -> e.result.label
                is YutEvent.Moved -> "옮김"
                null -> "없음"
            }
        }
        assertEquals(listOf("모", "걸", "옮김", "옮김"), kinds)
        assertEquals(1, YutPlayback.steps(table(base), table(g), events.drop(1), after = 10).size, "사건이 모자라면 서버 판 하나로")
    }

    @Test
    fun computerNeverStartsBeforeTheMotionEnds() = runTest {
        // 자리 뽑기 1(컴퓨터 먼저) → 모(15) → 걸 · 개 → 그다음은 도.
        val store = store(1, 15, 4)
        val seen = ArrayList<Seen>()
        var ms = 0
        while (ms < 30_000 && !(store.table?.isMyTurn == true && store.playing == null)) {
            store.playing?.let { p -> if (seen.lastOrNull()?.start != p.startedAt) seen.add(Seen(p.event, p.startedAt, p.end)) }
            advanceTimeBy(5)
            runCurrent()
            ms += 5
        }
        assertEquals(4, seen.size, "본 움직임: ${seen.map { it.event }}")
        assertEquals<YutEvent>(YutEvent.Thrown(YutThrow.mo), seen.first().event)
        seen.zipWithNext { a, b -> assertTrue(b.start - a.start >= a.end - 1e-6, "앞 움직임 ${a.event} 이 끝나기 전에 다음이 시작했다(${b.start - a.start}초)") }
        store.reset()
    }

    @Test
    fun leavingTheAppRestartsTheMotion() = runTest {
        val store = store(1, 12)
        advanceTimeBy(900)
        runCurrent()
        val first = assertNotNull(store.playing)
        store.windowOcclusionDidChange(visible = false)
        val frozen = store.practice?.game
        advanceTimeBy(10_000)
        runCurrent()
        assertEquals(frozen, store.practice?.game, "나가 있는 동안 컴퓨터가 뒀다")
        store.windowOcclusionDidChange(visible = true)
        val again = assertNotNull(store.playing)
        assertTrue(again.event == first.event && again.serial != first.serial)
        assertEquals(t0 + testScheduler.currentTime / 1000.0, again.startedAt, 1e-6, "하던 던지기를 처음부터 다시 보여 주지 않았다")
        advanceTimeBy(15_000)
        runCurrent()
        assertEquals(true, store.table?.isMyTurn, "돌아온 뒤 판이 멈췄다")
        store.reset()
    }

    @Test
    fun resultWaitsForTheLastPiece() = runTest {
        val store = store(0)
        val out = YutPiece(YutBoard.out)
        val g = start(0).let { it.copy(pieces = listOf(listOf(out, out, out, YutPiece(19)), it.pieces[1]), phase = YutPhase.moving, pending = listOf(YutThrow.geol), throwsLeft = 0) }
        store.practice = store.practice!!.copy(game = g)
        store.playback = store.playback.reset(store.actualTable)
        store.choose(g.legalMoves().first())
        assertEquals(true, store.table?.isFinished)
        assertFalse(store.showsResult, "말이 나가기 전에 결과가 덮였다")
        advanceTimeBy(2_000)
        runCurrent()
        assertTrue(store.showsResult)
        store.reset()
    }
}
