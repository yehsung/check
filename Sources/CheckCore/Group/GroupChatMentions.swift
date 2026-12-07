import Foundation

// 그룹 대화방 '@이름' 부르기 — 공용(맥 0.4.5 가 애플 기기 가운데 처음 · 아이폰이 그대로 가져다 쓴다).
// 계약: .claude/chat-asks-1206/server/MENTION-contract.md(서버 안정화 12-06 · 운영 12-06 02:43) · 대표 결재 #d_KTgASmLvh9MM
// "추천안대로 만들기"(그룹 대화방만 · 방 알림을 꺼 둬도 불린 사람에게 알림 · @모두 없음 · 한 글에 10명까지).
// 규칙 · 글자는 세 기기 가운데 처음 만든 안드로이드 판 13(9e583114 `TeamChatMentionRules.kt` · .claude/chat-asks-1206/android-mention-done.md)과
// **같은 답**을 낸다. 자리는 모두 **UTF-16 단위**(서버 · 세 앱 · 웹이 같은 잣대 — 계약 §2). Swift `String` 의 글자(Character) 단위가 아니다.

// MARK: - 선(wire)

/// 서버가 준 부른 자리 하나 — `body` 기준 UTF-16 `[start, start + length)`, '@' 부터 이름 끝까지(계약 §2).
package struct GroupChatMention: Decodable, Equatable, Sendable {
    package let userId: String
    package let start: Int
    package let length: Int

    package init(userId: String, start: Int, length: Int) {
        self.userId = userId
        self.start = start
        self.length = length
    }
}

/// `mentions` 칸을 **너그럽게** 읽는다 — 칸이 배열이 아니거나 줄 하나의 모양이 틀려도 글 · 쪽 전체를 버리지 않고 틀린 줄만 뺀다
/// (안드로이드 `mentionFieldsAreReadLeniently` 와 같은 태도). 이 init 은 던지지 않는다.
package struct GroupChatMentionList: Decodable, Equatable, Sendable {
    package var items: [GroupChatMention]

    package init(_ items: [GroupChatMention]) { self.items = items }

    package init(from decoder: Decoder) throws {
        guard var array = try? decoder.unkeyedContainer() else {
            items = []
            return
        }
        var read: [GroupChatMention] = []
        while !array.isAtEnd {
            if let item = try? array.decode(GroupChatMention.self) {
                read.append(item)
            } else if (try? array.decode(GroupChatSkippedValue.self)) == nil {
                break
            }
        }
        items = read
    }
}

/// 배열에서 모양이 틀린 줄 하나를 건너뛰는 자리 — 무엇이든 읽고 버린다.
private struct GroupChatSkippedValue: Decodable {
    init(from decoder: Decoder) throws {}
}

/// 참/거짓 칸을 너그럽게 — boolean 이 아니면 거짓(칸 하나 때문에 쪽 · 안 읽음 목록 전체를 버리지 않는다).
package struct GroupChatLenientFlag: Decodable, Equatable, Sendable {
    package var value: Bool

    package init(_ value: Bool) { self.value = value }

    package init(from decoder: Decoder) throws {
        value = (try? decoder.singleValueContainer().decode(Bool.self)) ?? false
    }
}

// MARK: - 규칙

/// 말풍선이 그린 글자 위의 부른 자리 — 그린 글 기준 UTF-16 `[start, end)`(이모티콘 폴백 · 서식 기호를 지난 뒤). `userID` 는 소문자.
package struct GroupChatDrawnMention: Equatable, Sendable {
    package let userID: String
    package let start: Int
    package let end: Int

    package var nsRange: NSRange { NSRange(location: start, length: end - start) }

    package init(userID: String, start: Int, end: Int) {
        self.userID = userID
        self.start = start
        self.end = end
    }
}

/// 입력칸 커서 앞 '@검색어'. `start` = '@' 자리 · `end` = 커서(둘 다 UTF-16) · `text` = '@' 뒤 글자(빈 글자면 '@' 만 친 것).
package struct GroupChatMentionQuery: Equatable, Sendable {
    package let start: Int
    package let end: Int
    package let text: String

    package init(start: Int, end: Int, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// 고르기 목록 한 줄(`team_status_board` 의 그룹원). `userID` 는 소문자.
package struct GroupChatMentionCandidate: Equatable, Sendable, Identifiable {
    package let userID: String
    package let name: String
    package let avatarURL: String?
    package let character: String?
    package var id: String { userID }

    package init(userID: String, name: String, avatarURL: String? = nil, character: String? = nil) {
        self.userID = userID
        self.name = name
        self.avatarURL = avatarURL
        self.character = character
    }
}

/// 고른 사람 — 초안과 함께 쥔다. `name` 은 고를 때 넣은 별명 그대로(보낼 때 그 `@별명` 글자가 남았는지 본다).
package struct GroupChatPickedMention: Equatable, Sendable {
    package let userID: String
    package let name: String

    package init(userID: String, name: String) {
        self.userID = userID
        self.name = name
    }
}

package enum GroupChatMentionRules {
    /// 한 글에 부를 수 있는 사람 수(서로 다른 id — 서버 `too_many_mentions` · `max_mentions: 10`). 앱이 고르기를 막는다.
    package static let maxMentions = 10
    /// '@' 뒤 검색어 상한(UTF-16) — 이보다 길면 부르는 중이 아니다(띄어쓰기가 든 별명이 있어 공백에서 끊지 않는다).
    package static let maxQueryLength = 24

    /// 커서(`cursor`, UTF-16) 앞 '@검색어'. 커서에서 거꾸로 '@' 를 찾되 줄바꿈 · `maxQueryLength` 를 넘으면 없다.
    /// '@' 바로 앞이 글자 · 숫자면(메일 주소 `a@b.com` 꼴) 부르는 중이 아니다. 한글 조합 중인 글자도 칸 글자에 들어 있으므로 그대로 검색어가 된다.
    package static func activeQuery(_ text: String, cursor: Int) -> GroupChatMentionQuery? {
        let units = Array(text.utf16)
        guard cursor >= 0, cursor <= units.count else { return nil }
        var i = cursor - 1
        while i >= 0, cursor - i - 1 <= maxQueryLength {
            let unit = units[i]
            if unit == 0x0A || unit == 0x0D { return nil }
            if unit == 0x40 {   // '@'
                if i > 0, isLetterOrDigit(units[i - 1]) { return nil }
                let query = String(utf16CodeUnits: Array(units[(i + 1)..<cursor]), count: cursor - i - 1)
                return GroupChatMentionQuery(start: i, end: cursor, text: query)
            }
            i -= 1
        }
        return nil
    }

    /// 고르기 목록(계약 §5): 그룹원 가운데 나 · 빼는 사람(`excluded` — 내가 차단한 사람, 소문자 id) · 별명 없는 사람을 빼고,
    /// 검색어를 별명에 품은 사람(대소문자 무시). 별명이 검색어로 **시작하는** 사람이 먼저, 그 안은 `members` 차례(서버 순서). 빈 검색어면 모두. '@모두'는 없다.
    package static func candidates(_ members: [GroupBoardMember], me: String?, excluded: Set<String>,
                                   query: String) -> [GroupChatMentionCandidate] {
        let mine = me?.trimmingCharacters(in: .whitespaces).lowercased()
        let needle = query.lowercased()
        var seen = Set<String>()
        let pool: [GroupChatMentionCandidate] = members.compactMap { member in
            let id = member.userId.trimmingCharacters(in: .whitespaces).lowercased()
            guard let name = member.displayName, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            guard !id.isEmpty, id != mine, !excluded.contains(id), seen.insert(id).inserted else { return nil }
            if !needle.isEmpty, !name.lowercased().contains(needle) { return nil }
            return GroupChatMentionCandidate(userID: id, name: name, avatarURL: member.avatarUrl, character: member.character)
        }
        guard !needle.isEmpty else { return pool }
        let starts = pool.filter { $0.name.lowercased().hasPrefix(needle) }
        let others = pool.filter { !$0.name.lowercased().hasPrefix(needle) }
        return starts + others
    }

    /// 고른 이름 넣기: '@검색어'를 `@별명 ` 으로 바꾸고 커서를 그 뒤에 둔다. 바로 뒤가 이미 띄어쓰기면 한 칸을 더 넣지 않고 그 칸 뒤로 간다.
    /// 돌려주는 값 = (새 글, 새 커서 — UTF-16).
    package static func insert(_ text: String, query: GroupChatMentionQuery, name: String) -> (text: String, cursor: Int) {
        let units = Array(text.utf16)
        let start = min(max(query.start, 0), units.count)
        let end = min(max(query.end, start), units.count)
        let spaceFollows = end < units.count && units[end] == 0x20
        let token = Array(("@" + name + (spaceFollows ? "" : " ")).utf16)
        let next = Array(units[..<start]) + token + Array(units[end...])
        let text = String(utf16CodeUnits: next, count: next.count)
        return (text, start + token.count + (spaceFollows ? 1 : 0))
    }

    /// 보낼 `p_mentions`(계약 §1): 고른 사람 가운데 그 `@별명` 글자가 `body`(보낼 본문)에 아직 남은 사람만, 고른 차례 · 겹침 없이 · `maxMentions` 까지.
    /// 손으로 친 '@이름'(고르지 않은 것)은 싣지 않는다 — 글자로만 간다.
    package static func mentionsToSend(_ body: String, picked: [GroupChatPickedMention]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for person in picked where !person.name.isEmpty && body.contains("@" + person.name) {
            let id = person.userID.trimmingCharacters(in: .whitespaces).lowercased()
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            out.append(id)
            if out.count == maxMentions { break }
        }
        return out
    }

    /// 이 사람을 더 고를 수 있는가 — 이미 글에 남은 사람이면 늘 되고(수가 늘지 않는다), 아니면 남은 사람이 `maxMentions` 보다 적을 때만.
    package static func canPick(_ body: String, picked: [GroupChatPickedMention], userID: String) -> Bool {
        let present = mentionsToSend(body, picked: picked)
        return present.contains(userID.trimmingCharacters(in: .whitespaces).lowercased()) || present.count < maxMentions
    }

    /// 서버 자리(본문 UTF-16) 가운데 쓸 수 있는 것: 본문 안 · 길이 > 0 · '@' 로 시작 · 앞 자리와 겹치지 않음 · id 있음. start 차례로(계약 §2 — 맞지 않는 조각은 칠하지 않는다).
    package static func validRanges(_ body: String, mentions: [GroupChatMention]) -> [GroupChatMention] {
        let units = Array(body.utf16)
        var lastEnd = 0
        return mentions.sorted { $0.start < $1.start }.filter { mention in
            let ok = mention.start >= 0 && mention.length > 0 && mention.start + mention.length <= units.count
                && units[mention.start] == 0x40 && mention.start >= lastEnd
                && !mention.userId.trimmingCharacters(in: .whitespaces).isEmpty
            if ok { lastEnd = mention.start + mention.length }
            return ok
        }
    }

    /// 본문 자리 → 그린 글자 자리. 그린 글이 본문과 같으면(대부분) 자리 그대로. 다르면(굵게 · 제목 · `[글](주소)` · 이모티콘 폴백)
    /// 부른 글자(`@별명`)가 본문에서 몇 번째로 나오는지 세어 그린 글의 같은 번째에 둔다 — 그 글자가 본문과 그린 글에 **같은 수만큼** 있을 때만
    /// (바꿈이 그 글자를 지우거나 늘렸으면 엉뚱한 자리를 칠하지 않게 버린다). 겹치는 자리는 버린다.
    package static func drawnRanges(body: String, drawn: String, mentions: [GroupChatMention]) -> [GroupChatDrawnMention] {
        let valid = validRanges(body, mentions: mentions)
        guard !valid.isEmpty else { return [] }
        func id(_ mention: GroupChatMention) -> String { mention.userId.trimmingCharacters(in: .whitespaces).lowercased() }
        if drawn == body {
            return valid.map { GroupChatDrawnMention(userID: id($0), start: $0.start, end: $0.start + $0.length) }
        }
        let bodyUnits = Array(body.utf16)
        let drawnUnits = Array(drawn.utf16)
        var out: [GroupChatDrawnMention] = []
        var lastEnd = 0
        for mention in valid {
            let token = Array(bodyUnits[mention.start..<(mention.start + mention.length)])
            let inBody = occurrences(of: token, in: bodyUnits)
            let inDrawn = occurrences(of: token, in: drawnUnits)
            guard inBody.count == inDrawn.count, let nth = inBody.firstIndex(of: mention.start) else { continue }
            let start = inDrawn[nth]
            guard start >= lastEnd else { continue }
            out.append(GroupChatDrawnMention(userID: id(mention), start: start, end: start + token.count))
            lastEnd = start + token.count
        }
        return out
    }

    /// `units` 안 `token` 이 시작하는 자리 모두(겹침 포함 — 본문과 그린 글을 같은 잣대로 센다).
    private static func occurrences(of token: [UInt16], in units: [UInt16]) -> [Int] {
        guard !token.isEmpty, token.count <= units.count else { return [] }
        var out: [Int] = []
        for start in 0...(units.count - token.count) where units[start] == token[0] {
            if Array(units[start..<(start + token.count)]) == token { out.append(start) }
        }
        return out
    }

    /// UTF-16 한 단위가 글자 · 숫자인가(Kotlin `Char.isLetterOrDigit` 과 같은 판정 — 대리 쌍 반쪽은 아니다).
    private static func isLetterOrDigit(_ unit: UInt16) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }
}

// MARK: - 글자(세 기기 같은 값 — 안드로이드 판 13 에서 정함)

package enum GroupChatMentionText {
    /// 10명 넘게 고르려 할 때 · 서버 `too_many_mentions`.
    package static let tooMany = "한 글에 \(GroupChatMentionRules.maxMentions)명까지 부를 수 있어요"
    /// 칠한 이름의 보이스오버 동작(이름 = 본문 글자 그대로).
    package static func openProfile(_ drawnName: String) -> String { "프로필 보기: \(drawnName)" }
    /// 나를 부른 말풍선의 상태 설명(읽어 주기).
    package static let mentionsMe = "나를 불렀어요"
    /// 대화방 목록 줄 읽어 주기 꼬리(나를 부른 안 읽은 글이 있을 때).
    package static let listTail = ", 나를 부른 글이 있어요"
    /// 맥 캐릭터 말풍선(계약 §3) — "○○님이 나를 불렀어요".
    package static func calledMe(_ senderName: String) -> String { "\(senderName)님이 나를 불렀어요" }
}
