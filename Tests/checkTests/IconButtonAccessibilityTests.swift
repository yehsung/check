import Testing
@testable import check

// 맥 0.4.9 — B11 아이콘 단추 화면 읽기 이름(12-18 미룬 일 · 정할 것 없음). 그림뿐인 단추 37곳이 `IconButton` 하나를 지난다.
@Suite("맥 0.4.9 — 아이콘 단추 화면 읽기 이름(B11)")
struct IconButtonAccessibilityTests {
    @Test("이름 = 말풍선 글 · 단축키 표기는 뺀다 · 다 빼면 원래 글")
    func nameFromHelp() {
        #expect(IconButton.accessibilityName(for: "뒤로") == "뒤로")
        #expect(IconButton.accessibilityName(for: "새로고침 (⌘R)") == "새로고침")
        #expect(IconButton.accessibilityName(for: "창 닫기 ⌥⌘W") == "창 닫기")
        #expect(IconButton.accessibilityName(for: "AI 토큰 순위") == "AI 토큰 순위")
        #expect(IconButton.accessibilityName(for: "⌘K") == "⌘K")
    }

    @Test("말풍선 모디파이어 — 기본은 도움말로도 싣고, 아이콘 단추는 싣지 않는다(같은 말 두 번 읽힘 방지)")
    func hintToggle() {
        #expect(CheckTooltipModifier(text: "뒤로").announcesHint)
        #expect(!CheckTooltipModifier(text: "뒤로", announcesHint: false).announcesHint)
    }
}
