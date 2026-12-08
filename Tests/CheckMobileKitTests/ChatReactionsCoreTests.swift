@testable import CheckCore
import Foundation
import Testing

// 대화 이모지 반응 — CheckCore 공용 시험(아이폰 1.0.25 가 만들고 맥 0.4.6 이 같은 커밋을 cherry-pick 한다 — `.claude/mac-044/reactions-core-split-1208.md`).
// 계약 `.claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md` · 글자 정본 안드로이드 판 13 `android-reactions-done.md`.
// 재는 것: 키 표(차례 · 그림 · 이름) · 칩 판정 · 누르기 규칙 · 답 → 결과 · 글자 · 선(너그럽게 읽기) · 스위치 · RPC 넷(이름 · 본문 · 함수 없음 nil).

private enum CRFx {
    static let team = "11111111-2222-4333-8444-555555555555"
    static let peer = "22222222-3333-4444-8555-666666666666"

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try decoder().decode(T.self, from: Data(json.utf8))
    }

    static func chip(_ kind: ChatReactionKind, _ count: Int, mine: Bool = false) -> ChatReactionChip {
        ChatReactionChip(kind: kind, count: count, mine: mine)
    }

    static func host(_ label: String) -> String { "chat-rx-\(label)-\(UUID().uuidString.prefix(8))".lowercased() }
}

@Suite("대화 이모지 반응 — 공용 규칙 · 선")
struct ChatReactionsCoreTests {
    // MARK: 키 표

    @Test("키 표: 여섯 키 차례 · 서버 영문 키 · 그림(하트는 U+2764 U+FE0F 두 글자) · 읽어 주기 이름")
    func keyTable() {
        #expect(ChatReactionKind.allCases.map(\.rawValue) == ["thumbs_up", "heart", "laugh", "wow", "sad", "check"])
        #expect(ChatReactionKind.allCases.map(\.emoji) == ["👍", "\u{2764}\u{FE0F}", "😂", "😮", "😢", "✅"])
        #expect(Array(ChatReactionKind.heart.emoji.unicodeScalars).map(\.value) == [0x2764, 0xFE0F], "하트에서 FE0F 가 빠졌다 — 검은 글자 하트")
        #expect(ChatReactionKind.allCases.map(\.name) == ["좋아요", "하트", "웃음", "놀람", "슬픔", "확인"])
        #expect(ChatReactionKind.allCases.map(\.order) == [0, 1, 2, 3, 4, 5])
    }

    // MARK: 칩 판정

    @Test("칩: 모르는 키 · 수 0 이하 · 수 없음 버림 · 같은 키가 둘이면 앞의 것 · 표 차례로 · mine 은 참일 때만")
    func chips() {
        let rows = [
            ChatReactionRow(key: "check", count: 1, mine: nil),
            ChatReactionRow(key: "fire", count: 9, mine: true),
            ChatReactionRow(key: "heart", count: 3, mine: true),
            ChatReactionRow(key: "heart", count: 7, mine: false),
            ChatReactionRow(key: "laugh", count: 0, mine: false),
            ChatReactionRow(key: "sad", count: -2, mine: false),
            ChatReactionRow(key: "wow", count: nil, mine: false),
            ChatReactionRow(key: nil, count: 4, mine: false),
            ChatReactionRow(key: "thumbs_up", count: 2, mine: false),
        ]
        #expect(ChatReactionRules.chips(rows) == [CRFx.chip(.thumbsUp, 2), CRFx.chip(.heart, 3, mine: true), CRFx.chip(.check, 1)])
        #expect(ChatReactionRules.mine(ChatReactionRules.chips(rows)) == .heart)
        #expect(ChatReactionRules.chips([]).isEmpty)
    }

    // MARK: 누르기

    @Test("누르기: 내 반응 없음 → 그 키로 on(없던 칩은 표 차례 자리) · 같은 키 → off(0 이면 칩 없앰) · 다른 키 → on(앞 키 1 빼고 새 키 1 더함)")
    func tap() {
        let none = [CRFx.chip(.heart, 2), CRFx.chip(.check, 1)]
        let add = ChatReactionRules.tap(none, .laugh)
        #expect(add.on && add.kind == .laugh)
        #expect(add.chips == [CRFx.chip(.heart, 2), CRFx.chip(.laugh, 1, mine: true), CRFx.chip(.check, 1)], "새 칩이 표 차례 자리에 안 섰다")

        let join = ChatReactionRules.tap(none, .heart)
        #expect(join.on && join.chips == [CRFx.chip(.heart, 3, mine: true), CRFx.chip(.check, 1)])

        let mineHeart = [CRFx.chip(.heart, 2, mine: true), CRFx.chip(.check, 1)]
        let off = ChatReactionRules.tap(mineHeart, .heart)
        #expect(!off.on && off.kind == .heart)
        #expect(off.chips == [CRFx.chip(.heart, 1), CRFx.chip(.check, 1)])

        let onlyMine = [CRFx.chip(.wow, 1, mine: true)]
        #expect(ChatReactionRules.tap(onlyMine, .wow).chips.isEmpty, "내 반응 하나뿐인 칩을 떼었는데 0 칩이 남았다")

        let swap = ChatReactionRules.tap(mineHeart, .check)
        #expect(swap.on)
        #expect(swap.chips == [CRFx.chip(.heart, 1), CRFx.chip(.check, 2, mine: true)])
        let swapAlone = ChatReactionRules.tap(onlyMine, .thumbsUp)
        #expect(swapAlone.chips == [CRFx.chip(.thumbsUp, 1, mine: true)], "앞 키(1명)를 지우지 않고 바꿨다")
    }

    // MARK: 답 → 결과

    @Test("답 → 결과: ok 면 답 칩 · not_enabled · 함수 없음(nil) 은 닫힘 · not_found · flood(초) · not_member · suspended · blackout · 그 밖은 실패")
    func outcome() throws {
        let ok = try CRFx.decode(ChatReactResponse.self,
                                 #"{"status":"ok","message_id":12,"changed":true,"reactions":[{"key":"sad","count":1,"mine":true},{"key":"nope","count":3}]}"#)
        #expect(ChatReactionRules.outcome(ok) == .applied([CRFx.chip(.sad, 1, mine: true)]))
        #expect(ChatReactionRules.outcome(try CRFx.decode(ChatReactResponse.self, #"{"status":"ok","changed":false}"#)) == .applied([]))
        #expect(ChatReactionRules.outcome(nil) == .closed, "함수 없는 서버를 실패로 읽었다 — 입구가 남는다")
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .notEnabled)) == .closed)
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .notFound)) == .notFound)
        let flood = try CRFx.decode(ChatReactResponse.self, #"{"status":"flood","retry_after_seconds":42}"#)
        #expect(ChatReactionRules.outcome(flood) == .flood(retryAfterSeconds: 42))
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .notMember)) == .notMember)
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .suspended)) == .suspended)
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .blackout)) == .blackout)
        let invalidKey = try CRFx.decode(ChatReactResponse.self, #"{"status":"invalid_key","keys":["thumbs_up","heart"]}"#)
        #expect(invalidKey.keys == ["thumbs_up", "heart"])
        #expect(ChatReactionRules.outcome(invalidKey) == .failed)
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: .unauthorized)) == .failed)
        #expect(ChatReactionRules.outcome(ChatReactResponse(status: nil)) == .failed)
    }

    // MARK: 글자

    @Test("글자: 세 기기 같은 글(안드로이드 판 13) · 칩 · 고르개 · 묶음 머리 · 외 N명 · 실패 한 줄(달기 / 지우기)")
    func texts() {
        #expect(ChatReactionText.react == "반응 달기")
        #expect(ChatReactionText.remove == "반응 지우기")
        #expect(ChatReactionText.showPeople == "누른 사람 보기")
        #expect(ChatReactionText.pickerTitle == "반응 고르기")
        #expect(ChatReactionText.peopleTitle == "반응한 사람")
        #expect(ChatReactionText.loading == "불러오는 중")
        #expect(ChatReactionText.peopleFailed == "누른 사람을 불러오지 못했어요")
        #expect(ChatReactionText.retry == "다시 불러오기")
        #expect(ChatReactionText.chipLabel(CRFx.chip(.heart, 3)) == "하트 3명")
        #expect(ChatReactionText.chipLabel(CRFx.chip(.heart, 3, mine: true)) == "하트 3명, 나도 누름")
        #expect(ChatReactionText.pickerLabel(.heart, mine: false) == "하트")
        #expect(ChatReactionText.pickerLabel(.heart, mine: true) == "하트, 내 반응")
        #expect(ChatReactionText.peopleHeader(.heart, count: 3) == "\u{2764}\u{FE0F} 하트 3명")
        #expect(ChatReactionText.others(4) == "외 4명")
        #expect(ChatReactionText.chipAction(CRFx.chip(.laugh, 1, mine: true)) == "반응 지우기")
        #expect(ChatReactionText.chipAction(CRFx.chip(.laugh, 1)) == "반응 달기")
        #expect(ChatReactionText.failure(.closed, on: true) == "지금은 반응을 달 수 없어요")
        #expect(ChatReactionText.failure(.notFound, on: true) == "찾을 수 없는 글이에요")
        #expect(ChatReactionText.failure(.flood(retryAfterSeconds: 3), on: false) == "반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요")
        #expect(ChatReactionText.failure(.failed, on: true) == "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(ChatReactionText.failure(.failed, on: false) == "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(ChatReactionText.failure(.applied([]), on: true) == nil)
        #expect(ChatReactionText.failure(.suspended, on: true) == nil, "정지는 화면의 지금 정지 글을 쓴다")
    }

    // MARK: 선

    @Test("그룹 글: reactions 칸(늘 배열 · 모양 틀린 줄 건너뜀 · 배열 아님 = 빈 목록) · 가린 글은 칩 없음 · 옛 서버(칸 없음)는 nil")
    func groupMessageDecode() throws {
        let page = try CRFx.decode([GroupChatMessage].self, #"""
        [{"message_id":3,"body":"안녕","reactions":[{"key":"heart","count":2,"mine":true},"이상한 줄",{"key":"wow","count":"많이"},{"key":"check","count":1}]},
         {"message_id":2,"body":"가린 글","hidden":true,"hidden_kind":"leader","reactions":[{"key":"heart","count":5}]},
         {"message_id":1,"body":"옛 서버"},
         {"message_id":0,"body":"모양 틀림","reactions":{"heart":1}}]
        """#)
        #expect(page.count == 4, "칸 하나 때문에 쪽 전체를 버렸다")
        #expect(page[0].reactionChips == [CRFx.chip(.heart, 2, mine: true), CRFx.chip(.check, 1)])
        #expect(page[1].reactionChips.isEmpty, "가린 글에 칩을 그렸다")
        #expect(page[2].reactions == nil && page[2].reactionChips.isEmpty)
        #expect(page[3].reactions?.items == [] && page[3].reactionChips.isEmpty)
    }

    @Test("누른 사람: 아는 키만 · 표 차례 · 누른 칩 묶음이 맨 위 · 카드 모양이 틀린 사람만 빠짐 · 이름이 덜 오면 외 N명")
    func people() throws {
        let response = try CRFx.decode(GroupChatReactionPeopleResponse.self, #"""
        {"status":"ok","message_id":12,"items":[
          {"key":"check","count":1,"people":[{"user_id":"u-c","display_name":"다나"}]},
          {"key":"fire","count":2,"people":[]},
          {"key":"heart","count":103,"people":[{"user_id":"u-a","display_name":"지우"},{"display_name":"아이디 없음"},{"user_id":"u-b"}]}]}
        """#)
        let groups = ChatReactionRules.peopleGroups(response.items?.items ?? [], focus: .check)
        #expect(groups.map(\.kind) == [.check, .heart], "누른 칩 묶음이 맨 위가 아니다 · 모르는 키를 그렸다")
        #expect(groups[1].people.map(\.userId) == ["u-a", "u-b"])
        #expect(groups[1].count == 103 && groups[1].hiddenCount == 101)
        #expect(ChatReactionRules.peopleGroups(response.items?.items ?? [], focus: nil).map(\.kind) == [.heart, .check])
    }

    @Test("1:1 반응 읽기: 물은 id 마다 칩 · 안 온 id 는 빈 칩(지운다) · 묻지 않은 id 는 버림 · 대소문자 무시")
    func messageReactions() throws {
        let response = try CRFx.decode(MessageReactionsResponse.self, #"""
        {"status":"ok","items":[{"message_id":"AAA","reactions":[{"key":"laugh","count":2,"mine":true}]},
                                {"message_id":"ccc","reactions":[{"key":"heart","count":1}]},
                                {"message_id":"bbb","reactions":[]}]}
        """#)
        let byID = response.chipsByID(asked: ["aaa", "bbb", "ddd"])
        #expect(byID["aaa"] == [CRFx.chip(.laugh, 2, mine: true)])
        #expect(byID["bbb"] == [])
        #expect(byID["ddd"] == [], "안 온 글의 칩을 남겼다 — 지운 반응이 화면에 남는다")
        #expect(byID["ccc"] == nil, "묻지 않은 글을 채웠다")
        #expect(MessageReactionsResponse.maxIDs == 100)
    }

    @Test("스위치: features.chat_reactions 는 group 모드 ∧ 참일 때만 · 없음 · null · 문자열이면 꺼짐(부트 전체는 읽힘) · legacy 면 꺼짐")
    func gate() throws {
        func gates(_ features: String, mode: String = "group") throws -> GroupGates {
            GroupGates(bootstrap: try CRFx.decode(AppBootstrap.self, #"{"status":"ok","mode":"\#(mode)","features":{\#(features)}}"#))
        }
        #expect(try gates(#""chat_reactions":true"#).chatReactions)
        #expect(try !gates(#""chat_reactions":false"#).chatReactions)
        #expect(try !gates(#""groups_ui":true"#).chatReactions)
        #expect(try !gates(#""chat_reactions":null"#).chatReactions)
        let lenient = try gates(#""chat_reactions":"yes","team_chat_hide":true,"team_photo":true"#)
        #expect(!lenient.chatReactions && lenient.teamChatHide && lenient.teamPhoto, "문자열 칸 하나 때문에 다른 스위치까지 꺼졌다")
        #expect(try !gates(#""chat_reactions":true"#, mode: "legacy").chatReactions)
        #expect(!GroupGates.legacy.chatReactions)
        #expect(AppBootstrap.Features(chatReactions: true).chatReactions == true)
        #expect(RealtimeLinkConstants.messageReactionBroadcastEvent == "message_reaction")
        #expect(RealtimeLinkConstants.teamChatUpdateBroadcastEvent == "team_chat_update")
    }
}

// MARK: - RPC

/// 호스트별 응답(이 파일 전용).
private final class ChatReactionsStubProtocol: URLProtocol, @unchecked Sendable {
    struct Call: Sendable {
        let path: String
        let data: Data
        var rpc: String { path.replacingOccurrences(of: "/rest/v1/rpc/", with: "") }
        var body: [String: Any] { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:] }

        init(path: String, data: Data) {
            self.path = path
            self.data = data
        }
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var replies: [String: (Int, String)] = [:]
    private nonisolated(unsafe) static var calls: [String: [Call]] = [:]

    static func service(host: String, status: Int = 200, body: String) -> SupabaseWorkService {
        lock.lock()
        replies[host] = (status, body)
        calls[host] = []
        lock.unlock()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ChatReactionsStubProtocol.self]
        return SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                   session: URLSession(configuration: configuration))
    }

    static func calls(host: String) -> [Call] {
        lock.lock(); defer { lock.unlock() }
        return calls[host] ?? []
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let call = Call(path: request.url?.path ?? "", data: Self.bodyData(request))
        Self.lock.lock()
        Self.calls[host, default: []].append(call)
        let reply = Self.replies[host] ?? (500, "{}")
        Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

@Suite("대화 이모지 반응 — RPC 넷", .serialized)
struct ChatReactionsServiceTests {
    @Test("team_chat_react: 이름 · 본문(p_team_id · p_message_id · p_key 영문 · p_on 늘 실음) · 답 칩")
    func groupReact() async throws {
        let host = CRFx.host("greact")
        let service = ChatReactionsStubProtocol.service(host: host,
                                                         body: #"{"status":"ok","message_id":77,"changed":true,"reactions":[{"key":"thumbs_up","count":1,"mine":true}]}"#)
        let response = try await service.reactGroupChatMessage(accessToken: "t", teamID: CRFx.team, messageID: 77, key: .thumbsUp, on: false)
        let call = try #require(ChatReactionsStubProtocol.calls(host: host).last)
        #expect(call.rpc == "team_chat_react")
        #expect(call.body["p_team_id"] as? String == CRFx.team)
        #expect((call.body["p_message_id"] as? NSNumber)?.int64Value == 77)
        #expect(call.body["p_key"] as? String == "thumbs_up")
        #expect(call.body["p_on"] as? Bool == false, "떼기에서 p_on 을 빠뜨렸다 — 서버 기본값 true 로 다시 단다")
        #expect(ChatReactionRules.outcome(response) == .applied([CRFx.chip(.thumbsUp, 1, mine: true)]))
    }

    @Test("team_chat_reaction_people · message_react · message_reactions: 이름과 본문 키")
    func otherCalls() async throws {
        let peopleHost = CRFx.host("people")
        let people = ChatReactionsStubProtocol.service(host: peopleHost, body: #"{"status":"ok","message_id":5,"items":[]}"#)
        _ = try await people.fetchGroupChatReactionPeople(accessToken: "t", teamID: CRFx.team, messageID: 5)
        let peopleCall = try #require(ChatReactionsStubProtocol.calls(host: peopleHost).last)
        #expect(peopleCall.rpc == "team_chat_reaction_people")
        #expect(peopleCall.body["p_team_id"] as? String == CRFx.team && (peopleCall.body["p_message_id"] as? NSNumber)?.int64Value == 5)
        #expect(peopleCall.body.count == 2)

        let reactHost = CRFx.host("mreact")
        let react = ChatReactionsStubProtocol.service(host: reactHost, body: #"{"status":"ok","changed":true,"reactions":[]}"#)
        _ = try await react.reactMessage(accessToken: "t", messageID: "m-uuid", key: .heart, on: true)
        let reactCall = try #require(ChatReactionsStubProtocol.calls(host: reactHost).last)
        #expect(reactCall.rpc == "message_react")
        #expect(reactCall.body["p_message_id"] as? String == "m-uuid" && reactCall.body["p_key"] as? String == "heart"
                && reactCall.body["p_on"] as? Bool == true)

        let readHost = CRFx.host("mread")
        let read = ChatReactionsStubProtocol.service(host: readHost, body: #"{"status":"ok","items":[]}"#)
        let got = try await read.fetchMessageReactions(accessToken: "t", peerID: CRFx.peer, ids: ["a", "b"])
        let readCall = try #require(ChatReactionsStubProtocol.calls(host: readHost).last)
        #expect(readCall.rpc == "message_reactions")
        #expect(readCall.body["p_peer"] as? String == CRFx.peer && readCall.body["p_ids"] as? [String] == ["a", "b"])
        #expect(got?.status == .ok)
    }

    @Test("함수 없는 서버(404 PGRST202) → nil(입구를 닫는다) · 그 밖 오류는 던진다")
    func missingFunction() async throws {
        let missing = ChatReactionsStubProtocol.service(host: CRFx.host("missing"), status: 404,
                                                         body: #"{"code":"PGRST202","message":"Could not find the function public.team_chat_react in the schema cache"}"#)
        let none = try await missing.reactGroupChatMessage(accessToken: "t", teamID: CRFx.team, messageID: 1, key: .heart, on: true)
        #expect(none == nil)
        #expect(ChatReactionRules.outcome(none) == .closed)

        let broken = ChatReactionsStubProtocol.service(host: CRFx.host("broken"), status: 500, body: #"{"message":"boom"}"#)
        await #expect(throws: (any Error).self) {
            _ = try await broken.reactMessage(accessToken: "t", messageID: "m", key: .sad, on: true)
        }
    }
}
