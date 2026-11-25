import CheckMobileShared
import Foundation
import Observation

/// 그룹 라우트가 지금 탭에 남긴 '열 화면'(1.0.20 — 푸시 · 링크). 그룹 화면 · 내 그룹 시트가 꺼내 쓴다(꺼내면 비운다).
package enum GroupRoutePanel: Equatable, Sendable {
    /// 내 그룹 시트(가입 거절 푸시 · `teams`).
    case myGroups
    /// 그 그룹 화면 › 초대 시트의 요청 목록(가입 요청 푸시 · `team/<그룹>/requests`).
    case requests(groupID: String)
}

/// 지금 탭·순위 탭·위젯이 함께 쓰는 '내 그룹'과 '고른 그룹'(1.0.20 B안 보완 (5)). 짝 게이트 2(`groups_ui`)의 정본도 여기 하나다 —
/// 칩 줄 · 그룹/혼자 카드 · 메시지 그룹 절 · 📢 그룹 고르기 · 순위 칩 · 나 탭 '내 그룹' · 초대 링크 · '전체 순위' 스위치가 모두
/// `isVisible` 하나를 읽는다. 켜는 날까지는 false(= 지금 앱과 같은 모습).
///
/// 데이터: 11-28 CheckCore 넘김(`loadMyGroups`·`loadGroupBoard`·`GroupGates`) 뒤에 `apply(…)` 로 채운다. 그 전에는 데모만 채운다.
@MainActor
@Observable
package final class GroupsStore {
    /// 고른 그룹 id 를 두는 키. 위젯이 같은 그룹을 그리도록 App Group 기본값에 둔다(쓰는 곳은 앱 하나).
    package static let selectedKey = "groups.selectedTeamID.v1"

    /// `GroupGates.groupsUI`(로그인 뒤 `app_bootstrap`, 그 전 `client_release.features`). false 면 그룹 입구 여덟을 모두 숨긴다.
    package private(set) var isVisible = false
    /// 처음 든 순서(서버 순서 그대로 — 옮기기 없음, 보완 (5)).
    package private(set) var items: [GroupChipItem] = []
    package private(set) var cards: [String: GroupCardState] = [:]
    package private(set) var selectedID: String?
    /// 메시지 탭 맨 위 '그룹 대화방' 묶음(마지막 글 시각 순).
    package private(set) var chatRows: [GroupChatRowState] = []
    /// 열린(또는 데모로 채운) 방의 글. 넘김 뒤 `team_chat_page` 가 채운다.
    package private(set) var roomMessages: [String: [GroupChatMessageState]] = [:]
    @ObservationIgnored private var localMessageSerial: Int64 = -1
    /// 그룹 라우트가 남긴 열 화면(`openRoute`). 그룹 화면 · 내 그룹 시트가 `consumeRoutePanel()` 로 꺼낸다.
    package private(set) var routePanel: GroupRoutePanel?
    /// 라우트가 고르라고 했는데 아직 목록에 없는 그룹(방금 승인된 그룹 — 다음 `apply` 가 고른다).
    @ObservationIgnored private var pendingSelectID: String?

    // 순위 탭(B안 ⑦ · 명세 12). 넘김 뒤 team_league · team_person_ranking · token_usage_board/minigame_*(p_scope) 가 채운다.
    /// 순위 탭에서 [전체]를 골랐는가. 순위 탭에서만 기억한다(지금 탭·위젯은 고른 그룹 그대로).
    package static let rankingsAllKey = "groups.rankingsAll.v1"
    /// 몇 주 전까지 넘겨 볼 수 있나(이번 주 + 지난 6주 — 계약 l.219).
    package static let maxWeeksBack = 6
    package private(set) var rankingsShowsAll = false
    /// 그룹 리그 — 몇 주 전(0 = 이번 주) → 줄. 리그에 안 나가는 내 그룹(자물쇠 줄)도 함께 든다.
    package private(set) var leagueByWeek: [Int: [GroupLeagueRowState]] = [:]
    package private(set) var leagueWeeksAgo = 0
    /// 그룹 × 근무 — "그룹 id#몇 주 전" → 사람별 줄.
    package private(set) var personRanking: [String: [GroupPersonRankRowState]] = [:]
    package private(set) var personWeeksAgo = 0
    /// '전체 순위 공개'를 켠 판(need_opt_in 이 아닌 판). 켜기는 넘김 뒤 set_rank_visibility(판, global, true).
    package private(set) var globalOptIn: Set<GroupGlobalBoard> = []

    // 나이 · 약관 한 번 확인(SF-09 · `GroupConsent.swift`). nil = 띄울 것 없음.
    package internal(set) var consent: GroupConsentState?
    /// 확인 화면이 지금 서 있다(한번 서면 판이 시작돼도 내리지 않는다 — `GroupConsentRules.shouldPresent`).
    package var consentOnScreen = false
    /// `confirm_age(p_terms_version)` → 성공 여부. 11-28 CheckCore 그룹 서비스를 합칠 때 앱 모델이 잇는다(그 전엔 데모만).
    @ObservationIgnored package var consentConfirmCall: ((String) async -> Bool)?

    @ObservationIgnored private let defaults: UserDefaults?

    package init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        rankingsShowsAll = defaults?.bool(forKey: Self.rankingsAllKey) ?? false
    }

    /// 고른 그룹의 카드. 그룹이 0개면 nil(→ '혼자서도 돼요' 카드).
    package var selectedCard: GroupCardState? {
        guard let id = selectedID else { return nil }
        return cards[id]
    }

    package var hasGroups: Bool { !items.isEmpty }

    /// 메시지 탭·앱 아이콘 배지에 더할 대화방 안 읽음(알림 끈 방 제외). 숨김이면 0.
    package var chatBadge: Int { isVisible ? GroupsRules.chatBadge(items) : 0 }

    /// 메시지 탭 부제에 더할 대화방 안 읽음(알림 끈 방 포함). 숨김이면 0.
    package var chatUnreadAll: Int { isVisible ? GroupsRules.chatUnreadAll(items) : 0 }

    /// 메시지 탭에 '그룹 대화방' 묶음이 서는가(문이 열렸고 방이 하나라도 있다). 묶음·'1:1 대화' 머리·맨 위 [모두 읽음]이 같이 본다.
    package var showsChatSection: Bool { isVisible && !chatRows.isEmpty }

    /// [모두 읽음]의 대화방 몫 — 모든 방의 안 읽은 수를 0 으로. 서버(`team_chat_mark_read` 방마다 마지막 글 id)는 넘김 뒤 잇는다.
    package func markAllChatsReadLocal() {
        for index in chatRows.indices { chatRows[index].unread = 0 }
        for index in items.indices { items[index].chatUnread = 0 }
        for key in Array(cards.keys) { cards[key]?.chatUnread = 0 }
    }

    package func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
    }

    /// 서버(또는 데모)에서 받은 목록을 넣는다. 고른 그룹은 저장한 값이 목록에 있으면 지키고, 없으면 처음 든 그룹으로.
    package func apply(items: [GroupChipItem], cards: [GroupCardState]) {
        self.items = items
        self.cards = Dictionary(cards.map { ($0.groupID, $0) }, uniquingKeysWith: { _, new in new })
        // 승인 푸시로 연 그룹이 이제 목록에 들어왔으면 그 그룹을 고른다(한 번만).
        let wanted = pendingSelectID.flatMap { id in items.contains(where: { $0.id == id }) ? id : nil }
        if wanted != nil { pendingSelectID = nil }
        let resolved = GroupsRules.resolvedSelection(saved: wanted ?? selectedID ?? defaults?.string(forKey: Self.selectedKey), items: items)
        setSelected(resolved)
    }

    /// 지금 탭이 꺼낸 그룹 라우트(`.myGroups` · `.group` · `.groupRequests`)를 고른 그룹 · 열 화면으로 옮긴다. 다른 라우트면 false.
    /// 문이 닫혀 있으면 여기 오지 않는다 — 라우터가 이미 `.now` 로 접었다(`MobileRouteRules.resolve`).
    @discardableResult
    package func openRoute(_ route: AingRoute) -> Bool {
        switch route {
        case .myGroups:
            routePanel = .myGroups
        case .group(let id):
            selectOrRemember(id)
            routePanel = nil
        case .groupRequests(let id):
            selectOrRemember(id)
            routePanel = .requests(groupID: id)
        default:
            return false
        }
        return true
    }

    /// 열 화면을 꺼낸다(꺼내면 비운다 — 같은 푸시로 두 번 열지 않는다).
    package func consumeRoutePanel() -> GroupRoutePanel? {
        defer { routePanel = nil }
        return routePanel
    }

    private func selectOrRemember(_ id: String) {
        if items.contains(where: { $0.id == id }) {
            setSelected(id)
            pendingSelectID = nil
        } else {
            pendingSelectID = id
        }
    }

    /// 대화방 목록·글을 넣는다(넘김 뒤 `team_chat_unread`·`team_chat_page`, 그 전엔 데모).
    package func applyChat(rows: [GroupChatRowState], messages: [String: [GroupChatMessageState]] = [:]) {
        chatRows = GroupsRules.sortedChatRows(rows)
        for (room, list) in messages { roomMessages[room] = list.sorted { $0.sentAt < $1.sentAt } }
        syncMutedFromRows()
    }

    package func chatRow(_ groupID: String) -> GroupChatRowState? { chatRows.first { $0.id == groupID } }

    /// 대화방 머리의 종 — '이 방 알림 끄기'를 뒤집고 새 값을 돌려준다. 서버(`team_set_my_prefs` chat_muted)는 넘김 뒤 잇는다.
    @discardableResult
    package func toggleRoomMute(_ groupID: String) -> Bool? {
        guard let index = chatRows.firstIndex(where: { $0.id == groupID }) else { return nil }
        chatRows[index].muted.toggle()
        syncMutedFromRows()
        return chatRows[index].muted
    }

    /// 쓰기 칸의 [보내기]. 앞뒤 공백을 걷고 비었거나 200자를 넘으면 보내지 않는다(false). 보낸 글은 '보내는 중'으로 먼저 선다.
    @discardableResult
    package func sendLocal(_ groupID: String, text raw: String, now: Date) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= GroupsText.messageLimit, chatRow(groupID) != nil else { return false }
        let message = GroupChatMessageState(id: localMessageSerial, isMine: true, senderName: nil, kind: .text(text), sentAt: now, isPending: true)
        localMessageSerial -= 1
        roomMessages[groupID, default: []].append(message)
        return true
    }

    private func syncMutedFromRows() {
        let muted = Dictionary(chatRows.map { ($0.id, $0.muted) }, uniquingKeysWith: { _, new in new })
        for index in items.indices {
            if let value = muted[items[index].id] { items[index].chatMuted = value }
        }
    }

    /// 칩·펼침 메뉴에서 고름. 목록에 없는 id 는 무시한다.
    package func select(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        setSelected(id)
    }

    /// 로그아웃 사슬(`MobileAppModel.sessionDidSignOut`). 다음 사람에게 앞 사람의 그룹·고른 그룹이 남지 않게 저장한 값도 지운다.
    package func reset() {
        items = []
        cards = [:]
        selectedID = nil
        chatRows = []
        roomMessages = [:]
        isVisible = false
        rankingsShowsAll = false
        leagueByWeek = [:]
        leagueWeeksAgo = 0
        personRanking = [:]
        personWeeksAgo = 0
        globalOptIn = []
        consent = nil
        consentOnScreen = false
        routePanel = nil
        pendingSelectID = nil
        defaults?.removeObject(forKey: Self.selectedKey)
        defaults?.removeObject(forKey: Self.rankingsAllKey)
    }

    // MARK: 순위 탭

    /// 순위 탭 칩이 가리키는 것. 그룹이 0개면 늘 [전체](칩도 [전체] 하나). 처음 값은 고른 그룹(명세 12-1 ◇ · 보완 5 '함께 움직임').
    package var rankingScope: GroupRankingScope {
        guard !rankingsShowsAll, let id = selectedID else { return .all }
        return .group(id)
    }

    package func selectRankingAll() {
        rankingsShowsAll = true
        defaults?.set(true, forKey: Self.rankingsAllKey)
    }

    /// 순위 탭에서 그룹 칩을 고르면 지금 탭·위젯의 고른 그룹도 같이 바뀐다(보완 5). 목록에 없는 id 는 무시.
    package func selectRankingGroup(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        rankingsShowsAll = false
        defaults?.set(false, forKey: Self.rankingsAllKey)
        setSelected(id)
    }

    /// 서버(또는 데모)에서 받은 순위. `league` 는 몇 주 전 → 줄, `people` 은 (그룹 id, 몇 주 전) → 줄.
    package func applyRankings(league: [Int: [GroupLeagueRowState]] = [:],
                               people: [(groupID: String, weeksAgo: Int, rows: [GroupPersonRankRowState])] = [],
                               globalOptIn: Set<GroupGlobalBoard>? = nil) {
        for (weeks, rows) in league { leagueByWeek[weeks] = rows }
        for entry in people { personRanking[Self.personKey(entry.groupID, entry.weeksAgo)] = entry.rows }
        if let globalOptIn { self.globalOptIn = globalOptIn }
    }

    /// 리그에 나가는 줄(1인당 평균 큰 순 · 같으면 이름순).
    package var leagueEntries: [GroupLeagueRowState] {
        GroupsRules.sortedLeague((leagueByWeek[leagueWeeksAgo] ?? []).filter { $0.lock == nil })
    }

    /// 리그에 안 나가는 **내** 그룹(목록 아래 흐린 줄). 남의 비공개 그룹은 서버가 주지 않지만 와도 그리지 않는다.
    package var leagueLockedMine: [GroupLeagueRowState] {
        (leagueByWeek[leagueWeeksAgo] ?? []).filter { $0.lock != nil && $0.isMine }
    }

    package func personRows(_ groupID: String) -> [GroupPersonRankRowState] {
        GroupsRules.sortedPeople(personRanking[Self.personKey(groupID, personWeeksAgo)] ?? [])
    }

    /// ‹ › — delta -1 = 한 주 앞으로(과거), +1 = 뒤로(이번 주 쪽). 이번 주 ~ 6주 전 밖으로는 안 간다.
    package func stepLeagueWeek(by delta: Int) { leagueWeeksAgo = Self.stepped(leagueWeeksAgo, by: delta) }
    package func stepPersonWeek(by delta: Int) { personWeeksAgo = Self.stepped(personWeeksAgo, by: delta) }

    package func needsGlobalOptIn(_ board: GroupGlobalBoard) -> Bool { !globalOptIn.contains(board) }

    /// need_opt_in 카드의 [켜기] — 확인 없이 켠다(명세 12-2 ◇). 서버(set_rank_visibility)는 넘김 뒤 잇는다.
    package func optInGlobal(_ board: GroupGlobalBoard) { globalOptIn.insert(board) }

    private static func personKey(_ groupID: String, _ weeksAgo: Int) -> String { "\(groupID)#\(weeksAgo)" }

    private static func stepped(_ weeksAgo: Int, by delta: Int) -> Int {
        min(maxWeeksBack, max(0, weeksAgo - delta))
    }

    private func setSelected(_ id: String?) {
        selectedID = id
        if let id { defaults?.set(id, forKey: Self.selectedKey) } else { defaults?.removeObject(forKey: Self.selectedKey) }
    }
}
