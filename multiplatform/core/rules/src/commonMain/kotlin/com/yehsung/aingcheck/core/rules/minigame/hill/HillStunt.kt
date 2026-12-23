package com.yehsung.aingcheck.core.rules.minigame.hill

// 언덕 드라이브 '묘기 코스'(12-18 · 대표 #d_xA83yPac0J5G 메모 → #d_PZX2vbgQZGea "이 방향으로 세 기기에 넓히기").
// 맥 CheckCore `HillStunt.swift`(JS 시험판 hill-rider-1218.js 옮김)와 곱셈 순서 · 괄호 · 내림까지 같다.
// 골든 `contract/hill-stunt/hill-stunt.json`(코스 다섯 · 마디 높이 지문 · 로봇 대본 65판 지문)으로 비트 대조한다.
//
// 조각 여덟: 낭떠러지 · 웅덩이 · 둔덕 + 점프대(끝없는 골짜기 건너기) · 무너지는 다리 · 울퉁불퉁 둔덕 줄 · U자 골 · 고리.
// 가속 판은 점프대 · 고리 앞에 붙는다. 공중에서 한 바퀴 돌고 바로 내리면 커피 +20% · 속도 +1.5 m/s.

/** 조각 종류(골든 `types` 차례 그대로). */
enum class HillStuntPiece(val rawValue: Int) { drop(0), pit(1), hump(2), kicker(3), bridge(4), rollers(5), valley(6), loop(7) }

/** 넘어진 · 빠진 까닭(골든 `causes` 차례 그대로). null 은 머리 닿음. */
enum class HillStuntCause(val rawValue: Int) { landing(0), short(1), hard(2), pit(3), gap(4), loop(5) }

/** 조각 하나(마디 단위 — 마디 = 0.5 m). 시작 F · 모양 끝 E · 꼬리 끝 T. 쓰지 않는 칸은 0(가속 판은 −1). */
data class HillStuntZone(
    val piece: HillStuntPiece,
    val index: Int,
    val startN: Int,
    val shapeEndN: Int = startN,
    val endN: Int = startN,
    val growth: Int = 0,
    val lineY0: Long = 0L,
    val lineY1: Long = 0L,
    val edgeN: Int = 0,
    val bottomN: Int = 0,
    val height: Long = 0L,
    val riseN: Int = 0,
    val lengthN: Int = 0,
    val count: Int = 0,
    val lipN: Int = 0,
    val widthN: Int = 0,
    val kick: Long = 0L,
    val landDrop: Long = 0L,
    val rampN: Int = 0,
    val landN: Int = 0,
    val gapN: Int = 0,
    val boostFrom: Int = -1,
    val boostTo: Int = -1,
    val anchorN: Int = 0,
    val spanN: Int = 0,
    val planks: Int = 0,
    val valleyN: Int = 0,
    val enterN: Int = 0,
    val floorN: Int = 0,
    val exitN: Int = 0,
    val depth: Long = 0L,
    val lipHeight: Long = 0L,
    val entryN: Int = 0,
) {
    val hasBoost: Boolean get() = boostFrom >= 0

    companion object {
        /** 출발에서 잰 미터(그리기 · 글용). 마디 → m: (n − 8) / 2. */
        fun meters(ofNode: Int): Int = HillStunt.floorDivInt(ofNode - HillStunt.X0N, 2)
    }
}

/** 고리 안을 도는 중(물리 대신 원을 따라 옮긴다). */
data class HillStuntLoop(val zone: Int, val cx0: Long, val cy0: Long, val phi: Long, val vel: Long)

/** 다리 널을 처음 밟은 때. */
data class HillStuntTouch(val key: Int, val tick: Int)

/** 한 판의 묘기 몫 상태(맥 0.4.6 지문 밖). 칸은 모두 값 — `copy()` 가 곧 깊은 사본이다. */
data class HillStuntState(
    var airTicks: Int = 0,
    var airRot: Long = 0L,
    var preA: Long = 0L,
    var preVx: Long = 0L,
    var preVy: Long = 0L,
    var landed: Boolean = false,
    var landAirTicks: Int = 0,
    var pitFall: Boolean = false,
    var pitHazard: Int? = null,
    var pitStill: Int = 0,
    var bridgeReset: Int? = null,
    var loopReleaseTick: Int? = null,
    var loopReleaseZone: Int = -1,
    var loop: HillStuntLoop? = null,
    var loopDone: Int? = null,
    var loopBounceTick: Int? = null,
    var boostTick: Int? = null,
    var kickW: Long? = null,
    var kickZone: Int? = null,
    var preCx: Long? = null,
    var touched: List<HillStuntTouch> = emptyList(),
    var crashCause: HillStuntCause? = null,
) {
    /** 골든 지문 덧칸(JS `stuntFields` 와 같은 차례). */
    fun fingerprintFields(fallenCount: Int): List<Long> = listOf(
        airTicks.toLong(), airRot, pitStill.toLong(), if (loop == null) 0L else 1L, loop?.phi ?: 0L, loop?.vel ?: 0L,
        (loopDone ?: -1).toLong(), (loopReleaseTick ?: -1).toLong(), fallenCount.toLong(), touched.size.toLong(),
        (crashCause?.rawValue ?: -1).toLong(),
    )
}

object HillStunt {
    private val NODE = HillTerrain.node
    const val X0N = 8
    private const val TAN35 = 11_747_533L
    private const val COS45 = 11_863_283L
    private const val HARD = 1_258_291L
    private const val MIN_AIR = 24
    private const val PIT_STILL_TICKS = 120
    private val PIT_DEPTH = cm(400)
    private const val PIT_KICK_CM = 90L
    private const val PIT_LAND_CM = 120L
    /** 골짜기 · 다리 밑: −40 m(끝없는 낭떠러지). */
    val DEEP = cm(4_000)
    internal val FALL_BELOW = cm(300)
    /** 다리 널: 처음 밟고 0.35초 뒤 떨어진다. */
    const val PLANK_DELAY = 42
    private const val BOOST_ACC = 10_486L
    private const val BOOST_CAP = 2_516_582L
    /** 고리 반지름 3.6 m(바퀴가 닿는 안쪽 면). */
    val LOOP_R = cm(360)
    private const val BODY_LIFT = 18_790_482L
    internal val LOOP_RC = LOOP_R - BODY_LIFT
    internal val LOOP_RW = LOOP_R - HillCar.wheelRadius
    private const val LOOP_GAS = 4_000L
    private const val LOOP_MIN_PERMILLE = 900L
    const val FLIP_COFFEE = 720
    private const val FLIP_SPEED = 3_146L
    /** 공중 돌기 7 rad/s · 가속 25.7 rad/s². */
    const val AIR_TILT_ACCEL = 25_600L
    const val AIR_TILT_MAX = 978_671L
    const val COURSE_END_N = X0N + 2 * 10_000
    private const val RAD2TURN = 2_670_177L
    private const val G = HillCar.gravityPerStep
    private const val SALT_FIRST = 0x5210uL
    private const val SALT_GAP = 0x5220uL
    private const val SALT_KIND = 0x5230uL
    private const val SALT_SIZE = 0x5240uL
    private const val SALT_SIZE2 = 0x5250uL
    private const val RAMP0_M = 700
    private const val RAMP1_M = 2_200
    private const val IN_N = 60
    private const val SHIFT_N = 20
    /** 조각마다 놓일 수 있는 비탈(천분율) — 조각 안 · 조각 앞 60 마디. [HillStuntPiece] 차례. */
    private val FIT = listOf(-50 to 40, -150 to 30, -120 to 100, -100 to 30, -80 to 40, -100 to 80, -80 to 60, -60 to 40)
    private val FIT_IN = listOf(-80 to 1_000, -1_000 to 60, -1_000 to 1_000, -1_000 to 60, -1_000 to 80, -1_000 to 1_000,
        -1_000 to 1_000, -1_000 to 60)

    fun cm(v: Long): Long = v * HillFixed.one / 100L
    fun cm(v: Int): Long = cm(v.toLong())
    fun floorDivInt(a: Int, b: Int): Int {
        val q = a / b
        return if (a % b != 0 && ((a < 0) != (b < 0))) q - 1 else q
    }
    private fun ceilDivInt(a: Int, b: Int): Int = -floorDivInt(-a, b)
    private fun u16(seed: ULong, salt: ULong, k: Int): Int = (HillFixed.stuntMix(seed, salt, k) shr 48).toInt()
    private fun byU(a: Int, b: Int, u: Int): Int = a + floorDivInt((b - a) * u, 65_536)
    private fun byG(a: Int, b: Int, g: Int): Int = a + floorDivInt((b - a) * g, 1_000)

    /** 조각 크기(JS `sizeFor` · `INTRO` 칸). */
    private data class Size(
        val hcm: Int = 0, val ln: Int = 0, val kcm: Int = 0, val gn: Int = 0, val ldcm: Int = 0, val boost: Boolean = false,
        val bn: Int = 0, val c: Int = 0, val l: Int = 0, val dcm: Int = 0, val kkcm: Int = 0, val gentle: Boolean = false,
        val wn: Int = 0, val kickCm: Long = PIT_KICK_CM, val landCm: Long = PIT_LAND_CM,
    )

    /** 익히기 여덟(차례 · 크기 고정). */
    private val INTRO: List<Pair<HillStuntPiece, Size>> = listOf(
        HillStuntPiece.hump to Size(hcm = 150, ln = 44),
        HillStuntPiece.kicker to Size(kcm = 70, gn = 6, ldcm = 40, boost = false),
        HillStuntPiece.rollers to Size(hcm = 60, c = 3, l = 16),
        HillStuntPiece.drop to Size(hcm = 300),
        HillStuntPiece.bridge to Size(bn = 8),
        HillStuntPiece.valley to Size(dcm = 300, kkcm = 0, gentle = true),
        HillStuntPiece.pit to Size(wn = 5, kickCm = 40L, landCm = 150L),
        HillStuntPiece.loop to Size(),
    )
    val introCount: Int get() = INTRO.size

    private fun gOf(n: Int): Int =
        maxOf(0, minOf(1_000, floorDivInt((floorDivInt(n - X0N, 2) - RAMP0_M) * 1_000, RAMP1_M - RAMP0_M)))

    private fun sizeFor(piece: HillStuntPiece, g: Int, u: Int, u2: Int): Size = when (piece) {
        HillStuntPiece.drop -> Size(hcm = byG(400, 650, g) + byU(0, 80, u))
        HillStuntPiece.pit -> Size(wn = byG(6, 9, g) + byU(0, 2, u))
        HillStuntPiece.hump -> Size(hcm = byG(150, 220, g) + byU(0, 30, u), ln = byU(32, 39, u2))
        HillStuntPiece.kicker -> Size(kcm = byG(120, 170, g) + byU(0, 20, u), gn = byG(8, 16, g) + byU(0, 3, u2),
            ldcm = byG(60, 110, g), boost = g < 500 || (u2 and 1) == 1)
        HillStuntPiece.bridge -> Size(bn = 2 * (byG(5, 9, g) + byU(0, 2, u)))
        HillStuntPiece.rollers -> Size(hcm = byG(70, 95, g) + byU(0, 10, u), c = byU(3, 6, u2), l = 16)
        HillStuntPiece.valley -> Size(dcm = byG(400, 550, g) + byU(0, 50, u), kkcm = byG(50, 90, g))
        HillStuntPiece.loop -> Size()
    }

    private fun build(piece: HillStuntPiece, f: Int, k: Int, s: Size): HillStuntZone = when (piece) {
        HillStuntPiece.drop -> {
            val h = cm(s.hcm)
            val eN = f + 28
            val bN = eN + 3 + ((2L * h + TAN35 - 1L) / TAN35).toInt()
            HillStuntZone(piece, k, f, shapeEndN = bN + 28, endN = bN + 28 + 68, edgeN = eN, bottomN = bN, height = h)
        }
        HillStuntPiece.pit -> {
            val pN = f + 32
            val e = pN + s.wn + 20
            HillStuntZone(piece, k, f, shapeEndN = e, endN = e + 32, lipN = pN, widthN = s.wn, kick = cm(s.kickCm), landDrop = cm(s.landCm))
        }
        HillStuntPiece.hump -> {
            val sN = f + 20
            HillStuntZone(piece, k, f, shapeEndN = sN + s.ln, endN = sN + s.ln + 32, riseN = sN, lengthN = s.ln, height = cm(s.hcm))
        }
        HillStuntPiece.kicker -> {
            val rN = f + 20
            val pN = rN + 16
            val lN = pN + s.gn + 1
            val e = lN + 24
            HillStuntZone(piece, k, f, shapeEndN = e, endN = e + 16, rampN = rN, lipN = pN, landN = lN, gapN = s.gn,
                kick = cm(s.kcm), landDrop = cm(s.ldcm), boostFrom = if (s.boost) f + 2 else -1, boostTo = if (s.boost) f + 12 else -1)
        }
        HillStuntPiece.bridge -> {
            val aN = f + 24
            val e = aN + s.bn + 1 + 8
            HillStuntZone(piece, k, f, shapeEndN = e, endN = e + 8, anchorN = aN, spanN = s.bn, planks = s.bn / 2)
        }
        HillStuntPiece.rollers -> {
            val sN = f + 16
            val e = sN + s.c * s.l
            HillStuntZone(piece, k, f, shapeEndN = e, endN = e + 16, riseN = sN, count = s.c, lengthN = s.l, height = cm(s.hcm))
        }
        HillStuntPiece.valley -> {
            val le = ceilDivInt(s.dcm * (if (s.gentle) 84 else 36), 1_000)
            val lx = ceilDivInt(s.dcm * 84, 1_000)
            val vN = f + 16
            val e = vN + le + 6 + lx + 10
            HillStuntZone(piece, k, f, shapeEndN = e, endN = e + 16, valleyN = vN, enterN = le, floorN = 6, exitN = lx,
                depth = cm(s.dcm), lipHeight = cm(s.kkcm))
        }
        HillStuntPiece.loop -> {
            val eN = f + 36
            HillStuntZone(piece, k, f, shapeEndN = eN + 24, endN = eN + 24 + 40, entryN = eN, boostFrom = f + 8, boostTo = f + 18)
        }
    }

    private fun slopeBetween(base: HillTerrain, a: Int, b: Int): Int =
        ((base.baseNodeHeight(b.toLong()) - base.baseNodeHeight(a.toLong())) * 1_000L / ((b - a).toLong() * NODE)).toInt()

    private fun fits(base: HillTerrain, z: HillStuntZone): Boolean {
        val sp = slopeBetween(base, z.startN, z.endN)
        val si = slopeBetween(base, z.startN - IN_N, z.startN)
        val f = FIT[z.piece.rawValue]
        val fi = FIT_IN[z.piece.rawValue]
        return sp >= f.first && sp <= f.second && si >= fi.first && si <= fi.second
    }

    /** 조각 놓기(JS `placeHazards`). */
    internal fun place(seed: ULong): List<HillStuntZone> {
        val base = HillTerrain(seed)
        val out = ArrayList<HillStuntZone>()
        var f = X0N + 2 * byU(60, 70, u16(seed, SALT_FIRST, 0))
        var prev: HillStuntPiece? = null
        var k = 0
        while (true) {
            val order: List<HillStuntPiece> = if (k < INTRO.size) {
                listOf(INTRO[k].first)
            } else {
                val pool = HillStuntPiece.entries.filter { it != prev }
                val s = u16(seed, SALT_KIND, k) % pool.size
                pool.subList(s, pool.size) + pool.subList(0, s)
            }
            val u = u16(seed, SALT_SIZE, k)
            val u2 = u16(seed, SALT_SIZE2, k)
            var found: HillStuntZone? = null
            var g = 0
            var f2 = f
            while (f2 + 400 <= COURSE_END_N && found == null) {
                g = if (k < INTRO.size) 0 else gOf(f2)
                for (piece in order) {
                    val c = build(piece, f2, k, if (k < INTRO.size) INTRO[k].second else sizeFor(piece, g, u, u2))
                    if (k < INTRO.size && f2 - f > 400) {
                        found = c
                        break
                    }
                    if (fits(base, c)) {
                        found = c
                        break
                    }
                }
                f2 += SHIFT_N
            }
            val z0 = found ?: break
            if (z0.endN > COURSE_END_N) break
            val z = z0.copy(growth = g)
            out.add(z)
            prev = z.piece
            val ug = u16(seed, SALT_GAP, k)
            val gapM = if (k + 1 < INTRO.size) {
                byU(30, 40, ug)
            } else {
                val g2 = gOf(z.endN)
                byG(48, 28, g2) + byU(0, byG(24, 16, g2), ug)
            }
            f = z.endN + 2 * gapM
            k += 1
        }
        return out
    }

    // MARK: 모양

    private fun bell(h: Long, n: Long, l: Long): Long =
        if (n <= 0L || n >= l) 0L else h * 16L * n * n * (l - n) * (l - n) / (l * l * l * l)

    /** 조각 모양(선 위로 얹는 높이). [fallen] — 이 마디의 다리 널이 떨어졌는가. */
    internal fun shape(z: HillStuntZone, i: Long, fallen: Boolean): Long = when (z.piece) {
        HillStuntPiece.hump -> bell(z.height, i - z.riseN, z.lengthN.toLong())
        HillStuntPiece.drop -> {
            val q = i - z.edgeN
            if (q <= 0L) {
                0L
            } else {
                val fall = if (q <= 6L) TAN35 * q * q / 24L else TAN35 * (q - 3L) / 2L
                -(if (fall < z.height) fall else z.height)
            }
        }
        HillStuntPiece.pit -> {
            val q = i - z.lipN
            when {
                q > -12L && q <= 0L -> z.kick * (q + 12L) / 12L
                q > 0L && q < z.widthN -> -PIT_DEPTH
                q >= z.widthN -> {
                    val r = q - z.widthN
                    -(z.landDrop * (if (r < 16L) r else 16L) / 16L)
                }
                else -> 0L
            }
        }
        HillStuntPiece.kicker -> when {
            i < z.rampN -> 0L
            i <= z.lipN -> {
                val q = i - z.rampN
                z.kick * q * q / 256L
            }
            i < z.landN -> -DEEP
            else -> {
                val r = z.shapeEndN - i
                (z.kick - z.landDrop) * r * r / 576L
            }
        }
        HillStuntPiece.bridge -> {
            val q = i - z.anchorN
            if (q <= 0L || q > z.spanN) 0L else if (fallen) -DEEP else 0L
        }
        HillStuntPiece.rollers -> {
            val q = i - z.riseN
            val l = z.lengthN.toLong()
            if (q <= 0L || q >= z.count.toLong() * l) {
                0L
            } else {
                val j = q / l
                val n = q - j * l
                bell(if (j % 2L == 1L) z.height * 85L / 100L else z.height, n, l)
            }
        }
        HillStuntPiece.valley -> {
            val q = i - z.valleyN
            val le = z.enterN.toLong()
            val b = z.floorN.toLong()
            val lx = z.exitN.toLong()
            fun smoothStep(a: Long, l: Long): Long = z.depth * a * a * (3L * l - 2L * a) / (l * l * l)
            when {
                q <= 0L -> 0L
                q < le -> -smoothStep(q, le)
                q < le + b -> -z.depth
                q < le + b + lx -> -z.depth + smoothStep(q - le - b, lx)
                else -> {
                    val r = q - le - b - lx
                    if (r <= 8L) z.lipHeight * r * r / 64L else if (r <= 10L) z.lipHeight * (10L - r) / 2L else 0L
                }
            }
        }
        HillStuntPiece.loop -> 0L
    }

    /** 조각 밑 선. 고리는 밑이 평평하고 꼬리 20 m 동안 부드럽게 잇는다. */
    fun lineAt(z: HillStuntZone, i: Long): Long {
        val i0 = z.startN.toLong()
        val i1 = z.endN.toLong()
        val y0 = z.lineY0
        val y1 = z.lineY1
        if (z.piece == HillStuntPiece.loop) {
            val e = z.shapeEndN.toLong()
            if (i <= e) return y0
            val l = i1 - e
            val q = i - e
            return y0 + (y1 - y0) * q * q * (3L * l - 2L * q) / (l * l * l)
        }
        return y0 + (y1 - y0) * (i - i0) / (i1 - i0)
    }

    internal fun nodeHeight(z: HillStuntZone, i: Long, fallen: Boolean): Long {
        if (z.piece == HillStuntPiece.loop) return lineAt(z, i)
        val e = z.shapeEndN.toLong()
        val t = z.endN.toLong()
        val o = if (i <= e) shape(z, i, fallen) else shape(z, e, fallen) * (t - i) / (t - e)
        return lineAt(z, i) + o
    }

    /** 커피 컵: 조각 위(앞뒤 3 m 안)에 떨어지면 가까운 조각 바깥으로 옮긴다. */
    internal fun cupsAvoiding(zones: List<HillStuntZone>): List<Int> = HillGame.coffeeMeters.map { m ->
        val n = X0N + 2 * m
        val z = zones.firstOrNull { n >= it.startN - 6 && n <= it.endN + 6 }
        if (z == null) {
            m
        } else {
            val before = n - (z.startN - 8)
            val after = (z.endN + 8) - n
            if (before <= after) floorDivInt(z.startN - 8 - X0N, 2) else floorDivInt(z.endN + 8 - X0N + 1, 2)
        }
    }

    internal fun airborneTurn(d: Long): Long {
        var x = d and HillFixed.turnMask
        if (x >= HillFixed.turn / 2L) x -= HillFixed.turn
        return x
    }

    internal const val BOOST_ACC_STEP = BOOST_ACC
    internal const val BOOST_CAP_STEP = BOOST_CAP
    internal const val PIT_STILL = PIT_STILL_TICKS
    internal const val MIN_AIR_TICKS = MIN_AIR
    internal const val COS_45 = COS45
    internal const val HARD_HIT = HARD
    internal const val LOOP_GAS_STEP = LOOP_GAS
    internal const val LOOP_MIN = LOOP_MIN_PERMILLE
    internal const val FLIP_SPEED_STEP = FLIP_SPEED
    internal const val RAD_TO_TURN = RAD2TURN
    internal const val GRAVITY = G
}

/** 씨앗 하나의 묘기 코스(만든 뒤 바뀌지 않는다 — 다리 널 상태는 [HillTerrain.fallenPlanks]). 같은 씨앗이면 같다. */
class HillStuntCourse(val seed: ULong) {
    val zones: List<HillStuntZone>
    val cups: List<Int>
    private val zoneOfNode: IntArray
    private val staticHeight: LongArray

    init {
        val base = HillTerrain(seed)
        val placed = HillStunt.place(seed).map {
            it.copy(lineY0 = base.baseNodeHeight(it.startN.toLong()), lineY1 = base.baseNodeHeight(it.endN.toLong()))
        }
        val of = IntArray(HillStunt.COURSE_END_N + 1) { -1 }
        val heights = LongArray(HillStunt.COURSE_END_N + 1)
        for (z in placed) {
            for (n in z.startN..z.endN) {
                of[n] = z.index
                heights[n] = HillStunt.nodeHeight(z, n.toLong(), fallen = false)
            }
        }
        zones = placed
        zoneOfNode = of
        staticHeight = heights
        cups = HillStunt.cupsAvoiding(placed)
    }

    override fun equals(other: Any?): Boolean = other is HillStuntCourse && other.seed == seed
    override fun hashCode(): Int = seed.hashCode()

    fun zone(atNode: Long): HillStuntZone? {
        if (atNode < 0L || atNode > HillStunt.COURSE_END_N) return null
        val k = zoneOfNode[atNode.toInt()]
        return if (k < 0) null else zones[k]
    }

    fun zoneAtX(x: Long): HillStuntZone? = zone(HillFixed.floorDiv(x, HillTerrain.node))

    /** 조각 밑 선(그리기용 — 골짜기 어둠 · 다리 널 높이). */
    fun lineAt(z: HillStuntZone, node: Long): Long = HillStunt.lineAt(z, node)

    internal fun nodeHeight(i: Long, terrain: HillTerrain): Long {
        if (i < 0L || i > HillStunt.COURSE_END_N) return terrain.baseNodeHeight(i)
        val k = zoneOfNode[i.toInt()]
        if (k < 0) return terrain.baseNodeHeight(i)
        val h = staticHeight[i.toInt()]
        val z = zones[k]
        if (z.piece == HillStuntPiece.bridge && terrain.fallenPlanks.isNotEmpty()) {
            val q = i - z.anchorN
            if (q > 0L && q <= z.spanN && terrain.fallenPlanks.contains(z.index * 1_000 + ((q - 1L) / 2L).toInt())) {
                return h - HillStunt.DEEP
            }
        }
        return h
    }

    // MARK: 판정 · 장치

    private fun groundDir(t: HillTerrain, x: Long): Pair<Long, Long> {
        val one = HillFixed.one
        val dx = 2L * one
        val dy = t.ground(x + one) - t.ground(x - one)
        val len = HillFixed.intRoot(dx * dx + dy * dy)
        return HillFixed.fdivq(dx, len) to HillFixed.fdivq(dy, len)
    }

    /** 골짜기 · 다리 밑(−40 m) 마디는 재지 않는 땅 방향. */
    private fun groundDirSafe(t: HillTerrain, x: Long): Pair<Long, Long> {
        val one = HillFixed.one
        val node = HillTerrain.node
        fun gapOf(xx: Long): Pair<Long, Long>? {
            val n = HillFixed.floorDiv(xx, node)
            val z = zone(n) ?: return null
            val g0: Long
            val g1: Long
            when (z.piece) {
                HillStuntPiece.kicker -> {
                    g0 = z.lipN.toLong()
                    g1 = z.landN.toLong()
                }
                HillStuntPiece.bridge -> {
                    g0 = z.anchorN.toLong()
                    g1 = (z.anchorN + z.spanN + 1).toLong()
                }
                else -> return null
            }
            return if (n >= g0 && n < g1 && t.nodeHeight(n + 1L) < t.nodeHeight(g0) - HillStunt.FALL_BELOW) g0 to g1 else null
        }
        var a = x - one
        var b = x + one
        gapOf(a)?.let { a = it.second * node }
        gapOf(b)?.let { b = it.first * node }
        if (b - a < one / 4L) return one to 0L
        val dx = b - a
        val dy = t.ground(b) - t.ground(a)
        val len = HillFixed.intRoot(dx * dx + dy * dy)
        return HillFixed.fdivq(dx, len) to HillFixed.fdivq(dy, len)
    }

    private fun wheelOnGround(t: HillTerrain, w: HillCar.Wheel): Boolean =
        w.y - t.ground(w.x) <= HillCar.wheelRadius + HillStunt.cm(6)

    private fun resetBridge(z: HillStuntZone, s: HillStuntState, io: HillStuntIO) {
        val lo = z.index * 1_000
        val hi = lo + z.planks
        s.touched = s.touched.filterNot { it.key >= lo && it.key < hi }
        io.terrain = io.terrain.withFallenPlanks(io.terrain.fallenPlanks.filterNot { it >= lo && it < hi })
    }

    /** 1:1 에서 빠진 뒤 다시 출발할 x. 다리는 되살린다. */
    internal fun respawnX(s: HillStuntState, car: HillCar): Long {
        val k = s.pitHazard ?: return car.cx
        val z = zones[k]
        if (z.piece == HillStuntPiece.bridge) s.bridgeReset = k
        if (z.piece == HillStuntPiece.pit) return (z.lipN - 20).toLong() * HillTerrain.node
        return (z.startN - 40).toLong() * HillTerrain.node
    }

    /** 걸음마다 판정(JS `judge` 차례 그대로). */
    internal fun judge(s: HillStuntState, car: HillCar, io: HillStuntIO, tick: Int, respawnTicksLeft: Int) {
        val node = HillTerrain.node
        val one = HillFixed.one
        val iN = HillFixed.floorDiv(car.cx, node)
        val z = zone(iN)
        val br = s.bridgeReset
        if (br != null && respawnTicksLeft == 0) {
            resetBridge(zones[br], s, io)
            s.bridgeReset = null
        }
        val rt = s.loopReleaseTick
        if (rt != null && tick - rt > 240) {
            s.loopReleaseTick = null
            s.loopReleaseZone = -1
        }
        // ① 착지 각 45°
        if (s.landed && s.landAirTicks >= HillStunt.MIN_AIR_TICKS) {
            val (tx, ty) = groundDirSafe(io.terrain, car.cx)
            val dot = HillFixed.fmul(HillFixed.dirX(car.a), tx) + HillFixed.fmul(HillFixed.dirY(car.a), ty)
            if (dot < HillStunt.COS_45) {
                car.crashed = true
                s.crashCause = HillStuntCause.landing
            }
        }
        if (car.crashed && s.loopReleaseTick != null) {
            s.crashCause = HillStuntCause.loop
            s.pitFall = true
            s.pitHazard = s.loopReleaseZone
        }
        if (car.crashed && s.crashCause == null && z != null && z.piece == HillStuntPiece.pit &&
            iN >= (z.lipN - 2).toLong() && iN <= (z.lipN + z.widthN + 4).toLong()
        ) {
            s.crashCause = HillStuntCause.short
        }
        // ② 낭떠러지 바닥 세게 박음
        if (s.landed && z != null && z.piece == HillStuntPiece.drop && iN >= (z.bottomN - 2).toLong() && iN <= (z.bottomN + 32).toLong()) {
            val (tx, ty) = groundDir(io.terrain, car.cx)
            val vn = -(HillFixed.fmul(s.preVx, -ty) + HillFixed.fmul(s.preVy, tx))
            if (vn > HillStunt.HARD_HIT) {
                car.crashed = true
                s.crashCause = HillStuntCause.hard
            }
        }
        // ③ 웅덩이 물 · ④ 웅덩이에 낌
        if (z != null && z.piece == HillStuntPiece.pit && car.cx > (z.lipN - 2).toLong() * node && car.cx < (z.lipN + z.widthN + 2).toLong() * node) {
            val ir = HillFixed.floorDiv(car.cx + node / 2L, node)
            if (car.cy < HillStunt.lineAt(z, ir) - 2L * one) {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = HillStuntCause.pit
            }
        }
        if (!s.pitFall && z != null && z.piece == HillStuntPiece.pit && car.cx > z.lipN.toLong() * node &&
            car.cx < (z.lipN + z.widthN).toLong() * node && HillFixed.magnitude(car.cvx) < HillGame.stillSpeedPerStep
        ) {
            s.pitStill += 1
            if (s.pitStill >= HillStunt.PIT_STILL) {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = HillStuntCause.short
                s.pitStill = 0
            }
        } else {
            s.pitStill = 0
        }
        // ⑤ 골짜기 · 다리 밑으로 떨어짐
        if (z != null && (z.piece == HillStuntPiece.kicker || z.piece == HillStuntPiece.bridge)) {
            val isKicker = z.piece == HillStuntPiece.kicker
            val g0 = if (isKicker) z.lipN else z.anchorN
            val g1 = if (isKicker) z.landN else z.anchorN + z.spanN + 1
            if (car.cx > (g0 - 1).toLong() * node && car.cx < (g1 + 1).toLong() * node &&
                car.cy < HillStunt.lineAt(z, iN) + (if (isKicker) z.kick - z.landDrop else 0L) - HillStunt.FALL_BELOW
            ) {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = HillStuntCause.gap
            }
        }
        // ⑤-2 점프대 입술
        if (z != null && z.piece == HillStuntPiece.kicker) {
            val lipX = z.lipN.toLong() * node
            if (car.front.x >= lipX && car.rear.x < lipX + one / 4L) {
                if (s.kickW == null || s.kickZone != z.index) {
                    s.kickW = car.w
                    s.kickZone = z.index
                }
                car.w = s.kickW ?: car.w
            } else if (car.rear.x >= lipX + one / 4L || car.front.x < lipX) {
                s.kickZone = null
                s.kickW = null
            }
        }
        // ⑥ 가속 판 · ⑦ 다리 널(뒤 → 앞 바퀴 차례)
        for (w in listOf(car.rear, car.front)) {
            val wn = HillFixed.floorDiv(w.x, node)
            val zw = zone(wn) ?: continue
            if (zw.hasBoost && wn >= zw.boostFrom && wn < zw.boostTo && car.cvx > 0L && car.cvx < HillStunt.BOOST_CAP_STEP &&
                wheelOnGround(io.terrain, w)
            ) {
                val d = HillStunt.BOOST_ACC_STEP / 2L
                car.cvx += d
                car.rear.vx += d
                car.front.vx += d
                s.boostTick = tick
            }
            if (zw.piece == HillStuntPiece.bridge && wn > zw.anchorN && wn <= zw.anchorN + zw.spanN && wheelOnGround(io.terrain, w)) {
                val key = zw.index * 1_000 + HillStunt.floorDivInt(wn.toInt() - zw.anchorN - 1, 2)
                if (s.touched.none { it.key == key }) s.touched = s.touched + HillStuntTouch(key, tick)
            }
        }
        for (touch in s.touched) {
            if (!io.terrain.fallenPlanks.contains(touch.key) && tick - touch.tick >= HillStunt.PLANK_DELAY) {
                io.terrain = io.terrain.withFallenPlanks(io.terrain.fallenPlanks + touch.key)
            }
        }
        // ⑧ 고리 들어가기
        if (s.loop == null && !car.crashed && z != null && z.piece == HillStuntPiece.loop) {
            val xe = z.entryN.toLong() * node
            if (s.loopDone == z.index && car.cx < xe - 2L * one) s.loopDone = null
            val pre = s.preCx
            if (s.loopDone != z.index && car.cvx > 0L && pre != null && pre < xe && car.cx >= xe && car.contacts > 0) {
                val need = 5L * HillFixed.fmul(HillStunt.GRAVITY, HillStunt.LOOP_RC)
                val v2 = HillFixed.fmul(car.cvx, car.cvx)
                if (v2 * 1_000L >= need * HillStunt.LOOP_MIN) {
                    s.loop = HillStuntLoop(z.index, xe, io.terrain.ground(xe) + HillStunt.LOOP_R, 0L, car.cvx)
                    io.events.add(HillGame.Event.Kind.LoopIn)
                } else {
                    car.cvx = -car.cvx / 3L
                    car.rear.vx = car.cvx
                    car.front.vx = car.cvx
                    car.w = 0L
                    s.loopBounceTick = tick
                    io.events.add(HillGame.Event.Kind.LoopSlow)
                }
            }
        }
        s.preCx = car.cx
        // ⑨ 공중 돌기 → 한 바퀴 보너스
        if (car.airborne && s.loop == null) s.airRot += HillStunt.airborneTurn(car.a - s.preA)
        if (s.landed) {
            val rot = HillFixed.magnitude(s.airRot)
            val flips = ((rot + HillFixed.turn / 8L) / HillFixed.turn).toInt()
            if (flips > 0 && !car.crashed && !s.pitFall) {
                car.fuel = minOf(HillCar.fuelFull, car.fuel + HillStunt.FLIP_COFFEE * flips)
                val dv = HillStunt.FLIP_SPEED_STEP * flips.toLong()
                if (car.cvx > 0L) {
                    car.cvx += dv
                    car.rear.vx += dv
                    car.front.vx += dv
                }
                io.events.add(HillGame.Event.Kind.Flip(flips))
            }
            s.airRot = 0L
        } else if (!car.airborne) {
            s.airRot = 0L
        }
    }

    /** 고리 걸음: 물리 대신 원을 따라 옮긴다. 고리 안이 아니면 false(물리로). 바퀴 그림 돌기는 [spin] 으로 돌려준다. */
    internal fun loopStep(s: HillStuntState, car: HillCar, gas: Boolean, brake: Boolean, live: Boolean, tick: Int, io: HillStuntIO): Boolean {
        val l = s.loop ?: return false
        val rc = HillStunt.LOOP_RC
        val rw = HillStunt.LOOP_RW
        val g = HillStunt.GRAVITY
        s.preA = car.a
        s.preVx = car.cvx
        s.preVy = car.cvy
        s.landed = false
        val vel = l.vel + (-HillFixed.fmul(g, HillFixed.dirY(l.phi)) + (if (gas) HillStunt.LOOP_GAS_STEP else 0L) -
            (if (brake) HillStunt.LOOP_GAS_STEP else 0L) - (l.vel shr 10))
        val stick = HillFixed.fdivq(HillFixed.fmul(vel, vel), rc) + HillFixed.fmul(g, HillFixed.dirX(l.phi))
        val phiNext = l.phi + HillFixed.fmul(HillFixed.fdivq(vel, rc), HillStunt.RAD_TO_TURN)
        if (live && car.fuel > 0) car.fuel -= 1
        val done = phiNext >= HillFixed.turn
        val back = phiNext <= 0L && vel < 0L
        val phi = if (done || back) 0L else phiNext
        val sx = HillFixed.dirY(phi)
        val cy = HillFixed.dirX(phi)
        car.cx = l.cx0 + HillFixed.fmul(rc, sx)
        car.cy = l.cy0 - HillFixed.fmul(rc, cy)
        car.a = phi and HillFixed.turnMask
        car.cvx = HillFixed.fmul(vel, cy)
        car.cvy = HillFixed.fmul(vel, sx)
        car.w = HillFixed.fdivq(vel, rc)
        val d = HillFixed.fmul(HillFixed.fdivq(HillFixed.fmul(HillCar.frontAnchorX, HillFixed.one), rw), HillStunt.RAD_TO_TURN)
        val rearAng = phi - d
        val frontAng = phi + d
        car.rear.x = l.cx0 + HillFixed.fmul(rw, HillFixed.dirY(rearAng))
        car.rear.y = l.cy0 - HillFixed.fmul(rw, HillFixed.dirX(rearAng))
        car.rear.vx = HillFixed.fmul(vel, HillFixed.dirX(rearAng))
        car.rear.vy = HillFixed.fmul(vel, HillFixed.dirY(rearAng))
        car.front.x = l.cx0 + HillFixed.fmul(rw, HillFixed.dirY(frontAng))
        car.front.y = l.cy0 - HillFixed.fmul(rw, HillFixed.dirX(frontAng))
        car.front.vx = HillFixed.fmul(vel, HillFixed.dirX(frontAng))
        car.front.vy = HillFixed.fmul(vel, HillFixed.dirY(frontAng))
        io.spin = HillFixed.fmul(vel, HillGame.wheelSpinPerMeter)
        car.airborne = false
        car.contacts = 2
        s.airTicks = 0
        if (done || back) {
            s.loop = null
            s.loopDone = l.zone
            car.w = 0L
            car.a = 0L
            if (done) io.events.add(HillGame.Event.Kind.Loop)
        } else if (stick < 0L) {
            s.loop = null
            s.loopReleaseTick = tick
            s.loopReleaseZone = l.zone
            car.airborne = true
            car.contacts = 0
        } else {
            s.loop = l.copy(phi = phiNext, vel = vel)
        }
        return true
    }

    companion object {
        /** 씨앗 코스. 조각 마디 높이는 선 끝 두 점 + 모양 식이라 만드는 값이 싸다(맥은 최근 넷을 들고 있다 — 여기선 판마다 만든다). */
        fun course(seed: ULong): HillStuntCourse = HillStuntCourse(seed)
    }
}

/** 판정이 바꾸는 지형(무너진 널) · 내는 사건 · 고리 바퀴 돌기를 HillGame 에 돌려주는 그릇. */
internal class HillStuntIO(var terrain: HillTerrain) {
    val events: MutableList<HillGame.Event.Kind> = ArrayList()
    var spin: Long = 0L
}
