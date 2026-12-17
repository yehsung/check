import CheckCore
import Foundation

// 〔1.0.25 · '@이름' — 대표 #d_KTgASmLvh9MM "추천안대로 만들기"〕 그룹 대화방 쓰기 칸의 부르기 상태.
// 규칙은 공용 `GroupChatMentionRules`(맥 0.4.5 · 안드로이드 판 13 과 같은 답 — 자리는 UTF-16), 글자 · 모양은 안드로이드 판 13
// (`.claude/chat-asks-1206/android-mention-done.md`). 여기는 쓰기 칸이 초안과 함께 쥐는 몫만 — 순수라 맥 `swift test` 가 잰다.
//
// - 고른 사람은 초안과 함께 산다: 보내기가 들어가면 비우고, 거절(`too_many_mentions`)이면 글과 함께 돌아온다.
// - 고른 뒤에는 그 '@' 자리에서 같은 글로 이어 치는 동안 목록을 다시 띄우지 않는다(맥과 같다 — 지워서 짧아지면 다시 연다).
// - 10명이 찼으면 새 사람은 고를 수 없다(목록 맨 위 안내 한 줄 + 아직 안 부른 사람 줄 흐리게). 이미 부른 사람은 다시 고를 수 있다.

package struct GroupChatMentionDraft: Equatable, Sendable {
    /// 고른 차례대로(같은 사람은 한 번 — 소문자 id).
    package private(set) var picked: [GroupChatPickedMention] = []
    /// 고른 뒤의 그 '@' 자리와 그때의 검색 글 — 같은 자리에서 이 글로 시작하는 동안은 목록을 띄우지 않는다.
    private var quiet: GroupChatMentionQuery?

    package init() {}

    /// 쓰기 칸이 넘긴 커서 자리(`String.Index`) → 이 글의 UTF-16 자리. 그 자리가 이 글 밖이면(칸이 앞 글의 자리를 쥔 채 글이 바뀜) nil —
    /// 그대로 세면 표준 라이브러리가 앱을 멈춘다(12-11 대화방을 열자마자 멈춤 — `String.UTF16View.distance` 범위 검사).
    package static func cursorUTF16(_ index: String.Index, in text: String) -> Int? {
        guard index >= text.startIndex, index <= text.endIndex else { return nil }
        return min(max(index.utf16Offset(in: text), 0), text.utf16.count)
    }

    /// 지금 띄울 '@검색어'(nil = 목록 없음). `cursor` 는 UTF-16 자리(고른 구간이면 끝 — 쓰기 칸이 구간 끝을 넘긴다).
    package func query(text: String, cursor: Int?) -> GroupChatMentionQuery? {
        guard let cursor, let query = GroupChatMentionRules.activeQuery(text, cursor: cursor) else { return nil }
        if let quiet, quiet.start == query.start, query.text.hasPrefix(quiet.text) { return nil }
        return query
    }

    /// 이 사람 줄을 누를 수 있는가(10명이 찼으면 아직 안 부른 사람은 아니다).
    package func canPick(_ userID: String, text: String) -> Bool {
        GroupChatMentionRules.canPick(text, picked: picked, userID: userID)
    }

    /// 10명이 찼다 — 목록 맨 위 안내 한 줄.
    package func isFull(text: String) -> Bool {
        GroupChatMentionRules.mentionsToSend(text, picked: picked).count >= GroupChatMentionRules.maxMentions
    }

    /// 사람을 골랐다 → 새 글 · 새 커서(UTF-16). 고를 수 없으면(10명 참) nil — 글은 그대로.
    package mutating func pick(_ candidate: GroupChatMentionCandidate, query: GroupChatMentionQuery,
                               text: String) -> (text: String, cursor: Int)? {
        guard canPick(candidate.userID, text: text) else { return nil }
        let result = GroupChatMentionRules.insert(text, query: query, name: candidate.name)
        let id = candidate.userID.trimmingCharacters(in: .whitespaces).lowercased()
        if !picked.contains(where: { $0.userID == id }) {
            picked.append(GroupChatPickedMention(userID: id, name: candidate.name))
        }
        let units = Array(result.text.utf16)
        let from = min(query.start + 1, units.count)
        let to = min(max(result.cursor, from), units.count)
        quiet = GroupChatMentionQuery(start: query.start, end: to,
                                      text: String(utf16CodeUnits: Array(units[from..<to]), count: to - from))
        return result
    }

    /// 보내기가 들어갔다 · 초안을 비웠다 — 고른 사람도 비운다.
    package mutating func clear() {
        picked = []
        quiet = nil
    }

    /// 거절된 글을 쓰기 칸으로 되돌린다 — 그때 고른 사람도 함께.
    package mutating func restore(_ people: [GroupChatPickedMention]) {
        picked = people
        quiet = nil
    }
}
