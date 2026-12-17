import CheckCore
import Foundation

// 〔답장 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)"〕 1:1 대화 답장 — 메뉴 [답장] → 쓰기 칸 위 띠 → 보내기에 `p_reply_to` → 안 B 말풍선.
// 글 · 판정은 공용 `ChatReplyText` · `ChatReplyRules`(맥 · 안드로이드와 한 벌). 보내기 · 거절 갈래는 `performSend` · `sendPhotoDraft`.
// 원글 요약(`MessageHistoryEntry.replyTo`)은 읽을 때마다 서버가 원글에서 꺼낸 값이다 — 이 스토어는 띠(보내기 전)만 쥔다.

/// 쓰기 칸 커서 부탁(상대 · 번호 — [답장]을 누를 때마다 번호가 오른다).
package struct MessagesReplyFocus: Equatable, Sendable {
    package let peerID: String
    package let serial: Int
}

@MainActor
extension MessagesStore {
    /// [답장]을 세울 말 — 문(`replyGateOpen`) · 지운 글 자리표가 아니다 · 이 상대에게 아직 보낼 수 있다(탈퇴 · 읽기만이면 없음).
    /// 말풍선 줄은 서버에 닿은 말뿐이다(보내는 중 · 실패는 자리 말풍선 — 메뉴가 없다). 확성기 줄은 대화에 서지 않고 찌르기는 말풍선이 아니다.
    package func canReply(_ entry: MessageHistoryEntry, peerID: String) -> Bool {
        ChatReplyRules.canReply(gateOpen: replyGateOpen, delivered: true, isPlaceholder: isUnsentPlaceholder(entry))
            && readOnlyBlock(for: peerID) == nil
    }

    /// 이 상대의 띠(문이 닫혔으면 없음).
    package func replyDraft(for peerID: String) -> ChatReplyTo? {
        replyGateOpen ? replyDrafts[peerID] : nil
    }

    /// 메뉴 [답장] — 띠를 이 말로 건다(다른 말에 또 누르면 바꾼다) · 쓰기 칸에 커서를 둔다.
    package func beginReply(to entry: MessageHistoryEntry, peerID: String) {
        guard canReply(entry, peerID: peerID) else { return }
        replyDrafts[peerID] = Self.replyQuote(entry, me: context.gomokuHost.session?.userID)
        replyFocus = MessagesReplyFocus(peerID: peerID, serial: (replyFocus?.serial ?? 0) + 1)
    }

    /// 띠 ✕ — 띠만 내린다(쓰던 글은 그대로 · 보통 글로 보낸다).
    package func cancelReply(peerID: String) {
        replyDrafts[peerID] = nil
    }

    /// 쓰기 칸이 커서를 뒀다(대화에 다시 들어와도 또 올리지 않게).
    package func replyFocusHandled() {
        replyFocus = nil
    }

    /// 보낼 때 띠를 가져가고 내린다(문이 닫혔으면 띠만 내리고 보통 글).
    func takeReplyDraft(for peerID: String) -> ChatReplyTo? {
        let reply = replyDraft(for: peerID)
        if replyDrafts[peerID] != nil { replyDrafts[peerID] = nil }
        return reply
    }

    /// 말 → 원글 요약(띠 · 자리 말풍선). 라벨은 원글 쓴 사람 기준 — 내 말 '나에게 답장' · 상대 '○○님에게 답장'.
    package static func replyQuote(_ entry: MessageHistoryEntry, me: String?) -> ChatReplyTo {
        let hasPhoto = entry.photo != nil
        return ChatReplyRules.quote(
            messageID: entry.id,
            userID: entry.isMine ? me : entry.peerUserID,
            name: entry.isMine || entry.peerDeleted == true ? nil : entry.peerName,
            mine: entry.isMine,
            body: hasPhoto ? (entry.photoCaption ?? "") : entry.body,
            hasPhoto: hasPhoto
        )
    }

    /// 원글로 올라가기 — 대화에 있으면 그 말 id. 없으면 지난 쪽을 상한(`ChatReplyRules.jumpPageLimit`)까지 불러 본다.
    /// 사라진 원글(`gone`) · id 없음 · 못 찾음 · 더 부를 수 없음 = nil(움직이지 않는다).
    package func revealReplyOriginal(_ reply: ChatReplyTo, peerID: String) async -> String? {
        guard reply.canJump, let target = reply.messageID?.lowercased() else { return nil }
        func found() -> String? { conversationMessages(for: peerID).first { $0.id.lowercased() == target }?.id }
        if let id = found() { return id }
        for _ in 0..<ChatReplyRules.jumpPageLimit {
            guard let state = olderRowState(for: peerID), state == .button || state == .failed else { return nil }
            await performLoadOlderMessages(peerID: peerID)
            if let id = found() { return id }
            // 끝 · 실패 · 함수 없음이면 그친다(실패를 거듭 묻지 않는다).
            if olderRowState(for: peerID) != .button { return nil }
        }
        return nil
    }
}
