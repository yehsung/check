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
