// MARK: - 아잉 탱크 1:1 — 이동 키 걸쇠(나중 누름 우선 · 실제 눌림 맞추기) · 시험판 구동기(맥 실험 앱이 쓴다)
//
// ── 이동 키 걸쇠 `TankMoveLatch`(12-18 조작 고침의 입력 층 몫) ─────────────────────────────────────────────
// 0.4.6 혼자 판 걸쇠는 눌린 비트를 OR 로만 들고 엔진이 반대끼리를 지웠다(위 + 아래 = 0). 그래서 키 뗌 하나를 잃으면(위가 눌린 채 굳음)
//   ① 아무것도 안 눌러도 위로 가고 ② 아래를 눌러도 위아래가 지워져 안 움직이고 ③ 옆 키만 먹었다 — 대표 제보 셋이 한꺼번에 나온다
//   (인계 `tank-bug/HANDOFF-tank-ctrl-1212.md` 확인된 사실 2). 이 걸쇠는
//   · 반대끼리 둘 다 눌렸으면 **나중에 누른 쪽**만 낸다(굳은 위가 있어도 아래를 누르면 아래로 간다),
//   · `sync(physicallyDown:)` 로 OS 가 알려 준 실제 눌림과 맞춰, 안 눌린 비트를 놓는다(뗌을 잃었을 때의 안전망 — 맥 앱 연결은 남은 일).
//
// ── 시험판 구동기 `TankDuelTrial` ─────────────────────────────────────────────────────────────────────
// **시험판 전용**(대표가 맥에서 혼자 켜 보는 판). 제품 1:1 은 되감기 세션이 엔진을 돌린다 — 제품에 컴퓨터 연습 모드는 없다(#d_ykh6WskGW6Vy).
// 자리 0 = 사람(키 · 마우스), 자리 1 = 연습 상대(`TankDuelTrialBot`) 또는 가만히 선 과녁. 실수(Double)는 틱 쌓기 · 그리기 보간에만 쓴다.

/// 이동 키 걸쇠(누름 · 뗌 → 엔진 이동 비트).
package struct TankMoveLatch: Equatable, Sendable {
    /// 눌린 이동 비트를 누른 순서로(먼저 → 나중).
    package private(set) var held: [Int] = []

    package init() {}

    /// 누름(1 위 · 2 아래 · 4 왼 · 8 오른 가운데 하나). 이미 눌렸으면 '나중 누름'으로 옮긴다(OS 반복은 화면이 걸러 보낸다).
    package mutating func press(_ bit: Int) {
        guard bit == TankInput.up || bit == TankInput.down || bit == TankInput.left || bit == TankInput.right else { return }
        held.removeAll { $0 == bit }
        held.append(bit)
    }

    /// 뗌(여러 비트 — 15 = 넷 다). 멱등.
    package mutating func release(_ bits: Int) { held.removeAll { $0 & bits != 0 } }

    package mutating func releaseAll() { held = [] }

    /// 안전망: 지금 실제로 눌린 비트와 맞춘다 — 안 눌린 비트는 놓는다(뗌을 잃었을 때). 새로 누르지는 않는다.
    package mutating func sync(physicallyDown: Int) { held.removeAll { $0 & physicallyDown == 0 } }

    /// 엔진에 넣을 비트 — 반대끼리(위 · 아래, 왼 · 오른)가 둘 다 눌렸으면 나중에 누른 쪽만.
    package var bits: Int {
        var v = 0
        for b in held { v |= b }
        let vertical = TankInput.up | TankInput.down
        let horizontal = TankInput.left | TankInput.right
        if v & vertical == vertical, let last = held.last(where: { $0 & vertical != 0 }) { v = (v & ~vertical) | last }
        if v & horizontal == horizontal, let last = held.last(where: { $0 & horizontal != 0 }) { v = (v & ~horizontal) | last }
        return v
    }
}

/// 시험판 한 판(사람 자리 0 · 상대 자리 1).
package struct TankDuelTrial: Equatable, Sendable {
    package enum Opponent: Equatable, Sendable {
        /// 연습 상대(시험판 전용).
        case bot(TankDuelTrialBot.Level)
        /// 가만히 선 과녁(조작 손맛만 볼 때).
        case idle
    }

    package static let humanSlot = 0
    /// 한 프레임 최대 dt(초) — 창이 멈췄다 돌아와도 한 번에 최대 3틱.
    package static let maxFrameSeconds = 0.05

    package private(set) var engine: TankDuelEngine
    /// 바로 앞 틱의 상태(그리기 보간용).
    package private(set) var previous: TankDuelEngine
    package private(set) var acc: Double = 0
    package private(set) var frameEvents: TankDuelEvents = []
    package private(set) var frameFx: [TankFx] = []
    package private(set) var latch = TankMoveLatch()
    package private(set) var bot: TankDuelTrialBot?
    /// 마우스가 가리킨 판 위 점(u) — 탱크가 움직여도 그 점을 계속 본다. 폰 막대는 `aimDirection`.
    package private(set) var aimX: Int?
    package private(set) var aimY: Int?
    package private(set) var aimDirection: Int?
    private var pendingFire = 0
    private var pendingMine = 0

    package init(seed: UInt64, mapIndex: Int? = nil, rules: TankDuelRules = .standard, opponent: Opponent = .bot(.normal)) {
        engine = TankDuelEngine(seed: seed, rules: rules, mapIndex: mapIndex)
        previous = engine
        if case .bot(let level) = opponent { bot = TankDuelTrialBot(slot: 1, seed: seed, level: level) }
    }

    // MARK: 입력

    /// 이동 키 누름 · 뗌(비트 1 위 · 2 아래 · 4 왼 · 8 오른). 뗌은 늘 받는다.
    package mutating func key(_ bit: Int, down: Bool) {
        if down { latch.press(bit) } else { latch.release(bit) }
    }

    /// 창 나감 · 키 잃음 · 수식키: 누르고 있던 이동을 놓고 남은 누름을 버린다.
    package mutating func releaseAll() {
        latch.releaseAll()
        pendingFire = 0
        pendingMine = 0
    }

    /// 안전망 — 실제 눌린 이동 비트와 맞춘다(`TankMoveLatch.sync`).
    package mutating func syncKeys(physicallyDown: Int) { latch.sync(physicallyDown: physicallyDown) }

    /// 판 위 한 점(u)을 겨눔(맥 마우스).
    package mutating func aim(atX x: Int, y: Int) {
        aimX = x
        aimY = y
        aimDirection = nil
    }

    /// 방향 번호로 겨눔(폰 막대 · nil = 지금 포탑 그대로).
    package mutating func aim(direction: Int?) {
        aimDirection = direction.map { (($0 % 256) + 256) % 256 }
        aimX = nil
        aimY = nil
    }

    /// 발사 한 번(클릭 · 겨눔 막대 뗌).
    package mutating func pressFire() { pendingFire += 1 }
    /// 지뢰 한 번(스페이스 · 지뢰 단추).
    package mutating func pressMine() { pendingMine += 1 }

    /// 그만두기(ESC 확인 뒤).
    package mutating func resign() {
        engine.resign(Self.humanSlot)
        previous = engine
        acc = 0
    }

    /// 다음 틱 사람 입력(누름은 한 틱에 하나씩).
    package mutating func nextHumanInput() -> TankDuelInput {
        let me = engine.tanks[Self.humanSlot]
        var aim: Int?
        if let x = aimX, let y = aimY {
            aim = TankMath.index(x - me.x, y - me.y, previous: me.aimTarget)
        } else {
            aim = aimDirection
        }
        let fire = pendingFire > 0
        if fire { pendingFire -= 1 }
        let mine = pendingMine > 0
        if mine { pendingMine -= 1 }
        return TankDuelInput(move: latch.bits, aim: aim, fire: fire, mine: mine)
    }

    // MARK: 프레임

    /// 프레임 하나: dt 를 0.05초로 자르고 `acc += dt × 60`, `acc ≥ 1` 인 동안 한 틱.
    package mutating func step(dt: Double) {
        frameEvents = []
        frameFx = []
        guard !engine.isFinished else { return }
        let d = dt.isFinite ? min(max(dt, 0), Self.maxFrameSeconds) : 0
        acc += d * Double(TankConst.ticksPerSecond)
        while acc >= 1 {
            previous = engine
            let human = nextHumanInput()
            var other = TankDuelInput.none
            if var b = bot {
                other = b.input(engine)
                bot = b
            }
            engine.step(human, other)
            frameEvents.formUnion(engine.events)
            frameFx += engine.fx
            acc -= 1
            if engine.isFinished {
                acc = 0
                break
            }
        }
    }

    package var hud: TankDuelHUD { TankDuelHUD(engine: engine, mySlot: Self.humanSlot) }

    /// 탱크의 그리기 위치(판 u, 보간). 판을 다시 놓은 틱은 보간하지 않는다.
    package func drawPosition(slot: Int) -> (x: Double, y: Double) {
        let now = engine.tanks[slot]
        guard previous.round == engine.round, slot < previous.tanks.count else { return (Double(now.x), Double(now.y)) }
        let before = previous.tanks[slot]
        return (Double(before.x) + Double(now.x - before.x) * acc, Double(before.y) + Double(now.y - before.y) * acc)
    }

    /// 포탄의 그리기 위치(같은 id 를 앞 틱에서 찾아 보간 — 새 포탄은 지금 자리).
    package func drawPosition(shellID: Int) -> (x: Double, y: Double)? {
        guard let now = engine.shells.first(where: { $0.id == shellID }) else { return nil }
        guard previous.round == engine.round, let before = previous.shells.first(where: { $0.id == shellID }) else {
            return (Double(now.x), Double(now.y))
        }
        return (Double(before.x) + Double(now.x - before.x) * acc, Double(before.y) + Double(now.y - before.y) * acc)
    }
}
