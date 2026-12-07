// 원본: Sources/CheckCore/TankMath.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 정수 산수(각도 표 · 방향 번호 · 난수 · 지문). 설계서 `.claude/minigames-1206/tank/SPEC-v0.1.md` §9.1 · §9.3 · §9.6 · §9.7.
 * 표 Q · T 는 설계 도우미 `tank_tools.py tables` 가 찍은 글자 그대로다 — 앱은 각도 함수를 부르지 않는다.
 *
 * Swift `Int`(64비트)와 같은 값을 내야 하므로:
 * · 나눗셈은 `/`(0 쪽 버림 — Swift · Kotlin 같음) 하나뿐. 음수에 shr 를 쓰지 않는다. 실수를 쓰지 않는다.
 * · 엔진 값은 Kotlin `Int` 로 둔다 — Swift 값이 ±2³¹ 안에 머문다(가장 큰 곱 = 판 대각선² ≈ 3억, Swift 시험이 잰다).
 *   넘을 수 있는 두 곳만 Long: 방향 번호의 `× 65536`(화면 좌표가 ±2²⁴ 까지 온다) · 점수의 묶음 틱.
 * · 감기 산술(ULong)은 난수 · 지문 두 곳에만.
 * · 이 패키지(minigame)는 밖에서 아무것도 들여오지 않는다(TetrisMinigameNoPowStructureTest 의 들여오기 자물쇠) — abs 도 여기 [iabs].
 */

/** 정수 절댓값(들여오기 없이). */
internal fun iabs(v: Int): Int = if (v < 0) -v else v

/** 256방향 각도 표와 방향 함수. 방향 번호 0 = 오른쪽, 64 = 아래, 128 = 왼쪽, 192 = 위(화면 y 아래로 → 시계 방향). */
object TankMath {
    /** `Q[r] = round(1024 · sin(r · π/128))`, r = 0…64(사분면 65칸). */
    val q: IntArray = intArrayOf(
        0, 25, 50, 75, 100, 125, 150, 175, 200, 224, 249, 273, 297, 321, 345, 369,
        392, 415, 438, 460, 483, 505, 526, 548, 569, 590, 610, 630, 650, 669, 688, 706,
        724, 742, 759, 775, 792, 807, 822, 837, 851, 865, 878, 891, 903, 915, 926, 936,
        946, 955, 964, 972, 980, 987, 993, 999, 1004, 1009, 1013, 1016, 1019, 1021, 1023, 1024, 1024,
    )

    /** `T[j] = round(65536 · tan((j + 0.5) · π/128))`, j = 0…31(반 걸음 경계의 기울기). */
    val t: IntArray = intArrayOf(
        804, 2414, 4026, 5644, 7268, 8901, 10545, 12202, 13874, 15564, 17273, 19005,
        20762, 22546, 24360, 26208, 28093, 30018, 31986, 34002, 36071, 38196, 40382,
        42636, 44963, 47369, 49863, 52451, 55144, 57950, 60880, 63947,
    )

    /** 방향 번호 → 단위 벡터 × 1024 의 x. 번호는 먼저 0…255 로 맞춘다. */
    fun dirX(k: Int): Int {
        val n = ((k % 256) + 256) % 256
        val r = n % 64
        return when (n / 64) {
            0 -> q[64 - r]
            1 -> -q[r]
            2 -> -q[64 - r]
            else -> q[r]
        }
    }

    /** 방향 번호 → 단위 벡터 × 1024 의 y. */
    fun dirY(k: Int): Int {
        val n = ((k % 256) + 256) % 256
        val r = n % 64
        return when (n / 64) {
            0 -> q[r]
            1 -> q[64 - r]
            2 -> -q[r]
            else -> -q[64 - r]
        }
    }

    /** 벡터 → 가장 가까운 방향 번호(정수만). 0 벡터면 [previous]. */
    fun index(dx: Int, dy: Int, previous: Int): Int {
        if (dx == 0 && dy == 0) return previous
        val ax = iabs(dx)
        val ay = iabs(dy)
        val kq = if (ax >= ay) count(ax, ay) else 64 - count(ay, ax)
        if (dx >= 0 && dy >= 0) return kq % 256
        if (dx < 0 && dy >= 0) return 128 - kq
        if (dx < 0 && dy < 0) return 128 + kq
        return (256 - kq) % 256
    }

    /** `#{ j : b·65536 > a·T[j] }` (a ≥ b ≥ 0). 곱은 Long — 화면 좌표(±2²⁴)에서 Int 를 넘는다(Swift 는 64비트 Int). */
    private fun count(a: Int, b: Int): Int {
        var n = 0
        val lhs = b.toLong() * 65_536L
        for (j in 0 until 32) if (lhs > a.toLong() * t[j]) n += 1
        return n
    }

    /** 짧은 쪽 차이(−128…127): `((원함 − 지금 + 384) % 256) − 128`. 두 값은 0…255. */
    fun diff(want: Int, current: Int): Int = ((want - current + 384) % 256) - 128
}

/** SplitMix64(`MiniGameRandom` 과 같은 식). 상태는 지문에 들어간다. */
class TankRandom(var state: ULong) {
    /** 판 시도마다 새 상태: `runSeed + 판 · φ64 + 시도 · 0xD1B5…`(감기). */
    constructor(runSeed: ULong, stage: Int, attempt: Int) :
        this(runSeed + stage.toULong() * 0x9E3779B97F4A7C15uL + attempt.toULong() * 0xD1B54A32D192ED03uL)

    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    /** `난수(n)` = 위 31비트를 n 으로 나눈 나머지(n ≥ 1). */
    fun roll(n: Int): Int = ((next() shr 33) % n.toULong()).toInt()

    fun copy(): TankRandom = TankRandom(state)

    override fun equals(other: Any?): Boolean = other is TankRandom && other.state == state
    override fun hashCode(): Int = state.hashCode()
}

/** FNV-1a 64 — 정수를 8바이트 리틀엔디언으로 먹인다(음수는 2의 보수 비트 그대로). */
class TankFNV {
    var value: ULong = OFFSET
        private set

    fun add(v: Int) = add(v.toLong().toULong())

    fun add(v: Long) = add(v.toULong())

    fun add(v: ULong) {
        var u = v
        repeat(8) {
            value = value xor (u and 0xFFuL)
            value *= PRIME
            u = u shr 8
        }
    }

    companion object {
        const val OFFSET: ULong = 0xcbf29ce484222325uL
        const val PRIME: ULong = 0x00000100000001b3uL
    }
}
