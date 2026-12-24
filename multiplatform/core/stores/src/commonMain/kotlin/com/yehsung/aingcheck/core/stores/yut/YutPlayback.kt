// 원본: Sources/CheckCore/YutPlayback.swift @ games/yut-flow-ios-1222 — Android(판 20)
//
// 아잉 윷놀이 **재생기** — 판이 바뀐 일(던지기 · 말 옮기기)을 한 번에 하나씩 보여 준다(대표 12-22: "컴퓨터가 윷 굴릴때 윷결과 나오는거까지
// 모션 다 돌지도 않았는데 바로 다음 행동으로 넘어가버려").
// 전에는 컴퓨터가 0.9초마다 다음 걸음을 뒀고(던지기는 멈추는 데만 1.25초 · 결과 읽기까지 2.95초), 화면은 새 상태가 오면 하던 움직임을 버렸다.
// 이제 화면은 이 재생기의 [shown] · [playing] 만 그리고, 스토어는 [isIdle] 이 되어야 다음 걸음(컴퓨터 · 줄 선 상대 걸음)을 시작한다.
//  · 움직임은 (지금 − startedAt) 의 함수이고 끝나는 때([YutPlaying.end])도 같은 시계로 잰다 — 어림 시간이 따로 없다.
//  · 화면을 떠났다 오면([restarted]) 하던 움직임을 처음부터 다시 보여 준다. '애니메이션 삭제'면 날아가는 구간을 건너뛰고 결과만 읽을 시간을 둔다.
// 불변 값이라 시계 없이 시험한다(YutPlaybackTest). 시각은 1970 기준 초.
package com.yehsung.aingcheck.core.stores.yut

import com.yehsung.aingcheck.core.rules.yut.YutEvent
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.rules.yut.YutThrowMotion
import kotlin.math.max
import com.yehsung.aingcheck.core.wire.games.YutEvent as YutWireEvent

/** 움직임 자체가 끝나는 때 — 이 앞에서는 아무도(나도) 다음 행동을 못 한다. */
val YutEvent.settled: Double
    get() = when (this) {
        is YutEvent.Thrown -> YutThrowMotion.landed
        is YutEvent.Moved -> move.duration
    }

/** 지금 보여 주는 움직임 하나. [startedAt] = 움직임의 0초(움직임 줄이기면 결과가 나온 때부터 시작하도록 앞당겨진다). */
data class YutPlaying(val event: YutEvent, val startedAt: Double, val serial: Int, val reducesMotion: Boolean) {
    /** 0초부터 다 끝나는 때까지(결과 읽는 시간 포함). */
    val end: Double get() = if (reducesMotion) max(event.duration, event.settled + YutPlayback.reducedReadSeconds) else event.duration

    /** [now] 까지 흐른 초. 끝 때의 자릿수 오차로 한 박자 더 돌지 않게 아주 조금 넉넉히 본다. */
    fun elapsed(now: Double): Double = max(0.0, now - startedAt)
    fun isOver(now: Double): Boolean = elapsed(now) >= end - EPSILON

    /** 윷이 다 멈췄다 · 말이 다 갔다(뒤에는 결과를 읽는 시간만 남았다). */
    fun isSettled(now: Double): Boolean = elapsed(now) >= event.settled - EPSILON

    private companion object {
        const val EPSILON = 1e-6
    }
}

data class YutPlayback(
    /** 화면이 그릴 판(지금 움직임의 **뒤** 상태 — 움직이는 말은 말판이 따로 그린다). */
    val shown: YutTable? = null,
    val playing: YutPlaying? = null,
    private val queue: List<YutTable> = emptyList(),
    private val serial: Int = 0,
    val reducesMotion: Boolean = false,
) {
    /** 다 보여 줬다 — 다음 걸음을 시작해도 된다. */
    val isIdle: Boolean get() = playing == null && queue.isEmpty()

    /** 줄까지 합친 마지막 판. */
    val target: YutTable? get() = queue.lastOrNull() ?: shown

    /** 움직임 없이 바로 이 판으로. */
    fun reset(table: YutTable?): YutPlayback = copy(shown = table, playing = null, queue = emptyList())

    /**
     * 새 걸음들(차례대로). 같은 상태면 움직임 없이 곁 값(남은 시간 · 자리 비움)만 갈아 끼운다.
     * 방금 것이 **내 행동**이고 앞 움직임이 멈춘 뒤라면 읽는 시간을 끊고 바로 시작한다 — 내가 이미 읽고 눌렀다.
     */
    fun push(tables: List<YutTable>, now: Double): YutPlayback {
        var p = this
        for (table in tables) {
            val last = p.target
            if (last == null || last.matchID != table.matchID) {
                p = p.reset(table)
                continue
            }
            if (last.game == table.game) {
                p = if (p.queue.isEmpty()) p.copy(shown = table) else p.copy(queue = p.queue.dropLast(1) + table)
                continue
            }
            if (last.isMyTurn && p.queue.isEmpty() && p.playing?.isSettled(now) == true) p = p.copy(playing = null)
            p = p.copy(queue = p.queue + table)
        }
        if (p.playing == null) p = p.startNext(now)
        return p.trimBacklog(now)
    }

    /** 끝난 움직임을 걷고 줄의 다음 것을 시작한다. 아직이면 그대로. */
    fun advanced(now: Double): YutPlayback {
        val current = playing ?: return this
        return if (current.isOver(now)) copy(playing = null).startNext(now) else this
    }

    /** 내가 말을 골랐다 = 결과를 이미 읽었다 — 멈춘 윷가락이 바로 비키고 결과 글만 짧게 사라진다(갈 곳을 가리지 않게). 도는 중이면 그대로. */
    fun finishedReading(now: Double): YutPlayback {
        val current = playing ?: return this
        val skipTo = YutThrowMotion.labelEnd - 0.2
        if (current.event !is YutEvent.Thrown || !current.isSettled(now) || current.elapsed(now) >= skipTo) return this
        return copy(playing = current.copy(startedAt = now - skipTo))
    }

    /** 지금 움직임이 끝나기까지 남은 초(움직임이 없으면 null). */
    fun secondsLeft(now: Double): Double? = playing?.let { max(0.0, it.end - it.elapsed(now)) }

    /** 화면을 떠났다 왔다 — 하던 움직임을 처음부터 다시. */
    fun restarted(now: Double): YutPlayback {
        val current = playing ?: return startNext(now)
        return play(current.event, now).trimBacklog(now)
    }

    /** 내가 지금 누를 수 있나 — 줄이 비었고 움직임이 멈췄을 때. */
    fun acceptsInput(now: Double): Boolean = queue.isEmpty() && (playing?.isSettled(now) ?: true)

    private fun play(event: YutEvent, now: Double): YutPlayback =
        copy(playing = YutPlaying(event, now - (if (reducesMotion) event.settled else 0.0), serial + 1, reducesMotion), serial = serial + 1)

    private fun startNext(now: Double): YutPlayback {
        var p = this
        while (p.queue.isNotEmpty()) {
            val next = p.queue.first()
            val event = p.shown?.let { YutEvent.diff(it.game, next.game) }
            p = p.copy(shown = next, queue = p.queue.drop(1))
            if (event != null) return p.play(event, now)
        }
        return p
    }

    private fun trimBacklog(now: Double): YutPlayback {
        val last = target
        if (last == null || last.isPractice) return this
        // 지금 보여 주는 움직임은 끊지 않는다 — 줄에서 가장 오래된 걸음만 다음 걸음에 합친다.
        var p = this
        while (p.queue.size > 1 && p.backlogSeconds(now) > onlineBacklogSeconds) p = p.copy(queue = p.queue.drop(1))
        return p
    }

    private fun backlogSeconds(now: Double): Double {
        var total = secondsLeft(now) ?: 0.0
        var before = shown?.game
        for (table in queue) {
            before?.let { b -> YutEvent.diff(b, table.game)?.let { total += it.duration } }
            before = table.game
        }
        return total
    }

    companion object {
        /** 움직임 줄이기에서 결과를 읽는 최소 시간. */
        const val reducedReadSeconds: Double = 0.8

        /** 1:1 에서 밀린 재생에 쓰는 최대 시간 — 넘으면 오래된 걸음부터 움직임 없이 지나간다(내 15초를 지킨다). */
        const val onlineBacklogSeconds: Double = 8.0

        /**
         * 서버 state 하나에 여러 걸음(상대의 던지기 + 옮기기)이 같이 오면 사건으로 사이 판을 되살린다. 규칙 엔진으로 다시 두어 끝 모양이
         * 서버와 같을 때만 쓰고, 다르면(사건이 모자람 · 시간 초과 정리 등) 서버 판 하나로 간다.
         */
        fun steps(base: YutTable, final: YutTable, events: List<YutWireEvent>, after: Long): List<YutTable> {
            if (base.matchID != final.matchID || base.game == final.game) return listOf(final)
            var game: YutGameState = base.game
            val frames = ArrayList<YutTable>()
            for (event in events.sortedBy { it.seq }) {
                if (event.seq <= after) continue
                val result = event.pub?.result?.let { YutThrow.of(it.toInt()) } ?: continue
                game = when (event.kind) {
                    "throw" -> game.applyThrow(result) ?: return listOf(final)
                    "move" -> event.pub?.piece?.let { game.applyMove(result, it.toInt())?.first } ?: return listOf(final)
                    else -> continue
                }
                frames.add(final.copy(game = game, legal = emptyList(), isVoid = false, ranks = emptyMap(), dueAtMs = null))
            }
            val last = frames.lastOrNull()?.game ?: return listOf(final)
            if (last.pieces != final.game.pieces || last.pending != final.game.pending) return listOf(final)
            if (last.turnSeat == final.game.turnSeat && last.phase == final.game.phase) frames[frames.size - 1] = final else frames.add(final)
            return frames
        }
    }
}
