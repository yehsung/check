import Foundation

// 아잉 윷놀이 혼자 연습판의 컴퓨터 상대(YUT/SPEC.md §4.3). 한 수 앞만 본다 — 움직임마다 점수를 매겨 가장 높은 것을 고른다.
// 점수: 내보내기 · 잡기(잡은 말이 멀리 왔을수록) · 지름길 자리에 서기 · 업기 · 앞으로 간 걸음 − 상대가 다음 한 번에 잡을 확률.
// 서버의 자리 비움 · 시간 초과 대신 두기(yut__auto_move)는 더 단순한 차례(잡기 → 나기 → 지름길 → 가장 멀리 온 말)다.
// 둘이 같을 필요는 없다(연습판은 로컬만).

package nonisolated enum YutBot {
    /// 고를 수 있는 움직임 가운데 하나. 없으면 nil.
    package static func choose(_ state: YutGameState) -> YutMove? {
        let moves = state.legalMoves()
        guard !moves.isEmpty else { return nil }
        let side = state.turnSide
        var best: (move: YutMove, score: Double)?
        for move in moves {
            let s = score(move, side: side, state: state)
            if best == nil || s > best!.score + 1e-9 { best = (move, s) }
        }
        return best?.move
    }

    /// 움직임 하나의 점수(높을수록 좋다).
    package static func score(_ move: YutMove, side: Int, state: YutGameState) -> Double {
        let count = Double(move.group.count)
        let fromPos = state.pieces[side][move.piece].pos
        var s = 0.0
        // 앞으로 간 걸음(남는 데까지 줄어든 만큼). 빽도는 음수가 된다.
        s += Double(YutBoard.stepsToOut(fromPos) - YutBoard.stepsToOut(move.to)) * 3 * count
        if move.exits { s += 40 * count }
        if !move.captures.isEmpty {
            s += 30 + 15  // 잡기 + 한 번 더 던지기
            for c in move.captures {
                let p = state.pieces[c.side][c.piece]
                s += Double(YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(p.pos)) * 3
            }
        }
        if [YutBoard.cornerRight, YutBoard.cornerTop, YutBoard.center].contains(move.to) { s += 10 * count }
        if !move.stacksWith.isEmpty { s += 6 * Double(move.stacksWith.count) }
        // 대기 말을 올리는 것보다 이미 나온 말을 키우는 쪽을 조금 앞세운다(말판에 아무도 없으면 상관없다).
        if fromPos == YutBoard.home { s -= 2 }
        // 도착 자리에서 상대가 다음 한 번에 잡을 확률 × 잃는 값.
        if YutBoard.isOnBoard(move.to) {
            let stack = count + Double(move.stacksWith.count)
            let travelled = Double(YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(move.to))
            s -= hitChance(at: move.to, bySidesOtherThan: side, state: state, ignoring: move) * (20 + travelled * 3) * stack
        }
        // 떠나는 자리에 남은 위험은 사라진다(묶음째 떠나므로 그 자리의 우리 말은 없다).
        if YutBoard.isOnBoard(fromPos) {
            let travelled = Double(YutBoard.stepsToOut(YutBoard.home) - YutBoard.stepsToOut(fromPos))
            s += hitChance(at: fromPos, bySidesOtherThan: side, state: state, ignoring: nil) * (20 + travelled * 3) * count * 0.5
        }
        return s
    }

    /// 다른 편 말이 다음 한 번 던져 이 자리에 설 확률(대략 — 결과 하나만 본다, 윷 · 모의 덤은 보지 않는다).
    package static func hitChance(at pos: Int, bySidesOtherThan side: Int, state: YutGameState, ignoring move: YutMove?) -> Double {
        var miss = 1.0
        for other in state.pieces.indices where other != side {
            var seen = Set<Int>()
            for p in state.pieces[other] where !p.isOut {
                let key = p.isHome ? YutBoard.home : p.pos
                guard seen.insert(key).inserted else { continue }
                if let move, move.captures.contains(where: { $0.side == other && state.pieces[other][$0.piece].pos == p.pos }) {
                    continue  // 이 움직임으로 잡혀 대기로 간다(대기 말은 아래에서 따로 센다)
                }
                var hit = 0.0
                for t in YutThrow.allCases {
                    if let d = YutBoard.destination(from: p.pos, prev: p.prev, throw: t), d.pos == pos { hit += t.probability }
                }
                miss *= (1 - min(hit, 1))
            }
        }
        return 1 - miss
    }
}
