// MARK: - 아잉 탱크 1:1 — 되감기 세션에 엔진 붙이기 · 자리 돌리기 · 판 행 · 최종 보고
//
// 엔진(`TankDuelEngine`, 60틱/초 · 정수)은 그대로 두고 `LockstepEngine` 만 입힌다. 입력 장은 **v2**(`LockstepWire` — 갈래 0 값 0…8191).
//   갈래 0(누르고 있기, D)  = `packed % 8192` — 이동 4비트(1 위 · 2 아래 · 4 왼 · 8 오른) + 겨눔 8비트 + 겨눔 유효 1비트
//   갈래 1(새 누름, De)     = `packed / 8192` — 1 쏘기 · 2 지뢰
// 예측: 누르고 있기는 '마지막 값'(이동 · 겨눔이 이어진다고 봄), 새 누름은 '없음'.
// 지문은 엔진 것(`TankDuelEngine.fingerprint` — FNV-1a 64), 사슬은 공용(`BumpSoccerChain` — 체크포인트 60걸음 = 1초마다).
// 통신 값(판 행 `state.net` 정본): 60Hz · D 2…5 · De D+2 · W 10 · 20Hz 보내기 → 방 하나 초당 40장(두 사람).
// 토픽 `ls:tank_duel:<판 uuid 소문자>`.
//
// ── 자리 돌리기(`TankDuelSeat`) ───────────────────────────────────────────────────────────────
// 지도는 점대칭(180°)이고 자리 0 은 왼쪽 아래(1,9), 자리 1 은 오른쪽 위(11,1)에서 시작한다. 자리 1 화면은 판을 180° 돌려
// **두 사람 모두 왼쪽 아래에서 시작하는 것처럼** 본다. 엔진 값은 그대로 두고, 그리기(자리 · 방향)와 입력(이동 · 겨눔)만 돌린다.
import Foundation

/// 1:1 되감기 세션(엔진 = 탱크 1:1).
package typealias TankDuelSession = LockstepSession<TankDuelEngine>

extension TankDuelEngine: LockstepEngine {
    package typealias Events = TankDuelEvents

    package mutating func lockstepStep(left: LockstepTickInput, right: LockstepTickInput) -> TankDuelEvents {
        step(TankDuelLockstep.engineInput(left), TankDuelLockstep.engineInput(right))
        return events
    }

    package var lockstepEndTick: Int64? { endTick.map { Int64($0) } }

    package func lockstepFingerprint() -> UInt64 { fingerprint }

    /// 상대 탱크 자리(pt — 칸 하나 = `TankDuelLockstep.pointsPerCell`). 포탄은 생겼다 사라져 순서가 서지 않으므로 매끄럽게 하지 않는다.
    package func lockstepSmoothedPoints(mySide: Int) -> [LockstepPoint] {
        guard tanks.count == 2, mySide == 0 || mySide == 1 else { return [.zero] }
        let peer = tanks[1 - mySide]
        return [LockstepPoint(x: TankDuelLockstep.points(peer.x), y: TankDuelLockstep.points(peer.y))]
    }
}

package enum TankDuelLockstep {
    /// 대결 머리(서버 · 토픽 게임 글자 · 게임 스위치 키).
    package static let game = "tank_duel"
    /// `lockstepSmoothedPoints` 순서.
    package static let smoothPeer = 0
    /// 매끄럽게 하는 점의 단위(맥 혼자 판 칸 크기 `TankGeometry.cellPoints` 와 같은 22pt).
    package static let pointsPerCell = 22.0

    package static func points(_ units: Int) -> Double { Double(units) * pointsPerCell / Double(TankConst.cell) }

    // MARK: 통신 값

    package static let tickHz: Int64 = 60
    package static let sendHz: Int64 = 20
    package static let rollbackMax: Int64 = 10
    /// 왕복 → D · De(60Hz · 20Hz 보내기 · 깊이 6 · D 2…5 · De D+2).
    package static func delays(rttP90Ms: Int64) -> (input: Int64, edge: Int64) {
        LockstepDelays.choose(rttP90Ms: rttP90Ms, sendHz: sendHz, tickHz: tickHz, policy: .tank)
    }

    /// 판 행 `state.net` → 세션 설정(장 v2 · 60Hz · 체크포인트 60걸음). 값이 없거나 범위 밖이면 nil.
    /// 범위는 공용 `LockstepConfig.matchRow` 와 같다(D 1…30 · De D…40 · W 1…64 · 1…120Hz).
    package static func config(inputDelay: Int64?, edgeDelay: Int64?, rollbackMax: Int64?, sendHz: Int64?) -> LockstepConfig? {
        guard var c = LockstepConfig.matchRow(inputDelay: inputDelay, edgeDelay: edgeDelay, rollbackMax: rollbackMax, sendHz: sendHz)
        else { return nil }
        c.tickHz = tickHz
        c.checkpointEvery = tickHz
        c.wireVersion = LockstepWireFrame.wideVersion
        c.resyncGapTicks = 30
        c.syncMaxSlowPerStep = 2
        c.smoothSnapPoints = 3 * pointsPerCell
        return c
    }

    /// 설계 추천 값(D 2 · De 4 · W 10 · 20Hz) — 시험 · 모의용. 판은 늘 판 행 값을 쓴다.
    package static let standardConfig = config(inputDelay: 2, edgeDelay: 4, rollbackMax: rollbackMax, sendHz: sendHz)!

    // MARK: 입력

    /// 엔진 입력 → 두 갈래.
    package static func tickInput(_ input: TankDuelInput) -> LockstepTickInput {
        let p = input.packed
        return LockstepTickInput(held: UInt16(p & 8_191), edge: UInt16((p >> 13) & 3))
    }

    /// 두 갈래 → 엔진 입력.
    package static func engineInput(_ t: LockstepTickInput) -> TankDuelInput {
        TankDuelInput(packed: Int(t.held & 8_191) | Int(t.edge & 3) << 13)
    }

    // MARK: 판 행

    /// 판 행 규칙 값 → 규칙(지문에 들어간다). 하나라도 없거나 범위 밖이면 nil(준비 거절 — 새 앱 안내는 화면 몫).
    package static func rules(targetScore: Int64?, regulationTicks: Int64?, overtimeTicks: Int64?, startIntroTicks: Int64?,
                              pointTicks: Int64?, respawnTicks: Int64?, overtimeIntroTicks: Int64?, turretStep: Int64?,
                              shellBounces: Int64?, fireCool: Int64?, maxShells: Int64?) -> TankDuelRules? {
        guard let targetScore, let regulationTicks, let overtimeTicks, let startIntroTicks, let pointTicks, let respawnTicks,
              let overtimeIntroTicks, let turretStep, let shellBounces, let fireCool, let maxShells,
              (1...20).contains(targetScore), (600...36_000).contains(regulationTicks), (0...7_200).contains(overtimeTicks),
              (1...600).contains(startIntroTicks), (1...600).contains(pointTicks), (1...600).contains(respawnTicks),
              (1...600).contains(overtimeIntroTicks), (1...128).contains(turretStep), (0...8).contains(shellBounces),
              (1...600).contains(fireCool), (1...8).contains(maxShells)
        else { return nil }
        return TankDuelRules(targetScore: Int(targetScore), regulationTicks: Int(regulationTicks), overtimeTicks: Int(overtimeTicks),
                             startIntroTicks: Int(startIntroTicks), pointTicks: Int(pointTicks), respawnTicks: Int(respawnTicks),
                             overtimeIntroTicks: Int(overtimeIntroTicks), turretStep: Int(turretStep), shellBounces: Int(shellBounces),
                             fireCool: Int(fireCool), maxShells: Int(maxShells))
    }

    /// 판 행 → 엔진 시작 상태. 지도는 seed 로 고른다(두 기기 같은 장). seed 는 서버 bigint(음수면 비트 그대로).
    package static func newDuel(seed: Int64, rules: TankDuelRules) -> TankDuelEngine {
        TankDuelEngine(seed: UInt64(bitPattern: seed), rules: rules)
    }

    /// 판 행 → 세션.
    package static func session(seat: TankDuelSeat, seed: Int64, rules: TankDuelRules?, config: LockstepConfig?) -> TankDuelSession? {
        guard let rules, let config, config.wireVersion == LockstepWireFrame.wideVersion else { return nil }
        return TankDuelSession(engine: newDuel(seed: seed, rules: rules), side: seat.side, config: config)
    }

    /// 입력 토픽(서버 `state.frames.topic` 과 같은 글자) — `ls:tank_duel:<판 uuid 소문자>`.
    package static func topic(matchID: String) -> String? { LockstepTopic.make(game: game, matchID: matchID) }
}

// MARK: - 자리 돌리기

/// 내 자리(0 L · 1 R)와 화면 돌리기. 자리 1 은 판을 180° 돌려 본다 — 두 사람 모두 왼쪽 아래에서 시작한다.
package struct TankDuelSeat: Equatable, Hashable, Sendable {
    package let side: Int

    package init(side: Int) {
        precondition(side == 0 || side == 1, "자리는 0 · 1")
        self.side = side
    }

    /// 판을 돌려 보나.
    package var rotated: Bool { side == 1 }

    /// 화면 이동 비트 → 엔진 이동 비트(돌린 자리는 위↔아래 · 왼↔오른).
    package func engineMove(screen m: Int) -> Int {
        guard rotated else { return m & 15 }
        var e = 0
        if m & TankInput.up != 0 { e |= TankInput.down }
        if m & TankInput.down != 0 { e |= TankInput.up }
        if m & TankInput.left != 0 { e |= TankInput.right }
        if m & TankInput.right != 0 { e |= TankInput.left }
        return e
    }

    /// 화면 방향(0…255) ↔ 엔진 방향 — 180° 는 128 더하기(같은 식이 양쪽으로 쓰인다).
    package func engineAim(screen a: Int) -> Int { rotated ? (a + 128) & 255 : a & 255 }
    package func screenAim(engine a: Int) -> Int { engineAim(screen: a) }

    /// 엔진 자리(u) ↔ 화면 자리(u).
    package func screenX(engine x: Int) -> Int { rotated ? TankConst.width - x : x }
    package func screenY(engine y: Int) -> Int { rotated ? TankConst.height - y : y }
    /// 매끄럽게 쓰는 pt 점도 같은 식(판 전체 = 13 × 22pt · 11 × 22pt).
    package func screenPoint(engine p: LockstepPoint) -> LockstepPoint {
        guard rotated else { return p }
        return LockstepPoint(x: TankDuelLockstep.points(TankConst.width) - p.x, y: TankDuelLockstep.points(TankConst.height) - p.y)
    }
    /// 어긋남(차이)은 부호만 뒤집는다.
    package func screenOffset(engine d: LockstepPoint) -> LockstepPoint { rotated ? LockstepPoint(x: -d.x, y: -d.y) : d }

    /// 화면 칸 번호 → 엔진 칸 번호(행 우선 13 × 11). 같은 식이 양쪽으로 쓰인다.
    package func engineCell(screen i: Int) -> Int { rotated ? TankConst.cellCount - 1 - i : i }

    /// 화면 입력 → 엔진 입력.
    package func engineInput(screenMove: Int, screenAim: Int?, fire: Bool, mine: Bool) -> TankDuelInput {
        TankDuelInput(move: engineMove(screen: screenMove), aim: screenAim.map { engineAim(screen: $0) }, fire: fire, mine: mine)
    }

    /// 엔진 자리 → 화면에서 '나' · '상대'(0 나 · 1 상대).
    package func isMe(slot: Int) -> Bool { slot == side }
}

// MARK: - 최종 보고 · 하트비트

/// 서버 `tank_duel_report(kind:'final')` 의 `p_final`(축구 `BumpSoccerDuelReport` 와 같은 모양 — 점수 칸 이름만 `scores`).
/// 두 기기 보고는 늦음 둘을 빼고 견준다.
package struct TankDuelReport: Equatable, Sendable {
    /// "L" · "R" · "draw".
    package let winnerSide: String
    package let scoreL: Int64
    package let scoreR: Int64
    package let endTick: Int64
    /// 소문자 16진 16자.
    package let fingerprint: String
    package let chain: String
    /// "target" · "time" · "golden" — 연장 끝 비김도 "golden"(winner "draw")이다. 축구 보고와 같은 규칙이라 서버 판정이 같다.
    package let reason: String
    package let lateP50: Int64?
    package let lateP95: Int64?

    package init?(_ final: LockstepFinal<TankDuelEngine>) {
        let g = final.state
        guard let r = g.result, r.end != .resign else { return nil }
        switch r.winner {
        case .some(0): winnerSide = "L"
        case .some(1): winnerSide = "R"
        default: winnerSide = "draw"
        }
        scoreL = Int64(r.scores[0])
        scoreR = Int64(r.scores[1])
        endTick = final.endTick
        fingerprint = LockstepWire.hex16(final.fingerprint)
        chain = LockstepWire.hex16(final.chain)
        reason = TankDuelReport.reasonName(r.end)
        lateP50 = final.lateP50
        lateP95 = final.lateP95
    }

    package static func reasonName(_ e: TankDuelEnd) -> String {
        switch e {
        case .target: "target"
        case .time: "time"
        case .golden: "golden"
        case .draw: "golden"
        case .resign: "resign"
        }
    }

    /// RPC 인자 `p_final`(jsonb). 늦음이 없으면 NSNull.
    package var payload: [String: Any] {
        [
            "winner_side": winnerSide, "scores": [scoreL, scoreR], "end_tick": endTick, "fp": fingerprint, "chain": chain,
            "reason": reason, "late_p50": lateP50.map { $0 as Any } ?? NSNull(), "late_p95": lateP95.map { $0 as Any } ?? NSNull(),
        ]
    }

    /// 두 기기가 같아야 하는 값 — 서버 견줌과 같다.
    package func agrees(with other: TankDuelReport) -> Bool {
        winnerSide == other.winnerSide && scoreL == other.scoreL && scoreR == other.scoreR && endTick == other.endTick
            && fingerprint == other.fingerprint && chain == other.chain && reason == other.reason
    }
}

/// 하트비트(`beat`) 재료 — 확정 걸음 · 확정 점수 · 최근 사슬 · 깃발.
package struct TankDuelBeat: Equatable, Sendable {
    package let confirmedTick: Int64
    package let scoreL: Int64
    package let scoreR: Int64
    package let checkpointTick: Int64?
    package let chain: String?
    /// "desync" 또는 nil.
    package let flag: String?

    package init(_ s: TankDuelSession) {
        let c = s.confirmedState
        confirmedTick = s.confirmedTick
        scoreL = Int64(c.scores[0])
        scoreR = Int64(c.scores[1])
        checkpointTick = s.chainSoFar?.tick
        chain = s.chainSoFar.map { LockstepWire.hex16($0.chain) }
        flag = s.desyncTick == nil ? nil : "desync"
    }
}
