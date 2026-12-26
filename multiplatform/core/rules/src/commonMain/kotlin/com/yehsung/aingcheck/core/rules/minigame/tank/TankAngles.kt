// 원본: Sources/CheckCore/TankScreen.swift 의 각도 셈(angleOfAim · axisAngle · angle) — Android
//
// 탱크 그림이 쓰는 각도(라디안). 혼자 판 화면과 1:1 판 그림이 같이 쓴다 — 엔진은 쓰지 않는다(엔진은 정수 표 [TankMath]).
package com.yehsung.aingcheck.core.rules.minigame.tank

object TankAngles {
    private const val PI_VALUE: Double = 3.141592653589793

    /** 방향 번호(0~255, 0 = 오른쪽 · 64 = 아래) → 라디안. */
    fun ofAim(k: Int): Double = (((k % 256) + 256) % 256).toDouble() * PI_VALUE / 128

    /** 방향 번호 → 가장 가까운 축(0 · π/2 · π · 3π/2). 45° 경계(32 · 96 …)는 시계 방향 쪽 축으로 간다. */
    fun axis(k: Int): Double {
        val quarter = ((((k + 32) % 256) + 256) % 256) / 64
        return quarter.toDouble() * PI_VALUE / 2
    }

    /** 이동 → 라디안(8방향으로 자른다 — 벽에 비벼 미끄러질 때 차체가 떨지 않게). */
    fun of(dx: Int, dy: Int): Double {
        val ax = iabs(dx)
        val ay = iabs(dy)
        // 한 축이 다른 축의 절반도 안 되면 그 축은 0 — 벽 모서리 비켜 가기(한 틱 20u)가 대각선으로 읽히지 않게.
        val sx = if (ax * 2 >= ay && dx != 0) (if (dx > 0) 1 else -1) else 0
        val sy = if (ay * 2 >= ax && dy != 0) (if (dy > 0) 1 else -1) else 0
        return unitAtan2(sy, sx)
    }

    /** `atan2(sy, sx)`(sx · sy ∈ {−1, 0, 1}) — libm 이 내는 값 그대로의 아홉 칸 표. */
    private fun unitAtan2(sy: Int, sx: Int): Double = when (sy) {
        0 -> if (sx < 0) 3.141592653589793 else 0.0
        1 -> when (sx) {
            1 -> 0.7853981633974483
            0 -> 1.5707963267948966
            else -> 2.356194490192345
        }
        else -> when (sx) {
            1 -> -0.7853981633974483
            0 -> -1.5707963267948966
            else -> -2.356194490192345
        }
    }
}
