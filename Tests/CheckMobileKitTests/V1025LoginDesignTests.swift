import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 §9 로그인 · 가입 — BrandHeader(제목 28 / 700 · 한 줄 13) · [로그인] 주 단추 · 구글 보조 · 코드 칸 여섯.
@MainActor
@Suite("1.0.25 로그인 · 가입 — 주 단추 · 코드 칸 여섯")
struct V1025LoginDesignTests {
    static let views = "Sources/CheckMobileKit/Session/MobileSessionViews.swift"

    @Test("머리: 제목 28 / 700 · 한 줄 type13 label2 · 입력 기호 칸 22")
    func header() throws {
        let code = try IntegrationContractTests.code(Self.views)
        let header = try GamesChessSpectateTests.block(of: "struct MobileBrandHeader: View", in: code)
        #expect(header.contains(".scaledFont(size: 28, weight: .bold, relativeTo: .title)") && header.contains(".font(MobileTheme.type13)"))
        #expect(code.contains("static let iconWidth: CGFloat = 22") && code.contains("static let rowHeight: CGFloat = 52"))
        #expect(!code.contains("MobileStartButtonStyle"), "옛 그라디언트 단추 모양이 남았다")
    }

    @Test("코드 칸 여섯: 48 × 56 · 모서리 14 · 지금 칸 테 2 · 입력은 보이지 않는 oneTimeCode 한 칸 · 숫자 여섯 자까지")
    func codeCells() throws {
        let code = try IntegrationContractTests.code(Self.views)
        #expect(code.contains("static let codeCellWidth: CGFloat = 48") && code.contains("static let codeCellHeight: CGFloat = 56")
                && code.contains("static let codeCellRadius: CGFloat = 14"))
        #expect(MobilePasswordResetStore.codeLength == 6)
        let cells = try GamesChessSpectateTests.block(of: "struct MobileCodeCells<Field: Hashable>: View", in: code)
        #expect(cells.contains(".textContentType(.oneTimeCode)") && cells.contains(".keyboardType(.numberPad)") && cells.contains(".onSubmit(onSubmit)"))
        #expect(cells.contains("ForEach(0..<length") && cells.contains("lineWidth: isCurrent ? 2 : MobileTheme.hairline"))
        #expect(cells.contains("normalizedCode(new).prefix(length)"))
        #expect(cells.contains("prompt: Text(verbatim: \"\")"), "라벨이 자리표시로 칸 뒤에 비친다")
    }

    @Test("구글 = 보조 단추 바탕(회색 단추와 같은 바탕 · 가장자리)")
    func google() throws {
        let social = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift")
        #expect(social.contains(".background(Capsule().fill(MobileTheme.surface).aingEdge(Capsule()))"))
    }
}
