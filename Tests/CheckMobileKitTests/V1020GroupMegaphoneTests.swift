@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 그룹 개편 MG-01~03 · SF-06 · 명세 11-5 · 11-6〕 확성기 보낼 그룹 · 그룹별 지난 확성기 · 그룹장 · 부그룹장 [그룹에서 내리기].
/// 맥 `WorkTimerStoreGroupMegaphone` · `WorkTimerStoreGroupReports` 와 같은 규칙. legacy(켜는 날 전)는 지금 바이트 그대로.
@MainActor
@Suite("1.0.20 — 확성기 그룹 · 지난 확성기 내리기", .serialized)
struct V1020GroupMegaphoneTests {
    nonisolated static let groupA = "aaaaaaaa-0000-4000-8000-00000000000a"
    nonisolated static let groupB = "bbbbbbbb-0000-4000-8000-00000000000b"
    nonisolated static let feedRow = #"[{"megaphone_id":"11111111-1111-1111-1111-111111111111","sender_id":"peer-a","sender_display_name":"가나","body":"오늘 7시","recipients":4,"is_mine":false,"created_epoch_ms":1800000000000,"created_epoch_us":1800000000000000}]"#

    /// group 모드 · 그룹 화면 문 열림 · 내 그룹 `groups`(이름 · 역할).
    private func enterGroupMode(_ h: MessagesHarness, groups: [(id: String, name: String, role: GroupCardState.Role)], selected: String? = nil) {
        let store = h.model.groups
        store.setVisible(true)
        store.apply(items: groups.map { GroupChipItem(id: $0.id, name: $0.name, memberCount: 4) },
                    cards: groups.map { GroupCardState(groupID: $0.id, name: $0.name, role: $0.role, memberCount: 4) })
        if let selected { store.select(selected) }
        store.megaphoneByGroup = true
    }

    private func json(_ body: String?) -> [String: Any] {
        guard let body else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]) ?? [:]
    }

    @Test("legacy: 그룹 칩 없음 · 지금 글자 · 정보 · 지난 확성기 · 보내기 본문에 p_team_id 없음(지금 바이트)")
    func legacyKeepsBytes() async throws {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_info") { _ in .json(MessagesMegaphoneTests.info()) }
            server.override("megaphone_feed") { _ in .json(Self.feedRow) }
        }
        defer { h.tearDown() }
        let store = h.store
        #expect(!store.megaphoneUsesGroups && !store.showsMegaphoneGroupPicker && !store.megaphoneBlockedForPersonal)
        #expect(store.megaphoneExplainerText == MegaphoneText.explainer && store.megaphonePlaceholderText == MegaphoneText.placeholder)
        store.syncMegaphoneTeamForMode()
        #expect(store.megaphone.selectedTeamID == nil && store.megaphoneFeed.selectedTeamID == nil)
        store.megaphone.open()
        _ = await baseWaitUntil { store.megaphone.info != nil }
        await store.megaphoneFeed.open()?.value
        await h.barrier()
        #expect(h.bodies("megaphone_info").allSatisfy { !$0.contains("p_team_id") }, "\(h.bodies("megaphone_info"))")
        #expect(h.bodies("megaphone_feed").allSatisfy { !$0.contains("p_team_id") }, "\(h.bodies("megaphone_feed"))")
        #expect(!store.offersGroupMegaphoneHide && store.megaphoneFeedTitle == MegaphoneFeedText.title)
    }

    @Test("group 모드 · 그룹 둘: 고른 그룹으로 맞춤 · 칩 · 그룹 이름 글자 · 정보 · 보내기에 p_team_id · 칩을 바꾸면 그 그룹으로 다시 묻는다")
    func groupModeTargetsSelectedGroup() async throws {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_info") { _ in .json(MessagesMegaphoneTests.info(recipients: 3, ruby: 200)) }
            server.override("send_megaphone") { _ in
                .json(#"{"status":"ok","duplicate":false,"megaphone_id":"m1","recipients":3,"price":50,"ruby_balance":150}"#)
            }
        }
        defer { h.tearDown() }
        await h.settle()
        enterGroupMode(h, groups: [(Self.groupA, "주말 스터디", .member), (Self.groupB, "야간 코딩", .owner)], selected: Self.groupB)
        let store = h.store
        store.syncMegaphoneTeamForMode()
        #expect(store.megaphone.selectedTeamID == Self.groupB && store.megaphoneFeed.selectedTeamID == Self.groupB,
                "그룹 화면에서 고른 그룹을 따라가야 한다")
        #expect(store.showsMegaphoneGroupPicker && store.megaphoneGroupChoices.map(\.name) == ["주말 스터디", "야간 코딩"])
        #expect(store.megaphoneExplainerText == "야간 코딩 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요")
        #expect(store.megaphonePlaceholderText == "야간 코딩 사람들에게 할 말을 적어 주세요")
        #expect(store.megaphoneFeedTitle == "야간 코딩 \(MegaphoneFeedText.title)")

        let mega = store.megaphone
        mega.open()
        _ = await baseWaitUntil { mega.info != nil }
        mega.setDraft("7시에 모여요")
        mega.requestSend()
        #expect(mega.confirmSend())
        _ = await baseWaitUntil { !mega.isSending && !mega.infoLoading }
        await h.barrier()
        let sent = json(h.bodies("send_megaphone").first)
        #expect(sent["p_team_id"] as? String == Self.groupB, "\(sent)")
        #expect(h.bodies("megaphone_info").contains { $0.contains(Self.groupB) })

        let infoBefore = h.count("megaphone_info")
        store.selectMegaphoneGroup(Self.groupA)
        _ = await baseWaitUntil { h.count("megaphone_info") > infoBefore && !mega.infoLoading }
        await h.barrier()
        #expect(mega.selectedTeamID == Self.groupA && store.megaphoneFeed.selectedTeamID == Self.groupA)
        #expect(h.bodies("megaphone_info").last?.contains(Self.groupA) == true)
        store.selectMegaphoneGroup("not-my-group")
        #expect(mega.selectedTeamID == Self.groupA, "내 그룹이 아닌 곳으로 바뀌었다")
        h.expectNoForbiddenCalls()
    }

    @Test("group 모드 · 그룹 하나: 칩 없이 그 그룹 · 그룹 없음(개인): 보낼 곳 없음 한 줄 · 확인 단계도 같은 문으로 막혀 요청 0")
    func oneGroupAndPersonal() async throws {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_info") { _ in .json(MessagesMegaphoneTests.info(recipients: 3, ruby: 200)) }
        }
        defer { h.tearDown() }
        await h.settle()
        enterGroupMode(h, groups: [(Self.groupA, "주말 스터디", .member)])
        let store = h.store
        store.syncMegaphoneTeamForMode()
        #expect(!store.showsMegaphoneGroupPicker && store.megaphone.selectedTeamID == Self.groupA && !store.megaphoneBlockedForPersonal)

        enterGroupMode(h, groups: [])
        store.syncMegaphoneTeamForMode()
        #expect(store.megaphoneBlockedForPersonal && store.megaphone.selectedTeamID == nil)
        #expect(store.megaphoneExplainerText == "그룹에 들면 그 그룹 사람들에게 보낼 수 있어요")
        let mega = store.megaphone
        mega.setDraft("보낼 곳이 없어요")
        mega.requestSend()
        #expect(!mega.isConfirming && mega.notice == "그룹에 들면 그 그룹 사람들에게 보낼 수 있어요" && mega.noticeIsError)
        #expect(!mega.confirmSend())
        await h.barrier()
        #expect(h.count("send_megaphone") == 0)
    }

    @Test("[그룹에서 내리기]: 보고 있는 그룹의 그룹장 · 부그룹장만 · 운영자 관리 그룹은 아님 · 설정에서 온 그룹으로 맞춤")
    func hideOfferedOnlyToManagers() async throws {
        let h = await MessagesHarness.make { _ in }
        defer { h.tearDown() }
        await h.settle()
        let store = h.store
        enterGroupMode(h, groups: [(Self.groupA, "주말 스터디", .member), (Self.groupB, "야간 코딩", .deputy)])
        store.showMegaphoneFeed(for: Self.groupA)
        #expect(store.megaphoneFeed.selectedTeamID == Self.groupA && !store.offersGroupMegaphoneHide, "일반 그룹원에게 내리기가 섰다")
        store.showMegaphoneFeed(for: Self.groupB)
        #expect(store.megaphoneFeed.selectedTeamID == Self.groupB && store.offersGroupMegaphoneHide)
        store.showMegaphoneFeed(for: "not-my-group")
        #expect(store.megaphoneFeed.selectedTeamID == Self.groupB, "내 그룹이 아닌 지난 확성기로 바뀌었다")

        h.model.groups.apply(items: [GroupChipItem(id: Self.groupB, name: "소마", memberCount: 80)],
                             cards: [GroupCardState(groupID: Self.groupB, name: "소마", role: .owner, adminManaged: true, memberCount: 80)])
        #expect(!store.offersGroupMegaphoneHide, "운영자가 관리하는 그룹(소마)에 내리기가 섰다")
        h.model.groups.megaphoneByGroup = false
        #expect(!store.offersGroupMegaphoneHide)
    }

    @Test("[그룹에서 내리기] 왕복: 본문 {p_megaphone_id} · ok → 한 줄 + 첫 쪽 다시 읽기 · forbidden · 함수 없음(404) → 이 실행 동안 숨김")
    func hideRoundTrip() async throws {
        let answers = BaseLockedBox<[MobileStubResponse]>([
            .json(#"{"status":"ok"}"#),
            .json(#"{"status":"forbidden"}"#),
            .json(#"{"code":"PGRST202","message":"Could not find the function public.team_megaphone_hide(p_megaphone_id) in the schema cache"}"#, status: 404),
        ])
        let h = await MessagesHarness.make { server in
            server.override("megaphone_feed") { _ in .json(Self.feedRow) }
            server.override("team_megaphone_hide") { _ in
                var next: MobileStubResponse = .json("{}")
                answers.mutate { if !$0.isEmpty { next = $0.removeFirst() } }
                return next
            }
        }
        defer { h.tearDown() }
        await h.settle()
        enterGroupMode(h, groups: [(Self.groupB, "야간 코딩", .owner)])
        let store = h.store
        store.showMegaphoneFeed(for: Self.groupB)
        await store.megaphoneFeed.open()?.value
        await h.barrier()
        let item = try #require(store.megaphoneFeed.items.first)

        let feedBefore = h.count("megaphone_feed")
        await store.hideGroupMegaphone(item)?.value
        await h.barrier()
        #expect(json(h.bodies("team_megaphone_hide").first) as NSDictionary == ["p_megaphone_id": item.megaphoneID] as NSDictionary)
        #expect(store.blockNotice == "이 확성기를 그룹에서 내렸어요" && !store.blockNoticeIsError)
        _ = await baseWaitUntil { h.count("megaphone_feed") > feedBefore }
        #expect(h.count("megaphone_feed") > feedBefore, "내린 뒤 첫 쪽을 다시 읽지 않았다")
        #expect(h.bodies("megaphone_feed").last?.contains(Self.groupB) == true)

        await store.hideGroupMegaphone(item)?.value
        #expect(store.blockNotice == "그룹장 · 부그룹장만 내릴 수 있어요" && store.blockNoticeIsError)

        await store.hideGroupMegaphone(item)?.value
        #expect(store.blockNotice == "아직 그룹에서 내릴 수 없어요" && store.groupMegaphoneHideUnavailable)
        #expect(!store.offersGroupMegaphoneHide && store.hideGroupMegaphone(item) == nil, "함수 없는 서버에 단추가 남았다")
        store.reset()
        #expect(!store.groupMegaphoneHideUnavailable && store.hidingGroupMegaphoneID == nil, "로그아웃이 숨김 표시를 비우지 않았다")
    }

    @Test("배선: 작성 시트가 열 때 그룹을 맞추고 칩 · 그룹 글자 · 개인 잠금 · 지난 확성기가 그룹 제목 · [그룹에서 내리기] 확인 · 설정 줄 · 길 — 주석을 걷고 본다")
    func wiring() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift").filter { !$0.isWhitespace }
        #expect(sheet.contains(".onAppear{store.syncMegaphoneTeamForMode()mega.open()store.megaphoneFeed.rearm()}"), "열기 전에 그룹을 맞추지 않는다")
        #expect(sheet.contains("ifstore.showsMegaphoneGroupPicker{") && sheet.contains("store.selectMegaphoneGroup(group.id)"))
        #expect(sheet.contains("Text(store.megaphoneExplainerText)") && sheet.contains("Text(store.megaphonePlaceholderText)"))
        #expect(sheet.contains(".disabled(store.megaphoneBlockedForPersonal||"))
        let page = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneFeedView.swift").filter { !$0.isWhitespace }
        #expect(page.contains(".navigationTitle(store.megaphoneFeedTitle)"))
        #expect(page.contains("ifletgroupID{store.showMegaphoneFeed(for:groupID)}feed.open()"))
        #expect(page.contains("ifstore.offersGroupMegaphoneHide{") && page.contains("store.hideGroupMegaphone(item)"))
        #expect(page.contains("MessagesGroupMegaphoneText.hideConfirmTitle"), "확인 없이 내린다")
        let settings = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(settings.contains("router.push(GroupDestination.megaphoneFeed(groupID:groupID)"))
        let destination = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(destination.contains("case.megaphoneFeed(letgroupID):ifletmessages{MessagesMegaphoneFeedView(store:messages,groupID:groupID)}"))
        let sync = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsSync.swift").filter { !$0.isWhitespace }
        #expect(sync.contains("groups.megaphoneByGroup=gates.isGroupMode&&gates.groupsUI"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("megaphone.sendBlockedReason={[weakself]inself?.megaphoneSendBlockedReason}"))
    }
}
