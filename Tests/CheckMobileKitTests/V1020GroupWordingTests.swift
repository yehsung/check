import CheckCore
import CheckMobileShared
@testable import CheckWidgetsKit
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · '팀→그룹' 글자〕 그룹 화면 문(group 모드)이 열린 계정은 두 모드가 함께 쓰는 옛 화면 글자의 '팀'을 '그룹'으로 읽는다
/// (맥 `groupWording` 과 같은 규칙). 켜는 날 전(legacy)은 지금 글자 그대로. 위젯은 스냅샷 `groupWording` 으로 같은 판정을 받는다.
@MainActor
@Suite("1.0.20 — '팀→그룹' 글자(그룹 모드만)", .serialized)
struct V1020GroupWordingTests {
    @Test("규칙: group 모드면 '팀'→'그룹'(팀원 → 그룹원 포함) · legacy 는 그대로")
    func rule() {
        #expect(MobileGroupWording.apply(NowText.ourTeam, groupWording: true) == "우리 그룹")
        #expect(MobileGroupWording.apply(NowText.otherTeams, groupWording: true) == "다른 그룹")
        #expect(MobileGroupWording.apply(NowText.teamRosterSeeAllInHeader, groupWording: true) == "우리 그룹 전체 보기")
        #expect(MobileGroupWording.apply(NowText.teamRosterEmpty, groupWording: true) == "아직 명단에 보일 그룹원이 없어요")
        #expect(MobileGroupWording.apply(NowText.teamRosterUnavailable, groupWording: true) == "그룹 명단을 불러오지 못했어요")
        for text in [NowText.ourTeam, NowText.otherTeams, NowText.teamRosterSeeAllInHeader] {
            #expect(MobileGroupWording.apply(text, groupWording: false) == text, "legacy 글자가 바뀌었다: \(text)")
        }
        #expect(MeText.displayNameHelpGroup == "그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요.")
    }

    @Test("지금 탭: 그룹 화면 문이 열려 있을 때만 그룹 글자")
    func nowStoreFollowsGroupScreens() async {
        let h = await MessagesHarness.make { _ in }
        defer { h.tearDown() }
        let now = h.model.now
        h.model.groups.setVisible(false)
        #expect(!now.groupWording && now.worded(NowText.ourTeam) == "우리 팀")
        h.model.groups.setVisible(true)
        #expect(now.groupWording && now.worded(NowText.ourTeam) == "우리 그룹")
    }

    @Test("위젯: 스냅샷 groupWording 이 참이면 '우리 그룹 n · 다른 그룹 n' · '그룹에 들면 보여요' · 없거나 거짓이면 지금 글자 · 옛 스냅샷도 읽힌다")
    func widget() throws {
        #expect(AingWidgetText.teammates(3) == "우리 팀 3" && AingWidgetText.otherTeams(2) == "다른 팀 2")
        #expect(AingWidgetText.teammates(3, group: true) == "우리 그룹 3" && AingWidgetText.otherTeams(2, group: true) == "다른 그룹 2")
        #expect(AingWidgetText.teammate(group: true) == "우리 그룹" && AingWidgetText.teammate(group: false) == AingWidgetText.teammate)
        #expect(AingWidgetText.noTeam(group: true) == "그룹에 들면 보여요" && AingWidgetText.noTeam(group: false) == AingWidgetText.noTeam)
        let people: [WidgetSnapshot.WorkingPerson] = [
            .init(name: "민트", center: nil, teammate: true, startedAt: nil),
            .init(name: "o1", center: nil, teammate: false, startedAt: nil),
            .init(name: "o2", center: nil, teammate: false, startedAt: nil),
        ]
        #expect(AingWidgetWorking(people, limit: 1).smallFooter == "우리 팀 1 · 외 2명")
        #expect(AingWidgetWorking(people, limit: 1, groupWording: true).smallFooter == "우리 그룹 1 · 외 2명")

        var snapshot = WidgetSnapshot(generatedAt: Date(timeIntervalSince1970: 1_800_000_000), groupWording: true)
        let data = try JSONEncoder().encode(snapshot)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data).groupWording == true)
        snapshot.groupWording = nil
        let legacy = try JSONEncoder().encode(snapshot)
        #expect(!(String(decoding: legacy, as: UTF8.self).contains("groupWording")), "legacy 스냅샷에 새 칸이 실렸다")
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: legacy).groupWording == nil)
    }

    @Test("소스 계약: 지금 탭 근무 묶음 이름 · 명단 링크 · 명단 화면 · 별명 설명 · 위젯 세 자리가 모드를 따른다 — 주석을 걷고 본다")
    func wiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("label:store.worded(NowText.ourTeam)") && tab.contains("label:store.worded(NowText.otherTeams)"))
        #expect(tab.contains("label:store.worded(teammates.isEmpty?NowText.otherTeams:NowText.ourTeam)"))
        #expect(tab.contains("rosterLinkTitle:store.worded(NowText.teamRosterSeeAllInHeader)"))
        #expect(!tab.contains("label:NowText.ourTeam") && !tab.contains("label:NowText.otherTeams"), "모드를 안 따르는 근무 묶음 이름이 남았다")
        let roster = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTeamRosterScreen.swift").filter { !$0.isWhitespace }
        #expect(roster.contains(".navigationTitle(store.worded(NowText.ourTeam))"))
        let profile = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeProfileView.swift").filter { !$0.isWhitespace }
        #expect(profile.contains("MeText.displayNameHelpGroup:MeText.displayNameHelp"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("snapshot.groupWording=groupWording?true:nil"))
        let widgets = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgets.swift").filter { !$0.isWhitespace }
        #expect(widgets.components(separatedBy: "groupWording:snapshot.groupWording==true").count - 1 == 2)
        #expect(widgets.contains("AingWidgetText.noTeam(group:snapshot.groupWording==true)"))
    }
}
