import Foundation

// 아잉 윷놀이 규칙(내부 이름 yut) — 말판 · 윷 · 말 움직이기 · 업기 · 잡기 · 지름길 · 빽도 · 참먹이 · 편.
// 직접 작성. 정본은 설계서 YUT/SPEC.md §2(Y-01 ~ Y-16). 서버 판 파일(yut__dest · yut__legal · yut__apply)과 **같은 표**를
// 옮겼다 — 둘이 갈리면 시험(V03xxYutRulesTests 의 전수 표 · 서버 하네스 t_dest.sql 의 같은 표)이 빨갛게 된다.
//
// 말판 자리 번호(29칸, Y-01). 출발·도착점 참먹이는 오른쪽 아래 모서리 = 0.
//   바깥 둘레(시계 반대 방향): 0 → 1 2 3 4 → 5(오른쪽 위 모서리) → 6 7 8 9 → 10(왼쪽 위) → 11 12 13 14 → 15(왼쪽 아래) → 16 17 18 19 → 0
//   첫 대각(5 → 15): 20 21 → 22(방, 한가운데) → 23 24 → 15
//   둘째 대각(10 → 0): 25 26 → 22 → 27 28 → 0
// 말판 밖: 대기(-1) · 남(99).

/// 윷 한 번 던진 결과(Y-02). 원시값 = 움직이는 칸 수(빽도 −1).
package nonisolated enum YutThrow: Int, CaseIterable, Codable, Sendable, Comparable {
    case backDo = -1
    case do_ = 1
    case gae = 2
    case geol = 3
    case yut = 4
    case mo = 5

    package static func < (a: YutThrow, b: YutThrow) -> Bool { a.rawValue < b.rawValue }

    /// 윷 · 모는 한 번 더 던진다(Y-03).
    package var throwsAgain: Bool { self == .yut || self == .mo }

    /// 열여섯 가지 같은 확률(네 가락 각각 배 · 등 반반, 한 가락에 뒷도 표시) 가운데 이 결과가 나오는 가짓수(Y-02).
    /// 빽도 1 · 도 3 · 개 6 · 걸 4 · 윷 1 · 모 1 = 16. 서버 yut__roll() 과 같은 표.
    package var ways: Int {
        switch self {
        case .backDo: 1
        case .do_: 3
        case .gae: 6
        case .geol: 4
        case .yut: 1
        case .mo: 1
        }
    }

    package var probability: Double { Double(ways) / 16 }

    /// 0..<16 의 수 하나를 결과로 옮긴다(서버 yut__roll 과 같은 순서: 0 빽도 · 1–3 도 · 4–9 개 · 10–13 걸 · 14 윷 · 15 모).
    package static func fromRoll(_ r: Int) -> YutThrow {
        switch ((r % 16) + 16) % 16 {
        case 0: .backDo
        case 1...3: .do_
        case 4...9: .gae
        case 10...13: .geol
        case 14: .yut
        default: .mo
        }
    }

    /// 네 가락이 어떻게 떨어졌나(화면 그림용) — 배(평평한 쪽, true) 넷. 빽도는 표시 가락(0번)만 배.
    package var sticksFlat: [Bool] {
        switch self {
        case .backDo: [true, false, false, false]
        case .do_: [false, true, false, false]
        case .gae: [true, true, false, false]
        case .geol: [true, true, true, false]
        case .yut: [true, true, true, true]
        case .mo: [false, false, false, false]
        }
    }

    /// 화면 이름(코어 문구 한 곳).
    package var name: String {
        switch self {
        case .backDo: "빽도"
        case .do_: "도"
        case .gae: "개"
        case .geol: "걸"
        case .yut: "윷"
        case .mo: "모"
        }
    }
}

/// 말판 자리 상수 · 길(Y-01 · Y-06 · Y-07 · Y-08).
package nonisolated enum YutBoard {
    package static let home = -1
    package static let out = 99
    /// 참먹이(출발 · 도착점).
    package static let start = 0
    package static let cornerRight = 5
    package static let cornerTop = 10
    package static let cornerLeft = 15
    package static let center = 22
    package static let stationCount = 29

    /// 갈림 · 합침 자리 — 직전 자리(prev)를 기억해야 빽도 길이 정해진다(0 · 15 · 22).
    package static let mergePoints: Set<Int> = [0, 15, 22]

    package static func isOnBoard(_ pos: Int) -> Bool { (0..<stationCount).contains(pos) }

    /// 움직임을 **시작한 자리**에서 첫 걸음(Y-06 지름길 · Y-08 참먹이). 대기 말은 1 로 들어온다.
    static func firstStep(from pos: Int) -> Int {
        switch pos {
        case home: 1
        case start: out
        case cornerRight: 20
        case cornerTop: 25
        case center: 27
        default: nextStep(from: pos, cameFrom: nil)
        }
    }

    /// 지나가는 걸음 — 모서리 · 방에서 꺾지 않고 곧게 간다. 방(22)을 지날 때만 어느 대각에서 왔는지 본다.
    static func nextStep(from pos: Int, cameFrom: Int?) -> Int {
        switch pos {
        case 1...18: pos + 1
        case 19: start
        case start: out
        case 20: 21
        case 21: center
        case center: cameFrom == 26 ? 27 : 23
        case 23: 24
        case 24: cornerLeft
        case 25: 26
        case 26: center
        case 27: 28
        case 28: start
        default: out
        }
    }

    /// 빽도 한 칸(Y-07). 반환 = (갈 자리, 그 자리의 prev). 1 에서 물러나면 참먹이(0)에 선다(다음 앞 걸음이면 난다).
    package static func backStep(from pos: Int, prev: Int) -> (pos: Int, prev: Int) {
        switch pos {
        case 1: (start, 19)
        case 2...14 where pos != cornerRight && pos != cornerTop: (pos - 1, -1)
        case cornerRight: (4, -1)
        case cornerTop: (9, -1)
        case cornerLeft: prev == 24 ? (24, -1) : (14, -1)
        case 16: (cornerLeft, 14)
        case 17...19: (pos - 1, -1)
        case start: prev == 28 ? (28, -1) : (19, -1)
        case 20: (cornerRight, -1)
        case 21: (20, -1)
        case center: prev == 26 ? (26, -1) : (21, -1)
        case 23: (center, 21)
        case 24: (23, -1)
        case 25: (cornerTop, -1)
        case 26: (25, -1)
        case 27: (center, 26)
        case 28: (27, -1)
        default: (pos, prev)
        }
    }

    /// 한 결과로 갈 자리(Y-05 ~ Y-08). 대기 말 빽도 · 남은 말은 nil(못 움직임). prev 는 도착 자리가 갈림 · 합침 자리일 때만 뜻이 있다(그 밖은 −1).
    package static func destination(from pos: Int, prev: Int, throw t: YutThrow) -> (pos: Int, prev: Int)? {
        if pos == out { return nil }
        if t == .backDo {
            guard isOnBoard(pos) else { return nil }
            return backStep(from: pos, prev: prev)
        }
        var cur = pos
        var from: Int? = nil
        for i in 0..<t.rawValue {
            let next = i == 0 ? firstStep(from: cur) : nextStep(from: cur, cameFrom: from)
            if next == out { return (out, -1) }
            from = cur
            cur = next
        }
        return (cur, mergePoints.contains(cur) ? (from ?? -1) : -1)
    }

    /// 한 결과로 **지나는 자리들**(도착 포함 · 나가면 마지막이 `out`) — 화면의 점선 길 · 칸마다 폴짝(새 디자인 #d_GyLV4nDDYMBE ④).
    /// `destination` 과 같은 걸음이다(마지막 값이 늘 그 도착 자리). 못 움직이면 빈 줄.
    package static func path(from pos: Int, prev: Int, throw t: YutThrow) -> [Int] {
        if pos == out { return [] }
        if t == .backDo {
            guard isOnBoard(pos) else { return [] }
            return [backStep(from: pos, prev: prev).pos]
        }
        var steps: [Int] = []
        var cur = pos
        var from: Int? = nil
        for i in 0..<t.rawValue {
            let next = i == 0 ? firstStep(from: cur) : nextStep(from: cur, cameFrom: from)
            steps.append(next)
            if next == out { break }
            from = cur
            cur = next
        }
        return steps
    }

    /// 한 걸음씩 멈춰 가며(모든 모서리에서 꺾는) 남는 데까지 걸음 수 — 봇 평가 · 진행 표시용. 대기 12 · 남 0.
    package static func stepsToOut(_ pos: Int) -> Int {
        switch pos {
        case out: 0
        case home: 12
        case start: 1
        case 1...4: 12 - pos
        case cornerRight: 7
        case 6...9: 17 - pos
        case cornerTop: 7
        case 11...14: 21 - pos
        case cornerLeft: 6
        case 16...19: 21 - pos
        case 20: 6
        case 21: 5
        case center: 4
        case 23: 8
        case 24: 7
        case 25: 6
        case 26: 5
        case 27: 3
        case 28: 2
        default: 12
        }
    }

    /// 화면 자리(0...1 정사각 안). 오른쪽 아래가 참먹이, 위가 y 0.
    package static func point(_ pos: Int) -> (x: Double, y: Double) {
        let lo = 0.0, hi = 1.0
        func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        switch pos {
        case start: return (hi, hi)
        case 1...4: return (hi, lerp(hi, lo, Double(pos) / 5))
        case cornerRight: return (hi, lo)
        case 6...9: return (lerp(hi, lo, Double(pos - 5) / 5), lo)
        case cornerTop: return (lo, lo)
        case 11...14: return (lo, lerp(lo, hi, Double(pos - 10) / 5))
        case cornerLeft: return (lo, hi)
        case 16...19: return (lerp(lo, hi, Double(pos - 15) / 5), hi)
        case 20: return (lerp(hi, 0.5, 1.0 / 3), lerp(lo, 0.5, 1.0 / 3))
        case 21: return (lerp(hi, 0.5, 2.0 / 3), lerp(lo, 0.5, 2.0 / 3))
        case center: return (0.5, 0.5)
        case 23: return (lerp(0.5, lo, 1.0 / 3), lerp(0.5, hi, 1.0 / 3))
        case 24: return (lerp(0.5, lo, 2.0 / 3), lerp(0.5, hi, 2.0 / 3))
        case 25: return (lerp(lo, 0.5, 1.0 / 3), lerp(lo, 0.5, 1.0 / 3))
        case 26: return (lerp(lo, 0.5, 2.0 / 3), lerp(lo, 0.5, 2.0 / 3))
        case 27: return (lerp(0.5, hi, 1.0 / 3), lerp(0.5, hi, 1.0 / 3))
        case 28: return (lerp(0.5, hi, 2.0 / 3), lerp(0.5, hi, 2.0 / 3))
        default: return (hi, hi)
        }
    }

    /// 큰 자리(모서리 · 방) — 화면에서 크게 그린다.
    package static func isBigStation(_ pos: Int) -> Bool { [start, cornerRight, cornerTop, cornerLeft, center].contains(pos) }
}

/// 말 하나(Y-09). pos: 대기 −1 · 말판 0...28 · 남 99. prev: 갈림 · 합침 자리(0 · 15 · 22)에서만 뜻이 있다.
package nonisolated struct YutPiece: Codable, Equatable, Hashable, Sendable {
    package var pos: Int
    package var prev: Int

    package init(pos: Int = YutBoard.home, prev: Int = -1) {
        self.pos = pos
        self.prev = prev
    }

    package var isHome: Bool { pos == YutBoard.home }
    package var isOut: Bool { pos == YutBoard.out }
    package var isOnBoard: Bool { YutBoard.isOnBoard(pos) }
}

/// 한 판의 꾸밈(Y-12). 사람 수 2...4 · 4명이면 두 편(0·2 대 1·3)이 기본. 말 수는 편마다 4(Y-11).
package nonisolated struct YutSetup: Codable, Equatable, Hashable, Sendable {
    package var players: Int
    package var teams: Bool
    package var piecesPerSide: Int

    package init(players: Int, teams: Bool? = nil, piecesPerSide: Int = YutRules.piecesPerSide) {
        let n = min(max(players, 2), 4)
        self.players = n
        self.teams = n == 4 ? (teams ?? true) : false
        self.piecesPerSide = min(max(piecesPerSide, 1), 4)
    }

    package var sides: Int { teams ? 2 : players }
    package func side(ofSeat seat: Int) -> Int { teams ? seat % 2 : seat }
    package func seats(ofSide side: Int) -> [Int] { (0..<players).filter { self.side(ofSeat: $0) == side } }
}

/// 차례 안의 단계(Y-04). 던질 것이 남으면 throwing, 다 던졌고 쓸 결과가 있으면 moving, 판이 끝나면 finished.
package nonisolated enum YutPhase: String, Codable, Sendable {
    case throwing = "throw"
    case moving = "move"
    case finished
}

/// 고를 수 있는 움직임 하나 — 결과 하나를 말 하나(업힌 말이면 그 묶음)에 쓴다.
package nonisolated struct YutMove: Codable, Equatable, Hashable, Sendable {
    /// 쓸 결과.
    package var result: YutThrow
    /// 움직일 말(편 안 번호). 업힌 묶음이면 그 묶음의 가장 작은 번호, 대기 말이면 대기 말 가운데 가장 작은 번호.
    package var piece: Int
    /// 갈 자리(남이면 99).
    package var to: Int
    /// 도착 자리의 prev(갈림 · 합침 자리만).
    package var toPrev: Int
    /// 같이 움직이는 말(업힌 묶음 — 편 안 번호, 오름차순).
    package var group: [Int]
    /// 이 움직임으로 잡히는 말들(편, 번호).
    package var captures: [YutCapturedPiece]
    /// 이 움직임으로 새로 업히는 우리 편 말(편 안 번호).
    package var stacksWith: [Int]

    package var exits: Bool { to == YutBoard.out }
}

package nonisolated struct YutCapturedPiece: Codable, Equatable, Hashable, Sendable {
    package var side: Int
    package var piece: Int
}

/// 움직임 한 번의 결과(화면 움직임 · 소리 · 알림용).
package nonisolated struct YutMoveOutcome: Equatable, Sendable {
    package var move: YutMove
    package var side: Int
    package var from: Int
    package var bonusThrow: Bool
    package var won: Bool
}

/// 한 판 상태(Y-04 ~ Y-13). 혼자 연습판은 이 값을 그대로 굴리고, 온라인 판은 서버 state 를 이 모양으로 옮겨 그린다.
package nonisolated struct YutGameState: Codable, Equatable, Sendable {
    package var setup: YutSetup
    /// [편][말].
    package var pieces: [[YutPiece]]
    package var turnSeat: Int
    package var phase: YutPhase
    /// 아직 안 쓴 결과(던진 순서).
    package var pending: [YutThrow]
    /// 지금 차례에 남은 던지기 수.
    package var throwsLeft: Int
    package var winnerSide: Int?
    /// 차례가 넘어간 횟수(0 부터).
    package var turnIndex: Int
    /// 마지막에 던진 결과(화면용).
    package var lastThrow: YutThrow?

    package init(setup: YutSetup, firstSeat: Int = 0) {
        self.setup = setup
        self.pieces = Array(repeating: Array(repeating: YutPiece(), count: setup.piecesPerSide), count: setup.sides)
        self.turnSeat = min(max(firstSeat, 0), setup.players - 1)
        self.phase = .throwing
        self.pending = []
        self.throwsLeft = 1
        self.winnerSide = nil
        self.turnIndex = 0
        self.lastThrow = nil
    }

    package var turnSide: Int { setup.side(ofSeat: turnSeat) }

    package func outCount(side: Int) -> Int { pieces[side].filter(\.isOut).count }

    package func homeCount(side: Int) -> Int { pieces[side].filter(\.isHome).count }

    /// 편의 진행(0...1) — 결과 화면 · 봇용. 남은 걸음의 합으로 잰다.
    package func progress(side: Int) -> Double {
        let total = Double(pieces[side].count * YutBoard.stepsToOut(YutBoard.home))
        let left = Double(pieces[side].reduce(0) { $0 + YutBoard.stepsToOut($1.pos) })
        return total == 0 ? 1 : 1 - left / total
    }

    /// 자리 위의 말 묶음(편, 말 번호들).
    package func occupants(at pos: Int) -> [(side: Int, pieces: [Int])] {
        guard YutBoard.isOnBoard(pos) else { return [] }
        var result: [(side: Int, pieces: [Int])] = []
        for side in pieces.indices {
            let here = pieces[side].indices.filter { pieces[side][$0].pos == pos }
            if !here.isEmpty { result.append((side, here)) }
        }
        return result
    }

    /// 지금 차례 편이 고를 수 있는 움직임(Y-04). 같은 결과 값은 한 번만 본다(어느 칸의 같은 값이든 같다).
    package func legalMoves() -> [YutMove] {
        guard phase == .moving, winnerSide == nil else { return [] }
        var seen = Set<YutThrow>()
        var moves: [YutMove] = []
        for t in pending where seen.insert(t).inserted {
            moves += Self.moves(for: t, side: turnSide, pieces: pieces)
        }
        return moves
    }

    /// 결과 하나로 편이 할 수 있는 움직임. 대기 말은 하나만(가장 작은 번호), 업힌 묶음은 하나로 센다.
    package static func moves(for t: YutThrow, side: Int, pieces: [[YutPiece]]) -> [YutMove] {
        var moves: [YutMove] = []
        var doneGroups = Set<Int>()
        let mine = pieces[side]
        for idx in mine.indices {
            let p = mine[idx]
            if p.isOut { continue }
            if p.isHome {
                guard t != .backDo, !doneGroups.contains(YutBoard.home) else { continue }
                doneGroups.insert(YutBoard.home)
            } else {
                guard !doneGroups.contains(p.pos) else { continue }
                doneGroups.insert(p.pos)
            }
            guard let dest = YutBoard.destination(from: p.pos, prev: p.prev, throw: t) else { continue }
            let group = p.isHome ? [idx] : mine.indices.filter { mine[$0].pos == p.pos }
            var captures: [YutCapturedPiece] = []
            var stacks: [Int] = []
            if YutBoard.isOnBoard(dest.pos) {
                for other in pieces.indices {
                    for j in pieces[other].indices where pieces[other][j].pos == dest.pos {
                        if other == side {
                            if !group.contains(j) { stacks.append(j) }
                        } else {
                            captures.append(YutCapturedPiece(side: other, piece: j))
                        }
                    }
                }
            }
            moves.append(YutMove(result: t, piece: group.min() ?? idx, to: dest.pos, toPrev: dest.prev,
                                 group: group.sorted(), captures: captures, stacksWith: stacks.sorted()))
        }
        return moves
    }

    /// 던진 결과를 넣는다(Y-03 · Y-04). 던질 수 없는 단계면 false.
    @discardableResult
    package mutating func applyThrow(_ t: YutThrow) -> Bool {
        guard phase == .throwing, throwsLeft > 0, winnerSide == nil else { return false }
        throwsLeft -= 1
        lastThrow = t
        pending.append(t)
        if t.throwsAgain { throwsLeft += 1 }
        settleAfterAction()
        return true
    }

    /// 움직임 하나를 쓴다(Y-05 ~ Y-11). 규칙에 없는 움직임이면 nil.
    @discardableResult
    package mutating func applyMove(result: YutThrow, piece: Int) -> YutMoveOutcome? {
        guard phase == .moving, winnerSide == nil, let k = pending.firstIndex(of: result) else { return nil }
        let side = turnSide
        guard pieces[side].indices.contains(piece) else { return nil }
        let candidates = Self.moves(for: result, side: side, pieces: pieces)
        guard let move = candidates.first(where: { $0.group.contains(piece) || ($0.piece == piece) })
            ?? candidates.first(where: { pieces[side][piece].isHome && pieces[side][$0.piece].isHome })
        else { return nil }
        let from = pieces[side][move.piece].pos
        pending.remove(at: k)
        for j in move.group {
            pieces[side][j] = YutPiece(pos: move.to, prev: move.toPrev)
        }
        for c in move.captures {
            pieces[c.side][c.piece] = YutPiece()
        }
        let bonus = !move.captures.isEmpty
        if bonus { throwsLeft += 1 }
        var won = false
        if pieces[side].allSatisfy(\.isOut) {
            winnerSide = side
            phase = .finished
            pending = []
            throwsLeft = 0
            won = true
        } else {
            settleAfterAction()
        }
        return YutMoveOutcome(move: move, side: side, from: from, bonusThrow: bonus, won: won)
    }

    /// 던지기 · 움직이기 뒤 단계를 맞춘다: 던질 것이 남으면 throwing, 쓸 결과가 있으면 moving, 쓸 수 없는 결과는 버리고
    /// 아무것도 안 남으면 다음 차례(Y-04).
    package mutating func settleAfterAction() {
        guard winnerSide == nil else { phase = .finished; return }
        if throwsLeft > 0 { phase = .throwing; return }
        let side = turnSide
        pending = pending.filter { !Self.moves(for: $0, side: side, pieces: pieces).isEmpty }
        if pending.isEmpty {
            passTurn()
        } else {
            phase = .moving
        }
    }

    /// 다음 자리로 차례를 넘긴다.
    package mutating func passTurn() {
        turnSeat = (turnSeat + 1) % setup.players
        turnIndex += 1
        pending = []
        throwsLeft = 1
        phase = .throwing
    }
}

/// 규칙 상수(서버 yut_* 상수와 같다).
package nonisolated enum YutRules {
    /// 편마다 말 수(Y-11).
    package static let piecesPerSide = 4
    /// 사람 수.
    package static let minPlayers = 2
    package static let maxPlayers = 4
    /// 한 결정(던지기 · 고르기) 시간(서버 yut_decision_ms 와 같다).
    package static let decisionSeconds: Double = 15
    /// 연달아 이만큼 시간이 지나면 자리 비움(서버 yut_away_after_timeouts).
    package static let awayAfterTimeouts = 3
}
