import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 한 판(리그·토큰·미니게임)의 불러오기 상태. 맥의 `…Loaded / …Loading / …Failed` 세 깃발과 같은 뜻이다 —
/// "로드 전"·"진행 중"·"실패"를 가르지 않으면 빈 목록 자리에 엉뚱한 문구가 뜬다(맥 TokenBoardEmptyMessage 주석의 회귀).
package struct RankingsLoadState: Equatable, Sendable {
    /// 한 번이라도 성공했다(빈 목록이어도).
    package var hasLoaded = false
    package var isLoading = false
    /// 마지막 조회가 실패로 끝났다.
    package var hasFailed = false
    /// 마지막 성공 시각(스토어 시계). 신선도 판정에 쓴다.
    package var loadedAt: Date?

    package init() {}
}

/// 순위 탭 스토어(SPEC-ios §3.4) — 팀 리그(`team_weekly_leaderboard`) · AI 토큰(`token_usage_board`, 달 넘기기) ·
/// 미니게임(`minigame_board` + `minigame_yesterday_winner`, [역대] 는 `minigame_alltime_board`). 전부 **읽기**다.
///
/// 수명(기반 자리 API)
/// - `init(context:)` 네트워크 없음 · `appDidBecomeActive()` 탭이 보이면 낡은 판을 다시 읽는다 · `appDidEnterBackground()` ·
///   `reset()` 계정에 묶인 값 전부 비움 · `badgeCount` 0.
/// - 탭 화면이 `tabDidAppear()`/`tabDidDisappear()` 를 부른다. **보이지 않는 탭은 서버를 두드리지 않는다**(맥 Q7 — 닫힌 팝오버가
///   30초마다 리그 RPC 를 두드리던 계측과 같은 이유). 주기 폴링은 없다 — 탭 표시·앱 active·세그먼트 전환·당겨서 새로고침이 전부다.
///
/// 늦은 응답 가드(맥 performLoad… 관용): 세대(로그아웃) · 요청 순번(같은 판을 연달아 부르면 마지막 것만) · 보고 있는 달/게임 종류.
@MainActor
@Observable
package final class RankingsStore {
    @ObservationIgnored package let context: MobileContext

    /// 지금 보이는 세그먼트.
    package private(set) var board: AingRoute.RankingsBoard = .league
    package private(set) var isTabVisible = false

    // MARK: 팀 리그
    /// 서버가 준 전체 목록(1인당 평균 내림차순). 표시 목록은 `leagueDisplay`(0시간 팀 숨김 · 내 팀은 유지).
    package private(set) var league: [TeamLeaderboardEntry] = []
    package private(set) var leagueState = RankingsLoadState()

    // ── 지난 6주 보기(v0.3.37 · 맥 WorkTimerStore 의 거울) ──
    /// 보고 있는 주(KST 월요일 'YYYY-MM-DD'). **오프셋이 아니라 절대 키다** — 오프셋은 '지금'에 매달려 있어
    /// 화면을 열어 둔 채 월요일 0시를 넘기면 같은 `1` 이 다른 주를 가리킨다(토큰 판이 'YYYY-MM' 을 드는 것과 같은 이유).
    package private(set) var leagueWeekKey: String
    /// 서버가 `p_week_offset` 을 아는가. false 면 주 이동 알약을 접는다. **조회마다 다시 판정한다**(기억하지 않는다 —
    /// 앱은 며칠씩 살아 있고 db push 는 그 사이 끝난다).
    package private(set) var leagueWeekOffsetSupported = true
    /// **그 주를 고른 시점의 '이번 주'.** 사용자가 고른 과거 주와 '이번 주 자체가 옮겨 간 것'을 가르는 유일한 값이다.
    /// 토큰 판의 `tokenMonthFollowsCurrent`(Bool)로는 안 된다 — 주는 창이 6주로 미끄러져 롤오버 때 **무조건** 스냅해야 한다
    /// (안 그러면 6주 밖으로 밀려 엉뚱한 주를 보여 준다).
    @ObservationIgnored private var leagueWeekAnchor: String

    // MARK: AI 토큰
    /// 보고 있는 달(KST 'YYYY-MM'). 기본은 이번 달.
    package private(set) var tokenMonth: String
    package private(set) var tokenBoard: [TokenBoardEntry] = []
    package private(set) var tokenState = RankingsLoadState()
    /// 내 토큰 사용량 공개 여부(내 행 "비공개" 칩). nil = 모른다(칩을 그리지 않는다).
    package private(set) var myTokenUsagePublic: Bool?

    // MARK: 미니게임
    package private(set) var miniGameKind: MiniGameKind = .timingBar
    package private(set) var miniGameBoard: [MiniGameBoardEntry] = []
    package private(set) var miniGameWinner: MiniGameWinner?
    package private(set) var miniGameState = RankingsLoadState()

    // MARK: 미니게임 [오늘 | 역대]
    /// 미니게임 판이 보여 주는 표. 앱이 떠 있는 동안만 기억한다 — 계정이 아니라 이 실행의 보기 선택이라 `reset()` 이 되돌리지 않는다.
    /// [게임] 탭의 `GamesMiniGameHub.boardScope` 와는 **별개의 값**이다(화면도 store 도 따로다).
    package private(set) var miniGameScope: MiniGameBoardScope = .today
    /// 보고 있는 게임의 역대 표(사람마다 한 줄). 받는 때는 `miniGameScope == .allTime` 일 때뿐이다 — 고를 때 · 그 채로 게임을 바꿀 때 ·
    /// 당겨서 새로고침 · 탭 재진입(낡았을 때). [오늘] 을 보는 사람에게는 호출이 나가지 않는다.
    package private(set) var miniGameAllTime: [MiniGameAllTimeEntry] = []
    package private(set) var miniGameAllTimeState = RankingsLoadState()
    /// 서버에 함수가 아직 없다. **실패가 아니다** — 문구는 "준비 중"이고 [다시 시도] 가 없다(사용자가 고칠 수 없는 일이다).
    package private(set) var miniGameAllTimeUnavailable = false

    /// 이만큼 지난 판은 탭 표시·active 때 다시 읽는다.
    package nonisolated static let staleSeconds: TimeInterval = 30

    @ObservationIgnored private var leagueSerial = 0
    @ObservationIgnored private var tokenSerial = 0
    @ObservationIgnored private var miniGameSerial = 0
    @ObservationIgnored private var miniGameAllTimeSerial = 0
    /// 〔1.0.24 · F03〕 마지막으로 떠난 받기의 범위 — 칩이 바뀌어 범위가 달라지면 신선도와 무관하게 다시 받고, 옛 범위 줄은 지운다.
    @ObservationIgnored private var tokenArgs: GroupRankArguments?
    @ObservationIgnored private var miniGameArgs: GroupRankArguments?
    @ObservationIgnored private var miniGameAllTimeArgs: GroupRankArguments?
    /// 사용자가 달을 옮기지 않았으면 true — 앱을 켜 둔 채 달이 바뀌면 새 달로 따라간다(맥 WorkTimerStore.swift:2003 의 결함).
    @ObservationIgnored private var tokenMonthFollowsCurrent = true
    /// 나 탭이 공개 설정 저장 성공을 알린 횟수 — 토큰 판 조회가 떠날 때 찍고, 도착했을 때 달라졌으면 그 응답의 공개 여부는 저장 전 값이다.
    @ObservationIgnored private var privacyNoteSerial = 0
    @ObservationIgnored private var inflight: [Task<Void, Never>] = []

    package init(context: MobileContext) {
        self.context = context
        // 주입 시계만 쓴다 — 테스트가 일요일 23:59 에서 시작한다(Date() 를 섞으면 그 창이 사라진다).
        let now = context.clock.now()
        self.tokenMonth = TokenUsageMonthKey.current(now)
        let currentWeek = TeamLeagueWeekNavigator.currentKey(now)
        self.leagueWeekKey = currentWeek
        self.leagueWeekAnchor = currentWeek
    }

    // MARK: - 자리 API

    package func appDidBecomeActive() {
        guard isTabVisible else { return }
        refreshIfStale()
    }

    package func appDidEnterBackground() {}

    package func reset() {
        for task in inflight { task.cancel() }
        inflight.removeAll()
        leagueSerial &+= 1
        tokenSerial &+= 1
        miniGameSerial &+= 1
        miniGameAllTimeSerial &+= 1
        tokenArgs = nil
        miniGameArgs = nil
        miniGameAllTimeArgs = nil
        league = []
        leagueState = RankingsLoadState()
        leagueWeekKey = TeamLeagueWeekNavigator.currentKey(context.clock.now())
        leagueWeekAnchor = leagueWeekKey
        // 접힌 채 물려주면 db push 가 끝난 뒤에도 다음 계정이 화살표를 못 본다(맥과 같은 이유).
        leagueWeekOffsetSupported = true
        tokenMonth = TokenUsageMonthKey.current(context.clock.now())
        tokenMonthFollowsCurrent = true
        tokenBoard = []
        tokenState = RankingsLoadState()
        myTokenUsagePublic = nil
        miniGameBoard = []
        miniGameWinner = nil
        miniGameState = RankingsLoadState()
        clearMiniGameAllTime()
        board = .league
        miniGameKind = .timingBar
    }

    package var badgeCount: Int { 0 }

    /// 큰 제목 아래 한 줄. 미니게임은 판만으로 못 정한다 — 보고 있는 표(`miniGameScope`)를 함께 본다.
    package var boardSubtitle: String { RankingsText.boardSubtitle(board, miniGameScope: miniGameScope) }

    // MARK: - 화면 사건

    package func tabDidAppear() {
        isTabVisible = true
        // 여는 길은 전부 이번 주로 떨어뜨린다(탭 진입 · 보드 전환 · 재진입) — 리그를 '여는' 동작에 과거 주가 따라오면
        // 6주 전 표가 이번 주인 척 앉아 있는다. 아이폰의 백그라운드 복귀(appDidBecomeActive)는 전화·알림 확인 같은
        // **비자발적** 사건이라 문이 아니다(맥 팝오버 재오픈에 대응하는 폰 동작은 이 탭 재진입이다).
        syncLeagueWeekToCurrent()
        refreshIfStale()
    }

    package func tabDidDisappear() {
        isTabVisible = false
    }

    /// 딥링크(`aingcheck://rankings/<board>`).
    package func open(_ route: AingRoute) {
        guard case .rankings(let target) = route else { return }
        select(board: target)
    }

    package func select(board target: AingRoute.RankingsBoard) {
        guard board != target else {
            // 이미 리그인 채로 다시 고르는 딥링크(`aingcheck://rankings/league`)도 명시적 "리그를 열어라"다.
            if target == .league { syncLeagueWeekToCurrent() }
            refreshIfStale()
            return
        }
        board = target
        if target == .league { syncLeagueWeekToCurrent() }
        refreshIfStale()
    }

    /// 〔1.0.24 · F03〕 지금 순위 요청에 실을 범위(순위 탭 칩). 그룹 화면이 없으면 범위 없음.
    private var rankArgs: GroupRankArguments { context.links.groups?.rankArguments ?? .none }

    /// 〔1.0.24 · F03〕 보고 있는 판(토큰 · 미니게임)의 마지막 받기가 지금 칩과 다른 범위였다.
    package var rankScopeMoved: Bool {
        let last: GroupRankArguments?
        switch board {
        case .league: return false
        case .tokens: last = tokenArgs
        case .minigame: last = miniGameScope == .allTime ? miniGameAllTimeArgs : miniGameArgs
        }
        guard let last else { return false }
        return last != rankArgs
    }

    /// 당겨서 새로고침 · [다시 시도] — 지금 세그먼트를 신선도와 무관하게 다시 읽는다.
    package func refresh() async {
        switch board {
        case .league: await loadLeague()
        case .tokens: await loadTokens()
        case .minigame:
            if miniGameScope == .allTime {
                await loadMiniGameAllTime()
            } else {
                await loadMiniGame()
            }
        }
    }

    /// 지금 세그먼트가 한 번도 안 읽혔거나 낡았으면 다시 읽는다(Task 발사 — 화면 사건에서 부른다).
    package func refreshIfStale() {
        guard context.session.isSignedIn else { return }
        rollTokenMonthIfNeeded()
        // ① 롤오버가 먼저다 — 뒤집으면 아래 가드가 갱신을 영영 막아, 그 순간의 이번 주 숫자가 과거 주 문구를 달고 굳는다.
        rollLeagueWeekIfNeeded()
        let state: RankingsLoadState
        switch board {
        case .league:
            // ② 과거 주는 종료된 기록만 세므로 다시 물어도 같은 표다 — 주기 갱신은 이번 주에만.
            //    단 **아직 못 읽은 주는 예외**: 못 받은 것을 '안 변한다'로 접으면 MU5 계약에 리그 구멍이 난다.
            //    hasFailed 만으로는 모자란다 — 취소(-999)는 폰 모양을 지키려고 실패로 올리지 않아
            //    hasLoaded=false · hasFailed=false 인 **죽은 카드**가 되는데, 그 조합이 여기서 영영 막혔다
            //    (◂ 를 누르자마자 앱을 전환하면 iOS 가 요청을 -999 로 끊는 흔한 경로다).
            //    성공적으로 읽은 과거 주는 hasLoaded 라 여전히 다시 묻지 않는다.
            guard TeamLeagueWeekNavigator.isCurrentWeek(leagueWeekKey, now: context.clock.now())
                    || leagueState.hasFailed || !leagueState.hasLoaded else { return }
            state = leagueState
        case .tokens: state = tokenState
        case .minigame: state = miniGameScope == .allTime ? miniGameAllTimeState : miniGameState
        }
        // 〔1.0.24 · F03〕 칩([전체] / 그룹)이 바뀌어 범위가 달라졌으면 받는 중이든 신선하든 다시 받는다(옛 받기는 순번으로 버려진다).
        let scopeMoved = rankScopeMoved
        guard !state.isLoading || scopeMoved else { return }
        if !scopeMoved, let loadedAt = state.loadedAt, context.clock.now().timeIntervalSince(loadedAt) < Self.staleSeconds, !state.hasFailed {
            return
        }
        // 무엇을 받을지는 **여기서 정한다** — Task 안에서 `refresh()` 로 다시 읽으면 같은 틱의 전환을 따라가,
        // 떠나려던 오늘 조회가 사라지고 역대 조회(또는 다른 판 조회)로 바뀐다.
        switch board {
        case .league: launch { [weak self] in await self?.loadLeague() }
        case .tokens: launch { [weak self] in await self?.loadTokens() }
        case .minigame:
            if miniGameScope == .allTime {
                launchMiniGameAllTime()
            } else {
                launch { [weak self] in await self?.loadMiniGame() }
            }
        }
    }

    // MARK: - 팀 리그

    /// 표시 목록 + 문구가 필요한 사실 둘(맥 `leagueDisplay(myTeamID:)` 와 같은 자리). **계산값이라 `league` 와 어긋날 수 없고**,
    /// `myTeamMissing` 도 필터 전 원본에서 매번 다시 센다.
    package var leagueDisplayPage: TeamLeagueDisplay { league.leagueDisplay(myTeamID: myTeamID) }

    /// 표시 목록(이번 주 0시간 팀은 숨기되 내 팀은 남긴다, 평균 내림차순). 서명(배열)을 **유지한다** — 계약 테스트가 붙들고 있다.
    package var leagueDisplay: [TeamLeaderboardEntry] { leagueDisplayPage.entries }

    package var myTeamID: String? { context.session.profile?.teamID }

    /// 머리글·행·문구 함수가 **같은 '지금'** 을 본다(맥 `LeaderboardPanel.now` 와 같은 이유 — 머리글과 행이 서로 다른
    /// 말을 하던 결함을 재현하지 않는다).
    package var leagueNow: Date { context.clock.now() }

    package var leagueTitle: String { RankingsText.leagueTitle(week: leagueWeekKey, now: leagueNow) }
    package var leagueWeekName: String { RankingsText.leagueWeekName(week: leagueWeekKey, now: leagueNow) }
    package var isLeaguePastWeek: Bool { !TeamLeagueWeekNavigator.isCurrentWeek(leagueWeekKey, now: leagueNow) }
    package var canStepLeagueWeekBack: Bool { TeamLeagueWeekNavigator.canStepBack(from: leagueWeekKey, now: leagueNow) }
    package var canStepLeagueWeekForward: Bool { TeamLeagueWeekNavigator.canStepForward(from: leagueWeekKey, now: leagueNow) }
    /// 옛 서버(p_week_offset 모름)에서는 알약을 아예 그리지 않는다.
    package var showsLeagueWeekNavigation: Bool { leagueWeekOffsetSupported }

    /// 보던 주를 이번 주로 되돌린다. **요청은 부르는 쪽이 낸다** — 스냅이 스스로 로드를 걸면 스냅+스텝이 겹칠 때
    /// 버려지는 조회가 하나 생긴다.
    private func syncLeagueWeekToCurrent() {
        let current = TeamLeagueWeekNavigator.currentKey(context.clock.now())
        leagueWeekAnchor = current                      // 되돌릴 게 없어도 늘 되맞춘다(낡은 앵커는 다음 틱을 헛스냅시킨다)
        guard leagueWeekKey != current else { return }  // 같으면 행·상태를 건드리지 않는다(탭 재진입 깜빡임 방지)
        leagueSerial &+= 1                              // 떠 있는 과거 주 응답을 여기서 버린다
        leagueWeekKey = current
        league = []
        leagueState = RankingsLoadState()
    }

    /// 주 롤오버 되돌림(열어 둔 채 월요일 0시를 넘긴 경우). 사용자가 고른 과거 주는 건드리지 않는다 —
    /// 판정은 보고 있는 키가 아니라 **앵커**(그 주를 고른 시점의 이번 주)다.
    private func rollLeagueWeekIfNeeded() {
        guard leagueWeekAnchor != TeamLeagueWeekNavigator.currentKey(context.clock.now()) else { return }
        syncLeagueWeekToCurrent()
    }

    /// 주 이동(`-1` = ◂ 과거 · `+1` = ▸ 현재 쪽). 값이 안 바뀌면 요청도 없다(토큰 판 달 이동과 같은 규약).
    package func stepLeagueWeek(by delta: Int) {
        guard leagueWeekOffsetSupported else { return }   // 옛 서버: 알약은 이미 접혔지만 한 번 더 막는다
        let keyBeforeRoll = leagueWeekKey
        rollLeagueWeekIfNeeded()                          // 경계를 막 넘은 ◂ 가 '옛 이번 주 − 1' 로 가지 않게
        let snapped = leagueWeekKey != keyBeforeRoll      // 스냅은 행을 비우기만 하고 **요청은 안 낸다**
        let now = context.clock.now()
        let next = TeamLeagueWeekNavigator.step(leagueWeekKey, by: delta, now: now)
        guard next != leagueWeekKey else {
            // 열어 둔 채 월요일 0시를 넘긴 뒤 ▸ 를 누른 자리다. 스냅이 이미 이번 주로 옮겨 놨으니 값은 안 바뀌지만,
            // 그 스냅이 행을 비웠으므로 채워 줄 사람이 여기밖에 없다(안 채우면 "불러오는 중…"이 스피너도 [다시 시도]도
            // 없이 굳는다 — 폰 리그엔 주기 타이머가 없어 스스로 회복하지 못한다).
            if snapped {
                leagueState.isLoading = true
                launch { [weak self] in await self?.loadLeague() }
            }
            return
        }
        leagueSerial &+= 1                                // 주 키를 바꾸는 모든 자리가 순번을 올린다(불변식)
        leagueWeekKey = next
        league = []                                       // 직전 주 행이 '그 주인 척' 남지 않게
        leagueState = RankingsLoadState()                 // hasLoaded=false 가 "그 주엔 근무한 팀이 없었어요"를 막는다
        leagueState.isLoading = true
        launch { [weak self] in await self?.loadLeague() }
    }

    package func loadLeague() async {
        guard context.session.isSignedIn else { return }
        // 〔1.0.21 · 대표 #d_5wgKMze9n56e〕 group 모드 순위 탭의 리그는 그룹 리그(`GroupLeagueSection` — `team_league`)가 그린다.
        // 옛 `team_weekly_leaderboard` 는 켠 뒤 회수됐다 — 부르지 않는다(거절 줄만 남기고 화면엔 안 쓰였다).
        if context.session.serverMode.isGroup {
            leagueState.isLoading = false
            return
        }
        rollLeagueWeekIfNeeded()                          // 당겨서 새로고침·[다시 시도]는 refreshIfStale 을 안 지난다
        leagueSerial &+= 1
        let serial = leagueSerial
        let weekKey = leagueWeekKey
        let weekOffset = TeamLeagueWeekNavigator.offset(forKey: weekKey, now: context.clock.now())
        let generation = context.generation
        leagueState.isLoading = true
        leagueState.hasFailed = false
        // defer 는 **순번만** 본다 — 여기에 주 키를 넣으면 아래 '서버 주 채택' 갈래에서 "불러오는 중"이 영영 남는다(맥이 두 번 고친 결함).
        defer { if serial == leagueSerial { leagueState.isLoading = false } }
        do {
            let service = context.service
            let page = try await context.withMobileSessionRetry { session in
                try await service.fetchTeamLeaderboard(accessToken: session.accessToken, weekOffset: weekOffset)
            }
            guard generation == context.generation, serial == leagueSerial else { return }
            let sorted = page.entries.sortedByAverageDescending()
            let now = context.clock.now()

            // ── ① 옛 서버(p_week_offset 모름) ── 돌아온 행은 **이번 주**다.
            guard page.supportsWeekOffset else {
                leagueWeekOffsetSupported = false
                let current = TeamLeagueWeekNavigator.currentKey(now)
                leagueWeekAnchor = current
                leagueWeekKey = current        // syncLeagueWeekToCurrent 을 타면 안 된다 — 그쪽은 행을 비운다.
                league = sorted                // 이 행은 버릴 이유가 없는 이번 주 표다. **추가 요청도 내지 않는다**
                leagueState.hasLoaded = true   // (다시 부르면 옛 서버 사용자는 조회마다 4왕복이 된다).
                leagueState.hasFailed = false
                leagueState.loadedAt = now
                return
            }
            leagueWeekOffsetSupported = true

            // ── ② 늦은 응답: 기다리는 사이 주를 옮겼으면 화면엔 안 꽂는다 ──
            //    키를 바꾸는 자리는 전부 순번을 올리지만, 아래 '서버 주 채택'처럼 못 올리는 갈래가 실제로 있어 그물을 하나 더 둔다.
            guard weekKey == leagueWeekKey else { return }
            // ── ③ 서버가 답한 주를 따른다(조회 중 월요일 0시를 넘긴 경우의 유일한 어긋남) ──
            let answered = page.serverWeekStart ?? weekKey
            if answered != leagueWeekKey {
                leagueWeekKey = answered
                if answered == TeamLeagueWeekNavigator.currentKey(now) { leagueWeekAnchor = answered }
            }
            if league != sorted { league = sorted }
            leagueState.hasLoaded = true
            leagueState.hasFailed = false
            leagueState.loadedAt = now
        } catch {
            guard generation == context.generation, serial == leagueSerial, weekKey == leagueWeekKey else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }   // 폰 모양 유지 — 빈 카드는 hasLoaded 로 갈린다
            leagueState.hasFailed = true
        }
    }

    // MARK: - AI 토큰

    package var myUserID: String? { context.session.userID }

    /// 오늘(KST) 키 — 행의 "오늘 +N" 판정.
    package var todayKey: String { TokenUsageDayKey.current(context.clock.now()) }

    /// 보고 있는 달이 이번 달인가(› 비활성 == 이번 달 — 맥 `isCurrentMonth`).
    package var isCurrentTokenMonth: Bool {
        !TokenBoardMonthNavigator.canStepForward(from: tokenMonth, now: context.clock.now())
    }

    package var tokenTitle: String {
        RankingsText.tokenTitle(month: tokenMonth, now: context.clock.now())
    }

    /// 달 이동(-1 과거 · +1 미래). 미래는 이번 달로 막힌다 — 값이 그대로면 요청도 없다(맥 stepTokenBoardMonth).
    package func stepTokenMonth(by delta: Int) {
        let now = context.clock.now()
        let next = TokenBoardMonthNavigator.step(tokenMonth, by: delta, now: now)
        guard next != tokenMonth else { return }
        tokenSerial &+= 1
        tokenMonth = next
        tokenMonthFollowsCurrent = next == TokenUsageMonthKey.current(now)
        // 이전 달 행이 '이번 달인 척' 남지 않게 비우고 로드 전으로 되돌린다.
        tokenBoard = []
        tokenState = RankingsLoadState()
        tokenState.isLoading = true
        launch { [weak self] in await self?.loadTokens() }
    }

    package func loadTokens() async {
        guard context.session.isSignedIn else { return }
        rollTokenMonthIfNeeded()
        tokenSerial &+= 1
        let serial = tokenSerial
        let month = tokenMonth
        let generation = context.generation
        let privacyStamp = privacyNoteSerial
        let args = rankArgs
        if let old = tokenArgs, old != args {
            // 다른 범위의 줄을 새 칩 아래 남기지 않는다(받는 동안 '불러오는 중').
            tokenBoard = []
            tokenState.hasLoaded = false
        }
        tokenArgs = args
        tokenState.isLoading = true
        tokenState.hasFailed = false
        defer { if serial == tokenSerial { tokenState.isLoading = false } }
        let service = context.service
        // 공개 여부는 독립 실패(못 읽으면 칩만 안 그린다). GET 한 번 — focus_mode 칸도 딸려 오지만 읽기만 하고 버린다(R9: PATCH 금지).
        async let privacy: Bool? = try? await context.withMobileSessionRetry { session in
            try await service.fetchTokenUsageSettings(accessToken: session.accessToken, userID: session.userID).isPublic
        }
        do {
            let rows = try await context.withMobileSessionRetry { session in
                try await service.fetchTokenBoard(accessToken: session.accessToken, month: month, scope: args.scope, teamID: args.teamID)
            }
            let isPublic = await privacy
            guard generation == context.generation, serial == tokenSerial, month == tokenMonth else { return }
            let entries = rows.toTokenBoardEntries().sortedByTotalDescending()
            if tokenBoard != entries { tokenBoard = entries }
            // 조회가 떠 있는 사이 나 탭 저장이 끝났으면(칩이 이미 새 값) 옛 공개 여부로 되돌리지 않는다.
            if let isPublic, privacyStamp == privacyNoteSerial { myTokenUsagePublic = isPublic }
            tokenState.hasLoaded = true
            tokenState.hasFailed = false
            tokenState.loadedAt = context.clock.now()
        } catch {
            _ = await privacy
            guard generation == context.generation, serial == tokenSerial, month == tokenMonth else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            tokenState.hasFailed = true
        }
    }

    /// 나 탭에서 공개 설정을 바꿨다(서버 저장 성공 뒤) — 내 행 "비공개" 칩을 바로 맞춘다.
    package func noteTokenUsagePublic(_ isPublic: Bool) {
        privacyNoteSerial &+= 1
        myTokenUsagePublic = isPublic
    }

    private func rollTokenMonthIfNeeded() {
        let current = TokenUsageMonthKey.current(context.clock.now())
        guard tokenMonthFollowsCurrent, tokenMonth != current else { return }
        tokenMonth = current
        tokenBoard = []
        tokenState = RankingsLoadState()
    }

    // MARK: - 미니게임

    /// 〔1.0.25 · GGL §6-2〕 그룹 칩이 고른 그룹이 막아 둔 게임 — 그 칩에서는 게임 메뉴에서 숨긴다(안드로이드 판 14 `miniGameHiddenKinds`).
    /// '모든 그룹'(전체 범위)은 숨기지 않는다(서버도 그 범위는 그대로). 스위치가 꺼졌거나 그 그룹 칸이 없으면 빈 집합.
    package var miniGameHiddenKinds: Set<MiniGameKind> {
        let args = rankArgs
        guard args.scope == .group, let id = args.teamID,
              GroupGates(bootstrap: context.session.bootstrap).teamGameBlocks,
              let keys = context.session.groupList?.teams?.first(where: { $0.teamId == id })?.gameBlocks?.keys else { return [] }
        return Set(MiniGameKind.phoneCases.filter { GameBlockKey.covers(keys, game: $0.rawValue) })
    }

    /// 게임 메뉴에 세울 게임(폰 차례 그대로 · 막은 게임 뺌). 비면 '이 그룹은 모든 게임을 막아 두어 순위가 없어요' 한 줄.
    package var miniGameMenuKinds: [MiniGameKind] {
        let hidden = miniGameHiddenKinds
        return MiniGameKind.phoneCases.filter { !hidden.contains($0) }
    }

    /// 보던 게임이 메뉴에서 빠졌으면 옮겨 갈 게임(메뉴 첫 게임). 그대로 둘 때 · 메뉴가 비었을 때 nil.
    package nonisolated static func miniGameKindFallback(_ current: MiniGameKind, visible: [MiniGameKind]) -> MiniGameKind? {
        visible.contains(current) ? nil : visible.first
    }

    /// 메뉴가 바뀐 뒤 한 번 — 보던 게임이 빠졌으면 첫 게임으로 옮긴다(화면이 메뉴가 바뀔 때 부른다).
    package func followMiniGameMenu() {
        if let next = Self.miniGameKindFallback(miniGameKind, visible: miniGameMenuKinds) { select(miniGame: next) }
    }

    package func select(miniGame kind: MiniGameKind) {
        guard kind != miniGameKind else { return }
        miniGameKind = kind
        miniGameSerial &+= 1
        miniGameBoard = []
        miniGameWinner = nil
        miniGameState = RankingsLoadState()
        // 옛 게임의 역대 줄이 새 게임 이름을 달고 남지 않게 어느 보기든 비운다(순번을 올려 떠 있는 응답도 여기서 버린다).
        miniGameAllTimeSerial &+= 1
        clearMiniGameAllTime()
        if miniGameScope == .allTime {
            // 오늘 표는 안 받는다 — [오늘] 로 돌아갈 때 `hasLoaded` 가 없으니 그때 받는다.
            launchMiniGameAllTime()
        } else {
            miniGameState.isLoading = true
            launch { [weak self] in await self?.loadMiniGame() }
        }
    }

    /// 머리 [오늘 | 역대] 전환. 같은 쪽을 다시 누르면 아무 일도 없고, 받는 판단은 `refreshIfStale` 하나다 — 오가며 눌러도
    /// 30초 안의 표는 다시 묻지 않고, 실패한 표는 다시 묻는다. 미니게임 판이 아니면 값만 기억한다(그 판을 열 때 받는다).
    package func select(miniGameScope scope: MiniGameBoardScope) {
        guard scope != miniGameScope else { return }
        miniGameScope = scope
        guard board == .minigame else { return }
        refreshIfStale()
    }

    /// 내 오늘 순위(1부터). 없으면 nil.
    package var myMiniGameRank: Int? {
        guard let me = myUserID, let index = miniGameBoard.firstIndex(where: { $0.userID == me }) else { return nil }
        return index + 1
    }

    package var miniGamePlayers: Int { miniGameBoard.count }

    /// 오늘 한 사람 수를 **안다**(정족수 줄 "오늘은 아직 아무도 안 했어요 · 5명부터 지급"을 그려도 된다). 게임 탭
    /// `GamesMiniGameBoard.knowsPlayerCount` 와 같은 공용 규칙(`MobileLoadKnowledge`) — 실패로 0 인 값을 "아무도 안 했다"로 말하지 않는다.
    package var knowsMiniGamePlayerCount: Bool {
        MobileLoadKnowledge.knowsCount(hasRows: !miniGameBoard.isEmpty, hasLoaded: miniGameState.hasLoaded, lastFailed: miniGameState.hasFailed)
    }

    /// 오늘 순위 + 어제 1등. 두 조회는 **독립 실패**(맥 performLoadMiniGameBoard). 표·함수가 없는 서버(PGRST202)는 실패가 아니라
    /// "아직 없음"으로 조용히 접는다.
    package func loadMiniGame() async {
        guard context.session.isSignedIn else { return }
        miniGameSerial &+= 1
        let serial = miniGameSerial
        let args = rankArgs
        if let old = miniGameArgs, old != args {
            miniGameBoard = []
            miniGameWinner = nil
            miniGameState.hasLoaded = false
        }
        miniGameArgs = args
        let kind = miniGameKind
        let generation = context.generation
        miniGameState.isLoading = true
        miniGameState.hasFailed = false
        defer { if serial == miniGameSerial { miniGameState.isLoading = false } }
        let service = context.service
        do {
            let entries = try await context.withMobileSessionRetry { session in
                try await service.fetchMiniGameBoard(accessToken: session.accessToken, kind: kind, day: nil, scope: args.scope, teamID: args.teamID)
            }
            guard generation == context.generation, serial == miniGameSerial, kind == miniGameKind else { return }
            let sorted = entries.sortedForMiniGameBoard()
            if miniGameBoard != sorted { miniGameBoard = sorted }
            miniGameState.hasLoaded = true
            miniGameState.hasFailed = false
            miniGameState.loadedAt = context.clock.now()
        } catch {
            guard generation == context.generation, serial == miniGameSerial, kind == miniGameKind else { return }
            switch AuthErrorRules.classify(error) {
            case .cancelled:
                return
            default:
                if case SupabaseWorkServiceError.databaseSchemaMissing = error {
                    miniGameState.hasLoaded = true
                    miniGameState.loadedAt = context.clock.now()
                } else {
                    miniGameState.hasFailed = true
                }
                return
            }
        }
        let winner = try? await context.withMobileSessionRetry { session in
            try await service.fetchMiniGameYesterdayWinner(accessToken: session.accessToken, kind: kind, scope: args.scope, teamID: args.teamID)
        }
        guard generation == context.generation, serial == miniGameSerial, kind == miniGameKind else { return }
        if miniGameWinner != winner { miniGameWinner = winner }
    }

    // MARK: - 미니게임 역대

    /// [역대] 빈 자리 문구. 판정은 [게임] 탭과 같은 `GamesMiniGameText.allTimeEmpty` 한 벌이다
    /// (실패 → 준비 중 → 불러오는 중 → 아직 없음).
    package var miniGameAllTimeEmptyText: String {
        GamesMiniGameText.allTimeEmpty(
            failed: miniGameAllTimeState.hasFailed,
            loaded: miniGameAllTimeState.hasLoaded,
            unavailable: miniGameAllTimeUnavailable
        )
    }

    /// [역대] 빈 자리에 [다시 시도] 를 다는가 — 한 번도 못 받았고 마지막 조회가 실패했을 때만. "준비 중"은 `hasLoaded` 라 여기 안 걸린다.
    package var miniGameAllTimeShowsRetry: Bool {
        miniGameAllTimeState.hasFailed && !miniGameAllTimeState.hasLoaded
    }

    /// `minigame_alltime_board` 를 받아 보고 있는 게임의 역대 표에 반영한다.
    ///
    /// 버리는 응답: 계정 세대가 바뀌었다 · 뒤에 떠난 요청이 있다(순번) · 게임이 바뀌었다.
    /// 실패는 셋으로 가른다.
    ///  · 함수 없는 서버(PGRST202 · 본문 없는 404) → 준비 중(빈 표 + `miniGameAllTimeUnavailable`).
    ///  · 그 밖 → 실패. 이미 그린 줄은 그대로 둔다.
    ///  · 취소 → 아무것도 안 바꾼다. 떠날 때 지운 실패 표시까지 되돌린다 — 안 되돌리면 [다시 시도] 를 누른 조회가 취소됐을 때
    ///    버튼도 스피너도 없는 "불러오는 중…" 카드로 굳는다.
    package func loadMiniGameAllTime() async {
        guard context.session.isSignedIn else { return }
        miniGameAllTimeSerial &+= 1
        let args = rankArgs
        if let old = miniGameAllTimeArgs, old != args {
            miniGameAllTime = []
            miniGameAllTimeState.hasLoaded = false
        }
        miniGameAllTimeArgs = args
        let serial = miniGameAllTimeSerial
        let kind = miniGameKind
        let generation = context.generation
        let failedBefore = miniGameAllTimeState.hasFailed
        miniGameAllTimeState.isLoading = true
        miniGameAllTimeState.hasFailed = false
        defer { if serial == miniGameAllTimeSerial { miniGameAllTimeState.isLoading = false } }
        let service = context.service
        do {
            let entries = try await context.withMobileSessionRetry { session in
                try await service.fetchMiniGameAllTimeBoard(accessToken: session.accessToken, kind: kind, scope: args.scope, teamID: args.teamID)
            }
            guard generation == context.generation, serial == miniGameAllTimeSerial, kind == miniGameKind else { return }
            let sorted = entries.sortedForMiniGameAllTimeBoard()
            if miniGameAllTime != sorted { miniGameAllTime = sorted }
            miniGameAllTimeUnavailable = false
            miniGameAllTimeState.hasLoaded = true
            miniGameAllTimeState.hasFailed = false
            miniGameAllTimeState.loadedAt = context.clock.now()
        } catch {
            guard generation == context.generation, serial == miniGameAllTimeSerial, kind == miniGameKind else { return }
            if AuthErrorRules.classify(error) == .cancelled {
                miniGameAllTimeState.hasFailed = failedBefore
                return
            }
            if let serviceError = error as? SupabaseWorkServiceError, BlockReportRules.isMissingFunction(serviceError) {
                miniGameAllTime = []
                miniGameAllTimeUnavailable = true
                miniGameAllTimeState.hasLoaded = true
                miniGameAllTimeState.loadedAt = context.clock.now()
            } else {
                miniGameAllTimeState.hasFailed = true
            }
        }
    }

    /// 조회를 띄운다. "불러오는 중"을 **여기서 먼저** 세운다 — `refreshIfStale` 의 `isLoading` 가드가 같은 틱의 둘째 호출을 막고,
    /// 첫 그림이 빈 표 문구로 깜빡이지 않는다. 뒤에서 다른 보기로 바뀌어도 이 조회는 끝까지 돌아 깃발을 내린다.
    private func launchMiniGameAllTime() {
        miniGameAllTimeState.isLoading = true
        launch { [weak self] in await self?.loadMiniGameAllTime() }
    }

    private func clearMiniGameAllTime() {
        miniGameAllTime = []
        miniGameAllTimeState = RankingsLoadState()
        miniGameAllTimeUnavailable = false
    }

    // MARK: - 내부

    private func launch(_ body: @escaping @MainActor () async -> Void) {
        inflight.removeAll { $0.isCancelled }
        let task = Task { @MainActor in await body() }
        inflight.append(task)
        if inflight.count > 8 { inflight.removeFirst(inflight.count - 8) }
    }
}
