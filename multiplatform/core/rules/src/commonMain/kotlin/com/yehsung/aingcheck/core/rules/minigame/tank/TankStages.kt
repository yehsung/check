// 원본: Sources/CheckCore/TankStages.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 20판 지도(글자 상수 · 맥 · 폰 · 안드로이드가 같은 글자). 설계서 SPEC-v0.1 §5 + v0.2 §1(이름 바꾸기).
 * 지도는 골든 `tank/stages.json` 으로 잠근다 — 글자 하나를 바꾸면 골든이 갈린다.
 *
 * 지도 글자: `.` 바닥 · `B` 안 깨지는 블록 · `K` 안 깨지는 막대 · `M` 안 깨지는 블록(B 와 같은 그림) · `P` 깨지는 블록 · `@` 내 시작 칸 ·
 *   `s` 큰 탱크 부하가 나오는 자리(바닥) · `z` 멈춤 · `c` 끈끈이 · `r` 돌진 · `w` 순찰 · `n` 블록 · `u` 방패 · `h` 호출 · `f` 세 갈래 · `X` 큰 탱크.
 * 칸 번호 = y · 13 + x(위 → 아래, 왼 → 오른). 칸 값 = 바닥 0 · B 1 · K 2 · M 3 · 깨지는 블록 4 · 놓는 중 5.
 */

/** 판 하나의 정의. 판 번호가 큰 탱크 체력(10번째 3 · 20번째 5)과 둘째 모습(20번째)을 정한다 — 장면 시험은 따로 줄 수 있다. */
class TankStageDef(
    val number: Int,
    /** 판 시작 화면의 할 일 한 줄. */
    val line: String,
    /** 13글자 × 11줄. */
    val rows: List<String>,
    bossHP: Int? = null,
    bossPhase2: Boolean? = null,
) {
    val bossHP: Int = bossHP ?: if (number == 20) 5 else 3

    /** 체력 2 이하에서 둘째 모습(포탄 94 · 480틱마다 부하). */
    val bossPhase2: Boolean = bossPhase2 ?: (number == 20)

    /** 지도를 칸 값 · 내 시작 칸 · 적(종류, 칸) · 부하 자리로 푼다. 모르는 글자 · 크기 틀림이면 null. */
    fun parse(): TankStageLayout? {
        if (rows.size != TankConst.rows) return null
        val cells = IntArray(TankConst.cellCount)
        var me = -1
        val enemies = mutableListOf<TankStageEnemy>()
        val spawns = mutableListOf<Int>()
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
                        if (me >= 0) return null
                        me = c
                    }
                    's' -> spawns += c
                    else -> {
                        val kind = TankKind.fromLetter(ch) ?: return null
                        enemies += TankStageEnemy(kind, c)
                    }
                }
            }
        }
        if (me < 0) return null
        return TankStageLayout(cells.toList(), me, enemies, spawns)
    }

    override fun equals(other: Any?): Boolean = other is TankStageDef && other.number == number && other.line == line &&
        other.rows == rows && other.bossHP == bossHP && other.bossPhase2 == bossPhase2

    override fun hashCode(): Int = (number * 31 + rows.hashCode()) * 31 + bossHP
}

/** 지도 위 적 하나(종류, 칸). */
data class TankStageEnemy(val kind: TankKind, val cell: Int)

/** 풀어 놓은 지도. */
data class TankStageLayout(
    val cells: List<Int>,
    val me: Int,
    val enemies: List<TankStageEnemy>,
    val spawns: List<Int>,
)

/** 20판 표(설계서 §5.1 의 적 구성 · v0.2 이름의 할 일 한 줄). */
object TankStages {
    const val count: Int = 20

    /** 이어하기 자리(묶음 첫 판). 처음부터 = 1. */
    val checkpoints: List<Int> = listOf(1, 6, 11, 16)

    fun stage(number: Int): TankStageDef {
        require(number in 1..count) { "판 번호는 1~20" }
        return all[number - 1]
    }

    /** 판 번호가 든 이어하기 자리(1 · 6 · 11 · 16). */
    fun checkpoint(containing: Int): Int = ((maxOf(1, minOf(containing, count)) - 1) / 5) * 5 + 1

    val all: List<TankStageDef> = listOf(
        TankStageDef(
            1, "자는 탱크 둘 깨우기",
            listOf(
                ".............",
                ".........PPP.",
                "...BB....P.z.",
                "...B.....P...",
                ".............",
                "......M......",
                ".............",
                "...KKK.......",
                "..........z..",
                ".@...........",
                ".............",
            ),
        ),
        TankStageDef(
            2, "끈끈이 바닥 조심",
            listOf(
                ".............",
                ".z...........",
                ".....KKKK....",
                ".............",
                "..B.......B..",
                "..B...c...B..",
                "..B.......B..",
                ".............",
                "....KKKK.....",
                "...........@.",
                ".............",
            ),
        ),
        TankStageDef(
            3, "돌진 탱크가 달려와요",
            listOf(
                "z............",
                ".BBB..P..BBB.",
                ".............",
                ".K.r.....r.K.",
                ".K.........K.",
                ".K..MM.MM..K.",
                ".............",
                ".BBB..P..BBB.",
                ".............",
                "......@......",
                ".............",
            ),
        ),
        TankStageDef(
            4, "블록 벽이 자라요",
            listOf(
                ".............",
                ".w.........w.",
                "...PP...PP...",
                "...P..B..P...",
                "......B......",
                ".MM...n...MM.",
                "......B......",
                "...P..B..P...",
                "...PP...PP...",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            5, "방패는 옆에서",
            listOf(
                ".............",
                ".....z.......",
                ".BB.......BB.",
                ".B..PPPPP..B.",
                "......u......",
                "..K.......K..",
                "..K...M...K..",
                "..K.......K..",
                ".w...........",
                ".............",
                "...........@.",
            ),
        ),
        TankStageDef(
            6, "호출 탱크가 불러 모아요",
            listOf(
                ".............",
                ".w....h....w.",
                ".............",
                "..KKK...KKK..",
                ".............",
                ".....B.B.....",
                ".B.........B.",
                ".B..P...P..B.",
                ".............",
                "......@......",
                ".............",
            ),
        ),
        TankStageDef(
            7, "포탄이 세 갈래로",
            listOf(
                ".............",
                "..z........f.",
                ".............",
                ".BB..KKK..BB.",
                ".............",
                "...P..c..P...",
                "...P.....P...",
                "...P.....P...",
                ".............",
                ".M.........M.",
                "......@......",
            ),
        ),
        TankStageDef(
            8, "바닥 조심, 길목 조심",
            listOf(
                ".............",
                ".c.........n.",
                ".............",
                ".KK..BBB..KK.",
                ".............",
                "r............",
                ".............",
                "..B..P.P..B..",
                "..B.......B..",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            9, "방패 뒤 세 갈래",
            listOf(
                "......f......",
                ".....BBB.....",
                "......u......",
                ".............",
                ".w..K...K..w.",
                "....K...K....",
                ".............",
                "..PP.....PP..",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            10, "큰 탱크 등장",
            listOf(
                ".............",
                "..z.......z..",
                ".............",
                "...KK...KK...",
                ".............",
                "......X......",
                ".............",
                ".B..PP.PP..B.",
                ".B.........B.",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            11, "다 같이 모여요",
            listOf(
                ".............",
                ".w...........",
                "...BB...BB...",
                ".....h.......",
                "...........w.",
                "..KKK...KKK..",
                ".............",
                "....P...P....",
                ".c...........",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            12, "돌진 탱크 셋",
            listOf(
                ".............",
                ".....f.......",
                ".BBB.....BBB.",
                ".............",
                ".r.........r.",
                ".....r.......",
                ".KK.......KK.",
                "....M...M....",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            13, "방패 둘",
            listOf(
                "......z......",
                "..u.......u..",
                ".............",
                "..PPP...PPP..",
                ".............",
                "......n......",
                ".B.........B.",
                ".B...KKK...B.",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            14, "모이는 곳을 노려요",
            listOf(
                "z...........z",
                ".............",
                "...BBB.BBB...",
                "......h......",
                ".............",
                "..u.......w..",
                ".............",
                "..KK.....KK..",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            15, "세 갈래 둘, 돌진 둘",
            listOf(
                ".............",
                ".f.........f.",
                ".............",
                "..BB.....BB..",
                ".....r.r.....",
                ".............",
                ".KKK.....KKK.",
                ".............",
                "....P...P....",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            16, "블록 미로",
            listOf(
                ".............",
                ".c.........c.",
                ".............",
                ".PP.P...P.PP.",
                ".....n.n.....",
                ".PP.......PP.",
                "...P.P.P.P...",
                ".............",
                "..B.......B..",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            17, "긴 호출",
            listOf(
                ".............",
                ".w....h....w.",
                ".............",
                "..BB.....BB..",
                ".....KKK.....",
                ".w.........u.",
                ".............",
                "...P.....P...",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            18, "정신없는 판",
            listOf(
                ".............",
                "..f.......c..",
                ".............",
                ".BB...u...BB.",
                ".............",
                "r...........r",
                ".............",
                "...KK...KK...",
                ".............",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            19, "마지막 고비",
            listOf(
                ".............",
                ".f....h....u.",
                ".............",
                "..KKK...KKK..",
                ".............",
                "r.....n......",
                ".............",
                "..B.......B..",
                "..B..P.P..B..",
                ".............",
                "......@......",
            ),
        ),
        TankStageDef(
            20, "큰 탱크, 마지막",
            listOf(
                ".............",
                "..s.......s..",
                ".............",
                "...B.....B...",
                "......X......",
                "...B.....B...",
                ".............",
                ".....KKK.....",
                ".............",
                ".............",
                "......@......",
            ),
        ),
    )
}
