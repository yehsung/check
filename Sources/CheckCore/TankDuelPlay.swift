import Foundation

// MARK: - 아잉 탱크 1:1 — 화면이 쓰는 작은 조각(자리 · 결과 · 끝 사유 · 문구 · 입력 붙들기 · 세션 프레임)
//
// 축구 1:1 의 `BumpSoccerSeat` · `BumpSoccerOutcome` · `BumpSoccerEndReason` · `BumpSoccerNoticeText` · `BumpSoccerInputLatch` 와 같은 자리다.
// 서버 어휘(끝 사유)는 계약 `CONTRACT-tank-duel.md` §3(target · time · golden · resign · disconnect · …).

extension TankDuelLockstep {
    /// 엔진 판 번호(서버 `tank_duel_engine_version()` — 신청 · 수락 인자). 엔진 규칙 · 지문이 바뀌면 올린다.
    package static let engineVersion: Int64 = 1
    /// 통신 판 번호(서버 `tank_duel_net_protocol()`). 장 모양 v2(`LockstepWireFrame.wideVersion`)와 다른 수다 — 서버와 맞춘 판 번호.
    package static let netProtocol: Int64 = 1
}

extension TankDuelSeat {
    package static let left = TankDuelSeat(side: 0)
    package static let right = TankDuelSeat(side: 1)

    /// 서버 `left_user` 와 내 id 로 자리(대소문자 무시).
    package init(leftUser: String, me: String) {
        self.init(side: leftUser.lowercased() == me.lowercased() ? 0 : 1)
    }

    package var other: TankDuelSeat { TankDuelSeat(side: 1 - side) }

    package func myScore(_ engine: TankDuelEngine) -> Int64 { Int64(engine.scores[side]) }
    package func theirScore(_ engine: TankDuelEngine) -> Int64 { Int64(engine.scores[1 - side]) }

    /// 엔진 결과 → 내 기준 결과. 안 끝났으면 nil.
    package func outcome(_ result: TankDuelResult?) -> TankDuelOutcome? {
        guard let result else { return nil }
        guard let w = result.winner else { return .draw }
        return w == side ? .win : .loss
    }

    /// 확정 사건 한 걸음 → 점수를 낸 쪽이 나인가(점수 없음 nil). 맞은 쪽의 상대가 점수를 얻는다(제 탄 · 제 지뢰에 맞아도 같다 —
    /// 엔진 `scoreHit`: scorer = hit0 ? 1 : 0). 둘 다 맞은 걸음은 `.point` 가 없다(`.trade`).
    package func scoredByMe(_ events: TankDuelEvents) -> Bool? {
        guard events.contains(.point) else { return nil }
        return (events.contains(.hit0) ? 1 : 0) == side
    }
}

/// 가벼운 연출 하나(예측 걸음의 엔진 `fx` — 엔진 좌표 그대로, 그릴 때 자리로 돌린다).
package struct TankDuelEffect: Equatable, Sendable {
    package let fx: TankFx
    package let tick: Int64
}

package enum TankDuelOutcome: String, Sendable, CaseIterable {
    case win
    case loss
    case draw
}

/// 끝 사유(서버 어휘). 모르는 글자는 `unknown`.
package enum TankDuelEndReason: String, Sendable, CaseIterable {
    case target
    case time
    case golden
    case resign
    case disconnect
    case noShow = "no_show"
    case abandoned
    case voidDispute = "void_dispute"
    case voidDesync = "void_desync"
    case voidNoFinal = "void_no_final"
    case voidStalled = "void_stalled"
    case voidCap = "void_cap"
    case voidInfra = "void_infra"
    case slowLink = "slow_link"
    case unknown

    package init(server: String?) {
        self = server.flatMap(TankDuelEndReason.init(rawValue:)) ?? .unknown
    }

    /// 엔진이 끝낸 까닭 → 서버 어휘(연장 0점 비김은 'golden' — 보고와 같은 규칙).
    package init(_ end: TankDuelEnd) {
        switch end {
        case .target: self = .target
        case .time: self = .time
        case .golden, .draw: self = .golden
        case .resign: self = .resign
        }
    }

    /// 판이 무효가 되는 갈래(판돈 돌려받음 · 전적 없음).
    package var isVoid: Bool {
        switch self {
        case .voidDispute, .voidDesync, .voidNoFinal, .voidStalled, .voidCap, .voidInfra, .slowLink: return true
        default: return false
        }
    }
}

package enum TankDuelNoticeText {
    package static let gameName = "아잉 탱크"
    package static let duelChip = "1:1"

    /// 점수 줄 — 늘 나 먼저('나 3 : 2 상대').
    package static func scoreLine(mine: Int64, theirs: Int64) -> String { "나 \(mine) : \(theirs) 상대" }

    package static func headline(_ outcome: TankDuelOutcome) -> String {
        switch outcome {
        case .win: return "이겼어요"
        case .loss: return "졌어요"
        case .draw: return "비겼어요"
        }
    }

    package static let voidFreeTail = "전적에 남지 않아요"

    private static func seconds(_ ticks: Int) -> String {
        let hz = Int(TankDuelLockstep.tickHz)
        return "\((ticks + hz - 1) / hz)초"
    }
    /// 판 시계 길이 글('90초').
    package static func clockLength(_ rules: TankDuelRules) -> String { seconds(rules.regulationTicks) }
    /// 연장 길이 글('30초').
    package static func overtimeLength(_ rules: TankDuelRules) -> String { seconds(rules.overtimeTicks) }
    /// 머리 소개 한 줄('90초 · 먼저 5점 · 같으면 연장 30초') — 그 판 규칙 값에서 만든다.
    package static func rulesLine(_ rules: TankDuelRules) -> String {
        clockLength(rules) + " · 먼저 \(rules.targetScore)점 · 같으면 연장 " + overtimeLength(rules)
    }

    /// 결과 카드 둘째 줄(내 기준). 사유를 모르면 빈 문자열.
    package static func endReason(
        _ reason: TankDuelEndReason?, outcome: TankDuelOutcome?, meReady: Bool? = nil, opponentReady: Bool? = nil,
        stake: Int? = nil, resignReason: String? = nil, rules: TankDuelRules = .standard
    ) -> String {
        guard let reason else { return "" }
        let free = (stake ?? 1) <= 0
        switch reason {
        case .target:
            switch outcome {
            case .win: return "먼저 \(rules.targetScore)번 맞혔어요"
            case .loss: return "상대가 먼저 \(rules.targetScore)번 맞혔어요"
            case .draw, nil: return ""
            }
        case .time:
            switch outcome {
            case .win: return clockLength(rules) + " 끝 — 더 많이 맞혔어요"
            case .loss: return clockLength(rules) + " 끝 — 상대가 더 많이 맞혔어요"
            case .draw, nil: return ""
            }
        case .golden:
            switch outcome {
            case .win: return "연장에서 먼저 맞혔어요"
            case .loss: return "연장에서 상대가 먼저 맞혔어요"
            case .draw, nil: return "연장에서도 아무도 못 맞혀 비겼어요"
            }
        case .resign:
            if outcome == .win { return "상대가 기권했어요" }
            return resignReason == "lost_state" ? "앱이 다시 켜져 이번 판은 졌어요" : "기권했어요"
        case .disconnect:
            switch outcome {
            case .win: return "상대 연결이 끊겼어요"
            case .loss: return "연결이 끊겨 이번 판은 졌어요"
            case .draw, nil: return "둘 다 연결이 끊겨 비겼어요"
            }
        case .noShow:
            switch (meReady ?? false, opponentReady ?? false) {
            case (true, false): return "상대가 준비하지 않아 " + DuelGroupText.refundLine(stake: stake)
            case (false, true):
                return "준비하지 않아 판이 열리지 않았어요 · " + DuelGroupText.refundLine(stake: stake, paid: "판돈은 돌려받았어요")
            default: return "둘 다 준비하지 않아 " + DuelGroupText.refundLine(stake: stake)
            }
        case .abandoned:
            return outcome == .win ? "상대가 떠났어요" : "대결을 떠났어요"
        case .voidDispute, .voidDesync, .voidNoFinal, .voidStalled, .voidCap:
            return free ? "판이 무효가 됐어요 · " + voidFreeTail : "판이 무효가 되어 판돈을 돌려받았어요"
        case .voidInfra:
            return "서버 문제로 판이 무효가 됐어요 · " + (free ? voidFreeTail : "판돈을 돌려받았어요")
        case .slowLink:
            return free ? "연결이 느려 판을 시작하지 않았어요" : "연결이 느려 판을 시작하지 않았어요 · 판돈을 돌려받았어요"
        case .unknown:
            return ""
        }
    }
}

/// 1:1 화면 입력 붙들기(맥 키 · 마우스 · 폰 막대). 화면 방향으로 받고, 걸음마다 자리(`TankDuelSeat`)로 엔진 방향을 만든다.
/// 이동은 누르고 있기(갈래 0 · D), 발사 · 지뢰는 새 누름(갈래 1 · De — 걸음 하나에 하나씩).
package struct TankDuelInputLatch: Equatable, Sendable {
    package private(set) var move = TankMoveLatch()
    /// 화면 판 위 한 점(u) 겨눔 — 맥 마우스.
    package private(set) var aimScreenX: Int?
    package private(set) var aimScreenY: Int?
    /// 화면 방향 번호 겨눔 — 폰 막대(nil = 지금 포탑 그대로).
    package private(set) var aimScreenDirection: Int?
    package private(set) var pendingFire = 0
    package private(set) var pendingMine = 0

    package init() {}

    package mutating func key(_ bit: Int, down: Bool) {
        if down { move.press(bit) } else { move.release(bit) }
    }
    package mutating func syncKeys(physicallyDown: Int) { move.sync(physicallyDown: physicallyDown) }
    package mutating func aim(screenX x: Int, y: Int) {
        aimScreenX = x
        aimScreenY = y
        aimScreenDirection = nil
    }
    package mutating func aim(screenDirection d: Int?) {
        aimScreenDirection = d.map { (($0 % 256) + 256) % 256 }
        aimScreenX = nil
        aimScreenY = nil
    }
    package mutating func pressFire() { pendingFire = min(pendingFire + 1, 2) }
    package mutating func pressMine() { pendingMine = min(pendingMine + 1, 1) }

    /// 모두 놓기(창이 가려짐 · 판 끝).
    package mutating func releaseAll() {
        move.releaseAll()
        dropPresses()
    }
    /// 보이는 멈춤 중 누른 발사 · 지뢰를 버린다(축구 L1 과 같은 규칙). 이동 · 겨눔은 그대로.
    package mutating func dropPresses() {
        pendingFire = 0
        pendingMine = 0
    }

    /// 다음 걸음 엔진 입력(`engine` = 그 걸음 직전 예측 상태 — 마우스 겨눔을 내 탱크 자리에서 잰다).
    package mutating func next(engine: TankDuelEngine, seat: TankDuelSeat) -> TankDuelInput {
        let me = engine.tanks[seat.side]
        var aim: Int?
        if let x = aimScreenX, let y = aimScreenY {
            aim = TankMath.index(seat.screenX(engine: x) - me.x, seat.screenY(engine: y) - me.y, previous: me.aimTarget)
        } else if let d = aimScreenDirection {
            aim = seat.engineAim(screen: d)
        }
        let fire = pendingFire > 0
        if fire { pendingFire -= 1 }
        let mine = pendingMine > 0
        if mine { pendingMine -= 1 }
        return TankDuelInput(move: seat.engineMove(screen: move.bits), aim: aim, fire: fire, mine: mine)
    }
}

extension LockstepSession where Engine == TankDuelEngine {
    /// 1:1 화면의 프레임 한 번(축구 `frame(now:inbox:seat:latch:)` 와 같은 규칙 — 보이는 멈춤 중이면 끝에 새 누름을 버린다).
    @discardableResult
    package mutating func frame(now: Double, inbox: [LockstepWireFrame] = [], seat: TankDuelSeat,
                                latch: inout TankDuelInputLatch) -> LockstepFrameOutput<TankDuelEvents> {
        let out = frame(now: now, inbox: inbox) { _, engine in
            TankDuelLockstep.tickInput(latch.next(engine: engine, seat: seat))
        }
        if waitLevel(now: now) != .none && (out.stalled || out.advanced == 0) { latch.dropPresses() }
        return out
    }
}
