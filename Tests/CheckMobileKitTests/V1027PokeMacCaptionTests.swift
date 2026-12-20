@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · F12 · 대표 #d_w3jXDhrPWT1A "지금 하기"〕 도전 미션의 찌르기 계열 줄(콕 10 · 50 · 100회 · 울트라 5회)의 빈 보조 글에
/// '맥에서 할 수 있어요'. 줄 · 보상은 그대로(맥에서 찌른 보상은 폰에서 받는다) · 서버 글자는 그대로 · 판정은 계열 이름 접두.
@MainActor
@Suite("1.0.27 — 찌르기 미션 줄 '맥에서 할 수 있어요'(F12)")
struct V1027PokeMacCaptionTests {
    @Test("찌르기 계열의 빈 보조 글만 '맥에서 할 수 있어요' — 서버 글이 있으면 그 글 · 다른 계열은 그대로")
    func captionRule() {
        #expect(MeText.macOnlyMissionCaption == "맥에서 할 수 있어요")
        // 운영 12-18: poke10 · poke50 · poke100 · ultra5 보조 글 넷 다 빈칸(인계 '덧: 운영 가벼운 읽기').
        for (key, series) in [("poke10", "poke"), ("poke50", "poke"), ("poke100", "poke"), ("ultra5", "ultra")] {
            let row = AchievementStatus.Mission(key: key, series: series, title: key, reward: 5, target: 10)
            #expect(MeText.achievementCaption(series: row.series, detail: row.detail) == "맥에서 할 수 있어요", "\(key)")
        }
        // 계열이 비어 오면 키가 계열이다(코어) — 그때도 접두로 판정한다.
        let bare = AchievementStatus.Mission(key: "poke10", title: "콕 찌르기 10회")
        #expect(MeText.achievementCaption(series: bare.series, detail: bare.detail) == MeText.macOnlyMissionCaption)
        // 서버가 글을 실으면 그 글이 이긴다(서버 글자를 덮지 않는다).
        #expect(MeText.achievementCaption(series: "poke", detail: "콕을 보내 보세요") == "콕을 보내 보세요")
        // 기준선: 폰에서 하는 계열의 빈 글은 빈 글 그대로(줄이 비면 보조 문장 자리에 아무것도 안 쓴다).
        for series in ["gomoku", "chess", "todo", "minigame", "alkkagi", "work", "streak", "team"] {
            #expect(MeText.achievementCaption(series: series, detail: "").isEmpty, "\(series)")
            #expect(MeText.achievementCaption(series: series, detail: "서버 글") == "서버 글", "\(series)")
        }
    }

    @Test("줄은 숨지 않는다 — 진행 · [받기] 그대로 · 누름 없음(17번) · 뷰는 규칙 함수를 지난다")
    func rowsStayAndViewUsesTheRule() throws {
        let inProgress = AchievementStatus.Mission(key: "poke50", series: "poke", tier: 2, title: "콕 찌르기 50회", reward: 10, target: 50, progress: 12)
        let claimable = AchievementStatus.Mission(key: "ultra5", series: "ultra", title: "울트라 5회", reward: 20, target: 5, progress: 5, achieved: true)
        #expect(inProgress.state == .inProgress && claimable.state == .claimable && claimable.isClaimable)
        // 폰에서 못 하는 줄이라 눌러서 갈 곳은 없다(17번 — 찌르기 제외).
        #expect(MeMissionDestination.achievement(key: inProgress.key, state: inProgress.state, isOpen: { _ in true }) == nil)
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeAchievementViews.swift").filter { !$0.isWhitespace }
        #expect(views.contains("Text(failed?MeText.claimFailed:MeText.achievementCaption(series:mission.series,detail:mission.detail))"))
        // [받기]는 상태로만 가른다 — 찌르기 계열을 거르는 갈래가 줄 · 절에 없다.
        #expect(!views.contains("hasPrefix(\"poke\")") && !views.contains("hasPrefix(\"ultra\")"))
    }
}
