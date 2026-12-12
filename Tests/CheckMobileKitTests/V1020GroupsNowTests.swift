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
        // 〔새 디자인 3단계〕 부제는 머리 아래 한 줄 한 곳(두 OS 같은 자리 — 예전 iOS 26 내비 부제 · iOS 18 목록 첫 줄을 하나로).
        #expect(tab.components(separatedBy: subtitle).count - 1 == 1, "부제가 대화방을 안 센다")
        #expect(!tab.contains("navigationSubtitle"), "부제가 다시 내비 막대로 갔다(막대를 숨긴다 — C11 길 (가))")
        #expect(tab.contains("groups.markAllChatsRead()"), "[모두 읽음]이 대화방을 안 비운다(1.0.22 부터 서버까지)")
        #expect(tab.contains("GroupListHeader(title:GroupsText.directSectionTitle)"), "1:1 묶음 머리가 없다")
        #expect(tab.contains("$0.showsChatSection?$0:nil"), "묶음·머리·위 [모두 읽음]이 같은 조건을 안 본다")
    }

    @Test("순위 칩: 처음 값은 고른 그룹 · [전체]는 순위 탭에서만 기억 · 그룹 칩은 지금 탭 고른 그룹도 바꾼다 · 그룹 0개면 늘 [전체]")
    func rankingScope() {
        let defaults = Self.suite("rank-scope")
        let store = GroupsStore(defaults: defaults)
        #expect(store.rankingScope == .all, "그룹이 없는데 그룹 칩이 골라졌다")
        store.apply(items: Self.two, cards: [])
        #expect(store.rankingScope == .group("a"), "처음 값은 고른 그룹(명세 12-1 ◇)")
        store.selectRankingAll()
        #expect(store.rankingScope == .all)
        #expect(store.selectedID == "a", "[전체]가 지금 탭 고른 그룹을 지웠다")
        #expect(GroupsStore(defaults: defaults).rankingsShowsAll, "[전체]를 다음 실행에 잊었다")
        store.selectRankingGroup("b")
        #expect(store.rankingScope == .group("b") && store.selectedID == "b", "순위 칩이 지금 탭과 함께 안 움직인다(보완 5)")
        store.selectRankingGroup("zzz")
        #expect(store.rankingScope == .group("b"))
        store.reset()
        #expect(!store.rankingsShowsAll && defaults.object(forKey: GroupsStore.rankingsAllKey) == nil, "로그아웃 뒤 [전체] 기억이 남았다")
    }

    @Test("그룹 리그: 1인당 평균 큰 순 · 자물쇠 줄은 목록 밖(내 그룹만) · 막대는 1등 대비 · 주는 이번 주~6주 전 · 사람별 순위는 그룹·주마다")
    func leagueAndPeople() async {
        let store = GroupsStore(defaults: Self.suite("league"))
        store.applyRankings(
            league: [0: [
                GroupLeagueRowState(id: "x", name: "나중", visibleMembers: 8, averageSeconds: 100),
                GroupLeagueRowState(id: "y", name: "먼저", visibleMembers: 12, workingCount: 4, averageSeconds: 900),
                GroupLeagueRowState(id: "a", name: "소마", visibleMembers: 64, averageSeconds: 5000, isMine: true, lock: .privateGroup),
                GroupLeagueRowState(id: "z", name: "남의 비공개", visibleMembers: 3, averageSeconds: 50, lock: .privateGroup),
            ]],
            people: [(groupID: "b", weeksAgo: 0, rows: [
                GroupPersonRankRowState(id: "u1", name: "가", seconds: 10),
                GroupPersonRankRowState(id: "u2", name: "나", seconds: 30, isMe: true),
            ])]
        )
        store.globalRankOpen = true
        store.applyRankSwitches(RankVisibility(token: RankSwitchPair(group: true, global: false), minigame: RankSwitchPair(group: true, global: true)))
        #expect(store.leagueEntries.map(\.id) == ["y", "x"], "자물쇠 줄이 리그 등수에 섞였다")
        #expect(store.leagueLockedMine.map(\.id) == ["a"], "남의 비공개 그룹이 흐린 줄로 섰다")
        #expect(GroupsRules.barFraction(655, top: 900) > 0.72 && GroupsRules.barFraction(655, top: 900) < 0.73)
        #expect(GroupsRules.barFraction(5, top: 0) == 0)
        #expect(GroupsRules.leagueWorkingText(store.leagueEntries[0]) == "4명 근무 중")
        #expect(GroupsRules.leagueWorkingText(store.leagueEntries[1]) == "근무 중 없음")
        #expect(store.personRows("b").map(\.id) == ["u2", "u1"])
        store.stepPersonWeek(by: -1)
        #expect(store.personWeeksAgo == 1 && store.personRows("b").isEmpty)
        #expect(GroupsRules.personEmptyText(weeksAgo: 1) == "그 주엔 근무를 보인 사람이 없었어요")
        for _ in 0..<10 { store.stepLeagueWeek(by: -1) }
        #expect(store.leagueWeeksAgo == GroupsStore.maxWeeksBack, "6주 전보다 더 갔다")
        for _ in 0..<10 { store.stepLeagueWeek(by: 1) }
        #expect(store.leagueWeeksAgo == 0, "이번 주보다 앞으로 갔다")
        #expect(store.needsGlobalOptIn(.tokens) && !store.needsGlobalOptIn(.minigame))
        #expect(await store.optInGlobal(.tokens), "데모(서버 없음)는 로컬로 켠다")
        #expect(!store.needsGlobalOptIn(.tokens))
        #expect(GroupsRules.weekName(weeksAgo: 0) == "이번 주" && GroupsRules.weekName(weeksAgo: 1) == "지난주" && GroupsRules.weekName(weeksAgo: 3) == "3주 전")
        #expect(GroupsRules.hoursMinutesPadded(25 * 3600 + 7 * 60) == "25시간 07분" && GroupsRules.hoursMinutesPadded(40 * 60) == "40분")
        // 〔1.0.25 출시 전 R03〕 순위 탭 사람 줄도 그룹 화면과 같은 상태 글('지금 1시간 20분째' → '근무 중 · 1시간 20분째').
        #expect(GroupsRules.homeStatus(.working(seconds: 80 * 60))?.text == "근무 중 · 1시간 20분째")
        store.reset()
        #expect(store.leagueEntries.isEmpty && store.personRanking.isEmpty && store.rankSwitches == nil && !store.globalRankOpen)
    }

    @Test("순위 탭 배선: 문이 열렸을 때만 칩·그룹 판 · 첫 칸 '근무' · 전체 × 토큰/미니게임은 안 켠 사람에게 카드 — 주석을 걷고 본다")
    func rankingsTabWiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("store.context.links.groups.flatMap{$0.isVisible?$0:nil}"), "문 값을 안 본다(켜는 날 전에도 칩이 선다)")
        #expect(tab.contains("RankingsLeagueSection(store:store)"), "켜는 날 전 팀 리그가 사라졌다")
        #expect(tab.contains("GroupsText.workSegment"))
        #expect(tab.contains("groups.needsGlobalOptIn(.tokens)") && tab.contains("groups.needsGlobalOptIn(.minigame)"))
    }

    @Test("나이·약관 한 번 확인: 그룹 모드에서만 · 나이 미확인이거나 판이 다르면 · 대결 중이면 미룸(이미 섰으면 그대로) · [확인] 성공은 내림 · 실패는 다시")
    func consentRules() async {
        // ① 그룹 모드에서만 — legacy · 모름 · 판을 모름은 띄우지 않는다.
        #expect(!GroupConsentRules.needsConfirm(mode: .legacy, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01"))
        #expect(!GroupConsentRules.needsConfirm(mode: nil, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01"))
        #expect(!GroupConsentRules.needsConfirm(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: nil))
        // ② 나이 미확인 · 동의한 판이 다름 → 띄움 / 둘 다 맞음 → 안 띄움.
        #expect(GroupConsentRules.needsConfirm(mode: .group, ageConfirmed: false, myTerms: "2026-12-01", currentTerms: "2026-12-01"))
        #expect(GroupConsentRules.needsConfirm(mode: .group, ageConfirmed: true, myTerms: "2026-11-11", currentTerms: "2026-12-01"))
        #expect(!GroupConsentRules.needsConfirm(mode: .group, ageConfirmed: true, myTerms: "2026-12-01", currentTerms: "2026-12-01"))
        // ③ 대결 중이면 미룸 · ④ 이미 서 있으면 판이 시작돼도 그대로.
        #expect(GroupConsentRules.shouldPresent(pending: true, onScreen: false, matchScreenVisible: false, liveMatch: false))
        #expect(!GroupConsentRules.shouldPresent(pending: true, onScreen: false, matchScreenVisible: true, liveMatch: false))
        #expect(!GroupConsentRules.shouldPresent(pending: true, onScreen: false, matchScreenVisible: false, liveMatch: true))
        #expect(GroupConsentRules.shouldPresent(pending: true, onScreen: true, matchScreenVisible: true, liveMatch: true))
        #expect(!GroupConsentRules.shouldPresent(pending: false, onScreen: true, matchScreenVisible: false, liveMatch: false))
        #expect(!GroupConsentRules.canConfirm(age: true, terms: false, isSubmitting: false))
        #expect(GroupConsentRules.canConfirm(age: true, terms: true, isSubmitting: false))

        let store = GroupsStore(defaults: Self.suite("consent"))
        store.applyConsent(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01")
        #expect(store.consent?.termsVersion == "2026-12-01" && store.consent?.note == GroupConsentText.defaultNote)
        var sent: [String] = []
        var answer = false
        store.consentConfirmCall = { version in sent.append(version); return answer }
        await store.confirmConsent()
        #expect(sent == ["2026-12-01"] && store.consent?.failed == true && store.consent?.isSubmitting == false, "실패가 안내되지 않았다")
        store.chooseUnder14()
        #expect(store.consent?.stage == .under14)
        store.backFromUnder14()
        answer = true
        await store.confirmConsent()
        #expect(store.consent == nil, "확인이 됐는데 화면이 남았다")
        // 연결 전(호출 없음)에는 성공으로 치지 않는다 — 서버에 안 적었는데 화면이 내려가면 안 된다.
        store.consentConfirmCall = nil
        store.applyConsent(mode: .group, ageConfirmed: true, myTerms: "2026-11-11", currentTerms: "2026-12-01", note: "12월 15일부터 바뀌어요")
        #expect(store.consent?.note == "12월 15일부터 바뀌어요")
        await store.confirmConsent()
        #expect(store.consent?.failed == true)
        store.applyConsent(mode: .legacy, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01")
        #expect(store.consent == nil, "legacy 로 돌아갔는데 화면 상태가 남았다")
        store.applyConsent(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01")
        store.reset()
        #expect(store.consent == nil && !store.consentOnScreen, "로그아웃 뒤 확인 화면이 남았다")
    }

    @Test("탈퇴한 사람의 글은 '탈퇴한 사용자' · 말풍선 시각은 KST 시:분")
    func chatLabels() {
        let gone = GroupChatMessageState(id: 1, isMine: false, senderName: nil, kind: .text("x"), sentAt: Date(timeIntervalSince1970: 0))
        #expect(GroupsRules.senderLabel(gone) == "탈퇴한 사용자")
        // 1970-01-01 00:00 UTC = 09:00 KST
        #expect(GroupsRules.clockStamp(Date(timeIntervalSince1970: 0)) == "09:00")
    }
}
