@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 1.0.23 — 대화 화면 지난 글 저절로 불러오기(1:1 · 그룹 대화방). 대표 12-05 원문 "애초에 지난 대화 더보기 버튼을 없애고 자동으로 최근
// 일정 대화 수 까지만 처음 불러오고 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩 하고 이런식으로 방식좀 바꾸자".
// 규칙은 `ChatAutoLoadRules` 머리말 ①~⑦. 화면이 부르는 자리(위치 신호)는 소스 계약으로 잰다 — 폰 뷰는 맥 스위트가 못 그린다.
@MainActor
@Suite("폰 1.0.23 — 지난 글 저절로 불러오기", .serialized)
struct V1023ChatAutoLoadTests {
    nonisolated static let peer = "peer-long"

    nonisolated static func pageRow(_ id: String, mine: Bool, epochSeconds: Int) -> String {
        let from = mine ? MessagesHarness.me : peer
        let to = mine ? peer : MessagesHarness.me
        return #"{"id":"\#(id)","from_user":"\#(from)","to_user":"\#(to)","body":"옛 말 \#(id)","is_megaphone":false,"is_mine":\#(mine),"created_epoch_ms":\#(epochSeconds * 1000),"created_epoch_us":\#(Int64(epochSeconds) * 1_000_000),"read_by_peer":true,"unread_for_me":false}"#
    }

    /// 머리보다 옛 줄 `count` 개(최신 먼저). id 는 `old-<n>` — n 이 클수록 옛 줄.
    nonisolated static func olderPage(from start: Int, count: Int, base: Int) -> String {
        "[" + (start..<(start + count)).map { pageRow("old-\($0)", mine: $0 % 2 == 0, epochSeconds: base - 90_000 - $0 * 60) }
            .joined(separator: ",") + "]"
    }

    // MARK: 순수 규칙

    @Test("한 쪽 수는 50 — 1:1 코어 쪽 수와 같고 서버 상한(100) 안이다")
    func pageSizeMatchesWire() throws {
        #expect(ChatAutoLoadRules.pageSize == 50)
        #expect(ChatAutoLoadRules.pageSize == MessageNoticeText.olderPageLimit, "1:1 지난 쪽 수와 그룹 쪽 수가 갈렸다")
        let sync = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsSync.swift").filter { !$0.isWhitespace }
        #expect(sync.contains("case.chatPage(letgroupID,letbefore):letlimit=ChatAutoLoadRules.pageSize"))
    }

    @Test("위치로 부를 때: 사람이 끌어 본 뒤 · 멈춰 있을 때 · 부를 수 있을 때 · 맨 위에서 한 화면(최소 320) 안")
    func shouldLoadTable() {
        #expect(ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: true, scrollIdle: true, distanceToTop: 0, containerHeight: 700))
        #expect(ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: true, scrollIdle: true, distanceToTop: 700, containerHeight: 700))
        #expect(!ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: true, scrollIdle: true, distanceToTop: 701, containerHeight: 700))
        #expect(ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: true, scrollIdle: true, distanceToTop: 300, containerHeight: 100), "작은 화면은 최소 320")
        #expect(!ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: false, scrollIdle: true, distanceToTop: 0, containerHeight: 700), "처음 그림의 위치 0 에 속았다")
        #expect(!ChatAutoLoadRules.shouldLoad(canLoad: false, userScrolled: true, scrollIdle: true, distanceToTop: 0, containerHeight: 700))
        #expect(!ChatAutoLoadRules.shouldLoad(canLoad: true, userScrolled: true, scrollIdle: false, distanceToTop: 0, containerHeight: 700),
                "끄는 중 · 미끄러지는 중에 불렀다(그때 붙이면 자리 맞추기가 안 먹는다)")
        #expect(ChatAutoLoadRules.loadsFirstPageOnOpen(headCount: 0, alreadyPaged: false))
        #expect(ChatAutoLoadRules.loadsFirstPageOnOpen(headCount: 49, alreadyPaged: false))
        #expect(!ChatAutoLoadRules.loadsFirstPageOnOpen(headCount: 50, alreadyPaged: false), "머리가 이미 한 쪽이면 열 때 더 안 받는다")
        #expect(!ChatAutoLoadRules.loadsFirstPageOnOpen(headCount: 3, alreadyPaged: true))
    }

    @Test("맨 위 줄: 실패 · 끝만 줄로 · 받는 중은 떠 있는 표시 · 쉬는 중은 없음")
    func inlineRowStates() {
        #expect(ChatAutoLoadRules.showsInlineRow(.failed))
        #expect(ChatAutoLoadRules.showsInlineRow(.end))
        #expect(!ChatAutoLoadRules.showsInlineRow(.loading), "받는 중 줄이 끼면 그 높이만큼 보던 글이 밀린다")
        #expect(!ChatAutoLoadRules.showsInlineRow(.button))
        #expect(!ChatAutoLoadRules.showsInlineRow(nil))
    }

    @Test("돌아갈 말: 보이는 줄 가운데 첫 말 — 날짜 줄 · 보내는 중 줄은 건너뛴다")
    func pinCandidateSkipsDayRows() {
        let day = MessagesConversationItem.dayIDPrefix + "2026-9-16"
        #expect(ChatAutoLoadRules.pinCandidate([day, "m73", "m74"]) == "m73", "같은 날 옛 말이 붙으면 날짜 줄은 위로 옮겨 간다")
        #expect(ChatAutoLoadRules.pinCandidate(["m73", day]) == "m73")
        #expect(ChatAutoLoadRules.pinCandidate([day, MessagesConversationItem.pendingIDPrefix + "x"]) == nil)
        #expect(ChatAutoLoadRules.pinCandidate([]) == nil)
        // 실제 날짜 줄 id 가 이 머리로 시작한다(머리를 바꾸면 거르기가 조용히 풀린다).
        #expect(MessagesConversationItem.day(key: "2026-9-16", label: "어제").id == day)
    }

    // MARK: 1:1

    @Test("1:1 — 머리가 한 쪽(50) 이상이면 열 때 안 부르고 · 위치 신호에 한 쪽 · 받는 중 두 번째 신호는 버리고 · 다음 쪽은 커서로 이어 받는다")
    func directAutoLoadPaging() async throws {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows((0..<60).map { .received("head-\($0)", from: Self.peer, body: "머리 \($0)", at: -3_000 + $0 * 10, unread: false) })
            server.override("message_page") { request in
                guard request.bodyText.contains("\"p_limit\":50") else { return .json("[]") }   // 사진 칸 조회(p_limit 30)
                return .json(request.bodyText.contains("\"p_before_us\":null")
                             ? Self.olderPage(from: 0, count: 50, base: base)
                             : Self.olderPage(from: 50, count: 20, base: base))
            }
        }
        defer { h.tearDown() }
        h.store.listDidAppear()
        await h.settle()
        func olderBodies() -> [String] { h.bodies("message_page").filter { $0.contains("\"p_limit\":50") } }
        let token = UUID()
        h.store.conversationDidAppear(peerID: Self.peer, token: token)
        await h.settle()
        #expect(olderBodies().isEmpty, "머리가 60인데 열자마자 지난 쪽을 불렀다")
        #expect(h.store.olderRowState(for: Self.peer) == .button)

        // 위로 올려 맨 위 근처 — 신호가 겹쳐 와도 한 번만 날아간다.
        h.store.autoLoadOlderIfNeeded(peerID: Self.peer)
        h.store.autoLoadOlderIfNeeded(peerID: Self.peer)
        await h.settle()
        _ = await baseWaitUntil { !h.store.olderLoading }
        h.store.autoLoadOlderIfNeeded(peerID: Self.peer)
        await h.settle()
        _ = await baseWaitUntil { !h.store.olderLoading }
        let bodies = olderBodies()
        #expect(bodies.count == 2, "\(bodies.count)")
        #expect(bodies.first?.contains("\"p_before_us\":null") == true)
        let oldestFirstPage = Int64(base - 90_000 - 49 * 60) * 1_000_000
        #expect(bodies.last?.contains("\"p_before_us\":\(oldestFirstPage)") == true, "다음 쪽이 앞 쪽 끝에서 이어지지 않았다: \(bodies.last ?? "")")
        let ids = h.store.conversationMessages(for: Self.peer).map(\.id)
        #expect(ids.count == 60 + 70 && Set(ids).count == ids.count, "겹쳐 붙었다: \(ids.count)")
        #expect(ids.first == "old-69" && ids.last == "head-59", "\(ids.first ?? "") … \(ids.last ?? "")")
        #expect(h.store.olderRowState(for: Self.peer) == .end, "20개(< 50)면 끝")
        h.store.autoLoadOlderIfNeeded(peerID: Self.peer)
        await h.settle()
        #expect(olderBodies().count == 2, "끝인데 또 불렀다")
        #expect(h.store.badgeCount == 0, "지난 쪽 말이 안 읽음으로 셌다")
        h.store.conversationDidDisappear(token: token)
        h.expectNoForbiddenCalls()
    }

    @Test("1:1 — 열 때 받은 첫 지난 쪽도 자리 표 번호를 올린다(머리가 짧을 때 · 머리가 비었을 때) — 화면이 바닥을 지키는 신호(12-06)")
    func openTimePageBumpsAnchor() async throws {
        let base = MessagesHarness.base
        for headCount in [12, 0] {
            let h = await MessagesHarness.make { server in
                server.setRows((0..<headCount).map { .received("head-\($0)", from: Self.peer, body: "머리 \($0)", at: -3_000 + $0 * 10, unread: false) })
                server.override("message_page") { request in
                    guard request.bodyText.contains("\"p_limit\":50") else { return .json("[]") }
                    return .json(Self.olderPage(from: 0, count: 28, base: base))
                }
            }
            h.store.listDidAppear()
            await h.settle()
            let before = h.store.olderScrollAnchor?.serial ?? 0
            let token = UUID()
            h.store.conversationDidAppear(peerID: Self.peer, token: token)
            await h.settle()
            _ = await baseWaitUntil { !h.store.olderLoading && h.store.olderScrollAnchor != nil }
            let anchor = h.store.olderScrollAnchor
            #expect(anchor != nil && (anchor?.serial ?? 0) > before, "머리 \(headCount): 열 때 붙은 지난 쪽이 자리 표를 안 올렸다")
            #expect(anchor?.messageID == (headCount == 0 ? nil : "head-0"), "머리 \(headCount): \(String(describing: anchor))")
            #expect(h.store.conversationMessages(for: Self.peer).last?.id == (headCount == 0 ? "old-0" : "head-\(headCount - 1)"))
            h.store.conversationDidDisappear(token: token)
            h.tearDown()
        }
    }

    @Test("1:1 — 실패(500)면 저절로 다시 부르지 않고 [다시 시도]만 부른다")
    func directFailureNeedsTap() async {
        let base = MessagesHarness.base
        let failing = AutoLoadFlag(true)
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.peer, at: 10)])
            server.override("message_page") { request in
                guard request.bodyText.contains("\"p_limit\":50") else { return .json("[]") }
                return failing.value ? .json(#"{"message":"boom"}"#, status: 500) : .json(Self.olderPage(from: 0, count: 3, base: base))
            }
        }
        defer { h.tearDown() }
        func olderCalls() -> Int { h.bodies("message_page").filter { $0.contains("\"p_limit\":50") }.count }
        let token = UUID()
        h.store.conversationDidAppear(peerID: Self.peer, token: token)
        await h.settle()
        _ = await baseWaitUntil { !h.store.olderLoading }
        #expect(olderCalls() == 1, "머리가 1개 — 열면 첫 쪽을 받아야 한다")
        #expect(h.store.olderRowState(for: Self.peer) == .failed)
        h.store.autoLoadOlderIfNeeded(peerID: Self.peer)
        await h.settle()
        #expect(olderCalls() == 1, "실패 뒤에 저절로 다시 불렀다(끝없는 호출)")
        failing.value = false
        h.store.loadOlderMessages(peerID: Self.peer)   // 맨 위 줄 [다시 시도]
        await h.settle()
        _ = await baseWaitUntil { !h.store.olderLoading }
        #expect(olderCalls() == 2)
        #expect(h.store.conversationMessages(for: Self.peer).map(\.id) == ["old-2", "old-1", "old-0", "head-1"])
        #expect(h.store.olderRowState(for: Self.peer) == .end)
        h.store.conversationDidDisappear(token: token)
    }

    // MARK: 그룹 대화방

    func message(_ id: Int64, mine: Bool = false) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: mine, senderName: mine ? nil : "가람", kind: .text("글 \(id)"),
                              sentAt: Date(timeIntervalSince1970: 1_789_000_000 + Double(id)))
    }

    func page(_ range: ClosedRange<Int64>) -> [GroupChatMessageState] { range.reversed().map { message($0) } }

    @Test("그룹 — 최근 쪽 한 번 · 위로 올린 신호가 겹쳐도 한 번 · 커서는 가장 옛 글 · 끝이면 멈춘다")
    func groupPaging() async {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1023-autoload-\(UUID().uuidString)")!)
        var calls: [Int64?] = []
        store.readCall = { read in
            guard case .chatPage(_, let before) = read else { return .failed }
            calls.append(before)
            await Task.yield()
            switch before {
            case nil: return .chatPage(self.page(51...100), hasMore: true)
            case 51?: return .chatPage(self.page(1...50), hasMore: false)
            default: return .failed
            }
        }
        let g = "g-1"
        #expect(store.olderRowState(g) == nil, "방을 읽기 전엔 줄이 없다")
        await store.loadRoom(g, markRead: false)
        #expect(calls == [nil] && store.roomMessages[g]?.count == 50)
        #expect(store.olderRowState(g) == .button && store.canAutoLoadOlder(g))
        async let first: Void = store.loadOlder(g)
        async let second: Void = store.loadOlder(g)
        _ = await (first, second)
        #expect(calls == [nil, 51], "같은 구간을 두 번 불렀다: \(calls)")
        let ids = store.roomMessages[g]?.map(\.id) ?? []
        #expect(ids == Array(1...100), "\(ids.prefix(3))…")
        #expect(store.olderRowState(g) == .end && !store.canAutoLoadOlder(g))
        await store.loadOlder(g)
        #expect(calls.count == 2, "끝인데 또 불렀다")
    }

    @Test("그룹 — 실패면 저절로 다시 안 부르고 · [다시 시도]가 부른다")
    func groupFailure() async {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1023-autoload-\(UUID().uuidString)")!)
        var failOlder = true
        var calls = 0
        store.readCall = { read in
            guard case .chatPage(_, let before) = read else { return .failed }
            if before == nil { return .chatPage(self.page(51...100), hasMore: true) }
            calls += 1
            return failOlder ? .failed : .chatPage(self.page(41...50), hasMore: false)
        }
        let g = "g-2"
        await store.loadRoom(g, markRead: false)
        await store.loadOlder(g)
        #expect(calls == 1 && store.olderRowState(g) == .failed && !store.canAutoLoadOlder(g))
        failOlder = false
        await store.loadOlder(g)   // 맨 위 줄 [다시 시도]
        #expect(calls == 2 && store.olderRowState(g) == .end)
        #expect(store.roomMessages[g]?.first?.id == 41)
    }

    @Test("그룹 — 새 글 신호로 최근 쪽을 다시 받아도 위로 올려 읽던 앞 글이 남고 · 새 글은 맨 아래 · 안 닿은 내 글은 그 뒤 · 끝 표시도 그대로")
    func groupRefreshKeepsOlder() {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1023-autoload-\(UUID().uuidString)")!)
        let g = "g-3"
        store.applyRoomPage(g, messages: page(51...100), hasMore: true, older: false)
        store.applyRoomPage(g, messages: page(1...50), hasMore: false, older: true)
        store.roomMessages[g]?.append(message(-1, mine: true))   // 보내는 중인 내 글
        // 새 글 한 통(101) — 최근 쪽 52…101.
        store.applyRoomPage(g, messages: page(52...101), hasMore: true, older: false)
        let ids = store.roomMessages[g]?.map(\.id) ?? []
        #expect(ids == Array(1...101) + [-1], "\(ids.prefix(3))… \(ids.suffix(3))")
        #expect(!store.roomHasMore.contains(g), "앞 글 끝 표시가 최근 쪽의 '더 있음'으로 덮였다")
        // 그 사이 한 쪽보다 많은 새 글(200…249) — 이어지지 않으면 최근 쪽으로 바꾼다(구멍 난 대화를 잇지 않는다).
        store.applyRoomPage(g, messages: page(200...249), hasMore: true, older: false)
        #expect(store.roomMessages[g]?.map(\.id) == Array(200...249) + [-1])
        #expect(store.roomHasMore.contains(g))
        // 서버가 가린 글(숨김 · 차단)은 겹친 구간에서 서버 것으로 바뀐다.
        let rules = GroupsRules.olderKeptOnRefresh(current: page(1...10), incoming: page(5...12))
        #expect(rules.map(\.id) == [1, 2, 3, 4])
        #expect(GroupsRules.olderKeptOnRefresh(current: [], incoming: page(5...12)).isEmpty)
        #expect(GroupsRules.olderKeptOnRefresh(current: page(1...10), incoming: []).isEmpty)
    }

    @Test("배선: 두 대화 화면에 단추가 없고 · 멈출 때 저절로 부르고 · 맨 위 글로 돌아가 자리를 지킨다 — 주석을 걷고 본다")
    func wiring() throws {
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(!group.contains("GroupsText.loadOlder"), "그룹 대화방에 '앞 글 더 보기' 단추가 남았다")
        #expect(group.contains("ifChatAutoLoadRules.showsInlineRow(groups.olderRowState(groupID)),letolder=groups.olderRowState(groupID){MessagesOlderRow(state:older){Task{awaitgroups.loadOlder(groupID)}}"))
        #expect(group.contains("ifgroups.olderRowState(groupID)==.loading{ChatOlderLoadingBadge()}"))
        #expect(group.contains("guardphase==.idle,ChatAutoLoadRules.shouldLoad(canLoad:groups.canAutoLoadOlder(groupID),userScrolled:userScrolled"),
                "멈출 때만 본다 — 위치가 바뀔 때마다 보면 붙은 순간의 옛 거리에 속아 잇달아 부른다")
        #expect(group.contains(".onScrollTargetVisibilityChange(idType:Int64.self"))
        #expect(group.contains(".id(message.id)}}.scrollTargetLayout()"), "글 줄만 스크롤 표적")
        #expect(group.contains(".onChange(of:messages.first?.id){_,_inguardletpinned=pinnedIDelse{return}pinnedID=nil"))
        #expect(group.contains("proxy.scrollTo(pinned,anchor:.top)"))
        #expect(!group.contains(".defaultScrollAnchor(.bottom,for:.sizeChanges)"), "12-05 UI 시험: 이것으로는 자리가 지켜지지 않았다")
        // 1.0.24: 끝을 재는 열쇠는 `GroupChatTail`(끝 줄 id · 가장 큰 서버 id) — 앞 글이 위에 붙어도 바뀌지 않는다(V1024NewMessagesButtonTests).
        #expect(group.contains(".onChange(of:GroupChatTail(messages))"))
        #expect(!group.contains(".onChange(of:messages.count)"), "앞 글이 붙을 때마다 맨 아래로 튄다")
        #expect(group.contains("if phase == .interacting".filter { !$0.isWhitespace }))
        let direct = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(direct.contains("ChatAutoLoadRules.shouldLoad(canLoad:store.olderRowState(for:peerID)==.button,userScrolled:userScrolled"))
        #expect(direct.contains("ifphase==.idle{autoLoadIfNearTop()}"))
        #expect(!direct.contains("ifscrollIdle{autoLoadIfNearTop()}"), "위치가 바뀔 때마다 부르면 붙은 순간의 옛 거리에 속아 잇달아 부른다(12-05 진단)")
        #expect(direct.contains("topVisibleID=ChatAutoLoadRules.pinCandidate(visible)"), "날짜 줄로 돌아가면 엉뚱한 곳이다")
        #expect(direct.contains("ifstore.olderRowState(for:peerID)==.loading{ChatOlderLoadingBadge()}"))
        #expect(direct.contains("if phase == .interacting".filter { !$0.isWhitespace }))
        #expect(!direct.contains("MessageNoticeText.olderButtonTitle"))
        // 〔12-06〕 열 때 붙은 첫 지난 쪽 — 사람이 부른 게 아니면(pinnedID 없음) 바닥을 보던 사람은 바닥에 둔다.
        #expect(direct.contains("ifletpinned=pinnedID{pinnedID=nilwithTransaction(transaction){proxy.scrollTo(pinned,anchor:.top)}}elseiffollow.isNearBottom{withTransaction(transaction){proxy.scrollTo(Self.bottomAnchorID,anchor:.bottom)}}"),
                "열 때 붙은 지난 쪽이 바닥(최신)을 밀어 올린다")
    }
}

/// 스텁 응답을 도중에 바꾸는 깃발(스텁 응답자는 다른 스레드에서 돈다).
private final class AutoLoadFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Bool
    init(_ value: Bool) { stored = value }
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
