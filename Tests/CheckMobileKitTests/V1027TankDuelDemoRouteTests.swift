@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 아잉 탱크 1:1 데모 라우트(폰 1.0.27 — 출시 전 실제 화면 결재 캡처). 라우트 글자 → 장면 · 기기 안 판이 판 화면 값 한 벌을 채우는지.
@MainActor
@Suite("탱크 1:1 데모 라우트 — 로비 · 판 진행 · 결과")
struct V1027TankDuelDemoRouteTests {
    @Test("라우트 셋만 푼다(앞뒤 슬래시 · 대문자 다듬기) · 다른 글자는 nil · 로비만 판을 안 그린다")
    func parses() {
        #expect(MobileDemoTankDuelRoute(demoRoute: "games/tank-duel")?.scene == .lobby)
        #expect(MobileDemoTankDuelRoute(demoRoute: " /Games/Tank-Duel/Match/ ")?.scene == .match)
        #expect(MobileDemoTankDuelRoute(demoRoute: "games/tank-duel/result")?.scene == .result)
        for raw in ["games/tank", "games/tank-duel/x", "", "games"] { #expect(MobileDemoTankDuelRoute(demoRoute: raw) == nil, "\(raw)") }
        #expect(MobileDemoTankDuelRoute(demoRoute: "games/tank-duel")?.showsBoard == false)
        #expect(MobileDemoTankDuelRoute(demoRoute: "games/tank-duel/match")?.showsBoard == true)
        // 기준선: 미니게임 라우트 `games/tank` 는 이 길이 가로채지 않는다(혼자 탱크는 숨김 — 라우트가 따로 푼다).
        #expect(Set(MobileDemoTankDuelRoute.Scene.allCases.map(\.rawValue)) == ["games/tank-duel", "games/tank-duel/match", "games/tank-duel/result"])
    }

    @Test("판 진행: 시작 연출을 지나 판 중 — 조작 막대 켜짐 · 시계 · 그림 · 결과 없음, 시간이 가면 판이 움직인다")
    func matchBoard() {
        let board = GamesTankDuelDemoBoard(finishedOnly: false)
        let m = board.model(myCharacter: nil)
        #expect(m.controls == .sticks(enabled: true))
        #expect(m.scene.result == nil && m.scene.picture != nil && m.scene.clockText != nil)
        #expect(board.engine.phase != .intro, "시작 연출에서 찍힌다")
        let tick = board.engine.tickNo
        let t0 = Date(timeIntervalSince1970: 1_000)
        board.advance(to: t0)
        for i in 1...20 { board.advance(to: t0.addingTimeInterval(Double(i) * 0.05)) }
        #expect(board.engine.tickNo > tick, "판이 안 움직인다")
    }

    @Test("결과: 끝난 판 — 결과 카드 값(점수 · 까닭) · 결과 단추 둘(잠금 풀림) · 시간이 가도 그대로")
    func resultBoard() throws {
        let board = GamesTankDuelDemoBoard(finishedOnly: true)
        #expect(board.engine.isFinished)
        let m = board.model(myCharacter: nil)
        let result = try #require(m.scene.result)
        #expect(Int(result.mine) == board.engine.scores[0] && Int(result.theirs) == board.engine.scores[1])
        #expect(!result.reason.isEmpty)
        guard case .result(_, _, let unlocked, let primaryEnabled) = m.controls else { Issue.record("결과 단추가 아니다"); return }
        #expect(unlocked && primaryEnabled)
        let tick = board.engine.tickNo
        board.advance(to: Date())
        board.advance(to: Date().addingTimeInterval(5))
        #expect(board.engine.tickNo == tick)
    }
}
