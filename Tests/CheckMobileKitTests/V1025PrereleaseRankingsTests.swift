import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 아이폰 1.0.25 출시 전 고침 R03(근무 · AI 토큰 판) — 대표 결재 #d_irXMqHK87bK1 · prerelease-1212-fixes.md R03 · 12-11 시안 stage3-4 §1-1~§1-7.
/// 안드로이드 판 14(e51d9b5db)가 이미 따르는 시안 모양으로 맞춘다. 글은 값으로, 아이폰 뷰는 맥 시험이 못 보니 소스 글자로 잰다.
@Suite("1.0.25 출시 전 R03 — 순위 탭 근무 · AI 토큰 판")
@MainActor
struct V1025PrereleaseRankingsTests {
    private static let rankings = "Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift"
    private static let tab = "Sources/CheckMobileKit/Rankings/RankingsTab.swift"
    private static let groupViews = "Sources/CheckMobileKit/Groups/GroupRankingViews.swift"

    @Test("기간 줄 글: '이번 주 · 1인당 평균' · '이번 주 · 6명' · '9월 · 이번 달' — 지난 주 · 지난 달 · 지난 해도 말이 된다")
    func periodTexts() {
        let now = RankMeFixture.now
        #expect(RankingsText.leaguePeriod(week: TeamLeagueWeekNavigator.currentKey(now), now: now) == "이번 주 · 1인당 평균")
        #expect(GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: 0)) == "이번 주 · 1인당 평균")
        #expect(GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: 1)) == "지난주 · 1인당 평균")
        #expect(GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: 0), members: 6) == "이번 주 · 6명")
        #expect(GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: 3), members: 6) == "3주 전 · 6명")
        #expect(GroupsText.personPeriod("이번 주", members: nil) == "이번 주", "인원을 모르면 주 이름만(0명이라 지어내지 않는다)")
        #expect(GroupsText.personPeriod("이번 주", members: 0) == "이번 주")
        #expect(RankingsText.tokenPeriod(month: TokenUsageMonthKey.current(now), now: now, isCurrent: true) == "9월 · 이번 달")
        #expect(RankingsText.tokenPeriod(month: "2026-08", now: now, isCurrent: false) == "8월")
        #expect(RankingsText.tokenPeriod(month: "2025-12", now: now, isCurrent: false) == "2025년 12월")
        // 옛 긴 설명 줄은 근무 · AI 토큰 판에 없다.
        #expect(RankingsText.boardSubtitle(.league) == nil && RankingsText.boardSubtitle(.tokens) == nil)
    }

    @Test("사람 줄 상태: '● 근무 중 · 1시간 20분째'(working · 점) · '● 연결 끊김'(대기색 · 점) · '쉬는 중'(점 없음) — 그룹 화면과 같은 규칙")
    func personStatus() {
        let working = GroupsRules.homeStatus(.working(seconds: 80 * 60))
        #expect(working?.text == "근무 중 · 1시간 20분째" && working?.kind == .working)
        #expect(GroupsRules.homePresence(working?.kind) == .working)
        let stale = GroupsRules.homeStatus(.disconnected)
        #expect(stale?.text == "연결 끊김" && stale?.kind == .stale)
        #expect(GroupsRules.homePresence(stale?.kind) == .pending)
        #expect(GroupsRules.homeStatus(.resting)?.text == "쉬는 중" && GroupsRules.homePresence(.resting) == nil)
        #expect(GroupsRules.homePresence(GroupsRules.homeStatus(.focus)?.kind) == nil)
        #expect(GroupsRules.homeStatus(nil) == nil && GroupsRules.homePresence(nil) == nil)
    }

    @Test("화면: 범위 칩은 글 + ▾ 만 · 기간 줄 13/500 · 그룹 리그 긴 안내 · 사람별 꼬리 글 · 역할 꼬리표 없음 · 얼굴 근무 점")
    func groupViewsContract() throws {
        let group = try IntegrationContractTests.code(Self.groupViews)
        let menu = try GamesChessSpectateTests.block(of: "struct GroupRankingScopeMenu: View", in: group)
        // 메뉴 안 줄 단추에도 `} label: {` 가 있다 — 칩 알약은 맨 마지막 것.
        let label = try #require(menu.range(of: "} label: {", options: .backwards))
        let chip = menu[label.upperBound...]
        #expect(!chip.contains("GroupBadgeIcon(") && !chip.contains("\"globe\""), "범위 칩에 그룹 표지 · 지구 기호가 남았다(§1-1 글 + ▾ 만)")
        #expect(chip.contains("Text(title)") && chip.contains("\"chevron.down\""))

        let league = try GamesChessSpectateTests.block(of: "struct GroupLeagueSection: View", in: group)
        #expect(league.contains("RankingsPeriodLine(text: GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: weeksAgo)))"))
        #expect(!group.contains("GroupInfoNote") && !group.contains("leagueNote"), "그룹 리그 위 긴 안내 줄이 남았다(§1-3)")

        let people = try GamesChessSpectateTests.block(of: "struct GroupPersonRankingSection: View", in: group)
        #expect(people.contains("GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: weeksAgo), members: members)"))
        #expect(!group.contains("personFooter") && !group.contains("근무를 보이게 한 사람만"), "사람별 판 아래 꼬리 글이 남았다")

        let row = try GamesChessSpectateTests.block(of: "struct GroupPersonRankRow: View", in: group)
        #expect(!row.contains("roleBadge") && !row.contains("roleChips"), "그룹장 · 부그룹장 꼬리표가 남았다('나'만)")
        #expect(row.contains("PersonName(row.name, isMe: row.isMe, onTint: true)"))
        #expect(row.contains("status: GroupsRules.homePresence(status?.kind)"), "얼굴에 근무 점이 없다")
        #expect(row.contains("case .stale: AingRankStatus(status.text, color: MobileTheme.pending, dot: true)"))
        #expect(row.contains("case .resting: AingRankStatus(status.text, color: MobileTheme.label2)"))

        let tab = try IntegrationContractTests.code(Self.tab)
        let line = try GamesChessSpectateTests.block(of: "struct RankingsPeriodLine<Trailing: View>: View", in: tab)
        #expect(line.contains(".font(MobileTheme.type13)") && line.contains(".foregroundStyle(MobileTheme.label2)"))
        #expect(line.contains(".padding(.top, 18)") && line.contains(".padding(.bottom, 8)") && line.contains(".frame(minHeight: 30)"))
    }

    @Test("화면: 토큰 줄 막대 없음 · 줄 64 · '오늘 +x' 12(늘면 accent 600 · 아니면 label3) · 꼬리표 차례 지역 · 비공개 · 나")
    func tokenRowContract() throws {
        let code = try IntegrationContractTests.code(Self.rankings)
        let section = try GamesChessSpectateTests.block(of: "struct RankingsTokenSection: View", in: code)
        #expect(section.contains("RankingsPeriodLine(text: store.tokenPeriod)"))
        let row = try GamesChessSpectateTests.block(of: "struct RankingsTokenRow: View", in: code)
        #expect(!row.contains("ProgressBar(") && !row.contains("barFraction"), "토큰 줄에 막대가 남았다(§1-7)")
        #expect(row.contains("static let minHeight: CGFloat = 64"))
        #expect(row.contains(".font(grew ? MobileTheme.type12 : MobileTheme.type12Regular)"))
        #expect(row.contains(".foregroundStyle(grew ? MobileTheme.accent : MobileTheme.label3Text)"))
        let privateChip = try #require(row.range(of: "result.append(.privateUsage)"))
        let meChip = try #require(row.range(of: "result.append(.me)"))
        #expect(privateChip.lowerBound < meChip.lowerBound, "꼬리표 차례가 지역 · 비공개 · 나가 아니다")
    }
}
