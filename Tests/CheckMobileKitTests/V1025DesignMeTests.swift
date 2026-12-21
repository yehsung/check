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
        // 〔1.0.28 맑은 유리 A〕 머리 위에 떠 있는 톱니 — iOS 26 유리 원(`style: .liquid`).
        #expect(tab.contains("GlassCircleButton(systemImage: \"gearshape\", accessibilityLabel: MeText.settingsTitle, style: .liquid)"))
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
        #expect(tab.contains("GlassCircleButton(systemImage: \"gearshape\", accessibilityLabel: MeText.settingsTitle, style: .liquid) {\n                            store.context.router.push(MeDestination.settings, on: .me)"))
        #expect(MeText.settingsTitle == "설정")
    }

    @Test("안쪽 화면: 캐릭터 칸(그림 정사각 · 착용 = accent 테 + 그림 위 딱지 · 체크 원 없음) · 고르기 머리 빛 없음 · 루비 내역 ± 색 · 미션 틴트 [받기] · 맨 기호")
    func innerScreens() throws {
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift")
        let tile = try GamesChessSpectateTests.block(of: "struct MeCharacterTile: View", in: views)
        #expect(tile.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusTile"))
        #expect(tile.contains(".aspectRatio(1, contentMode: .fit)\n                .overlay { MeCharacterArt(id: id, size: 76) }"), "그림 크기가 칸을 정한다(칸 폭을 못 채운다)")
        #expect(tile.contains("shape.strokeBorder(MobileTheme.accent, lineWidth: 2)"))
        #expect(tile.contains("AingChip(text: MeText.equipped, tint: .white, size: .overlay)"))
        #expect(!tile.contains("checkmark"), "착용 체크 원이 남았다(표시 셋)")
        #expect(tile.contains("if status != .equipped { statusLine }"), "착용 글 줄이 딱지와 겹쳐 말한다")
        #expect(!views.contains("RadialGradient"), "고르기 머리 그림 발밑 빛이 남았다")
        let ledger = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeRubyLedgerView.swift")
        #expect(ledger.contains("MeRubyLedgerRules.isGain(item) ? MobileTheme.accent : MobileTheme.label2"))
        #expect(!ledger.contains("systemGray"), "루비 내역 문 줄에 회색 타일이 남았다")
        let achievements = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeAchievementViews.swift")
        #expect(achievements.components(separatedBy: ".background(Capsule().fill(MobileTheme.accentTint))").count - 1 == 2, "[받기] 단추 둘이 틴트가 아니다")
        #expect(!achievements.contains("MobileTheme.accentFill"), "채운 파랑 [받기]가 남았다")
        for path in ["MeAchievementViews", "MeDailyMissionViews", "MeEventMissionViews"] {
            let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/\(path).swift")
            #expect(!code.contains("cornerRadius: 8, style: .continuous).fill(tint.opacity(0.14))"), "\(path) 줄 앞 타일이 남았다")
        }
        let profile = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeProfileView.swift")
        #expect(profile.contains(".buttonStyle(AingButtonStyle(.gray, size: .md))"), "[사진 바꾸기]가 보조 단추가 아니다")
    }

    @Test("세그먼트(C23)는 시스템 Picker 한 벌 칠 · 뽑기 기계 바탕은 폰만 앱 바탕 단색(맥 창 그대로) · 머리 루비 알약 보석 20 · 15/600")
    func segmentGachaPill() throws {
        let segment = try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileSegmentAppearance.swift")
        #expect(segment.contains("selectedSegmentTintColor = MobileTheme.uiColor(MobileThemePalette.tabPill)"))
        #expect(segment.contains("attributes(color: MobileThemePalette.accent, weight: .semibold), for: .selected"))
        let install = try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileAppModel+Appearance.swift")
        #expect(install.contains("MobileSegmentAppearance.install()"))
        let gacha = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeGachaViews.swift")
        #expect(gacha.contains(".solidBackdrop(MobileTheme.background)"))
        let machine = try IntegrationContractTests.code("Sources/CheckCore/GachaMachine/GachaMachineView.swift")
        #expect(machine.contains("LinearGradient(colors: [theme.bgTop, theme.bgBottom]"), "맥 뽑기 창 그라데이션이 사라졌다")
        #expect(machine.contains("if let solidBackdrop {\n            theme.bgTop = solidBackdrop\n            theme.bgBottom = solidBackdrop\n        }\n        return theme"), "단색은 넘겼을 때만이어야 한다")
        let macUses = try IntegrationContractTests.files(containing: [".solidBackdrop("], under: "Sources/check")
        #expect(macUses.isEmpty, "맥 뽑기 창이 단색 바탕을 쓴다")
        let ruby = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/RubyComponents.swift")
        #expect(ruby.contains("RubyIcon(size: 20, scalesWithText: false)\n            Text(count.map { \"\\($0)\" } ?? \"–\")\n                .font(MobileTheme.type15Strong)"))
    }

    @Test("B12 · 동작 바뀜: 고르기 칸 = 고르기(입지 않음) · [착용] = 입기(같은 호출 한 번) · 입은 것을 고르면 '착용 중' · 처음엔 입은 것이 골라져 있다")
    func pickerSelectThenWear() throws {
        // 칸 누름 판정 — 가진 것 = 고르기(옛 동작: 바로 입기) · 안 가진 것 = 안내 · 안 가진 뽑기 전용 = 기계.
        #expect(MeCharacterPickerRules.tap(showsGacha: true, owned: true, gachaOnly: false, unlocked: true) == .select)
        #expect(MeCharacterPickerRules.tap(showsGacha: true, owned: false, gachaOnly: false, unlocked: false) == .explain)
        #expect(MeCharacterPickerRules.tap(showsGacha: true, owned: false, gachaOnly: true, unlocked: false) == .openGachaMachine)
        #expect(MeCharacterPickerRules.tap(showsGacha: true, owned: true, gachaOnly: true, unlocked: true) == .select, "가진 황금 아잉이를 누르면 기계가 열린다")
        // 고른 것: 누른 칸 → 없으면 입은 것(착용을 받은 뒤) → 못 받았으면 nil.
        #expect(MeCharacterPickerRules.selected(picked: nil, equippedID: "fox", equippedLoaded: true) == "fox")
        #expect(MeCharacterPickerRules.selected(picked: nil, equippedID: "fox", equippedLoaded: false) == nil)
        #expect(MeCharacterPickerRules.selected(picked: "shiba", equippedID: "fox", equippedLoaded: true) == "shiba")
        // 단추.
        #expect(MeCharacterPickerRules.wearButton(selected: "shiba", equippedID: "fox", equippedLoaded: true, savingID: nil) == .wear)
        #expect(MeCharacterPickerRules.wearButton(selected: "fox", equippedID: "fox", equippedLoaded: true, savingID: nil) == .wearing)
        #expect(MeCharacterPickerRules.wearButton(selected: "shiba", equippedID: "fox", equippedLoaded: true, savingID: "shiba") == .saving)
        #expect(MeCharacterPickerRules.wearButton(selected: nil, equippedID: "fox", equippedLoaded: false, savingID: nil) == .hidden)
        #expect(MeText.wear == "착용" && MeText.pickedNotWorn("여우") == "보유 · 지금 입은 캐릭터는 여우")
        // 배선: 칸은 picked 만 바꾸고 입기는 [착용] 한 곳(서버 저장 = 지금과 같은 chooseCharacter).
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift")
        let picker = try GamesChessSpectateTests.block(of: "struct MeCharacterPickerView: View", in: views)
        #expect(picker.contains("case .select: picked = id"), "칸 누름이 고르기가 아니다")
        #expect(picker.contains("case .explain: store.chooseCharacter(id)"), "안 가진 칸 안내가 빠졌다")
        #expect(picker.components(separatedBy: "store.chooseCharacter(").count - 1 == 2, "입는 길이 [착용] · 안내 둘이 아니다")
        #expect(picker.contains("AingButton(MeText.wear, kind: .filled") && picker.contains("if let selected { store.chooseCharacter(selected) }"))
        #expect(picker.contains("mark: isOn ? .equipped : (isPicked ? .picked : .none)"), "고른 칸 표시가 없다")
        #expect(picker.contains("AingButton(MeText.equipped, kind: .tinted") && picker.contains(".disabled(true)"), "'착용 중'이 눌린다")
    }
}
