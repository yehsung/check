@testable import CheckCore
import CheckMobileShared
import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

// 〔답장하기 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)" · 서버 계약 CONTRACT-reply-server · 모양 pics-1218 '## 답장' 안 B〕
// 메뉴 맨 위 [답장] → 쓰기 칸 위 띠 → 보내기에 `p_reply_to` → 말풍선 안 원글. 문은 `features.chat_reply`(group 모드 ∧ 참).
// 화면은 `#if os(iOS)` 라 맥 시험이 못 본다 — 글 · 판정 · 전선 · 스토어는 값으로, 화면 배선은 주석 걷은 소스 계약으로 잰다. 서버 · DB 는 부르지 않는다(스텁).

private enum RpFx {
    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    /// 서비스와 같은 인코더(카멜 → 스네이크)로 짠 본문.
    static func body<T: Encodable>(_ value: T) throws -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let data = try encoder.encode(value)
        return ((try JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    static func json(_ text: String) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    static func gates(mode: String = "group", _ features: String) throws -> GroupGates {
        GroupGates(bootstrap: try decode(AppBootstrap.self, #"{"status":"ok","mode":"\#(mode)","features":{\#(features)}}"#))
    }

    @MainActor static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code(path).filter { !$0.isWhitespace }
    }

    /// 고른 사진 미리 보기 자리(1×1).
    static func pixel() throws -> MessagePhotoImageBox {
        let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return MessagePhotoImageBox(try #require(context.makeImage()))
    }

    static let service = SupabaseWorkService(projectURL: URL(string: "http://reply-decode.invalid")!, anonKey: "anon-test-key")
    static let me = "a1111111-2222-4333-8444-000000000001"
    static let peer = "b2222222-3333-4444-8555-000000000002"
    static let original = "c3333333-4444-4555-8666-000000000003"
}

// MARK: - 글 · 판정(순수 — 세 기기 같다)

@Suite("답장 — 글 · 라벨 · 원글 한 줄 · 문")
struct V1027ReplyRuleTests {
    @Test("글: 인계 '## 답장' 글 표 · 계약 그대로")
    func texts() {
        #expect(ChatReplyText.action == "답장" && ChatReplyText.symbol == "arrowshape.turn.up.left")
        #expect(ChatReplyText.cancel == "답장 그만두기")
        #expect(ChatReplyText.gone == "지난 메시지예요" && ChatReplyText.photo == "사진")
        #expect(ChatReplyText.unavailable == "원래 글에 답할 수 없어요")
        #expect(ChatPressRow.reply.title(group: false) == "답장" && ChatPressRow.reply.title(group: true) == "답장")
        #expect(ChatPressRow.reply.symbol == ChatReplyText.symbol && !ChatPressRow.reply.isDestructive)
        #expect(RPCStatus.replyUnavailable.rawValue == "reply_unavailable")
        #expect(ChatReplyRules.isUnavailable("reply_unavailable") && !ChatReplyRules.isUnavailable("invalid") && !ChatReplyRules.isUnavailable(nil))
    }

    @Test("라벨: 늘 원글 쓴 사람 기준 — 내 글 '나에게 답장' · 남 '○○님에게 답장' · 이름 없음(탈퇴) '탈퇴한 사용자에게 답장'")
    func labels() {
        #expect(ChatReplyText.label(mine: true, name: "다나") == "나에게 답장")
        #expect(ChatReplyText.label(mine: false, name: "다나") == "다나님에게 답장")
        #expect(ChatReplyText.label(mine: false, name: nil) == "탈퇴한 사용자에게 답장")
        #expect(ChatReplyText.label(mine: false, name: "  ") == "탈퇴한 사용자에게 답장")
        let reply = ChatReplyTo(messageID: "1", name: "하린", mine: false, kind: .text, preview: "내일 봐요")
        #expect(ChatReplyText.label(reply) == "하린님에게 답장")
        #expect(ChatReplyText.spoken(reply) == "하린님에게 답장, 내일 봐요")
    }

    @Test("원글 한 줄: gone '지난 메시지예요' · 사진 '사진'(설명이 있으면 그 글) · 이모티콘 미리보기 · 글 한 줄 · 모르는 종류 · 빈 글은 안전한 한 줄")
    func previews() {
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: nil, preview: nil, gone: true)) == "지난 메시지예요")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .text, preview: "남은 글", gone: true)) == "지난 메시지예요")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .photo, preview: nil)) == "사진")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .photo, preview: "주말 사진")) == "주말 사진")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .sticker, preview: "아잉이 기쁨")) == "아잉이 기쁨")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .text, preview: "첫 줄\n\n둘째   줄")) == "첫 줄 둘째 줄")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: "poll", preview: "새 종류 글")) == "새 종류 글")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: "poll", preview: nil)) == "지난 메시지예요")
        #expect(ChatReplyText.preview(ChatReplyTo(messageID: "1", kind: .text, preview: "")) == "지난 메시지예요")
    }

    @Test("기기가 쥔 원글로 짓는 요약(띠 · 보내는 중): 글은 한 줄 · 80자 · 이모티콘은 이름 · 사진은 설명 또는 '사진'")
    func localQuote() {
        let long = String(repeating: "가", count: 100)
        let text = ChatReplyRules.quote(messageID: "m", userID: "u", name: "다나", mine: false, body: "줄\n바꿈  " + long, hasPhoto: false)
        #expect(text.kind == .text && text.preview?.count == 80 && text.preview?.hasPrefix("줄 바꿈 가") == true)
        #expect(ChatReplyText.label(text) == "다나님에게 답장" && !text.gone && text.canJump)
        let sticker = ChatReplyRules.quote(messageID: "m", userID: "u", name: nil, mine: true, body: AingSticker.joy.token, hasPhoto: false)
        #expect(sticker.kind == .sticker && ChatReplyText.preview(sticker) == AingStickerText.preview(for: AingSticker.joy.token))
        #expect(ChatReplyText.label(sticker) == "나에게 답장")
        let photo = ChatReplyRules.quote(messageID: "m", userID: "u", name: "다나", mine: false, body: "", hasPhoto: true)
        #expect(photo.kind == .photo && photo.preview == nil && ChatReplyText.preview(photo) == "사진")
        let captioned = ChatReplyRules.quote(messageID: "m", userID: "u", name: "다나", mine: false, body: "바다", hasPhoto: true)
        #expect(ChatReplyText.preview(captioned) == "바다")
    }

    @Test("[답장] 문: 스위치 · 서버에 닿은 글 · 지운 글 자리표 아님 · 가린 글 아님")
    func canReply() {
        #expect(ChatReplyRules.canReply(gateOpen: true, delivered: true, isPlaceholder: false))
        #expect(!ChatReplyRules.canReply(gateOpen: false, delivered: true, isPlaceholder: false))
        #expect(!ChatReplyRules.canReply(gateOpen: true, delivered: false, isPlaceholder: false))
        #expect(!ChatReplyRules.canReply(gateOpen: true, delivered: true, isPlaceholder: true))
        #expect(!ChatReplyRules.canReply(gateOpen: true, delivered: true, isPlaceholder: false, isHidden: true))
    }

    @Test("메뉴: 문이 닫히면(canReply 거짓) [답장] 없음 · 열리면 맨 위 · 지운 글 · 가린 글 자리표엔 없다")
    func menuRows() {
        let theirs = ChatPressSubject(kind: .text, isMine: false)
        let off = ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: true, canUnsend: false)
        #expect(!off.contains(.reply))
        let on = ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: true, canUnsend: false, canReply: true)
        #expect(on == [.reply, .copy, .translate, .report, .block])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .sticker, isMine: true), translationAvailable: true, canReport: false, canHide: false,
                                   canBlock: false, canUnsend: true, canReply: true) == [.reply, .copy, .unsend])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .photo(hasCaption: false), isMine: false), translationAvailable: true, canReport: true,
                                   canHide: false, canBlock: false, canUnsend: false, canReply: true) == [.reply, .report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .unsent, isMine: false), translationAvailable: true, canReport: true, canHide: false,
                                   canBlock: false, canUnsend: false, canReply: true) == [.report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .hidden, isMine: false), translationAvailable: true, canReport: true, canHide: false,
                                   canBlock: false, canUnsend: false, canUnhide: true, canReply: true) == [.unhide])
    }

    @Test("부트 문: features.chat_reply — group 모드 ∧ true 일 때만 · 키 없음 · 이상한 값 · legacy 는 닫힘(부트 전체는 읽힌다)")
    func gate() throws {
        #expect(try RpFx.gates(#""chat_reply":true"#).chatReply)
        #expect(!(try RpFx.gates(#""chat_reply":false"#).chatReply))
        #expect(!(try RpFx.gates(#""groups_ui":true"#).chatReply))
        let odd = try RpFx.gates(#""groups_ui":true,"chat_reply":"yes""#)
        #expect(!odd.chatReply && odd.groupsUI, "이상한 값 하나로 부트를 버렸다")
        #expect(!(try RpFx.gates(mode: "legacy", #""chat_reply":true"#).chatReply))
        #expect(!GroupGates.legacy.chatReply)
    }
}

// MARK: - 전선(보내기 본문 · reply_to 읽기)

@Suite("답장 — 전선: p_reply_to 본문 · reply_to 읽기")
struct V1027ReplyWireTests {
    @Test("보내기 본문: 답장이 아니면 p_reply_to 키가 **없다**(옛 바이트 그대로) · 답장이면 원글 id(1:1 uuid · 그룹 숫자)")
    func requestBodies() throws {
        let plain = try RpFx.body(SendMessageRequest(pTo: RpFx.peer, pBody: "안녕", pClientMessageId: "k"))
        #expect(Set(plain.keys) == ["p_to", "p_body", "p_client_message_id"])
        let reply = try RpFx.body(SendMessageRequest(pTo: RpFx.peer, pBody: "안녕", pClientMessageId: "k", pReplyTo: RpFx.original))
        #expect(reply["p_reply_to"] as? String == RpFx.original && reply.count == 4)

        let photo = SendPhotoMessageRequest(to: RpFx.peer, path: "a/b.jpg", width: 10, height: 10, caption: nil, clientMessageID: "p")
        let photoBody = try RpFx.body(photo)
        #expect(Set(photoBody.keys) == ["p_to", "p_path", "p_width", "p_height", "p_caption", "p_client_message_id"], "답장이 아닌 사진 키가 바뀌었다")
        #expect(Set(SendPhotoMessageRequest.CodingKeys.allCases.map(\.rawValue)).count == 6)
        let photoReply = try RpFx.body(SendPhotoMessageRequest(to: RpFx.peer, path: "a/b.jpg", width: 10, height: 10, caption: nil,
                                                               clientMessageID: "p", replyTo: RpFx.original))
        #expect(photoReply["p_reply_to"] as? String == RpFx.original && photoReply.count == 7 && photoReply["p_caption"] is NSNull)
        #expect(try RpFx.body(photo.withoutReply).count == 6)

        let group = try RpFx.body(TeamChatSendRequest(pTeamId: "g-w", pBody: "안녕", pClientMessageId: "c"))
        #expect(Set(group.keys) == ["p_team_id", "p_body", "p_client_message_id"])
        let groupReply = try RpFx.body(TeamChatSendRequest(pTeamId: "g-w", pBody: "안녕", pClientMessageId: "c", pReplyTo: 8))
        #expect((groupReply["p_reply_to"] as? NSNumber)?.int64Value == 8)
        let groupPhoto = try RpFx.body(TeamChatSendPhotoRequest(pTeamId: "g-w", pPhotoPath: "p", pWidth: 1, pHeight: 1, pClientMessageId: "c"))
        #expect(groupPhoto["p_reply_to"] == nil && groupPhoto["p_body"] == nil)
        let groupPhotoReply = try RpFx.body(TeamChatSendPhotoRequest(pTeamId: "g-w", pPhotoPath: "p", pWidth: 1, pHeight: 1, pClientMessageId: "c",
                                                                     pReplyTo: 9))
        #expect((groupPhotoReply["p_reply_to"] as? NSNumber)?.int64Value == 9)
    }

    @Test("reply_to 읽기: 서비스 디코더(스네이크 → 카멜) · 스네이크 그대로 · 숫자 id · gone · 사진 · 깨진 칸은 그 칸만 nil")
    func decodeReplyTo() throws {
        let text = try RpFx.decode(ChatReplyTo.self, """
        {"message_id":"\(RpFx.original)","user_id":"\(RpFx.peer)","name":"다나","mine":false,"kind":"text","preview":"내일 봐요","gone":false}
        """)
        #expect(text.messageID == RpFx.original && text.userID == RpFx.peer && text.name == "다나" && !text.mine && text.kind == .text)
        #expect(text.preview == "내일 봐요" && !text.gone && text.canJump && text.groupMessageID == nil)
        let raw = try JSONDecoder().decode(ChatReplyTo.self, from: Data(#"{"message_id":42,"user_id":null,"name":null,"mine":true,"kind":"photo","preview":null,"gone":false}"#.utf8))
        #expect(raw.messageID == "42" && raw.groupMessageID == 42 && raw.mine && raw.kind == .photo && ChatReplyText.preview(raw) == "사진")
        #expect(ChatReplyText.label(raw) == "나에게 답장")
        let gone = try RpFx.decode(ChatReplyTo.self, #"{"message_id":7,"user_id":"u","name":"하린","mine":false,"kind":null,"preview":null,"gone":true}"#)
        #expect(gone.gone && !gone.canJump && ChatReplyText.preview(gone) == "지난 메시지예요" && ChatReplyText.label(gone) == "하린님에게 답장")
        let sticker = try RpFx.decode(ChatReplyTo.self, #"{"message_id":7,"name":"하린","kind":"sticker","preview":"아잉이 기쁨"}"#)
        #expect(ChatReplyText.preview(sticker) == "아잉이 기쁨" && !sticker.mine && !sticker.gone)
        // 객체가 아니면 그 칸만 nil.
        #expect(try RpFx.decode(ChatReplyField.self, #""reply""#).value == nil)
        #expect(try RpFx.decode(ChatReplyField.self, "17").value == nil)
        #expect(try RpFx.decode(ChatReplyField.self, #"{"message_id":1,"mine":"x","gone":"y"}"#).value?.mine == false)
    }

    @Test("message_page: 마지막 칸 reply_to → entry.replyTo · null · 없는 칸(옛 서버) · 깨진 칸은 보통 글 · 지난 쪽 사본도 싣는다")
    func messagePage() async throws {
        let rows = """
        [{"id":"m-3","from_user":"\(RpFx.peer)","to_user":"\(RpFx.me)","body":"좋아요","is_mine":false,"created_epoch_ms":1789621300000,
          "created_epoch_us":1789621300000000,"reply_to":{"message_id":"m-1","user_id":"\(RpFx.me)","name":"지우","mine":true,"kind":"text","preview":"내일 봐요","gone":false}},
         {"id":"m-2","from_user":"\(RpFx.me)","to_user":"\(RpFx.peer)","body":"사진에 답장","is_mine":true,"created_epoch_ms":1789621200000,
          "created_epoch_us":1789621200000000,"reply_to":{"message_id":"m-0","user_id":"\(RpFx.peer)","name":"다나","mine":false,"kind":"photo","preview":null,"gone":true}},
         {"id":"m-1","from_user":"\(RpFx.me)","to_user":"\(RpFx.peer)","body":"내일 봐요","is_mine":true,"created_epoch_ms":1789621100000,
          "created_epoch_us":1789621100000000,"reply_to":null},
         {"id":"m-0","from_user":"\(RpFx.peer)","to_user":"\(RpFx.me)","body":"옛 줄","is_mine":false,"created_epoch_ms":1789621000000,
          "created_epoch_us":1789621000000000,"reply_to":"깨짐"}]
        """
        let page = try await RpFx.service.messagePage(from: Data(rows.utf8), peer: RpFx.peer, me: RpFx.me, limit: 50, peerName: "다나")
        #expect(page.entries.map(\.id) == ["m-0", "m-1", "m-2", "m-3"])
        #expect(page.entries[0].replyTo == nil && page.entries[1].replyTo == nil, "보통 글에 원글이 붙었다")
        let gone = try #require(page.entries[2].replyTo)
        #expect(gone.gone && ChatReplyText.preview(gone) == "지난 메시지예요")
        let mine = try #require(page.entries[3].replyTo)
        #expect(mine.mine && ChatReplyText.label(mine) == "나에게 답장" && mine.messageID == "m-1")
        // 사본(지난 쪽 · 사진 얹기)도 원글을 잃지 않는다.
        #expect(MessageOlderHistoryRules.pageEntry(page.entries[3]).replyTo == mine)
        #expect(page.entries[3].replacingBody("x", photo: nil).replyTo == mine)
    }

    @Test("message_history_with_pokes: 메시지 줄 마지막 칸 reply_to → entry.replyTo · 찌르기 줄은 null · 칸 없음은 보통 글")
    func historyWithPokes() async throws {
        let data = """
        [{"id":"m-1","from_user":"\(RpFx.peer)","to_user":"\(RpFx.me)","body":"답장이에요","created_at":null,"is_mine":false,
          "peer_user_id":"\(RpFx.peer)","peer_display_name":"다나","peer_avatar_url":null,"created_epoch":1789621300,"read_by_peer":null,"unread":false,
          "kind":"message","can_send":true,"from_deleted":false,"peer_deleted":false,
          "reply_to":{"message_id":"m-0","user_id":"\(RpFx.me)","name":"지우","mine":true,"kind":"sticker","preview":"아잉이 기쁨","gone":false}},
         {"id":"p-1","from_user":"\(RpFx.peer)","to_user":"\(RpFx.me)","body":null,"created_at":null,"is_mine":false,
          "peer_user_id":"\(RpFx.peer)","peer_display_name":"다나","created_epoch":1789621200,"kind":"poke","reply_to":null},
         {"id":"m-0","from_user":"\(RpFx.me)","to_user":"\(RpFx.peer)","body":"\(AingSticker.joy.token)","created_at":null,"is_mine":true,
          "peer_user_id":"\(RpFx.peer)","peer_display_name":"다나","created_epoch":1789621100,"read_by_peer":true,"kind":"message"}]
        """
        let rows = try RpFx.decode([MessagePokeLossyRow].self, data).compactMap(\.row)
        let result = await RpFx.service.messageHistoryWithPokes(fromRows: rows)
        #expect(result.messages.map(\.id) == ["m-1", "m-0"] && result.pokes.map(\.id) == ["p-1"])
        let reply = try #require(result.messages.first?.replyTo)
        #expect(reply.kind == .sticker && ChatReplyText.preview(reply) == "아잉이 기쁨" && ChatReplyText.label(reply) == "나에게 답장")
        #expect(result.messages.last?.replyTo == nil)
    }

    @Test("그룹 team_chat_page · 보내기 답: 글마다 reply_to(내 시점) · 가린 글은 없음 · 서버 → 말풍선 상태에 싣는다")
    func groupDecode() throws {
        let page = try RpFx.decode(GroupChatPage.self, """
        {"status":"ok","items":[
          {"message_id":9,"from":{"user_id":"u-dana","display_name":"다나"},"body":"저도요","created_at":"2026-09-17T05:00:00Z",
           "reply_to":{"message_id":8,"user_id":"\(RpFx.me)","name":"지우","mine":true,"kind":"text","preview":"금요일 3시","gone":false}},
          {"message_id":10,"from":{"user_id":"u-dana","display_name":"다나"},"body":null,"hidden":true,"created_at":"2026-09-17T05:01:00Z",
           "reply_to":{"message_id":8,"name":"지우","mine":true,"kind":"text","preview":"금요일 3시"}},
          {"message_id":11,"from":{"user_id":"u-min","display_name":"민준"},"body":"사진 좋네요","created_at":"2026-09-17T05:02:00Z",
           "reply_to":{"message_id":5,"user_id":"u-harin","name":"하린","mine":false,"kind":"photo","preview":null,"gone":false}},
          {"message_id":12,"from":{"user_id":"u-min","display_name":"민준"},"body":"옛 글","created_at":"2026-09-17T05:03:00Z","reply_to":[1,2]}]}
        """)
        let items = try #require(page.items)
        #expect(items.count == 4, "깨진 reply_to 하나로 쪽 전체를 버렸다")
        let states = items.map { GroupsServerMapping.message($0, myUserID: RpFx.me, groupID: "g-w") }
        let first = try #require(states[0].reply)
        #expect(first.groupMessageID == 8 && ChatReplyText.label(first) == "나에게 답장" && ChatReplyText.preview(first) == "금요일 3시")
        #expect(states[1].reply == nil && states[1].isHidden, "가린 글에 원글이 남았다")
        let photo = try #require(states[2].reply)
        #expect(ChatReplyText.label(photo) == "하린님에게 답장" && ChatReplyText.preview(photo) == "사진")
        #expect(states[3].reply == nil)

        let sent = try RpFx.decode(GroupChatSendResponse.self, """
        {"status":"ok","message_id":13,"created_at":"2026-09-17T05:04:00Z","reply_to":{"message_id":9,"user_id":"u-dana","name":"다나","mine":false,"kind":"text","preview":"저도요"}}
        """)
        #expect(sent.reply?.groupMessageID == 9 && sent.messageId == 13)
        #expect(try RpFx.decode(GroupChatSendResponse.self, #"{"status":"reply_unavailable"}"#).status == .replyUnavailable)
        let direct = try RpFx.decode(PokeSendResponse.self, """
        {"status":"ok","message_id":"m-9","duplicate":true,"reply_to":{"message_id":"m-1","mine":false,"name":"다나","kind":"text","preview":"안녕"}}
        """)
        #expect(direct.replyTo?.messageID == "m-1" && direct.duplicate == true)
        #expect(try RpFx.decode(PokeSendResponse.self, #"{"status":"ok","reply_to":"x"}"#).replyTo == nil)
    }
}

// MARK: - 1:1 스토어

@MainActor
@Suite("답장 — 1:1 스토어: 띠 · 보내기 · reply_unavailable · 올라가기", .serialized)
struct V1027ReplyDirectStoreTests {
    static let peer = "peer-dana"

    private static func harness(_ configure: (MessagesStubServer) -> Void = { _ in }) async -> MessagesHarness {
        await MessagesHarness.make { server in
            server.setRows([
                .init(id: "m-1", peer: Self.peer, name: "다나", body: "내일 봐요", epoch: MessagesHarness.base, mine: false, unread: false),
                .init(id: "m-2", peer: Self.peer, name: "다나", body: "좋아요", epoch: MessagesHarness.base + 60, mine: true, readByPeer: true),
                .init(id: "m-3", peer: Self.peer, name: "다나", body: "지운 글이에요", epoch: MessagesHarness.base + 90, mine: false, unread: false),
            ])
            configure(server)
        }
    }

    private static func entry(_ id: String, mine: Bool = false, body: String = "내일 봐요", photo: MessagePhotoAttachment? = nil) -> MessageHistoryEntry {
        MessageHistoryEntry(id: id, peerUserID: peer, peerName: "다나", peerAvatarURL: nil, body: body,
                            createdAt: Date(timeIntervalSince1970: TimeInterval(MessagesHarness.base)), isMine: mine, photo: photo)
    }

    @Test("문이 닫히면 [답장] 없음 · 열리면 남 · 내 말 · 이모티콘 · 사진 모두 · 지운 글 자리표는 없음")
    func gate() async throws {
        let h = await Self.harness()
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        #expect(!store.canReply(Self.entry("m-1"), peerID: Self.peer), "스위치가 꺼졌는데 [답장]이 선다")
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        #expect(store.replyDraft(for: Self.peer) == nil && store.replyFocus == nil)
        store.replyGateOpen = true
        #expect(store.canReply(Self.entry("m-1"), peerID: Self.peer))
        #expect(store.canReply(Self.entry("m-2", mine: true, body: "좋아요"), peerID: Self.peer))
        #expect(store.canReply(Self.entry("m-4", body: AingSticker.joy.token), peerID: Self.peer))
        #expect(!store.canReply(Self.entry("m-3", body: "지운 글이에요"), peerID: Self.peer), "지운 글에 [답장]이 선다")
    }

    @Test("띠: 걸기 · 다른 말로 바꾸기 · ✕ 는 띠만(쓰던 글 그대로) · 라벨 규칙 · 커서 부탁")
    func strip() async throws {
        let h = await Self.harness()
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.setDraft("쓰던 글", for: Self.peer)
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        let first = try #require(store.replyDraft(for: Self.peer))
        #expect(ChatReplyText.label(first) == "다나님에게 답장" && ChatReplyText.preview(first) == "내일 봐요" && first.messageID == "m-1")
        #expect(store.replyFocus?.peerID == Self.peer)
        let serial = store.replyFocus?.serial ?? 0
        store.beginReply(to: Self.entry("m-2", mine: true, body: "좋아요"), peerID: Self.peer)
        let second = try #require(store.replyDraft(for: Self.peer))
        #expect(second.messageID == "m-2" && ChatReplyText.label(second) == "나에게 답장", "다른 말에 [답장]을 눌렀는데 띠가 안 바뀌었다")
        #expect((store.replyFocus?.serial ?? 0) > serial)
        store.replyFocusHandled()
        #expect(store.replyFocus == nil)
        let photo = try #require(MessagePhotoAttachment(path: "\(RpFx.peer)/\(RpFx.original).jpg", width: 100, height: 100))
        store.beginReply(to: Self.entry("m-5", body: "", photo: photo), peerID: Self.peer)
        #expect(ChatReplyText.preview(try #require(store.replyDraft(for: Self.peer))) == "사진")
        store.cancelReply(peerID: Self.peer)
        #expect(store.replyDraft(for: Self.peer) == nil && store.draft(for: Self.peer) == "쓰던 글", "✕ 가 쓰던 글을 지웠다")
        // 문이 닫히면 띠를 보이지 않는다 · 로그아웃(계정 바꿈)이면 비운다.
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        store.replyGateOpen = false
        #expect(store.replyDraft(for: Self.peer) == nil)
        store.replyGateOpen = true
        await h.switchAccount()
        #expect(store.replyDrafts.isEmpty)
    }

    @Test("보내기: 띠가 있으면 send_message 에 p_reply_to(원글 id) · 자리 말풍선도 원글 · 띠가 내려간다 · 다음 글은 키 없음")
    func sendCarriesReply() async throws {
        let h = await Self.harness { $0.setSend(.json(#"{"status":"ok","message_id":"m-9","body":"저도요","ring":"sent"}"#)) }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        store.setDraft("저도요", for: Self.peer)
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(store.replyDraft(for: Self.peer) == nil, "보냈는데 띠가 남았다")
        #expect(store.pendingOutgoing.last?.reply?.messageID == "m-1", "자리 말풍선에 원글이 없다")
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        let body = RpFx.json(try #require(h.bodies("send_message").last))
        #expect(body["p_reply_to"] as? String == "m-1" && body["p_body"] as? String == "저도요")

        store.setDraft("보통 글", for: Self.peer)
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        let plain = RpFx.json(try #require(h.bodies("send_message").last))
        #expect(plain["p_reply_to"] == nil && plain.keys.contains("p_client_message_id"), "답장이 아닌 글에 p_reply_to 키가 실렸다")
    }

    @Test("이모티콘도 같은 띠로 답한다 — 입력칸 글은 그대로")
    func stickerCarriesReply() async throws {
        let h = await Self.harness { $0.setSend(.json(#"{"status":"ok","message_id":"m-10","ring":"sent"}"#)) }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.setDraft("쓰던 글", for: Self.peer)
        store.beginReply(to: Self.entry("m-2", mine: true, body: "좋아요"), peerID: Self.peer)
        #expect(store.sendSticker(.joy, to: Self.peer))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        let body = RpFx.json(try #require(h.bodies("send_message").last))
        #expect(body["p_reply_to"] as? String == "m-2" && body["p_body"] as? String == AingSticker.joy.token)
        #expect(store.draft(for: Self.peer) == "쓰던 글" && store.replyDraft(for: Self.peer) == nil)
    }

    @Test("reply_unavailable: 글은 안 들어감 · 띠는 내려간 채 · 쓴 글은 입력칸으로 · '원래 글에 답할 수 없어요' · 다시 보내면 보통 글")
    func unavailable() async throws {
        let h = await Self.harness { $0.setSend(.json(#"{"status":"reply_unavailable"}"#)) }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        store.setDraft("답장 글", for: Self.peer)
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        #expect(store.sendNotices[Self.peer] == "원래 글에 답할 수 없어요")
        #expect(store.draft(for: Self.peer) == "답장 글", "쓴 글이 입력칸으로 돌아오지 않았다")
        #expect(store.replyDraft(for: Self.peer) == nil, "답할 수 없는 원글 띠가 다시 섰다")
        #expect(store.pendingOutgoing.isEmpty)

        h.server.setSend(.json(#"{"status":"ok","message_id":"m-11","ring":"sent"}"#))
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        #expect(RpFx.json(try #require(h.bodies("send_message").last))["p_reply_to"] == nil, "다시 보낸 글이 또 답장으로 갔다")
    }

    @Test("그 밖의 실패(망 · 서버 거절)면 글과 함께 띠도 돌아온다")
    func otherFailureRestoresStrip() async throws {
        let h = await Self.harness { $0.setSend(.json(#"{"status":"flood"}"#)) }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        store.setDraft("답장 글", for: Self.peer)
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        #expect(store.draft(for: Self.peer) == "답장 글" && store.replyDraft(for: Self.peer)?.messageID == "m-1")
        #expect(store.sendNotices[Self.peer] != ChatReplyText.unavailable)
    }

    @Test("p_reply_to 를 모르는 서버(404 · PGRST202): 같은 멱등 키로 답장 없이 한 번 더 — 보통 글로 들어간다")
    func missingSignatureFallsBack() async throws {
        let h = await Self.harness { server in
            server.override("send_message") { request in
                request.jsonBody["p_reply_to"] != nil ? .missingFunction("send_message") : .json(#"{"status":"ok","message_id":"m-12","ring":"sent"}"#)
            }
        }
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.replyGateOpen = true
        store.beginReply(to: Self.entry("m-1"), peerID: Self.peer)
        store.setDraft("답장 글", for: Self.peer)
        #expect(store.sendDraft(to: Self.peer, isComposing: false))
        #expect(await baseWaitUntil { !store.isSending })
        await h.settle()
        let bodies = h.bodies("send_message").map(RpFx.json)
        #expect(bodies.count == 2 && bodies[0]["p_reply_to"] as? String == "m-1" && bodies[1]["p_reply_to"] == nil)
        #expect(bodies[0]["p_client_message_id"] as? String == bodies[1]["p_client_message_id"] as? String, "되물을 때 키가 바뀌었다")
        #expect(store.sendNotices[Self.peer] == nil && store.draft(for: Self.peer).isEmpty)
    }

    @Test("원글로 올라가기: 대화에 있으면 그 id · 사라진 원글 · id 없음은 움직이지 않는다")
    func reveal() async throws {
        let h = await Self.harness()
        defer { h.tearDown() }
        h.model.groupsSync?.deactivate()
        let store = h.store
        store.conversationDidAppear(peerID: Self.peer, token: UUID())
        await h.settle()
        #expect(store.conversationMessages(for: Self.peer).contains { $0.id == "m-1" })
        #expect(await store.revealReplyOriginal(ChatReplyTo(messageID: "M-1", kind: .text, preview: "x"), peerID: Self.peer) == "m-1")
        #expect(await store.revealReplyOriginal(ChatReplyTo(messageID: "m-1", gone: true), peerID: Self.peer) == nil)
        #expect(await store.revealReplyOriginal(ChatReplyTo(messageID: nil, kind: .text, preview: "x"), peerID: Self.peer) == nil)
    }
}

// MARK: - 그룹 대화방 스토어

@MainActor
@Suite("답장 — 그룹 대화방 스토어", .serialized)
struct V1027ReplyGroupStoreTests {
    static let at = Date(timeIntervalSince1970: 1_789_621_000)

    private static func store(open: Bool = true) -> GroupsStore {
        let store = GroupsStore()
        store.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3)], messages: ["g-a": [
            GroupChatMessageState(id: 8, isMine: false, senderName: "다나", kind: .text("금요일 3시"), sentAt: at, senderID: "u-dana"),
            GroupChatMessageState(id: 9, isMine: true, senderName: nil, kind: .text("저도 갈게요"), sentAt: at),
            GroupChatMessageState(id: 10, isMine: false, senderName: nil, kind: .photo(nil, caption: nil), sentAt: at),
            GroupChatMessageState(id: 11, isMine: false, senderName: "서연", kind: .hiddenByOperator, sentAt: at),
            GroupChatMessageState(id: 12, isMine: false, senderName: "민준", kind: .text("지운 글이에요"), sentAt: at),
            GroupChatMessageState(id: -900, isMine: true, senderName: nil, kind: .text("보내는 중"), sentAt: at, isPending: true),
        ]])
        store.chatReplyOpen = open
        store.currentUserID = { RpFx.me }
        return store
    }

    private static func message(_ store: GroupsStore, _ id: Int64) throws -> GroupChatMessageState {
        try #require(store.roomMessages["g-a"]?.first { $0.id == id })
    }

    @Test("[답장] 문: 스위치 · 서버 글 · 가린 글 · 지운 글 · 보내는 중")
    func gate() throws {
        let closed = Self.store(open: false)
        #expect(!closed.canReply(try Self.message(closed, 8)))
        let store = Self.store()
        for id: Int64 in [8, 9, 10] {
            let message = try Self.message(store, id)
            #expect(store.canReply(message), "\(id) 에 [답장]이 없다")
        }
        #expect(!store.canReply(try Self.message(store, 11)), "가린 글에 [답장]이 선다")
        #expect(!store.canReply(try Self.message(store, 12)), "지운 글에 [답장]이 선다")
        #expect(!store.canReply(try Self.message(store, -900)), "보내는 중 글에 [답장]이 선다")
    }

    @Test("띠: 걸기('다나님에게 답장') · 바꾸기('나에게 답장') · 사진 '사진' · ✕ · 커서 부탁")
    func strip() throws {
        let store = Self.store()
        store.beginReply("g-a", try Self.message(store, 8))
        let first = try #require(store.replyDraft("g-a"))
        #expect(ChatReplyText.label(first) == "다나님에게 답장" && first.groupMessageID == 8 && first.userID == "u-dana")
        #expect(store.replyFocusSerial == 1)
        store.beginReply("g-a", try Self.message(store, 9))
        let second = try #require(store.replyDraft("g-a"))
        #expect(ChatReplyText.label(second) == "나에게 답장" && second.userID == RpFx.me && store.replyFocusSerial == 2)
        store.beginReply("g-a", try Self.message(store, 10))
        #expect(ChatReplyText.label(try #require(store.replyDraft("g-a"))) == "탈퇴한 사용자에게 답장")
        #expect(ChatReplyText.preview(try #require(store.replyDraft("g-a"))) == "사진")
        store.cancelReply("g-a")
        #expect(store.replyDraft("g-a") == nil)
        store.beginReply("g-a", try Self.message(store, 11))
        #expect(store.replyDraft("g-a") == nil, "가린 글로 띠가 섰다")
        store.beginReply("g-a", try Self.message(store, 8))
        store.reset()
        #expect(store.replyDrafts.isEmpty && !store.chatReplyOpen)
    }

    @Test("보내기: 띠의 원글 id 를 replyTo 로 · 보내는 중 줄도 원글 · 띠 내림 · 서버 답의 원글이 이긴다 · 다음 글은 nil")
    func sendCarriesReply() async throws {
        let store = Self.store()
        let writes = BaseLockedBox<[GroupWrite]>([])
        let serverReply = ChatReplyTo(messageID: "8", userID: "u-dana", name: "다나", mine: false, kind: .text, preview: "금요일 3시(서버)")
        store.writeCall = { write in
            writes.mutate { $0.append(write) }
            return .chatSent(messageID: 501, at: Self.at, reply: serverReply)
        }
        store.beginReply("g-a", try Self.message(store, 8))
        #expect(await store.send("g-a", text: "저도요", now: Self.at))
        #expect(store.replyDraft("g-a") == nil)
        guard case .chatSend(_, let body, _, _, let replyTo)? = writes.get().last else { Issue.record("보내기가 없다"); return }
        #expect(body == "저도요" && replyTo == 8)
        #expect(try Self.message(store, 501).reply == serverReply)
        #expect(await store.send("g-a", text: "보통 글", now: Self.at))
        guard case .chatSend(_, _, _, _, let none)? = writes.get().last else { Issue.record("보내기가 없다"); return }
        #expect(none == nil, "답장이 아닌 글에 replyTo 가 실렸다")
    }

    @Test("reply_unavailable: 줄을 걷고 '원래 글에 답할 수 없어요' · false(쓰기 칸이 글을 되돌림) · 띠는 내려간 채 · 사진도 같다")
    func unavailable() async throws {
        let store = Self.store()
        store.writeCall = { _ in .replyUnavailable }
        store.beginReply("g-a", try Self.message(store, 8))
        let before = store.roomMessages["g-a"]?.count ?? 0
        #expect(!(await store.send("g-a", text: "답장", now: Self.at)))
        #expect(store.roomMessages["g-a"]?.count == before, "답할 수 없는 글 줄이 남았다")
        #expect(store.toast == "원래 글에 답할 수 없어요" && store.replyDraft("g-a") == nil)

        store.toast = nil
        store.beginReply("g-a", try Self.message(store, 8))
        store.photoDraft = GroupChatPhotoDraft(id: MessagePhotoPath.newID(), groupID: "g-a",
                                               encoded: MessagePhotoEncoded(data: Data([1, 2, 3]), pixelWidth: 10, pixelHeight: 10),
                                               preview: try RpFx.pixel())
        #expect(!(await store.sendPhotoDraft(groupID: "g-a", caption: "", now: Self.at)))
        #expect(store.toast == "원래 글에 답할 수 없어요" && store.replyDraft("g-a") == nil && store.photoDraft != nil)
    }

    @Test("원글로 올라가기: 불러온 글이면 그 id · 사라진 원글 · 불러온 가장 오래된 글보다 뒤인데 없으면 움직이지 않는다")
    func reveal() async throws {
        let store = Self.store()
        #expect(await store.revealReplyOriginal("g-a", reply: ChatReplyTo(messageID: "9", kind: .text, preview: "x")) == 9)
        #expect(await store.revealReplyOriginal("g-a", reply: ChatReplyTo(messageID: "9", gone: true)) == nil)
        #expect(await store.revealReplyOriginal("g-a", reply: ChatReplyTo(messageID: "13", kind: .text, preview: "x")) == nil)
        #expect(await store.revealReplyOriginal("g-a", reply: ChatReplyTo(messageID: "abc", kind: .text, preview: "x")) == nil)
    }
}

// MARK: - 그룹 동기화(전선 끝까지 — 스텁)

@MainActor
@Suite("답장 — 그룹 동기화: 문 · team_chat_send 본문 · 거절", .serialized)
struct V1027ReplyGroupSyncTests {
    static let page = """
    {"status":"ok","items":[{"message_id":8,"from":{"user_id":"u-dana","display_name":"다나"},"body":"금요일 3시","created_at":"2026-09-17T04:00:00Z"},
                            {"message_id":9,"from":{"user_id":"u-dana","display_name":"다나"},"body":"저도요","created_at":"2026-09-17T05:00:00Z",
                             "reply_to":{"message_id":8,"user_id":"u-dana","name":"다나","mine":false,"kind":"text","preview":"금요일 3시","gone":false}}]}
    """

    private static func boot(reply: String?) throws -> AppBootstrap {
        let field = reply.map { #","chat_reply":\#($0)"# } ?? ""
        return try RpFx.decode(AppBootstrap.self, """
        {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """)
    }

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "chatreply")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func openRoom(_ harness: PushHarness, reply: String? = "true") async throws -> GroupsStore {
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_chat_unread"] = .json(V1020GroupsSyncTests.unread)
            $0["team_chat_page"] = .json(Self.page)
            $0["team_chat_mark_read"] = .json(#"{"status":"ok"}"#)
        }
        sync.apply(try Self.boot(reply: reply))
        #expect(await baseWaitUntil { groups.cards["g-w"] != nil })
        await groups.loadRoom("g-w", markRead: false)
        return groups
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    @Test("문: features.chat_reply 가 그룹 · 1:1 둘 다 연다 · 꺼지면 둘 다 닫힘 · 받은 답장은 문과 상관없이 그린다")
    func gateWiring() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let groups = try await Self.openRoom(harness, reply: nil)
        #expect(!groups.chatReplyOpen && !harness.model.messages.replyGateOpen)
        let replied = try #require(groups.roomMessages["g-w"]?.last)
        let quote = try #require(replied.reply)
        #expect(quote.groupMessageID == 8 && ChatReplyText.label(quote) == "다나님에게 답장")
        harness.model.groupsSync?.apply(try Self.boot(reply: "true"))
        #expect(groups.chatReplyOpen && harness.model.messages.replyGateOpen)
        harness.model.groupsSync?.apply(try Self.boot(reply: "false"))
        #expect(!groups.chatReplyOpen && !harness.model.messages.replyGateOpen)
    }

    @Test("team_chat_send: 답장이면 p_reply_to(숫자) · 아니면 키 없음 · ok 의 reply_to 를 말풍선에 · reply_unavailable 은 줄을 걷는다")
    func sendBodies() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let groups = try await Self.openRoom(harness)
        harness.rpc.mutate {
            $0["team_chat_send"] = .json("""
            {"status":"ok","message_id":20,"created_at":"2026-09-17T05:10:00Z",
             "reply_to":{"message_id":9,"user_id":"u-dana","name":"다나","mine":false,"kind":"text","preview":"저도요","gone":false}}
            """)
        }
        let target = try #require(groups.roomMessages["g-w"]?.last)
        groups.beginReply("g-w", target)
        #expect(await groups.send("g-w", text: "좋아요", now: Date()))
        let sent = try #require(Self.requests(harness, "team_chat_send").last)
        #expect((sent.jsonBody["p_reply_to"] as? NSNumber)?.int64Value == 9 && sent.jsonBody["p_body"] as? String == "좋아요")
        #expect(groups.roomMessages["g-w"]?.first { $0.id == 20 }?.reply?.groupMessageID == 9)

        #expect(await groups.send("g-w", text: "보통 글", now: Date()))
        #expect(Self.requests(harness, "team_chat_send").last?.jsonBody["p_reply_to"] == nil, "답장이 아닌 글에 p_reply_to 키가 실렸다")

        harness.rpc.mutate { $0["team_chat_send"] = .json(#"{"status":"reply_unavailable"}"#) }
        groups.beginReply("g-w", target)
        let count = groups.roomMessages["g-w"]?.count ?? 0
        #expect(!(await groups.send("g-w", text: "늦은 답장", now: Date())))
        #expect(groups.roomMessages["g-w"]?.count == count && groups.toast == ChatReplyText.unavailable)
    }
}

// MARK: - 화면 배선(주석 걷은 소스 계약)

@MainActor
@Suite("답장 — 화면 배선")
struct V1027ReplyWiringTests {
    static let views = "Sources/CheckMobileKit/Messages/ChatReplyViews.swift"
    static let direct = "Sources/CheckMobileKit/Messages/MessagesConversationView.swift"
    static let composer = "Sources/CheckMobileKit/Messages/MessagesComposerView.swift"
    static let group = "Sources/CheckMobileKit/Groups/GroupChatViews.swift"

    @Test("안 B 말풍선 · 띠 · 밝히기 부품: 크기 · 색 · 글이 인계 그대로 · 시제품 데모 코드 없음")
    func parts() throws {
        let code = try RpFx.code(Self.views)
        for needle in [
            "Text(ChatReplyText.label(reply)).font(.caption.weight(.bold)).foregroundStyle(ink).lineLimit(1)",
            "Text(ChatReplyText.preview(reply)).font(.caption).foregroundStyle(ink.opacity(ChatReplyStyle.previewOpacity)).lineLimit(1)",
            "staticletpreviewOpacity:Double=0.68", "staticletdividerOpacity:Double=0.22", "staticletdividerGap:CGFloat=7",
            "guardpress?.isPresenting!=true,reply.canJumpelse{return}", ".chatPressGesture(onLongPress)",
            "structChatReplyBubbleStack:Layout", "letwidest=max(head.width,body.width)",
            ".font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label)", ".font(.footnote).foregroundStyle(MobileTheme.label2)",
            "Image(systemName:\"xmark\").font(.system(size:13,weight:.semibold))", ".frame(width:44,height:40)",
            ".accessibilityLabel(Text(ChatReplyText.cancel))", ".padding(.leading,6)",
            "isMine?MobileTheme.onChatAccentFill:MobileTheme.label", "isMine?MobileTheme.chatAccentFill:MobileTheme.bubbleIn",
        ] {
            #expect(code.contains(needle), "답장 부품에 '\(needle)' 가 없다")
        }
        #expect(!code.contains("Pics1218"), "시제품 데모 코드를 옮겨 왔다")
        let bubble = try RpFx.code(Self.direct)
        #expect(bubble.contains("ifletreply{ChatReplyBubbleStack{ChatReplyBubbleHeader(reply:reply,isMine:isMine,onTap:onTapReply,onLongPress:onLongPress)ChatReplyDivider(isMine:isMine)label}}else{label}"))
    }

    @Test("1:1: [답장] 줄 · 띠 · 원글 누름 → 올라가 1초 밝힘 · 이모티콘 · 사진 위 원글 판 · 보이스오버(머리 + 글 · 동작)")
    func directWiring() throws {
        let code = try RpFx.code(Self.direct)
        for needle in [
            "onStartReply:store.canReply(entry,peerID:peerID)?{store.beginReply(to:entry,peerID:peerID)}:nil",
            "onJumpToReply:{replyJump=ChatReplyJumpRequest(reply:$0)}", ".chatReplyHighlight(highlightedID==entry.id)",
            "guardletid=awaitstore.revealReplyOriginal(request.reply,peerID:peerID),replyJump==requestelse{return}",
            "proxy.scrollTo(id,anchor:.center)", "try?awaitTask.sleep(for:.seconds(ChatReplyRules.highlightSeconds))",
            "canUnsend:onUnsend!=nil,canReply:!isUnsent&&onStartReply!=nil)", "case.reply:returnonStartReply??{}",
            "MessagesBubbleText(text:AingStickerText.preview(for:line.entry.body),isMine:line.entry.isMine,onLongPress:openPress,reply:reply,onTapReply:jumpToReply)",
            "ChatReplyMediaQuote(reply:reply,isMine:line.entry.isMine,onTap:jumpToReply,onLongPress:openPress)",
            "letreplied=reply.map{\"\\(ChatReplyText.spoken($0)),\\(spoken)\"}??spoken",
            "ifletjumpToReply{Button(ChatReplyText.jumpAction,action:jumpToReply)}",
            "MessagesBubbleText(text:AingStickerText.preview(for:item.body),isMine:true,isPending:true,reply:item.reply)",
        ] {
            #expect(code.contains(needle), "1:1 대화에 '\(needle)' 가 없다")
        }
        let composer = try RpFx.code(Self.composer)
        // 〔1.0.28 맑은 유리 A〕 iOS 18 은 입력칸 위 띠 · iOS 26 은 유리 알약 안 위쪽(따로 막대 없음).
        #expect(composer.contains("if!glass,letreply=store.replyDraft(for:peerID){ChatReplyStrip(reply:reply){store.cancelReply(peerID:peerID)}}"))
        #expect(composer.contains("ifletreply=store.replyDraft(for:peerID){ChatReplyStrip(reply:reply){store.cancelReply(peerID:peerID)}.padding(.leading,8)"))
        #expect(composer.contains(".task(id:store.replyFocus){guardletfocus=store.replyFocus,focus.peerID==peerIDelse{return}"))
        #expect(composer.contains("_=editor.textView?.becomeFirstResponder()store.replyFocusHandled()"))
        // 띠는 집중 · 전송 안내 줄보다 위다.
        let strip = try #require(composer.range(of: "ChatReplyStrip(reply:reply)")?.lowerBound)
        let notice = try #require(composer.range(of: "MessagesFocusRules.showsOffAction(")?.lowerBound)
        #expect(strip < notice, "띠가 안내 줄 아래에 섰다")
    }

    @Test("그룹: [답장] 줄 · 받은 답장도 말풍선 안 '○○님에게 답장' · 띠 · 커서 · 올라가기 · 동기화가 문을 넣는다")
    func groupWiring() throws {
        let code = try RpFx.code(Self.group)
        for needle in [
            "groups.canReply(message)?{groups.beginReply(groupID,message)}:nil",
            "onStartReply:replyAction(message),onJumpToReply:{replyJump=ChatReplyJumpRequest(reply:$0)})",
            ".chatReplyHighlight(highlightedID==message.id)",
            "guardletid=awaitgroups.revealReplyOriginal(groupID,reply:request.reply),replyJump==requestelse{return}",
            "if!glass,letreply=groups.replyDraft(groupID){ChatReplyStrip(reply:reply){groups.cancelReply(groupID)}}",
            "ifletreply=groups.replyDraft(groupID){ChatReplyStrip(reply:reply){groups.cancelReply(groupID)}.padding(.leading,8)",
            ".focused($composerFocused)", "composerFocused=true",
            "canUnhide:onUnhide!=nil,canReply:!isUnsent&&onStartReply!=nil)", "case.reply:returnonStartReply??{}",
            "privatevarreply:ChatReplyTo?{isUnsent||message.isHidden?nil:message.reply}",
            "letquote:ChatReplyTo?={ifcase.text=message.kind{returnreply};returnnil}()",
            "onLongPress:onLongPress,reply:quote,onTapReply:onTapReply)",
            "ChatReplyMediaQuote(reply:reply,isMine:message.isMine,onTap:jumpToReply(interactive:interactive),onLongPress:open)",
            "ifletjump=jumpToReply(interactive:true){Button(ChatReplyText.jumpAction,action:jump)}",
        ] {
            #expect(code.contains(needle), "그룹 대화방에 '\(needle)' 가 없다")
        }
        let sync = try RpFx.code("Sources/CheckMobileKit/Groups/GroupsSync.swift")
        #expect(sync.contains("groups.chatReplyOpen=groups.teamChatOpen&&gates.chatReply"))
        #expect(sync.contains("context.links.messages?.replyGateOpen=gates.chatReply"))
        #expect(sync.contains("ifreplyTo!=nil,response?.status==.replyUnavailable{return.replyUnavailable}"))
        #expect(sync.contains("ifreplyTo!=nil,response.status==.replyUnavailable{return.replyUnavailable}"))
    }
}
