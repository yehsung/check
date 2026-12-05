import Foundation
import Testing
@testable import CheckCore

// 아잉 윷놀이 규칙 시험(YUT/SPEC.md §2 Y-01 ~ Y-16). 전수 표 `Fixtures/yut/dest.tsv` 는 서버 하네스 시험 t_00_dest.sql 과
// **같은 파일**에서 나왔다 — 둘 중 하나가 갈리면 앱 연습판과 서버 판이 다른 자리로 말을 보낸다.

private let yrFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/yut")

private struct YRRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
    mutating func roll() -> Int { Int(next() % 16) }
}


/// 움직임 하나를 쓰고 결과를 돌려준다(규칙에 없으면 시험 실패).
@discardableResult
private func yrMove(_ g: inout YutGameState, _ result: YutThrow, _ piece: Int,
                    sourceLocation: SourceLocation = #_sourceLocation) throws -> YutMoveOutcome {
    let outcome = g.applyMove(result: result, piece: piece)
    return try #require(outcome, "규칙에 없는 움직임 \(result) / \(piece)", sourceLocation: sourceLocation)
}

@Suite("아잉 윷놀이 규칙 — 말판 · 윷 · 업기 · 잡기 · 지름길 · 빽도 · 참먹이")
struct V03xxYutRulesTests {
    @Test("전수 표 198줄이 서버 표와 같다(대기 · 29자리 × 들어온 자리 × 결과 여섯)")
    func destinationTableMatchesServerFixture() throws {
        let text = try String(contentsOf: yrFolder.appendingPathComponent("dest.tsv"), encoding: .utf8)
        let rows = text.split(separator: "\n").map { $0.split(separator: "\t").map(String.init) }
        #expect(rows.count == 198)
        for row in rows {
            let pos = Int(row[0])!, prev = Int(row[1])!, t = YutThrow(rawValue: Int(row[2])!)!
            let got = YutBoard.destination(from: pos, prev: prev, throw: t)
            if row[3] == "nil" {
                #expect(got == nil, "\(pos)/\(prev) \(t) 는 못 움직여야 한다")
            } else {
                #expect(got?.pos == Int(row[3]) && got?.prev == Int(row[4]), "\(pos)/\(prev) \(t) → \(String(describing: got))")
            }
        }
    }

    @Test("윷 열여섯 가지: 빽도 1 · 도 3 · 개 6 · 걸 4 · 윷 1 · 모 1(서버 yut__throw_of 와 같은 순서)")
    func throwTable() {
        #expect((0..<16).map { YutThrow.fromRoll($0).rawValue } == [-1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 4, 5])
        #expect(YutThrow.allCases.map(\.ways).reduce(0, +) == 16)
        #expect(YutThrow.allCases.filter(\.throwsAgain) == [.yut, .mo])
        #expect(YutThrow.allCases.allSatisfy { $0.sticksFlat.count == 4 })
        #expect(YutThrow.geol.sticksFlat.filter { $0 }.count == 3 && YutThrow.mo.sticksFlat.filter { $0 }.count == 0)
    }

    @Test("지름길: 모서리 · 방에 **서서** 시작해야 꺾는다(지나가면 곧게)")
    func shortcutsOnlyFromStandingCorners() {
        #expect(YutBoard.destination(from: 5, prev: -1, throw: .geol)?.pos == 22, "오른쪽 위 모서리에서 걸 = 방")
        #expect(YutBoard.destination(from: 4, prev: -1, throw: .geol)?.pos == 7, "4 에서 걸 = 모서리를 지나 7")
        #expect(YutBoard.destination(from: 5, prev: -1, throw: .yut)?.pos == 23, "방을 지나면 첫 대각 그대로 23")
        #expect(YutBoard.destination(from: 10, prev: -1, throw: .yut)?.pos == 27, "둘째 대각은 방을 지나 27")
        #expect(YutBoard.destination(from: 22, prev: 21, throw: .do_)?.pos == 27, "방에 서면 참먹이 쪽(27)")
        #expect(YutBoard.destination(from: 22, prev: 21, throw: .yut)?.pos == YutBoard.out, "방에서 윷 = 남")
    }

    @Test("참먹이: 딱 서면 아직 안 남 · 다음 앞 걸음에 난다 · 1 에서 빽도 = 참먹이")
    func startPointRules() {
        #expect(YutBoard.destination(from: 19, prev: -1, throw: .do_)! == (0, 19))
        #expect(YutBoard.destination(from: 0, prev: 19, throw: .do_)?.pos == YutBoard.out)
        #expect(YutBoard.destination(from: 0, prev: 19, throw: .backDo)?.pos == 19)
        #expect(YutBoard.destination(from: 0, prev: 28, throw: .backDo)?.pos == 28)
        #expect(YutBoard.destination(from: 1, prev: -1, throw: .backDo)! == (0, 19))
        #expect(YutBoard.destination(from: YutBoard.home, prev: -1, throw: .backDo) == nil, "대기 말은 빽도로 못 움직인다")
    }

    @Test("업기 · 잡기 · 덤 던지기 · 쓸 수 없는 결과는 버리고 차례를 넘긴다")
    func stackingCaptureBonusAndWaste() throws {
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
        // 빽도뿐인데 말판에 말이 없으면 버리고 넘긴다.
        g.applyThrow(.backDo)
        #expect(g.turnSeat == 1 && g.pending.isEmpty && g.phase == .throwing)
        // 1번: 도 → 1.
        g.applyThrow(.do_)
        try yrMove(&g, .do_, 0)
        #expect(g.pieces[1][0].pos == 1 && g.turnSeat == 0)
        // 0번: 윷(한 번 더) · 도 → 줄 [4, 1]. 도로 새 말 1 → 1번 말 잡음 → 덤 던지기.
        g.applyThrow(.yut)
        #expect(g.phase == .throwing && g.throwsLeft == 1)
        g.applyThrow(.do_)
        #expect(g.pending == [.yut, .do_] && g.phase == .moving)
        let capture = try yrMove(&g, .do_, 3)
        #expect(capture.move.piece == 0, "대기 말 아무 번호 → 가장 작은 대기 말")
        #expect(capture.bonusThrow && g.pieces[1][0].isHome && g.pieces[0][0].pos == 1)
        #expect(g.phase == .throwing && g.throwsLeft == 1 && g.pending == [.yut])
        // 덤 던지기 개 → 줄 [4, 2]. 개로 새 말 2 … 윷으로 1 → 5.
        g.applyThrow(.gae)
        try yrMove(&g, .gae, 1)
        let toCorner = try yrMove(&g, .yut, 0)
        #expect(toCorner.move.to == 5 && g.turnSeat == 1)
        // 1번 차례 넘김 → 0번: 걸 — 2 에 선 말을 5 로 → 업힘.
        g.applyThrow(.backDo)
        g.applyThrow(.geol)
        let moves = g.legalMoves()
        let stack = try #require(moves.first { $0.group == [1] })
        #expect(stack.to == 5 && stack.stacksWith == [0])
        try yrMove(&g, .geol, 1)
        #expect(g.pieces[0][0].pos == 5 && g.pieces[0][1].pos == 5)
        // 업힌 묶음은 함께 움직이고 함께 잡힌다.
        g.applyThrow(.do_)  // 1번: 새 말 1
        try yrMove(&g, .do_, 0)
        g.applyThrow(.do_)  // 0번: 업힌 묶음 5 → 20
        let pair = try #require(g.legalMoves().first { $0.group == [0, 1] })
        try yrMove(&g, .do_, pair.piece)
        #expect(g.pieces[0][0].pos == 20 && g.pieces[0][1].pos == 20)
    }

    @Test("4명 두 편: 0 · 2 대 1 · 3 이 말 넷을 함께 쓴다")
    func teamsSharePieces() throws {
        var g = YutGameState(setup: YutSetup(players: 4), firstSeat: 0)
        #expect(g.setup.teams && g.setup.sides == 2 && g.pieces.count == 2)
        g.applyThrow(.do_)
        try yrMove(&g, .do_, 0)
        g.applyThrow(.do_)                       // 1번 자리(편 1)
        try yrMove(&g, .do_, 0)  // 편 0 의 말을 잡는다
        #expect(g.pieces[0][0].isHome)
        g.applyThrow(.gae)                       // 1번 덤
        try yrMove(&g, .gae, 0)
        #expect(g.turnSeat == 2 && g.turnSide == 0, "2번 자리는 편 0")
        #expect(YutSetup(players: 4, teams: false).sides == 4)
        #expect(YutSetup(players: 3, teams: true).teams == false, "3명은 편 없음")
    }

    @Test("무작위 2,000판(넷 꾸밈) — 끝나고 · 한 자리에 두 편이 없고 · 말 수가 그대로")
    func randomGamesTerminate() {
        for setup in [YutSetup(players: 2), YutSetup(players: 3), YutSetup(players: 4), YutSetup(players: 4, teams: false)] {
            for seed in 0..<500 {
                var rng = YRRNG(state: UInt64(seed) &* 7919 &+ UInt64(setup.players * 31 + (setup.teams ? 1 : 0)))
                var g = YutGameState(setup: setup, firstSeat: seed % setup.players)
                var steps = 0
                while g.winnerSide == nil {
                    steps += 1
                    if steps > 20_000 { Issue.record("끝나지 않는다 \(setup) \(seed)"); break }
                    switch g.phase {
                    case .throwing: g.applyThrow(YutThrow.fromRoll(rng.roll()))
                    case .moving:
                        let moves = g.legalMoves()
                        guard !moves.isEmpty else { Issue.record("움직임 없는 moving"); return }
                        let m = moves[Int(rng.next() % UInt64(moves.count))]
                        if g.applyMove(result: m.result, piece: m.piece) == nil { Issue.record("legal 이 적용 안 된다 \(m)"); return }
                    case .finished: break
                    }
                    for pos in 0..<YutBoard.stationCount where g.occupants(at: pos).count > 1 {
                        Issue.record("한 자리에 두 편 \(pos)"); return
                    }
                }
                let sizesKept = g.pieces.allSatisfy { $0.count == setup.piecesPerSide }
                let winnerAllOut = g.pieces[g.winnerSide ?? 0].allSatisfy { $0.isOut }
                #expect(sizesKept && winnerAllOut)
            }
        }
    }

    @Test("컴퓨터 상대는 아무렇게나 두는 상대에게 70% 넘게 이긴다(1:1 400판)")
    func botBeatsRandom() {
        var wins = 0
        for seed in 0..<400 {
            var rng = YRRNG(state: UInt64(seed) &+ 99)
            var g = YutGameState(setup: YutSetup(players: 2), firstSeat: seed % 2)
            while g.winnerSide == nil {
                switch g.phase {
                case .throwing: g.applyThrow(YutThrow.fromRoll(rng.roll()))
                case .moving:
                    let moves = g.legalMoves()
                    let m = g.turnSide == 0 ? YutBot.choose(g)! : moves[Int(rng.next() % UInt64(moves.count))]
                    g.applyMove(result: m.result, piece: m.piece)
                case .finished: break
                }
            }
            if g.winnerSide == 0 { wins += 1 }
        }
        #expect(wins > 280, "컴퓨터 승 \(wins)/400")
    }
}
