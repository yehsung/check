// 원본: Sources/CheckCore/HillTerrain.swift @ a1cb31d0(xplat/c-hilldrive — 맥 가지 feat/hill-drive-1206 4e4a0d89 를 cherry-pick)
package com.yehsung.aingcheck.core.rules.minigame.hill

/**
 * 아잉 언덕 드라이브 — 지형(마디 높이 H · 땅 높이 G · 어려움 D · 가장 가까운 점). 설계서 §3.5 · §3.8 그대로.
 *
 * 땅은 0.5 m 마디 높이를 잇는 꺾은선이다. 마디 높이는 씨앗만의 **순수 함수**라 들고 다니는 상태가 없다 — 같은 씨앗이면 어느 기기 ·
 * 어느 순서로 물어도 같은 값이다(골든 `hill/terrain`).
 *
 * INV-HillTerrain-d65abd36 이식: 표(옥타브 · D 꺾은선) 를 바꾸면 [hillTerrainVersion] 을 올리고 1:1 문(서버 판 행의 terrain_version)
 * 을 다시 맞춘다. 기기마다 다른 지형이 되면 하루 코스 순위와 1:1 유령이 말없이 갈린다 — 그래서 Kotlin 은 Swift 골든이 바뀌기 전에는
 * 이 표를 고치지 않는다.
 */
data class HillTerrain(
    /** 지형 씨앗(혼자 판 = 서울 날짜 yyyymmdd · 1:1 = 서버가 판 행에 굳힌 값). */
    val seed: ULong,
    /** 묘기 코스(12-18): 조각 여덟을 얹은 마디 높이. null 이면 맥 0.4.6 지형 그대로. */
    val stunt: HillStuntCourse? = null,
    /** 무너진 다리 널(조각 번호 × 1000 + 널 번호). 떨어진 차례대로 — 값이라 판 사본끼리 나눠 써도 된다. */
    val fallenPlanks: List<Int> = emptyList(),
) {
    fun withFallenPlanks(planks: List<Int>): HillTerrain = copy(fallenPlanks = planks)

    /** 조각을 얹기 전 맥 지형 마디 높이. */
    fun baseNodeHeight(i: Long): Long = height(atRaw = i * node)

    /** 땅에 닿은 원의 법선(땅 밖을 향한 단위 벡터, Q24) 과 파고든 깊이. */
    data class Contact(val nx: Long, val ny: Long, val depth: Long)

    // MARK: 마디 높이 H

    /** 마디 `i`(x = i · 0.5 m) 의 높이. */
    fun nodeHeight(i: Long): Long = stunt?.nodeHeight(i, this) ?: height(atRaw = i * node)

    /** 아무 x 의 '마디 식' 높이(옥타브 넷의 부드러운 보간 합). 땅은 마디 사이를 직선으로 잇는다 — 땅 높이는 [ground]. */
    fun height(atRaw: Long): Long {
        val x = atRaw
        // 시제품은 합을 먼저 구한 뒤 12 m 이하에서 0 을 돌려준다. 합은 다른 데 안 쓰이므로 먼저 돌려줘도 값이 같다(Swift 와 같은 차례).
        if (x <= flatEnd) return 0L
        var total = 0L
        for (o in 0 until octaveSpan.size) {
            val span = octaveSpan[o]
            val k = HillFixed.floorDiv(x, span)
            val t = HillFixed.fdivq(x - k * span, span)
            val c0 = control(o, k)
            val c1 = control(o, k + 1)
            total += c0 + HillFixed.fmul(c1 - c0, smooth(t))
        }
        if (x < rampEnd) {
            total = HillFixed.tdiv(total * (x - flatEnd), rampEnd - flatEnd)
        }
        return total
    }

    /** 옥타브 `octave` 의 조절점 `index` 높이 = 무작위[-1,1) × (최소 + (최대 − 최소) · D(index · L)). */
    fun control(octave: Int, index: Long): Long {
        val minAmp = octaveMinAmp[octave]
        val amp = minAmp + HillFixed.fmul(octaveMaxAmp[octave] - minAmp, difficulty(index * octaveSpan[octave]))
        return HillFixed.fmul(HillFixed.rndSigned(seed, octave, index), amp)
    }

    // MARK: 땅 높이 G

    /** x 의 땅 높이(마디 둘을 잇는 직선). */
    fun ground(x: Long): Long {
        val i = HillFixed.floorDiv(x, node)
        val y0 = nodeHeight(i)
        val y1 = nodeHeight(i + 1)
        return y0 + HillFixed.tdiv((y1 - y0) * (x - i * node), node)
    }

    /**
     * 카메라가 보는 앞 땅(12-18 #d_xIpOdmqn7Ikb): 묘기 코스 점프대 골 · 다리 칸은 밑 선 — 끝없는 골(−40 m)을 보고 화면이 어둠으로
     * 가라앉지 않게. 물리는 [ground] 그대로. JS `rules.cameraGround` · Swift `cameraGround(at:)` 와 같은 식(골든 지문에 카메라가 든다).
     */
    fun cameraGround(x: Long): Long {
        val n = HillFixed.floorDiv(x, node)
        val s = stunt
        if (s != null) {
            val z = s.zone(n)
            if (z != null && ((z.piece == HillStuntPiece.kicker && n >= z.lipN && n < z.landN) ||
                    (z.piece == HillStuntPiece.bridge && n >= z.anchorN && n <= z.anchorN + z.spanN))) {
                return s.lineAt(z, n)
            }
        }
        return ground(x)
    }

    // MARK: 가장 가까운 점

    /**
     * 중심 (cx, cy) · 반지름 r 인 원이 땅에 닿았으면 법선과 깊이, 아니면 null. 시제품 `closest` 그대로 —
     * 같은 거리면 **앞(왼쪽) 마디**가 이긴다(`<` 일 때만 바꾼다).
     */
    fun closest(cx: Long, cy: Long, radius: Long): Contact? {
        val r = radius
        val i = HillFixed.floorDiv(cx, node)
        val gy = ground(cx)
        if (cy <= gy) {
            // 중심이 땅 속: 그 x 의 선분 법선, 깊이 = r + 세로 차.
            val dx = node
            val dy = nodeHeight(i + 1) - nodeHeight(i)
            val segment = HillFixed.intRoot(dx * dx + dy * dy)
            return Contact(HillFixed.fdivq(-dy, segment), HillFixed.fdivq(dx, segment), r + (gy - cy))
        }
        var found = false
        var bestD2 = 0L
        var bestQx = 0L
        var bestQy = 0L
        val first = HillFixed.floorDiv(cx - r, node)
        val last = HillFixed.floorDiv(cx + r, node)
        var k = first
        while (k <= last) {
            val x0 = k * node
            val y0 = nodeHeight(k)
            val dx = node
            val dy = nodeHeight(k + 1) - y0
            val ex = cx - x0
            val ey = cy - y0
            val dd = HillFixed.fmul(dx, dx) + HillFixed.fmul(dy, dy)
            val t = minOf(HillFixed.one, maxOf(0L, HillFixed.fdivq(HillFixed.fmul(ex, dx) + HillFixed.fmul(ey, dy), dd)))
            val qx = cx - (x0 + HillFixed.fmul(dx, t))
            val qy = cy - (y0 + HillFixed.fmul(dy, t))
            val d2 = qx * qx + qy * qy
            if (!found || d2 < bestD2) {
                found = true
                bestD2 = d2
                bestQx = qx
                bestQy = qy
            }
            k += 1
        }
        if (bestD2 >= r * r) return null
        val dist = HillFixed.intRoot(bestD2)
        if (dist == 0L) return Contact(0L, HillFixed.one, r)
        return Contact(HillFixed.fdivq(bestQx, dist), HillFixed.fdivq(bestQy, dist), r - dist)
    }

    companion object {
        /** 지형 생성기 판 번호. 표 · 옥타브 · D 를 바꾸면 올린다(Swift 와 함께). */
        const val hillTerrainVersion: Int = 1

        /** 마디 간격 0.5 m. */
        const val node: Long = 8_388_608L
        /** 0 ~ 12 m 는 완전 평지. */
        const val flatEnd: Long = 201_326_592L
        /** 12 ~ 40 m 에서 서서히 솟는다. */
        const val rampEnd: Long = 671_088_640L

        /** 옥타브 넷: 간격 L · 최소 진폭 · 최대 진폭(원시 Q24). 160 m · 40 m · 13 m · 5 m. */
        val octaveSpan: List<Long> = listOf(2_684_354_560L, 671_088_640L, 218_103_808L, 83_886_080L)
        val octaveMinAmp: List<Long> = listOf(33_554_432L, 13_421_773L, 4_194_304L, 671_089L)
        val octaveMaxAmp: List<Long> = listOf(369_098_752L, 150_994_944L, 36_909_875L, 5_033_165L)

        /** 어려움 D(x) 꺾은선의 점(거리 x, D) — (0 m, 0) · (60 m, 0) · (200 m, 0.15) · (600 m, 0.45) · (1,500 m, 0.8) · (3,000 m, 1.0). */
        val difficultyX: List<Long> = listOf(0L, 1_006_632_960L, 3_355_443_200L, 10_066_329_600L, 25_165_824_000L, 50_331_648_000L)
        val difficultyD: List<Long> = listOf(0L, 0L, 2_516_582L, 7_549_747L, 13_421_773L, 16_777_216L)

        /** 꺾은선(넘으면 끝 값). 0 m 이하는 0. */
        fun difficulty(x: Long): Long {
            if (x <= difficultyX[0]) return difficultyD[0]
            for (i in 1 until difficultyX.size) {
                if (x <= difficultyX[i]) {
                    val x0 = difficultyX[i - 1]
                    val d0 = difficultyD[i - 1]
                    return d0 + HillFixed.tdiv((difficultyD[i] - d0) * (x - x0), difficultyX[i] - x0)
                }
            }
            return difficultyD[difficultyD.size - 1]
        }

        /** t²(3 − 2t), Q24. */
        fun smooth(t: Long): Long = HillFixed.fmul(HillFixed.fmul(t, t), 50_331_648L - 2L * t)
    }
}
