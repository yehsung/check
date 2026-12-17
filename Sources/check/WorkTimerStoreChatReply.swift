import CheckCore
import Foundation

// MARK: - 답장하기(카톡식) — 맥 1:1 대화 · 그룹 대화방 (12-18 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)")
//
// 글 · 판정 · 전선은 공용 코어(`ChatReplyText` · `ChatReplyRules` · `ChatReplyTo` — 아이폰 00e31ea13 · f8d26f93b 를 그대로 가져옴).
// 서버 계약: .claude/mobile-dev-1217/reply-1218/CONTRACT-reply-server.md
// - 말풍선 메뉴 맨 위 [답장] → 쓰기 칸 바로 위 띠('○○님에게 답장' / 원래 글 한 줄 / ✕) → 보내기에 `p_reply_to`.
// - 문: `features.chat_reply`(group 모드 ∧ 참). 닫혀 있으면 [답장] · 띠가 서지 않는다. 받은 답장 말풍선은 문과 상관없이 그린다.
// - `reply_unavailable`: 글이 들어가지 않는다 — 띠를 내리고, 쓴 글은 입력칸에 그대로, '원래 글에 답할 수 없어요'. 다시 보내면 보통 글.
//   그 밖의 실패는 띠도 남는다(다시 보내면 다시 답장).

/// 쓰기 칸 위에 선 답장 하나. `scope` = 1:1 은 상대 id, 그룹은 그룹 id — 다른 대화로 옮기면 띠가 안 보인다(돌아오면 다시 보인다).
struct ChatReplyDraft: Equatable {
    let scope: String
    let quote: ChatReplyTo
}

@MainActor
extension WorkTimerStore {
    /// [답장] 문(`features.chat_reply` — group 모드 ∧ 참). 반응 문과 같은 길로 읽는다.
    var chatReplyGateOpen: Bool { GroupGates(bootstrap: appBootstrap).chatReply }

    // MARK: 1:1

    /// 이 말풍선에 [답장]을 세우는가 — 문 · 서버에 닿은 글(id 있음) · 지금 연 대화 · 보낼 수 있는 상대.
    func canReplyToMessage(_ entry: MessageHistoryEntry) -> Bool {
        guard chatReplyGateOpen, session != nil, !entry.id.isEmpty,
              let peer = selectedMessagePeerID, entry.peerUserID == peer else { return false }
        return ChatReplyRules.canReply(gateOpen: true, delivered: true, isPlaceholder: false)
    }

    func startMessageReply(to entry: MessageHistoryEntry) {
        guard canReplyToMessage(entry) else { return }
        let quote = ChatReplyRules.quote(messageID: entry.id, userID: entry.isMine ? session?.userID : entry.peerUserID,
                                         name: entry.isMine ? nil : entry.peerName, mine: entry.isMine,
                                         body: entry.body, hasPhoto: entry.photo != nil)
        messageReply = ChatReplyDraft(scope: entry.peerUserID, quote: quote)
        messageNotice = nil
    }

    func cancelMessageReply() { messageReply = nil }

    /// 지금 연 1:1 대화의 띠(다른 사람 대화의 띠는 숨는다).
    var shownMessageReply: ChatReplyDraft? {
        guard let reply = messageReply, reply.scope == selectedMessagePeerID else { return nil }
        return reply
    }

    /// 보내기에 실을 원글 id — 그 사람에게 보내는 글일 때만.
    func messageReplyID(for peer: String) -> String? {
        guard let reply = messageReply, reply.scope == peer else { return nil }
        return reply.quote.messageID
    }

    /// 보내기 답을 받은 뒤 — `reply_unavailable` 이면 띠를 내리고 한 줄을 띄우고 true(이 답은 여기서 끝).
    /// 성공이면 그 답장의 띠를 내린다(그사이 다른 글에 [답장]을 다시 눌렀으면 그 띠는 둔다).
    func settleMessageReply(status: String, sentReplyID: String?, peer: String) -> Bool {
        if ChatReplyRules.isUnavailable(status) {
            if messageReply?.scope == peer { messageReply = nil }
            messageNotice = ChatReplyText.unavailable
            return true
        }
        if status == "ok", let sentReplyID, messageReply?.scope == peer, messageReply?.quote.messageID == sentReplyID {
            messageReply = nil
        }
        return false
    }

    // MARK: 그룹 대화방

    func canReplyToGroupChat(_ message: GroupChatMessage) -> Bool {
        guard chatReplyGateOpen, session != nil, currentTeamID != nil, message.messageId > 0 else { return false }
        return ChatReplyRules.canReply(gateOpen: true, delivered: true, isPlaceholder: false, isHidden: message.hidden == true)
    }

    func startGroupChatReply(to message: GroupChatMessage) {
        guard canReplyToGroupChat(message), let teamID = currentTeamID else { return }
        let mine = message.from?.userId != nil && message.from?.userId == session?.userID
        let quote = ChatReplyRules.quote(messageID: String(message.messageId), userID: message.from?.userId,
                                         name: message.fromDeleted == true ? nil : message.from?.displayName,
                                         mine: mine, body: message.body ?? "", hasPhoto: message.photo != nil)
        groupChatReply = ChatReplyDraft(scope: teamID, quote: quote)
        groupChat.notice = nil
    }

    func cancelGroupChatReply() { groupChatReply = nil }

    var shownGroupChatReply: ChatReplyDraft? {
        guard let reply = groupChatReply, reply.scope == currentTeamID else { return nil }
        return reply
    }

    func groupChatReplyID(for teamID: String) -> Int64? {
        guard let reply = groupChatReply, reply.scope == teamID else { return nil }
        return reply.quote.messageID.flatMap { Int64($0) }
    }

    /// 그룹 보내기 답 — 1:1 `settleMessageReply` 와 같은 규칙.
    func settleGroupChatReply(status: RPCStatus, sentReplyID: Int64?, teamID: String) -> Bool {
        if status == .replyUnavailable {
            if groupChatReply?.scope == teamID { groupChatReply = nil }
            groupChat.notice = ChatReplyText.unavailable
            return true
        }
        if status == .ok, let sentReplyID, groupChatReply?.scope == teamID, groupChatReply?.quote.messageID == String(sentReplyID) {
            groupChatReply = nil
        }
        return false
    }
}
