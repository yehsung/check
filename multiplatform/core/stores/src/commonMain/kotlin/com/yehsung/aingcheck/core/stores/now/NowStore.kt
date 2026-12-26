// 원본: Sources/CheckMobileKit/Now/NowStore.swift @ 1b8260d
package com.yehsung.aingcheck.core.stores.now

import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.Deferred
import com.yehsung.aingcheck.core.wire.models.GroupBoard
import com.yehsung.aingcheck.core.stores.groups.GroupPermissions
import com.yehsung.aingcheck.core.stores.notice.AppNoticeRules
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionPhase
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchGroupBoard
import com.yehsung.aingcheck.core.net.fetchMyWorkState
import com.yehsung.aingcheck.core.net.fetchOwnMembership
import com.yehsung.aingcheck.core.net.fetchPokeDirectory
import com.yehsung.aingcheck.core.net.fetchTeamStatuses
import com.yehsung.aingcheck.core.net.isMissingDeviceFunction
import com.yehsung.aingcheck.core.net.setTeamWeeklyGoal
import com.yehsung.aingcheck.core.net.updateGroup
import com.yehsung.aingcheck.core.rules.todo.TodoRules
import com.yehsung.aingcheck.core.rules.text.StatusMessage
import com.yehsung.aingcheck.core.session.SessionProfile
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.session.team.TeamJoinStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.SwiftStrings
import com.yehsung.aingcheck.core.stores.notice.AppNoticeStore
import com.yehsung.aingcheck.core.stores.now.todo.TodoListStore
import com.yehsung.aingcheck.core.stores.now.todo.TodoSync
import com.yehsung.aingcheck.core.stores.now.todo.TodoSyncCancellable
import com.yehsung.aingcheck.core.stores.now.todo.TodoSyncCoroutineScheduler
import com.yehsung.aingcheck.core.stores.now.todo.TodoSyncReason
import com.yehsung.aingcheck.core.stores.now.todo.TodoSyncScheduler
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.models.GroupBoardTeam
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.MyWorkState
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryRow
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import com.yehsung.aingcheck.core.wire.models.RingGoal
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalRules
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSource
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import kotlinx.coroutines.yield
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * 폰 근무(0.3.51 — Swift `NowStorePhoneWork.swift`, W2-f 몫)가 이 스토어에 붙는 문. 생존 신호의 간격·왕복은 그쪽이 정한다.
 * Swift 는 같은 클래스의 확장이라 `appDidBecomeActive` · 60초 주기 · `reset` 에서 바로 불렀다 — 여기서는 조립이 이 문을 잇는다.
 */
interface NowPhoneWorkLink {
    /** 앱이 앞으로 왔다(Swift `touchPhoneWorkIfNeeded(minimumInterval: phoneTouchOnActiveSeconds)`). */
    fun appDidBecomeActive()

    /** active 동안 60초 주기 — 폰이 연 근무일 때만 생존 신호(Swift `phoneTouchWhileActiveSeconds`). */
    fun periodicTick()

    /** 로그아웃(Swift `resetPhoneWork` 의 왕복 몫 — 값 칸은 이 스토어가 비운다). */
    fun reset()
}

/**
 * 위젯 스냅숏 쓰기(Swift `writeWidgetSnapshot` · `touchWidgetSnapshot` — 쓰는 주체는 지금 탭 하나, 쓰기 창구는 W2-f 위젯 갈래).
 * 이 스토어는 **언제** 쓸지만 알린다(로그아웃이면 부르지 않는다). 무엇을 쓸지는 이 스토어의 값([NowStore.myCard] · [NowStore.workingPeople] ·
 * 할 일 미리보기 [NowStore.widgetTodoPreviewRows] — 지금 계정 파일이 아니면 null 이라 그 칸을 건드리지 않는다)에서 그쪽이 만든다.
 * 위젯의 할 일 체크는 같은 파일([NowStore.todoStorage])을 [NowTodoFileAccess] 안에서 읽고-고치고-쓴다.
 */
interface NowWidgetSink {
    /** 받은 값으로 스냅숏을 고친다. `deferWhileRefreshing` 이면 [NowStore.shouldDeferWidgetWrite] 가 참일 때 미룬다. */
    fun write(deferWhileRefreshing: Boolean)

    /** 성공한 새로고침 뒤 generatedAt 만 옮긴다(값이 같아 쓰기 창구가 파일을 건드리지 않은 경우 — now-verify R4). */
    fun touch(at: SwiftDate)
}

/**
 * 지금 탭 스토어(SPEC-ios §3.2 · §4 스냅샷 쓰기).
 *
 * 자리 API: 생성(네트워크 없음) · [appDidBecomeActive] · [appDidEnterBackground] · [reset] · [badgeCount](0).
 *
 * 데이터(읽기 — 폰 금지 호출 없음, C§4 #13)
 * - 내 상태·우리 팀: `fetchOwnMembership` + `fetchTeamStatuses`(GET 넷)를 받아 **값으로만** 계산한다. 맥 스토어의 팀 상태 반영
 *   (세션 흡수 · 소유권 · 버려진 세션 마감)은 가져오지 않는다 — 그 경로가 근무 쓰기로 샌다(ios-inventory R2).
 * - 근무 시작·종료·생존 신호는 폰 근무 RPC 셋만(W2-f — [NowPhoneWorkLink]). E-1 은 읽기만 한다(C§3.2).
 * - 다른 팀: `app_user_directory` 의 근무 여부·센터만.
 * - 주간 목표 쓰기: `set_team_weekly_goal`(팀 전체 1인당 목표 — 팀원 누구나).
 *
 * 〔판 10 · WP-06〕 두 모드(WBS §1-1 · 계약 §13-6 A). 길은 새로고침마다 **그때 서버 문 모드**([isGroupMode])로 고른다.
 * - legacy: 위 판 9 길 그대로(멤버십 끼워 읽기 · 직접 GET 넷 · `set_team_weekly_goal`). 팀 없는 사람은 합류 카드 · 근무 단추 끔(A-14).
 * - group: 옛 팀 길을 **한 번도** 부르지 않는다. 소속은 세션 프로필(`team_mine` 합본 — 고른 그룹은 순위 탭과 함께 쓴다), 현황은 고른 그룹의
 *   `team_status_board`, 내 카드는 `my_work_state`(그룹과 무관 — 개인도 근무를 연다), 목표는 `team_update`(그룹장·부그룹장만). 함수가 없거나
 *   `not_enabled` 여도 옛 길로 접지 않는다(실패로 말한다). 고른 그룹이 바뀌거나 모드가 바뀌면 받아 둔 현황을 비우고 다시 읽는다.
 *
 * - 할 일: 엔진 [TodoListStore] · [TodoSync](core/stores …/now/todo)를 [NowTodoStorage] 의 파일로(위젯 동작과 같은 파일 · 같은 조정 — [NowTodoFileAccess]).
 *
 * 새로고침: active 진입 · 60초마다(active 동안, [runsPeriodicRefresh]) · 당겨서 · 탭 표시(30초 안에 받았으면 건너뜀). background 에서는 멈춘다.
 */
class NowStore(
    val context: SessionContext,
    parentScope: CoroutineScope,
    /** 할 일 파일 자리(조립이 앱 전용 폴더 · 파일 시스템을 넘긴다 — Swift `context.storage`). */
    val todoStorage: NowTodoStorage,
    /** 60초 주기는 실시간 러너가 벽시계 타이머를 쓰는 조립(프로덕션)에서만 켠다(Swift `context.realtime.runsTimers`). */
    private val runsPeriodicRefresh: Boolean = false,
    /** 타이머(60초 새로고침 · 5초 되돌리기 · 할 일 디바운스/주기). null = 이 스토어 스코프의 코루틴 타이머. 시험은 손으로 미는 것을 꽂는다. */
    timers: TodoSyncScheduler? = null,
    /**
     * 〔판 10 · WP-17〕 운영자 공지 카드(`app_notice_feed(p_platform)` — 지금 탭 맨 위, 가정 A-09)를 둘까. 폰 조립만 `'android'` 를 넘긴다 — 기본 null 은
     * 카드 · 요청이 없다(시험 · 다른 조립은 판 9 와 같은 호출).
     */
    noticePlatform: String? = null,
    /**
     * 〔판 14 · A48〕 내 주간 목표(`my_weekly_goal`). null = 이 조립은 모른다(시험 · 데스크톱 — 판 13 과 같은 호출). 폰 조립만 넘긴다:
     * false = 출시 빌드(스위치가 꺼져 있으면 지금과 같은 그림) · true = 디버그 빌드 '켠 뒤 미리 보기'.
     */
    weeklyGoalPreview: Boolean? = null,
    /** 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 마지막에 본 '지금' 파일. null = 이 조립은 모른다(Windows · 시험 — 판 21 과 같은 그림 · 같은 호출). */
    private val lastSeenStorage: NowLastSeenStorage? = null,
) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))
    private val timers: TodoSyncScheduler = timers ?: TodoSyncCoroutineScheduler(scope)

    /** 〔판 10 · WP-17〕 공지 카드(로그인 직후 · 앞으로 올 때 5분 스로틀 · `app_config`). [noticePlatform] 이 없으면 null. */
    val appNotice: AppNoticeStore? = noticePlatform?.let { AppNoticeStore(context, scope, it) }

    /** 〔판 14 · A48〕 내 주간 목표 한 벌(설정 화면이 같은 것을 쓴다 — 폰 조립이 `MeStore.weeklyGoal` 로 잇는다). [weeklyGoalPreview] 가 null 이면 없다. */
    val weeklyGoal: WeeklyGoalStore? = weeklyGoalPreview?.let { WeeklyGoalStore(context, scope, it) }

    // ---------------------------------------------------------------- 〔판 22〕 마지막에 본 '지금'(규칙은 NowLastSeen.kt 머리)

    /** 앞 실행이 남긴 값(만들 때 한 번 읽는다 — 첫 화면부터 그린다). 닫은 공지는 싣지 않는다. */
    private var storedLastSeen: NowLastSeen? by mutableStateOf(readLastSeen())

    private fun readLastSeen(): NowLastSeen? {
        val userID = context.keyValueStore.getString(SessionPrefsKeys.userID)
        val seen = NowLastSeenCodec.decode(lastSeenStorage?.read(), userID) ?: return null
        val notice = seen.notice ?: return seen
        val dismissed = AppNoticeRules.decodeDismissed(context.keyValueStore.getString(AppNoticeRules.dismissedKey(seen.userID)))
        return if (notice.id in dismissed) seen.copy(notice = null) else seen
    }

    /** 마지막에 본 '지금'(이 사람 것만). **화면만 읽는다.** 로그인한 사람이 다르면 언제나 null 이다. */
    val lastSeen: NowLastSeen?
        get() {
            val seen = storedLastSeen ?: return null
            val userID = context.sessionStore.userID ?: return seen
            return seen.takeIf { it.userID == userID }
        }

    /** 실행 중 화면('아잉체크') 대신 마지막 '지금'을 그리는가 — 로그인한 적이 있고 그 사람이 남긴 값이 있을 때만. */
    val showsLaunchLook: Boolean get() = lastSeen != null && context.sessionStore.phase == SessionPhase.Launching

    /** [집중] 단추가 서 있는가(저장할 때 묻는다). 조립이 메시지 스토어를 잇는다. */
    var focusShownSource: () -> Boolean = { true }

    var phoneWork: NowPhoneWorkLink? = null
    var widgetSink: NowWidgetSink? = null

    /** 메시지 탭이 차단해 숨긴 상대(Swift `context.links.messages?.hiddenBlockedPeerIDs`). 조립이 잇는다 — 명단은 이 사람의 상태메시지만 감춘다. */
    var hiddenPeerIDs: () -> Set<String> = { emptySet() }

    /** 나 탭 미션 조회가 아는 연속 근무일(Swift `context.links.me?.streakDays` @ 1ca907fa). 조립이 잇는다 — 안 이은 조립은 칩이 없다. */
    var streakDaysSource: () -> Long? = { null }

    /**
     * 집중 중인 사람(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" — iOS 1.0.17 `NowStore.focusedPeerIDs` 의
     * `context.links.messages?.focusedPeerIDs`). **출처는 메시지 스토어 한 곳**(`MessagesStore.focusedPeerIDs` — [보내기] 잠금 · 대화 목록 칩과 같은
     * 겹치기 · 같은 차단 거르기)이고 폰 조립이 그것을 그대로 잇는다. 안 이은 조립(데스크톱 · 시험)은 빈 집합 — 칩 없음.
     */
    var focusedPeerIDsSource: () -> Set<String> = { emptySet() }

    /**
     * 60초 새로고침 틱마다 한 번(판 7 — iOS 1.0.17 NowStore.armRefreshTimer 의 `context.links.messages?.refreshMyFocusModeIfFocused()` 자리).
     * 폰 조립이 메시지 스토어의 내 집중 다시 묻기를 잇는다(조건은 그쪽이 판정한다 — 켜짐으로 알고 메시지 화면(목록 · 대화)이 떠 있을 때만).
     * 메시지 화면에는 따로 도는 시계가 없어 이 틱에 기댄다. 안 이은 조립(데스크톱 · 시험)은 아무 일도 안 한다.
     */
    var onPeriodicTick: () -> Unit = {}

    /**
     * 전체 명부(`app_user_directory`)를 새로 받아 세운 뒤 한 번(판 7 — iOS 1.0.17 NowStore 의 `context.links.messages?.settleFocusNotices()` 자리).
     * 메시지의 상대 집중 판정은 이 명부가 이긴다 — 폰 조립이 서버 거절로 세운 '집중 중' 문구를 상태로 넘기는 일을 잇는다. 안 이은 조립(데스크톱 · 시험)은 아무 일도 안 한다.
     */
    var onDirectoryApplied: () -> Unit = {}

    /** 상태 카드의 연속 근무 칩(읽기만 — 새 서버 호출 없음). 나 탭 미션 조회가 앞에 올 때마다 탭과 무관하게 받아 둔 값이다. */
    val myStreakDays: Long? get() = streakDaysSource()

    // ---------------------------------------------------------------- 새 버전 안내(원본: Sources/CheckMobileKit/Now/NowStore.swift:115-116,232-248 @ 1a5eeca6)

    /** 닫은 최신 빌드. **앱 단위**다 — 계정이 바뀌어도 그 빌드는 또 안 알린다([reset] 이 비우지 않고 `SessionPrefsKeys.userScopedKeys` 에도 없다). */
    var dismissedUpdateBuild: Long? by mutableStateOf(context.keyValueStore.getLong(dismissedUpdateBuildKey))
        private set

    /** 최신 빌드는 실행 때 한 번 받는 값이다(`SessionStore.launch`). 상한을 넘겨 못 받은 실행에서는 안 보이고 다음 실행이 다시 본다. */
    val showsUpdateNotice: Boolean
        get() = NowUpdateNoticeRule.isVisible(context.sessionStore.latestBuild, context.appInfo.build, dismissedUpdateBuild)

    /** 지금 보이는 최신 빌드를 닫았다고 적는다. 최신 빌드를 모르면 아무것도 적지 않는다. */
    fun dismissUpdateNotice() {
        val latest = context.sessionStore.latestBuild ?: return
        dismissedUpdateBuild = latest
        context.keyValueStore.putLong(dismissedUpdateBuildKey, latest)
    }

    // ---------------------------------------------------------------- 팀 · 사람

    var membership: NowMembership? by mutableStateOf(null)
        private set

    /** 멤버십 조회가 "소속 없음"으로 확정됐다. */
    var hasNoTeam: Boolean by mutableStateOf(false)
        private set

    /** 방금 팀에 들어갔는데(합류·생성) 아직 소속을 못 읽었다 — 그 한 왕복 동안은 무소속 카드도, 실패 줄도 아니고 **스피너**다. */
    var isSettlingTeam: Boolean by mutableStateOf(false)
        private set

    /** 방금 만든 팀의 참여코드(맥 `createdTeamCode` — 공유 안내 카드). [확인]을 누르거나 로그아웃하면 비운다. */
    var createdTeamCode: String? by mutableStateOf(null)
        private set
    var teamMembers: List<TeamMemberStatus> by mutableStateOf(emptyList())
        private set

    /** 팀 상태를 받은 시각(null = 아직 못 받음). 끊김 판정도 이 시각에 한다([presenceJudgedAt]). */
    var teamFetchedAt: SwiftDate? by mutableStateOf(null)
        private set

    /** 받아 둔 팀 상태 뒤로 팀 상태 요청이 실패했다(오프라인 · 5xx). 이때만 끊김을 화면 시각으로 판정한다. */
    var teamStatusFailedSinceFetch: Boolean by mutableStateOf(false)
        private set

    /** 이 세대에서 새로고침이 한 번이라도 끝났다(성공 · 실패 무관). */
    var hasFinishedRefreshAttempt: Boolean by mutableStateOf(false)
        private set
    var directory: List<PokeDirectoryRow> by mutableStateOf(emptyList())
        private set
    var hasLoadedDirectory: Boolean by mutableStateOf(false)
        private set
    var isRefreshing: Boolean by mutableStateOf(false)
        private set

    /** 한 줄 안내(불러오기 실패). 받아 둔 값은 지우지 않는다. */
    var notice: String? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 〔판 10 · WP-13〕 그룹 화면 문이 닫힌 동안 받은 초대 링크(A-30)

    /** 문이 닫힌 동안(legacy) 연 초대 링크의 코드(정규화). 무소속이면 판 9 합류 카드에 채우고, 아니면 [inviteLinkNotice] 한 줄. */
    var inviteLinkCode: String? by mutableStateOf(null)
        private set

    /**
     * '곧 열려요' 한 줄 — 링크를 받았는데 합류 카드가 서지 않을 때(팀이 있다 · group 인데 그룹 화면 문만 닫혔다). 소속을 아직 모르면 띄우지 않는다
     * (곧 무소속 카드가 설 수도 있다 — 한 줄이 깜박였다 사라지지 않게). 뒤로 가거나 · 카드로 팀에 들거나 · 로그아웃하면 지운다.
     */
    val inviteLinkNotice: String?
        get() {
            if (inviteLinkCode == null || blocksWorkForNoTeam || isSettlingTeam) return null
            return if (membership != null || isGroupMode) NowText.inviteLinkSoon else null
        }
    var lastRefreshedAt: SwiftDate? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 폰 근무 값(왕복은 W2-f — Swift 는 이 클래스의 칸이다)

    /** 서버에 폰 근무 함수가 있다(PGRST202 를 받으면 이 세대 동안 false — 버튼을 숨긴다). */
    var phoneWorkAvailable: Boolean by mutableStateOf(true)
    var isWorkBusy: Boolean by mutableStateOf(false)
    /**
     * 근무 단추 아래 안내. 〔판 16 · 12-18 7번〕 세울 때의 근무 상태와 KST 날짜를 함께 기억해, 상태가 바뀌거나 날짜가 넘어가면 보이지 않는다
     * ([NowWorkNoticeRules] — 글로 상태를 고른다. 실패 글처럼 글로 못 고르면 [setWorkNotice] 로 상태를 준다).
     */
    var workNotice: String?
        get() {
            val text = workNoticeText ?: return null
            return text.takeIf { NowWorkNoticeRules.visible(workNoticeOpen, workNoticeDay, workNoticeSeenOpen, isMyWorkOpen, noticeDay()) }
        }
        set(value) = setWorkNotice(value, value?.let(NowWorkNoticeRules::expectedOpen))

    private var workNoticeText: String? by mutableStateOf(null)
    private var workNoticeOpen: Boolean? by mutableStateOf(null)
    private var workNoticeDay: String? by mutableStateOf(null)
    private var workNoticeSeenOpen: Boolean by mutableStateOf(false)

    /** 안내를 세운다 — [whileWorking] 은 이 글이 맞는 근무 상태(null = 가리지 않음). */
    fun setWorkNotice(text: String?, whileWorking: Boolean?) {
        workNoticeText = text
        workNoticeOpen = if (text == null) null else whileWorking
        workNoticeDay = if (text == null) null else noticeDay()
        workNoticeSeenOpen = isMyWorkOpen
    }

    private fun noticeDay(): String = com.yehsung.aingcheck.core.stores.messages.MessagesTime.localDate(
        context.clock.now().timeIntervalSince1970, com.yehsung.aingcheck.core.stores.messages.MessagesTime.kst,
    ).toString()

    /** 폰 RPC 가 알려 준 내 열린 세션. 근무 중이 아니면 null. */
    var phoneSession: NowPhoneSession? by mutableStateOf(null)

    /**
     * 〔판 14 · 아이폰 1.0.25 fc97437a 와 같은 규칙 · 대표 12-11 "근무시작 버튼을 눌러도 표시가 바로 안바뀌어"〕 누른 즉시 보이는 근무([NowPendingWork] —
     * 화면만의 기록, 서버에 싣지 않는다). 카드 · 단추 · 표정이 서버 답을 기다리지 않는다. 실패 · 거절이면 걷고, 서버가 받은 **뒤에** 떠난 새로고침이
     * 내 상태를 새로 받으면 걷는다(그 전에 떠난 새로고침이 누르기 전 값을 싣고 와도 뒤집히지 않는다).
     */
    var pendingWork: NowPendingWork? by mutableStateOf(null)
        private set

    /**
     * 〔판 23〕 서버가 받았지만 새로고침이 아직 못 따라온 앞선 누름 — 그 위에 새로 누른 동안만 든다. 새 누름이 실패하면 받은 값([myWork])이 아니라
     * 여기로 돌아간다: 시작을 받은 뒤 인터넷이 끊겨 새로고침을 못 했는데 [근무 종료]까지 실패하면, 열려 있는 근무가 '근무 안 함'이 됐다.
     */
    private var acceptedWork: NowPendingWork? by mutableStateOf(null)

    /** 내 상태를 서버에 물은 새로고침 수(요청을 보내기 직전에 +1). 누른 근무를 서버가 받은 뒤의 새로고침만 [pendingWork] 를 걷는다. */
    private var refreshStartSerial = 0

    // ---------------------------------------------------------------- 〔판 10 · WP-06〕 group 모드 값

    /** 내 근무(`my_work_state` — group 모드만 받는다). null = 아직 못 받음. */
    var myWork: MyWorkState? by mutableStateOf(null)
        private set

    /** [myWork] 를 받은 시각(이 기기 시계 — 숫자에 지역 경과를 더하는 기준). */
    var myWorkFetchedAt: SwiftDate? by mutableStateOf(null)
        private set

    /** 받아 둔 내 근무 뒤로 그 요청이 실패했다(끊김을 화면 시각으로 판정). */
    private var myWorkFailedSinceFetch: Boolean by mutableStateOf(false)

    /** 받아 둔 그룹 현황의 그룹 머리(인원 · 내 역할 · 서버 합 — 고른 그룹 카드). legacy · 개인이면 null. */
    var boardTeam: GroupBoardTeam? by mutableStateOf(null)
        private set

    /**
     * 받아 둔 현황([teamMembers] · [boardTeam])이 어느 그룹 것인가(group 모드 — 고른 그룹과 다르면 다시 읽는다). 화면은 고른 그룹 카드를 그릴 때
     * 이 값이 그 그룹일 때만 현황 숫자를 쓴다(칩을 막 바꾼 프레임에 앞 그룹 사람을 새 이름 아래 그리지 않게).
     */
    var boardGroupID: String? by mutableStateOf(null)
        private set

    /** 받아 둔 값을 어느 모드 길로 읽었나(null = 아직). 서버 문 모드와 다르면 비우고 다시 읽는다(켜는 날 · 되돌리는 날 — WBS §1-1). */
    private var loadedGroupMode: Boolean? = null

    // ---------------------------------------------------------------- 주간 목표

    var isSavingGoal: Boolean by mutableStateOf(false)
        private set
    var goalNotice: String? by mutableStateOf(null)
        private set

    /** 무소속 카드의 팀 합류·만들기(가입 화면과 같은 왕복·가드·문구 — W2-a `TeamJoinStore`). */
    val teamJoin: TeamJoinStore = TeamJoinStore(context)

    // ---------------------------------------------------------------- 할 일

    /**
     * 할 일 목록(파일 = `todos.<uid>.json`). 로그아웃이면 `todos.local.json` 을 가리키고 동기화하지 않는다.
     * 〔판 22〕 마지막 '지금'이 있으면 그 사람 파일로 시작한다(켜자마자 빈 목록을 먼저 보이지 않게 — 동기화는 로그인 뒤 [prepareTodos] 가 건다).
     */
    val todos: TodoListStore = TodoListStore(todoStorage.todoFilePath(storedLastSeen?.userID), todoStorage.files, clock = { context.clock.now().timeIntervalSince1970 })

    /** 엔진의 예약을 background 동안 막는 타이머(Swift `todoScheduler`). */
    val todoScheduler: NowPausableScheduler = NowPausableScheduler(this.timers)
    val todoSync: TodoSync = TodoSync(
        list = todos,
        transport = NowTodoSyncTransport(context),
        scheduler = todoScheduler,
        scope = scope,
        clock = { context.clock.now().timeIntervalSince1970 },
    )

    /** 눌러서 고치는 중인 줄(서버 병합 보호 대상). */
    var editingTodoID: String? by mutableStateOf(null)
        private set

    /** "삭제됨 · 되돌리기" 토스트가 떠 있는 줄(5초, 보호 대상). */
    var undoTodoID: String? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 내부

    var refreshTask: Job? = null
        private set
    private var refreshRerun = false
    private var refreshTimer: TodoSyncCancellable? = null
    private var undoTimer: TodoSyncCancellable? = null

    /** 목표를 저장할 때마다 +1. 그 전에 떠난 멤버십 조회가 옛 목표로 되돌리지 못하게 한다. */
    private var goalWriteSerial = 0

    /** 팀이 정해질 때마다 +1. 그 전에 떠난 멤버십 조회가 **"소속 없음"으로 되돌리지 못하게** 한다. */
    private var teamSettleSerial = 0
    var isActive: Boolean = false
        private set

    /** 실제로 돈 새로고침 횟수(시험). */
    var refreshCount: Int = 0
        private set

    init {
        todos.onLocalChange = { todoSync.noteLocalChange() }
        todos.syncProtectedIDs = { protectedTodoIDs }
        // 목록이 바뀔 때마다(사용자 · 동기화 병합 · 다시 읽기) 위젯 스냅숏을 고친다(Swift `observeTodos`).
        todos.onItemsChanged = { writeWidget(deferWhileRefreshing = true) }
        teamJoin.onTeamSettled = { adoptSettledTeam() }
        teamJoin.onTeamCreated = { code -> createdTeamCode = code }
        // 〔A48〕 설정에서 내 목표를 저장했다 — 고리는 상태로 다시 그려지고, 위젯 스냅숏은 여기서 고친다.
        weeklyGoal?.onChanged = { writeWidget(deferWhileRefreshing = false) }
        // 〔판 10 · WP-06〕 고른 그룹 · 모드가 바뀌면(지금 탭 칩 · 순위 탭 칩 · 실시간 'team' · 켜는 날) 받아 둔 현황을 그 그룹 것으로 바꾼다.
        // legacy 에서는 아무것도 하지 않는다(판 9 와 같은 요청 수).
        scope.launch { context.sessionStore.profileFlow.collect { profileDidChange(it) } }
    }

    /**
     * 무소속 카드에서 팀이 정해졌다. **역할·팀 상태는 서버에서 다시 읽는다**(join_team/create_team 은 역할을 돌려주지 않는다).
     * 그동안 무소속 카드는 내린다([isSettlingTeam] → 스피너). 재로그인은 요구하지 않는다.
     */
    private fun adoptSettledTeam() {
        // 〔WP-13〕 링크로 채운 코드는 다 썼다 — 팀이 생긴 뒤 '곧 열려요' 한 줄이 서지 않게.
        inviteLinkCode = null
        teamSettleSerial += 1
        isSettlingTeam = true
        hasNoTeam = false
        teamMembers = emptyList()
        teamFetchedAt = null
        teamStatusFailedSinceFetch = false
        refresh()
        // 팀 이름·역할은 다른 탭(나 탭 설정 · 머리)도 읽는다 — 로그인 직후와 같은 길로 한 번 채운다.
        scope.launch { context.sessionStore.refreshProfile() }
    }

    /**
     * 〔판 10 · WP-13〕 그룹 화면 문이 닫힌 동안(legacy) 초대 링크가 왔다(앱 모델 `openRoute` — A-30). 판 9 합류 카드의 코드 칸에 채운다(카드가 이미 떠 있어도
     * 칸이 따라온다 — 미리보기 `lookup_team_by_code` 는 칸이 부른다, 카드가 안 서면 부르지 않는다). 팀이 있으면 [inviteLinkNotice] 한 줄만 선다.
     */
    fun holdInviteLink(code: String) {
        inviteLinkCode = code
        teamJoin.form.prefillCode(code)
    }

    /** 참여코드 카드 [확인](맥 `dismissCreatedTeamCode`). */
    fun dismissCreatedTeamCode() {
        createdTeamCode = null
    }

    val badgeCount: Int get() = 0

    // ---------------------------------------------------------------- 수명

    fun appDidBecomeActive() {
        val userID = context.sessionStore.userID
        if (!context.sessionStore.isSignedIn || userID == null) return
        // 다른 사람의 값은 한 순간도 두지 않는다(로그아웃이 이미 지우지만 한 번 더).
        if (storedLastSeen?.let { it.userID != userID } == true) forgetLastSeen()
        isActive = true
        todoScheduler.resume()
        // 〔A48〕 앞으로 올 때 내 주간 목표를 한 번 다시 읽는다(스위치는 읽을 때마다 새로 본다 — 60초 틱에서는 안 읽는다).
        weeklyGoal?.markStale()
        // 새로고침을 먼저 띄운다 — 할 일 준비가 부르는 스냅샷 쓰기가 "응답을 기다리는 중"을 알아 낡은 팀 상태로 쓰지 않게.
        refresh()
        prepareTodos(userID)
        armRefreshTimer()
        // 앱이 앞으로 왔다 = 폰 근무의 생존 신호(근무 중이 아니어도 보낸다 — 응답이 출처와 자리비움 안내를 알려 준다).
        phoneWork?.appDidBecomeActive()
        // 〔WP-17〕 공지 카드 — 로그인 뒤 첫 활성화는 곧바로, 그 뒤는 5분 스로틀.
        appNotice?.appDidBecomeActive()
    }

    fun appDidEnterBackground() {
        isActive = false
        saveLastSeen()
        // 〔WP-13〕 '곧 열려요' 한 줄은 그 링크를 연 자리에서만 — 돌아왔을 때 남지 않게(칸에 채운 코드는 그대로).
        inviteLinkCode = null
        refreshTimer?.cancel()
        refreshTimer = null
        // 되돌리기 창은 닫는다(삭제는 이미 파일에 있다) — 돌아왔을 때 몇 시간 지난 토스트가 남지 않게.
        closeUndoWindow()
        // 고친 뒤 1.5초를 기다리던 변경은 지금 한 번 보낸다. 폰을 잠근 채 두면 다음 실행까지 맥에 닿지 않는다.
        if (context.sessionStore.isSignedIn && todoSync.userID != null && todos.pendingIDs.isNotEmpty()) {
            todoSync.requestSync(TodoSyncReason.edit)
        }
        todoScheduler.pause()
    }

    fun reset() {
        isActive = false
        storedLastSeen = null
        refreshTimer?.cancel()
        refreshTimer = null
        refreshRerun = false
        appNotice?.reset()
        weeklyGoal?.reset()
        membership = null
        hasNoTeam = false
        isSettlingTeam = false
        createdTeamCode = null
        teamSettleSerial += 1
        teamJoin.reset()
        teamMembers = emptyList()
        teamFetchedAt = null
        teamStatusFailedSinceFetch = false
        hasFinishedRefreshAttempt = false
        directory = emptyList()
        hasLoadedDirectory = false
        isRefreshing = false
        notice = null
        inviteLinkCode = null
        lastRefreshedAt = null
        isSavingGoal = false
        goalNotice = null
        clearGroupValues()
        loadedGroupMode = null
        resetPhoneWork()
        editingTodoID = null
        closeUndoWindow()
        todoScheduler.resume()
        // 앞 계정 목록을 메모리에 남기지 않는다. 파일은 지우지 않는다(아직 못 올린 변경 — 세션 스토어와 같은 관용).
        val localPath = todoStorage.todoFilePath(null)
        NowTodoFileAccess.coordinated(localPath) { todoSync.switchAccount(null, localPath) }
    }

    private fun resetPhoneWork() {
        phoneWork?.reset()
        phoneWorkAvailable = true
        isWorkBusy = false
        workNotice = null
        phoneSession = null
        pendingWork = null
        acceptedWork = null
    }

    /** 탭이 화면에 나타났다(할 일 동기화 · 오래됐으면 새로고침). 〔판 10〕 받아 둔 현황이 고른 그룹 것이 아니면 갓 받았어도 다시 읽는다. */
    fun tabDidAppear() {
        if (!isActive || !context.sessionStore.isSignedIn) return
        todoSync.requestSync(TodoSyncReason.boardOpened)
        if (refreshTask != null) return
        if (needsGroupReload(context.sessionStore.profile)) {
            refresh()
            return
        }
        val last = lastRefreshedAt
        if (last != null && context.clock.now().timeIntervalSince(last) < tabRefreshFreshSeconds) return
        refresh()
    }

    // ---------------------------------------------------------------- 〔판 10 · WP-06〕 두 모드 · 그룹 고르기

    /** 지금 서버 문 모드가 group 인가(새로고침 길 · 개인 근무 문 · 목표 권한이 이것 하나로 갈린다 — 클라 게이트 짝). 모르면 legacy. */
    val isGroupMode: Boolean get() = context.serverGate.state.isGroupMode

    /** 그룹 화면 문(`mode == group ∧ features.groups_ui`) — 칩 줄 · 고른 그룹 카드 · 개인 안내 카드. 닫혀 있으면 판 9 모습. */
    val groupsOpen: Boolean get() = context.serverGate.groupsOpen

    /** 대화방 문(위 + `features.team_chat`) — 칩의 안 읽은 수 · 카드 [대화방]. */
    val chatOpen: Boolean get() = context.serverGate.chatOpen

    /** 내 그룹(세션 프로필 — 처음 든 그룹 먼저). 칩 순서다. */
    val groups: List<GroupSummary> get() = context.sessionStore.profile?.groups.orEmpty()

    /** 고른 그룹(순위 탭과 같은 값). 개인 · 아직 모름이면 null. */
    val selectedGroup: GroupSummary? get() = context.sessionStore.profile?.selectedGroup

    /** 〔판 13 · 그룹 사진 #17〕 '근무 중' 첫 묶음 머리(고른 그룹 이름) 앞 표지 — 소속과 고른 그룹이 같을 때만(다르면 null · 첫 글자 네모). */
    val boardGroupPhotoPath: String? get() = selectedGroup?.takeIf { it.teamId == membership?.teamID }?.photoPath

    /** group 모드에서 소속을 읽었고 그룹이 없다(개인 — 목표 없는 카드 · 개인 안내 카드 · 근무는 연다). legacy 는 늘 false([hasNoTeam] 이 판 9 몫). */
    val isPersonal: Boolean
        get() {
            if (!isGroupMode) return false
            val profile = context.sessionStore.profile ?: return false
            return profile.groupsLoaded && profile.groups.isEmpty()
        }

    /** 칩으로 그룹을 고른다(내 목록에 있는 그룹만). 값의 주인은 세션이다 — 순위 탭 칩도 같은 값을 본다. 현황은 바뀐 고르기를 받아 다시 읽는다. */
    fun selectGroup(teamID: String): Boolean = context.sessionStore.selectGroup(teamID)

    /**
     * 메시지 근무 판정 재료(WP-11 이 쓴다): 받아 둔 현황에서 **근무가 보이는** 그룹원(나 포함)의 id. 보이기를 끈 사람 · 차단 사이 · 정지된 사람은 빠진다.
     * legacy 현황은 모두 보인다(판 9 — 줄이 있는 사람 전부).
     */
    val visibleBoardMemberIDs: Set<String> get() = teamMembers.filter { it.workVisible }.map { it.id }.toSet()

    /**
     * 〔WP-22 검토〕 받아 둔 현황의 **정지된 다른** 그룹원 id(board `suspended` — 계약 §13-7 11-26, 내 줄은 없다). 정지는 계정 전체라 다른 그룹에서도
     * 근무가 보이지 않는다 — 메시지 근무 판정은 이 사람들의 명부 근무 값(낡은 목록)을 '근무 안 함'으로 덮는다([workingPeople] 둘째 묶음과 같은 판단).
     */
    val suspendedBoardMemberIDs: Set<String> get() = teamMembers.filter { it.suspended }.map { it.id }.toSet()

    /** 받아 둔 값이 지금 모드 · 고른 그룹 것이 아니다(다시 읽어야 한다). legacy 로 읽은 값을 legacy 에서 보면 늘 false. */
    private fun needsGroupReload(profile: SessionProfile?): Boolean {
        val group = isGroupMode
        val loaded = loadedGroupMode ?: return false
        if (loaded != group) return true
        if (!group || profile == null || !profile.groupsLoaded) return false
        return profile.selectedGroupID != boardGroupID
    }

    /**
     * 세션 프로필이 바뀌었다(고르기 · 다시 읽기 · 로그인).
     * - 고른 그룹이 바뀌었으면 **도는 새로고침이 있어도 지금** 현황을 비우고 새 그룹을 기다린다 — 도는 바퀴가 받아 오는 앞 그룹 판은 그 바퀴가 버리고
     *   ([performGroupRefresh] ③), 한 바퀴 더 돈다. 모드가 바뀌었으면(켜는 날) 도는 바퀴 시작이 비운다.
     * - 고르기는 그대로인데 고른 그룹 줄이 바뀌었으면(`team_mine` 다시 읽기 · 실시간 team — 역할 · 목표 · 이름 · 운영자 관리) 소속 값을 따라 고친다
     *   (목표 연필 · 막대가 다음 새로고침까지 옛 역할 · 목표에 머물지 않게).
     */
    private fun profileDidChange(profile: SessionProfile?) {
        if (profile == null || !isActive || !context.sessionStore.isSignedIn) return
        if (!needsGroupReload(profile)) {
            if (isGroupMode && loadedGroupMode == true && profile.groupsLoaded && profile.userID == context.sessionStore.userID) {
                applyMembership(profile.selectedGroup, goalWriteSerial)
            }
            return
        }
        if (loadedGroupMode != isGroupMode) {
            if (refreshTask == null) clearForModeChange()
        } else {
            adoptSelection(profile)
        }
        refresh()
    }

    /** 지금 세션 프로필의 고른 그룹 id(그 계정 · 소속을 읽었을 때만 — 아니면 null). */
    private fun selectedGroupIDNow(userID: String): String? =
        context.sessionStore.profile?.takeIf { it.userID == userID && it.groupsLoaded }?.selectedGroupID

    /** 고른 그룹이 바뀌었다 — 내 카드(`my_work_state`)는 두고, 현황만 비워 그 그룹 것을 기다린다(앞 그룹 사람을 새 이름 아래 그리지 않게). */
    private fun adoptSelection(profile: SessionProfile) {
        membership = profile.selectedGroup?.let(::membershipOf)
        teamMembers = emptyList()
        teamFetchedAt = null
        teamStatusFailedSinceFetch = false
        boardTeam = null
        boardGroupID = profile.selectedGroupID
    }

    /** 모드가 바뀌었다(켜는 날 · 되돌리는 날) — 받아 둔 현황 · 소속 · 내 근무를 모두 비운다(WBS §1-1). */
    private fun clearForModeChange() {
        weeklyGoal?.reset()
        membership = null
        hasNoTeam = false
        isSettlingTeam = false
        teamMembers = emptyList()
        teamFetchedAt = null
        teamStatusFailedSinceFetch = false
        clearGroupValues()
        loadedGroupMode = null
    }

    private fun clearGroupValues() {
        myWork = null
        myWorkFetchedAt = null
        myWorkFailedSinceFetch = false
        boardTeam = null
        boardGroupID = null
    }

    /** 고른 그룹 한 줄 → 지금 탭 소속 값(이름이 비면 '이름 없는 그룹' · 목표가 비면 기본 · 모르는 역할 = 그룹원). */
    private fun membershipOf(group: GroupSummary): NowMembership = NowMembership(
        teamID = group.teamId,
        teamName = group.name?.takeIf { it.isNotEmpty() } ?: NowText.unnamedGroup,
        goalHours = (group.weeklyGoalHours ?: TeamWeeklyGoal.defaultGoalHours).toInt(),
        role = group.resolvedRole,
        adminManaged = group.adminManaged == true,
    )

    // ---------------------------------------------------------------- 새로고침

    /** 한 번에 하나만 돈다(도는 중이면 끝난 뒤 한 번 더). */
    fun refresh() {
        if (!context.sessionStore.isSignedIn) return
        if (refreshTask != null) {
            refreshRerun = true
            return
        }
        val job = scope.launch(start = CoroutineStart.LAZY) {
            do {
                refreshRerun = false
                performRefresh()
            } while (refreshRerun && context.sessionStore.isSignedIn)
            refreshTask = null
            isRefreshing = false
        }
        refreshTask = job
        job.start()
    }

    /** 당겨서 새로고침(끝날 때까지 기다린다). 할 일도 한 번 맞춘다. */
    suspend fun refreshNow() {
        if (context.sessionStore.isSignedIn && todoSync.userID != null) todoSync.requestSync(TodoSyncReason.periodic)
        refresh()
        refreshTask?.join()
    }

    private fun armRefreshTimer() {
        refreshTimer?.cancel()
        refreshTimer = null
        if (!runsPeriodicRefresh || !isActive) return
        refreshTimer = timers.schedule(refreshIntervalSeconds) {
            if (isActive) {
                refresh()
                // 내 집중(판 7): 켜짐으로 알고 메시지 화면(목록 · 대화)이 떠 있을 때만 다시 묻는다 — 맥에서 끈 집중을 메시지 화면에 머무는 동안
                // 따라잡는다(조건은 메시지 스토어가 판정한다 — 위 onPeriodicTick 머리말).
                onPeriodicTick()
                // 앱을 켜 둔 채 오래 두어도 확인 알림이 오지 않게 — 폰이 연 근무일 때만(간격은 그쪽이 정한다).
                if (phoneSession?.origin == NowWorkOrigin.phone) phoneWork?.periodicTick()
                armRefreshTimer()
            }
        }
    }

    private suspend fun performRefresh() {
        val ahead = firstReadAhead()
        try {
            performRefresh(ahead)
        } finally {
            ahead?.cancel()
        }
    }

    /**
     * 〔판 22〕 이번 실행의 첫 물음에서, 저장해 둔 구성으로 짐작해 소속보다 먼저 떠난 물음(그룹 현황 · 내 근무). 짐작이 틀리면 쓰지 않는다 — 그룹이 바뀌었으면
     * 그 현황만 다시 묻는다(그 밖에는 물음의 수가 그대로다).
     */
    private class ReadAhead(private val teamID: String?, private val board: Deferred<Result<Pair<GroupBoard?, SwiftDate>>>?, val work: Deferred<Result<MyWorkState?>>) {
        private var used = false

        /** 그 그룹 현황과 받은 시각(한 번만 — 다시 돌면 새로 묻는다). */
        fun board(team: String): Deferred<Result<Pair<GroupBoard?, SwiftDate>>>? = board?.takeIf { team == teamID && !used }?.also { used = true }

        fun cancel() {
            board?.cancel()
            work.cancel()
        }
    }

    private fun firstReadAhead(): ReadAhead? {
        if (hasFinishedRefreshAttempt || hasMyWorkAnswer || isSettlingTeam || !context.sessionStore.isSignedIn) return null
        val seen = lastSeen ?: return null
        val gate = context.serverGate.state
        // 옛 방식이라고 이미 들었으면 그룹 함수를 부르지 않는다.
        if ((gate.bootstrap != null || gate.release?.mode != null) && !gate.isGroupMode) return null
        val teamID = when (seen.layout) {
            NowLastSeen.GROUP -> seen.group?.id?.takeIf { it.isNotEmpty() }
            NowLastSeen.SOLO -> null
            else -> return null
        }
        val service = context.service
        fun <T> read(block: suspend () -> T): Deferred<Result<T>> = scope.async {
            try {
                Result.success(block())
            } catch (error: Throwable) {
                Result.failure(error)
            }
        }
        return ReadAhead(
            teamID,
            teamID?.let { team -> read { context.withSessionRetry { session -> service.fetchGroupBoard(session.accessToken, team) } to context.clock.now() } },
            read { context.withSessionRetry { session -> service.fetchMyWorkState(session.accessToken) } },
        )
    }

    private suspend fun performRefresh(ahead: ReadAhead?) {
        // 〔다음 판 · 대표 #d_mUEj7m41SJlX〕 서버 문 재확인이 돌고 있으면 끝난 뒤에 길을 고른다. 로그인 · 앞으로 올 때 새로고침이 재확인보다 먼저 떠서
        // 낡은 저장본(legacy — 저장본이 없으면 legacy)으로 옛 소속 읽기(memberships ⋈ teams)를 타, 켠 뒤 서버가 거절하고 '불러오지 못했어요'가
        // 잠깐 서던 경합(12-01 07:41 거절). 로그인 고리는 스토어를 먼저 깨우고 재확인을 뒤에 띄우므로 한 번 양보한 뒤 묻는다(초대 링크와 같은 갈고리).
        yield()
        context.sessionStore.pendingServerGateCheck?.join()
        val userID = context.sessionStore.userID
        if (!context.sessionStore.isSignedIn || userID == null) return
        val group = isGroupMode
        // 앞 값이 다른 모드 길로 읽은 것이면 섞지 않는다(켜는 날 · 되돌리는 날).
        if (loadedGroupMode != null && loadedGroupMode != group) clearForModeChange()
        // 〔판 14 · 누른 근무〕 이 새로고침의 번호(요청을 보내기 전) — 누른 근무를 서버가 받은 뒤의 번호여야 걷는다.
        refreshStartSerial += 1
        val serial = refreshStartSerial
        if (group) {
            performGroupRefresh(userID, serial, ahead)
            return
        }
        val generation = context.generation
        val goalSerial = goalWriteSerial
        val settleSerial = teamSettleSerial
        val service = context.service
        isRefreshing = true
        refreshCount += 1
        val failures = ArrayList<Throwable>()
        fun stillCurrent(): Boolean = generation == context.generation && context.sessionStore.userID == userID

        // ① 팀 소속(팀 id · 이름 · 1인당 목표)
        var teamID: String? = null
        try {
            val row = context.withSessionRetry { session -> service.fetchOwnMembership(session.accessToken, session.userID) }
            if (!stillCurrent()) return
            if (row != null) {
                var next = NowMembership(row.teamID, row.teamName, row.goalHours.toInt(), row.role)
                // 이 조회가 떠난 뒤 목표를 저장했다 — 조회가 싣고 온 옛 목표로 되돌리지 않는다.
                val current = membership
                if (goalSerial != goalWriteSerial && current != null && current.teamID == next.teamID) {
                    next = next.copy(goalHours = current.goalHours)
                }
                if (membership != next) membership = next
                hasNoTeam = false
                isSettlingTeam = false
                teamID = row.teamID
            } else if (settleSerial == teamSettleSerial) {
                membership = null
                hasNoTeam = true
                isSettlingTeam = false
                teamMembers = emptyList()
                teamFetchedAt = null
                teamStatusFailedSinceFetch = false
            }
            // 그 밖: 이 조회는 **합류가 끝나기 전에** 떠났다 — 싣고 온 "소속 없음"은 이미 지난 사실이라 되돌리지 않는다.
        } catch (error: Throwable) {
            if (!stillCurrent()) return
            failures += error
            teamID = membership?.teamID
        }

        // ② 전체 디렉터리(다른 팀의 근무 여부 · 센터). 함수가 없는 서버면 조용히 빈 목록.
        try {
            val rows = context.withSessionRetry { session -> service.fetchPokeDirectory(session.accessToken) }
            if (!stillCurrent()) return
            directory = rows
            hasLoadedDirectory = true
            onDirectoryApplied()
        } catch (error: Throwable) {
            if (!stillCurrent()) return
            if (isMissingDeviceFunction(error)) {
                directory = emptyList()
                hasLoadedDirectory = true
            } else {
                failures += error
            }
        }

        // ③ 우리 팀 상태(읽기 GET 넷 — 코어 서비스). 반영은 값으로만.
        val team = teamID
        if (team != null) {
            val now = context.clock.now()
            try {
                val statuses = context.withSessionRetry { session -> service.fetchTeamStatuses(session.accessToken, team, now) }
                if (!stillCurrent()) return
                teamMembers = statuses
                teamFetchedAt = now
                teamStatusFailedSinceFetch = false
                // legacy 는 내 카드가 팀 상태의 내 줄이다 — 이제 서버 값을 따른다.
                settlePendingWork(serial)
            } catch (error: Throwable) {
                if (!stillCurrent()) return
                failures += error
                if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) teamStatusFailedSinceFetch = true
            }
        }

        loadedGroupMode = false
        notice = notice(failures)
        hasFinishedRefreshAttempt = true
        val finishedAt = context.clock.now()
        if (failures.isEmpty()) lastRefreshedAt = finishedAt
        if (failures.isEmpty()) saveLastSeen()
        writeWidget(deferWhileRefreshing = false)
        if (failures.isEmpty()) widgetSink?.touch(finishedAt)
    }

    /**
     * 〔판 10 · WP-06〕 group 모드 새로고침(옛 팀 길 0회 — 멤버십 끼워 읽기 · `team_id=eq.` GET 넷 · 옛 팀 RPC 를 부르지 않는다).
     * ① 소속 = 세션 프로필(`team_mine`). 아직 모르면 로그인 직후 읽기를 기다리고, 그래도 모르면 한 번 읽는다.
     * ② 사람 목록(`app_user_directory` — group 에서는 내 그룹 사람만 온다, reach__peers) — 둘째 묶음 '내 다른 그룹'.
     * ③ 고른 그룹의 `team_status_board`. `not_member`(내보내짐 · 해산)면 소속을 다시 읽고, 고르기가 바뀌었으면 한 바퀴 더 돈다.
     * ④ 내 근무 `my_work_state`(그룹과 무관 — 개인도 받는다).
     * 함수 없음 · `not_enabled` · 모르는 status 는 실패로 말한다(group 에서는 옛 길로 접지 않는다 — WBS §1-1).
     *
     * 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 ② · ④는 소속을 기다리지 않고 ①과 **한꺼번에** 떠나고, 온 대로 담긴다(물음의 수는 그대로).
     */
    private suspend fun performGroupRefresh(userID: String, serial: Int, ahead: ReadAhead?) = coroutineScope {
        val generation = context.generation
        fun stillCurrent(): Boolean = generation == context.generation && context.sessionStore.userID == userID
        isRefreshing = true
        refreshCount += 1
        val directoryRead = async { readDirectory(::stillCurrent) }
        val workRead = async { readMyWork(serial, ahead, ::stillCurrent) }
        if (!readGroupThenSettle(userID, ahead, directoryRead, workRead, ::stillCurrent)) {
            // 그사이 로그인이 바뀌었다 — 남은 물음은 버린다.
            directoryRead.cancel()
            workRead.cancel()
        }
    }

    /** 한 물음의 끝: 안내에 셀 실패 · 답은 왔지만 못 쓰는 값. */
    private class ReadOutcome(val failure: Throwable? = null, val unanswered: Boolean = false)

    /** ② 사람 목록(내 다른 그룹 사람의 근무 여부). */
    private suspend fun readDirectory(stillCurrent: () -> Boolean): ReadOutcome {
        val service = context.service
        try {
            val rows = context.withSessionRetry { session -> service.fetchPokeDirectory(session.accessToken) }
            if (!stillCurrent()) return ReadOutcome()
            directory = rows
            hasLoadedDirectory = true
            onDirectoryApplied()
        } catch (error: Throwable) {
            return ReadOutcome(error)
        }
        return ReadOutcome()
    }

    /** ④ 내 근무(그룹과 무관). */
    private suspend fun readMyWork(serial: Int, ahead: ReadAhead?, stillCurrent: () -> Boolean): ReadOutcome {
        val service = context.service
        try {
            val state = if (ahead != null) {
                ahead.work.await().getOrThrow()
            } else {
                context.withSessionRetry { session -> service.fetchMyWorkState(session.accessToken) }
            }
            if (!stillCurrent()) return ReadOutcome()
            if (state != null && RPCStatus.isOK(state.status)) {
                myWork = state
                myWorkFetchedAt = context.clock.now()
                myWorkFailedSinceFetch = false
                // group 의 내 카드는 `my_work_state` — 이제 서버 값을 따른다.
                settlePendingWork(serial)
                return ReadOutcome()
            }
            myWorkFailedSinceFetch = true
            return ReadOutcome(unanswered = true)
        } catch (error: Throwable) {
            if (stillCurrent() && AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) myWorkFailedSinceFetch = true
            return ReadOutcome(error)
        }
    }

    /** ① 소속 → ③ 현황 → (② · ④ 가 끝나기를 기다려) ⑤ 내 목표 → 마무리. 그사이 로그인이 바뀌었으면 false. */
    private suspend fun readGroupThenSettle(
        userID: String,
        ahead: ReadAhead?,
        directoryRead: Deferred<ReadOutcome>,
        workRead: Deferred<ReadOutcome>,
        stillCurrent: () -> Boolean,
    ): Boolean {
        val goalSerial = goalWriteSerial
        val service = context.service
        val failures = ArrayList<Throwable>()
        var unanswered = false

        // ① 소속(세션 프로필 — 그룹 스토어 · 세션이 team_mine 으로 채운다).
        var profile = context.sessionStore.profile?.takeIf { it.userID == userID }
        if (profile?.groupsLoaded != true) {
            context.sessionStore.pendingProfileRefresh?.join()
            profile = context.sessionStore.profile?.takeIf { it.userID == userID }
            if (profile?.groupsLoaded != true) {
                context.sessionStore.refreshProfile()
                profile = context.sessionStore.profile?.takeIf { it.userID == userID }
            }
            if (!stillCurrent()) return false
        }
        val groupsKnown = profile?.groupsLoaded == true
        var selected = if (groupsKnown) profile?.selectedGroup else null
        if (!groupsKnown) unanswered = true
        hasNoTeam = false
        isSettlingTeam = false
        if (groupsKnown) applyMembership(selected, goalSerial)

        // ③ 고른 그룹 현황.
        if (groupsKnown) {
            // 사람 목록을 받는 사이 칩이 바뀌었을 수 있다(지금 탭 · 순위 탭) — 지금 고르기로 읽는다.
            val latest = context.sessionStore.profile?.takeIf { it.userID == userID && it.groupsLoaded }
            if (latest != null && latest.selectedGroupID != selected?.teamId) {
                selected = latest.selectedGroup
                applyMembership(selected, goalSerial)
            }
            var team = selected?.teamId
            if (team == null) {
                // 개인: 현황이 없다(지금 근무 중은 사람 목록만 — 개인에게는 비어 온다).
                teamMembers = emptyList()
                teamFetchedAt = null
                teamStatusFailedSinceFetch = false
                boardTeam = null
                boardGroupID = null
            }
            var hops = 0
            while (team != null && hops++ < MAX_BOARD_HOPS) {
                val target: String = team
                boardGroupID = target
                try {
                    val early = ahead?.board(target)
                    val (board, fetchedAt) = if (early != null) {
                        early.await().getOrThrow()
                    } else {
                        context.withSessionRetry { session -> service.fetchGroupBoard(session.accessToken, target) } to context.clock.now()
                    }
                    if (!stillCurrent()) return false
                    // 받는 사이 칩이 다른 그룹으로 갔다 — 이 판은 버린다(바뀐 그룹 이름 아래 앞 그룹 사람을 그리지 않게). 고르기가 이미 현황을 비웠고,
                    // 끝에서(또는 고르기가 건 다음 바퀴가) 새 그룹을 읽는다.
                    if (selectedGroupIDNow(userID) != target) break
                    when {
                        board == null -> {
                            unanswered = true
                            teamStatusFailedSinceFetch = true
                        }
                        RPCStatus.isOK(board.status) -> {
                            // 〔WP-22〕 정지된 다른 그룹원은 근무 칸 없이(내 줄은 그대로) — 근무 중 수 · 평균 · 메시지 근무 판정 · 위젯이 모두 이 값을 본다.
                            teamMembers = NowBoardAdapter.members(board, fetchedAt, userID)
                            teamFetchedAt = fetchedAt
                            teamStatusFailedSinceFetch = false
                            boardTeam = board.team
                        }
                        board.status == RPCStatus.notMember -> {
                            // 내보내짐 · 해산 · 나감 — 소속을 다시 읽는다(고른 그룹은 세션이 첫 그룹 · 개인으로 바꾼다). 앞 그룹 사람은 내린다.
                            teamMembers = emptyList()
                            teamFetchedAt = null
                            boardTeam = null
                            context.sessionStore.refreshProfile()
                            if (!stillCurrent()) return false
                            val next = context.sessionStore.profile?.takeIf { it.userID == userID }?.selectedGroup
                            if (next?.teamId != target) {
                                selected = next
                                applyMembership(next, goalSerial)
                                team = next?.teamId
                                if (team == null) boardGroupID = null
                                continue
                            }
                            unanswered = true
                        }
                        else -> {
                            unanswered = true
                            teamStatusFailedSinceFetch = true
                        }
                    }
                } catch (error: Throwable) {
                    if (!stillCurrent()) return false
                    failures += error
                    if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) teamStatusFailedSinceFetch = true
                }
                break
            }
        }

        // ② · ④ 는 위에서 먼저 떠났고 온 대로 이미 담겼다 — 여기서는 끝나기만 기다린다.
        for (read in listOf(directoryRead, workRead)) {
            val outcome = read.await()
            outcome.failure?.let { failures += it }
            if (outcome.unanswered) unanswered = true
        }
        if (!stillCurrent()) return false

        // ⑤ 〔판 14 · A48〕 내 주간 목표 — 처음 · 앞으로 올 때 · 고른 그룹이 바뀌었을 때만(60초 틱마다는 안 읽는다). 실패는 조용히 지금 규칙.
        weeklyGoal?.let { goal ->
            val teamID = membership?.teamID
            if (goal.needsLoad(teamID)) {
                goal.load(teamID)
                if (!stillCurrent()) return false
            }
        }

        loadedGroupMode = true
        notice = notice(failures) ?: (if (unanswered) NowText.loadFailed else null)
        hasFinishedRefreshAttempt = true
        val finishedAt = context.clock.now()
        val clean = failures.isEmpty() && !unanswered
        if (clean) lastRefreshedAt = finishedAt
        if (clean) saveLastSeen()
        // 도는 동안 고르기가 바뀌었다(칩 · 순위 탭) — 끝난 뒤 한 바퀴 더(그 사이 온 프로필 신호는 도는 중이라 건너뛰었다).
        val now = context.sessionStore.profile?.takeIf { it.userID == userID }
        if (now?.groupsLoaded == true && now.selectedGroupID != boardGroupID) {
            adoptSelection(now)
            refreshRerun = true
        }
        writeWidget(deferWhileRefreshing = false)
        if (clean) widgetSink?.touch(finishedAt)
        return true
    }

    /** group 모드 소속 값을 고른 그룹으로 맞춘다(이 조회가 떠난 뒤 목표를 저장했으면 저장한 목표를 지킨다). 개인이면 null. */
    private fun applyMembership(selected: GroupSummary?, goalSerial: Int) {
        if (selected == null) {
            membership = null
            return
        }
        var next = membershipOf(selected)
        val current = membership
        if (goalSerial != goalWriteSerial && current != null && current.teamID == next.teamID) next = next.copy(goalHours = current.goalHours)
        if (membership != next) membership = next
    }

    // ---------------------------------------------------------------- 주간 목표

    val goalHours: Int get() = membership?.goalHours ?: TeamWeeklyGoal.defaultGoalHours.toInt()

    /**
     * 〔판 14 · A48〕 group 모드 고리 목표(표는 [WeeklyGoalRules.ringGoal]). 내 주간 목표를 모르는 조립 · 못 받음 · 스위치 꺼짐(출시 빌드)은
     * 지금 규칙 — 고른 그룹 1인당 목표, 개인이면 없음.
     */
    val ringGoal: RingGoal
        get() = WeeklyGoalRules.ringGoal(weeklyGoal?.goal, weeklyGoal?.preview == true, membership?.goalHours)

    /** 고리가 내 목표인가(머리글 "내 목표 · 주 N시간" · 그룹 목표 연필 숨김). legacy 는 늘 false. */
    val ringIsPersonal: Boolean get() = isGroupMode && ringGoal.source == WeeklyGoalSource.Personal

    /** '지금' 탭 목표 연필 — 그룹 목표를 고치는 자리라 고리가 내 목표면 숨긴다(내 목표는 설정 > 내 주간 목표). */
    val showsGoalEdit: Boolean get() = canEditGoal && !ringIsPersonal

    /**
     * 상태 카드 목표 머리글(group · 목표 있는 카드만). 내 목표 "내 목표 · 주 30시간" · 그룹 목표는 지금 글 "주말 스터디 목표 · 1인당 주 20시간"
     * (소속을 아직 모르면 없음).
     */
    fun goalCaption(card: NowMyCard?): String? {
        if (card?.hasGoal != true) return null
        if (ringIsPersonal) return WeeklyGoalText.personalCaption(card.goalHours)
        return membership?.let { NowText.groupGoalCaption(it.teamName, it.goalHours) }
    }

    /**
     * 목표 연필을 세울까. legacy: 소속이 있으면 누구나(판 9 — `set_team_weekly_goal`). 〔판 10〕 group: 고른 그룹의 그룹장·부그룹장이고
     * 운영자 관리 그룹이 아니고 정지가 아닐 때만(PR-04 · B안 — 개인은 목표가 없다 · 정지는 WP-08 역할표처럼 관리 입구를 숨긴다, 서버도 `suspended` 로 거절).
     */
    val canEditGoal: Boolean
        get() {
            val current = membership ?: return false
            if (!isGroupMode) return true
            return GroupRole.canEditGoal(current.role) && !current.adminManaged && !context.serverGate.isSuspended
        }

    /** 팀 1인당 주간 목표 저장(1~168). 성공하면 true, 실패하면 문구를 남기고 false. 〔판 10〕 group 은 `team_update`([saveGroupGoal]). */
    suspend fun saveGoal(hours: Int): Boolean = outlivingTheScreen { saveGoalToEnd(hours) }

    private suspend fun saveGoalToEnd(hours: Int): Boolean {
        if (hours !in goalRange || isSavingGoal || !context.sessionStore.isSignedIn || membership == null) return false
        if (isGroupMode) return saveGroupGoal(hours)
        isSavingGoal = true
        goalNotice = null
        val generation = context.generation
        try {
            val service = context.service
            return try {
                val saved = context.withSessionRetry { session -> service.setTeamWeeklyGoal(session.accessToken, hours.toLong()) }
                if (generation != context.generation) return false
                goalWriteSerial += 1
                membership?.let { membership = it.copy(goalHours = saved.toInt()) }
                writeWidget(deferWhileRefreshing = true)
                true
            } catch (error: Throwable) {
                if (generation != context.generation) return false
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return false
                goalNotice = if (AuthErrorRules.isTransport(error)) SessionText.network else AuthErrorRules.message(error, NowText.goalFailed)
                false
            }
        } finally {
            if (generation == context.generation) isSavingGoal = false
        }
    }

    /**
     * 〔판 10 · WP-06〕 그룹 목표 저장 — `team_update(p_team_id, {"weekly_goal_hours":N})`(계약 §3-3 · §3-2). 그룹장·부그룹장만, 운영자 관리 그룹은 못 바꾼다.
     * 성공하면 소속을 다시 읽는다(목표의 주인은 `team_mine` 이다 — 다음 새로고침이 옛 목표로 되돌리지 않게 기다린다). `forbidden` 이면 실패 줄 +
     * 소속 다시 읽기(역할이 바뀌었을 수 있다). 함수 없음 · 그 밖 status 는 일반 실패 줄. 옛 `set_team_weekly_goal` 로 내려가지 않는다.
     */
    private suspend fun saveGroupGoal(hours: Int): Boolean {
        val current = membership ?: return false
        if (!canEditGoal) {
            goalNotice = NowText.goalForbidden
            return false
        }
        isSavingGoal = true
        goalNotice = null
        val generation = context.generation
        try {
            val service = context.service
            val response = try {
                context.withSessionRetry { session -> service.updateGroup(session.accessToken, current.teamID, GroupPatch(weeklyGoalHours = hours.toLong())) }
            } catch (error: Throwable) {
                if (generation != context.generation) return false
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return false
                goalNotice = if (AuthErrorRules.isTransport(error)) SessionText.network else AuthErrorRules.message(error, NowText.goalFailed)
                return false
            }
            if (generation != context.generation) return false
            when {
                response != null && RPCStatus.isOK(response.status) -> {
                    goalWriteSerial += 1
                    val saved = (response.team?.weeklyGoalHours ?: hours.toLong()).toInt()
                    membership?.takeIf { it.teamID == current.teamID }?.let { membership = it.copy(goalHours = saved) }
                    context.sessionStore.refreshProfile()
                    if (generation != context.generation) return false
                    writeWidget(deferWhileRefreshing = true)
                    return true
                }
                response?.status == RPCStatus.forbidden -> {
                    goalNotice = NowText.goalForbidden
                    context.sessionStore.refreshProfile()
                    return false
                }
                else -> {
                    goalNotice = NowText.goalFailed
                    return false
                }
            }
        } finally {
            if (generation == context.generation) isSavingGoal = false
        }
    }

    fun clearGoalNotice() {
        goalNotice = null
    }

    // ---------------------------------------------------------------- 파생 값

    val hasLoadedTeam: Boolean get() = teamFetchedAt != null

    /**
     * '지금 근무 중' 둘째 묶음(다른 팀 · 내 다른 그룹)을 가를 만큼 받았나 — [workingPeople] 과 위젯 싱크가 **같은 값**을 본다.
     * 판 9: 팀 상태를 받았거나 소속 없음 확정. 〔판 10 · WP-15〕 group 개인: 이 모드로 한 바퀴 돈 뒤 — 개인은 현황이 없어 [hasLoadedTeam] 이 늘
     * false 라, 이 갈래가 없으면 위젯 근무 중 목록이 한 번도 안 쓰인다(followups WP-15 ②). legacy 는 [isPersonal] 이 늘 false — 판 9 식 그대로.
     */
    val hasLoadedWorkingPeople: Boolean get() = hasLoadedTeam || hasNoTeam || (isPersonal && loadedGroupMode == true)

    val teamLoadState: NowLoadState
        get() {
            if (isSettlingTeam) return NowLoadState.loading
            if (hasNoTeam || hasLoadedTeam) return NowLoadState.loaded
            return if (hasFinishedRefreshAttempt) NowLoadState.failed else NowLoadState.loading
        }

    /** "지금 근무 중" 자리. 소속이 없으면 디렉터리가 전부라 디렉터리를 받아야 받음 — 못 받았는데 "근무 중인 사람이 없어요"라고 하지 않는다. */
    val workingLoadState: NowLoadState
        get() {
            if (isSettlingTeam) return NowLoadState.loading
            if (hasLoadedTeam || (hasNoTeam && hasLoadedDirectory) || (isPersonal && loadedGroupMode == true && hasLoadedDirectory)) return NowLoadState.loaded
            return if (hasFinishedRefreshAttempt) NowLoadState.failed else NowLoadState.loading
        }

    /** 〔판 10〕 내 카드 자리(group — `my_work_state` 기준: 받았으면 loaded · 한 번이라도 끝났는데 못 받았으면 failed). legacy 는 [teamLoadState]. */
    val myCardLoadState: NowLoadState
        get() {
            if (!isGroupMode) return teamLoadState
            if (myWork != null) return NowLoadState.loaded
            return if (hasFinishedRefreshAttempt) NowLoadState.failed else NowLoadState.loading
        }

    /**
     * 무소속이라 근무를 막는가 — **legacy 만**(판 9 합류 카드 · 꺼진 근무 단추, A-14). 〔판 10〕 group 은 개인도 근무를 연다(GR-02). 짝 게이트의 한 문:
     * 스토어 쪽(`PhoneWorkController.showsDisabledWorkControlForNoTeam`)과 화면 쪽(지금 탭 무소속 갈래 · 단추 enabled · 안내 줄)이 이 값 하나를 본다.
     */
    val blocksWorkForNoTeam: Boolean get() = hasNoTeam && !isGroupMode

    /** 〔판 10〕 내 근무를 받았다(group — 근무 단추를 세울 재료). legacy 는 팀 상태를 받았는가. */
    val hasLoadedMyWork: Boolean get() = if (isGroupMode) myWork != null else hasLoadedTeam

    /**
     * 〔판 22〕 서버가 **이번 실행에서** 내 근무를 답했다. 그 전에는 근무 단추가 안 눌린다 — 다른 기기에서 시작한 근무를 또 시작하지 않게(화면의 꺼진 단추와
     * `PhoneWorkController.clockIn` · `clockOut` 이 같은 값을 본다). legacy 는 소속도 있어야 한다.
     */
    val hasMyWorkAnswer: Boolean
        get() = if (isGroupMode) hasLoadedMyWork else !hasNoTeam && !isSettlingTeam && membership != null && hasLoadedTeam

    /** 지금 근무 중인가(카드와 같은 값 — legacy: 팀 상태의 내 줄 · group: `my_work_state`). */
    val isMyWorkOpen: Boolean
        get() {
            pendingWork?.let { return it.working }
            return serverSaysWorking
        }

    /**
     * 〔판 16 · 13번〕 근무가 저절로 끝났으면 '언제 · 왜' 한 줄(근무 단추 아래). 근무 중(누른 근무 포함)이면 없다 — 다시 시작하면 사라지고,
     * 서버가 null 을 주면(12시간 · 손으로 끝냄) 사라진다. 시각을 못 읽으면 그리지 않는다(시각 없는 '자동 종료'는 말하지 않는다).
     */
    val autoEndLine: String?
        get() {
            if (isMyWorkOpen) return null
            val last = myWork?.lastAutoEnd ?: return null
            val reason = last.reason?.takeIf { it.isNotBlank() } ?: return null
            val at = last.endedAt?.let(com.yehsung.aingcheck.core.wire.SwiftISO8601::parse) ?: return null
            return NowText.autoEnded(reason, NowFormat.clockTime(at))
        }

    /** 받은 값만 볼 때 근무 중인가([isMyWorkOpen] 에서 누른 근무를 뺀 것). */
    private val serverSaysWorking: Boolean
        get() {
            if (isGroupMode) return myWork?.let(NowBoardAdapter::isWorking) == true
            return myStatus?.status == WorkStatus.working
        }

    /** 내 열린 세션 id(소문자 — 종료 본문 · 생존 신호 비교). legacy: 팀 상태의 열린 행 · group: `my_work_state.open_session.id`. */
    val myOpenSessionID: String?
        get() {
            if (isGroupMode) return myWork?.takeIf(NowBoardAdapter::isWorking)?.openSession?.id?.lowercase()
            val me = myStatus
            return (me?.openSession?.id ?: me?.activeSessionID)?.lowercase()
        }

    /** 내 열린 근무의 출처(버튼 아래 안내 · 종료 확인). legacy: [workOrigin] · group: `open_session.source`. */
    val myWorkOrigin: NowWorkOrigin
        get() {
            pendingWork?.let { pending ->
                if (!pending.working) return NowWorkOrigin.unknown
                if (!serverSaysWorking) return pending.origin
            }
            if (isGroupMode) {
                val state = myWork ?: return NowWorkOrigin.unknown
                return if (NowBoardAdapter.isWorking(state)) NowWorkOrigin.fromServer(state.openSession?.source) else NowWorkOrigin.unknown
            }
            return myStatus?.let(::workOrigin) ?: NowWorkOrigin.unknown
        }

    // ---------------------------------------------------------------- 〔판 14〕 누른 근무

    /**
     * 누르는 순간(폰 근무 왕복 — [com.yehsung.aingcheck.core.stores.now.NowPhoneWorkLink] 쪽이 부른다): 카드 · 단추 · 표정을 바로 바꾼다.
     * 출처는 서버 값이 오면 카드가 말할 것과 같게(폰이 연 근무 = '폰에서 근무 중' — 글이 두 번 바뀌지 않게).
     */
    fun beginPendingWork(working: Boolean) {
        val origin = if (working) phoneSession?.origin ?: NowWorkOrigin.phone else NowWorkOrigin.unknown
        pendingWork?.takeIf { it.confirmedAfterRefresh != null }?.let { acceptedWork = it }
        pendingWork = NowPendingWork(working, context.clock.now(), origin)
    }

    /** 서버가 누른 대로 받았다(출처는 서버가 알려 준 것). 이 뒤에 떠나는 새로고침이 내 상태를 새로 받으면 걷힌다. */
    fun confirmPendingWork(origin: NowWorkOrigin? = null) {
        val pending = pendingWork ?: return
        pendingWork = pending.copy(
            origin = if (pending.working && origin != null && origin != NowWorkOrigin.unknown) origin else pending.origin,
            confirmedAfterRefresh = refreshStartSerial,
        )
        acceptedWork = null
        // 곧바로 앱을 꺼도 다음에 이 상태가 먼저 보이게.
        saveLastSeen()
        // 위젯은 서버가 받은 뒤에야 바뀐다([widgetCard]) — 뒤따르는 새로고침을 기다리지 않고 지금 쓴다(바로 홈으로 나가도 맞게).
        writeWidget(deferWhileRefreshing = false)
    }

    /** 서버가 실패 · 거절했다 — 누르기 전으로 되돌린다(앞서 서버가 받은 누름이 있으면 그것으로). */
    fun dropPendingWork() {
        pendingWork = acceptedWork
        acceptedWork = null
    }

    /** 새로고침이 내 상태를 서버에서 새로 받았다: 누른 근무를 서버가 받은 뒤에 떠난 새로고침이면 걷는다(이제 카드는 서버 값). */
    private fun settlePendingWork(refreshSerial: Int) {
        acceptedWork?.confirmedAfterRefresh?.let { if (refreshSerial > it) acceptedWork = null }
        val after = pendingWork?.confirmedAfterRefresh ?: return
        if (refreshSerial > after) pendingWork = null
    }

    /**
     * 신호 끊김(stale) 판정 시각. 받은 팀 상태는 **받은 시각에 판정하고 다음 응답까지 그 판정을 유지**한다(now-verify R1 · R2).
     * 그 뒤 팀 상태 요청이 **실패**했으면 화면 시각으로 판정한다.
     */
    fun presenceJudgedAt(now: SwiftDate): SwiftDate {
        val fetchedAt = teamFetchedAt
        if (fetchedAt == null || teamStatusFailedSinceFetch) return now
        return minOf(now, fetchedAt)
    }

    val myStatus: TeamMemberStatus?
        get() {
            val id = context.sessionStore.userID ?: return null
            return teamMembers.firstOrNull { it.id == id }
        }

    /** 내 열린 근무의 출처(Swift `NowStorePhoneWork.workOrigin(of:)` — 이 스토어의 칸만 읽는 순수 판정). */
    fun workOrigin(me: TeamMemberStatus): NowWorkOrigin {
        if (me.status != WorkStatus.working) return NowWorkOrigin.unknown
        if (!phoneWorkAvailable) return NowWorkOrigin.mac
        val session = phoneSession ?: return NowWorkOrigin.unknown
        val open = (me.openSession?.id ?: me.activeSessionID)?.lowercase() ?: return NowWorkOrigin.unknown
        return if (open == session.id) session.origin else NowWorkOrigin.unknown
    }

    /**
     * 내 상태 카드(팀 상태를 한 번이라도 받았을 때만). 〔판 10〕 group: `my_work_state` 를 받았을 때만(그룹과 무관) — 목표는 고른 그룹의 1인당 목표,
     * 개인은 목표 없는 카드(PR-04). 이어서 기록한 세션도 서버가 옛 started_at 을 주므로 경과가 처음 시작부터 흐른다.
     */
    fun myCard(now: SwiftDate): NowMyCard? = myCard(now, beforeRefreshEnds = false)

    /**
     * 〔판 23〕 위젯에 실을 내 카드 — 누른 근무는 **서버가 받은 뒤에만** 얹는다. 답을 기다리는 사이 할 일 체크 같은 다른 일로 스냅숏을 쓰면 아직 모르는
     * '근무 중'이 실리고, 시작이 실패한 채 앱이 뒤로 가거나 죽으면 위젯이 하지도 않은 근무를 계속 센다(끝내기 실패는 반대로 '근무 안 함').
     */
    fun widgetCard(now: SwiftDate): NowMyCard? = acceptedCard(now, beforeRefreshEnds = false)

    /** 앱 밖에 남기는 내 카드(위젯 · 마지막에 본 '지금') — 답을 기다리는 누른 근무를 뺀 것. 서버가 받은 누른 근무는 새로고침 전이라도 들어간다. */
    private fun acceptedCard(now: SwiftDate, beforeRefreshEnds: Boolean): NowMyCard? {
        val pending = pendingWork
        return if (pending != null && pending.confirmedAfterRefresh == null) cardBeforePress(now, beforeRefreshEnds) else myCard(now, beforeRefreshEnds)
    }

    /** [beforeRefreshEnds] = 이번 실행의 첫 새로고침이 끝나기 전이라도 내 근무 답이 왔으면(지금 탭 화면만 — [workLook]. 위젯 · 다른 탭은 끝난 뒤의 값). */
    private fun myCard(now: SwiftDate, beforeRefreshEnds: Boolean): NowMyCard? {
        val card = cardBeforePress(now, beforeRefreshEnds) ?: return null
        val pending = pendingWork ?: return card
        if (pending.working == card.isWorking) return card
        return pending.card(over = card, atPress = cardBeforePress(pending.pressedAt, beforeRefreshEnds), now = now)
    }

    /** 지금 누른 것을 얹기 전의 카드: 받은 값에, 서버가 받았지만 아직 새로고침이 못 따라온 앞선 누름([acceptedWork])을 얹은 것. */
    private fun cardBeforePress(now: SwiftDate, beforeRefreshEnds: Boolean): NowMyCard? {
        val card = serverMyCard(now, beforeRefreshEnds) ?: return null
        val accepted = acceptedWork ?: return card
        if (accepted.working == card.isWorking) return card
        return accepted.card(over = card, atPress = serverMyCard(accepted.pressedAt, beforeRefreshEnds), now = now)
    }

    /** 받은 값만으로 만든 내 상태 카드(누른 근무를 얹기 전). */
    private fun serverMyCard(now: SwiftDate, beforeRefreshEnds: Boolean = false): NowMyCard? {
        if (isGroupMode) {
            if (loadedGroupMode != true && !(beforeRefreshEnds && loadedGroupMode == null)) return null
            val state = myWork ?: return null
            val fetchedAt = myWorkFetchedAt ?: return null
            val presenceAt = if (myWorkFailedSinceFetch) now else minOf(now, fetchedAt)
            return NowBoardAdapter.myCard(state, fetchedAt, now, presenceAt, ringGoal.hours)
        }
        val fetchedAt = teamFetchedAt ?: return null
        if (membership == null) return null
        // 한 번도 근무하지 않은 팀원은 work_statuses 행이 없다 — 0 으로 보인다(지어내지 않는다).
        val me = myStatus ?: return NowMyCard(false, false, null, 0, 0, goalHours)
        val working = me.status == WorkStatus.working
        val judgedAt = presenceJudgedAt(now)
        return NowMyCard(
            isWorking = working,
            isStale = working && NowTimeMath.isStale(me, judgedAt),
            sessionStartedAt = if (working) me.currentSessionStartedAt else null,
            todaySeconds = NowTimeMath.todaySeconds(me, fetchedAt, now, judgedAt),
            weekSeconds = NowTimeMath.weekSeconds(me, fetchedAt, now, judgedAt),
            goalHours = goalHours,
            origin = if (working) workOrigin(me) else NowWorkOrigin.unknown,
        )
    }

    // ---------------------------------------------------------------- 〔판 22〕 켜자마자 보이는 것

    /** 내 카드. null = 카드 자리가 없다(소속 없는 옛 방식) · 모른 채로 시도가 끝났다('불러오지 못했어요'가 선다) · 이 기능이 없는 조립의 받는 중. */
    fun workLook(now: SwiftDate): NowWorkLook? = workLook(now, myCard(now, beforeRefreshEnds = true))

    private fun workLook(now: SwiftDate, card: NowMyCard?): NowWorkLook? {
        if (blocksWorkForNoTeam) return null
        val saved = if (isSettlingTeam) null else lastSeen
        if (card != null) {
            val look = NowWorkLook(card, knowsState = true, knowsNumbers = true, isLive = true, goalCaption = if (groupsOpen) goalCaption(card) else null, canEditGoal = showsGoalEdit)
            // 내 목표 · 고른 그룹은 내 근무보다 늦게 온다 — 첫 새로고침이 끝날 때까지 목표 칸은 저장한 대로(줄었다 늘지 않게).
            val work = saved?.work
            if (hasFinishedRefreshAttempt || work == null) return look
            return look.copy(card = card.copy(goalHours = work.goalHours, hasGoal = work.hasGoal), goalCaption = work.goalCaption, canEditGoal = work.canEditGoal)
        }
        if (saved != null) return NowWorkLook.saved(saved, now)
        return if (lastSeenStorage == null || hasFinishedRefreshAttempt || isSettlingTeam) null else NowWorkLook.placeholder
    }

    /** 시도는 끝났는데 내 근무를 모른다 — 마지막 값 아래에 [다시 시도]. */
    fun showsWorkRetry(now: SwiftDate): Boolean = hasFinishedRefreshAttempt && !isSettlingTeam && lastSeen != null && myCard(now, beforeRefreshEnds = true) == null

    /** 그룹 카드 자리(화면이 소속을 받기 전에만 묻는다). null = 자리가 없다(옛 방식 · 못 받음 · 이 기능이 없는 조립). */
    fun savedArea(now: SwiftDate): NowSavedArea? {
        if (lastSeenStorage == null) return null
        val gate = context.serverGate.state
        // 서버 방식을 들었는데 그룹 화면이 닫혀 있으면 그룹 카드가 없다.
        val closed = if (gate.bootstrap != null) !gate.groupsOpen else gate.release?.mode != null && !gate.isGroupMode
        if (closed) return null
        val seen = lastSeen ?: return if (hasFinishedRefreshAttempt) null else NowSavedArea.Group(NowSavedGroupLook.placeholder)
        return when (seen.layout) {
            NowLastSeen.GROUP -> NowSavedArea.Group(seen.group?.let { NowSavedGroupLook.saved(it, now) } ?: NowSavedGroupLook.placeholder)
            NowLastSeen.SOLO -> NowSavedArea.Solo(seen.solo ?: NowLastSeen.Solo())
            else -> null
        }
    }

    /** 그룹은 답이 왔는데 현황(근무 중 줄)은 아직이다 — 같은 그룹의 마지막 값(다른 그룹이면 null = 자리만). */
    fun savedBoard(teamID: String, now: SwiftDate): NowSavedGroupLook? =
        lastSeen?.group?.takeIf { it.id == teamID }?.let { NowSavedGroupLook.saved(it, now) }

    /** 맨 위 운영자 공지 — 서버가 답할 때까지는 마지막에 보이던 것. [myGroupIDs] null = 소속을 아직 모름. */
    fun noticeLook(myGroupIDs: Set<String>?): NowNoticeLook? {
        val store = appNotice ?: return null
        store.visibleNotice(myGroupIDs)?.let { return NowNoticeLook(it, isLive = true) }
        val saved = lastSeen?.notice?.takeIf { it.id !in store.dismissedIDs } ?: return null
        // 그룹 공지는 내 그룹을 받아야 그릴 수 있다 — 그 답까지 기다린다.
        val answered = store.hasAnswered && (saved.teamIDs.isEmpty() || myGroupIDs != null || hasFinishedRefreshAttempt)
        return if (answered) null else NowNoticeLook(saved.card(), isLive = false)
    }

    /** '새 버전' 줄 자리 — 실행 확인(`client_release`)이 답할 때까지는 마지막에 들은 빌드로. */
    val showsUpdateNoticeSlot: Boolean
        get() = showsUpdateNotice || (context.sessionStore.phase == SessionPhase.Launching &&
            NowUpdateNoticeRule.isVisible(lastSeen?.latestBuild, context.appInfo.build, dismissedUpdateBuild))

    /** 지금 보이는 서버 값을 남긴다. 서버가 내 근무를 답하기 전이면(마지막 값 · 자리만) 쓰지 않는다 — 받은 값만. */
    fun saveLastSeen() {
        val storage = lastSeenStorage ?: return
        val userID = context.sessionStore.userID
        if (!context.sessionStore.isSignedIn || userID == null || !hasMyWorkAnswer) return
        val now = context.clock.now()
        // 〔판 23〕 답을 기다리는 [근무 시작] · [근무 종료]는 남기지 않는다 — 실패한 채 앱이 꺼지면 다음 첫 화면이 하지도 않은 근무를 보인다.
        val look = workLook(now, acceptedCard(now, beforeRefreshEnds = true))?.takeIf { it.isLive } ?: return
        val profile = context.sessionStore.profile?.takeIf { it.userID == userID && it.groupsLoaded }
        val layout = if (isPersonal) NowLastSeen.SOLO else if (isGroupMode) NowLastSeen.GROUP else NowLastSeen.LEGACY
        val seen = NowLastSeen(
            userID = userID, savedAt = now.timeIntervalSince1970, layout = layout,
            work = look.card.let { c ->
                NowLastSeen.Work(
                    working = c.isWorking, stale = c.isStale, sessionStartedAt = c.sessionStartedAt?.timeIntervalSince1970, todaySeconds = c.todaySeconds,
                    weekSeconds = c.weekSeconds, goalHours = c.goalHours, hasGoal = c.hasGoal, goalCaption = look.goalCaption, canEditGoal = look.canEditGoal,
                    origin = c.origin.rawValue,
                )
            },
            group = if (layout == NowLastSeen.GROUP) profile?.selectedGroup?.let(::savedGroupOf) ?: lastSeen?.group else null,
            solo = if (layout == NowLastSeen.SOLO) NowLastSeen.Solo(NowPendingJoin.line(profile?.requestsOut.orEmpty())) else null,
            notice = noticeLook(profile?.groups?.mapTo(HashSet()) { it.teamId })?.card?.let(NowLastSeen.Notice::of),
            latestBuild = context.sessionStore.latestBuild,
            showsFocus = focusShownSource(),
        )
        storedLastSeen = seen
        try {
            storage.write(NowLastSeenCodec.encode(seen))
        } catch (_: Exception) {
            // 못 쓰면 다음 실행이 앞 값을 보인다 — 화면에 알릴 일은 아니다.
        }
    }

    /** 고른 그룹 카드에 지금 보이는 값. 현황을 아직 못 받았으면 같은 그룹의 앞 근무 줄을 잇는다. */
    private fun savedGroupOf(group: GroupSummary): NowLastSeen.Group {
        val known = hasLoadedTeam && boardGroupID == group.teamId
        val before = lastSeen?.group?.takeIf { it.id == group.teamId }
        val me = context.sessionStore.userID
        val working = if (known) teamMembers.filter { it.workVisible && !it.suspended && it.status == WorkStatus.working } else emptyList()
        val gate = context.serverGate.state
        return NowLastSeen.Group(
            id = group.teamId, name = group.name, photoPath = group.photoPath, visibility = group.visibility,
            memberCount = if (known) boardTeam?.memberCount ?: group.memberCount else group.memberCount,
            adminManaged = group.adminManaged == true,
            averageSeconds = if (known) groupAverageWeekSeconds else before?.averageSeconds,
            showsInvite = gate.groupEntriesOpen && GroupPermissions.of(group, gate.isSuspended).canShareInvite,
            showsChat = gate.chatOpen,
            workingCount = if (known) working.size else before?.workingCount,
            // 얼굴 차례는 카드와 같다(다른 사람 먼저 · 나는 끝, 최대 3).
            faces = if (known) {
                working.sortedBy { if (it.id == me) 1 else 0 }.take(3).map { NowLastSeen.Face(it.id, it.name, it.avatarURL?.absoluteString, it.character) }
            } else before?.faces.orEmpty(),
            boardAt = (if (known) teamFetchedAt?.timeIntervalSince1970 else before?.boardAt) ?: context.clock.now().timeIntervalSince1970,
        )
    }

    /** 로컬 사용자 데이터를 지운다(로그아웃 · 만료 · 계정 삭제 — 위젯 파일과 같은 자리). 남으면 다음 사람이 켤 때 앞 사람의 화면이 보인다. */
    fun forgetLastSeen() {
        storedLastSeen = null
        lastSeenStorage?.remove()
    }

    /**
     * 집중 중인 사람 — 근무 중 줄의 '집중' 칩 재료([focusedPeerIDsSource] 그대로). [NowWorkingPerson] 에 칸을 두지 않는 까닭: [workingPeople] 은
     * 메시지 판(`MessagesStore.presenceBoard`)도 부르는 재료라 거기에 집중을 구우면 같은 사실의 출처가 두 벌이 된다(iOS 1.0.17 1776440d 와 같은 판단).
     * 이 스토어는 명부 겹치기 규칙(`MessagesFocusRules.focusedPeerIDs`)을 직접 부르지 않는다.
     */
    val focusedPeerIDs: Set<String> get() = focusedPeerIDsSource()

    /**
     * 지금 근무 중(나 제외): 우리 팀(경과 시간 · 오래 일한 순) 먼저, 그다음 다른 팀(근무 여부만 · 이름순 — Swift String `<`).
     * 다른 팀은 **우리 팀 상태를 받은 뒤에만** 가른다.
     */
    fun workingPeople(now: SwiftDate): List<NowWorkingPerson> {
        val me = context.sessionStore.userID
        val judgedAt = presenceJudgedAt(now)
        val directoryByID = LinkedHashMap<String, PokeDirectoryRow>()
        for (row in directory) if (row.userId !in directoryByID) directoryByID[row.userId] = row
        val teammates = teamMembers
            .filter { it.id != me && it.status == WorkStatus.working }
            .map { member ->
                val entry = directoryByID[member.id]
                NowWorkingPerson(
                    id = member.id,
                    name = member.name,
                    // 〔판 10〕 그룹 현황 줄의 사진도 서버가 정한 값만(null = 안 보여 줌 — person__card). 사람 목록으로 메우는 것은 옛 길뿐.
                    avatarURL = if (member.isFromGroupBoard) member.avatarURL else member.avatarURL ?: SwiftURL.parse(entry?.avatarUrl),
                    // 〔판 10〕 그룹 현황 줄은 센터 · 상태메시지를 서버가 정해 싣는다(센터는 소마 그룹 안에서만 — RG-01). 사람 목록으로 메우지 않는다.
                    center = if (member.isFromGroupBoard) member.center else entry?.center,
                    isTeammate = true,
                    startedAt = member.currentSessionStartedAt,
                    elapsedSeconds = NowTimeMath.elapsedSeconds(member, now, judgedAt),
                    isStale = NowTimeMath.isStale(member, judgedAt),
                    lastSeenAt = member.lastSeenAt ?: member.updatedAt,
                    // 팀원의 상태메시지도 사람 목록에서 찾는다(팀 상태 조회는 이 칸을 싣지 않는다 — 옛 서버 42703 회피).
                    statusMessage = StatusMessage.display(if (member.isFromGroupBoard) member.statusMessage else entry?.statusMessage),
                    character = member.character,
                )
            }
            .sortedWith(::teammateOrder)
        if (!hasLoadedWorkingPeople) return teammates
        // 〔판 10〕 둘째 묶음에서 빼는 사람 = 첫 묶음 재료인 '이 그룹에 근무가 보이는' 그룹원. 이 그룹에 보이기를 끈 사람이 내 다른 그룹에는 근무를
        // 보이면(사람 목록 is_working — 서버가 그 그룹 기준으로 판정) '내 다른 그룹'에 선다(PR-05 — 끈 그룹의 현황에서만 빠짐). legacy 는 모두 보인다(판 9 그대로).
        // 〔WP-22〕 정지된 그룹원도 뺀다 — 서버는 정지된 사람을 사람 목록에서 빼지만, 옛 목록이 남아 있어도 근무 중으로 그리지 않는다.
        val teamIDs = teamMembers.filter { it.workVisible || it.suspended }.map { it.id }.toSet()
        val others = directory
            .filter { it.isWorking && it.userId != me && it.userId !in teamIDs }
            .map { row ->
                NowWorkingPerson(
                    id = row.userId, name = row.displayName, avatarURL = SwiftURL.parse(row.avatarUrl),
                    center = row.center, isTeammate = false, startedAt = null, elapsedSeconds = null, isStale = false,
                    statusMessage = StatusMessage.display(row.statusMessage),
                )
            }
            .sortedWith(::nameThenIDOrder)
        val seen = HashSet<String>()
        return (teammates + others).filter { seen.add(it.id) }
    }

    /** 지금 탭의 [전체 보기]를 세울까. 명단을 받았을 때만 — 모르는 채로 들어가면 빈 화면이 먼저 보인다(원본: NowTeamRoster.swift:162 @ 23b91326). */
    val showsTeamRosterEntry: Boolean get() = membership != null && hasLoadedTeam

    /** 〔판 10〕 고른 그룹 카드의 '그룹 평균'(보이는 그룹원 이번 주 평균 초). 현황을 못 받았으면 null. */
    val groupAverageWeekSeconds: Int?
        get() = if (!hasLoadedTeam || boardGroupID == null) null else NowBoardAdapter.averageWeekSeconds(teamMembers, boardTeam?.weekSecondsTotal)

    /**
     * 우리 팀 전체 명단(팀 상태를 한 번이라도 받았을 때만 — 화면은 [hasNoTeam] · [teamLoadState] 로 먼저 가른다). 서버를 부르지 않는다.
     * 팀 상태 표(`work_statuses`)에 행이 없는 사람(한 번도 근무한 적 없는 팀원)은 맥처럼 줄이 없다.
     */
    fun teamRoster(now: SwiftDate): NowTeamRoster? {
        val fetchedAt = teamFetchedAt ?: return null
        if (membership == null) return null
        return NowTeamRosterRules.build(
            members = teamMembers,
            directory = directory,
            hiddenPeerIDs = hiddenPeerIDs(),
            me = context.sessionStore.userID,
            goalHours = goalHours,
            fetchedAt = fetchedAt,
            now = now,
            presenceAt = presenceJudgedAt(now),
            collation = NaturalKoNameCollation,
            group = groupsOpen,
        )
    }

    private fun teammateOrder(lhs: NowWorkingPerson, rhs: NowWorkingPerson): Int {
        val l = lhs.startedAt
        val r = rhs.startedAt
        return when {
            l != null && r != null && l != r -> l.compareTo(r)
            l == null && r != null -> 1
            l != null && r == null -> -1
            else -> nameThenIDOrder(lhs, rhs)
        }
    }

    /**
     * Swift `lhs.name == rhs.name ? lhs.id < rhs.id : lhs.name < rhs.name`. Swift String `==` 은 **정준 동치**다(NFC·NFD 만 다른 같은 이름도 같다)
     * — Kotlin `==`(UTF-16 같음)로 가르면 그런 이름 둘이 이름 비교(0)로 빠져 입력 순서가 남는다. 같음 판정도 [SwiftStrings.compare] 로 한다.
     */
    private fun nameThenIDOrder(lhs: NowWorkingPerson, rhs: NowWorkingPerson): Int {
        val byName = SwiftStrings.compare(lhs.name, rhs.name)
        return if (byName == 0) SwiftStrings.compare(lhs.id, rhs.id) else byName
    }

    // ---------------------------------------------------------------- 할 일

    /** 지금 계정 파일로 동기화 중인가(아니면 편집을 받지 않는다 — 로그아웃 파일에 적지 않게). */
    val canEditTodos: Boolean
        get() = context.sessionStore.isSignedIn && todoSync.userID != null && todoSync.userID == context.sessionStore.userID

    /** 오늘 목록(`TodoRules.visible` 순서): 7일 넘게 이월된 미완료는 `old` 로 따로(맥 "오래된 항목"). */
    fun todoRows(): NowTodoRows {
        val key = todos.todayKey
        val main = ArrayList<NowTodoRow>()
        val old = ArrayList<NowTodoRow>()
        for (item in TodoRules.visible(todos.items, key)) {
            val days = TodoRules.carriedDays(item.originDayKey, key)
            val row = NowTodoRow(item.id, item.title, item.isDone, TodoRules.carryBadge(days), days)
            if (TodoRules.isOld(item, key)) old += row else main += row
        }
        return NowTodoRows(main, old)
    }

    val remainingTodoCount: Int
        get() = TodoRules.visible(todos.items, todos.todayKey).count { !it.isDone }

    fun addTodo(raw: String): Boolean {
        if (!canEditTodos) return false
        return NowTodoFileAccess.coordinated(todos.filePath) { todos.add(raw) != null }
    }

    fun toggleTodo(id: String) {
        if (!canEditTodos) return
        NowTodoFileAccess.coordinated(todos.filePath) { todos.toggleDone(id) }
    }

    fun beginEditing(id: String) {
        if (!canEditTodos || todos.items.none { it.id == id && it.deletedAt == null }) return
        editingTodoID = id
        // 다른 줄을 고치다 넘어왔다면 그 줄의 보호는 끝났다(미룬 병합이 있으면 한 번 더 맞춘다).
        todos.syncProtectionDidEnd()
    }

    /** 수정 확정. 빈 제목·상한 초과는 엔진이 무시한다(원래 문장이 남는다). 수정 모드는 어느 쪽이든 닫는다. */
    fun commitEditing(id: String, title: String) {
        if (editingTodoID != id) return
        if (canEditTodos) NowTodoFileAccess.coordinated(todos.filePath) { todos.rename(id, title) }
        editingTodoID = null
        todos.syncProtectionDidEnd()
    }

    fun cancelEditing() {
        if (editingTodoID == null) return
        editingTodoID = null
        todos.syncProtectionDidEnd()
    }

    /** 밀어서 삭제 → 곧바로 톰스톤(파일에 남는다) + 5초 되돌리기 토스트. */
    fun deleteTodo(id: String) {
        if (!canEditTodos || todos.items.none { it.id == id && it.deletedAt == null }) return
        if (editingTodoID == id) editingTodoID = null
        closeUndoWindow()
        NowTodoFileAccess.coordinated(todos.filePath) { todos.delete(id) }
        undoTodoID = id
        undoTimer = timers.schedule(TodoRules.undoSeconds) {
            if (undoTodoID == id) closeUndoWindow()
        }
    }

    /** 토스트의 되돌리기. */
    fun undoDelete() {
        val id = undoTodoID ?: return
        closeUndoWindow()
        if (!canEditTodos) return
        NowTodoFileAccess.coordinated(todos.filePath) { todos.undoDelete(id) }
    }

    fun dismissUndo() {
        closeUndoWindow()
    }

    private fun closeUndoWindow() {
        undoTimer?.cancel()
        undoTimer = null
        if (undoTodoID == null) return
        undoTodoID = null
        todos.syncProtectionDidEnd()
    }

    private val protectedTodoIDs: Set<String>
        get() = setOfNotNull(editingTodoID, undoTodoID)

    /** 계정 파일을 열고 동기화를 건다. 같은 계정이면 **파일을 다시 읽는다** — 앱이 뒤에 있는 동안 위젯이 체크했을 수 있다. */
    private fun prepareTodos(userID: String) {
        val path = todoStorage.todoFilePath(userID)
        if (todoSync.userID != userID || todos.filePath != path) {
            editingTodoID = null
            closeUndoWindow()
            NowTodoFileAccess.coordinated(path) { todoSync.switchAccount(userID, path) }
        } else {
            NowTodoFileAccess.coordinated(path) { todos.reload() }
            val editing = editingTodoID
            if (editing != null && todos.items.none { it.id == editing && it.deletedAt == null }) editingTodoID = null
            todoSync.activate(userID, TodoSyncReason.wake)
        }
        writeWidget(deferWhileRefreshing = true)
    }

    /**
     * 위젯 스냅숏의 할 일 미리보기 줄(Swift `widgetTodoPreviews` — 쓰기는 W2-f [NowWidgetSink]). **지금 계정 파일일 때만**(로그인 직후 active 전,
     * 로그아웃 파일을 든 채면 null — 그 칸을 건드리지 않는다). 위젯은 3·6개만 그리지만 "외 N개"를 세려고 [widgetTodoLimit] 개까지 싣는다.
     */
    fun widgetTodoPreviewRows(): List<NowTodoRow>? {
        val userID = context.sessionStore.userID ?: return null
        if (todoSync.userID != userID) return null
        val rows = todoRows()
        return (rows.main + rows.old).take(widgetTodoLimit)
    }

    // ---------------------------------------------------------------- 위젯 스냅숏 판정(쓰기는 W2-f)

    /** 위젯 쓰기 창구를 부른다. 로그아웃이면 부르지 않는다 — 로그아웃 뒤 스냅숏을 다시 쓰면 위젯이 앞 계정을 그린다(Swift `writeWidgetSnapshot` 첫 가드). */
    private fun writeWidget(deferWhileRefreshing: Boolean) {
        if (!context.sessionStore.isSignedIn || context.sessionStore.userID == null) return
        widgetSink?.write(deferWhileRefreshing)
    }

    /**
     * 새로고침이 도는데 받아 둔 팀 상태가 끊김 임계(90초)보다 낡았으면 쓰지 않는다(Swift `writeWidgetSnapshot(deferWhileRefreshing:)` 의 첫 가드).
     * background 에서 돌아온 직후의 값은 몇 분 전 판정을 늘려 센 추정이다 — 응답이 몇 초 뒤 오는데 그 추정을 먼저 쓰지 않게.
     */
    fun shouldDeferWidgetWrite(now: SwiftDate): Boolean {
        // 〔판 10 · WP-15〕 group 의 내 카드는 `my_work_state` 에서 온다 — 개인은 현황이 없어 팀 상태 시각만 보면 이 가드가 한 번도 안 선다.
        val fetchedAt = (if (isGroupMode) myWorkFetchedAt ?: teamFetchedAt else teamFetchedAt) ?: return false
        return refreshTask != null && now.timeIntervalSince(fetchedAt) > TeamMemberStatus.STALE_PRESENCE_SECONDS
    }

    companion object {
        /** 닫은 최신 빌드 칸(Swift `dismissedUpdateBuildKey` 와 같은 글자). */
        const val dismissedUpdateBuildKey: String = "aingcheck.update.dismissedBuild"

        const val refreshIntervalSeconds: Double = 60.0

        /** 탭을 다시 볼 때 이 초 안에 받았으면 새로고침을 건너뛴다. */
        const val tabRefreshFreshSeconds: Double = 30.0
        val goalRange: IntRange = 1..168
        const val widgetTodoLimit = 50
        const val widgetTouchAgeSeconds: Double = 60.0

        /** 〔판 10〕 `not_member` 뒤 소속을 다시 읽어 다른 그룹으로 옮겨 가는 횟수 상한(한 새로고침 안 — 서버가 엇갈려도 돌지 않게). */
        const val MAX_BOARD_HOPS = 3

        /** 실패 목록 → 한 줄 안내. 취소만 있으면 null. 전송 실패(Swift URLError)면 연결 안내. */
        fun notice(failures: List<Throwable>): String? {
            val meaningful = failures.filter { AuthErrorRules.classify(it) != AuthErrorDisposition.cancelled }
            if (meaningful.isEmpty()) return null
            if (meaningful.any { AuthErrorRules.isTransport(it) }) return NowText.networkFailed
            return NowText.loadFailed
        }
    }
}
