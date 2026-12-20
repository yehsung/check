import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 지금 탭 스토어(SPEC-ios §3.2 · §4 스냅샷 쓰기).
///
/// 자리 API(기반이 부르는 것 — 이름·모양을 지킨다)
/// - `init(context:)` — 앱 모델이 로그인 여부와 무관하게 한 번 만든다. 여기서 네트워크를 부르지 않는다.
/// - `appDidBecomeActive()` — 로그인 상태에서 앱이 active 가 될 때 · active 인 채로 로그인이 끝났을 때.
/// - `appDidEnterBackground()` — 앱이 background 로 갈 때(주기 작업을 멈춘다).
/// - `reset()` — 로그아웃·치명 만료로 세대가 바뀐 직후(계정에 묶인 값을 전부 비운다).
/// - `badgeCount` — 탭 배지 없음(0).
///
/// 데이터(읽기 + 폰 근무 RPC 셋 — 폰 금지 호출 없음)
/// - 〔1.0.21〕 group 모드: 소속은 내 그룹(`team_mine` — 세션 스토어 목록), 현황은 고른 그룹의 `team_status_board`. 옛 소속 · 팀 읽기는 안 부른다.
/// - 내 상태·우리 팀(legacy): `fetchOwnMembership` + `fetchTeamStatuses`(GET 넷) 를 받아 **값으로만** 계산한다. 맥 스토어의 팀 상태 반영
///   (세션 흡수 · 소유권 · 버려진 세션 마감)은 가져오지 않는다 — 그 경로가 근무 쓰기로 샌다(ios-inventory R2).
/// - 근무 시작·종료·생존 신호(0.3.51): 서버 RPC `work_phone_start` · `work_phone_stop` · `work_phone_touch` 만 부른다
///   (`NowStorePhoneWork.swift`). 시각은 서버 now() — 맥의 세션 POST/PATCH · 상태 upsert · 하트비트는 폰에 없다.
/// - 다른 팀: `app_user_directory` 의 근무 여부·센터만(경과 시간은 서버가 주지 않는다).
/// - 주간 목표 쓰기: `set_team_weekly_goal`(팀 전체 1인당 목표 — 맥과 같은 권한 규칙, 팀원 누구나).
/// - 할 일: 코어 `TodoListStore` · `TodoSync` 를 App Group 파일로(위젯 인텐트와 같은 파일 · 같은 조정 규칙).
///
/// 새로고침: active 진입 · 60초마다(active 동안) · 당겨서 · 탭 표시(30초 안에 받았으면 건너뜀). background 에서는 멈춘다.
@MainActor
@Observable
package final class NowStore {
    @ObservationIgnored package let context: MobileContext

    // MARK: 팀 · 사람

    package private(set) var membership: NowMembership?
    /// 멤버십 조회가 "소속 없음"으로 확정됐다.
    package private(set) var hasNoTeam = false
    /// 〔1.0.20 · 계약 §13-6 L〕 group 모드 개인(든 그룹 없음)의 내 근무 — `my_work_state`(두 모드 같은 모양). 팀 명단에 내 줄이 없다.
    package internal(set) var personalWork: MyWorkState?
    package internal(set) var personalWorkFetchedAt: Date?
    /// 〔1.0.27 · 13번〕 가장 최근 근무가 저절로 끝난 시각 · 까닭(`my_work_state.last_auto_end` — NowAutoEnd.swift). 개인은 본 읽기에서,
    /// 그룹원은 근무 안 함일 때 따로 한 번 읽는다. nil = 없음 · 모름 · 옛 서버.
    package internal(set) var lastAutoEnd: MyLastAutoEnd?
    /// 그룹원이 `last_auto_end` 를 다시 읽어야 한다(앞으로 옴 · 근무 중을 봄 · 근무 확인 알림). 읽고 나면 내린다.
    @ObservationIgnored var autoEndNeedsFetch = true
    /// 방금 팀에 들어갔는데(합류·생성) 아직 소속을 못 읽었다. 그 한 왕복 동안은 무소속 카드도, 실패 줄도 아니고 **스피너**다 —
    /// 무소속 카드를 그대로 두면 방금 들어간 사람이 코드를 또 친다.
    package private(set) var isSettlingTeam = false
    package private(set) var teamMembers: [TeamMemberStatus] = []
    /// 팀 상태를 받은 시각(nil = 아직 못 받음). 오늘·이번 주 경계 판정의 기준이고, 끊김 판정도 이 시각에 한다(`presenceJudgedAt`).
    package private(set) var teamFetchedAt: Date?
    /// 〔1.0.20 · WP-22〕 그룹 모드에서 고른 그룹 현황(`team_status_board`)으로 받은 명단 — 그룹 연결(`GroupsSync`)이 꽂는다.
    /// 있으면 새로고침이 옛 팀 상태 GET 대신 이것을 쓴다(정지된 다른 그룹원은 공용 층 변환이 근무 칸을 버린다 — 메시지 근무 판 · 위젯도 같은 재료).
    @ObservationIgnored private var groupBoardMembers: (groupID: String, members: [TeamMemberStatus], at: Date)?
    /// 받아 둔 팀 상태 뒤로 팀 상태 요청이 실패했다(오프라인 · 5xx). 이때만 끊김을 화면 시각으로 판정한다.
    package private(set) var teamStatusFailedSinceFetch = false
    /// 이 세대에서 새로고침이 한 번이라도 끝났다(성공 · 실패 무관). 스피너를 영원히 남기지 않는 기준.
    package private(set) var hasFinishedRefreshAttempt = false
    package private(set) var directory: [PokeDirectoryRow] = []
    package private(set) var hasLoadedDirectory = false
    /// 〔1.0.23 · 사람 프로필 덧붙임 8〕 디렉터리만 받기(`loadDirectory`)가 떠 있다 / 마지막으로 실패한 시각(앱 시계 — 프로필은 연 뒤의 실패만 센다).
    package private(set) var isLoadingDirectory = false
    package private(set) var directoryFailedAt: Date?
    package private(set) var isRefreshing = false
    /// 한 줄 안내(불러오기 실패). 받아 둔 값은 지우지 않는다.
    package private(set) var notice: String?
    package private(set) var lastRefreshedAt: Date?

    // MARK: 폰 근무(0.3.51 — NowStorePhoneWork.swift)

    /// 서버에 폰 근무 함수가 있다(404 PGRST202 를 받으면 이 세대 동안 false — 버튼을 숨긴다).
    package internal(set) var phoneWorkAvailable = true
    /// 시작·종료 왕복 중(버튼 스피너 · 두 번 누름 막기).
    package internal(set) var isWorkBusy = false
    /// 〔1.0.27 · 7번〕 버튼 아래 한 줄과 그 글이 선 때(시각 · 그때 근무 중이었나). 화면은 `visibleWorkNotice` 를 읽는다.
    package internal(set) var workNoticeEntry: NowWorkNoticeEntry?
    /// 버튼 아래 한 줄(시작했어요 · 끝냈어요 · 실패 · 서버가 자리비움으로 끝냈어요). 세우는 순간의 시각 · 근무 상태를 함께 적는다
    /// (`NowWorkNoticeEntry` — 근무 상태가 바뀌거나 KST 날이 바뀌면 지난 글이다).
    package internal(set) var workNotice: String? {
        get { workNoticeEntry?.text }
        set { workNoticeEntry = newValue.map { NowWorkNoticeEntry(text: $0, at: context.clock.now(), working: isMyWorkOpen) } }
    }
    /// 폰 RPC 가 알려 준 내 열린 세션(어디서 열었는지 · 다음 확인 시각). 근무 중이 아니면 nil.
    package internal(set) var phoneSession: NowPhoneSession?
    /// 마지막 생존 신호를 보낸 시각(스로틀).
    @ObservationIgnored var lastPhoneTouchAt: Date?
    @ObservationIgnored package internal(set) var phoneTouchTask: Task<Void, Never>?
    /// 신호가 도는 중에 '반드시 한 번 더'(근무 확인 알림)가 왔다 — 끝나면 바로 다시 보낸다.
    @ObservationIgnored var phoneTouchRerun = false
    /// 〔1.0.27 · 2번〕 근무 확인 알림을 받고 보낼 신호가 아직 서버에 안 닿았다 — 닿을 때까지 다시 보낸다(5 · 15 · 30초 · 연결이 돌아옴 · 앞으로 옴).
    @ObservationIgnored var workCheckOwed = false
    @ObservationIgnored var workCheckRetryCount = 0
    @ObservationIgnored var workCheckRetryTimer: (any TodoSyncCancellable)?
    /// 〔1.0.27 · 2번〕 다시 보내도 끝내 못 보냈다 — 근무 단추 아래 경고 한 줄(근무 중일 때만). 닿거나 근무가 끝나면 내린다.
    package internal(set) var workCheckUndelivered = false
    /// 생존 신호 횟수(테스트).
    @ObservationIgnored package internal(set) var phoneTouchCount = 0
    /// 〔1.0.25 · 대표 12-11 "근무시작 버튼을 눌러도 표시가 바로 안바뀌어"〕 누른 즉시 보이는 근무 상태(`NowPendingWork` — NowStorePhoneWork.swift).
    /// 카드 · 단추 · 초상 표정이 서버 답을 기다리지 않는다. 실패 · 거절이면 걷고, 서버가 받은 뒤 떠난 새로고침이 내 상태를 새로 받으면 걷는다.
    package internal(set) var pendingWork: NowPendingWork?
    /// 〔1.0.25〕 근무가 바뀌었다 — 고른 그룹 현황을 **새로** 읽어야 한다. 받아 둔 `groupBoardMembers` 는 누르기 전 것이라 다시 쓰면
    /// 카드가 '근무 안 함'에 머문다(1.0.20 ~ 1.0.24 — 앱을 다시 열거나 당겨서 새로고침해야 바뀌었다).
    @ObservationIgnored var groupBoardNeedsFetch = false
    /// 〔1.0.25〕 떠난 새로고침 수(`performRefresh` 머리에서 +1). 누른 근무를 서버가 받은 **뒤에** 떠난 새로고침만 `pendingWork` 를 걷는다.
    @ObservationIgnored var refreshStartSerial = 0

    // MARK: 주간 목표

    package private(set) var isSavingGoal = false
    package private(set) var goalNotice: String?

    // MARK: 팀 합류(무소속 카드)

    /// 무소속 카드의 팀 합류·만들기(가입 화면과 같은 왕복·가드·문구 — `NowTeamJoinStore`).
    @ObservationIgnored package let teamJoin: NowTeamJoinStore

    // MARK: 할 일

    /// 코어 할 일 목록(파일 = App Group `todos.<uid>.json`). 로그아웃이면 `todos.local.json` 을 가리키고 동기화하지 않는다.
    package let todos: TodoListStore
    /// 〔1.0.25 · F05〕 운영자 공지 카드(지금 탭 맨 위 한 장 — `AppNoticeStore`). 활성화 · 로그아웃을 이 스토어가 함께 넘긴다.
    package let appNotice: AppNoticeStore
    /// 〔1.0.25 · A48〕 내 주간 목표 한 벌(설정 화면이 같은 것을 쓴다 — `context.links.now?.weeklyGoal`).
    package let weeklyGoal: MobileWeeklyGoalStore
    @ObservationIgnored package let todoSync: TodoSync
    @ObservationIgnored package let todoScheduler: NowPausableScheduler
    /// 눌러서 고치는 중인 줄(서버 병합 보호 대상).
    package private(set) var editingTodoID: UUID?
    /// "삭제됨 · 되돌리기" 토스트가 떠 있는 줄(5초, 보호 대상).
    package private(set) var undoTodoID: UUID?
    /// 〔1.0.27 · 17번〕 '오늘 할 일'로 스크롤해 달라는 부탁(미션 화면 할 일 줄 → 지금 탭). 지금 탭이 나타날 때 · 값이 바뀔 때 꺼내 쓴다
    /// (`consumeTodoFocus`) — 탭이 아직 안 섰어도 잃지 않게 깃발과 번호를 같이 둔다.
    package private(set) var todoFocusSerial = 0
    @ObservationIgnored private var todoFocusPending = false

    // MARK: 내부

    @ObservationIgnored let timers: any TodoSyncScheduler
    @ObservationIgnored private let runsPeriodicRefresh: Bool
    @ObservationIgnored private var refreshTimer: (any TodoSyncCancellable)?
    @ObservationIgnored private var undoTimer: (any TodoSyncCancellable)?
    @ObservationIgnored package private(set) var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshRerun = false
    /// 목표를 저장할 때마다 +1. 그 전에 떠난 멤버십 조회가 옛 목표로 되돌리지 못하게 한다(맥 `teamGoalWriteGeneration`).
    @ObservationIgnored private var goalWriteSerial = 0
    /// 팀이 정해질 때마다 +1(합류·생성). 그 전에 떠난 멤버십 조회가 **"소속 없음"으로 되돌리지 못하게** 한다 —
    /// 60초 주기 새로고침이 도는 동안 [합류]를 누르면 그 조회는 합류 전 상태를 싣고 온다(목표 저장의 `goalWriteSerial` 과 같은 장치).
    @ObservationIgnored private var teamSettleSerial = 0
    @ObservationIgnored package private(set) var isActive = false
    /// 실제로 돈 새로고침 횟수(테스트).
    @ObservationIgnored package private(set) var refreshCount = 0
    #if DEBUG
    /// 데모 스크린샷 전용(`-AingCheckDemoNow undo`): 되돌리기 토스트를 5초 뒤에도 닫지 않는다.
    @ObservationIgnored package var demoHoldsUndo = false
    #endif
    /// 착용 캐릭터 관찰을 걸었는가(w15 기반 — 위젯 스냅샷 `characterID`). 링크(`context.links.me`)는 init 뒤에 채워지므로 활성화 때 한 번 건다.
    @ObservationIgnored private var observesEquippedCharacter = false

    /// 새 버전 안내를 닫은 빌드. 계정이 아니라 앱 단위 값이라 `reset()`(로그아웃)이 비우지 않는다.
    package private(set) var dismissedUpdateBuild: Int?
    package nonisolated static let dismissedUpdateBuildKey = "aingcheck.update.dismissedBuild"

    package nonisolated static let refreshIntervalSeconds: Double = 60
    /// 탭을 다시 볼 때 이 초 안에 받았으면 새로고침을 건너뛴다.
    package nonisolated static let tabRefreshFreshSeconds: Double = 30
    package nonisolated static let goalRange: ClosedRange<Int> = 1...168
    /// 위젯 스냅샷에 싣는 할 일 상한(위젯은 3·6개만 그리지만 "외 N개"를 세려고 더 싣는다).
    package nonisolated static let widgetTodoLimit = 50

    /// 자리 API. 프로덕션 타이머(Task.sleep), 60초 주기는 실시간 러너가 벽시계 타이머를 쓰는 조립(프로덕션)에서만 켠다.
    package convenience init(context: MobileContext) {
        self.init(context: context, timers: NowTaskScheduler(), runsPeriodicRefresh: context.realtime.runsTimers)
    }

    /// 테스트 조립: 타이머를 손으로 미는 스케줄러를 꽂는다.
    package init(context: MobileContext, timers: any TodoSyncScheduler, runsPeriodicRefresh: Bool) {
        self.context = context
        self.timers = timers
        self.runsPeriodicRefresh = runsPeriodicRefresh
        let clock = context.clock
        let list = TodoListStore(fileURL: context.storage.todoFileURL(userID: nil), clock: { clock.now() })
        let scheduler = NowPausableScheduler(base: timers)
        todos = list
        todoScheduler = scheduler
        teamJoin = NowTeamJoinStore(context: context)
        appNotice = AppNoticeStore(context: context)
        weeklyGoal = MobileWeeklyGoalStore(context: context)
        todoSync = TodoSync(
            list: list,
            transport: NowTodoSyncTransport(context: context),
            scheduler: scheduler,
            clock: { clock.now() }
        )
        list.onLocalChange = { [weak self] in self?.todoSync.noteLocalChange() }
        list.syncProtectedIDs = { [weak self] in self?.protectedTodoIDs ?? [] }
        teamJoin.onTeamSettled = { [weak self] in self?.adoptSettledTeam() }
        // 〔1.0.25 · A48〕 설정에서 내 목표를 저장했다 — 고리는 상태로 다시 그려지고, 위젯 스냅숏은 여기서 고친다.
        weeklyGoal.onChanged = { [weak self] in self?.writeWidgetSnapshot(deferWhileRefreshing: false) }
        dismissedUpdateBuild = context.storage.defaults.object(forKey: Self.dismissedUpdateBuildKey) as? Int
        observeTodos()
    }

    /// 무소속 카드에서 팀이 정해졌다(합류·생성). **역할·팀 상태는 서버에서 다시 읽는다** — `join_team`/`create_team` 은 역할을
    /// 돌려주지 않아 지어내면 한 왕복 동안 거짓말이 된다(맥 `confirmMembership` 과 같은 규칙).
    /// 그동안 무소속 카드는 내린다(`isSettlingTeam` → 스피너). 재로그인은 요구하지 않는다 — 세션은 그대로다.
    private func adoptSettledTeam() {
        teamSettleSerial &+= 1
        isSettlingTeam = true
        hasNoTeam = false
        teamMembers = []
        teamFetchedAt = nil
        teamStatusFailedSinceFetch = false
        refresh()
        // 팀 이름·역할은 다른 탭(나 탭 설정 · 머리)도 읽는다 — 로그인 직후와 같은 길로 한 번 채운다.
        Task { [context] in await context.session.refreshProfile() }
    }

    package var badgeCount: Int { 0 }

    // MARK: - 수명

    package func appDidBecomeActive() {
        guard context.session.isSignedIn, let userID = context.session.userID else { return }
        isActive = true
        observeEquippedCharacter()
        todoScheduler.resume()
        // 〔1.0.25 · A48〕 앞으로 올 때 내 주간 목표를 한 번 다시 읽는다(스위치는 읽을 때마다 새로 본다 — 60초 틱에서는 안 읽는다).
        weeklyGoal.markStale()
        // 〔1.0.27 · 13번〕 앞으로 올 때 그룹원의 자동 종료 한 줄을 한 번 다시 읽는다(내려 둔 사이 근무가 끝났거나 12시간이 지났을 수 있다).
        autoEndNeedsFetch = true
        // 새로고침을 먼저 띄운다 — 할 일 준비가 부르는 스냅샷 쓰기가 "응답을 기다리는 중"을 알아 낡은 팀 상태로 쓰지 않게.
        refresh()
        prepareTodos(for: userID)
        armRefreshTimer()
        // 앱이 앞으로 왔다 = 폰 근무의 생존 신호(서버가 확인 알림 대기를 풀고 근무를 잇는다). 근무 중이 아니어도 보낸다 —
        // 응답이 "자리비움으로 끝났어요" 안내와 지금 근무의 출처(폰 · 맥)를 알려 준다.
        touchPhoneWorkIfNeeded(minimumInterval: Self.phoneTouchOnActiveSeconds)
        // 〔1.0.25 · F05〕 운영자 공지 — 5분 스로틀(로그인 뒤 첫 활성화는 곧바로).
        appNotice.appDidBecomeActive()
    }

    package func appDidEnterBackground() {
        isActive = false
        refreshTimer?.cancel()
        refreshTimer = nil
        // 되돌리기 창은 닫는다(삭제는 이미 파일에 있다) — 돌아왔을 때 몇 시간 지난 토스트가 남지 않게.
        closeUndoWindow()
        // 고친 뒤 1.5초를 기다리던 변경은 지금 한 번 보낸다. 폰을 잠근 채 두면 다음 실행까지 맥에 닿지 않는다.
        if context.session.isSignedIn, todoSync.userID != nil, !todos.pendingIDs.isEmpty {
            todoSync.requestSync(.edit)
        }
        todoScheduler.pause()
    }

    package func reset() {
        isActive = false
        refreshTimer?.cancel()
        refreshTimer = nil
        refreshRerun = false
        membership = nil
        hasNoTeam = false
        isSettlingTeam = false
        teamSettleSerial &+= 1
        teamJoin.reset()
        appNotice.reset()
        weeklyGoal.reset()
        groupBoardMembers = nil
        teamMembers = []
        personalWork = nil
        personalWorkFetchedAt = nil
        lastAutoEnd = nil
        autoEndNeedsFetch = true
        teamFetchedAt = nil
        teamStatusFailedSinceFetch = false
        hasFinishedRefreshAttempt = false
        directory = []
        hasLoadedDirectory = false
        isLoadingDirectory = false
        directoryFailedAt = nil
        isRefreshing = false
        notice = nil
        lastRefreshedAt = nil
        isSavingGoal = false
        goalNotice = nil
        resetPhoneWork()
        editingTodoID = nil
        closeUndoWindow()
        todoScheduler.resume()
        // 앞 계정 목록을 메모리에 남기지 않는다. 파일은 지우지 않는다(아직 못 올린 변경 — 세션 스토어와 같은 관용).
        let localURL = context.storage.todoFileURL(userID: nil)
        NowTodoFileAccess.coordinated(at: localURL) {
            todoSync.switchAccount(userID: nil, fileURL: localURL)
        }
    }

    // MARK: - 새 버전 안내

    /// `latestBuild` 는 실행 때 한 번 받는 값이다(`MobileSessionStore.launch`). 상한을 넘겨 못 받은 실행에서는 안 보이고 다음 실행이 다시 본다.
    package var showsUpdateNotice: Bool {
        NowUpdateNoticeRule.isVisible(
            latestBuild: context.session.latestBuild,
            currentBuild: context.appInfo.build,
            dismissedBuild: dismissedUpdateBuild
        )
    }

    /// 지금 보이는 최신 빌드를 닫았다고 적는다.
    package func dismissUpdateNotice() {
        guard let latestBuild = context.session.latestBuild else { return }
        dismissedUpdateBuild = latestBuild
        context.storage.defaults.set(latestBuild, forKey: Self.dismissedUpdateBuildKey)
    }

    /// 〔1.0.27 · 17번〕 '오늘 할 일'로 가 달라(미션 화면 도전 '할 일' 줄). 지금 탭이 스크롤한다.
    package func focusTodos() {
        todoFocusPending = true
        todoFocusSerial &+= 1
    }

    /// 지금 탭이 꺼내 간다 — 부탁이 있었으면 참(한 번만).
    package func consumeTodoFocus() -> Bool {
        defer { todoFocusPending = false }
        return todoFocusPending
    }

    /// 탭이 화면에 나타났다(할 일 동기화 · 오래됐으면 새로고침).
    package func tabDidAppear() {
        guard isActive, context.session.isSignedIn else { return }
        todoSync.requestSync(.boardOpened)
        if let last = lastRefreshedAt, context.clock.now().timeIntervalSince(last) < Self.tabRefreshFreshSeconds { return }
        guard refreshTask == nil else { return }
        refresh()
    }

    // MARK: - 새로고침

    /// 한 번에 하나만 돈다(도는 중이면 끝난 뒤 한 번 더).
    package func refresh() {
        guard context.session.isSignedIn else { return }
        if refreshTask != nil {
            refreshRerun = true
            return
        }
        refreshTask = Task { [weak self] in
            guard let self else { return }
            repeat {
                self.refreshRerun = false
                await self.performRefresh()
            } while self.refreshRerun && self.context.session.isSignedIn
            self.refreshTask = nil
            self.isRefreshing = false
        }
    }

    /// 당겨서 새로고침(끝날 때까지 기다린다). 할 일도 한 번 맞춘다.
    package func refreshNow() async {
        if context.session.isSignedIn, todoSync.userID != nil {
            todoSync.requestSync(.periodic)
        }
        refresh()
        await refreshTask?.value
    }

    private func armRefreshTimer() {
        refreshTimer?.cancel()
        refreshTimer = nil
        guard runsPeriodicRefresh, isActive else { return }
        refreshTimer = timers.schedule(after: Self.refreshIntervalSeconds) { [weak self] in
            guard let self, self.isActive else { return }
            self.refresh()
            // 내 집중(1.0.17): 켜짐으로 알고 메시지 화면(목록 · 대화)이 떠 있을 때만 다시 묻는다 — 맥에서 끈 집중을 그 화면에 머무는 동안
            // 따라잡는다(조건은 메시지 스토어가 판정한다 · `MessagesFocusRules.rechecksOnTick`). 이 틱에 기대는 까닭: 메시지 화면에는 따로 도는 시계가 없다.
            self.context.links.messages?.refreshMyFocusModeIfFocused()
            // 앱을 켜 둔 채(화면 꺼짐 없음) 오래 두어도 확인 알림이 오지 않게 — 폰이 연 근무일 때만, 5분에 한 번.
            if self.phoneSession?.origin == .phone {
                self.touchPhoneWorkIfNeeded(minimumInterval: Self.phoneTouchWhileActiveSeconds)
            }
            // 〔1.0.27 · 2번〕 못 닿은 근무 확인 신호가 있으면 틱마다 다시 보낸다.
            self.resendWorkCheckIfOwed()
            self.armRefreshTimer()
        }
    }

    private func performRefresh() async {
        guard context.session.isSignedIn, let userID = context.session.userID else { return }
        let generation = context.generation
        let goalSerial = goalWriteSerial
        let settleSerial = teamSettleSerial
        let service = context.service
        isRefreshing = true
        refreshCount += 1
        refreshStartSerial &+= 1
        let serial = refreshStartSerial
        // 이번 새로고침이 내 근무 상태를 서버에서 새로 받았다(받아 둔 현황을 다시 쓴 것은 아니다).
        var receivedMyWork = false
        var failures: [Error] = []
        func stillCurrent() -> Bool {
            generation == context.generation && context.session.userID == userID
        }

        // ① 팀 소속(팀 id · 이름 · 1인당 목표)
        //   〔1.0.21 · 대표 #d_5wgKMze9n56e〕 group 모드는 옛 소속 읽기(memberships + teams 끼우기)를 부르지 않는다 — 켠 뒤 teams 는
        //   닫혀 있어 403 이 오고, 1.0.20 은 그때 소속을 잃어 근무 시작 · 종료 버튼이 사라졌다. 소속은 내 그룹(`team_mine`)에서 세운다.
        var teamID: String?
        let groupMode = context.session.serverMode.isGroup
        if groupMode {
            if let list = await groupMembershipList() {
                guard stillCurrent() else { return }
                teamID = adoptMembership(Self.membership(from: list, preferring: context.links.groups?.selectedID),
                                         goalSerial: goalSerial, settleSerial: settleSerial)
            } else {
                guard stillCurrent() else { return }
                failures.append(NowGroupListUnavailable())
                teamID = membership?.teamID
            }
        } else {
            do {
                let row = try await context.withMobileSessionRetry { session in
                    try await service.fetchOwnMembership(accessToken: session.accessToken, userID: session.userID)
                }
                guard stillCurrent() else { return }
                teamID = adoptMembership(row.map { NowMembership(teamID: $0.teamID, teamName: $0.teamName, goalHours: $0.goalHours, role: $0.role) },
                                         goalSerial: goalSerial, settleSerial: settleSerial)
            } catch {
                guard stillCurrent() else { return }
                failures.append(error)
                teamID = membership?.teamID
            }
        }

        // ② 전체 디렉터리(다른 팀의 근무 여부 · 센터). 함수가 없는 서버면 조용히 빈 목록.
        do {
            let rows = try await context.withMobileSessionRetry { session in
                try await service.fetchPokeDirectory(accessToken: session.accessToken)
            }
            guard stillCurrent() else { return }
            directory = rows
            hasLoadedDirectory = true
            directoryFailedAt = nil
            // 메시지의 상대 집중 판정은 이 명부가 이긴다 — 서버 거절로 세운 '집중 중' 문구를 상태로 넘길 때다(`MessagesStore.settleFocusNotices`).
            context.links.messages?.settleFocusNotices()
        } catch {
            guard stillCurrent() else { return }
            if MobileDeviceRPC.isMissingFunction(error) {
                directory = []
                hasLoadedDirectory = true
            } else {
                failures.append(error)
            }
        }

        // ③ 우리 팀 상태(읽기 GET 넷 — 코어 서비스). 반영은 값으로만.
        //   그룹 모드에서 고른 그룹 현황을 이미 받았으면 그 명단을 쓴다(옛 표에는 정지 칸이 없어 정지된 그룹원이 근무 중으로 선다).
        //   〔1.0.25〕 단 근무가 막 바뀌었으면(`groupBoardNeedsFetch`) 받아 둔 것은 누르기 전 현황이다 — 아래 갈래로 새로 읽는다.
        if context.session.serverMode.isGroup, !groupBoardNeedsFetch, let board = groupBoardMembers {
            teamMembers = board.members
            teamFetchedAt = board.at
            teamStatusFailedSinceFetch = false
        } else if groupMode, !hasNoTeam, let teamID {
            // 〔1.0.21〕 group 모드인데 그룹 연결이 아직 고른 그룹 현황을 꽂지 않았다 — 옛 팀 상태 GET 대신 그 그룹 현황(`team_status_board`)을
            // 직접 한 번 읽는다(그룹 연결과 같은 변환). 그룹 연결이 현황을 꽂으면 다음부터는 그것을 쓴다(위 갈래).
            let now = context.clock.now()
            do {
                let board = try await context.withMobileSessionRetry { session in
                    try await service.fetchGroupBoard(accessToken: session.accessToken, teamID: teamID)
                }
                guard stillCurrent() else { return }
                if let board, board.status == nil || board.status == .ok {
                    let boardNow = board.now?.date
                    teamMembers = (board.members ?? []).map { member in
                        TeamMemberStatus(groupBoardMember: member, boardNow: boardNow, isMe: member.userId == userID)
                    }
                    teamFetchedAt = now
                    teamStatusFailedSinceFetch = false
                    // 〔1.0.25〕 그룹 연결이 꽂아 둔 현황이 있으면 새 것으로 갈아 둔다 — 두지 않으면 다음 60초 새로고침이 누르기 전 현황으로 되돌린다.
                    //   꽂힌 적이 없으면 그대로 비워 둔다(그룹 화면 문이 닫힌 동안 이 갈래가 60초마다 직접 읽는 지금 규칙 그대로).
                    if groupBoardMembers != nil { groupBoardMembers = (teamID, teamMembers, now) }
                    groupBoardNeedsFetch = false
                    receivedMyWork = true
                } else {
                    failures.append(NowGroupListUnavailable())
                }
            } catch {
                guard stillCurrent() else { return }
                failures.append(error)
                if AuthErrorRules.classify(error) != .cancelled { teamStatusFailedSinceFetch = true }
            }
        } else if hasNoTeam, groupWording || groupMode {
            // 〔1.0.20〕 group 모드 개인 — 내 근무는 `my_work_state`(팀 명단에 내 줄이 없다). 함수가 없는 서버면 nil(카드는 불러오는 중).
            do {
                let state = try await context.withMobileSessionRetry { session in
                    try await service.fetchMyWorkState(accessToken: session.accessToken)
                }
                guard stillCurrent() else { return }
                personalWork = state
                personalWorkFetchedAt = context.clock.now()
                receivedMyWork = state != nil
                if lastAutoEnd != state?.lastAutoEnd { lastAutoEnd = state?.lastAutoEnd }
            } catch {
                guard stillCurrent() else { return }
                failures.append(error)
            }
        } else if let teamID {
            let now = context.clock.now()
            do {
                let statuses = try await context.withMobileSessionRetry { session in
                    try await service.fetchTeamStatuses(accessToken: session.accessToken, teamID: teamID, now: now)
                }
                guard stillCurrent() else { return }
                teamMembers = statuses
                teamFetchedAt = now
                teamStatusFailedSinceFetch = false
                receivedMyWork = true
            } catch {
                guard stillCurrent() else { return }
                failures.append(error)
                if AuthErrorRules.classify(error) != .cancelled { teamStatusFailedSinceFetch = true }
            }
        }

        // 〔1.0.25〕 누른 근무를 서버가 받은 뒤에 떠난 이 새로고침이 내 상태를 새로 받았다 — 이제 카드는 서버 값을 따른다.
        settlePendingWork(refreshSerial: serial, receivedMyWork: receivedMyWork)

        // ④' 〔1.0.27 · 13번〕 group 모드 그룹원: 근무 안 함이면 자동 종료 한 줄(`my_work_state.last_auto_end`)을 읽는다 — 실패는 조용히.
        if groupMode, !hasNoTeam, membership != nil, hasLoadedTeam {
            await refreshAutoEndForGroupMember(stillCurrent: stillCurrent)
            guard stillCurrent() else { return }
        }

        // ⑤ 〔1.0.25 · A48〕 내 주간 목표 — 처음 · 앞으로 올 때 · 고른 그룹이 바뀌었을 때만(60초 틱 · 당겨서 새로고침마다는 안 읽는다).
        //   실패는 조용히 지금 규칙(안내 한 줄에 넣지 않는다 — 꺼진 동안 지금 화면과 같게). legacy 는 부르지 않고, 받아 둔 값이 있으면 비운다(모드 바뀜).
        if groupMode {
            let goalTeamID = weeklyGoalTeamID
            if weeklyGoal.needsLoad(teamID: goalTeamID) {
                await weeklyGoal.load(teamID: goalTeamID)
                guard stillCurrent() else { return }
            }
        } else if weeklyGoal.goal != nil || weeklyGoal.isMissing {
            weeklyGoal.reset()
        }

        // 〔1.0.27 · 7번〕 근무 상태가 바뀌었거나 날이 바뀌었으면 단추 아래 지난 안내를 걷는다(맥에서 끝낸 근무 뒤 '근무를 시작했어요' 등).
        expireWorkNoticeIfStale()
        // 〔1.0.27 · 2번〕 근무가 끝났으면 '근무 확인을 보내지 못했어요' 경고도 끝난 이야기다.
        if workCheckUndelivered, !isMyWorkOpen { workCheckUndelivered = false }
        notice = Self.notice(for: failures)
        hasFinishedRefreshAttempt = true
        let finishedAt = context.clock.now()
        if failures.isEmpty { lastRefreshedAt = finishedAt }
        writeWidgetSnapshot(deferWhileRefreshing: false)
        if failures.isEmpty { touchWidgetSnapshot(at: finishedAt) }
    }

    /// 소속 한 줄을 받아 놓는다(옛 길 · group 길 같은 규칙). 돌려준 값 = 이번 새로고침이 쓸 팀 id.
    /// - 있으면: 이 조회가 떠난 뒤 목표를 저장했으면 싣고 온 옛 목표로 되돌리지 않는다.
    /// - 없으면("소속 없음"): 이 조회가 **합류가 끝나기 전에** 떠났으면 지난 사실이라 되돌리지 않는다
    ///   (합류가 건 새로고침이 곧 진짜 소속을 싣고 온다 — `adoptSettledTeam`).
    private func adoptMembership(_ row: NowMembership?, goalSerial: Int, settleSerial: Int) -> String? {
        if var next = row {
            if goalSerial != goalWriteSerial, let current = membership, current.teamID == next.teamID {
                next.goalHours = current.goalHours
            }
            if membership != next { membership = next }
            hasNoTeam = false
            isSettlingTeam = false
            return next.teamID
        }
        if settleSerial == teamSettleSerial {
            membership = nil
            hasNoTeam = true
            isSettlingTeam = false
            teamMembers = []
            teamFetchedAt = nil
            teamStatusFailedSinceFetch = false
        }
        return nil
    }

    /// 〔1.0.21〕 group 모드 소속의 재료 — 세션 스토어가 받아 둔 내 그룹(`team_mine`, 그룹 연결 · 프로필과 같은 목록).
    /// 아직 없거나 켜기 전(legacy)에 받은 목록이면 한 번 읽는다(도는 읽기에 합류 — 같은 읽기가 두 번 나가지 않는다).
    /// 그 읽기는 group 모드에서 옛 길로 접지 않는다(`MobileSessionStore.loadMyGroups`). nil = 이번엔 모름(실패).
    private func groupMembershipList() async -> GroupList? {
        if let cached = context.session.groupList, cached.mode?.isGroup == true { return cached }
        return await context.session.refreshProfile(joinsRunning: true)
    }

    /// 내 그룹 목록 → 지금 탭 소속. 고른 그룹(그룹 화면 칩)이 목록에 있으면 그것, 없으면 처음 든 그룹. 그룹이 없으면 nil(개인).
    /// 빈 칸은 프로필 팀 칸과 같은 기본값(`MobileSessionStore.loadProfileOnce`).
    package nonisolated static func membership(from list: GroupList, preferring selectedID: String?) -> NowMembership? {
        let groups = list.groups
        guard let group = groups.first(where: { $0.teamId == selectedID }) ?? groups.first else { return nil }
        return NowMembership(teamID: group.teamId, teamName: group.name ?? "팀",
                             goalHours: group.weeklyGoalHours ?? TeamWeeklyGoal.defaultGoalHours,
                             role: group.role?.rawValue ?? "member")
    }

    /// 실패 목록 → 한 줄 안내. 취소만 있으면 nil.
    package static func notice(for failures: [Error]) -> String? {
        let meaningful = failures.filter { AuthErrorRules.classify($0) != .cancelled }
        guard !meaningful.isEmpty else { return nil }
        if meaningful.contains(where: { $0 is URLError }) { return NowText.networkFailed }
        return NowText.loadFailed
    }

    // MARK: - 주간 목표

    package var goalHours: Int { membership?.goalHours ?? TeamWeeklyGoal.defaultGoalHours }

    /// 〔1.0.25 · A48〕 내 주간 목표를 읽을 때 넘기는 고른 그룹(지금 탭 소속 — 고른 그룹 칩 → 처음 든 그룹). 개인이면 nil(`{}`).
    package var weeklyGoalTeamID: String? { hasNoTeam ? nil : membership?.teamID }

    /// 〔1.0.25 · A48〕 group 모드 고리 목표(표는 공용 `WeeklyGoalRules.ringGoal`). 못 받음 · 함수 없음 · 스위치 꺼짐(출시 빌드) · legacy 는
    /// `.current` = 지금 규칙(고른 그룹 1인당 목표, 개인이면 없음).
    package var ringGoal: WeeklyGoalRing {
        #if DEBUG
        // 데모(`-AingCheckDemoWeeklyGoal mine|none`)는 서버 모드를 받지 않아 늘 옛 규칙(.current)으로 그렸다 — 12-12 캡처에서
        // 내 목표(30시간) 대신 그룹 목표(20시간)가 보였다. 데모 값이 놓였으면 그룹 서버 모드처럼 고리를 고른다(DEBUG 데모만).
        if weeklyGoal.isDemoPinned { return weeklyGoal.ring(groupGoalHours: selectedGroupGoalHours ?? membership?.goalHours) }
        #endif
        guard context.session.serverMode.isGroup else { return .current }
        return weeklyGoal.ring(groupGoalHours: selectedGroupGoalHours ?? membership?.goalHours)
    }

    /// 고리가 내 목표인가(그룹 목표 연필 숨김 · 머리글 "내 목표 · 주 N시간").
    package var ringIsPersonal: Bool {
        if case .personal = ringGoal { return true }
        return false
    }

    /// 상태 카드 머리글(내 목표일 때만 "내 목표 · 주 30시간" — 그룹 목표는 지금 글 그대로). 화면은 새 디자인 2단계에서 붙인다.
    package var personalGoalCaption: String? {
        if case .personal(let hours) = ringGoal { return WeeklyGoalText.personalCaption(hours) }
        return nil
    }

    /// 〔1.0.20〕 옛 화면 글자의 '팀'을 '그룹'으로 읽는가(그룹 화면 문 — group 모드). legacy 는 false(지금 글자).
    package var groupWording: Bool { context.links.groups?.isVisible == true }

    /// 옛 화면 글자를 모드에 맞춘다(`MobileGroupWording`).
    package func worded(_ text: String) -> String { MobileGroupWording.apply(text, groupWording: groupWording) }

    /// 〔1.0.20 · GR-02 · 계약 §5 `work_phone_start` '팀 없이 시작'〕 group 모드에서 든 그룹이 없다 — 혼자 근무한다(꺼진 버튼 · 팀 합류 카드가 아니다).
    /// 〔1.0.21〕 서버가 group 모드라고 이미 알면(부트 · 실행 때 `client_release`) 그룹 화면 문이 열리기 전에도 개인이다 — 그 사이
    /// 옛 '팀에 들어가면' 꺼진 버튼을 세우지 않는다.
    package var isPersonalInGroupMode: Bool { (groupWording || context.session.serverMode.isGroup) && hasNoTeam }

    /// group 모드에서 고른 그룹의 주간 목표(그룹 화면이 받은 값). legacy · 모름이면 nil(지금처럼 소속 목표).
    package var selectedGroupGoalHours: Int? {
        guard groupWording, let groups = context.links.groups, let id = groups.selectedID else { return nil }
        return groups.home(id)?.weeklyGoalHours
    }

    /// 상태 카드의 목표 연필을 세우는가 — legacy 는 누구나(지금), group 모드는 고른 그룹의 그룹장 · 부그룹장만(PR-04), 개인은 목표가 없다.
    package var canEditGoalHere: Bool {
        // 〔1.0.25 · A48〕 연필은 그룹 목표를 고치는 자리 — 고리가 내 목표면 숨긴다(내 목표는 설정 › 내 주간 목표).
        guard !ringIsPersonal else { return false }
        guard groupWording else { return true }
        guard !hasNoTeam, let groups = context.links.groups, let card = groups.selectedCard else { return false }
        return GroupsRules.canManage(card)
    }

    /// 팀 1인당 주간 목표 저장(1~168). 성공하면 true(시트를 닫는다), 실패하면 문구를 남기고 false(값을 둔 채 다시 시도).
    @discardableResult
    package func saveGoal(hours: Int) async -> Bool {
        guard Self.goalRange.contains(hours), !isSavingGoal, context.session.isSignedIn, membership != nil else { return false }
        isSavingGoal = true
        goalNotice = nil
        defer { isSavingGoal = false }
        let generation = context.generation
        let service = context.service
        // 〔1.0.21〕 group 모드는 옛 `set_team_weekly_goal`(켠 뒤 회수)이 아니라 그룹 목표 쓰기 — 그룹 화면 목표 시트와 한 길
        // (`GroupsStore.setGoal` → `team_update`). 고른 그룹이 그 그룹이다(연필은 그 그룹의 그룹장 · 부그룹장에게만 선다).
        if context.session.serverMode.isGroup {
            guard let groups = context.links.groups, let groupID = groups.selectedID ?? membership?.teamID else { return false }
            let saved = await groups.setGoal(groupID, hours: hours)
            guard generation == context.generation else { return false }
            guard saved else {
                goalNotice = NowText.goalFailed
                return false
            }
            goalWriteSerial += 1
            if var next = membership, next.teamID == groupID {
                next.goalHours = hours
                membership = next
            }
            writeWidgetSnapshot()
            return true
        }
        do {
            let saved = try await context.withMobileSessionRetry { session in
                try await service.setTeamWeeklyGoal(accessToken: session.accessToken, goalHours: hours)
            }
            guard generation == context.generation else { return false }
            goalWriteSerial += 1
            if var next = membership {
                next.goalHours = saved
                membership = next
            }
            writeWidgetSnapshot()
            return true
        } catch {
            guard generation == context.generation else { return false }
            if AuthErrorRules.classify(error) == .cancelled { return false }
            goalNotice = error is URLError
                ? MobileSessionText.network
                : AuthErrorRules.message(for: error, fallback: NowText.goalFailed)
            return false
        }
    }

    package func clearGoalNotice() {
        goalNotice = nil
    }

    // MARK: - 파생 값

    package var hasLoadedTeam: Bool { teamFetchedAt != nil }

    /// 내 카드 자리를 어떻게 그릴지(불러오는 중 · 불러오지 못함 · 받음).
    package var teamLoadState: NowLoadState {
        // 방금 팀에 들어갔다 — 소속을 다시 읽는 한 왕복 동안은 스피너다(무소속 카드를 다시 보이면 코드를 또 친다).
        if isSettlingTeam { return .loading }
        if hasNoTeam || hasLoadedTeam { return .loaded }
        return hasFinishedRefreshAttempt ? .failed : .loading
    }

    /// "지금 근무 중" 자리를 어떻게 그릴지. 우리 팀 상태를 받았으면 받음(다른 팀은 받아 둔 디렉터리로).
    /// 소속이 없으면 디렉터리가 전부라 디렉터리를 받아야 받음 — 못 받았는데 "근무 중인 사람이 없어요"라고 하지 않는다.
    package var workingLoadState: NowLoadState {
        if isSettlingTeam { return .loading }
        if hasLoadedTeam || (hasNoTeam && hasLoadedDirectory) { return .loaded }
        return hasFinishedRefreshAttempt ? .failed : .loading
    }

    /// 신호 끊김(stale) 판정 시각.
    ///
    /// 받은 팀 상태는 **받은 시각에 판정하고 다음 응답까지 그 판정을 유지**한다. 폰은 60초마다(background 에서 돌아오면 그때) 받으므로
    /// 화면 시각으로 재면 "받을 때 신호 나이 + 60초 + 응답 지연 > 90초"인 순간마다 멀쩡한 맥이 "연결 끊김"으로 뒤집히고
    /// 오늘 누적이 마지막 신호 지점으로 뒤로 뛴다(now-verify R1 · R2). 진짜로 끊긴 세션은 다음 응답이 "신호 90초 넘게 없음"을
    /// 싣고 와서 그때 멈춘다 — 늦어도 한 새로고침 주기.
    /// 다만 그 뒤 팀 상태 요청이 **실패**했으면(오프라인 · 5xx) 모르는 채로 살려 두지 않는다 — 화면 시각으로 판정한다(맥 팀 카드와 같다).
    package func presenceJudgedAt(now: Date) -> Date {
        guard let fetchedAt = teamFetchedAt, !teamStatusFailedSinceFetch else { return now }
        return min(now, fetchedAt)
    }

    package var myStatus: TeamMemberStatus? {
        guard let id = context.session.userID else { return nil }
        return teamMembers.first { $0.id == id }
    }

    /// 내 상태 카드(팀 상태를 한 번이라도 받았을 때만). 〔1.0.25〕 방금 누른 근무가 서버 값과 다르면 누른 쪽으로 보인다(`NowPendingWork`).
    package func myCard(now: Date) -> NowMyCard? {
        guard let card = serverMyCard(now: now) else { return nil }
        guard let pending = pendingWork, pending.working != card.isWorking else { return card }
        return pending.card(over: card, atPress: serverMyCard(now: pending.pressedAt), now: now)
    }

    /// 받은 값만으로 만든 내 상태 카드(누른 근무를 얹기 전).
    private func serverMyCard(now: Date) -> NowMyCard? {
        let ring = ringGoal
        if isPersonalInGroupMode {
            // 개인: 서버 값(열린 몫 포함)에 받은 뒤 지난 시간을 더한다(끊긴 세션은 멈춘 값). 목표 없음 —
            // 〔1.0.25 · A48〕 스위치가 켜졌고(또는 디버그 미리 보기) 내 목표가 있으면 그 목표(그룹 없이 내 목표만 있는 사람).
            let personalGoal = Self.ringHours(ring, current: nil)
            guard let state = personalWork, let fetchedAt = personalWorkFetchedAt else { return nil }
            let working = state.isWorking
            let stale = working && state.stale == true
            let elapsed = working && !stale ? max(0, Int(now.timeIntervalSince(fetchedAt))) : 0
            return NowMyCard(
                isWorking: working,
                isStale: stale,
                sessionStartedAt: working ? state.openSession?.startedAt?.date : nil,
                todaySeconds: (state.todaySeconds ?? 0) + elapsed,
                weekSeconds: (state.weekSeconds ?? 0) + elapsed,
                goalHours: personalGoal ?? 0,
                origin: working ? NowWorkOrigin(source: state.openSession?.source) : .unknown,
                hasGoal: personalGoal != nil
            )
        }
        guard let fetchedAt = teamFetchedAt, membership != nil else { return nil }
        // 〔1.0.25 · A48〕 지금 규칙(`.current`) = 고른 그룹 목표(지금과 같다) · 내 목표 · 그룹 목표 · 없음(`.none` — 60 · 1 로 채우지 않는다).
        let ringHours = Self.ringHours(ring, current: selectedGroupGoalHours ?? self.goalHours)
        let goalHours = ringHours ?? 0
        let hasGoal = ringHours != nil
        guard let me = myStatus else {
            // 한 번도 근무하지 않은 팀원은 work_statuses 행이 없다 — 0 으로 보인다(지어내지 않는다).
            return NowMyCard(isWorking: false, isStale: false, sessionStartedAt: nil, todaySeconds: 0, weekSeconds: 0, goalHours: goalHours,
                             hasGoal: hasGoal)
        }
        let working = me.status == .working
        let judgedAt = presenceJudgedAt(now: now)
        return NowMyCard(
            isWorking: working,
            isStale: working && NowTimeMath.isStale(me, now: judgedAt),
            sessionStartedAt: working ? me.currentSessionStartedAt : nil,
            todaySeconds: NowTimeMath.todaySeconds(me, fetchedAt: fetchedAt, now: now, presenceAt: judgedAt),
            weekSeconds: NowTimeMath.weekSeconds(me, fetchedAt: fetchedAt, now: now, presenceAt: judgedAt),
            goalHours: goalHours,
            origin: working ? workOrigin(of: me) : .unknown,
            hasGoal: hasGoal
        )
    }

    /// 〔1.0.25 · A48〕 고리 목표 → 카드 목표 시간(nil = 목표 없음). `.current` 는 지금 규칙의 값(`current`)을 그대로 쓴다.
    package nonisolated static func ringHours(_ ring: WeeklyGoalRing, current: Int?) -> Int? {
        switch ring {
        case .current: return current
        case .personal(let hours), .group(let hours): return hours
        case .none: return nil
        }
    }

    /// 집중 중인 사람(1.0.17 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부") — 근무 중 줄의 '집중' 칩 재료. **출처는 메시지 스토어 한 곳**
    /// (`MessagesStore.focusedPeerIDs` — [보내기] 잠금 · 대화 목록 칩과 같은 겹치기 · 같은 차단 거르기)이고 여기서는 그대로 넘긴다.
    /// `NowWorkingPerson` 에 칸을 두지 않는 까닭: `workingPeople` 은 메시지 판(`presenceBoard`)도 부르는 재료라 거기에 집중을 구우면
    /// 같은 사실의 출처가 두 벌이 된다(2026-11-03 검토가 판의 집중 칸을 뺀 이유와 같다). 메시지 스토어가 없으면(시험 조립) 빈 집합 — 칩 없음.
    package var focusedPeerIDs: Set<String> {
        context.links.messages?.focusedPeerIDs ?? []
    }

    /// 지금 근무 중(나 제외): 우리 팀(경과 시간 · 오래 일한 순) 먼저, 그다음 다른 팀(근무 여부만 · 이름순).
    /// 다른 팀은 **우리 팀 상태를 받은 뒤에만** 가른다 — 모르는 채로 가르면 우리 팀원이 "다른 팀"에 시간 없이 섞인다.
    package func workingPeople(now: Date) -> [NowWorkingPerson] {
        let me = context.session.userID
        let judgedAt = presenceJudgedAt(now: now)
        var directoryByID: [String: PokeDirectoryRow] = [:]
        for row in directory where directoryByID[row.userId] == nil { directoryByID[row.userId] = row }
        let teammates = teamMembers
            .filter { $0.id != me && $0.status == .working }
            .map { member -> NowWorkingPerson in
                let entry = directoryByID[member.id]
                return NowWorkingPerson(
                    id: member.id,
                    name: member.name,
                    avatarURL: member.avatarURL ?? entry?.avatarUrl.flatMap { URL(string: $0) },
                    center: entry?.center,
                    isTeammate: true,
                    startedAt: member.currentSessionStartedAt,
                    elapsedSeconds: NowTimeMath.elapsedSeconds(member, now: now, presenceAt: judgedAt),
                    isStale: NowTimeMath.isStale(member, now: judgedAt),
                    lastSeenAt: member.lastSeenAt ?? member.updatedAt,
                    // 팀원의 상태메시지도 사람 목록에서 찾는다(팀 상태 조회는 이 칸을 싣지 않는다 — 옛 서버 42703 회피).
                    statusMessage: StatusMessage.display(entry?.statusMessage)
                )
            }
            .sorted(by: Self.teammateOrder)
        guard hasLoadedTeam || hasNoTeam else { return teammates }
        let teamIDs = Set(teamMembers.map(\.id))
        var others: [NowWorkingPerson] = []
        for row in directory where row.isWorking && row.userId != me && !teamIDs.contains(row.userId) {
            let avatar: URL? = row.avatarUrl.flatMap { URL(string: $0) }
            others.append(NowWorkingPerson(
                id: row.userId, name: row.displayName, avatarURL: avatar,
                center: row.center, isTeammate: false, startedAt: nil, elapsedSeconds: nil, isStale: false,
                statusMessage: StatusMessage.display(row.statusMessage)
            ))
        }
        others.sort { lhs, rhs in lhs.name == rhs.name ? lhs.id < rhs.id : lhs.name < rhs.name }
        var seen: Set<String> = []
        return (teammates + others).filter { seen.insert($0.id).inserted }
    }

    private static func teammateOrder(_ lhs: NowWorkingPerson, _ rhs: NowWorkingPerson) -> Bool {
        switch (lhs.startedAt, rhs.startedAt) {
        case let (l?, r?) where l != r: return l < r
        case (nil, _?): return false
        case (_?, nil): return true
        default: return lhs.name == rhs.name ? lhs.id < rhs.id : lhs.name < rhs.name
        }
    }

    // MARK: - 할 일

    /// 지금 계정 파일로 동기화 중인가(아니면 편집을 받지 않는다 — 로그아웃 파일에 적지 않게).
    package var canEditTodos: Bool {
        context.session.isSignedIn && todoSync.userID != nil && todoSync.userID == context.session.userID
    }

    /// 오늘 목록(`TodoRules.visible` 순서): 7일 넘게 이월된 미완료는 `old` 로 따로(맥 "오래된 항목").
    package func todoRows() -> (main: [NowTodoRow], old: [NowTodoRow]) {
        let key = todos.todayKey
        var main: [NowTodoRow] = []
        var old: [NowTodoRow] = []
        for item in TodoRules.visible(todos.items, todayKey: key) {
            let days = TodoRules.carriedDays(originDayKey: item.originDayKey, todayKey: key)
            let row = NowTodoRow(
                id: item.id, title: item.title, isDone: item.isDone,
                carryBadge: TodoRules.carryBadge(days: days), carryOverDays: days
            )
            if TodoRules.isOld(item, todayKey: key) { old.append(row) } else { main.append(row) }
        }
        return (main, old)
    }

    package var remainingTodoCount: Int {
        let key = todos.todayKey
        return TodoRules.visible(todos.items, todayKey: key).filter { !$0.isDone }.count
    }

    @discardableResult
    package func addTodo(_ raw: String) -> Bool {
        guard canEditTodos else { return false }
        var added = false
        NowTodoFileAccess.coordinated(at: todos.fileURL) {
            added = todos.add(raw) != nil
        }
        return added
    }

    package func toggleTodo(_ id: UUID) {
        guard canEditTodos else { return }
        NowTodoFileAccess.coordinated(at: todos.fileURL) {
            todos.toggleDone(id)
        }
    }

    package func beginEditing(_ id: UUID) {
        guard canEditTodos, todos.items.contains(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        editingTodoID = id
        // 다른 줄을 고치다 넘어왔다면 그 줄의 보호는 끝났다(미룬 병합이 있으면 한 번 더 맞춘다).
        todos.syncProtectionDidEnd()
    }

    /// 수정 확정. 빈 제목·상한 초과는 코어가 무시한다(원래 문장이 남는다). 수정 모드는 어느 쪽이든 닫는다.
    package func commitEditing(_ id: UUID, title: String) {
        guard editingTodoID == id else { return }
        if canEditTodos {
            NowTodoFileAccess.coordinated(at: todos.fileURL) {
                todos.rename(id, to: title)
            }
        }
        editingTodoID = nil
        todos.syncProtectionDidEnd()
    }

    package func cancelEditing() {
        guard editingTodoID != nil else { return }
        editingTodoID = nil
        todos.syncProtectionDidEnd()
    }

    /// 밀어서 삭제 → 곧바로 톰스톤(파일에 남는다) + 5초 되돌리기 토스트.
    package func deleteTodo(_ id: UUID) {
        guard canEditTodos, todos.items.contains(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        if editingTodoID == id { editingTodoID = nil }
        closeUndoWindow()
        NowTodoFileAccess.coordinated(at: todos.fileURL) {
            todos.delete(id)
        }
        undoTodoID = id
        undoTimer = timers.schedule(after: TodoRules.undoSeconds) { [weak self] in
            guard let self, self.undoTodoID == id else { return }
            #if DEBUG
            if self.demoHoldsUndo { return }
            #endif
            self.closeUndoWindow()
        }
    }

    /// 토스트의 되돌리기.
    package func undoDelete() {
        guard let id = undoTodoID else { return }
        closeUndoWindow()
        guard canEditTodos else { return }
        NowTodoFileAccess.coordinated(at: todos.fileURL) {
            todos.undoDelete(id)
        }
    }

    package func dismissUndo() {
        closeUndoWindow()
    }

    private func closeUndoWindow() {
        undoTimer?.cancel()
        undoTimer = nil
        guard undoTodoID != nil else { return }
        undoTodoID = nil
        todos.syncProtectionDidEnd()
    }

    private var protectedTodoIDs: Set<UUID> {
        Set([editingTodoID, undoTodoID].compactMap { $0 })
    }

    /// 계정 파일을 열고 동기화를 건다. 같은 계정이면 **파일을 다시 읽는다** — 앱이 뒤에 있는 동안 위젯이 체크했을 수 있다.
    private func prepareTodos(for userID: String) {
        let url = context.storage.todoFileURL(userID: userID)
        if todoSync.userID != userID || todos.fileURL != url {
            editingTodoID = nil
            closeUndoWindow()
            NowTodoFileAccess.coordinated(at: url) {
                todoSync.switchAccount(userID: userID, fileURL: url)
            }
        } else {
            NowTodoFileAccess.coordinated(at: url) {
                todos.reload()
            }
            if let editing = editingTodoID, !todos.items.contains(where: { $0.id == editing && $0.deletedAt == nil }) {
                editingTodoID = nil
            }
            todoSync.activate(userID: userID, reason: .wake)
        }
        writeWidgetSnapshot()
    }

    /// 목록이 바뀔 때마다(사용자 · 동기화 병합 · 다시 읽기) 위젯 스냅샷을 고친다.
    private func observeTodos() {
        withObservationTracking {
            _ = todos.items
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.writeWidgetSnapshot()
                self.observeTodos()
            }
        }
    }

    /// 나 탭이 착용값을 알아 오거나 바꾸면 스냅샷을 다시 쓴다(쓰는 주체는 지금 탭 하나 — 나 탭은 값만 가진다).
    /// 새 서버 호출은 없다: 착용값은 나 탭이 읽은 것만 싣고, 모르는 동안은 파일에 남은 지난 값을 건드리지 않는다.
    private func observeEquippedCharacter() {
        guard !observesEquippedCharacter, context.links.me != nil else { return }
        observesEquippedCharacter = true
        trackEquippedCharacter()
    }

    private func trackEquippedCharacter() {
        withObservationTracking {
            _ = context.links.me?.equippedLoaded
            _ = context.links.me?.equippedServerID
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.writeWidgetSnapshot()
                self.trackEquippedCharacter()
            }
        }
    }

    /// 위젯 스냅샷의 착용 캐릭터(나 탭이 아는 값만 — 모르면 nil 로 두어 지난 값을 지키게).
    private var knownEquippedCharacterID: String? {
        guard let me = context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }

    /// 상태 카드 초상에 세울 착용 캐릭터(읽기만 — 새 서버 호출 없음): 나 탭이 알아 온 값 → 위젯 스냅숏 파일에 남은 지난 값 → nil(초상이 아잉으로 선다).
    ///
    /// 로그인 직후에는 앱 컨테이너(`MobileAppModel.sessionDidSignIn`)가 착용값 한 칸을 먼저 받아 둔다 — 그 전에는 나 탭을 열기 전까지
    /// 전 화면이 아잉으로 서서 "나 = 착용 캐릭터"(§0)가 깨졌다(w15 검증 medium 3).
    package var displayedCharacterID: String? {
        knownEquippedCharacterID ?? context.widgetSnapshots.current?.characterID
    }

    /// 내 초상 표정 = 지금 근무 상태(내 카드 → 위젯 스냅숏 → 둘 다 모르면 링 없는 기본 얼굴).
    /// 게임 판·탭 막대가 같은 규칙을 쓴다(`GamesMeIdentity`). 순위 내 줄은 12-06부터 사진 먼저라 표정을 쓰지 않는다.
    package var displayedMood: CharacterMood {
        if let card = myCard(now: context.clock.now()) {
            return card.isWorking ? (card.isStale ? .lost : .working) : .off
        }
        if let state = context.widgetSnapshots.current?.me?.resolvedStatus {
            return CharacterMood(state)
        }
        return .plain
    }

    // MARK: - 위젯 스냅샷

    /// 소속 없음 표시(위젯 "내 오늘"이 "앱을 열면 채워져요" 대신 팀 참여 안내를 그린다 — `AingWidgetMyTodayState`).
    ///
    /// 스냅샷 모양(D-base `WidgetSnapshot`)에 소속 칸이 없어 **목표 0시간인 me** 로 싣는다. 서버 목표는 1~168(teams CHECK)이고
    /// 소속 있는 카드는 `max(1, …)` 로 싣으므로 0 은 이 뜻으로만 쓰인다. 기반 수정 요청: 스냅샷에 옵셔널 `noTeam` 칸.
    package static let widgetNoTeamMe = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 0, weekSeconds: 0, goalHours: 0)

    /// 내 카드 → 위젯 근무 상태 3갈래(초상 표정·링). 연결 끊김 = 근무 중인데 신호가 끊긴 카드(`NowMyCard.isStale`).
    package static func widgetWorkState(_ card: NowMyCard) -> WidgetSnapshot.WorkState {
        guard card.isWorking else { return .off }
        return card.isStale ? .disconnected : .working
    }

    /// 성공한 새로고침 뒤 스냅샷이 이 초보다 낡았으면 generatedAt 만 옮긴다(`touchWidgetSnapshot`). 위젯 "N분 전"은 60초부터 뜬다.
    package nonisolated static let widgetTouchAgeSeconds: Double = 60

    /// 받은 값으로 위젯 스냅샷을 고친다(같은 값이면 쓰기·새로고침 없음 — 쓰기 창구가 가른다). 아직 모르는 칸은 건드리지 않는다.
    /// 할 일 변경 · 목표 저장 · active 진입이 부른다 — 낡은 팀 상태로 새로고침 응답을 기다리는 중이면 미룬다(응답 끝에서 쓴다).
    /// 〔1.0.20 · WP-22〕 그룹 연결이 고른 그룹의 현황을 받을 때마다 부른다(legacy 서버면 아무것도 안 한다 — 옛 GET 길 그대로).
    package func adoptGroupBoard(groupID: String, members: [TeamMemberStatus], at: Date) {
        guard context.session.isSignedIn, context.session.serverMode.isGroup else { return }
        groupBoardMembers = (groupID, members, at)
        teamMembers = members
        teamFetchedAt = at
        teamStatusFailedSinceFetch = false
        writeWidgetSnapshot(deferWhileRefreshing: true)
    }

    package func writeWidgetSnapshot() {
        writeWidgetSnapshot(deferWhileRefreshing: true)
    }

    /// `deferWhileRefreshing`: 새로고침이 도는데 받아 둔 팀 상태가 끊김 임계(90초)보다 낡았으면 쓰지 않는다.
    /// background 에서 돌아온 직후의 값은 몇 분 전 판정을 늘려 센 추정이다 — 응답이 몇 초 뒤 오는데 그 추정을 먼저 쓰면
    /// 쓰기 창구의 30초 새로고침 스로틀 때문에 위젯이 추정을 30초 동안 붙든다. 스냅샷의 me 누적은 generatedAt 기준이라
    /// 할 일만 따로 쓸 수는 없다(시각이 옮겨지면 세는 me 가 그 사이 시간을 잃는다) — 통째로 미룬다.
    private func writeWidgetSnapshot(deferWhileRefreshing: Bool) {
        guard context.session.isSignedIn, let userID = context.session.userID else { return }
        let now = context.clock.now()
        if deferWhileRefreshing, refreshTask != nil, let fetchedAt = teamFetchedAt,
           now.timeIntervalSince(fetchedAt) > TeamMemberStatus.stalePresenceSeconds {
            return
        }
        let card = myCard(now: now)
        let noTeam = hasNoTeam
        let personal = isPersonalInGroupMode
        let hasMembership = membership != nil
        // 방금 팀에 들어갔다 — 소속을 읽는 동안 위젯에 "팀에 참여하면" 을 남기지 않는다(모름 = "앱을 열면 채워져요").
        let settling = isSettlingTeam
        let people = (hasLoadedTeam || hasNoTeam) ? workingPeople(now: now) : nil
        let previews = todoSync.userID == userID ? widgetTodoPreviews() : nil
        let characterID = knownEquippedCharacterID
        // 근무 중인 사람 얼굴(위젯): 캐릭터 한 표에서 찾은 착용 캐릭터(모르면 nil → 이니셜). 위젯은 사진을 못 그리므로 사진을 올린 사람도
        // 앱의 '사진 실패' 폴백과 같은 캐릭터다(`characterID(for:)` = `avatar(...).afterPhotoFailure` 의 캐릭터).
        let characters = context.characters.directory
        let groupWording = self.groupWording
        // 〔1.0.27 · 5번〕 폰이 연 근무면 위젯이 다음 확인 시각 + 10분에서 멈춘다(맥 · PC 는 위젯이 스냅샷 + 2시간 30분).
        let tickUntil = card?.isWorking == true ? phoneSession?.latestEnd : nil
        context.widgetSnapshots.update { snapshot in
            snapshot.groupWording = groupWording ? true : nil
            if let characterID {
                snapshot.characterID = characterID
            }
            if let card, card.hasGoal {
                snapshot.me = WidgetSnapshot.Me(
                    working: card.isWorking,
                    // 신호가 끊긴 세션은 위젯이 스스로 세지 않게 시작 시각을 싣지 않는다(마지막 신호에서 멈춘 값만).
                    sessionStartedAt: card.isStale ? nil : card.sessionStartedAt,
                    todaySeconds: card.todaySeconds,
                    weekSeconds: card.weekSeconds,
                    goalHours: max(1, card.goalHours),
                    status: Self.widgetWorkState(card),
                    tickUntil: tickUntil
                )
            } else if let card {
                // 〔1.0.24 · F10 · 대표 #d_5uL4k8Zd5vCr〕 group 모드 개인(든 그룹 없음): 목표 없이 오늘 · 이번 주를 싣는다.
                // 예전엔 '목표 없음'을 '소속 없음'으로 읽어 '그룹에 들면 보여요'만 떴다.
                snapshot.me = WidgetSnapshot.Me(
                    working: card.isWorking,
                    sessionStartedAt: card.isStale ? nil : card.sessionStartedAt,
                    todaySeconds: card.todaySeconds,
                    weekSeconds: card.weekSeconds,
                    goalHours: 0,
                    status: Self.widgetWorkState(card),
                    noGoal: true,
                    tickUntil: tickUntil
                )
            } else if personal {
                // 개인인데 내 근무를 아직 못 받았다 — '그룹에 들면'을 남기지 않는다(모름 = '앱을 열면 채워져요'). 받아 둔 개인 값은 그대로.
                if snapshot.me == Self.widgetNoTeamMe { snapshot.me = nil }
            } else if noTeam {
                snapshot.me = Self.widgetNoTeamMe
            } else if hasMembership || settling, snapshot.me == Self.widgetNoTeamMe {
                // 소속이 생겼는데 팀 상태는 아직 모른다 — "팀에 참여하면" 안내를 남기지 않는다(모름 = "앱을 열면 채워져요").
                snapshot.me = nil
            }
            if let people {
                snapshot.working = people.map {
                    WidgetSnapshot.WorkingPerson(
                        name: $0.name, center: $0.center, teammate: $0.isTeammate, startedAt: $0.isTeammate ? $0.startedAt : nil,
                        characterID: characters.characterID(for: $0.id)
                    )
                }
            }
            if let previews {
                snapshot.todosPreview = previews
            }
        }
    }

    /// 새로고침이 성공했는데 값이 같아 쓰기 창구가 파일을 건드리지 않았으면, 위젯 "N분 전"이 방금 확인한 값을 낡았다고 말한다
    /// (근무 안 하는 사용자 — now-verify R4). 쓰기 창구는 generatedAt 을 뺀 값으로 비교한다(D-base).
    ///
    /// 기반 수정 요청(쓰기 창구의 touch, 또는 스냅샷의 옵셔널 refreshedAt 칸)이 들어오기 전까지의 우회:
    /// 디스크 스냅샷의 generatedAt 만 옮겨 다시 쓰고 위젯을 새로고침한다. 60초 넘게 낡았을 때만이라 새로고침 주기(60초)보다 잦지 않다.
    /// 세는 me(근무 중 · 시작 시각 있음)는 건드리지 않는다 — 누적이 generatedAt 기준이라 옮기면 그 사이 시간이 빠진다
    /// (그런 값은 새로고침마다 누적이 달라져 쓰기 창구가 이미 새로 썼다).
    private func touchWidgetSnapshot(at now: Date) {
        guard context.session.isSignedIn else { return }
        let url = context.storage.widgetSnapshotURL
        guard var snapshot = WidgetSnapshotCodec.read(from: url),
              now.timeIntervalSince(snapshot.generatedAt) >= Self.widgetTouchAgeSeconds else { return }
        if let me = snapshot.me, me.working, me.sessionStartedAt != nil { return }
        snapshot.generatedAt = now
        guard (try? WidgetSnapshotCodec.write(snapshot, to: url)) != nil else { return }
        context.session.reloadWidgetTimelines()
    }

    private func widgetTodoPreviews() -> [WidgetSnapshot.TodoPreview] {
        let rows = todoRows()
        return (rows.main + rows.old).prefix(Self.widgetTodoLimit).map {
            WidgetSnapshot.TodoPreview(id: $0.id.uuidString.lowercased(), title: $0.title, isCompleted: $0.isDone, carryOverDays: $0.carryOverDays)
        }
    }
}

extension NowStore {
    /// 〔1.0.23 · 사람 프로필 덧붙임 8〕 디렉터리(`app_user_directory`)만 받는다 — 1:1 머리에서 연 프로필이 '같은 그룹 아님'을 가리려는데
    /// 아직 못 받았을 때. 겹쳐 부르지 않는다. 함수가 없는 서버면 새로고침과 같게 빈 목록으로 '받음'이다.
    package func loadDirectory() {
        guard !isLoadingDirectory, context.session.isSignedIn else { return }
        let generation = context.generation
        isLoadingDirectory = true
        let service = context.service
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let rows = try await self.context.withMobileSessionRetry { session in
                    try await service.fetchPokeDirectory(accessToken: session.accessToken)
                }
                guard generation == self.context.generation else { return }
                self.adoptDirectory(rows)
            } catch {
                guard generation == self.context.generation else { return }
                if MobileDeviceRPC.isMissingFunction(error) {
                    self.adoptDirectory([])
                } else {
                    self.directoryFailedAt = self.context.clock.now()
                }
            }
            self.isLoadingDirectory = false
        }
    }

    private func adoptDirectory(_ rows: [PokeDirectoryRow]) {
        directory = rows
        hasLoadedDirectory = true
        directoryFailedAt = nil
        context.links.messages?.settleFocusNotices()
    }
}
