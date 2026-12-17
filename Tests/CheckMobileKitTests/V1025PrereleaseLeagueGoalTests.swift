import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 아이폰 1.0.25 출시 전 고침 R49 — 순위 탭 근무 · 범위 '전체'(그룹 리그) 줄의 '· 목표 40시간'과 막대 오른쪽 달성 %.
/// 대표 결재 #d_lJ4MJcwx0cQs "이번 판에 넣기 — 안드로이드를 기다리는 동안 아이폰이 고치기" · prerelease-1212-fixes.md R49 · 시안 stage3-4 §1-4.
/// 막대 길이 = 주간 목표 달성률(1인당 평균 ÷ 목표 · 100% 에서 멈춤) — % 글과 같은 값(안드로이드 RankingsText.leaguePercent · leagueSubtitle 과 같은 꼴).
@Suite("1.0.25 출시 전 R49 — 그룹 리그 줄 목표 · 달성 %")
@MainActor
struct V1025PrereleaseLeagueGoalTests {
    private static let groupViews = "Sources/CheckMobileKit/Groups/GroupRankingViews.swift"

    private static func row(avg: Int, goal: Int?, working: Int = 0, mine: Bool = false) -> GroupLeagueRowState {
        GroupLeagueRowState(id: "g", name: "그룹", visibleMembers: 12, workingCount: working, averageSeconds: avg, isMine: mine, weeklyGoalHours: goal)
    }

    @Test("둘째 줄: 이번 주 '12명 · 4명 근무 중 · 목표 40시간' · 근무 중 없음 · 이번 주 기록 없음 · 지난 주는 근무 중 조각 없이")
    func subtitlePieces() {
        #expect(GroupsRules.leagueSubtitlePieces(Self.row(avg: 90_000, goal: 40, working: 4), isPastWeek: false) == ["12명", "4명 근무 중", "목표 40시간"])
        #expect(GroupsRules.leagueSubtitlePieces(Self.row(avg: 90_000, goal: 40), isPastWeek: false) == ["12명", "근무 중 없음", "목표 40시간"])
        #expect(GroupsRules.leagueSubtitlePieces(Self.row(avg: 0, goal: 40), isPastWeek: false) == ["12명", "이번 주 기록 없음", "목표 40시간"])
        #expect(GroupsRules.leagueSubtitlePieces(Self.row(avg: 90_000, goal: 40, working: 4), isPastWeek: true) == ["12명", "목표 40시간"],
                "지난 주 판에 '근무 중' 조각이 남았다")
        #expect(GroupsRules.leagueSubtitlePieces(Self.row(avg: 90_000, goal: nil), isPastWeek: false) == ["12명", "근무 중 없음"], "목표를 모르면 지어내지 않는다")
    }

    @Test("달성 %: 평균 ÷ 목표 · 100% 에서 멈춤 · 반올림은 0에서 먼 쪽 · 평균 0 이나 목표 모름은 '—' · 막대와 같은 값")
    func percentAndBar() {
        let half = Self.row(avg: 20 * 3600 + 1800, goal: 41)  // 20.5 / 41 = 50%
        #expect(GroupsRules.leaguePercentText(half) == "50%")
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 25 * 3600 + 7 * 60, goal: 40)) == "63%", "25시간 07분 / 40 = 62.8% → 63%")
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 45 * 3600, goal: 40)) == "100%", "목표를 넘어도 100% 에서 멈춘다")
        #expect(GroupsRules.leagueGoalProgress(Self.row(avg: 45 * 3600, goal: 40)) == 1)
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 0, goal: 40)) == "—")
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 3600, goal: nil)) == "—")
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 3600, goal: 0)) == "—")
        // 반 퍼센트에서 위로(0에서 먼 쪽): 목표 100시간 · 평균 30분 = 0.5%
        #expect(GroupsRules.leaguePercentText(Self.row(avg: 1800, goal: 100)) == "1%")
        let progress = try? #require(GroupsRules.leagueGoalProgress(Self.row(avg: 25 * 3600 + 7 * 60, goal: 40)))
        #expect(abs((progress ?? 0) - 0.628) < 0.001, "막대 길이가 % 와 다른 값이다(1등 대비 길이가 남았다)")
    }

    @Test("서버 team_league 줄의 weekly_goal_hours 를 받는다 · 없으면 내 그룹은 team_mine 값으로 메운다")
    func mapping() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let list = try decoder.decode(GroupList.self, from: Data(V1020GroupsSyncTests.teamMine.utf8))
        let page = try decoder.decode(LeaguePage.self, from: Data("""
        {"status":"ok","min_visible":3,"rows":[
         {"team_id":"g-dawn","name":"새벽 커피단","visible_members":12,"avg_seconds":90420,"working_count":4,"weekly_goal_hours":40},
         {"team_id":"g-soma","visible_members":64,"avg_seconds":76200}]}
        """.utf8))
        let rows = GroupsServerMapping.league(page, summaries: list.groups)
        #expect(rows[0].weeklyGoalHours == 40)
        #expect(rows[1].weeklyGoalHours == 30, "내 그룹 줄에 목표가 없으면 team_mine 의 weekly_goal_hours")
    }

    @Test("뷰: 리그 줄 막대는 달성률(barFraction 아님) · 오른쪽 % 12/600 최소 28 · 내 그룹 accent / 남 label3 · 지난 주 판정을 넘긴다")
    func viewContract() throws {
        let group = try IntegrationContractTests.code(Self.groupViews)
        let row = try GamesChessSpectateTests.block(of: "private struct GroupLeagueRow: View", in: group)
        #expect(!row.contains("barFraction"), "막대가 아직 1등 대비 길이다")
        #expect(row.contains("ProgressBar(GroupsRules.leagueGoalProgress(row) ?? 0"))
        #expect(row.contains("Text(GroupsRules.leaguePercentText(row))") && row.contains(".frame(minWidth: 28, alignment: .trailing)"))
        #expect(row.contains("MobileTheme.type12") && row.contains("row.isMine ? MobileTheme.accent : MobileTheme.label3"))
        #expect(row.contains("height: 5") && row.contains("HStack(spacing: 8)"))
        let section = try GamesChessSpectateTests.block(of: "struct GroupLeagueSection: View", in: group)
        #expect(section.contains("isPastWeek: weeksAgo > 0"))
    }
}
