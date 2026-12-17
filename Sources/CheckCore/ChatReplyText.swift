import Foundation

// 〔답장하기 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)으로 만들기"〕 세 기기(아이폰 · 맥 · 안드로이드) 같은 글 · 같은 판정.
// - 서버 계약: `mobile-dev-1217/reply-1218/CONTRACT-reply-server.md`(보내기 `p_reply_to` · 읽기 `reply_to` · `reply_unavailable`).
// - 모양 · 글: `pics-1218/HANDOFF-pics-1218.md` '## 답장' 의 **안 B**(말풍선 안 윗부분). 안 A 는 버린 안이다.
// - 문: `app__features.chat_reply`(group 모드 ∧ `app_config.chat_reply_on` — `GroupGates.chatReply`). 참일 때만 [답장] 메뉴 · 띠를 세운다.
//   읽기의 `reply_to` 는 문과 상관없이 그린다(꺼져 있으면 새로 생기지 않을 뿐이다 — 계약 §0).
// - 원글 요약은 **읽을 때마다 서버가 원글에서 꺼낸다** — 기기는 `reply_to` 를 오래 저장하지 않는다(계약 §2).

/// 답장 글(세 기기 같은 글 — 인계 '## 답장' 글 표 · 계약 §1 · §2).
package nonisolated enum ChatReplyText {
    /// 메뉴 카드 맨 위 줄 · 보이스오버 동작.
    package static let action = "답장"
    /// 메뉴 줄 그림(SF Symbols — 안드로이드 Material `Reply`).
    package static let symbol = "arrowshape.turn.up.left"
    /// 띠 ✕ 화면 읽기.
    package static let cancel = "답장 그만두기"
    /// 원글이 사라짐(`gone` — 30일 지남 · 지운 글 · 가린 글 · 그룹에서 볼 수 없는 글).
    package static let gone = "지난 메시지예요"
    /// 원글이 사진이고 설명이 없다.
    package static let photo = "사진"
    /// 원글이 내 글이다(`mine` — 지금 보는 사람 기준).
    package static let toMe = "나에게 답장"
    /// 원글 쓴 사람의 이름이 없다(탈퇴 — `name` null).
    package static let deletedName = "탈퇴한 사용자"
    /// `reply_unavailable` — 원래 글에 답할 수 없다(글은 보내지 않았다 · 띠를 거두고 쓴 글은 그대로).
    package static let unavailable = "원래 글에 답할 수 없어요"
    /// 보이스오버 동작 — 원글로 올라가기(손가락은 말풍선 윗부분을 누른다).
    package static let jumpAction = "원래 글 보기"

    /// 라벨 — 늘 **원글 쓴 사람** 기준: 내 글 '나에게 답장' · 남 '○○님에게 답장' · 이름 없음(탈퇴) '탈퇴한 사용자에게 답장'.
    package static func label(mine: Bool, name: String?) -> String {
        if mine { return toMe }
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return "\(deletedName)에게 답장" }
        return "\(name)님에게 답장"
    }

    package static func label(_ reply: ChatReplyTo) -> String { label(mine: reply.mine, name: reply.name) }

    /// 원글 한 줄(계약 §2 '미리보기 한 줄'):
    /// - `gone` → '지난 메시지예요'
    /// - 사진 → 설명이 있으면 그 글 · 없으면 '사진'
    /// - 이모티콘 → 서버 미리보기 글(예 '아잉이 기쁨') · 글 → 서버가 한 줄로 줄인 글(기기는 한 줄 말줄임만)
    /// - 모르는 종류 · 빈 미리보기 → 글이 있으면 그 글, 없으면 '지난 메시지예요'(옛 서버 · 새 종류도 안전한 한 줄).
    package static func preview(_ reply: ChatReplyTo) -> String {
        if reply.gone { return gone }
        let text = reply.preview.map(ChatReplyRules.oneLine).flatMap { $0.isEmpty ? nil : $0 }
        if reply.kind == .photo { return text ?? photo }
        return text ?? gone
    }

    /// 보이스오버 앞머리 '○○님에게 답장, 원글 한 줄' — 말풍선 줄 라벨이 이 뒤에 답장 글을 잇는다.
    package static func spoken(_ reply: ChatReplyTo) -> String { "\(label(reply)), \(preview(reply))" }
}

/// 답장 판정(순수 — 세 기기 같다).
package nonisolated enum ChatReplyRules {
    /// 서버가 원글 미리보기를 자르는 길이(계약 §2). 기기가 원글을 손에 쥐고 짓는 요약(띠 · 보내는 중 말풍선)도 같은 길이로 자른다.
    package static let previewLimit = 80
    /// 원글로 올라가려고 앞 쪽을 더 불러오는 상한(쪽 수 — 한 쪽 50줄). 그 안에 없으면 움직이지 않는다.
    /// **0 — 서버 계약 §2 '목록에 없으면(더 오래된 쪽) 움직이지 않는다. 더 불러오기는 하지 않는다'**(세 기기 같게).
    package static let jumpPageLimit = 0
    /// 원글을 밝히는 시간(초).
    package static let highlightSeconds: TimeInterval = 1

    /// [답장]을 세울 글: 문이 열렸다 · 서버에 닿은 글(보내는 중 · 실패한 자리 말풍선이 아니다) · 지운 글 자리표가 아니다 · 가린 글이 아니다.
    /// 확성기 · 운영자 글 · 찌르기 줄은 말풍선이 아니라 부르는 쪽이 넘기지 않는다(1:1 이력엔 없고, 그룹은 가린 글이 자리표 갈래다).
    package static func canReply(gateOpen: Bool, delivered: Bool, isPlaceholder: Bool, isHidden: Bool = false) -> Bool {
        gateOpen && delivered && !isPlaceholder && !isHidden
    }

    /// 한 줄로 — 줄바꿈 · 겹친 빈칸을 한 칸으로 줄이고 앞뒤를 걷는다(서버 미리보기와 같은 규칙 · 자르기는 `quote` 가 한다).
    package static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    /// 기기가 쥔 원글로 짓는 요약 — 띠와 보내는 중 말풍선에 쓴다(서버 `reply_to` 와 같은 모양 · 같은 글). 보낸 뒤에는 서버가 준 값이 이긴다.
    /// - Parameters:
    ///   - messageID: 원글 id(1:1 uuid · 그룹 숫자를 글자로).
    ///   - body: 원글 본문(이모티콘은 토큰째 · 사진이면 설명 — 없으면 빈 글).
    ///   - hasPhoto: 사진 글인가.
    package static func quote(messageID: String, userID: String?, name: String?, mine: Bool, body: String, hasPhoto: Bool) -> ChatReplyTo {
        let line = oneLine(body)
        let kind: ChatReplyKind
        let preview: String?
        if hasPhoto {
            kind = .photo
            preview = line.isEmpty ? nil : String(line.prefix(previewLimit))
        } else if AingSticker.parse(body.trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
            kind = .sticker
            preview = AingStickerText.preview(for: body.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            kind = .text
            preview = String(line.prefix(previewLimit))
        }
        return ChatReplyTo(messageID: messageID, userID: userID, name: name, mine: mine, kind: kind, preview: preview, gone: false)
    }

    /// 보내기 답이 '원래 글에 답할 수 없음'인가(`reply_unavailable` — 글은 들어가지 않았다).
    package static func isUnavailable(_ status: String?) -> Bool { status == RPCStatus.replyUnavailable.rawValue }
}

extension RPCStatus {
    /// 〔답장〕 원글에 답할 수 없다(다른 대화 · 30일 지남 · 확성기 · 운영자 · 지운 글 · 가린 글 · 그룹에서 볼 수 없는 글). 글을 보내지 않았다.
    package static let replyUnavailable = Self(rawValue: "reply_unavailable")
}
