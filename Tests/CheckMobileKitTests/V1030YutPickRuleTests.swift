@testable import CheckCore
import CoreGraphics
import Foundation
import Testing

// 대표 확정 #d_w4LHqlxyiRT0(12-22) — 말을 누르면 쌓인 결과 전부로 갈 수 있는 곳이 잔상으로, 잔상을 누르면 그 결과로. 값으로 잰다.
// 앞 규칙(고리 · 한 번 더 누르기 — V1029YutStackTapRuleTests)을 대신한다. 화면은 이 규칙이 낸 뜻(`Tap`)만 따른다.

private let g = GamesYutGeometry(side: 360)

private func game(_ mine: [Int], _ theirs: [Int] = [-1, -1, -1, -1], pending: [YutThrow]) -> YutGameState {
    var s = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
    s.pieces = [mine.map { YutPiece(pos: $0) }, theirs.map { YutPiece(pos: $0) }]
    s.phase = .moving; s.pending = pending; s.throwsLeft = 0
    return s
}

/// 화면이 하는 그대로 한 점을 누른다.
private func press(_ p: CGPoint, _ s: YutGameState, picked: Int?, opacity: Double = 1) -> GamesYutPickRule.Tap {
    let legal = s.legalMoves()
    let sources = GamesYutPickRule.sources(legal: legal, in: s, newPieceOpacity: opacity)
    let pick = GamesYutPickRule.effectivePick(picked, legal: legal, in: s, sources: sources)
    return GamesYutPickRule.tap(at: p, picked: pick, sources: sources,
                                targets: GamesYutPickRule.targets(from: pick, legal: legal, in: s, geometry: g), geometry: g)
}
private func targets(_ s: YutGameState, _ pick: Int) -> [GamesYutPickRule.Target] {
    GamesYutPickRule.targets(from: pick, legal: s.legalMoves(), in: s, geometry: g)
}
private func body(_ source: Int) -> CGPoint { g.pieceCenter(GamesYutPickRule.foot(of: source, geometry: g)) }
private let home = YutBoard.home

@Suite("1.0.30 윷 말 고르기 규칙 — 갈 곳 전부 · 순서는 사람이")
struct V1030YutPickRuleTests {
    @Test("윷 · 모 · 걸이 쌓이면 갈 곳이 셋 다 보이고, 마지막에 나온 걸을 먼저 써도 윷 · 모가 남는다")
    func anyOrder() throws {
        var s = game([3, 8, -1, -1], pending: [.yut, .mo, .geol])
        let t = targets(s, 3)
        #expect(Set(t.map(\.move.result)) == [.yut, .mo, .geol] && Set(t.map(\.move.to)) == [7, 8, 6])
        let geol = try #require(t.first { $0.move.result == .geol })
        #expect(press(g.pieceCenter(geol.foot), s, picked: 3) == .move(geol.move))
        #expect(s.applyMove(result: geol.move.result, piece: geol.move.piece) != nil)
        #expect(s.pending == [.yut, .mo] && s.phase == .moving)
    }

    @Test("새 말: 판 안 방 아래 · 아랫줄 위 가운데 — 눌러 고르고 · 다른 말로 바꾸고 · 빈 곳/같은 말로 취소")
    func newPieceSwitchCancel() {
        #expect(g.newPieceFoot.x == g.point(YutBoard.center).x)
        #expect(g.newPieceFoot.y > g.point(YutBoard.center).y + 20 && g.newPieceFoot.y < g.point(17).y - 20)
        let s = game([2, -1, -1, -1], pending: [.geol])
        #expect(press(body(home), s, picked: nil) == .pick(home))
        let label = CGPoint(x: g.newPieceFoot.x, y: g.newPieceFoot.y - g.pieceHeight * 1.2)
        #expect(press(label, s, picked: nil) == .pick(home), "'새 말' 글자를 눌러도 새 말이다")
        #expect(press(body(2), s, picked: home) == .pick(2))
        #expect(press(body(home), s, picked: home) == .cancel)
        #expect(press(CGPoint(x: 100, y: 180), s, picked: home) == .cancel)
        // 아랫줄 16 · 17 · 18 에 말이 서 있어도 새 말과 따로 눌린다.
        let crowded = game([17, 18, -1, -1], pending: [.do_])
        #expect(press(body(home), crowded, picked: nil) == .pick(home))
        #expect(press(body(17), crowded, picked: nil) == .pick(17) && press(body(18), crowded, picked: nil) == .pick(18))
    }

    @Test("윷이 깔려 있는 동안 새 말은 없고(저절로 고르지도 않는다) · 걷히면 하나뿐인 말이 저절로 골라진다")
    func newPieceWaitsForTheSticks() {
        let landed = GamesYutPickRule.newPieceOpacity(event: .thrown(.geol), elapsed: GamesYutThrowMotion.landed)
        #expect(landed == 0 && GamesYutPickRule.newPieceOpacity(event: .thrown(.geol), elapsed: GamesYutThrowMotion.end) == 1)
        #expect(GamesYutPickRule.newPieceOpacity(event: nil, elapsed: 0) == 1)
        let s = game([-1, -1, -1, -1], pending: [.geol])
        #expect(press(body(home), s, picked: nil, opacity: landed) == .cancel)
        #expect(GamesYutPickRule.effectivePick(nil, legal: s.legalMoves(), in: s, sources: [home]) == home)
        #expect(press(g.pieceCenter(g.point(3)), s, picked: nil) == .move(s.legalMoves()[0]))
        // 판 위 말도 있으면 윷이 깔린 동안 그 말이 '하나뿐'이라고 저절로 골라지면 안 된다.
        let two = game([2, -1, -1, -1], pending: [.geol])
        #expect(GamesYutPickRule.effectivePick(nil, legal: two.legalMoves(), in: two, sources: [2]) == nil)
    }

    @Test("잡기 · 업기 · 빽도: 그 칸에 겹친 잔상도, 그 자리 말도 눌러 간다")
    func occupied() throws {
        let capture = game([6, 2, -1, -1], [9, 9, -1, -1], pending: [.yut, .geol])
        let c = try #require(targets(capture, 6).first { !$0.move.captures.isEmpty })
        #expect(c.move.captures.count == 2 && c.foot.y == g.point(9).y)
        #expect(press(g.pieceCenter(c.foot), capture, picked: 6) == .move(c.move) && press(body(9), capture, picked: 6) == .move(c.move))
        let stack = game([3, 5, -1, -1], pending: [.gae])
        let t = try #require(targets(stack, 3).first)
        #expect(t.move.stacksWith == [1])
        #expect(press(g.pieceCenter(t.foot), stack, picked: 3) == .move(t.move) && press(body(5), stack, picked: 3) == .move(t.move))
        #expect(press(body(5), stack, picked: nil) == .pick(5), "아직 안 골랐으면 그 말을 고른다")
        let back = game([6, -1, -1, -1], [5, -1, -1, -1], pending: [.backDo])
        #expect(press(body(5), back, picked: 6) == .move(back.legalMoves()[0]))
    }

    @Test("지름길 · 업힌 묶음 · 나가기: 나가는 잔상은 하나 · 판 밖 아래 · 작은 결과를 쓴다")
    func shortcutStackAndExit() throws {
        let corner = game([5, 5, -1, -1], pending: [.geol])
        let t = try #require(targets(corner, 5).first)
        #expect(t.move.to == YutBoard.center && t.move.group == [0, 1])
        let out = game([28, 18, 99, 99], pending: [.yut, .geol])
        let exits = targets(out, 28)
        #expect(exits.count == 1 && exits[0].move.exits && exits[0].move.result == .geol)
        #expect(exits[0].foot.y > g.side * 0.99 && press(g.pieceCenter(exits[0].foot), out, picked: 28) == .move(exits[0].move))
    }

    /// 아무 판에서나 보이는 잔상을 누르면 늘 그 잔상의 수가 간다(옆 잔상 · 말이 가로채지 않는다).
    @Test("무작위 판 3000: 모든 잔상 가운데 = 그 수 · 모든 고를 말 가운데 = 그 말(잔상이 덮은 자리 빼고)")
    func everyTargetIsReachable() {
        var seed: UInt64 = 1_222
        func rnd(_ n: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((seed >> 33) % UInt64(n)) }
        var pressed = 0
        for _ in 0..<3_000 {
            func side(_ avoid: Set<Int>) -> [Int] {
                (0..<4).map { _ in let r = rnd(34); let p = r < 29 ? r : (r < 32 ? -1 : 99); return avoid.contains(p) && p >= 0 && p < 99 ? -1 : p }
            }
            let mine = side([])
            let s = game(mine, side(Set(mine)), pending: (0...rnd(3)).map { _ in YutThrow.fromRoll(rnd(16)) })
            let legal = s.legalMoves()
            for source in GamesYutPickRule.sources(legal: legal, in: s) {
                #expect(press(body(source), s, picked: 999) == .pick(source) || Set(legal.map { GamesYutPickRule.source($0, in: s) }).count == 1)
                for t in targets(s, source) {
                    pressed += 1
                    #expect(press(g.pieceCenter(t.foot), s, picked: source) == .move(t.move), "\(s.pieces) \(s.pending) \(source) → \(t.move)")
                }
            }
        }
        #expect(pressed > 5_000)
    }

    /// 대표 12-22 "그냥 완전 겹쳐도 되거나 살짝만 틀고 거의 겹쳐도 되니 … 지금은 이동하는 칸이 어딘지 헷갈릴정도야".
    /// 전에는 말이 있는 칸의 잔상을 말 키의 절반 위로 띄워 다음 칸처럼 보였다. 되돌리면 빨강이다.
    @Test("말이 있는 칸의 잔상: 높이는 그 칸 그대로 · 옆으로 말 폭의 5분의 1 안 · 서 있는 말과의 한가운데가 그 칸 — 스물아홉 칸 모두, 잡기 · 업기 · 업힌 말")
    func ghostStaysOnItsStation() throws {
        var checked = 0
        for to in 0..<YutBoard.stationCount {
            for from in [YutBoard.home] + Array(0..<YutBoard.stationCount) where from != to {
                for t in YutThrow.allCases where YutBoard.destination(from: from, prev: -1, throw: t)?.pos == to {
                    let boards = [game([from, -1, -1, -1], [to, -1, -1, -1], pending: [t]), game([from, -1, -1, -1], [to, to, to, -1], pending: [t]),
                                  game([from, to, -1, -1], pending: [t]), game([from, to, to, -1], pending: [t])]
                    for s in boards {
                        let ts = targets(s, from)
                        guard let ghost = ts.first(where: { !$0.move.exits && $0.move.to == to }) else { continue }
                        let cell = g.point(to), standing = GamesYutPickRule.standingFoot(to, targets: ts, geometry: g)
                        #expect(ghost.foot.y == cell.y && standing.y == cell.y, "\(from)→\(to): 위아래로 떴다")
                        #expect(abs(ghost.foot.x - cell.x) <= g.pieceWidth * 0.2 && abs((ghost.foot.x + standing.x) / 2 - cell.x) < 0.01)
                        // 둘 다 알아보게 — 완전히 포개지지는 않는다.
                        #expect(ghost.foot.x - standing.x >= g.pieceWidth * 0.3)
                        // 칸 동그라미 · 서 있는 말 · 잔상 어디를 눌러도 그 칸으로 간다.
                        for p in [cell, g.pieceCenter(standing), g.pieceCenter(ghost.foot)] {
                            #expect(press(p, s, picked: from) == .move(ghost.move), "\(from)→\(to) \(s.pieces)")
                        }
                        checked += 1
                    }
                }
            }
        }
        #expect(checked > 300)
        // 갈 곳이 아닌 칸의 말은 제자리다.
        #expect(GamesYutPickRule.standingFoot(9, targets: [], geometry: g) == g.point(9))
    }

    @Test("붙은 칸 셋에 말이 서 있고 갈 곳이 셋이어도, 칸마다 그 칸으로 간다")
    func crowdedNeighbours() throws {
        for (from, cells) in [(1, [2, 3, 4]), (5, [6, 7, 8]), (12, [13, 14, 15]), (15, [16, 17, 18])] {
            for s in [game([from, -1, -1, -1], cells + [-1], pending: [.do_, .gae, .geol]), game([from] + cells, pending: [.do_, .gae, .geol])] {
                let ts = targets(s, from).filter { cells.contains($0.move.to) }
                #expect(from == 5 || from == 15 || ts.count == 3)
                for t in ts {
                    #expect(press(g.point(t.move.to), s, picked: from) == .move(t.move))
                    #expect(press(g.pieceCenter(t.foot), s, picked: from) == .move(t.move))
                    #expect(press(g.pieceCenter(GamesYutPickRule.standingFoot(t.move.to, targets: ts, geometry: g)), s, picked: from) == .move(t.move))
                }
            }
        }
    }

    @Test("새 말은 서 있던 자리에서 떠난다 · 상대 새 말은 참먹이에서")
    func entryStartsWhereItStood() {
        let m = GamesYutMove(side: 0, pieces: [0], from: home, path: [1, 2, 3], captured: [], stackedCount: nil)
        #expect(m.foot(at: 0, geometry: g, homeFoot: g.newPieceFoot).point == g.newPieceFoot)
        #expect(m.foot(at: 0, geometry: g).point == g.point(YutBoard.start))
    }
}
