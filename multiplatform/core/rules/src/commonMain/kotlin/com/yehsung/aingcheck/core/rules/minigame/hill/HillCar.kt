// 원본: Sources/CheckCore/HillCar.swift @ a1cb31d0(xplat/c-hilldrive — 맥 가지 feat/hill-drive-1206 4e4a0d89 를 cherry-pick)
package com.yehsung.aingcheck.core.rules.minigame.hill

/**
 * 아잉 언덕 드라이브 — 차(강체 차체 1 + 바퀴 2 + 서스펜션) 한 걸음. 설계서 §3.6 · §3.7 그대로다.
 *
 * 정본은 시제품 `proto/hillsim.py` 의 `Car.step` 이고 Swift `HillCar` 가 그것과 비트로 같다 — 곱하는 순서 · 괄호 · 갱신 차례(바퀴 둘을
 * **차례로** 돌며 차체 속도 · 각속도를 바로 고친다)까지 같아야 세 기기 비트가 같다(골든 `hill/scripted` — 설계서 §3.10 결정성 대본
 * sha256 앞 16자 5b0d4014e643edba).
 *
 * 좌표: x 앞(오른쪽) · y 위. 속도는 **m/걸음**, 각속도는 **rad/걸음**(Q24). 각 `a` 는 한 바퀴 2^24. 한 걸음 = 1/120초.
 *
 * INV-HillCar-5f2cf3e8 이식: [vmaxPerStep](20 m/s) 은 서버 시간 하한(`minigame_min_seconds('hill')` = 거리 × 0.045초) 의 뿌리다.
 * 바꾸면 서버 식도 같이 바꾼다. 나머지 손맛 값은 서버와 무관하지만 바꾸면 골든이 바뀌므로 [hillPhysicsVersion] 을 올리고 1:1 문을
 * 다시 맞춘다 — Kotlin 은 Swift 골든을 따라서만 바꾼다.
 *
 * Swift 는 값 타입이다. Kotlin 은 참조라 복제가 필요하면 [copy] 를 부른다(판 [HillGame.car] 은 늘 사본을 낸다).
 */
class HillCar private constructor(
    /** 차체 중심 위치 · 속도(m/걸음). */
    cx: Long,
    cy: Long,
    cvx: Long,
    cvy: Long,
    /** 차체 각(한 바퀴 2^24, 반시계 +) · 각속도(rad/걸음). */
    a: Long,
    w: Long,
    /** 뒤 바퀴(시제품 `wh[0]`) · 앞 바퀴(`wh[1]`). */
    val rear: Wheel,
    val front: Wheel,
    fuel: Int,
    maxX: Long,
    originX: Long,
    airborne: Boolean,
    crashed: Boolean,
    tick: Int,
    contacts: Int,
) {
    /** 바퀴 하나(점 질량 + 테두리 속도 ψ). 고치는 문은 모듈 안으로만 연다. */
    class Wheel(x: Long, y: Long, vx: Long = 0L, vy: Long = 0L, psi: Long = 0L) {
        var x: Long = x
            internal set
        var y: Long = y
            internal set
        var vx: Long = vx
            internal set
        var vy: Long = vy
            internal set
        /** 테두리 속도(m/걸음). 모터 · 브레이크가 바꾸고, 땅 마찰이 차 속도와 맞춘다. */
        var psi: Long = psi
            internal set

        fun copy(): Wheel = Wheel(x, y, vx, vy, psi)

        internal fun reset(x: Long, y: Long) {
            this.x = x
            this.y = y
            vx = 0L
            vy = 0L
            psi = 0L
        }

        override fun equals(other: Any?): Boolean =
            other is Wheel && x == other.x && y == other.y && vx == other.vx && vy == other.vy && psi == other.psi

        override fun hashCode(): Int = (x * 31 + y).hashCode()

        override fun toString(): String = "Wheel(x=$x, y=$y, vx=$vx, vy=$vy, psi=$psi)"
    }

    var cx: Long = cx
        internal set
    var cy: Long = cy
        internal set
    var cvx: Long = cvx
        internal set
    var cvy: Long = cvy
        internal set
    var a: Long = a
        internal set
    var w: Long = w
        internal set
    /** 남은 연료(걸음). 0 이면 가속 · 뒤로 가기 · 공중 젖히기가 안 듣는다. */
    var fuel: Int = fuel
        internal set
    /** 차체 중심 x 의 최댓값(한 걸음에 [vmaxPerStep] 까지만 는다 — 거리 ≤ 20 m/s × 시간 이 구조적으로 참). */
    var maxX: Long = maxX
        internal set
    /** 출발 x(거리의 0). */
    var originX: Long = originX
        internal set
    /** 지난 걸음 바퀴 접촉 결과(둘 다 안 닿음). */
    var airborne: Boolean = airborne
        internal set
    /** 머리 감지 원이 땅에 닿은 적이 있다(한 번 서면 [placeUpright] 전까지 안 내려간다). */
    var crashed: Boolean = crashed
        internal set
    /** 이 차가 돈 걸음 수. */
    var tick: Int = tick
        internal set
    /** 지난 걸음에 땅에 닿은 바퀴 수(0…2). */
    var contacts: Int = contacts
        internal set

    /** 출발 상태(설계서 §3.6 '출발 상태'): 차체 = 땅 + 1.12 m, 바퀴 = (x ± 0.95 m, 땅 + 반지름 + 0.01 m), 나머지 0, 연료 가득. */
    constructor(terrain: HillTerrain, startX: Long = HillCar.startX) : this(
        cx = startX,
        cy = terrain.ground(startX) + startBodyLift,
        cvx = 0L,
        cvy = 0L,
        a = 0L,
        w = 0L,
        rear = Wheel(startX + rearAnchorX, terrain.ground(startX) + wheelRadius + startWheelGap),
        front = Wheel(startX + frontAnchorX, terrain.ground(startX) + wheelRadius + startWheelGap),
        fuel = fuelFull,
        maxX = startX,
        originX = startX,
        airborne = false,
        crashed = false,
        tick = 0,
        contacts = 0,
    )

    fun copy(): HillCar = HillCar(cx, cy, cvx, cvy, a, w, rear.copy(), front.copy(), fuel, maxX, originX, airborne, crashed, tick, contacts)

    /**
     * 1:1 재출발(설계서 §9.1): x 에서 **똑바로**(각 0) · 속도 0 · ψ 0 으로 다시 세운다. 연료 · [maxX] · 출발 x · 걸음 수는 그대로.
     * 비탈에서 바퀴가 땅에 박히지 않게 차체 높이는 바퀴 둘과 가운데 중 **가장 높은 땅** 기준이다(평지면 출발 상태와 같다).
     */
    fun placeUpright(x: Long, terrain: HillTerrain) {
        val gy = maxOf(terrain.ground(x + rearAnchorX), terrain.ground(x), terrain.ground(x + frontAnchorX))
        cx = x
        cy = gy + startBodyLift
        cvx = 0L
        cvy = 0L
        a = 0L
        w = 0L
        rear.reset(x + rearAnchorX, gy + wheelRadius + startWheelGap)
        front.reset(x + frontAnchorX, gy + wheelRadius + startWheelGap)
        airborne = false
        crashed = false
        contacts = 0
    }

    // MARK: 파생

    /** 간 거리(정수 m, 내림) = (maxX − 출발 x) >> 24. */
    val distanceMeters: Int get() = ((maxX - originX) shr 24).toInt()

    /** 차체 로컬 → 세계 회전(지금 각). 결과는 (x, y). */
    fun rotated(lx: Long, ly: Long): Pair<Long, Long> {
        val c = HillFixed.dirX(a)
        val s = HillFixed.dirY(a)
        return Pair(HillFixed.fmul(lx, c) - HillFixed.fmul(ly, s), HillFixed.fmul(lx, s) + HillFixed.fmul(ly, c))
    }

    /** 상태 지문 재료(설계서 §3.10 해시 순서): cx, cy, cvx, cvy, a, w, fuel, maxX, 뒤(x,y,vx,vy,ψ), 앞(…). */
    val fingerprintFields: List<Long>
        get() = listOf(
            cx, cy, cvx, cvy, a, w, fuel.toLong(), maxX,
            rear.x, rear.y, rear.vx, rear.vy, rear.psi,
            front.x, front.y, front.vx, front.vy, front.psi,
        )

    // MARK: 한 걸음

    /**
     * 1/120초 한 걸음(설계서 §3.7 1) ~ 11) 그대로).
     *
     * - [burnsFuel]: false 면 이 걸음 연료를 안 준다(끝 연출 · 1:1 넘어짐 멈춤 — 입력이 없어 물리는 같다).
     * - [tracksDistance]: false 면 [maxX] 를 안 올린다(점수가 굳은 뒤).
     */
    fun step(
        gas: Boolean,
        brake: Boolean,
        terrain: HillTerrain,
        burnsFuel: Boolean = true,
        tracksDistance: Boolean = true,
        tiltAccel: Long = airTiltAccel,
        tiltMax: Long = airTiltMax,
    ) {
        val throttle: Long = (if (gas) 1L else 0L) - (if (brake) 1L else 0L)
        tick += 1
        if (burnsFuel && fuel > 0) fuel -= 1
        val powered = fuel > 0

        // 1) 모터 · 브레이크(바퀴 테두리 속도) + 반작용(지난 걸음 접촉 기준). 뒤 → 앞 차례.
        driveWheel(rear, throttle, powered)
        driveWheel(front, throttle, powered)

        // 2) 공중 기울이기: 가속 = 뒤로 젖히기(+), 브레이크 = 앞으로 숙이기(−).
        if (airborne && throttle != 0L && (powered || throttle < 0L)) {
            val nw = w + throttle * tiltAccel
            if (HillFixed.magnitude(nw) <= tiltMax || HillFixed.magnitude(nw) < HillFixed.magnitude(w)) {
                w = nw
            } else if (HillFixed.magnitude(w) <= tiltMax) {
                w = maxOf(-tiltMax, minOf(tiltMax, nw))
            }
        }

        // 3) 중력.
        cvy -= gravityPerStep
        rear.vy -= gravityPerStep
        front.vy -= gravityPerStep

        // 4) 서스펜션 — 각은 이 걸음 처음 값으로 고정, 차체 속도 · 각속도는 바퀴마다 바로 고친다(뒤 → 앞 차례).
        val c = HillFixed.dirX(a)
        val s = HillFixed.dirY(a)
        suspend(rear, rearAnchorX, c, s)
        suspend(front, frontAnchorX, c, s)

        // 5) 끌림 · 감쇠.
        cvx -= HillFixed.fmul(cvx, airDrag)
        cvy -= HillFixed.fmul(cvy, airDrag)
        w -= HillFixed.fmul(w, angularDamping)
        dragWheel(rear)
        dragWheel(front)

        // 6) 속도 상한(가로 vmax, 세로 1.5배).
        cvx = clamp(cvx, vmaxPerStep)
        cvy = clamp(cvy, vyMaxPerStep)
        rear.vx = clamp(rear.vx, vmaxPerStep)
        rear.vy = clamp(rear.vy, vyMaxPerStep)
        front.vx = clamp(front.vx, vmaxPerStep)
        front.vy = clamp(front.vy, vyMaxPerStep)

        // 7) 위치 적분.
        cx += cvx
        cy += cvy
        a = (a + HillFixed.fmul(w, HillFixed.radiansToTurnUnits)) and HillFixed.turnMask
        rear.x += rear.vx
        rear.y += rear.vy
        front.x += front.vx
        front.y += front.vy

        // 8) 바퀴 접촉.
        var touching = 0
        if (touchGround(rear, terrain)) touching += 1
        if (touchGround(front, terrain)) touching += 1
        contacts = touching
        airborne = touching == 0

        // 9) 차체 탐침(뒤 범퍼 · 앞 범퍼 · 배).
        for (p in 0 until probeX.size) {
            probe(probeX[p], probeY[p], probeRadius[p], terrain)
        }

        // 10) 머리 감지.
        val head = rotated(headX, headY)
        if (terrain.closest(cx + head.first, cy + head.second, headRadius) != null) {
            crashed = true
        }

        // 11) 거리(상한 붙은 최고 x).
        if (tracksDistance) {
            val cand = minOf(cx, maxX + vmaxPerStep)
            if (cand > maxX) maxX = cand
        }
    }

    // MARK: 한 걸음 — 조각

    private fun driveWheel(wheel: Wheel, throttle: Long, powered: Boolean) {
        val psi = wheel.psi
        var d = 0L
        if (throttle > 0L && powered) {
            if (psi < rimSpeedMax) d = minOf(motorAccel, rimSpeedMax - psi)
        } else if (throttle < 0L) {
            if (psi > 0L) {
                d = -minOf(brakeDecel, psi)
            } else if (psi > -reverseSpeedMax && powered) {
                d = -minOf(reverseAccel, psi + reverseSpeedMax)
            }
        }
        wheel.psi = psi + d
        if (!airborne) w += HillFixed.fmul(motorReaction, d)
    }

    private fun suspend(wheel: Wheel, ax: Long, c: Long, s: Long) {
        val ay = anchorY
        val rx = HillFixed.fmul(ax, c) - HillFixed.fmul(ay, s)
        val ry = HillFixed.fmul(ax, s) + HillFixed.fmul(ay, c)
        val dx = wheel.x - (cx + rx)
        val dy = wheel.y - (cy + ry)
        val lx = HillFixed.fmul(dx, c) + HillFixed.fmul(dy, s)
        val ly = -HillFixed.fmul(dx, s) + HillFixed.fmul(dy, c)
        val avx = cvx - HillFixed.fmul(w, ry)
        val avy = cvy + HillFixed.fmul(w, rx)
        val rvx = wheel.vx - avx
        val rvy = wheel.vy - avy
        val lvx = HillFixed.fmul(rvx, c) + HillFixed.fmul(rvy, s)
        val lvy = -HillFixed.fmul(rvx, s) + HillFixed.fmul(rvy, c)
        val px = -HillFixed.fmul(springX, lx) - HillFixed.fmul(damperX, lvx)
        var py = -HillFixed.fmul(springY, ly + restLength) - HillFixed.fmul(damperY, lvy)
        if (ly > travelMax) {
            py -= HillFixed.fmul(bumpStop, ly - travelMax)
        } else if (ly < travelMin) {
            py -= HillFixed.fmul(bumpStop, ly - travelMin)
        }
        val forceX = HillFixed.fmul(px, c) - HillFixed.fmul(py, s)
        val forceY = HillFixed.fmul(px, s) + HillFixed.fmul(py, c)
        wheel.vx += HillFixed.fmul(forceX, invWheelMass)
        wheel.vy += HillFixed.fmul(forceY, invWheelMass)
        cvx -= HillFixed.fmul(forceX, invBodyMass)
        cvy -= HillFixed.fmul(forceY, invBodyMass)
        w -= HillFixed.fmul(HillFixed.fmul(rx, forceY) - HillFixed.fmul(ry, forceX), invBodyInertia)
    }

    /** 차체 탐침 원 하나: 닿으면 위치 보정(병진만) + 법선 충격량 + 마찰 충격량(|jt| ≤ 0.5·j). */
    private fun probe(localX: Long, localY: Long, radius: Long, terrain: HillTerrain) {
        val r = rotated(localX, localY)
        val rx = r.first
        val ry = r.second
        val hit = terrain.closest(cx + rx, cy + ry, radius) ?: return
        val nx = hit.nx
        val ny = hit.ny
        val corr = HillFixed.fmul(maxOf(hit.depth - slop, 0L), correction)
        cx += HillFixed.fmul(nx, corr)
        cy += HillFixed.fmul(ny, corr)
        var vpx = cvx - HillFixed.fmul(w, ry)
        var vpy = cvy + HillFixed.fmul(w, rx)
        val vn = HillFixed.fmul(vpx, nx) + HillFixed.fmul(vpy, ny)
        if (vn >= 0L) return
        val rn = HillFixed.fmul(rx, ny) - HillFixed.fmul(ry, nx)
        val k = invBodyMass + HillFixed.fmul(HillFixed.fmul(rn, rn), invBodyInertia)
        val j = HillFixed.fdivq(-vn, k)
        cvx += HillFixed.fmul(HillFixed.fmul(j, nx), invBodyMass)
        cvy += HillFixed.fmul(HillFixed.fmul(j, ny), invBodyMass)
        w += HillFixed.fmul(HillFixed.fmul(rn, j), invBodyInertia)
        val tx = ny
        val ty = -nx
        vpx = cvx - HillFixed.fmul(w, ry)
        vpy = cvy + HillFixed.fmul(w, rx)
        val vt = HillFixed.fmul(vpx, tx) + HillFixed.fmul(vpy, ty)
        val rt = HillFixed.fmul(rx, ty) - HillFixed.fmul(ry, tx)
        val kt = invBodyMass + HillFixed.fmul(HillFixed.fmul(rt, rt), invBodyInertia)
        var jt = HillFixed.fdivq(-vt, kt)
        val limit = HillFixed.fmul(bodyFriction, j)
        jt = maxOf(-limit, minOf(limit, jt))
        cvx += HillFixed.fmul(HillFixed.fmul(jt, tx), invBodyMass)
        cvy += HillFixed.fmul(HillFixed.fmul(jt, ty), invBodyMass)
        w += HillFixed.fmul(HillFixed.fmul(rt, jt), invBodyInertia)
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is HillCar) return false
        return cx == other.cx && cy == other.cy && cvx == other.cvx && cvy == other.cvy && a == other.a && w == other.w &&
            rear == other.rear && front == other.front && fuel == other.fuel && maxX == other.maxX && originX == other.originX &&
            airborne == other.airborne && crashed == other.crashed && tick == other.tick && contacts == other.contacts
    }

    override fun hashCode(): Int = (cx * 31 + cy).hashCode() * 31 + tick

    companion object {
        /** 물리 판 번호(서버 1:1 판 행의 physics_version). 상수 · 걸음 차례를 바꾸면 올린다(Swift 와 함께). */
        const val hillPhysicsVersion: Int = 1

        // 상수(원시 Q24 — 설계서 §3.6 표의 '원시' 열 그대로)

        /** 중력/걸음² (9.8 · dt²). */
        const val gravityPerStep: Long = 11_418L
        /** 차체 질량 역수(1/100 kg) · 관성 역수(1/55). */
        const val invBodyMass: Long = 167_772L
        const val invBodyInertia: Long = 305_040L
        /** 바퀴 질량 역수(1/10 kg). */
        const val invWheelMass: Long = 1_677_722L
        /** 바퀴 반지름 0.42 m. */
        const val wheelRadius: Long = 7_046_431L
        /** 매달림 점(차체 로컬) — 뒤 (−0.95, −0.30) · 앞 (0.95, −0.30) m. */
        const val rearAnchorX: Long = -15_938_355L
        const val frontAnchorX: Long = 15_938_355L
        const val anchorY: Long = -5_033_165L
        /** 쉼 길이 0.40 m(바퀴 중심 로컬 y = 매달림 y − 0.40). */
        const val restLength: Long = 6_710_886L
        /** 움직임 한계(매달림 점 기준 바퀴 로컬 y) −0.58 · −0.18 m. 넘으면 범퍼 스프링. */
        const val travelMin: Long = -9_730_785L
        const val travelMax: Long = -3_019_899L
        /** 세로 스프링 · 감쇠(9,000·dt² · 420·dt), 가로 스프링 · 감쇠(50,000·dt² · 600·dt), 범퍼(60,000·dt²). */
        const val springY: Long = 10_485_760L
        const val damperY: Long = 58_720_256L
        const val springX: Long = 58_254_222L
        const val damperX: Long = 83_886_080L
        const val bumpStop: Long = 69_905_067L
        /** 타이어 마찰 0.95. */
        const val tireFriction: Long = 15_938_355L
        /** 모터 최고 테두리 속도 14 m/s · dt, 모터 가속 70 m/s² · dt², 브레이크 70 m/s² · dt². */
        const val rimSpeedMax: Long = 1_957_342L
        const val motorAccel: Long = 81_556L
        const val brakeDecel: Long = 81_556L
        /** 뒤로 가속 25 m/s² · dt², 뒤로 최고 5 m/s · dt. */
        const val reverseAccel: Long = 29_127L
        const val reverseSpeedMax: Long = 699_051L
        /** 모터 반작용 0.16(바퀴당) — 땅에서 가속하면 앞이 들린다. */
        const val motorReaction: Long = 2_684_355L
        /** 공중 기울이기 16 rad/s² · dt², 상한 5 rad/s · dt. */
        const val airTiltAccel: Long = 18_641L
        const val airTiltMax: Long = 699_051L
        /** 굴림 저항(ψ 에만) 0.15/s · dt, 공기 끌림 0.05/s · dt, 각속도 감쇠 0.4/s · dt. */
        const val rollResistance: Long = 20_972L
        const val airDrag: Long = 6_991L
        const val angularDamping: Long = 55_924L
        /** 최고 속도 20 m/s · dt(가로). **서버 시간 하한의 뿌리**(머리 주석 INV-HillCar-5f2cf3e8). 세로 상한은 1.5배. */
        const val vmaxPerStep: Long = 2_796_203L
        const val vyMaxPerStep: Long = 4_194_304L
        /** 겹침 허용 0.005 m · 보정 비율 0.5. */
        const val slop: Long = 83_886L
        const val correction: Long = 8_388_608L
        /** 차체 마찰 0.5. */
        const val bodyFriction: Long = 8_388_608L
        /** 1/3 — 타이어 미끄럼 보정. */
        const val third: Long = 5_592_405L
        /** 머리 감지 원(차체 로컬) 중심 (−0.25, 0.80) · 반지름 0.32 m. 땅에 닿으면 넘어짐. */
        const val headX: Long = -4_194_304L
        const val headY: Long = 13_421_773L
        const val headRadius: Long = 5_368_709L
        /** 차체 탐침 원(차체 로컬) — 뒤 범퍼 · 앞 범퍼 · 배. */
        val probeX: List<Long> = listOf(-20_971_520L, 20_971_520L, 0L)
        val probeY: List<Long> = listOf(-1_677_722L, -1_677_722L, -7_046_431L)
        val probeRadius: List<Long> = listOf(3_019_899L, 3_019_899L, 2_516_582L)
        /** 연료 가득 = 30초 = 3,600걸음. */
        const val fuelFull: Int = 3_600
        /** 출발 x = 4 m. */
        const val startX: Long = 67_108_864L
        /** 출발 차체 높이(땅 위 1.12 m) · 바퀴 높이 여유(반지름 + 0.01 m 의 0.01 m). */
        const val startBodyLift: Long = 18_790_482L
        const val startWheelGap: Long = 167_772L

        private fun clamp(v: Long, limit: Long): Long = maxOf(-limit, minOf(limit, v))

        private fun dragWheel(wheel: Wheel) {
            wheel.vx -= HillFixed.fmul(wheel.vx, airDrag)
            wheel.vy -= HillFixed.fmul(wheel.vy, airDrag)
            wheel.psi -= HillFixed.fmul(wheel.psi, rollResistance)
        }

        /** 바퀴 하나의 땅 접촉(위치 보정 · 법선 속도 지우기 · 타이어 마찰). 닿았으면 true. */
        private fun touchGround(wheel: Wheel, terrain: HillTerrain): Boolean {
            val hit = terrain.closest(wheel.x, wheel.y, wheelRadius) ?: return false
            val nx = hit.nx
            val ny = hit.ny
            val corr = HillFixed.fmul(maxOf(hit.depth - slop, 0L), correction)
            wheel.x += HillFixed.fmul(nx, corr)
            wheel.y += HillFixed.fmul(ny, corr)
            val vn = HillFixed.fmul(wheel.vx, nx) + HillFixed.fmul(wheel.vy, ny)
            var jn = 0L
            if (vn < 0L) {
                wheel.vx -= HillFixed.fmul(vn, nx)
                wheel.vy -= HillFixed.fmul(vn, ny)
                jn = -vn
            }
            val tx = ny
            val ty = -nx
            val vt = HillFixed.fmul(wheel.vx, tx) + HillFixed.fmul(wheel.vy, ty)
            val slip = vt - wheel.psi
            val limit = HillFixed.fmul(tireFriction, jn)
            val dvt = maxOf(-limit, minOf(limit, -HillFixed.fmul(slip, third)))
            wheel.vx += HillFixed.fmul(dvt, tx)
            wheel.vy += HillFixed.fmul(dvt, ty)
            wheel.psi -= 2L * dvt
            return true
        }
    }
}
