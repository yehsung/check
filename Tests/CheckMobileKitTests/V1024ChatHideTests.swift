import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · A46 · 결재 #d_9xzfoKYshnX2〕 그룹장 · 부그룹장이 그룹 대화방 글을 가리고 다시 보이게 한다.
/// 계약 `.claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md` §2-1 · §2-4 · §2-5 · §2-6(서버 12-06 03:33 운영).
@MainActor
@Suite("1.0.24 — 그룹장 · 부그룹장 대화방 글 가리기", .serialized)
struct V1024ChatHideTests {
    static let me = V1020GroupsSyncTests.me

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static func boot(hide: String?) -> AppBootstrap {
        let field = hide.map { #","team_chat_hide":\#($0)"# } ?? ""
        return decode(AppBootstrap.self, """
        {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """)
    }

    static let page = """
    {"status":"ok","items":[{"message_id":8,"from":{"user_id":"u-dana","display_name":"다나"},"body":"안녕","created_at":"2026-09-17T04:00:00Z"},
                            {"message_id":9,"from":{"user_id":"u-minjun","display_name":"민준"},"body":"도배","created_at":"2026-09-17T05:00:00Z"}]}
    """

    private static func message(_ id: Int64, kind: GroupChatMessageState.Kind = .text("글"), mine: Bool = false, sender: String? = "u-dana",
                                pending: Bool = false, failed: Bool = false) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: mine, senderName: "다나", kind: kind, sentAt: Date(timeIntervalSince1970: 1_780_000_000),
                              isPending: pending, sendFailed: failed, senderID: sender)
    }

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "chathide")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    /// 문(가리기 켬)을 열고 '주말 스터디'(내가 그룹장) 방 글 8 · 9 를 받아 둔다.
    private static func openRoom(_ harness: PushHarness, hide: String? = "true") async throws -> (GroupsSync, GroupsStore) {
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_chat_unread"] = .json(V1020GroupsSyncTests.unread)
            $0["team_chat_page"] = .json(Self.page)
            $0["team_chat_mark_read"] = .json(#"{"status":"ok"}"#)
        }
        sync.apply(Self.boot(hide: hide))
        #expect(await baseWaitUntil { groups.cards["g-w"]?.role == .owner })
        await groups.loadRoom("g-w", markRead: false)
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 9])
        return (sync, groups)
    }

    // MARK: 서버 모양(CheckCore · 바꾸기)

    @Test("글: hidden + hidden_kind leader → '그룹장이 가린 글' · admin · 칸 없음(옛 서버) · 모르는 값 → 운영자 가림 · 안 가린 글은 그대로")
    func mapsHiddenKind() {
        let page = Self.decode(GroupChatPage.self, """
        {"status":"ok","items":[
         {"message_id":1,"from":{"user_id":"u-a"},"hidden":true,"hidden_kind":"leader"},
         {"message_id":2,"from":{"user_id":"u-a"},"hidden":true,"hidden_kind":"admin"},
         {"message_id":3,"from":{"user_id":"u-a"},"hidden":true},
         {"message_id":4,"from":{"user_id":"u-a"},"hidden":true,"hidden_kind":"moderator"},
         {"message_id":5,"from":{"user_id":"u-a"},"body":"보통 글","hidden":false,"hidden_kind":null}]}
        """)
        let kinds = (page.items ?? []).map { GroupsServerMapping.message($0, myUserID: Self.me, groupID: "g-w").kind }
        #expect(kinds == [.hiddenByLeader, .hiddenByOperator, .hiddenByOperator, .hiddenByOperator, .text("보통 글")])
        #expect(page.items?.first?.hiddenKind == .leader)
        #expect(GroupsText.hiddenByLeader == "그룹장이 가린 글이에요" && GroupsText.hiddenByOperator == "운영자가 가린 글이에요")
    }

    @Test("문: group ∧ features.team_chat_hide == true 만 켬 — 칸 없음 · false · boolean 아님 · legacy 는 꺼짐(boolean 아닌 값이 부트 전체를 깨지 않는다)")
    func gateReadsFeature() {
        #expect(GroupGates(bootstrap: Self.boot(hide: "true")).teamChatHide)
        #expect(!GroupGates(bootstrap: Self.boot(hide: "false")).teamChatHide)
        #expect(!GroupGates(bootstrap: Self.boot(hide: nil)).teamChatHide)
        let odd = Self.boot(hide: #""yes""#)
        #expect(!GroupGates(bootstrap: odd).teamChatHide && GroupGates(bootstrap: odd).groupsUI, "boolean 아닌 값 하나에 부트를 통째로 버렸다")
        let legacy = Self.decode(AppBootstrap.self, #"{"status":"ok","mode":"legacy","features":{"team_chat_hide":true}}"#)
        #expect(!GroupGates(bootstrap: legacy).teamChatHide, "legacy 서버인데 가리기를 켰다")
    }

    @Test("답 → 갈래: 못 닿음 = 실패 · 함수 없음 · not_enabled = 메뉴 닫기 · 상태값마다 한 줄(운영자가 푼 글 · 운영자가 가린 글 · 30일 지남 · 정지)")
    func mapsHideOutcome() {
        func answer(_ json: String) -> GroupChatHideResponse?? { .some(.some(Self.decode(GroupChatHideResponse.self, json))) }
        #expect(GroupsServerMapping.hideOutcome(nil, hiding: true) == .failed)
        #expect(GroupsServerMapping.hideOutcome(.some(nil), hiding: true) == .unavailable)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"ok","message_id":9,"hidden":true,"changed":true,"hidden_kind":"leader"}"#), hiding: true)
                == .done(hidden: true, kind: .leader))
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"ok","hidden":true,"changed":false,"hidden_kind":"admin"}"#), hiding: true)
                == .done(hidden: true, kind: .admin), "이미 운영자가 가린 글을 그룹장 가림으로 적었다")
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"ok","hidden":false,"changed":true,"hidden_kind":null}"#), hiding: false)
                == .done(hidden: false, kind: nil))
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"forbidden"}"#), hiding: true) == .forbidden)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"admin_decided"}"#), hiding: true) == .adminDecided)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"admin_hidden"}"#), hiding: false) == .adminHidden)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"not_found"}"#), hiding: true) == .notFound)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"suspended"}"#), hiding: true) == .suspended)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"not_enabled"}"#), hiding: true) == .unavailable)
        #expect(GroupsServerMapping.hideOutcome(answer(#"{"status":"invalid"}"#), hiding: true) == .failed)

        #expect(GroupsRules.hideText(.done(hidden: true, kind: .leader), hiding: true) == "글을 가렸어요")
        #expect(GroupsRules.hideText(.done(hidden: false, kind: nil), hiding: false) == "글을 다시 보이게 했어요")
        #expect(GroupsRules.hideText(.forbidden, hiding: true) == "이 글은 가릴 수 없어요")
        #expect(GroupsRules.hideText(.forbidden, hiding: false) == "이 글은 다시 보이게 할 수 없어요")
        #expect(GroupsRules.hideText(.adminDecided, hiding: true) == "운영자가 확인한 글이라 가릴 수 없어요")
        #expect(GroupsRules.hideText(.adminHidden, hiding: false) == "운영자가 가린 글이라 다시 보이게 할 수 없어요")
        #expect(GroupsRules.hideText(.failed, hiding: true) != GroupsRules.hideText(.failed, hiding: false))
    }

    // MARK: 누구에게 메뉴가 서나(규칙)

    @Test("[가리기]: 그룹장 · 부그룹장 · 서버에 닿은 글 · 안 가린 글 · 문 열림 — 그룹원 · 운영자 관리 그룹 · 보내는 중 · 실패 · 가린 글 · 문 닫힘은 없음 · 내 글은 됨")
    func hideEntryRules() {
        let owner = GroupCardState(groupID: "g", name: "g", role: .owner, memberCount: 3)
        let deputy = GroupCardState(groupID: "g", name: "g", role: .deputy, memberCount: 3)
        let member = GroupCardState(groupID: "g", name: "g", role: .member, memberCount: 3)
        let managed = GroupCardState(groupID: "g", name: "g", role: .owner, adminManaged: true, memberCount: 3)
        let text = Self.message(9)
        func can(_ m: GroupChatMessageState, _ card: GroupCardState?, open: Bool = true, sender: GroupRole? = nil) -> Bool {
            GroupsRules.canHideMessage(m, hideOpen: open, card: card, senderRole: sender)
        }
        #expect(can(text, owner) && can(text, deputy))
        #expect(can(Self.message(9, kind: .photo(nil, caption: nil)), owner), "사진 글을 못 가린다")
        #expect(can(Self.message(9, kind: .text("[아잉:기쁨]")), owner))
        #expect(can(Self.message(9, mine: true), deputy), "자기 글을 못 가린다")
        #expect(!can(text, member) && !can(text, managed) && !can(text, nil))
        #expect(!can(text, owner, open: false), "문이 닫혔는데 메뉴를 세웠다")
        #expect(!can(Self.message(-3, mine: true, pending: true), owner) && !can(Self.message(-3, mine: true, failed: true), owner))
        #expect(!can(Self.message(9, kind: .hiddenByLeader), owner) && !can(Self.message(9, kind: .hiddenByOperator), owner))
        // 부그룹장 ↔ 그룹장 글(서버 forbidden) — 아는 때만 거른다. 그룹장은 부그룹장 글도 가린다.
        #expect(!can(text, deputy, sender: .owner), "부그룹장에게 그룹장 글 [가리기]를 세웠다")
        #expect(can(text, deputy, sender: .deputy) && can(text, deputy, sender: nil) && can(text, owner, sender: .owner))
        #expect(can(Self.message(9, mine: true), deputy, sender: .owner) == true, "내 글인데 보낸 사람 역할로 막았다")
    }

    @Test("[다시 보이기]: 그룹장이 가린 자리표에만(운영자 가림 · 보통 글은 없음) · 그룹장 · 부그룹장 · 부그룹장은 그룹장 글 못 풂")
    func unhideEntryRules() {
        let owner = GroupCardState(groupID: "g", name: "g", role: .owner, memberCount: 3)
        let deputy = GroupCardState(groupID: "g", name: "g", role: .deputy, memberCount: 3)
        let member = GroupCardState(groupID: "g", name: "g", role: .member, memberCount: 3)
        let leaderHidden = Self.message(9, kind: .hiddenByLeader)
        func can(_ m: GroupChatMessageState, _ card: GroupCardState?, open: Bool = true, sender: GroupRole? = nil) -> Bool {
            GroupsRules.canUnhideMessage(m, hideOpen: open, card: card, senderRole: sender)
        }
        #expect(can(leaderHidden, owner) && can(leaderHidden, deputy))
        #expect(!can(Self.message(9, kind: .hiddenByOperator), owner), "운영자가 가린 글에 [다시 보이기]를 세웠다")
        #expect(!can(Self.message(9), owner))
        #expect(!can(leaderHidden, member) && !can(leaderHidden, owner, open: false))
        #expect(!can(leaderHidden, deputy, sender: .owner) && can(leaderHidden, owner, sender: .owner))
        #expect(leaderHidden.isHidden && Self.message(9, kind: .hiddenByOperator).isHidden && !Self.message(9).isHidden)
        // 가린 자리표에는 신고 · 차단이 없다(운영자 가림과 같다).
        #expect(!GroupsRules.canReportMessage(leaderHidden, canReport: true))
        #expect(!GroupsRules.canBlockSender(leaderHidden, blockAvailable: true, alreadyBlocked: []))
        #expect(GroupsRules.canReportMessage(Self.message(9), canReport: true), "기준선: 보통 글은 신고가 선다")
    }

    @Test("덮개 카드 차례(1.0.27 A06): [복사][번역] · [신고] · [가리기] · [차단] — 내 글이면 [가리기]만 · 가린 글은 [다시 보이기]만")
    func editMenuOrder() {
        let theirs = ChatPressSubject(kind: .text, isMine: false)
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: true, canBlock: true, canUnsend: false)
                == [.copy, .translate, .report, .hide, .block])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .text, isMine: true), translationAvailable: true, canReport: false, canHide: true,
                                   canBlock: false, canUnsend: false) == [.copy, .translate, .hide])
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: false, canUnsend: false)
                == [.copy, .translate, .report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .hidden, isMine: false), translationAvailable: true, canReport: true, canHide: true,
                                   canBlock: true, canUnsend: false, canUnhide: true) == [.unhide])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .hidden, isMine: false), translationAvailable: true, canReport: true, canHide: true,
                                   canBlock: true, canUnsend: false, canUnhide: false).isEmpty, "운영자 가림 · 그룹원은 줄이 없다")
    }

    // MARK: 쓰기 · 다시 읽기(스토어 ↔ 서버)

    @Test("부트: team_chat_hide 참이면 문이 열리고 · 거짓 · 칸 없음이면 닫힘 · 로그아웃(reset)은 닫음")
    func bootOpensDoor() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate { $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine) }
        sync.apply(Self.boot(hide: "true"))
        #expect(groups.chatHideOpen && groups.hideMenuOpen)
        sync.apply(Self.boot(hide: "false"))
        #expect(!groups.chatHideOpen)
        sync.apply(Self.boot(hide: nil))
        #expect(!groups.chatHideOpen)
        sync.apply(Self.boot(hide: "true"))
        groups.reset()
        #expect(!groups.chatHideOpen && !groups.hideMenuOpen)
    }

    @Test("가리기: team_chat_hide(p_team_id · p_message_id · p_hidden true) → 그 자리가 곧바로 '그룹장이 가린 글' · '글을 가렸어요' · [다시 보이기]가 선다")
    func hideTurnsIntoPlaceholder() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        let target = try #require(groups.roomMessages["g-w"]?.last)
        #expect(groups.canHide("g-w", target) && !groups.canUnhide("g-w", target))

        harness.rpc.mutate { $0["team_chat_hide"] = .json(#"{"status":"ok","message_id":9,"hidden":true,"changed":true,"hidden_kind":"leader"}"#) }
        #expect(await groups.setMessageHidden("g-w", messageID: 9, hidden: true))
        let sent = try #require(Self.requests(harness, "team_chat_hide").last)
        #expect(sent.jsonBody["p_team_id"] as? String == "g-w")
        #expect((sent.jsonBody["p_message_id"] as? NSNumber)?.int64Value == 9)
        #expect(sent.jsonBody["p_hidden"] as? Bool == true)
        let hidden = try #require(groups.roomMessages["g-w"]?.last)
        #expect(hidden.kind == .hiddenByLeader, "가린 뒤에도 본문을 그렸다")
        #expect(groups.roomMessages["g-w"]?.first?.kind == .text("안녕"), "다른 글까지 바꿨다")
        #expect(groups.toast == "글을 가렸어요")
        #expect(groups.canUnhide("g-w", hidden) && !groups.canHide("g-w", hidden))
        #expect(groups.hidingMessageIDs.isEmpty)
    }

    @Test("다시 보이기: p_hidden false → 그 글만 team_chat_items(p_ids [9])로 다시 받아 본문을 되살린다 · '글을 다시 보이게 했어요'")
    func unhideReloadsItem() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate { $0["team_chat_hide"] = .json(#"{"status":"ok","message_id":9,"hidden":true,"changed":true,"hidden_kind":"leader"}"#) }
        #expect(await groups.setMessageHidden("g-w", messageID: 9, hidden: true))

        harness.rpc.mutate {
            $0["team_chat_hide"] = .json(#"{"status":"ok","message_id":9,"hidden":false,"changed":true,"hidden_kind":null}"#)
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":9,"from":{"user_id":"u-minjun","display_name":"민준"},"body":"도배","created_at":"2026-09-17T05:00:00Z"}]}
            """)
        }
        #expect(await groups.setMessageHidden("g-w", messageID: 9, hidden: false))
        #expect(Self.requests(harness, "team_chat_hide").last?.jsonBody["p_hidden"] as? Bool == false)
        let items = try #require(Self.requests(harness, "team_chat_items").last)
        #expect((items.jsonBody["p_ids"] as? [NSNumber])?.map(\.int64Value) == [9], "다시 보이게 한 글 하나만 물어야 한다")
        #expect(groups.roomMessages["g-w"]?.last?.kind == .text("도배"), "다시 보이게 했는데 자리표가 남았다")
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 9])
        #expect(groups.toast == "글을 다시 보이게 했어요")
    }

    @Test("거절: forbidden · admin_decided 는 한 줄만(글 그대로) · admin_hidden 은 자리표를 운영자 가림으로(메뉴 사라짐) · 함수 없음(404)이면 메뉴를 닫는다")
    func refusals() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)

        harness.rpc.mutate { $0["team_chat_hide"] = .json(#"{"status":"forbidden"}"#) }
        #expect(!(await groups.setMessageHidden("g-w", messageID: 9, hidden: true)))
        #expect(groups.toast == "이 글은 가릴 수 없어요" && groups.roomMessages["g-w"]?.last?.kind == .text("도배"))

        harness.rpc.mutate { $0["team_chat_hide"] = .json(#"{"status":"admin_decided"}"#) }
        #expect(!(await groups.setMessageHidden("g-w", messageID: 9, hidden: true)))
        #expect(groups.toast == "운영자가 확인한 글이라 가릴 수 없어요" && groups.roomMessages["g-w"]?.last?.kind == .text("도배"))

        // 그룹장이 가렸다고 알던 글을 운영자가 다시 가렸다 — 풀기는 admin_hidden, 자리표는 운영자 가림으로.
        groups.roomMessages["g-w"]?[1].kind = .hiddenByLeader
        harness.rpc.mutate { $0["team_chat_hide"] = .json(#"{"status":"admin_hidden"}"#) }
        #expect(!(await groups.setMessageHidden("g-w", messageID: 9, hidden: false)))
        #expect(groups.toast == "운영자가 가린 글이라 다시 보이게 할 수 없어요")
        let now = try #require(groups.roomMessages["g-w"]?.last)
        #expect(now.kind == .hiddenByOperator && !groups.canUnhide("g-w", now))

        let first = try #require(groups.roomMessages["g-w"]?.first)
        #expect(groups.canHide("g-w", first), "기준선: 404 전에는 메뉴가 선다")
        harness.rpc.mutate { $0["team_chat_hide"] = nil }   // 없는 함수 → 404 PGRST202
        #expect(!(await groups.setMessageHidden("g-w", messageID: 8, hidden: true)))
        #expect(groups.chatHideClosed && !groups.hideMenuOpen && !groups.canHide("g-w", first), "함수가 없는데 메뉴를 그대로 두었다")
        #expect(groups.toast == "지금은 글을 가릴 수 없어요")
        #expect(groups.roomMessages["g-w"]?.first?.kind == .text("안녕"))
    }

    @Test("받아 둔 글 다시 읽기: 서버 글만 · 겹침 없이 · 가장 새 100개 · 돌려주지 않은 id 는 빼고 · 보내는 중인 내 글은 그대로")
    func reloadLoadedItems() async throws {
        #expect(GroupsStore.itemIDs([3, -1, 9, 3, 0, 7]) == [9, 7, 3])
        #expect(GroupsStore.itemIDs((1...150).map { Int64($0) }) == (51...150).reversed().map { Int64($0) }, "가장 새 100개가 아니다")

        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate { $0["team_chat_send"] = .json(#"{"status":"flood"}"#) }
        _ = await groups.send("g-w", text: "보내는 중", now: Date())
        #expect(groups.roomMessages["g-w"]?.last?.id ?? 0 < 0)

        harness.rpc.mutate {
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":9,"from":{"user_id":"u-minjun","display_name":"민준"},"hidden":true,"hidden_kind":"leader"}]}
            """)
        }
        await groups.reloadLoadedItems("g-w")
        let asked = try #require(Self.requests(harness, "team_chat_items").last)
        #expect((asked.jsonBody["p_ids"] as? [NSNumber])?.map(\.int64Value) == [9, 8], "보내는 중인 글(음수)을 물었거나 차례가 틀렸다")
        let list = try #require(groups.roomMessages["g-w"])
        #expect(list.map(\.id).filter { $0 > 0 } == [9], "돌려주지 않은 글 8 을 남겼다")
        #expect(list.first?.kind == .hiddenByLeader)
        #expect(list.last?.sendFailed == true, "보내지 못한 내 글을 지웠다")

        // 실패면 그대로 둔다.
        harness.rpc.mutate { $0["team_chat_items"] = .json(#"{"status":"not_member"}"#) }
        await groups.reloadLoadedItems("g-w")
        #expect(groups.roomMessages["g-w"]?.map(\.id) == list.map(\.id))
    }

    @Test("실시간 team_chat_update: 창 하나에 몰린 신호 셋 → 안 읽은 수 한 번 + 보고 있는 방 team_chat_items 한 번 · 방이 안 떠 있으면 글은 안 읽는다")
    func updateSignalCoalesces() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (sync, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate {
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":9,"from":{"user_id":"u-minjun"},"hidden":true,"hidden_kind":"leader"},
                                    {"message_id":8,"from":{"user_id":"u-dana"},"body":"안녕"}]}
            """)
        }
        sync.chatUpdateDelay = .milliseconds(300)
        let token = UUID()
        harness.model.router.groupChatDidAppear("g-w", token: token)
        let unreadBefore = Self.requests(harness, "team_chat_unread").count
        // 창(300ms) 안에 20ms 간격으로 셋 — 창이 신호마다 새로 열리면 읽기가 신호 수만큼 나간다(한꺼번에 오면 `coalesce` 만으로도 하나라 못 가른다).
        sync.handle(.teamChatUpdate)
        try await Task.sleep(for: .milliseconds(20))
        sync.handle(.teamChatUpdate)
        try await Task.sleep(for: .milliseconds(20))
        sync.handle(.teamChatUpdate)
        #expect(await baseWaitUntil { groups.roomMessages["g-w"]?.last?.kind == .hiddenByLeader }, "다른 기기에서 가린 글이 자리표가 되지 않았다")
        await baseYield(turns: 30)
        #expect(Self.requests(harness, "team_chat_items").count == 1, "몰린 신호마다 다시 읽었다")
        #expect(Self.requests(harness, "team_chat_unread").count == unreadBefore + 1)
        #expect(Self.requests(harness, "team_chat_page").count == 1, "첫 쪽을 다시 읽었다(받아 둔 글만 읽어야 한다)")

        harness.model.router.groupChatDidDisappear(token: token)
        sync.chatUpdateDelay = .milliseconds(1)
        sync.handle(.teamChatUpdate)
        #expect(await baseWaitUntil { Self.requests(harness, "team_chat_unread").count == unreadBefore + 2 })
        await baseYield(turns: 30)
        #expect(Self.requests(harness, "team_chat_items").count == 1, "방이 안 떠 있는데 글을 읽었다")
    }

    @Test("러너: team_chat_update 는 메시지 조회(drain)로 떨어지지 않는다 · 다른 브로드캐스트는 예전처럼 drain(기준선) · 러너가 그룹 동기화로 넘긴다")
    func runnerReroutesDrain() async throws {
        let h = await BaseRealtimeRunnerTests().makeHarness()
        defer { h.tearDown() }
        var activity = 0
        let registration = h.runner.onMessageActivity { activity += 1 }
        defer { registration.cancel() }
        let access = try #require(h.session.session?.accessToken)
        h.runner.apply(.signedIn(accessToken: access))
        h.runner.apply(.transport(.joined))
        #expect(h.runner.state.isSubscribed)
        h.runner.flushCoalescedSignals()
        let base = activity
        let logged = h.runner.effectLog.count

        h.runner.apply(.transport(.broadcast(event: RealtimeLinkConstants.teamChatUpdateBroadcastEvent)))
        h.runner.flushCoalescedSignals()
        #expect(activity == base, "가림 · 반응 신호가 메시지 조회를 깨웠다")
        #expect(!h.runner.effectLog.dropFirst(logged).contains(.drain))

        h.runner.apply(.transport(.broadcast(event: "ring")))
        h.runner.flushCoalescedSignals()
        #expect(activity == base + 1, "기준선: 다른 신호는 drain 이다")
        #expect(MobileRealtimeRunner.isTeamChatUpdate(.transport(.broadcast(event: "team_chat_update"))))
        #expect(!MobileRealtimeRunner.isTeamChatUpdate(.transport(.broadcast(event: "team_chat"))))

        let runner = try IntegrationContractTests.code("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift").filter { !$0.isWhitespace }
        #expect(runner.contains("ifchatUpdate{groupsSync?.handle(.teamChatUpdate)}"), "러너가 신호를 그룹 동기화로 넘기지 않는다")
    }

    @Test("화면 계약: 말풍선이 스토어 판정으로 [가리기] · [다시 보이기]를 받고 · 확인 창이 setMessageHidden 을 부른다 · 글 칸 편집 메뉴 · 보이스오버에도 있다")
    func viewWiring() throws {
        let room = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(room.contains("groups.canHide(groupID,message)?{hideTarget=GroupChatHideTarget(messageID:message.id,hiding:true)}:nil"))
        #expect(room.contains("groups.canUnhide(groupID,message)?{hideTarget=GroupChatHideTarget(messageID:message.id,hiding:false)}:nil"))
        #expect(room.contains("onHide:hideAction(message),onUnhide:unhideAction(message)"))
        #expect(room.contains("awaitgroups.setMessageHidden(groupID,messageID:target.messageID,hidden:target.hiding)"))
        // 〔1.0.27 · A06〕 [가리기] · [다시 보이기]는 덮개 카드 줄 · 보이스오버 동작(같은 `menuRows`).
        #expect(room.contains("canHide:onHide!=nil") && room.contains("canUnhide:onUnhide!=nil"), "덮개 카드에 [가리기] · [다시 보이기]를 넘기지 않는다")
        #expect(room.contains("case.hide:returnonHide??{}") && room.contains("case.unhide:returnonUnhide??{}"))
        #expect(room.contains("hiddenPlaceholder(GroupsText.hiddenByLeader).chatPressGesture(open)"))
    }
}
