@testable import CheckCore
import CoreGraphics
import Foundation
import Testing

// 1.0.29 가 막은 고장(말 그림이 도착 고리를 덮은 자리 — 잡기 · 업기 · 빽도 · '나는' 수의 참먹이 — 에서 눌러도 안 가던 것)이
// 새 조작(`GamesYutPickRule`)에서도 안 나는지 모든 자리에서 잰다. 앞 규칙의 값 시험(V1029YutStackTapRuleTests)을 대신한다.

private let g = GamesYutGeometry(side: 360)
private let home = YutBoard.home
private let none = [home, home, home, home]

private func game(_ mine: [Int], _ theirs: [Int] = none, _ t: YutThrow) -> YutGameState {
    var s = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
    s.pieces = [mine.map { YutPiece(pos: $0) }, theirs.map { YutPiece(pos: $0) }]
    s.phase = .moving; s.pending = [t]; s.throwsLeft = 0
    return s
}

/// 화면이 하는 그대로 한 점을 누른다.
private func press(_ foot: CGPoint, _ s: YutGameState, picked: Int?) -> GamesYutPickRule.Tap {
    let legal = s.legalMoves()
    let sources = GamesYutPickRule.sources(legal: legal, in: s)
    let pick = GamesYutPickRule.effectivePick(picked, legal: legal, in: s, sources: sources)
    return GamesYutPickRule.tap(at: g.pieceCenter(foot), picked: pick, sources: sources,
                                targets: GamesYutPickRule.targets(from: pick, legal: legal, in: s, geometry: g), geometry: g)
}
private func target(_ s: YutGameState, _ pick: Int) -> GamesYutPickRule.Target? {
    GamesYutPickRule.targets(from: pick, legal: s.legalMoves(), in: s, geometry: g).first
}

@Suite("0.4.12 윷 — 말이 서 있는 도착 자리 · 나는 자리에서도 누르면 간다(1.0.29 고장 자리)")
struct V0412YutOldRingSpotsTests {
    @Test("모든 자리 · 모든 결과: 도착 칸에 상대 말이나 내 말이 서 있어도 잔상도 그 말도 누르면 간다")
    func occupiedEverywhere() throws {
        var captures = 0, stacks = 0, backs = 0
        for from in YutBoard.start...28 {
            for t in YutThrow.allCases {
                guard let to = target(game([from, home, home, home], none, t), from)?.move.to, YutBoard.isOnBoard(to), to != from else { continue }
                let capture = game([from, home, home, home], [to, home, home, home], t)
                let c = try #require(target(capture, from))
                #expect(!c.move.captures.isEmpty && press(c.foot, capture, picked: from) == .move(c.move), "잡기 \(from) → \(to) 잔상")
                #expect(press(GamesYutPickRule.standingFoot(to, targets: [c], geometry: g), capture, picked: from) == .move(c.move), "잡기 \(from) → \(to) 상대 말")
                captures += 1
                let stack = game([from, to, home, home], none, t)
                let k = try #require(target(stack, from))
                #expect(k.move.stacksWith == [1] && press(k.foot, stack, picked: from) == .move(k.move), "업기 \(from) → \(to) 잔상")
                #expect(press(GamesYutPickRule.standingFoot(to, targets: [k], geometry: g), stack, picked: from) == .move(k.move), "업기 \(from) → \(to) 내 말")
                stacks += 1
                if t == .backDo { backs += 1 }
            }
        }
        #expect(captures >= 80 && stacks == captures && backs >= 20, "잰 자리 \(captures) · 빽도 \(backs)")
    }

    @Test("나는 자리: 참먹이에 내 말 · 상대 말이 서 있어도 나가는 잔상을 누르면 난다 · 참먹이의 내 말은 따로 고를 수 있다")
    func exitWithPieceOnStart() throws {
        var exits = 0
        for from in 1...28 {
            for t in YutThrow.allCases {
                guard target(game([from, home, home, home], none, t), from)?.move.exits == true else { continue }
                for (mine, theirs) in [([from, YutBoard.start, home, home], none), ([from, home, home, home], [YutBoard.start, home, home, home])] {
                    let s = game(mine, theirs, t)
                    let out = try #require(target(s, from))
                    #expect(out.move.exits && press(out.foot, s, picked: from) == .move(out.move), "\(from) 에서 \(t) 로 나가기")
                }
                exits += 1
            }
        }
        #expect(exits >= 5, "잰 자리 \(exits)")
        let s = game([18, YutBoard.start, home, home], none, .geol)
        #expect(press(g.point(YutBoard.start), s, picked: 18) == .pick(YutBoard.start))
    }

    @Test("업힐 자리에 선 내 말도 골라 쓸 수 있다: 고른 것을 풀고 누르면 그 말이 골라진다")
    func stackedSpotStaysPickable() {
        let s = game([3, 5, home, home], none, .gae)
        #expect(press(g.point(3), s, picked: 3) == .cancel)
        #expect(press(g.point(5), s, picked: nil) == .pick(5))
    }
}
