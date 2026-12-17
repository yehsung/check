//  답장하기(12-18 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)으로 만들기") — 맥 1:1 · 그룹 대화방.
//
//  · 문: 부트 `chat_reply` ∧ 그룹 모드(서버 스위치 `chat_reply_on` — 꺼진 채 운영). 꺼져 있으면 [답장]도 띠도 없고 보내기에 `p_reply_to` 가 없다.
//  · 받은 답장의 원글 부분은 문과 상관없이 그린다(읽기 `reply_to` 가 있으면).
//  · `reply_unavailable` 이면 글은 안 들어갔다 — 띠만 내리고 쓴 글은 그대로, 안내 한 줄.
//  · 그림: UX3_SHOTS_DIR 가 있으면 두 모드 PNG 를 거기 남긴다(대표 확인용 · 시험 자체는 크기 · 구성만 본다).

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum RP {
    static let peer = "6f1c2d3e-0000-4000-8000-00000000b001"
    static let now = Date()

    static func boot(reply: Bool = true, mode: String = "group") -> AppBootstrap {
        F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"release":null,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"chat_reply":\#(reply)},"me":{},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func id(_ n: Int) -> String { String(format: "bb00cc00-0000-4000-8000-%012d", n) }

    static func entry(_ n: Int, mine: Bool = false, body: String? = nil, replyTo: ChatReplyTo? = nil) -> MessageHistoryEntry {
        MessageHistoryEntry(id: id(n), peerUserID: peer, peerName: "다람쥐", peerAvatarURL: nil, body: body ?? "말 \(n)",
                            createdAt: now.addingTimeInterval(Double(n - 100) * 60), isMine: mine, replyTo: replyTo)
    }

    static func sendOK(_ n: Int, body: String) -> Reply {
        let formatter = ISO8601DateFormatter()
        return Reply(body: #"{"status":"ok","message_id":"\#(id(n))","created_at":"\#(formatter.string(from: now))","body":"\#(body)","ring":"sent"}"#)
    }
}

@MainActor
private func dmStore(_ host: String, bootstrap: AppBootstrap? = RP.boot(), entries: [MessageHistoryEntry] = (1...3).map { RP.entry($0) },
                     function: String = #function,
                     handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    store.isMenuPresented = true
    store.messageHistory = entries
    store.isMessagePanelVisible = true
    store.selectMessagePeer(RP.peer)
    return store
}

@MainActor
private func roomStore(_ host: String, bootstrap: AppBootstrap? = RP.boot(), messages: [String], function: String = #function,
                       handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
    store.isMenuPresented = true
    store.isGroupPanelVisible = true
    store.groupState.panelPage = .chat
    store.groupChat.teamID = F.teamA
    store.groupChat.messages = messages.map { F.decode(GroupChatMessage.self, $0) }.sorted { $0.messageId < $1.messageId }
    store.groupChat.loaded = true
    return store
}

@MainActor
private func dmEntry(_ store: WorkTimerStore, _ n: Int) -> MessageHistoryEntry {
    store.selectedConversationMessages.first { $0.id == RP.id(n) }!
}

@MainActor
private func waitFor(_ condition: () -> Bool) async {
    for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

private func calls(_ host: String, _ rpc: String) -> [GroupStoreStubProtocol.Call] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == rpc }
}

private func replyMessage(_ id: Int, replyTo: Int, mine: Bool = false, body: String = "좋아요", gone: Bool = false) -> String {
    let base = G2.message(id, from: mine ? F.me : F.junho, name: mine ? "예성" : "준호", body: body)
    let quote = gone
        ? #"{"message_id":null,"user_id":"\#(F.minji)","name":"민지","mine":false,"kind":null,"preview":null,"gone":true}"#
        : #"{"message_id":\#(replyTo),"user_id":"\#(F.minji)","name":"민지","mine":false,"kind":"text","preview":"오늘 회의는 세 시에 시작합니다","gone":false}"#
    return String(base.dropLast()) + #","reply_to":\#(quote)}"#
}

@MainActor
@Suite("ChatReplyMac", .serialized)
struct ChatReplyMacTests {

    // MARK: 1:1

    @Test(.gomokuDefaultsCleanup)
    func 문이_닫히면_답장도_띠도_없고_보내기에_원글_id_가_없다() async {
        let host = "reply-dm-closed-\(UUID().uuidString.prefix(6))".lowercased()
        let store = dmStore(host, bootstrap: RP.boot(reply: false)) { call, _ in
            call.rpc == "send_message" ? RP.sendOK(50, body: "안녕") : nil
        }
        defer { groupScreenStopLoops(store) }
        #expect(!store.chatReplyGateOpen)
        #expect(!store.canReplyToMessage(dmEntry(store, 2)))
        store.startMessageReply(to: dmEntry(store, 2))
        #expect(store.shownMessageReply == nil, "문이 닫혔는데 띠가 섰다")
        // 개인 모드도 닫힘(서버 값이 group 모드 ∧ 스위치).
        let solo = dmStore(host + "-solo", bootstrap: RP.boot(reply: true, mode: "solo"))
        defer { groupScreenStopLoops(solo) }
        #expect(!solo.chatReplyGateOpen)
    }

    @Test(.gomokuDefaultsCleanup)
    func 답장을_누르면_띠가_서고_보내기에_원글_id_가_실리고_ok_면_띠가_내린다() async throws {
        let host = "reply-dm-ok-\(UUID().uuidString.prefix(6))".lowercased()
        let store = dmStore(host) { call, _ in
            call.rpc == "send_message" ? RP.sendOK(50, body: "그래요") : nil
        }
        defer { groupScreenStopLoops(store) }
        #expect(store.canReplyToMessage(dmEntry(store, 2)))
        store.startMessageReply(to: dmEntry(store, 2))
        let shown = try #require(store.shownMessageReply)
        #expect(ChatReplyText.label(shown.quote) == ChatReplyText.label(mine: false, name: "다람쥐"))
        #expect(shown.quote.messageID == RP.id(2))
        // 다른 사람 대화로 옮기면 띠는 안 보인다(그 사람에게 묶인 띠).
        store.selectMessagePeer("6f1c2d3e-0000-4000-8000-00000000b0ff")
        #expect(store.shownMessageReply == nil)
        store.selectMessagePeer(RP.peer)
        #expect(store.shownMessageReply != nil)

        store.messageDraft = "그래요"
        store.sendDraftMessage()
        await waitFor { !calls(host, "send_message").isEmpty && !store.isSendingMessage }
        let send = try #require(calls(host, "send_message").first)
        #expect(send.json["p_reply_to"] as? String == RP.id(2), "보내기에 원글 id 가 없다: \(send.body)")
        await waitFor { store.messageReply == nil }
        #expect(store.messageReply == nil, "보냈는데 띠가 남았다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 원글에_답할_수_없으면_띠만_내리고_쓴_글은_그대로_둔다() async throws {
        let host = "reply-dm-gone-\(UUID().uuidString.prefix(6))".lowercased()
        let store = dmStore(host) { call, _ in
            call.rpc == "send_message" ? Reply(body: #"{"status":"reply_unavailable"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.startMessageReply(to: dmEntry(store, 1))
        store.messageDraft = "이거요"
        store.sendDraftMessage()
        await waitFor { store.messageNotice == ChatReplyText.unavailable }
        #expect(store.messageNotice == ChatReplyText.unavailable)
        #expect(store.messageReply == nil, "답할 수 없는 원글인데 띠가 남았다")
        #expect(store.messageDraft == "이거요", "글이 안 들어갔는데 쓴 글이 지워졌다")
        #expect(!store.selectedConversationMessages.contains { $0.body == "이거요" }, "안 들어간 글이 말풍선으로 섰다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 받은_답장의_원글은_문이_닫혀도_그린다_높이_추정도_더한다() {
        let quote = ChatReplyTo(messageID: RP.id(1), name: "다람쥐", kind: .text, preview: "먼저 온 말")
        let plain = RP.entry(5, body: "좋아요")
        let replied = RP.entry(5, body: "좋아요", replyTo: quote)
        let without = MessagePanelLayout.conversationContentHeight(lines: [.bubble(plain)])
        let with = MessagePanelLayout.conversationContentHeight(lines: [.bubble(replied)])
        #expect(with - without == ChatReplyLayout.quoteHeight)
    }

    // MARK: 그룹 대화방

    @Test(.gomokuDefaultsCleanup)
    func 그룹_답장은_원글_번호를_숫자로_싣고_ok_면_띠가_내린다() async throws {
        let host = "reply-room-ok-\(UUID().uuidString.prefix(6))".lowercased()
        let store = roomStore(host, messages: [G2.message(301, from: F.junho, name: "준호", body: "점심 뭐 먹어요")]) { call, _ in
            switch call.rpc {
            case "team_chat_send": return Reply(body: #"{"status":"ok","message_id":302}"#)
            case "team_chat_page": return Reply(body: G2.page([G2.message(301, from: F.junho, name: "준호", body: "점심 뭐 먹어요")]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        #expect(store.currentTeamID == F.teamA)
        let original = try #require(store.groupChat.messages.first)
        #expect(store.canReplyToGroupChat(original))
        store.startGroupChatReply(to: original)
        let shown = try #require(store.shownGroupChatReply)
        #expect(ChatReplyText.label(shown.quote) == ChatReplyText.label(mine: false, name: "준호"))
        store.groupChat.draft = "김밥이요"
        #expect(await store.sendGroupChatDraft())
        let send = try #require(calls(host, "team_chat_send").first)
        #expect((send.json["p_reply_to"] as? NSNumber)?.int64Value == 301, "보내기에 원글 번호가 없다: \(send.body)")
        #expect(store.groupChatReply == nil, "보냈는데 띠가 남았다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 그룹_가린_글에는_답장이_없고_답할_수_없으면_안내만() async throws {
        let host = "reply-room-gone-\(UUID().uuidString.prefix(6))".lowercased()
        let store = roomStore(host, messages: [G2.message(301, from: F.junho, name: "준호", body: "점심 뭐 먹어요"),
                                               G2.message(302, from: F.junho, name: "준호", body: nil, hidden: true)]) { call, _ in
            call.rpc == "team_chat_send" ? Reply(body: #"{"status":"reply_unavailable"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        let hidden = try #require(store.groupChat.messages.first { $0.messageId == 302 })
        #expect(!store.canReplyToGroupChat(hidden), "가린 글에 [답장]이 섰다")
        store.startGroupChatReply(to: try #require(store.groupChat.messages.first))
        store.groupChat.draft = "김밥이요"
        #expect(await store.sendGroupChatDraft() == false)
        #expect(store.groupChat.notice == ChatReplyText.unavailable)
        #expect(store.groupChatReply == nil)
        #expect(store.groupChat.draft == "김밥이요", "글이 안 들어갔는데 쓴 글이 지워졌다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 그룹_읽기의_reply_to_가_말풍선의_원글이_된다() {
        let alive = F.decode(GroupChatMessage.self, replyMessage(310, replyTo: 301))
        #expect(alive.reply?.messageID == "301")
        #expect(ChatReplyText.label(alive.reply!) == ChatReplyText.label(mine: false, name: "민지"))
        let gone = F.decode(GroupChatMessage.self, replyMessage(311, replyTo: 0, gone: true))
        #expect(gone.reply?.gone == true)
        #expect(ChatReplyText.preview(gone.reply!) == ChatReplyText.gone)
    }

    // MARK: 화면 조각 — 높이 예산 · 두 모드 같은 구성

    @Test(.gomokuDefaultsCleanup)
    func 띠와_원글_부분은_높이_예산_안이고_두_모드_크기가_같다() throws {
        let quote = ChatReplyTo(messageID: "1", name: "다람쥐", kind: .text, preview: "오늘 회의는 세 시에 시작합니다. 자료는 미리 올려 두었어요")
        var sizes: [String: [CGSize]] = [:]
        for dark in [true, false] {
            let strip = try #require(PopoverGiftScreensTests.bitmap(ChatReplyStrip(quote: quote, onCancel: {}).frame(width: 300), dark: dark))
            let inBubble = try #require(PopoverGiftScreensTests.bitmap(
                ChatReplyQuote(quote: quote, isMine: true).padding(.top, ChatBubbleTextLayout.inset.height + 1).frame(width: 220), dark: dark))
            sizes["strip", default: []].append(strip.size)
            sizes["quote", default: []].append(inBubble.size)
        }
        #expect(sizes["strip"]?[0] == sizes["strip"]?[1])
        #expect(sizes["quote"]?[0] == sizes["quote"]?[1])
        let strip = try #require(sizes["strip"]?.first)
        let quoteSize = try #require(sizes["quote"]?.first)
        #expect(strip.height == ChatReplyLayout.stripHeight)
        #expect(abs(quoteSize.height - ChatReplyLayout.quoteHeight) <= 1.5, "원글 부분 실제 높이 \(quoteSize.height) — 추정과 다르다")
    }

    @Test(.gomokuDefaultsCleanup)
    func 답장_화면_그림_두_모드() async throws {
        let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
        // 1:1 — 받은 답장(원글 살아 있음) · 내 답장(사라진 원글) · 띠.
        let host = "reply-shot-dm-\(UUID().uuidString.prefix(6))".lowercased()
        let entries = [
            RP.entry(1, body: "오늘 회의는 세 시에 시작합니다"),
            RP.entry(2, mine: true, body: "네 확인했어요",
                     replyTo: ChatReplyTo(messageID: RP.id(1), name: "다람쥐", kind: .text, preview: "오늘 회의는 세 시에 시작합니다")),
            RP.entry(3, body: "자료도 봐 주세요",
                     replyTo: ChatReplyTo(messageID: nil, name: "다람쥐", gone: true)),
        ]
        let store = dmStore(host, entries: entries)
        defer { groupScreenStopLoops(store) }
        store.startMessageReply(to: dmEntry(store, 3))
        #expect(store.shownMessageReply != nil)
        for dark in [true, false] {
            let view = CheckMessageView(store: store, rendersPlainTextEditor: true, clipsOverflowInsteadOfScroll: true, now: RP.now, onBack: {})
                .frame(width: 316, height: 520, alignment: .top)
                .background(Color.black.opacity(0.85))
            let rep = try #require(PopoverGiftScreensTests.bitmap(view, dark: dark))
            #expect(rep.size.height == 520)
            if let dir {
                try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                try #require(rep.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("reply-dm-\(dark ? "dark" : "light").png"))
            }
        }
        // 그룹 — 받은 답장 · 내 답장 · 띠.
        let roomHost = "reply-shot-room-\(UUID().uuidString.prefix(6))".lowercased()
        let room = roomStore(roomHost, messages: [
            G2.message(301, from: F.minji, name: "민지", body: "오늘 회의는 세 시에 시작합니다"),
            replyMessage(302, replyTo: 301, body: "저는 조금 늦어요"),
            replyMessage(303, replyTo: 301, mine: true, body: "네 확인했어요"),
        ])
        defer { groupScreenStopLoops(room) }
        room.startGroupChatReply(to: try #require(room.groupChat.messages.first { $0.messageId == 302 }))
        #expect(room.shownGroupChatReply != nil)
        let height = GroupChatLayout.listHeight(extraChromeHeight: 0) + GroupChatLayout.composerHeight + GroupChatLayout.spacing
        for dark in [true, false] {
            let view = GroupChatContent(store: room)
                .environment(\.groupPlainFieldPreview, true)
                .frame(width: 360, height: height, alignment: .top)
                .background(Color.black.opacity(0.85))
            let rep = try #require(PopoverGiftScreensTests.bitmap(view, dark: dark))
            if let dir {
                try #require(rep.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("reply-room-\(dark ? "dark" : "light").png"))
            }
        }
    }
}
