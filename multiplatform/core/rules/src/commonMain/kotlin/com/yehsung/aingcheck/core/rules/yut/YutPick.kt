// 원본: Sources/CheckCore/GamesYutPick.swift @ games/yut-flow-ios-1222 — Android(판 20)
//
// 아잉 윷놀이 **말 고르기 규칙** — 세 기기가 같은 규칙을 따른다. 대표 확정 #d_w4LHqlxyiRT0(12-22).
//   · 말(판 위 · 새 말)을 누르면 **쌓인 결과 전부로** 갈 수 있는 곳이 잔상으로 한꺼번에 보이고, 잔상을 누르면 그 결과로 간다 — 쓰는 순서는 사람이 정한다.
//   · 잔상 곁에 고리 · 글자를 두지 않는다(대표 "흰색 표시는 굳이야 … 글자로 표시하지마"). 말이 있는 자리(잡기 · 업기)는 **그 칸 안에서**
//     둘이 거의 겹친다 — 서 있는 말이 앞 · 잔상이 뒤에서 살짝 내민다(대표 12-22 "이동하는 칸이 어딘지 헷갈릴정도야" — 위로 띄우던 것을 없앰).
//   · 나가는 결과가 여럿이면 잔상은 하나 · 가장 작은 결과를 쓴다(큰 결과를 남긴다).
//   · 다른 말 = 그 말로 바꾸기 · 같은 말이나 빈 곳 = 취소 · 움직일 말이 하나뿐이면 저절로 골라진다.
//   · 새 말은 판 안 방과 아랫줄 사이에 선다(대표 "윷판 가운데 살짝 아래 쪽 그 공간") — 윷이 떨어지는 자리라 윷이 걷힌 뒤에 나타난다.
// 앞 결정 #d_5YqkAN0xzflo(길 보이고 한 번 더 눌러 옮기기)를 대신한다. 규칙 · 서버는 그대로다(둘 다 결과를 아무 순서로나 받는다).
package com.yehsung.aingcheck.core.rules.yut

import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/** 새 말의 발 자리. */
val YutGeometry.newPieceFoot: Pair<Float, Float> get() = side / 2 to inset + 0.83f * span

/** 나가는 잔상의 발 자리 — 참먹이 아래 판 밖. */
val YutGeometry.exitFoot: Pair<Float, Float> get() = point(YutBoard.start).first to side * 1.01f

/** 말판이 누름을 받는 칸을 아래로 이만큼 넓힌다(나가는 잔상 아랫부분). */
val YutGeometry.tapOutset: Float get() = side * 0.04f

object YutPickRule {
    /** 갈 곳 하나(잔상) — [foot] 은 잔상의 발 자리. */
    data class Target(val move: YutMove, val foot: Pair<Float, Float>)

    sealed interface Tap {
        /** 이 수로 옮긴다. */
        data class Move(val move: YutMove) : Tap

        /** 이 자리의 말을 고른다([YutBoard.home] = 새 말). */
        data class Pick(val source: Int) : Tap

        /** 고른 것을 푼다. */
        data object Cancel : Tap
    }

    /** 그 수가 떠나는 자리(대기 말이면 [YutBoard.home]). */
    fun source(move: YutMove, game: YutGameState): Int = game.pieces.getOrNull(game.turnSide)?.getOrNull(move.piece)?.pos ?: YutBoard.home

    /** 지금 고를 수 있는 자리들. 새 말은 윷이 걷힌 뒤에만([newPieceOpacity]). */
    fun sources(legal: List<YutMove>, game: YutGameState, newPieceOpacity: Double = 1.0): Set<Int> =
        legal.map { source(it, game) }.filter { it != YutBoard.home || newPieceOpacity >= 0.5 }.toSet()

    /** 화면이 고른 것으로 치는 자리 — 사람이 고른 말, 없으면 하나뿐인 말. */
    fun effectivePick(picked: Int?, legal: List<YutMove>, game: YutGameState, sources: Set<Int>): Int? {
        if (picked != null && picked in sources) return picked
        val all = legal.map { source(it, game) }.toSet()
        return if (all.size == 1 && sources == all) all.first() else null
    }

    /** 고른 말이 갈 수 있는 곳 전부. */
    fun targets(pick: Int?, legal: List<YutMove>, game: YutGameState, g: YutGeometry): List<Target> {
        if (pick == null) return emptyList()
        val mine = legal.filter { source(it, game) == pick }
        val exit = mine.filter { it.exits }.minByOrNull { it.result.rawValue }
        return mine.filter { !it.exits || it == exit }.map { move ->
            if (move.exits) return@map Target(move, g.exitFoot)
            val p = g.point(move.to)
            val occupied = move.captures.isNotEmpty() || move.stacksWith.isNotEmpty()
            Target(move, p.first + (if (occupied) overlapShift * g.pieceWidth else 0f) to p.second)
        }
    }

    /** 말이 있는 칸의 잔상은 오른쪽으로, 서 있는 말은 왼쪽으로 말 폭의 이만큼씩만 비킨다 — 둘의 한가운데가 그 칸이다(높이는 그대로). */
    const val overlapShift = 0.18f

    /** 서 있는 말의 발 자리 — 갈 곳으로 보이는 칸이면 살짝 비켜 선다. */
    fun standingFoot(pos: Int, targets: List<Target>, g: YutGeometry): Pair<Float, Float> {
        val p = g.point(pos)
        return p.first - (if (targets.any { !it.move.exits && it.move.to == pos }) overlapShift * g.pieceWidth else 0f) to p.second
    }

    /** 말의 발 자리(새 말 · 판 위 말). */
    fun foot(source: Int, g: YutGeometry): Pair<Float, Float> = if (source == YutBoard.home) g.newPieceFoot else g.point(source)

    /** 말판 위 한 점을 눌렀다. 가까운 잔상이 먼저, 그다음 고를 수 있는 말, 둘 다 아니면 취소. */
    fun tap(x: Float, y: Float, picked: Int?, sources: Set<Int>, targets: List<Target>, g: YutGeometry): Tap {
        fun distance(foot: Pair<Float, Float>): Float {
            val c = g.pieceCenter(foot)
            return hypot(x - c.first, (y - c.second) * 0.9f)
        }
        val best = targets.minByOrNull { distance(it.foot) }
        val bestD = best?.let { distance(it.foot) } ?: Float.MAX_VALUE
        val near = sources.sorted().minByOrNull { distance(foot(it, g)) }
        val nearD = near?.let { distance(foot(it, g)) } ?: Float.MAX_VALUE
        // 업히는 자리에 선 내 말을 눌러도 그 자리로 간다.
        if (near != null && nearD < g.pieceWidth * 0.70f && nearD < bestD) targets.firstOrNull { it.move.to == near }?.let { return Tap.Move(it.move) }
        if (best != null && bestD < g.pieceWidth * 0.75f && bestD <= nearD) return Tap.Move(best.move)
        if (near != null && nearD < g.pieceWidth * 0.80f) return if (near == picked) Tap.Cancel else Tap.Pick(near)
        return Tap.Cancel
    }

    /** 새 말의 진하기 — 던진 윷이 걷히는 동안 나타난다. */
    fun newPieceOpacity(event: YutEvent?, elapsed: Double): Double =
        if (event !is YutEvent.Thrown) 1.0
        else min(1.0, max(0.0, (elapsed - YutThrowMotion.fadeStart) / (YutThrowMotion.end - YutThrowMotion.fadeStart)))
}
