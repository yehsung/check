import Foundation

// 계약 §3-6 — 그룹 대화방. legacy 모드면 모든 함수가 not_enabled. 글 id 는 **bigint 정수**(1:1 메시지의 uuid 와 형이 다르다).

/// `team_chat_send` · `team_chat_send_photo`. status: ok·not_member·too_long·not_text·forbidden_word·flood·blackout·suspended·not_enabled(+ invalid_photo).
package struct GroupChatSendResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var messageId: Int64?
    package var createdAt: ServerInstant?
    /// ISO 소수초 함정을 피하는 epoch 칸 — **계약에 없음**(질문 Q33 제안). 있으면 이것을 정본으로 쓴다.
    package var createdEpochMs: Int64?
}

/// `team_chat_page(p_team_id, p_before, p_limit)`. status: ok·not_member. 들어온 뒤 글만 · 30일 안 · 차단 사이 글 빠짐.
package struct GroupChatPage: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [GroupChatMessage]?
    package var next: ServerCursor?
}

package struct GroupChatMessage: Decodable, Equatable, Sendable, Identifiable {
    package let messageId: Int64
    /// 보낸 사람(person__card). 탈퇴했으면 null + `fromDeleted == true` → '탈퇴한 사용자'.
    package var from: PersonCard?
    package var fromDeleted: Bool?
    package var body: String?
    package var photo: GroupChatPhoto?
    package var createdAt: ServerInstant?
    package var createdEpochMs: Int64?
    /// 운영자가 가린 글. body·photo 를 null 로 주는지는 질문 Q33 — 클라는 hidden 이면 본문을 그리지 않는다.
    package var hidden: Bool?
    package var id: Int64 { messageId }
}

/// 사진 칸 모양 미정(질문 Q33). 제안 `{path, width, height}` — 경로로 서명 주소를 받아 GET(SupabaseWorkServicePrivateStorage 길).
package struct GroupChatPhoto: Decodable, Equatable, Sendable {
    package var path: String?
    package var width: Int?
    package var height: Int?
}

/// `team_chat_unread()`. 읽음 표시는 없다 — 안 읽은 수 커서만.
package struct GroupChatUnreadList: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [GroupChatUnreadItem]?
}

package struct GroupChatUnreadItem: Decodable, Equatable, Sendable {
    package let teamId: String
    package var unread: Int?
    /// 내가 볼 수 있는 마지막 글(계약 §13-7 — 들어오기 전 글 · 차단한 사람 글 · 가린 글 제외). 없으면 null.
    package var last: GroupChatLastMessage?
}

/// `team_chat_unread.items[].last` `{message_id, from_display_name, preview, created_at}`(계약 §13-7). 목록 한 줄 미리보기용.
package struct GroupChatLastMessage: Decodable, Equatable, Sendable {
    package var messageId: Int64?
    /// 탈퇴한 사람 글은 서버가 "탈퇴한 사용자"로 준다.
    package var fromDisplayName: String?
    /// 앞 40자. 사진만 있으면 "사진".
    package var preview: String?
    package var createdAt: ServerInstant?
}

// MARK: - 요청 본문

package struct TeamChatSendRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pBody: String
    /// (보낸 사람, id) 유일 = 멱등 재전송 안전. 클라가 uuid 를 만들어 재시도에 같은 값.
    package let pClientMessageId: String
}

/// `team_chat_send_photo(p_team_id, p_photo_path, p_width, p_height, p_client_message_id, p_body default null)`(계약 §13-7 서명 고침).
/// 이름 붙은 인자라 키 순서는 상관없다. `p_body` 는 값이 있을 때만.
package struct TeamChatSendPhotoRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pPhotoPath: String
    package let pWidth: Int
    package let pHeight: Int
    package let pClientMessageId: String
    package var pBody: String?
}

package struct TeamChatPageRequest: Encodable, Sendable {
    package let pTeamId: String
    package var pBefore: Int64?
    package var pLimit: Int?
}

package struct TeamChatMarkReadRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pUpTo: Int64
}

/// 대화방 사진 버킷·경로 규칙(계약 §1 · c:284). 비공개 · 5MB · `<team_id>/<uid>/<uuid>.jpg`(확장자 목록 질문 Q33).
package enum GroupChatPhotoPath {
    package static let bucket = "team-chat-photos"
    package static let maxBytes = 5 * 1024 * 1024

    package static func objectPath(teamID: String, userID: String, fileID: UUID = UUID()) -> String {
        "\(teamID.lowercased())/\(userID.lowercased())/\(fileID.uuidString.lowercased()).jpg"
    }
}
