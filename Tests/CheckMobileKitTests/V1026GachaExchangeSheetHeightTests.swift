import CoreGraphics
import Testing
@testable import CheckMobileKit

// 폰 1.0.26 — 조각 교환 시트 높이 = 내용 높이. 모바일 디자인 동의(큰 시트는 세 줄일 때 화면 약 2/3 가 비었다 —
// HANDOFF-ios §2-3) · 결재 #d_UMZl7FceLmbN '조각 교환은 폰 · 서버까지 함께 바꾸기'. 본보기 = `AingConfirmSheet`(재서 `.height(measured)`).
// 시트 뷰는 iOS 전용이라 맥 스위트가 못 그린다 — 판정은 돌려서, 배선은 주석을 걷은 소스로 잰다.
@Suite("폰 1.0.26 — 조각 교환 시트 높이")
@MainActor
struct V1026GachaExchangeSheetHeightTests {
    nonisolated static let viewsPath = "Sources/CheckMobileKit/Me/MeGachaViews.swift"

    // 없으면: 못 잰 0 으로 높이 0 시트가 서거나, 소수 높이에서 마지막 줄이 잘려 쓸데없는 스크롤이 생기는 결함이 초록.
    @Test("판정: 머리 + 내용 · 소수는 올림 · 둘 중 하나라도 못 쟀으면 nil(큰 시트) · 여백 위 8 · 아래 24 = 테마 space2 · space6")
    func fittedHeightRule() throws {
        #expect(MeGachaExchangeSheetRules.fittedHeight(header: 52, content: 300) == 352)
        #expect(MeGachaExchangeSheetRules.fittedHeight(header: 52, content: 300.2) == 353)
        #expect(MeGachaExchangeSheetRules.fittedHeight(header: 0, content: 300) == nil)
        #expect(MeGachaExchangeSheetRules.fittedHeight(header: 52, content: 0) == nil)
        // 기준선: 줄이 늘면 높이도 는다(판정이 상수를 돌려주지 않는다).
        let three = MeGachaExchangeSheetRules.fittedHeight(header: 60, content: 3 * 68 + 60)
        let eight = MeGachaExchangeSheetRules.fittedHeight(header: 60, content: 8 * 68 + 60)
        #expect((three ?? 0) < (eight ?? 0))
        // 테마(iOS 전용 — 맥 스위트는 소스로 읽는다)의 space2 · space6 와 같은 수다(옛 시트 여백 그대로).
        let theme = try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileTheme.swift")
        #expect(theme.contains("package static let space2: CGFloat = 8") && MeGachaExchangeSheetRules.contentTop == 8)
        #expect(theme.contains("package static let space6: CGFloat = 24") && MeGachaExchangeSheetRules.contentBottom == 24)
    }

    // 없으면: 판정만 있고 시트가 여전히 [.large] 이거나, 머리 · 내용 중 하나만 재어 시트가 잘리는 결함이 초록.
    @Test("배선: 교환 시트는 머리 · 내용을 재서 .height(잰 값) · 못 쟀으면 .large · 안은 여전히 ScrollView · 기준선: 확률 시트는 그대로 .large")
    func exchangeSheetWiring() throws {
        let views = try IntegrationContractTests.code(Self.viewsPath)
        let sheet = try GamesChessSpectateTests.block(of: "struct MeGachaExchangeSheet: View", in: views).filter { !$0.isWhitespace }
        #expect(!sheet.contains(".presentationDetents([.large])"), "교환 시트가 아직 큰 시트에 묶였다")
        #expect(sheet.contains(".presentationDetents([exchangeDetent])"))
        #expect(sheet.contains("MeGachaExchangeSheetRules.fittedHeight(header:headerHeight,content:contentHeight).map{.height($0)}??.large"))
        #expect(sheet.contains("onClose:{dismiss()}).onGeometryChange(for:CGFloat.self){$0.size.height}action:{headerHeight=$0}"), "머리를 안 잰다")
        #expect(sheet.contains(".padding(.bottom,MeGachaExchangeSheetRules.contentBottom).onGeometryChange(for:CGFloat.self){$0.size.height}action:{contentHeight=$0}"),
                "내용(여백 포함)을 안 잰다")
        #expect(sheet.contains(".padding(.top,MeGachaExchangeSheetRules.contentTop)"))
        #expect(sheet.contains("ScrollView{") && sheet.contains(".scrollBounceBehavior(.basedOnSize)"), "넘칠 때 안에서 스크롤하는 자리가 없다")
        // 기준선: 같은 파일의 확률 시트는 그대로(이 시험이 교환 시트 덩이만 읽는다).
        let all = views.filter { !$0.isWhitespace }
        #expect(all.components(separatedBy: ".presentationDetents([.large])").count - 1 == 1)
    }
}
