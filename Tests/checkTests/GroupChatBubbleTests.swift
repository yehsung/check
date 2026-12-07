import AppKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 대화방 새 글 말풍선 — 결정 MS-06 '맥은 말풍선' · NT-02 '그룹 알림 끄기'(계약 판 1 §3-6 · §5-1 · §13-7 `last`).
//  · 문: legacy · 부트 없음 · groups_ui 거짓 · team_chat 거짓이면 신호가 와도 요청 0 · 말풍선 0.
//  · 신호 → 묶어서 team_chat_unread 한 번 → 안 읽은 수가 늘어난 방만 한 장('<그룹> 대화방: <보낸 사람> 새 글').
//    팝오버가 닫혀 있어도 뜬다(1:1 새 글 말풍선 규칙) — 알려도 되는 방이 없으면 닫힌 팝오버는 예전처럼 요청 0.
//  · 끄기: 방 알림 끄기 · 그룹 알림 끄기 · 내가 보낸 글(안 읽은 수가 안 는다) · 그 방이 지금 열려 있음 · 5분 지남.
//  · 같은 방에 연달아 온 글은 한 장으로 묶는다(아직 안 뜬 장에 더하기 · 막 띄운 방은 30초 뒤로).
//  · 캐릭터 쪽은 1:1 메시지와 같은 채널 · 같은 양보 규칙(다른 말풍선이 떠 있으면 기다리고 큐를 건드리지 않는다).
// 렌더(CHECK_GROUP_RENDER_DIR 가 있으면 ui3-chat-bubble*.png — 캐릭터 말풍선 캡슐만, 창은 안 띄운다).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum GCB {
    static func iso(_ date: Date) -> String { F.iso(date) }

    static func item(_ team: String, unread: Int, last: Int64?, from: String = "민지", at: Date = Date()) -> String {
        let lastJSON = last.map {
            #"{"message_id":\#($0),"from_display_name":"\#(from)","preview":"안녕하세요","created_at":"\#(iso(at))"}"#
        } ?? "null"
        return #"{"team_id":"\#(team)","unread":\#(unread),"last":\#(lastJSON)}"#
    }

    static func unread(_ items: [String]) -> Reply { Reply(body: #"{"status":"ok","items":[\#(items.joined(separator: ","))]}"#) }

    static func row(_ team: String, _ name: String, chatMuted: Bool = false, notifyMuted: Bool = false) -> String {
        F.row(team, name, role: "member")
            .replacingOccurrences(of: #""notify_muted":false"#, with: #""notify_muted":\#(notifyMuted)"#)
            .replacingOccurrences(of: #""chat_muted":false"#, with: #""chat_muted":\#(chatMuted)"#)
    }
}

/// 그룹 모드 스토어(팝오버 닫힘 · 대화방 화면 닫힘). 신호 묶기는 시험 박자로 줄인다.
@MainActor
private func bubbleStore(_ host: String, bootstrap: AppBootstrap? = G2.boot(), rows: [String]? = nil, function: String = #function,
                         handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    if bootstrap?.mode == .group {
        groupScreenSeed(store, mine: F.mineJSON(rows ?? [GCB.row(F.teamA, "아잉 스터디")]))
    } else {
        store.currentTeamID = F.teamA
    }
    store.isMenuPresented = false
    store.groupChat.signalCoalesceSeconds = 0.03
    store.groupChat.closedSignalCoalesceSeconds = 0.05
    store.groupChat.closedFetchMinIntervalSeconds = 0.05
    return store
}

/// 주석을 걷고 공백을 한 칸으로(소스 계약 하우스 규칙).
private func gcbSource(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
        guard let range = line.range(of: "//") else { return line }
        return line[line.startIndex..<range.lowerBound]
    }
    return lines.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

/// 붙는 빈칸(U+00A0)을 보통 빈칸으로 — 문구 비교용.
private func plain(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: " ") }

private func unreadCalls(_ host: String) -> Int { GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_unread" }.count }

@MainActor
private func settle(_ store: WorkTimerStore) async {
    try? await Task.sleep(for: .milliseconds(120))
    for _ in 0..<100 where store.groupChat.signalTask != nil || store.groupChat.unreadFetching {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@Suite(.serialized)
@MainActor
struct GroupChatBubbleTests {
    @Test("문이 닫혀 있으면(legacy · 부트 없음 · groups_ui 거짓 · team_chat 거짓) 신호가 와도 요청 0 · 말풍선 0")
    func closedDoorsStaySilent() async {
        for (label, bootstrap) in [("none", nil), ("legacy", G2.boot(mode: "legacy", groupsUI: false, teamChat: false)),
                                   ("ui-off", G2.boot(groupsUI: false)), ("chat-off", G2.boot(teamChat: false))] as [(String, AppBootstrap?)] {
            let host = "gcb-gate-\(label)"
            let store = bubbleStore(host, bootstrap: bootstrap) { call, _ in
                call.rpc == "team_chat_unread" ? GCB.unread([GCB.item(F.teamA, unread: 3, last: 9)]) : nil
            }
            defer { groupScreenStopLoops(store) }
            for presented in [false, true] {
                store.isMenuPresented = presented
                for _ in 0..<5 { store.handleTeamChatSignal() }
            }
            await settle(store)
            // 직접 넣어도 문이 닫혀 있으면 세우지 않는다(기준이 있어 문만 열리면 세울 자리다).
            store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 1, unread: 0)
            store.noteGroupChatUnreadForBubbles([F.decode(GroupChatUnreadItem.self, GCB.item(F.teamA, unread: 3, last: 9))],
                                                fromSignal: true, now: Date())
            #expect(store.groupChat.bubbles.isEmpty && store.nextGroupChatBubble() == nil, "\(label): 문이 닫혔는데 말풍선을 세웠다")
            #expect(GroupStoreStubProtocol.calls(host: host).isEmpty,
                    "\(label): 요청을 냈다: \(GroupStoreStubProtocol.calls(host: host).map { "\($0.method) \($0.path)" })")
        }
    }

    @Test("팝오버가 닫혀 있어도 — 연달아 온 신호는 한 번 읽고, 안 읽은 수가 는 방만 '<그룹> 대화방: <보낸 사람> 새 글' 한 장")
    func closedPopoverRaisesOneBubble() async {
        let host = "gcb-closed"
        let store = bubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            return index == 0
                ? GCB.unread([GCB.item(F.teamA, unread: 1, last: 301, from: "민지")])
                : GCB.unread([GCB.item(F.teamA, unread: 3, last: 303, from: "준호")])
        }
        defer { groupScreenStopLoops(store) }
        #expect(store.wantsGroupChatBubbleFetch)
        for _ in 0..<5 { store.handleTeamChatSignal() }
        await settle(store)
        #expect(unreadCalls(host) == 1, "닫힌 팝오버에서 신호를 묶지 않았다: \(unreadCalls(host))")
        #expect(store.groupChat.bubbles.count == 1)
        let first = store.groupChat.bubbles.first
        #expect(first?.teamID == F.teamA && first?.senderName == "민지" && first?.count == 1 && first?.groupName == "아잉 스터디")
        #expect(plain(CheckOverlayController.groupChatBubbleText(groupName: "아잉 스터디", senderName: "민지", count: 1))
                == "아잉 스터디 대화방: 민지 새 글")

        // 아직 안 뜬 사이 같은 방에 두 글 더 — 한 장으로 묶는다(수가 늘고 마지막 보낸 사람으로).
        store.handleTeamChatSignal()
        await settle(store)
        #expect(unreadCalls(host) == 2)
        #expect(store.groupChat.bubbles.count == 1, "같은 방 글이 두 장이 됐다")
        #expect(store.groupChat.bubbles.first?.count == 3 && store.groupChat.bubbles.first?.lastMessageID == 303)
        #expect(store.groupChat.unread[F.teamA] == 3, "말풍선을 세우느라 배지 숫자를 안 옮겼다")

        // 띄운 뒤(캐릭터 쪽이 뺀다) 같은 방 새 글은 30초 뒤로 미뤄 그 사이 글을 다음 한 장에 담는다.
        let now = Date()
        let shown = try! #require(store.nextGroupChatBubble(now: now))
        store.consumeGroupChatBubble(shown, now: now)
        #expect(store.groupChat.bubbles.isEmpty)
        store.enqueueGroupChatBubble(teamID: F.teamA, sender: "하늘", added: 1, lastID: 304, now: now.addingTimeInterval(1))
        #expect(store.nextGroupChatBubble(now: now.addingTimeInterval(2)) == nil, "막 띄운 방의 다음 장이 바로 떴다")
        #expect(store.nextGroupChatBubble(now: now.addingTimeInterval(GroupChatBubbleRules.roomQuiet + 1))?.lastMessageID == 304)

        // 로그아웃 — 앞 계정의 말풍선을 다음 사람이 보지 않는다.
        store.groupChat.reset()
        #expect(store.groupChat.bubbles.isEmpty && store.groupChat.bubbleBase.isEmpty)
    }

    @Test("닫힌 팝오버의 읽기 간격 — 첫 신호는 묶기 뒤, 그 뒤로는 지난 읽기에서 최소 간격(30초)까지 기다린다(검토 chat#4)")
    func closedPopoverDelayRule() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let rule = GroupChatBubbleRules.self
        #expect(rule.closedFetchMinInterval == rule.roomQuiet && rule.closedFetchMinInterval == 30)
        // 읽은 적이 없으면 묶기만.
        #expect(rule.closedSignalDelay(coalesce: 5, minInterval: 30, lastFetchAt: nil, now: now) == 5)
        // 방금 읽었으면 30초가 찰 때까지(신호가 여럿이어도 그 한 번으로 접힌다).
        #expect(rule.closedSignalDelay(coalesce: 5, minInterval: 30, lastFetchAt: now.addingTimeInterval(-2), now: now) == 28)
        // 오래전에 읽었으면 다시 묶기만.
        #expect(rule.closedSignalDelay(coalesce: 5, minInterval: 30, lastFetchAt: now.addingTimeInterval(-60), now: now) == 5)
        #expect(rule.closedSignalDelay(coalesce: 5, minInterval: 30, lastFetchAt: now.addingTimeInterval(-27), now: now) == 5)
    }

    @Test("닫힌 팝오버 — 읽은 뒤 온 신호는 최소 간격이 찰 때까지 미루고 그 사이 신호를 한 번에 접는다 · 팝오버를 열면 바로 다시 건다")
    func closedPopoverThrottlesAndMenuOpenRedispatches() async {
        let host = "gcb-throttle"
        let store = bubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            return GCB.unread([GCB.item(F.teamA, unread: index + 1, last: Int64(700 + index), from: "민지")])
        }
        defer { groupScreenStopLoops(store) }
        store.groupChat.closedFetchMinIntervalSeconds = 0.6
        store.handleTeamChatSignal()
        await settle(store)
        #expect(unreadCalls(host) == 1)
        // 바로 이어 온 신호 셋 — 최소 간격 안이라 미룬다(그 사이 요청 0).
        for _ in 0..<3 { store.handleTeamChatSignal() }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(unreadCalls(host) == 1 && store.groupChat.signalTask != nil, "닫힌 팝오버가 최소 간격 안에 또 읽었다: \(unreadCalls(host))")
        await settle(store)
        #expect(unreadCalls(host) == 2, "미룬 신호를 읽지 않았거나 여러 번 읽었다: \(unreadCalls(host))")

        // 긴 기다림(30초) 중에 팝오버를 열면 — 거두고 열린 팝오버의 짧은 묶기로 다시 건다.
        store.groupChat.closedFetchMinIntervalSeconds = 30
        store.handleTeamChatSignal()
        #expect(store.groupChat.signalTask != nil)
        store.isMenuPresented = true
        store.noteGroupChatMenuPresented()
        await settle(store)
        #expect(unreadCalls(host) == 3, "팝오버를 열었는데 30초 기다림이 그대로다: \(unreadCalls(host))")
        #expect(store.groupChat.signalTask == nil)
    }

    @Test("방 화면을 연 채 팝오버만 닫고 신호가 왔으면 — 열 때 그 방 첫 쪽을 다시 읽는다(말풍선의 글이 방에 있게) · 신호가 없었으면 0건 · 문이 닫혀 있으면 0건")
    func reopeningStaleRoomReloadsIt() async throws {
        let host = "gcb-stale-room"
        let store = bubbleStore(host) { call, index in
            switch call.rpc {
            case "team_chat_page":
                return Reply(body: G2.page(index == 0 ? [G2.message(800, from: F.minji, name: "민지", body: "안녕")]
                                                      : [G2.message(800, from: F.minji, name: "민지", body: "안녕"),
                                                         G2.message(801, from: F.junho, name: "준호", body: "점심 뭐 먹어요")]))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            case "team_chat_unread": return GCB.unread([GCB.item(F.teamA, unread: 1, last: 801, from: "준호")])
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        func pages() -> Int { GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_page" }.count }
        store.isMenuPresented = true
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        await store.loadGroupChat()
        #expect(pages() == 1)
        // 신호 없이 닫았다 열면 0건.
        store.isMenuPresented = false
        store.isMenuPresented = true
        store.noteGroupChatMenuPresented()
        await settle(store)
        #expect(pages() == 1, "신호가 없었는데 방을 다시 읽었다")
        // 닫힌 동안 준호 글 → 말풍선(방 화면은 낡는다).
        store.isMenuPresented = false
        store.handleTeamChatSignal()
        await settle(store)
        #expect(pages() == 1 && store.groupChat.bubbles.first?.senderName == "준호")
        #expect(store.groupChat.roomStaleWhileClosed)
        // 열면 그 방 첫 쪽 · 읽음 커서(801).
        store.isMenuPresented = true
        store.noteGroupChatMenuPresented()
        for _ in 0..<100 where !store.groupChat.messages.contains(where: { $0.messageId == 801 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(pages() == 2 && store.groupChat.messages.map(\.messageId) == [800, 801], "연 방에 닫힌 동안 온 글이 없다")
        for _ in 0..<100 where !GroupStoreStubProtocol.calls(host: host).contains(where: { $0.rpc == "team_chat_mark_read" && $0.json["p_up_to"] as? Int == 801 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "team_chat_mark_read" && $0.json["p_up_to"] as? Int == 801 })
        #expect(!store.groupChat.roomStaleWhileClosed && store.groupChat.unread[F.teamA] == 0)

        // 팝오버 열기 자리에 이 한 줄이 있다(setMenuPresented 는 시험이 직접 부르면 다른 조회가 많이 나가 소스로 잰다).
        let code = try gcbSource("Sources/check/WorkTimerStore.swift")
        let open = try #require(code.range(of: "func setMenuPresented("))
        let end = try #require(code.range(of: "var needsInsightsReload", range: open.upperBound..<code.endIndex))
        #expect(code[open.upperBound..<end.lowerBound].contains("noteGroupChatMenuPresented()"), "팝오버를 열어도 대화방 신호를 다시 치지 않는다")

        // 문이 닫혀 있으면(legacy) 요청 0.
        let legacyHost = "gcb-stale-legacy"
        let legacy = bubbleStore(legacyHost, bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false))
        defer { groupScreenStopLoops(legacy) }
        legacy.groupChat.teamID = F.teamA
        legacy.groupChat.roomStaleWhileClosed = true
        legacy.isMenuPresented = true
        legacy.noteGroupChatMenuPresented()
        await settle(legacy)
        #expect(GroupStoreStubProtocol.calls(host: legacyHost).isEmpty)
    }

    @Test("읽는 사이 온 신호는 끝난 뒤 한 번 더 읽어 그 글의 말풍선을 놓치지 않는다")
    func signalDuringFetchIsNotLost() async {
        let host = "gcb-trailing"
        let store = bubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            return index == 0 ? GCB.unread([GCB.item(F.teamA, unread: 0, last: nil)])
                              : GCB.unread([GCB.item(F.teamA, unread: 1, last: 1001, from: "하늘")])
        }
        defer { groupScreenStopLoops(store) }
        // 읽는 중에 온 신호(읽기가 날고 있다고 세운다) — 빚만 적고 돌아간다.
        store.groupChat.unreadFetching = true
        await store.refreshGroupChatUnreadIfDue(force: true, fromSignal: true)
        #expect(unreadCalls(host) == 0 && store.groupChat.unreadTrailingSignal)
        // 날던 읽기(여기서는 보통 읽기)가 끝나면 신호 몫으로 한 번 더.
        store.groupChat.unreadFetching = false
        await store.refreshGroupChatUnreadIfDue(force: true)
        #expect(unreadCalls(host) == 2, "읽는 사이 온 신호를 버렸다: \(unreadCalls(host))")
        #expect(!store.groupChat.unreadTrailingSignal)
        #expect(store.groupChat.bubbles.first?.senderName == "하늘", "뒤따른 읽기가 말풍선을 세우지 않았다")
    }

    @Test("끄기 — 그룹 알림 끄기(NT-02)면 닫힌 팝오버는 요청 0 · 방 알림만 끈 방은 나를 부른 글을 알려야 해서 읽되(0.4.5 멘션) 보통 새 글 말풍선은 없다 · 열린 팝오버는 배지만")
    func mutedRoomsStayQuiet() async {
        for (label, row, closedReads) in [("chat", GCB.row(F.teamA, "아잉 스터디", chatMuted: true), true),
                                          ("group", GCB.row(F.teamA, "아잉 스터디", notifyMuted: true), false)] {
            let host = "gcb-muted-\(label)"
            let store = bubbleStore(host, rows: [row]) { call, _ in
                call.rpc == "team_chat_unread" ? GCB.unread([GCB.item(F.teamA, unread: 2, last: 401)]) : nil
            }
            defer { groupScreenStopLoops(store) }
            #expect(!store.groupChatBubbleAllowed(teamID: F.teamA), "\(label)")
            #expect(store.wantsGroupChatBubbleFetch == closedReads, "\(label): 닫힌 팝오버에서 읽을지가 틀렸다")
            for _ in 0..<3 { store.handleTeamChatSignal() }
            await settle(store)
            if closedReads {
                #expect(unreadCalls(host) == 1, "\(label): 방 알림만 끈 방 — 나를 부른 글을 알려면 묶어서 한 번 읽어야 한다")
            } else {
                #expect(unreadCalls(host) == 0, "\(label): 알림을 끈 방인데 닫힌 팝오버에서 물었다")
                #expect(store.groupChat.unreadDirty, "\(label): 열 때 다시 읽을 표시를 안 했다")
            }
            #expect(store.groupChat.bubbles.isEmpty, "\(label): 알림을 끈 방에 보통 새 글 말풍선을 세웠다")

            store.isMenuPresented = true
            store.handleTeamChatSignal()
            await settle(store)
            #expect(unreadCalls(host) == (closedReads ? 2 : 1), "\(label): 열린 팝오버의 배지를 안 읽었다")
            #expect(store.groupChatUnread(for: F.teamA) == 2)
            #expect(store.groupChat.bubbles.isEmpty, "\(label): 알림을 끈 방에 말풍선을 세웠다")
        }
    }

    @Test("나를 부른 글(0.4.5 멘션) — 방 알림을 꺼 둔 방에도 '<그룹> 대화방: <이름>님이 나를 불렀어요' 한 장 · 배지 앞 '@' · 그룹 알림 전부 끔 · 집중이면 없음 · 앱 켜기 전 옛 부름은 안 알림")
    func mentionBubbleIgnoresRoomMute() async {
        func called(_ unread: Int, mentions: Int, last: Int64, callsMe: Bool) -> String {
            #"{"team_id":"\#(F.teamA)","unread":\#(unread),"mentions_unread":\#(mentions),"last":{"message_id":\#(last),"from_display_name":"민지","preview":"@예성 회의","created_at":"\#(GCB.iso(Date()))","mentions_me":\#(callsMe)}}"#
        }
        let replies = MentionReplies()
        let host = "gcb-mention"
        let store = bubbleStore(host, rows: [GCB.row(F.teamA, "아잉 스터디", chatMuted: true)]) { call, _ in
            call.rpc == "team_chat_unread" ? GCB.unread([replies.next()]) : nil
        }
        defer { groupScreenStopLoops(store) }
        #expect(store.groupChatMentionBubbleAllowed(teamID: F.teamA))

        // 앱을 켠 뒤 첫 읽기: 옛 부름(마지막 글은 나를 부르지 않음)은 알리지 않고 기준만 세운다.
        replies.set(called(3, mentions: 1, last: 400, callsMe: false))
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.isEmpty, "앱을 켜기 전에 쌓인 부름을 새 부름으로 알렸다")
        #expect(store.groupChatCallsMe(teamID: F.teamA), "배지 앞 '@' 가 없다")
        #expect(store.groupChatRoomRows.first?.callsMe == true)

        // 새로 불렸다 — 방 알림을 꺼 둔 방인데도 한 장.
        replies.set(called(4, mentions: 2, last: 401, callsMe: true))
        store.handleTeamChatSignal()
        await settle(store)
        let bubble = store.groupChat.bubbles.first
        #expect(bubble?.callsMe == true && bubble?.calledBy == "민지", "\(String(describing: bubble))")
        #expect(plain(CheckOverlayController.groupChatMentionBubbleText(groupName: "아잉 스터디", calledBy: "민지"))
                == "아잉 스터디 대화방: 민지님이 나를 불렀어요")
        #expect(CheckOverlayController.groupChatMentionBubbleText(groupName: "아잉 스터디", calledBy: nil) == "아잉 스터디 대화방: 나를 부른 글이 있어요")
        #expect(store.nextGroupChatBubble() != nil, "기다리던 부름 말풍선을 방 알림 끔으로 버렸다")

        // 보통 새 글(부름 없음)은 방 알림 끔 그대로 조용하다.
        store.groupChat.bubbles = []
        replies.set(called(5, mentions: 2, last: 402, callsMe: false))
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.isEmpty, "방 알림을 끈 방에 보통 새 글 말풍선을 세웠다")

        // 집중 모드 · 그룹 알림 전부 끔이면 부름도 없다.
        store.focusMode = true
        #expect(!store.groupChatMentionBubbleAllowed(teamID: F.teamA))
        store.focusMode = false
        let muted = bubbleStore("gcb-mention-group-muted", rows: [GCB.row(F.teamA, "아잉 스터디", notifyMuted: true)])
        defer { groupScreenStopLoops(muted) }
        #expect(!muted.groupChatMentionBubbleAllowed(teamID: F.teamA) && !muted.wantsGroupChatBubbleFetch)
    }

    @Test("끄기 — 집중 모드면 닫힌 팝오버는 요청 0 · 열린 팝오버는 배지만 읽고 말풍선이 없다 · 기다리던 장도 버린다 · 끄면 그 뒤 글부터(MS-06 · SF-05)")
    func focusModeKeepsBubblesQuiet() async {
        let host = "gcb-focus"
        let store = bubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            return index == 0 ? GCB.unread([GCB.item(F.teamA, unread: 2, last: 402, from: "도윤")])
                              : GCB.unread([GCB.item(F.teamA, unread: 3, last: 403, from: "민지")])
        }
        defer { groupScreenStopLoops(store) }
        // 기다리던 장이 있는 채로 집중을 켠다 — 띄우지 않고 버린다.
        store.enqueueGroupChatBubble(teamID: F.teamA, sender: "하늘", added: 1, lastID: 400, now: Date())
        store.focusMode = true
        #expect(!store.groupChatBubbleAllowed(teamID: F.teamA) && !store.wantsGroupChatBubbleFetch)
        #expect(store.nextGroupChatBubble() == nil && store.groupChat.bubbles.isEmpty, "집중 중에 기다리던 말풍선을 띄웠다")
        for _ in 0..<3 { store.handleTeamChatSignal() }
        await settle(store)
        #expect(unreadCalls(host) == 0, "집중 중인데 닫힌 팝오버에서 물었다")
        #expect(store.groupChat.unreadDirty, "열 때 다시 읽을 표시를 안 했다")
        // 열린 팝오버 — 배지는 읽고(안 읽은 수만 쌓인다) 말풍선은 없다. 그 글은 셈한 것으로 둔다.
        store.isMenuPresented = true
        store.handleTeamChatSignal()
        await settle(store)
        #expect(unreadCalls(host) == 1 && store.groupChatUnread(for: F.teamA) == 2)
        #expect(store.groupChat.bubbles.isEmpty, "집중 중에 말풍선을 세웠다")
        // 집중을 끄면 그 뒤 새 글만 알린다(집중 동안의 글을 몰아서 말하지 않는다).
        store.focusMode = false
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "민지",
                "집중을 끈 뒤 말풍선이 집중 동안의 글까지 셌다: \(store.groupChat.bubbles)")
    }

    @Test("끄기 — 내가 보낸 글은 안 읽은 수를 안 늘려 말풍선이 없다 · 마지막 글이 내 글이면(이 맥 · 다른 기기) 이름 없이 · 5분 지난 글은 없다")
    func ownAndStaleMessages() async {
        let host = "gcb-own"
        let store = bubbleStore(host)
        defer { groupScreenStopLoops(store) }
        store.displayName = "예성"
        func note(_ team: String = F.teamA, unread: Int, last: Int64?, from: String = "민지", at: Date = Date()) {
            store.noteGroupChatUnreadForBubbles([F.decode(GroupChatUnreadItem.self, GCB.item(team, unread: unread, last: last, from: from, at: at))],
                                                fromSignal: true, now: Date())
        }
        store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 500, unread: 0)
        // 내 글만 — 서버는 남이 쓴 글만 센다(unread 0 그대로).
        note(unread: 0, last: 501, from: "예성")
        #expect(store.groupChat.bubbles.isEmpty, "내가 보낸 글에 말풍선을 세웠다")
        // 남의 글 뒤에 내가 바로 쓴 경우 — 마지막 글은 내 글(이 맥이 보낸 id)이라 이름을 쓰지 않는다.
        store.groupChat.sentMessageIDs.insert(503)
        note(unread: 1, last: 503, from: "예성")
        #expect(store.groupChat.bubbles.first?.senderName == nil && store.groupChat.bubbles.first?.count == 1)
        #expect(plain(CheckOverlayController.groupChatBubbleText(groupName: "아잉 스터디", senderName: nil, count: 1)) == "아잉 스터디 대화방: 새 글")
        // 같은 글은 두 번 알리지 않는다.
        store.groupChat.bubbles = []
        note(unread: 2, last: 503)
        #expect(store.groupChat.bubbles.isEmpty, "이미 알린 마지막 글로 또 세웠다")
        // 다른 기기(폰)에서 쓴 내 글이 마지막 — 이 맥이 보낸 id 가 아니어도 내 별명이면 이름 없이(검토 chat#5).
        note(unread: 3, last: 505, from: " 예성 ")
        #expect(store.groupChat.bubbles.first?.senderName == nil && store.groupChat.bubbles.first?.count == 1,
                "다른 기기에서 쓴 내 글에 내 이름을 붙였다: \(store.groupChat.bubbles)")
        // 5분 지난 글.
        store.groupChat.bubbles = []
        note(unread: 4, last: 506, at: Date().addingTimeInterval(-600))
        #expect(store.groupChat.bubbles.isEmpty, "10분 전 글로 말풍선을 세웠다")
        // 처음 보는 방(기준 없음 · team_mine 숫자도 없음)은 기준만 세운다.
        note("00000000-0000-4000-8000-00000000dead", unread: 4, last: 601)
        #expect(store.groupChat.bubbles.isEmpty)
    }

    @Test("기준은 배지와 따로 — 방 화면을 연 채 팝오버만 닫아도 새 글 수가 부풀지 않는다 · 묶인 장도 실제 새 글 수(검토 chat#1)")
    func openRoomBehindClosedPopoverCountsOnlyNewMessages() async {
        let host = "gcb-open-closed"
        let replies = GCBReplies([
            GCB.unread([GCB.item(F.teamA, unread: 1, last: 101, from: "민지")]),
            GCB.unread([GCB.item(F.teamA, unread: 2, last: 102, from: "준호")]),
            GCB.unread([GCB.item(F.teamA, unread: 3, last: 103, from: "하늘")]),
        ])
        let store = bubbleStore(host) { call, index in
            switch call.rpc {
            case "team_chat_unread": return replies.reply(index)
            case "team_chat_page": return Reply(body: G2.page([G2.message(100, from: F.minji, name: "민지", body: "안녕")]))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        // A 방 화면을 연 채(서버 커서 m100) 팝오버만 닫는다 — 평소 쓰는 길.
        store.isMenuPresented = true
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        await store.loadGroupChat()
        #expect(store.groupChat.bubbleBase[F.teamA] == GroupChatBubbleBase(lastMessageID: 100, unread: 0))
        store.isMenuPresented = false
        #expect(store.isGroupChatOpen && !store.isViewingGroupChat(teamID: F.teamA) && store.groupChatBubbleAllowed(teamID: F.teamA))

        // m101(민지) → '민지 새 글' 한 장. 배지 숫자는 서버 그대로(보고 있지 않다).
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "민지")
        #expect(store.groupChat.unread[F.teamA] == 1, "보고 있지 않은 방의 배지를 0 으로 접었다")
        // 띄운 뒤 m102 — 실제 새 글은 1개('새 글 2개'가 아니다).
        let shown = try! #require(store.nextGroupChatBubble())
        store.consumeGroupChatBubble(shown)
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.map(\.count) == [1], "열어 둔 방의 말풍선이 '마지막 읽음 뒤 전체 수'로 부풀었다: \(store.groupChat.bubbles)")
        // 30초 안에 m103 — 묶인 장은 2(실제 새 글 m102 · m103), '5개'가 아니다.
        store.handleTeamChatSignal()
        await settle(store)
        #expect(store.groupChat.bubbles.map(\.count) == [2] && store.groupChat.bubbles.first?.senderName == "하늘",
                "묶인 장의 수가 쌓였다: \(store.groupChat.bubbles)")
    }

    @Test("새 글은 글 id 로 가른다 — 폰에서 읽은 뒤 온 글 · 보통 읽기가 먼저 담은 글도 알린다 · 폰에서 쓴 내 글만이면 없다(검토 chat#2)")
    func newMessagesAreJudgedByID() async {
        let store = bubbleStore("gcb-by-id")
        defer { groupScreenStopLoops(store) }
        store.displayName = "예성"
        func note(unread: Int, last: Int64?, from: String = "준호", signal: Bool = true) {
            store.noteGroupChatUnreadForBubbles([F.decode(GroupChatUnreadItem.self, GCB.item(F.teamA, unread: unread, last: last, from: from))],
                                                fromSignal: signal, now: Date())
        }
        // 맥 배지 5 · 다섯 번 알렸다(기준 m205 · 5).
        store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 205, unread: 5)
        // 폰에서 그 방을 읽었다(서버 0) — 새 글 없음, 숫자만 맞춘다.
        note(unread: 0, last: 205, signal: false)
        #expect(store.groupChat.bubbleBase[F.teamA] == GroupChatBubbleBase(lastMessageID: 205, unread: 0))
        // 준호가 새 글 → 1 > 0 → 한 장('5 를 넘을 때까지 조용'이 아니다).
        note(unread: 1, last: 206)
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "준호")

        // 기준을 모르는 사이 폰에서 읽고 새 글이 왔다(숫자가 안 늘었다) — 마지막이 남의 글이면 수 없이 한 장.
        store.groupChat.bubbles = []
        store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 206, unread: 4)
        note(unread: 2, last: 208, from: "민지")
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "민지")
        // 숫자가 그대로인데 마지막이 폰에서 쓴 내 글 — 남의 새 글이 있다고 말할 수 없다.
        store.groupChat.bubbles = []
        note(unread: 2, last: 209, from: "예성")
        #expect(store.groupChat.bubbles.isEmpty, "폰에서 쓴 내 글에 말풍선을 세웠다")

        // 팝오버를 연 순간 보통 읽기가 새 글을 먼저 담았다 — 기준을 옮기지 않아 뒤따른 신호 몫 읽기가 알린다.
        note(unread: 3, last: 210, from: "하늘", signal: false)
        #expect(store.groupChat.bubbleBase[F.teamA] == GroupChatBubbleBase(lastMessageID: 209, unread: 2), "보통 읽기가 새 글을 담아 버렸다")
        #expect(store.groupChat.bubbles.isEmpty, "보통 읽기가 말풍선을 세웠다")
        note(unread: 3, last: 210, from: "하늘")
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "하늘")

        // 이 맥에서 읽으면 기준이 그 글 · 0 — 그 뒤 글은 정확히 센다.
        store.groupChat.bubbles = []
        store.noteGroupChatReadForBubbles(teamID: F.teamA, upTo: 212)
        note(unread: 2, last: 214, from: "도윤")
        #expect(store.groupChat.bubbles.map(\.count) == [2])
    }

    /// 순서대로 답하는 묶음(요청 번호가 넘치면 마지막 답).
    private final class GCBReplies: @unchecked Sendable {
        let replies: [Reply]
        init(_ replies: [Reply]) { self.replies = replies }
        func reply(_ index: Int) -> Reply { replies[min(index, replies.count - 1)] }
    }

    @Test("끄기 — 그 방이 열려 있으면 첫 쪽만 다시 읽고 말풍선이 없다 · 다른 그룹 방의 새 글은 한 장 · 기다리던 장은 방을 열면 버린다")
    func openRoomIsSilentOtherRoomIsNot() async {
        let host = "gcb-open"
        let store = bubbleStore(host, rows: [GCB.row(F.teamA, "아잉 스터디"), GCB.row(F.teamB, "소마 연수생")]) { call, _ in
            switch call.rpc {
            case "team_chat_page": return Reply(body: G2.page([G2.message(701, from: F.minji, name: "민지", body: "안녕")]))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            case "team_chat_unread":
                return GCB.unread([GCB.item(F.teamA, unread: 1, last: 701), GCB.item(F.teamB, unread: 2, last: 801, from: "도윤")])
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.isMenuPresented = true
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        #expect(store.isGroupChatOpen && !store.groupChatBubbleAllowed(teamID: F.teamA) && store.groupChatBubbleAllowed(teamID: F.teamB))
        store.handleTeamChatSignal()
        await settle(store)
        #expect(GroupStoreStubProtocol.rpcs(host: host).contains("team_chat_page"), "열린 방을 다시 안 읽었다")
        #expect(store.groupChat.bubbles.map(\.teamID) == [F.teamB], "열린 방에 말풍선을 세웠거나 다른 방을 놓쳤다: \(store.groupChat.bubbles)")
        #expect(store.groupChat.bubbles.first?.groupName == "소마 연수생" && store.groupChat.bubbles.first?.count == 2)

        // 기다리던 장의 방을 열면(또는 그 방 알림을 끄면) 띄우지 않고 버린다.
        store.groupChat.teamID = F.teamB
        #expect(store.nextGroupChatBubble() == nil && store.groupChat.bubbles.isEmpty)
    }

    @Test("한 그룹 · 열린 방이면 신호에 안 읽은 수를 따로 묻지 않는다(요청이 늘지 않는다)")
    func singleOpenRoomAddsNoRequest() async {
        let host = "gcb-single"
        let store = bubbleStore(host) { call, _ in
            switch call.rpc {
            case "team_chat_page": return Reply(body: G2.page([]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.isMenuPresented = true
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        for _ in 0..<3 { store.handleTeamChatSignal() }
        await settle(store)
        #expect(unreadCalls(host) == 0)
        #expect(GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_page" }.count == 1)
    }

    // MARK: - 캐릭터 쪽

    @Test("문구 — 두 줄 캡슐에 들어가는 꼴 · 긴 이름은 접고 · 여럿은 수로 · 메시지 도착 알림 꼴(누르면 메시지 창)과 겹치지 않는다")
    func bubbleTextForms() {
        let cases: [(String, String?, Int)] = [
            ("아잉 스터디", "민지", 1), ("소마 연수생", "도윤", 1), ("아잉 스터디", nil, 1), ("아잉 스터디", "민지", 3),
            ("아주아주아주긴그룹이름입니다", "아주아주긴별명이에요", 1), ("WWWWWWWWWWWWWWWW", "MMMMMMMMMMMM", 1), ("", "민지", 1),
            ("아잉 스터디", "민지", 128),
        ]
        for (group, sender, count) in cases {
            let text = CheckOverlayController.groupChatBubbleText(groupName: group, senderName: sender, count: count)
            #expect(OverlayMessageBubble.fitsCapsule(text), "캡슐을 넘친다(꼬리가 잘린다): \(text)")
            #expect(!OverlayMessageBubble.isArrival(text), "메시지 도착 알림 꼴이다 — 누르면 엉뚱하게 메시지 창이 열린다: \(text)")
            #expect(text.contains("대화방"))
            if count > 1 { #expect(plain(text).hasSuffix("새 글 \(count)개"), "\(text)") }
            // '새 글'은 한 줄에 붙어 있다(줄이 '새 / 글'로 갈리지 않게).
            #expect(text.contains("새\u{00A0}글"), "\(text)")
        }
        #expect(CheckOverlayController.groupChatBubbleText(groupName: "", senderName: "민지", count: 1).hasPrefix("그룹 대화방"))
    }

    @Test("캐릭터 쪽 — 다른 말풍선이 떠 있으면 기다리고 큐를 건드리지 않는다(1:1 메시지와 같은 양보 규칙)")
    func overlayWaitsBehindAnotherBubble() async {
        let store = bubbleStore("gcb-overlay")
        defer { groupScreenStopLoops(store) }
        let engine = ReactionEngine(clock: { Date(timeIntervalSince1970: 900_000) })
        let controller = CheckOverlayController(
            store: store, notificationCenter: NotificationCenter(), engine: engine,
            defaults: CheckTestScratch.defaults("gcb-overlay"), workspaceNotifications: nil
        )
        defer {
            store.groupChat.bubbles = []
            controller.updateWorking(false)
        }
        engine.showBubble("다른 안내", seconds: 60)
        store.enqueueGroupChatBubble(teamID: F.teamA, sender: "민지", added: 1, lastID: 901, now: Date())
        #expect(controller.showNextGroupChatBubble() == false)
        #expect(store.groupChat.bubbles.map(\.lastMessageID) == [901], "못 띄운 장을 큐에서 뺐다 — 그 글의 말풍선이 사라진다")
        #expect(engine.greetingText == "다른 안내", "대화방 말풍선이 떠 있던 안내를 덮었다")
        // 도착을 감지해 펌프가 돈다(큐가 비면 스스로 멈춘다).
        for _ in 0..<50 where !controller.isDrainingGroupChatBubbles { await Task.yield() }
        #expect(controller.isDrainingGroupChatBubbles, "큐 도착을 감지하지 못했다")
        // 알림을 끈 방이 되면 띄우지 않고 버린다(스토어 한 곳의 판정).
        store.applyGroupList(F.decode(GroupList.self, F.mineJSON([GCB.row(F.teamA, "아잉 스터디", chatMuted: true)])),
                             goalWriteGeneration: store.teamGoalWriteGeneration)
        engine.greetingText = nil
        #expect(controller.showNextGroupChatBubble() == false)
        #expect(store.groupChat.bubbles.isEmpty && engine.greetingText == nil)
    }
}

// MARK: - 렌더

private enum GCBRenderError: Error { case failed }

@MainActor
private func shot(_ name: String, _ view: some View) throws {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw GCBRenderError.failed }
    guard let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] else { return }
    let url = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw GCBRenderError.failed }
    try png.write(to: url.appendingPathComponent("ui3-\(name).png"))
}

@MainActor
private func bubbleCard(_ text: String) -> some View {
    // 캐릭터 패널(140pt) 위의 말풍선 자리 — 바탕은 바탕화면처럼 어둡게.
    CheckGreetingBubble(text: text)
        .padding(.leading, 4)
        .padding(.top, 8)
        .frame(width: CheckOverlayController.panelSize.width, alignment: .topLeading)
        .padding(.bottom, 12)
        .background(Color(red: 0.32, green: 0.40, blue: 0.52))
}

@Suite(.serialized)
@MainActor
struct GroupChatBubbleRenderTests {
    @Test("렌더 — 캐릭터 말풍선: 한 글 · 이름 없이(내 글이 마지막) · 묶인 글 · 긴 이름")
    func renderBubbles() throws {
        let forms: [(String, String, String?, Int)] = [
            ("chat-bubble", "아잉 스터디", "민지", 1),
            ("chat-bubble-mine-last", "아잉 스터디", nil, 1),
            ("chat-bubble-many", "소마 연수생", "도윤", 7),
            ("chat-bubble-long", "아주아주아주긴그룹이름입니다", "아주아주긴별명이에요", 1),
        ]
        for (name, group, sender, count) in forms {
            try shot(name, bubbleCard(CheckOverlayController.groupChatBubbleText(groupName: group, senderName: sender, count: count)))
        }
    }
}

/// 부름 시험의 서버 답 — 차례로 바꿔 끼운다(스텁 처리기는 다른 스레드에서 부른다).
private final class MentionReplies: @unchecked Sendable {
    private let lock = NSLock()
    private var item = ""
    func set(_ value: String) { lock.lock(); item = value; lock.unlock() }
    func next() -> String { lock.lock(); defer { lock.unlock() }; return item }
}
