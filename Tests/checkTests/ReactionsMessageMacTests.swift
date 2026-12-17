import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔이모지 반응 · 맥 0.4.6 · 12-08〕 1:1 반응 — 안드로이드 판 13 정본 · 아이폰 1.0.25 `MessageReactionStore`(8c6ec234)를 옮긴 갈래.
//  · 문: 그룹과 같은 `chat_reactions` ∧ group 모드. 꺼져 있으면 `message_reactions` 를 묻지도 않는다.
//  · 읽기: 열린 대화 최근 100개(한 번에 하나 · 또 부르면 끝난 뒤 한 번 더) · 지난 쪽 id · 실시간 `message_reaction`(take_pokes 로 새지 않음).
//  · 누르기: 바로 칠함 → 답의 칩 · 실패면 되돌리고 `messageNotice` 한 줄 · 404/not_enabled = 이번 로그인 닫힘 · 한 말에 왕복 하나.
//  · 늦게 온 읽기는 날아가는 말 · 그 뒤에 손댄 말을 덮지 않는다(답을 적을 때도 시계가 오른다 — 아이폰 판의 구멍).
//  · 보낼 수 없는 사이(차단 · 읽기만 · 탈퇴)는 메뉴 · 누르기 없음, 칩은 그린다. 상대를 바꾸거나 닫으면 비우고 로그아웃이면 닫힘까지 걷는다.
// 창은 띄우지 않는다.

private typealias Reply = GroupStoreStubProtocol.Reply

private enum MX {
    static let peer = "6f1c2d3e-0000-4000-8000-00000000a001"
    static let other = "6f1c2d3e-0000-4000-8000-00000000a002"
    static let now = Date()

    static func boot(reactions: Bool = true, mode: String = "group") -> AppBootstrap {
        GroupScreensFixture.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"release":null,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"chat_reactions":\#(reactions)},"me":{},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func id(_ n: Int) -> String { String(format: "aa00bb00-0000-4000-8000-%012d", n) }

    static func entry(_ n: Int, peer: String = MX.peer, mine: Bool = false, canSend: Bool? = nil, peerDeleted: Bool? = nil) -> MessageHistoryEntry {
        var e = MessageHistoryEntry(id: id(n), peerUserID: peer, peerName: "상대", peerAvatarURL: nil, body: "말 \(n)",
                                    createdAt: now.addingTimeInterval(Double(n - 100) * 60), isMine: mine)
        e.canSend = canSend
        e.peerDeleted = peerDeleted
        return e
    }

    static func rows(_ list: [(String, Int, Bool)]) -> String {
        list.map { #"{"key":"\#($0.0)","count":\#($0.1),"mine":\#($0.2)}"# }.joined(separator: ",")
    }

    /// `message_reactions` 답 — [(말 번호, 반응)].
    static func read(_ items: [(Int, [(String, Int, Bool)])], status: String = "ok") -> Reply {
        let body = items.map { #"{"message_id":"\#(id($0.0).uppercased())","reactions":[\#(rows($0.1))]}"# }.joined(separator: ",")
        return Reply(body: #"{"status":"\#(status)","items":[\#(body)]}"#)
    }

    static func react(_ status: String = "ok", _ list: [(String, Int, Bool)] = []) -> Reply {
        Reply(body: #"{"status":"\#(status)","reactions":[\#(rows(list))]}"#)
    }
}

@MainActor
private func dmStore(_ host: String, bootstrap: AppBootstrap? = MX.boot(), entries: [MessageHistoryEntry] = (1...3).map { MX.entry($0) },
                     function: String = #function,
                     handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    store.isMenuPresented = true
    store.messageHistory = entries
    store.isMessagePanelVisible = true
    store.selectMessagePeer(MX.peer)
    return store
}

@MainActor
private func chips(_ store: WorkTimerStore, _ n: Int) -> [String] {
    store.messageReactions.chips[MX.id(n)]?.map { "\($0.kind.rawValue)\($0.count)\($0.mine ? "*" : "")" } ?? []
}

@MainActor
private func entry(_ store: WorkTimerStore, _ n: Int) -> MessageHistoryEntry {
    store.selectedConversationMessages.first { $0.id == MX.id(n) }!
}

/// 스텁 처리기(불러오는 스레드)에서 세는 수.
private final class MXCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
}

private func bodies(_ host: String, _ rpc: String) -> [String] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == rpc }.map(\.body)
}

@MainActor
private func waitFor(_ condition: () -> Bool) async {
    for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

private func subscribed() -> RealtimeLink {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var link = RealtimeLink(transportAvailable: true)
    _ = link.apply(.signedIn(accessToken: "tok"), now: t0, jitter: { $0 })
    _ = link.apply(.transport(.joined), now: t0, jitter: { $0 })
    return link
}

/// 소스 한 파일(쪼갠 파일은 부르는 쪽이 `CheckCoreSourceLayout.joinedSplitSource` 로 이어 읽어 `stripped` 에 넘긴다).
private func source(_ name: String) throws -> String {
    try stripped(CheckCoreSourceLayout.joinedSplitSource(name))
}

private func stripped(_ raw: String) -> String {
    // 주석을 걷고 공백을 한 칸으로(계약 문자열이 주석에서 맞아 초록이 되지 않게).
    let code = raw.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
        if let r = line.range(of: "//"), !line[..<r.lowerBound].contains("\"") { return line[..<r.lowerBound] }
        return line
    }.joined(separator: " ")
    return code.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
}

@Suite("반응 맥 — 1:1 메시지", .serialized)
@MainActor
struct ReactionsMessageMacTests {

    @Test("문 — 켜지면 읽고 누른다, 꺼지거나 legacy 면 요청 0 · 메뉴 없음")
    func gate() async {
        let on = dmStore("mx-gate-on") { call, _ in call.rpc == "message_reactions" ? MX.read([(2, [("heart", 1, false)])]) : nil }
        defer { groupScreenStopLoops(on) }
        #expect(on.canReactToMessage(entry(on, 1)))
        await on.refreshOpenMessageReactions()
        #expect(chips(on, 2) == ["heart1"])
        for (label, boot) in [("off", MX.boot(reactions: false)), ("legacy", MX.boot(mode: "legacy")), ("none", nil)] as [(String, AppBootstrap?)] {
            let host = "mx-gate-\(label)"
            let store = dmStore(host, bootstrap: boot)
            defer { groupScreenStopLoops(store) }
            #expect(!store.canReactToMessage(entry(store, 1)), "\(label): 문이 닫혔는데 메뉴가 선다")
            await store.refreshOpenMessageReactions()
            store.scheduleOpenMessageReactionsRefresh()
            #expect(await store.reactToMessage(entry(store, 1), kind: .heart) == false)
            try? await Task.sleep(for: .milliseconds(60))
            #expect(bodies(host, "message_reactions").isEmpty && bodies(host, "message_react").isEmpty, "\(label): 닫힌 문으로 서버를 물었다")
        }
    }

    @Test("읽기 — 열린 대화의 말 id 를 상대와 함께 묻고, 돌려주지 않은 말의 칩은 지운다")
    func readRecent() async {
        let host = "mx-read"
        let round = MXCounter()
        let store = dmStore(host) { call, _ in
            guard call.rpc == "message_reactions" else { return nil }
            return round.next() == 1 ? MX.read([(1, [("heart", 2, true), ("laugh", 1, false)]), (3, [("check", 1, false)])])
                              : MX.read([(1, [("heart", 1, false)])])
        }
        defer { groupScreenStopLoops(store) }
        await store.refreshOpenMessageReactions()
        let first = bodies(host, "message_reactions").first ?? ""
        #expect(first.contains(#""p_peer":"\#(MX.peer)""#), "\(first)")
        #expect(first.contains(MX.id(1)) && first.contains(MX.id(2)) && first.contains(MX.id(3)), "\(first)")
        #expect(chips(store, 1) == ["heart2*", "laugh1"])
        #expect(chips(store, 3) == ["check1"])
        #expect(chips(store, 2).isEmpty)
        await store.refreshOpenMessageReactions()
        #expect(chips(store, 1) == ["heart1"])
        #expect(chips(store, 3).isEmpty, "돌려주지 않은 말의 칩이 남았다")
        #expect(store.messageReactions.chips[MX.id(3)] == nil, "빈 칩을 열쇠로 남겼다")
    }

    @Test("읽기 — 최근 100개만 · 지난 쪽 id 는 100개씩 나눠 묻는다")
    func readLimits() async {
        let host = "mx-limit"
        let store = dmStore(host, entries: (1...130).map { MX.entry($0) }) { call, _ in
            call.rpc == "message_reactions" ? MX.read([]) : nil
        }
        defer { groupScreenStopLoops(store) }
        await store.refreshOpenMessageReactions()
        let recent = bodies(host, "message_reactions").first ?? ""
        #expect(!recent.contains(MX.id(30)) && recent.contains(MX.id(31)) && recent.contains(MX.id(130)), "최근 100개가 아니다")
        await store.refreshMessageReactions(peerID: MX.peer, ids: (1...250).map { MX.id($0) })
        let paged = bodies(host, "message_reactions").dropFirst()
        #expect(paged.count == 3, "지난 쪽 250개를 100개씩 나누지 않았다: \(paged.count)")
    }

    @Test("읽기 — 날아가는 동안 또 부르면 하나로 기다렸다 끝난 뒤 한 번 더")
    func readCoalesces() async {
        let host = "mx-again"
        let store = dmStore(host) { call, _ in
            guard call.rpc == "message_reactions" else { return nil }
            Thread.sleep(forTimeInterval: 0.15)
            return MX.read([])
        }
        defer { groupScreenStopLoops(store) }
        let first = Task { await store.refreshOpenMessageReactions() }
        await waitFor { store.messageReactions.recentReading }
        for _ in 0..<4 { await store.refreshOpenMessageReactions() }
        await first.value
        #expect(bodies(host, "message_reactions").count == 2, "겹친 읽기를 묶지 못했다: \(bodies(host, "message_reactions").count)")
    }

    @Test("누르기 — 바로 칠하고 답의 칩으로 바꾼다 · 한 말에 왕복 하나")
    func reactPaintsThenApplies() async {
        let host = "mx-react"
        let store = dmStore(host) { call, _ in
            guard call.rpc == "message_react" else { return nil }
            Thread.sleep(forTimeInterval: 0.2)
            return MX.react("ok", [("heart", 2, true)])
        }
        defer { groupScreenStopLoops(store) }
        let task = store.tapMessageReactionChip(entry(store, 2), kind: .heart)
        await waitFor { !chips(store, 2).isEmpty }
        #expect(chips(store, 2) == ["heart1*"], "누르자마자 칠하지 않았다")
        #expect(!store.canReactToMessage(entry(store, 2)), "날아가는 말을 또 누를 수 있다")
        #expect(store.tapMessageReactionChip(entry(store, 2), kind: .laugh) == nil)
        #expect(await task?.value == true)
        #expect(chips(store, 2) == ["heart2*"])
        let body = bodies(host, "message_react")
        #expect(body.count == 1)
        #expect(body.first?.contains(#""p_message_id":"\#(MX.id(2))""#) == true && body.first?.contains(#""p_on":true"#) == true, "\(body)")
    }

    @Test("누르기 — 내 칩을 누르면 뗀다(p_on false)")
    func tapMineRemoves() async {
        let host = "mx-off"
        let store = dmStore(host) { call, _ in
            switch call.rpc {
            case "message_reactions": return MX.read([(1, [("wow", 1, true)])])
            case "message_react": return MX.react("ok", [])
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        await store.refreshOpenMessageReactions()
        #expect(await store.reactToMessage(entry(store, 1), kind: .wow))
        #expect(bodies(host, "message_react").first?.contains(#""p_on":false"#) == true)
        #expect(chips(store, 1).isEmpty)
    }

    @Test("실패 — 되돌리고 한 줄 · 404/not_enabled 면 이번 로그인 닫힘")
    func failures() async {
        let cases: [(String, ChatReactionOutcome)] = [("flood_x", .flood(retryAfterSeconds: nil)), ("not_found", .notFound), ("suspended", .suspended)]
        for (status, outcome) in cases {
            let host = "mx-fail-\(status)"
            let store = dmStore(host) { call, _ in
                switch call.rpc {
                case "message_reactions": return MX.read([(1, [("sad", 3, false)])])
                case "message_react": return status == "flood_x" ? MX.react("flood") : MX.react(status)
                default: return nil
                }
            }
            defer { groupScreenStopLoops(store) }
            await store.refreshOpenMessageReactions()
            #expect(await store.reactToMessage(entry(store, 1), kind: .sad) == false)
            #expect(chips(store, 1) == ["sad3"], "\(status): 되돌리지 않았다")
            #expect(store.messageNotice == ChatReactionNotice.text(outcome, on: true), "\(status): \(String(describing: store.messageNotice))")
            #expect(!store.messageReactions.closed)
        }
        let missing = dmStore("mx-fail-404")
        defer { groupScreenStopLoops(missing) }
        #expect(await missing.reactToMessage(entry(missing, 1), kind: .heart) == false)
        #expect(missing.messageReactions.closed, "함수가 없는데 닫지 않았다")
        #expect(!missing.canReactToMessage(entry(missing, 1)))
        #expect(chips(missing, 1).isEmpty)
        let off = dmStore("mx-fail-off") { call, _ in call.rpc == "message_reactions" ? MX.read([], status: "not_enabled") : nil }
        defer { groupScreenStopLoops(off) }
        await off.refreshOpenMessageReactions()
        #expect(off.messageReactions.closed, "not_enabled 읽기에 닫지 않았다")
        // 읽기 함수가 없다(404) — 이번 로그인 동안 닫고 다시 묻지 않는다(망가뜨리기 R18 이 빠져나가던 곳).
        let readMissing = dmStore("mx-fail-read-404")
        defer { groupScreenStopLoops(readMissing) }
        await readMissing.refreshOpenMessageReactions()
        #expect(readMissing.messageReactions.closed, "읽기 함수가 없는데(404) 닫지 않았다")
        await readMissing.refreshOpenMessageReactions()
        #expect(bodies("mx-fail-read-404", "message_reactions").count == 1, "닫았는데 또 물었다")
    }

    @Test("경합 — 누르는 동안 띄운 읽기가 답보다 늦게 와도 답을 덮지 않는다")
    func staleReadKeepsAnswer() async {
        let host = "mx-race"
        let store = dmStore(host) { call, _ in
            switch call.rpc {
            case "message_react":
                Thread.sleep(forTimeInterval: 0.15)
                return MX.react("ok", [("heart", 1, true)])
            case "message_reactions":
                // 서버 쪽에서 반응이 적히기 전의 값(옛 칩 없음).
                Thread.sleep(forTimeInterval: 0.05)
                return MX.read([])
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        let press = store.tapMessageReactionChip(entry(store, 3), kind: .heart)
        await waitFor { store.messageReactions.inFlight.contains(MX.id(3)) }
        let read = Task { await store.refreshOpenMessageReactions() }
        #expect(await press?.value == true)
        await read.value
        #expect(chips(store, 3) == ["heart1*"], "늦게 온 읽기가 답을 덮었다: \(chips(store, 3))")
        await store.refreshOpenMessageReactions()
        #expect(chips(store, 3).isEmpty, "답 뒤에 시작한 읽기는 서버 값을 따라야 한다")
    }

    @Test("실시간 — message_reaction 은 take_pokes 로 새지 않고 열린 대화의 반응을 다시 읽는다")
    func realtimeSignal() async {
        let host = "mx-rt"
        let store = dmStore(host) { call, _ in
            switch call.rpc {
            case "message_reactions": return MX.read([(2, [("check", 1, false)])])
            case "take_pokes": return Reply(body: "[]")
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.realtime.link = subscribed()
        store.realtimeApply(.transport(.broadcast(event: RealtimeLinkConstants.messageReactionBroadcastEvent)))
        await waitFor { chips(store, 2) == ["check1"] }
        #expect(chips(store, 2) == ["check1"])
        #expect(bodies(host, "take_pokes").isEmpty, "message_reaction 이 drain 으로 샜다")
        #expect(WorkTimerStore.isMessageReaction(.transport(.broadcast(event: "message_reaction"))))
        #expect(!WorkTimerStore.isMessageReaction(.transport(.broadcast(event: "team_chat_update"))))

        let closedHost = "mx-rt-closed"
        let closed = dmStore(closedHost)
        defer { groupScreenStopLoops(closed) }
        closed.isMessagePanelVisible = false
        closed.realtime.link = subscribed()
        closed.realtimeApply(.transport(.broadcast(event: RealtimeLinkConstants.messageReactionBroadcastEvent)))
        try? await Task.sleep(for: .milliseconds(80))
        #expect(bodies(closedHost, "message_reactions").isEmpty, "대화가 닫혀 있는데 반응을 읽었다")
    }

    @Test("보낼 수 없는 사이 — 차단 · 읽기만 · 탈퇴면 메뉴 · 누르기 없음, 다른 상대의 말에도 없음")
    func blockedPeers() {
        let readOnly = dmStore("mx-ro", entries: [MX.entry(1), MX.entry(2, canSend: false)])
        defer { groupScreenStopLoops(readOnly) }
        #expect(!readOnly.canReactToMessage(entry(readOnly, 1)), "읽기만인 사이에 반응 메뉴가 선다")
        let gone = dmStore("mx-gone", entries: [MX.entry(1), MX.entry(2, peerDeleted: true)])
        defer { groupScreenStopLoops(gone) }
        #expect(!gone.canReactToMessage(entry(gone, 1)), "탈퇴한 상대에게 반응 메뉴가 선다")
        let hidden = dmStore("mx-hidden")
        defer { groupScreenStopLoops(hidden) }
        let target = entry(hidden, 1)
        hidden.blockHiddenPeerIDs = [MX.peer]
        #expect(!hidden.canReactToMessage(target), "차단한 상대에게 반응 메뉴가 선다")
        let fine = dmStore("mx-fine", entries: [MX.entry(1), MX.entry(2, peer: MX.other)])
        defer { groupScreenStopLoops(fine) }
        #expect(fine.canReactToMessage(entry(fine, 1)))
        #expect(!fine.canReactToMessage(MX.entry(2, peer: MX.other)), "열린 대화가 아닌 말에 반응 메뉴가 선다")
        #expect(fine.canReactToMessage(MX.entry(9, mine: true)), "내 말에도 반응은 단다(그룹과 같음)")
    }

    @Test("비우기 — 상대를 바꾸면 칩 · 고르개를 비우고, 로그아웃이면 닫힘까지 걷는다")
    func clearAndReset() async {
        let store = dmStore("mx-clear", entries: [MX.entry(1), MX.entry(2, peer: MX.other)]) { call, _ in
            call.rpc == "message_reactions" ? MX.read([(1, [("heart", 1, false)])]) : nil
        }
        defer { groupScreenStopLoops(store) }
        await store.refreshOpenMessageReactions()
        store.openMessageReactionPicker(entry(store, 1))
        #expect(store.messageReactionPickerEntry?.id == MX.id(1))
        store.selectMessagePeer(MX.other)
        #expect(store.messageReactions.chips.isEmpty && store.messageReactions.pickerID == nil, "앞사람의 칩이 남았다")
        store.messageReactions.closed = true
        store.clearMessageReactions()
        #expect(store.messageReactions.closed, "상대 바꾸기가 닫힘까지 걷었다")
        store.messageReactions.reset()
        #expect(!store.messageReactions.closed)
    }

    @Test("고르개 — 골라 누르고 닫힌다 · 보낼 수 없는 말이면 안 열린다")
    func picker() async {
        let host = "mx-picker"
        let store = dmStore(host) { call, _ in call.rpc == "message_react" ? MX.react("ok", [("laugh", 1, true)]) : nil }
        defer { groupScreenStopLoops(store) }
        store.openMessageReactionPicker(entry(store, 2))
        #expect(store.messageReactions.pickerID == MX.id(2))
        let task = store.pickMessageReaction(.laugh)
        #expect(store.messageReactions.pickerID == nil)
        #expect(await task?.value == true)
        #expect(chips(store, 2) == ["laugh1*"])
        store.blockHiddenPeerIDs = [MX.peer]
        store.openMessageReactionPicker(MX.entry(2))
        #expect(store.messageReactions.pickerID == nil, "보낼 수 없는 말에 고르개가 열렸다")
    }

    @Test("틀 높이 — 칩 줄만큼 대화 높이 추정이 자란다(줄바꿈 포함)")
    func heightEstimate() {
        let line = MessageConversationLine.bubble(MX.entry(1))
        let bare = MessagePanelLayout.conversationContentHeight(lines: [line])
        let one = [ChatReactionChip(kind: .heart, count: 1, mine: false)]
        let withOne = MessagePanelLayout.conversationContentHeight(lines: [line], reactions: [MX.id(1): one])
        #expect(withOne - bare == ChatReactionLayout.rowsHeight(one))
        #expect(ChatReactionLayout.rowsHeight(one) == ChatReactionLayout.gapAboveChips + ChatReactionLayout.chipHeight)
        let six = ChatReactionKind.allCases.map { ChatReactionChip(kind: $0, count: 1234, mine: false) }
        #expect(ChatReactionLayout.rowCount(six) >= 2, "넓은 칩 여섯이 한 줄로 셌다")
        #expect(ChatReactionLayout.rowsHeight([]) == 0)
        #expect(MessagePanelLayout.conversationContentHeight(lines: [line], reactions: [MX.id(2): one]) == bare, "다른 말의 칩을 셌다")
    }

    @Test("소스 — 행 메뉴 · 사진 메뉴 · 실시간 가로채기 · 지난 쪽 · 닫기 · 로그아웃이 한 곳씩")
    func sourceContracts() throws {
        let view = try source("CheckMessageView.swift")
        #expect(view.contains("leadingActions: bubbleLeadingActions"), "글 말풍선 메뉴에 [반응 달기]가 없다")
        // 답장하기(12-18) — 사진 메뉴에 [답장]도 같은 줄로 들어간다.
        #expect(view.contains("MessagePhotoBubble(entry: entry, photo: photo, context: photoContext, onReport: onReport, onReact: onOpenReactionPicker,"))
        #expect(view.contains("onReact: canReact?(entry) == true ? onReact.map"), "칩 누르기가 판정 한 곳을 안 지난다")
        #expect(view.contains("onOpenReactionPicker: canReact?(entry) == true ? onOpenReactionPicker.map"))
        #expect(view.contains("canReact: { store.canReactToMessage($0) }"))
        #expect(view.contains("reactions: store.messageReactions.chips)"), "틀 높이 추정이 칩을 안 센다")
        #expect(view.contains("ChatReactionPicker(mine: ChatReactionRules.mine(store.messageReactionChips(picked))"))
        let photo = try source("CheckMessagePhotoViews.swift")
        #expect(photo.contains("if let onReact { Button(ChatReactionText.react"))
        let realtime = try source("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("let messageReaction = Self.isMessageReaction(event) && effects.contains(.drain)"))
        #expect(realtime.contains("if messageReaction { scheduleOpenMessageReactionsRefresh() }"))
        let messages = try stripped(CheckCoreSourceLayout.joinedSplitSource("WorkTimerStoreMessages.swift"))
        #expect(messages.contains("evaluateMessageReadMarking() scheduleOpenMessageReactionsRefresh()"), "이력이 와도 반응을 안 읽는다")
        #expect(messages.components(separatedBy: "clearMessageReactions()").count - 1 == 2, "닫기 · 상대 바꾸기 두 곳에서 비워야 한다")
        let older = try source("WorkTimerStoreMessageOlder.swift")
        #expect(older.contains("refreshMessageReactions(peerID: peer, ids: reactionIDs)"), "지난 쪽 반응을 안 읽는다")
        let auth = try source("WorkTimerStoreAuth.swift")
        #expect(auth.contains("resetGroupState() messageReactions.reset()"), "로그아웃이 1:1 반응을 안 걷는다")
    }
}
