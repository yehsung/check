// MARK: - 아잉 탱크 — 화면 쪽 구동기(틱 쌓기 · 입력 걸쇠 · 판 좌표 · 점수 글자)
//
// 설계서 SPEC-v0.1 §2.1(논리 좌표) · §7(조작) · §8.1(점수 글자) · §9.2(고정 틱). 규칙 상태는 `TankEngine` 하나뿐이고
// 이 파일의 실수(Double)는 틱 쌓기 · 그리기 보간 · 마우스/막대 좌표 → 정수 변환에만 쓴다(규칙에는 안 들어간다).
// 소스에 '1/60' 꼴 글자를 쓰지 않는다 — `TankConst.ticksPerSecond` 정수.

/// 놀이 하나를 돌리는 구동기. 화면(맥 잎 뷰 · 폰 캔버스)이 프레임마다 `step(dt:)` 를 부른다.
package struct TankGame: Equatable, Sendable {
    package private(set) var engine: TankEngine
    /// 바로 앞 틱의 상태(그리기 보간용 — 틱이 돌기 전 복사본).
    package private(set) var previous: TankEngine
    /// 쌓인 틱(0 ≤ acc < 1 이 그리기 보간 비율).
    package private(set) var acc: Double = 0
    /// 이번 프레임에 돈 틱들의 사건 합.
    package private(set) var frameEvents: TankEvents = []
    /// 이번 프레임에 돈 틱들의 그림 효과.
    package private(set) var frameFx: [TankFx] = []

    // 입력 걸쇠
    /// 누르고 있는 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른).
    package var moveBits = 0
    /// 겨눔 방향 번호(없으면 지금 포탑 그대로).
    package var aim: Int?
    private var pendingFire = 0
    private var pendingMine = 0

    /// 한 프레임 최대 dt(초) — 창이 멈췄다 돌아와도 한 번에 최대 3틱(순간이동 없음, 대신 느려진다).
    package static let maxFrameSeconds = 0.05

    package init(seed: UInt64, startStage: Int = 1) {
        engine = TankEngine(seed: seed, startStage: startStage)
        previous = engine
    }

    package init(engine: TankEngine) {
        self.engine = engine
        previous = engine
    }

    package mutating func start() {
        engine.start()
        previous = engine
        acc = 0
    }

    /// 발사 한 번(클릭 · 겨눔 막대 뗌). 다음 틱에 발사 비트로 나간다.
    package mutating func pressFire() { pendingFire += 1 }
    /// 지뢰 한 번(스페이스 · 지뢰 단추).
    package mutating func pressMine() { pendingMine += 1 }

    /// 정지 · 창 나감: 누르고 있던 이동을 놓고 남은 누름을 버린다.
    package mutating func releaseAll() {
        moveBits = 0
        pendingFire = 0
        pendingMine = 0
    }

    /// 다음 틱에 넣을 입력 정수(누름은 한 틱에 하나씩만 꺼낸다).
    package mutating func nextInput() -> Int {
        var v = moveBits & 15
        if let aim { v |= (((aim % 256) + 256) % 256) << 4 | TankInput.aimValid }
        if pendingFire > 0 {
            v |= TankInput.fire
            pendingFire -= 1
        }
        if pendingMine > 0 {
            v |= TankInput.mine
            pendingMine -= 1
        }
        return v
    }

    /// 프레임 하나: dt 를 0.05초로 자르고 `acc += dt × 60`, `acc ≥ 1` 인 동안 한 틱.
    package mutating func step(dt: Double) {
        frameEvents = []
        frameFx = []
        guard engine.phase != .ready && engine.phase != .result else { return }
        // NaN · 무한 dt 는 0 으로 — NaN 이 acc 에 한 번 들어가면 `acc >= 1` 이 영영 거짓이라 놀이가 멈춘다.
        let d = dt.isFinite ? min(max(dt, 0), Self.maxFrameSeconds) : 0
        acc += d * Double(TankConst.ticksPerSecond)
        while acc >= 1 {
            previous = engine
            engine.tick(nextInput())
            frameEvents.formUnion(engine.events)
            frameFx += engine.fx
            acc -= 1
            if engine.phase == .result {
                acc = 0
                break
            }
        }
    }

    /// 그만두기 등 — 지금 점수로 끝.
    package mutating func interrupt() {
        engine.interrupt()
        previous = engine
        acc = 0
    }

    /// 슬롯의 그리기 위치(판 u, 보간). 단계가 바뀐 틱(판 다시 놓기)은 보간하지 않는다.
    package func drawPosition(slot: Int) -> (x: Double, y: Double) {
        let now = engine.tanks[slot]
        guard previous.stage == engine.stage, previous.attempt == engine.attempt, slot < previous.tanks.count else {
            return (Double(now.x), Double(now.y))
        }
        let before = previous.tanks[slot]
        return (Double(before.x) + (Double(now.x - before.x)) * acc, Double(before.y) + (Double(now.y - before.y)) * acc)
    }

    /// 포탄의 그리기 위치(같은 id 를 앞 틱에서 찾아 보간 — 새 포탄은 지금 자리).
    package func drawPosition(shellID: Int) -> (x: Double, y: Double)? {
        guard let now = engine.shells.first(where: { $0.id == shellID }) else { return nil }
        guard previous.stage == engine.stage, previous.attempt == engine.attempt,
              let before = previous.shells.first(where: { $0.id == shellID }) else { return (Double(now.x), Double(now.y)) }
        return (Double(before.x) + Double(now.x - before.x) * acc, Double(before.y) + Double(now.y - before.y) * acc)
    }
}

/// 판 좌표(u) ↔ 미니게임 공용 논리 판(292×302) 좌표(§2.1): 판 원점 (3, 30), 1칸 = 22 논리pt.
package enum TankBoardGeometry {
    package static let originX = 3.0
    package static let originY = 30.0
    package static let cellPoints = 22.0
    /// 판 크기(논리pt) 286 × 242.
    package static let boardWidth = cellPoints * Double(TankConst.cols)
    package static let boardHeight = cellPoints * Double(TankConst.rows)

    package static func logical(x: Double, y: Double) -> (x: Double, y: Double) {
        (originX + x * cellPoints / Double(TankConst.cell), originY + y * cellPoints / Double(TankConst.cell))
    }

    /// 실수 → 정수 변환의 한계(±2²⁴ u ≈ 판 1,260개 너비). 방향 함수의 곱셈(× 65536)이 64비트 안에 머물고 `Int(무한)` 으로 죽지 않게.
    package static let unitLimit = 1 << 24

    /// 실수 → 정수(0 쪽 버림). NaN 은 0, 무한 · 아주 큰 값은 ±`unitLimit` 로 자른다.
    package static func clampedInt(_ v: Double) -> Int {
        guard !v.isNaN else { return 0 }
        let limit = Double(unitLimit)
        return Int(min(max(v, -limit), limit).rounded(.towardZero))
    }

    /// 논리 좌표 → 판 u(정수, 0 쪽 버림). 판 밖도 그대로 돌려준다(겨눔은 방향만 쓴다 — ±2²⁴ 에서 자름).
    package static func units(x: Double, y: Double) -> (x: Int, y: Int) {
        (clampedInt((x - originX) * Double(TankConst.cell) / cellPoints),
         clampedInt((y - originY) * Double(TankConst.cell) / cellPoints))
    }

    /// 내 탱크에서 논리 좌표 한 점으로 가는 방향 번호(맥 마우스 겨눔). 같은 점이면 `previous`.
    package static func aimIndex(fromTank tank: TankUnit, toLogical x: Double, _ y: Double, previous: Int) -> Int {
        let u = units(x: x, y: y)
        return TankMath.index(u.x - tank.x, u.y - tank.y, previous: previous)
    }

    /// 폰 이동 막대 → 8방향 이동 비트. 막대 반지름의 30% 안은 멈춤. 8방향 자르기는 엔진과 같은 정수 방향 함수.
    package static func stickMoveBits(dx: Double, dy: Double, radius: Double, deadZone: Double = 0.30) -> Int {
        guard radius > 0, dx * dx + dy * dy > (radius * deadZone) * (radius * deadZone) else { return 0 }
        let k = TankMath.index(clampedInt(dx * 1024), clampedInt(dy * 1024), previous: 0)
        let octant = ((k + 16) % 256) / 32   // 0 오른 · 1 오른아래 · 2 아래 · … · 7 오른위
        let table = [TankInput.right, TankInput.right | TankInput.down, TankInput.down, TankInput.down | TankInput.left,
                     TankInput.left, TankInput.left | TankInput.up, TankInput.up, TankInput.up | TankInput.right]
        return table[octant]
    }

    /// 폰 겨눔 막대 → 방향 번호(25% 안이면 nil = 지금 포탑).
    package static func stickAim(dx: Double, dy: Double, radius: Double, deadZone: Double = 0.25) -> Int? {
        guard radius > 0, dx * dx + dy * dy > (radius * deadZone) * (radius * deadZone) else { return nil }
        return TankMath.index(clampedInt(dx * 1024), clampedInt(dy * 1024), previous: 0)
    }
}

/// 점수 · 시간 글자(§8.1 · §6 — v0.2 낱말 '판').
package enum TankScoreText {
    /// '13번째 판 · 1:23.4'. 0 점이면 '0번째 판'이 아니라 빈 기록 글자.
    package static func score(_ score: Int) -> String {
        let d = TankConst.decode(score: score)
        guard d.stage > 0 else { return "깬 판 없음" }
        return "\(d.stage)번째 판 · \(clock(deciseconds: d.deciseconds))"
    }

    /// 0.1초 → 'm:ss.d'.
    package static func clock(deciseconds ds: Int) -> String {
        let m = ds / 600
        let s = (ds % 600) / 10
        let d = ds % 10
        return "\(m):\(s < 10 ? "0" : "")\(s).\(d)"
    }

    /// 판 시간(틱) → 'm:ss.d'.
    package static func clock(ticks: Int) -> String { clock(deciseconds: ticks / 6) }

    /// 'N번째 판'.
    package static func stageName(_ n: Int) -> String { "\(n)번째 판" }
}
