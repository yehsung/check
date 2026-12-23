// 원본: Sources/CheckCore/TankDuelRules.swift @ 759cff323 + 12-18 튕김 3 · 1초에 1발(games/tank-duel-3dev-1218)
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput

/*
 * 아잉 탱크 1:1 — 수치 · 판 행 규칙 · 입력 · 사건 · 결과 · 결투 지도 6장(12-18).
 * 대표 결정 #d_ykh6WskGW6Vy: "한 판에서 서로 쏘는 1:1로, 경쟁만 두기" — 먼저 5점 · 본 시간 90초 · 같으면 30초 연장(먼저 맞히면 이김)
 * · 연장도 0점이면 비김. 12-18 #d_QVMdmxxNberz: 탄은 세 번 튕기고 1초에 한 발. 정수만 — 세 기기가 같은 값을 낸다.
 */

/** 1:1 수치(혼자 판 '나'와 같은 몸 · 포탄). 바꾸면 1:1 지문이 갈린다. */
object TankDuelConst {
    const val players: Int = 2
    const val radius: Int = TankConst.meRadius
    const val speed: Int = TankConst.meSpeed
    const val diagonal: Int = TankConst.meDiagonal
    const val shellSpeed: Int = TankConst.meShellSpeed
    /** 포탄–탱크 맞음 거리(포탄 반쪽 150 + 탱크 360). */
    const val hitReach: Int = TankConst.shellHalf + TankConst.meRadius
    /** 발사 기억(틱). */
    const val fireBuffer: Int = 30
}

/** 판 행에 굳히는 규칙 값. 지문에 들어간다. */
data class TankDuelRules(
    val targetScore: Int = 5,
    val regulationTicks: Int = 90 * TankConst.ticksPerSecond,
    val overtimeTicks: Int = 30 * TankConst.ticksPerSecond,
    val startIntroTicks: Int = 3 * TankConst.ticksPerSecond,
    val pointTicks: Int = 45,
    val respawnTicks: Int = 45,
    val overtimeIntroTicks: Int = 90,
    val turretStep: Int = 6,
    val shellBounces: Int = 3,
    val fireCool: Int = 60,
    val maxShells: Int = 5,
) {
    /** 지문 순서 그대로. */
    val values: List<Int>
        get() = listOf(
            targetScore, regulationTicks, overtimeTicks, startIntroTicks, pointTicks, respawnTicks, overtimeIntroTicks, turretStep,
            shellBounces, fireCool, maxShells,
        )

    companion object {
        /** 대표가 고른 값(5점 · 90초 · 연장 30초 · 튕김 3 · 1초에 1발). */
        val standard = TankDuelRules()
    }
}

/** 한 사람 한 틱 입력. 정수 꼴은 혼자 판 `TankInput` 과 같은 비트(0~3 이동 · 4~11 겨눔 · 12 겨눔 유효 · 13 발사 · 14 지뢰). */
class TankDuelInput(move: Int = 0, aim: Int? = null, val fire: Boolean = false, val mine: Boolean = false) {
    val move: Int = move and 15
    val aim: Int? = aim?.let { ((it % 256) + 256) % 256 }

    val packed: Int get() = TankInput.make(move, aim, fire, mine)

    override fun equals(other: Any?): Boolean =
        other is TankDuelInput && other.move == move && other.aim == aim && other.fire == fire && other.mine == mine

    override fun hashCode(): Int = packed

    override fun toString(): String = "TankDuelInput(move=$move, aim=$aim, fire=$fire, mine=$mine)"

    companion object {
        val none = TankDuelInput()

        fun ofPacked(v: Int): TankDuelInput = TankDuelInput(
            move = v and 15,
            aim = if (v and TankInput.aimValid != 0) (v and 0xFF0) / 16 else null,
            fire = v and TankInput.fire != 0,
            mine = v and TankInput.mine != 0,
        )
    }
}

/** 단계. 원시값은 지문에 들어간다. */
enum class TankDuelPhase(val rawValue: Int) { intro(0), playing(1), point(2), finished(3) }

/** 멈춤의 종류(그림 글자). 원시값은 지문에 들어간다. */
enum class TankDuelIntro(val rawValue: Int) { start(0), respawn(1), overtime(2) }

/** 끝난 까닭. 원시값은 지문 · 최종 보고에 들어간다. */
enum class TankDuelEnd(val rawValue: Int) { target(1), time(2), golden(3), draw(4), resign(5) }

data class TankDuelResult(
    /** 이긴 자리. null = 비김. */
    val winner: Int?,
    val end: TankDuelEnd,
    val scores: List<Int>,
    /** 끝난 틱. */
    val tick: Int,
)

/** 마지막 맞음(점수 멈춤 동안 글자). */
data class TankDuelPoint(
    /** 점수를 얻은 자리. null = 같은 틱에 둘 다 맞음(점수 없음). */
    val scorer: Int?,
    val hit: List<Boolean>,
    val selfInflicted: List<Boolean>,
    /** 맞은 자리마다 '제 지뢰'였나. 지문 밖. */
    val selfMine: List<Boolean> = listOf(false, false),
)

/** 한 틱 사건 비트(소리 · 손떨림 · 글자). 지문 밖. Swift `TankDuelEvents` 와 같은 비트. */
object TankDuelEvents {
    const val fire0: Int = 1 shl 0
    const val fire1: Int = 1 shl 1
    const val fizzle: Int = 1 shl 2
    const val bounce: Int = 1 shl 3
    const val blockBroken: Int = 1 shl 4
    const val shellsCollide: Int = 1 shl 5
    const val mineArmed: Int = 1 shl 6
    const val mineBoom: Int = 1 shl 7
    const val shellFizzled: Int = 1 shl 8
    const val hit0: Int = 1 shl 9
    const val hit1: Int = 1 shl 10
    const val point: Int = 1 shl 11
    const val trade: Int = 1 shl 12
    const val roundStart: Int = 1 shl 13
    const val playStart: Int = 1 shl 14
    const val overtime: Int = 1 shl 15
    const val finished: Int = 1 shl 16

    fun fire(slot: Int): Int = if (slot == 0) fire0 else fire1
    fun hit(slot: Int): Int = if (slot == 0) hit0 else hit1
}

/** 결투 지도 한 장(13 × 11 · 180° 점대칭). `@` = 자리 0 의 시작 칸, 자리 1 은 그 점대칭 칸. */
data class TankDuelMap(val name: String, val rows: List<String>) {
    /** 칸 값 · 시작 칸 둘. 모르는 글자 · 크기 틀림 · '@' 가 하나가 아니면 null. */
    fun parse(): Pair<IntArray, IntArray>? {
        if (rows.size != TankConst.rows) return null
        val cells = IntArray(TankConst.cellCount)
        var start: Int? = null
        for ((y, row) in rows.withIndex()) {
            if (row.length != TankConst.cols) return null
            for ((x, ch) in row.withIndex()) {
                val c = y * TankConst.cols + x
                when (ch) {
                    '.' -> cells[c] = 0
                    'B' -> cells[c] = 1
                    'K' -> cells[c] = 2
                    'M' -> cells[c] = 3
                    'P' -> cells[c] = 4
                    '@' -> {
                        if (start != null) return null
                        start = c
                    }
                    else -> return null
                }
            }
        }
        val s = start ?: return null
        return cells to intArrayOf(s, TankConst.cellCount - 1 - s)
    }
}

/** 결투 지도 6장. 판 행의 씨앗이 고른다(두 기기 같은 장). 바꾸면 1:1 지문 · 골든이 갈린다. */
object TankDuelMaps {
    val all: List<TankDuelMap> = listOf(
        TankDuelMap(
            "마당",
            listOf(
                ".............",
                ".............",
                "..BB.....P...",
                "..B......P...",
                ".....KKK.....",
                "..P...M...P..",
                ".....KKK.....",
                "...P......B..",
                "...P.....BB..",
                ".@...........",
                ".............",
            ),
        ),
        TankDuelMap(
            "기둥",
            listOf(
                ".............",
                ".............",
                "..B...B...B..",
                ".............",
                "..P..B...P...",
                "......B......",
                "...P...B..P..",
                ".............",
                "..B...B...B..",
                ".@...........",
                ".............",
            ),
        ),
        TankDuelMap(
            "깨지는 벽",
            listOf(
                ".............",
                "......P......",
                "..KK..P...B..",
                "......P......",
                "..P.......P..",
                "PPP...M...PPP",
                "..P.......P..",
                "......P......",
                "..B...P..KK..",
                ".@....P......",
                ".............",
            ),
        ),
        TankDuelMap(
            "두 길",
            listOf(
                ".............",
                ".............",
                ".KKKK...KKKK.",
                ".............",
                ".....P.P.....",
                "...B..M..B...",
                ".....P.P.....",
                ".............",
                ".KKKK...KKKK.",
                ".@...........",
                ".............",
            ),
        ),
        TankDuelMap(
            "모서리 방",
            listOf(
                ".............",
                ".......B.....",
                ".......B.....",
                ".......BBB.P.",
                "....P........",
                "....P.M.P....",
                "........P....",
                ".P.BBB.......",
                ".....B.......",
                ".@...B.......",
                ".............",
            ),
        ),
        TankDuelMap(
            "십자",
            listOf(
                ".............",
                ".............",
                "......K......",
                "...P..K..P...",
                "......K......",
                ".KKK..M..KKK.",
                "......K......",
                "...P..K..P...",
                "......K......",
                ".@...........",
                ".............",
            ),
        ),
    )

    /** 씨앗 → 지도 번호(씨앗을 6으로 나눈 나머지 — 부호 없는 나눗셈). */
    fun index(seed: ULong): Int = (seed % all.size.toULong()).toInt()
}
