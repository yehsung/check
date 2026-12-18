import Testing
@testable import CheckMobileKit

// 폰 1.0.26 — 신고 시트 본문 인용 상자 바탕 = `fill`. 받은 말풍선 색(`bubbleIn`)은 밝은 판에서 시트 면(`surface`)과 같은 값이라
// 인용 상자가 시트에 묻혔다(모바일 디자인 · 대표 출시 전 확인 카드 — 안드로이드 판 15 와 나란히). 배너 · 1:1 말풍선 신고 둘 다 이 상자다.
@Suite("폰 1.0.26 — 신고 시트 인용 상자 바탕")
@MainActor
struct V1026ReportQuoteFillTests {
    // 없으면: 인용 상자가 다시 bubbleIn(밝은 판 = 시트 면과 같은 색)으로 돌아가 시트에 묻히는 결함이 초록.
    @Test("인용 상자 바탕 = fill('자세히' 칸과 같은 바탕) · bubbleIn 아님 · 기준선: 밝은 판 bubbleIn == surface(그래서 묻혔다) · fill 은 다르다")
    func quoteBoxUsesFill() throws {
        let sheets = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesBlockSheets.swift")
        let quoted = try GamesChessSpectateTests.block(of: "private func quotedMessage(", in: sheets).filter { !$0.isWhitespace }
        #expect(quoted.contains(".background(RoundedRectangle(cornerRadius:MobileTheme.innerRadius,style:.continuous).fill(MobileTheme.fill))"),
                "인용 상자 바탕이 fill 이 아니다")
        #expect(!quoted.contains("bubbleIn"), "인용 상자가 받은 말풍선 색이다 — 밝은 판에서 시트 면과 같다")
        // '자세히' 칸과 같은 바탕(같은 파일 · 같은 모서리).
        let all = sheets.filter { !$0.isWhitespace }
        #expect(all.components(separatedBy: ".fill(MobileTheme.fill))").count - 1 >= 2)
        // 기준선: 이 고침의 까닭 — 밝은 판 받은 말풍선 = 시트 면. fill 은 면과 다른 색(두 판 모두).
        #expect(MobileThemePalette.bubbleIn.light == MobileThemePalette.surface.light)
        #expect(MobileThemePalette.fill.light != MobileThemePalette.surface.light && MobileThemePalette.fill.dark != MobileThemePalette.surface.dark)
    }
}
