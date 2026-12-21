import CheckCore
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
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?

    package init(id: String, name: String, memberCount: Int? = nil, chatUnread: Int = 0, pendingRequests: Int = 0, chatMuted: Bool = false,
                 photoURL: URL? = nil) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.chatUnread = chatUnread
        self.pendingRequests = pendingRequests
        self.chatMuted = chatMuted
        self.photoURL = photoURL
    }
}

/// 〔1.0.24 · F03〕 토큰 · 미니게임 순위 요청에 싣는 범위(`p_scope` · `p_team_id`). 둘 다 nil 이면 지금 바이트(legacy —
/// 서버가 내 그룹 전부로 본다). 맥 `rankArguments` 와 같은 값.
package struct GroupRankArguments: Equatable, Sendable {
    package var scope: RankScope?
    package var teamID: String?

    package init(scope: RankScope?, teamID: String?) {
        self.scope = scope
        self.teamID = teamID
    }

    package static let none = GroupRankArguments(scope: nil, teamID: nil)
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
    /// 〔B3〕 지금 탭 카드 머리 얼굴 — 위 이름과 같은 사람(다른 사람 먼저 · 나는 끝), 최대 3.
    package var workingFaces: [GroupFaceState] = []
    /// 이번 주 그룹 평균(초). nil = 아직 모름.
    package var averageSeconds: Int?
    package var chatUnread: Int
    package var pendingRequests: Int
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?
    /// 〔1.0.24 · F25〕 운영자가 이 그룹 이름을 가렸다 — 그룹 화면 · 설정에 한 줄 안내.
    package var nameHidden: Bool
    /// 〔1.0.24 · 그룹 사진 바꾸기〕 운영자가 그룹 사진을 가렸다(`photo_hidden` = `photo_hidden_at is not null` — 경로와 상관없음, 계약 §8-3-12).
    package var photoHidden: Bool
    /// 운영자가 그룹 사진 바꾸기를 잠갔다(`photo_locked`).
    package var photoLocked: Bool
    /// 지금 사진을 내가 올렸다(`photo_mine` — 신고 고르기에서 [그룹 사진]을 뺀다, 계약 §8-1-10).
    package var photoMine: Bool

    package init(groupID: String, name: String, role: Role = .member, isPublic: Bool = true, adminManaged: Bool = false,
                 memberCount: Int, workingNames: [String] = [], averageSeconds: Int? = nil, chatUnread: Int = 0, pendingRequests: Int = 0,
                 photoURL: URL? = nil, nameHidden: Bool = false, photoHidden: Bool = false, photoLocked: Bool = false, photoMine: Bool = false) {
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
        self.photoURL = photoURL
        self.nameHidden = nameHidden
        self.photoHidden = photoHidden
        self.photoLocked = photoLocked
        self.photoMine = photoMine
    }

    package var canInvite: Bool { !adminManaged }
}

/// 〔B3〕 지금 탭 그룹 카드 머리의 근무 중 얼굴 하나(사진 우선 — 없으면 착용 캐릭터 · 이니셜).
package struct GroupFaceState: Equatable, Identifiable, Sendable {
    package let id: String
    package var name: String
    package var avatarURL: URL?
    package var character: String?

    package init(id: String, name: String, avatarURL: URL? = nil, character: String? = nil) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.character = character
    }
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
    /// 〔1.0.22〕 이 방 마지막 글 id(`team_chat_unread.last.message_id`) — [모두 읽음]이 서버에 '여기까지 읽음'으로 보낸다.
    package var lastMessageID: Int64?
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?
    /// 〔1.0.25 · '@이름'〕 안 읽은 글 가운데 나를 부른 글이 있다(`team_chat_unread.mentions_unread > 0`) — 배지 앞 '@'. 방 알림을 끈 방에도 선다.
    package var mentionsUnread: Bool

    package init(id: String, name: String, memberCount: Int, lastLine: String? = nil, lastAt: Date? = nil, unread: Int = 0, muted: Bool = false,
                 lastMessageID: Int64? = nil, photoURL: URL? = nil, mentionsUnread: Bool = false) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.lastLine = lastLine
        self.lastAt = lastAt
        self.unread = unread
        self.muted = muted
        self.lastMessageID = lastMessageID
        self.photoURL = photoURL
        self.mentionsUnread = mentionsUnread
    }
}

/// 대화방 글 한 줄(B안 ⑤). 읽음 숫자는 없다(MS-04 — 읽음은 1:1 에만).
package struct GroupChatMessageState: Equatable, Identifiable, Sendable {
    /// 사진 글: 그릴 수 있는 사진(서버 모양 · 이 방 경로일 때만 — 아니면 nil 자리표) + 설명(있으면).
    /// 〔1.0.24 · A46〕 가린 글은 가린 이로 가른다 — 운영자(`hiddenByOperator`) · 그룹장 · 부그룹장(`hiddenByLeader` — 그룹장 · 부그룹장이 다시 보이게 할 수 있다).
    /// 둘 다 본문 · 사진이 없는 자리표다(그룹장에게도 본문은 안 보인다 — 계약 §2-1).
    package enum Kind: Equatable, Sendable { case text(String), photo(MessagePhotoAttachment?, caption: String?), hiddenByOperator, hiddenByLeader }

    package let id: Int64
    package var isMine: Bool
    /// nil = 탈퇴한 사용자(from_deleted).
    package var senderName: String?
    package var kind: Kind
    package var sentAt: Date
    /// 내가 보낸 글이 아직 서버에 안 닿았다(실패면 [다시 보내기]).
    package var isPending: Bool
    /// 보내지 못했다 — 말풍선 옆 느낌표 · [다시 보내기].
    package var sendFailed: Bool
    /// 〔1.0.22 · 보내는 사람 사진〕 보낸 사람 id(`from.user_id`). nil = 탈퇴 · 모름 — 묶음에 잇지 않고 기본 그림이다.
    package var senderID: String?
    /// 보낸 사람 프로필 사진(`from.avatar_url`, http(s) 만). nil 이면 그 사람의 캐릭터 → 이니셜(다른 화면과 같은 규칙).
    package var senderAvatarURL: URL?
    /// 보낸 사람 착용 캐릭터(`from.character` — 캐릭터 표가 이 사람을 모를 때만 쓰는 힌트).
    package var senderCharacter: String?
    /// 〔1.0.25 · '@이름'〕 서버가 준 부른 자리(본문 UTF-16 — 가린 글은 없음). 말풍선이 그린 글에 옮겨 칠한다.
    package var mentions: [GroupChatMention]
    /// 〔1.0.25 · '@이름'〕 남이 나를 부른 글(금색 테두리) — 내 글 · 가린 글은 아니다.
    package var callsMe: Bool
    /// 〔1.0.25 · 반응〕 말풍선 밑 칩(표 차례 · 가린 글은 없음 — 공용 `reactionChips`). 반응 문이 꺼져 있어도 실려 온 칩은 그린다(누르기만 없음).
    package var reactions: [ChatReactionChip]
    /// 〔답장 · 계약 §2〕 이 글이 답장이면 원글 요약(내 시점 · 읽을 때마다 서버가 원글에서 꺼낸 값). 가린 글 · 보통 글 = nil.
    package var reply: ChatReplyTo?

    package init(id: Int64, isMine: Bool, senderName: String?, kind: Kind, sentAt: Date, isPending: Bool = false, sendFailed: Bool = false,
                 senderID: String? = nil, senderAvatarURL: URL? = nil, senderCharacter: String? = nil,
                 mentions: [GroupChatMention] = [], callsMe: Bool = false, reactions: [ChatReactionChip] = [], reply: ChatReplyTo? = nil) {
        self.id = id
        self.isMine = isMine
        self.senderName = senderName
        self.kind = kind
        self.sentAt = sentAt
        self.isPending = isPending
        self.sendFailed = sendFailed
        self.senderID = senderID
        self.senderAvatarURL = senderAvatarURL
        self.senderCharacter = senderCharacter
        self.mentions = mentions
        self.callsMe = callsMe
        self.reactions = reactions
        self.reply = reply
    }

    /// 가린 글 자리표인가(운영자 · 그룹장 어느 쪽이든).
    package var isHidden: Bool {
        switch kind {
        case .hiddenByOperator, .hiddenByLeader: true
        case .text, .photo: false
        }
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
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?
    /// 운영자가 이름을 가린 남의 그룹(서버 `name_hidden`) — 이름 신고 입구는 없고, 사진이 보이면 [그룹 사진 신고]만(`GroupsRules.leagueReport` — 1.0.24).
    package var nameHidden: Bool
    /// 〔1.0.25 출시 전 R49〕 그룹 주간 목표(시간 · 서버 `weekly_goal_hours`). 모르면 nil — '목표 n시간' 조각 · 달성 % 를 쓰지 않는다.
    package var weeklyGoalHours: Int?

    package init(id: String, name: String, visibleMembers: Int, workingCount: Int = 0, averageSeconds: Int,
                 isMine: Bool = false, lock: Lock? = nil, photoURL: URL? = nil, nameHidden: Bool = false, weeklyGoalHours: Int? = nil) {
        self.id = id
        self.name = name
        self.visibleMembers = visibleMembers
        self.workingCount = workingCount
        self.averageSeconds = averageSeconds
        self.isMine = isMine
        self.lock = lock
        self.photoURL = photoURL
        self.nameHidden = nameHidden
        self.weeklyGoalHours = weeklyGoalHours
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
    /// 〔1.0.23 · 덧붙임 1〕 서버 등수(`PersonRankRow.rank` — 동점이면 같은 등수). nil 이면(옛 서버 · 데모) 줄 자리 + 1(`displayRank`).
    package var rank: Int?
    /// 〔1.0.24 얼굴 규칙 #d_ZyQZSTg31DEm〕 줄 얼굴 사진(서버 `avatar_url` — 빈 글자는 nil). 내 줄도 사진 먼저.
    package var avatarURL: URL?
    /// 줄이 실어 온 착용 캐릭터(사진이 없고 표가 이 사람을 모를 때 쓰는 힌트).
    package var character: String?

    package init(id: String, name: String, seconds: Int, role: GroupCardState.Role = .member, isMe: Bool = false, status: Status? = nil,
                 rank: Int? = nil, avatarURL: URL? = nil, character: String? = nil) {
        self.id = id
        self.name = name
        self.seconds = seconds
        self.role = role
        self.isMe = isMe
        self.status = status
        self.rank = rank
        self.avatarURL = avatarURL
        self.character = character
    }

    /// 화면에 쓰는 등수 — 서버 등수, 없으면 줄 자리 + 1. 그룹 화면 · 순위 탭 · 프로필이 같은 숫자를 쓴다.
    package func displayRank(index: Int) -> Int { rank.map { max(1, $0) } ?? index + 1 }
}

// MARK: - 그룹 화면 · 설정 · 초대 · 내 그룹(그림 ②③⑥ · 명세 3·4·5·8·9)

/// 이 그룹에서 '나에게만 적용'되는 설정(`team_mine` 줄 `prefs` · 쓰기 `team_set_my_prefs` — 계약 l.420).
package struct GroupMyPrefs: Equatable, Sendable {
    /// 이 그룹에 내 근무 보이기(처음 켬 — PR-02).
    package var showWork: Bool
    /// 이 그룹 알림 끄기(소식은 그대로, 소리·알림만 끔 — NT-02). 켜면 대화방도 배지 합계에서 빠진다.
    package var notifyMuted: Bool
    /// 맥 출근 인사 · 목표 말풍선(처음 켬 — NT-01). 폰은 스위치만 둔다.
    package var celebrate: Bool

    package init(showWork: Bool = true, notifyMuted: Bool = false, celebrate: Bool = true) {
        self.showWork = showWork
        self.notifyMuted = notifyMuted
        self.celebrate = celebrate
    }
}

/// 그룹 설정 스위치 이름(나에게만 · 그룹장 칸 공용). 저장 실패면 원래대로 돌린다(명세 4-1).
package enum GroupSwitch: String, CaseIterable, Sendable {
    case showWork = "show_work"
    case notifyMuted = "notify_muted"
    case celebrate
    /// 그룹장만 — '승인 받고 들이기'(`team_update{join_policy}`).
    case joinNeedsApproval = "join_policy"
    /// 그룹장만 — '그룹원도 초대하기'(`team_update{invite_by_members}`).
    case inviteByMembers = "invite_by_members"
    /// 대화방 머리 종 — '이 방 알림 끄기'(`team_set_my_prefs{chat_muted}`). 값은 대화방 줄(`GroupChatRowState.muted`)이 쥔다.
    case chatMuted = "chat_muted"

    /// 그룹 전체 설정(그룹장만 바꾼다)인가. 아니면 나에게만 적용.
    package var isGroupWide: Bool { self == .joinNeedsApproval || self == .inviteByMembers }
}

/// 초대 코드(`team_mine.invite` — 계약 l.419·l.442). 링크는 서버가 주는 글자 그대로 쓴다(◇38 — 앱이 주소를 짓지 않는다).
package struct GroupInviteState: Equatable, Sendable {
    package var code: String
    package var link: String
    /// nil = 만료 없음.
    package var expiresAt: Date?
    /// nil = 횟수 제한 없음.
    package var maxUses: Int?
    package var usedCount: Int

    package init(code: String, link: String, expiresAt: Date? = nil, maxUses: Int? = nil, usedCount: Int = 0) {
        self.code = code
        self.link = link
        self.expiresAt = expiresAt
        self.maxUses = maxUses
        self.usedCount = usedCount
    }
}

/// 받은 가입 요청 한 줄(그룹장 · 부그룹장 — `team_requests`). 그룹 밖 사람이라 별명 · 캐릭터만 온다(SF-04).
package struct GroupJoinRequestState: Equatable, Identifiable, Sendable {
    /// 서버 `request_id`.
    package let id: String
    package var userID: String
    package var name: String
    package var requestedAt: Date
    /// 〔1.0.24〕 서버가 실어 주는 착용 캐릭터(그룹 밖이라 사진은 안 온다 — 힌트로 이니셜 깜박임만 막는다).
    package var character: String?

    package init(id: String, userID: String, name: String, requestedAt: Date, character: String? = nil) {
        self.id = id
        self.userID = userID
        self.name = name
        self.requestedAt = requestedAt
        self.character = character
    }
}

/// 내가 보낸, 아직 승인을 기다리는 요청(`team_mine.requests_out` — 계약 판 1 §13).
package struct GroupOutgoingRequestState: Equatable, Identifiable, Sendable {
    package let id: String
    package var groupID: String
    package var name: String
    package var createdAt: Date
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?
    /// 〔1.0.25 · GGL §3-2〕 들기 전 한 줄('오목·체스는 이 그룹 사람끼리 할 수 없어요' — GGL v2) — 막힘 없음 · 꺼짐(칸 없음) · 모르는 키뿐이면 nil.
    package var gameBlocksLine: String?

    package init(id: String, groupID: String, name: String, createdAt: Date, photoURL: URL? = nil, gameBlocksLine: String? = nil) {
        self.gameBlocksLine = gameBlocksLine
        self.id = id
        self.groupID = groupID
        self.name = name
        self.createdAt = createdAt
        self.photoURL = photoURL
    }
}

/// 멤버 한 사람(`team_status_board.members[]` — 계약 판 1 I). 정지된 사람은 이름만 보인다(계약 l.314).
package struct GroupMemberState: Equatable, Identifiable, Sendable {
    package let id: String
    package var name: String
    package var role: GroupCardState.Role
    package var isMe: Bool
    /// 센터 칩(서버가 줄 때만 — 소마 안에서만 준다, RG-01).
    package var center: String?
    package var isSuspended: Bool
    /// 〔1.0.24 얼굴 규칙 #d_ZyQZSTg31DEm〕 줄 얼굴 사진(보드 `avatar_url` — 빈 글자는 nil). 나도 사진 먼저.
    package var avatarURL: URL?
    /// 보드가 실어 온 착용 캐릭터(사진이 없고 표가 이 사람을 모를 때 쓰는 힌트).
    package var character: String?

    package init(id: String, name: String, role: GroupCardState.Role = .member, isMe: Bool = false, center: String? = nil, isSuspended: Bool = false,
                 avatarURL: URL? = nil, character: String? = nil) {
        self.id = id
        self.name = name
        self.role = role
        self.isMe = isMe
        self.center = center
        self.isSuspended = isSuspended
        self.avatarURL = avatarURL
        self.character = character
    }
}

/// 그룹 화면(그림 ③) · 톱니 설정 · 초대 시트가 함께 보는 한 그룹의 자세한 상태. 카드(`GroupCardState`)에 없는 것만 든다.
/// 넘김 뒤 `team_mine` 줄 + `team_status_board` + `team_requests` 에서 만든다.
package struct GroupHomeState: Equatable, Sendable {
    package var groupID: String
    /// 인원 상한(GR-06 — 50). nil = 서버가 주지 않음(운영자 관리 그룹 등) — 인원만 보인다.
    package var memberLimit: Int?
    /// 1인당 주 목표(시간). nil = 목표 없음.
    package var weeklyGoalHours: Int?
    package var prefs: GroupMyPrefs
    package var joinNeedsApproval: Bool
    package var inviteByMembers: Bool
    /// nil = 초대 입구가 없다(소마 · 그룹원 초대를 막은 그룹의 그룹원).
    package var invite: GroupInviteState?
    package var requests: [GroupJoinRequestState]
    package var members: [GroupMemberState]
    /// 〔1.0.25 · GGL §3-2〕 이 그룹이 막은 게임(`team_mine.teams[].game_blocks` — §2 차례 · 아는 키만 · `["all"]` 이면 모두). nil = 칸 없음(스위치 꺼짐 · 옛 서버).
    package var gameBlocks: [String]?

    package init(groupID: String, memberLimit: Int? = 50, weeklyGoalHours: Int? = nil, prefs: GroupMyPrefs = GroupMyPrefs(),
                 joinNeedsApproval: Bool = false, inviteByMembers: Bool = false, invite: GroupInviteState? = nil,
                 requests: [GroupJoinRequestState] = [], members: [GroupMemberState] = [], gameBlocks: [String]? = nil) {
        self.gameBlocks = gameBlocks
        self.groupID = groupID
        self.memberLimit = memberLimit
        self.weeklyGoalHours = weeklyGoalHours
        self.prefs = prefs
        self.joinNeedsApproval = joinNeedsApproval
        self.inviteByMembers = inviteByMembers
        self.invite = invite
        self.requests = requests
        self.members = members
    }

    package var deputyNames: [String] { members.filter { $0.role == .deputy }.map(\.name) }
}

/// 새 그룹을 만들 수 있나(`my_account` — GR-04 · SF-10). 내 그룹 시트 '새 그룹 만들기' 부제를 가른다.
/// 〔1.0.25 · 그룹 만들 때 사진 필수 §3〕 그룹 화면 맨 위 띠(그룹장 · 부그룹장 · 문 열림 · 보이는 사진 없음). 판정 `GroupsRules.photoBand`.
package enum GroupPhotoBand: Equatable, Sendable {
    /// ① 사진 없음(지금 사진 없는 그룹 · 옛 앱으로 만든 그룹) — [올리기].
    case prompt
    /// ② 만든 직후 올리기 실패 — [다시 올리기](든 JPEG 을 고르기 없이 올린다).
    case failed
    /// ③ 운영자가 가림 — [올리기].
    case hidden
    /// ④ 운영자가 잠금 — 단추 없음.
    case locked

    package var title: String {
        switch self {
        case .prompt: return GroupsText.bandPromptTitle
        case .failed: return GroupsText.bandFailedTitle
        case .hidden: return GroupsText.bandHiddenTitle
        case .locked: return GroupsText.bandLockedTitle
        }
    }

    package var detail: String? {
        switch self {
        case .prompt: return GroupsText.bandPromptDetail
        case .failed: return GroupsText.bandFailedDetail
        case .hidden: return GroupsText.bandHiddenDetail
        case .locked: return nil
        }
    }

    package var button: String? {
        switch self {
        case .prompt, .hidden: return GroupsText.bandUpload
        case .failed: return GroupsText.bandRetry
        case .locked: return nil
        }
    }

    /// 실패 띠는 빨간 결(공통 §3 'danger 옅은 바탕').
    package var isError: Bool { self == .failed }
}

package enum GroupCreateAbility: Equatable, Sendable {
    case allowed
    /// 이메일로 가입한 계정 — 구글 · 애플 계정만 만든다.
    case needsSocialAccount
    case suspended
}

/// 가입 요청 [승인]의 서버 답(`team_request_decide` — 명세 9-2).
package enum GroupRequestDecision: Equatable, Sendable {
    case ok
    case full
    case limitTeams
    case notFound
    case failed
}

/// 그룹 나가기 확인의 갈래(명세 4-3).
package enum GroupLeaveConfirm: Equatable, Sendable {
    /// 그룹원 · 부그룹장.
    case member
    /// 그룹장인데 다른 사람이 있다 — 확인 대신 '그룹장을 넘긴 뒤에' 안내 + [그룹장 넘기기].
    case ownerMustTransfer
    /// 그룹장 혼자 — 나가면 해산(7일 뒤 지움).
    case ownerAlone
    /// 운영자 관리 그룹(소마).
    case adminManaged
}

/// 멤버 화면 ⋯ 메뉴의 관리 동작(명세 4-2). 메시지 · 차단 · 신고는 사람 시트 몫이라 여기 없다.
package enum GroupMemberAction: Equatable, Sendable {
    case makeDeputy
    case removeDeputy
    case transferOwner
    case kick
}

/// 코드 · 공개 목록 · 링크로 들어가기의 서버 답(`team_join` · `team_join_public` — 명세 9-3).
package enum GroupJoinOutcome: Equatable, Sendable {
    /// 들어왔다(그 그룹을 고르고 그룹 화면을 연다).
    case joined(groupID: String, name: String)
    /// 승인을 기다린다(서버가 준 요청 id — [요청 취소]에 쓴다).
    case requested(requestID: String?)
    /// 이미 든 그룹(그 그룹을 연다).
    case alreadyMember(groupID: String)
    case notFound
    case expired
    case usedUp
    case full
    case limitTeams
    case suspended
    case failed
}

// MARK: - 만들기 · 공개 그룹 찾기 · 미리보기 · 신고(명세 6 · 7 · 10)

/// 새 그룹 만들기 칸(명세 6). 목표 처음 값은 지금 팀 만들기와 같은 60.
package struct GroupCreateDraft: Equatable, Sendable {
    package var name: String
    package var isPublic: Bool
    package var needsApproval: Bool
    package var weeklyGoalHours: Int

    package init(name: String = "", isPublic: Bool = true, needsApproval: Bool = false, weeklyGoalHours: Int = 60) {
        self.name = name
        self.isPublic = isPublic
        self.needsApproval = needsApproval
        self.weeklyGoalHours = weeklyGoalHours
    }
}

/// `team_create` 의 답(명세 6 결과).
package enum GroupCreateOutcome: Equatable, Sendable {
    case created(groupID: String, name: String, invite: GroupInviteState?)
    case notAllowed
    case limitTeams
    case limitCreated
    case limitDaily
    case nameInvalid
    case suspended
    case failed
}

/// 공개 그룹 목록 한 줄 · 미리보기 머리(`team_public_list` 줄 · `team_preview` — 계약 l.405-406).
package struct GroupPublicRowState: Equatable, Identifiable, Sendable {
    package let id: String
    package var name: String
    package var memberCount: Int
    package var weeklyGoalHours: Int?
    package var isPublic: Bool
    /// 승인제(join_policy = approval).
    package var needsApproval: Bool
    /// 이미 든 그룹 — '내 그룹' 칩(단추 없음).
    package var isMember: Bool
    /// 내가 보낸 요청이 승인을 기다린다(요청 id).
    package var pendingRequestID: String?
    /// 그룹 사진 공개 주소(계약 group-photo-1206 — 꼴이 틀리거나 없으면 nil = 첫 글자 네모).
    package var photoURL: URL?
    /// 〔1.0.24〕 운영자가 이름을 가린 공개 그룹(서버가 `name` 을 null 로 준다 — 계약 §8-5-3). 이 줄의 신고는 [그룹 사진]만.
    package var nameHidden: Bool
    /// 〔1.0.25 · GGL §3-2〕 들기 전 한 줄('오목·체스는 이 그룹 사람끼리 할 수 없어요' — GGL v2) — 막힘 없음 · 꺼짐(칸 없음) · 모르는 키뿐이면 nil.
    package var gameBlocksLine: String?

    package init(id: String, name: String, memberCount: Int, weeklyGoalHours: Int? = nil, isPublic: Bool = true,
                 needsApproval: Bool = false, isMember: Bool = false, pendingRequestID: String? = nil, photoURL: URL? = nil,
                 nameHidden: Bool = false, gameBlocksLine: String? = nil) {
        self.gameBlocksLine = gameBlocksLine
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.weeklyGoalHours = weeklyGoalHours
        self.isPublic = isPublic
        self.needsApproval = needsApproval
        self.isMember = isMember
        self.pendingRequestID = pendingRequestID
        self.photoURL = photoURL
        self.nameHidden = nameHidden
    }
}

/// 공개 목록 한 쪽(`next` = 다음 쪽 커서, nil 이면 끝).
package struct GroupPublicPage: Equatable, Sendable {
    package var rows: [GroupPublicRowState]
    package var next: String?

    package init(rows: [GroupPublicRowState], next: String? = nil) {
        self.rows = rows
        self.next = next
    }
}

/// 초대 링크 미리보기(`team_preview` — 명세 10).
package enum GroupPreviewOutcome: Equatable, Sendable {
    case found(GroupPublicRowState)
    case notFound
    case expired
    case usedUp
    case full
    case alreadyMember(groupID: String)
    case failed
}

/// 신고 대상(명세 7-3 · 계약 §3-11 `report_target` kind): 그룹 이름(team_name) · 대화 글(team_chat) · 사람(profile).
package enum GroupReportTarget: Equatable, Sendable {
    case group(groupID: String)
    /// 〔1.0.24〕 그룹 사진 신고(`report_target(team_photo, p_team_id)` — 계약 §2-6).
    case groupPhoto(groupID: String)
    case chatMessage(groupID: String, messageID: Int64)
    /// 사람 신고 — 서버는 닿을 수 있는 사람만 받는다(아니면 invalid, §13-7 11-26). 차단보다 먼저 보낸다.
    case profile(userID: String)
    /// 〔1.0.25 · F11〕 대결 판의 상대(`report_target('duel_match', p_target_user, p_ref = 판 id)`). 판 id 를 모르면 nil(사람만 싣는다).
    case duelMatch(userID: String, matchID: String?)
    /// 〔1.0.25 · F11〕 대기방 줄의 방장(`report_target('duel_room', p_target_user, p_ref = 방 id)`).
    case duelRoom(userID: String, roomID: String?)
}

/// 신고 이유는 CheckCore `ContentReportReason`(spam · harassment · inappropriate · other) 그대로 쓴다 — 서버 `report_target` 과
/// `report_content` 가 같은 CHECK 넷만 받는다(다른 글자는 `invalid_reason`). 화면 글자도 1:1 신고 · 운영자 화면과 같다.

/// 〔1.0.24〕 그룹 대화방 끝이 바뀐 결과(`GroupsRules.chatArrival`).
package struct GroupChatArrival: Equatable, Sendable {
    /// 맨 밑에서 다시 선다(처음 연 방 · 틈).
    package var jumps: Bool
    package var arrival: MessagesArrival
    /// 다음에 쥘 '본 가장 큰 서버 글 id'(작아지지 않는다).
    package var seenMaxID: Int64?
}

/// 〔1.0.24〕 그룹 대화방 끝을 재는 열쇠 — 끝 줄 id(보내는 중 포함)와 가장 큰 서버 글 id. 둘 중 하나만 바뀌어도 본다
/// (보내는 중인 내 글이 끝에 있는 동안 남의 글이 그 앞에 붙으면 끝 줄 id 는 그대로다).
package struct GroupChatTail: Equatable, Sendable {
    package var lastID: Int64?
    package var maxServerID: Int64?

    package init(_ messages: [GroupChatMessageState]) {
        lastID = messages.last?.id
        maxServerID = messages.lazy.filter { $0.id > 0 }.map(\.id).max()
    }
}

/// 〔1.0.24 · 그룹 사진 바꾸기〕 `team_photo_begin` · 올리기 · `team_set_photo` / `team_remove_photo` 의 결과(인계 B3-5).
package enum GroupPhotoOutcome: Equatable, Sendable {
    /// 바뀜 · 지워짐 — 서버가 돌려준 `team__mine_row` 의 값.
    case changed(photoURL: URL?, hidden: Bool, locked: Bool, mine: Bool)
    /// `forbidden{role}` — 그룹장 · 부그룹장 아님 · 그룹원 아님 · 해산.
    case forbidden
    /// `forbidden{photo_locked}` — 운영자가 잠금.
    case locked
    case suspended
    /// `rate_limited`(begin 만 — 하루 10번).
    case rateLimited
    /// `not_enabled` · `unauthorized` · 함수 없음 — 입구를 숨긴다.
    case notEnabled
    /// `invalid` · `invalid_photo` · Storage 실패 · 망 · 모르는 값.
    case failed
}

/// 〔1.0.24〕 그룹 설정 사진 칸 안내 줄(`GroupsRules.photoNote` — 잠금이 가림보다 앞선다).
package enum GroupPhotoNote: Equatable, Sendable {
    case locked
    case hidden
}

/// 〔1.0.24〕 리그 · 공개 줄의 신고 입구(`GroupsRules.leagueReport` · `publicReport` — 계약 §8-3-4 · §8-5-3 · §8-7-1).
package enum GroupLeagueReport: Equatable, Sendable {
    /// 이름이 보이는 줄 — 지금처럼 그룹 신고(사진이 있으면 시트 첫 걸음에서 고른다).
    case group
    /// 이름 가린 남의 줄 · 사진 보임 — [그룹 사진 신고]만.
    case photoOnly
}

/// 〔1.0.24〕 그룹 신고 시트의 첫 걸음(`GroupsRules.reportChoices`).
package enum GroupReportChoice: Equatable, Sendable {
    case name
    case photo
}
