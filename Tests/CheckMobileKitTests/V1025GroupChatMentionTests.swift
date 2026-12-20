import AppKit
import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · '@이름'〕 아이폰 그룹 대화방 부르기 — 대표 #d_KTgASmLvh9MM "추천안대로 만들기".
// 공용 규칙(59fbda3c → c937fefb)은 `GroupChatMentionRulesTests` 가 잰다. 여기는 아이폰 몫: 서버 글 → 화면 상태 · 쓰기 칸 상태 ·
// 보내기(p_mentions · too_many_mentions) · 명단 읽기 차례 · 말풍선 칠하기 · 누름 판정 · 화면 소스 대조(아이폰 화면은 맥 스위트가 못 본다).

private enum M25 {
    static let me = "a1111111-2222-4333-8444-000000000001"   // PushHarness.userID
    static let dana = "b2222222-0000-4000-8000-000000000002"
    static let minjun = "c3333333-0000-4000-8000-000000000003"
    static let seo = "d4444444-0000-4000-8000-000000000004"

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    static let board = """
    {"status":"ok","team":{"team_id":"g-w","name":"주말 스터디"},
     "members":[
      {"user_id":"\(me)","display_name":"지우","role":"owner"},
      {"user_id":"\(dana)","display_name":"다나","role":"member"},
      {"user_id":"\(minjun)","display_name":"민준","role":"deputy"},
      {"user_id":"\(seo)","display_name":"서연","role":"member"},
      {"user_id":"e5555555-0000-4000-8000-000000000005","display_name":null,"role":"member"}]}
    """

    static func candidate(_ id: String, _ name: String) -> GroupChatMentionCandidate {
        GroupChatMentionCandidate(userID: id, name: name)
    }

    static var fonts: MessagesBubbleMarkdown.Fonts { .system(sizes: [16, 22, 20, 17]) }
    static let text = NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)
    static let link = NSColor(srgbRed: 0, green: 0.3, blue: 0.9, alpha: 1)
    static var colors: MessagesBubbleMarkdown.Colors { .init(text: text, link: link, disclosure: text) }

    static func painted(_ body: String, _ mentions: [GroupChatMention], isMine: Bool = false, format: ChatMarkdownFormat = .full) -> NSAttributedString {
        let drawn = MessagesBubbleMarkdown.attributed(AingStickerText.preview(for: body), fonts: fonts, colors: colors, format: format)
        return MessagesBubbleMarkdown.withMentions(drawn, body: body, mentions: mentions, isMine: isMine, linkColor: link)
    }

    /// 칠한 구간(그린 글 · 사람 id).
    static func spans(_ painted: NSAttributedString) -> [String] {
        var out: [String] = []
        let text = painted.string as NSString
        painted.enumerateAttribute(MessagesBubbleMarkdown.mentionKey, in: NSRange(location: 0, length: painted.length)) { value, range, _ in
            guard let id = value as? String else { return }
            out.append("\(text.substring(with: range))=\(id)")
        }
        return out
    }

    static func attribute<T>(_ key: NSAttributedString.Key, of part: String, in painted: NSAttributedString) -> T? {
        let range = (painted.string as NSString).range(of: part)
        guard range.location != NSNotFound else { return nil }
        return painted.attribute(key, at: range.location + range.length / 2, effectiveRange: nil) as? T
    }

    @MainActor static func code(_ relative: String) throws -> String {
        try IntegrationContractTests.code(relative).filter { !$0.isWhitespace }
    }
}

// MARK: - 서버 글 → 화면 상태

@Suite("1.0.25 '@이름' — 서버 글 · 안 읽음 → 화면 상태")
struct V1025GroupChatMentionMappingTests {
    @Test("글: 부른 자리 · 나를 부름이 화면 상태로 — 내 글은 테두리 없음 · 운영자가 가린 글은 자리 · 테두리 모두 없음")
    func messageMapping() throws {
        let theirs = try M25.decode(GroupChatMessage.self, """
        {"message_id":7,"from":{"user_id":"\(M25.dana)","display_name":"다나"},"body":"@지우 회의 3시",
         "mentions":[{"user_id":"\(M25.me)","start":0,"length":3}],"mentions_me":true,"created_at":"2026-12-08T01:00:00Z"}
        """)
        let state = GroupsServerMapping.message(theirs, myUserID: M25.me)
        #expect(state.mentions == [GroupChatMention(userId: M25.me, start: 0, length: 3)] && state.callsMe)

        let mine = try M25.decode(GroupChatMessage.self, """
        {"message_id":8,"from":{"user_id":"\(M25.me)","display_name":"지우"},"body":"@다나 고마워",
         "mentions":[{"user_id":"\(M25.dana)","start":0,"length":3}],"mentions_me":true}
        """)
        let mineState = GroupsServerMapping.message(mine, myUserID: M25.me)
        #expect(mineState.mentions.count == 1 && !mineState.callsMe, "내 글에 금색 테두리를 둘렀다")

        let hidden = try M25.decode(GroupChatMessage.self, """
        {"message_id":9,"from":{"user_id":"\(M25.dana)"},"body":"@지우 x","hidden":true,
         "mentions":[{"user_id":"\(M25.me)","start":0,"length":3}],"mentions_me":true}
        """)
        let hiddenState = GroupsServerMapping.message(hidden, myUserID: M25.me)
        #expect(hiddenState.mentions.isEmpty && !hiddenState.callsMe, "가린 글을 칠하거나 테두리를 둘렀다")

        let old = try M25.decode(GroupChatMessage.self, #"{"message_id":10,"from":{"user_id":"x"},"body":"@지우 옛 서버"}"#)
        let oldState = GroupsServerMapping.message(old, myUserID: M25.me)
        #expect(oldState.mentions.isEmpty && !oldState.callsMe, "칸이 없는 옛 서버 글")
    }

    @Test("대화방 목록 줄: mentions_unread > 0 이면 '@' — 방 알림을 끈 방에도 · 0 · 칸 없음은 아님 · 읽어 주기 값")
    func listRow() throws {
        let unread = try M25.decode(GroupChatUnreadList.self, """
        {"status":"ok","items":[{"team_id":"g-a","unread":3,"mentions_unread":1,"muted":true},
                                {"team_id":"g-b","unread":2,"mentions_unread":0},
                                {"team_id":"g-c","unread":1}]}
        """)
        let summaries = try M25.decode(GroupList.self, """
        {"status":"ok","teams":[{"team_id":"g-a","name":"가"},{"team_id":"g-b","name":"나"},{"team_id":"g-c","name":"다"}]}
        """).groups
        let rows = GroupsServerMapping.chatRows(unread, summaries: summaries)
        #expect(rows.map(\.mentionsUnread) == [true, false, false], "\(rows.map(\.mentionsUnread))")
        #expect(rows[0].muted, "기준선: 첫 방은 알림을 끈 방")
        #expect(GroupsRules.chatRowMentionValue(rows[0]) == "나를 부른 글이 있어요")
        #expect(GroupsRules.chatRowMentionValue(rows[1]) == nil)
        #expect(GroupChatMentionText.listTail.hasSuffix(GroupsRules.chatRowMentionValue(rows[0]) ?? "?"), "세 기기 같은 글에서 벗어났다")
    }

    @MainActor
    @Test("방을 읽음으로 · [모두 읽음]: '@' 도 함께 걷힌다")
    func markReadClearsMention() {
        let store = GroupsStore()
        store.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3, unread: 2, mentionsUnread: true),
                               GroupChatRowState(id: "g-b", name: "나", memberCount: 3, unread: 1, mentionsUnread: true)],
                        messages: ["g-a": [GroupChatMessageState(id: 5, isMine: false, senderName: "다나", kind: .text("x"), sentAt: Date())]])
        store.markRoomRead("g-a")
        #expect(store.chatRow("g-a")?.mentionsUnread == false && store.chatRow("g-b")?.mentionsUnread == true)
        store.markAllChatsReadLocal()
        #expect(store.chatRow("g-b")?.mentionsUnread == false)
    }
}

// MARK: - 쓰기 칸 상태(초안과 함께 쥔 고른 사람)

@Suite("1.0.25 '@이름' — 쓰기 칸 고르기 상태")
struct V1025GroupChatMentionDraftTests {
    @Test("쓰기 칸 커서 → UTF-16 자리: 글 밖 자리(앞 글의 자리)는 nil 이고 멈추지 않는다 · 한글 · 이모지 · 끝 자리는 UTF-16 으로")
    @MainActor
    func cursorFromFieldNeverTraps() throws {
        // 12-11 시뮬레이터: 대화방을 열자마자 `utf16Offset(in:)` 범위 검사로 앱이 멈췄다(칸의 자리가 지금 글보다 뒤).
        let longer = "안녕하세요 반가워요"
        #expect(GroupChatMentionDraft.cursorUTF16(longer.endIndex, in: "") == nil)
        #expect(GroupChatMentionDraft.cursorUTF16(longer.endIndex, in: "안녕") == nil)
        let korean = "가나다"
        #expect(GroupChatMentionDraft.cursorUTF16(korean.index(korean.startIndex, offsetBy: 2), in: korean) == 2)
        #expect(GroupChatMentionDraft.cursorUTF16(korean.endIndex, in: korean) == 3)
        let emoji = "a😀b"
        #expect(GroupChatMentionDraft.cursorUTF16(emoji.index(emoji.startIndex, offsetBy: 2), in: emoji) == 3, "이모지는 UTF-16 두 칸")
        #expect(GroupChatMentionDraft.cursorUTF16("".startIndex, in: "") == 0)
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        #expect(view.contains("GroupChatMentionDraft.cursorUTF16(range.upperBound, in: draft)") && !view.contains("utf16Offset(in: draft)"),
                "대화방이 칸의 자리를 다시 바로 센다(글 밖 자리면 멈춘다)")
    }

    @Test("'@' 를 치면 검색어 · 고르면 '@별명 ' 과 그 뒤 커서 · 같은 사람은 한 번 · 이어 치는 동안 목록이 다시 안 뜬다 · 지워 짧아지면 다시 뜬다")
    func pickAndQuiet() throws {
        var draft = GroupChatMentionDraft()
        let text = "회의 @다"
        let query = try #require(draft.query(text: text, cursor: text.utf16.count))
        #expect(query.text == "다" && query.start == 3)
        let first = draft.pick(M25.candidate(M25.dana.uppercased(), "다나"), query: query, text: text)
        let result = try #require(first)
        #expect(result.text == "회의 @다나 " && result.cursor == result.text.utf16.count)
        #expect(draft.picked == [GroupChatPickedMention(userID: M25.dana, name: "다나")], "id 를 소문자로 쥐지 않았다")

        // 고른 바로 뒤 · 이어 치는 동안은 목록이 없다(같은 '@' 자리에서 같은 글로 시작).
        #expect(draft.query(text: result.text, cursor: result.cursor) == nil, "고른 바로 뒤에 목록이 다시 떴다")
        let typed = result.text + "3시"
        #expect(draft.query(text: typed, cursor: typed.utf16.count) == nil, "이어 치는데 목록이 다시 떴다")
        // 지워서 '@다' 로 짧아지면 다시 연다.
        let shorter = "회의 @다"
        #expect(draft.query(text: shorter, cursor: shorter.utf16.count)?.text == "다", "지워 짧아졌는데 목록이 안 뜬다")
        // 다른 '@' 는 처음부터 뜬다.
        let second = typed + " @민"
        #expect(draft.query(text: second, cursor: second.utf16.count)?.text == "민")
        // 같은 사람을 또 골라도 한 번만 쥔다.
        let again = try #require(draft.query(text: second, cursor: second.utf16.count))
        let pickedAgain = draft.pick(M25.candidate(M25.dana, "다나"), query: again, text: second)
        let picked = try #require(pickedAgain)
        #expect(draft.picked.count == 1 && picked.text.hasSuffix("@다나 "))
        // 커서가 없으면(칸을 안 눌렀다) 목록 없음.
        #expect(draft.query(text: "@다", cursor: nil) == nil)
    }

    @Test("10명이 차면 새 사람은 못 고른다(글 그대로) · 이미 부른 사람은 된다 · 안내 한 줄 · 비우면 다시")
    func fullAtTen() throws {
        var draft = GroupChatMentionDraft()
        var text = ""
        for index in 0..<10 {
            text += "@"
            let query = try #require(draft.query(text: text, cursor: text.utf16.count))
            let next = draft.pick(M25.candidate("u-\(index)", "사람\(index)"), query: query, text: text)
            text = try #require(next).text
        }
        #expect(draft.isFull(text: text) && draft.picked.count == 10)
        text += "@"
        let query = try #require(draft.query(text: text, cursor: text.utf16.count))
        #expect(draft.pick(M25.candidate("u-new", "새사람"), query: query, text: text) == nil, "11번째 사람을 골랐다")
        #expect(!draft.canPick("u-new", text: text) && draft.canPick("U-3", text: text), "이미 부른 사람을 막았다")
        #expect(draft.pick(M25.candidate("u-3", "사람3"), query: query, text: text) != nil)
        // 글에서 한 사람을 지우면 다시 자리가 난다(글에 남은 사람만 센다).
        let removed = text.replacingOccurrences(of: "@사람0 ", with: "")
        #expect(!draft.isFull(text: removed) && draft.canPick("u-new", text: removed))
        draft.clear()
        #expect(draft.picked.isEmpty)
        draft.restore([GroupChatPickedMention(userID: "u-1", name: "사람1")])
        #expect(draft.picked.count == 1)
    }

    @Test("빼는 사람: 차단해서 걷어낸 사람 + 차단 목록 — 소문자로 합친다")
    func excluded() {
        let set = GroupsRules.mentionExcluded(hidden: ["ABC"], blocked: [BlockedUser(userID: " Def ", name: "x", avatarURL: nil, blockedAt: nil)])
        #expect(set == ["abc", "def"])
    }
}

// MARK: - 보내기 · 명단 읽기 차례(스토어)

@MainActor
@Suite("1.0.25 '@이름' — 보내기 · 명단")
struct V1025GroupChatMentionStoreTests {
    private static func store(_ calls: BaseLockedBox<[GroupWrite]>, answer: @escaping @Sendable (GroupWrite) -> GroupWriteResult) -> GroupsStore {
        let store = GroupsStore()
        store.applyChat(rows: [GroupChatRowState(id: "g-w", name: "주말", memberCount: 5)])
        store.writeCall = { write in
            calls.mutate { $0.append(write) }
            return answer(write)
        }
        return store
    }

    private static func mentions(_ write: GroupWrite?) -> [String]? {
        guard case .chatSend(_, _, _, let mentions, _) = write else { return nil }
        return mentions
    }

    @Test("보내기: 글에 남은 고른 사람만 p_mentions(고른 차례 · 소문자) — 지운 이름 · 손으로 친 이름은 싣지 않는다 · 다시 보내기도 같은 사람")
    func sendCarriesPresentPicks() async throws {
        let calls = BaseLockedBox<[GroupWrite]>([])
        let failFirst = BaseLockedBox(true)
        let store = Self.store(calls) { _ in
            if failFirst.get() { failFirst.mutate { $0 = false }; return .failed }
            return .chatSent(messageID: 77, at: nil)
        }
        let picked = [GroupChatPickedMention(userID: M25.minjun, name: "민준"), GroupChatPickedMention(userID: M25.dana, name: "다나"),
                      GroupChatPickedMention(userID: M25.seo, name: "서연")]
        // 서연은 골랐다가 글에서 지웠고, '@하린' 은 손으로 쳤다.
        #expect(await store.send("g-w", text: "  @다나 @민준 @하린 3시  ", mentions: picked, now: Date()))
        #expect(Self.mentions(calls.get().last) == [M25.minjun, M25.dana], "\(String(describing: Self.mentions(calls.get().last)))")
        let failed = try #require(store.roomMessages["g-w"]?.last)
        #expect(failed.sendFailed, "기준선: 첫 보내기는 실패")
        await store.resend("g-w", localID: failed.id)
        #expect(Self.mentions(calls.get().last) == [M25.minjun, M25.dana], "다시 보내기가 부른 사람을 잃었다")
        #expect(store.roomMessages["g-w"]?.last?.id == 77)

        // 고른 사람이 없으면 빈 배열(선에서 키째 빠진다 — 공용 시험이 바이트를 잰다).
        _ = await store.send("g-w", text: "@다나 손으로", now: Date())
        #expect(Self.mentions(calls.get().last) == [])
    }

    @Test("서버 too_many_mentions: 보내는 중 줄을 걷고 '10명까지' 안내 · false(쓰기 칸이 글 · 고른 사람을 되돌린다)")
    func tooManyRestores() async throws {
        let calls = BaseLockedBox<[GroupWrite]>([])
        let store = Self.store(calls) { _ in .mentionsRefused }
        let ok = await store.send("g-w", text: "@다나 hi", mentions: [GroupChatPickedMention(userID: M25.dana, name: "다나")], now: Date())
        #expect(!ok, "거절됐는데 보냈다고 했다")
        #expect(store.roomMessages["g-w"]?.isEmpty ?? true, "거절된 글이 보내는 중 · 실패 줄로 남았다")
        #expect(store.toast == GroupChatMentionText.tooMany && store.toast == "한 글에 10명까지 부를 수 있어요")
    }

    @Test("명단: 방에 들어와 처음 '@' 에서 한 번만 · 방을 나갔다 오면 · team 신호 뒤에 다시 · 나 · 뺄 사람 · 별명 없는 사람은 목록에 없다")
    func rosterOncePerVisit() throws {
        let store = GroupsStore()
        store.apply(items: [GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 5)], cards: [])
        let asked = BaseLockedBox<[GroupRefresh]>([])
        store.refreshCall = { refresh in asked.mutate { $0.append(refresh) } }
        store.currentUserID = { M25.me.uppercased() }
        #expect(store.mentionCandidates("g-w", query: "", excluded: []).isEmpty, "현황을 받기 전인데 목록이 있다")

        store.mentionRosterWanted("g-w")
        store.mentionRosterWanted("g-w")
        #expect(asked.get() == [.mentionRoster(groupID: "g-w")], "\(asked.get())")
        store.mentionRoomLeft("g-w")
        store.mentionRosterWanted("g-w")
        #expect(asked.get().count == 2, "방을 다시 열었는데 명단을 안 읽었다")
        store.mentionRostersMayHaveChanged()
        store.mentionRosterWanted("g-w")
        #expect(asked.get().count == 3, "team 신호 뒤 다음 '@' 에서 명단을 안 읽었다")

        store.applyBoard("g-w", try M25.decode(GroupBoard.self, M25.board), at: Date())
        let all = store.mentionCandidates("g-w", query: "", excluded: [M25.seo])
        #expect(all.map(\.name) == ["다나", "민준"], "나 · 뺄 사람 · 별명 없는 사람이 남았다: \(all.map(\.name))")
        #expect(store.mentionCandidates("g-w", query: "민", excluded: []).map(\.name) == ["민준"])
    }
}

// MARK: - 서버 왕복(GroupsSync)

@MainActor
@Suite("1.0.25 '@이름' — 서버 왕복")
struct V1025GroupChatMentionSyncTests {
    static let groupBoot = """
    {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true},
     "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":false,"age_confirmed":false,"terms_version":"2026-09-18"},
     "limits":{"teams_max":4}}
    """
    static let teamMine = """
    {"status":"ok","mode":"group","teams":[{"team_id":"g-w","name":"주말 스터디","role":"owner","member_count":5,"chat_unread":0}]}
    """

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "mention")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    @Test("보내기: p_mentions 를 싣는다 · too_many_mentions → 줄을 걷고 안내 · 명단 읽기는 현황 하나만(순위 · 요청 안 읽음) · 나는 목록에 없다")
    func roundTrip() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_chat_unread"] = .json(#"{"status":"ok","items":[{"team_id":"g-w","unread":0,"mentions_unread":2}]}"#)
            $0["team_status_board"] = .json(M25.board)
            $0["team_chat_send"] = .json(#"{"status":"too_many_mentions","max_mentions":10}"#)
        }
        sync.apply(try M25.decode(AppBootstrap.self, Self.groupBoot))
        #expect(await baseWaitUntil { groups.chatRow("g-w") != nil })
        #expect(groups.chatRow("g-w")?.mentionsUnread == true, "서버 mentions_unread 를 줄에 안 옮겼다")

        let ok = await groups.send("g-w", text: "@다나 회의", mentions: [GroupChatPickedMention(userID: M25.dana, name: "다나")], now: Date())
        let body = try #require(Self.requests(harness, "team_chat_send").last?.bodyText)
        #expect(body.contains("\"p_mentions\":[\"\(M25.dana)\"]"), "\(body)")
        #expect(!ok && (groups.roomMessages["g-w"] ?? []).isEmpty && groups.toast == GroupChatMentionText.tooMany)

        let boardsBefore = Self.requests(harness, "team_status_board").count
        groups.mentionRosterWanted("g-w")
        #expect(await baseWaitUntil { Self.requests(harness, "team_status_board").count > boardsBefore })
        #expect(await baseWaitUntil { !groups.mentionCandidates("g-w", query: "", excluded: []).isEmpty })
        #expect(groups.mentionCandidates("g-w", query: "", excluded: []).map(\.name) == ["다나", "민준", "서연"], "나를 목록에 넣었다")
    }

    @Test("실시간 team 신호(들어옴 · 나감 · 역할): 다음 '@' 에서 명단을 다시 읽는다")
    func teamSignalResetsRoster() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        let asked = BaseLockedBox<[GroupRefresh]>([])
        groups.refreshCall = { refresh in asked.mutate { $0.append(refresh) } }
        groups.mentionRosterWanted("g-w")
        groups.mentionRosterWanted("g-w")
        #expect(asked.get() == [.mentionRoster(groupID: "g-w")])
        sync.handle(.team)
        groups.mentionRosterWanted("g-w")
        #expect(asked.get() == [.mentionRoster(groupID: "g-w"), .mentionRoster(groupID: "g-w")], "team 신호 뒤에 명단을 다시 읽지 않는다")
    }

    /// 명단 읽기는 현황 하나만 — 순위 · 가입 요청은 읽지 않는다. 앱이 그 사이 스스로 그룹 현황을 다시 읽을 수 있어 요청 수로는 못 가른다(전체 스위트에서 흔들림 실측) —
    /// 문(`.mentionRoster`)이 가는 곳과 그 함수의 몸을 소스로 잰다.
    @Test("명단 읽기 문: .mentionRoster → refreshMentionRoster(현황만) — 순위 · 요청을 안 읽는다")
    func rosterReadsBoardOnly() throws {
        let code = try M25.code("Sources/CheckMobileKit/Groups/GroupsSync.swift")
        #expect(code.contains("case.mentionRoster(letid):coalesce(\"roster:\\(id)\"){await$0.refreshMentionRoster(id)}"))
        let start = try #require(code.range(of: "packagefuncrefreshMentionRoster(_groupID:String)async{"))
        let end = try #require(code.range(of: "packagefuncapplyDetail(", range: start.upperBound..<code.endIndex))
        let body = String(code[start.upperBound..<end.lowerBound])
        #expect(body.contains("fetchGroupBoard(") && body.contains("applyDetail(groupID,board:board,ranking:nil,requests:nil)"))
        #expect(!body.contains("fetchPersonRanking") && !body.contains("fetchJoinRequests"), "명단 읽기가 순위 · 요청까지 읽는다")
    }
}

// MARK: - 말풍선 칠하기 · 누름

@MainActor
@Suite("1.0.25 '@이름' — 말풍선 칠하기 · 누름")
struct V1025GroupChatMentionBubbleTests {
    @Test("받은 글: 링크 색 · 반굵게 · 사람 id · 내 글: 굵게 · 색 그대로 — 그 밖 글자는 그대로")
    func paint() {
        let body = "@다나 회의 @민준"
        let mentions = [GroupChatMention(userId: M25.dana.uppercased(), start: 0, length: 3), GroupChatMention(userId: M25.minjun, start: 7, length: 3)]
        let theirs = M25.painted(body, mentions)
        #expect(M25.spans(theirs) == ["@다나=\(M25.dana)", "@민준=\(M25.minjun)"], "\(M25.spans(theirs))")
        let color: NSColor? = M25.attribute(.foregroundColor, of: "@다나", in: theirs)
        #expect(color == M25.link)
        let font: NSFont? = M25.attribute(.font, of: "@다나", in: theirs)
        let regular: NSFont? = M25.attribute(.font, of: "회의", in: theirs)
        #expect(font != regular && font?.pointSize == regular?.pointSize, "이름 글꼴을 안 바꿨거나 크기가 달라졌다: \(String(describing: font))")
        // 굵기는 정한 값으로 잰다(맥 글꼴의 굵기 표식은 반굵게에도 서서 글꼴 표식으로는 반굵게 · 굵게를 못 가른다).
        #expect(MessagesBubbleMarkdown.mentionWeight(isMine: false, strong: false) == .semibold)
        #expect(MessagesBubbleMarkdown.mentionWeight(isMine: true, strong: false) == .bold)
        #expect(MessagesBubbleMarkdown.mentionWeight(isMine: true, strong: true) == nil && MessagesBubbleMarkdown.mentionWeight(isMine: false, strong: true) == nil)
        let plainColor: NSColor? = M25.attribute(.foregroundColor, of: "회의", in: theirs)
        #expect(plainColor == M25.text)

        let mine = M25.painted(body, mentions, isMine: true)
        let mineFont: NSFont? = M25.attribute(.font, of: "@민준", in: mine)
        let mineColor: NSColor? = M25.attribute(.foregroundColor, of: "@민준", in: mine)
        let mineRegular: NSFont? = M25.attribute(.font, of: "회의", in: mine)
        #expect(mineFont != mineRegular && mineColor == M25.text, "내 글은 굵게 · 색 그대로: \(String(describing: mineFont))")
    }

    @Test("서식으로 글이 바뀌어도 같은 이름을 칠한다 · 링크와 겹치면 안 칠함 · 자리가 틀리면 버림 · 자리 없으면 그대로")
    func shiftedAndRefused() {
        let bold = "**공지** @다나 확인"
        let shifted = M25.painted(bold, [GroupChatMention(userId: M25.dana, start: 7, length: 3)])
        #expect(shifted.string == "공지 @다나 확인" && M25.spans(shifted) == ["@다나=\(M25.dana)"], "\(shifted.string) \(M25.spans(shifted))")

        let linked = "[@다나](https://a.example/x) 봐"
        let overLink = M25.painted(linked, [GroupChatMention(userId: M25.dana, start: 1, length: 3)])
        #expect(M25.spans(overLink).isEmpty, "링크와 겹친 이름을 칠했다")

        let wrong = M25.painted("다나 @x", [GroupChatMention(userId: M25.dana, start: 0, length: 2)])
        #expect(M25.spans(wrong).isEmpty, "'@' 로 시작하지 않는 자리를 칠했다")
        let none = MessagesBubbleMarkdown.attributed("@다나", fonts: M25.fonts, colors: M25.colors)
        #expect(MessagesBubbleMarkdown.withMentions(none, body: "@다나", mentions: [], isMine: false, linkColor: M25.link) === none)
    }

    @Test("이미 굵은 글자(제목 · **)의 이름은 굵게 그대로 — 가늘어지지 않는다")
    func boldStaysBold() {
        // 칠한 뒤 글꼴 = 서식이 그린 그 글꼴 그대로(같은 것).
        func kept(_ body: String, _ start: Int) -> Bool {
            let drawn = MessagesBubbleMarkdown.attributed(body, fonts: M25.fonts, colors: M25.colors)
            let painted = MessagesBubbleMarkdown.withMentions(drawn, body: body, mentions: [GroupChatMention(userId: M25.dana, start: start, length: 3)],
                                                              isMine: false, linkColor: M25.link)
            let before: NSFont? = M25.attribute(.font, of: "@다나", in: drawn)
            let after: NSFont? = M25.attribute(.font, of: "@다나", in: painted)
            return M25.spans(painted).count == 1 && before != nil && before === after
        }
        #expect(kept("**@다나 공지**", 2), "** 굵은 이름이 바뀌었다")
        let painted = M25.painted("**@다나 공지**", [GroupChatMention(userId: M25.dana, start: 2, length: 3)])
        #expect(painted.attribute(MessagesBubbleMarkdown.strongKey, at: 0, effectiveRange: nil) as? Bool == true, "굵은 조각 표식이 없다")
        // 제목 줄(##)도 그대로.
        #expect(kept("## @다나 공지", 3), "제목 줄 이름이 바뀌었다")
        // 보통 글자에는 표식이 없다(반굵게로 칠한다).
        let plain = M25.painted("@다나 공지", [GroupChatMention(userId: M25.dana, start: 0, length: 3)])
        #expect(plain.attribute(MessagesBubbleMarkdown.strongKey, at: 0, effectiveRange: nil) == nil)
    }

    @Test("보이스오버 동작: '프로필 보기: @이름'(그린 글자 그대로) · 칠한 이름만 · 같은 사람 같은 글자는 한 번")
    func actions() {
        let body = "@다나 @다나 [@민준](https://x.example) @서연"
        let ns = body as NSString
        #expect(ns.range(of: "@민준").location == 9, "기준선: 자리 셈")
        let mentions = [GroupChatMention(userId: M25.dana, start: 0, length: 3), GroupChatMention(userId: M25.dana, start: 4, length: 3),
                        GroupChatMention(userId: M25.minjun, start: 9, length: 3),
                        GroupChatMention(userId: M25.seo, start: ns.range(of: "@서연").location, length: 3)]
        let actions = MessagesBubbleMarkdown.mentionActions(shown: body, body: body, mentions: mentions, isMine: false, format: .full)
        #expect(actions.map(\.title) == ["프로필 보기: @다나", "프로필 보기: @서연"], "\(actions.map(\.title))")
        #expect(actions.first?.fallbackName == "다나" && actions.first?.userID == M25.dana)
        #expect(MessagesBubbleMarkdown.mentionActions(shown: body, body: body, mentions: [], isMine: false, format: .full).isEmpty)
    }

    @Test("누름: 칠한 이름 위면 그 사람 · 다른 글자는 아님 · 링크가 먼저 · 고르는 중이면 아무것도 안 연다")
    func tap() throws {
        let body = "회의는 @다나 와 https://a.example 에서"
        let painted = M25.painted(body, [GroupChatMention(userId: M25.dana, start: 4, length: 3)])
        let engine = MessagesBubbleTextLayout.Engine()
        engine.set(painted)
        let width: CGFloat = 520
        engine.layout(width: width)
        func center(_ part: String) throws -> CGPoint {
            let range = (engine.storage.string as NSString).range(of: part)
            try #require(range.location != NSNotFound)
            let glyphs = engine.layoutManager.glyphRange(forCharacterRange: NSRange(location: range.location + range.length / 2, length: 1),
                                                         actualCharacterRange: nil)
            let box = engine.layoutManager.boundingRect(forGlyphRange: glyphs, in: engine.container)
            return CGPoint(x: box.midX, y: box.midY)
        }
        #expect(engine.mention(at: try center("@다나"), width: width) == M25.dana)
        #expect(engine.mention(at: try center("회의는"), width: width) == nil)
        #expect(engine.mention(at: try center("a.example"), width: width) == nil)
        #expect(engine.link(at: try center("a.example"), width: width) != nil, "기준선: 링크 판정은 그대로")
        let url = URL(string: "https://a.example")!
        #expect(MessagesBubbleSelection.tapTarget(selectedLength: 0, link: url, mention: M25.dana) == .link(url))
        #expect(MessagesBubbleSelection.tapTarget(selectedLength: 0, link: nil, mention: M25.dana) == .mention(M25.dana))
        #expect(MessagesBubbleSelection.tapTarget(selectedLength: 2, link: nil, mention: M25.dana) == nil)
    }
}

// MARK: - 화면 소스 대조(아이폰 화면은 맥 스위트가 그리지 못한다)

@MainActor
@Suite("1.0.25 '@이름' — 화면 소스 대조")
struct V1025GroupChatMentionViewContractTests {
    static let views = "Sources/CheckMobileKit/Groups/GroupChatViews.swift"
    static let conversation = "Sources/CheckMobileKit/Messages/MessagesConversationView.swift"

    @Test("쓰기 칸: 커서를 쥔 칸 · 고르기 상자는 쓰기 칸 바로 위 · 첫 '@' 에서 명단 · 차단 목록 · 보내면 고른 사람을 싣고 거절이면 되돌림 · 나가면 명단을 놓음")
    func composer() throws {
        let code = try M25.code(Self.views)
        #expect(code.contains("TextField(GroupsText.composerPlaceholder,text:$draft,selection:$selection,axis:.vertical)"))
        #expect(code.contains("mentionPickercomposer}"), "고르기 상자가 쓰기 칸 바로 위가 아니다")
        #expect(code.contains("groups.mentionRosterWanted(groupID)messageStore?.loadBlocks()"))
        #expect(code.contains("groups.send(groupID,text:text,mentions:picked,now:now())),draft.isEmpty{draft=textmentionDraft.restore(picked)"))
        #expect(code.contains("groups.mentionRoomLeft(groupID)"))
        #expect(code.contains("GroupsRules.mentionExcluded(hidden:messageStore?.hiddenBlockedPeerIDs??[],blocked:messageStore?.blockedPeople??[])"))
        #expect(code.contains("show(GroupChatMentionText.tooMany)"), "10명이 찼을 때 안내가 없다")
        #expect(code.contains("selection=TextSelection(insertionPoint:String.Index(utf16Offset:result.cursor,in:result.text))"))
    }

    @Test("고르기 상자: 모서리 18 떠 있는 유리 · 줄 44 · 얼굴 32 · 별명 type15 · 4줄 · 찼으면 안내 한 줄 + 흐리게(누를 수 없음)")
    func picker() throws {
        let code = try M25.code(Self.views)
        #expect(code.contains("privatevarrowHeight:CGFloat=44") && code.contains("staticletvisibleRows=4") && code.contains("staticletcornerRadius:CGFloat=18"))
        // 새 디자인(SCREENS §3 멘션): 얼굴 28 → 32 · 별명 type15 500 · 바탕 떠 있는 작은 유리.
        #expect(code.contains("size:32,scalesWithText:false") && code.contains("Text(candidate.name).font(MobileTheme.type15)"))
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 알약 위에 따로 떠 있는 유리 카드 · iOS 18 은 지금 작은 유리 그대로.
        #expect(code.contains(".liquidGlass(in:RoundedRectangle(cornerRadius:Self.cornerRadius,style:.continuous)){FloatingGlassBackground(shape:RoundedRectangle(cornerRadius:Self.cornerRadius,style:.continuous))}"))
        #expect(code.contains("iffull{Text(GroupChatMentionText.tooMany)"))
        #expect(code.contains(".disabled(!enabled).opacity(enabled?1:0.4)"))
    }

    @Test("말풍선: 본문 · 자리 · 이름 누름 · 금색 테두리 1.5 · 보이스오버 '나를 불렀어요' · 이름마다 동작 · 목록 줄 '@' 와 읽어 주기")
    func bubbleAndRow() throws {
        let views = try M25.code(Self.views)
        #expect(views.contains("mentionBody:mentionBody,mentions:message.mentions,onOpenMention:openMention,callsMe:message.callsMe"))
        #expect(views.contains(".accessibilityValue(Text(message.callsMe?GroupChatMentionText.mentionsMe:\"\"))"))
        #expect(views.contains("ForEach(mentionActions,id:\\.self){mentioninButton(mention.title){onOpenMention(mention.userID,mention.fallbackName)}}"))
        #expect(views.contains("bubbleText(AingStickerText.preview(for:raw),raw:raw,isPending:message.isPending,mentionBody:raw,onLongPress:open)"))
        #expect(views.contains("ifrow.mentionsUnread{Text(verbatim:\"@\")"))
        #expect(views.contains(".accessibilityValue(Text(GroupsRules.chatRowMentionValue(row)??\"\"))"))
        #expect(views.contains("person=PersonProfileKey(userID:userID,fallbackName:name,groupID:groupID,origin:.groupChat)"))
        let conversation = try M25.code(Self.conversation)
        #expect(conversation.contains(".strokeBorder(MobileTheme.gold,lineWidth:Self.callsMeBorder)") && conversation.contains("staticletcallsMeBorder:CGFloat=1.5"))
        #expect(conversation.contains("MessagesBubbleMarkdown.withMentions(drawn,body:mentionBody,mentions:mentions,isMine:isMine,linkColor:colors.link)"))
        #expect(conversation.contains("case.mention(letuserID):onOpenMention?(userID)"))
        #expect(conversation.contains("returnbubble.tapTarget(at:gestureRecognizer.location(in:bubble))!=nil"), "누름 문이 이름 위에서 시작하지 않는다")
        #expect(conversation.contains("mentionBody:mentionBody,mentions:mentions))"), "부른 자리가 다시 그리기 열쇠에 없다")
    }
}
