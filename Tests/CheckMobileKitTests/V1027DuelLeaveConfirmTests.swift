@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 12-18 기능 조사 3번 · 대표 #d_hUCVFoSoK4by "지금 하기"〕 루비를 건 1:1 테트리스 · 길건너 · 알까기 판에서 뒤로 가기를 누르면
/// '나가면 져요'를 먼저 묻는다. 판이 흐르는 동안 시스템 뒤로를 숨기고 ‹ → 아래 확인 시트 → [나가기]면 게임 탭 첫 화면(마작 나가기와 같은 길).
/// 판정 · 글은 `GamesDuelLeave.swift` 의 `#if os(iOS)` 밖이라 값으로 재고, 세 판 화면 배선은 소스 계약으로 본다.
@MainActor
@Suite("1.0.27 — 1:1 테트리스 · 길건너 · 알까기 뒤로 가기 확인(3번)")
struct V1027DuelLeaveConfirmTests {
    @Test("언제 묻나 — 판이 흐르는 중(3-2-1 · 판)만 · 준비 · 끝난 판 · 다른 기기가 두는 테트리스는 묻지 않음 · 알까기는 끝나기 전")
    func rules() {
        let stages: [GamesTetrisDuelChrome.Stage] = [.waiting, .countdown, .playing, .finished]
        #expect(stages.filter { GamesDuelLeaveRules.asksTetris(stage: $0, playingElsewhere: false) } == [.countdown, .playing])
        #expect(stages.allSatisfy { !GamesDuelLeaveRules.asksTetris(stage: $0, playingElsewhere: true) }, "다른 기기가 두는 판인데 묻는다")
        let asked = [CrossyDuelPhase.lobby, .ready, .countdown, .playing, .finished].filter { GamesDuelLeaveRules.asksCrossy(phase: $0) }
        #expect(asked == [.countdown, .playing], "\(asked)")
        #expect(GamesDuelLeaveRules.asksAlkkagi(isFinished: false) && !GamesDuelLeaveRules.asksAlkkagi(isFinished: true))
    }

    @Test("글 — 안드로이드 판 16 과 같다: '판을 나갈까요?' · '지금 나가면 이 판은 져요.' · [나가기] · [취소]")
    func copy() {
        #expect(GamesDuelLeaveText.title == "판을 나갈까요?")
        #expect(GamesDuelLeaveText.message == "지금 나가면 이 판은 져요.")
        #expect(GamesDuelLeaveText.confirm == "나가기" && GamesDuelLeaveText.cancel == "취소")
    }

    @Test("배선 — 세 판 화면이 같은 수정자 · 판이 흐를 때만 시스템 뒤로를 숨기고 ‹ → 확인 시트 → 게임 탭 첫 화면(갈래로 가르지 않음)")
    func wiring() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/Games/" + path).filter { !$0.isWhitespace }
        }
        #expect(try code("GamesTetrisDuelMatch.swift").contains(
            ".modifier(GamesDuelLeaveGuard(asks:GamesDuelLeaveRules.asksTetris(stage:chrome.stage,playingElsewhere:chrome.playingElsewhere),router:store.context.router))"))
        #expect(try code("GamesCrossyDuelMatch.swift").contains(
            ".modifier(GamesDuelLeaveGuard(asks:GamesDuelLeaveRules.asksCrossy(phase:phase),router:store.context.router))"))
        #expect(try code("GamesAlkkagiMatch.swift").contains(
            ".modifier(GamesDuelLeaveGuard(asks:GamesDuelLeaveRules.asksAlkkagi(isFinished:state.phase==.finished),router:store.context.router))"))
        let guardCode = try GamesChessSpectateTests.block(of: "structGamesDuelLeaveGuard:ViewModifier", in: try code("GamesDuelLeave.swift"))
        #expect(guardCode.contains("content.navigationBarBackButtonHidden(asks)"), "판 화면을 갈래로 갈랐다(신원이 바뀌면 판이 접힌다)")
        #expect(guardCode.contains("ifasks{ToolbarItem(placement:.topBarLeading){Button{confirming=true}label:{Image(systemName:\"chevron.left\")}"))
        #expect(guardCode.contains(".accessibilityLabel(GamesDuelLeaveText.backLabel)"))
        #expect(guardCode.contains("AingConfirmSheet(title:GamesDuelLeaveText.title,message:GamesDuelLeaveText.message,confirmTitle:GamesDuelLeaveText.confirm,cancelTitle:GamesDuelLeaveText.cancel"))
        #expect(guardCode.contains("onConfirm:{confirming=falserouter.popToRoot(.games)}"), "[나가기]가 마작 나가기와 같은 길이 아니다")
        #expect(!guardCode.contains("destructive:false"), "[나가기]가 위험 단추가 아니다(AingConfirmSheet 기본 = 위험)")
        #expect(!guardCode.contains("resign"), "나가기가 기권을 보낸다(기권은 판 안 [기권] 하나)")
        for banned in ["confirmationDialog", ".alert("] { #expect(!guardCode.contains(banned)) }
    }
}
