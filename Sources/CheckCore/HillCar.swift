// MARK: - 아잉 언덕 드라이브 — 차(강체 차체 1 + 바퀴 2 + 서스펜션) 한 걸음
//
// 설계서 §3.6 · §3.7 그대로다. 정본은 시제품 `proto/hillsim.py` 의 `Car.step` — 곱하는 순서 · 괄호 · 갱신 차례(바퀴 둘을
// **차례로** 돌며 차체 속도 · 각속도를 바로 고친다)까지 같아야 세 기기 비트가 같다. 이 값만으로 결정적이다: 같은 지형 ·
// 같은 입력 열이면 언제나 같은 상태(시험 `HillEngineTests` 의 결정성 대본 해시 5b0d4014e643edba).
//
// 좌표: x 앞(오른쪽) · y 위. 속도는 **m/걸음**, 각속도는 **rad/걸음**(Q24) — 위치 갱신이 덧셈뿐이다. 각 `a` 는 한 바퀴 2^24.
// 한 걸음 = 1/120초.
//
// ⚠️ `vmaxPerStep`(20 m/s) 은 서버 시간 하한(`minigame_min_seconds('hill')` = 거리 × 0.045초) 의 뿌리다(설계서 §2.5 · §7).
// 바꾸면 서버 식도 같이 바꾼다. 나머지 손맛 값(모터 · 반작용 · 공중 기울이기 · 마찰 · 스프링) 은 서버와 무관하다 — 다만
// 바꾸면 골든이 바뀌므로 `hillPhysicsVersion` 을 올리고 1:1 문을 다시 맞춘다.

package struct HillCar: Equatable, Sendable {
    /// 물리 판 번호(서버 1:1 판 행의 physics_version). 아래 상수 · 걸음 차례를 바꾸면 올린다.
    package static let hillPhysicsVersion = 1

    // MARK: 상수(원시 Q24 — 설계서 §3.6 표의 '원시' 열 그대로)

    /// 중력/걸음² (9.8 · dt²).
    package static let gravityPerStep: Int64 = 11_418
    /// 차체 질량 역수(1/100 kg) · 관성 역수(1/55).
    package static let invBodyMass: Int64 = 167_772
    package static let invBodyInertia: Int64 = 305_040
    /// 바퀴 질량 역수(1/10 kg).
    package static let invWheelMass: Int64 = 1_677_722
    /// 바퀴 반지름 0.42 m.
    package static let wheelRadius: Int64 = 7_046_431
    /// 매달림 점(차체 로컬) — 뒤 (−0.95, −0.30) · 앞 (0.95, −0.30) m.
    package static let rearAnchorX: Int64 = -15_938_355
    package static let frontAnchorX: Int64 = 15_938_355
    package static let anchorY: Int64 = -5_033_165
    /// 쉼 길이 0.40 m(바퀴 중심 로컬 y = 매달림 y − 0.40).
    package static let restLength: Int64 = 6_710_886
    /// 움직임 한계(매달림 점 기준 바퀴 로컬 y) −0.58 · −0.18 m. 넘으면 범퍼 스프링.
    package static let travelMin: Int64 = -9_730_785
    package static let travelMax: Int64 = -3_019_899
    /// 세로 스프링 · 감쇠(9,000·dt² · 420·dt), 가로 스프링 · 감쇠(50,000·dt² · 600·dt), 범퍼(60,000·dt²).
    package static let springY: Int64 = 10_485_760
    package static let damperY: Int64 = 58_720_256
    package static let springX: Int64 = 58_254_222
    package static let damperX: Int64 = 83_886_080
    package static let bumpStop: Int64 = 69_905_067
    /// 타이어 마찰 0.95.
    package static let tireFriction: Int64 = 15_938_355
    /// 모터 최고 테두리 속도 14 m/s · dt, 모터 가속 70 m/s² · dt², 브레이크 70 m/s² · dt².
    package static let rimSpeedMax: Int64 = 1_957_342
    package static let motorAccel: Int64 = 81_556
    package static let brakeDecel: Int64 = 81_556
    /// 뒤로 가속 25 m/s² · dt², 뒤로 최고 5 m/s · dt.
    package static let reverseAccel: Int64 = 29_127
    package static let reverseSpeedMax: Int64 = 699_051
    /// 모터 반작용 0.16(바퀴당) — 땅에서 가속하면 앞이 들린다.
    package static let motorReaction: Int64 = 2_684_355
    /// 공중 기울이기 16 rad/s² · dt², 상한 5 rad/s · dt.
    package static let airTiltAccel: Int64 = 18_641
    package static let airTiltMax: Int64 = 699_051
    /// 굴림 저항(ψ 에만) 0.15/s · dt, 공기 끌림 0.05/s · dt, 각속도 감쇠 0.4/s · dt.
    package static let rollResistance: Int64 = 20_972
    package static let airDrag: Int64 = 6_991
    package static let angularDamping: Int64 = 55_924
    /// 최고 속도 20 m/s · dt(가로). **서버 시간 하한의 뿌리**(머리 주석). 세로 상한은 1.5배.
    package static let vmaxPerStep: Int64 = 2_796_203
    package static let vyMaxPerStep: Int64 = 4_194_304
    /// 겹침 허용 0.005 m · 보정 비율 0.5.
    package static let slop: Int64 = 83_886
    package static let correction: Int64 = 8_388_608
    /// 차체 마찰 0.5.
    package static let bodyFriction: Int64 = 8_388_608
    /// 1/3 — 타이어 미끄럼 보정.
    package static let third: Int64 = 5_592_405
    /// 머리 감지 원(차체 로컬) 중심 (−0.25, 0.80) · 반지름 0.32 m. 땅에 닿으면 넘어짐.
    package static let headX: Int64 = -4_194_304
    package static let headY: Int64 = 13_421_773
    package static let headRadius: Int64 = 5_368_709
    /// 차체 탐침 원(차체 로컬) — 뒤 범퍼 · 앞 범퍼 · 배.
    package static let probeX: [Int64] = [-20_971_520, 20_971_520, 0]
    package static let probeY: [Int64] = [-1_677_722, -1_677_722, -7_046_431]
    package static let probeRadius: [Int64] = [3_019_899, 3_019_899, 2_516_582]
    /// 연료 가득 = 30초 = 3,600걸음.
    package static let fuelFull = 3_600
    /// 출발 x = 4 m.
    package static let startX: Int64 = 67_108_864
    /// 출발 차체 높이(땅 위 1.12 m) · 바퀴 높이 여유(반지름 + 0.01 m 의 0.01 m).
    package static let startBodyLift: Int64 = 18_790_482
    package static let startWheelGap: Int64 = 167_772

    // MARK: 값 타입

    /// 바퀴 하나(점 질량 + 테두리 속도 ψ).
    package struct Wheel: Equatable, Sendable {
        package var x: Int64
        package var y: Int64
        package var vx: Int64
        package var vy: Int64
        /// 테두리 속도(m/걸음). 모터 · 브레이크가 바꾸고, 땅 마찰이 차 속도와 맞춘다.
        package var psi: Int64

        package init(x: Int64, y: Int64, vx: Int64 = 0, vy: Int64 = 0, psi: Int64 = 0) {
            self.x = x
            self.y = y
            self.vx = vx
            self.vy = vy
            self.psi = psi
        }
    }

    // MARK: 상태(설계서 이름 그대로 — 옮겨 쓰기 쉽게)

    /// 차체 중심 위치 · 속도(m/걸음).
    package var cx: Int64
    package var cy: Int64
    package var cvx: Int64
    package var cvy: Int64
    /// 차체 각(한 바퀴 2^24, 반시계 +) · 각속도(rad/걸음).
    package var a: Int64
    package var w: Int64
    /// 뒤 바퀴(시제품 `wh[0]`) · 앞 바퀴(`wh[1]`).
    package var rear: Wheel
    package var front: Wheel
    /// 남은 연료(걸음). 0 이면 가속 · 뒤로 가기 · 공중 젖히기가 안 듣는다.
    package var fuel: Int
    /// 차체 중심 x 의 최댓값(한 걸음에 `vmaxPerStep` 까지만 는다 — 거리 ≤ 20 m/s × 시간 이 구조적으로 참).
    package var maxX: Int64
    /// 출발 x(거리의 0).
    package var originX: Int64
    /// 지난 걸음 바퀴 접촉 결과(둘 다 안 닿음).
    package var airborne: Bool
    /// 머리 감지 원이 땅에 닿은 적이 있다(한 번 서면 `placeUpright` 전까지 안 내려간다).
    package var crashed: Bool
    /// 이 차가 돈 걸음 수.
    package var tick: Int
    /// 지난 걸음에 땅에 닿은 바퀴 수(0…2).
    package var contacts: Int

    // MARK: 만들기

    /// 출발 상태(설계서 §3.6 '출발 상태'): 차체 = 땅 + 1.12 m, 바퀴 = (x ± 0.95 m, 땅 + 반지름 + 0.01 m), 나머지 0, 연료 가득.
    package init(terrain: HillTerrain, startX: Int64 = HillCar.startX) {
        let gy = terrain.ground(at: startX)
        cx = startX
        cy = gy + Self.startBodyLift
        cvx = 0
        cvy = 0
        a = 0
        w = 0
        rear = Wheel(x: startX + Self.rearAnchorX, y: gy + Self.wheelRadius + Self.startWheelGap)
        front = Wheel(x: startX + Self.frontAnchorX, y: gy + Self.wheelRadius + Self.startWheelGap)
        fuel = Self.fuelFull
        maxX = startX
        originX = startX
        airborne = false
        crashed = false
        tick = 0
        contacts = 0
    }

    /// 1:1 재출발(설계서 §9.1): x 에서 **똑바로**(각 0) · 속도 0 · ψ 0 으로 다시 세운다. 연료 · `maxX` · 출발 x · 걸음 수는 그대로.
    /// 비탈에서 바퀴가 땅에 박히지 않게 차체 높이는 바퀴 둘과 가운데 중 **가장 높은 땅** 기준이다(평지면 출발 상태와 같다).
    package mutating func placeUpright(at x: Int64, terrain: HillTerrain) {
        let gy = max(terrain.ground(at: x + Self.rearAnchorX), terrain.ground(at: x), terrain.ground(at: x + Self.frontAnchorX))
        cx = x
        cy = gy + Self.startBodyLift
        cvx = 0
        cvy = 0
        a = 0
        w = 0
        rear = Wheel(x: x + Self.rearAnchorX, y: gy + Self.wheelRadius + Self.startWheelGap)
        front = Wheel(x: x + Self.frontAnchorX, y: gy + Self.wheelRadius + Self.startWheelGap)
        airborne = false
        crashed = false
        contacts = 0
    }

    // MARK: 파생

    /// 간 거리(정수 m, 내림) = (maxX − 출발 x) >> 24.
    package var distanceMeters: Int { Int((maxX - originX) >> 24) }

    /// 차체 로컬 → 세계 회전(지금 각).
    package func rotated(_ lx: Int64, _ ly: Int64) -> (x: Int64, y: Int64) {
        let c = HillFixed.dirX(a)
        let s = HillFixed.dirY(a)
        return (HillFixed.fmul(lx, c) - HillFixed.fmul(ly, s), HillFixed.fmul(lx, s) + HillFixed.fmul(ly, c))
    }

    /// 상태 지문 재료(설계서 §3.10 해시 순서): cx, cy, cvx, cvy, a, w, fuel, maxX, 뒤(x,y,vx,vy,ψ), 앞(…).
    package var fingerprintFields: [Int64] {
        [cx, cy, cvx, cvy, a, w, Int64(fuel), maxX,
         rear.x, rear.y, rear.vx, rear.vy, rear.psi,
         front.x, front.y, front.vx, front.vy, front.psi]
    }

    // MARK: 한 걸음

    /// 1/120초 한 걸음(설계서 §3.7 1) ~ 11) 그대로).
    ///
    /// - `burnsFuel`: false 면 이 걸음 연료를 안 준다(끝 연출 · 1:1 넘어짐 멈춤 — 입력이 없어 물리는 같다).
    /// - `tracksDistance`: false 면 `maxX` 를 안 올린다(점수가 굳은 뒤).
    /// `airTilt` — 묘기 코스(12-18)는 공중 돌기를 빠르게 한다(가속 · 상한). nil 이면 맥 0.4.6 값 그대로.
    package mutating func step(gas: Bool, brake: Bool, terrain: HillTerrain, burnsFuel: Bool = true, tracksDistance: Bool = true,
                               airTilt: (accel: Int64, max: Int64)? = nil) {
        let tiltAccel = airTilt?.accel ?? Self.airTiltAccel
        let tiltMax = airTilt?.max ?? Self.airTiltMax
        let throttle: Int64 = (gas ? 1 : 0) - (brake ? 1 : 0)
        tick += 1
        if burnsFuel && fuel > 0 { fuel -= 1 }
        let powered = fuel > 0

        // 1) 모터 · 브레이크(바퀴 테두리 속도) + 반작용(지난 걸음 접촉 기준). 뒤 → 앞 차례.
        var wheel = rear
        driveWheel(&wheel, throttle: throttle, powered: powered)
        rear = wheel
        wheel = front
        driveWheel(&wheel, throttle: throttle, powered: powered)
        front = wheel

        // 2) 공중 기울이기: 가속 = 뒤로 젖히기(+), 브레이크 = 앞으로 숙이기(−).
        if airborne && throttle != 0 && (powered || throttle < 0) {
            let nw = w + throttle * tiltAccel
            if abs(nw) <= tiltMax || abs(nw) < abs(w) {
                w = nw
            } else if abs(w) <= tiltMax {
                w = max(-tiltMax, min(tiltMax, nw))
            }
        }

        // 3) 중력.
        cvy -= Self.gravityPerStep
        rear.vy -= Self.gravityPerStep
        front.vy -= Self.gravityPerStep

        // 4) 서스펜션 — 각은 이 걸음 처음 값으로 고정, 차체 속도 · 각속도는 바퀴마다 바로 고친다(뒤 → 앞 차례).
        let c = HillFixed.dirX(a)
        let s = HillFixed.dirY(a)
        wheel = rear
        suspend(&wheel, anchorX: Self.rearAnchorX, c: c, s: s)
        rear = wheel
        wheel = front
        suspend(&wheel, anchorX: Self.frontAnchorX, c: c, s: s)
        front = wheel

        // 5) 끌림 · 감쇠.
        cvx -= HillFixed.fmul(cvx, Self.airDrag)
        cvy -= HillFixed.fmul(cvy, Self.airDrag)
        w -= HillFixed.fmul(w, Self.angularDamping)
        Self.dragWheel(&rear)
        Self.dragWheel(&front)

        // 6) 속도 상한(가로 vmax, 세로 1.5배).
        cvx = Self.clamp(cvx, Self.vmaxPerStep)
        cvy = Self.clamp(cvy, Self.vyMaxPerStep)
        rear.vx = Self.clamp(rear.vx, Self.vmaxPerStep)
        rear.vy = Self.clamp(rear.vy, Self.vyMaxPerStep)
        front.vx = Self.clamp(front.vx, Self.vmaxPerStep)
        front.vy = Self.clamp(front.vy, Self.vyMaxPerStep)

        // 7) 위치 적분.
        cx += cvx
        cy += cvy
        a = (a + HillFixed.fmul(w, HillFixed.radiansToTurnUnits)) & HillFixed.turnMask
        rear.x += rear.vx
        rear.y += rear.vy
        front.x += front.vx
        front.y += front.vy

        // 8) 바퀴 접촉.
        var touching = 0
        if Self.touchGround(&rear, terrain: terrain) { touching += 1 }
        if Self.touchGround(&front, terrain: terrain) { touching += 1 }
        contacts = touching
        airborne = touching == 0

        // 9) 차체 탐침(뒤 범퍼 · 앞 범퍼 · 배).
        for p in 0..<Self.probeX.count {
            probe(localX: Self.probeX[p], localY: Self.probeY[p], radius: Self.probeRadius[p], terrain: terrain)
        }

        // 10) 머리 감지.
        let head = rotated(Self.headX, Self.headY)
        if terrain.closest(cx: cx + head.x, cy: cy + head.y, radius: Self.headRadius) != nil {
            crashed = true
        }

        // 11) 거리(상한 붙은 최고 x).
        if tracksDistance {
            let cand = min(cx, maxX + Self.vmaxPerStep)
            if cand > maxX { maxX = cand }
        }
    }

    // MARK: 한 걸음 — 조각

    private mutating func driveWheel(_ wheel: inout Wheel, throttle: Int64, powered: Bool) {
        let psi = wheel.psi
        var d: Int64 = 0
        if throttle > 0 && powered {
            if psi < Self.rimSpeedMax { d = min(Self.motorAccel, Self.rimSpeedMax - psi) }
        } else if throttle < 0 {
            if psi > 0 {
                d = -min(Self.brakeDecel, psi)
            } else if psi > -Self.reverseSpeedMax && powered {
                d = -min(Self.reverseAccel, psi + Self.reverseSpeedMax)
            }
        }
        wheel.psi = psi + d
        if !airborne { w += HillFixed.fmul(Self.motorReaction, d) }
    }

    private mutating func suspend(_ wheel: inout Wheel, anchorX ax: Int64, c: Int64, s: Int64) {
        let ay = Self.anchorY
        let rx = HillFixed.fmul(ax, c) - HillFixed.fmul(ay, s)
        let ry = HillFixed.fmul(ax, s) + HillFixed.fmul(ay, c)
        let dx = wheel.x - (cx + rx)
        let dy = wheel.y - (cy + ry)
        let lx = HillFixed.fmul(dx, c) + HillFixed.fmul(dy, s)
        let ly = -HillFixed.fmul(dx, s) + HillFixed.fmul(dy, c)
        let avx = cvx - HillFixed.fmul(w, ry)
        let avy = cvy + HillFixed.fmul(w, rx)
        let rvx = wheel.vx - avx
        let rvy = wheel.vy - avy
        let lvx = HillFixed.fmul(rvx, c) + HillFixed.fmul(rvy, s)
        let lvy = -HillFixed.fmul(rvx, s) + HillFixed.fmul(rvy, c)
        let px = -HillFixed.fmul(Self.springX, lx) - HillFixed.fmul(Self.damperX, lvx)
        var py = -HillFixed.fmul(Self.springY, ly + Self.restLength) - HillFixed.fmul(Self.damperY, lvy)
        if ly > Self.travelMax {
            py -= HillFixed.fmul(Self.bumpStop, ly - Self.travelMax)
        } else if ly < Self.travelMin {
            py -= HillFixed.fmul(Self.bumpStop, ly - Self.travelMin)
        }
        let forceX = HillFixed.fmul(px, c) - HillFixed.fmul(py, s)
        let forceY = HillFixed.fmul(px, s) + HillFixed.fmul(py, c)
        wheel.vx += HillFixed.fmul(forceX, Self.invWheelMass)
        wheel.vy += HillFixed.fmul(forceY, Self.invWheelMass)
        cvx -= HillFixed.fmul(forceX, Self.invBodyMass)
        cvy -= HillFixed.fmul(forceY, Self.invBodyMass)
        w -= HillFixed.fmul(HillFixed.fmul(rx, forceY) - HillFixed.fmul(ry, forceX), Self.invBodyInertia)
    }

    private static func dragWheel(_ wheel: inout Wheel) {
        wheel.vx -= HillFixed.fmul(wheel.vx, airDrag)
        wheel.vy -= HillFixed.fmul(wheel.vy, airDrag)
        wheel.psi -= HillFixed.fmul(wheel.psi, rollResistance)
    }

    @inline(__always)
    private static func clamp(_ v: Int64, _ limit: Int64) -> Int64 { max(-limit, min(limit, v)) }

    /// 바퀴 하나의 땅 접촉(위치 보정 · 법선 속도 지우기 · 타이어 마찰). 닿았으면 true.
    private static func touchGround(_ wheel: inout Wheel, terrain: HillTerrain) -> Bool {
        guard let hit = terrain.closest(cx: wheel.x, cy: wheel.y, radius: wheelRadius) else { return false }
        let nx = hit.nx
        let ny = hit.ny
        let corr = HillFixed.fmul(max(hit.depth - slop, 0), correction)
        wheel.x += HillFixed.fmul(nx, corr)
        wheel.y += HillFixed.fmul(ny, corr)
        let vn = HillFixed.fmul(wheel.vx, nx) + HillFixed.fmul(wheel.vy, ny)
        var jn: Int64 = 0
        if vn < 0 {
            wheel.vx -= HillFixed.fmul(vn, nx)
            wheel.vy -= HillFixed.fmul(vn, ny)
            jn = -vn
        }
        let tx = ny
        let ty = -nx
        let vt = HillFixed.fmul(wheel.vx, tx) + HillFixed.fmul(wheel.vy, ty)
        let slip = vt - wheel.psi
        let limit = HillFixed.fmul(tireFriction, jn)
        let dvt = max(-limit, min(limit, -HillFixed.fmul(slip, third)))
        wheel.vx += HillFixed.fmul(dvt, tx)
        wheel.vy += HillFixed.fmul(dvt, ty)
        wheel.psi -= 2 * dvt
        return true
    }

    /// 차체 탐침 원 하나: 닿으면 위치 보정(병진만) + 법선 충격량 + 마찰 충격량(|jt| ≤ 0.5·j).
    private mutating func probe(localX: Int64, localY: Int64, radius: Int64, terrain: HillTerrain) {
        let r = rotated(localX, localY)
        let rx = r.x
        let ry = r.y
        guard let hit = terrain.closest(cx: cx + rx, cy: cy + ry, radius: radius) else { return }
        let nx = hit.nx
        let ny = hit.ny
        let corr = HillFixed.fmul(max(hit.depth - Self.slop, 0), Self.correction)
        cx += HillFixed.fmul(nx, corr)
        cy += HillFixed.fmul(ny, corr)
        var vpx = cvx - HillFixed.fmul(w, ry)
        var vpy = cvy + HillFixed.fmul(w, rx)
        let vn = HillFixed.fmul(vpx, nx) + HillFixed.fmul(vpy, ny)
        guard vn < 0 else { return }
        let rn = HillFixed.fmul(rx, ny) - HillFixed.fmul(ry, nx)
        let k = Self.invBodyMass + HillFixed.fmul(HillFixed.fmul(rn, rn), Self.invBodyInertia)
        let j = HillFixed.fdivq(-vn, k)
        cvx += HillFixed.fmul(HillFixed.fmul(j, nx), Self.invBodyMass)
        cvy += HillFixed.fmul(HillFixed.fmul(j, ny), Self.invBodyMass)
        w += HillFixed.fmul(HillFixed.fmul(rn, j), Self.invBodyInertia)
        let tx = ny
        let ty = -nx
        vpx = cvx - HillFixed.fmul(w, ry)
        vpy = cvy + HillFixed.fmul(w, rx)
        let vt = HillFixed.fmul(vpx, tx) + HillFixed.fmul(vpy, ty)
        let rt = HillFixed.fmul(rx, ty) - HillFixed.fmul(ry, tx)
        let kt = Self.invBodyMass + HillFixed.fmul(HillFixed.fmul(rt, rt), Self.invBodyInertia)
        var jt = HillFixed.fdivq(-vt, kt)
        let limit = HillFixed.fmul(Self.bodyFriction, j)
        jt = max(-limit, min(limit, jt))
        cvx += HillFixed.fmul(HillFixed.fmul(jt, tx), Self.invBodyMass)
        cvy += HillFixed.fmul(HillFixed.fmul(jt, ty), Self.invBodyMass)
        w += HillFixed.fmul(HillFixed.fmul(rt, jt), Self.invBodyInertia)
    }
}
