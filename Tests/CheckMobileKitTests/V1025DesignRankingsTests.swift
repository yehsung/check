import Testing
@testable import CheckMobileKit

/// 새 디자인 3단계 — 순위 탭(SCREENS §4 · COMPONENTS C16 순위 줄). 아이폰 뷰는 맥 시험이 못 보니 소스를 읽어 꼴의 자리를 잰다.
@Suite("새 디자인 3단계 — 순위 탭")
@MainActor
struct V1025DesignRankingsTests {
    @Test("순위 줄 한 벌: 숫자(메달 원 없음 · 1~3 accent) · 사이 12 · 줄 56 · 얼굴 40 · 내 줄 mineHighlight")
    func rankRowParts() throws {
        let metrics = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/RankBoardParts.swift")
        #expect(metrics.contains("package static let gap: CGFloat = 12") && metrics.contains("package static let minHeight: CGFloat = MobileTheme.rowHeightTwoLine")
                && metrics.contains("package static let face: CGFloat = 40"))
        #expect(try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileTheme.swift").contains("package static let rowHeightTwoLine: CGFloat = 56"))
        let rank = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/MobileRankComponents.swift")
        let badge = try GamesChessSpectateTests.block(of: "package struct RankBadge: View", in: rank)
        #expect(badge.contains(".foregroundStyle(top ? MobileTheme.accent : MobileTheme.label3Text)") && !badge.contains("Circle().fill"),
                "순위 숫자에 메달 원이 남았다(대표-06 '라벤더 숫자')")
        #expect(rank.contains("if isMine { shape.fill(MobileTheme.mineHighlight) }"))
        let parts = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/RankBoardParts.swift")
        #expect(parts.contains("minHeight: CGFloat = RankRowMetrics.minHeight,") && parts.contains("rankSide: CGFloat = 16"))
    }

    @Test("막대: 그라데이션 · 보라 없음 — 내 것 · 달성 accent · 남 label3 · 그룹 안 사람별은 막대 없음")
    func barsWithoutGradient() throws {
        let sections = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift")
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        for code in [sections, group] {
            #expect(!code.contains("style: .gauge") && !code.contains(": .gauge") && !code.contains("aiToken") && !code.contains("style: .ai"),
                    "순위 막대에 그라데이션 · 보라가 남았다")
        }
        #expect(sections.contains("case .done: return .accent") && sections.contains("case .gauge: return .accent") && sections.contains("case .accent: return .muted"))
        #expect(group.contains("style: row.isMine ? .accent : .muted"))
        let person = try GamesChessSpectateTests.block(of: "struct GroupPersonRankRow: View", in: group)
        #expect(!person.contains("ProgressBar("), "그룹 안 사람별 줄에 막대가 남았다(시안 a-group)")
        #expect(person.contains("case .working: return MobileTheme.working"))
    }

    @Test("탭 머리 길 (가) · 판 기간 한 줄 type13 · 전체 순위 켜기 = 주 단추 50 하나")
    func headerAndOptIn() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift")
        #expect(tab.contains("ScreenHeader(AingTab.rankings.title)") && tab.contains(".tabRootHeaderChrome()"))
        #expect(tab.contains(".font(MobileTheme.type13)"))
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        #expect(group.contains("AingButton(GroupsText.optInButton, kind: .filled, size: .lg, fillsWidth: true, action: onOptIn)"))
    }
}
