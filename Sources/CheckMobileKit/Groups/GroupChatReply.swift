import CheckCore
import Foundation

// 〔답장 · 대표 #d_dOJcVk1DWG3P "카톡식"〕 그룹 대화방 답장 — 메뉴 [답장] → 쓰기 칸 위 띠 → 보내기에 `p_reply_to` → 안 B 말풍선.
// 글 · 판정은 공용 `ChatReplyText` · `ChatReplyRules`(맥 · 안드로이드와 한 벌). 보내기 · 거절 갈래는 `GroupsStore.deliver` · `sendPhotoDraft`.

@MainActor
extension GroupsStore {
    /// [답장]을 세울 글 — 문(`chatReplyOpen`) · 서버에 닿은 글(보내는 중 · 실패 아님) · 가린 글 · 지운 글 자리표가 아니다.
    package func canReply(_ message: GroupChatMessageState) -> Bool {
        ChatReplyRules.canReply(gateOpen: chatReplyOpen, delivered: message.id > 0 && !message.isPending && !message.sendFailed,
                                isPlaceholder: Self.isUnsentPlaceholder(message), isHidden: message.isHidden)
    }

    /// 이 방의 띠(문이 닫혔으면 없음).
    package func replyDraft(_ groupID: String) -> ChatReplyTo? {
        chatReplyOpen ? replyDrafts[groupID] : nil
    }

    /// 메뉴 [답장] — 띠를 이 글로 건다(다른 글에 또 누르면 바꾼다) · 쓰기 칸에 커서를 둔다.
    package func beginReply(_ groupID: String, _ message: GroupChatMessageState) {
        guard canReply(message), let quote = Self.replyQuote(message, me: currentUserID()) else { return }
        replyDrafts[groupID] = quote
        replyFocusSerial += 1
    }

    /// 띠 ✕ — 띠만 내린다(쓰던 글은 그대로 · 보통 글로 보낸다).
    package func cancelReply(_ groupID: String) {
        replyDrafts[groupID] = nil
    }

    /// 보낼 때 띠를 가져가고 내린다(문이 닫혔으면 띠만 내리고 보통 글).
    func takeReplyDraft(_ groupID: String) -> ChatReplyTo? {
        let reply = replyDraft(groupID)
        if replyDrafts[groupID] != nil { replyDrafts[groupID] = nil }
        return reply
    }

    /// 글 → 원글 요약(띠 · 보내는 중 말풍선). 라벨은 원글 쓴 사람 기준 — 내 글 '나에게 답장' · 남 '○○님에게 답장' · 탈퇴 '탈퇴한 사용자에게 답장'.
    package static func replyQuote(_ message: GroupChatMessageState, me: String?) -> ChatReplyTo? {
        let body: String
        let hasPhoto: Bool
        switch message.kind {
        case .text(let raw): (body, hasPhoto) = (raw, false)
        case .photo(_, let caption): (body, hasPhoto) = (caption ?? "", true)
        case .hiddenByOperator, .hiddenByLeader: return nil
        }
        return ChatReplyRules.quote(messageID: String(message.id), userID: message.isMine ? me : message.senderID,
                                    name: message.isMine ? nil : message.senderName, mine: message.isMine, body: body, hasPhoto: hasPhoto)
    }

    /// 원글로 올라가기 — 불러온 글에 있으면 그 id. 없으면 앞 쪽을 상한(`ChatReplyRules.jumpPageLimit`)까지 불러 본다.
    /// 글 id 는 늘어나기만 하므로 불러온 가장 오래된 글이 원글보다 앞이면(그런데 없으면) 볼 수 없는 글이다 — 더 부르지 않는다.
    /// 사라진 원글(`gone`) · id 없음 · 못 찾음 = nil(움직이지 않는다).
    package func revealReplyOriginal(_ groupID: String, reply: ChatReplyTo) async -> Int64? {
        guard reply.canJump, let target = reply.groupMessageID else { return nil }
        func found() -> Bool { roomMessages[groupID]?.contains { $0.id == target } == true }
        if found() { return target }
        for _ in 0..<ChatReplyRules.jumpPageLimit {
            guard roomHasMore.contains(groupID), !roomOlderLoading.contains(groupID) else { return nil }
            if let oldest = roomMessages[groupID]?.map(\.id).filter({ $0 > 0 }).min(), oldest < target { return nil }
            let before = roomMessages[groupID]?.count ?? 0
            await loadOlder(groupID)
            if found() { return target }
            if (roomMessages[groupID]?.count ?? 0) <= before { return nil }
        }
        return nil
    }
}
