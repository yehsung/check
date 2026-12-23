// 원본: Sources/CheckCore/TankDrive.swift @ 759cff323(games/tank-duel-3dev-1218)
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEngine
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput

/*
 * 아잉 탱크 — 몰기(한 틱 이동 · 줄 맞춤 도움) · 1:1 엔진이 쓴다(12-18 조작 고침). Swift 머리말 그대로:
 *   (가) 이동 비트가 0 이면 자리는 그대로다. 쏘기 · 맞기 · 지뢰는 자리를 안 바꾼다.
 *   (나) 누른 쪽으로 갈 수 있으면 그쪽으로만 간다. 벽 · 탱크 앞에서는 닿을 때까지 붙는다(이분 탐색).
 *   (다) 한 쪽만 누르고 벽에 막혔을 때만 옆으로 민다(중심이 든 줄이 열려 있으면 어긋남 152u 이하까지 틱마다 30u).
 *   (라) 대각(두 축)은 축마다 따로 간다. 도움 없음.
 * 혼자 판 엔진은 바꾸지 않았다(골든 · 이식이 걸려 있다).
 */

/** 막힘 판정 한 장(칸 값 · 막는 탱크 하나). 칸 값 1…4 = 벽(깨지는 블록 포함), 5 = 놓는 중(안 막음). */
class TankDriveField(val cells: IntArray, other: Pair<Int, Int>?) {
    /** 막는 탱크 가운데(1:1 상대). 없으면 null. */
    val otherX: Int? = other?.first
    val otherY: Int = other?.second ?: 0

    /** 탱크 상자(반쪽 360)가 판 밖 · 벽 칸과 겹치나. */
    fun wall(x: Int, y: Int): Boolean = TankDrive.boxHitsWall(cells, x, y, TankDrive.half)

    /** 다른 탱크 상자와 겹치나(|dx| < 720 · |dy| < 720). */
    fun tank(x: Int, y: Int): Boolean {
        val ox = otherX ?: return false
        val r = 2 * TankDrive.half
        return kotlin.math.abs(x - ox) < r && kotlin.math.abs(y - otherY) < r
    }

    fun blocked(x: Int, y: Int): Boolean = wall(x, y) || tank(x, y)

    /** (dx, dy) 쪽으로 0…n 걸음 가운데 막히지 않는 가장 먼 걸음 — 이분 탐색. */
    fun reach(x: Int, y: Int, dx: Int, dy: Int, upTo: Int): Int {
        val n = upTo
        if (n <= 0) return 0
        if (!blocked(x + dx * n, y + dy * n)) return n
        var lo = 0
        var hi = n
        while (hi - lo > 1) {
            val mid = (lo + hi) / 2
            if (blocked(x + dx * mid, y + dy * mid)) hi = mid else lo = mid
        }
        return lo
    }
}

object TankDrive {
    /** 탱크 반쪽(혼자 판 '나'와 같은 크기). */
    const val half: Int = TankConst.meRadius
    /** 칸 한 줄(1024) 안에서 탱크(720)가 들어맞는 어긋남 = 512 − 360. */
    const val laneSlack: Int = TankConst.cell / 2 - TankConst.meRadius
    /** 옆으로 미는 길의 상한 = 512 − 152. */
    const val assistReach: Int = TankConst.cell / 2 - laneSlack
    /** 옆으로 미는 한 틱 걸음. */
    const val assistStep: Int = 30

    /** 반쪽 [h] 상자가 판 밖이거나 벽 칸(1…4)과 겹치나. */
    fun boxHitsWall(cells: IntArray, x: Int, y: Int, h: Int): Boolean {
        val lx = x - h
        val hx = x + h
        val ly = y - h
        val hy = y + h
        if (lx < 0 || hx > TankConst.width || ly < 0 || hy > TankConst.height) return true
        val x0 = lx / TankConst.cell
        val x1 = (hx - 1) / TankConst.cell
        val y0 = ly / TankConst.cell
        val y1 = (hy - 1) / TankConst.cell
        var cy = y0
        while (cy <= y1) {
            var cx = x0
            while (cx <= x1) {
                if (TankEngine.isWall(cells[cy * TankConst.cols + cx])) return true
                cx += 1
            }
            cy += 1
        }
        return false
    }

    /** 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른) → 축 값(−1 · 0 · 1). 반대끼리는 그 축 0. */
    fun axes(move: Int): Pair<Int, Int> {
        val mv = move and 15
        val mx = (if (mv and TankInput.right != 0) 1 else 0) - (if (mv and TankInput.left != 0) 1 else 0)
        val my = (if (mv and TankInput.down != 0) 1 else 0) - (if (mv and TankInput.up != 0) 1 else 0)
        return mx to my
    }

    /** 한 틱 이동(규칙 (가)~(라)). 돌려준 자리는 늘 안 막혔다. */
    fun step(
        f: TankDriveField, x: Int, y: Int, move: Int,
        speed: Int = TankConst.meSpeed, diagonalSpeed: Int = TankConst.meDiagonal,
    ): Pair<Int, Int> {
        val (mx, my) = axes(move)
        if (mx == 0 && my == 0) return x to y
        if (mx != 0 && my != 0) {
            val nx = x + mx * f.reach(x, y, mx, 0, diagonalSpeed)
            val ny = y + my * f.reach(nx, y, 0, my, diagonalSpeed)
            return nx to ny
        }
        val d = f.reach(x, y, mx, my, speed)
        if (d > 0) return (x + mx * d) to (y + my * d)
        return assist(f, x, y, mx, my)
    }

    /** 누른 쪽이 한 걸음도 안 될 때의 줄 맞춤(규칙 (다)). 안 밀면 그 자리. */
    internal fun assist(f: TankDriveField, x: Int, y: Int, mx: Int, my: Int): Pair<Int, Int> {
        // 1u 앞이 벽이 아니면 막은 것은 탱크다 — 옆으로 밀지 않는다.
        if (!f.wall(x + mx, y + my)) return x to y
        val center = TankConst.cell / 2
        if (my != 0) {
            val lane = x / TankConst.cell
            val off = x - (lane * TankConst.cell + center)
            val need = kotlin.math.abs(off) - laneSlack
            if (need <= 0) return x to y
            val fitX = if (off > 0) x - need else x + need
            if (f.blocked(fitX, y + my)) return x to y
            val s = minOf(assistStep, need)
            val nx = if (off > 0) x - s else x + s
            return if (f.blocked(nx, y)) x to y else nx to y
        }
        val lane = y / TankConst.cell
        val off = y - (lane * TankConst.cell + center)
        val need = kotlin.math.abs(off) - laneSlack
        if (need <= 0) return x to y
        val fitY = if (off > 0) y - need else y + need
        if (f.blocked(x + mx, fitY)) return x to y
        val s = minOf(assistStep, need)
        val ny = if (off > 0) y - s else y + s
        return if (f.blocked(x, ny)) x to y else x to ny
    }
}
