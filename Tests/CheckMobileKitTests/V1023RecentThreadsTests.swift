@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 1.0.23 — 24시간 지난 대화방도 30일 안이면 목록에 남는다(대표 12-05 원문 "모바일 앱에서 24시간 지난 대화방은 표시를 안해버리는데
// 이것도 해결해줘" · 총괄 "30일 안의 대화방은 시각과 상관없이 목록에 남아야 합니다. 맥과 같은 기준입니다. 시험을 붙여 주세요.").
// 재료는 서버 `message_threads`(상대별 30일 안 마지막 글) — 규칙은 `MessagesStoreRecentThreads.swift` 머리말 ①~⑦.
@MainActor
@Suite("폰 1.0.23 — 30일 대화 목록", .serialized)
struct V1023RecentThreadsTests {
    nonisolated static let head = "peer-head"
    nonisolated static let old = "peer-old"
    nonisolated static let older = "peer-older"
    nonisolated static let mega = "peer-mega"
    nonisolated static let mineMega = "peer-mine-mega"
    nonisolated static let readOnly = "peer-readonly"
    nonisolated static let day = 86_400

    /// `message_threads` 한 줄(서버 칸 이름 그대로).
    nonisolated static func threadRow(_ peer: String, name: String, body: String, mine: Bool = false, epochSeconds: Int,
                                      unread: Int = 0, photo: Bool = false, canSend: Bool = true, peerDeleted: Bool = false) -> String {
        let escaped = body.replacingOccurrences(of: "\"", with: "\\\"")
        return #"{"peer_user_id":"\#(peer)","peer_display_name":"\#(name)","peer_avatar_url":null,"last_message_id":"m-\#(peer)","last_body":"\#(escaped)","last_has_photo":\#(photo),"last_is_mine":\#(mine),"last_epoch_ms":\#(Int64(epochSeconds) * 1000),"unread":\#(unread),"can_send":\#(canSend),"from_deleted":false,"peer_deleted":\#(peerDeleted)}"#
    }

    /// `message_page` 줄(최신이 먼저 — 서버 계약).
    nonisolated static func pageRow(_ id: String, peer: String, mine: Bool, epochSeconds: Int) -> String {
        let from = mine ? MessagesHarness.me : peer
        let to = mine ? peer : MessagesHarness.me
        return #"{"id":"\#(id)","from_user":"\#(from)","to_user":"\#(to)","body":"옛 말 \#(id)","is_megaphone":false,"is_mine":\#(mine),"created_epoch_ms":\#(epochSeconds * 1000),"created_epoch_us":\#(Int64(epochSeconds) * 1_000_000),"read_by_peer":true,"unread_for_me":true}"#
    }

    /// 머리(24시간)에 한 사람 · 30일 목록에 여섯 사람(머리와 겹치는 사람 · 닷새 전 · 열흘 전 · 받은 확성기 · 내가 📢 로 쓴 말 · 읽기만).
    nonisolated static func standardThreads(base: Int) -> String {
        "[" + [
            threadRow(head, name: "머리", body: "서버가 아는 머리 말", epochSeconds: base + 10),
            threadRow(mega, name: "확성기", body: "📢 전체 공지", epochSeconds: base - day),
            threadRow(old, name: "옛 친구", body: "지난주 말", epochSeconds: base - 5 * day, unread: 2),
            threadRow(mineMega, name: "나의 📢", body: "📢 내가 쓴 1:1", mine: true, epochSeconds: base - 6 * day),
            threadRow(readOnly, name: "읽기만", body: "예전 말", epochSeconds: base - 7 * day, canSend: false),
            threadRow(older, name: "더 옛 친구", body: "**굵게** 보낸 말", mine: true, epochSeconds: base - 10 * day),
        ].joined(separator: ",") + "]"
    }

    func loadList(_ h: MessagesHarness) async {
        h.store.listDidAppear()
        await h.settle()
        _ = await baseWaitUntil { !h.store.recentThreadsInFlight }
        await h.settle()
    }

    // MARK: 순수 규칙

    @Test("서버 줄 거르기: 나 · 빈 id · 시각 없음 · 같은 상대 두 번째 · 받은 확성기는 버리고, 내가 📢 로 쓴 말 · 사진만 · 탈퇴는 남긴다")
    func rowFiltering() {
        let rows: [MessagesRecentThreadRow] = [
            .init(peerUserId: "me", lastBody: "나", lastIsMine: true, lastEpochMs: 1),
            .init(peerUserId: "", lastBody: "빈", lastIsMine: false, lastEpochMs: 1),
            .init(peerUserId: "no-time", lastBody: "시각 없음", lastIsMine: false, lastEpochMs: nil),
            .init(peerUserId: "a", peerDisplayName: "가", lastBody: "첫 줄", lastIsMine: false, lastEpochMs: 3_000),
            .init(peerUserId: "a", peerDisplayName: "가", lastBody: "둘째 줄", lastIsMine: false, lastEpochMs: 2_000),
            .init(peerUserId: "mega", lastBody: "  📢 공지", lastIsMine: false, lastEpochMs: 2_000),
            .init(peerUserId: "mine-mega", lastBody: "📢 내 말", lastIsMine: true, lastEpochMs: 2_000),
            .init(peerUserId: "photo", peerDisplayName: "사진", lastBody: "", lastHasPhoto: true, lastIsMine: false, lastEpochMs: 1_000),
            .init(peerUserId: "gone", peerDisplayName: "사용자", peerAvatarUrl: "https://x/a.png", lastBody: "안녕", lastIsMine: false,
                  lastEpochMs: 500, canSend: false, peerDeleted: true),
            .init(peerUserId: "bad-url", peerDisplayName: nil, peerAvatarUrl: "javascript:alert(1)", lastBody: "u", lastIsMine: false, lastEpochMs: 400),
        ]
        let threads = MessagesRecentThreadRules.threads(from: rows, me: "me")
        #expect(threads.map(\.peerUserID) == ["a", "mine-mega", "photo", "gone", "bad-url"], "\(threads.map(\.peerUserID))")
        #expect(threads[0].lastBody == "첫 줄" && threads[0].peerName == "가")
        #expect(threads[0].lastAt == Date(timeIntervalSince1970: 3))
        #expect(threads[1].lastIsMine)
        #expect(threads[2].lastBody == MessageNoticeText.photoFallbackBody)
        #expect(threads[3].peerName == MessageNoticeText.deletedPeerName && threads[3].peerAvatarURL == nil && threads[3].peerDeleted == true)
        #expect(threads[4].peerName == "사용자" && threads[4].peerAvatarURL == nil, "이름 없음 폴백 · http(s) 아닌 얼굴 주소")
    }

    @Test("목록 줄: 머리가 이긴다 · 30일 줄은 머리 · 찌르기에 없는 상대만 · 안 읽음이 아니다 · 날짜 글자 · 최근순")
    func rowsMergeRecent() {
        let now = MobileClock.demoInstant
        let headEntry = MessageHistoryEntry(
            id: "h1", peerUserID: "a", peerName: "가", peerAvatarURL: nil, body: "머리 말",
            createdAt: now.addingTimeInterval(-60), isMine: false
        )
        let thread = MessageThread(peerUserID: "a", peerName: "가", peerAvatarURL: nil, messages: [headEntry])
        let recent = [
            MessagesRecentThread(peerUserID: "a", peerName: "가", peerAvatarURL: nil, lastAt: now.addingTimeInterval(-30),
                                 lastBody: "30일 목록 말(머리와 겹침)", lastIsMine: false),
            MessagesRecentThread(peerUserID: "b", peerName: "나", peerAvatarURL: nil, lastAt: now.addingTimeInterval(-10 * 86_400),
                                 lastBody: "열흘 전", lastIsMine: true),
            MessagesRecentThread(peerUserID: "c", peerName: "다", peerAvatarURL: nil, lastAt: now.addingTimeInterval(-3 * 86_400),
                                 lastBody: "사흘 전", lastIsMine: false),
        ]
        let rows = MessagesThreadListRules.rows(
            threads: [thread], pokes: [], chronology: [:],
            messageUnreadPeerIDs: [], pokeUnreadPeerIDs: [], unreadCounts: [:],
            workingPeerIDs: [], workKnown: false, recent: recent, now: now
        )
        #expect(rows.map(\.peerUserID) == ["a", "c", "b"], "\(rows.map(\.peerUserID))")
        #expect(rows[0].previewText == "머리 말", "머리에 있는 상대의 줄을 30일 목록이 덮었다")
        #expect(rows[1].previewText == "사흘 전" && !rows[1].isUnread && rows[1].countBadge == nil)
        #expect(rows[1].timeText == "9월 14일", "\(rows[1].timeText)")
        #expect(rows[2].lastIsMine)
        // 30일 줄이 없으면 지금 목록 그대로(기본값).
        let plain = MessagesThreadListRules.rows(
            threads: [thread], pokes: [], chronology: [:], messageUnreadPeerIDs: [], pokeUnreadPeerIDs: [],
            unreadCounts: [:], workingPeerIDs: [], workKnown: false, now: now
        )
        #expect(plain.map(\.peerUserID) == ["a"])
    }

    @Test("다시 묻는 때: 처음 · 5분 지남 · 머리에서 상대가 통째로 빠짐 · 시계가 뒤로 감")
    func dueRules() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(MessagesRecentThreadRules.isDue(lastFetchedAt: nil, now: t, headLostPeer: false))
        #expect(!MessagesRecentThreadRules.isDue(lastFetchedAt: t, now: t.addingTimeInterval(299), headLostPeer: false))
        #expect(MessagesRecentThreadRules.isDue(lastFetchedAt: t, now: t.addingTimeInterval(300), headLostPeer: false))
        #expect(MessagesRecentThreadRules.isDue(lastFetchedAt: t, now: t.addingTimeInterval(10), headLostPeer: true))
        #expect(MessagesRecentThreadRules.isDue(lastFetchedAt: t, now: t.addingTimeInterval(-10), headLostPeer: false))
        let a = MessageHistoryEntry(id: "1", peerUserID: "a", peerName: "가", peerAvatarURL: nil, body: "x", createdAt: t, isMine: false)
        let b = MessageHistoryEntry(id: "2", peerUserID: "b", peerName: "나", peerAvatarURL: nil, body: "y", createdAt: t, isMine: false)
        let a2 = MessageHistoryEntry(id: "3", peerUserID: "a", peerName: "가", peerAvatarURL: nil, body: "z", createdAt: t, isMine: false)
        #expect(MessagesRecentThreadRules.headLostPeer(previous: [a, b], next: [a2]))
        #expect(!MessagesRecentThreadRules.headLostPeer(previous: [a], next: [a2, b]))
        #expect(!MessagesRecentThreadRules.headLostPeer(previous: [], next: [a]))
    }

    // MARK: 스토어(스텁 서버)

    @Test("목록을 열면 30일 목록을 한 번 묻고(p_limit 100) · 24시간 지난 대화도 줄이 선다 · 받은 확성기는 빠진다 · 점 · 배지는 머리 그대로")
    func listShowsOlderConversations() async throws {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, name: "머리", at: 10)])
            // 합계도 줄과 같은 말을 하게 한다 — 기본 합계는 0 이라, 합계가 이력보다 나중 번호를 받으면 배지가 0 에 머문다(12-22).
            server.setSummary(MessagesStubServer.summary([(Self.head, 1)]))
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
        }
        defer { h.tearDown() }
        await loadList(h)
        // 머리 요약(안 읽음 1)은 30일 목록과 따로 온다 — 부하 때 늦게 와 머리 줄이 '읽음'으로 섞여 들었다(12-06 전체 스위트). 결과를 기다린다.
        _ = await baseWaitUntil { h.store.badgeCount > 0 }
        let body = try #require(h.bodies(MessagesRecentThreadRules.rpcName).first)
        #expect(body.contains("\"p_limit\":100"), "\(body)")
        let rows = h.store.threadItems(now: h.clock.now)
        let peers = rows.map(\.peerUserID)
        #expect(Set(peers) == [Self.head, Self.old, Self.older, Self.mineMega, Self.readOnly], "\(peers)")
        #expect(!peers.contains(Self.mega), "받은 확성기 줄로 대화방이 섰다")
        #expect(peers.count == Set(peers).count, "같은 사람이 두 줄")
        let headRow = try #require(rows.first { $0.peerUserID == Self.head })
        #expect(headRow.previewText == "받은 말 head-1", "머리에 있는 상대는 머리 줄 그대로여야 한다: \(headRow.previewText)")
        let oldRow = try #require(rows.first { $0.peerUserID == Self.old })
        #expect(oldRow.peerName == "옛 친구" && oldRow.previewText == "지난주 말" && oldRow.timeText == "9월 12일")
        #expect(!oldRow.isUnread && oldRow.countBadge == nil, "서버 unread(2)로 점이 켜졌다 — 머리 요약이 끌 수 없는 점")
        let olderRow = try #require(rows.first { $0.peerUserID == Self.older })
        #expect(olderRow.previewText == "굵게 보낸 말" && olderRow.lastIsMine, "미리보기는 머리 줄과 같은 규칙(마크다운 걷기)")
        // 다 읽은 줄끼리는 최근순.
        let readOrder = rows.filter { !$0.isUnread }.map(\.peerUserID)
        #expect(readOrder == [Self.old, Self.mineMega, Self.readOnly, Self.older], "\(readOrder)")
        #expect(h.store.badgeCount == 1, "30일 줄이 탭 배지에 셌다: \(h.store.badgeCount)")
        #expect(h.store.recentThreadsAvailable == true)
        h.expectNoForbiddenCalls()
    }

    @Test("5분 안에 목록을 다시 당겨도 다시 묻지 않고 · 5분이 지나면 다시 묻는다")
    func refreshThrottle() async {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
        }
        defer { h.tearDown() }
        await loadList(h)
        #expect(h.count(MessagesRecentThreadRules.rpcName) == 1)
        h.clock.advance(60)
        await h.store.refreshNow()
        _ = await baseWaitUntil { !h.store.recentThreadsInFlight }
        #expect(h.count(MessagesRecentThreadRules.rpcName) == 1, "1분 만에 다시 물었다")
        h.clock.advance(MessagesRecentThreadRules.refreshInterval)
        await h.store.refreshNow()
        _ = await baseWaitUntil { !h.store.recentThreadsInFlight }
        await h.settle()
        #expect(h.count(MessagesRecentThreadRules.rpcName) == 2, "5분이 지났는데 안 물었다")
    }

    @Test("함수 없는 서버(404 PGRST202): 목록은 지금 그대로 · 다시 당겨도 다시 묻지 않는다")
    func missingFunctionKeepsHeadOnly() async {
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            // override 없음 — 스텁 기본이 함수 없음(404)이다.
        }
        defer { h.tearDown() }
        await loadList(h)
        #expect(h.store.recentThreadsAvailable == false)
        #expect(h.store.threadItems(now: h.clock.now).map(\.peerUserID) == [Self.head])
        #expect(!h.store.historyFailed)
        h.clock.advance(MessagesRecentThreadRules.refreshInterval + 1)
        await h.store.refreshNow()
        await h.settle()
        #expect(h.count(MessagesRecentThreadRules.rpcName) == 1, "함수 없는 서버를 또 물었다")
    }

    @Test("서버 오류(500)면 지난 목록을 둔다 — 줄이 사라지지 않는다")
    func failureKeepsLastList() async {
        let base = MessagesHarness.base
        let failing = RecentThreadsFlag()
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            server.override(MessagesRecentThreadRules.rpcName) { _ in
                failing.isSet ? .json(#"{"message":"boom"}"#, status: 500) : .json(Self.standardThreads(base: base))
            }
        }
        defer { h.tearDown() }
        await loadList(h)
        #expect(h.store.threadItems(now: h.clock.now).contains { $0.peerUserID == Self.old })
        failing.set()
        h.clock.advance(MessagesRecentThreadRules.refreshInterval + 1)
        await h.store.refreshNow()
        _ = await baseWaitUntil { !h.store.recentThreadsInFlight }
        await h.settle()
        #expect(h.count(MessagesRecentThreadRules.rpcName) >= 2)
        #expect(h.store.threadItems(now: h.clock.now).contains { $0.peerUserID == Self.old }, "실패 한 번에 지난 대화방이 사라졌다")
    }

    @Test("차단해 숨긴 상대는 30일 줄로도 돌아오지 않는다")
    func blockedPeerStaysHidden() async {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
        }
        defer { h.tearDown() }
        await loadList(h)
        h.store.hiddenBlockedPeerIDs = [Self.old]
        #expect(!h.store.threadItems(now: h.clock.now).contains { $0.peerUserID == Self.old })
        #expect(h.store.recentThread(for: Self.old) == nil && h.store.peerName(for: Self.old) == nil)
    }

    @Test("30일 줄로만 아는 대화를 열면: 이름 · 지난 쪽 첫 쪽(50)을 한 번 받아 말이 보인다(빈 대화가 서지 않는다)")
    func openingOldConversationLoadsFirstPage() async throws {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            // 합계도 줄과 같은 말을 하게 한다 — 기본 합계는 0 이라, 합계가 이력보다 나중 번호를 받으면 배지가 0 에 머문다(12-22).
            server.setSummary(MessagesStubServer.summary([(Self.head, 1)]))
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
            server.override("message_page") { request in
                if request.bodyText.contains(Self.old) {
                    return .json("[" + [Self.pageRow("old-2", peer: Self.old, mine: true, epochSeconds: base - 5 * Self.day),
                                        Self.pageRow("old-1", peer: Self.old, mine: false, epochSeconds: base - 6 * Self.day)]
                        .joined(separator: ",") + "]")
                }
                return .json("[]")
            }
        }
        defer { h.tearDown() }
        await loadList(h)
        func olderCalls(_ peer: String) -> Int {
            h.bodies("message_page").filter { $0.contains("\"p_limit\":50") && $0.contains(peer) }.count
        }
        #expect(h.store.peerName(for: Self.old) == "옛 친구")
        let token = UUID()
        h.store.conversationDidAppear(peerID: Self.old, token: token)
        await h.settle()
        _ = await baseWaitUntil { !h.store.olderLoading }
        #expect(olderCalls(Self.old) == 1, "30일 대화를 열었는데 지난 쪽을 안 받았다(빈 대화)")
        let ids = h.store.conversationMessages(for: Self.old).map(\.id)
        #expect(ids == ["old-1", "old-2"], "\(ids)")
        #expect(h.store.conversationItems(for: Self.old).contains { $0.id == "old-2" })
        // 전체 스위트 부하에서는 배지 셈이 늦게 닿아 0 으로 읽혔다(12-05 실측 → 0, 단독 3/3 초록). 0 인 동안만 기다리고 값은 그대로 잰다
        // (지난 쪽 받은 말을 안 읽음으로 세면 2 라 여전히 빨강이다).
        _ = await baseWaitUntil { h.store.badgeCount > 0 }
        #expect(h.store.badgeCount == 1, "지난 쪽의 받은 말이 안 읽음으로 셌다")
        h.store.conversationDidDisappear(token: token)
        h.expectNoForbiddenCalls()
    }

    @Test("머리에 줄이 없는 읽기만 상대: 입력줄이 서버 대화 목록의 can_send 를 따른다")
    func readOnlyFromRecentRow() async {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
        }
        defer { h.tearDown() }
        await loadList(h)
        #expect(h.store.readOnlyBlock(for: Self.readOnly) == .readOnly)
        #expect(h.store.readOnlyBlock(for: Self.old) == nil)
        h.store.setDraft("안녕", for: Self.readOnly)
        #expect(!h.store.canSend(to: Self.readOnly))
    }

    @Test("로그아웃하면 30일 줄을 비운다")
    func resetClears() async {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([.received("head-1", from: Self.head, at: 10)])
            server.override(MessagesRecentThreadRules.rpcName) { _ in .json(Self.standardThreads(base: base)) }
        }
        defer { h.tearDown() }
        await loadList(h)
        #expect(!h.store.recentThreads.isEmpty)
        h.store.reset()
        #expect(h.store.recentThreads.isEmpty && h.store.recentThreadsAvailable == nil && h.store.recentThreadsFetchedAt == nil)
    }

    @Test("배선: 목록 줄은 스토어의 30일 줄을 넘기고 · 이력 반영 뒤에만 묻고 · 전선 이름은 한 파일에만 있다 — 주석을 걷고 본다")
    func wiring() throws {
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("recent:recentThreadExtras,"))
        #expect(store.contains("refreshRecentThreadsIfDue(headLostPeer:MessagesRecentThreadRules.headLostPeer(previous:previousHead,next:sorted))"))
        #expect(store.contains("loadOlderOnOpenIfShort(peerID:peerID)"))
        #expect(store.contains("resetRecentThreads()"))
        let root = IntegrationContractTests.root
        let dir = root.appendingPathComponent("Sources/CheckMobileKit")
        let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        let wired = try files.filter { try IntegrationContractTests.code($0.path.replacingOccurrences(of: root.path + "/", with: "")).contains("\"message_threads\"") }
        #expect(wired.map(\.lastPathComponent) == ["MessagesStoreRecentThreads.swift"], "\(wired.map(\.lastPathComponent))")
    }
}

/// 스텁 응답을 도중에 바꾸는 깃발(스텁 응답자는 다른 스레드에서 돈다).
private final class RecentThreadsFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
}
