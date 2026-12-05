import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · 대표 #72E864D8〕 대화방 키보드 내리기 — 안드로이드 판 13(a6679032)과 같은 규칙. 화면 부품은 `#if os(iOS)` 라 맥 시험이 못 그린다 —
/// 배선을 주석 걷은 소스로 잰다(실제 손짓은 시뮬레이터 UI 시험 · 화면 잠금 풀린 때).
@MainActor
@Suite("1.0.24 — 대화방 키보드 내리기")
struct V1024ChatKeyboardTests {
    @Test("두 방: 아래로 끌면 내림(.interactively) · 빈 곳 누름 칸은 글 목록 **뒤**(background) — 말풍선 · 사진 · 얼굴 누름과 길게 누르기가 먼저 · 쓰던 글은 안 건드림")
    func wiring() throws {
        let part = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/ChatKeyboardDismiss.swift").filter { !$0.isWhitespace }
        #expect(part.contains("UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)"))
        #expect(part.contains("frame(maxWidth:.infinity,minHeight:minHeight,alignment:alignment).background{Color.clear.contentShape(Rectangle()).onTapGesture{ChatKeyboard.dismiss()}"),
                "누름 칸이 글 목록 뒤가 아니다 — 앞에 깔면 말풍선 · 사진 · 얼굴 누름을 먹는다")
        #expect(!part.contains(".overlay") && !part.contains("simultaneousGesture") && !part.contains("draft"))

        let one = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(one.contains(".scrollDismissesKeyboard(.interactively)"))
        #expect(one.contains(".padding(.bottom,8).chatEmptySpaceDismissesKeyboard(minHeight:visibleHeight,alignment:.bottom)"),
                "1:1 짧은 대화가 아래에 붙던 모습이 바뀌었거나 빈 곳 칸이 없다")
        #expect(one.contains("visibleHeight=max(0,new.containerHeight-new.topInset-new.bottomInset)"))

        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(group.contains(".scrollDismissesKeyboard(.interactively)"), "그룹 방은 끌어도 키보드가 안 내려간다")
        #expect(group.contains(".padding(.bottom,12).chatEmptySpaceDismissesKeyboard(minHeight:visibleHeight,alignment:.top)"))
        #expect(group.contains("visibleHeight=max(0,new.containerHeight-new.topInset-new.bottomInset)"))
    }
}
