import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 2026-12-05 대표 "지난 대화 더보기 버튼을 없애고 … 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩" ·
// 맥 몫 결재 #d_omR2QnNVqnc0 "맥도 폰처럼 위로 올리면 저절로 불러오게 바꾸기".
// 1:1 대화와 그룹 대화방에서 단추가 없어지고, 맨 위에 닿거나(올릴 수 없을 만큼 짧으면 열 때) 지난 쪽을 저절로 받는다.
//
// 화면 시험은 창을 화면에 올리지 않는다(테두리 없는 창 · orderFront 없음 — 배치와 스크롤만 돈다). 스크롤은 코드로 옮긴다.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias GReply = GroupStoreStubProtocol.Reply
private typealias Fx = MessageReadFixture

// MARK: - 규칙(순수)

@Suite("지난 대화 저절로 받기 — 규칙")
struct ChatOlderAutoLoadRuleTests {
    @Test("처음 측정이 맨 위여도 부르지 않는다 · 맨 위에서 멀어진 뒤 닿을 때 한 번 · 머무는 동안은 다시 안 부른다")
    func scrolledArmsOnlyAfterLeavingTop() {
        var rule = ChatOlderAutoLoad()
        func at(_ distance: CGFloat, _ canLoad: Bool = true) -> Bool { rule.scrolled(distanceFromTop: distance, canLoad: canLoad) }
        let opened = at(0)
        #expect(!opened, "열자마자(바닥으로 보내기 전 측정) 불렀다")
        let away = at(500)
        #expect(!away)
        #expect(rule.armed)
        let reached = at(12)
        #expect(reached)
        let stay = at(0)
        #expect(!stay, "맨 위에 머무는 동안 또 불렀다")
        let pulled = at(-14)
        #expect(!pulled, "맨 위에서 더 당긴 것(탄성)을 새로 닿은 것으로 쳤다")
        // 닿은 뒤 저절로 밀린 만큼(실측 58pt) · 살짝 내린 것은 다시 켜지 않는다.
        let nudged = at(60)
        let nudgedBack = at(4)
        #expect(!nudged && !nudgedBack, "맨 위 근처에서 살짝 움직였을 뿐인데 또 불렀다")
        #expect(!rule.armed)
        let down = at(300)
        #expect(!down)
        let again = at(ChatOlderAutoLoad.nearTopThreshold)
        #expect(again, "내렸다 다시 올렸는데 안 불렀다")
    }

    @Test("받을 수 없는 동안(받는 중 · 끝) 맨 위에 닿으면 켜 둔 채 기다린다")
    func cannotLoadKeepsArm() {
        var rule = ChatOlderAutoLoad()
        _ = rule.scrolled(distanceFromTop: 400, canLoad: false)
        let blocked = rule.scrolled(distanceFromTop: 0, canLoad: false)
        #expect(!blocked)
        #expect(rule.armed)
        let fired = rule.scrolled(distanceFromTop: 0, canLoad: true)
        #expect(fired)
    }

    @Test("다 들어가 올릴 수 없는 대화 — 열쇠(상대 · 줄 수)마다 한 번 · 받을 수 없으면 열쇠를 쓰지 않는다")
    func fitsOncePerKey() {
        var rule = ChatOlderAutoLoad()
        let busy = rule.fits(key: "a#3", canLoad: false)
        let first = rule.fits(key: "a#3", canLoad: true)
        let same = rule.fits(key: "a#3", canLoad: true)
        let grown = rule.fits(key: "a#9", canLoad: true)
        let otherPeer = rule.fits(key: "b#9", canLoad: true)
        #expect(!busy)
        #expect(first)
        #expect(!same, "줄이 안 늘었는데 또 불렀다(헛조회 고리)")
        #expect(grown, "줄이 늘어도 아직 다 들어가는데 안 불렀다")
        #expect(otherPeer, "다른 상대인데 안 불렀다")
    }

    @Test("1:1 맨 위 줄 — 단추가 없다: 더 있으면 빈자리 · 누를 수 있는 것은 [다시 시도]뿐 · 맨 위에서 받는 것은 빈자리와 실패")
    func rowStates() {
        #expect(!MessageOlderRowState.idle.isTappable && MessageOlderRowState.failed.isTappable)
        #expect(!MessageOlderRowState.loading.isTappable && !MessageOlderRowState.end.isTappable)
        #expect(MessageOlderRowState.idle.loadsOnReachingTop && MessageOlderRowState.failed.loadsOnReachingTop)
        #expect(!MessageOlderRowState.loading.loadsOnReachingTop && !MessageOlderRowState.end.loadsOnReachingTop)
        #expect(GroupChatCopy.olderLoading == "이전 글을 불러오는 중…")
        #expect(GroupChatCopy.olderFailed == "이전 글을 못 불러왔어요 · 다시 시도")
    }

    @Test("소스 — 두 화면 어디에도 '더 보기' 단추가 없다")
    func noLoadMoreButtonsInSource() throws {
        let sources = try V0325TooltipTests.strippedSources()
        let message = try #require(sources["CheckMessageView.swift"])
        let group = try #require(sources["CheckGroupChatView.swift"])
        #expect(!message.contains("olderButtonTitle"), "1:1 대화가 [이전 대화 더 보기] 글자를 쓴다")
        #expect(!group.contains("GroupChatCopy.older)") && !group.contains("GroupChatCopy.older,"), "대화방이 [이전 글 더 보기] 단추를 쓴다")
        #expect(!group.contains("loadingOlder ? GroupChatCopy.loading"), "대화방에 옛 단추 모양이 남았다")
        #expect(message.contains("olderAuto.scrolled(distanceFromTop: -frame.minY"))
        #expect(group.contains("olderAuto.scrolled(distanceFromTop: -frame.minY"))
    }
}

// MARK: - 화면 밖 창(보이지 않는다)

@MainActor
private final class HiddenHost {
    let window: NSWindow
    let host: NSHostingView<AnyView>

    init(_ view: AnyView, width: CGFloat, height: CGFloat) {
        _ = NSApplication.shared
        host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        settle(0.2)
    }

    func settle(_ seconds: Double = 0.15) {
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(seconds / 3))
        }
        host.layoutSubtreeIfNeeded()
    }

    func close() {
        window.contentView = nil
        window.close()
    }

    /// 가장 바깥 쪽에서 처음 만나는 스크롤 뷰(대화 목록).
    func scrollView() -> NSScrollView? { Self.first(in: host) }

    private static func first(in root: NSView) -> NSScrollView? {
        if let match = root as? NSScrollView { return match }
        for child in root.subviews {
            if let match = first(in: child) { return match }
        }
        return nil
    }
}

@MainActor
private func offsetFromTop(_ scrollView: NSScrollView) -> CGFloat {
    let clip = scrollView.contentView
    guard let document = scrollView.documentView else { return 0 }
    return document.isFlipped ? clip.bounds.minY : document.frame.height - clip.bounds.maxY
}

@MainActor
private func distanceFromBottom(_ scrollView: NSScrollView) -> CGFloat {
    let clip = scrollView.contentView
    guard let document = scrollView.documentView else { return 0 }
    return document.isFlipped ? document.frame.height - clip.bounds.maxY : clip.bounds.minY
}

/// 맨 위에서 `fromTop` pt 아래로 옮긴다(0 = 맨 위).
@MainActor
private func scroll(_ scrollView: NSScrollView, fromTop: CGFloat) {
    guard let document = scrollView.documentView else { return }
    let clip = scrollView.contentView
    let maxOffset = max(0, document.frame.height - clip.bounds.height)
    let offset = min(max(0, fromTop), maxOffset)
    let y = document.isFlipped ? offset : maxOffset - offset
    clip.scroll(to: NSPoint(x: 0, y: y))
    scrollView.reflectScrolledClipView(clip)
}

@MainActor
private func scrollToBottom(_ scrollView: NSScrollView) {
    scroll(scrollView, fromTop: .greatestFiniteMagnitude)
}

@MainActor
private final class CallCounter {
    var count = 0
}

private func entry(_ id: String, _ body: String, at date: Date) -> MessageHistoryEntry {
    MessageHistoryEntry(
        id: id, peerUserID: Fx.peerA, peerName: "민수", peerAvatarURL: nil, body: body,
        createdAt: date, isMine: false, readByPeer: nil, isUnread: false
    )
}

// MARK: - 1:1 대화 뷰

@MainActor
@Suite("지난 대화 저절로 받기 — 1:1 대화 화면", .serialized)
struct ChatOlderAutoLoadMessageViewTests {
    private let width = MessagePanelLayout.contentWidth
    private let height: CGFloat = 200

    private func view(_ entries: [MessageHistoryEntry], row: MessageOlderRowState?, fits: Bool = false,
                      counter: CallCounter, now: Date) -> AnyView {
        AnyView(
            MessageConversationView(
                items: MessageThreadBuilder.timeline(entries, now: now),
                peerUserID: Fx.peerA,
                lastMessageID: entries.last?.id,
                readReceiptsAvailable: true,
                olderRow: row,
                onLoadOlder: { counter.count += 1 },
                fitsWithoutScrolling: fits
            )
            .frame(width: width, height: height, alignment: .top)
            .background(CheckTheme.background)
        )
    }

    @Test("열면 바닥이고 받지 않는다 · 위로 올려 맨 위에 닿으면 한 번 · 맨 위에 머물면 더 안 부른다 · 끝이면 안 부른다 · 내렸다 올리면 또")
    func scrollToTopLoadsOnce() throws {
        let now = Date()
        let entries = (0..<30).map { entry("h\($0)", "오늘 이야기 \($0) 번째 줄이에요", at: now.addingTimeInterval(TimeInterval(-3_000 + $0 * 60))) }
        let counter = CallCounter()
        let screen = HiddenHost(view(entries, row: .idle, counter: counter, now: now), width: width, height: height)
        defer { screen.close() }
        let scrollView = try #require(screen.scrollView(), "대화 안에 스크롤 뷰가 없다")
        #expect(distanceFromBottom(scrollView) < 30, "전제: 열면 바닥이다(\(distanceFromBottom(scrollView))pt)")
        #expect(offsetFromTop(scrollView) > 300, "전제: 화면보다 긴 대화다")
        #expect(counter.count == 0, "열자마자 지난 대화를 받았다(바닥에서 읽던 자리가 끌려간다)")

        // 중간까지 올린 것은 닿은 것이 아니다.
        scroll(scrollView, fromTop: 200)
        screen.settle()
        #expect(counter.count == 0, "맨 위에 닿기 전에 받았다")

        scroll(scrollView, fromTop: 0)
        screen.settle()
        #expect(counter.count == 1, "맨 위에 닿았는데 안 받았다")
        scroll(scrollView, fromTop: 8)
        screen.settle()
        scroll(scrollView, fromTop: 0)
        screen.settle()
        #expect(counter.count == 1, "맨 위에 머무는 동안 또 불렀다(헛조회)")

        // 서버가 '더 없다'고 했다 — 내렸다 올려도 안 부른다. (상태는 바닥에서 바꾼다 — 맨 위에서 바꾸면 그 순간의 측정이 판정에 섞인다.)
        scrollToBottom(scrollView)
        screen.settle()
        screen.host.rootView = view(entries, row: .end, counter: counter, now: now)
        screen.settle()
        scroll(scrollView, fromTop: 0)
        screen.settle()
        #expect(counter.count == 1, "끝인데 또 불렀다")

        // 실패한 대화 — 내렸다 다시 올리면 또 받는다(사람이 다시 올린 것이 곧 다시 시도다).
        scrollToBottom(scrollView)
        screen.settle()
        screen.host.rootView = view(entries, row: .failed, counter: counter, now: now)
        screen.settle()
        #expect(counter.count == 1, "바닥에서 상태만 바뀌었는데 불렀다")
        scroll(scrollView, fromTop: 0)
        screen.settle()
        #expect(counter.count == 2, "실패 뒤 내렸다 다시 올렸는데 안 받았다")
    }

    @Test("올릴 수 없을 만큼 짧은 대화는 열 때 한 번 받는다 · 줄이 안 늘면 멈춘다 · 늘었는데 아직 짧으면 한 쪽 더 · 길면 열 때 안 받는다(대조)")
    func shortConversationLoadsOnOpen() throws {
        let now = Date()
        let short = (0..<2).map { entry("h\($0)", "짧은 이야기 \($0)", at: now.addingTimeInterval(TimeInterval(-600 + $0 * 60))) }
        let counter = CallCounter()
        let screen = HiddenHost(view(short, row: .idle, fits: true, counter: counter, now: now), width: width, height: height)
        defer { screen.close() }
        #expect(counter.count == 1, "짧은 대화를 열었는데 지난 대화를 안 받았다(올릴 수 없으니 영영 못 본다)")

        // 받았는데 붙은 줄이 없다(받는 중 → 다시 빈자리) — 다시 부르지 않는다.
        screen.host.rootView = view(short, row: .loading, fits: true, counter: counter, now: now)
        screen.settle()
        screen.host.rootView = view(short, row: .idle, fits: true, counter: counter, now: now)
        screen.settle()
        #expect(counter.count == 1, "붙은 줄이 없는데 또 불렀다(헛조회 고리)")

        // 붙었는데 아직 다 들어간다 — 한 쪽 더.
        let older = [entry("o0", "지난 이야기", at: now.addingTimeInterval(-3 * 86_400))] + short
        screen.host.rootView = view(older, row: .idle, fits: true, counter: counter, now: now)
        screen.settle()
        #expect(counter.count == 2, "늘었는데 아직 짧은 대화에서 더 안 받았다")

        // 실패는 저절로 다시 받지 않는다([다시 시도] 줄을 누른다).
        screen.host.rootView = view(older, row: .failed, fits: true, counter: counter, now: now)
        screen.settle()
        #expect(counter.count == 2, "실패를 저절로 다시 불렀다")

        // 대조: 같은 짧은 대화라도 '다 들어간다'가 아니면(틀 추정이 넘친다고 하면) 열 때 받지 않는다.
        let control = CallCounter()
        let other = HiddenHost(view(short, row: .idle, fits: false, counter: control, now: now), width: width, height: height)
        defer { other.close() }
        #expect(control.count == 0, "다 들어간다는 판정 없이 열 때 받았다 — 위 단언이 저절로 참이다")
    }
}

// MARK: - 1:1 — 빈 대화(24시간 안에 말이 없는 상대)

@MainActor
@Test(.gomokuDefaultsCleanup)
func 지난대화_24시간_안에_말이_없는_상대를_열면_한_번_받고_끝이면_더_안_묻는다() async throws {
    let (store, host) = makeMessageReadStore("autoload-empty") { call, _ in
        switch call.rpc {
        case "message_unread_summary": return Fx.summaryReply([])
        case "message_page": return MessageReadStubProtocol.Reply(body: "[]")
        default: return nil
        }
    }
    store.messageHistory = []
    store.messageHistoryReadSnapshot = MessageHistoryReadSnapshot(serial: 1, serverOrder: [:])
    store.messageHistoryLoaded = true
    store.isMessagePanelVisible = true
    store.selectedMessagePeerID = Fx.peerA
    store.isMenuPresented = false
    func pages() -> Int {
        MessageReadStubProtocol.calls(host: host, rpc: "message_page").filter {
            ($0.json["p_limit"] as? NSNumber)?.intValue != MessagePhotoText.metaPageLimit
        }.count
    }
    #expect(store.messageOlderRowState == .idle)
    let width = CheckMenuView.contentColumnWidth
    let screen = HiddenHost(
        AnyView(CheckMessageView(store: store, rendersPlainTextEditor: true, now: Date(), onBack: {}).frame(width: width, height: 420, alignment: .top)),
        width: width, height: 420
    )
    defer { screen.close() }
    for _ in 0..<100 where !(pages() == 1 && !store.messageOlderLoading) {
        screen.settle(0.03)
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(pages() == 1, "빈 대화를 열었는데 지난 대화를 안 물었다(단추가 없으니 영영 못 본다)")
    #expect(store.messageOlderRowState == .end)
    screen.settle(0.3)
    try await Task.sleep(for: .milliseconds(100))
    #expect(pages() == 1, "끝이라고 들었는데 또 물었다")

    // 대조: 스냅샷(클립 갈래)은 서버를 부르지 않는다.
    store.clearOlderMessages()
    let snapshot = HiddenHost(
        AnyView(CheckMessageView(store: store, rendersPlainTextEditor: true, clipsOverflowInsteadOfScroll: true, now: Date(), onBack: {})
            .frame(width: width, height: 420, alignment: .top)),
        width: width, height: 420
    )
    defer { snapshot.close() }
    try await Task.sleep(for: .milliseconds(150))
    snapshot.settle(0.2)
    #expect(pages() == 1, "스냅샷 그림이 서버를 불렀다")
}

// MARK: - 그룹 대화방

/// 앱의 메뉴 뷰와 같은 갈림: 그룹 화면 깃발이 서 있을 때만 `GroupPanel` 을 세운다(GroupChatCloseCrashTests 와 같은 뿌리).
private struct RoomRoot: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(spacing: 0) {
            if store.isGroupPanelVisible {
                GroupPanel(store: store, extraChromeHeight: 0, clipsOverflowInsteadOfScroll: false,
                           onBack: { store.closeGroupPanel() })
            } else {
                Text("home")
            }
        }
        .frame(width: 360, height: 640)
    }
}

private func roomItems(_ ids: ClosedRange<Int>) -> [String] {
    ids.map { id in
        G2.message(id, from: id % 2 == 0 ? F.minji : F.junho, name: id % 2 == 0 ? "민지" : "준호",
                   body: "\(id) 번째 글이에요 오늘도 같이 해요", at: "2026-11-26T03:00:00+00:00")
    }
}

@MainActor
@Suite("지난 대화 저절로 받기 — 그룹 대화방", .serialized)
struct ChatOlderAutoLoadGroupRoomTests {
    private func olderCalls(_ host: String) -> [GroupStoreStubProtocol.Call] {
        GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_page" && !($0.json["p_before"] is NSNull) && $0.json["p_before"] != nil }
    }

    private func open(_ host: String, handler: @escaping GroupStoreStubProtocol.Handler) async throws -> (WorkTimerStore, HiddenHost) {
        let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true), handler: handler)
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        store.openGroupChat()
        for _ in 0..<300 where !store.groupChat.loaded {
            try await Task.sleep(for: .milliseconds(10))
        }
        let screen = HiddenHost(AnyView(RoomRoot(store: store)), width: 360, height: 640)
        return (store, screen)
    }

    private func settle(_ screen: HiddenHost, until condition: () -> Bool) async throws {
        for _ in 0..<150 where !condition() {
            screen.settle(0.03)
            try await Task.sleep(for: .milliseconds(10))
        }
        screen.settle(0.2)
    }

    @Test("긴 방 — 열 때는 첫 쪽만 · 맨 위에 닿으면 다음 쪽(커서) · 붙인 뒤 읽던 글이 맨 위에 남는다 · 끝까지 받으면 더 안 묻는다")
    func longRoomLoadsOnReachingTop() async throws {
        let host = "autoload-room-long"
        let (store, screen) = try await open(host) { call, _ in
            switch call.rpc {
            case "team_chat_page":
                switch (call.json["p_before"] as? NSNumber)?.intValue {
                case nil: return GReply(body: G2.page(roomItems(301...330), next: "301"))
                case 301: return GReply(body: G2.page(roomItems(271...300), next: "271"))
                default: return GReply(body: G2.page(roomItems(261...270)))
                }
            case "team_chat_mark_read": return GReply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store); screen.close() }
        #expect(store.groupChat.messages.count == 30)
        let scrollView = try #require(screen.scrollView(), "대화방에 스크롤 뷰가 없다")
        #expect(offsetFromTop(scrollView) > 300, "전제: 화면보다 긴 방이고 바닥에서 연다(\(offsetFromTop(scrollView))pt)")
        try await Task.sleep(for: .milliseconds(150))
        screen.settle()
        #expect(olderCalls(host).isEmpty, "열자마자 지난 글을 받았다")

        scroll(scrollView, fromTop: 0)
        try await settle(screen) { store.groupChat.messages.count == 60 && !store.groupChat.loadingOlder }
        #expect(olderCalls(host).count == 1, "맨 위에 닿았는데 지난 글을 안 받았다")
        #expect((olderCalls(host).first?.json["p_before"] as? NSNumber)?.intValue == 301)
        #expect(store.groupChat.messages.count == 60)
        #expect(store.groupChat.olderAnchor == GroupChatOlderAnchor(serial: 1, messageID: 301))
        // 붙기 전 맨 위 글(301)이 화면 맨 위에 남는다 — 맨 위(새로 붙은 271)로 튀면 곧바로 또 받는 고리가 된다.
        #expect(offsetFromTop(scrollView) > 300, "붙인 뒤 맨 위로 튀었다(\(offsetFromTop(scrollView))pt) — 읽던 자리를 잃는다")
        #expect(olderCalls(host).count == 1, "붙인 뒤 저절로 또 받았다")

        scroll(scrollView, fromTop: 0)
        try await settle(screen) { store.groupChat.messages.count == 70 && !store.groupChat.loadingOlder }
        #expect(olderCalls(host).count == 2)
        #expect((olderCalls(host).last?.json["p_before"] as? NSNumber)?.intValue == 271)
        #expect(store.groupChat.olderCursor == nil, "서버가 끝이라고 했는데 커서가 남았다")

        scrollToBottom(scrollView)
        screen.settle()
        scroll(scrollView, fromTop: 0)
        screen.settle(0.3)
        try await Task.sleep(for: .milliseconds(100))
        #expect(olderCalls(host).count == 2, "끝까지 받았는데 또 물었다")
    }

    @Test("짧은 방(올릴 수 없다)인데 더 있으면 열 때 한 번 받는다 · 실패는 [다시 시도] 줄로 남고 저절로 다시 안 묻는다 · 누르면 받는다")
    func shortRoomAndFailure() async throws {
        let host = "autoload-room-short"
        final class Flags: @unchecked Sendable { var fail = true }
        let flags = Flags()
        let (store, screen) = try await open(host) { call, _ in
            switch call.rpc {
            case "team_chat_page":
                if call.json["p_before"] is NSNull || call.json["p_before"] == nil {
                    return GReply(body: G2.page(roomItems(101...104), next: "101"))
                }
                if flags.fail { return GReply(status: 500, body: #"{"message":"boom"}"#) }
                return GReply(body: G2.page(roomItems(98...100)))
            case "team_chat_mark_read": return GReply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store); screen.close() }
        try await settle(screen) { store.groupChat.olderFailed }
        #expect(olderCalls(host).count == 1, "짧은 방을 열었는데 지난 글을 안 물었다(올릴 수 없으니 영영 못 본다)")
        #expect(store.groupChat.olderFailed, "실패를 [다시 시도]로 안 그렸다")
        screen.settle(0.3)
        try await Task.sleep(for: .milliseconds(150))
        screen.settle()
        #expect(olderCalls(host).count == 1, "실패를 저절로 다시 불렀다(헛조회 고리)")

        // [다시 시도] 줄 = 같은 문.
        flags.fail = false
        await store.loadOlderGroupChat()
        #expect(olderCalls(host).count == 2)
        #expect(!store.groupChat.olderFailed)
        #expect(store.groupChat.messages.map(\.messageId) == Array(98...104).map(Int64.init))
        #expect(store.groupChat.olderCursor == nil)
    }
}

// MARK: - 0.4.5 그룹 대화방 '새 글 N개 ↓' (대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게 해주세요")

@MainActor
private final class FollowBox {
    var last: MessageScrollFollow?
}

/// 대화방 첫 쪽(다시 읽기마다 지금까지 온 글 전부 — 지난 쪽 커서는 없다: 맨 위에 닿아도 지난 글 받기가 섞이지 않게).
private final class RoomFeed: @unchecked Sendable {
    var items: [String] = roomItems(301...330)
}

@MainActor
@Suite("그룹 대화방 — 새 글 따라가기 · '새 글 N개 ↓'", .serialized)
struct GroupChatFollowViewTests {
    private func open(_ host: String, feed: RoomFeed, box: FollowBox) async throws -> (WorkTimerStore, HiddenHost) {
        let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true)) { call, _ in
            switch call.rpc {
            case "team_chat_page": return GReply(body: G2.page(feed.items))
            case "team_chat_mark_read": return GReply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        store.openGroupChat()
        for _ in 0..<300 where !store.groupChat.loaded {
            try await Task.sleep(for: .milliseconds(10))
        }
        let view = GroupChatContent(store: store, onFollowChange: { box.last = $0 })
            .frame(width: 360, height: GroupChatLayout.listHeight(extraChromeHeight: 0) + GroupChatLayout.composerHeight
                   + GroupChatLayout.spacing)
        let screen = HiddenHost(AnyView(view), width: 360, height: 640)
        return (store, screen)
    }

    /// 새 글을 서버에 붙이고 다시 읽는다(실시간 신호 뒤 다시 읽기와 같은 문).
    private func deliver(_ store: WorkTimerStore, _ screen: HiddenHost, feed: RoomFeed, _ rows: [String]) async {
        feed.items.append(contentsOf: rows)
        let before = store.groupChat.messages.count
        await store.loadGroupChat()
        for _ in 0..<100 where store.groupChat.messages.count < before + rows.count {
            try? await Task.sleep(for: .milliseconds(10))
        }
        screen.settle(0.3)
    }

    private func other(_ id: Int) -> String {
        G2.message(id, from: F.minji, name: "민지", body: "\(id) 번째 새 글이에요", at: "2026-11-26T03:10:00+00:00")
    }

    private func mine(_ id: Int) -> String {
        G2.message(id, from: F.me, name: "나", body: "\(id) 내가 보낸 글", at: "2026-11-26T03:10:00+00:00")
    }

    @Test("맨 밑이면 따라간다 · 올려 읽는 중이면 자리 그대로 + 개수 · 내 글이 섞이면 맨 밑 · 단추 · 방을 비우면 처음으로")
    func followsAndCounts() async throws {
        let host = "follow-room"
        let feed = RoomFeed()
        let box = FollowBox()
        let (store, screen) = try await open(host, feed: feed, box: box)
        defer { groupScreenStopLoops(store); screen.close() }
        let scrollView = try #require(screen.scrollView(), "대화방에 스크롤 뷰가 없다")
        #expect(distanceFromBottom(scrollView) <= MessageScrollFollow.nearBottomThreshold, "처음 열었는데 맨 밑이 아니다")

        // ① 맨 밑에서 보는 중 → 남의 새 글 둘이 한꺼번에 와도 따라간다(안드로이드 옛 판정이 놓친 경우).
        await deliver(store, screen, feed: feed, [other(331), other(332)])
        #expect(distanceFromBottom(scrollView) <= MessageScrollFollow.nearBottomThreshold,
                "맨 밑에서 보던 방이 새 글을 안 따라갔다(\(distanceFromBottom(scrollView))pt)")
        #expect(box.last?.showsNewMessageButton != true)

        // ② 가운데로 올려 읽는 중(맨 위에 닿지 않게) → 남의 글 둘: 끌려 내려가지 않고 읽던 자리가 그대로 · 단추 '2개'.
        scroll(scrollView, fromTop: 200)
        screen.settle(0.2)
        let readingAt = offsetFromTop(scrollView)
        #expect(box.last?.isNearBottom == false, "올려 읽는 중을 못 들었다")
        await deliver(store, screen, feed: feed, [other(333), other(334)])
        #expect(distanceFromBottom(scrollView) > MessageScrollFollow.nearBottomThreshold, "올려 읽는 사람을 맨 밑으로 끌어내렸다")
        #expect(abs(offsetFromTop(scrollView) - readingAt) <= 4,
                "읽던 글이 밀렸다(맨 위에서 \(readingAt) → \(offsetFromTop(scrollView))pt)")
        #expect(box.last?.showsNewMessageButton == true)
        #expect(box.last?.unseenCount == 2, "단추 개수 \(box.last?.unseenCount ?? -1) — 붙은 남의 글은 2")
        // 한 묶음 더(하나) → 3.
        await deliver(store, screen, feed: feed, [other(335)])
        #expect(box.last?.unseenCount == 3)

        // ③ 올려 둔 채 내가 보낸 글과 남의 글이 한 번에 붙는다(내 글이 마지막이 아니다) → 맨 밑 · 0.
        await deliver(store, screen, feed: feed, [mine(336), other(337)])
        #expect(distanceFromBottom(scrollView) <= MessageScrollFollow.nearBottomThreshold, "내 글이 섞였는데 안 따라갔다")
        #expect(box.last?.showsNewMessageButton == false && box.last?.unseenCount == 0)

        // ④ 다시 올리고 하나 → 스스로 맨 밑에 닿으면 단추가 사라진다.
        scroll(scrollView, fromTop: 200)
        screen.settle(0.2)
        await deliver(store, screen, feed: feed, [other(338)])
        #expect(box.last?.unseenCount == 1)
        scrollToBottom(scrollView)
        screen.settle(0.2)
        #expect(box.last?.showsNewMessageButton == false && box.last?.unseenCount == 0)

        // ⑤ 올려 둔 채 단추가 선 상태에서 방을 비우면(closeRoom) 단추 · 개수가 처음으로.
        scroll(scrollView, fromTop: 200)
        screen.settle(0.2)
        await deliver(store, screen, feed: feed, [other(339)])
        #expect(box.last?.showsNewMessageButton == true)
        store.groupChat.closeRoom()
        screen.settle(0.2)
        #expect(box.last?.showsNewMessageButton == false && box.last?.unseenCount == 0)
    }
}

// MARK: - 0.4.5 그룹 대화방 글 말풍선 = 1:1 과 같은 고를 수 있는 말풍선
// (대표 "그리고 이것들도 추가해야할듯" — 글 복사 · 맥 마우스로 끌어 고르기 · 링크 열기. 인계 HANDOFF-대화방-손보기 맥 1·2·3)

/// 그룹 모드 부트 — `chat_group_format` 칸(값은 JSON 글자 그대로 · nil 이면 칸 없음).
private func formatBoot(_ format: String?) -> AppBootstrap {
    let extra = format.map { #","chat_group_format":\#($0)"# } ?? ""
    return F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":true\#(extra)},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
}

@MainActor
private func bubbleViews(in root: NSView) -> [ChatBubbleTextView] {
    var found: [ChatBubbleTextView] = []
    if let bubble = root as? ChatBubbleTextView { found.append(bubble) }
    for child in root.subviews { found += bubbleViews(in: child) }
    return found
}

@MainActor
@Suite("그룹 대화방 — 고를 수 있는 말풍선 · 우클릭 [복사] · [이 글 신고하기 ▸ 사유] · 꾸밈 스위치", .serialized)
struct GroupChatSelectableBubbleTests {
    @Test("꾸밈 폭은 이번 실행이 받은 부트의 chat_group_format 이 참일 때만 제목 · 굵게 — 그 밖(거짓 · 칸 없음 · 글자 \"true\" · 저장한 부트뿐)은 링크만")
    func formatFollowsThisRunsBootstrap() {
        let cases: [(String?, ChatMarkdownFormat)] = [("true", .full), ("false", .linksOnly), (nil, .linksOnly), (#""true""#, .linksOnly)]
        for (index, (value, expected)) in cases.enumerated() {
            let store = groupScreenStore("group-bubble-format-\(index)", bootstrap: formatBoot(value))
            defer { groupScreenStopLoops(store) }
            #expect(store.groupChatFormat == expected, "chat_group_format=\(value ?? "없음") → \(store.groupChatFormat)")
        }
        // 첫 답 전(저장한 부트로만 문을 여는 동안)에는 켜지지 않는다 — 1:1 은 이 스위치를 안 본다.
        let early = groupScreenStore("group-bubble-format-early", bootstrap: formatBoot("true"))
        defer { groupScreenStopLoops(early) }
        early.appBootstrap = nil
        #expect(early.groupChatFormat == .linksOnly)
    }

    @Test("링크만이면 ** · # 은 친 글자 그대로, 링크는 그대로 링크 — 켜면 굵게(기호 없음)")
    func linksOnlyKeepsSymbolsButLinks() {
        let body = "**굵게** 보기 https://example.com/a"
        let off = ChatMarkdownText.nsAttributed(body, isMine: false, format: .linksOnly)
        #expect(off.string.contains("**굵게**"))
        var linked = false
        off.enumerateAttribute(.link, in: NSRange(location: 0, length: off.length)) { value, _, _ in if value != nil { linked = true } }
        #expect(linked, "링크만 모드에서 링크가 사라졌다")
        let on = ChatMarkdownText.nsAttributed(body, isMine: false, format: .full)
        #expect(!on.string.contains("**") && on.string.contains("굵게"))
    }

    @Test("방의 글 말풍선은 고를 수 있는 글자 뷰 — 남의 글: [복사] + [이 글 신고하기 ▸ 사유 넷](고르면 그 사유로 신고) · 내 글: [복사]뿐 · 가린 글은 아님")
    func roomUsesSelectableBubbles() async throws {
        let host = "group-bubble-room"
        let rows = [
            G2.message(401, from: F.minji, name: "민지", body: "**굵게** 보기 https://example.com/a", at: "2026-11-26T03:00:00+00:00"),
            G2.message(402, from: F.me, name: "나", body: "내 글이에요", at: "2026-11-26T03:01:00+00:00"),
            G2.message(403, from: F.junho, name: "준호", body: nil, at: "2026-11-26T03:02:00+00:00", hidden: true),
        ]
        let store = groupScreenStore(host, bootstrap: formatBoot("false")) { call, _ in
            switch call.rpc {
            case "team_chat_page": return GReply(body: G2.page(rows))
            case "team_chat_mark_read": return GReply(body: #"{"status":"ok"}"#)
            case "report_target": return GReply(body: #"{"status":"ok","report_id":"r1"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.openGroupChat()
        for _ in 0..<300 where !store.groupChat.loaded {
            try await Task.sleep(for: .milliseconds(10))
        }
        let view = GroupChatContent(store: store)
            .frame(width: 360, height: GroupChatLayout.listHeight(extraChromeHeight: 0) + GroupChatLayout.composerHeight
                   + GroupChatLayout.spacing)
        let screen = HiddenHost(AnyView(view), width: 360, height: 640)
        defer { screen.close() }
        screen.settle(0.3)

        let bubbles = bubbleViews(in: screen.host)
        #expect(bubbles.count == 2, "글 말풍선 \(bubbles.count)개 — 남의 글 · 내 글 둘(가린 글은 글자 뷰가 아니다)")
        let theirs = try #require(bubbles.first { $0.string.contains("굵게") })
        let mine = try #require(bubbles.first { $0.string.contains("내 글이에요") })

        // 서버 스위치가 꺼져 있으면 굵게 기호가 그대로 · 링크는 산다. [복사]는 원문.
        #expect(theirs.string.contains("**굵게**"))
        #expect(theirs.rawBody == "**굵게** 보기 https://example.com/a")
        #expect(theirs.isSelectable && !theirs.isEditable)

        let menu = theirs.bubbleMenu()
        #expect(menu.items.map(\.title) == ["복사", GroupReportCopy.chatAction])
        let reasons = try #require(menu.items.last?.submenu)
        #expect(reasons.items.map(\.title) == ContentReportReason.allCases.map(\.label))
        reasons.performActionForItem(at: 0)
        var sent: [String: Any] = [:]
        for _ in 0..<200 {
            if let call = GroupStoreStubProtocol.calls(host: host).last(where: { $0.rpc == "report_target" }) { sent = call.json; break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sent["p_reason"] as? String == ContentReportReason.allCases[0].rawValue, "고른 사유로 신고가 안 갔다: \(sent)")

        #expect(mine.bubbleMenu().items.map(\.title) == ["복사"], "내 글에 신고가 섰다")
    }
}

// MARK: - 0.4.5 그룹 대화방 '@이름' 부르기(대표 #d_KTgASmLvh9MM "추천안대로 만들기" · 멘션 계약 §1 · §2 · §5)
// 맥 화면 · 스토어 몫. 공용 규칙은 CheckMobileKitTests/GroupChatMentionRulesTests(안드로이드 판 13 과 같은 답).

@MainActor
private func mentionEditor(in root: NSView) -> CheckEditorTextView? {
    if let editor = root as? CheckEditorTextView { return editor }
    for child in root.subviews { if let found = mentionEditor(in: child) { return found } }
    return nil
}

/// 아잉 스터디 보드 — 나(예성) · 민지 · 하늘 · 준호(내가 차단) · 하은 · 별명 없는 사람.
private func mentionBoard() -> String {
    let nameless = #"{"user_id":"00000000-0000-0000-0000-0000000000b9","display_name":null,"avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,"focus_mode":false,"work":null}"#
    return F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "member", now: Date(), members: [
        F.boardMember(F.me, "예성", role: "member"), F.boardMember(F.minji, "민지", role: "owner"),
        F.boardMember(F.haneul, "하늘", role: "member"), F.boardMember(F.junho, "준호", role: "member"),
        F.boardMember(F.seoyeon, "하은", role: "member"), nameless,
    ])
}

/// 부른 자리를 단 서버 글 한 줄(`G2.message` + `mentions` · `mentions_me`).
private func mentionMessage(_ id: Int, from: String, name: String, body: String, mentions: [(String, Int, Int)],
                            mentionsMe: Bool, at: String = "2026-11-26T03:00:00+00:00") -> String {
    let base = G2.message(id, from: from, name: name, body: body, at: at)
    let list = mentions.map { #"{"user_id":"\#($0.0)","start":\#($0.1),"length":\#($0.2)}"# }.joined(separator: ",")
    return String(base.dropLast()) + #","mentions":[\#(list)],"mentions_me":\#(mentionsMe)}"#
}

@MainActor
private func mentionRoom(_ host: String, rows: [String] = [],
                         send: @escaping @Sendable () -> String = { #"{"status":"ok","message_id":900}"# }) async -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: formatBoot("true")) { call, _ in
        switch call.rpc {
        case "team_chat_page": return GReply(body: G2.page(rows))
        case "team_chat_mark_read": return GReply(body: #"{"status":"ok"}"#)
        case "team_chat_send": return GReply(body: send())
        default: return nil
        }
    }
    groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]), board: mentionBoard())
    store.blockHiddenPeerIDs = [F.junho]
    store.openGroupChat()
    for _ in 0..<300 where !store.groupChat.loaded {
        try? await Task.sleep(for: .milliseconds(10))
    }
    return store
}

@MainActor
private func mentionScreen(_ store: WorkTimerStore) -> HiddenHost {
    let view = GroupChatContent(store: store)
        .frame(width: 360, height: GroupChatLayout.listHeight(extraChromeHeight: 0) + GroupChatLayout.composerHeight
               + GroupChatLayout.spacing)
    let screen = HiddenHost(AnyView(view), width: 360, height: 640)
    screen.settle(0.3)
    return screen
}

@MainActor
@Suite("그룹 대화방 '@이름' — 고르기 목록 · 보내기 p_mentions · 말풍선 칠하기 · 누르면 프로필", .serialized)
struct GroupChatMentionMacTests {
    @Test("'@' 를 치면 고르기 목록 — 나 · 차단한 사람 · 별명 없는 사람은 빠지고, 검색어로 거른다 · ↓ ↩ 로 고르면 '@별명 ' 이 들어가고 고른 사람에 더해진다")
    func pickerFiltersAndInserts() async throws {
        let store = await mentionRoom("mention-picker")
        defer { groupScreenStopLoops(store) }
        let screen = mentionScreen(store)
        defer { screen.close() }
        let editor = try #require(mentionEditor(in: screen.host))
        #expect(editor.onCaretChange != nil && editor.onMentionKey != nil, "대화방 칸에 '@' 갈고리가 안 붙었다")
        #expect(store.groupChat.mentionEditor.textView === editor)

        // 목록이 없을 때 ↓ 는 칸 몫(먹지 않는다).
        #expect(!store.groupChatMentionKey(.down))

        editor.insertText("회의 @", replacementRange: NSRange(location: NSNotFound, length: 0))
        screen.settle()
        #expect(store.groupChat.mentionQuery?.text == "")
        #expect(store.groupChatMentionPickerShown)
        #expect(store.groupChatMentionCandidates.map(\.name) == ["민지", "하늘", "하은"], "\(store.groupChatMentionCandidates.map(\.name))")

        editor.insertText("하", replacementRange: NSRange(location: NSNotFound, length: 0))
        screen.settle()
        #expect(store.groupChatMentionCandidates.map(\.name) == ["하늘", "하은"])
        #expect(store.groupChatMentionKey(.down), "목록이 떠 있는데 ↓ 를 안 먹었다")
        #expect(store.groupChat.mentionHighlight == 1)
        #expect(store.groupChatMentionKey(.pick))
        screen.settle()
        #expect(editor.string == "회의 @하은 ")
        #expect(editor.selectedRange() == NSRange(location: 7, length: 0), "커서가 넣은 이름 뒤가 아니다: \(editor.selectedRange())")
        #expect(store.groupChat.draft == "회의 @하은 ")
        #expect(store.groupChat.pickedMentions == [GroupChatPickedMention(userID: F.seoyeon, name: "하은")])
        #expect(!store.groupChatMentionPickerShown, "고른 뒤 같은 '@' 로 목록이 다시 떴다")

        // 이어 친 글은 같은 '@' 의 검색어로 읽히지 않는다 · 새 '@' 는 다시 연다.
        editor.insertText("안녕 @민", replacementRange: NSRange(location: NSNotFound, length: 0))
        screen.settle()
        #expect(store.groupChatMentionCandidates.map(\.name) == ["민지"])
        // ⎋ — 닫고, 같은 '@' 에서 이어 쳐도 닫힌 채.
        #expect(store.groupChatMentionKey(.dismiss))
        #expect(!store.groupChatMentionPickerShown)
        editor.insertText("지", replacementRange: NSRange(location: NSNotFound, length: 0))
        screen.settle()
        #expect(!store.groupChatMentionPickerShown, "⎋ 로 닫은 목록이 이어 치자 다시 떴다")
        #expect(store.groupChat.pickedMentions.count == 1, "손으로 친 '@민지' 가 고른 사람에 들었다")

        // ⌘Z 한 번이면 고르기 전 글로(넣기가 되돌리기에 남는다).
        #expect(editor.undoManager != nil)
    }

    @Test("키 — 목록은 꾸밈키 없는 ↑ ↓ ↩ ⇥ ⎋ 만 받는다(⇧↩ · ⌘↩ 는 칸 몫)")
    func mentionKeysMap() {
        #expect(CheckEditorTextView.mentionKey(keyCode: 126, flags: []) == .up)
        #expect(CheckEditorTextView.mentionKey(keyCode: 125, flags: []) == .down)
        #expect(CheckEditorTextView.mentionKey(keyCode: 36, flags: []) == .pick)
        #expect(CheckEditorTextView.mentionKey(keyCode: 76, flags: []) == .pick)
        #expect(CheckEditorTextView.mentionKey(keyCode: 48, flags: []) == .pick)
        #expect(CheckEditorTextView.mentionKey(keyCode: 53, flags: []) == .dismiss)
        #expect(CheckEditorTextView.mentionKey(keyCode: 36, flags: [.shift]) == nil)
        #expect(CheckEditorTextView.mentionKey(keyCode: 36, flags: [.command]) == nil)
        #expect(CheckEditorTextView.mentionKey(keyCode: 0, flags: []) == nil)
    }

    @Test("보내기 — 고른 사람 가운데 글에 남은 사람만 p_mentions 로(손으로 친 이름 · 지운 이름 빠짐) · 성공이면 비우고 · too_many_mentions 면 글 · 고른 사람 그대로")
    func sendCarriesPickedMentions() async throws {
        let host = "mention-send"
        let store = await mentionRoom(host)
        defer { groupScreenStopLoops(store) }
        let screen = mentionScreen(store)
        defer { screen.close() }
        let editor = try #require(mentionEditor(in: screen.host))
        for name in ["민", "하늘"] {
            editor.insertText("@\(name)", replacementRange: NSRange(location: NSNotFound, length: 0))
            screen.settle()
            #expect(store.groupChatMentionKey(.pick), "\(name) 을 못 골랐다")
            screen.settle()
        }
        editor.insertText("@하은 회의", replacementRange: NSRange(location: NSNotFound, length: 0))
        screen.settle()
        #expect(store.groupChat.draft == "@민지 @하늘 @하은 회의")
        #expect(await store.sendGroupChatDraft())
        let sent = try #require(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_chat_send" })
        #expect(sent.json["p_mentions"] as? [String] == [F.minji, F.haneul], "\(sent.body)")
        #expect(store.groupChat.draft.isEmpty && store.groupChat.pickedMentions.isEmpty, "보낸 뒤 고른 사람이 남았다")

        // 고른 사람이 없으면 키째 없다(옛 바이트).
        store.groupChat.draft = "그냥 글"
        #expect(await store.sendGroupChatDraft())
        let plain = try #require(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_chat_send" })
        #expect(plain.json["p_mentions"] == nil, "\(plain.body)")

        // 서버 거절(too_many_mentions) — 안내 · 글 · 고른 사람 그대로.
        let refused = await mentionRoom("mention-send-refused", send: { #"{"status":"too_many_mentions","max_mentions":10}"# })
        defer { groupScreenStopLoops(refused) }
        refused.groupChat.draft = "@민지 와"
        refused.groupChat.pickedMentions = [GroupChatPickedMention(userID: F.minji, name: "민지")]
        refused.groupChat.pickedMentionsTeamID = F.teamA
        #expect(!(await refused.sendGroupChatDraft()))
        #expect(refused.groupChat.notice == "한 글에 10명까지 부를 수 있어요")
        #expect(refused.groupChat.draft == "@민지 와" && refused.groupChat.pickedMentions.count == 1)
    }

    @Test("10명이 차면 안내 한 줄 · 새 사람 줄은 못 고른다(이미 부른 사람은 된다)")
    func tenIsTheLimit() async throws {
        let store = await mentionRoom("mention-ten")
        defer { groupScreenStopLoops(store) }
        let ten = (0..<10).map { GroupChatPickedMention(userID: "00000000-0000-0000-0000-0000000001\(String(format: "%02d", $0))", name: "사람\($0)") }
        store.groupChat.pickedMentions = ten + [GroupChatPickedMention(userID: F.minji, name: "민지")]
        store.groupChat.pickedMentionsTeamID = F.teamA
        let body = ten.map { "@" + $0.name }.joined(separator: " ") + " @"
        store.groupChatCaretChanged(text: body, caret: body.utf16.count)
        #expect(store.groupChatMentionsFull)
        let minji = try #require(store.groupChatMentionCandidates.first { $0.userID == F.minji })
        #expect(!store.groupChatMentionSelectable(minji), "10명이 찼는데 새 사람을 고를 수 있다")
        let present = GroupChatMentionCandidate(userID: ten[3].userID, name: ten[3].name)
        #expect(store.groupChatMentionSelectable(present), "이미 부른 사람을 다시 고를 수 없다")
    }

    @Test("말풍선 칠하기 — 받은 글은 링크 색 · 반굵게, 내 글은 굵게 · 링크와 겹친 자리는 칠하지 않음 · 칠한 이름을 한 번 누르면 그 사람 프로필, 끌어 고르는 중이면 아님")
    func bubblesHighlightAndOpenProfile() async throws {
        let rows = [
            mentionMessage(501, from: F.minji, name: "민지", body: "**공지** @예성 @하늘 회의", mentions: [(F.me, 7, 3), (F.haneul, 11, 3)],
                           mentionsMe: true),
            mentionMessage(502, from: F.me, name: "예성", body: "@민지 네", mentions: [(F.minji, 0, 3)], mentionsMe: false,
                           at: "2026-11-26T03:01:00+00:00"),
        ]
        let store = await mentionRoom("mention-bubbles", rows: rows)
        defer { groupScreenStopLoops(store) }
        #expect(store.groupChat.messages.first { $0.messageId == 501 }?.callsMe == true)
        let screen = mentionScreen(store)
        defer { screen.close() }
        let bubbles = bubbleViews(in: screen.host)
        let theirs = try #require(bubbles.first { $0.string.contains("회의") })
        let mine = try #require(bubbles.first { $0.string.contains("네") })
        #expect(theirs.string == "공지 @예성 @하늘 회의", "굵게 스위치를 켠 방 — 기호를 지운 글에 칠한다")

        func mark(_ view: ChatBubbleTextView, _ token: String) -> (id: String?, font: NSFont?, color: NSColor?) {
            let range = (view.string as NSString).range(of: token)
            let storage = try! #require(view.textStorage)
            return (storage.attribute(ChatMarkdownText.mentionKey, at: range.location, effectiveRange: nil) as? String,
                    storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont,
                    storage.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor)
        }
        let haneul = mark(theirs, "@하늘")
        #expect(haneul.id == F.haneul)
        #expect(haneul.font?.fontDescriptor.symbolicTraits.contains(.bold) == true || haneul.font?.fontName.contains("Semibold") == true,
                "받은 글 이름이 반굵게가 아니다: \(String(describing: haneul.font))")
        #expect(haneul.color == ChatMarkdownText.AppKitPalette(isMine: false).link)
        #expect(mark(theirs, "회의").id == nil, "부르지 않은 글자에 표시가 붙었다")
        let minjiMark = mark(mine, "@민지")
        #expect(minjiMark.id == F.minji && minjiMark.color == ChatMarkdownText.AppKitPalette(isMine: true).text)

        // 링크와 겹친 자리는 칠하지 않는다(링크가 먼저).
        let linked = NSMutableAttributedString(attributedString: ChatMarkdownText.nsAttributed("[@민지](https://a.example) 와", isMine: false, format: .full))
        #expect(ChatMarkdownText.applyMentions(to: linked, raw: "[@민지](https://a.example) 와", mentions: [GroupChatMention(userId: F.minji, start: 1, length: 3)],
                                               isMine: false).isEmpty)

        // 누르기 — 칠한 '@하늘' 위를 한 번 누르면 하늘 프로필.
        let layout = try #require(theirs.layoutManager)
        let container = try #require(theirs.textContainer)
        let charRange = (theirs.string as NSString).range(of: "@하늘")
        let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: charRange.location + 1, length: 1), actualCharacterRange: nil)
        var rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
        rect.origin.x += theirs.textContainerOrigin.x
        rect.origin.y += theirs.textContainerOrigin.y
        let point = NSPoint(x: rect.midX, y: rect.midY)
        #expect(theirs.mentionUserID(at: point) == F.haneul)
        let inWindow = theirs.convert(point, to: nil)
        let click = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: inWindow, modifierFlags: [], timestamp: 0,
                                                    windowNumber: screen.window.windowNumber, context: nil, eventNumber: 0,
                                                    clickCount: 1, pressure: 1))
        var tracked = 0
        theirs.routeMouseDown(click) { _ in tracked += 1 }
        #expect(tracked == 1)
        #expect(store.personProfile?.userID == F.haneul, "칠한 이름을 눌렀는데 프로필이 안 열렸다")

        // 끌어 고른 글자가 남았으면 고르기다(프로필을 열지 않는다).
        store.closePersonProfile()
        theirs.routeMouseDown(click) { _ in theirs.setSelectedRange(NSRange(location: 0, length: 4)) }
        #expect(store.personProfile == nil, "글자를 고르는 중인데 프로필이 열렸다")
    }
}
