// MARK: - 아잉 박치기 축구 — 연습 한 판 구동(화면 쪽 한 겹 · 맥 먼저, 아이폰이 같은 값을 쓴다)
//
// 연습(RULES §3): 컴퓨터 살구 아잉과 한 경기 · 쉬움 · 보통 · 어려움 · 순위 · 루비 · 서버 · 기록 없음. 이 값 하나가 연습 화면의 전부다:
//   · **프레임 → 정수 걸음**: 프레임 사이 나노초(정수)를 `× 120` 으로 쌓아 10⁹ 마다 한 걸음(1/120초). 한 프레임은 1/30초로 자르고
//     최대 4걸음(설계서 v0.1 §5.1 — 창이 멈췄다 돌아와도 순간이동하지 않는다). 실수는 그리기 보간에만 쓴다 — 걸음의 결과는 엔진
//     `tick(inputL:inputR:)` 이 정하고, 이 구동은 '언제 몇 걸음'만 정한다(시험이 같은 입력 · 같은 씨앗의 직접 구동과 지문을 맞춘다).
//   · **누르고 있기 · 새 누름**: `BumpSoccerInputLatch` 그대로 — 새 누름(점프 · 차기)은 한 프레임에 걸음이 여럿이어도 첫 걸음에만.
//   · **정지**: 창이 키를 잃거나 ESC → `pause()`(눌림을 모두 놓는다 · 걸음 없음) → [이어하기] `resume()` → 3-2-1(3초, 걸음 없음) → 판.
//     정지 상한은 없다(잃을 점수가 없다 — RULES §3).
//   · **연출 표지**: 차기 번쩍 · 머리 받기 고리 · 밀치기 별 · 골 · 연장 · 킥오프('나 ▼' 1초) — 엔진 사건(`lastEvents`)에서 읽어 걸음 번호와 함께
//     적는다. 그림은 이 표지와 엔진 값만 보고 그린다(엔진 밖 · 지문 밖).
// 서버 · 디스크를 만지지 않는다. 마지막 세기 기억은 화면 쪽(맥 `UserDefaults`) 일이다.

import Foundation

/// 연습 판의 화면 단계.
package enum BumpSoccerPracticeStage: Equatable, Sendable {
    /// 판이 돈다(엔진 시작 연출 · 골 연출 포함).
    case playing
    /// 정지 — 불투명 가림막 · 걸음 없음.
    case paused
    /// [이어하기] 뒤 3-2-1. 남은 나노초.
    case resuming(nanosLeft: Int64)
    /// 엔진이 끝냈다 — 결과 카드.
    case finished
}

/// 그리기용 자세(엔진 pt · y 위로 +). 걸음 사이를 섞을 때만 실수다.
package struct BumpSoccerPose: Equatable, Sendable {
    package var ballX: Double
    package var ballY: Double
    package var leftX: Double
    package var leftY: Double
    package var rightX: Double
    package var rightY: Double

    package init(ballX: Double, ballY: Double, leftX: Double, leftY: Double, rightX: Double, rightY: Double) {
        self.ballX = ballX
        self.ballY = ballY
        self.leftX = leftX
        self.leftY = leftY
        self.rightX = rightX
        self.rightY = rightY
    }

    package init(_ game: BumpSoccerGame) {
        let u = Double(BumpSoccerConst.unit)
        self.init(ballX: Double(game.ball.x) / u, ballY: Double(game.ball.y) / u,
                  leftX: Double(game.bodyL.x) / u, leftY: Double(game.bodyL.y) / u,
                  rightX: Double(game.bodyR.x) / u, rightY: Double(game.bodyR.y) / u)
    }

    /// 직전 걸음(a) → 이번 걸음(b) 사이 t(0…1). 한 걸음에 몸 반지름(18pt)보다 더 움직인 값은 섞지 않는다 — 골 뒤 다시 놓기 ·
    /// 연장 다시 놓기처럼 '옮겨 놓은' 걸음이 판을 가로질러 미끄러져 보이지 않게(보통 걸음의 최대 이동은 공 4.5pt).
    package static func mix(_ a: BumpSoccerPose, _ b: BumpSoccerPose, t: Double) -> BumpSoccerPose {
        let k = min(max(t, 0), 1)
        func m(_ x: Double, _ y: Double) -> Double { abs(y - x) > 18 ? y : x + (y - x) * k }
        return BumpSoccerPose(ballX: m(a.ballX, b.ballX), ballY: m(a.ballY, b.ballY),
                              leftX: m(a.leftX, b.leftX), leftY: m(a.leftY, b.leftY),
                              rightX: m(a.rightX, b.rightX), rightY: m(a.rightY, b.rightY))
    }
}

/// 연출 표지 하나(엔진 밖). 좌표는 엔진 pt(y 위로 +).
package struct BumpSoccerEffect: Equatable, Sendable {
    package enum Kind: String, Sendable {
        /// 차기가 공에 맞음 — 발끝 번쩍.
        case kick
        /// 공이 머리(몸)에 닿음 — 고리.
        case pong
        /// 차기가 상대 몸을 밀침 — 맞은 몸 위 별.
        case knock
    }

    package let kind: Kind
    /// 일으킨 자리(0 L · 1 R). 밀치기는 **맞은** 자리.
    package let side: Int
    package let x: Double
    package let y: Double
    /// 공이 나간 쪽(도, 화면이 아니라 엔진 기준 — 0 = +x, 반시계 +).
    package let degrees: Double
    package let tick: Int64

    /// 그리는 걸음 수(번쩍 0.12초 · 고리 0.25초 · 별 0.5초).
    package var lifeTicks: Int64 {
        switch kind {
        case .kick: return 15
        case .pong: return 30
        case .knock: return 60
        }
    }
}

package struct BumpSoccerPracticeRun: Equatable, Sendable {
    package static let nanosPerSecond: Int64 = 1_000_000_000
    /// 한 프레임 상한(1/30초).
    package static let maxFrameNanos: Int64 = 33_333_333
    package static let maxTicksPerFrame = 4
    /// [이어하기] 뒤 3-2-1.
    package static let resumeNanos: Int64 = 3 * nanosPerSecond
    /// '나 ▼' 를 보이는 걸음(킥오프 뒤 1초 — SPEC §8).
    package static let meMarkerTicks: Int64 = 120
    /// 연출 표지를 들고 있는 최대 수.
    package static let maxEffects = 12

    package let level: BumpSoccerPracticeLevel
    package let seed: UInt64
    package private(set) var game: BumpSoccerGame
    package private(set) var stage: BumpSoccerPracticeStage = .playing
    /// 직전 걸음의 자세(보간 시작점).
    package private(set) var previous: BumpSoccerPose
    /// 쌓인 걸음 조각(나노초 × 120, 10⁹ = 한 걸음). 0 … 10⁹−1.
    package private(set) var accumulator: Int64 = 0
    package private(set) var latch = BumpSoccerInputLatch()
    package private(set) var effects: [BumpSoccerEffect] = []
    /// 마지막 킥오프(판 시작 = 0 · 골 뒤 다시 놓기 · 연장 다시 놓기)의 걸음 — '나 ▼' 1초.
    package private(set) var kickoffTick: Int64 = 0
    /// 마지막 골 걸음 · 그 골을 넣은 자리 · 자책골인가 — 골 연출(골! · 납작 → 뽀잉).
    package private(set) var goalTick: Int64?
    /// 연장이 열린 걸음('연장!').
    package private(set) var goldenTick: Int64?
    /// 이번 판에서 돈 걸음 합(시험 · 진단).
    package private(set) var ticksRun: Int64 = 0

    package init(level: BumpSoccerPracticeLevel, seed: UInt64) {
        self.level = level
        self.seed = seed
        let game = BumpSoccerGame.practice(level, seed: seed)
        self.game = game
        previous = BumpSoccerPose(game)
    }

    // MARK: 읽기

    package var isPlaying: Bool { stage == .playing }
    package var isPaused: Bool { stage == .paused }
    package var isFinished: Bool { stage == .finished }
    /// 프레임 루프를 돌려야 하는가(판 · 3-2-1). 정지 · 결과에서는 멈춘다(유휴 CPU 0%).
    package var runsFrameLoop: Bool {
        switch stage {
        case .playing, .resuming: return true
        case .paused, .finished: return false
        }
    }
    /// App Nap 을 붙드는가(판이 도는 동안만).
    package var holdsActivity: Bool { runsFrameLoop }

    /// 3-2-1 의 지금 숫자(3 · 2 · 1). 3-2-1 이 아니면 nil.
    package var countdownDigit: Int? {
        guard case .resuming(let left) = stage else { return nil }
        let digit = Int((left + Self.nanosPerSecond - 1) / Self.nanosPerSecond)
        return min(max(digit, 1), 3)
    }

    /// 걸음 사이 섞음 비율(그리기 전용).
    package var interpolation: Double { Double(accumulator) / Double(Self.nanosPerSecond) }

    /// 지금 그릴 자세(직전 걸음 → 이번 걸음 보간).
    package var pose: BumpSoccerPose {
        BumpSoccerPose.mix(previous, BumpSoccerPose(game), t: isPlaying ? interpolation : 1)
    }

    package var myGoals: Int64 { game.goalsL }
    package var theirGoals: Int64 { game.goalsR }

    /// 내 결과(사람 = 왼쪽 자리). 끝나기 전엔 nil.
    package var outcome: BumpSoccerOutcome? { BumpSoccerSeat.left.outcome(game.winner) }

    /// 결과 한 줄 — '이겼어요 · 3 : 1'.
    package var resultLine: String { BumpSoccerNoticeText.practiceResult(mine: myGoals, theirs: theirGoals) }

    /// '나 ▼' 를 그리는가(킥오프 뒤 1초 · 시작 연출 동안).
    package var showsMeMarker: Bool {
        guard !isFinished else { return false }
        if game.phase == .intro { return true }
        return game.tickNo - kickoffTick < Self.meMarkerTicks && game.phase != .goalFreeze
    }

    /// 지금 살아 있는 연출 표지.
    package var liveEffects: [BumpSoccerEffect] {
        effects.filter { game.tickNo - $0.tick < $0.lifeTicks }
    }

    // MARK: 입력(화면 방향 = 엔진 방향 — 연습은 늘 왼쪽 자리)

    /// 누르고 있기. 판이 돌 때만 받는다(정지 · 3-2-1 · 결과에서는 놓은 채).
    package mutating func setHeld(left: Bool, right: Bool) {
        guard isPlaying else { return }
        latch.heldLeft = left
        latch.heldRight = right
    }

    package mutating func pressJump() {
        guard isPlaying else { return }
        latch.pressJump()
    }

    package mutating func pressKick() {
        guard isPlaying else { return }
        latch.pressKick()
    }

    /// 눌림을 모두 놓는다(창 키 잃음 · 정지 · 그만두기 · 판 끝).
    package mutating func releaseAll() { latch.releaseAll() }

    // MARK: 정지 · 이어하기

    /// 정지(판 · 3-2-1 에서만). 눌림을 모두 놓는다. 반환 = 바뀌었는가.
    @discardableResult
    package mutating func pause() -> Bool {
        switch stage {
        case .playing, .resuming:
            stage = .paused
            latch.releaseAll()
            accumulator = 0
            return true
        case .paused, .finished:
            return false
        }
    }

    /// [이어하기] → 3-2-1. 반환 = 바뀌었는가.
    @discardableResult
    package mutating func resume() -> Bool {
        guard stage == .paused else { return false }
        stage = .resuming(nanosLeft: Self.resumeNanos)
        latch.releaseAll()
        return true
    }

    // MARK: 프레임

    /// 프레임 하나(지난 프레임에서 흐른 나노초). 반환 = 이번 프레임에 돈 걸음 수(0…4).
    @discardableResult
    package mutating func advance(nanoseconds raw: Int64) -> Int {
        let ns = min(max(raw, 0), Self.maxFrameNanos)
        switch stage {
        case .paused, .finished:
            return 0
        case .resuming(let left):
            let rest = left - ns
            if rest > 0 {
                stage = .resuming(nanosLeft: rest)
            } else {
                stage = .playing
                accumulator = 0
            }
            return 0
        case .playing:
            break
        }
        accumulator += ns * BumpSoccerConst.tickHz
        var n = 0
        while accumulator >= Self.nanosPerSecond && n < Self.maxTicksPerFrame && stage == .playing {
            accumulator -= Self.nanosPerSecond
            step()
            n += 1
        }
        if accumulator >= Self.nanosPerSecond { accumulator = Self.nanosPerSecond - 1 }
        if stage != .playing { accumulator = 0 }
        return n
    }

    /// 한 걸음 — 사람 = 왼쪽(latch), 컴퓨터 = 오른쪽(엔진이 채운다).
    private mutating func step() {
        previous = BumpSoccerPose(game)
        let held = latch.next()
        let input = BumpSoccerInput(left: held.left, right: held.right, jump: held.jump, kick: held.kick)
        let events = game.tick(inputL: input, inputR: .none)
        ticksRun += 1
        note(events)
        if game.isOver {
            stage = .finished
            latch.releaseAll()
        }
    }

    /// 사건 → 연출 표지.
    private mutating func note(_ events: BumpSoccerEvents) {
        let t = game.tickNo
        if events.contains(.kickoff) || events.contains(.goldenStart) { kickoffTick = t }
        if events.contains(.goalL) || events.contains(.goalR) { goalTick = t }
        if events.contains(.goldenStart) { goldenTick = t }
        let u = Double(BumpSoccerConst.unit)
        let ballX = Double(game.ball.x) / u, ballY = Double(game.ball.y) / u
        let heading = atan2(Double(game.ball.vy), Double(game.ball.vx)) * 180 / .pi
        for side in 0...1 {
            let kickBall: BumpSoccerEvents = side == 0 ? .kickBallL : .kickBallR
            let touch: BumpSoccerEvents = side == 0 ? .touchL : .touchR
            let knock: BumpSoccerEvents = side == 0 ? .knockL : .knockR
            if events.contains(kickBall) {
                add(BumpSoccerEffect(kind: .kick, side: side, x: ballX, y: ballY, degrees: heading, tick: t))
            } else if events.contains(touch), !recent(.pong, side: side, within: 12) {
                // 머리(몸)와 공이 닿은 점 = 몸 가운데에서 공 쪽으로 몸 반지름.
                let body = game.body(side)
                let bx = Double(body.x) / u, by = Double(body.y) / u
                let dx = ballX - bx, dy = ballY - by
                let d = max((dx * dx + dy * dy).squareRoot(), 0.001)
                let r = Double(BumpSoccerConst.bodyR) / u
                add(BumpSoccerEffect(kind: .pong, side: side, x: bx + dx / d * r, y: by + dy / d * r, degrees: heading, tick: t))
            }
            if events.contains(knock) {
                let hit = game.body(1 - side)
                add(BumpSoccerEffect(kind: .knock, side: 1 - side, x: Double(hit.x) / u,
                                     y: Double(hit.y) / u + Double(BumpSoccerConst.bodyR) / u, degrees: 90, tick: t))
            }
        }
    }

    private func recent(_ kind: BumpSoccerEffect.Kind, side: Int, within ticks: Int64) -> Bool {
        effects.contains { $0.kind == kind && $0.side == side && game.tickNo - $0.tick < ticks }
    }

    private mutating func add(_ effect: BumpSoccerEffect) {
        effects.append(effect)
        if effects.count > Self.maxEffects { effects.removeFirst(effects.count - Self.maxEffects) }
    }
}
