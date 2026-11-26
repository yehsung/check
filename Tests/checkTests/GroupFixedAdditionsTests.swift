import Foundation
import Testing
@testable import check
@testable import CheckCore

// 계약 판 1 §13-7 '고정 뒤 더함'(11-26) 칸을 서비스와 같은 디코더로 읽는다 — team_mine `requests_out` · `invite_by_members`,
// team_chat_unread `last`, team_chat_send_photo 서명 고침. 칸 더하기라 옛 응답(칸 없음)도 그대로 읽혀야 한다.

@Suite struct GroupFixedAdditionsTests {
    static var decoder: JSONDecoder { let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d }
    static var encoder: JSONEncoder { let e = JSONEncoder(); e.keyEncodingStrategy = .convertToSnakeCase; e.outputFormatting = .sortedKeys; return e }

    @Test("team_mine — requests_out · invite_by_members(§13-7) · 옛 응답은 빈 목록")
    func teamMineAdditions() throws {
        let list = try Self.decoder.decode(GroupList.self, from: Data("""
        {"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"우리","role":"member","invite_by_members":true,
          "invite":{"code":"ABCD","link":"https://aing-check.vercel.app/g/ABCD","expires_at":null,"max_uses":null,"uses":0}}],
         "requests_out":[{"request_id":"r1","team_id":"t9","name":"기다리는 그룹","created_at":"2026-12-01T00:00:00.123456+00:00"}]}
        """.utf8))
        #expect(list.groups.first?.inviteByMembers == true)
        #expect(list.pendingOutgoing.map(\.requestId) == ["r1"])
        #expect(list.pendingOutgoing.first?.teamId == "t9" && list.pendingOutgoing.first?.createdAt?.date != nil)
        let legacy = try Self.decoder.decode(GroupList.self, from: Data(#"{"status":"ok","mode":"legacy","teams":[],"requests_out":[]}"#.utf8))
        #expect(legacy.pendingOutgoing.isEmpty)
        let old = try Self.decoder.decode(GroupList.self, from: Data(#"{"status":"ok","mode":"legacy","teams":[{"team_id":"t1"}]}"#.utf8))
        #expect(old.requestsOut == nil && old.pendingOutgoing.isEmpty && old.groups.first?.inviteByMembers == nil)
    }

    @Test("team_chat_unread — 줄마다 last(§13-7) · null 도 읽는다")
    func chatUnreadLast() throws {
        let unread = try Self.decoder.decode(GroupChatUnreadList.self, from: Data("""
        {"status":"ok","items":[{"team_id":"t1","unread":3,"last":{"message_id":42,"from_display_name":"탈퇴한 사용자","preview":"사진","created_at":"2026-12-01T00:00:00Z"}},
                                 {"team_id":"t2","unread":0,"last":null}]}
        """.utf8))
        #expect(unread.items?.first?.last?.messageId == 42)
        #expect(unread.items?.first?.last?.fromDisplayName == "탈퇴한 사용자" && unread.items?.first?.last?.preview == "사진")
        #expect(unread.items?.last?.last == nil)
    }

    @Test("team_chat_send_photo 본문 — §13-7 서명 키 · p_body 는 값이 있을 때만 · 서비스 이름")
    func sendPhoto() async throws {
        // 경로의 '/' 는 JSONEncoder 가 '\/' 로 적는다(같은 JSON) — 바이트 비교라 글자에 '/' 가 없는 경로로 잰다.
        let bare = TeamChatSendPhotoRequest(pTeamId: "t", pPhotoPath: "x.jpg", pWidth: 640, pHeight: 480, pClientMessageId: "c")
        #expect(String(decoding: try Self.encoder.encode(bare), as: UTF8.self)
                == #"{"p_client_message_id":"c","p_height":480,"p_photo_path":"x.jpg","p_team_id":"t","p_width":640}"#)
        let host = "gf-chat-photo"
        GomokuStubProtocol.register(host: host) { _, _, _ in .init(body: #"{"status":"not_enabled"}"#) }
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon", session: GomokuStubProtocol.session(),
                                          clientIdentity: nil)
        let sent = try await service.sendGroupChatPhoto(accessToken: "t", teamID: "t", photoPath: "t/u/x.jpg", width: 640, height: 480,
                                                        body: "보세요", clientMessageID: "c")
        #expect(sent?.status == .notEnabled, "legacy 는 not_enabled 를 그대로 돌려준다(§13-6 A)")
        let call = try #require(GomokuStubProtocol.calls(host: host, rpc: "team_chat_send_photo").first)
        #expect(Set(call.json.keys) == ["p_team_id", "p_photo_path", "p_width", "p_height", "p_client_message_id", "p_body"])
    }
}
