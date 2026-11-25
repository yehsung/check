import Foundation

/// 지금 탭 칩 한 개(1.0.20 B안). CheckCore 의 `GroupSummary`(11-28 넘김)와 이름이 겹치지 않게 화면 쪽 이름을 쓴다 —
/// 넘김 뒤에는 `GroupsStore` 가 `team_mine` 한 줄을 이 값으로 바꾸기만 하고 화면은 그대로 둔다.
package struct GroupChipItem: Equatable, Identifiable, Sendable {
    /// 서버 `team_id`.
    package let id: String
    package var name: String
    package var memberCount: Int?
    /// 대화방 안 읽은 글(`chat_unread`). 칩·카드의 숫자.
    package var chatUnread: Int
    /// 그룹장·부그룹장에게만 의미가 있다(`pending_requests`).
    package var pendingRequests: Int
    /// 방 알림을 껐거나(`prefs.chat_muted`) 그룹 알림을 껐다(`prefs.notify_muted`) — 탭·앱 배지 합계에서 뺀다(보완 (7)).
    package var chatMuted: Bool

    package init(id: String, name: String, memberCount: Int? = nil, chatUnread: Int = 0, pendingRequests: Int = 0, chatMuted: Bool = false) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.chatUnread = chatUnread
        self.pendingRequests = pendingRequests
        self.chatMuted = chatMuted
    }
}

/// 지금 탭에서 고른 그룹의 카드(그림 ①: 이름 · 역할 · 인원 · 공개 · 평균 · 근무 중 사람 · [대화방][초대][순위]).
package struct GroupCardState: Equatable, Sendable {
    package enum Role: Equatable, Sendable { case owner, deputy, member }

    package var groupID: String
    package var name: String
    package var role: Role
    package var isPublic: Bool
    /// 운영자가 관리하는 그룹(소마) — 초대 단추 · 톱니 관리 칸이 없다.
    package var adminManaged: Bool
    package var memberCount: Int
    /// 지금 근무 중(보이기를 켠 사람만 — 서버 판정 그대로).
    package var workingNames: [String]
    /// 이번 주 그룹 평균(초). nil = 아직 모름.
    package var averageSeconds: Int?
    package var chatUnread: Int
    package var pendingRequests: Int

    package init(groupID: String, name: String, role: Role = .member, isPublic: Bool = true, adminManaged: Bool = false,
                 memberCount: Int, workingNames: [String] = [], averageSeconds: Int? = nil, chatUnread: Int = 0, pendingRequests: Int = 0) {
        self.groupID = groupID
        self.name = name
        self.role = role
        self.isPublic = isPublic
        self.adminManaged = adminManaged
        self.memberCount = memberCount
        self.workingNames = workingNames
        self.averageSeconds = averageSeconds
        self.chatUnread = chatUnread
        self.pendingRequests = pendingRequests
    }

    package var canInvite: Bool { !adminManaged }
}

/// 메시지 탭 맨 위 '그룹 대화방' 묶음의 한 줄(B안 ④ · MS-05). 넘김 뒤 `team_chat_unread` 줄(+ `last`)에서 만든다.
package struct GroupChatRowState: Equatable, Identifiable, Sendable {
    package let id: String
    package var name: String
    package var memberCount: Int
    /// "다나: 금요일 리허설은 3시예요!" · 사진이면 "민준: 사진" · 글이 없으면 nil.
    package var lastLine: String?
    package var lastAt: Date?
    package var unread: Int
    /// 방 알림(chat_muted) 또는 그룹 알림(notify_muted)을 끔 — 빗금 종, 숫자는 회색, 배지 합계에서 뺌.
    package var muted: Bool

    package init(id: String, name: String, memberCount: Int, lastLine: String? = nil, lastAt: Date? = nil, unread: Int = 0, muted: Bool = false) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.lastLine = lastLine
        self.lastAt = lastAt
        self.unread = unread
        self.muted = muted
    }
}

/// 대화방 글 한 줄(B안 ⑤). 읽음 숫자는 없다(MS-04 — 읽음은 1:1 에만).
package struct GroupChatMessageState: Equatable, Identifiable, Sendable {
    package enum Kind: Equatable, Sendable { case text(String), photo, hiddenByOperator }

    package let id: Int64
    package var isMine: Bool
    /// nil = 탈퇴한 사용자(from_deleted).
    package var senderName: String?
    package var kind: Kind
    package var sentAt: Date
    /// 내가 보낸 글이 아직 서버에 안 닿았다(실패면 [다시 보내기]).
    package var isPending: Bool

    package init(id: Int64, isMine: Bool, senderName: String?, kind: Kind, sentAt: Date, isPending: Bool = false) {
        self.id = id
        self.isMine = isMine
        self.senderName = senderName
        self.kind = kind
        self.sentAt = sentAt
        self.isPending = isPending
    }
}

// MARK: - 순위 탭(B안 ⑦ · 명세 12)

/// 순위 탭 맨 위 칩: [전체] 또는 내 그룹 하나. [전체]는 순위 탭에서만 기억한다(지금 탭·위젯은 늘 그룹 하나를 본다).
package enum GroupRankingScope: Equatable, Sendable {
    case all
    case group(String)

    package var groupID: String? {
        if case .group(let id) = self { return id }
        return nil
    }
}

/// 전체 순위(AI 토큰·미니게임)에 나를 올리는 스위치가 있는 판. 근무(그룹 리그)는 그룹 단위라 해당 없음.
package enum GroupGlobalBoard: String, CaseIterable, Sendable {
    case tokens
    case minigame
}

/// 그룹 리그 한 줄(전체 × 근무 · 계약 team_league). 사람 이름·센터는 없다 — 그룹 이름·인원·1인당 평균·근무 중 수만.
package struct GroupLeagueRowState: Equatable, Identifiable, Sendable {
    /// 리그에 안 나가는 내 그룹(목록 아래 흐린 줄 · 자물쇠).
    package enum Lock: Equatable, Sendable {
        /// 비공개 그룹 — "비공개라 리그엔 안 나가요 · 우리만 봐요"(RK-05).
        case privateGroup
        /// 근무를 보이는 사람이 3명 미만 — "근무를 보이는 사람이 3명이 되면 리그에 나가요 · 우리만 봐요"(RK-06).
        case tooFew
    }

    package let id: String
    package var name: String
    /// 근무를 보이게 한 사람 수(visible_members — 리그 숫자는 이 사람들만 센다, PR-02).
    package var visibleMembers: Int
    package var workingCount: Int
    /// 1인당 평균(초).
    package var averageSeconds: Int
    package var isMine: Bool
    /// nil = 리그에 나가는 줄.
    package var lock: Lock?

    package init(id: String, name: String, visibleMembers: Int, workingCount: Int = 0, averageSeconds: Int,
                 isMine: Bool = false, lock: Lock? = nil) {
        self.id = id
        self.name = name
        self.visibleMembers = visibleMembers
        self.workingCount = workingCount
        self.averageSeconds = averageSeconds
        self.isMine = isMine
        self.lock = lock
    }
}

/// 그룹 안 사람별 근무 순위 한 줄(그룹 × 근무 · 계약 team_person_ranking). 그룹 화면 '이번 주 순위'와 같은 줄.
package struct GroupPersonRankRowState: Equatable, Identifiable, Sendable {
    package enum Status: Equatable, Sendable {
        /// 지금 근무 중 — 둘째 줄 초록 "지금 1시간 20분째".
        case working(seconds: Int)
        case resting
        case disconnected
        case focus
    }

    /// 사용자 id.
    package let id: String
    package var name: String
    package var seconds: Int
    package var role: GroupCardState.Role
    package var isMe: Bool
    package var status: Status?

    package init(id: String, name: String, seconds: Int, role: GroupCardState.Role = .member, isMe: Bool = false, status: Status? = nil) {
        self.id = id
        self.name = name
        self.seconds = seconds
        self.role = role
        self.isMe = isMe
        self.status = status
    }
}
