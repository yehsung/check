import CheckCore
@testable import CheckMobileKit
import CoreGraphics
import Foundation
import Testing

// 아잉 윷놀이 새 판(디자인 확정 #d_GyLV4nDDYMBE ③ ~ ⑥ · 12-11) — 지나는 길 · 판 앞뒤로 알아낸 일(던짐 · 옮김 · 잡기 · 업기) ·
// 윷가락 배 수 · 던지기 끝 모습 · 말판 그림 자리.

@MainActor
@Suite("1.0.26 — 윷놀이 새 판: 길 · 움직임 알아내기 · 윷가락 · 말판 자리")
struct V1026YutScreenTests {
    private func state(_ me: [Int], _ bot: [Int], turn: Int = 0, phase: YutPhase = .moving, pending: [YutThrow] = [.gae]) -> YutGameState {
        var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: turn)
        g.pieces = [me.map { YutPiece(pos: $0) }, bot.map { YutPiece(pos: $0) }]
        g.phase = phase
        g.pending = pending
        g.throwsLeft = 0
        return g
    }

    @Test("말 누르기 규칙 한 곳: 두 번 누르기면 첫 누름은 길만 · 같은 말 다시 = 옮김 · 한 번 누르기면 바로 옮김 · 폰 판이 이 규칙만 쓴다")
    func tapRuleLivesInOnePlace() throws {
        let moves = state([3, -1, -1, -1], [5, 13, 13, -1]).legalMoves()
        let a = try #require(moves.first)
        let b = try #require(moves.last)
        #expect(a != b)
        #expect(GamesYutTapRule.tap(a, picked: nil, secondTap: true) == .show(a))
        #expect(GamesYutTapRule.tap(a, picked: a, secondTap: true) == .move(a))
        #expect(GamesYutTapRule.tap(b, picked: a, secondTap: true) == .show(b), "다른 말을 누르면 그 말의 길로 바뀐다")
        #expect(GamesYutTapRule.tap(a, picked: nil, secondTap: false) == .move(a))
        #expect(GamesYutTapRule.tap(a, picked: nil) == (GamesYutTapRule.confirmsWithSecondTap ? .show(a) : .move(a)))
        let src = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesYutMatch.swift")
        // 〔12-22〕 판 위 말 누름은 `GamesYutTapRule.stackTap`(도착 고리 자리 판정 → 그 밖은 `tap`)을, 기다리는 말은 `tap` 을 거친다(값 시험 V1029YutStackTapRuleTests).
        #expect(src.components(separatedBy: "GamesYutTapRule.stackTap(").count - 1 == 1, "판 말 누름이 stackTap 규칙을 거친다")
        #expect(src.components(separatedBy: "GamesYutTapRule.tap(").count - 1 == 1, "기다리는 말이 규칙을 거친다")
        #expect(!src.contains("if picked == move"), "규칙을 건너뛴 누르기가 남았다")
    }

    @Test("지나는 길: 마지막 값이 늘 도착 자리 · 모서리 지름길 · 대기 말은 1부터 · 나가면 끝이 out · 빽도 한 칸")
    func paths() {
        #expect(YutBoard.path(from: 3, prev: -1, throw: .gae) == [4, 5])
        #expect(YutBoard.path(from: YutBoard.home, prev: -1, throw: .geol) == [1, 2, 3])
        #expect(YutBoard.path(from: 5, prev: -1, throw: .geol) == [20, 21, 22], "모서리에서 꺾는다")
        #expect(YutBoard.path(from: 18, prev: -1, throw: .yut) == [19, 0, YutBoard.out])
        #expect(YutBoard.path(from: 1, prev: -1, throw: .backDo) == [0])
        #expect(YutBoard.path(from: YutBoard.home, prev: -1, throw: .backDo).isEmpty)
        for pos in [YutBoard.home] + Array(0..<YutBoard.stationCount) {
            for t in YutThrow.allCases {
                let d = YutBoard.destination(from: pos, prev: -1, throw: t)
                #expect(YutBoard.path(from: pos, prev: -1, throw: t).last == d?.pos, "\(pos) \(t)")
            }
        }
    }

    @Test("알아내기: 던짐 · 옮김(길) · 잡기 · 업기 · 대기 말 올리기 · 같으면 nil")
    func events() throws {
        let before = state([3, -1, -1, -1], [5, 13, 13, -1], phase: .throwing, pending: [])
        var thrown = before
        thrown.phase = .moving
        thrown.pending = [.gae]
        thrown.lastThrow = .gae
        #expect(GamesYutEvent.diff(before: before, after: thrown) == .thrown(.gae))
        #expect(GamesYutEvent.diff(before: thrown, after: thrown) == nil)

        var captured = thrown
        captured.pieces[0][0] = YutPiece(pos: 5)
        captured.pieces[1][0] = YutPiece()
        captured.pending = []
        captured.phase = .throwing
        guard case .moved(let move) = try #require(GamesYutEvent.diff(before: thrown, after: captured)) else { Issue.record("옮김이 아니다"); return }
        #expect(move.side == 0 && move.pieces == [0] && move.from == 3 && move.path == [4, 5] && move.stackedCount == nil)
        #expect(move.captured.count == 1 && move.captured[0].side == 1 && move.captured[0].at == 5)

        let pair = state([16, 18, -1, -1], [5, -1, -1, -1])
        var stacked = pair
        stacked.pieces[0][0] = YutPiece(pos: 18)
        guard case .moved(let s) = try #require(GamesYutEvent.diff(before: pair, after: stacked)) else { Issue.record("업기가 아니다"); return }
        #expect(s.path == [17, 18] && s.stackedCount == 2 && s.captured.isEmpty)

        let fresh = state([-1, -1, -1, -1], [5, -1, -1, -1], pending: [.do_])
        var entered = fresh
        entered.pieces[0][2] = YutPiece(pos: 1)
        guard case .moved(let e) = try #require(GamesYutEvent.diff(before: fresh, after: entered)) else { Issue.record("올리기가 아니다"); return }
        #expect(e.from == YutBoard.home && e.path == [1] && e.pieces == [2])
    }

    @Test("폴짝: 칸마다 자리 점을 지나고 끝에 도착 자리 · 나가는 말은 사라진다 · 잡힌 말은 튕겨 흐려진다")
    func hops() {
        let g = GamesYutGeometry(side: 360)
        let move = GamesYutMove(side: 0, pieces: [0], from: 3, path: [4, 5], captured: [(side: 1, piece: 0, at: 5)], stackedCount: nil)
        #expect(move.foot(at: 0, geometry: g).point == g.point(3))
        let mid = move.foot(at: GamesYutMove.hop, geometry: g)
        #expect(abs(mid.point.x - g.point(4).x) < 0.01 && abs(mid.point.y - g.point(4).y) < 0.01 && mid.lift < 0.01)
        #expect(move.foot(at: GamesYutMove.hop * 0.5, geometry: g).lift > 10, "칸 사이에서 뛴다")
        #expect(move.foot(at: 10, geometry: g).point == g.point(5))
        let exit = GamesYutMove(side: 0, pieces: [0], from: 19, path: [0, YutBoard.out], captured: [], stackedCount: nil)
        #expect(exit.foot(at: 10, geometry: g).opacity == 0)
        #expect(move.flung(at: 0.3, geometry: g).opacity == 1 && move.flung(at: 2 * GamesYutMove.hop + GamesYutMove.fling, geometry: g).opacity < 0.01)
    }

    @Test("윷가락: 배 수 = 결과(빽도는 빽 가락 하나만) · 다 던지면 시안 자리에 멈춘다 · 끝나면 사라진다")
    func sticks() {
        let counts: [YutThrow: Int] = [.do_: 1, .gae: 2, .geol: 3, .yut: 4, .mo: 0, .backDo: 1]
        for (t, n) in counts {
            let f = GamesYutThrowMotion.flats(t)
            #expect(f.filter { $0 }.count == n, "\(t)")
            if t == .backDo { #expect(f == [false, false, true, false], "빽도는 빽 가락 하나만 배") }
            if t == .do_ || t == .gae { #expect(!f[GamesYutThrowMotion.backStick], "\(t): 빽 가락이 배면 빽도로 읽힌다") }
        }
        let flats = GamesYutThrowMotion.flats(.gae)
        for i in 0..<4 {
            let s = GamesYutThrowMotion.stick(i, at: GamesYutThrowMotion.landed + 0.3, flat: flats[i])
            #expect(abs(s.x - GamesYutThrowMotion.sticks[i].x) < 0.001 && abs(s.y - GamesYutThrowMotion.sticks[i].y) < 0.001 && s.height == 0)
            #expect(s.frame == (flats[i] ? 8 : 0) || !flats[i], "배 위 가락은 8장(배)에 멈춘다 — \(i)")
            #expect(GamesYutThrowMotion.stick(i, at: GamesYutThrowMotion.end + 0.01, flat: flats[i]).opacity == 0)
            #expect(GamesYutThrowMotion.stick(i, at: 0.3, flat: flats[i]).height > 0, "날아오는 중")
        }
    }

    @Test("말판 그림 자리: 네 모서리가 그림의 15.5% · 84.5% · 가운데가 한가운데 · 참먹이는 오른쪽 아래")
    func geometry() {
        let g = GamesYutGeometry(side: 1000)
        #expect(abs(g.point(YutBoard.start).x - 844.8) < 0.2 && abs(g.point(YutBoard.start).y - 844.8) < 0.2)
        #expect(abs(g.point(YutBoard.cornerTop).x - 155.2) < 0.2 && abs(g.point(YutBoard.cornerTop).y - 155.2) < 0.2)
        #expect(g.point(YutBoard.center) == CGPoint(x: 500, y: 500))
        #expect(g.point(YutBoard.home) == g.point(YutBoard.start) && g.point(YutBoard.out) == g.point(YutBoard.start))
        #expect(g.board(0, 0) == CGPoint(x: 500, y: 500) && g.board(0.4, -0.4) == g.point(YutBoard.start))
    }

    @Test("판 화면 · 문구: 탭 막대 숨김 · 공통 결과 덮개 · 그림 받기 · 두 번 눌러 옮기기 · 확인 창은 아래 시트")
    func screenSource() throws {
        #expect(TabBarPolicy.hidesTabBar(on: .yutMatch))
        let src = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesYutMatch.swift")
        #expect(src.contains(".hidesTabBar(for: .yutMatch)") && src.contains("GamesResultOverlay(") && src.contains("GamesResultActions("))
        #expect(src.contains("GamesYutTugArt.shared.refreshIfNeeded") && src.contains("AingConfirmSheet("))
        #expect(src.contains("handle(GamesYutTapRule.tap(move, picked: picked))"), "누르기는 한 곳의 규칙(한 번 / 두 번)을 따른다")
        #expect(YutNoticeText.pickPiece(.gae) == "개! 빛나는 말을 눌러 두 칸 가요" && YutNoticeText.throwDetail(.gae) == "배 두 개 · 두 칸 가요")
        #expect(YutNoticeText.seatCounts(home: 3, board: 1, out: 0) == "기다림 3 · 판 위 1 · 남 0")
    }

    @Test("캡처 장면: 여섯 장면이 상태를 만들고 연습은 새 판")
    func demoScenes() {
        typealias S = MobileDemoPhone1018Route.Scene
        for scene in [S.yutPick, .yutThrow, .yutLanded, .yutStack, .yutCapture, .yutWon] {
            #expect(MobileDemoPhone1018Route.yutScene(scene) != nil, "\(scene)")
            #expect(MobileDemoPhone1018Route(demoRoute: scene.rawValue)?.yutScene == scene)
        }
        #expect(MobileDemoPhone1018Route.yutScene(.yutPractice) == nil && MobileDemoPhone1018Route(demoRoute: "games/yut/practice")?.scene.destination == .yut)
    }
}
