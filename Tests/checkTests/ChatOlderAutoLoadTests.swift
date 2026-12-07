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
