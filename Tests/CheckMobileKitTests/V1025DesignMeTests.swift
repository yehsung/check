@testable import CheckMobileKit
import CheckCore
import Foundation
import Testing

/// 〔새 디자인 2단계 · 나 탭〕 루트 미션 카드 · 이번 주 근무 카드의 숫자 규칙(`MeHomeRules` — 안드로이드 `MeHomeRules.kt` 와 같은 말)과
/// 새 배치(머리 · C18 무대 · 회고는 잔디 상세로 · AI 리밋 막대 색 · 메뉴 맨 기호)를 소스에서 잰다.
@Suite("새 디자인 2단계 — 나 탭")
@MainActor
struct V1025DesignMeTests {
    static func rows(met: Set<String>, claimed: Set<String>) throws -> [DailyMissionStatus.Mission] {
        let json = MeDailyMissionViewTests.dailyJSON(met: met, claimed: claimed)
        return try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json)).rows
    }

    @Test("오늘 칸 = 다 한 줄(받을 수 있음 · 받음) / 전체 · 줄이 없으면 칸 없음")
    func daily() throws {
        #expect(MeHomeRules.missionDaily(nil) == nil)
        #expect(MeHomeRules.missionDaily([]) == nil)
        let all = try Self.rows(met: [], claimed: [])
        #expect(MeHomeRules.missionDaily(all) == MeMissionDaily(done: 0, total: all.count))
        let keys = all.map(\.key)
        let some = try Self.rows(met: [keys[0], keys[1]], claimed: [keys[2]])
        #expect(MeHomeRules.missionDaily(some) == MeMissionDaily(done: 3, total: all.count), "받을 수 있음 · 받음 둘 다 '완료'로 센다")
        #expect(MeHomeRules.missionDailyTail(total: 6) == "/6 완료")
    }

    @Test("주간 칸 = 다음 보상까지 남은 근무 · 다 채우면 '이번 주 근무 완료' · 안 세우는 서버 · 모름이면 nil")
    func weekly() {
        let mid = MeWeeklyWorkTests.dto(worked: 23 * 3_600 + 12 * 60, claimed: [20])
        let w = MeHomeRules.missionWeekly(mid, shows: true)
        #expect(w?.title == "주간 40시간 보상까지")
        #expect(w?.value == NowFormat.hoursMinutesText(16 * 3_600 + 48 * 60))
        #expect(w?.fraction == mid.gauge?.fill)
        #expect(MeHomeRules.missionWeekly(mid, shows: false) == nil, "카드를 안 세우는 서버에서 주간 칸이 선다")
        #expect(MeHomeRules.missionWeekly(nil, shows: true) == nil)
        let done = MeWeeklyWorkTests.dto(worked: 61 * 3_600, claimed: [20, 40, 60])
        let d = MeHomeRules.missionWeekly(done, shows: true)
        #expect(d?.title == MeText.weeklyDoneTitle)
        #expect(d?.value == NowFormat.hoursMinutesText(61 * 3_600))
        #expect(d?.fraction == 1)
    }

    @Test("읽는 말 · 이번 주 근무 값 · 연속 알약 글")
    func spokenAndValues() {
        let spoken = MeHomeRules.missionsCardSpoken(daily: MeMissionDaily(done: 3, total: 6),
                                                    weekly: MeMissionWeekly(title: "주간 40시간 보상까지", value: "4시간 12분", fraction: 0.5),
                                                    claimHint: "받을 보상 2개")
        #expect(spoken == "미션, 오늘 3/6 완료, 주간 40시간 보상까지 4시간 12분, 받을 보상 2개")
        #expect(MeHomeRules.missionsCardSpoken(daily: nil, weekly: nil, claimHint: nil) == "미션")
        let mid = MeWeeklyWorkTests.dto(worked: 23 * 3_600 + 12 * 60, claimed: [20])
        #expect(MeHomeRules.weekWorkValue(mid, shows: true) == NowFormat.hoursMinutesText(23 * 3_600 + 12 * 60))
        #expect(MeHomeRules.weekWorkValue(mid, shows: false) == "–")
        #expect(MeHomeRules.weekWorkValue(nil, shows: true) == "–", "모르는 근무를 0 으로 지어낸다")
        #expect(MeHomeRules.streakPill(days: 17) == "연속 17일")
        #expect(MeHomeRules.streakPill(days: -1) == "연속 0일")
    }

    @Test("배치: 머리 '나' + 톱니 · C18 무대(+12) · 미션 카드 · 회고는 잔디 상세 근무 축 · 메뉴 맨 기호")
    func layout() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeTab.swift")
        #expect(tab.contains("ScreenHeader(AingTab.me.title)"))
        #expect(tab.contains("GlassCircleButton(systemImage: \"gearshape\", accessibilityLabel: MeText.settingsTitle)"))
        #expect(tab.contains(".tabRootHeaderChrome()"))
        #expect(!tab.contains("ToolbarItem("), "시스템 도구 막대가 남았다(머리는 직접 그린다)")
        #expect(tab.contains("CharacterStageCard(.me, extraTop: 12"))
        #expect(tab.contains("RubyHeaderPill(balance: store.rubyBalance, hint: \"상점 열기\", size: .small)"))
        #expect(!tab.contains("MeRecordsCard(store: store)"), "회고 · 리듬 카드가 루트에 남았다(대표-07 ①)")
        #expect(!tab.contains("systemGray"), "메뉴 회색 타일이 남았다")
        let detail = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeGrassDetailView.swift")
        #expect(detail.contains("if axis == .work {\n                        MeRecordsCard(store: store)"))
        let missions = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeMissionsView.swift")
        #expect(missions.contains("MeHomeRules.missionDaily(store.dailyMissionRows)"))
        #expect(missions.contains("MeHomeRules.missionWeekly(store.weeklyWork, shows: store.showsWeeklyWork)"))
        #expect(missions.contains("CountBadge(claimable)"))
        let records = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeRecordsViews.swift")
        #expect(records.contains("MeHomeRules.weekWorkValue(store.weeklyWork, shows: store.showsWeeklyWork)"))
        #expect(!records.contains("MeText.grassOpenRow"), "'잔디 자세히 보기' 줄이 남았다(잔디를 누르는 길 하나)")
    }

    @Test("AI 리밋 막대: 두 창 accent · 위험(90%)만 danger · 위젯 공용 팔레트는 그대로")
    func aiLimitBar() throws {
        let card = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeAILimitsCard.swift")
        #expect(card.components(separatedBy: "tint: MeAILimitColumnColor.phoneBar(display?.percent)").count - 1 == 2)
        #expect(!card.contains("tint: MeAILimitColumnColor.bar(window)"))
        #expect(card.contains("case .danger: return MobileTheme.danger\n        case .calm, .warn: return MobileTheme.accent"))
    }

    @Test("B6 · 동작 바뀜: '내 그룹' 줄 없음 · 무대 그룹 이름(그룹 모드)을 누르면 내 그룹 시트 · 센터 딱지는 단추 밖 · 팀 모드는 글자")
    func groupNameOpensMyGroups() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeTab.swift")
        #expect(!tab.contains("MeMyGroupsRow"), "나 탭에 '내 그룹' 줄이 남았다(여는 길이 둘)")
        #expect(tab.contains("MeStageCard(store: store) { showsMyGroups = true }"), "무대가 내 그룹 시트를 열 손잡이를 안 받는다")
        #expect(tab.contains(".sheet(isPresented: $showsMyGroups)") && tab.contains("GroupMyGroupsSheet(groups: groups"))
        let name = try GamesChessSpectateTests.block(of: "private func teamName(", in: tab)
        #expect(name.contains("if groupMode {\n            Button(action: onOpenMyGroups)"), "그룹 이름이 단추가 아니다")
        #expect(name.contains("} else {\n            text\n        }"), "팀 모드 줄이 눌린다")
        #expect(!name.contains("CenterBadge"), "센터 딱지가 단추 안에 들었다")
        let line = try GamesChessSpectateTests.block(of: "private var teamLine: some View", in: tab)
        #expect(line.contains("let groupMode = groups.map { $0.isVisible } == true"), "단추가 서는 조건이 그룹 화면 문과 다르다")
    }

    @Test("B13 · 동작 바뀜: 메뉴에 '설정' 줄 없음(프로필 → 제보 순서 그대로) · 설정은 머리 톱니 하나 · 톱니 읽는 말 '설정'")
    func settingsOnlyFromGear() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeTab.swift")
        let menu = try GamesChessSpectateTests.block(of: "struct MeMenuGroup", in: tab)
        #expect(!menu.contains("row(.settings"), "메뉴에 '설정' 줄이 남았다(설정으로 가는 길이 둘)")
        let profile = try #require(menu.range(of: "row(.profile"))
        let feedback = try #require(menu.range(of: "row(.feedback"))
        #expect(profile.lowerBound < feedback.lowerBound, "메뉴 순서가 바뀌었다")
        #expect(tab.components(separatedBy: "MeDestination.settings").count - 1 == 1, "설정으로 가는 길이 톱니 하나가 아니다")
        #expect(tab.contains("GlassCircleButton(systemImage: \"gearshape\", accessibilityLabel: MeText.settingsTitle) {\n                            store.context.router.push(MeDestination.settings, on: .me)"))
        #expect(MeText.settingsTitle == "설정")
    }
}
