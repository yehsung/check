import Foundation

// 계약 §3-2 — 내 그룹 목록·미리보기·찾기·만들기·들어가기·요청·관리. 서버 키는 team_id 그대로, 클라 이름은 Group*.

// MARK: - team_mine

/// `team_mine()` 응답 = `work_tick_v2.teams`. legacy 모드면 지금 팀을 같은 모양으로(한 줄 또는 빈 목록).
package struct GroupList: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var mode: ServerMode?
    package var teams: [GroupSummary]?
    /// 내가 낸 **대기 중** 가입 요청(계약 판 1 §13-7 11-26 더함) — 앱을 다시 켜도 '승인 기다리는 중'·[요청 거두기]를 그린다.
    /// legacy 는 `[]`, 옛 서버(칸 없음)는 nil.
    package var requestsOut: [GroupOutgoingRequest]?
    /// 〔GGL §3-3〕 내게 걸린 막힘 합계(`team_mine.blocked_games` — 켜짐일 때만 온다). 없는 키 = 막힘 없음 · `all` 은 키마다 펼쳐 온다.
    /// **모든 게임 입구가 이 칸 하나를 같이 읽는다** — 화면은 `GameBlocks.of(switchOn:rows: blockedGameRows)` 로.
    package var blockedGames: GroupBlockedGameList?

    package init(status: RPCStatus? = .ok, mode: ServerMode? = .legacy, teams: [GroupSummary]? = [],
                 requestsOut: [GroupOutgoingRequest]? = nil, blockedGames: [GroupBlockedGame]? = nil) {
        self.status = status
        self.mode = mode
        self.teams = teams
        self.requestsOut = requestsOut
        self.blockedGames = blockedGames.map(GroupBlockedGameList.init)
    }

    /// 막힘 줄(칸이 없으면 nil — 꺼짐 · 옛 서버).
    package var blockedGameRows: [GroupBlockedGame]? { blockedGames?.rows }

    /// 처음 든 그룹 먼저(서버 순서 그대로). 상한(5)을 가정하지 않는다 — 소마가 상한에 드는지 질문 Q25.
    package var groups: [GroupSummary] { teams ?? [] }
    package var outgoingRequests: [GroupOutgoingRequest] { requestsOut ?? [] }
    /// 승인 기다리는 내 요청(없으면 빈 목록). `outgoingRequests` 와 같은 값(공용 층 07be68e9 이름).
    package var pendingOutgoing: [GroupOutgoingRequest] { requestsOut ?? [] }
}

/// `team_mine.requests_out[]` 한 줄 `{request_id, team_id, name, created_at}`(계약 §13-7). 거둘 때는 `cancelJoinRequest(teamID:)`.
package struct GroupOutgoingRequest: Decodable, Equatable, Sendable, Identifiable {
    package let requestId: String
    package var teamId: String?
    package var name: String?
    package var createdAt: ServerInstant?
    /// 그룹 사진 경로(계약 group-photo-1206 §2-4 · `team_mine.requests_out[].photo_path`). 주소는 `GroupPhoto.url(path:)`.
    package var photoPath: String?
    /// 〔GGL §3-2〕 그 그룹이 막은 게임(켜짐일 때만) — 가입 요청 줄 한 줄(`GameBlockText.preJoinLine`).
    package var gameBlocks: GameBlockList?
    package var id: String { requestId }

    package init(requestId: String, teamId: String? = nil, name: String? = nil) {
        self.requestId = requestId
        self.teamId = teamId
        self.name = name
    }
}

/// `team_mine` 한 줄.
package struct GroupSummary: Decodable, Equatable, Sendable, Identifiable {
    package let teamId: String
    package var name: String?
    package var role: GroupRole?
    package var visibility: GroupVisibility?
    package var joinPolicy: GroupJoinPolicy?
    package var adminManaged: Bool?
    package var memberCount: Int?
    package var memberCap: Int?
    package var weeklyGoalHours: Int?
    package var joinedAt: ServerInstant?
    package var prefs: GroupPrefs?
    /// 그룹원 누구나 초대 코드를 꺼낼 수 있나(계약 §13-7 — 그룹원 누구나 이 칸을 본다). 바꾸기는 `GroupPatch.inviteByMembers`.
    package var inviteByMembers: Bool?
    /// 코드를 꺼낼 수 있는 사람에게만(그룹장·부그룹장, `invite_by_members` 면 그룹원). 아니면 null.
    /// legacy 는 그룹원 모두에게 `{code, link, expires_at:null, max_uses:null, uses:0}`(§13-6 B).
    package var invite: GroupInvite?
    package var pendingRequests: Int?
    package var chatUnread: Int?
    /// 그룹 사진(계약 group-photo-1206 §2-4 · `team__mine_row`). 경로 꼴은 `GroupPhoto.isValidPath`. 가린 사진이면 서버가 경로를 null 로 준다.
    package var photoPath: String?
    /// 운영자가 사진을 가렸다(1.0.23 은 디코드만 — 1.0.24 바꾸기 칸이 쓴다).
    package var photoHidden: Bool?
    /// 운영자가 사진 바꾸기를 잠갔다(1.0.23 은 디코드만).
    package var photoLocked: Bool?
    /// 지금 사진을 내가 올렸다(`photo_by = 나`, 계약 §8-1-10 — 1.0.24 신고 고르기가 쓴다).
    package var photoMine: Bool?
    /// 소마 그룹인가(계약 §8-6 · 키 `is_soma` — 디코드만, 화면에서 쓰는 곳 없음).
    package var isSoma: Bool?
    /// 〔GGL §3-2〕 이 그룹이 막은 게임(`team__mine_row.game_blocks` — 켜짐일 때만, 그룹원 모두). 그룹 설정 '막은 게임' 칸 ·
    /// 그룹 순위에서 막은 게임 칩 숨기기가 읽는다. 화면 값은 `GameBlockKey.normalized(gameBlocks?.keys)`.
    package var gameBlocks: GameBlockList?
    /// 〔1.0.24 · F25〕 운영자가 이름을 가렸다(`team__mine_row` `name_hidden` — 그룹원에게는 이름을 그대로 주고 이 깃발만 켠다).
    /// 그룹 밖(목록 · 리그 · 초대 미리보기)에서는 이름이 null 이다. 그룹장이 이름을 바꿔도 풀리지 않는다(운영자만 푼다).
    package var nameHidden: Bool?

    package var id: String { teamId }

    package init(teamId: String, name: String? = nil, role: GroupRole? = nil, weeklyGoalHours: Int? = nil) {
        self.teamId = teamId
        self.name = name
        self.role = role
        self.weeklyGoalHours = weeklyGoalHours
    }
}

/// 그룹마다 내 설정 넷. 응답(`team_mine.prefs` · `team_set_my_prefs.prefs`)이자 **쓰기 패치**(nil 칸은 키가 빠진다 = 안 바꿈).
package struct GroupPrefs: Codable, Equatable, Sendable {
    package var showWork: Bool?
    package var notifyMuted: Bool?
    package var chatMuted: Bool?
    package var celebrate: Bool?

    package init(showWork: Bool? = nil, notifyMuted: Bool? = nil, chatMuted: Bool? = nil, celebrate: Bool? = nil) {
        self.showWork = showWork
        self.notifyMuted = notifyMuted
        self.chatMuted = chatMuted
        self.celebrate = celebrate
    }
}

package struct GroupInvite: Decodable, Equatable, Sendable {
    package var code: String?
    package var expiresAt: ServerInstant?
    package var maxUses: Int?
    package var uses: Int?
    /// `https://<랜딩 주소>/g/<code>`(DV-14). 클라는 주소를 만들지 않고 이 값을 쓴다.
    package var link: String?
}

// MARK: - team_preview · team_public_list

/// `team_preview(p_code)`(anon·허용 경로). **team_id 가 없다.** status: ok·not_found·expired·used_up·full·not_enabled.
package struct GroupPreviewResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var team: GroupPreview?
}

package struct GroupPreview: Decodable, Equatable, Sendable {
    /// 그룹 id — **로그인한 사람에게만** 온다(anon · 랜딩엔 없음, G04b · 계약 §13-7). 그룹 id 는 이 코드베이스 어디서나 글자다(`teamId`).
    package var id: String?
    package var name: String?
    package var memberCount: Int?
    package var weeklyGoalHours: Int?
    package var joinPolicy: GroupJoinPolicy?
    package var visibility: GroupVisibility?
    /// 이미 든 그룹인가 — 로그인한 사람에게만 온다(JSON `is_member`). 참이면 만료 · 횟수 다 씀 · 가득 · 운영자 관리여도
    /// `status: ok` 로 온다 → 화면은 '이미 든 그룹이에요 [열기]'(`id` 로 연다 — 이름으로 찾지 않는다).
    package var isMember: Bool?
    /// 그룹 사진 경로(anon · 비공개 포함 — 계약 group-photo-1206 §2-4). 소마는 서버 깃발이 켜진 동안 `expired` 라 오지 않는다(§8-4).
    package var photoPath: String?
    /// 〔GGL §3-2〕 이 그룹이 막은 게임(켜짐일 때만 · 로그인 전 포함 — 키만, 사람 정보 없음). 미리보기 한 줄(`GameBlockText.preJoinLine`).
    package var gameBlocks: GameBlockList?

    // 디코더는 `.convertFromSnakeCase`(ServerTypes 머리말) — JSON `id` · `is_member` · `photo_path` 가 아래 칸으로 온다.
    // ★ 손으로 쓴 키 목록이다 — 칸을 더하면 여기도 더한다(빠지면 늘 nil).
    private enum CodingKeys: String, CodingKey {
        case id, name, memberCount, weeklyGoalHours, joinPolicy, visibility, isMember, photoPath, gameBlocks
    }

    package init(id: String? = nil, name: String? = nil, memberCount: Int? = nil, weeklyGoalHours: Int? = nil,
                 joinPolicy: GroupJoinPolicy? = nil, visibility: GroupVisibility? = nil, isMember: Bool? = nil,
                 photoPath: String? = nil, gameBlocks: [String]? = nil) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.weeklyGoalHours = weeklyGoalHours
        self.joinPolicy = joinPolicy
        self.visibility = visibility
        self.isMember = isMember
        self.photoPath = photoPath
        self.gameBlocks = gameBlocks.map(GameBlockList.init)
    }
}

/// `team_public_list(p_query, p_limit, p_after)`. status: ok·not_enabled.
package struct PublicGroupPage: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [PublicGroupItem]?
    package var next: ServerCursor?
}

package struct PublicGroupItem: Decodable, Equatable, Sendable, Identifiable {
    package let teamId: String
    package var name: String?
    package var memberCount: Int?
    package var joinPolicy: GroupJoinPolicy?
    package var weeklyGoalHours: Int?
    package var createdAt: ServerInstant?
    /// 그룹 사진 경로(계약 group-photo-1206 §2-4 · `team_public_list.items[].photo_path`).
    package var photoPath: String?
    /// 〔GGL §3-2〕 이 그룹이 막은 게임(켜짐일 때만) — 공개 목록 줄 한 줄(`GameBlockText.preJoinLine`).
    package var gameBlocks: GameBlockList?
    package var id: String { teamId }
}

// MARK: - 쓰기 응답

/// `team_create`. status: ok·not_allowed·limit_teams·limit_created·limit_daily·name_invalid·suspended·not_enabled.
package struct GroupCreateResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var teamId: String?
    package var inviteCode: String?
}

/// `team_join` · `team_join_public`. status: ok·requested·already_member·not_found·expired·used_up·full·limit_teams·suspended·not_enabled.
/// `requested` 일 때 team_id 가 오는지 질문 Q21.
package struct GroupJoinResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var teamId: String?

    package init(status: RPCStatus?, teamId: String? = nil) {
        self.status = status
        self.teamId = teamId
    }
}

/// `team_requests(p_team_id)`(그룹장·부그룹장). status: ok·forbidden. `next` 없음.
package struct GroupJoinRequestList: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [GroupJoinRequest]?
}

package struct GroupJoinRequest: Decodable, Equatable, Sendable, Identifiable {
    package let requestId: String
    /// 그룹 밖 사람이라 별명·캐릭터만 온다(나머지 nil).
    package var user: PersonCard?
    package var createdAt: ServerInstant?
    package var id: String { requestId }
}

/// `team_leave`. status: ok·owner_must_transfer·not_member. 혼자인 그룹장 = 해산으로 끝남 — 그때 모양은 질문 Q21(제안 칸 둘).
package struct GroupLeaveResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var disbanded: Bool?
    package var purgeAt: ServerInstant?
}

/// `team_disband`. status: ok·forbidden.
package struct GroupDisbandResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var purgeAt: ServerInstant?
}

/// `team_update(p_team_id, p_patch)`. status: ok·forbidden·name_invalid·invalid. `team` 모양 미정(질문 Q20 — 제안: team_mine 한 줄).
package struct GroupUpdateResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var team: GroupSummary?
}

/// `team_rotate_code` → `{status, invite_code, invite}`(계약 판 1 §13-7 — `invite` 는 `team_mine.invite` 와 같은 모양, G04 가 싣는다).
/// status: ok·forbidden·suspended. `invite` 가 있으면 앱은 `team_mine` 을 다시 읽지 않고 그 값을 쓴다(옛 초안 서버는 없다 → 다시 읽기).
package struct GroupRotateCodeResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var inviteCode: String?
    package var invite: GroupInvite?
}

/// `team_set_my_prefs`. status: ok·not_member.
package struct GroupPrefsResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var prefs: GroupPrefs?
}

// MARK: - 요청 본문 (p_* — 인코더가 snake_case 로. nil 칸은 키가 빠진다 = 서버 기본값)

/// `team_update.p_patch`. 키: name·visibility·join_policy·invite_by_members(그룹장) · weekly_goal_hours(그룹장·부그룹장) ·
/// game_blocks(그룹장·부그룹장 — GGL §3-1, **켜짐일 때만 보낸다**: 꺼짐이면 서버가 `invalid`).
package struct GroupPatch: Encodable, Equatable, Sendable {
    package var name: String?
    package var visibility: GroupVisibility?
    package var joinPolicy: GroupJoinPolicy?
    package var inviteByMembers: Bool?
    package var weeklyGoalHours: Int?
    /// 〔GGL §3-1〕 막을 게임 키(§2 차례 · 겹침 하나 · 모르는 키 뺌 — `GameBlockKey.normalized`). `["all"]` = 모두 막기 · `[]` = 다 풀기.
    /// nil 이면 키가 빠진다(안 바꿈).
    package var gameBlocks: [String]?

    package init(name: String? = nil, visibility: GroupVisibility? = nil, joinPolicy: GroupJoinPolicy? = nil,
                 inviteByMembers: Bool? = nil, weeklyGoalHours: Int? = nil, gameBlocks: [String]? = nil) {
        self.name = name
        self.visibility = visibility
        self.joinPolicy = joinPolicy
        self.inviteByMembers = inviteByMembers
        self.weeklyGoalHours = weeklyGoalHours
        self.gameBlocks = gameBlocks
    }
}

package struct TeamIDRequest: Encodable, Sendable { package let pTeamId: String }
package struct TeamCodeRequest: Encodable, Sendable { package let pCode: String }
package struct TeamMemberRequest: Encodable, Sendable { package let pTeamId: String; package let pUserId: String }
package struct TeamSetRoleRequest: Encodable, Sendable { package let pTeamId: String; package let pUserId: String; package let pRole: GroupRole }
package struct TeamRequestDecideRequest: Encodable, Sendable { package let pRequestId: String; package let pApprove: Bool }
package struct TeamPatchRequest<Patch: Encodable & Sendable>: Encodable, Sendable { package let pTeamId: String; package let pPatch: Patch }

package struct TeamCreateRequest: Encodable, Sendable {
    package let pName: String
    package var pWeeklyGoalHours: Int?
    package var pVisibility: GroupVisibility?
    package var pJoinPolicy: GroupJoinPolicy?
    /// 두 번 눌림 막기 — 클라가 uuid 하나를 들고 재시도에 같은 값을 싣는다.
    package var pRequestId: String?
}

package struct TeamPublicListRequest: Encodable, Sendable {
    package var pQuery: String?
    package var pLimit: Int?
    package var pAfter: ServerCursor?
}

package struct TeamRotateCodeRequest: Encodable, Sendable {
    package let pTeamId: String
    package var pExpiresAt: String?
    package var pMaxUses: Int?
}
