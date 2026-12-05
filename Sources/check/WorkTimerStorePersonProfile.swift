import CheckCore
import Foundation

// MARK: - 사람 프로필 카드(맥 팝업 안 덮개) — 스토어 (2026-12-05)
//
// 근거 · 결재는 `PersonProfileRules.swift` 머리. 인계 `.claude/profile-1205/handoff-mac.md`.
//
// ── 이 파일이 지키는 것 ──
// ① **패널이 아니다.** 깃발을 세우지 않고 `personProfile` 한 칸에 담는다. 화면은 `visiblePersonProfile`(연 화면 열쇠 == 지금 열쇠)로만
//    그린다 — 레일 · 말풍선 도착 · 그룹 바꾸기로 화면이 바뀐 같은 순간 카드가 사라지고, 남은 상태는 `reconcilePersonProfileWithScreen`
//    한 곳이 걷는다(여는 함수 열 개에 닫기 줄을 흩뿌리지 않는다 — 인계 1-1).
// ② **`closePokePanel()` 을 부르지 않는다**(이미 뜬 마지막 메시지를 소비한다 — 인계 6-3). 깃발만 바꾼다.
// ③ **새 서버 함수는 없다.** 읽기는 이미 있는 `app_user_directory` · `team_status_board` · `team_person_ranking` · `list_blocks` 뿐이고,
//    다른 그룹 기준이면 같은 함수를 그 그룹 id 로 한 번씩 부른다(같은 그룹원에게 이미 주는 값 — 보이는 범위 그대로). 결과는 카드 상태에만
//    담고 닫으면 버린다(스토어 `groupState.board` 는 건드리지 않는다).
// ④ 세대 가드: 로그아웃 뒤(`sessionGeneration`) · 다음 카드(`serial`) 로 온 응답은 버린다.
// ⑤ 초 단위 값(근무 중 몇 시간째 · 오늘 · 쿨타임)은 `personProfileWork(now:)` 로만 센다 — 화면의 시계 잎(`MenuClockLeaf`) 안에서 부른다.

/// 카드 한 장의 상태. 서버에서 받은 것(다른 그룹 보드 · 순위)도 여기만 담고 닫으면 버린다.
struct PersonProfileState: Equatable {
    let userID: String
    let anchor: PersonProfileAnchor
    /// 연 순간의 화면 열쇠. 지금 열쇠와 다르면 카드는 안 보인다(`visiblePersonProfile`).
    let openedKey: PersonProfileScreenKey
    let seed: PersonProfileSeed
    let serial: Int
    /// 카드를 연 뒤 목록을 새로 받았다(성공 · 실패 모두 — 실패면 낡은 값이고 콕은 서버가 최종 판정한다).
    var directoryFresh = false
    /// 다른 그룹 기준일 때 그 그룹 보드(고른 그룹이면 nil — 스토어 보드를 쓴다).
    var basisBoard: GroupBoard?
    var basisBoardTeamID: String?
    /// 보드를 부른 그룹(같은 그룹으로 두 번 부르지 않는다).
    var basisBoardRequested: String?
    var basisBoardFailed = false
    var ranking: PersonRankPage?
    var rankingRequested: String?
    var rankingLoaded = false
    /// 이 카드에서 [콕 찌르기]를 눌렀다 — 그 뒤의 `pokeNotice` 만 결과 줄에 보인다(콕 목록에 남은 앞 실패가 카드에 뜨지 않게).
    var pokePressed = false
    /// [차단 해제]를 카드 안 같은 줄에서 한 번 더 묻는 중.
    var confirmingUnblock = false
    /// 이 카드에서 [차단 해제]를 보냈다 — 그 뒤의 `blockedListNotice` 만 결과 줄에 보인다.
    var unblockPressed = false
}

/// 카드가 그리는 값(시계와 무관한 것). 초 단위 값은 `PersonProfileWork`.
struct PersonProfileCardModel: Equatable {
    let userID: String
    let anchor: PersonProfileAnchor
    let name: String
    let avatarURL: URL?
    let characterHint: String?
    let shape: PersonProfileShape
    /// 그룹장 · 부그룹장일 때만(그룹원 칩은 그리지 않는다).
    let role: GroupRole?
    /// 화면 글자('서울' · '부산').
    let center: String?
    let isFocused: Bool
    let statusMessage: String?
    /// 근무 줄 · 타일 셋을 그리는가(모양 · 근무 숨김 · 기준 보드가 왔는가).
    let showsWork: Bool
    /// 여러 그룹일 때 '<그룹 이름> 기준'.
    let basisCaption: String?
    let rank: PersonProfileRank?
    /// 순위를 받는 중(타일 값은 '—' 로 둔다).
    let rankLoading: Bool
    /// 같이 있는 그룹 이름(내 그룹 순서). 비면 줄째 뺀다.
    let sharedGroupNames: [String]
    let poke: PersonProfilePokeState
    let showsMessage: Bool
    let menu: [PersonProfileMenuEntry]
    /// 결과 한 줄(콕 · 차단 · 차단 해제의 답). 신고 결과는 팝업 아래 `GroupReportToast` 로 간다.
    let notice: (text: String, isError: Bool)?
    let confirmingUnblock: Bool
    let unblocking: Bool
    /// 보내는 중(신고) — ✕ · Esc · 막이 카드를 닫지 않는다.
    let isSending: Bool

    static func == (lhs: PersonProfileCardModel, rhs: PersonProfileCardModel) -> Bool {
        lhs.userID == rhs.userID && lhs.anchor == rhs.anchor && lhs.name == rhs.name && lhs.avatarURL == rhs.avatarURL
            && lhs.characterHint == rhs.characterHint && lhs.shape == rhs.shape && lhs.role == rhs.role && lhs.center == rhs.center
            && lhs.isFocused == rhs.isFocused && lhs.statusMessage == rhs.statusMessage && lhs.showsWork == rhs.showsWork
            && lhs.basisCaption == rhs.basisCaption && lhs.rank == rhs.rank && lhs.rankLoading == rhs.rankLoading
            && lhs.sharedGroupNames == rhs.sharedGroupNames && lhs.poke == rhs.poke && lhs.showsMessage == rhs.showsMessage
            && lhs.menu == rhs.menu && lhs.notice?.text == rhs.notice?.text && lhs.notice?.isError == rhs.notice?.isError
            && lhs.confirmingUnblock == rhs.confirmingUnblock && lhs.unblocking == rhs.unblocking && lhs.isSending == rhs.isSending
    }
}

@MainActor
extension WorkTimerStore {
    // MARK: 화면 열쇠 · 보이는 카드

    /// 지금 팝업 본문에 보이는 것 + 고른 그룹. 패널 디스패치(`CheckMenuView` — 대화가 맨 앞)와 같은 순서로 고른다.
    var personProfileScreenKey: PersonProfileScreenKey {
        let screen: PersonProfileScreen
        if isMessagePanelVisible {
            screen = .message(peerID: selectedMessagePeerID ?? "")
        } else if isGroupPanelVisible {
            screen = .group(groupState.panelPage)
        } else if isPokePanelVisible {
            screen = .poke
        } else if isLeaderboardVisible || isTokenBoardVisible || isInsightsPanelVisible || isUltraPanelVisible
                    || isFeedbackPanelVisible || isCharacterPanelVisible || isShopPanelVisible || isMissionPanelVisible {
            screen = .other
        } else {
            screen = .home
        }
        return PersonProfileScreenKey(screen: screen, teamID: currentTeamID)
    }

    /// 그룹 화면(설정 명단 · 대화방)에서 연 카드의 돌아갈 곳 — 지금 쪽 · 고른 그룹 · '콕 목록에서 연 방' 표시를 담는다.
    var personProfileCurrentGroupReturn: PersonProfileReturn {
        let page = groupState.panelPage
        return .group(page, teamID: currentTeamID, returnsToPoke: page == .chat && groupChat.returnsToPoke)
    }

    /// 화면이 그리는 카드 — 연 화면이 지금도 보일 때만.
    var visiblePersonProfile: PersonProfileState? {
        guard let profile = personProfile, profile.openedKey == personProfileScreenKey else { return nil }
        return profile
    }

    // MARK: 열고 닫기

    /// 다섯 자리(홈 그룹 카드 · 그룹 명단 · 대화방 얼굴 · 콕 목록 · 1:1 머리)가 모두 이 한 함수를 부른다.
    /// 빈 id · 탈퇴한 사람은 **아무 상태도 세우기 전에** 돌려보낸다(`openMessagePanel` 의 빈 id 가드와 같은 규약).
    @discardableResult
    func openPersonProfile(userID: String, at anchor: PersonProfileAnchor, seed: PersonProfileSeed = PersonProfileSeed()) -> Bool {
        guard !userID.isEmpty, session != nil else { return false }
        guard messagePeerReadOnlyBlock(userID) != .peerDeleted else { return false }
        if personProfile != nil { closePersonProfile() }
        personProfileSerial += 1
        let serial = personProfileSerial
        let isMe = userID == session?.userID
        personProfile = PersonProfileState(userID: userID, anchor: anchor, openedKey: personProfileScreenKey, seed: seed,
                                           serial: serial, directoryFresh: isMe)
        // 차단한 사람인지(설정 목록) — 아직 한 번도 안 받았으면 받는다. 바로 숨긴 사람은 `blockHiddenPeerIDs` 가 이미 안다.
        if !isMe, !blocksLoaded { loadBlocks() }
        // 콕 잠금 · 같은 그룹 판정은 **열 때마다 새로 받은 목록**으로 한다(홈에서 연 카드는 목록이 오래전 값일 수 있다 — 인계 2-2 · 4-2).
        if !isMe {
            let generation = sessionGeneration
            Task { @MainActor in
                await performLoadPokeDirectory()
                guard generation == sessionGeneration, personProfile?.serial == serial else { return }
                personProfile?.directoryFresh = true
                loadPersonProfileBasis()
            }
        }
        loadPersonProfileBasis()
        return true
    }

    /// 카드를 닫는다(멱등). 패널 깃발은 건드리지 않는다. 이 카드에서 누른 콕 · 차단 해제의 결과 줄과 카드 자리 시트를 걷는다.
    func closePersonProfile() {
        guard let profile = personProfile else { return }
        personProfile = nil
        if profile.pokePressed { pokeNotice = nil }
        if profile.unblockPressed { blockedListNotice = nil }
        dismissBlockReportSheet(on: .profile)
        clearBlockReportNotice(on: .profile)
    }

    /// ✕ · Esc · 막 누르기(세 길이 이 한 함수를 부른다 — 인계 6-8). 반환값 = 이 누름을 카드가 받았는가(Esc 를 삼킬지).
    /// 1) 신고가 날아가는 중이면 아무것도 안 한다(받은 것으로 친다 — 팝업까지 닫히면 결과를 볼 자리가 없다).
    /// 2) 카드 자리에 시트가 있으면 시트만 닫는다. 3) [차단 해제] 확인 줄이면 그 줄만 접는다. 4) 아니면 카드를 닫는다.
    @discardableResult
    func dismissPersonProfileByUser() -> Bool {
        guard let profile = visiblePersonProfile else { return false }
        if groupReport.sending || isSendingReport { return true }
        if blockReportSheet(on: .profile) != nil {
            closeBlockReportSheet()
            return true
        }
        if profile.confirmingUnblock {
            personProfile?.confirmingUnblock = false
            return true
        }
        closePersonProfile()
        return true
    }

    /// 화면 열쇠가 바뀌었으면 남은 카드 상태를 걷는다. 팝업 루트의 `.onChange(of: personProfileScreenKey)` 한 곳이 부른다.
    func reconcilePersonProfileWithScreen() {
        guard let profile = personProfile, profile.openedKey != personProfileScreenKey else { return }
        closePersonProfile()
    }

    // MARK: 기준 그룹 보드 · 순위(인계 2-1 · 2-3)

    /// 지금 카드의 기준 그룹(모르면 nil).
    func personProfileBasisTeamID(_ profile: PersonProfileState) -> String? {
        let isMe = profile.userID == session?.userID
        return PersonProfileRules.basisTeamID(
            anchor: profile.anchor, isMe: isMe, currentTeamID: currentTeamID,
            onCurrentRoster: teamMembers.contains { $0.id == profile.userID },
            sharedOrdered: personProfileSharedGroupIDs(profile)
        )
    }

    /// 기준 그룹이 정해졌으면 순위를 한 번 · 고른 그룹이 아니면 그 보드도 한 번 부른다. 그룹 모드가 아니면 부르지 않는다
    /// (legacy 는 `not_enabled` — 지금 없는 기능).
    func loadPersonProfileBasis() {
        guard isGroupMode, let profile = personProfile, let basis = personProfileBasisTeamID(profile) else { return }
        let serial = profile.serial
        if profile.rankingRequested != basis {
            personProfile?.rankingRequested = basis
            personProfile?.ranking = nil
            personProfile?.rankingLoaded = false
            fetchPersonProfileRanking(teamID: basis, serial: serial)
        }
        if basis != currentTeamID, profile.basisBoardRequested != basis {
            personProfile?.basisBoardRequested = basis
            personProfile?.basisBoard = nil
            personProfile?.basisBoardTeamID = nil
            personProfile?.basisBoardFailed = false
            fetchPersonProfileBoard(teamID: basis, serial: serial)
        }
    }

    private func fetchPersonProfileRanking(teamID: String, serial: Int) {
        let generation = sessionGeneration
        Task { @MainActor in
            let page = try? await withSessionRetry { activeSession in
                try await service.fetchPersonRanking(accessToken: activeSession.accessToken, teamID: teamID, weekOffset: 0)
            }
            guard generation == sessionGeneration, personProfile?.serial == serial,
                  personProfile?.rankingRequested == teamID else { return }
            let usable = (page ?? nil).flatMap { $0.status == nil || $0.status == .ok ? $0 : nil }
            personProfile?.ranking = usable
            personProfile?.rankingLoaded = true
        }
    }

    private func fetchPersonProfileBoard(teamID: String, serial: Int) {
        let generation = sessionGeneration
        Task { @MainActor in
            let board = try? await withSessionRetry { activeSession in
                try await service.fetchGroupBoard(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard generation == sessionGeneration, personProfile?.serial == serial,
                  personProfile?.basisBoardRequested == teamID else { return }
            if let board = board ?? nil, board.status == nil || board.status == .ok {
                personProfile?.basisBoard = board
                personProfile?.basisBoardTeamID = teamID
            } else {
                // 오기 전 · 실패면 근무 줄과 타일 셋을 뺀다 — 값을 지어내지 않는다.
                personProfile?.basisBoardFailed = true
            }
        }
    }

    // MARK: 사실 모으기

    /// 기준 그룹 보드의 그 사람 줄(고른 그룹이면 스토어 보드, 다른 그룹이면 카드가 받은 보드).
    private func personProfileBoardRow(_ profile: PersonProfileState, basis: String?) -> GroupBoardMember? {
        guard let basis else { return nil }
        if basis == currentTeamID { return groupBoardMember(profile.userID) }
        guard profile.basisBoardTeamID == basis else { return nil }
        return profile.basisBoard?.members?.first { $0.userId == profile.userID }
    }

    /// 같이 있는 그룹 id(내 그룹 순서, nil = 모름).
    func personProfileSharedGroupIDs(_ profile: PersonProfileState) -> [String]? {
        let id = profile.userID
        let isMe = id == session?.userID
        var boards: Set<String> = []
        if let current = currentTeamID, groupBoardMember(id) != nil { boards.insert(current) }
        if let other = profile.basisBoardTeamID, profile.basisBoard?.members?.contains(where: { $0.userId == id }) == true {
            boards.insert(other)
        }
        let known = isGroupMode && profile.directoryFresh
        let fromDirectory: [String]? = pokeDirectoryTeamIDs[id] ?? nil
        return PersonProfileRules.sharedGroupIDs(
            isMe: isMe, directoryTeamIDs: fromDirectory, directoryKnown: known,
            boardTeamIDs: boards, myGroupOrder: myGroups.map(\.teamId)
        )
    }

    private func personProfileIsBlocked(_ userID: String) -> Bool {
        blockHiddenPeerIDs.contains(userID) || blockedPeople.contains { $0.userID == userID }
    }

    func personProfileShape(_ profile: PersonProfileState) -> PersonProfileShape {
        let id = profile.userID
        let basis = personProfileBasisTeamID(profile)
        let row = personProfileBoardRow(profile, basis: basis)
        // legacy(그룹 화면 문이 닫힌 옛 길)는 보드 원본이 없다 — 고른 팀 명단에 있으면 같은 팀이다.
        let onLegacyRoster = !isGroupMode && basis != nil && basis == currentTeamID && teamMembers.contains { $0.id == id }
        let entry = pokeDirectory.first { $0.userID == id }
        let teamIDs: [String]? = pokeDirectoryTeamIDs[id] ?? nil
        let myIDs = myGroupIDs
        var facts = PersonProfileRules.Facts()
        facts.isMe = id == session?.userID
        facts.isBlocked = personProfileIsBlocked(id)
        facts.onBasisBoard = row != nil || onLegacyRoster
        facts.suspended = row?.suspended == true || (onLegacyRoster && teamMembers.first { $0.id == id }?.suspended == true)
        facts.readOnlyPeer = messagePeerReadOnlyBlock(id) == .readOnly
        facts.directoryFresh = profile.directoryFresh
        facts.groupMode = isGroupMode
        facts.inDirectory = entry != nil
        facts.sharesGroupInDirectory = teamIDs.map { !myIDs.isDisjoint(with: $0) }
        return PersonProfileRules.shape(facts)
    }

    // MARK: 카드 값

    /// 카드가 그리는 값(시계 무관). 보이는 카드가 없으면 nil.
    var personProfileCard: PersonProfileCardModel? {
        guard let profile = visiblePersonProfile else { return nil }
        let id = profile.userID
        let isMe = id == session?.userID
        let basis = personProfileBasisTeamID(profile)
        let row = personProfileBoardRow(profile, basis: basis)
        let roster = teamMembers.first { $0.id == id }
        let entry = pokeDirectory.first { $0.userID == id }
        let shape = personProfileShape(profile)

        let name = TeamMemberStatus.boardName(row?.displayName)
            ?? entry?.name
            ?? roster?.name
            ?? profile.seed.name
            ?? GroupScreenCopy.personalMemberPlaceholder
        let avatarURL = row?.avatarUrl.flatMap(URL.init(string:)) ?? entry?.avatarURL ?? roster?.avatarURL ?? profile.seed.avatarURL
        let role = row?.role == .owner || row?.role == .deputy ? row?.role : nil
        let center = CenterLabel.display(row?.center) ?? entry?.center
        let focused = isMe ? focusMode : (row?.focusMode ?? entry?.isFocused ?? false)
        let status = StatusMessage.display(row?.statusMessage) ?? entry?.statusMessage

        let work = personProfileWorkSource(profile, basis: basis, row: row, roster: roster)
        let showsWork = PersonProfileRules.showsWork(shape) && work != nil
        let basisCaption: String? = showsWork && myGroups.count > 1
            ? myGroups.first { $0.teamId == basis }.flatMap { $0.name }.map(PersonProfileCopy.basis)
            : nil

        let shared = (PersonProfileRules.showsWork(shape) || shape == .unknown) ? personProfileSharedGroupIDs(profile) : nil
        let sharedNames = (shared ?? []).compactMap { teamID in myGroups.first { $0.teamId == teamID }?.name }

        let poke = PersonProfileRules.pokeState(shape, directoryFresh: profile.directoryFresh, entry: entry,
                                                canPoke: snapshot.isWorking, isMyselfFocused: focusMode)
        let menu = PersonProfileRules.menuEntries(shape, reportsAllowed: showsGroupReportEntries)

        var notice: (text: String, isError: Bool)?
        if let blockNotice = blockReportNotice(on: .profile) {
            notice = (blockNotice.text, blockNotice.isError)
        } else if profile.unblockPressed, let text = blockedListNotice {
            notice = (text, true)
        } else if profile.pokePressed, let text = pokeNotice {
            notice = (text, true)
        }

        return PersonProfileCardModel(
            userID: id, anchor: profile.anchor, name: name, avatarURL: avatarURL,
            characterHint: row?.character ?? profile.seed.character,
            shape: shape, role: role, center: center, isFocused: focused, statusMessage: status,
            showsWork: showsWork, basisCaption: basisCaption,
            rank: PersonProfileRules.rank(rows: profile.ranking?.rows, userID: id),
            rankLoading: isGroupMode && !profile.rankingLoaded,
            sharedGroupNames: sharedNames, poke: poke, showsMessage: PersonProfileRules.showsMessage(shape),
            menu: menu, notice: notice, confirmingUnblock: profile.confirmingUnblock,
            unblocking: unblockingUserIDs.contains(id),
            isSending: groupReport.sending || isSendingReport
        )
    }

    /// 근무 칸의 원천(시계 없이 고른다). nil = 근무 칸을 뺀다(근무 숨김 · 기준 그룹 모름 · 다른 그룹 보드가 오기 전 · 실패).
    private enum PersonProfileWorkSource {
        /// 고른 그룹 — 홈 줄과 같은 판정(`displayPresence` · `displayWeeklySeconds` · `displayTodaySeconds`).
        case current(TeamMemberStatus)
        /// 다른 그룹 — 카드가 받은 보드 줄.
        case other(TeamMemberStatus, boardNow: Date?, stale: Bool, goalSeconds: Int?)
    }

    private func personProfileWorkSource(_ profile: PersonProfileState, basis: String?, row: GroupBoardMember?,
                                         roster: TeamMemberStatus?) -> PersonProfileWorkSource? {
        guard let basis else { return nil }
        let isMe = profile.userID == session?.userID
        if basis == currentTeamID {
            guard let roster, !roster.suspended || isMe else { return nil }
            if groupRowOverlay(for: roster.id)?.hidden == true { return nil }
            // 그룹 모드인데 보드 원본이 없는 줄(받기 전)은 그리지 않는다(지어내지 않는다).
            if isGroupMode, showsGroupScreens, row == nil { return nil }
            return .current(roster)
        }
        guard let row, row.work?.isVisible == true, !row.suspended || isMe else { return nil }
        let boardNow = profile.basisBoard?.now?.date
        let member = TeamMemberStatus(groupBoardMember: row, boardNow: boardNow, fallbackName: "", isMe: isMe)
        let goalHours = myGroups.first { $0.teamId == basis }?.weeklyGoalHours ?? profile.basisBoard?.team?.weeklyGoalHours
        return .other(member, boardNow: boardNow, stale: row.work?.stale == true && member.status == .working,
                      goalSeconds: goalHours.map { $0 * 3_600 })
    }

    /// 근무 줄 · 타일 셋의 값. **시계 잎 안에서만 부른다**(팝업 전체가 매초 다시 그려지지 않게 — 인계 6-7).
    func personProfileWork(now: Date) -> PersonProfileWork? {
        guard let profile = visiblePersonProfile, PersonProfileRules.showsWork(personProfileShape(profile)) else { return nil }
        let basis = personProfileBasisTeamID(profile)
        let row = personProfileBoardRow(profile, basis: basis)
        let roster = teamMembers.first { $0.id == profile.userID }
        switch personProfileWorkSource(profile, basis: basis, row: row, roster: roster) {
        case nil:
            return nil
        case .current(let member):
            let line: PersonProfileWorkLine
            switch displayPresence(of: member, now: now) {
            case .activeWorking: line = .working(seconds: member.currentDurationSeconds(now: now))
            case .staleWorking: line = .stale
            case .offWork: line = .resting
            }
            let week = displayWeeklySeconds(of: member, now: now)
            let goal = teamGoalSeconds
            return PersonProfileWork(
                line: line, todaySeconds: displayTodaySeconds(of: member, now: now), weekSeconds: week,
                goalFraction: goal > 0 ? TeamWeeklyGoal(workedSeconds: week, goalSeconds: goal).progress : nil
            )
        case .other(let member, let boardNow, let stale, let goalSeconds):
            let working = member.status == .working
            let since = working ? member.currentSessionStartedAt : nil
            let frozen = stale ? min(now, boardNow ?? now) : nil
            let line: PersonProfileWorkLine = !working ? .resting
                : (stale ? .stale : .working(seconds: max(0, Int(now.timeIntervalSince(since ?? now)))))
            let today = PersonProfileRules.todaySeconds(closedToday: member.todayDurationSeconds, fetchedAt: boardNow,
                                                        openSince: since, openEnd: frozen, now: now)
            let week = PersonProfileRules.weekSeconds(closedWeek: member.weeklyDurationSeconds, fetchedAt: boardNow,
                                                      openSince: since, openEnd: frozen, now: now)
            return PersonProfileWork(
                line: line, todaySeconds: today, weekSeconds: week,
                goalFraction: goalSeconds.flatMap { $0 > 0 ? TeamWeeklyGoal(workedSeconds: week, goalSeconds: $0).progress : nil }
            )
        }
    }

    // MARK: 단추

    /// [메시지 보내기] — 카드를 닫고 1:1 대화로. 1:1 머리에서 연 카드는 카드만 닫는다(이미 그 대화다).
    func personProfileSendMessage() {
        guard let profile = visiblePersonProfile else { return }
        let id = profile.userID
        closePersonProfile()
        guard case .screen(let back) = profile.anchor else { return }
        openMessagePanel(peer: id, from: .profile(back))
    }

    /// [콕 찌르기] — 일반 콕만(울트라 없음). 콕 목록에 남은 앞 실패 문구가 카드에 뜨지 않게 누르는 순간 비우고 '이 카드에서 누름'을 세운다.
    func personProfilePoke() {
        guard let profile = visiblePersonProfile, profile.userID != session?.userID else { return }
        pokeNotice = nil
        personProfile?.pokePressed = true
        sendPoke(to: profile.userID)
    }

    /// [내 프로필 고치기]는 화면이 설정 창을 연다(레일 [설정]과 같은 꼴 — 창 먼저, 팝오버 나중). 스토어는 카드만 닫는다.
    func personProfileWillOpenSettings() {
        closePersonProfile()
    }

    /// ··· → [신고 ▸ 사유] · [신고하고 차단 ▸ 사유]. 사유를 고른 순간 `report_target('profile')` 로 보낸다. [신고하고 차단]은
    /// **`ok` 를 받은 뒤에만** 차단 확인 시트로 넘어간다(차단하는 문은 시트의 [차단하기] 하나다). 반환 Task 는 시험 손잡이다.
    @discardableResult
    func sendProfileReport(reason: ContentReportReason, thenBlock: Bool) -> Task<Bool, Never>? {
        guard let profile = visiblePersonProfile, profile.userID != session?.userID else { return nil }
        guard let report = startGroupReport(.profile(userID: profile.userID), reason: reason) else { return nil }
        let serial = profile.serial
        let target = BlockReportTarget(peerID: profile.userID, peerName: personProfileCard?.name ?? "")
        return Task { @MainActor in
            let ok = await report.value
            guard ok, thenBlock, personProfile?.serial == serial, visiblePersonProfile != nil else { return ok }
            openPersonProfileBlockConfirm(target, anchor: profile.anchor)
            return ok
        }
    }

    /// ··· → [차단]. 확인 시트를 카드 자리에 연다. 1:1 머리에서 연 카드는 카드를 닫고 대화 자리에 연다 — 지금 1:1 머리 ··· → [차단하기]와
    /// 같은 길(차단하면 대화가 닫혀 콕 목록에 서고 결과 줄도 거기 선다 — 인계 4-3 권고).
    func personProfileBlock() {
        guard let card = personProfileCard, card.shape != .me else { return }
        openPersonProfileBlockConfirm(BlockReportTarget(peerID: card.userID, peerName: card.name), anchor: card.anchor)
    }

    private func openPersonProfileBlockConfirm(_ target: BlockReportTarget, anchor: PersonProfileAnchor) {
        if case .messageHeader = anchor {
            closePersonProfile()
            openBlockConfirm(target, surface: .message)
        } else {
            openBlockConfirm(target, surface: .profile)
        }
    }

    /// ··· → [차단 해제] — 카드 안 같은 줄에서 한 번 더 묻는다(설정 [차단한 사람] 줄과 같은 관례).
    func personProfileAskUnblock() {
        guard visiblePersonProfile != nil else { return }
        personProfile?.confirmingUnblock = true
    }

    func personProfileCancelUnblock() {
        personProfile?.confirmingUnblock = false
    }

    func personProfileConfirmUnblock() {
        guard let profile = visiblePersonProfile else { return }
        personProfile?.confirmingUnblock = false
        personProfile?.unblockPressed = true
        unblock(profile.userID)
    }

    // MARK: [뒤로](인계 4-1)

    /// 대화 패널의 [뒤로] **전용**. 프로필을 거쳐 연 대화면 카드를 연 그룹 설정 · 대화방으로 돌아간다(그 사이 그룹이 바뀌었으면 홈 —
    /// 되돌려 고르지 않는다). 다른 길(레일 · 다른 패널 · 차단)은 지금처럼 `closeMessagePanel()` 을 부른다. 돌아온 뒤 카드는 다시 띄우지 않는다.
    func backFromMessagePanel() {
        let origin = messagePanelOrigin
        closeMessagePanel()
        guard case .profile(.group(let page, let teamID, let returnsToPoke)) = origin,
              teamID == nil || teamID == currentTeamID else { return }
        openGroupPanel(page)
        guard isGroupPanelVisible, groupState.panelPage == page else { return }
        if page == .chat { groupChat.returnsToPoke = returnsToPoke }
    }
}
