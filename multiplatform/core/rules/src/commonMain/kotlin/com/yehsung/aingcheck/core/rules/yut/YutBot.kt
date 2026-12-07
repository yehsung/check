// 원본: Sources/CheckCore/YutBot.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 혼자 연습판의 컴퓨터 상대(YUT/SPEC.md §4.3). 한 수 앞만 본다 — 움직임마다 점수를 매겨 가장 높은 것을 고른다.
// 점수: 내보내기 · 잡기(잡은 말이 멀리 왔을수록) · 지름길 자리에 서기 · 업기 · 앞으로 간 걸음 − 상대가 다음 한 번에 잡을 확률.
// 맥과 같은 식 · 같은 동점 처리(먼저 본 움직임이 이긴다) — 같은 판이면 같은 수를 고른다.
package com.yehsung.aingcheck.core.rules.yut

import kotlin.math.min

object YutBot {
    /** 고를 수 있는 움직임 가운데 하나. 없으면 null. */
    fun choose(state: YutGameState): YutMove? {
        val moves = state.legalMoves()
        if (moves.isEmpty()) return null
        val side = state.turnSide
        var best: YutMove? = null
        var bestScore = 0.0
        for (move in moves) {
            val s = score(move, side, state)
            if (best == null || s > bestScore + 1e-9) {
                best = move
                bestScore = s
            }
        }
        return best
    }

    /** 움직임 하나의 점수(높을수록 좋다). */
    fun score(move: YutMove, side: Int, state: YutGameState): Double {
        val count = move.group.size.toDouble()
        val fromPos = state.pieces[side][move.piece].pos
        var s = 0.0
        // 앞으로 간 걸음(남는 데까지 줄어든 만큼). 빽도는 음수가 된다.
        s += (YutBoard.stepsToOut(fromPos) - YutBoard.stepsToOut(move.to)) * 3.0 * count
        if (move.exits) s += 40 * count
        if (move.captures.isNotEmpty()) {
            s += 30 + 15 // 잡기 + 한 번 더 던지기
            for (c in move.captures) {
                val p = state.pieces[c.side][c.piece]
                s += (YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(p.pos)) * 3.0
            }
        }
        if (move.to == YutBoard.cornerRight || move.to == YutBoard.cornerTop || move.to == YutBoard.center) s += 10 * count
        if (move.stacksWith.isNotEmpty()) s += 6.0 * move.stacksWith.size
        // 대기 말을 올리는 것보다 이미 나온 말을 키우는 쪽을 조금 앞세운다.
        if (fromPos == YutBoard.home) s -= 2
        // 도착 자리에서 상대가 다음 한 번에 잡을 확률 × 잃는 값.
        if (YutBoard.isOnBoard(move.to)) {
            val stack = count + move.stacksWith.size
            val travelled = (YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(move.to)).toDouble()
            s -= hitChance(move.to, side, state, ignoring = move) * (20 + travelled * 3) * stack
        }
        // 떠나는 자리에 남은 위험은 사라진다(묶음째 떠나므로 그 자리의 우리 말은 없다).
        if (YutBoard.isOnBoard(fromPos)) {
            val travelled = (YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(fromPos)).toDouble()
            s += hitChance(fromPos, side, state, ignoring = null) * (20 + travelled * 3) * count * 0.5
        }
        return s
    }

    /** 다른 편 말이 다음 한 번 던져 이 자리에 설 확률(대략 — 결과 하나만 본다, 윷 · 모의 덤은 보지 않는다). */
    fun hitChance(pos: Int, side: Int, state: YutGameState, ignoring: YutMove?): Double {
        var miss = 1.0
        for (other in state.pieces.indices) {
            if (other == side) continue
            val seen = HashSet<Int>()
            for (p in state.pieces[other]) {
                if (p.isOut) continue
                val key = if (p.isHome) YutBoard.home else p.pos
                if (!seen.add(key)) continue
                if (ignoring != null && ignoring.captures.any { it.side == other && state.pieces[other][it.piece].pos == p.pos }) {
                    continue // 이 움직임으로 잡혀 대기로 간다
                }
                var hit = 0.0
                for (t in YutThrow.entries) {
                    val d = YutBoard.destination(p.pos, p.prev, t)
                    if (d != null && d.pos == pos) hit += t.probability
                }
                miss *= (1 - min(hit, 1.0))
            }
        }
        return 1 - miss
    }
}
