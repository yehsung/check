import CheckCore
import Foundation

/// 공용 층(CheckCore 그룹 모델) → 아이폰 화면 상태(`Groups*State`) 바꾸기. **순수 함수만** 둔다 — 맥 `swift test` 가 잰다.
/// 서버 글자(status)의 뜻도 여기 한 곳에서 화면 갈래로 접는다(계약 판 1 §3 · §13-6 · §13-7).
package enum GroupsServerMapping {
    // MARK: 역할 · 사람

    package static func role(_ role: GroupRole?) -> GroupCardState.Role {
        switch role {
        case .owner?: return .owner
        case .deputy?: return .deputy
        default: return .member
        }
    }

    /// 사람 줄 둘째 줄(그림 ③): 근무 중(끊김이면 '연결 끊김') · 집중 · 오늘 근무가 있으면 '쉬는 중' · 그 밖은 없음.
    /// 〔72fecd73 · 서버 ③〕 내가 아닌 정지된 그룹원은 둘째 줄이 없다(어디서도 근무 중으로 세지 않음 — `work == null` 로 가르지 않는다).
    package static func status(_ member: GroupBoardMember?, now: Date, isMe: Bool = false) -> GroupPersonRankRowState.Status? {
        guard let member else { return nil }
        if member.suspended && !isMe { return nil }
        let work = member.work
        if work?.isWorking == true {
            if work?.stale == true { return .disconnected }
            let since = work?.workingSince?.date ?? now
            return .working(seconds: max(0, Int(now.timeIntervalSince(since))))
        }
        if member.focusMode == true { return .focus }
        if (work?.todaySeconds ?? 0) > 0 { return .resting }
        return nil
    }

    // MARK: 내 그룹(team_mine) · 현황(team_status_board)

    /// 칩 한 개. 대화방 안 읽은 수는 `team_chat_unread` 가 있으면 그것(더 새 값), 없으면 team_mine 줄의 값.
    /// 방 종(알림 끔)은 `team_chat_unread` 줄의 `muted`(G10 — chat_muted ∨ notify_muted, 다른 기기에서 바꾼 것도 곧바로)가 있으면 그것, 없으면 team_mine 설정.
    package static func chip(_ summary: GroupSummary, unread: Int?, muted: Bool? = nil, projectURL: URL? = nil) -> GroupChipItem {
        GroupChipItem(id: summary.teamId, name: summary.name ?? "", memberCount: summary.memberCount,
                      chatUnread: max(0, unread ?? summary.chatUnread ?? 0),
                      pendingRequests: max(0, summary.pendingRequests ?? 0),
                      chatMuted: muted ?? (summary.prefs?.chatMuted == true),
                      photoURL: photoURL(summary.photoPath, projectURL))
    }

    /// 그룹 사진 공개 주소(계약 group-photo-1206 §2-1) — 프로젝트 주소를 모르거나(nil) 경로 꼴이 틀리면 nil(첫 글자 네모).
    package static func photoURL(_ path: String?, _ projectURL: URL?) -> URL? {
        projectURL.flatMap { GroupPhoto.url(path: path, projectURL: $0) }
    }

    /// 지금 탭 카드. 근무 중 이름은 근무를 보이게 한 사람만(서버가 그렇게 준다), 나는 '나'로 맨 뒤 — "3명 근무 중 · 다나 · 민준 · 나".
    /// 그룹 평균 = 이번 주 합 ÷ 근무를 보이게 한 사람 수(§22 #1 — 보드 `team.week_seconds_total`). 보드가 없으면 모름(nil).
    package static func card(_ summary: GroupSummary, board: GroupBoard?, myUserID: String?, projectURL: URL? = nil) -> GroupCardState {
        // 정지된 다른 그룹원은 근무 중 이름 · 평균의 나눔 수 어디에도 세지 않는다(서버 ③ — 정지된 내 줄은 그대로).
        let members = (board?.members ?? []).filter { !$0.suspended || $0.userId == myUserID }
        let working = members.filter { $0.work?.isVisible == true && $0.work?.isWorking == true && $0.work?.stale != true }
        let others = working.filter { $0.userId != myUserID }.map { $0.displayName ?? "" }
        let mine = working.contains { $0.userId == myUserID } ? [GroupsText.meChip] : []
        // 〔B3〕 머리 얼굴: 같은 사람을 다른 사람 먼저 · 나는 끝, 최대 3(안드로이드 `NowGroupRules.headFaces` 와 같은 차례).
        let faces = GroupsRules.headFaces(working, isMe: { $0.userId == myUserID }).map { member in
            GroupFaceState(id: member.userId, name: member.userId == myUserID ? GroupsText.meChip : (member.displayName ?? ""),
                           avatarURL: personPhotoURL(member.avatarUrl), character: nonEmpty(member.character))
        }
        let visibleCount = members.filter { $0.work?.isVisible == true }.count
        let average = board?.team?.weekSecondsTotal.flatMap { total in visibleCount > 0 ? total / visibleCount : nil }
        var card = GroupCardState(groupID: summary.teamId, name: summary.name ?? board?.team?.name ?? "",
                              role: role(summary.role ?? board?.team?.myRole),
                              isPublic: summary.visibility != .private,
                              adminManaged: summary.adminManaged == true,
                              memberCount: summary.memberCount ?? board?.team?.memberCount ?? members.count,
                              workingNames: others + mine,
                              averageSeconds: average,
                              chatUnread: max(0, summary.chatUnread ?? 0),
                              pendingRequests: max(0, summary.pendingRequests ?? 0),
                              photoURL: photoURL(summary.photoPath, projectURL),
                              nameHidden: summary.nameHidden == true,
                              photoHidden: summary.photoHidden == true,
                              photoLocked: summary.photoLocked == true,
                              photoMine: summary.photoMine == true)
        card.workingFaces = faces
        return card
    }

    /// 초대 코드 — 코드와 링크(서버 글자 그대로, ◇38)가 다 있어야 입구가 선다.
    package static func invite(_ invite: GroupInvite?) -> GroupInviteState? {
        guard let invite, let code = invite.code, !code.isEmpty, let link = invite.link, !link.isEmpty else { return nil }
        return GroupInviteState(code: code, link: link, expiresAt: invite.expiresAt?.date, maxUses: invite.maxUses, usedCount: invite.uses ?? 0)
    }

    package static func member(_ member: GroupBoardMember, myUserID: String?) -> GroupMemberState {
        let isMe = member.userId == myUserID
        return GroupMemberState(id: member.userId, name: member.displayName ?? "", role: role(member.role),
                                isMe: isMe, center: member.center, isSuspended: member.suspended && !isMe,
                                avatarURL: personPhotoURL(member.avatarUrl), character: nonEmpty(member.character))
    }

    /// 사람 사진 주소(서버 `avatar_url` 원문). 빈 글자 · 꼴이 틀린 글자는 nil — 사진 없음(착용 캐릭터로 넘어간다).
    /// `GroupProfileRules` 의 프로필 아래 작은 얼굴과 같은 식이다.
    package static func personPhotoURL(_ raw: String?) -> URL? {
        raw.flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }

    package static func request(_ request: GroupJoinRequest) -> GroupJoinRequestState? {
        guard let user = request.user else { return nil }
        return GroupJoinRequestState(id: request.requestId, userID: user.userId, name: user.displayName ?? "",
                                     requestedAt: request.createdAt?.date ?? .distantPast, character: nonEmpty(user.character))
    }

    /// 그룹 화면 상태. 보드 · 요청을 이번에 못 받았으면 앞 값(`previous`)을 지킨다 — 목록만 새로 읽을 때 멤버 줄이 비지 않게.
    package static func home(_ summary: GroupSummary, board: GroupBoard?, requests: [GroupJoinRequestState]?,
                             previous: GroupHomeState?, myUserID: String?) -> GroupHomeState {
        let prefs = summary.prefs
        let members = board?.members.map { $0.map { member($0, myUserID: myUserID) } } ?? previous?.members ?? []
        return GroupHomeState(groupID: summary.teamId,
                              memberLimit: summary.memberCap,
                              weeklyGoalHours: summary.weeklyGoalHours ?? board?.team?.weeklyGoalHours,
                              prefs: GroupMyPrefs(showWork: prefs?.showWork ?? true, notifyMuted: prefs?.notifyMuted ?? false,
                                                  celebrate: prefs?.celebrate ?? true),
                              joinNeedsApproval: summary.joinPolicy == .approval,
                              inviteByMembers: summary.inviteByMembers == true,
                              invite: invite(summary.invite),
                              requests: requests ?? previous?.requests ?? [],
                              members: members,
                              gameBlocks: summary.gameBlocks.map { GameBlockKey.normalized($0.keys) })
    }

    package static func outgoing(_ requests: [GroupOutgoingRequest], projectURL: URL? = nil) -> [GroupOutgoingRequestState] {
        requests.compactMap { request in
            guard let teamID = request.teamId else { return nil }
            return GroupOutgoingRequestState(id: request.requestId, groupID: teamID, name: request.name ?? "",
                                             createdAt: request.createdAt?.date ?? .distantPast,
                                             photoURL: photoURL(request.photoPath, projectURL),
                                             gameBlocksLine: GamesTakedown.preJoinLine(request.gameBlocks?.keys))
        }
    }

    /// 이번 주(또는 몇 주 전) 사람별 순위 줄. 역할 · 둘째 줄은 보드에서 찾는다(지난 주는 둘째 줄 없음).
    package static func personRows(_ page: PersonRankPage?, board: GroupBoard?, myUserID: String?, now: Date, live: Bool) -> [GroupPersonRankRowState] {
        let byID = Dictionary((board?.members ?? []).map { ($0.userId, $0) }, uniquingKeysWith: { first, _ in first })
        return (page?.rows ?? []).map { row in
            let member = byID[row.person.userId]
            let isMe = row.person.userId == myUserID
            return GroupPersonRankRowState(id: row.person.userId, name: row.person.displayName ?? member?.displayName ?? "",
                                           seconds: max(0, row.weekSeconds ?? 0), role: role(member?.role),
                                           isMe: isMe, status: live ? status(member, now: now, isMe: isMe) : nil, rank: row.rank,
                                           avatarURL: personPhotoURL(row.person.avatarUrl) ?? personPhotoURL(member?.avatarUrl),
                                           character: nonEmpty(row.person.character) ?? nonEmpty(member?.character))
        }
    }

    // MARK: 대화방

    /// 대화방 묶음 줄. 이름 · 인원은 내 그룹 줄에서, 마지막 글 · 안 읽은 수는 `team_chat_unread` 에서.
    package static func chatRows(_ unread: GroupChatUnreadList?, summaries: [GroupSummary], projectURL: URL? = nil) -> [GroupChatRowState] {
        let byID = Dictionary((unread?.items ?? []).map { ($0.teamId, $0) }, uniquingKeysWith: { first, _ in first })
        return summaries.map { summary in
            let item = byID[summary.teamId]
            let last = item?.last
            let line: String? = last.flatMap { last in
                // 〔1.0.22〕 이모티콘 글은 날것 토큰이 아니라 '아잉이 기쁨'(1:1 미리보기 · 서버 푸시와 같은 글자).
                guard let preview = last.preview.map({ AingStickerText.preview(for: $0) }), !preview.isEmpty else { return nil }
                // 〔G10〕 내 글이면 내 별명 대신 '나'(맥 · 안드로이드와 같은 미리보기).
                if last.mine == true { return "\(GroupsText.meChip): \(preview)" }
                return last.fromDisplayName.map { "\($0): \(preview)" } ?? preview
            }
            return GroupChatRowState(id: summary.teamId, name: summary.name ?? "", memberCount: summary.memberCount ?? 0,
                                     lastLine: line, lastAt: last?.createdAt?.date,
                                     unread: max(0, item?.unread ?? summary.chatUnread ?? 0),
                                     muted: item?.muted ?? (summary.prefs?.chatMuted == true),
                                     lastMessageID: last?.messageId,
                                     photoURL: photoURL(summary.photoPath, projectURL),
                                     mentionsUnread: (item?.mentionsUnread ?? 0) > 0)
        }
    }

    /// 대화방 글 한 줄. 사진은 서버 모양 경로이고 **이 방**(`groupID`) 경로일 때만 그린다 — 다른 방 경로를 가리키면 자리표(공용 층 ①).
    package static func message(_ message: GroupChatMessage, myUserID: String?, groupID: String? = nil) -> GroupChatMessageState {
        let kind: GroupChatMessageState.Kind
        if message.hidden == true {
            // 〔1.0.24 · A46〕 그룹장 · 부그룹장이 가린 글만 `hiddenByLeader` — 칸이 없거나(옛 서버) 모르는 값이면 운영자 가림(풀기 메뉴를 세우지 않는 쪽).
            kind = message.hiddenKind == .leader ? .hiddenByLeader : .hiddenByOperator
        } else if let photo = message.photo {
            var attachment = photo.attachment
            if let groupID, let path = attachment?.path, !GroupChatPhotoPath.belongs(path, toTeam: groupID) { attachment = nil }
            let caption = message.body?.trimmingCharacters(in: .whitespacesAndNewlines)
            kind = .photo(attachment, caption: (caption?.isEmpty ?? true) ? nil : caption)
        } else {
            kind = .text(message.body ?? "")
        }
        let sentAt = message.createdAt?.date
            ?? message.createdEpochMs.map { Date(timeIntervalSince1970: Double($0) / 1000) }
            ?? .distantPast
        let isMine = message.from?.userId != nil && message.from?.userId == myUserID
        // 〔1.0.22〕 보내는 사람 사진 · 묶음 재료 — 이미 받는 `from`(person__card) 그대로. 탈퇴면 셋 다 비운다(기본 그림 · 묶지 않음).
        let sender = message.fromDeleted == true ? nil : message.from
        return GroupChatMessageState(id: message.messageId, isMine: isMine,
                                     senderName: sender?.displayName,
                                     kind: kind, sentAt: sentAt,
                                     senderID: sender?.userId,
                                     senderAvatarURL: avatarURL(sender?.avatarUrl),
                                     senderCharacter: sender?.character,
                                     // 〔1.0.25 · '@이름'〕 가린 글은 칠하지 않는다(서버도 [] — 공용 `mentionRanges`). 테두리는 남이 나를 부른 글만.
                                     mentions: message.mentionRanges,
                                     callsMe: message.callsMe && !isMine,
                                     // 〔1.0.25 · 반응〕 아는 키 · 수 1 이상 · 표 차례(가린 글은 없음 — 공용 `reactionChips`).
                                     reactions: message.reactionChips,
                                     // 〔답장 · 계약 §2〕 원글 요약(가린 글은 없음 — 공용 `reply`).
                                     reply: message.reply)
    }

    /// 프로필 사진 주소 — http(s) 만(빈 글 · 다른 꼴은 사진 없음 = 기본 그림).
    package static func avatarURL(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http"
        else { return nil }
        return url
    }

    // MARK: 순위 탭 — 그룹 리그

    /// 리그 줄. 내 그룹이 리그에 안 나가는 까닭(비공개 · 근무를 보이는 사람이 적음)은 자물쇠로(RK-05 · RK-06).
    /// 사진: 줄의 `photo_path`, 없으면 내 그룹은 `team_mine` 값으로 메운다. 이름 가림(`name_hidden`)은 남의 줄에만 둔다.
    package static func league(_ page: LeaguePage?, summaries: [GroupSummary], projectURL: URL? = nil) -> [GroupLeagueRowState] {
        let mine = Dictionary(summaries.map { ($0.teamId, $0) }, uniquingKeysWith: { first, _ in first })
        let minVisible = page?.minVisible ?? 3
        return (page?.rows ?? []).map { row in
            let isMine = row.isMine == true || mine[row.teamId] != nil
            var lock: GroupLeagueRowState.Lock?
            if isMine {
                if mine[row.teamId]?.visibility == .private {
                    lock = .privateGroup
                } else if (row.visibleMembers ?? 0) < minVisible {
                    lock = .tooFew
                }
            }
            return GroupLeagueRowState(id: row.teamId, name: row.name ?? mine[row.teamId]?.name ?? "",
                                       visibleMembers: row.visibleMembers ?? 0, workingCount: row.workingCount ?? 0,
                                       averageSeconds: row.avgSeconds ?? 0, isMine: isMine, lock: lock,
                                       photoURL: photoURL(row.photoPath ?? mine[row.teamId]?.photoPath, projectURL),
                                       nameHidden: row.nameHidden == true && !isMine,
                                       weeklyGoalHours: row.weeklyGoalHours ?? mine[row.teamId]?.weeklyGoalHours)
        }
    }

    // MARK: 공개 목록 · 미리보기

    package static func publicRow(_ item: PublicGroupItem, projectURL: URL? = nil) -> GroupPublicRowState {
        GroupPublicRowState(id: item.teamId, name: item.name ?? "", memberCount: item.memberCount ?? 0,
                            weeklyGoalHours: item.weeklyGoalHours, isPublic: true, needsApproval: item.joinPolicy == .approval,
                            photoURL: photoURL(item.photoPath, projectURL),
                            // 〔1.0.24〕 서버는 이름을 가렸을 때만 null 을 준다(계약 §8-5-3 — CheckCore 칸 없이 맥 6-8 과 같은 판정).
                            nameHidden: item.name == nil,
                            gameBlocksLine: GamesTakedown.preJoinLine(item.gameBlocks?.keys))
    }

    /// 커서는 화면 쪽에서 글자 하나로 든다(숫자 커서는 숫자 글자로).
    package static func cursorText(_ cursor: ServerCursor?) -> String? {
        switch cursor {
        case .text(let text)?: return text
        case .number(let number)?: return String(number)
        case nil: return nil
        }
    }

    package static func cursor(_ text: String?) -> ServerCursor? {
        guard let text else { return nil }
        if let number = Int64(text) { return .number(number) }
        return .text(text)
    }

    /// 링크 미리보기(`team_preview`). 미리보기에는 그룹 id 가 없다 — 들어가기는 코드로 하므로 줄 id 는 코드로 둔다.
    package static func preview(_ response: GroupPreviewResponse?, code: String, summaries: [GroupSummary],
                                projectURL: URL? = nil) -> GroupPreviewOutcome {
        guard let response else { return .failed }
        switch response.status?.rawValue {
        case "ok"?:
            guard let team = response.team else { return .failed }
            // 〔72fecd73 · 서버 ①〕 이미 든 그룹은 서버가 `is_member` 와 그룹 id 를 준다 — id 로 연다(같은 이름의 다른 그룹을 열던
            // 이름 찾기 길은 지웠다). id 가 없으면 추측하지 않는다(빈 id = 그룹 목록, 안드로이드와 같음).
            if team.isMember == true {
                return .alreadyMember(groupID: team.id?.lowercased() ?? "")
            }
            return .found(GroupPublicRowState(id: "code:\(code)", name: team.name ?? "", memberCount: team.memberCount ?? 0,
                                              weeklyGoalHours: team.weeklyGoalHours, isPublic: team.visibility != .private,
                                              needsApproval: team.joinPolicy == .approval,
                                              photoURL: photoURL(team.photoPath, projectURL),
                                              gameBlocksLine: GamesTakedown.preJoinLine(team.gameBlocks?.keys)))
        case "not_found"?: return .notFound
        case "expired"?: return .expired
        case "used_up"?: return .usedUp
        case "full"?: return .full
        case "already_member"?:
            return .alreadyMember(groupID: response.team?.id?.lowercased() ?? "")
        default: return .failed
        }
    }

    // MARK: 쓰기 답

    package static func joinOutcome(_ response: GroupJoinResponse?, name: String?) -> GroupJoinOutcome {
        guard let response else { return .failed }
        switch response.status?.rawValue {
        case "ok"?: return response.teamId.map { .joined(groupID: $0, name: name ?? "") } ?? .failed
        case "requested"?: return .requested(requestID: nil)
        case "already_member"?: return .alreadyMember(groupID: response.teamId ?? "")
        case "not_found"?: return .notFound
        case "expired"?: return .expired
        case "used_up"?: return .usedUp
        case "full"?: return .full
        case "limit_teams"?: return .limitTeams
        case "suspended"?: return .suspended
        default: return .failed
        }
    }

    package static func createOutcome(_ response: GroupCreateResponse?, name: String) -> GroupCreateOutcome {
        guard let response else { return .failed }
        switch response.status?.rawValue {
        case "ok"?: return response.teamId.map { .created(groupID: $0, name: name, invite: nil) } ?? .failed
        case "not_allowed"?: return .notAllowed
        case "limit_teams"?: return .limitTeams
        case "limit_created"?: return .limitCreated
        case "limit_daily"?: return .limitDaily
        case "name_invalid"?: return .nameInvalid
        case "suspended"?: return .suspended
        default: return .failed
        }
    }

    package static func decision(_ status: RPCStatus?) -> GroupRequestDecision {
        switch status?.rawValue {
        case "ok"?: return .ok
        case "full"?: return .full
        case "limit_teams"?: return .limitTeams
        case "not_found"?: return .notFound
        default: return .failed
        }
    }

    /// 신고 · 그 밖 쓰기의 공통 답: ok · rate_limit(하루 상한) · invalid(닿을 수 없음) · 나머지는 실패.
    package static func plain(_ status: RPCStatus?) -> GroupWriteResult {
        switch status?.rawValue {
        case "ok"?: return .ok
        case "rate_limit"?: return .limited
        case "invalid"?: return .invalid
        default: return .failed
        }
    }

    /// 〔1.0.24 · A46〕 `team_chat_hide` 답 → 화면 갈래. 바깥 nil = 못 닿음(네트워크 · 로그아웃 뒤) · 안쪽 nil = 서버에 함수가 없음(되돌림).
    /// `not_enabled`(그룹 모드 아님)도 메뉴를 닫는 쪽이다. 모르는 상태 · `invalid` · `unauthorized` 는 실패 한 줄.
    /// 〔1.0.24 · 그룹 사진 바꾸기〕 `team_photo_begin` · `team_set_photo` · `team_remove_photo` 답 → 화면 갈래(인계 B3-5 표).
    /// 함수 없음(`optionalRPC` 가 nil)은 부르는 쪽이 `.notEnabled` 로 가른다 — 여기 오는 nil 은 망이라 `.failed`.
    package static func photoOutcome(status: RPCStatus?, reason: String?, team: GroupSummary?, projectURL: URL?) -> GroupPhotoOutcome {
        guard let status else { return .failed }
        switch status {
        case .ok:
            return .changed(photoURL: photoURL(team?.photoPath, projectURL), hidden: team?.photoHidden == true,
                            locked: team?.photoLocked == true, mine: team?.photoMine == true)
        case .forbidden:
            return reason == "photo_locked" ? .locked : .forbidden
        case .suspended:
            return .suspended
        case .rateLimited:
            return .rateLimited
        case .notEnabled, .unauthorized:
            return .notEnabled
        default:
            return .failed
        }
    }

    package static func hideOutcome(_ answer: GroupChatHideResponse??, hiding: Bool) -> GroupChatHideOutcome {
        guard let reached = answer else { return .failed }
        guard let response = reached else { return .unavailable }
        switch response.status ?? .ok {
        case .ok: return .done(hidden: response.hidden ?? hiding, kind: response.hiddenKind)
        case .forbidden: return .forbidden
        case .adminDecided: return .adminDecided
        case .adminHidden: return .adminHidden
        case .notFound: return .notFound
        case .suspended: return .suspended
        case .notEnabled: return .unavailable
        default: return .failed
        }
    }

    /// 새 그룹을 만들 수 있나(app_bootstrap.me — GR-04 · SF-10).
    package static func createAbility(_ me: AppBootstrap.Me?) -> GroupCreateAbility? {
        guard let me else { return nil }
        if me.suspended != nil { return .suspended }
        if me.canCreateTeam == false { return .needsSocialAccount }
        return .allowed
    }
}
