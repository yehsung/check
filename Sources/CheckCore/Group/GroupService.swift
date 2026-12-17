import Foundation

// 그룹 개편 공용 서비스(계약 판 1 §3-1~§3-6 · §13-6, 설계 정본 checkcore-group-layer.md §4). 전부 `extension SupabaseWorkService`(actor).
//
// 규칙(세 기기 같음):
//  · **얇은 함수**는 `T?` 를 돌려준다 — nil = 이 서버에 그 함수가 없음(404 · PGRST202 → `ServerCapability.isMissingFunction`).
//    상태값은 `T.status`(legacy 에서 그룹 쓰기는 `not_enabled`, §13-6 A). 그 밖 오류(401·5xx·426·네트워크)는 그대로 던진다.
//  · **합본 함수**(load… · …OrTeam)는 화면이 부르는 자리다. legacy 동안(켜는 날 전)은 §13-6 A 표대로 **옛 길**(join_team ·
//    create_team · set_team_weekly_goal · my_team_invite_code · 직접 GET)로 가고, group 모드는 새 RPC 로 간다. 함수가 없는 옛 서버도 옛 길.
//  · 서버 키는 `team_id` · `p_team_id` 그대로(계약 §0-1). 새 인자는 값이 있을 때만 싣는다(§13-6 F).

extension SupabaseWorkService {
    /// 없는 함수를 nil 로 접는 RPC 한 번. 본문이 없으면 `{}` 를 싣는다(PostgREST 인자 없는 함수).
    package func optionalRPC<Body: Encodable, T: Decodable>(_ name: String, body: Body, accessToken: String?) async throws -> T? {
        do {
            let data = try await send(path: "/rest/v1/rpc/\(name)", method: "POST", body: body, accessToken: accessToken, prefer: nil)
            return try decoder.decode(T.self, from: data)
        } catch where ServerCapability.isMissingFunction(error) {
            return nil
        }
    }

    // MARK: - 판 · 부트(Group/ClientGate 모델) — 공용

    /// `client_release(p_platform)` anon(문지기 허용 경로). 맥은 'macos' — 옛 서버엔 그 줄이 없어 unknown_platform(막지 않음).
    /// 아이폰은 지금 `fetchClientRelease()`(CheckMobileKit, 'ios')를 그대로 쓴다 — 이름이 겹치지 않게 `for:` 로 둔다.
    package func fetchClientRelease(for platform: ClientPlatform) async throws -> ClientRelease? {
        try await optionalRPC("client_release", body: ClientReleaseRequest(pPlatform: platform.rawValue), accessToken: nil)
    }

    /// `app_bootstrap(p_platform, p_build, p_version)`. 없음(G01 전) → nil.
    package func fetchAppBootstrap(accessToken: String, identity: AingClientIdentity) async throws -> AppBootstrap? {
        try await optionalRPC(
            "app_bootstrap",
            body: AppBootstrapRequest(pPlatform: identity.platform.rawValue, pBuild: identity.build, pVersion: identity.version),
            accessToken: accessToken
        )
    }

    /// 합본: 함수가 없거나 빌드를 모르면(개발 빌드) `.legacyFallback`(= 지금 화면 — 그룹 화면 숨김 · 팀 키 근무 쓰기).
    /// 걸쇠가 선 뒤 2xx 로 온 부트는 '서버가 더는 거절하지 않음'이라 걸쇠를 비운다(설계 §2-2 — 되돌리기 · min_build 내림).
    package func loadBootstrap(accessToken: String) async throws -> AppBootstrap {
        guard let identity = clientIdentity else { return .legacyFallback }
        guard let boot = try await fetchAppBootstrap(accessToken: accessToken, identity: identity) else { return .legacyFallback }
        if boot.status == .ok { updateRequiredLatch.clear() }
        return boot
    }

    // MARK: - 그룹 — 공용

    /// `team_mine()`. legacy 에서도 같은 모양(§13-6 B — 지금 팀 한 줄 · invite 는 그룹원 모두에게). 없음 → nil.
    package func fetchGroups(accessToken: String) async throws -> GroupList? {
        try await optionalRPC("team_mine", body: EmptyRPCBody(), accessToken: accessToken)
    }

    /// 합본: 함수가 없는 옛 서버면 지금 `fetchOwnMembership`(첫 팀 하나)을 같은 모양 한 줄로.
    package func loadMyGroups(accessToken: String, userID: String) async throws -> GroupList {
        if let groups = try await fetchGroups(accessToken: accessToken) { return groups }
        guard let team = try await fetchOwnMembership(accessToken: accessToken, userID: userID) else {
            return GroupList(status: .ok, mode: .legacy, teams: [])
        }
        var row = GroupSummary(teamId: team.teamID, name: team.teamName, role: GroupRole(rawValue: team.role), weeklyGoalHours: team.goalHours)
        row.memberCap = nil
        return GroupList(status: .ok, mode: .legacy, teams: [row])
    }

    /// `team_preview(p_code)` anon(허용 경로). legacy 는 어떤 코드에도 not_enabled(◇39). 없음 → nil.
    /// `accessToken` 은 **앱 안(로그인 뒤) 미리보기**에만 싣는다 — 숨김 쪽 Phase B 는 숨김 계정의 앱 안 미리보기만 열리고
    /// 로그인 전 anon 은 일반 쪽이라 계속 not_enabled 다(◇39). 기본 nil = 지금 바이트(anon).
    /// 코드는 **여기서도** 다듬는다(`normalizeInviteCode` — 대문자 · 공백 · 하이픈 뺌). 맥 화면은 이미 다듬어 부르지만(같은 함수라 두 번 해도
    /// 같다), 공용 층을 부르는 기기가 어디서 불러도 같은 바이트가 나가게 — 옛 길(`lookupTeamByCode` · `joinTeam`)과 안드로이드 판 10 이 그렇다.
    package func previewGroup(code: String, accessToken: String? = nil) async throws -> GroupPreviewResponse? {
        try await optionalRPC("team_preview", body: TeamCodeRequest(pCode: Self.normalizeInviteCode(code)), accessToken: accessToken)
    }

    /// `team_public_list`. legacy = not_enabled. 없음 → nil(찾기 화면 숨김).
    package func fetchPublicGroups(accessToken: String, query: String?, limit: Int?, after: ServerCursor?) async throws -> PublicGroupPage? {
        try await optionalRPC("team_public_list", body: TeamPublicListRequest(pQuery: query, pLimit: limit, pAfter: after), accessToken: accessToken)
    }

    /// `team_create`. legacy = not_enabled(합본이 옛 길로). `requestID` 는 두 번 눌림 막기(재시도에 같은 값).
    package func createGroup(accessToken: String, name: String, weeklyGoalHours: Int?, visibility: GroupVisibility?,
                             joinPolicy: GroupJoinPolicy?, requestID: String) async throws -> GroupCreateResponse? {
        try await optionalRPC(
            "team_create",
            body: TeamCreateRequest(pName: name, pWeeklyGoalHours: weeklyGoalHours, pVisibility: visibility, pJoinPolicy: joinPolicy, pRequestId: requestID),
            accessToken: accessToken
        )
    }

    /// 합본(만들기): legacy 또는 함수 없음 → 지금 `createTeam`(옛 길 — §13-6 A). group 의 not_enabled 등은 그대로 돌려준다.
    package func createGroupOrTeam(accessToken: String, name: String, weeklyGoalHours: Int, requestID: String,
                                   mode: ServerMode) async throws -> GroupCreateResponse {
        if mode.isGroup, let created = try await createGroup(accessToken: accessToken, name: name, weeklyGoalHours: weeklyGoalHours,
                                                            visibility: nil, joinPolicy: nil, requestID: requestID) {
            return created
        }
        let team = try await createTeam(accessToken: accessToken, name: name, goalHours: weeklyGoalHours)
        return GroupCreateResponse(status: .ok, teamId: team.teamID, inviteCode: team.inviteCode)
    }

    /// `team_join(p_code)`. 없음 → nil. 코드는 `previewGroup` 과 같이 여기서도 다듬는다.
    package func joinGroup(accessToken: String, code: String) async throws -> GroupJoinResponse? {
        try await optionalRPC("team_join", body: TeamCodeRequest(pCode: Self.normalizeInviteCode(code)), accessToken: accessToken)
    }

    /// 합본(코드로 들어가기): legacy 또는 함수 없음 → 지금 `joinTeam`(0행 = not_found 로 접음).
    package func joinGroupOrTeam(accessToken: String, code: String, mode: ServerMode) async throws -> GroupJoinResponse {
        if mode.isGroup, let joined = try await joinGroup(accessToken: accessToken, code: code) {
            return joined
        }
        guard let team = try await joinTeam(accessToken: accessToken, code: code) else {
            return GroupJoinResponse(status: "not_found")
        }
        return GroupJoinResponse(status: .ok, teamId: team.teamID)
    }

    /// `team_join_public(p_team_id)`. 없음 → nil.
    package func joinPublicGroup(accessToken: String, teamID: String) async throws -> GroupJoinResponse? {
        try await optionalRPC("team_join_public", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    package func cancelJoinRequest(accessToken: String, teamID: String) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_request_cancel", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    package func fetchJoinRequests(accessToken: String, teamID: String) async throws -> GroupJoinRequestList? {
        try await optionalRPC("team_requests", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    package func decideJoinRequest(accessToken: String, requestID: String, approve: Bool) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_request_decide", body: TeamRequestDecideRequest(pRequestId: requestID, pApprove: approve), accessToken: accessToken)
    }

    package func leaveGroup(accessToken: String, teamID: String) async throws -> GroupLeaveResponse? {
        try await optionalRPC("team_leave", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    package func kickMember(accessToken: String, teamID: String, userID: String) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_kick", body: TeamMemberRequest(pTeamId: teamID, pUserId: userID), accessToken: accessToken)
    }

    package func setMemberRole(accessToken: String, teamID: String, userID: String, role: GroupRole) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_set_role", body: TeamSetRoleRequest(pTeamId: teamID, pUserId: userID, pRole: role), accessToken: accessToken)
    }

    package func transferOwnership(accessToken: String, teamID: String, userID: String) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_transfer_owner", body: TeamMemberRequest(pTeamId: teamID, pUserId: userID), accessToken: accessToken)
    }

    package func disbandGroup(accessToken: String, teamID: String) async throws -> GroupDisbandResponse? {
        try await optionalRPC("team_disband", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    /// `team_update(p_team_id, p_patch)` — 이름 · 공개 · 승인제 · 주간 목표 등(nil 칸은 안 바꿈).
    package func updateGroup(accessToken: String, teamID: String, patch: GroupPatch) async throws -> GroupUpdateResponse? {
        try await optionalRPC("team_update", body: TeamPatchRequest(pTeamId: teamID, pPatch: patch), accessToken: accessToken)
    }

    /// 합본(주간 목표): legacy 또는 함수 없음 → 지금 `setTeamWeeklyGoal`(첫 팀). 돌려주는 값 = 서버가 정한 목표(group 은 응답 team 의 값).
    package func setWeeklyGoal(accessToken: String, teamID: String, hours: Int, mode: ServerMode) async throws -> Int? {
        if mode.isGroup, let updated = try await updateGroup(accessToken: accessToken, teamID: teamID, patch: GroupPatch(weeklyGoalHours: hours)) {
            return updated.status == .ok ? (updated.team?.weeklyGoalHours ?? hours) : nil
        }
        return try await setTeamWeeklyGoal(accessToken: accessToken, goalHours: hours)
    }

    package func rotateInviteCode(accessToken: String, teamID: String, expiresAt: Date?, maxUses: Int?) async throws -> GroupRotateCodeResponse? {
        let expires = expiresAt.map { dateFormatter.string(from: $0) }
        return try await optionalRPC("team_rotate_code", body: TeamRotateCodeRequest(pTeamId: teamID, pExpiresAt: expires, pMaxUses: maxUses), accessToken: accessToken)
    }

    /// 합본(초대 코드 꺼내기): `team_mine.invite.code` 가 있으면 그것(§13-6 B — legacy 도 채움), 없으면 지금 `fetchMyInviteCode`.
    package func loadInviteCode(accessToken: String, group: GroupSummary?) async throws -> String? {
        if let code = group?.invite?.code, !code.isEmpty { return code }
        return try await fetchMyInviteCode(accessToken: accessToken)
    }

    /// `team_set_my_prefs(p_team_id, p_patch)` — 키 넷(show_work · notify_muted · chat_muted · celebrate)만, nil 칸은 안 바꿈.
    package func setMyGroupPrefs(accessToken: String, teamID: String, patch: GroupPrefs) async throws -> GroupPrefsResponse? {
        try await optionalRPC("team_set_my_prefs", body: TeamPatchRequest(pTeamId: teamID, pPatch: patch), accessToken: accessToken)
    }

    // MARK: - 현황 · 리그 · 사람별 순위 · 내 근무 — 공용

    /// `team_status_board(p_team_id)` — legacy 는 not_enabled(§13-6 A · 그때는 지금 `fetchTeamStatuses` 길). 없음 → nil.
    package func fetchGroupBoard(accessToken: String, teamID: String) async throws -> GroupBoard? {
        try await optionalRPC("team_status_board", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    /// `team_league(p_week_offset 0~6)` — legacy 는 지금 리그를 같은 봉투로(§13-6 A). 없음 → nil(지금 `fetchTeamLeaderboard`).
    package func fetchLeague(accessToken: String, weekOffset: Int) async throws -> LeaguePage? {
        try await optionalRPC("team_league", body: WeekOffsetRequest(pWeekOffset: weekOffset == 0 ? nil : weekOffset), accessToken: accessToken)
    }

    /// `team_person_ranking(p_team_id, p_week_offset)` — legacy 는 not_enabled. 없음 → nil(화면 숨김 — 지금 없는 기능).
    package func fetchPersonRanking(accessToken: String, teamID: String, weekOffset: Int) async throws -> PersonRankPage? {
        try await optionalRPC("team_person_ranking", body: TeamWeekRequest(pTeamId: teamID, pWeekOffset: weekOffset == 0 ? nil : weekOffset), accessToken: accessToken)
    }

    /// `my_work_state()` — 폰(맥은 work_tick_v2.me). 두 모드 같은 모양(§13-6 L). 없음 → nil(지금처럼 팀 현황에서 내 줄).
    package func fetchMyWorkState(accessToken: String) async throws -> MyWorkState? {
        try await optionalRPC("my_work_state", body: EmptyRPCBody(), accessToken: accessToken)
    }

    // MARK: - 대화방 — 공용(legacy = not_enabled)

    /// `mentions` — 부른 그룹원 id(`GroupChatMentionRules.mentionsToSend`). 비면 `p_mentions` 키를 싣지 않는다(옛 바이트 그대로).
    /// 〔답장 · 계약 §1〕 `replyTo` = 원글 id — 값이 있을 때만 `p_reply_to` 를 싣는다. 그 서명이 없는 서버(되돌림 — nil)면 답장 없이 한 번 되묻는다
    /// (스위치가 꺼진 서버가 `p_reply_to` 를 무시하고 보통 글로 보내는 것과 같은 결과 · 같은 멱등 키).
    package func sendGroupChat(accessToken: String, teamID: String, body: String, clientMessageID: String,
                               mentions: [String] = [], replyTo: Int64? = nil) async throws -> GroupChatSendResponse? {
        func post(_ reply: Int64?) async throws -> GroupChatSendResponse? {
            try await optionalRPC("team_chat_send", body: TeamChatSendRequest(pTeamId: teamID, pBody: body, pClientMessageId: clientMessageID,
                                                                              pMentions: mentions.isEmpty ? nil : mentions, pReplyTo: reply),
                                  accessToken: accessToken)
        }
        if let replyTo, let answer = try await post(replyTo) { return answer }
        return try await post(nil)
    }

    /// 사진 글(계약 §13-7 서명). 사진은 먼저 버킷 `team-chat-photos` 의 `GroupChatPhotoPath.objectPath` 에 올리고 그 경로를 싣는다.
    /// 〔답장〕 `replyTo` 는 `sendGroupChat` 과 같은 규칙.
    package func sendGroupChatPhoto(accessToken: String, teamID: String, photoPath: String, width: Int, height: Int,
                                    body: String?, clientMessageID: String, replyTo: Int64? = nil) async throws -> GroupChatSendResponse? {
        func post(_ reply: Int64?) async throws -> GroupChatSendResponse? {
            try await optionalRPC(
                "team_chat_send_photo",
                body: TeamChatSendPhotoRequest(pTeamId: teamID, pPhotoPath: photoPath, pWidth: width, pHeight: height,
                                               pClientMessageId: clientMessageID, pBody: body, pReplyTo: reply),
                accessToken: accessToken
            )
        }
        if let replyTo, let answer = try await post(replyTo) { return answer }
        return try await post(nil)
    }

    package func fetchGroupChatPage(accessToken: String, teamID: String, before: Int64?, limit: Int?) async throws -> GroupChatPage? {
        try await optionalRPC("team_chat_page", body: TeamChatPageRequest(pTeamId: teamID, pBefore: before, pLimit: limit), accessToken: accessToken)
    }

    package func markGroupChatRead(accessToken: String, teamID: String, upTo: Int64) async throws -> RPCStatusResponse? {
        try await optionalRPC("team_chat_mark_read", body: TeamChatMarkReadRequest(pTeamId: teamID, pUpTo: upTo), accessToken: accessToken)
    }

    package func fetchGroupChatUnread(accessToken: String) async throws -> GroupChatUnreadList? {
        try await optionalRPC("team_chat_unread", body: EmptyRPCBody(), accessToken: accessToken)
    }

    /// 〔12-06 A46〕 그룹장 · 부그룹장 가리기 · 다시 보이기(`team_chat_hide`). nil = 이 서버에 함수가 없음(되돌림 — 메뉴를 닫는다).
    package func hideGroupChatMessage(accessToken: String, teamID: String, messageID: Int64, hidden: Bool) async throws -> GroupChatHideResponse? {
        try await optionalRPC("team_chat_hide", body: TeamChatHideRequest(pTeamId: teamID, pMessageId: messageID, pHidden: hidden), accessToken: accessToken)
    }

    /// 〔12-06 A46〕 받아 둔 글 다시 읽기(`team_chat_items` — 실시간 `team_chat_update` 뒤 · 다시 보이기 뒤). id 는 부르는 쪽이 100개 안으로 줄인다.
    package func fetchGroupChatItems(accessToken: String, teamID: String, ids: [Int64]) async throws -> GroupChatItemsResponse? {
        try await optionalRPC("team_chat_items", body: TeamChatItemsRequest(pTeamId: teamID, pIds: ids), accessToken: accessToken)
    }
}

/// 인자 없는 RPC 본문 `{}`.
package struct EmptyRPCBody: Encodable, Sendable {
    package init() {}
}
