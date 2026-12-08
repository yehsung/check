// 원본: Sources/CheckCore/TankGame.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 화면 쪽 구동기(틱 쌓기 · 입력 걸쇠 · 판 좌표 · 점수 글자). 설계서 SPEC-v0.1 §2.1 · §7 · §8.1 · §9.2.
 * 규칙 상태는 [TankEngine] 하나뿐이고 이 파일의 실수(Double)는 틱 쌓기 · 그리기 보간 · 막대 좌표 → 정수 변환에만 쓴다(규칙에는 안 들어간다).
 */

/** 놀이 하나를 돌리는 구동기. 화면(폰 캔버스)이 프레임마다 [step] 을 부른다. */
class TankGame private constructor(engine: TankEngine) {
    var engine: TankEngine = engine
        private set

    /** 바로 앞 틱의 상태(그리기 보간용 — 틱이 돌기 전 사본). */
    var previous: TankEngine = engine.copy()
        private set

    /** 쌓인 틱(0 ≤ acc < 1 이 그리기 보간 비율). */
    var acc: Double = 0.0
        private set

    /** 이번 프레임에 돈 틱들의 사건 합([TankEvents] 비트). */
    var frameEvents: Int = 0
        private set

    /** 이번 프레임에 돈 틱들의 그림 효과. */
    var frameFx: List<TankFx> = emptyList()
        private set

    // 입력 걸쇠

    /** 누르고 있는 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른). */
    var moveBits: Int = 0

    /** 겨눔 방향 번호(없으면 지금 포탑 그대로). */
    var aim: Int? = null
    private var pendingFire = 0
    private var pendingMine = 0

    constructor(seed: ULong, startStage: Int = 1) : this(TankEngine(seed, startStage))

    companion object {
        /** 한 프레임 최대 dt(초) — 창이 멈췄다 돌아와도 한 번에 최대 3틱(순간이동 없음, 대신 느려진다). */
        const val maxFrameSeconds: Double = 0.05

        /** 이미 돌고 있는 엔진 한 장으로(사본을 쥔다 — Swift 값 복사와 같은 뜻). */
        fun of(engine: TankEngine): TankGame = TankGame(engine.copy())
    }

    fun start() {
        engine.start()
        previous = engine.copy()
        acc = 0.0
    }

    /** 발사 한 번(겨눔 막대 뗌). 다음 틱에 발사 비트로 나간다. */
    fun pressFire() {
        pendingFire += 1
    }

    /** 지뢰 한 번(지뢰 단추). */
    fun pressMine() {
        pendingMine += 1
    }

    /** 정지 · 창 나감: 누르고 있던 이동을 놓고 남은 누름을 버린다. */
    fun releaseAll() {
        moveBits = 0
        pendingFire = 0
        pendingMine = 0
    }

    /** 다음 틱에 넣을 입력 정수(누름은 한 틱에 하나씩만 꺼낸다). */
    fun nextInput(): Int {
        var v = moveBits and 15
        val a = aim
        if (a != null) v = v or ((((a % 256) + 256) % 256) shl 4) or TankInput.aimValid
        if (pendingFire > 0) {
            v = v or TankInput.fire
            pendingFire -= 1
        }
        if (pendingMine > 0) {
            v = v or TankInput.mine
            pendingMine -= 1
        }
        return v
    }

    /** 프레임 하나: dt 를 0.05초로 자르고 `acc += dt × 60`, `acc ≥ 1` 인 동안 한 틱. */
    fun step(dt: Double) {
        frameEvents = 0
        frameFx = emptyList()
        if (engine.phase == TankPhase.READY || engine.phase == TankPhase.RESULT) return
        // NaN · 무한 dt 는 0 으로 — NaN 이 acc 에 한 번 들어가면 `acc >= 1` 이 영영 거짓이라 놀이가 멈춘다.
        val d = if (dt.isFinite()) minOf(maxOf(dt, 0.0), maxFrameSeconds) else 0.0
        acc += d * TankConst.ticksPerSecond.toDouble()
        val fxs = mutableListOf<TankFx>()
        while (acc >= 1) {
            previous = engine.copy()
            engine.tick(nextInput())
            frameEvents = frameEvents or engine.events
            fxs += engine.fx
            acc -= 1
            if (engine.phase == TankPhase.RESULT) {
                acc = 0.0
                break
            }
        }
        frameFx = fxs
    }

    /** 그만두기 등 — 지금 점수로 끝. */
    fun interrupt() {
        engine.interrupt()
        previous = engine.copy()
        acc = 0.0
    }

    /** 슬롯의 그리기 위치(판 u, 보간). 단계가 바뀐 틱(판 다시 놓기)은 보간하지 않는다. */
    fun drawPosition(slot: Int): Pair<Double, Double> {
        val now = engine.tanks[slot]
        if (previous.stage != engine.stage || previous.attempt != engine.attempt || slot >= previous.tanks.size) {
            return Pair(now.x.toDouble(), now.y.toDouble())
        }
        val before = previous.tanks[slot]
        return Pair(before.x.toDouble() + (now.x - before.x).toDouble() * acc, before.y.toDouble() + (now.y - before.y).toDouble() * acc)
    }

    /** 포탄의 그리기 위치(같은 id 를 앞 틱에서 찾아 보간 — 새 포탄은 지금 자리). */
    fun drawPositionOfShell(shellID: Int): Pair<Double, Double>? {
        val now = engine.shells.firstOrNull { it.id == shellID } ?: return null
        val before = if (previous.stage == engine.stage && previous.attempt == engine.attempt) {
            previous.shells.firstOrNull { it.id == shellID }
        } else {
            null
        }
        if (before == null) return Pair(now.x.toDouble(), now.y.toDouble())
        return Pair(before.x.toDouble() + (now.x - before.x).toDouble() * acc, before.y.toDouble() + (now.y - before.y).toDouble() * acc)
    }
}

/** 판 좌표(u) ↔ 미니게임 공용 논리 판(292×302) 좌표(§2.1): 판 원점 (3, 30), 1칸 = 22 논리pt. */
object TankBoardGeometry {
    const val originX: Double = 3.0
    const val originY: Double = 30.0
    const val cellPoints: Double = 22.0

    /** 판 크기(논리pt) 286 × 242. */
    const val boardWidth: Double = cellPoints * TankConst.cols
    const val boardHeight: Double = cellPoints * TankConst.rows

    fun logical(x: Double, y: Double): Pair<Double, Double> =
        Pair(originX + x * cellPoints / TankConst.cell.toDouble(), originY + y * cellPoints / TankConst.cell.toDouble())

    /** 실수 → 정수 변환의 한계(±2²⁴ u). 방향 함수의 곱셈(× 65536)이 64비트 안에 머물고 무한으로 죽지 않게. */
    const val unitLimit: Int = 1 shl 24

    /** 실수 → 정수(0 쪽 버림). NaN 은 0, 무한 · 아주 큰 값은 ±[unitLimit] 로 자른다. */
    fun clampedInt(v: Double): Int {
        if (v.isNaN()) return 0
        val limit = unitLimit.toDouble()
        return minOf(maxOf(v, -limit), limit).toInt()
    }

    /** 논리 좌표 → 판 u(정수, 0 쪽 버림). 판 밖도 그대로 돌려준다(겨눔은 방향만 쓴다 — ±2²⁴ 에서 자름). */
    fun units(x: Double, y: Double): Pair<Int, Int> = Pair(
        clampedInt((x - originX) * TankConst.cell.toDouble() / cellPoints),
        clampedInt((y - originY) * TankConst.cell.toDouble() / cellPoints),
    )

    /** 내 탱크에서 논리 좌표 한 점으로 가는 방향 번호. 같은 점이면 [previous]. */
    fun aimIndex(tank: TankUnit, x: Double, y: Double, previous: Int): Int {
        val u = units(x, y)
        return TankMath.index(u.first - tank.x, u.second - tank.y, previous)
    }

    /** 폰 이동 막대 → 8방향 이동 비트. 막대 반지름의 30% 안은 멈춤. 8방향 자르기는 엔진과 같은 정수 방향 함수. */
    fun stickMoveBits(dx: Double, dy: Double, radius: Double, deadZone: Double = 0.30): Int {
        if (!(radius > 0 && dx * dx + dy * dy > (radius * deadZone) * (radius * deadZone))) return 0
        val k = TankMath.index(clampedInt(dx * 1024), clampedInt(dy * 1024), 0)
        val octant = ((k + 16) % 256) / 32 // 0 오른 · 1 오른아래 · 2 아래 · … · 7 오른위
        val table = intArrayOf(
            TankInput.right, TankInput.right or TankInput.down, TankInput.down, TankInput.down or TankInput.left,
            TankInput.left, TankInput.left or TankInput.up, TankInput.up, TankInput.up or TankInput.right,
        )
        return table[octant]
    }

    /** 폰 겨눔 막대 → 방향 번호(25% 안이면 null = 지금 포탑). */
    fun stickAim(dx: Double, dy: Double, radius: Double, deadZone: Double = 0.25): Int? {
        if (!(radius > 0 && dx * dx + dy * dy > (radius * deadZone) * (radius * deadZone))) return null
        return TankMath.index(clampedInt(dx * 1024), clampedInt(dy * 1024), 0)
    }
}

/** 점수 · 시간 글자(§8.1 · §6 — v0.2 낱말 '판'). */
object TankScoreText {
    /** '13번째 판 · 1:23.4'. 0 점이면 '0번째 판'이 아니라 빈 기록 글자. */
    fun score(score: Int): String {
        val d = TankConst.decode(score)
        if (d.stage <= 0) return "깬 판 없음"
        return "${d.stage}번째 판 · ${clock(d.deciseconds)}"
    }

    /** 0.1초 → 'm:ss.d'. */
    fun clock(deciseconds: Int): String {
        val m = deciseconds / 600
        val s = (deciseconds % 600) / 10
        val d = deciseconds % 10
        return "$m:${if (s < 10) "0" else ""}$s.$d"
    }

    /** 판 시간(틱) → 'm:ss.d'. */
    fun clockOfTicks(ticks: Int): String = clock(ticks / 6)

    /** 'N번째 판'. */
    fun stageName(n: Int): String = "${n}번째 판"
}
