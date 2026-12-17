import Foundation

// 계약 §3-6 — 그룹 대화방. legacy 모드면 모든 함수가 not_enabled. 글 id 는 **bigint 정수**(1:1 메시지의 uuid 와 형이 다르다).

/// `team_chat_send` · `team_chat_send_photo`. status: ok·not_member·too_long·not_text·forbidden_word·flood·blackout·suspended·not_enabled(+ invalid_photo).
package struct GroupChatSendResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var messageId: Int64?
    package var createdAt: ServerInstant?
    /// ISO 소수초 함정을 피하는 epoch 칸 — **계약에 없음**(질문 Q33 제안). 있으면 이것을 정본으로 쓴다.
    package var createdEpochMs: Int64?
    /// `invalid_photo` 의 사유(G10 · 계약 §13-7) — bad_path · bad_size · missing · rate_limited · used. 옛 서버(G05)는 칸이 없다.
    package var reason: String?
    /// `rate_limited` 일 때 한도가 풀리는 데 남은 초(≥ 1).
    package var retryAfterSeconds: Int?
    /// 〔답장 · 계약 §1〕 ok · duplicate 에 실리는 원글 요약(답장이 아니면 null · 옛 서버는 칸 없음). 너그럽게 읽음 — `reply`.
    package var replyTo: ChatReplyField?

    /// 보낸 글의 원글 요약(없으면 nil).
    package var reply: ChatReplyTo? { replyTo?.value }

    /// 사진 거절 사유(칸이 없으면 nil — 옛 서버).
    package var photoRefusal: GroupChatPhotoRefusal? {
        GroupChatPhotoRefusal(reason: reason, retryAfterSeconds: retryAfterSeconds)
    }
}

/// `invalid_photo` 의 사유(G10 · 계약 §13-7 · server-drafts/notes/g10-notes.md '앱이 쓰는 법'). 상태값은 그대로 `invalid_photo` 다.
package enum GroupChatPhotoRefusal: Equatable, Sendable {
    /// 경로 꼴 · 그룹 · 사람이 틀림 — 같은 사진을 새 이름으로.
    case badPath
    /// 가로세로가 틀림 — 같은 사진을 새 이름으로.
    case badSize
    /// 파일이 없다(한도는 아님) — 같은 이름으로 다시 올린다.
    case missing
    /// 그 그룹 · 내 폴더에 한 시간 올리기 한도(올리기 정책과 같은 셈) — 남은 초 뒤에.
    case rateLimited(retryAfterSeconds: Int)
    /// 다른 글에 이미 붙은 사진 — 새 이름으로.
    case used
    /// 이 판이 모르는 사유.
    case other(String)

    package init?(reason: String?, retryAfterSeconds: Int?) {
        guard let reason, !reason.isEmpty else { return nil }
        switch reason {
        case "bad_path": self = .badPath
        case "bad_size": self = .badSize
        case "missing": self = .missing
        case "rate_limited": self = .rateLimited(retryAfterSeconds: max(1, retryAfterSeconds ?? 60))
        case "used": self = .used
        default: self = .other(reason)
        }
    }
}

/// 대화방 사진 거절 문구(세 기기 같은 글자 — 맥이 먼저 둔다).
package enum GroupChatPhotoText {
    /// 한 시간 올리기 한도. 남은 시간은 분으로 올린다(59초 → 1분). 한도 수(60)는 서버가 바꿀 수 있어 글에 넣지 않는다.
    package static func rateLimited(retryAfterSeconds: Int) -> String {
        let minutes = max(1, (max(1, retryAfterSeconds) + 59) / 60)
        return "한 시간에 보낼 수 있는 사진을 다 보냈어요 · \(minutes)분 뒤에 다시 보내 주세요"
    }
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
    /// 〔12-06 A46 · REACTIONS-HIDE-contract §2-1〕 가린 글(`hidden:true`)을 누가 가렸나 — `leader`(그룹장 · 부그룹장) · `admin`(운영자).
    /// 안 가린 글 · 옛 서버는 nil. 가린 글인데 nil 이거나 모르는 값이면 운영자 가림으로 본다(그룹장이 풀 수 있다고 내세우지 않는 쪽).
    package var hiddenKind: GroupChatHiddenKind?
    /// 이 글에서 부른 자리(멘션 계약 §2 — `body` 기준 UTF-16 · 너그럽게 읽음). 옛 서버 · 칸 없음 = nil.
    package var mentions: GroupChatMentionList?
    /// 이 글이 나를 불렀다(금색 테두리). 너그럽게 읽음.
    package var mentionsMe: GroupChatLenientFlag?
    /// 이모지 반응(REACTIONS-HIDE-contract §2-1 — 늘 배열 · 내 시점 · 차단 사이 빠짐 · 가린 글은 `[]`). 너그럽게 읽음. 옛 서버 · 칸 없음 = nil.
    package var reactions: ChatLenientList<ChatReactionRow>?
    /// 〔답장 · 계약 §2〕 답장이면 원글 요약(내 시점 — 볼 수 없는 원글은 `gone`). 너그럽게 읽음. 옛 서버 · 칸 없음 = nil.
    package var replyTo: ChatReplyField?
    package var id: Int64 { messageId }

    /// 그릴 원글 요약(가린 글은 없음 — 서버도 null 을 준다).
    package var reply: ChatReplyTo? { hidden == true ? nil : replyTo?.value }

    /// 그릴 칩(아는 키 · 표 차례). 가린 글은 없음.
    package var reactionChips: [ChatReactionChip] {
        hidden == true ? [] : ChatReactionRules.chips(reactions?.items ?? [])
    }

    /// 칠할 자리(가린 글은 없음 — 서버도 `[]` 를 준다).
    package var mentionRanges: [GroupChatMention] { hidden == true ? [] : mentions?.items ?? [] }
    /// 나를 부른 글인가(가린 글은 아니다).
    package var callsMe: Bool { hidden != true && mentionsMe?.value == true }
}

/// 〔12-06 A46〕 가린 글의 가린 이(`team_chat__item.hidden_kind`). 서버는 `leader` · `admin` 둘만 준다(`admin_released` 는 안에만 있다).
package struct GroupChatHiddenKind: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let leader = Self(rawValue: "leader")
    package static let admin = Self(rawValue: "admin")
}

/// 〔12-06 A46〕 `team_chat_hide(p_team_id, p_message_id, p_hidden)` 답(계약 §2-6). 상태값: ok · unauthorized · not_enabled · suspended ·
/// forbidden(그룹장 · 부그룹장 아님 · 부그룹장이 그룹장 글) · not_found(그 그룹 글 아님 · 30일 지남) · admin_decided(가리기 — 운영자가 문제없다고 푼 글) ·
/// admin_hidden(풀기 — 운영자가 가린 글) · invalid(아주 옛 글). 이미 그 상태면 ok + `changed:false`(운영자가 이미 가린 글을 가리면 `hidden_kind:'admin'`).
package struct GroupChatHideResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var messageId: Int64?
    package var hidden: Bool?
    package var changed: Bool?
    package var hiddenKind: GroupChatHiddenKind?
}

/// 〔12-06 A46〕 `team_chat_items(p_team_id, p_ids)` 답(계약 §2-5) — 받아 둔 글 다시 읽기. items 는 `team_chat_page` 와 같은 모양 · id 내림차순.
/// **돌려주지 않은 id = 더는 보이지 않는 글**(30일 지남 · 차단 등). 상태값: ok · unauthorized · not_enabled · not_member · invalid(`max_ids`).
package struct GroupChatItemsResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [GroupChatMessage]?
    package var maxIds: Int?

    /// 한 번에 보낼 수 있는 서로 다른 id 수(서버 상한).
    package static let maxIDs = 100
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
    /// 지금 내가 조용한 시간 창에 걸렸는가(G10 · 계약 §13-7 = `quiet_user_active(나)` — 센터 · 사람 · 그룹 창, 사람 단위).
    /// 맥 말풍선은 참이면 띄우지 않는다. 옛 서버(G05)는 칸이 없다 → nil(모른다).
    package var quietHours: Bool?
}

package struct GroupChatUnreadItem: Decodable, Equatable, Sendable {
    package let teamId: String
    package var unread: Int?
    /// 내가 볼 수 있는 마지막 글(계약 §13-7 — 들어오기 전 글 · 차단한 사람 글 · 가린 글 제외). 없으면 null.
    package var last: GroupChatLastMessage?
    /// 이 방 알림을 껐는가(G10 = `chat_muted ∨ notify_muted` — 폰에서 바꾼 끔도 `team_mine` 을 다시 읽지 않고 안다). 옛 서버는 nil.
    package var muted: Bool?
    /// 안 읽은 글 가운데 나를 부른 글 수(멘션 계약 §3 — 방 알림을 꺼도 센다). 옛 서버 · 숫자 아님 = nil.
    package var mentionsUnread: Int?
}

extension GroupChatUnreadItem {
    private enum CodingKeys: String, CodingKey {
        case teamId
        case unread
        case last
        case muted
        case mentionsUnread
    }

    /// `last` 에 `message_id` 가 없으면(빠짐 · null) **마지막 글이 없는 것**으로 읽는다 — 계약 §13-7 의 last 는 글 한 줄이고 글은 id 로 가른다
    /// (말풍선 · 미리보기가 id 없는 줄을 반쯤 쓰지 않게). 안드로이드 판 10 과 같은 판정(11-27 골든 3부 차이 ① 결정). 다른 칸은 지금과 같이 읽는다.
    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamId = try c.decode(String.self, forKey: .teamId)
        unread = try c.decodeIfPresent(Int.self, forKey: .unread)
        last = try c.decodeIfPresent(GroupChatLastMessage.self, forKey: .last).flatMap { $0.messageId == nil ? nil : $0 }
        muted = try c.decodeIfPresent(Bool.self, forKey: .muted)
        mentionsUnread = (try? c.decodeIfPresent(Int.self, forKey: .mentionsUnread)) ?? nil
    }
}

/// `team_chat_unread.items[].last` `{message_id, from_display_name, preview, created_at}`(계약 §13-7). 목록 한 줄 미리보기용.
package struct GroupChatLastMessage: Decodable, Equatable, Sendable {
    /// 모양은 옵셔널로 둔다(따로 읽을 때 깨지지 않게). `team_chat_unread` 목록에서는 이 칸이 없는 last 를 버린다(`GroupChatUnreadItem`).
    package var messageId: Int64?
    /// 탈퇴한 사람 글은 서버가 "탈퇴한 사용자"로 준다.
    package var fromDisplayName: String?
    /// 앞 40자. 사진만 있으면 "사진".
    package var preview: String?
    package var createdAt: ServerInstant?
    /// 보낸 사람 uuid(G10). 탈퇴했으면 null.
    package var fromUserId: String?
    /// 내 글인가(G10 — 다른 기기에서 쓴 내 글도). 옛 서버는 nil → 앱이 이 맥이 보낸 글 id · 별명으로 가른다.
    package var mine: Bool?
    /// 이 마지막 글이 나를 불렀는가(멘션 계약 §3). 너그럽게 읽음.
    package var mentionsMe: GroupChatLenientFlag?
}

// MARK: - 요청 본문

package struct TeamChatSendRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pBody: String
    /// (보낸 사람, id) 유일 = 멱등 재전송 안전. 클라가 uuid 를 만들어 재시도에 같은 값.
    package let pClientMessageId: String
    /// 부른 그룹원 id(멘션 계약 §1 — 서로 다른 10개까지). **고른 사람이 없으면 nil → 키째 빠진다**(옛 바이트 그대로).
    package var pMentions: [String]? = nil
    /// 〔답장 · 계약 §1〕 원글 id(그룹 글 숫자). **답장이 아니면 nil → 키째 빠진다**(옛 바이트 그대로).
    package var pReplyTo: Int64? = nil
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
    /// 〔답장 · 계약 §1〕 원글 id(그룹 글 숫자). 답장이 아니면 nil → 키째 빠진다.
    package var pReplyTo: Int64? = nil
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

/// 〔12-06 A46〕 `team_chat_hide` — `p_hidden` true 가리기 · false 다시 보이기.
package struct TeamChatHideRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pMessageId: Int64
    package let pHidden: Bool
}

/// 〔12-06 A46〕 `team_chat_items` — 서로 다른 id 100개까지.
package struct TeamChatItemsRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pIds: [Int64]
}

/// 대화방 사진 버킷·경로 규칙(계약 §1 · c:284). 비공개 · 5MB · `<team_id>/<uid>/<uuid>.jpg`(확장자 목록 질문 Q33).
package enum GroupChatPhotoPath {
    package static let bucket = "team-chat-photos"
    package static let maxBytes = 5 * 1024 * 1024

    package static func objectPath(teamID: String, userID: String, fileID: UUID = UUID()) -> String {
        "\(teamID.lowercased())/\(userID.lowercased())/\(fileID.uuidString.lowercased()).jpg"
    }
}
