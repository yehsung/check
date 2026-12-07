// MARK: - 아잉 박치기 축구 — 자리 · 좌우 뒤집기 · 하늘 고르기 · 걸음 구동(화면 쪽 한 겹)
//
// 엔진(`BumpSoccerGame`)은 늘 자리(L/R) 기준이다. 각자 화면에서 '나'는 늘 왼쪽 · 연보라이므로, 내가 R 이면
// **그리기**(모든 x → 292 − x, 틱 사이 보간을 한 **뒤에**)와 **입력**(← → 를 엔진 → ←)을 뒤집는다(RULES §2.3).
// 바꾸는 곳은 이 파일 두 군데이고 값은 `mySeat` 하나다. 글자(골! · 뽀잉! · 나 ▼)는 자리만 옮기고 모양은 안 뒤집는다.
// 이 파일은 엔진이 아니다 — 화면용 실수(pt)를 다룬다. 엔진 판단에는 아무것도 돌려주지 않는다.

/// 엔진 자리. 1:1 은 서버 동전(`left_user`)이 정한다.
package enum BumpSoccerSeat: String, Sendable, CaseIterable {
    case left
    case right

    /// state 의 `left_user` 와 내 id → 내 자리.
    package init(leftUser: String, me: String) {
        self = leftUser.lowercased() == me.lowercased() ? .left : .right
    }

    /// 엔진 자리 번호(0 L · 1 R).
    package var side: Int { self == .left ? 0 : 1 }
    package var other: BumpSoccerSeat { self == .left ? .right : .left }

    // MARK: 그리기

    /// 엔진 x(u) → 내 화면 x(u).
    package func screenX(units x: Int64) -> Int64 { self == .left ? x : BumpSoccerConst.fieldW - x }
    /// 엔진 vx(u/걸음) → 내 화면 vx.
    package func screenVX(units vx: Int64) -> Int64 { self == .left ? vx : -vx }
    /// 보간이 끝난 엔진 x(pt) → 내 화면 x(pt). **보간 뒤에** 부른다.
    package func screenX(points x: Double) -> Double { self == .left ? x : 292 - x }

    /// 화면 왼쪽에 그릴 자리(늘 나) · 오른쪽(늘 상대).
    package var screenLeftSide: Int { side }
    package var screenRightSide: Int { 1 - side }

    // MARK: 입력

    /// 화면 방향 누름(← · A · ◀ = 화면 왼쪽) → 엔진 입력. 점프 · 차기는 그대로.
    package func engineInput(screenLeft: Bool, screenRight: Bool, jump: Bool, kick: Bool) -> BumpSoccerInput {
        self == .left
            ? BumpSoccerInput(left: screenLeft, right: screenRight, jump: jump, kick: kick)
            : BumpSoccerInput(left: screenRight, right: screenLeft, jump: jump, kick: kick)
    }

    // MARK: 점수 · 결과(늘 나 먼저)

    package func myGoals(_ game: BumpSoccerGame) -> Int64 { self == .left ? game.goalsL : game.goalsR }
    package func theirGoals(_ game: BumpSoccerGame) -> Int64 { self == .left ? game.goalsR : game.goalsL }

    /// 엔진 끝 → 내 결과. 진행 중이면 nil.
    package func outcome(_ winner: BumpSoccerWinner?) -> BumpSoccerOutcome? {
        switch winner {
        case nil: return nil
        case .draw: return .draw
        case .left: return self == .left ? .win : .loss
        case .right: return self == .right ? .win : .loss
        }
    }

    /// 이번 골이 내 골인가(골 넣음 · 먹음 · 자책골 연출 고르기).
    package func scoredByMe(_ events: BumpSoccerEvents) -> Bool? {
        if events.contains(.goalL) { return self == .left }
        if events.contains(.goalR) { return self == .right }
        return nil
    }
}

/// 하늘 그림(시안 `art3/final/sprites/bg_prac_*`). 연습은 세기 색, 1:1 은 해질녘 · 밤 둘 중 판 씨앗으로(두 기기 같게) —
/// 대표 #d_YXb3Oox53vNc "1:1 판도 어두운 해질녘·밤 판으로".
package enum BumpSoccerBackdrop: String, Sendable, CaseIterable {
    /// 아침(쉬움).
    case morning = "bg_prac_easy"
    /// 해질녘(보통 · 1:1).
    case dusk = "bg_prac_normal"
    /// 밤(어려움 · 1:1).
    case night = "bg_prac_hard"

    package static func practice(_ level: BumpSoccerPracticeLevel) -> BumpSoccerBackdrop {
        switch level {
        case .easy: return .morning
        case .normal: return .dusk
        case .hard: return .night
        }
    }

    /// 1:1: 판 행 `seed`(bigint) → 해질녘 · 밤. 자리 동전(시드 한 비트)과 엮이지 않게 섞은 값의 맨 위 비트를 쓴다.
    /// 식(안드로이드도 같게): z = mix64(seed as UInt64 ^ 0x626F_6F6D_5F73_6B79) — mix64 는 SplitMix64 섞기 — z >> 63 == 0 이면 dusk.
    package static func duel(seed: Int64) -> BumpSoccerBackdrop {
        var z = UInt64(bitPattern: seed) ^ duelSalt
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return z >> 63 == 0 ? .dusk : .night
    }

    package static let duelSalt: UInt64 = 0x626F_6F6D_5F73_6B79
}

/// 연습 화면의 걸음 구동(설계서 v0.1 §5.1 `step(dt:)`): dt 를 1/30초로 자르고 정수 누산기(1걸음 = 1000)에 쌓아
/// 한 프레임 최대 4걸음. 실수는 '언제 걸음이 도는지'만 정하고 걸음의 결과는 바꾸지 않는다.
/// 1:1 은 이것 대신 되감기 세션이 시간을 맞춘다.
package struct BumpSoccerPacer: Equatable, Sendable {
    package static let maxTicksPerFrame = 4
    package static let maxFrameSeconds = 1.0 / 30.0
    /// 쌓인 걸음 조각(0 … 999 — 프레임 끝).
    package private(set) var accumulator: Int64 = 0

    package init() {}

    /// 이번 프레임에 돌릴 걸음 수(0…4).
    package mutating func advance(seconds dt: Double) -> Int {
        let clamped = dt.isFinite ? min(max(dt, 0), Self.maxFrameSeconds) : 0
        accumulator += Int64(clamped * 120_000)
        var n = 0
        while accumulator >= 1_000 && n < Self.maxTicksPerFrame {
            accumulator -= 1_000
            n += 1
        }
        if accumulator >= 1_000 { accumulator = 999 }
        return n
    }

    /// 직전 걸음과 이번 걸음 사이 섞음 비율(그리기 보간 전용).
    package var interpolation: Double { Double(accumulator) / 1_000 }

    package mutating func reset() { accumulator = 0 }
}

/// 누르고 있기(좌 · 우)와 새 누름(점프 · 차기)을 걸음 입력으로. 한 프레임에 걸음이 여럿이면 **첫 걸음에만** 새 누름을 준다
/// (설계서 v0.1 §4.1). 걸음이 0개인 프레임의 새 누름은 다음 걸음까지 남는다.
package struct BumpSoccerInputLatch: Equatable, Sendable {
    package var heldLeft = false
    package var heldRight = false
    package private(set) var pendingJump = false
    package private(set) var pendingKick = false

    package init() {}

    package mutating func pressJump() { pendingJump = true }
    package mutating func pressKick() { pendingKick = true }

    /// 창 키 잃음 · 정지 · 그만두기: 눌림을 모두 놓는다.
    package mutating func releaseAll() {
        heldLeft = false
        heldRight = false
        pendingJump = false
        pendingKick = false
    }

    /// 새 누름(점프 · 차기)만 버린다 — 누르고 있기는 둔다. 1:1 에서 판이 멈춘(W 에 막힌) 프레임 끝마다 부른다(L1):
    /// 멈춘 동안 누른 점프 · 차기가 풀린 직후 첫 걸음에 나가지 않게. `BumpSoccerDuelSession.frame(now:inbox:seat:latch:)` 가 부른다.
    package mutating func dropPresses() {
        pendingJump = false
        pendingKick = false
    }

    /// 다음 걸음 입력(화면 방향). 새 누름은 여기서 한 번 쓰고 지운다.
    package mutating func next() -> (left: Bool, right: Bool, jump: Bool, kick: Bool) {
        let out = (heldLeft, heldRight, pendingJump, pendingKick)
        pendingJump = false
        pendingKick = false
        return out
    }
}
