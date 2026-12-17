import CheckCore
import Foundation

/// 아이폰 그룹 화면 ↔ 서버(공용 층 `SupabaseWorkService` 그룹 함수 — restructure/mac-int 07977584).
///
/// 하는 일(계약 판 1 §7-2 · 설계 정본 checkcore-group-layer.md):
/// - **부트**: `app_bootstrap` 답 → 화면 문(`groupsUI` — 맥과 같은 판정) · 나이 · 약관 한 번 확인 · 그룹 상한 · 만들기 가능 · 신고 함수.
///   묻는 곳은 세션 스토어 하나다(로그인 직후 · 앞으로 올 때는 세션 스토어가 스스로, 5분 박자 · `app_config` 신호는 여기서 시킨다).
///   답은 `MobileSessionStore.onBootstrap` 으로 받는다.
/// - **내 그룹**: `team_mine`(세션 스토어의 소속 읽기 — 프로필과 같은 한 번) + `team_chat_unread` → 칩 · 카드 · 대화방 묶음 · 보낸 요청.
///   고른 그룹은 현황(`team_status_board`) · 이번 주 사람별 순위 · (관리자면) 가입 요청까지.
/// - **쓰기 · 읽기**: 스토어의 `writeCall` · `readCall` 을 공용 층 함수로 잇는다(스토어 · 화면은 서버를 모른다).
/// - **신호**: team_chat → 안 읽은 수(+ 열린 방 새로 읽기) · team → 내 그룹 · app_config → 부트.
/// 데모에서는 만들지 않는다(데모는 `MobileDemoGroups` 가 화면 상태를 바로 넣는다).
@MainActor
package final class GroupsSync {
    private let groups: GroupsStore
    private let context: MobileContext
    package private(set) var gates = GroupGates.legacy
    /// 부트를 다시 묻는 간격(계약 §7-2 '5분마다').
    package static let bootstrapInterval: Duration = .seconds(300)

    private var bootstrapLoop: Task<Void, Never>?
    private var summaries: [GroupSummary] = []
    private var boards: [String: GroupBoard] = [:]
    private var requests: [String: [GroupJoinRequestState]] = [:]
    /// 겹치는 새로 읽기를 하나로 합친다(도는 중이면 끝난 뒤 한 번 더).
    private var running: Set<String> = []
    private var again: Set<String> = []
    /// 내가 세션 스토어에 시킨 소속 읽기 수 — 그 답은 시킨 자리가 비춘다(`onGroupsLoaded` 로 또 비추지 않게). 로그아웃에도 비우지 않는다
    /// (도는 읽기가 끝나며 스스로 줄인다).
    private var ownProfileReads = 0
    /// 남이 띄운 소속 읽기(로그인 직후 · 지금 탭 가입 뒤)의 답 — 문이 열려 있으면 비춘다.
    private var pendingList: GroupList?
    /// 순위 공개 스위치를 마지막으로 읽은 때(60초 하한 — 맥 · 안드로이드와 같다).
    private var rankSwitchesReadAt: Date?
    package static let rankSwitchesMinInterval: TimeInterval = 60
    /// 〔1.0.24 · B43〕 `team` 신호 본문이 말해 준 내 그룹의 끝(그룹 id 소문자 → 까닭). 그 그룹이 목록에서 빠지는 읽기가 한 줄을 고르며 지운다.
    /// 그룹이 아직 목록에 있어도 지우지 않는다 — 신호보다 먼저 떠난 읽기가 옛 목록을 들고 돌아올 수 있다(그 뒤 한 번 더 읽는다).
    private var departures: [String: GroupDeparture] = [:]

    package init(groups: GroupsStore, context: MobileContext) {
        self.groups = groups
        self.context = context
        groups.writeCall = { [weak self] write in await self?.write(write) ?? .failed }
        groups.readCall = { [weak self] read in await self?.read(read) ?? .failed }
        groups.refreshCall = { [weak self] refresh in self?.handle(refresh) }
        groups.currentUserID = { [weak self] in self?.context.session.userID }
        groups.consentConfirmCall = { [weak self] terms in await self?.confirmAge(terms) ?? false }
        groups.photoFetch = { [weak self] path in
            guard let self else { throw CancellationError() }
            let generation = self.context.generation
            let service = self.context.service
            let data = try await self.context.withMobileSessionRetry { session in
                try await service.fetchGroupChatPhotoData(accessToken: session.accessToken, path: path)
            }
            guard generation == self.context.generation else { throw CancellationError() }
            return data
        }
        groups.rankCall = { [weak self] board, scope, on in await self?.saveRankSwitch(board, scope, on) ?? .failed }
        context.session.onBootstrap = { [weak self] boot in self?.apply(boot) }
        context.session.onGroupsLoaded = { [weak self] list in self?.receive(list) }
    }

    // MARK: - 사건

    /// 로그인 뒤 · 앞으로 올 때. 5분 박자를 건다 — 그 순간의 서버 문은 세션 스토어가 이미 물었다(로그인 직후 · `appDidBecomeActive`).
    /// 박자마다 세션 스토어의 '서버 문 다시 확인'(client_release + app_bootstrap → 막기 판정 — 계약 §7-2 '5분마다')을 시킨다.
    ///
    /// 〔12-06 · 대표 "다른거하다가 돌아오면 안떠"〕 대화방을 띄운 채 다른 앱에 갔다 오면 그 방을 **곧바로** 다시 읽는다(team_chat 신호와 같은 문).
    /// background 동안 소켓이 내려가 그 사이 team_chat 신호는 재생되지 않고, 방 화면의 `onAppear` · `.task` 는 앞으로 올 때 다시 오지 않는다 —
    /// 여기서 안 읽으면 다음 새 글 신호가 올 때까지 예전 글만 보였다(1.0.20 ~ 1.0.23). 떠 있는 방이 없으면 읽지 않는다(안 읽은 수는
    /// 앞으로 올 때의 부트 → 내 그룹 길이 맡는다). 소켓이 다시 붙은 뒤의 따라잡기는 실시간 러너 `.catchUp` 이 같은 문을 한 번 더 두드린다.
    package func activate() {
        bootstrapLoop?.cancel()
        bootstrapLoop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.bootstrapInterval)
                guard !Task.isCancelled else { return }
                await self?.refreshBootstrap()
            }
        }
        if context.router.visibleGroupChatID != nil { handle(.teamChat) }
    }

    package func deactivate() {
        bootstrapLoop?.cancel()
        bootstrapLoop = nil
    }

    /// 로그아웃 — 박자를 끊고 앞 사람의 그룹 사실을 버린다(스토어는 앱 모델이 `reset()`).
    package func reset() {
        deactivate()
        gates = .legacy
        summaries = []
        boards = [:]
        requests = [:]
        running = []
        again = []
        pendingList = nil
        rankSwitchesReadAt = nil
        departures = [:]
        chatUpdateWait?.cancel()
        chatUpdateWait = nil
    }

    /// 〔1.0.24 · B43〕 내 그룹이 끝난 까닭. 내보냄 · 해산은 한 줄을 띄우고, 다른 기기에서 내가 나간 것은 띄우지 않는다.
    package enum GroupDeparture: Equatable, Sendable { case kicked, disbanded, leftElsewhere }

    /// 〔1.0.24 · B43〕 `team` 신호 본문(`LiveRealtimeTransport.onTeamChange` — 초인종보다 먼저 온다). 적기만 한다 — 다시 읽기는 초인종
    /// (`handle(.team)`)이 그대로 시키고, 그 읽기에서 그룹이 빠지면 `applyGroups` 가 여기 적힌 까닭으로 한 줄을 고른다.
    /// 내보냄 · 나감은 **나**일 때만(다른 그룹원 일이면 그룹원 수만 바뀐다). 해산은 그룹원 모두에게 온다.
    package func noteTeamChange(_ signal: TeamChangeSignal) {
        guard let teamID = signal.teamId?.lowercased(), !teamID.isEmpty, let change = signal.change else { return }
        let isMe = signal.userId.map { $0.lowercased() } == context.session.userID?.lowercased() && signal.userId != nil
        switch change {
        case .disbanded: departures[teamID] = .disbanded
        case .kicked where isMe: departures[teamID] = .kicked
        case .left where isMe: departures[teamID] = .leftElsewhere
        default: break
        }
    }

    /// 〔1.0.24 · B43〕 앞 목록에 있던 그룹이 이번 목록에서 빠졌으면 한 줄(어느 화면이든 한 번). 그룹 모드의 목록끼리만 견준다 —
    /// legacy 꼴 목록(켜기 되돌림)은 그룹이 다 빠진 것처럼 보이지만 그건 내 그룹의 끝이 아니다. 이 기기에서 내가 나간 · 해산한 그룹은
    /// 그 자리 안내가 이미 말했으므로 건너뛴다. 신호를 놓쳤으면(백그라운드 · 끊김) 까닭을 모르니 '나가게 됐어요'(해산에도 참인 말).
    private func noticeDepartures(previous: [GroupSummary], list: GroupList) {
        guard list.mode?.isGroup == true, !previous.isEmpty else { return }
        let now = Set(list.groups.map { $0.teamId.lowercased() })
        var notice: String?
        for summary in previous where !now.contains(summary.teamId.lowercased()) {
            let reason = departures.removeValue(forKey: summary.teamId.lowercased())
            if groups.consumeSelfDeparture(summary.teamId) || reason == .leftElsewhere { continue }
            let name = summary.name ?? groups.cards[summary.teamId]?.name ?? ""
            notice = notice ?? (reason == .disbanded ? GroupsText.disbandedNotice(name) : GroupsText.removedNotice(name))
        }
        if let notice { groups.departureNotice = notice }
    }

    /// 실시간 새 신호 셋(계약 판 1 §5-1). 페이로드는 쓰지 않는다 — 신호는 '다시 읽어라'의 초인종이다.
    /// 〔1.0.24 · A46〕 `teamChatUpdate` = 대화방 글의 가림 · 반응이 바뀜(`team_chat_update` — 러너가 링의 drain 대신 보낸다).
    package enum Signal: Sendable { case teamChat, team, appConfig, teamChatUpdate }

    /// 〔1.0.24 · A46〕 `team_chat_update` 를 모으는 창(계약 §2-4 '0.3~1초 묶어 한 번' — 여럿이 연달아 누르면 신호가 몰린다). 시험은 줄여 쓴다.
    package var chatUpdateDelay: Duration = .milliseconds(500)
    private var chatUpdateWait: Task<Void, Never>?

    package func handle(_ signal: Signal) {
        switch signal {
        case .appConfig:
            Task { [weak self] in
                await self?.refreshBootstrap(joinsRunning: false)
                // 〔1.0.25 · F05〕 켜는 날 · 되돌리는 날 운영자 공지도 다시 읽는다(스로틀 없음 — 안드로이드 `PhoneAppModel` 과 같은 자리).
                self?.context.links.now?.appNotice.serverConfigDidChange()
            }
        case .team:
            groups.mentionRostersMayHaveChanged()
            coalesce("groups") { await $0.refreshGroups() }
        case .teamChat: coalesce("chat") { await $0.refreshChat() }
        case .teamChatUpdate:
            // 창이 열려 있으면 그 창이 이 신호까지 갚는다. 창 끝의 읽기가 도는 중에 온 신호는 `coalesce` 가 끝난 뒤 한 번 더로 합친다.
            guard chatUpdateWait == nil else { return }
            let delay = chatUpdateDelay
            chatUpdateWait = Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard let self, !Task.isCancelled else { return }
                self.chatUpdateWait = nil
                self.coalesce("chatUpdate") { await $0.refreshChatUpdates() }
            }
        }
    }

    private func handle(_ refresh: GroupRefresh) {
        guard groups.isVisible else { return }
        switch refresh {
        case .groups: coalesce("groups") { await $0.refreshGroups() }
        case .chat: handle(.teamChat)
        case .detail(let id): coalesce("detail:\(id)") { await $0.refreshDetail(id) }
        case .mentionRoster(let id): coalesce("roster:\(id)") { await $0.refreshMentionRoster(id) }
        case .rankings: coalesce("rankings") { await $0.refreshRankings() }
        case .rankSwitches:
            if let at = rankSwitchesReadAt, !groups.rankSwitchesLoadFailed,
               context.clock.now().timeIntervalSince(at) < Self.rankSwitchesMinInterval { return }
            coalesce("rankSwitches") { await $0.refreshRankSwitches() }
        }
    }

    private func coalesce(_ key: String, _ work: @escaping @MainActor (GroupsSync) async -> Void) {
        if running.contains(key) {
            again.insert(key)
            return
        }
        running.insert(key)
        Task { [weak self] in
            guard let self else { return }
            repeat {
                self.again.remove(key)
                await work(self)
            } while self.again.contains(key)
            self.running.remove(key)
        }
    }

    // MARK: - 부트

    /// 세션 스토어에 서버 문(부트 · 판 정보)을 다시 묻게 한다. 부트 답은 `onBootstrap` → `apply(_:)` 로 이 함수가 돌아오기 전에 놓인다.
    /// `joinsRunning` = 5분 박자(도는 부트 읽기에 합류). `app_config` 신호는 false — 도는 읽기 뒤에 한 바퀴 더(바뀐 뒤의 값).
    package func refreshBootstrap(joinsRunning: Bool = true) async {
        await context.session.recheckServerGate(joinsRunning ? .periodic : .appConfig)?.value
    }

    /// 부트 한 장을 화면에 놓는다(시험이 바로 부른다).
    package func apply(_ boot: AppBootstrap) {
        let wasVisible = groups.isVisible
        gates = GroupGates(bootstrap: boot)
        groups.setVisible(gates.groupsUI)
        groups.applyConsent(mode: boot.resolvedMode, ageConfirmed: boot.me?.ageConfirmed, myTerms: boot.me?.termsVersion,
                            currentTerms: boot.release?.termsVersion)
        groups.applyLimits(teamsMax: boot.limits?.teamsMax, createAbility: GroupsServerMapping.createAbility(boot.me))
        // report_target 은 두 모드 다 있다(§13-6 A) — 다만 신고 단추가 서는 화면은 그룹 화면뿐이라 문을 따라간다.
        groups.canReport = gates.groupsUI
        groups.teamChatOpen = gates.isGroupMode && gates.groupsUI && gates.teamChat
        groups.chatFormat = gates.groupChatFormat
        groups.megaphoneByGroup = gates.isGroupMode && gates.groupsUI
        groups.joinPushOpen = gates.isGroupMode && gates.groupsUI
        // 〔1.0.24 · A46〕 [가리기] — 대화방 문 ∧ `features.team_chat_hide`(group 모드에서만 참). 그룹장 · 부그룹장 판정은 화면 규칙.
        groups.chatHideOpen = groups.teamChatOpen && gates.teamChatHide
        // 〔1.0.27 · A06〕 [지우기] — 그룹 대화방 · 1:1 둘 다 `features.chat_unsend` 하나(이번 실행 부트 · group 모드 ∧ true).
        groups.chatUnsendOpen = groups.teamChatOpen && gates.chatUnsend
        context.links.messages?.unsendGateOpen = gates.chatUnsend
        // 〔답장 · CONTRACT-reply-server §0〕 그룹 대화방 · 1:1 둘 다 `features.chat_reply` 하나(이번 실행 부트 · group 모드 ∧ true).
        groups.chatReplyOpen = groups.teamChatOpen && gates.chatReply
        context.links.messages?.replyGateOpen = gates.chatReply
        // 〔1.0.25 · 반응〕 그룹 대화방 · 1:1 둘 다 `features.chat_reactions` 하나(이번 실행 부트 · group 모드 ∧ true — 공용 `GroupGates.chatReactions`).
        groups.chatReactionsOpen = groups.teamChatOpen && gates.chatReactions
        context.links.messages?.reactions.gateOpen = gates.chatReactions
        // 〔1.0.24 · 그룹 사진 바꾸기〕 바꾸기 입구 · 신고의 [그룹 사진] 문(보기에는 문이 없다 — 계약 §2-5).
        groups.teamPhotoOpen = gates.groupsUI && gates.teamPhoto
        // 〔1.0.25 · GGL §1〕 그룹 설정 '막은 게임' 칸 — group 모드 ∧ `features.team_game_blocks`(꺼짐이면 칸이 없어 서버를 부르지 않는다).
        groups.gameBlocksOpen = gates.groupsUI && gates.teamGameBlocks
        groups.globalRankOpen = gates.isGroupMode && gates.globalRank
        groups.photoOwner = context.session.userID
        // 문이 막 열렸으면 순위 공개 스위치 값도 한 번(순위 탭 '켜면 보여요' 카드 · 설정 줄의 재료).
        if gates.groupsUI, !wasVisible { coalesce("rankSwitches") { await $0.refreshRankSwitches() } }
        if gates.groupsUI {
            if !wasVisible, let list = context.session.groupList, list.mode?.isGroup == true {
                // 문이 막 열렸고 로그인 직후 읽기가 이미 group 목록을 받아 두었다 — 다시 읽지 않고 그 목록을 비춘다.
                receive(list)
            } else if !wasVisible {
                // 문이 막 열렸다 — 로그인 직후 읽기가 아직 돌면 그 자리에서 합류한다(두 번 나가지 않게 · 합류는 이 순간 동기로 정해진다).
                showWhenRead(context.session.startProfileRefresh(joinsRunning: true))
            } else {
                // 5분 박자 · 앞으로 올 때의 부트 — 목록을 새로 맞춘다(실시간이 끊겨 놓친 변화의 그물).
                coalesce("groups") { await $0.refreshGroups(joinsRunning: true) }
            }
        } else if wasVisible {
            // 켜기를 되돌렸다(switch_off) — 숨기고 고른 그룹 값은 버린다(명세 19-3).
            groups.apply(items: [], cards: [])
            summaries = []
            boards = [:]
            pendingList = nil
        }
    }

    // MARK: - 내 그룹 · 현황 · 대화방 안 읽음

    /// 내 그룹을 다시 읽어 비춘다(이 함수가 돌아오면 목록 · 현황이 놓여 있다 — 쓰기 뒤 새 초대 링크 · 만든 그룹을 바로 읽는 자리가 기댄다).
    /// 읽기는 세션 스토어의 소속 읽기다(`team_mine` → legacy 면 옛 길 — 프로필과 같은 한 번). `joinsRunning` = 도는 읽기에 합류.
    package func refreshGroups(joinsRunning: Bool = false) async {
        guard groups.isVisible else { return }
        await showWhenRead(context.session.startProfileRefresh(joinsRunning: joinsRunning))?.value
    }

    /// 소속 읽기 한 판을 내 몫으로 세고(그 답을 `onGroupsLoaded` 로 또 비추지 않게 — 세기는 부르는 순간 동기로) 끝나면 비춘다.
    @discardableResult
    private func showWhenRead(_ read: Task<GroupList?, Never>?) -> Task<Void, Never>? {
        guard let read else { return nil }
        ownProfileReads += 1
        return Task { [weak self] in
            let list = await read.value
            guard let self else { return }
            self.ownProfileReads -= 1
            if let list { await self.show(list) }
        }
    }

    /// 남이 띄운 소속 읽기의 답(`onGroupsLoaded`). 문이 닫혀 있거나 내가 시킨 읽기면(시킨 자리가 비춘다) 그냥 둔다.
    private func receive(_ list: GroupList) {
        guard groups.isVisible, ownProfileReads == 0 else { return }
        pendingList = list
        coalesce("groups-show") { sync in
            guard let list = sync.pendingList else { return }
            sync.pendingList = nil
            await sync.show(list)
        }
    }

    /// 목록 한 장 + 대화방 안 읽음 → 화면, 고른 그룹이 있으면 그 현황까지.
    private func show(_ list: GroupList) async {
        let generation = context.generation
        let unread = await call { service, session in try await service.fetchGroupChatUnread(accessToken: session.accessToken) } ?? nil
        guard generation == context.generation, groups.isVisible else { return }
        applyGroups(list, unread: unread)
        if let selected = groups.selectedID { await refreshDetail(selected) }
    }

    /// 그룹 사진 공개 주소의 머리(계약 group-photo-1206 §2-1) — 서비스가 붙은 프로젝트(데모는 데모 주소).
    private var projectURL: URL { context.service.projectURL }

    /// 목록 한 장을 화면에 놓는다(시험이 바로 부른다).
    package func applyGroups(_ list: GroupList, unread: GroupChatUnreadList?) {
        let me = context.session.userID
        let projectURL = self.projectURL
        noticeDepartures(previous: summaries, list: list)
        summaries = list.groups
        let unreadByID = Dictionary((unread?.items ?? []).map { ($0.teamId, $0.unread ?? 0) }, uniquingKeysWith: { first, _ in first })
        let mutedByID = Dictionary((unread?.items ?? []).compactMap { item in item.muted.map { (item.teamId, $0) } },
                                   uniquingKeysWith: { first, _ in first })
        let items = summaries.map {
            GroupsServerMapping.chip($0, unread: unreadByID[$0.teamId], muted: mutedByID[$0.teamId], projectURL: projectURL)
        }
        var cards = summaries.map { GroupsServerMapping.card($0, board: boards[$0.teamId], myUserID: me, projectURL: projectURL) }
        for index in cards.indices { if let count = unreadByID[cards[index].groupID] { cards[index].chatUnread = max(0, count) } }
        groups.apply(items: items, cards: cards)
        groups.applyHomes(summaries.map {
            GroupsServerMapping.home($0, board: boards[$0.teamId], requests: requests[$0.teamId], previous: groups.home($0.teamId), myUserID: me)
        })
        groups.applyOutgoing(GroupsServerMapping.outgoing(list.outgoingRequests, projectURL: projectURL))
        groups.applyChat(rows: GroupsServerMapping.chatRows(unread, summaries: summaries, projectURL: projectURL))
    }

    /// 한 그룹의 현황 · 이번 주 사람별 순위 · (관리자면) 가입 요청.
    package func refreshDetail(_ groupID: String) async {
        guard groups.isVisible, let summary = summaries.first(where: { $0.teamId == groupID }) else { return }
        // 〔1.0.23 · 덧붙임 2절 · 7〕 프로필이 '받는 중' · '불러오지 못했어요'를 가른다(받아 둔 현황은 실패해도 그대로 둔다).
        groups.boardFetchStarted(groupID)
        let board = await call { service, session in try await service.fetchGroupBoard(accessToken: session.accessToken, teamID: groupID) } ?? nil
        let ranking = await call { service, session in
            try await service.fetchPersonRanking(accessToken: session.accessToken, teamID: groupID, weekOffset: 0)
        } ?? nil
        let manages = GroupsServerMapping.role(summary.role) != .member && summary.adminManaged != true
        var pending: [GroupJoinRequestState]?
        if manages {
            let list = await call { service, session in try await service.fetchJoinRequests(accessToken: session.accessToken, teamID: groupID) } ?? nil
            pending = list.map { ($0.items ?? []).compactMap(GroupsServerMapping.request) }
        }
        applyDetail(groupID, board: board, ranking: ranking, requests: pending)
        let received = board.map { $0.status == nil || $0.status == .ok } ?? false
        groups.boardFetchFinished(groupID, failedAt: received ? nil : context.clock.now())
    }

    /// 〔1.0.25 · '@이름'〕 고르기 목록 명단 — 현황(`team_status_board`) 하나만 읽는다(순위 · 가입 요청은 읽지 않는다). 받은 것은 그룹 화면과 같은 자리에 둔다.
    package func refreshMentionRoster(_ groupID: String) async {
        guard groups.isVisible, summaries.contains(where: { $0.teamId == groupID }) else { return }
        groups.boardFetchStarted(groupID)
        let board = await call { service, session in try await service.fetchGroupBoard(accessToken: session.accessToken, teamID: groupID) } ?? nil
        applyDetail(groupID, board: board, ranking: nil, requests: nil)
        let received = board.map { $0.status == nil || $0.status == .ok } ?? false
        groups.boardFetchFinished(groupID, failedAt: received ? nil : context.clock.now())
    }

    /// 현황 한 장을 화면에 놓는다(시험이 바로 부른다). 받은 것만 바꾼다.
    package func applyDetail(_ groupID: String, board: GroupBoard?, ranking: PersonRankPage?, requests pending: [GroupJoinRequestState]?) {
        guard let summary = summaries.first(where: { $0.teamId == groupID }) else { return }
        let me = context.session.userID
        if let board, board.status == nil || board.status == .ok {
            boards[groupID] = board
            // 〔1.0.23 · 사람 프로필〕 화면이 보는 스토어에도 둔다(사진 · 상태 메시지 · 근무 칸 — 이 칸들은 다른 화면 상태에 없다).
            groups.applyBoard(groupID, board, at: context.clock.now())
            // 〔WP-22〕 고른 그룹(없으면 첫 그룹)의 현황은 지금 탭 명단으로도 넘긴다 — 메시지 근무 판 · 위젯이 정지된 그룹원을 근무 중으로 세지 않게.
            if groupID == (groups.selectedID ?? summaries.first?.teamId) {
                let boardNow = board.now?.date
                let statuses = (board.members ?? []).map { member in
                    TeamMemberStatus(groupBoardMember: member, boardNow: boardNow, isMe: member.userId == me)
                }
                context.links.now?.adoptGroupBoard(groupID: groupID, members: statuses, at: context.clock.now())
            }
        }
        if let pending { requests[groupID] = pending }
        let current = boards[groupID]
        var card = GroupsServerMapping.card(summary, board: current, myUserID: me, projectURL: projectURL)
        if let old = groups.cards[groupID] { card.chatUnread = old.chatUnread }
        if let pending { card.pendingRequests = pending.count }
        let home = GroupsServerMapping.home(summary, board: current, requests: requests[groupID], previous: groups.home(groupID), myUserID: me)
        groups.updateDetail(card: card, home: home)
        if let ranking, ranking.status == nil || ranking.status == .ok {
            let rows = GroupsServerMapping.personRows(ranking, board: current, myUserID: me, now: context.clock.now(), live: true)
            groups.applyRankings(people: [(groupID: groupID, weeksAgo: 0, rows: rows)])
        }
    }

    /// team_chat 신호 — 안 읽은 수를 다시 읽고, 보고 있는 방이면 그 방 글도.
    package func refreshChat() async {
        guard groups.isVisible else { return }
        await refreshUnread()
        if let open = context.router.visibleGroupChatID {
            await groups.loadRoom(open, markRead: true)
        }
    }

    /// 〔1.0.24 · A46〕 team_chat_update — 안 읽은 수 · 목록 미리보기(가린 글은 빠진다 — 마지막 글이 가려지면 줄 글이 바뀐다)를 다시 읽고,
    /// 보고 있는 방이면 받아 둔 글을 `team_chat_items` 로(첫 쪽이 아니라 — 위로 올려 읽은 앞 글의 가림도 바뀐다).
    package func refreshChatUpdates() async {
        guard groups.isVisible else { return }
        await refreshUnread()
        if let open = context.router.visibleGroupChatID {
            await groups.reloadLoadedItems(open)
        }
    }

    private func refreshUnread() async {
        if let unread = await call({ service, session in try await service.fetchGroupChatUnread(accessToken: session.accessToken) }) ?? nil {
            groups.applyChat(rows: GroupsServerMapping.chatRows(unread, summaries: summaries, projectURL: projectURL))
            groups.applyUnread(Dictionary((unread.items ?? []).map { ($0.teamId, $0.unread ?? 0) }, uniquingKeysWith: { first, _ in first }))
        }
    }

    // MARK: - 순위 탭

    package func refreshRankings() async {
        guard groups.isVisible else { return }
        let weeks = groups.leagueWeeksAgo
        if let league = await call({ service, session in try await service.fetchLeague(accessToken: session.accessToken, weekOffset: weeks) }) ?? nil {
            groups.applyRankings(league: [weeks: GroupsServerMapping.league(league, summaries: summaries, projectURL: projectURL)])
        }
        guard let selected = groups.selectedID else { return }
        let personWeeks = groups.personWeeksAgo
        if let page = await call({ service, session in
            try await service.fetchPersonRanking(accessToken: session.accessToken, teamID: selected, weekOffset: personWeeks)
        }) ?? nil {
            let rows = GroupsServerMapping.personRows(page, board: boards[selected], myUserID: context.session.userID,
                                                      now: context.clock.now(), live: personWeeks == 0)
            groups.applyRankings(people: [(groupID: selected, weeksAgo: personWeeks, rows: rows)])
        }
    }

    // MARK: - 순위 공개 스위치

    /// `my_account.rank` 를 읽는다. 함수(또는 rank 칸)가 없으면 '없음'(전체 · 대결 줄 숨김), 실패면 앞 값 유지 + 실패 깃발.
    package func refreshRankSwitches() async {
        let generation = context.generation
        let fetched: MyAccount?? = await call { service, session in try await service.fetchMyAccount(accessToken: session.accessToken) }
        guard generation == context.generation else { return }
        switch fetched {
        case .none:
            groups.applyRankSwitches(nil, failed: true)
        case .some(.none):
            rankSwitchesReadAt = context.clock.now()
            groups.applyRankSwitches(nil, unavailable: true)
        case .some(.some(let account)):
            rankSwitchesReadAt = context.clock.now()
            groups.applyRankSwitches(account.rank, unavailable: account.rank == nil)
        }
    }

    private func saveRankSwitch(_ board: RankBoardKind, _ scope: RankScope, _ on: Bool) async -> GroupRankSaveResult {
        let saved: SetRankVisibilityResponse?? = await call { service, session in
            try await service.setRankVisibility(accessToken: session.accessToken, board: board, scope: scope, on: on)
        }
        switch saved {
        case .none: return .failed
        case .some(.none): return .unavailable
        case .some(.some(let response)): return response.status == .ok ? .saved(response.rank) : .failed
        }
    }

    // MARK: - 나이 · 약관 확인

    private func confirmAge(_ terms: String) async -> Bool {
        let response = await call { service, session in try await service.confirmAge(accessToken: session.accessToken, termsVersion: terms) } ?? nil
        return response?.status == .ok
    }

    // MARK: - 쓰기

    package func write(_ write: GroupWrite) async -> GroupWriteResult {
        let result = await perform(write)
        switch (write, result) {
        case (.chatSend, _), (.chatSendPhoto, _), (.chatMarkRead, _), (.chatHide, _), (.chatUnsend, _), (.report, _), (.setSwitch, _):
            break
        case (.rotateCode, _):
            // 〔서버 ②〕 답의 초대를 그대로 썼다(옛 서버면 `perform` 이 이미 한 번 다시 읽었다) — 또 읽으면 늦은 옛 값이 새 코드를 덮을 틈만 생긴다.
            break
        case (.setGroupPhoto, .groupPhoto(let outcome)):
            // 바뀜 · 잠금 · 권한 거절은 `team_mine` 을 다시 읽어 역할 · 잠금 · 입구를 서버 값으로(맥 · 안드로이드와 같은 반응).
            switch outcome {
            case .changed, .locked, .forbidden: coalesce("groups") { await $0.refreshGroups() }
            default: break
            }
        case (.setGroupPhoto, _):
            break
        case (_, .ok), (_, .invite), (_, .join), (_, .create):
            // 그룹 사실이 바뀌는 쓰기 — 목록 · 현황을 서버 값으로 다시 맞춘다.
            coalesce("groups") { await $0.refreshGroups() }
        default:
            break
        }
        return result
    }

    private func perform(_ write: GroupWrite) async -> GroupWriteResult {
        switch write {
        case .setSwitch(let groupID, let which, let value):
            if which.isGroupWide {
                let patch = which == .joinNeedsApproval ? GroupPatch(joinPolicy: value ? .approval : .open) : GroupPatch(inviteByMembers: value)
                return GroupsServerMapping.plain(await callStatus { s, a in try await s.updateGroup(accessToken: a.accessToken, teamID: groupID, patch: patch)?.status })
            }
            var prefs = GroupPrefs()
            switch which {
            case .showWork: prefs.showWork = value
            case .notifyMuted: prefs.notifyMuted = value
            case .celebrate: prefs.celebrate = value
            case .chatMuted: prefs.chatMuted = value
            case .joinNeedsApproval, .inviteByMembers: break
            }
            let sent = prefs
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.setMyGroupPrefs(accessToken: a.accessToken, teamID: groupID, patch: sent)?.status })

        case .decideRequest(_, let requestID, let approve):
            let response = await call { s, a in try await s.decideJoinRequest(accessToken: a.accessToken, requestID: requestID, approve: approve) } ?? nil
            guard let response else { return .failed }
            return .decision(GroupsServerMapping.decision(response.status))

        case .cancelRequest(let requestID):
            guard let teamID = groups.outgoingRequests.first(where: { $0.id == requestID })?.groupID else { return .failed }
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.cancelJoinRequest(accessToken: a.accessToken, teamID: teamID)?.status })

        case .rotateCode(let groupID, let days, let maxUses):
            let expires = days.map { context.clock.now().addingTimeInterval(Double($0) * 86_400) }
            let response = await call { s, a in try await s.rotateInviteCode(accessToken: a.accessToken, teamID: groupID, expiresAt: expires, maxUses: maxUses) } ?? nil
            guard let response, response.status == .ok else { return .failed }
            // 〔72fecd73 · 서버 ②〕 답에 새 초대(`team_mine.invite` 와 같은 모양)가 실려 오면 그대로 쓴다 — 다시 읽기 없음.
            if let invite = GroupsServerMapping.invite(response.invite) { return .invite(invite) }
            // 옛 서버(초대 칸 없음): 링크는 서버 글자 그대로라(◇38) 새 코드의 링크를 team_mine 에서 다시 받는다.
            await refreshGroups()
            return groups.home(groupID)?.invite.map { .invite($0) } ?? .failed

        case .leave(let groupID):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.leaveGroup(accessToken: a.accessToken, teamID: groupID)?.status })
        case .disband(let groupID):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.disbandGroup(accessToken: a.accessToken, teamID: groupID)?.status })
        case .setDeputy(let groupID, let userID, let on):
            return GroupsServerMapping.plain(await callStatus { s, a in
                try await s.setMemberRole(accessToken: a.accessToken, teamID: groupID, userID: userID, role: on ? .deputy : .member)?.status
            })
        case .transferOwner(let groupID, let userID):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.transferOwnership(accessToken: a.accessToken, teamID: groupID, userID: userID)?.status })
        case .kick(let groupID, let userID):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.kickMember(accessToken: a.accessToken, teamID: groupID, userID: userID)?.status })
        case .rename(let groupID, let name):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.updateGroup(accessToken: a.accessToken, teamID: groupID, patch: GroupPatch(name: name))?.status })
        case .setGoal(let groupID, let hours):
            let mode = gates.mode
            let set = await call { s, a in try await s.setWeeklyGoal(accessToken: a.accessToken, teamID: groupID, hours: hours, mode: mode) } ?? nil
            return set == nil ? .failed : .ok
        case .setGameBlocks(let groupID, let keys):
            return GroupsServerMapping.plain(await callStatus { s, a in
                try await s.updateGroup(accessToken: a.accessToken, teamID: groupID, patch: GroupPatch(gameBlocks: keys))?.status
            })
        case .setVisibility(let groupID, let isPublic):
            return GroupsServerMapping.plain(await callStatus { s, a in
                try await s.updateGroup(accessToken: a.accessToken, teamID: groupID, patch: GroupPatch(visibility: isPublic ? .public : .private))?.status
            })

        case .join(let code):
            let mode = gates.mode
            let response = await call { s, a in try await s.joinGroupOrTeam(accessToken: a.accessToken, code: code, mode: mode) }
            if response?.status == .ok { await refreshGroups() }
            let name = response?.teamId.flatMap { id in summaries.first { $0.teamId == id }?.name }
            return .join(GroupsServerMapping.joinOutcome(response, name: name))
        case .joinPublic(let groupID):
            let response = await call { s, a in try await s.joinPublicGroup(accessToken: a.accessToken, teamID: groupID) } ?? nil
            if response?.status == .ok { await refreshGroups() }
            return .join(GroupsServerMapping.joinOutcome(response, name: groups.publicRows.first { $0.id == groupID }?.name))
        case .create(let draft, let requestID):
            let response = await call { s, a in
                try await s.createGroup(accessToken: a.accessToken, name: draft.name, weeklyGoalHours: draft.weeklyGoalHours,
                                        visibility: draft.isPublic ? .public : .private, joinPolicy: draft.needsApproval ? .approval : .open,
                                        requestID: requestID)
            } ?? nil
            var outcome = GroupsServerMapping.createOutcome(response, name: draft.name)
            if case .created(let id, let name, _) = outcome {
                await refreshGroups()
                outcome = .created(groupID: id, name: name, invite: groups.home(id)?.invite)
            }
            return .create(outcome)

        case .report(let target, let reason, let detail):
            let response = await call { s, a in
                switch target {
                case .group(let groupID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .teamName, reason: reason.rawValue, teamID: groupID, detail: detail)
                case .groupPhoto(let groupID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .teamPhoto, reason: reason.rawValue, teamID: groupID, detail: detail)
                case .chatMessage(let groupID, let messageID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .teamChat, reason: reason.rawValue, ref: String(messageID),
                                                    teamID: groupID, detail: detail)
                case .profile(let userID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .profile, reason: reason.rawValue, targetUserID: userID, detail: detail)
                case .duelMatch(let userID, let matchID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .duelMatch, reason: reason.rawValue, targetUserID: userID,
                                                    ref: matchID, detail: detail)
                case .duelRoom(let userID, let roomID):
                    return try await s.reportTarget(accessToken: a.accessToken, kind: .duelRoom, reason: reason.rawValue, targetUserID: userID,
                                                    ref: roomID, detail: detail)
                }
            } ?? nil
            return GroupsServerMapping.plain(response?.status)

        case .chatSend(let groupID, let body, let clientID, let mentions, let replyTo):
            let response = await call { s, a in
                try await s.sendGroupChat(accessToken: a.accessToken, teamID: groupID, body: body, clientMessageID: clientID, mentions: mentions,
                                          replyTo: replyTo)
            } ?? nil
            if response?.status == .tooManyMentions { return .mentionsRefused }
            // 〔답장 · 계약 §1〕 원래 글에 답할 수 없다(글은 들어가지 않았다).
            if replyTo != nil, response?.status == .replyUnavailable { return .replyUnavailable }
            guard let response, response.status == .ok, let id = response.messageId else { return .failed }
            let at = response.createdAt?.date ?? response.createdEpochMs.map { Date(timeIntervalSince1970: Double($0) / 1000) }
            return .chatSent(messageID: id, at: at, reply: response.reply)
        case .chatSendPhoto(let groupID, let photoID, let jpeg, let width, let height, let caption, let replyTo):
            return await sendPhoto(groupID: groupID, photoID: photoID, jpeg: jpeg, width: width, height: height, caption: caption, replyTo: replyTo)
        case .chatMarkRead(let groupID, let upTo):
            return GroupsServerMapping.plain(await callStatus { s, a in try await s.markGroupChatRead(accessToken: a.accessToken, teamID: groupID, upTo: upTo)?.status })
        case .chatHide(let groupID, let messageID, let hidden):
            let answer: GroupChatHideResponse?? = await call { s, a in
                try await s.hideGroupChatMessage(accessToken: a.accessToken, teamID: groupID, messageID: messageID, hidden: hidden)
            }
            return .chatHide(GroupsServerMapping.hideOutcome(answer, hiding: hidden))
        case .chatUnsend(let groupID, let messageID):
            // 〔1.0.27 · A06〕 바깥 nil = 망 · 세대 바뀜(실패) · 안쪽 nil = 함수 없음(닫힘 — 공용 `ChatUnsendRules.outcome`).
            let answer: ChatUnsendResponse?? = await call { s, a in
                try await s.unsendGroupChatMessage(accessToken: a.accessToken, teamID: groupID, messageID: messageID)
            }
            return .chatUnsend(ChatUnsendRules.outcome(answer))
        case .chatReact(let groupID, let messageID, let kind, let on):
            // 〔1.0.25 · 반응〕 바깥 nil = 망 · 세대 바뀜(실패) · 안쪽 nil = 함수 없음(닫힘 — 공용 `outcome`).
            let answer: ChatReactResponse?? = await call { s, a in
                try await s.reactGroupChatMessage(accessToken: a.accessToken, teamID: groupID, messageID: messageID, key: kind, on: on)
            }
            guard let reached = answer else { return .chatReact(.failed) }
            return .chatReact(ChatReactionRules.outcome(reached))
        case .setGroupPhoto(let groupID, let jpeg):
            return .groupPhoto(await sendGroupPhoto(groupID: groupID, jpeg: jpeg))
        }
    }

    /// 〔1.0.24 · 그룹 사진 바꾸기 — 인계 B3-5〕 begin → 올리기 → set. set 이 `invalid_photo{expired · used}` 면 begin 부터 **한 번만** 다시(새 경로).
    /// `bad_path` · `missing` · `bad_file` 은 다시 올려도 같은 바이트라 바로 실패. 올리기 409 = 우리 앞 시도가 올린 같은 경로 — set 으로 간다.
    /// begin 이 함수 없음(`.some(nil)`)이면 `.notEnabled`(입구 숨김), 망 · 세대 바뀜(바깥 nil)이면 `.failed`.
    private func sendGroupPhoto(groupID: String, jpeg: Data) async -> GroupPhotoOutcome {
        let service = context.service
        let projectURL = self.projectURL
        for attempt in 0..<2 {
            let answer: TeamPhotoBeginResponse?? = await call { s, a in try await s.beginTeamPhoto(accessToken: a.accessToken, teamID: groupID) }
            guard let reached = answer else { return .failed }
            guard let begin = reached else { return .notEnabled }
            guard begin.status == .ok, let path = begin.path, GroupPhoto.isValidPath(path) else {
                let outcome = GroupsServerMapping.photoOutcome(status: begin.status, reason: begin.reason, team: nil, projectURL: projectURL)
                // 'ok' 인데 경로가 틀린 답은 바뀐 것이 아니다.
                if case .changed = outcome { return .failed }
                return outcome
            }
            let generation = context.generation
            do {
                try await context.withMobileSessionRetry { session in
                    try await service.uploadTeamPhoto(accessToken: session.accessToken, path: path, jpeg: jpeg)
                }
            } catch PrivateStorageError.alreadyExists {
                // 우리 앞 시도가 같은 경로에 올렸다 — 그대로 적는다.
            } catch {
                return .failed
            }
            guard generation == context.generation else { return .failed }
            let set: TeamPhotoWriteResponse?? = await call { s, a in try await s.setTeamPhoto(accessToken: a.accessToken, teamID: groupID, path: path) }
            guard let setReached = set else { return .failed }
            guard let response = setReached else { return .notEnabled }
            if response.status == .invalidPhoto, response.reason == "expired" || response.reason == "used", attempt == 0 { continue }
            return GroupsServerMapping.photoOutcome(status: response.status, reason: response.reason, team: response.team, projectURL: projectURL)
        }
        return .failed
    }

    /// 대화방 사진 한 장: 올리기(409 = 우리 앞 시도가 올린 우리 파일 — 성공) → `team_chat_send_photo`(같은 id). 사유는 가르지 않는다 —
    /// 화면은 "사진을 보내지 못했어요" 한 줄(명세 쓰기 칸).
    private func sendPhoto(groupID: String, photoID: String, jpeg: Data, width: Int, height: Int, caption: String?,
                           replyTo: Int64? = nil) async -> GroupWriteResult {
        guard let me = context.session.userID else { return .failed }
        let generation = context.generation
        let service = context.service
        var uploadRefused = false
        do {
            _ = try await context.withMobileSessionRetry { session in
                try await service.uploadGroupChatPhoto(accessToken: session.accessToken, teamID: groupID, userID: me, jpeg: jpeg, id: photoID)
            }
        } catch PrivateStorageError.alreadyExists {
            // 우리 앞 시도가 올렸다 — 그대로 글을 보낸다.
        } catch PrivateStorageError.forbidden {
            // 올리기 거절(정책 403) — 같은 경로로 RPC 를 한 번 불러 사유를 본다(정지 · 그룹원 아님 · 한 시간 한도 — 맥과 같은 길).
            uploadRefused = true
        } catch {
            return .failed
        }
        guard generation == context.generation else { return .failed }
        let path = GroupChatPhotoPath.uploadPath(teamID: groupID, userID: me, id: photoID)
        let response = await call { s, a in
            try await s.sendGroupChatPhoto(accessToken: a.accessToken, teamID: groupID, photoPath: path, width: width, height: height,
                                           body: caption, clientMessageID: photoID, replyTo: replyTo)
        } ?? nil
        guard let response else { return .failed }
        if let refused = Self.photoRefusal(response, uploadRefused: uploadRefused) { return refused }
        // 〔답장 · 계약 §1〕 원래 글에 답할 수 없다(사진 글은 들어가지 않았다).
        if replyTo != nil, response.status == .replyUnavailable { return .replyUnavailable }
        // 같은 id 의 앞 시도가 이미 들어갔으면 서버는 duplicate 로 그 글을 돌려준다(공용 층 ②) — 들어간 것으로 친다.
        guard response.status == .ok || response.status?.rawValue == "duplicate", let id = response.messageId else { return .failed }
        let at = response.createdAt?.date ?? response.createdEpochMs.map { Date(timeIntervalSince1970: Double($0) / 1000) }
        return .chatSent(messageID: id, at: at, reply: response.reply)
    }

    /// 사진 거절 → 화면 한 줄(G10 · server-drafts/notes/g10-notes.md '앱이 쓰는 법' · 맥 `handleGroupChatPhotoRefusal` 과 같은 갈래).
    ///  · 한 시간 한도 → "N분 뒤에 다시"(공용 `GroupChatPhotoText` — 세 기기 같은 글자) · 이름 그대로.
    ///  · 파일 없음: 올리기가 거절된 뒤면 '잠시 뒤에', 올렸는데 없으면 같은 이름으로 다시.
    ///  · 경로 · 크기 · 이미 붙은 사진 · 모르는 사유 → 같은 사진을 새 이름으로.
    ///  · 사유 칸이 없는 옛 서버: 올리기가 거절됐으면 '잠시 뒤에', 아니면 새 이름으로.
    /// 사진 거절이 아니면 nil(정지 · 그룹원 아님 · 켜기 전 등은 지금 글 갈래 그대로).
    nonisolated static func photoRefusal(_ response: GroupChatSendResponse, uploadRefused: Bool) -> GroupWriteResult? {
        guard response.status == .invalidPhoto || (response.status == .invalid && uploadRefused) else { return nil }
        guard let refusal = response.photoRefusal else {
            return uploadRefused ? .photoRefused(notice: GroupsText.photoUploadRefused, renewID: false)
                                 : .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: true)
        }
        switch refusal {
        case .rateLimited(let seconds):
            return .photoRefused(notice: GroupChatPhotoText.rateLimited(retryAfterSeconds: seconds), renewID: false)
        case .missing where uploadRefused:
            return .photoRefused(notice: GroupsText.photoUploadRefused, renewID: false)
        case .missing:
            return .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: false)
        case .badPath, .badSize, .used, .other:
            return .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: true)
        }
    }

    // MARK: - 읽기

    package func read(_ read: GroupRead) async -> GroupReadResult {
        switch read {
        case .publicList(let query, let cursor):
            let page = await call { s, a in
                try await s.fetchPublicGroups(accessToken: a.accessToken, query: query.isEmpty ? nil : query, limit: 30,
                                              after: GroupsServerMapping.cursor(cursor))
            } ?? nil
            guard let page, page.status == nil || page.status == .ok else { return .failed }
            let projectURL = self.projectURL
            return .publicPage(GroupPublicPage(rows: (page.items ?? []).map { GroupsServerMapping.publicRow($0, projectURL: projectURL) },
                                               next: GroupsServerMapping.cursorText(page.next)))
        case .preview(let code):
            let response = await call { s, a in try await s.previewGroup(code: code, accessToken: a.accessToken) } ?? nil
            let outcome = GroupsServerMapping.preview(response, code: code, summaries: summaries, projectURL: projectURL)
            // 이미 든 그룹인데 내 목록에 아직 없으면(다른 기기에서 막 들었음) 한 번 다시 읽는다 — [열기] 가 빈 화면을 열지 않게.
            if case .alreadyMember(let id) = outcome, !id.isEmpty, !summaries.contains(where: { $0.teamId.lowercased() == id }) {
                await refreshGroups(joinsRunning: true)
            }
            return .preview(outcome)
        case .chatPage(let groupID, let before):
            // 한 쪽 50(서버 상한 100) — 1:1 지난 쪽과 같은 수(`ChatAutoLoadRules.pageSize` · 안드로이드도 같은 수).
            let limit = ChatAutoLoadRules.pageSize
            let page = await call { s, a in try await s.fetchGroupChatPage(accessToken: a.accessToken, teamID: groupID, before: before, limit: limit) } ?? nil
            guard let page, page.status == nil || page.status == .ok else { return .failed }
            let me = context.session.userID
            let items = (page.items ?? []).map { GroupsServerMapping.message($0, myUserID: me, groupID: groupID) }
            return .chatPage(items, hasMore: page.next != nil || items.count >= limit)
        case .chatItems(let groupID, let ids):
            let asked = GroupsStore.itemIDs(ids)
            guard !asked.isEmpty else { return .chatItems([], requested: []) }
            let response = await call { s, a in try await s.fetchGroupChatItems(accessToken: a.accessToken, teamID: groupID, ids: asked) } ?? nil
            guard let response, response.status == nil || response.status == .ok else { return .failed }
            let me = context.session.userID
            let items = (response.items ?? []).map { GroupsServerMapping.message($0, myUserID: me, groupID: groupID) }
            return .chatItems(items, requested: asked)
        case .reactionPeople(let groupID, let messageID):
            let answer: GroupChatReactionPeopleResponse?? = await call { s, a in
                try await s.fetchGroupChatReactionPeople(accessToken: a.accessToken, teamID: groupID, messageID: messageID)
            }
            guard let response = answer ?? nil, response.status == nil || response.status == .ok else { return .failed }
            return .reactionPeople(response.items?.items ?? [])
        }
    }

    // MARK: - 안쪽

    /// 답의 status 만 필요한 쓰기.
    private func callStatus(_ operation: @escaping (SupabaseWorkService, SupabaseSession) async throws -> RPCStatus?) async -> RPCStatus? {
        await call(operation) ?? nil
    }

    /// 401 → 갱신 → 재시도(`withMobileSessionRetry`). 실패 · 로그아웃 뒤 도착한 답은 nil.
    private func call<T>(_ operation: @escaping (SupabaseWorkService, SupabaseSession) async throws -> T) async -> T? {
        let generation = context.generation
        let service = context.service
        guard let value = try? await context.withMobileSessionRetry({ session in try await operation(service, session) }) else { return nil }
        guard generation == context.generation else { return nil }
        return value
    }
}
