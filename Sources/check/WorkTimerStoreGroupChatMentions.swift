import CheckCore
import Foundation

// 그룹 대화방 '@이름' 부르기 — 맥 스토어(0.4.5 · 애플 기기 가운데 처음).
// 대표 결재 #d_KTgASmLvh9MM "추천안대로 만들기" · 서버 계약 .claude/chat-asks-1206/server/MENTION-contract.md(운영 12-06 02:43).
// 규칙 · 글자는 공용 `GroupChatMentionRules` · `GroupChatMentionText`(안드로이드 판 13 과 같은 답). 화면은 `CheckGroupChatMentionViews.swift`.
//
// 맥이 안드로이드와 다른 곳(같은 결과):
//   · 명단 — 안드로이드는 '@' 를 처음 칠 때 `team_status_board` 를 따로 읽는다. 맥은 그룹 화면이 이미 쥔 같은 보드(`groupState.board`,
//     팝오버가 열린 동안 30초마다 · 실시간 `team` 신호에 다시 읽음)를 쓴다 — 요청이 늘지 않고 더 새것이다.
//   · 사진 설명 글 — 안드로이드처럼 고르기 목록을 띄우지 않고 `p_mentions` 도 싣지 않는다(설명은 글자로만).

extension WorkTimerStore {
    /// 고르기 목록 명단(계약 §5) — 대화방 그룹의 `team_status_board` 그룹원. 보드가 다른 그룹 것이면 빈 목록.
    var groupChatMentionRoster: [GroupBoardMember] {
        guard let teamID = currentTeamID, let board = groupState.board,
              (board.team?.teamId ?? teamID) == teamID else { return [] }
        return board.members ?? []
    }

    /// 목록에서 뺄 사람 — 내가 차단한 사람(차단 목록 · 방금 숨긴 사람). 소문자 id.
    var groupChatMentionExcluded: Set<String> {
        Set((Array(blockHiddenPeerIDs) + blockedPeople.map(\.userID)).map { $0.lowercased() })
    }

    /// 지금 고르기 목록 줄(닫혀 있으면 빈 목록).
    var groupChatMentionCandidates: [GroupChatMentionCandidate] {
        guard let query = groupChat.mentionQuery else { return [] }
        return GroupChatMentionRules.candidates(groupChatMentionRoster, me: session?.userID,
                                                excluded: groupChatMentionExcluded, query: query.text)
    }

    /// 고르기 목록을 띄우는가 — '@검색어' 가 있고 줄이 하나라도 있을 때. 사진 미리 보기 · 이모티콘 칸이 떠 있으면 띄우지 않는다.
    var groupChatMentionPickerShown: Bool {
        groupChat.mentionQuery != nil && !groupChatPhotoOverlayShown && !groupChatStickerGridShown
            && !groupChatMentionCandidates.isEmpty
    }

    /// 10명이 찼는가(칸 글에 남은 고른 사람 기준).
    var groupChatMentionsFull: Bool { groupChat.mentionPresent.count >= GroupChatMentionRules.maxMentions }

    /// 이 줄을 고를 수 있는가 — 10명이 찼어도 이미 부른 사람은 된다.
    func groupChatMentionSelectable(_ candidate: GroupChatMentionCandidate) -> Bool {
        !groupChatMentionsFull || groupChat.mentionPresent.contains(candidate.userID)
    }

    /// 보낼 `p_mentions` — 이 그룹에서 고른 사람 가운데 `@별명` 글자가 본문에 남은 사람.
    func groupChatMentionsToSend(_ body: String) -> [String] {
        guard let teamID = currentTeamID, groupChat.pickedMentionsTeamID == teamID else { return [] }
        return GroupChatMentionRules.mentionsToSend(body, picked: groupChat.pickedMentions)
    }

    /// 작성 칸의 글 · 커서가 바뀌었다(칸이 다음 턴에 한 번 알린다 — 조합 중 글자 포함).
    func groupChatCaretChanged(text: String, caret: Int) {
        let chat = groupChat
        let present = groupChatMentionsToSend(text)
        if chat.mentionPresent != present { chat.mentionPresent = present }
        let query = caret >= 0 ? GroupChatMentionRules.activeQuery(text, cursor: caret) : nil
        // 닫은 '@' 자리에서 같은 글로 이어 치는 동안은 닫힌 채로. 지워서 짧아지거나 다른 '@' 로 가면 다시 연다.
        if let dismissed = chat.mentionDismissed {
            if let query, query.start == dismissed.start, query.text.hasPrefix(dismissed.text) {
                if chat.mentionQuery != nil { chat.mentionQuery = nil }
                return
            }
            chat.mentionDismissed = nil
        }
        guard chat.mentionQuery != query else { return }
        if chat.mentionQuery?.start != query?.start || chat.mentionQuery?.text != query?.text { chat.mentionHighlight = 0 }
        chat.mentionQuery = query
    }

    /// 목록이 먹는 키(↑ ↓ ↩ ⇥ ⎋). 목록이 떠 있지 않으면 false — 칸이 평소대로 처리한다.
    func groupChatMentionKey(_ key: CheckEditorMentionKey) -> Bool {
        guard groupChatMentionPickerShown else { return false }
        let list = groupChatMentionCandidates
        let count = list.count
        let chat = groupChat
        switch key {
        case .up: chat.mentionHighlight = (min(chat.mentionHighlight, count - 1) - 1 + count) % count
        case .down: chat.mentionHighlight = (min(chat.mentionHighlight, count - 1) + 1) % count
        case .pick: pickGroupChatMention(list[min(max(chat.mentionHighlight, 0), count - 1)])
        case .dismiss: dismissGroupChatMentionPicker()
        }
        return true
    }

    /// ⎋ — 이 '@' 자리의 목록을 닫는다(글은 그대로).
    func dismissGroupChatMentionPicker() {
        guard let query = groupChat.mentionQuery else { return }
        groupChat.mentionDismissed = query
        groupChat.mentionQuery = nil
        groupChat.mentionHighlight = 0
    }

    /// 고르기(클릭 · ↩ · ⇥): '@검색어' 를 `@별명 ` 으로 바꾸고 고른 사람에 더한다. 10명이 찬 새 사람이면 넣지 않고 false.
    /// 조합 중 글자를 먼저 확정하고, 칸의 **지금 글 · 커서**로 '@검색어' 를 다시 찾는다(목록이 본 값이 한 턴 늦을 수 있다).
    @discardableResult
    func pickGroupChatMention(_ candidate: GroupChatMentionCandidate) -> Bool {
        let chat = groupChat
        let editor = chat.mentionEditor
        editor.commitComposition()
        guard let teamID = currentTeamID, let text = editor.text, let caret = editor.caret, caret >= 0,
              let query = GroupChatMentionRules.activeQuery(text, cursor: caret) else {
            chat.closeMentionPicker()
            return false
        }
        if chat.pickedMentionsTeamID != teamID {
            chat.pickedMentions = []
            chat.pickedMentionsTeamID = teamID
        }
        guard GroupChatMentionRules.canPick(text, picked: chat.pickedMentions, userID: candidate.userID) else { return false }
        let result = GroupChatMentionRules.insert(text, query: query, name: candidate.name)
        let replacedLength = query.end - query.start
        let insertedLength = result.text.utf16.count - (text.utf16.count - replacedLength)
        let replacement = (result.text as NSString).substring(with: NSRange(location: query.start, length: insertedLength))
        let picked = GroupChatPickedMention(userID: candidate.userID, name: candidate.name)
        if !chat.pickedMentions.contains(picked) { chat.pickedMentions.append(picked) }
        // 고른 '@' 자리는 닫힌 채로 둔다(뒤에 이어 치는 글이 같은 '@' 의 검색어로 읽혀 목록이 다시 뜨지 않게).
        chat.mentionDismissed = GroupChatMentionQuery(start: query.start, end: result.cursor,
                                                      text: (result.text as NSString).substring(with: NSRange(location: query.start + 1,
                                                                                                          length: result.cursor - query.start - 1)))
        chat.mentionQuery = nil
        chat.mentionHighlight = 0
        guard editor.replace(NSRange(location: query.start, length: replacedLength), with: replacement, caret: result.cursor) else {
            // 칸이 없다(시험 · 내려간 칸) — 초안에 바로 쓴다.
            chat.draft = result.text
            return true
        }
        return true
    }
}
