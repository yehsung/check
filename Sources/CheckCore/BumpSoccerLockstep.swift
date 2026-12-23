// MARK: - 아잉 박치기 축구 — 되감기 세션에 엔진 붙이기 · 최종 보고 · 입력 갈래
//
// 엔진(`BumpSoccerGame`)은 그대로 두고 `LockstepEngine` 만 입힌다. 갈래 뜻(NET §3.6):
//   갈래 0(누르고 있기, D)  = 좌 · 우 2비트   (1 왼 · 2 오)      = 엔진 입력 비트 & 3
//   갈래 1(새 누름, De)     = 점프 · 차기 2비트(1 점프 · 2 차기) = 엔진 입력 비트 >> 2
// 지문 · 사슬은 엔진 것 그대로(`fingerprint()` · `BumpSoccerChain` — 골든 `duel-scripts` · `chain`).
// 1:1 화면 갈래가 쓰는 이름: `BumpSoccerDuelSession` · `BumpSoccerLockstep.tickInput` · `BumpSoccerDuelReport`.
import Foundation

/// 1:1 되감기 세션(엔진 = 박치기 축구).
package typealias BumpSoccerDuelSession = LockstepSession<BumpSoccerGame>

extension BumpSoccerGame: LockstepEngine {
    package typealias Events = BumpSoccerEvents

    package mutating func lockstepStep(left: LockstepTickInput, right: LockstepTickInput) -> BumpSoccerEvents {
        tick(inputL: BumpSoccerLockstep.engineInput(left), inputR: BumpSoccerLockstep.engineInput(right))
    }

    package var lockstepEndTick: Int64? { endTick }

    package func lockstepFingerprint() -> UInt64 { fingerprint() }

    /// 공 · 상대 몸(pt). 화면은 이 어긋남을 더한 뒤 자리 뒤집기를 한다(`BumpSoccerSeat.screenX(points:)` 는 보간 · 어긋남 **뒤에**).
    package func lockstepSmoothedPoints(mySide: Int) -> [LockstepPoint] {
        let peer = body(1 - mySide)
        let u = Double(BumpSoccerConst.unit)
        return [LockstepPoint(x: Double(ball.x) / u, y: Double(ball.y) / u), LockstepPoint(x: Double(peer.x) / u, y: Double(peer.y) / u)]
    }
}

extension LockstepSession where Engine == BumpSoccerGame {
    /// 1:1 화면의 프레임 한 번: 내 입력은 `latch`(화면 방향 → `seat` 로 엔진 방향). 걸음마다 `latch.next()` 를 한 번 부른다
    /// (새 누름은 첫 걸음에만). **보이는 멈춤(0.3초 넘어 작은 표시 · 가림막) 중인 프레임이면 끝에 새 누름을 버린다(L1)** — 멈춘 동안
    /// 누른 점프 · 차기가 풀린 직후 첫 걸음에 나가지 않게. 누르고 있기(좌 · 우)는 그대로 이어진다.
    /// 표시 없는 짧은 멈춤(W 에 한두 프레임 걸림 · 0.3초 안)의 누름은 남겨 풀린 첫 걸음에 낸다 — 사람이 멈춤을 못 본 사이에 누름이
    /// 말없이 사라지면 안 된다(core-review 잼: 걸리는 대로 버리면 T60 누름 7.5% · T100 39% 가 사라졌다).
    @discardableResult
    package mutating func frame(now: Double, inbox: [LockstepWireFrame] = [], seat: BumpSoccerSeat,
                                latch: inout BumpSoccerInputLatch) -> LockstepFrameOutput<BumpSoccerEvents> {
        let out = frame(now: now, inbox: inbox) { _, _ in
            let i = latch.next()
            return BumpSoccerLockstep.tickInput(seat.engineInput(screenLeft: i.left, screenRight: i.right, jump: i.jump, kick: i.kick))
        }
        // 0걸음 프레임이라도 보이는 멈춤 중이면 버린다 — 120Hz 넘는 화면은 멈춘 동안에도 0걸음 프레임이 끼어든다.
        if waitLevel(now: now) != .none && (out.stalled || out.advanced == 0) { latch.dropPresses() }
        return out
    }
}

package enum BumpSoccerLockstep {
    /// `lockstepSmoothedPoints` 순서.
    package static let smoothBall = 0
    package static let smoothPeer = 1

    /// 엔진 입력 → 두 갈래.
    package static func tickInput(_ input: BumpSoccerInput) -> LockstepTickInput {
        LockstepTickInput(held: UInt16(input.bits & 3), edge: UInt16(input.bits >> 2))
    }

    /// 두 갈래 → 엔진 입력.
    package static func engineInput(_ t: LockstepTickInput) -> BumpSoccerInput {
        BumpSoccerInput(bits: Int(t.held & 3) | Int(t.edge & 3) << 2)
    }

    /// 판 행 → 엔진 시작 상태(1:1 은 물리에 난수가 없어 seed 를 엔진에 넣지 않는다 — SPEC-v0.2 §6). 규칙 값이 틀리면 nil.
    package static func newDuel(liveTicks: Int64?, goldenTicks: Int64?, winGoals: Int64?, introTicks: Int64?,
                                goldenReset: Bool?) -> BumpSoccerGame? {
        BumpSoccerRules.matchRow(liveTicks: liveTicks, goldenTicks: goldenTicks, winGoals: winGoals, introTicks: introTicks,
                                 goldenReset: goldenReset).map { BumpSoccerGame.duel(rules: $0) }
    }

    /// 판 행 → 세션. 규칙 · 통신 값 중 하나라도 없거나 범위 밖이면 nil(준비 거절 — `update_required` 류 안내는 화면 몫).
    package static func session(seat: BumpSoccerSeat, rules: BumpSoccerRules?, config: LockstepConfig?) -> BumpSoccerDuelSession? {
        guard let rules, let config else { return nil }
        return BumpSoccerDuelSession(engine: .duel(rules: rules), side: seat.side, config: config)
    }

    /// 입력 토픽(서버 `state.frames.topic` 과 같은 글자) — `ls:bump_soccer:<판 uuid 소문자>`.
    package static func topic(matchID: String) -> String? { LockstepTopic.make(game: game, matchID: matchID) }

    /// 대결 머리(서버 · 토픽 게임 글자).
    package static let game = "bump_soccer"
}

/// 서버 `bump_soccer_report(kind:'final')` 의 `p_final`(CONTRACT-bump-soccer §4.5). 두 기기 보고는 늦음 둘을 빼고 견준다.
package struct BumpSoccerDuelReport: Equatable, Sendable {
    /// "L" · "R" · "draw".
    package let winnerSide: String
    package let goalsL: Int64
    package let goalsR: Int64
    package let endTick: Int64
    /// 소문자 16진 16자.
    package let fingerprint: String
    package let chain: String
    /// "goals" · "time" · "golden".
    package let reason: String
    package let lateP50: Int64?
    package let lateP95: Int64?

    package init?(_ final: LockstepFinal<BumpSoccerGame>) {
        let g = final.state
        guard let w = g.winner, let finish = g.finish else { return nil }
        switch w {
        case .left: winnerSide = "L"
        case .right: winnerSide = "R"
        case .draw: winnerSide = "draw"
        }
        goalsL = g.goalsL
        goalsR = g.goalsR
        endTick = final.endTick
        fingerprint = LockstepWire.hex16(final.fingerprint)
        chain = LockstepWire.hex16(final.chain)
        reason = finish.rawValue
        lateP50 = final.lateP50
        lateP95 = final.lateP95
    }

    /// RPC 인자 `p_final`(jsonb). 늦음이 없으면 NSNull.
    package var payload: [String: Any] {
        [
            "winner_side": winnerSide, "goals": [goalsL, goalsR], "end_tick": endTick, "fp": fingerprint, "chain": chain,
            "reason": reason, "late_p50": lateP50.map { $0 as Any } ?? NSNull(), "late_p95": lateP95.map { $0 as Any } ?? NSNull(),
        ]
    }

    /// 두 기기가 같아야 하는 다섯 값(+ 끝 사유) — 서버 ② 견줌과 같다.
    package func agrees(with other: BumpSoccerDuelReport) -> Bool {
        winnerSide == other.winnerSide && goalsL == other.goalsL && goalsR == other.goalsR && endTick == other.endTick
            && fingerprint == other.fingerprint && chain == other.chain && reason == other.reason
    }
}

/// 하트비트(`beat`) 재료 — 확정 걸음 · 확정 점수 · 최근 사슬 · 깃발.
package struct BumpSoccerDuelBeat: Equatable, Sendable {
    package let confirmedTick: Int64
    package let goalsL: Int64
    package let goalsR: Int64
    /// 최근 체크포인트 걸음 · 그때까지의 사슬(소문자 16진 16자). 아직 없으면 nil.
    package let checkpointTick: Int64?
    package let chain: String?
    /// "desync" 또는 nil.
    package let flag: String?

    package init(_ s: BumpSoccerDuelSession) {
        let c = s.confirmedState
        confirmedTick = s.confirmedTick
        goalsL = c.goalsL
        goalsR = c.goalsR
        checkpointTick = s.chainSoFar?.tick
        chain = s.chainSoFar.map { LockstepWire.hex16($0.chain) }
        flag = s.desyncTick == nil ? nil : "desync"
    }
}
