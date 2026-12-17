import Foundation

// 아잉 큐브 스토어 — 로비 · 초대 · 방 동작(만들기·초대·참가·거절·나가기·시작) · 순위 · 차단 거울.
// 규약은 RummyStore.swift 머리말 ①~⑩.

extension RummyStore {
    // MARK: - 로비

    /// 로비를 읽는다. 도는 중에 또 불리면 끝난 뒤 **한 번 더** 읽는다(합치기 — `refreshMatch` 의 `stateAgain` 과 같은 꼴).
    /// 앞 조회는 그 뒤에 생긴 초대를 모르므로, 그 사이 온 초인종을 버리면 배너·말풍선이 다음 계기까지 안 뜬다.
    /// 나르던 작업이 취소돼 조회가 접히면, 합쳐진 부름은 취소 밖으로 넘긴다(`handOffLobby`).
    package func refreshLobby() async {
        guard host?.session != nil else { return }
        if lobbyInFlight {
            lobbyAgain = true
            return
        }
        lobbyInFlight = true
        let generation = resetGeneration
        let sessionGeneration = host?.sessionGeneration
        // 넘기기는 비구조 Task 를 만들 뿐이라, 넘겨받은 조회는 이 함수가 돌아오고 아래 `lobbyInFlight` 내리기까지 끝난 **뒤에** 돈다
        //   (MainActor). 그래서 두 defer 의 선언 순서와 무관하다 — 넘겨받은 조회가 "도는 중" 에 막히는 일은 없다.
        var handOff = false
        defer { if handOff { handOffLobby(generation: generation, sessionGeneration: sessionGeneration) } }
        defer { if generation == resetGeneration { lobbyInFlight = false } }
        // 이번 바퀴가 합쳐진 부름의 몫인가(첫 바퀴는 부른 작업 자신의 몫).
        var owed = false
        repeat {
            lobbyAgain = false
            lastLobbyRequestAt = clock()
            let revision = matchRevision
            guard let result = await perform({ try await $0.rummyLobby(accessToken: $1) }) else {
                // 나르던 작업(폰 `.refreshable` 등)이 취소됐다 — 이 작업 안에서는 더 읽을 수 없다. 합쳐진 부름이 있으면 넘긴다.
                handOff = Task.isCancelled && (owed || lobbyAgain)
                return
            }
            switch result {
            case .success(let response):
                await applyLobby(response, revision: revision)
            case .failure(let error):
                if isSchemaMissing(error) {
                    Self.logger.notice("lobby unavailable — rummy functions missing on server")
                    noteServerMissing()
                } else {
                    Self.logger.notice("lobby request failed")
                    if !lobbyLoadFailed { lobbyLoadFailed = true }
                }
            }
            owed = true
        } while lobbyAgain && generation == resetGeneration
    }

    /// 로비를 **나르던 작업 자체**가 취소돼(폰 `.refreshable` · 화면을 떠남 — 구조적 작업이라 `outsidePolling` 이 못 지킨다) 조회가
    /// 접혔는데, 그 조회에 합쳐진 부름(초대 초인종 · 겹친 계기)이 남았다 —
    /// 그 한 번을 **취소 밖** Task 로 낸다(2026-11-03 적대 검증 P2 · 체스와 같은 수리).
    /// 로그아웃(세대 · 세션 세대가 바뀜) 뒤에는 내지 않는다. 그 사이 다른 로비 조회가 이미 돌기 시작했으면 그것이 이 부름보다 나중에
    /// 나간 조회라 내지 않는다. 넘겨받은 조회는 취소되지 않는 작업이라 또 넘길 일이 없다(무한 반복 없음).
    func handOffLobby(generation: Int, sessionGeneration: Int?) {
        Task { @MainActor [weak self] in
            guard let self, generation == self.resetGeneration, self.host?.sessionGeneration == sessionGeneration,
                  !self.lobbyInFlight else { return }
            await self.refreshLobby()
        }
    }

    /// 로비 응답을 옮긴다. `revision` 은 그 요청을 낼 때의 `matchRevision` 이다(nil = 지금 것).
    package func applyLobby(_ response: RummyLobby, revision: Int? = nil) async {
        guard response.status == .ok else {
            Self.logger.notice("lobby refused status=\(response.status.rawValue, privacy: .public)")
            switch response.status {
            case .unsupportedClient: noteUpdateRequired()
            case .unauthorized: setNotice(RummyNoticeText.signInAgain)
            default: if !lobbyLoadFailed { lobbyLoadFailed = true }
            }
            return
        }
        noteServerNow(response.serverNowMs)
        if availability != .available { availability = .available }
        if lobbyLoadFailed { lobbyLoadFailed = false }
        rawLobby = response
        duelGroup.noteServerStakes(response.stakes)
        publishLobby()
        applyRuby(response.me?.rubyBalance)
        if let stakes = response.stakes, let first = stakes.first, !stakes.contains(selectedStake) {
            selectedStake = first
        }
        // 새 초대 — 방 id 마다 **한 번**. 차단한 방장의 초대는 알리지 않는다(본 것으로는 적는다).
        for room in response.invites ?? [] where !seenInviteIDs.contains(room.id) {
            seenInviteIDs.insert(room.id)
            guard !isHidden(room) else { continue }
            onInviteArrived?(room)
        }
        // 내 방·판.
        let mine = response.me?.activeMatchId ?? response.me?.room?.id
        // 이 기기가 접은 판은 늦은 로비가 되살리지 못한다(나가기 전에 나간 조회 · 서버에 아직 안 닿은 기권). 안 그러면 판은 없는데 id 만 살아
        // 다른 게임 입구가 다음 로비까지 '큐브 하는 중'으로 막힌다(`hasLiveRummyMatch`). 서버에 정말 남은 자리는 서버 `busy` 와 90초 끊김 기권이 맡는다.
        activeMatchID = mine.flatMap { dismissedMatchIDs.contains($0) ? nil : $0 }
        if let mine {
            guard !dismissedMatchIDs.contains(mine) else { return }
            // 같은 id 면 신호·폴링·따라잡기가 이미 그 판을 읽는다 — 단, 모르는 status 로 든 판은 여기서도 다시 읽는다.
            if match?.id != mine || match?.status == .finished || match?.status == .unknown {
                await refreshMatch(id: mine)
            }
        } else if let current = match, Self.isUnsettled(current.status),
                  (revision ?? matchRevision) == matchRevision {
            // 서버는 내 방·판이 없다고 한다 — 그 판을 직접 읽어 사정(닫힘·끝남·기권)을 안다. 지우지 않는다.
            await refreshMatch(id: current.id)
        }
    }

    /// 판돈 차감(판 시작)·정산(판 끝)을 **처음 본** 순간 로비를 한 번 다시 읽어 잔액을 맞춘다(머리말 ⑯).
    /// 판 state 에는 잔액이 없다 — 이게 없으면 판 화면 머리글이 시작 전 잔액(판돈 빼기 전)을 끝까지 보인다.
    func refreshRubyAfterSettlement() {
        guard host?.session != nil else { return }
        Task { [weak self] in await self?.refreshLobby() }
    }

    /// 차단 거울을 거친 로비를 낸다(관찰자를 헛되게 깨우지 않게 같으면 대입하지 않는다).
    func publishLobby() {
        guard var shown = rawLobby else {
            if lobby != nil { lobby = nil }
            return
        }
        if !hiddenPeerIDs.isEmpty {
            shown.users = shown.users?.filter { !hiddenPeerIDs.contains($0.id) }
            shown.invites = shown.invites?.filter { !isHidden($0) }
            shown.publicRooms = shown.publicRooms?.filter { !isHidden($0) }
        }
        // 나가기로 접은 방을 늦게 온 로비 응답이 다시 '내 방' 카드로 세우지 않게(나가기 전에 나간 조회).
        if let room = shown.me?.room, dismissedMatchIDs.contains(room.id) { shown.me?.room = nil }
        if lobby != shown { lobby = shown }
    }

    // MARK: - 내 방(방 카드의 원천)

    /// 방 카드에 그릴 내 방 — `shownRoom(match:lobby:)` 를 지금 값으로.
    package var myRoom: RummyRoom? { Self.shownRoom(match: match, lobby: lobby) }

    /// 방 카드에 그릴 내 방. **들고 있는 forming 판 state 가 먼저**고, 없을 때만 로비 `me.room` 이다.
    ///
    /// 왜(10-30 운영 결함 — 방 만들기 뒤 방 화면이 20~30초 안 떴다): 만들기·참가 응답과 초인종·5초 폴링은 `match` 만
    /// 갈고(phase = .room), 로비 `me.room` 은 **30초 로비 폴링**만 간다. 방 카드가 로비 `me.room` 만 보면 phase 는 이미
    /// 방인데 화면은 '방 만들기' 카드에 머물고, 들어온 사람·[시작] 단추(참가 2명↑)도 30초씩 늦는다.
    /// `match` 는 서버 `rummy_state` 의 forming 모양 그대로다(자리 = joined·invited, 초대 자리는 seat_no null) —
    /// 로비 ROOM 과 같은 칸을 옮기고, 방장 얼굴은 방장 자리 줄에서(없으면 같은 방의 로비 값) 읽는다.
    package nonisolated static func shownRoom(match: RummyMatchState?, lobby: RummyLobby?) -> RummyRoom? {
        let listed = lobby?.me?.room
        guard let match, match.status == .forming else { return listed }
        let sameListed = listed?.id == match.id ? listed : nil
        let hostSeat = match.hostId.flatMap { hostID in match.seats?.first { $0.userId == hostID } }
        let host: RummyPeer? = hostSeat.map {
            RummyPeer(id: $0.userId, displayName: $0.displayName, avatarUrl: $0.avatarUrl, character: $0.character)
        } ?? sameListed?.host ?? match.hostId.map { RummyPeer(id: $0, displayName: nil, avatarUrl: nil, character: nil) }
        let seats: [RummyRoomSeat]? = match.seats.map { rows in
            rows.map {
                RummyRoomSeat(userId: $0.userId, displayName: $0.displayName, avatarUrl: $0.avatarUrl,
                              character: $0.character, state: $0.state, seatNo: $0.seatNo)
            }
        } ?? sameListed?.seats
        return RummyRoom(
            id: match.id, host: host, stake: match.stake ?? sameListed?.stake,
            isPublic: match.isPublic ?? sameListed?.isPublic,
            expiresAtMs: match.expiresAtMs ?? sameListed?.expiresAtMs,
            maxSeats: match.maxSeats ?? sameListed?.maxSeats, seats: seats)
    }

    /// 차단한 사람이 방장이거나 자리에 낀 방인가.
    func isHidden(_ room: RummyRoom) -> Bool {
        guard !hiddenPeerIDs.isEmpty else { return false }
        if let host = room.host?.id, hiddenPeerIDs.contains(host) { return true }
        return room.seats?.contains { hiddenPeerIDs.contains($0.userId) } ?? false
    }

    // MARK: - 초대

    /// 메뉴바 점·배너.
    package var hasIncomingInvite: Bool { !incomingInvites.isEmpty }

    /// 〔게임 스위치〕 스위치가 지금 이 게임을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(앉은 방 · 판). 받은 초대(배너 · 메뉴바 점 · 말풍선 ·
    /// 사이드바 점 · 창 로비)가 이 값 하나로 빈다. 허브 칸 · 사이드바 문도 이 값으로 거르면 된다(하던 판은 끝까지 — 계약 §5).
    package var isHiddenBySwitch: Bool { isSwitchedOff && !(phase == .room || phase == .playing) }

    /// 받은 초대(최근 순, 서버 순서 그대로). 차단한 방장의 초대·지금 앉은 방은 뺀다.
    /// 〔게임 스위치〕 스위치가 이 게임을 숨기면 비어 있다(`isHiddenBySwitch`).
    package var incomingInvites: [RummyRoom] {
        if isHiddenBySwitch { return [] }
        let rooms = lobby?.invites ?? []
        guard let current = match?.id else { return rooms }
        return rooms.filter { $0.id != current }
    }

    // MARK: - 방 동작

    /// `selectedStake`·`createPublic` 으로 방을 만든다.
    package func createRoom() {
        let stake = selectedStake
        let isPublic = createPublic
        runAction { store in
            let ticket = store.issueTicket()
            guard let result = await store.perform({
                try await $0.rummyCreate(accessToken: $1, stake: stake, isPublic: isPublic)
            }) else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                guard response.status == .ok, let id = response.matchId ?? response.state?.id else {
                    store.noteRefusal(response, action: .create)
                    return
                }
                store.setNotice(nil)
                // 이 기기가 세운 방(머리말 ⑮) — 만들기는 id 를 응답에서야 안다.
                store.markEngaged(id)
                store.matchRevision &+= 1
                store.activeMatchID = id
                store.dismissedMatchIDs.remove(id)
                if let state = response.state {
                    store.applyState(state, ticket: ticket)
                } else {
                    await store.refreshMatch(id: id)
                }
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 방장이 사람을 골라 초대한다. 성공이면 방 state 를 다시 읽는다(초대 자리가 보인다).
    package func invite(_ userID: UUID) {
        guard let room = match, room.status == .forming else { return }
        let roomID = room.id
        runAction { store in
            let ticket = store.issueTicket()
            guard let result = await store.perform({
                try await $0.rummyInvite(accessToken: $1, matchID: roomID, userID: userID)
            }) else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                guard response.status == .ok else {
                    store.noteRefusal(response, action: .invite)
                    return
                }
                store.setNotice(RummyNoticeText.invited)
                if let state = response.state {
                    store.applyState(state, ticket: ticket)
                } else {
                    await store.refreshMatch(id: roomID)
                }
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 초대 수락 또는 공개 방 참가.
    package func join(_ roomID: UUID) {
        runAction { store in
            let ticket = store.issueTicket()
            // 보내기 직전에 적는다(머리말 ⑮) — 답이 안 와도 서버엔 앉았을 수 있다.
            store.markEngaged(roomID)
            guard let result = await store.perform({ try await $0.rummyJoin(accessToken: $1, matchID: roomID) })
            else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                guard response.status == .ok else {
                    // 못 앉았다 — 들고 있는 방이 아니면 장부에서 걷는다.
                    if store.match?.id != roomID { store.forgetEngaged(roomID) }
                    store.noteRefusal(response, action: .join)
                    // 닫혔거나 초대가 없어진 방 — 로비를 다시 읽어 그 카드를 걷는다.
                    if response.status == .roomClosed || response.status == .notInvited
                        || response.status == .roomFull || response.status == .notFound {
                        await store.refreshLobby()
                    }
                    return
                }
                store.setNotice(nil)
                store.matchRevision &+= 1
                store.activeMatchID = roomID
                store.dismissedMatchIDs.remove(roomID)
                if let state = response.state {
                    store.applyState(state, ticket: ticket)
                } else {
                    await store.refreshMatch(id: roomID)
                }
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 받은 초대를 거절한다. 성공이면 그 카드를 곧바로 걷는다(다음 로비가 확인한다).
    package func decline(_ roomID: UUID) {
        runAction { store in
            guard let result = await store.perform({ try await $0.rummyDecline(accessToken: $1, matchID: roomID) })
            else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                if response.status == .ok {
                    store.setNotice(nil)
                    store.dropInvite(roomID)
                } else {
                    store.noteRefusal(response, action: .decline)
                    await store.refreshLobby()
                }
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 방 나가기(방장이면 방이 닫힌다) / 판 기권. 끝난 판이면 결과 접기와 같다.
    package func leave() {
        guard let current = match else { return }
        if current.status == .finished {
            dismissResult()
            return
        }
        let matchID = current.id
        runAction { store in
            let ticket = store.issueTicket()
            guard let result = await store.perform({ try await $0.rummyLeave(accessToken: $1, matchID: matchID) })
            else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                guard response.status == .ok else {
                    store.noteRefusal(response, action: .leave)
                    if let state = response.state { store.applyState(state, ticket: ticket) }
                    return
                }
                store.setNotice(nil)
                store.dismissedMatchIDs.insert(matchID)
                store.matchRevision &+= 1
                if store.activeMatchID == matchID { store.activeMatchID = nil }
                if store.match?.id == matchID { store.clearMatch() }
                await store.refreshLobby()
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 방장이 판을 시작한다. 빠진 자리가 있으면 시작하지 않고 방 state 를 다시 읽는다.
    package func startGame() {
        guard let room = match, room.status == .forming else { return }
        let roomID = room.id
        runAction { store in
            let ticket = store.issueTicket()
            store.markEngaged(roomID)
            guard let result = await store.perform({ try await $0.rummyStart(accessToken: $1, matchID: roomID) })
            else { return }
            switch result {
            case .success(let response):
                store.noteServerNow(response.serverNowMs)
                if response.status == .ok {
                    store.setNotice(nil)
                    if let state = response.state {
                        store.applyState(state, ticket: ticket)
                    } else {
                        await store.refreshMatch(id: roomID)
                    }
                    return
                }
                store.noteRefusal(response, action: .start)
                if let state = response.state {
                    store.applyState(state, ticket: ticket)
                } else if response.status == .seatsDropped {
                    await store.refreshMatch(id: roomID)
                }
            case .failure(let error):
                store.noteActionFailure(error)
            }
        }
    }

    /// 결과 화면 [로비로]. 그 판은 다시 끌려오지 않는다.
    package func dismissResult() {
        guard let current = match else { return }
        dismissedMatchIDs.insert(current.id)
        if activeMatchID == current.id { activeMatchID = nil }
        clearMatch()
        setNotice(nil)
        guard host?.session != nil else { return }
        Task { [weak self] in await self?.refreshLobby() }
    }

    // MARK: - 순위

    package func refreshRanking() {
        guard rankingEnabled, host?.session != nil else { return }
        Task { [weak self] in await self?.loadRanking() }
    }

    package func loadRanking() async {
        let generation = resetGeneration
        await duelGroup.runRankLoads(isCurrent: { generation == resetGeneration }) { await loadRankingPass() }
    }

    private func loadRankingPass() async {
        guard rankingEnabled, host?.session != nil, !rankingInFlight else { return }
        rankingInFlight = true
        let generation = resetGeneration
        defer { if generation == resetGeneration { rankingInFlight = false } }
        lastRankingRequestAt = clock()
        // 그룹 개편 순위 범위(§3-9) — legacy(기본)는 지금 본문 그대로다(`DuelRankScope.swift`).
        let ticket = duelGroup.beginRankRequest()
        guard let result = await perform({ try await $0.rummyRanking(query: ticket.query, accessToken: $1) }) else { return }
        switch result {
        case .success(let scoped):
            // 도는 사이 범위가 바뀌었거나 더 늦은 요청이 있으면 옛 줄이다 — 버린다(새 범위는 끝난 뒤 `runRankLoads` 가 한 번 더 읽는다).
            guard duelGroup.admitsRank(ticket) else { return }
            let response = scoped.base
            noteServerNow(response.serverNowMs)
            switch response.status {
            case .ok:
                duelGroup.noteRankNeedOptIn(scoped.needOptIn)
                if rankingLoadFailed { rankingLoadFailed = false }
                if ranking != response { ranking = response }
            case .unsupportedClient: noteUpdateRequired()
            default:
                Self.logger.notice("ranking refused status=\(response.status.rawValue, privacy: .public)")
                if !rankingLoadFailed { rankingLoadFailed = true }
            }
        case .failure(let error):
            if isSchemaMissing(error) {
                noteServerMissing()
            } else if !rankingLoadFailed {
                rankingLoadFailed = true
            }
        }
    }

    // MARK: - 차단 거울

    package func setHiddenPeers(_ ids: Set<UUID>) {
        guard hiddenPeerIDs != ids else { return }
        hiddenPeerIDs = ids
        publishLobby()
    }

    // MARK: - 내부

    /// 거절 응답 한 줄(문구는 `RummyNoticeText` 표). 버전 거절은 화면 전체를 '업데이트 필요' 로 바꾼다.
    func noteRefusal(_ response: RummyActionResponse, action: RummyNoticeText.Action) {
        Self.logger.notice(
            "\(action.rawValue, privacy: .public) refused status=\(response.status.rawValue, privacy: .public)")
        applyRuby(response.rubyBalance)
        if response.status == .unsupportedClient {
            noteUpdateRequired()
            return
        }
        setNotice(RummyNoticeText.status(response.status, for: action, groupMode: duelGroup.isGroupMode))
    }

    /// 받은 초대 카드 하나를 걷는다(원본과 거울 둘 다).
    func dropInvite(_ roomID: UUID) {
        guard var raw = rawLobby, raw.invites?.contains(where: { $0.id == roomID }) == true else { return }
        raw.invites?.removeAll { $0.id == roomID }
        rawLobby = raw
        publishLobby()
    }

    /// 방·판을 내린다(편집기·작업 전송·마감 깨우기까지).
    /// 로비 `me.room` 이 그 방이면 같이 걷는다 — 닫힘·나가기·빠짐을 안 순간 방 카드가 내려가야 한다(다음 30초 로비 폴링까지
    /// 닫힌 방의 [시작]·[나가기] 가 남지 않게). 다음 로비 응답이 확인한다.
    package func clearMatch() {
        if let cleared = match?.id {
            forgetRack(matchID: cleared)
            forgetEngaged(cleared)
        }
        pendingOwnReactions = []
        seenReactionKeys = []
        if !reactionFeed.isEmpty { reactionFeed = [] }
        lastSentLayout = nil
        if let cleared = match?.id, rawLobby?.me?.room?.id == cleared {
            rawLobby?.me?.room = nil
            publishLobby()
        }
        if match != nil { match = nil }
        if editor != nil { editor = nil }
        editorKey = nil
        editorSeq = nil
        lastSentDraft = nil
        cancelDraft()
        deadlineTask?.cancel()
        deadlineTask = nil
        deadlineWakeKey = nil
        refreshPhase()
    }
}
