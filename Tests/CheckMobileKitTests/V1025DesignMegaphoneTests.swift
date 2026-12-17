import Testing
@testable import CheckMobileKit

/// 새 디자인 3단계 — 확성기 띠 · 지난 글 · 보내기 시트(SCREENS §3 확성기 두 줄). 아이폰 뷰는 맥 시험이 못 보니 소스를 읽는다.
/// 표시 규칙(줄 수 · 시간 · 자리 · 쓸어 닫기)은 그대로인지도 같이 본다.
@Suite("새 디자인 3단계 — 확성기")
@MainActor
struct V1025DesignMegaphoneTests {
    static let overlayPath = "Sources/CheckMobileKit/Messages/MegaphoneBannerOverlay.swift"

    @Test("띠: 유리 모서리 24 · 얼굴 32 · 이름 type15 600 · 확성기 선 기호 accent · ✕ 원 30(누름 44) · 본문 type16 600 · [더 보기] 작은 보조 단추")
    func bannerCard() throws {
        let overlay = try IntegrationContractTests.code(Self.overlayPath)
        let card = try GamesChessSpectateTests.block(of: "private struct MegaphoneBannerCard: View", in: overlay)
        #expect(card.contains("PersonAvatar(name: banner.senderName, url: banner.senderAvatarURL, userID: banner.senderID, size: 32)"))
        #expect(card.contains(".font(MobileTheme.type15Strong)") && card.contains("Image(systemName: \"megaphone\")")
                && card.contains(".foregroundStyle(MobileTheme.accent)"))
        #expect(card.contains("MegaphoneBannerCloseButton(action: onClose)"))
        #expect(card.components(separatedBy: ".font(MobileTheme.type16Strong)").count - 1 == 2, "보이는 본문과 재는 쌍둥이가 같은 글꼴이 아니다")
        #expect(card.contains("AingButton(MegaphoneBannerPhoneText.more, kind: .gray, size: .sm)"))
        #expect(!card.contains("Text(MegaphoneText.icon)") && !card.contains(".font(.body"), "옛 📢 글자 · 시스템 글꼴이 남았다")
        #expect(MegaphoneBannerPhoneRules.cornerRadius == 24)
        // 표시 규칙은 그대로(새 디자인이 판정을 안 바꾼다).
        #expect(MegaphoneBannerPhoneRules.bodyLineLimit == 4 && MegaphoneBannerPhoneRules.topGap == 8 && MegaphoneBannerPhoneRules.dismissDistance == 36)
    }

    @Test("지난 확성기 줄: 얼굴 40 · 사이 12 · 이름 type16 · 본문 type15 · 시각 type12 label3Text")
    func feedRow() throws {
        let feed = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneFeedView.swift")
        #expect(feed.contains("static let avatarSize: CGFloat = 40") && feed.contains("static let gap: CGFloat = 12"))
        #expect(feed.contains("dividerLeading: MobileTheme.cardPadding + Self.avatarSize + Self.gap"))
        #expect(feed.contains(".font(MobileTheme.type16)") && feed.contains(".font(MobileTheme.type15)") && feed.contains(".foregroundStyle(MobileTheme.label3Text)"))
        #expect(!feed.contains(".font(.subheadline") && !feed.contains(".font(.caption2") && !feed.contains(".font(.footnote"))
    }

    @Test("보내기 시트: 입력칸 = 띠 모서리 18 · 1pt 테(넘치면 danger) · 확인 카드 모서리 24 · 시스템 글꼴 없음")
    func composeSheet() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift")
        #expect(sheet.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)"))
        #expect(sheet.contains(".overlay(shape.strokeBorder(mega.isOverLength ? MobileTheme.danger : MobileTheme.stroke, lineWidth: 1))"))
        #expect(sheet.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous).fill(MobileTheme.surface)"))
        #expect(!sheet.contains(".font(.subheadline") && !sheet.contains(".font(.footnote") && !sheet.contains(".font(.headline") && !sheet.contains(".font(.caption2"))
    }
}
