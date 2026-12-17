import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 이모지 반응 · 대표 #d_3wiDGkXmO7pY〕 그룹 대화방 · 1:1 반응 동작(화면은 새 디자인 0단계 뒤 — 여기는 스토어 · 서버 · 실시간).
/// 정본 안드로이드 판 13 `.claude/chat-asks-1206/android-reactions-done.md` · 계약 `chat-asks-1206/server/REACTIONS-HIDE-contract.md` §2 · §3.
/// 공용 규칙(키 표 · 칩 · 누르기 · 답 → 결과 · 글자)은 `ChatReactionsCoreTests` 가 잰다.
@MainActor
@Suite("1.0.25 — 이모지 반응 동작(그룹 대화방 · 1:1)", .serialized)
struct V1025ChatReactionsTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static func boot(reactions: String?, mode: String = "group") -> AppBootstrap {
        let field = reactions.map { #","chat_reactions":\#($0)"# } ?? ""
        return decode(AppBootstrap.self, """
        {"status":"ok","contract":1,"mode":"\(mode)","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """)
    }

    /// 8 = 다나 글(반응 둘 · 내 하트) · 9 = 민준 글(반응 없음) · 10 = 그룹장이 가린 글(서버가 실어도 칩 없음).
    static let page = """
    {"status":"ok","items":[
     {"message_id":8,"from":{"user_id":"u-dana","display_name":"다나"},"body":"안녕","created_at":"2026-09-17T04:00:00Z",
      "reactions":[{"key":"check","count":1,"mine":false},{"key":"heart","count":2,"mine":true},{"key":"fire","count":4}]},
     {"message_id":9,"from":{"user_id":"u-minjun","display_name":"민준"},"body":"도배","created_at":"2026-09-17T05:00:00Z","reactions":[]},
     {"message_id":10,"from":{"user_id":"u-minjun"},"hidden":true,"hidden_kind":"leader","reactions":[{"key":"sad","count":3}]}]}
    """

    private static func chip(_ kind: ChatReactionKind, _ count: Int, mine: Bool = false) -> ChatReactionChip {
        ChatReactionChip(kind: kind, count: count, mine: mine)
    }

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "chatrx")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    /// 문(반응 켬)을 열고 '주말 스터디' 방 글 8 · 9 · 10 을 받아 둔다.
    private static func openRoom(_ harness: PushHarness, reactions: String? = "true") async throws -> (GroupsSync, GroupsStore) {
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_chat_unread"] = .json(V1020GroupsSyncTests.unread)
            $0["team_chat_page"] = .json(Self.page)
            $0["team_chat_mark_read"] = .json(#"{"status":"ok"}"#)
        }
        sync.apply(Self.boot(reactions: reactions))
        #expect(await baseWaitUntil { groups.cards["g-w"] != nil })
        await groups.loadRoom("g-w", markRead: false)
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 9, 10])
        return (sync, groups)
    }

    private static func message(_ id: Int64, kind: GroupChatMessageState.Kind = .text("글"), pending: Bool = false,
                                failed: Bool = false) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: false, senderName: "다나", kind: kind, sentAt: Date(timeIntervalSince1970: 1_780_000_000),
                              isPending: pending, sendFailed: failed, senderID: "u-dana")
    }

    // MARK: 그룹 대화방

    @Test("달 수 있는 글: 문 열림 · 서버 글 · 글 · 이모티콘 · 사진 — 보내는 중 · 실패 · 가린 글(둘 다) · 그릴 수 없는 사진 · 문 닫힘은 없음")
    func groupCanReact() throws {
        let photo = try #require(MessagePhotoAttachment(path: "11111111-2222-4333-8444-555555555555/22222222-3333-4444-8555-666666666666.jpg",
                                                        width: 400, height: 300))
        #expect(GroupsRules.canReact(Self.message(9), open: true))
        #expect(GroupsRules.canReact(Self.message(9, kind: .text("[아잉:기쁨]")), open: true))
        #expect(GroupsRules.canReact(Self.message(9, kind: .photo(photo, caption: nil)), open: true))
        #expect(!GroupsRules.canReact(Self.message(9), open: false), "문이 닫혔는데 반응 입구가 섰다")
        #expect(!GroupsRules.canReact(Self.message(-3, pending: true), open: true))
        #expect(!GroupsRules.canReact(Self.message(9, pending: true), open: true), "보내는 중인 글에 반응 입구가 섰다")
        #expect(!GroupsRules.canReact(Self.message(9, failed: true), open: true))
        #expect(!GroupsRules.canReact(Self.message(9, kind: .hiddenByLeader), open: true))
        #expect(!GroupsRules.canReact(Self.message(9, kind: .hiddenByOperator), open: true))
        #expect(!GroupsRules.canReact(Self.message(9, kind: .photo(nil, caption: "x")), open: true), "그릴 수 없는 사진 자리표에 반응 입구가 섰다")
    }

    @Test("문: chat_reactions 참이면 그룹 대화방 · 1:1 둘 다 열림 · 거짓 · 칸 없음 · legacy · 로그아웃이면 닫힘 — 칩은 문과 상관없이 실려 온 대로")
    func groupGate() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (sync, groups) = try await Self.openRoom(harness, reactions: nil)
        let messages = harness.model.messages
        #expect(!groups.reactOpen && !messages.reactions.gateOpen)
        let shown = try #require(groups.roomMessages["g-w"])
        #expect(shown[0].reactions == [Self.chip(.heart, 2, mine: true), Self.chip(.check, 1)], "문이 꺼졌다고 실려 온 칩을 버렸다 · 모르는 키를 그렸다")
        #expect(shown[1].reactions.isEmpty && shown[2].reactions.isEmpty, "가린 글에 칩을 그렸다")
        #expect(!(await groups.react("g-w", messageID: 9, kind: .heart)))
        #expect(Self.requests(harness, "team_chat_react").isEmpty, "문이 닫혔는데 반응을 보냈다")

        sync.apply(Self.boot(reactions: "true"))
        #expect(groups.chatReactionsOpen && groups.reactOpen && messages.reactions.gateOpen)
        sync.apply(Self.boot(reactions: "false"))
        #expect(!groups.reactOpen && !messages.reactions.gateOpen)
        sync.apply(Self.boot(reactions: "true", mode: "legacy"))
        #expect(!groups.reactOpen && !messages.reactions.gateOpen, "legacy 서버인데 반응을 켰다")
        sync.apply(Self.boot(reactions: "true"))
        groups.reset()
        messages.reactions.reset()
        #expect(!groups.reactOpen && !messages.reactions.gateOpen)
    }

    @Test("누르기: 곧바로 칠함 → team_chat_react(p_team_id · p_message_id · p_key 영문 · p_on) → 답의 칩 · 같은 키면 p_on false · 다른 키면 바꿈")
    func groupReact() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate {
            $0["team_chat_react"] = .json(#"{"status":"ok","message_id":9,"changed":true,"reactions":[{"key":"laugh","count":2,"mine":true}]}"#)
        }
        #expect(await groups.react("g-w", messageID: 9, kind: .laugh))
        let sent = try #require(Self.requests(harness, "team_chat_react").last)
        #expect(sent.jsonBody["p_team_id"] as? String == "g-w")
        #expect((sent.jsonBody["p_message_id"] as? NSNumber)?.int64Value == 9)
        #expect(sent.jsonBody["p_key"] as? String == "laugh" && sent.jsonBody["p_on"] as? Bool == true)
        #expect(groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.laugh, 2, mine: true)], "답의 칩으로 바꾸지 않았다")
        #expect(groups.reactingMessageIDs.isEmpty && groups.toast == nil)

        // 내 하트를 다시 누름 → 뗌(p_on false).
        harness.rpc.mutate { $0["team_chat_react"] = .json(#"{"status":"ok","changed":true,"reactions":[{"key":"check","count":1}]}"#) }
        #expect(await groups.react("g-w", messageID: 8, kind: .heart))
        #expect(Self.requests(harness, "team_chat_react").last?.jsonBody["p_on"] as? Bool == false, "내 반응을 다시 눌렀는데 p_on 이 참이다")
        #expect(groups.roomMessages["g-w"]?[0].reactions == [Self.chip(.check, 1)])

        // 가린 글 · 없는 글은 보내지도 않는다.
        let before = Self.requests(harness, "team_chat_react").count
        #expect(!(await groups.react("g-w", messageID: 10, kind: .heart)))
        #expect(!(await groups.react("g-w", messageID: 77, kind: .heart)))
        #expect(Self.requests(harness, "team_chat_react").count == before)
    }

    @Test("실패: 되돌리고 한 줄(달기 / 지우기 · 너무 자주 · 찾을 수 없음 · 정지 · 조용한 시간) · 함수 없음 · not_enabled 는 이번 로그인 동안 입구를 닫는다")
    func groupFailures() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        let original = groups.roomMessages["g-w"]?[0].reactions

        harness.rpc.mutate { $0["team_chat_react"] = .networkFailure() }
        #expect(!(await groups.react("g-w", messageID: 8, kind: .wow)))
        #expect(groups.roomMessages["g-w"]?[0].reactions == original, "실패했는데 칠한 칩을 되돌리지 않았다")
        #expect(groups.toast == "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(!(await groups.react("g-w", messageID: 8, kind: .heart)))
        #expect(groups.toast == "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요")

        for (json, text) in [(#"{"status":"flood","retry_after_seconds":20}"#, "반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요"),
                             (#"{"status":"suspended"}"#, MessageNoticeText.suspended),
                             (#"{"status":"blackout"}"#, MessageNoticeText.blackout)] {
            harness.rpc.mutate { $0["team_chat_react"] = .json(json) }
            #expect(!(await groups.react("g-w", messageID: 9, kind: .sad)))
            #expect(groups.toast == text, "\(json)")
            #expect(groups.roomMessages["g-w"]?[1].reactions == [])
        }

        // not_found — 그 글을 서버 값으로 다시 받는다(돌려주지 않으면 빠진다).
        harness.rpc.mutate {
            $0["team_chat_react"] = .json(#"{"status":"not_found"}"#)
            $0["team_chat_items"] = .json(#"{"status":"ok","items":[]}"#)
        }
        #expect(!(await groups.react("g-w", messageID: 9, kind: .sad)))
        #expect(groups.toast == "찾을 수 없는 글이에요")
        #expect((Self.requests(harness, "team_chat_items").last?.jsonBody["p_ids"] as? [NSNumber])?.map(\.int64Value) == [9])
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 10], "없어진 글을 남겼다")

        // not_member — 실패 한 줄 + 내 그룹 목록 다시 읽기.
        let mineBefore = Self.requests(harness, "team_mine").count
        harness.rpc.mutate { $0["team_chat_react"] = .json(#"{"status":"not_member"}"#) }
        #expect(!(await groups.react("g-w", messageID: 8, kind: .wow)))
        #expect(groups.toast == "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(await baseWaitUntil { Self.requests(harness, "team_mine").count > mineBefore }, "그룹을 벗어났는데 목록을 다시 읽지 않았다")

        harness.rpc.mutate { $0["team_chat_react"] = .json(#"{"status":"not_enabled"}"#) }
        #expect(!(await groups.react("g-w", messageID: 8, kind: .wow)))
        #expect(groups.toast == "지금은 반응을 달 수 없어요" && groups.chatReactionsClosed && !groups.reactOpen)
        #expect(!groups.canReact(try #require(groups.roomMessages["g-w"]?.first)), "서버가 꺼졌다는데 입구가 남았다")

        groups.reset()
        let (_, again) = try await Self.openRoom(harness)
        #expect(again.reactOpen, "기준선: 다음 로그인 부트가 다시 연다")
        harness.rpc.mutate { $0["team_chat_react"] = nil }   // 함수 없음 404
        #expect(!(await again.react("g-w", messageID: 9, kind: .heart)))
        #expect(again.chatReactionsClosed && again.toast == "지금은 반응을 달 수 없어요")
        #expect(again.roomMessages["g-w"]?[1].reactions == [])
    }

    @Test("한 글에 왕복 하나: 날아가는 동안 또 누르면 안 보냄 · 그 사이 온 다시 읽기(items · 첫 쪽)가 칠한 칩을 덮지 않음 · 답이 오면 답의 칩")
    func groupInFlight() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        let gate = BaseGate()
        let sentReacts = Counter()
        let original = try #require(groups.writeCall)
        groups.writeCall = { write in
            if case .chatReact = write {
                sentReacts.value += 1
                await gate.wait()
            }
            return await original(write)
        }
        harness.rpc.mutate {
            $0["team_chat_react"] = .json(#"{"status":"ok","changed":true,"reactions":[{"key":"wow","count":5,"mine":true}]}"#)
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":9,"from":{"user_id":"u-minjun"},"body":"도배 고침","reactions":[{"key":"wow","count":4}]}]}
            """)
        }
        let flying = Task { await groups.react("g-w", messageID: 9, kind: .wow) }
        #expect(await baseWaitUntil { groups.reactingMessageIDs.contains(9) })
        #expect(groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.wow, 1, mine: true)], "누르는 즉시 칠하지 않았다")
        let second = Task { await groups.react("g-w", messageID: 9, kind: .heart) }
        await baseYield(turns: 30)
        #expect(sentReacts.value == 1, "날아가는 글에 또 보냈다")

        await groups.reloadItems("g-w", ids: [9])
        #expect(groups.roomMessages["g-w"]?[1].kind == .text("도배 고침"), "기준선: 다른 칸은 다시 읽은 값")
        #expect(groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.wow, 1, mine: true)], "늦게 온 다시 읽기가 칠한 칩을 덮었다")
        await groups.loadRoom("g-w", markRead: false)
        #expect(groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.wow, 1, mine: true)], "첫 쪽 다시 읽기가 칠한 칩을 덮었다")

        gate.open()
        #expect(await flying.value)
        #expect(!(await second.value))
        #expect(groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.wow, 5, mine: true)])
        #expect(Self.requests(harness, "team_chat_react").count == 1)
        await groups.loadRoom("g-w", markRead: false)
        #expect(groups.roomMessages["g-w"]?[1].reactions == [], "기준선: 왕복이 끝나면 다시 읽은 값")
    }

    @Test("누른 사람: 칩을 길게 누를 때만 team_chat_reaction_people · 누른 칩 묶음이 맨 위 · 모르는 키 버림 · 외 N명 · 실패면 nil · 문 닫힘이면 안 부름")
    func groupPeople() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (_, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate {
            $0["team_chat_reaction_people"] = .json("""
            {"status":"ok","message_id":8,"items":[
             {"key":"heart","count":2,"people":[{"user_id":"u-dana","display_name":"다나"},{"user_id":"\(V1020GroupsSyncTests.me)","display_name":"나"}]},
             {"key":"fire","count":1,"people":[{"user_id":"u-x"}]},
             {"key":"check","count":130,"people":[{"user_id":"u-minjun","display_name":"민준"}]}]}
            """)
        }
        let people = try #require(await groups.reactionPeople("g-w", messageID: 8, focus: .check))
        #expect(people.map(\.kind) == [.check, .heart])
        #expect(people[0].hiddenCount == 129 && ChatReactionText.others(people[0].hiddenCount) == "외 129명")
        let asked = try #require(Self.requests(harness, "team_chat_reaction_people").last)
        #expect(asked.jsonBody["p_team_id"] as? String == "g-w" && (asked.jsonBody["p_message_id"] as? NSNumber)?.int64Value == 8)

        harness.rpc.mutate { $0["team_chat_reaction_people"] = .json(#"{"status":"not_member"}"#) }
        #expect(await groups.reactionPeople("g-w", messageID: 8, focus: nil) == nil)
        harness.rpc.mutate { $0["team_chat_reaction_people"] = .networkFailure() }
        #expect(await groups.reactionPeople("g-w", messageID: 8, focus: nil) == nil)

        groups.chatReactionsOpen = false
        let count = Self.requests(harness, "team_chat_reaction_people").count
        #expect(await groups.reactionPeople("g-w", messageID: 8, focus: nil) == nil)
        #expect(Self.requests(harness, "team_chat_reaction_people").count == count, "문이 닫혔는데 누른 사람을 물었다")
    }

    @Test("실시간 team_chat_update: 보고 있는 방의 받아 둔 글을 다시 읽어 다른 사람이 단 반응이 칩으로 선다(A46 길 그대로)")
    func groupRealtime() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let (sync, groups) = try await Self.openRoom(harness)
        harness.rpc.mutate {
            $0["team_chat_items"] = .json("""
            {"status":"ok","items":[{"message_id":10,"from":{"user_id":"u-minjun"},"hidden":true,"hidden_kind":"leader"},
             {"message_id":9,"from":{"user_id":"u-minjun"},"body":"도배","reactions":[{"key":"thumbs_up","count":3}]},
             {"message_id":8,"from":{"user_id":"u-dana"},"body":"안녕","reactions":[]}]}
            """)
        }
        sync.chatUpdateDelay = .milliseconds(1)
        let token = UUID()
        harness.model.router.groupChatDidAppear("g-w", token: token)
        sync.handle(.teamChatUpdate)
        #expect(await baseWaitUntil { groups.roomMessages["g-w"]?[1].reactions == [Self.chip(.thumbsUp, 3)] }, "다른 기기의 반응이 칩으로 서지 않았다")
        #expect(groups.roomMessages["g-w"]?[0].reactions == [], "지운 반응이 남았다")
        harness.model.router.groupChatDidDisappear(token: token)
    }

    /// 메인 액터에서만 만지는 셈(쓰기 감싸개가 센다).
    @MainActor
    final class Counter { var value = 0 }

    // MARK: 1:1 — 스토어(가짜 서버)

    @MainActor
    final class Fake {
        var reads: [MessageReactionStore.ReadResult] = []
        var writes: [ChatReactionOutcome] = []
        var readGate: BaseGate?
        var writeGate: BaseGate?
        let noticeGate = BaseGate()
        var open: (peerID: String, ids: [String])? = ("Peer-A", ["m1", "m2"])
        private(set) var asked: [(String, [String])] = []
        private(set) var written: [(String, ChatReactionKind, Bool)] = []
        let store = MessageReactionStore()

        init() {
            store.read = { [unowned self] peer, ids in
                self.asked.append((peer, ids))
                if let gate = self.readGate { await gate.wait() }
                return self.reads.isEmpty ? .failed : self.reads.removeFirst()
            }
            store.write = { [unowned self] id, kind, on in
                self.written.append((id, kind, on))
                if let gate = self.writeGate { await gate.wait() }
                return self.writes.isEmpty ? .failed : self.writes.removeFirst()
            }
            store.openConversation = { [unowned self] in self.open }
            let gate = noticeGate
            store.sleep = { _ in await gate.wait() }
        }
    }

    @Test("1:1 읽기: 문이 닫혀 있으면 묻지도 않음 · 최근 100개(화면 차례 끝) · 돌려준 칩 · 물었는데 안 온 말은 칩을 지움 · 대소문자 무시 · 실패면 그대로")
    func directRead() async {
        let f = Fake()
        let s = f.store
        await s.refreshRecent()
        #expect(f.asked.isEmpty, "문이 닫혔는데 message_reactions 를 물었다")

        s.gateOpen = true
        f.open = ("Peer-A", (1...130).map { "m\($0)" })
        f.reads = [.ok(["m130": [Self.chip(.heart, 1, mine: true)], "m129": []])]
        await s.refreshRecent()
        #expect(f.asked.count == 1 && f.asked[0].0 == "Peer-A")
        #expect(f.asked[0].1 == (31...130).map { "m\($0)" }, "최근 100개(화면 차례 끝)가 아니다")
        #expect(s.chips(for: "M130") == [Self.chip(.heart, 1, mine: true)])

        f.open = ("Peer-A", ["m130"])
        f.reads = [.ok(["m130": []])]
        await s.refreshRecent()
        #expect(s.chips(for: "m130").isEmpty && s.chips.isEmpty, "지운 반응의 칩이 남았다")

        f.reads = [.ok(["m130": [Self.chip(.sad, 2)]]), .failed]
        await s.refreshRecent()
        await s.refreshRecent()
        #expect(s.chips(for: "m130") == [Self.chip(.sad, 2)], "읽기 실패로 칩을 지웠다")

        f.reads = [.closed]
        await s.refreshRecent()
        #expect(s.closed && !s.isOpen)
        let count = f.asked.count
        await s.refreshRecent()
        #expect(f.asked.count == count, "함수 없음 뒤에도 계속 물었다")
    }

    @Test("1:1 읽기 한 번에 하나: 날아가는 동안 또 부르면 끝난 뒤 한 번 더(그때의 최근 id) · 지난 쪽은 100개씩 나눠 묻는다")
    func directReadCoalesces() async {
        let f = Fake()
        let s = f.store
        s.gateOpen = true
        let gate = BaseGate()
        f.readGate = gate
        f.reads = [.ok([:]), .ok(["m3": [Self.chip(.wow, 1)]])]
        let first = Task { await s.refreshRecent() }
        _ = await baseWaitUntil { gate.arrivals == 1 }
        f.open = ("Peer-A", ["m1", "m2", "m3"])
        await s.refreshRecent()
        await s.refreshRecent()
        #expect(f.asked.count == 1, "날아가는 동안 겹쳐 물었다")
        gate.open()
        await first.value
        #expect(f.asked.count == 2, "끝난 뒤 한 번 더 묻지 않았다(여러 번 불러도 한 번)")
        #expect(f.asked.last?.1 == ["m1", "m2", "m3"])
        #expect(s.chips(for: "m3") == [Self.chip(.wow, 1)])

        let g = Fake()
        g.store.gateOpen = true
        g.reads = [.ok([:]), .ok([:]), .ok([:])]
        await g.store.refreshPage(peerID: "Peer-A", ids: (1...250).map { "p\($0)" })
        #expect(g.asked.map(\.1.count) == [100, 100, 50], "지난 쪽을 100개씩 나눠 묻지 않았다")
    }

    @Test("1:1 누르기: 곧바로 칠함 → 답의 칩 · 내 반응 다시 누르면 on false · 실패면 되돌리고 한 줄 · 닫힘이면 입구를 닫음 · 날아가는 말은 늦게 온 읽기가 덮지 않음")
    func directReact() async {
        let f = Fake()
        let s = f.store
        s.gateOpen = true
        #expect(!(await Fake().store.react(messageID: "m1", kind: .heart)), "문이 닫혔는데 보냈다")

        f.writes = [.applied([Self.chip(.heart, 2, mine: true)])]
        #expect(await s.react(messageID: "M1", kind: .heart))
        #expect(f.written.last! == ("M1", .heart, true))
        #expect(s.chips(for: "m1") == [Self.chip(.heart, 2, mine: true)])

        f.writes = [.failed]
        #expect(!(await s.react(messageID: "m1", kind: .heart)))
        #expect(f.written.last!.2 == false, "내 반응을 다시 눌렀는데 on 이 참이다")
        #expect(s.chips(for: "m1") == [Self.chip(.heart, 2, mine: true)], "실패했는데 되돌리지 않았다")
        #expect(s.notice?.text == "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요")

        // 날아가는 동안: 즉시 칠함 · 또 누르면 안 보냄 · 그 사이 끝난 읽기가 덮지 않음.
        let gate = BaseGate()
        f.writeGate = gate
        f.writes = [.applied([Self.chip(.laugh, 1, mine: true)])]
        let flying = Task { await s.react(messageID: "m2", kind: .laugh) }
        _ = await baseWaitUntil { s.isBusy("m2") }
        #expect(s.chips(for: "m2") == [Self.chip(.laugh, 1, mine: true)])
        let second = Task { await s.react(messageID: "m2", kind: .sad) }
        await baseYield(turns: 30)
        #expect(f.written.count == 3, "날아가는 말에 또 보냈다")
        f.reads = [.ok(["m1": [Self.chip(.check, 1)], "m2": []])]
        await s.refreshRecent()
        #expect(s.chips(for: "m2") == [Self.chip(.laugh, 1, mine: true)], "늦게 온 읽기가 날아가는 말의 칩을 지웠다")
        #expect(s.chips(for: "m1") == [Self.chip(.check, 1)], "기준선: 다른 말은 읽은 값")
        gate.open()
        #expect(await flying.value)
        #expect(!(await second.value))
        f.writeGate = nil

        // 읽기가 날아가는 사이 누르기가 끝났다 — 늦게 온(누르기 전 서버 값) 읽기가 덮지 않는다.
        let readGate = BaseGate()
        f.readGate = readGate
        f.reads = [.ok(["m1": [Self.chip(.check, 1)], "m2": []])]
        let slowRead = Task { await s.refreshRecent() }
        _ = await baseWaitUntil { readGate.arrivals == 1 }
        f.writes = [.applied([Self.chip(.laugh, 1, mine: true), Self.chip(.sad, 1)])]
        #expect(await s.react(messageID: "m2", kind: .sad))
        readGate.open()
        await slowRead.value
        #expect(s.chips(for: "m2") == [Self.chip(.laugh, 1, mine: true), Self.chip(.sad, 1)], "누르기 전에 떠난 읽기가 누른 뒤 칩을 지웠다")
        f.readGate = nil

        f.writes = [.closed]
        #expect(!(await s.react(messageID: "m1", kind: .wow)))
        #expect(s.closed && !s.isOpen && s.notice?.text == "지금은 반응을 달 수 없어요")
        #expect(s.chips(for: "m1") == [Self.chip(.check, 1)])
    }

    @Test("1:1 비우기: 대화를 다 닫으면 칩을 비우고 날아가던 답은 버림 · 로그아웃이면 문까지 닫음")
    func directClear() async {
        let f = Fake()
        let s = f.store
        s.gateOpen = true
        let gate = BaseGate()
        f.readGate = gate
        f.reads = [.ok(["m1": [Self.chip(.heart, 1)]])]
        let late = Task { await s.refreshRecent() }
        _ = await baseWaitUntil { gate.arrivals == 1 }
        s.clear()
        gate.open()
        await late.value
        #expect(s.chips.isEmpty, "닫은 대화의 늦은 답이 칩을 세웠다")
        #expect(s.isOpen)
        s.reset()
        #expect(!s.isOpen && !s.gateOpen && !s.closed)
    }

    // MARK: 1:1 — 메시지 스토어 거쳐(스텁 서버)

    @Test("1:1 스토어 거쳐: 문이 꺼지면 요청 0 · 켜면 대화가 설 때 message_reactions(p_peer · p_ids) · message_react 본문 · 달 수 있는 사이만 · 다 닫으면 비움")
    func directThroughStore() async throws {
        let peer = "peer-dana"
        let h = await MessagesHarness.make { server in
            server.setRows([
                .init(id: "M-1", peer: peer, name: "다나", body: "안녕", epoch: MessagesHarness.base, mine: false, unread: false),
                .init(id: "m-2", peer: peer, name: "다나", body: "응", epoch: MessagesHarness.base + 60, mine: true, readByPeer: true),
            ])
            server.override("message_reactions") { _ in
                .json(#"{"status":"ok","items":[{"message_id":"m-1","reactions":[{"key":"heart","count":1,"mine":false}]}]}"#)
            }
            server.override("message_react") { _ in
                .json(#"{"status":"ok","message_id":"m-2","changed":true,"reactions":[{"key":"check","count":1,"mine":true}]}"#)
            }
        }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        let token = UUID()
        store.conversationDidAppear(peerID: peer, token: token)
        await h.settle()
        await baseYield(turns: 30)
        #expect(h.count("message_reactions") == 0, "문이 꺼졌는데 message_reactions 를 물었다")
        #expect(!store.canReact(peerID: peer, messageID: "M-1"))

        store.reactions.gateOpen = true
        store.conversationDidAppear(peerID: peer, token: UUID())
        await h.settle()
        #expect(await baseWaitUntil { h.count("message_reactions") >= 1 }, "대화가 섰는데 반응을 묻지 않았다")
        let body = try #require(h.bodies("message_reactions").last)
        #expect(body.contains("\"p_peer\":\"\(peer)\"") && body.contains("\"p_ids\":[\"M-1\",\"m-2\"]"), "\(body)")
        #expect(await baseWaitUntil { store.reactions.chips(for: "M-1") == [Self.chip(.heart, 1)] })
        #expect(store.reactions.chips(for: "m-2").isEmpty)

        #expect(store.canReact(peerID: peer, messageID: "m-2"))
        #expect(!store.canReact(peerID: peer, messageID: "m-9"), "화면에 없는 말에 반응 입구가 섰다")
        #expect(await store.reactions.react(messageID: "m-2", kind: .check))
        let react = try #require(h.bodies("message_react").last)
        #expect(react.contains("\"p_message_id\":\"m-2\"") && react.contains("\"p_key\":\"check\"") && react.contains("\"p_on\":true"), "\(react)")
        #expect(store.reactions.chips(for: "m-2") == [Self.chip(.check, 1, mine: true)])

        store.conversationDidDisappear(token: token)
        #expect(!store.reactions.chips.isEmpty, "기준선: 아직 대화 하나가 떠 있다")
        h.expectNoForbiddenCalls()
    }

    @Test("1:1 지난 쪽 · 닫기 · 계정 바꾸기: 다 닫으면 칩을 비우고 · 로그아웃(계정 바꾸기)이면 문까지 닫힌다")
    func directCloseAndSwitch() async throws {
        let peer = "peer-dana"
        let h = await MessagesHarness.make { server in
            server.setRows([.init(id: "m-1", peer: peer, name: "다나", body: "안녕", epoch: MessagesHarness.base, mine: false, unread: false)])
            server.override("message_reactions") { _ in
                .json(#"{"status":"ok","items":[{"message_id":"m-1","reactions":[{"key":"wow","count":2,"mine":true}]}]}"#)
            }
        }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.reactions.gateOpen = true
        let token = UUID()
        store.conversationDidAppear(peerID: peer, token: token)
        await h.settle()
        #expect(await baseWaitUntil { !store.reactions.chips(for: "m-1").isEmpty })
        store.conversationDidDisappear(token: token)
        #expect(store.reactions.chips.isEmpty, "대화를 다 닫았는데 칩이 남았다")

        await h.switchAccount()
        #expect(!store.reactions.gateOpen && store.reactions.chips.isEmpty, "계정을 바꿨는데 반응 문이 열려 있다")
    }

    @Test("1:1 스토어 거쳐 닫힘: 읽기만 · 탈퇴한 상대는 입구 없음(칩은 그림) · message_reactions 가 not_enabled · 함수 없음이면 이번 로그인 동안 닫힘")
    func directReadOnlyAndClosed() async throws {
        let base = MessagesHarness.base
        func row(_ id: String, _ peer: String, _ epoch: Int, extra: String) -> String {
            #"{"id":"\#(id)","from_user":"\#(peer)","to_user":"user-me","body":"안녕","created_at":null,"is_mine":false,"peer_user_id":"\#(peer)","peer_display_name":"상대","peer_avatar_url":null,"created_epoch":\#(epoch),"read_by_peer":null,"unread":false\#(extra)}"#
        }
        let rows = [row("m-ro", "peer-ro", base - 200, extra: #","can_send":false"#),
                    row("m-ok", "peer-ok", base - 100, extra: #","can_send":true"#)]
        let h = await MessagesHarness.make { server in
            server.override("message_history_with_reads") { _ in .json("[" + rows.joined(separator: ",") + "]") }
            server.override("message_reactions") { _ in .json(#"{"status":"not_enabled"}"#) }
        }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.reactions.gateOpen = true
        await store.refreshNow()
        #expect(store.canReact(peerID: "peer-ok", messageID: "m-ok"), "기준선: 보낼 수 있는 사이는 입구가 선다")
        #expect(!store.canReact(peerID: "peer-ro", messageID: "m-ro"), "읽기만인 사이에 반응 입구가 섰다")

        store.conversationDidAppear(peerID: "peer-ok", token: UUID())
        await h.settle()
        #expect(await baseWaitUntil { store.reactions.closed }, "not_enabled 인데 닫지 않았다")
        #expect(!store.canReact(peerID: "peer-ok", messageID: "m-ok"))
        let asked = h.count("message_reactions")
        await store.reactions.refreshRecent()
        #expect(h.count("message_reactions") == asked, "닫힌 뒤에도 물었다")

        await h.switchAccount()
        store.reactions.gateOpen = true
        h.server.override("message_reactions") { _ in .missingFunction("message_reactions") }
        h.server.setRows([.init(id: "m-9", peer: "peer-ok", name: "상대", body: "x", epoch: base, mine: false, unread: false)])
        store.conversationDidAppear(peerID: "peer-ok", token: UUID())
        await h.settle()
        #expect(await baseWaitUntil { store.reactions.closed }, "함수 없음인데 닫지 않았다")
    }

    // MARK: 실시간 · 자리

    @Test("러너: message_reaction 은 메시지 조회(drain)로 떨어지지 않고 반응 핸들러로 · 다른 브로드캐스트는 예전처럼 drain(기준선)")
    func runnerReroutesReaction() async throws {
        let h = await BaseRealtimeRunnerTests().makeHarness()
        defer { h.tearDown() }
        var activity = 0
        var reactions = 0
        let first = h.runner.onMessageActivity { activity += 1 }
        let second = h.runner.onMessageReaction { reactions += 1 }
        defer { first.cancel(); second.cancel() }
        let access = try #require(h.session.session?.accessToken)
        h.runner.apply(.signedIn(accessToken: access))
        h.runner.apply(.transport(.joined))
        #expect(h.runner.state.isSubscribed)
        h.runner.flushCoalescedSignals()
        let base = activity
        let logged = h.runner.effectLog.count

        h.runner.apply(.transport(.broadcast(event: RealtimeLinkConstants.messageReactionBroadcastEvent)))
        h.runner.flushCoalescedSignals()
        #expect(activity == base, "반응 신호가 메시지 조회를 깨웠다")
        #expect(reactions == 1, "반응 신호가 반응 핸들러로 가지 않았다")
        #expect(!h.runner.effectLog.dropFirst(logged).contains(.drain))

        h.runner.apply(.transport(.broadcast(event: "ring")))
        h.runner.flushCoalescedSignals()
        #expect(activity == base + 1 && reactions == 1, "기준선: 다른 신호는 drain 이다")
        #expect(MobileRealtimeRunner.isMessageReaction(.transport(.broadcast(event: "message_reaction"))))
        #expect(!MobileRealtimeRunner.isMessageReaction(.transport(.broadcast(event: "message_read"))))
    }

    @Test("자리: 이력이 올 때마다 · 지난 쪽마다 · 실시간 신호에 반응을 읽고 · 다 닫으면 · 계정 바꾸면 비운다 · 그룹 동기화가 두 문을 연다")
    func wiring() throws {
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("refreshRecentThreadsIfDue(headLostPeer:MessagesRecentThreadRules.headLostPeer(previous:previousHead,next:sorted))refreshOpenReactions()"))
        #expect(store.contains("registrations.append(context.onMessageReaction{[weakself]inself?.refreshOpenReactions()})"))
        #expect(store.contains("mutes.reset()reactions.reset()"))
        #expect(store.contains("clearPhotoConversation()reactions.clear()}"))
        let older = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStoreOlder.swift").filter { !$0.isWhitespace }
        #expect(older.contains("refreshReactions(peerID:peer,page:page.entries)"))
        let sync = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsSync.swift").filter { !$0.isWhitespace }
        #expect(sync.contains("groups.chatReactionsOpen=groups.teamChatOpen&&gates.chatReactions"))
        #expect(sync.contains("context.links.messages?.reactions.gateOpen=gates.chatReactions"))
        let runner = try IntegrationContractTests.code("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift").filter { !$0.isWhitespace }
        #expect(runner.contains("ifreaction{forhandlerinreactionHandlers.values{handler()}}"))
    }
}
