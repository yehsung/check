import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 M4(맥 화면 2) — 대화방 · 순위 그룹/전체 · 확성기 그룹 고르기 · 가입(소셜 · 그룹 이메일) · 첫 로그인 한 번 묻기.
//  · 문: 켜는 날 전(legacy · 부트 없음 · groups_ui 거짓)에는 새 입구가 하나도 없고 새 요청도 0건이다(지금 바이트).
//  · group: 요청 본문의 새 키(p_team_id · p_scope · p_client_message_id · terms_version · age_14 · p_on)와 문구 · 상태.
// 스텁은 GroupStoreTests 의 `GroupStoreStubProtocol`, 픽스처는 GroupScreensTests 의 `GroupScreensFixture` 를 같이 쓴다.

private typealias F = GroupScreensFixture
private typealias Reply = GroupStoreStubProtocol.Reply

@MainActor private func store2(_ host: String, bootstrap: AppBootstrap? = F.bootstrap(teamChat: true), function: String = #function,
                                handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}
@MainActor private func stop(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

enum GroupScreens2Fixture {
    static func boot(mode: String = "group", groupsUI: Bool = true, teamChat: Bool = true, me: String = "{}",
                     release: String = "null") -> AppBootstrap {
        F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"release":\#(release),"features":{"groups_ui":\#(groupsUI),"person_work":true,"team_chat":\#(teamChat)},"me":\#(me),"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func person(_ id: String, _ name: String) -> String {
        #"{"user_id":"\#(id)","display_name":"\#(name)","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"#
    }

    static func message(_ id: Int, from: String?, name: String = "", body: String?, at: String = "2026-11-26T03:00:00+00:00",
                        deleted: Bool = false, hidden: Bool = false, photo: Bool = false) -> String {
        let fromJSON = from.map { person($0, name) } ?? "null"
        let bodyJSON = body.map { "\"\($0)\"" } ?? "null"
        // 사진은 서버 모양(<그룹>/<보낸 사람>/<uuid>.jpg) — 맥이 그 방 경로만 그린다(GroupChatPhotoTests).
        let photoJSON = photo
            ? #"{"path":"\#(F.teamA)/\#(from ?? F.haneul)/3b000000-0000-4000-8000-\#(String(format: "%012d", id)).jpg","width":800,"height":600}"#
            : "null"
        return #"{"message_id":\#(id),"from":\#(fromJSON),"from_deleted":\#(deleted),"body":\#(bodyJSON),"photo":\#(photoJSON),"created_at":"\#(at)","hidden":\#(hidden)}"#
    }

    /// 아잉 스터디 방 — 남의 글 · 내 글 · 이어 쓴 글 · 탈퇴한 사람 · 가린 글 · 사진(서버는 최신 먼저로 줄 수 있다 — 순서를 섞어 둔다).
    static let roomItems: [String] = [
        message(105, from: F.me, name: "예성", body: "저도 지금 시작해요!", at: "2026-11-26T03:06:00+00:00"),
        message(101, from: F.minji, name: "민지", body: "오늘 다들 몇 시에 시작해요?", at: "2026-11-26T03:00:00+00:00"),
        message(102, from: F.minji, name: "민지", body: "저는 10시부터 하려고요", at: "2026-11-26T03:01:00+00:00"),
        message(103, from: nil, body: "먼저 갑니다", at: "2026-11-26T03:02:00+00:00", deleted: true),
        message(104, from: F.junho, name: "준호", body: nil, at: "2026-11-26T03:04:00+00:00", hidden: true),
        message(106, from: F.haneul, name: "하늘", body: "회의실 사진이에요", at: "2026-11-26T03:07:00+00:00", photo: true),
    ]

    static func page(_ items: [String], next: String = "null") -> String {
        #"{"status":"ok","items":[\#(items.joined(separator: ","))],"next":\#(next)}"#
    }

    static let sessionJSON = #"{"access_token":"new-access","refresh_token":"new-refresh","user":{"id":"00000000-0000-0000-0000-0000000000aa"}}"#

    static func rank(tokenGlobal: Bool, miniGlobal: Bool = false) -> String {
        #"{"token":{"group":true,"global":\#(tokenGlobal)},"minigame":{"group":true,"global":\#(miniGlobal)},"duel":{"group":true,"global":false}}"#
    }

    static let tokenRowJSON = #"[{"user_id":"00000000-0000-0000-0000-0000000000b1","display_name":"민지","avatar_url":null,"claude_input":1,"claude_output":2,"claude_cache_read":3,"claude_cache_creation":4,"codex_input":5,"codex_output":6,"total":21,"today_total":0,"today_date":"2026-11-26","codex_cache_read":0,"codex_account_month":null,"codex_effective":11,"center":null}]"#
}

private typealias G2 = GroupScreens2Fixture

@MainActor
private final class StubSocialPresenter: SocialAuthPresenting {
    var opened: [URL] = []
    var ephemeral: [Bool] = []
    var reply: Result<URL, Error>

    init(reply: Result<URL, Error>) { self.reply = reply }

    func authenticate(url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL {
        opened.append(url)
        self.ephemeral.append(ephemeral)
        #expect(callbackScheme == "aingcheck")
        return try reply.get()
    }

    func cancel() {}
}

@Suite(.serialized)
@MainActor
struct GroupScreens2Tests {
    // MARK: - 문(켜는 날 전)

    @Test("legacy · 부트 없음 · groups_ui 거짓 — 대화방 · 범위 단추 · 확성기 그룹 · 한 번 묻기 · 소셜 가입이 모두 닫혀 있다(요청 0건)")
    func everythingClosedBeforeSwitchDay() async {
        for (label, bootstrap) in [("none", nil), ("legacy", G2.boot(mode: "legacy", groupsUI: false, teamChat: false,
                                                                        me: #"{"age_confirmed":false,"token_consent_needed":true}"#)),
                                   ("ui-off", G2.boot(groupsUI: false))] as [(String, AppBootstrap?)] {
            let host = "group2-gate-\(label)"
            let store = store2(host, bootstrap: bootstrap)
            defer { stop(store) }
            store.currentTeamID = F.teamA
            #expect(!store.showsGroupChat, "\(label)")
            store.openGroupChat()
            #expect(!store.isGroupPanelVisible, "\(label): 대화방이 열렸다")
            #expect(!store.showsRankScopePicker && store.rankArguments.scope == nil && store.rankArguments.teamID == nil, "\(label)")
            #expect(!store.megaphoneUsesGroups && store.megaphoneExplainerText == MegaphoneText.explainer, "\(label)")
            store.syncMegaphoneTeamForMode()
            #expect(store.megaphone.selectedTeamID == nil && store.megaphoneFeed.selectedTeamID == nil, "\(label): legacy 확성기에 그룹이 실렸다")
            #expect(store.pendingAccountQuestion == nil, "\(label): legacy 에 한 번 묻기가 섰다")
            #expect(!store.showsTokenCollectionSwitch, "\(label)")
            await store.refreshGroupChatUnreadIfDue(force: true)
            await store.loadRankVisibilityIfNeeded(force: true)
            // 이름으로 거르지 않는다(검토 ui#5) — 지금 판은 이 입구들에서 아무것도 내지 않으므로 기록 전체가 비어야 한다.
            #expect(GroupStoreStubProtocol.calls(host: host).isEmpty,
                    "\(label): 문이 닫혔는데 요청을 냈다: \(GroupStoreStubProtocol.calls(host: host).map { "\($0.method) \($0.path) \($0.body)" })")
        }
        // legacy 의 토큰 '모을까요'는 묻지도 막지도 않는다(지금처럼 올린다).
        let legacy = store2("group2-gate-consent", bootstrap: G2.boot(mode: "legacy", groupsUI: false, me: #"{"token_consent_needed":true}"#))
        defer { stop(legacy) }
        #expect(!legacy.tokenConsentPending, "legacy 에서 토큰 올리기를 막았다")
    }

    // MARK: - 대화방

    @Test("대화방 — 열면 첫 쪽(p_team_id) · 오래된 것 먼저 · 읽음 커서는 마지막 글까지 한 번 · 안 읽은 수 0")
    func chatOpensLoadsAndMarksRead() async throws {
        let host = "group2-chat-open"
        let store = store2(host) { call, _ in
            switch call.rpc {
            case "team_chat_page": return Reply(body: G2.page(G2.roomItems, next: "99"))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        store.groupChat.unread[F.teamA] = 4
        #expect(store.showsGroupChat && store.selectedGroupChatUnread == 4)
        store.openGroupChat()
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .chat)
        // 여는 문이 띄운 첫 쪽 읽기(+ 읽음 커서)가 끝날 때까지 기다린다(시험이 또 읽으면 두 읽기가 겹친다).
        for _ in 0..<200 where !(store.groupChat.loaded
            && GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "team_chat_mark_read" }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        await store.loadGroupChat()   // 다시 읽어도 같은 자리는 두 번 알리지 않는다
        #expect(store.groupChat.messages.map(\.messageId) == [101, 102, 103, 104, 105, 106])
        #expect(store.groupChat.olderCursor == .number(99))
        #expect(store.groupChat.unread[F.teamA] == 0 && store.selectedGroupChatUnread == 0)
        let pages = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_page" }
        #expect(pages.first?.json["p_team_id"] as? String == F.teamA)
        #expect(pages.first?.json["p_limit"] as? Int == GroupChatRules.pageSize)
        let marks = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_mark_read" }
        #expect(marks.count == 1, "같은 자리를 두 번 알렸다: \(marks.count)")
        #expect(marks.first?.json["p_up_to"] as? Int == 106)
        // 보낸 사람 이름 · 내 글 판정(탈퇴 = '탈퇴한 사용자').
        let deleted = try #require(store.groupChat.messages.first { $0.messageId == 103 })
        #expect(store.groupChatSenderName(deleted) == GroupChatCopy.deletedSender)
        let mine = try #require(store.groupChat.messages.first { $0.messageId == 105 })
        #expect(store.isMyGroupChatMessage(mine))
        // 닫으면 방이 비고, 다른 패널 문을 열어도 같다(그룹 화면 깃발 하나).
        store.closeGroupPanel()
        #expect(store.groupChat.teamID == nil && store.groupChat.messages.isEmpty)
    }

    @Test("대화방 보내기 — 200자 · 거절 문구(쉬운 한국어) · 같은 글 재시도는 같은 글 id · 성공하면 칸 비우고 다시 읽기")
    func chatSendRules() async {
        let host = "group2-chat-send"
        let store = store2(host) { call, index in
            switch call.rpc {
            case "team_chat_send":
                return index == 0 ? Reply(body: #"{"status":"flood"}"#) : Reply(body: #"{"status":"ok","message_id":107}"#)
            case "team_chat_page": return Reply(body: G2.page([G2.message(107, from: F.me, name: "예성", body: "안녕하세요")]))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.groupChat.teamID = F.teamA   // 방이 열려 있다(보낸 뒤 첫 쪽을 다시 읽는 것은 열린 방만)
        store.groupChat.draft = String(repeating: "가", count: 201)
        #expect(!store.canSendGroupChat, "200자를 넘는 글을 보낼 수 있다")
        store.groupChat.draft = "  안녕하세요  "
        #expect(store.canSendGroupChat)
        #expect(await store.sendGroupChatDraft() == false)
        #expect(store.groupChat.notice == "너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요")
        #expect(store.groupChat.draft == "  안녕하세요  ", "거절됐는데 쓴 글을 지웠다")
        #expect(await store.sendGroupChatDraft() == true)
        #expect(store.groupChat.draft.isEmpty)
        let sends = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_send" }
        #expect(sends.count == 2)
        #expect(sends.allSatisfy { $0.json["p_body"] as? String == "안녕하세요" && $0.json["p_team_id"] as? String == F.teamA })
        // 서버가 답을 준 거절(flood) 뒤에는 새 글 id(같은 id 로 또 보내면 서버가 '이미 받음'으로 접는다 — 답을 받았으니 새 시도다).
        let ids = sends.compactMap { $0.json["p_client_message_id"] as? String }
        #expect(ids.count == 2 && Set(ids).count == 2)
        #expect(store.groupChat.messages.map(\.messageId) == [107])
        // 상태값 문구는 영어 낱말이 없다.
        for status in [RPCStatus.notMember, .tooLong, .notText, .forbiddenWord, .flood, .blackout, .suspended, .notEnabled, "weird"] {
            let text = GroupChatRules.sendMessage(status)
            #expect(text.range(of: "[A-Za-z]", options: .regularExpression) == nil, "\(status.rawValue): \(text)")
        }
    }

    @Test("대화방 — 통신 실패 뒤 같은 글을 다시 보내면 같은 글 id(두 번 올라가지 않게)")
    func chatRetryKeepsClientID() async {
        let host = "group2-chat-retry"
        let store = store2(host) { call, index in
            switch call.rpc {
            case "team_chat_send": return index == 0 ? Reply(status: 503, body: #"{"message":"busy"}"#) : Reply(body: #"{"status":"ok","message_id":9}"#)
            case "team_chat_page": return Reply(body: G2.page([]))
            default: return nil
            }
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.groupChat.draft = "회의 몇 시죠?"
        _ = await store.sendGroupChatDraft()
        _ = await store.sendGroupChatDraft()
        let ids = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_send" }
            .compactMap { $0.json["p_client_message_id"] as? String }
        #expect(ids.count == 2 && ids[0] == ids[1], "재시도가 새 글 id 를 만들었다: \(ids)")
    }

    @Test("대화방 실시간 신호 — 알림을 끈 방이면 닫힌 팝오버는 요청 0(열 때 한 번) · 열려 있으면 연달아 온 신호를 한 번으로 묶는다(검토 ui#7)")
    func chatSignalsAreCoalesced() async {
        let host = "group2-chat-signal"
        let store = store2(host) { call, _ in
            call.rpc == "team_chat_unread"
                ? Reply(body: #"{"status":"ok","items":[{"team_id":"\#(F.teamA)","unread":2,"last":null}]}"#)
                : nil
        }
        defer { stop(store) }
        // 그룹 알림을 다 끈 방(NT-02 — 알릴 방이 있으면 닫힌 팝오버도 새 글 말풍선을 위해 묶어서 한 번 읽는다: GroupChatBubbleTests).
        // 0.4.5 부터 대화방 알림만 끈 방(chat_muted)은 나를 부른 글을 알리려고 닫힌 팝오버에서도 읽는다(멘션 — GroupChatBubbleTests
        // `mutedRoomsStayQuiet` · `mentionBubbleIgnoresRoomMute`). 요청 0 은 그룹 알림 전부 끔에서 잰다.
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")
            .replacingOccurrences(of: #""notify_muted":false"#, with: #""notify_muted":true"#)]))
        store.groupChat.signalCoalesceSeconds = 0.05
        func unreadCalls() -> Int { GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_unread" }.count }

        // 닫힌 팝오버 — 글이 다섯 번 와도 0건.
        store.isMenuPresented = false
        for _ in 0..<5 { store.handleTeamChatSignal() }
        try? await Task.sleep(for: .milliseconds(150))
        #expect(unreadCalls() == 0, "팝오버가 닫혔는데 신호마다 물었다")
        #expect(store.groupChat.unreadDirty)

        // 열면 한 번(60초 하한을 기다리지 않는다 — 닫힌 동안 온 글이 있다).
        store.isMenuPresented = true
        store.groupChat.unreadFetchedAt = Date()   // 방금 읽은 적이 있어도
        await store.refreshGroupChatUnreadIfDue()
        #expect(unreadCalls() == 1, "닫힌 동안 온 글을 열 때 안 읽었다")
        #expect(!store.groupChat.unreadDirty)
        #expect(store.groupChatUnread(for: F.teamA) == 2)

        // 열린 팝오버 — 연달아 온 신호 다섯은 한 번으로.
        for _ in 0..<5 { store.handleTeamChatSignal() }
        try? await Task.sleep(for: .milliseconds(250))
        #expect(unreadCalls() == 2, "연달아 온 신호를 묶지 않았다: \(unreadCalls())")
    }

    @Test("대화방 — 서버가 not_enabled · 함수 없음이면 이 실행 동안 입구를 숨긴다 · 안 읽은 수는 대화방 문이 열렸을 때만")
    func chatUnavailableHidesEntry() async {
        let host = "group2-chat-off"
        let store = store2(host) { call, _ in
            call.rpc == "team_chat_unread" ? Reply(body: #"{"status":"not_enabled"}"#) : nil
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        #expect(store.showsGroupChat)
        await store.refreshGroupChatUnreadIfDue(force: true)
        #expect(!store.showsGroupChat, "not_enabled 를 듣고도 입구가 남았다")

        let unreadHost = "group2-chat-unread"
        let other = store2(unreadHost) { call, _ in
            call.rpc == "team_chat_unread"
                ? Reply(body: #"{"status":"ok","items":[{"team_id":"\#(F.teamA)","unread":3,"last":{"message_id":9,"from_display_name":"민지","preview":"안녕","created_at":"2026-11-26T03:00:00+00:00"}},{"team_id":"\#(F.teamB)","unread":0,"last":null}]}"#)
                : nil
        }
        defer { stop(other) }
        groupScreenSeed(other, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마", role: "member")]))
        other.isMenuPresented = false
        await other.refreshGroupChatUnreadIfDue()
        #expect(GroupStoreStubProtocol.rpcs(host: unreadHost).filter { $0 == "team_chat_unread" }.isEmpty, "팝오버가 닫혔는데 물었다")
        other.isMenuPresented = true
        await other.refreshGroupChatUnreadIfDue()
        await other.refreshGroupChatUnreadIfDue()
        #expect(GroupStoreStubProtocol.rpcs(host: unreadHost).filter { $0 == "team_chat_unread" }.count == 1, "60초 하한이 없다")
        #expect(other.groupChatUnread(for: F.teamA) == 3 && other.selectedGroupChatUnread == 3)
        #expect(other.groupChat.last[F.teamA]?.preview == "안녕")
        // 대화방 문(features.team_chat)이 닫힌 그룹 모드 — 안 읽은 수도 묻지 않는다.
        let closedHost = "group2-chat-closed"
        let closed = store2(closedHost, bootstrap: G2.boot(teamChat: false))
        defer { stop(closed) }
        groupScreenSeed(closed, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        #expect(!closed.showsGroupChat)
        await closed.refreshGroupChatUnreadIfDue(force: true)
        #expect(GroupStoreStubProtocol.rpcs(host: closedHost).filter { $0.hasPrefix("team_chat") }.isEmpty)
    }

    // MARK: - 순위 그룹/전체

    @Test("순위 — group 모드는 범위를 싣는다(그룹 = 고른 그룹 · 전체 = p_scope 만) · 전체를 안 켰으면 '켜면 보여요' · 개인 그룹 판은 요청 0건")
    func rankScopeArgumentsAndOptIn() async {
        let host = "group2-rank"
        let store = store2(host) { call, _ in
            switch call.rpc {
            case "my_account": return Reply(body: #"{"status":"ok","rank":\#(G2.rank(tokenGlobal: false))}"#)
            case "token_usage_board": return Reply(body: G2.tokenRowJSON)
            case "set_rank_visibility": return Reply(body: #"{"status":"ok","rank":\#(G2.rank(tokenGlobal: true))}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.isTokenBoardVisible = true
        #expect(store.showsRankScopePicker && store.rankArguments.scope == .group && store.rankArguments.teamID == F.teamA)
        await store.performLoadTokenBoard()
        store.selectRankScope(.global)
        #expect(store.tokenBoard.isEmpty, "범위를 바꿨는데 앞 범위 줄이 남았다")
        await store.loadRankVisibilityIfNeeded(force: true)
        await store.performLoadTokenBoard()
        #expect(store.rankScopeNeedsOptIn(.token), "전체 스위치가 꺼졌는데 '켜면 보여요'가 없다")
        #expect(await store.setGlobalRankVisibility(.token, on: true))
        #expect(!store.rankScopeNeedsOptIn(.token) && store.rankGlobalSwitch(.token) == true)
        let boards = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "token_usage_board" }
        #expect(boards.first?.json["p_scope"] as? String == "group" && boards.first?.json["p_team_id"] as? String == F.teamA)
        #expect(boards.contains { $0.json["p_scope"] as? String == "global" && $0.json["p_team_id"] == nil })
        let switches = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "set_rank_visibility" }
        #expect(switches.first?.json["p_board"] as? String == "token" && switches.first?.json["p_scope"] as? String == "global"
                && switches.first?.json["p_on"] as? Bool == true)

        // 개인의 [그룹] 판 — 요청 없이 빈 판 + '그룹에 들면 보여요'.
        let personalHost = "group2-rank-personal"
        let personal = store2(personalHost)
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        personal.isTokenBoardVisible = true
        #expect(personal.rankScopeNeedsGroup)
        await personal.performLoadTokenBoard()
        await personal.performLoadMiniGameBoard()
        #expect(GroupStoreStubProtocol.rpcs(host: personalHost).filter { $0 == "token_usage_board" || $0 == "minigame_board" }.isEmpty)
        #expect(personal.tokenBoardLoaded)
        #expect(RankScopeHeader(store: personal, board: .token).emptyNote == GroupRankCopy.needsGroup)
    }

    @Test("순위 legacy — 토큰 · 미니게임 요청은 지금 바이트(p_scope · p_team_id 없음) · my_account 0건")
    func rankLegacyBytes() async {
        let host = "group2-rank-legacy"
        let store = store2(host, bootstrap: nil) { call, _ in
            switch call.rpc {
            case "token_usage_board": return Reply(body: G2.tokenRowJSON)
            case "minigame_board": return Reply(body: "[]")
            default: return nil
            }
        }
        defer { stop(store) }
        store.currentTeamID = F.teamA
        await store.performLoadTokenBoard()
        await store.performLoadMiniGameBoard()
        let calls = GroupStoreStubProtocol.calls(host: host)
        let token = calls.first { $0.rpc == "token_usage_board" }
        #expect(token.map { Set($0.json.keys) } == ["p_month"])
        let mini = calls.first { $0.rpc == "minigame_board" }
        #expect(mini.map { Set($0.json.keys) } == ["p_game"])
        #expect(!calls.contains { $0.rpc == "my_account" })
    }

    // MARK: - 확성기 그룹 고르기

    @Test("확성기 — 둘 이상이면 칩 · 홈에서 고른 그룹이 처음 값 · 고르면 두 스토어가 같은 그룹 · 개인은 잠금")
    func megaphoneGroupPick() {
        let store = store2("group2-mega")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마 연수생", role: "member")]))
        #expect(store.megaphoneUsesGroups && store.showsMegaphoneGroupPicker)
        store.syncMegaphoneTeamForMode()
        #expect(store.megaphone.selectedTeamID == store.currentTeamID && store.megaphoneFeed.selectedTeamID == store.currentTeamID)
        store.selectMegaphoneGroup(F.teamB)
        #expect(store.megaphone.selectedTeamID == F.teamB && store.megaphoneFeed.selectedTeamID == F.teamB)
        #expect(store.megaphoneGroupBarTitle == "소마 연수생에 보내기")
        #expect(store.megaphoneExplainerText == "소마 연수생 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요")
        store.selectMegaphoneGroup("not-mine")
        #expect(store.megaphone.selectedTeamID == F.teamB, "내 그룹이 아닌 곳을 골랐다")

        let one = store2("group2-mega-one")
        defer { stop(one) }
        groupScreenSeed(one, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        #expect(!one.showsMegaphoneGroupPicker)
        one.syncMegaphoneTeamForMode()
        #expect(one.megaphone.selectedTeamID == F.teamA)

        let personal = store2("group2-mega-personal")
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        #expect(personal.megaphoneBlockedForPersonal && personal.megaphoneExplainerText == GroupMegaphoneCopy.personal)
        // 셋째 판(4-2-1): 보내기 판 첫 줄 '…에 보내기' · '모두에게 보내기'는 뺐다 — 평소엔 받을 사람 한 줄(값을 모르면 코어 정보 줄).
        #expect(MegaphoneComposer.barTitle(personal.megaphone, now: Date()) == personal.megaphone.infoLine(now: Date()),
                "보내기 판 첫 줄이 받을 사람 한 줄이 아니다")
        #expect(MegaphoneComposer.reach(recipients: 46) == "46명의 화면에 떠요")
    }

    @Test("확성기 개인 잠금은 짝이다 — Return(requestSend) · 확인 단계(confirmSend)도 같은 문 · 요청 0건 · 안내 글은 그룹 이름(검토 ui#6)")
    func megaphonePersonalLockIsPaired() async {
        let host = "group2-mega-lock"
        let personal = store2(host)
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        personal.megaphone.setDraft("모두 안녕")
        personal.megaphone.requestSend()   // 단추를 지나지 않는 Return 길
        #expect(!personal.megaphone.isConfirming, "개인이 확인 단계로 갔다")
        #expect(personal.megaphone.notice == GroupMegaphoneCopy.personal)
        #expect(!personal.megaphone.confirmSend(), "확인 단계 문이 열려 있다")
        #expect(personal.megaphonePlaceholderText == GroupMegaphoneCopy.personal)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("send_megaphone"))

        // 그룹이 있으면 막지 않는다 · 안내 글은 그 그룹 이름.
        let member = store2("group2-mega-lock-member")
        defer { stop(member) }
        groupScreenSeed(member, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        member.syncMegaphoneTeamForMode()
        #expect(member.megaphoneSendBlockedReason == nil)
        #expect(member.megaphonePlaceholderText == "아잉 스터디 사람들에게 할 말을 적어 주세요")

        // legacy 는 지금 글자 · 막지 않는다.
        let legacy = store2("group2-mega-lock-legacy", bootstrap: nil)
        defer { stop(legacy) }
        #expect(legacy.megaphonePlaceholderText == MegaphoneText.placeholder)
        #expect(legacy.megaphoneSendBlockedReason == nil)
    }

    // MARK: - 신고 · 그룹 확성기 내리기(검토 ui#4 — SF-06 · GR-09)

    @Test("그룹 이름 · 대화방 글 신고 — 내 그룹 · 내 글엔 입구 없음 · report_target 인자 · 결과 한 줄 · 함수 없으면 입구를 숨긴다")
    func groupReportsUseReportTarget() async {
        let host = "group2-report"
        let store = store2(host) { call, index in
            guard call.rpc == "report_target" else { return nil }
            return index < 2 ? Reply(body: #"{"status":"ok","report_id":"r\#(index)"}"#) : GroupStoreStubProtocol.missing("report_target")
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.groupReport.noticeSeconds = 60
        #expect(store.showsGroupReportEntries)
        #expect(!store.offersGroupNameReport(teamID: F.teamA), "내 그룹 이름에 신고 입구가 섰다")
        #expect(store.offersGroupNameReport(teamID: F.teamB))

        await store.sendGroupReport(.groupName(teamID: F.teamB), reason: .harassment)?.value
        var body = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "team_name" && body["p_reason"] as? String == "harassment")
        #expect(body["p_team_id"] as? String == F.teamB && body["p_target_user"] == nil && body["p_ref"] == nil)
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.sent, isError: false))

        // 대화방 — 남의 글만 · 가린 글 · 내 글은 입구 없음.
        store.groupChat.teamID = F.teamA
        let theirs = F.decode(GroupChatMessage.self, G2.message(9, from: F.minji, name: "민지", body: "안녕"))
        let mine = F.decode(GroupChatMessage.self, G2.message(10, from: F.me, name: "예성", body: "응"))
        let hidden = F.decode(GroupChatMessage.self, G2.message(11, from: F.minji, name: "민지", body: nil, hidden: true))
        #expect(store.offersGroupChatReport(theirs) && !store.offersGroupChatReport(mine) && !store.offersGroupChatReport(hidden))
        let action = GroupChatContent.reportAction(store: store, chat: store.groupChat, message: theirs)
        #expect(action != nil && GroupChatContent.reportAction(store: store, chat: store.groupChat, message: mine) == nil)
        await store.sendGroupReport(.chatMessage(teamID: F.teamA, messageID: 9, senderID: F.minji), reason: .spam)?.value
        body = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "team_chat" && body["p_target_user"] as? String == F.minji)
        #expect(body["p_ref"] as? String == "9" && body["p_team_id"] as? String == F.teamA)

        // 함수 없는 서버 — 아직이라 말하고 이 실행 동안 입구를 숨긴다.
        await store.sendGroupReport(.groupName(teamID: F.teamB), reason: .other)?.value
        #expect(store.groupReport.reportUnavailable && !store.showsGroupReportEntries)
        #expect(!store.offersGroupNameReport(teamID: F.teamB) && !store.offersGroupChatReport(theirs))
        #expect(store.groupReport.notice?.text == GroupReportCopy.unavailable)

        // legacy — 입구 없음 · 요청 0.
        let legacyHost = "group2-report-legacy"
        let legacy = store2(legacyHost, bootstrap: nil)
        defer { stop(legacy) }
        legacy.currentTeamID = F.teamA
        #expect(!legacy.showsGroupReportEntries && !legacy.offersGroupNameReport(teamID: F.teamB))
        #expect(legacy.sendGroupReport(.groupName(teamID: F.teamB), reason: .spam) == nil)
        #expect(GroupStoreStubProtocol.calls(host: legacyHost).isEmpty)
    }

    @Test("그룹 확성기 내리기 — 고른 그룹의 그룹장 · 부그룹장만 · team_megaphone_hide · 그룹원 · legacy 는 입구 없음 · 함수 없으면 숨김")
    func groupMegaphoneHideIsForManagers() async {
        let host = "group2-mega-hide"
        let store = store2(host) { call, index in
            guard call.rpc == "team_megaphone_hide" else { return nil }
            return index == 0 ? Reply(body: #"{"status":"ok"}"#) : GroupStoreStubProtocol.missing("team_megaphone_hide")
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "deputy"), F.row(F.teamB, "소마", role: "member")]))
        store.groupReport.noticeSeconds = 60
        store.syncMegaphoneTeamForMode()
        #expect(store.offersGroupMegaphoneHide, "부그룹장에게 내리기가 없다")
        let item = MegaphoneFeedItem(megaphoneID: "mega-1", senderID: F.minji, senderName: "민지", senderAvatarURL: nil, body: "모두 안녕",
                                     recipients: 3, createdAt: Date(), createdEpochUs: 1, isOwn: false)
        #expect(MegaphoneFeedSafetyRule.actions(for: item, me: F.me, isAdmin: false, canGroupHide: true) == [.report, .block, .groupHide])
        #expect(MegaphoneFeedSafetyRule.actions(for: item, me: F.me, isAdmin: true, canGroupHide: true) == [.report, .block, .groupHide, .adminHide])
        #expect(MegaphoneFeedSafetyRule.actions(for: item, me: F.me, isAdmin: false) == [.report, .block], "기본값이 지금 목록을 바꿨다")

        await store.hideGroupMegaphone(item)?.value
        #expect(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_megaphone_hide" }?.json["p_megaphone_id"] as? String == "mega-1")
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.megaphoneHidden, isError: false))

        // 그룹원인 그룹으로 바꾸면 입구가 없다.
        store.selectMegaphoneGroup(F.teamB)
        #expect(!store.offersGroupMegaphoneHide)
        #expect(store.hideGroupMegaphone(item) == nil)

        // 함수 없는 서버 — 숨긴다.
        store.selectMegaphoneGroup(F.teamA)
        await store.hideGroupMegaphone(item)?.value
        #expect(store.groupReport.megaphoneHideUnavailable && !store.offersGroupMegaphoneHide)

        let legacy = store2("group2-mega-hide-legacy", bootstrap: nil)
        defer { stop(legacy) }
        legacy.currentTeamID = F.teamA
        #expect(!legacy.offersGroupMegaphoneHide)
    }

    @Test("로그인 전 판 정보는 이 화면이 묻지 않는다 — 비추기만(adoptPreLoginRelease) · 요청 0건(검토 ui#2)")
    func preLoginReleaseIsAdoptedNotFetched() async {
        let host = "group2-prelogin-adopt"
        let store = store2(host, bootstrap: nil)
        defer { stop(store) }
        store.session = nil
        #expect(!store.loginUsesGroupSignup && !store.loginUsesSocialOnly)
        store.adoptPreLoginRelease(F.decode(ClientRelease.self, #"{"status":"ok","mode":"group","features":{"social_login":false}}"#))
        #expect(store.loginUsesGroupSignup)
        store.adoptPreLoginRelease(nil)
        #expect(!store.loginUsesGroupSignup, "nil(옛 서버 · 못 받음)이면 지금 가입 화면")
        try? await Task.sleep(for: .milliseconds(30))
        #expect(GroupStoreStubProtocol.calls(host: host).isEmpty, "로그인 화면 쪽에서 요청을 냈다: \(GroupStoreStubProtocol.rpcs(host: host))")
    }

    @Test("한 번 묻기 카드와 토큰 올리기 막기는 같은 술어 — mode=group 인데 groups_ui 가 빠지면 둘 다 꺼진다(검토 ui#11)")
    func tokenConsentGateMatchesQuestionCard() {
        let off = store2("group2-consent-ui-off", bootstrap: G2.boot(groupsUI: false, me: #"{"token_consent_needed":true}"#))
        defer { stop(off) }
        #expect(off.isGroupMode && !off.showsGroupScreens)
        #expect(off.pendingAccountQuestion == nil)
        #expect(!off.tokenConsentPending, "묻지도 않고 토큰 올리기를 막았다")

        let on = store2("group2-consent-ui-on", bootstrap: G2.boot(me: #"{"token_consent_needed":true}"#))
        defer { stop(on) }
        groupScreenSeed(on, mine: F.mineJSON([]))
        #expect(on.pendingAccountQuestion == .tokenConsent)
        #expect(on.tokenConsentPending)
    }

    @Test("그룹을 바꾸면 목표 편집을 내린다 — 앞 그룹 스테퍼 값으로 새 그룹 목표를 덮지 않게(검토 ui#9)")
    func switchingGroupClosesGoalEditor() async {
        let store = store2("group2-goal-switch")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", goal: 40),
                                                F.row(F.teamB, "소마 연수생", role: "owner", goal: 60)]))
        store.isEditingWeeklyGoal = true
        #expect(await store.selectGroup(F.teamB))
        #expect(!store.isEditingWeeklyGoal, "그룹을 바꿨는데 목표 편집이 열려 있다")
        // 같은 그룹을 다시 고르면 건드리지 않는다.
        store.isEditingWeeklyGoal = true
        #expect(await store.selectGroup(F.teamB))
        #expect(store.isEditingWeeklyGoal)
    }

    @Test("개인(그룹 없음)의 회고에는 목표가 없다 — 팀 칸 기본 60시간이 새지 않는다 · 그룹 · legacy 는 팀 목표(검토 ui#10)")
    func personalRetroHasNoGoal() {
        let personal = store2("group2-retro-personal")
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        #expect(personal.showsPersonalHome)
        #expect(personal.insightsGoalSeconds == 0)
        let retro = WeeklyRetro.build(parsed: [], now: Date(), goalSeconds: personal.insightsGoalSeconds)
        #expect(retro.map { !$0.metGoal } ?? true)

        let member = store2("group2-retro-member")
        defer { stop(member) }
        groupScreenSeed(member, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member", goal: 40)]))
        #expect(member.insightsGoalSeconds == 40 * 3600)

        let legacy = store2("group2-retro-legacy", bootstrap: nil)
        defer { stop(legacy) }
        legacy.currentTeamID = nil
        #expect(legacy.insightsGoalSeconds == legacy.teamGoalSeconds, "legacy 는 지금 값 그대로")
    }

    @Test("리그 '내 그룹' 칩 — 그룹 화면 문이 열리면 내가 든 그룹 줄마다(줄의 is_mine ∪ 내 목록) · legacy 는 빈 집합 · 설정 글자(검토 ui#8)")
    func leagueMineChipsFollowGroupWording() {
        let store = store2("group2-league-mine")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마 연수생", role: "member")]))
        store.groupState.leagueMineIDs = ["c0000000-0000-0000-0000-00000000000c"]
        #expect(store.leagueMyGroupIDs == [F.teamA, F.teamB, "c0000000-0000-0000-0000-00000000000c"])
        #expect(store.leagueMyGroupIDs.allSatisfy(store.isMyLeagueRow))

        let legacy = store2("group2-league-mine-legacy", bootstrap: nil)
        defer { stop(legacy) }
        legacy.currentTeamID = F.teamA
        #expect(legacy.leagueMyGroupIDs.isEmpty)
        #expect(DisplayNameSettingsCopy.caption(groupWording: false) == "팀 목록과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요.")
        #expect(!DisplayNameSettingsCopy.caption(groupWording: true).contains("팀"))
    }

    // MARK: - 가입 화면

    @Test("가입 화면 문 — 소셜(features.social_login) · 그룹 이메일(mode group) · 그 밖은 지금 화면")
    func loginGates() {
        let store = store2("group2-login-gates", bootstrap: nil)
        defer { stop(store) }
        store.session = nil
        #expect(!store.loginUsesSocialOnly && !store.loginUsesGroupSignup, "판을 모르는데 지금 가입 화면이 아니다")
        store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, #"{"status":"ok","mode":"legacy","features":{"social_login":false}}"#)
        #expect(!store.loginUsesSocialOnly && !store.loginUsesGroupSignup)
        store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, #"{"status":"ok","mode":"group","features":{"social_login":false}}"#)
        #expect(!store.loginUsesSocialOnly && store.loginUsesGroupSignup)
        store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, #"{"status":"ok","mode":"group","features":{"social_login":true}}"#)
        #expect(store.loginUsesSocialOnly && !store.loginUsesGroupSignup)
        #expect(!store.canStartSocial(signUp: true) && store.canStartSocial(signUp: false), "가입은 두 칸을 봐야 한다")
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        #expect(store.canStartSocial(signUp: true))
    }

    @Test("그룹 이메일 가입 — 두 칸 없으면 막고 말한다 · 메타는 display_name · age_14 · terms_version(center 없음) · 초대 코드는 team_join")
    func groupEmailSignUp() async throws {
        let host = "group2-signup"
        let store = store2(host) { call, _ in
            switch call.path {
            case "/auth/v1/signup": return Reply(body: G2.sessionJSON)
            default: break
            }
            switch call.rpc {
            case "team_join": return Reply(body: #"{"status":"ok","team_id":"\#(F.teamA)"}"#)
            case "team_mine": return Reply(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            default: return nil
            }
        }
        defer { stop(store) }
        store.session = nil
        store.email = "new@example.com"
        store.password = "secret12"
        store.displayName = "새사람"
        #expect(store.signUpGroupMode() == nil)
        #expect(store.syncMessage == GroupAccountCopy.needChecks)
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        store.groupAccount.signupInviteCode = "https://aing-check.vercel.app/g/aing2026"
        let task = try #require(store.signUpGroupMode())
        await task.value
        let signup = try #require(GroupStoreStubProtocol.calls(host: host).first { $0.path == "/auth/v1/signup" })
        let data = try #require(signup.json["data"] as? [String: Any])
        #expect(data["display_name"] as? String == "새사람" && data["age_14"] as? Bool == true
                && data["terms_version"] as? String == GroupTermsVersion.fallback)
        #expect(data["center"] == nil, "새 가입이 센터를 실었다")
        let join = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_join" }
        #expect(join?.json["p_code"] as? String == "AING2026", "초대 링크가 코드로 들어가지 않았다")
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("join_team"), "group 모드 가입이 옛 join_team 을 탔다")
        #expect(store.session?.accessToken == "new-access")
    }

    @Test("구글 · 애플 — 브라우저 PKCE(주소 · 콜백 · code 교환) · 별명 미정이면 별명 정하기 · 취소는 조용히")
    func socialLoginFlow() async throws {
        let host = "group2-social"
        let store = store2(host) { call, _ in
            if call.path == "/auth/v1/token" { return Reply(body: G2.sessionJSON) }
            switch call.rpc {
            case "my_account": return Reply(body: #"{"status":"ok","display_name":"아잉이-1a2b","display_name_pending":true,"age_confirmed":false}"#)
            case "team_mine": return Reply(body: F.mineJSON([]))
            default: return nil
            }
        }
        defer { stop(store) }
        store.session = nil
        let presenter = StubSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=auth-code-1")!))
        store.groupAccount.presenter = presenter
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        #expect(await store.beginSocialLogin(.google, signUp: true))
        let opened = try #require(presenter.opened.first)
        let query = Dictionary(uniqueKeysWithValues: (URLComponents(url: opened, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") })
        #expect(opened.path == "/auth/v1/authorize" && query["provider"] == "google")
        #expect(query["redirect_to"] == SocialLoginConfig.redirectURL && query["code_challenge_method"] == "s256")
        // 평소 로그인은 저장된 로그인을 쓰는 창 그대로 · 구글 계정 고르기 칸도 없다(대표 #d_HTFKRoLs8AMI — 삭제 확인 때만 바꾼다).
        #expect(presenter.ephemeral == [false], "평소 로그인 창이 저장된 로그인을 안 쓰게 바뀌었다")
        #expect(query["prompt"] == nil && query.count == 4, "평소 로그인 주소가 바뀌었다: \(query)")
        let exchange = try #require(GroupStoreStubProtocol.calls(host: host).first { $0.path == "/auth/v1/token" })
        #expect(exchange.url.query?.contains("grant_type=pkce") == true)
        #expect(exchange.json["auth_code"] as? String == "auth-code-1")
        let verifier = try #require(exchange.json["code_verifier"] as? String)
        #expect(PKCE.challenge(for: verifier) == query["code_challenge"], "verifier 와 challenge 가 짝이 아니다")
        #expect(store.session?.accessToken == "new-access")
        #expect(store.groupAccount.profileNeeded && store.pendingAccountQuestion == .completeProfile)
        #expect(store.groupAccount.profileAge14 && store.groupAccount.profileTermsAgreed, "가입 쪽 두 칸을 이어 받지 않았다")
        #expect(store.groupAccount.profileName.isEmpty, "임시 별명을 칸에 채웠다")

        // 취소 — 아무 문구도 없다.
        let cancelHost = "group2-social-cancel"
        let cancel = store2(cancelHost)
        defer { stop(cancel) }
        cancel.session = nil
        cancel.groupAccount.presenter = StubSocialPresenter(reply: .failure(CancellationError()))
        #expect(await cancel.beginSocialLogin(.apple, signUp: false) == false)
        #expect(cancel.groupAccount.socialMessage == nil && cancel.session == nil)
        #expect(GroupStoreStubProtocol.calls(host: cancelHost).filter { $0.path == "/auth/v1/token" }.isEmpty)
        // 콜백 읽기(순수).
        #expect(WorkTimerStore.socialAuthCode(from: URL(string: "aingcheck://auth/callback?code=x1")!) == "x1")
        #expect(WorkTimerStore.socialAuthCode(from: URL(string: "aingcheck://auth/callback?error=access_denied&code=x1")!) == nil)
        #expect(WorkTimerStore.socialAuthCode(from: URL(string: "aingcheck://auth/callback#code=x2")!) == "x2")
        #expect(WorkTimerStore.socialAuthCode(from: URL(string: "aingcheck://auth/callback")!) == nil)
    }

    @Test("별명 정하기 — complete_profile(별명 · 나이 · 약관 판) · 거절 문구 · 끝나면 묻기가 사라진다")
    func completeProfileFlow() async {
        let host = "group2-profile"
        let store = store2(host, bootstrap: G2.boot(me: #"{"display_name_pending":true,"age_confirmed":false}"#,
                                                    release: #"{"latest_build":200,"terms_version":"2026-12-15"}"#)) { call, index in
            call.rpc == "complete_profile"
                ? (index == 0 ? Reply(body: #"{"status":"impersonation"}"#) : Reply(body: #"{"status":"ok","display_name":"아잉러"}"#))
                : nil
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([]))
        #expect(store.pendingAccountQuestion == .completeProfile)
        store.groupAccount.profileName = "운영자"
        store.groupAccount.profileAge14 = true
        store.groupAccount.profileTermsAgreed = true
        #expect(await store.submitCompleteProfile() == false)
        #expect(store.groupAccount.profileMessage == "운영자로 보일 수 있는 별명은 쓸 수 없어요")
        store.groupAccount.profileName = "아잉러"
        #expect(await store.submitCompleteProfile())
        #expect(store.pendingAccountQuestion == nil, "끝났는데 또 묻는다(나이 · 약관도 함께 받았다)")
        #expect(store.displayName == "아잉러")
        let calls = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "complete_profile" }
        #expect(calls.last?.json["p_display_name"] as? String == "아잉러" && calls.last?.json["p_age_confirmed"] as? Bool == true
                && calls.last?.json["p_terms_version"] as? String == "2026-12-15")
    }

    @Test("기존 사용자 한 번 확인 — 약관 판이 다르면 덮개로 묻고 confirm_age(p_terms_version) · 같으면 안 묻는다")
    func ageConfirmation() async {
        let host = "group2-age"
        let store = store2(host, bootstrap: G2.boot(me: #"{"age_confirmed":true,"terms_version":"2026-09-18"}"#,
                                                    release: #"{"latest_build":200,"terms_version":"2026-12-01"}"#)) { call, _ in
            call.rpc == "confirm_age" ? Reply(body: #"{"status":"ok"}"#) : nil
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        // 나이 · 약관 확인은 팀 카드 칸이 아니라 팝오버 전체 덮개다(GroupConsentCoverTests — 세 기기 같은 규칙).
        #expect(store.showsGroupConsentCover && store.pendingAccountQuestion == nil, "약관 판이 바뀌었는데 묻지 않는다")
        #expect(await store.submitAgeConfirmation() == false, "체크 없이 지났다")
        store.groupAccount.ageConfirmAge14 = true
        store.groupAccount.ageConfirmTerms = true
        #expect(await store.submitAgeConfirmation())
        #expect(!store.showsGroupConsentCover && store.pendingAccountQuestion == nil)
        let call = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "confirm_age" }
        #expect(call?.json["p_terms_version"] as? String == "2026-12-01")

        let same = store2("group2-age-same", bootstrap: G2.boot(me: #"{"age_confirmed":true,"terms_version":"2026-12-01"}"#,
                                                                 release: #"{"terms_version":"2026-12-01"}"#))
        defer { stop(same) }
        groupScreenSeed(same, mine: F.mineJSON([]))
        #expect(same.pendingAccountQuestion == nil && !same.showsGroupConsentCover)
    }

    @Test("AI 토큰 '모을까요' — 답하기 전엔 올리지 않는다 · 답은 set_token_collection(p_on) · 설정 스위치도 같은 길")
    func tokenConsent() async {
        let host = "group2-consent"
        let store = store2(host, bootstrap: G2.boot(me: #"{"token_consent_needed":true}"#)) { call, _ in
            call.rpc == "set_token_collection" ? Reply(body: #"{"status":"ok"}"#) : nil
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([]))
        #expect(store.tokenConsentPending && store.pendingAccountQuestion == .tokenConsent)
        #expect(store.showsTokenCollectionSwitch)
        // 올리기 세 자리(월합 · 일별 · 계정 프로브)가 같은 술어로 멈춘다(소스 — 업로드 본문은 기기 신원 · 스캔 같은 앞 문이 많아
        // 스텁으로 끝까지 세우기 어렵다. 술어 하나를 세 자리가 보는지를 잰다).
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sync = (try? String(contentsOf: root.appendingPathComponent("Sources/check/WorkTimerStoreSync.swift"), encoding: .utf8)) ?? ""
        #expect(sync.components(separatedBy: "guard !tokenConsentPending else { return }").count - 1 == 1, "월합 올리기 문이 없다")
        #expect(sync.contains("guard session != nil, tokenUsageCollect, aiToolDataAllowed, !tokenConsentPending else { return }"),
                "일별 올리기 문이 없다")
        #expect(sync.contains("aiToolDataAllowed,\n           !tokenConsentPending {"), "계정 프로브 문이 없다")
        #expect(await store.setTokenCollection(false))
        #expect(!store.tokenConsentPending && store.pendingAccountQuestion == nil && store.tokenUsageCollect == false)
        let call = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "set_token_collection" }
        #expect(call?.json["p_on"] as? Bool == false)
    }
}
