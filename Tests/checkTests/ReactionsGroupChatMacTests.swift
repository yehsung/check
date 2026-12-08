import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔이모지 반응 · 맥 0.4.6 · 12-08〕 그룹 대화방 반응 — 안드로이드 판 13 정본 · 아이폰 1.0.25(8c6ec234)와 같은 갈래.
//  · 문: 이번 실행 부트의 `chat_reactions` ∧ 그룹 모드. 꺼져도 실려 온 칩은 그린다(누르기 · 메뉴 · 누른 사람만 없음).
//  · 누르면 바로 칠함 → 답의 칩 · 실패면 되돌리고 한 줄 · not_enabled/404 = 이번 로그인 닫힘 · not_found = 그 글 다시 읽기 · not_member = 그룹 목록 다시.
//  · 한 글에 왕복 하나 · 날아가는 동안 다시 읽기가 칠한 칩을 덮지 않음.
//  · 누른 사람: 칩 우클릭일 때만 `team_chat_reaction_people` · 누른 칩 묶음 맨 위 · 실패면 [다시 불러오기].
// 창은 띄우지 않는다.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum RX {
    static func boot(reactions: Bool = true, mode: String = "group") -> AppBootstrap {
        F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"release":null,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"chat_reactions":\#(reactions)},"me":{},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    /// 글 하나 + 반응 줄(`[("heart",2,true)]`).
    static func message(_ id: Int, from: String = F.junho, name: String = "준호", body: String? = "안녕", hidden: Bool = false,
                        photo: Bool = false, reactions: [(String, Int, Bool)] = []) -> String {
        var json = G2.message(id, from: from, name: name, body: hidden ? nil : body, hidden: hidden, photo: photo)
        if !reactions.isEmpty {
            let rows = reactions.map { #"{"key":"\#($0.0)","count":\#($0.1),"mine":\#($0.2)}"# }.joined(separator: ",")
            json = String(json.dropLast()) + #","reactions":[\#(rows)]}"#
        }
        return json
    }

    static func reactReply(_ status: String = "ok", reactions: [(String, Int, Bool)] = [], retry: Int? = nil) -> Reply {
        let rows = reactions.map { #"{"key":"\#($0.0)","count":\#($0.1),"mine":\#($0.2)}"# }.joined(separator: ",")
        var fields = [#""status":"\#(status)""#, #""reactions":[\#(rows)]"#]
        if let retry { fields.append(#""retry_after_seconds":\#(retry)"#) }
        return Reply(body: "{\(fields.joined(separator: ","))}")
    }

    static func people(_ groups: [(String, Int, [(String, String)])]) -> Reply {
        let items = groups.map { group in
            let people = group.2.map { G2.person($0.0, $0.1) }.joined(separator: ",")
            return #"{"key":"\#(group.0)","count":\#(group.1),"people":[\#(people)]}"#
        }.joined(separator: ",")
        return Reply(body: #"{"status":"ok","message_id":1,"items":[\#(items)]}"#)
    }
}

@MainActor
private func reactStore(_ host: String, bootstrap: AppBootstrap? = RX.boot(), messages: [String], function: String = #function,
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
private func msg(_ store: WorkTimerStore, _ id: Int64) -> GroupChatMessage {
    store.groupChat.messages.first { $0.messageId == id }!
}

@MainActor
private func chips(_ store: WorkTimerStore, _ id: Int64) -> [String] {
    store.groupChatReactionChips(msg(store, id)).map { "\($0.kind.rawValue)\($0.count)\($0.mine ? "*" : "")" }
}

private func bodies(_ host: String, _ rpc: String) -> [String] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == rpc }.map(\.body)
}

@MainActor
private func waitFor(_ condition: () -> Bool) async {
    for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

@Suite("반응 맥 — 그룹 대화방", .serialized)
@MainActor
struct ReactionsGroupChatMacTests {

    @Test("문 — 켜지면 메뉴 · 칩 누르기, 꺼지거나 legacy 면 칩만 그린다")
    func gate() {
        let rows = [RX.message(1, reactions: [("heart", 2, false)])]
        let on = reactStore("rx-gate-on", messages: rows)
        defer { groupScreenStopLoops(on) }
        #expect(on.canReactGroupChatMessage(msg(on, 1)))
        #expect(chips(on, 1) == ["heart2"])
        for (label, boot) in [("off", RX.boot(reactions: false)), ("legacy", RX.boot(mode: "legacy")), ("none", nil)] as [(String, AppBootstrap?)] {
            let store = reactStore("rx-gate-\(label)", bootstrap: boot, messages: rows)
            defer { groupScreenStopLoops(store) }
            #expect(!store.canReactGroupChatMessage(msg(store, 1)), "\(label)")
            #expect(chips(store, 1) == ["heart2"], "꺼져도 칩은 그린다 — \(label)")
            #expect(store.tapGroupChatReactionChip(msg(store, 1), kind: .heart) == nil)
            store.openGroupChatReactionPicker(msg(store, 1))
            #expect(store.groupChat.reactionPickerID == nil)
            #expect(store.openGroupChatReactionPeople(msg(store, 1), focus: .heart) == nil)
        }
    }

    @Test("달 수 있는 글 — 서버 글 · 가린 글 아님 · 사진이면 이 방 사진만(이모티콘 · 글은 됨)")
    func whichMessages() {
        let store = reactStore("rx-which", messages: [
            RX.message(-4, from: F.me, name: "예성"), RX.message(2, hidden: true, reactions: [("heart", 1, false)]),
            RX.message(3, body: nil, photo: true), RX.message(5, body: "[아잉:기쁨]"),
        ])
        defer { groupScreenStopLoops(store) }
        #expect(!store.canReactGroupChatMessage(msg(store, -4)))
        #expect(!store.canReactGroupChatMessage(msg(store, 2)))
        #expect(chips(store, 2).isEmpty, "가린 글은 칩도 없다")
        #expect(store.canReactGroupChatMessage(msg(store, 3)))
        #expect(store.canReactGroupChatMessage(msg(store, 5)))
        // 다른 방 경로의 사진(그릴 수 없음)은 안 된다.
        var foreign = msg(store, 3)
        foreign.photo = F.decode(GroupChatPhoto.self, #"{"path":"\#(F.teamB)/\#(F.junho)/3b000000-0000-4000-8000-000000000003.jpg","width":8,"height":6}"#)
        #expect(!GroupChatReactionRules.canReact(foreign, photoDrawable: store.groupChatPhoto(for: foreign) != nil))
    }

    @Test("누르기 — 바로 칠하고 team_chat_react(p_key · p_on true) → 답의 칩을 글에 적는다")
    func reactPaintsThenApplies() async {
        let host = "rx-react"
        let store = reactStore(host, messages: [RX.message(10, reactions: [("heart", 2, false)])]) { call, _ in
            guard call.rpc == "team_chat_react" else { return nil }
            Thread.sleep(forTimeInterval: 0.15)
            return RX.reactReply(reactions: [("thumbs_up", 1, true), ("heart", 3, false)])
        }
        defer { groupScreenStopLoops(store) }
        let task = store.tapGroupChatReactionChip(msg(store, 10), kind: .thumbsUp)
        await waitFor { !bodies(host, "team_chat_react").isEmpty }
        #expect(chips(store, 10) == ["thumbs_up1*", "heart2"], "누르는 즉시 칠하지 않았다(표 차례 자리에)")
        #expect(!store.canReactGroupChatMessage(msg(store, 10)), "날아가는 동안 잠그지 않았다")
        #expect(await task?.value == true)
        let body = bodies(host, "team_chat_react").first ?? ""
        #expect(body.contains(#""p_team_id":"\#(F.teamA)""#) && body.contains(#""p_message_id":10"#)
                && body.contains(#""p_key":"thumbs_up""#) && body.contains(#""p_on":true"#))
        #expect(chips(store, 10) == ["thumbs_up1*", "heart3"], "답의 칩으로 바꾸지 않았다")
        #expect(store.groupChat.reactionPaint.isEmpty && store.groupChat.reactingIDs.isEmpty)
    }

    @Test("내 칩 누르기 = 뗌(p_on false) · 다른 칩 = 바꿈(앞의 내 반응 1 빼고)")
    func toggleAndSwitch() async {
        let host = "rx-toggle"
        let store = reactStore(host, messages: [RX.message(11, reactions: [("heart", 2, true)]),
                                                RX.message(12, reactions: [("heart", 1, true), ("sad", 1, false)])]) { call, _ in
            guard call.rpc == "team_chat_react" else { return nil }
            Thread.sleep(forTimeInterval: 0.1)
            return RX.reactReply("flood_test_never")
        }
        defer { groupScreenStopLoops(store) }
        let off = store.tapGroupChatReactionChip(msg(store, 11), kind: .heart)
        await waitFor { bodies(host, "team_chat_react").count == 1 }
        #expect(chips(store, 11) == ["heart1"])
        _ = await off?.value
        #expect(bodies(host, "team_chat_react").first?.contains(#""p_on":false"#) == true)
        let change = store.tapGroupChatReactionChip(msg(store, 12), kind: .sad)
        await waitFor { bodies(host, "team_chat_react").count == 2 }
        #expect(chips(store, 12) == ["sad2*"], "앞의 내 반응(하트 1)을 빼지 않았다")
        _ = await change?.value
        #expect(bodies(host, "team_chat_react").last?.contains(#""p_key":"sad""#) == true)
        #expect(bodies(host, "team_chat_react").last?.contains(#""p_on":true"#) == true)
    }

    @Test("실패 — 칠을 걷고 원래 칩 · 한 줄(달기 / 지우기 글이 다르다)")
    func failureReverts() async {
        let host = "rx-fail"
        let store = reactStore(host, messages: [RX.message(20, reactions: [("heart", 1, true)]), RX.message(21)]) { call, _ in
            call.rpc == "team_chat_react" ? Reply(status: 500, body: #"{"message":"boom"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        #expect(await store.reactGroupChatMessage(teamID: F.teamA, messageID: 21, kind: .wow) == false)
        #expect(chips(store, 21).isEmpty)
        #expect(store.groupReport.notice == GroupReportNotice(text: "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요", isError: true))
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 20, kind: .heart)
        #expect(chips(store, 20) == ["heart1*"])
        #expect(store.groupReport.notice?.text == "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(!store.groupChat.reactionsClosed)
    }

    @Test("함수 없음(404) — '지금은 반응을 달 수 없어요' · 이번 로그인 동안 닫힘(칩은 그림) · 로그아웃이면 다시 열림")
    func missingFunctionCloses() async {
        let host = "rx-404"
        let store = reactStore(host, messages: [RX.message(30, reactions: [("check", 1, false)])])
        defer { groupScreenStopLoops(store) }
        store.openGroupChatReactionPicker(msg(store, 30))
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 30, kind: .check)
        #expect(store.groupReport.notice?.text == "지금은 반응을 달 수 없어요")
        #expect(store.groupChat.reactionsClosed && !store.canReactGroupChatMessage(msg(store, 30)))
        #expect(store.groupChat.reactionPickerID == nil)
        #expect(chips(store, 30) == ["check1"])
        store.groupChat.reset()
        #expect(!store.groupChat.reactionsClosed)
    }

    @Test("상태값 — not_enabled 닫힘 · flood · suspended · blackout 글 · not_found 는 그 글 다시 읽기 · not_member 는 그룹 목록 다시")
    func statuses() async {
        let host = "rx-status"
        let store = reactStore(host, messages: (40...45).map { RX.message($0) }) { call, _ in
            switch call.rpc {
            case "team_chat_react":
                if call.body.contains(#""p_message_id":40"#) { return RX.reactReply("flood", retry: 5) }
                if call.body.contains(#""p_message_id":41"#) { return RX.reactReply("suspended") }
                if call.body.contains(#""p_message_id":42"#) { return RX.reactReply("blackout") }
                if call.body.contains(#""p_message_id":43"#) { return RX.reactReply("not_found") }
                if call.body.contains(#""p_message_id":44"#) { return RX.reactReply("not_member") }
                return RX.reactReply("not_enabled")
            case "team_chat_items": return Reply(body: #"{"status":"ok","items":[]}"#)
            case "team_mine": return Reply(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 40, kind: .heart)
        #expect(store.groupReport.notice?.text == "반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요")
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 41, kind: .heart)
        #expect(store.groupReport.notice?.text == MessageNoticeText.suspended)
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 42, kind: .heart)
        #expect(store.groupReport.notice?.text == MessageNoticeText.blackout)
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 43, kind: .heart)
        #expect(store.groupReport.notice?.text == "찾을 수 없는 글이에요")
        #expect(bodies(host, "team_chat_items").first?.contains(#""p_ids":[43]"#) == true)
        #expect(!store.groupChat.messages.contains { $0.messageId == 43 }, "돌려주지 않은 글을 빼지 않았다")
        let mineBefore = bodies(host, "team_mine").count
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 44, kind: .heart)
        #expect(store.groupReport.notice?.text == "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(bodies(host, "team_mine").count == mineBefore + 1, "not_member 에 그룹 목록을 다시 확인하지 않았다")
        #expect(!store.groupChat.reactionsClosed)
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 45, kind: .heart)
        #expect(store.groupChat.reactionsClosed)
    }

    @Test("날아가는 동안 다시 읽기가 글을 바꿔도 칠한 칩이 보인다")
    func reloadDoesNotOverwritePaint() async {
        let host = "rx-paint"
        let store = reactStore(host, messages: [RX.message(50, reactions: [("laugh", 1, false)])]) { call, _ in
            call.rpc == "team_chat_items"
                ? Reply(body: #"{"status":"ok","items":[\#(RX.message(50, reactions: [("laugh", 1, false), ("wow", 4, false)]))]}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.groupChat.reactingIDs = [50]
        store.groupChat.reactionPaint[50] = [ChatReactionChip(kind: .laugh, count: 2, mine: true)]
        await store.reloadGroupChatItems(teamID: F.teamA, ids: [50])
        #expect(msg(store, 50).reactionChips.count == 2, "다시 읽기가 글을 바꾸지 않았다(시험 전제)")
        #expect(chips(store, 50) == ["laugh2*"], "다시 읽기가 칠한 칩을 덮었다")
    }

    @Test("답보다 늦게 온 다시 읽기(누르는 동안 띄움)는 답의 칩을 덮지 않는다 · 그 뒤에 띄운 다시 읽기는 덮는다")
    func staleReloadKeepsAnswer() async {
        let host = "rx-race"
        let store = reactStore(host, messages: [RX.message(51, reactions: [("laugh", 1, false)])]) { call, index in
            switch call.rpc {
            case "team_chat_react":
                Thread.sleep(forTimeInterval: 0.2)
                return RX.reactReply(reactions: [("laugh", 2, true)])
            case "team_chat_items":
                // 첫 다시 읽기는 누르기 전 서버 값(낡음) · 둘째는 남이 더 누른 뒤의 새 값.
                return index == 0
                    ? Reply(body: #"{"status":"ok","items":[\#(RX.message(51, reactions: [("laugh", 1, false)]))]}"#)
                    : Reply(body: #"{"status":"ok","items":[\#(RX.message(51, reactions: [("laugh", 3, true)]))]}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        let react = store.tapGroupChatReactionChip(msg(store, 51), kind: .laugh)
        await waitFor { !bodies(host, "team_chat_react").isEmpty }
        let staleReload = Task { @MainActor in await store.reloadGroupChatItems(teamID: F.teamA, ids: [51]) }
        _ = await react?.value
        await staleReload.value
        #expect(chips(store, 51) == ["laugh2*"], "누르는 동안 띄운 다시 읽기가 답을 지웠다")
        await store.reloadGroupChatItems(teamID: F.teamA, ids: [51])
        #expect(chips(store, 51) == ["laugh3*"], "답 뒤에 띄운 다시 읽기가 서버 값을 못 넣었다")
    }

    @Test("한 글에 왕복 하나 — 날아가는 동안 같은 글을 또 누르면 안 보낸다")
    func oneRoundTripPerMessage() async {
        let host = "rx-once"
        let store = reactStore(host, messages: [RX.message(55)]) { call, _ in
            guard call.rpc == "team_chat_react" else { return nil }
            Thread.sleep(forTimeInterval: 0.15)
            return RX.reactReply(reactions: [("heart", 1, true)])
        }
        defer { groupScreenStopLoops(store) }
        let first = Task { @MainActor in await store.reactGroupChatMessage(teamID: F.teamA, messageID: 55, kind: .heart) }
        await Task.yield()
        #expect(await store.reactGroupChatMessage(teamID: F.teamA, messageID: 55, kind: .sad) == false)
        #expect(await first.value)
        #expect(bodies(host, "team_chat_react").count == 1)
    }

    @Test("고르개 — [반응 달기]로 열고, 고르면 닫고 보낸다 · 방을 닫으면 내린다")
    func picker() async {
        let host = "rx-picker"
        let store = reactStore(host, messages: [RX.message(60, reactions: [("wow", 1, true)])]) { call, _ in
            call.rpc == "team_chat_react" ? RX.reactReply(reactions: [("check", 1, true)]) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.openGroupChatReactionPicker(msg(store, 60))
        #expect(store.groupChatReactionPickerMessage?.messageId == 60)
        #expect(ChatReactionRules.mine(store.groupChatReactionChips(store.groupChatReactionPickerMessage!)) == .wow)
        let task = store.pickGroupChatReaction(.check)
        #expect(store.groupChat.reactionPickerID == nil)
        #expect(await task?.value == true)
        #expect(chips(store, 60) == ["check1*"])
        store.openGroupChatReactionPicker(msg(store, 60))
        store.groupChat.closeRoom()
        #expect(store.groupChat.reactionPickerID == nil)
    }

    @Test("누른 사람 — 칩 우클릭 때만 읽고, 누른 칩 묶음이 맨 위 · 덜 온 이름은 '외 N명' · 실패면 다시 불러오기")
    func people() async {
        let host = "rx-people"
        let store = reactStore(host, messages: [RX.message(70, reactions: [("heart", 3, false), ("check", 1, false)])]) { call, index in
            guard call.rpc == "team_chat_reaction_people" else { return nil }
            if index == 0 { return Reply(status: 500, body: "{}") }
            return RX.people([("heart", 3, [(F.minji, "민지"), (F.haneul, "하늘")]), ("check", 1, [(F.junho, "준호")])])
        }
        defer { groupScreenStopLoops(store) }
        #expect(bodies(host, "team_chat_reaction_people").isEmpty, "카드를 열기 전에 읽었다")
        await store.openGroupChatReactionPeople(msg(store, 70), focus: .check)?.value
        #expect(store.groupChat.reactionPeople?.phase == .failed)
        await store.retryGroupChatReactionPeople()?.value
        guard case .loaded(let groups)? = store.groupChat.reactionPeople?.phase else {
            Issue.record("다시 불러오기로 읽지 못했다")
            return
        }
        #expect(groups.map(\.kind) == [.check, .heart], "누른 칩 묶음이 맨 위가 아니다")
        #expect(groups.last?.hiddenCount == 1)
        #expect(ChatReactionText.others(groups.last!.hiddenCount) == "외 1명")
        #expect(ChatReactionText.peopleHeader(.heart, count: 3) == "❤️ 하트 3명")
        #expect(bodies(host, "team_chat_reaction_people").last?.contains(#""p_message_id":70"#) == true)
        store.closeGroupChatReactionPeople()
        #expect(store.groupChat.reactionPeople == nil)
    }

    @Test("말풍선 메뉴 — [반응 달기]가 [복사] 앞에 · 안 주면 지금 메뉴 그대로")
    func bubbleMenuLeading() {
        let view = ChatBubbleTextView.make()
        #expect(view.bubbleMenu().items.map(\.title) == [ChatBubbleMenuText.copy])
        var opened = 0
        view.leadingActions = [ChatBubbleMenuAction(title: ChatReactionText.react, symbol: GroupChatRowContextMenu.reactSymbol,
                                                    perform: { opened += 1 })]
        let menu = view.bubbleMenu()
        #expect(menu.items.map(\.title) == ["반응 달기", ChatBubbleMenuText.copy])
        guard let react = menu.items.first(where: { $0.title == "반응 달기" }) else { return }
        _ = react.target?.perform(react.action, with: react)
        #expect(opened == 1)
    }

    @Test("소스 — 행이 칩 · 메뉴 · 누른 사람을 스토어 판정에서 받는다 · 덮개 둘")
    func sourceContracts() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Sources/check/CheckGroupChatView.swift"), encoding: .utf8)
        let view = text.split(separator: "\n").map { line -> Substring in
            guard let range = line.range(of: "//") else { return line }
            return line[line.startIndex..<range.lowerBound]
        }.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(view.contains("reactionChips: store.groupChatReactionChips(message)"))
        #expect(view.contains("onOpenReactionPicker: store.canReactGroupChatMessage(message) ? { store.openGroupChatReactionPicker(message) } : nil"))
        #expect(view.contains("guard store.canReactGroupChatMessage(message) else { return nil }"))
        #expect(view.contains("ChatReactionPicker(mine: ChatReactionRules.mine(store.groupChatReactionChips(picked))"))
        #expect(view.contains("GroupChatReactionPeopleCard(sheet: sheet"))
        #expect(view.contains("leadingActions: bubbleLeadingActions"))
    }

    // 망가뜨리기(12-08)에서 빠져나간 셋 — 뗄 때의 not_member 글 · 누른 사람 카드의 not_enabled 닫힘 · 고르개가 누른 사람 카드를 내림.
    @Test("not_member 로 내 칩을 떼지 못하면 '지우지 못했어요' 글(다는 글이 아니다)")
    func notMemberOnRemoveSaysRemove() async {
        let host = "rx-notmember-off"
        let store = reactStore(host, messages: [RX.message(80, reactions: [("heart", 1, true)])]) { call, _ in
            switch call.rpc {
            case "team_chat_react": return RX.reactReply("not_member")
            case "team_mine": return Reply(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        await store.reactGroupChatMessage(teamID: F.teamA, messageID: 80, kind: .heart)
        #expect(bodies(host, "team_chat_react").first?.contains(#""p_on":false"#) == true, "내 칩 누르기가 떼기로 가지 않았다")
        #expect(store.groupReport.notice?.text == ChatReactionText.removeFailed)
        #expect(chips(store, 80) == ["heart1*"], "실패했는데 되돌리지 않았다")
    }

    @Test("누른 사람 카드 — not_enabled 면 이번 로그인 동안 반응을 닫고 카드를 내린다")
    func peopleNotEnabledCloses() async {
        let host = "rx-people-off"
        let store = reactStore(host, messages: [RX.message(81, reactions: [("heart", 2, false)])]) { call, _ in
            call.rpc == "team_chat_reaction_people" ? Reply(body: #"{"status":"not_enabled"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        await store.openGroupChatReactionPeople(msg(store, 81), focus: nil)?.value
        #expect(store.groupChat.reactionsClosed, "not_enabled 에 닫지 않았다")
        #expect(store.groupChat.reactionPeople == nil)
        #expect(store.groupReport.notice?.text == ChatReactionText.unavailable)
    }

    @Test("고르개를 열면 떠 있던 누른 사람 카드는 내린다(카드 둘이 겹치지 않는다)")
    func pickerClosesPeople() async {
        let host = "rx-picker-people"
        let store = reactStore(host, messages: [RX.message(82, reactions: [("heart", 2, false)])]) { call, _ in
            call.rpc == "team_chat_reaction_people" ? RX.people([("heart", 2, [(F.minji, "민지"), (F.haneul, "하늘")])]) : nil
        }
        defer { groupScreenStopLoops(store) }
        await store.openGroupChatReactionPeople(msg(store, 82), focus: .heart)?.value
        #expect(store.groupChat.reactionPeople != nil)
        store.openGroupChatReactionPicker(msg(store, 82))
        #expect(store.groupChat.reactionPeople == nil, "고르개를 열었는데 누른 사람 카드가 남았다")
        #expect(store.groupChat.reactionPickerID != nil)
    }
}
