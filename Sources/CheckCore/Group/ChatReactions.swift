import Foundation

// 대화 이모지 반응 — 공용 몫(그룹 대화방 · 1:1). 대표 #d_3wiDGkXmO7pY "흔한 이모지 여섯으로 만들기"(메모 "1대1 메세지에도 ㄱ").
// 서버 계약 `.claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md`(운영 12-06 03:33 · 스위치 `chat_reactions_on` 꺼짐).
// 글자 · 규칙 정본 = 안드로이드 판 13 `.claude/chat-asks-1206/android-reactions-done.md`(세 기기 같은 글).
// 누가 쓰나: `.claude/mac-044/reactions-core-split-1208.md` — 아이폰(모바일 개발)이 CheckCore + Tests 한 커밋으로, 맥은 0.4.6 에 cherry-pick.
//
// 여기 있는 것: 키 표 · 선 모양(너그럽게 읽기) · 칩 판정 · 누르기 규칙(바로 칠하기) · 답 → 결과 · 글자 · RPC 넷 · 스위치는 `GroupGates.chatReactions`.
// 기기마다 따로: 말풍선 칩 · 고르개 · 누른 사람 화면 · 실시간 신호(`team_chat_update` · `message_reaction`) 받아 다시 읽기.

/// 반응 키(서버는 영문 키만 — 그림은 이 표 한 곳). `allCases` 차례 = 칩 차례 = 서버 차례.
package enum ChatReactionKind: String, CaseIterable, Sendable, Hashable {
    case thumbsUp = "thumbs_up"
    case heart
    case laugh
    case wow
    case sad
    case check

    /// 그림. 하트는 **U+2764 U+FE0F 두 글자**(FE0F 가 빠지면 검은 글자 하트로 그려지는 기기가 있다).
    package var emoji: String {
        switch self {
        case .thumbsUp: return "\u{1F44D}"
        case .heart: return "\u{2764}\u{FE0F}"
        case .laugh: return "\u{1F602}"
        case .wow: return "\u{1F62E}"
        case .sad: return "\u{1F622}"
        case .check: return "\u{2705}"
        }
    }

    /// 읽어 주기 · 툴팁 이름.
    package var name: String {
        switch self {
        case .thumbsUp: return "좋아요"
        case .heart: return "하트"
        case .laugh: return "웃음"
        case .wow: return "놀람"
        case .sad: return "슬픔"
        case .check: return "확인"
        }
    }

    /// 표 차례(0부터).
    package var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

/// 서버가 주는 반응 한 줄 `{key, count, mine}`. 모르는 키 · 모양이 틀린 칸은 칩 판정에서 버린다.
package struct ChatReactionRow: Decodable, Equatable, Sendable {
    package var key: String?
    package var count: Int?
    package var mine: Bool?

    package init(key: String?, count: Int?, mine: Bool?) {
        self.key = key
        self.count = count
        self.mine = mine
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try? c.decodeIfPresent(String.self, forKey: .key)
        count = try? c.decodeIfPresent(Int.self, forKey: .count)
        mine = try? c.decodeIfPresent(Bool.self, forKey: .mine)
    }

    private enum CodingKeys: String, CodingKey { case key, count, mine }
}

/// 배열을 너그럽게 — 모양이 틀린 줄은 건너뛰고, 배열이 아니면 빈 목록(칸 하나 때문에 쪽 전체를 버리지 않는다).
package struct ChatLenientList<Element: Decodable & Equatable & Sendable>: Decodable, Equatable, Sendable {
    package var items: [Element]

    package init(_ items: [Element]) { self.items = items }

    package init(from decoder: any Decoder) throws {
        guard var array = try? decoder.unkeyedContainer() else {
            items = []
            return
        }
        var read: [Element] = []
        while !array.isAtEnd {
            if let item = try? array.decode(Element.self) {
                read.append(item)
            } else if (try? array.decode(ChatReactionSkippedValue.self)) == nil {
                break
            }
        }
        items = read
    }
}

private struct ChatReactionSkippedValue: Decodable {
    init(from decoder: any Decoder) throws {}
}

/// 그릴 칩 하나.
package struct ChatReactionChip: Equatable, Sendable, Identifiable, Hashable {
    package let kind: ChatReactionKind
    package var count: Int
    package var mine: Bool
    package var id: String { kind.rawValue }

    package init(kind: ChatReactionKind, count: Int, mine: Bool) {
        self.kind = kind
        self.count = count
        self.mine = mine
    }
}

/// 누르기 한 번: 서버에 보낼 `p_on` 과 답을 기다리는 동안 칠할 칩.
package struct ChatReactionTap: Equatable, Sendable {
    package let kind: ChatReactionKind
    package let on: Bool
    package let chips: [ChatReactionChip]
}

/// 누르기 답 → 화면이 할 일.
package enum ChatReactionOutcome: Equatable, Sendable {
    /// 서버가 받았다 — 이 칩으로 칠한다(내 시점).
    case applied([ChatReactionChip])
    /// `not_enabled` · 함수 없음 — 되돌리고 "지금은 반응을 달 수 없어요", 이번 실행 동안 입구를 닫는다.
    case closed
    /// `not_found`(없는 글 · 30일 · 가린 글 · 차단 사이) — 되돌리고 "찾을 수 없는 글이에요".
    case notFound
    /// `flood` — 되돌리고 한 줄(`retry_after_seconds` 는 참고).
    case flood(retryAfterSeconds: Int?)
    /// `not_member`(그룹) — 방 닫힘 글 그대로(화면이 방을 닫는다).
    case notMember
    /// `suspended` — 지금 쓰는 정지 글.
    case suspended
    /// `blackout` — 지금 쓰는 조용한 시간 글.
    case blackout
    /// 그 밖(`unauthorized` · `invalid_key` · 모르는 상태 · 네트워크) — 되돌리고 달기/지우기 실패 글.
    case failed
}

/// 세 기기 같은 글(안드로이드 판 13 에서 정한 값).
package enum ChatReactionText {
    /// 말풍선 메뉴 · 도구 막대 · 보이스오버 동작(고르개 열기) · 남의 칩 누르기 동작.
    package static let react = "반응 달기"
    /// 내 반응 칩 누르기 동작.
    package static let remove = "반응 지우기"
    /// 칩 길게 누르기(그룹만).
    package static let showPeople = "누른 사람 보기"
    /// 고르개 제목(읽어 주기).
    package static let pickerTitle = "반응 고르기"
    /// 누른 사람 화면 제목.
    package static let peopleTitle = "반응한 사람"
    package static let loading = "불러오는 중"
    package static let peopleFailed = "누른 사람을 불러오지 못했어요"
    package static let retry = "다시 불러오기"
    package static let unavailable = "지금은 반응을 달 수 없어요"
    package static let notFound = "찾을 수 없는 글이에요"
    package static let flood = "반응을 너무 자주 눌렀어요 · 잠시 뒤 다시 해 주세요"
    package static let addFailed = "반응을 달지 못했어요 · 잠시 뒤 다시 해 주세요"
    package static let removeFailed = "반응을 지우지 못했어요 · 잠시 뒤 다시 해 주세요"

    /// 칩 읽어 주기 — "하트 3명" · 내가 눌렀으면 "하트 3명, 나도 누름".
    package static func chipLabel(_ chip: ChatReactionChip) -> String {
        "\(chip.kind.name) \(chip.count)명" + (chip.mine ? ", 나도 누름" : "")
    }

    /// 고르개 칸 읽어 주기 — "하트" · 내 반응이면 "하트, 내 반응".
    package static func pickerLabel(_ kind: ChatReactionKind, mine: Bool) -> String {
        kind.name + (mine ? ", 내 반응" : "")
    }

    /// 누른 사람 묶음 머리 — "❤️ 하트 3명".
    package static func peopleHeader(_ kind: ChatReactionKind, count: Int) -> String {
        "\(kind.emoji) \(kind.name) \(count)명"
    }

    /// 묶음에 이름이 덜 왔을 때(키마다 100명까지) — "외 N명".
    package static func others(_ count: Int) -> String { "외 \(count)명" }

    /// 칩 누르기 동작 이름.
    package static func chipAction(_ chip: ChatReactionChip) -> String { chip.mine ? remove : react }

    /// 실패 한 줄(되돌린 뒤). 정지 · 조용한 시간 · 방 닫힘은 그 화면의 지금 글을 쓴다(nil).
    package static func failure(_ outcome: ChatReactionOutcome, on: Bool) -> String? {
        switch outcome {
        case .applied: return nil
        case .closed: return unavailable
        case .notFound: return notFound
        case .flood: return flood
        case .failed: return on ? addFailed : removeFailed
        case .notMember, .suspended, .blackout: return nil
        }
    }
}

/// 반응 판정(순수 — 세 기기 같은 규칙).
package enum ChatReactionRules {
    /// 서버 줄 → 칩: 아는 키만 · 수 1 이상만 · 같은 키가 둘이면 앞의 것 · 표 차례.
    package static func chips(_ rows: [ChatReactionRow]) -> [ChatReactionChip] {
        var seen = Set<ChatReactionKind>()
        var out: [ChatReactionChip] = []
        for row in rows {
            guard let raw = row.key, let kind = ChatReactionKind(rawValue: raw), let count = row.count, count > 0,
                  !seen.contains(kind) else { continue }
            seen.insert(kind)
            out.append(ChatReactionChip(kind: kind, count: count, mine: row.mine == true))
        }
        return out.sorted { $0.kind.order < $1.kind.order }
    }

    /// 칩 목록이 들고 있는 내 반응(한 사람 한 글에 하나).
    package static func mine(_ chips: [ChatReactionChip]) -> ChatReactionKind? {
        chips.first { $0.mine }?.kind
    }

    /// 칩 · 고르개 누르기(같은 규칙): 내 반응이 그 키면 떼기(`p_on:false`), 아니면 그 키로(`p_on:true` — 다른 키였으면 서버가 바꾼다).
    /// 바로 칠할 칩: 앞의 내 반응 1 빼고(0 이면 칩을 없앤다) 새 키 1 더함 · 없던 칩은 표 차례 자리에.
    package static func tap(_ chips: [ChatReactionChip], _ kind: ChatReactionKind) -> ChatReactionTap {
        let previous = mine(chips)
        var next = chips.compactMap { chip -> ChatReactionChip? in
            guard chip.mine else { return chip }
            var lowered = chip
            lowered.count -= 1
            lowered.mine = false
            return lowered.count > 0 ? lowered : nil
        }
        guard previous != kind else { return ChatReactionTap(kind: kind, on: false, chips: next) }
        if let index = next.firstIndex(where: { $0.kind == kind }) {
            next[index].count += 1
            next[index].mine = true
        } else {
            next.append(ChatReactionChip(kind: kind, count: 1, mine: true))
            next.sort { $0.kind.order < $1.kind.order }
        }
        return ChatReactionTap(kind: kind, on: true, chips: next)
    }

    /// 누르기 답 → 결과. nil = 이 서버에 함수가 없음(되돌림 대비 — 입구를 닫는다).
    package static func outcome(_ response: ChatReactResponse?) -> ChatReactionOutcome {
        guard let response else { return .closed }
        switch response.status {
        case .ok?: return .applied(chips(response.reactions?.items ?? []))
        case .notEnabled?: return .closed
        case .notFound?: return .notFound
        case .flood?: return .flood(retryAfterSeconds: response.retryAfterSeconds)
        case .notMember?: return .notMember
        case .suspended?: return .suspended
        case .blackout?: return .blackout
        default: return .failed
        }
    }

    /// 누른 사람 묶음 → 아는 키만 · 표 차례 · 누른 칩의 묶음을 맨 위에.
    package static func peopleGroups(_ groups: [GroupChatReactionPeopleGroup], focus: ChatReactionKind?) -> [ChatReactionPeopleGroup] {
        var seen = Set<ChatReactionKind>()
        var out: [ChatReactionPeopleGroup] = []
        for group in groups {
            guard let raw = group.key, let kind = ChatReactionKind(rawValue: raw), !seen.contains(kind) else { continue }
            seen.insert(kind)
            let people = group.people?.items ?? []
            out.append(ChatReactionPeopleGroup(kind: kind, count: max(group.count ?? people.count, people.count), people: people))
        }
        out.sort { $0.kind.order < $1.kind.order }
        if let focus, let index = out.firstIndex(where: { $0.kind == focus }), index > 0 {
            out.insert(out.remove(at: index), at: 0)
        }
        return out
    }
}

/// 누른 사람 묶음 하나(그릴 값). `hiddenCount` = 이름이 덜 온 사람 수("외 N명").
package struct ChatReactionPeopleGroup: Equatable, Sendable, Identifiable {
    package let kind: ChatReactionKind
    package let count: Int
    package let people: [PersonCard]
    package var id: String { kind.rawValue }
    package var hiddenCount: Int { max(0, count - people.count) }
}

// MARK: - 선

/// `team_chat_react` · `message_react` 답 `{status, message_id, changed, reactions}`(계약 §2-2 · §3-1).
/// 상태값: ok · unauthorized · not_enabled · invalid_key(`keys`) · suspended · not_member(그룹) · blackout · not_found · flood(`retry_after_seconds`).
package struct ChatReactResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var changed: Bool?
    package var reactions: ChatLenientList<ChatReactionRow>?
    package var retryAfterSeconds: Int?
    package var keys: [String]?

    package init(status: RPCStatus?, changed: Bool? = nil, reactions: [ChatReactionRow]? = nil, retryAfterSeconds: Int? = nil,
                 keys: [String]? = nil) {
        self.status = status
        self.changed = changed
        self.reactions = reactions.map { ChatLenientList($0) }
        self.retryAfterSeconds = retryAfterSeconds
        self.keys = keys
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(RPCStatus.self, forKey: .status)
        changed = try? c.decodeIfPresent(Bool.self, forKey: .changed)
        reactions = try? c.decodeIfPresent(ChatLenientList<ChatReactionRow>.self, forKey: .reactions)
        retryAfterSeconds = try? c.decodeIfPresent(Int.self, forKey: .retryAfterSeconds)
        keys = try? c.decodeIfPresent([String].self, forKey: .keys)
    }

    private enum CodingKeys: String, CodingKey { case status, changed, reactions, retryAfterSeconds, keys }
}

/// `team_chat_reaction_people` 묶음 하나 `{key, count, people:[person__card]}`(먼저 누른 사람부터 · 키마다 100명까지).
package struct GroupChatReactionPeopleGroup: Decodable, Equatable, Sendable {
    package var key: String?
    package var count: Int?
    package var people: ChatLenientList<PersonCard>?

    package init(key: String?, count: Int?, people: [PersonCard]?) {
        self.key = key
        self.count = count
        self.people = people.map { ChatLenientList($0) }
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try? c.decodeIfPresent(String.self, forKey: .key)
        count = try? c.decodeIfPresent(Int.self, forKey: .count)
        people = try? c.decodeIfPresent(ChatLenientList<PersonCard>.self, forKey: .people)
    }

    private enum CodingKeys: String, CodingKey { case key, count, people }
}

/// `team_chat_reaction_people(p_team_id, p_message_id)` 답(계약 §2-3). 상태값: ok · unauthorized · not_enabled · not_member · not_found.
package struct GroupChatReactionPeopleResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var messageId: Int64?
    package var items: ChatLenientList<GroupChatReactionPeopleGroup>?
}

/// `message_reactions` 줄 하나 `{message_id, reactions}`.
package struct MessageReactionsItem: Decodable, Equatable, Sendable {
    package var messageId: String?
    package var reactions: ChatLenientList<ChatReactionRow>?

    package init(messageId: String?, reactions: [ChatReactionRow]?) {
        self.messageId = messageId
        self.reactions = reactions.map { ChatLenientList($0) }
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        messageId = try? c.decodeIfPresent(String.self, forKey: .messageId)
        reactions = try? c.decodeIfPresent(ChatLenientList<ChatReactionRow>.self, forKey: .reactions)
    }

    private enum CodingKeys: String, CodingKey { case messageId, reactions }
}

/// `message_reactions(p_peer, p_ids)` 답(계약 §3-2). 그 대화 30일 안 글만 · 반응 없는 글도 `[]` · **돌려주지 않은 글 = 반응 없음**.
/// 상태값: ok · unauthorized · not_enabled · invalid(100개 넘음).
package struct MessageReactionsResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: ChatLenientList<MessageReactionsItem>?

    /// 한 번에 물을 수 있는 id 수(서버 상한).
    package static let maxIDs = 100

    /// 물은 id 마다 칩(소문자 id 열쇠). 물었는데 안 온 id 는 빈 칩(지운다).
    package func chipsByID(asked ids: [String]) -> [String: [ChatReactionChip]] {
        var out: [String: [ChatReactionChip]] = [:]
        for id in ids { out[id.lowercased()] = [] }
        for item in items?.items ?? [] {
            guard let id = item.messageId?.lowercased(), out[id] != nil else { continue }
            out[id] = ChatReactionRules.chips(item.reactions?.items ?? [])
        }
        return out
    }
}

package struct TeamChatReactRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pMessageId: Int64
    package let pKey: String
    package let pOn: Bool
}

package struct TeamChatReactionPeopleRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pMessageId: Int64
}

package struct MessageReactRequest: Encodable, Sendable {
    package let pMessageId: String
    package let pKey: String
    package let pOn: Bool
}

package struct MessageReactionsRequest: Encodable, Sendable {
    package let pPeer: String
    package let pIds: [String]
}

extension SupabaseWorkService {
    /// 그룹 대화방 글 반응 누르기 · 떼기(`team_chat_react` — `p_on` 은 늘 싣는다). nil = 함수 없음(입구를 닫는다).
    package func reactGroupChatMessage(accessToken: String, teamID: String, messageID: Int64, key: ChatReactionKind,
                                       on: Bool) async throws -> ChatReactResponse? {
        try await optionalRPC("team_chat_react",
                              body: TeamChatReactRequest(pTeamId: teamID, pMessageId: messageID, pKey: key.rawValue, pOn: on),
                              accessToken: accessToken)
    }

    /// 그룹 대화방 글을 누른 사람(`team_chat_reaction_people`) — 칩을 길게 누를 때만. nil = 함수 없음.
    package func fetchGroupChatReactionPeople(accessToken: String, teamID: String,
                                              messageID: Int64) async throws -> GroupChatReactionPeopleResponse? {
        try await optionalRPC("team_chat_reaction_people",
                              body: TeamChatReactionPeopleRequest(pTeamId: teamID, pMessageId: messageID), accessToken: accessToken)
    }

    /// 1:1 말 반응 누르기 · 떼기(`message_react`). nil = 함수 없음.
    package func reactMessage(accessToken: String, messageID: String, key: ChatReactionKind, on: Bool) async throws -> ChatReactResponse? {
        try await optionalRPC("message_react", body: MessageReactRequest(pMessageId: messageID, pKey: key.rawValue, pOn: on),
                              accessToken: accessToken)
    }

    /// 1:1 받아 둔 말의 반응 읽기(`message_reactions` — id 는 부르는 쪽이 100개 안으로 줄인다). nil = 함수 없음.
    package func fetchMessageReactions(accessToken: String, peerID: String, ids: [String]) async throws -> MessageReactionsResponse? {
        try await optionalRPC("message_reactions", body: MessageReactionsRequest(pPeer: peerID, pIds: ids), accessToken: accessToken)
    }
}
