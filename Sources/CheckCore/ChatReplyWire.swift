import Foundation

// 〔답장하기 · 계약 CONTRACT-reply-server §2〕 읽기의 `reply_to` — 답장이면 원글 요약, 아니면 null.
// 실리는 곳: 1:1 `message_page` · `message_history_with_pokes`(마지막 칸 — 찌르기 줄은 null) · 그룹 `team_chat_page` · `team_chat_items`
// (글마다) · 네 보내기의 ok · duplicate 응답. **실리지 않는 곳**: `message_history` · `message_history_with_reads` · `take_pokes`.
// 옛 서버는 칸이 없다(nil = 보통 글). 칸이 깨졌거나 객체가 아니면 그 칸만 nil 이다 — 줄 · 응답 전체를 버리지 않는다.
// 맥 · 아이폰이 같은 디코더(서비스의 스네이크 → 카멜)를 탄다. 스네이크 그대로 와도 읽는다.

/// 원글 종류(`text` · `photo` · `sticker`). 모르는 값도 디코드된다(미리보기 규칙은 `ChatReplyText.preview`).
package nonisolated struct ChatReplyKind: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let text = Self(rawValue: "text")
    package static let photo = Self(rawValue: "photo")
    package static let sticker = Self(rawValue: "sticker")
}

/// `reply_to` 한 개 `{message_id, user_id, name, mine, kind, preview, gone}`.
package nonisolated struct ChatReplyTo: Decodable, Equatable, Sendable {
    /// 원글 id — 1:1 은 uuid, 그룹은 숫자(글자로 쥔다 · `groupMessageID`). 없으면 올라가기를 못 한다.
    package var messageID: String?
    /// 원글 쓴 사람(탈퇴면 nil).
    package var userID: String?
    /// 원글 쓴 사람 이름(탈퇴면 nil → '탈퇴한 사용자에게 답장').
    package var name: String?
    /// 원글이 **지금 보는 사람**의 글인가('나에게 답장').
    package var mine: Bool
    package var kind: ChatReplyKind?
    /// 서버가 한 줄로 줄이고 80자에서 자른 글(사진 설명 · 이모티콘 이름 글). gone 이면 nil.
    package var preview: String?
    /// 원글이 사라졌다(30일 · 지운 글 · 가린 글 · 그룹에서 볼 수 없는 글) — '지난 메시지예요' · 올라가기 없음.
    package var gone: Bool

    package init(messageID: String?, userID: String? = nil, name: String? = nil, mine: Bool = false,
                 kind: ChatReplyKind? = nil, preview: String? = nil, gone: Bool = false) {
        self.messageID = messageID
        self.userID = userID
        self.name = name
        self.mine = mine
        self.kind = kind
        self.preview = preview
        self.gone = gone
    }

    /// 그룹 원글 id(숫자). 1:1(uuid)이면 nil.
    package var groupMessageID: Int64? { messageID.flatMap { Int64($0) } }

    /// 원글로 올라갈 수 있나 — 사라지지 않았고 id 가 있다(계약 §2 '원래 글로 올라가기').
    package var canJump: Bool { !gone && !(messageID ?? "").isEmpty }

    private struct Key: CodingKey {
        let stringValue: String
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.stringValue = stringValue }
        var intValue: Int? { nil }
        init?(intValue: Int) { nil }
    }

    /// 객체가 아니면 던진다(`ChatReplyField` 가 그 칸만 nil 로 접는다). 칸마다 따로 · 너그럽게 읽는다.
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        /// 카멜(서비스 디코더) · 스네이크(그대로 읽는 디코더) 둘 다.
        func key(_ camel: String, _ snake: String) -> Key { c.contains(Key(camel)) ? Key(camel) : Key(snake) }
        func text(_ key: Key) -> String? {
            guard let value = (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : value
        }
        func flag(_ key: Key) -> Bool { ((try? c.decodeIfPresent(Bool.self, forKey: key)) ?? nil) ?? false }
        let idKey = key("messageId", "message_id")
        if let whole = (try? c.decodeIfPresent(Int64.self, forKey: idKey)) ?? nil {
            messageID = String(whole)
        } else {
            messageID = text(idKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        userID = text(key("userId", "user_id"))
        name = text(Key("name"))
        mine = flag(Key("mine"))
        kind = text(Key("kind")).map { ChatReplyKind(rawValue: $0.trimmingCharacters(in: .whitespaces).lowercased()) }
        gone = flag(Key("gone"))
        preview = gone ? nil : text(Key("preview"))
    }
}

/// 너그러운 `reply_to` 칸 — 객체가 아니거나 깨졌으면 nil(그 글 하나 · 응답 전체를 버리지 않는다). 합성 디코더를 쓰는 모델(그룹 글 · 보내기 답)이 쓴다.
package nonisolated struct ChatReplyField: Decodable, Equatable, Sendable {
    package var value: ChatReplyTo?

    package init(_ value: ChatReplyTo?) { self.value = value }

    package init(from decoder: any Decoder) throws {
        value = try? ChatReplyTo(from: decoder)
    }
}
