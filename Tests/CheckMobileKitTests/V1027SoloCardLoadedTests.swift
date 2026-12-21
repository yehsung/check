import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 6번 · 대표 #d_yIFarIKYxtnP "지금 하기"〕 그룹에 든 사람에게 앱을 켤 때마다 '혼자서도 돼요' 카드가 잘못 뜨지 않게 —
/// 내 그룹 목록을 **받은 뒤에만**(빈 목록 포함) 카드를 세운다. 받기 전 · 받기 실패는 '그룹 없음'이 아니다(안드로이드 `groupsLoaded == true`).
@MainActor
@Suite("1.0.27 — '혼자서도 돼요'는 내 그룹을 받은 뒤에만(6번)", .serialized)
struct V1027SoloCardLoadedTests {
    @Test("규칙 — 받기 전이면 그룹이 없어 보여도 카드 없음 · 받은 빈 목록이면 카드 · 그룹이 있으면 카드 없음")
    func rule() {
        #expect(!GroupsRules.showsSoloCard(itemsLoaded: false, hasGroups: false), "받기 전 빈 목록을 '그룹 없음'으로 읽었다")
        #expect(GroupsRules.showsSoloCard(itemsLoaded: true, hasGroups: false))
        #expect(!GroupsRules.showsSoloCard(itemsLoaded: true, hasGroups: true))
        #expect(!GroupsRules.showsSoloCard(itemsLoaded: false, hasGroups: true))
    }

    @Test("스토어 — 처음엔 받기 전 · 빈 목록을 받으면 카드 · 그룹을 받으면 없음 · 로그아웃(reset)하면 다시 받기 전")
    func storeFollowsLoadedFlag() async {
        let harness = GamesHarness(label: "solo-card-loaded")
        let groups = harness.model.groups
        func shows() -> Bool { GroupsRules.showsSoloCard(itemsLoaded: groups.itemsLoaded, hasGroups: groups.hasGroups) }
        #expect(!groups.itemsLoaded && !groups.hasGroups, "기준선: 앱을 막 켠 순간은 목록이 비어 있다")
        #expect(!shows(), "받기 전에 카드가 선다(6번 결함)")
        groups.apply(items: [], cards: [])
        #expect(shows(), "든 그룹이 없다고 받았으면 카드가 서야 한다")
        groups.apply(items: [GroupChipItem(id: "g1", name: "소마")], cards: [])
        #expect(!shows())
        groups.reset()
        #expect(!groups.itemsLoaded && !shows(), "다음 로그인에서 받기 전에 카드가 선다")
        await harness.tearDown()
    }

    @Test("화면 — 지금 탭이 받은 깃발을 함께 본다(빈 목록만 보는 옛 조건이 없다)")
    func viewContract() throws {
        let now = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(now.contains("}elseifGroupsRules.showsSoloCard(itemsLoaded:groups.itemsLoaded,hasGroups:groups.hasGroups){"))
        #expect(!now.contains("}elseif!groups.hasGroups{"), "옛 조건(빈 목록 = 그룹 없음)이 남았다")
    }
}
