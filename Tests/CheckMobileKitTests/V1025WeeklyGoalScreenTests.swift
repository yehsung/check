import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · A48 화면〕 설정 '근무' › '내 주간 목표' 줄 · 화면 · 지금 탭 머리글(동작은 V1025WeeklyGoalTests — 여기는 자리 · 갈래만).
@MainActor
@Suite("1.0.25 A48 내 주간 목표 화면")
struct V1025WeeklyGoalScreenTests {
    private static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
    }

    @Test("설정 '근무' 절: 줄은 스위치 판정(showsSettingsRow)으로만 · 설명 줄 위 · 누르면 내 주간 목표 화면")
    func settingsRow() throws {
        let settings = try Self.code("Me/MeSettingsView.swift")
        let work = try GamesChessSpectateTests.block(of: "private var workSection: some View", in: settings)
        let rowAt = try #require(work.range(of: "if let goal = store.context.links.now?.weeklyGoal, goal.showsSettingsRow")?.lowerBound)
        let footerAt = try #require(work.range(of: "VStack(alignment: .leading, spacing: 4)")?.lowerBound)
        #expect(rowAt < footerAt)
        #expect(work.contains("store.context.router.push(MeDestination.weeklyGoal, on: .me)") && work.contains("Text(goal.rowValue)"))
        let tab = try Self.code("Me/MeTab.swift")
        #expect(tab.contains("MeWeeklyGoalView(goal: now.weeklyGoal, teamID: now.weeklyGoalTeamID)"))
    }

    @Test("화면: 열 때 한 번 읽기 · 1~168 · [저장]은 canSave · [내 목표 없애기]는 내 목표가 있을 때만 null 저장 · 미리 보기 줄은 판정대로")
    func screen() throws {
        let view = try Self.code("Me/MeWeeklyGoalView.swift")
        #expect(view.contains("goal.settingsDidAppear(teamID: teamID)"))
        #expect(view.contains("in: WeeklyGoalWire.hoursRange"))
        #expect(view.contains(".disabled(goal.goal == nil || !goal.canSave(hours))"))
        let clear = try GamesChessSpectateTests.block(of: "if goal.goal?.goalHours != nil", in: view)
        #expect(clear.contains("await goal.save(hours: nil)"))
        #expect(view.contains("if goal.showsPreviewNotice"))
        #expect(!view.contains("colorScheme"), "두 모드가 다른 구성이 됐다(#r_HxsSbcUerv2o)")
    }

    @Test("지금 탭: 머리글은 내 목표일 때만(personalGoalCaption) — 출시 · 꺼짐이면 nil 이라 카드가 지금과 같다")
    func nowCaption() throws {
        let tab = try Self.code("Now/NowTab.swift")
        #expect(tab.contains("goalCaption: store.personalGoalCaption)"))
        #expect(tab.contains("var goalCaption: String? = nil"))
        #expect(tab.contains("if let goalCaption {"))
    }

    @Test("데모 고정은 디버그 빌드만")
    func demoPinIsDebugOnly() throws {
        let store = try Self.code("Now/MobileWeeklyGoalStore.swift")
        let load = try GamesChessSpectateTests.block(of: "package func load(teamID: String?) async", in: store)
        let guardAt = try #require(load.range(of: "if demoPinned { return }")?.lowerBound)
        let ifAt = try #require(load.range(of: "#if DEBUG")?.lowerBound)
        #expect(ifAt < guardAt)
        let app = try Self.code("App/MobileAppModel.swift")
        let flagAt = try #require(app.range(of: "-AingCheckDemoWeeklyGoal")?.lowerBound)
        let debugAt = try #require(app[..<flagAt].range(of: "#if DEBUG", options: .backwards)?.lowerBound)
        #expect(!app[debugAt..<flagAt].contains("#endif"))
    }
}
