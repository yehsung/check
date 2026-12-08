// 원본: Sources/CheckCore/TankBarPieces.swift @ 7523339a(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 막대 벽(K) 칸마다 그릴 조각 · 방향(맥 · 아이폰 · 안드로이드가 같은 규칙). 골든 `tank/bars` 로 잠근다.
 *
 * 그림 두 장(12-08): bar_solid_end = 둥근 끝이 왼쪽(서쪽)인 막대 끝 한 칸 · bar_solid_mid = 양쪽이 잘린 면인 가운데 한 칸(가로).
 * 그늘(아래쪽 테가 조금 더 짙다)이 뒤집히면 이음매가 보여서 반대쪽 끝은 180° 돌리지 않고 거울로 뒤집는다.
 *   가로: 왼쪽 끝 = 그대로 · 오른쪽 끝 = 좌우 거울 · 가운데 = 그대로.
 *   세로: 그림을 시계 방향 90° 돌린다(둥근 끝이 위). 위쪽 끝 = 돌린 그대로 · 아래쪽 끝 = 돌린 뒤 상하 거울 · 가운데 = 돌린 그대로.
 * 이웃 K 가 없는 외톨이 칸은 한 칸 블록 그림(block_solid). 가로 · 세로 이웃이 함께 있는 칸은 가로로 본다(지금 20판에는 둘 다 없다).
 */

enum class TankBarShape(val raw: String) { single("single"), end("end"), mid("mid") }

data class TankBarPiece(
    val shape: TankBarShape,
    /** 세로 막대(그림을 시계 방향 90° 돌려 그린다). */
    val vertical: Boolean,
    /** 끝 조각만: 가로면 오른쪽 끝(좌우 거울), 세로면 아래쪽 끝(돌린 뒤 상하 거울). */
    val flip: Boolean,
    /** 왼쪽(가로) · 위쪽(세로) 이웃 K 와 이어진다. */
    val joinLow: Boolean,
    /** 오른쪽(가로) · 아래쪽(세로) 이웃 K 와 이어진다. */
    val joinHigh: Boolean,
) {
    /** 그림 자리(돌리기 · 거울 전, 가로 그림 기준)의 왼쪽 면이 이웃과 이어지는가 — 이음매를 덮으려 그쪽으로 조금 넓혀 그린다. */
    val joinsImageLeft: Boolean get() = if (flip) joinHigh else joinLow

    /** 그림 자리의 오른쪽 면이 이웃과 이어지는가. */
    val joinsImageRight: Boolean get() = if (flip) joinLow else joinHigh

    /** 골든 · 시험 글자: "single" · "end-h" · "end-h-flip" · "mid-v" 꼴. */
    val code: String
        get() = if (shape == TankBarShape.single) "single" else shape.raw + (if (vertical) "-v" else "-h") + (if (flip) "-flip" else "")
}

object TankBarRule {
    /** 이음매를 덮으려 이어지는 쪽으로 더 그리는 폭(화면 pt · dp). 가운데 그림은 고른 면이라 보이지 않는다. */
    const val seamOverlap: Double = 0.5

    fun piece(cells: List<Int>, at: Int): TankBarPiece? = piece(cells.size) { cells[it] }.invoke(at)

    fun piece(cells: IntArray, at: Int): TankBarPiece? = piece(cells.size) { cells[it] }.invoke(at)

    private fun piece(count: Int, value: (Int) -> Int): (Int) -> TankBarPiece? = { c ->
        if (c < 0 || c >= count || value(c) != 2) {
            null
        } else {
            val x = c % TankConst.cols
            val y = c / TankConst.cols
            fun isBar(dx: Int, dy: Int): Boolean {
                val nx = x + dx
                val ny = y + dy
                if (nx < 0 || nx >= TankConst.cols || ny < 0 || ny >= TankConst.rows) return false
                val n = ny * TankConst.cols + nx
                return n < count && value(n) == 2
            }
            val left = isBar(-1, 0)
            val right = isBar(1, 0)
            val up = isBar(0, -1)
            val down = isBar(0, 1)
            when {
                left || right -> make(left, right, vertical = false)
                up || down -> make(up, down, vertical = true)
                else -> TankBarPiece(TankBarShape.single, vertical = false, flip = false, joinLow = false, joinHigh = false)
            }
        }
    }

    private fun make(low: Boolean, high: Boolean, vertical: Boolean): TankBarPiece =
        if (low && high) {
            TankBarPiece(TankBarShape.mid, vertical, flip = false, joinLow = true, joinHigh = true)
        } else {
            // 한쪽만 이어짐 = 끝. 왼쪽(위쪽) 끝은 그림 그대로(둥근 끝이 바깥), 오른쪽(아래쪽) 끝은 거울.
            TankBarPiece(TankBarShape.end, vertical, flip = low, joinLow = low, joinHigh = high)
        }
}
