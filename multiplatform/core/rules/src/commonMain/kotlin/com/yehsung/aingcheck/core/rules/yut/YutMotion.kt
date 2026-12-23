// 원본: Sources/CheckCore/GamesYutMotion.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android
//
// 아잉 윷놀이 새 판 움직임(디자인 확정 #d_GyLV4nDDYMBE ③ ④ ⑤ · 시안 `yut/design-1211/web2/anim.py`) — 순수 계산. 아이폰 · 맥과 같은 수.
// 말판 그림(1000×1000)의 자리는 한 변의 15.5% ~ 84.5%(시안 U = SZ / 1.16, 모서리 ±0.4U). 말은 자리 위에 발을 딛고 선다.
// 윷 던지기 = 아래에서 날아와 두 번 튀고 미끄러져 멈춤 → 결과 크게 → 가락은 사라짐. 말 = 칸마다 폴짝 · 잡힌 말은 튕겨 나감 · 업힘은 숫자 하나.
package com.yehsung.aingcheck.core.rules.yut

import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** 말판 한 변([side])에 맞춘 자리 · 크기(왼쪽 위 0,0). */
data class YutGeometry(val side: Float) {
    val unit: Float get() = side / 1.16f
    val inset: Float get() = side / 2 - 0.4f * unit
    val span: Float get() = 0.8f * unit

    /** 자리 → 말판 위 점. 대기 · 남(판 밖)은 참먹이 점. */
    fun point(pos: Int): Pair<Float, Float> {
        val p = if (YutBoard.isOnBoard(pos)) YutBoard.point(pos) else YutBoard.point(YutBoard.start)
        return (inset + p.first.toFloat() * span) to (inset + p.second.toFloat() * span)
    }

    /** 시안 단위 좌표(가운데 0,0 · 위가 +) → 말판 위 점. */
    fun board(x: Double, y: Double): Pair<Float, Float> = (side / 2 + x.toFloat() * unit) to (side / 2 - y.toFloat() * unit)

    val pieceWidth: Float get() = 0.15f * unit
    val pieceHeight: Float get() = pieceWidth * 232f / 229f
    /** 말 그림 가운데 — 발(그림 아래 10%)이 자리 점에 닿게. */
    fun pieceCenter(foot: Pair<Float, Float>, lift: Float = 0f): Pair<Float, Float> = foot.first to (foot.second - pieceHeight * 0.40f - lift)
    val stickWidth: Float get() = 0.33f * unit
    val stickHeight: Float get() = stickWidth * 112f / 400f
}

/** 윷 던지기 움직임(시안 stick_css 를 시각 함수로). 시각 t 는 던지기 시작부터 초. */
object YutThrowMotion {
    data class StickSpec(val x: Double, val y: Double, val angle: Double, val launchX: Double, val turns: Int)

    /** 가락 넷 — 셋째(2)가 빽도 가락. */
    val sticks: List<StickSpec> = listOf(
        StickSpec(-0.10, 0.06, 8.0, -0.05, 3), StickSpec(0.19, 0.02, -60.0, -0.02, 4),
        StickSpec(0.02, -0.15, 28.0, 0.03, 3), StickSpec(-0.16, -0.27, -18.0, 0.06, 4),
    )
    const val backStick = 2
    const val landed = 1.25
    const val fadeStart = 2.43
    const val end = 2.78
    const val labelEnd = 2.95
    const val frames = 16

    /** 배(평평한 면)가 위인 가락 — 결과의 '배 수'와 같다. 빽도는 빽도 가락 하나만 배, 도 · 개는 빽도 가락이 아닌 것. */
    fun flats(t: YutThrow): List<Boolean> {
        if (t == YutThrow.backDo) return List(4) { it == backStick }
        val n = when (t) {
            YutThrow.do_ -> 1
            YutThrow.gae -> 2
            YutThrow.geol -> 3
            YutThrow.yut -> 4
            else -> 0
        }
        val on = listOf(0, 3, 1, 2).take(n).toSet()
        return List(4) { it in on }
    }

    data class Stick(val x: Double, val y: Double, val height: Double, val angle: Double, val frame: Int, val opacity: Double)

    private fun easeOut(s: Double, p: Double = 3.0): Double { val c = min(1.0, max(0.0, s)); return 1 - (1 - c).pow(p) }
    private fun easeInOut(s: Double): Double { val c = min(1.0, max(0.0, s)); return c * c * (3 - 2 * c) }

    fun stick(i: Int, t: Double, flat: Boolean): Stick {
        val st = sticks[i]
        val t0 = 0.035 * i
        val t1 = t0 + 0.60; val t2 = t1 + 0.20; val t3 = t2 + 0.12; val t4 = t3 + 0.20
        val ly = -0.80
        val p1x = st.x - 0.05 + (0.03 * i) % 0.05
        val p1y = st.y - 0.11
        val a0 = st.angle + (190 + 40 * i) * (if (i % 2 == 1) 1 else -1)
        val fEnd = if (flat) 8 else 0
        val tc = min(max(t, t0), t4 + 0.5)
        val x: Double; val y: Double; val h: Double
        if (tc < t1) {
            val s = (tc - t0) / (t1 - t0)
            val se = easeInOut(s * 0.9 + 0.1 * s * s)
            x = st.launchX + (p1x - st.launchX) * s
            y = ly + (p1y - ly) * se
            h = 4 * 0.36 * s * (1 - s) + 0.12 * (1 - s)
        } else {
            val s = (tc - t1) / (t4 - t1)
            val e = easeOut(s, 3.0)
            x = p1x + (st.x - p1x) * e
            y = p1y + (st.y - p1y) * e
            h = when {
                tc < t2 -> { val q = (tc - t1) / (t2 - t1); 4 * 0.07 * q * (1 - q) }
                tc < t3 -> { val q = (tc - t2) / (t3 - t2); 4 * 0.022 * q * (1 - q) }
                else -> 0.0
            }
        }
        val a = st.angle + (a0 - st.angle) * (1 - easeOut((tc - t0) / (t4 - t0), 2.4))
        val r = 1 - easeOut((tc - t0) / (t3 - t0), 1.8)
        var fr = fEnd + 16.0 * st.turns * r
        if (tc > t3 && !flat) {
            val q = (tc - t3) / 0.45
            if (q < 1) fr += 1.3 * cos(q * PI * 3) * (1 - q)
        }
        // Swift `.rounded()`(반 올림은 0 에서 먼 쪽) 과 같게 — Kotlin roundToInt 는 −0.5 를 0 으로 보낸다(구조 규칙 R4).
        val frame = ((roundedHalfAwayFromZero(fr).toInt() % 16) + 16) % 16
        var opacity = if (t < t0) 0.0 else min(1.0, (t - t0) / 0.06)
        if (t >= fadeStart) opacity = max(0.0, 1 - (t - fadeStart) / (end - fadeStart))
        return Stick(x, y, max(0.0, h), a, frame, opacity)
    }
}

/**
 * 말 누르기 규칙 — **안드로이드 판 화면은 이 한 곳을 따른다**(아이폰 · 맥은 CheckCore `GamesYutTapRule` 같은 값). 대표 결재 #d_5YqkAN0xzflo 로 정한다.
 * [confirmsWithSecondTap] = true: 먼저 갈 길(점선)과 도착 고리를 보여 주고 한 번 더 눌러 옮긴다 · false: 한 번 눌러 바로 옮긴다(12-11 확정 시안대로).
 */
object YutTapRule {
    const val confirmsWithSecondTap: Boolean = true

    sealed interface Outcome {
        /** 갈 길만 보여 준다(고른 말 = 이것). */
        data class Show(val move: YutMove) : Outcome
        /** 옮긴다. */
        data class Move(val move: YutMove) : Outcome
    }

    /** 빛나는 말(또는 기다리는 말)을 눌렀을 때. 이미 고른 말을 다시 누르면 옮긴다. */
    fun tap(move: YutMove, picked: YutMove?, secondTap: Boolean = confirmsWithSecondTap): Outcome =
        if (!secondTap || picked == move) Outcome.Move(move) else Outcome.Show(move)
}

/** 잡힌 말 하나(편 · 번호 · 잡힌 자리). */
data class YutCaught(val side: Int, val piece: Int, val at: Int)

/** 말 움직임 한 번(판 앞뒤 상태를 견줘 얻는다). */
data class YutMotionMove(
    val side: Int,
    val pieces: List<Int>,
    /** 출발 자리(대기면 [YutBoard.home]). [path] = 그 다음부터 지나는 자리들(도착 포함 · 나가면 마지막이 out). */
    val from: Int,
    val path: List<Int>,
    val captured: List<YutCaught>,
    /** 도착해서 업힌 뒤 그 자리 우리 말 수(업히지 않았으면 null). */
    val stackedCount: Int?,
) {
    val landAt: Double get() = path.size * hop
    val duration: Double get() = max(1, path.size) * hop + (if (captured.isEmpty()) 0.1 else fling)

    data class Foot(val x: Float, val y: Float, val lift: Float, val squash: Float, val opacity: Float)

    /** 시각 t(움직임 시작부터 초)의 발 자리 · 들림 · 눌림 · 불투명도. */
    fun foot(t: Double, g: YutGeometry): Foot {
        val stops = listOf(from) + path
        if (path.isEmpty() || t >= path.size * hop) {
            val last = stops.last()
            val p = g.point(last)
            return Foot(p.first, p.second, 0f, 1f, if (last == YutBoard.out) 0f else 1f)
        }
        val k = min(max(0, (t / hop).toInt()), stops.size - 1)
        val a = g.point(stops[k]); val b = g.point(stops[min(k + 1, stops.size - 1)])
        val s = (t - k * hop) / hop
        val e = (s * s * (3 - 2 * s)).toFloat()
        val lift = (4 * 0.075 * g.unit * s * (1 - s)).toFloat()
        val sq = when {
            s < 0.15 -> 1 - 0.12f * (1 - (s / 0.15).toFloat())
            s > 0.85 -> 1 - 0.14f * ((s - 0.85) / 0.15).toFloat()
            else -> 1f
        }
        val fadesOut = stops[min(k + 1, stops.size - 1)] == YutBoard.out
        return Foot(a.first + (b.first - a.first) * e, a.second + (b.second - a.second) * e, lift, sq, if (fadesOut) 1 - s.toFloat() else 1f)
    }

    data class Fling(val dx: Float, val dy: Float, val angle: Float, val scale: Float, val opacity: Float)

    /** 잡힌 말이 튕겨 나가는 모습(움직임 시작부터 초). */
    fun flung(t: Double, g: YutGeometry): Fling {
        val s = min(1.0, max(0.0, (t - landAt) / fling))
        val e = 1 - (1 - s) * (1 - s)
        val dx = (0.16 * g.unit * e).toFloat()
        val dy = (-0.22 * g.unit * sin(PI * s * 0.9) - 0.10 * g.unit * e).toFloat()
        return Fling(dx, dy, (220 * e).toFloat(), (1 - 0.45 * e).toFloat(), if (t < landAt) 1f else (1 - e.pow(3)).toFloat())
    }

    companion object {
        const val hop = 0.30
        const val fling = 0.62
    }
}

/** 판 앞뒤 상태로 알아낸 일. */
sealed interface YutEvent {
    data class Thrown(val result: YutThrow) : YutEvent
    data class Moved(val move: YutMotionMove) : YutEvent

    val duration: Double
        get() = when (this) {
            is Thrown -> YutThrowMotion.labelEnd
            is Moved -> move.duration + (if (move.captured.isEmpty()) 0.0 else 1.2) + (if (move.stackedCount == null) 0.0 else 1.0)
        }

    companion object {
        /** 앞 상태 → 뒤 상태. 같은 판이 아니거나 알 수 없으면 null(움직임 없이 그대로 그린다). */
        fun diff(before: YutGameState, after: YutGameState): YutEvent? {
            if (before.setup != after.setup || before == after) return null
            val sides = min(before.pieces.size, after.pieces.size)
            val movers = ArrayList<Pair<Int, Int>>()
            val captured = ArrayList<YutCaught>()
            for (s in 0 until sides) {
                for (j in 0 until min(before.pieces[s].size, after.pieces[s].size)) {
                    val b = before.pieces[s][j]; val a = after.pieces[s][j]
                    if (b == a) continue
                    if (b.isOnBoard && a.isHome && s != before.turnSide) captured.add(YutCaught(s, j, b.pos)) else if (a.pos != b.pos) movers.add(s to j)
                }
            }
            if (movers.isEmpty()) {
                val t = after.lastThrow
                if (captured.isEmpty() && t != null &&
                    (after.pending.size > before.pending.size || after.turnIndex != before.turnIndex || after.throwsLeft != before.throwsLeft)
                ) return Thrown(t)
                return null
            }
            val side = movers[0].first
            if (movers.any { it.first != side }) return null
            val first = before.pieces[side][movers[0].second]
            val to = after.pieces[side][movers[0].second].pos
            val tried = before.pending + listOfNotNull(before.lastThrow) + YutThrow.entries
            val t = tried.firstOrNull { YutBoard.destination(first.pos, first.prev, it)?.pos == to } ?: return null
            val together = after.pieces[side].count { it.pos == to && YutBoard.isOnBoard(to) }
            val joined = before.pieces[side].any { it.pos == to && YutBoard.isOnBoard(to) }
            return Moved(YutMotionMove(side, movers.map { it.second }, first.pos, YutBoard.path(first.pos, first.prev, t), captured,
                if (joined && together > 1) together else null))
        }
    }
}

/** 말판에 그릴 말 묶음(같은 편 · 같은 자리 = 하나 + 숫자). */
data class YutStack(val side: Int, val pos: Int, val pieces: List<Int>) {
    companion object {
        fun stacks(game: YutGameState): List<YutStack> = game.pieces.flatMapIndexed { s, pieces ->
            pieces.indices.filter { pieces[it].isOnBoard }.groupBy { pieces[it].pos }.entries.sortedBy { it.key }.map { (pos, js) -> YutStack(s, pos, js) }
        }
    }
}
