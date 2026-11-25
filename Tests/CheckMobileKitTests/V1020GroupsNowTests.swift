import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 B안 — 지금 탭 그룹 칩·카드의 규칙과 '고른 그룹'(보완 (5)(6)(7)), 숨김 기본값(짝 게이트 2).
@MainActor
@Suite struct V1020GroupsNowTests {
    private static func suite(_ label: String) -> UserDefaults {
        let name = "v1020-groups-\(label)-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private static let two = [
        GroupChipItem(id: "a", name: "소마 15기", memberCount: 79, chatUnread: 12, chatMuted: true),
        GroupChipItem(id: "b", name: "주말 스터디", memberCount: 6, chatUnread: 3),
    ]

    @Test("새 스토어는 숨김이다(켜는 날까지 지금 앱 그대로) · 배지에 아무것도 더하지 않는다")
    func hiddenByDefault() {
        let store = GroupsStore(defaults: Self.suite("hidden"))
        #expect(!store.isVisible)
        store.apply(items: Self.two, cards: [])
        #expect(store.chatBadge == 0, "숨김인데 대화방 안 읽음이 배지에 섞였다")
        store.setVisible(true)
        #expect(store.chatBadge == 3, "알림 끈 방(12)을 빼고 3 이어야 한다")
    }

    @Test("고른 그룹: 처음엔 처음 든 그룹 · 고르면 저장 · 목록에서 사라지면 처음 든 그룹으로 · 없는 id 는 무시")
    func selection() {
        let defaults = Self.suite("select")
        let store = GroupsStore(defaults: defaults)
        store.apply(items: Self.two, cards: [])
        #expect(store.selectedID == "a")
        store.select("b")
        #expect(store.selectedID == "b")
        #expect(defaults.string(forKey: GroupsStore.selectedKey) == "b", "위젯이 읽을 고른 그룹을 저장하지 않았다")
        store.select("zzz")
        #expect(store.selectedID == "b")
        // 앱을 다시 켠 것처럼 새 스토어 — 저장한 값을 지킨다.
        let again = GroupsStore(defaults: defaults)
        again.apply(items: Self.two, cards: [])
        #expect(again.selectedID == "b")
        // 그 그룹을 나갔다.
        again.apply(items: [Self.two[0]], cards: [])
        #expect(again.selectedID == "a")
        again.apply(items: [], cards: [])
        #expect(again.selectedID == nil, "그룹이 0개면 개인(nil)")
        #expect(defaults.string(forKey: GroupsStore.selectedKey) == nil)
    }

    @Test("로그아웃 reset 은 목록·고른 그룹·저장한 id·문을 모두 비운다")
    func resetClearsEverything() {
        let defaults = Self.suite("reset")
        let store = GroupsStore(defaults: defaults)
        store.setVisible(true)
        store.apply(items: Self.two, cards: [GroupCardState(groupID: "a", name: "소마 15기", memberCount: 79)])
        store.reset()
        #expect(!store.isVisible && store.items.isEmpty && store.cards.isEmpty && store.selectedID == nil)
        #expect(defaults.string(forKey: GroupsStore.selectedKey) == nil)
    }

    @Test("칩이 셋을 넘으면 펼침 메뉴(보완 (6))")
    func chipMenuThreshold() {
        #expect(!GroupsRules.usesMenu(chipCount: 0))
        #expect(!GroupsRules.usesMenu(chipCount: 3))
        #expect(GroupsRules.usesMenu(chipCount: 4))
        #expect(GroupsRules.usesMenu(chipCount: 5))
    }

    @Test("카드 글자: 둘째 줄 · 근무 중 줄 · 역할 배지 · 운영자 관리 그룹은 초대 단추가 없다")
    func cardText() {
        let owner = GroupCardState(groupID: "b", name: "주말 스터디", role: .owner, isPublic: true, memberCount: 6,
                                   workingNames: ["다나", "민준", "나", "서연"], averageSeconds: 15 * 3600 + 40 * 60)
        #expect(GroupsRules.cardSubtitle(owner) == "6명 · 공개 · 그룹 평균 15시간 40분")
        #expect(GroupsRules.workingLine(owner) == "4명 근무 중 · 다나 · 민준 · 나")
        #expect(GroupsRules.roleBadge(owner.role) == "그룹장")
        #expect(owner.canInvite)
        let soma = GroupCardState(groupID: "a", name: "소마 15기", adminManaged: true, memberCount: 79)
        #expect(GroupsRules.cardSubtitle(soma) == "79명 · 운영자 관리")
        #expect(GroupsRules.workingLine(soma) == "지금 근무 중인 사람이 없어요")
        #expect(GroupsRules.roleBadge(soma.role) == nil)
        #expect(!soma.canInvite)
        #expect(GroupsRules.hoursMinutes(40 * 60) == "40분")
        #expect(GroupsRules.hoursMinutes(7200) == "2시간")
    }

    @Test("앱 모델: 그룹 스토어를 links 에 걸고, 숨김이면 메시지 배지에 더하지 않는다")
    func wiring() {
        let label = "v1020-groups-\(UUID().uuidString.prefix(6))"
        let model = MobileAppModel(environment: MobileEnvironment(
            service: BaseStub.makeService(host: "\(label).invalid"),
            vault: InMemoryTokenVault(),
            storage: BaseStub.makeStorage(label),
            appInfo: BaseStub.appInfo,
            clock: BaseTestClock().clock,
            installationID: "11111111-2222-4333-8444-66666666cccc",
            realtimeTransport: BaseFakeTransport(),
            runsTimers: false,
            reloadWidgetTimelines: {}
        ))
        #expect(model.links.groups === model.groups)
        #expect(!model.groups.isVisible)
        model.groups.apply(items: Self.two, cards: [])
        #expect(model.links.badges.messages == (model.messages.badgeCount))
    }

    @Test("대화방 묶음: 마지막 글 최근순(글 없는 방은 뒤) · 종을 누르면 알림 끔이 뒤집히고 배지에서 빠진다 · 보내기는 공백·200자 넘침을 막는다")
    func chatRoomsAndMute() {
        let store = GroupsStore(defaults: Self.suite("chat"))
        store.setVisible(true)
        store.apply(items: [
            GroupChipItem(id: "a", name: "소마 15기", chatUnread: 12),
            GroupChipItem(id: "b", name: "주말 스터디", chatUnread: 3),
            GroupChipItem(id: "c", name: "가나다", chatUnread: 0),
        ], cards: [])
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        store.applyChat(rows: [
            GroupChatRowState(id: "c", name: "가나다", memberCount: 2),
            GroupChatRowState(id: "b", name: "주말 스터디", memberCount: 6, lastAt: t0.addingTimeInterval(-600), unread: 3),
            GroupChatRowState(id: "a", name: "소마 15기", memberCount: 79, lastAt: t0.addingTimeInterval(-60), unread: 12),
        ])
        #expect(store.chatRows.map(\.id) == ["a", "b", "c"])
        #expect(store.chatBadge == 15)
        #expect(store.toggleRoomMute("a") == true)
        #expect(store.chatBadge == 3, "알림 끈 방이 배지에 남았다")
        #expect(store.toggleRoomMute("a") == false)
        #expect(store.chatBadge == 15)
        #expect(store.toggleRoomMute("zzz") == nil)

        #expect(!store.sendLocal("b", text: "   ", now: t0))
        #expect(!store.sendLocal("b", text: String(repeating: "가", count: 201), now: t0))
        #expect(!store.sendLocal("zzz", text: "안녕", now: t0), "없는 방에 보냈다")
        #expect(store.sendLocal("b", text: "  안녕하세요  ", now: t0))
        let sent = store.roomMessages["b"]?.last
        #expect(sent?.kind == .text("안녕하세요") && sent?.isMine == true && sent?.isPending == true)
        store.reset()
        #expect(store.chatRows.isEmpty && store.roomMessages.isEmpty)
    }

    @Test("메시지 부제는 알림 끈 방까지 센다(배지는 뺀다) · 묶음은 문+방이 있어야 선다 · [모두 읽음]이 방·칩·카드 숫자를 다 비운다")
    func subtitleCountAndMarkAll() {
        let store = GroupsStore(defaults: Self.suite("subtitle"))
        store.apply(items: Self.two, cards: [
            GroupCardState(groupID: "a", name: "소마 15기", role: .member, isPublic: false, adminManaged: true, memberCount: 79, chatUnread: 12),
        ])
        store.applyChat(rows: [
            GroupChatRowState(id: "a", name: "소마 15기", memberCount: 79, unread: 12, muted: true),
            GroupChatRowState(id: "b", name: "주말 스터디", memberCount: 6, unread: 3),
        ])
        #expect(store.chatUnreadAll == 0 && !store.showsChatSection, "숨김인데 부제에 섞이거나 묶음이 선다")
        store.setVisible(true)
        #expect(store.showsChatSection)
        #expect(store.chatUnreadAll == 15, "부제는 알림 끈 방(12)도 센다 — 그림 ④")
        #expect(store.chatBadge == 3, "배지는 알림 끈 방을 뺀다 — 보완 (7)")
        store.markAllChatsReadLocal()
        #expect(store.chatUnreadAll == 0 && store.chatBadge == 0)
        #expect(store.chatRows.allSatisfy { $0.unread == 0 }, "방 줄 숫자가 남았다")
        #expect(store.cards["a"]?.chatUnread == 0, "카드 [대화방] 숫자가 남았다")
        #expect(store.chatRows.first { $0.id == "a" }?.muted == true, "읽음 처리가 알림 끔을 건드렸다")

        let empty = GroupsStore(defaults: Self.suite("subtitle-empty"))
        empty.setVisible(true)
        empty.apply(items: Self.two, cards: [])
        #expect(!empty.showsChatSection, "방이 없는데 묶음이 선다")
    }

    @Test("메시지 탭 배선: 부제는 1:1 + 대화방(알림 끈 방 포함) · 묶음이 서면 [모두 읽음]이 위로 가서 대화방도 읽음 · '1:1 대화' 머리 — 주석을 걷고 본다")
    func messagesTabWiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesTab.swift").filter { !$0.isWhitespace }
        let subtitle = "MessagesListRules.subtitle(unreadCount:store.badgeCount+(store.context.links.groups?.chatUnreadAll??0))"
        #expect(tab.components(separatedBy: subtitle).count - 1 == 2, "부제 두 곳(iOS 26 머리 · 그 전 목록 첫 줄) 중 대화방을 안 세는 곳이 있다")
        #expect(tab.contains("groups.markAllChatsReadLocal()"), "[모두 읽음]이 대화방을 안 비운다")
        #expect(tab.contains("GroupListHeader(title:GroupsText.directSectionTitle)"), "1:1 묶음 머리가 없다")
        #expect(tab.contains("$0.showsChatSection?$0:nil"), "묶음·머리·위 [모두 읽음]이 같은 조건을 안 본다")
    }

    @Test("탈퇴한 사람의 글은 '탈퇴한 사용자' · 말풍선 시각은 KST 시:분")
    func chatLabels() {
        let gone = GroupChatMessageState(id: 1, isMine: false, senderName: nil, kind: .text("x"), sentAt: Date(timeIntervalSince1970: 0))
        #expect(GroupsRules.senderLabel(gone) == "탈퇴한 사용자")
        // 1970-01-01 00:00 UTC = 09:00 KST
        #expect(GroupsRules.clockStamp(Date(timeIntervalSince1970: 0)) == "09:00")
    }
}
