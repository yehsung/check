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
        // 〔1.0.25 출시 전 R03〕 근무 중 = `working` 글 + 점('● 근무 중 · 1시간 20분째').
        #expect(person.contains("case .working: AingRankStatus(status.text, color: MobileTheme.working, dot: true)"))
    }

    @Test("탭 머리 길 (가) · 판 기간 한 줄 type13 · 전체 순위 켜기 = 주 단추 50 하나")
    func headerAndOptIn() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift")
        #expect(tab.contains("ScreenHeader(AingTab.rankings.title)") && tab.contains(".tabRootHeaderChrome()"))
        #expect(tab.contains(".font(MobileTheme.type13)"))
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        #expect(group.contains("AingButton(GroupsText.optInButton, kind: .filled, size: .lg, fillsWidth: true, action: onOptIn)"))
    }

    @Test("B11d 동작: 순위 범위 = 머리 오른쪽 한 줄 '전체 ▾' 메뉴(전체 · 내 그룹들) — 칩 줄 없음 · 고르기 길 · 저장값 그대로")
    func scopeMenuInHeader() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift")
        #expect(tab.contains("if let groups { GroupRankingScopeMenu(groups: groups) }"), "범위 메뉴가 머리 오른쪽에 없다")
        #expect(!tab.contains("GroupRankingChipBar"), "옛 칩 줄이 남았다")
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        let menu = try GamesChessSpectateTests.block(of: "struct GroupRankingScopeMenu: View", in: group)
        #expect(menu.contains("let scope = groups.rankingScope"), "고른 값을 저장값에서 읽지 않는다")
        #expect(menu.contains("Button { groups.selectRankingAll() }") && menu.contains("Button { groups.selectRankingGroup(item.id) }"),
                "메뉴가 예전 칩과 같은 고르기 길을 안 쓴다")
        #expect(menu.contains("ForEach(groups.items)"), "내 그룹 차례가 그룹 목록과 다르다")
        #expect(menu.contains(".accessibilityLabel(Text(GroupsText.rankingScopeLabel))") && menu.contains(".accessibilityValue(Text(title))"))
        #expect(!group.contains("struct GroupRankingChipBar"))
    }
}
