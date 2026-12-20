@testable import CheckCore
import CheckMobileShared
import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.27 · A06 · 대표 #d_hSyK06x0Zqj9 '인스타처럼' · 서버 계약 A06-chat-unsend-contract〕
// 말풍선 꾹 누르기 덮개(반응 막대 · 메뉴 카드) + 내 글 10분 안 지우기(스위치 `chat_unsend_on` — 부트 `features.chat_unsend`).
// 덮개 화면은 `#if os(iOS)` 라 맥 시험이 못 본다 — 규칙 · 위치 · 스토어는 값으로, 화면 배선은 주석 걷은 소스 계약으로 잰다.

private enum CpFx {
    static let sent = Date(timeIntervalSince1970: 1_789_621_000)

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    static func gates(mode: String = "group", _ features: String) throws -> GroupGates {
        GroupGates(bootstrap: try decode(AppBootstrap.self, #"{"status":"ok","mode":"\#(mode)","features":{\#(features)}}"#))
    }

    static func body(_ text: String) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    @MainActor static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code(path).filter { !$0.isWhitespace }
    }

    /// 차례대로 답한다(마지막 답은 되풀이).
    final class Replies: @unchecked Sendable {
        private let lock = NSLock()
        private var left: [MobileStubResponse]
        init(_ replies: [MobileStubResponse]) { left = replies }
        func next() -> MobileStubResponse {
            lock.lock(); defer { lock.unlock() }
            return left.count > 1 ? left.removeFirst() : left[0]
        }
    }

    static func squash(_ text: String) -> String { text.filter { !$0.isWhitespace } }
}

@Suite("1.0.27 — A06 꾹 누르기 덮개 · 지우기: 규칙 · 글 · 위치")
struct V1027ChatPressRuleTests {
    @Test("글: 인계 · 계약 그대로")
    func texts() {
        #expect(ChatUnsendRules.placeholder == "지운 글이에요")
        #expect(ChatUnsendText.action == "지우기" && ChatUnsendText.cancel == "취소")
        #expect(ChatUnsendText.confirmTitle == "이 글을 지울까요?")
        #expect(ChatUnsendText.confirmBodyDirect == "상대 화면에도 ‘지운 글이에요’로 바뀌어요. 이미 간 알림은 남아요.")
        #expect(ChatUnsendText.confirmBodyGroup == "그룹원 모두에게 ‘지운 글이에요’로 보여요. 이미 간 알림은 남아요.")
        #expect(ChatUnsendText.tooLate == "보낸 지 10분이 지나 지울 수 없어요")
        #expect(ChatPressText.translate == "번역" && ChatPressText.close == "닫기" && MessagesBubbleCopyText.title == "복사")
        #expect(ChatPressRow.report.title(group: false) == "이 메시지 신고하기" && ChatPressRow.report.title(group: true) == GroupsText.reportMessageAction)
        #expect(ChatPressRow.unsend.isDestructive && ChatPressRow.report.isDestructive && !ChatPressRow.copy.isDestructive)
    }

    @Test("카드 줄 차례: 복사 · 번역 · 신고 · 가리기 · 차단 · 지우기(맨 아래) — [답장]은 자리만(안 보임)")
    func rowOrder() {
        let theirs = ChatPressSubject(kind: .text, isMine: false)
        let mine = ChatPressSubject(kind: .text, isMine: true)
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: true, canBlock: true, canUnsend: false)
                == [.copy, .translate, .report, .hide, .block])
        #expect(ChatPressMenu.rows(mine, translationAvailable: true, canReport: false, canHide: false, canBlock: false, canUnsend: true)
                == [.copy, .translate, .unsend])
        // 그룹장의 내 글: 10분 안이면 [지우기]만(가리기 대신) · 지나면 [가리기].
        #expect(ChatPressMenu.rows(mine, translationAvailable: true, canReport: false, canHide: true, canBlock: false, canUnsend: true)
                == [.copy, .translate, .unsend])
        #expect(ChatPressMenu.rows(mine, translationAvailable: true, canReport: false, canHide: true, canBlock: false, canUnsend: false)
                == [.copy, .translate, .hide])
        // 남의 글에 [지우기]는 서지 않는다(문을 잘못 넘겨도).
        #expect(!ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: false, canUnsend: true).contains(.unsend))
        // 〔답장〕 [답장]은 문이 열린 글에만 — 맨 위(V1027ReplyTests 가 자세히 잰다).
        #expect(!ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: true, canBlock: true, canUnsend: false)
            .contains(.reply))
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: true, canBlock: true, canUnsend: false, canReply: true)
            .first == .reply)
        #expect(ChatPressRow.allCases.first == .reply, "[답장] 자리는 맨 위다")
    }

    @Test("갈래: 이모티콘 · 사진은 번역 없음 · 설명 없는 사진은 복사 없음 · 번역이 안 되는 곳은 번역 없음")
    func kinds() {
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .sticker, isMine: false), translationAvailable: true, canReport: true, canHide: false,
                                   canBlock: false, canUnsend: false) == [.copy, .report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .photo(hasCaption: false), isMine: false), translationAvailable: true, canReport: true,
                                   canHide: false, canBlock: false, canUnsend: false) == [.report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .photo(hasCaption: true), isMine: true), translationAvailable: true, canReport: false,
                                   canHide: false, canBlock: false, canUnsend: true) == [.copy, .unsend])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .text, isMine: false), translationAvailable: false, canReport: true, canHide: false,
                                   canBlock: false, canUnsend: false) == [.copy, .report])
    }

    @Test("지운 글 자리표: 받은 사람은 [신고] 하나 · 막대 없음 · 내 자리표는 덮개를 열지 않는다")
    func unsentPlaceholder() {
        let theirs = ChatPressMenu.rows(ChatPressSubject(kind: .unsent, isMine: false), translationAvailable: true, canReport: true,
                                        canHide: true, canBlock: true, canUnsend: true)
        #expect(theirs == [.report])
        let mine = ChatPressMenu.rows(ChatPressSubject(kind: .unsent, isMine: true), translationAvailable: true, canReport: true,
                                      canHide: true, canBlock: true, canUnsend: true)
        #expect(mine.isEmpty && !ChatPressMenu.opens(rows: mine, showsReactionBar: false))
        #expect(ChatPressMenu.opens(rows: theirs, showsReactionBar: false))
        // 자리표 판정: 본문이 정확히 같고 사진이 없을 때만(계약 §3).
        #expect(ChatUnsendRules.isPlaceholder(body: "지운 글이에요", hasPhoto: false))
        #expect(!ChatUnsendRules.isPlaceholder(body: "지운 글이에요", hasPhoto: true))
        #expect(!ChatUnsendRules.isPlaceholder(body: "지운 글이에요!", hasPhoto: false) && !ChatUnsendRules.isPlaceholder(body: " 지운 글이에요", hasPhoto: false))
    }

    @Test("[지우기] 문: 스위치 · 내 글 · 서버에 닿음 · 자리표 아님 · 10분(+30초) 안")
    func canUnsend() {
        let sent = CpFx.sent
        func can(_ gate: Bool = true, mine: Bool = true, delivered: Bool = true, placeholder: Bool = false, after: TimeInterval) -> Bool {
            ChatUnsendRules.canUnsend(gateOpen: gate, isMine: mine, delivered: delivered, isPlaceholder: placeholder,
                                      sentAt: sent, now: sent.addingTimeInterval(after))
        }
        #expect(can(after: 0) && can(after: 599) && can(after: 629))
        #expect(!can(after: 630), "10분 30초가 지났는데 [지우기]가 선다")
        #expect(!can(false, after: 10), "스위치가 꺼졌는데 선다")
        #expect(!can(mine: false, after: 10) && !can(delivered: false, after: 10) && !can(placeholder: true, after: 10))
    }

    @Test("서버 답 → 갈래: ok 됨 · too_late · not_found/not_member 사라짐 · not_enabled/함수 없음 닫힘 · 그 밖 · 망 실패")
    func outcomes() throws {
        func answer(_ json: String) throws -> ChatUnsendResponse?? { .some(try CpFx.decode(ChatUnsendResponse.self, json)) }
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"ok","changed":true}"#)) == .done)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"ok","changed":false}"#)) == .done, "이미 지운 글(changed false)도 됨")
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"too_late","minutes":10}"#)) == .tooLate)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"not_found"}"#)) == .gone)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"not_member"}"#)) == .gone)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"not_enabled"}"#)) == .closed)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"unauthenticated"}"#)) == .failed)
        #expect(ChatUnsendRules.outcome(try answer(#"{"status":"brand_new_status"}"#)) == .failed, "모르는 상태가 안전한 한 줄로 접히지 않는다")
        #expect(ChatUnsendRules.outcome(.some(nil)) == .closed)
        #expect(ChatUnsendRules.outcome(nil) == .failed)
        #expect(ChatUnsendText.notice(.tooLate) == "보낸 지 10분이 지나 지울 수 없어요" && ChatUnsendText.notice(.failed) == "잠시 뒤 다시 시도해 주세요")
        #expect(ChatUnsendText.notice(.done) == nil && ChatUnsendText.notice(.gone) == nil && ChatUnsendText.notice(.closed) == nil)
        // 옛 서버 · 낯선 모양도 깨지지 않는다.
        #expect(try CpFx.decode(ChatUnsendResponse.self, #"{"status":"ok","changed":"yes","minutes":"x"}"#).status == .ok)
    }

    @Test("요청 몸: message_unsend(p_message_id) · team_chat_unsend(p_team_id · p_message_id)")
    func requests() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let direct = CpFx.body(String(decoding: try encoder.encode(MessageUnsendRequest(pMessageId: "m-1")), as: UTF8.self))
        #expect(direct["p_message_id"] as? String == "m-1" && direct.count == 1)
        let group = CpFx.body(String(decoding: try encoder.encode(TeamChatUnsendRequest(pTeamId: "g-w", pMessageId: 9)), as: UTF8.self))
        #expect(group["p_team_id"] as? String == "g-w" && (group["p_message_id"] as? NSNumber)?.int64Value == 9 && group.count == 2)
    }

    @Test("부트 문: features.chat_unsend — group 모드 ∧ true 일 때만 · 키 없음 · 이상한 값은 닫힘")
    func gate() throws {
        #expect(try CpFx.gates(#""chat_unsend":true"#).chatUnsend)
        #expect(!(try CpFx.gates(mode: "legacy", #""chat_unsend":true"#).chatUnsend))
        #expect(!(try CpFx.gates(#""chat_unsend":false"#).chatUnsend))
        #expect(!(try CpFx.gates(#""team_chat":true"#).chatUnsend), "키가 없는데 열렸다(옛 서버)")
        #expect(!(try CpFx.gates(#""chat_unsend":"yes","team_chat":true"#).chatUnsend))
        #expect(try CpFx.gates(#""chat_unsend":"yes","team_chat":true"#).teamChat, "이상한 값 하나가 다른 문까지 닫았다")
    }

    @Test("보낸 때 줄: '오늘 13:52' · '어제 18:24' · 'M월 D일 09:10'(한국 시각 · 24시간)")
    func sentLine() {
        let now = Date(timeIntervalSince1970: 1_789_621_000)   // 2026-09-17 13:56:40 KST
        #expect(ChatPressText.sentLine(now.addingTimeInterval(-280), now: now) == "오늘 13:52")
        #expect(ChatPressText.sentLine(now.addingTimeInterval(-(19 * 3600 + 32 * 60 + 40)), now: now) == "어제 18:24")
        #expect(ChatPressText.sentLine(now.addingTimeInterval(-(2 * 86400 + 4 * 3600 + 46 * 60 + 40)), now: now) == "9월 15일 09:10")
    }

    @Test("위치: 말풍선 쪽 끝에 맞추고 12 여백 안으로 · 넘치면 셋을 함께 위로 · 그래도 위가 넘치면 위에 맞춘다")
    func layout() {
        let width: CGFloat = 390
        let mine = CGRect(x: 250, y: 400, width: 120, height: 40)
        #expect(ChatPressLayout.alignedCenter(width: 228, bubble: mine, isMine: true, screenWidth: width) == CGFloat(370 - 114))
        let theirs = CGRect(x: 60, y: 400, width: 120, height: 40)
        #expect(ChatPressLayout.alignedCenter(width: 228, bubble: theirs, isMine: false, screenWidth: width) == CGFloat(60 + 114))
        // 긴 받은 말풍선이 오른쪽 끝을 넘기면 오른쪽 여백 12 에 붙는다.
        let wide = CGRect(x: 200, y: 400, width: 100, height: 40)
        #expect(ChatPressLayout.alignedCenter(width: 228, bubble: wide, isMine: false, screenWidth: width) == width - CGFloat(12 + 114))
        #expect(ChatPressLayout.alignedCenter(width: ChatPressLayout.barWidth, bubble: CGRect(x: 0, y: 0, width: 10, height: 10), isMine: true,
                                              screenWidth: width) == CGFloat(12) + ChatPressLayout.barWidth / 2)
        // 넘치지 않으면 그대로.
        #expect(ChatPressLayout.shift(barTop: 300, cardBottom: 600, top: 47, bottom: 810) == CGFloat(0))
        // 아래가 넘치면 위로(카드 아래 끝 = 바닥 - 12).
        #expect(ChatPressLayout.shift(barTop: 500, cardBottom: 900, top: 47, bottom: 810) == CGFloat(810 - 12 - 900))
        // 위로 밀었더니 막대 위가 넘치면 위에 맞춘다.
        #expect(ChatPressLayout.shift(barTop: 100, cardBottom: 900, top: 47, bottom: 810) == CGFloat(47 + 12 - 100))
        #expect(ChatPressLayout.cardHeight(rows: 3) == CGFloat(34 + 3 * 46 + 6))
        #expect(ChatPressLayout.cardWidth == CGFloat(228) && ChatPressLayout.rowHeight == CGFloat(46) && ChatPressLayout.gap == CGFloat(8))
        #expect(ChatPressLayout.liftScale == CGFloat(1.04))
    }
}

// MARK: - 스토어(1:1 · 그룹)

@MainActor
@Suite("1.0.27 — A06 지우기: 1:1 스토어", .serialized)
struct V1027ChatUnsendDirectStoreTests {
    static let peer = "peer-dana"

    private static func harness(unsend: (@Sendable (MobileStubRequest) -> MobileStubResponse?)?) async -> MessagesHarness {
        await MessagesHarness.make { server in
            server.setRows([
                .init(id: "m-1", peer: Self.peer, name: "다나", body: "안녕", epoch: MessagesHarness.base, mine: false, unread: false),
                .init(id: "m-2", peer: Self.peer, name: "다나", body: "보낸 말", epoch: MessagesHarness.base + 60, mine: true, readByPeer: true),
                .init(id: "m-3", peer: Self.peer, name: "다나", body: "지운 글이에요", epoch: MessagesHarness.base + 90, mine: false, unread: false),
            ])
            if let unsend { server.override("message_unsend", unsend) }
        }
    }

    private static func entry(_ id: String, mine: Bool = true, body: String = "보낸 말", at: Date = Date(timeIntervalSince1970: TimeInterval(MessagesHarness.base + 60))) -> MessageHistoryEntry {
        MessageHistoryEntry(id: id, peerUserID: peer, peerName: "다나", peerAvatarURL: nil, body: body, createdAt: at, isMine: mine)
    }

    @Test("문: 스위치가 닫히면 [지우기] 없음 · 열면 내 글 10분 안만 · 자리표는 스위치와 상관없이 자리표")
    func gate() async throws {
        let h = await Self.harness(unsend: nil)
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        let sent = Date(timeIntervalSince1970: TimeInterval(MessagesHarness.base + 60))
        let mine = Self.entry("m-2")
        #expect(!store.canUnsend(mine, now: sent.addingTimeInterval(5)), "스위치가 꺼졌는데 [지우기]가 선다")
        #expect(store.isUnsentPlaceholder(Self.entry("m-3", mine: false, body: "지운 글이에요")), "스위치가 꺼지면 지운 글을 본문째 그린다")
        store.unsendGateOpen = true
        #expect(store.canUnsend(mine, now: sent.addingTimeInterval(5)))
        #expect(!store.canUnsend(mine, now: sent.addingTimeInterval(631)))
        #expect(!store.canUnsend(Self.entry("m-1", mine: false, body: "안녕"), now: sent))
        #expect(!store.canUnsend(Self.entry("m-4", body: "지운 글이에요"), now: sent), "이미 지운 내 글에 [지우기]가 선다")
        #expect(await store.unsend(Self.entry("m-1", mine: false)) == .failed)
        #expect(h.count("message_unsend") == 0, "남의 말로 서버를 불렀다")
    }

    @Test("ok: message_unsend(p_message_id) → 그 말이 곧바로 자리표 · 이력을 다시 읽는다 · 한 줄 없음")
    func ok() async throws {
        let h = await Self.harness(unsend: { _ in .json(#"{"status":"ok","changed":true}"#) })
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.unsendGateOpen = true
        store.conversationDidAppear(peerID: Self.peer, token: UUID())
        await h.settle()
        let before = h.count("message_history_with_reads") + h.count("message_history")
        #expect(await store.unsend(Self.entry("m-2")) == .done)
        let body = CpFx.body(try #require(h.bodies("message_unsend").last))
        #expect(body["p_message_id"] as? String == "m-2")
        #expect(store.unsentIDs.contains("m-2") && store.isUnsentPlaceholder(Self.entry("m-2")))
        #expect(!store.canUnsend(Self.entry("m-2"), now: Date(timeIntervalSince1970: TimeInterval(MessagesHarness.base + 70))))
        #expect(store.unsendNotice == nil)
        #expect(await baseWaitUntil { h.count("message_history_with_reads") + h.count("message_history") > before }, "지운 뒤 이력을 다시 읽지 않았다")
        #expect(store.unsendingIDs.isEmpty)
    }

    @Test("too_late → '보낸 지 10분이 지나 지울 수 없어요' · 글 그대로 / 함수 없음 · not_enabled → [지우기] 닫힘 / 모르는 상태 → 일반 한 줄")
    func refusals() async throws {
        let replies = CpFx.Replies([
            .json(#"{"status":"too_late","minutes":10}"#),
            .json(#"{"status":"whatever_new"}"#),
            .json(#"{"status":"not_enabled"}"#),
        ])
        let h = await Self.harness(unsend: { _ in replies.next() })
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.unsendGateOpen = true
        #expect(await store.unsend(Self.entry("m-2")) == .tooLate)
        #expect(store.unsendNotice?.text == "보낸 지 10분이 지나 지울 수 없어요" && !store.unsentIDs.contains("m-2"))
        #expect(await store.unsend(Self.entry("m-2")) == .failed)
        #expect(store.unsendNotice?.text == "잠시 뒤 다시 시도해 주세요")
        #expect(await store.unsend(Self.entry("m-2")) == .closed)
        #expect(store.unsendClosed && !store.unsendOpen, "not_enabled 인데 [지우기]가 남았다")
        #expect(!store.canUnsend(Self.entry("m-2"), now: Date(timeIntervalSince1970: TimeInterval(MessagesHarness.base + 70))))
        let calls = h.count("message_unsend")
        #expect(await store.unsend(Self.entry("m-2")) == .failed)
        #expect(h.count("message_unsend") == calls, "닫힌 뒤에도 서버를 불렀다")

        // 계정을 바꾸면 닫힘 · 지운 표시가 풀린다(문은 그룹 동기화가 다시 넣는다).
        await h.switchAccount()
        #expect(!store.unsendClosed && store.unsentIDs.isEmpty && store.unsendNotice == nil)
    }

    @Test("함수 없음(404 · PGRST202) → 닫힘 · 한 줄 없음")
    func missingFunction() async throws {
        let h = await Self.harness(unsend: { _ in .missingFunction("message_unsend") })
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.unsendGateOpen = true
        #expect(await store.unsend(Self.entry("m-2")) == .closed)
        #expect(store.unsendClosed && store.unsendNotice == nil)
    }
}

@MainActor
@Suite("1.0.27 — A06 지우기: 그룹 대화방 스토어", .serialized)
struct V1027ChatUnsendGroupStoreTests {
    static let page = """
    {"status":"ok","items":[{"message_id":8,"from":{"user_id":"u-dana","display_name":"다나"},"body":"안녕","created_at":"2026-09-17T04:00:00Z"},
                            {"message_id":9,"from":{"user_id":"\(V1020GroupsSyncTests.me)","display_name":"나"},"body":"보낸 글","created_at":"2026-09-17T05:00:00Z"}]}
    """

    private static func boot(unsend: String?) throws -> AppBootstrap {
        let field = unsend.map { #","chat_unsend":\#($0)"# } ?? ""
        return try CpFx.decode(AppBootstrap.self, """
        {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """)
    }

    private static func openRoom(_ harness: PushHarness, unsend: String? = "true") async throws -> GroupsStore {
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_chat_unread"] = .json(V1020GroupsSyncTests.unread)
            $0["team_chat_page"] = .json(Self.page)
            $0["team_chat_mark_read"] = .json(#"{"status":"ok"}"#)
        }
        sync.apply(try Self.boot(unsend: unsend))
        #expect(await baseWaitUntil { groups.cards["g-w"] != nil })
        await groups.loadRoom("g-w", markRead: false)
        return groups
    }

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "chatunsend")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    @Test("문: features.chat_unsend 가 그룹 · 1:1 둘 다 연다 · 꺼지면 둘 다 닫힘")
    func gateWiring() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let groups = try await Self.openRoom(harness, unsend: nil)
        #expect(!groups.chatUnsendOpen && !groups.unsendMenuOpen)
        #expect(harness.model.messages.unsendGateOpen == false)
        harness.model.groupsSync?.apply(try Self.boot(unsend: "true"))
        #expect(groups.chatUnsendOpen && groups.unsendMenuOpen)
        #expect(harness.model.messages.unsendGateOpen)
        harness.model.groupsSync?.apply(try Self.boot(unsend: "false"))
        #expect(!groups.chatUnsendOpen && !harness.model.messages.unsendGateOpen)
    }

    @Test("ok: team_chat_unsend(p_team_id · p_message_id) → 그 자리가 곧바로 '지운 글이에요'(반응 · 부름 걷음) · 그 글만 다시 읽기")
    func ok() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let groups = try await Self.openRoom(harness)
        let target = try #require(groups.roomMessages["g-w"]?.last)
        #expect(target.isMine)
        #expect(groups.canUnsend(target, now: target.sentAt.addingTimeInterval(60)))
        #expect(!groups.canUnsend(target, now: target.sentAt.addingTimeInterval(700)))
        let other = try #require(groups.roomMessages["g-w"]?.first)
        #expect(!groups.canUnsend(other, now: other.sentAt), "남의 글에 [지우기]가 선다")

        harness.rpc.mutate {
            $0["team_chat_unsend"] = .json(#"{"status":"ok","changed":true}"#)
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":9,"from":{"user_id":"\(V1020GroupsSyncTests.me)","display_name":"나"},"body":"지운 글이에요","created_at":"2026-09-17T05:00:00Z"}]}
            """)
        }
        #expect(await groups.unsend("g-w", messageID: 9))
        let sent = try #require(Self.requests(harness, "team_chat_unsend").last)
        #expect(sent.jsonBody["p_team_id"] as? String == "g-w")
        #expect((sent.jsonBody["p_message_id"] as? NSNumber)?.int64Value == 9)
        let now = try #require(groups.roomMessages["g-w"]?.last)
        #expect(now.kind == .text("지운 글이에요") && GroupsStore.isUnsentPlaceholder(now))
        #expect(now.reactions.isEmpty && now.mentions.isEmpty && !now.callsMe)
        #expect(groups.roomMessages["g-w"]?.first?.kind == .text("안녕"), "다른 글까지 바꿨다")
        #expect((Self.requests(harness, "team_chat_items").last?.jsonBody["p_ids"] as? [NSNumber])?.map(\.int64Value) == [9])
        #expect(!groups.canUnsend(now, now: now.sentAt), "지운 글에 [지우기]가 또 선다")
        #expect(groups.unsendingMessageIDs.isEmpty)
    }

    @Test("거절: too_late 한 줄 · not_found 다시 읽기 · not_enabled 닫힘(다시 안 부름)")
    func refusals() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let groups = try await Self.openRoom(harness)

        harness.rpc.mutate { $0["team_chat_unsend"] = .json(#"{"status":"too_late","minutes":10}"#) }
        #expect(!(await groups.unsend("g-w", messageID: 9)))
        #expect(groups.toast == "보낸 지 10분이 지나 지울 수 없어요" && groups.roomMessages["g-w"]?.last?.kind == .text("보낸 글"))

        harness.rpc.mutate {
            $0["team_chat_unsend"] = .json(#"{"status":"not_found"}"#)
            $0["team_chat_items"] = .json(#"{"status":"ok","items":[]}"#)
        }
        let reads = Self.requests(harness, "team_chat_items").count
        #expect(!(await groups.unsend("g-w", messageID: 9)))
        #expect(Self.requests(harness, "team_chat_items").count > reads, "사라진 글을 다시 읽지 않았다")

        harness.rpc.mutate { $0["team_chat_unsend"] = .json(#"{"status":"not_enabled"}"#) }
        #expect(!(await groups.unsend("g-w", messageID: 9)))
        #expect(groups.chatUnsendClosed && !groups.unsendMenuOpen)
        let calls = Self.requests(harness, "team_chat_unsend").count
        #expect(!(await groups.unsend("g-w", messageID: 9)))
        #expect(Self.requests(harness, "team_chat_unsend").count == calls, "닫힌 뒤에도 서버를 불렀다")
    }
}

// MARK: - 화면 배선(주석 걷은 소스 계약)

@MainActor
@Suite("1.0.27 — A06 꾹 누르기 덮개: 화면 배선")
struct V1027ChatPressWiringTests {
    static let overlay = "Sources/CheckMobileKit/Messages/ChatPressOverlay.swift"
    static let direct = "Sources/CheckMobileKit/Messages/MessagesConversationView.swift"
    static let group = "Sources/CheckMobileKit/Groups/GroupChatViews.swift"
    static let root = "Sources/CheckMobileKit/App/MobileRootView.swift"

    @Test("덮개: 루트 맨 위 한 장 · 흐린 막(재질 + 유리 55%) · 막대 위 8 · 카드 아래 8 · 들어 올림 1.04 · 줄 누름은 애니메이션 없이 닫고 한다")
    func overlayShape() throws {
        let code = try CpFx.code(Self.overlay)
        for needle in [
            ".fill(.ultraThinMaterial).overlay(MobileTheme.glass.opacity(0.55))", ".onTapGesture{presenter.dismiss()}",
            ".accessibilityLabel(Text(ChatPressText.close))", "ChatReactionPicker(mine:reactions.mine){kindin",
            "presenter.perform{reactions.pick(kind)}", "bubble.minY+shift-ChatPressLayout.gap-ChatPressLayout.barHeight/2",
            "bubble.maxY+shift+ChatPressLayout.gap+cardHeight/2", ".scaleEffect(lifted?ChatPressLayout.liftScale:1,anchor:request.isMine?.trailing:.leading)",
            "RoundedRectangle(cornerRadius:MobileTheme.radiusTile,style:.continuous)", "Text(request.sentLine)",
            "presenter.perform(item.action)", "item.row.isDestructive?MobileTheme.danger:MobileTheme.label",
            "transaction.disablesAnimations=true", ".translationPresentation(", ".accessibilityAddTraits(.isModal)",
            "LongPressGesture(minimumDuration:ChatPressTiming.minimumDuration)",
        ] {
            #expect(code.contains(needle), "덮개에 '\(needle)' 가 없다")
        }
        #expect(code.contains("staticletminimumDuration:Double=0.35"))
        let root = try CpFx.code(Self.root)
        #expect(root.contains(".overlay{ChatPressHost(presenter:press)}.environment(press)"), "덮개가 루트 맨 위가 아니다")
        #expect(!root.contains("fullScreenCover") || !root.contains("ChatPressOverlay"), "전체 화면 덮개로 띄우면 뒤 대화가 내려간다")
        #expect(!code.contains("Pics1218"), "시제품 데모 코드를 옮겨 왔다")
    }

    @Test("1:1: 모든 갈래가 같은 덮개 · 지운 글 자리표 · [지우기] 확인 시트 → store.unsend · 실패 한 줄 · 보이스오버 동작")
    func directWiring() throws {
        let code = try CpFx.code(Self.direct)
        #expect(code.contains("isUnsent:store.isUnsentPlaceholder(entry),onUnsend:store.canUnsend(entry,now:now)?{unsendTarget=entry}:nil"))
        #expect(code.contains("AingConfirmSheet(title:ChatUnsendText.confirmTitle,message:ChatUnsendText.confirmBodyDirect,confirmTitle:ChatUnsendText.action,cancelTitle:ChatUnsendText.cancel,destructive:true,"))
        #expect(code.contains("Task{awaitstore.unsend(entry)}"))
        #expect(code.contains("}elseifletnotice=store.unsendNotice{ChatReactionNoticeLine(text:notice.text,serial:notice.serial)"))
        #expect(code.contains("canHide:false,canBlock:false,canUnsend:onUnsend!=nil,"), "1:1 덮개에 가리기 · 차단이 섰다")
        #expect(code.contains("ifletcopyText{Button(MessagesBubbleCopy.title){MessagesBubbleCopy.copy(copyText)}}"), "보이스오버 [복사]가 없다")
        #expect(code.contains("ForEach(menuRows.filter{$0!=.copy},id:\\.self){rowinButton(row.title(group:false),action:action(for:row))}"))
        #expect(code.contains("ifshowsReactionBar,letopenPress{Button(ChatReactionText.react,action:openPress)}"))
        #expect(code.contains("ifpress?.isPresenting!=true{onOpenPhoto?(photo)}"), "덮개를 연 손을 떼며 사진이 크게 열린다")
        #expect(code.contains("isUnsent?ChatUnsendRules.placeholder"), "지운 글 보이스오버가 본문을 읽는다")
    }

    @Test("그룹: 갈래마다 같은 덮개 · 가린 글 [다시 보이기] · [지우기] 확인 시트 → groups.unsend · 동기화가 문을 넣는다")
    func groupWiring() throws {
        let code = try CpFx.code(Self.group)
        #expect(code.contains("isUnsent:GroupsStore.isUnsentPlaceholder(message),onUnsend:unsendAction(message),"))
        #expect(code.contains("groups.canUnsend(message,now:now())?{unsendTarget=GroupChatUnsendTarget(messageID:message.id)}:nil"))
        #expect(code.contains("AingConfirmSheet(title:ChatUnsendText.confirmTitle,message:ChatUnsendText.confirmBodyGroup,confirmTitle:ChatUnsendText.action,"))
        #expect(code.contains("Task{awaitgroups.unsend(groupID,messageID:target.messageID)}"))
        #expect(code.contains("ChatUnsentPlaceholder().chatPressGesture(open)"))
        #expect(code.contains("MessagesStickerBubble(art:drawn.art,isPending:message.isPending).contentShape(Rectangle()).chatPressGesture(open)"))
        #expect(code.contains("ifinteractive,press?.isPresenting!=true{onOpenPhoto(attachment)}"))
        #expect(!code.contains(".contextMenu"), "그룹 말풍선에 시스템 길게 누름 메뉴가 남았다")
        #expect(code.contains("pressActions(withCopy:false)") && code.contains("pressActions(withCopy:true)"))
        let sync = try CpFx.code("Sources/CheckMobileKit/Groups/GroupsSync.swift")
        #expect(sync.contains("groups.chatUnsendOpen=groups.teamChatOpen&&gates.chatUnsend"))
        #expect(sync.contains("context.links.messages?.unsendGateOpen=gates.chatUnsend"))
        #expect(sync.contains("tryawaits.unsendGroupChatMessage(accessToken:a.accessToken,teamID:groupID,messageID:messageID)"))
    }
}
