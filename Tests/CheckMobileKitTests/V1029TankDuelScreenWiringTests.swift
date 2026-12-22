import Foundation
import Testing
@testable import CheckMobileKit

// 〔12-22 입력 연결 검토 ③ · 상시 규칙 #r_xstqW2MNqxbG — 게임마다 전체 시험에 '화면 입력이 엔진에 닿는다'를 지키는 시험〕
//
// 판 화면(`GamesTankDuelScreen.swift` · `GamesTankDuelStage.swift`)은 `#if os(iOS)` · SwiftUI 손짓이라 맥 `swift test` 가 굽지도 누르지도 못한다.
// 스토어 시험(`V1028TankDuelStickMoveTests` 등)은 `GamesStore.setTankDuelMoves` 부터 시작한다 — 그 앞 고리(막대 손짓 → 닫힘 → 스토어)를
// 누가 바꿔도(예: 닫힘을 코어 '놓기 전용' `syncMoves` 로 되돌림 = 12-21 고장 꼴) 전체 시험은 초록이었다.
// 이 묶음은 그 고리를 주석을 걷은 소스로 늘 지킨다(진짜 손가락 증거는 XCUITest `AingCheckTankDuelTouchTests` — 출시 관문 `ios/scripts/run-game-touch-tests.sh`(ios-1029 · GAME_TOUCH_TESTS)).
@MainActor
@Suite("탱크 1:1 판 화면 배선 — 막대 · 겨눔 · 발사 · 지뢰 · 매 장 다시 건넴이 스토어에 닿는다(주석 걷고 · 12-22 검토 ③)")
struct V1029TankDuelScreenWiringTests {
    /// 주석을 걷고 빈칸 · 줄바꿈까지 뺀 글.
    private func compact(_ relative: String) throws -> String {
        try IntegrationContractTests.code(relative).filter { !$0.isWhitespace }
    }

    @Test("판 화면 닫힘: onMove → GamesStore.setTankDuelMoves · onAim → aim(screenDirection:) · onFire → pressFire · onMine → pressMine")
    func screenClosures() throws {
        let screen = try compact("Sources/CheckMobileKit/Games/GamesTankDuelScreen.swift")
        #expect(screen.contains("onMove:{store.setTankDuelMoves($0)}"), "이동 막대 닫힘이 GamesStore.setTankDuelMoves 로 안 간다")
        #expect(screen.contains("onAim:{duel.aim(screenDirection:$0)}"), "겨눔 막대 닫힘이 코어 aim 으로 안 간다")
        #expect(screen.contains("onFire:{duel.pressFire()}"), "발사 닫힘이 코어 pressFire 로 안 간다")
        #expect(screen.contains("onMine:{duel.pressMine()}"), "지뢰 닫힘이 코어 pressMine 으로 안 간다")
        // 판 화면이 코어 '놓기 전용' 안전망을 바로 부르면 누름이 코어에 안 닿는다(12-21 고장 — TankMoveLatch.sync 는 새로 누르지 않는다).
        #expect(!screen.contains("syncMoves("), "판 화면이 코어 syncMoves(놓기 전용)를 바로 부른다")
        #expect(!screen.contains("releaseHeldMoves("), "판 화면이 코어 releaseHeldMoves(놓기 전용)를 바로 부른다")
    }

    @Test("판 화면 매 장: TimelineView 안에서 GamesStore.syncTankDuelMoves() — 그다음 판 모양을 만든다")
    func perFrameResync() throws {
        let screen = try compact("Sources/CheckMobileKit/Games/GamesTankDuelScreen.swift")
        let timeline = try #require(screen.range(of: "TimelineView(.animation("), "판 화면 TimelineView 가 없다")
        let sync = try #require(screen.range(of: "let_=store.syncTankDuelMoves()"), "매 장 다시 건넴(store.syncTankDuelMoves())이 없다")
        let model = try #require(screen.range(of: "GamesTankDuelMatchModel.duel(store:duel"), "판 모양 만들기가 없다")
        #expect(timeline.upperBound <= sync.lowerBound && sync.upperBound <= model.lowerBound, "다시 건넴이 TimelineView 안 · 판 모양 앞이 아니다")
    }

    @Test("조작 띠: 이동 막대 끌기 → onMove(비트) · 떼면 onMove(0) — 판 몸통이 닫힘을 띠에 그대로 넘긴다")
    func controlsBand() throws {
        let stage = try compact("Sources/CheckMobileKit/Games/GamesTankDuelStage.swift")
        #expect(stage.contains(".onChange(of:moveDrag){_,tinonMove(t.map(GamesTankControlLayout.moveBits)??0)}"),
                "이동 막대 손짓이 onMove(비트) 로 안 간다")
        #expect(stage.contains("onMove:onMove,onAim:onAim,onFire:onFire,onMine:onMine"), "판 몸통이 닫힘을 조작 띠에 안 넘긴다")
        // 띠가 사라지면(판 끝 — 결과 단추 · 화면 떠남) 이동을 놓는다(12-22 검토 ① — 쥔 채 끝난 값이 다음 판에 남지 않게).
        #expect(stage.contains(".onDisappear{onMove(0)}"), "조작 띠가 사라질 때 이동을 안 놓는다")
        // 준비 기다림에도 이동 막대만 손가락을 받는다 · 겨눔 · 지뢰는 키를 받을 때만(12-22 검토 ④).
        #expect(stage.contains(".sticks(enabled:store.takesKeys,holdsMove:store.holdsMoveStick)"), "판 모양이 이동 막대 받기를 안 싣는다")
        #expect(stage.contains(".allowsHitTesting(enabled||holdsMove)"), "이동 막대가 준비 기다림에 손가락을 안 받는다")
        #expect(stage.components(separatedBy: ".allowsHitTesting(enabled)").count - 1 == 2, "지뢰 · 겨눔이 키를 받을 때만 손을 받지 않는다")
    }
}
