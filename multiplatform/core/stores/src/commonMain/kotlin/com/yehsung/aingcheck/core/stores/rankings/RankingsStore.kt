// 원본: Sources/CheckMobileKit/Rankings/RankingsStore.swift @ 1b8260d (미니게임 [오늘 | 역대] 절 — :72-74 · :183 · :458 · :520-600 @ 1a5eeca6)
// 〔판 10 · WP-10〕 계약: server-contract.md §3-3 team_league · team_person_ranking · §3-10 token_usage_board · minigame_* (p_scope · p_team_id) ·
//       §3-11 report_target('team_name') · §13-6 A(team_league 두 모드 같은 봉투 · legacy 만 옛 함수로 접기) · §13-6 H(배열 그대로 · need_opt_in 은
//       내 스위치로) · §13-3 ⚑1(상금은 전체 순위 켠 사람끼리) (g1) · WBS WP-10 · layout-B.md(순위 탭 맨 위 [전체 | 내 그룹] · 그룹 칩 = 지금 탭과 함께)
package com.yehsung.aingcheck.core.stores.rankings

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMiniGameAllTimeBoard
import com.yehsung.aingcheck.core.net.fetchMiniGameBoard
import com.yehsung.aingcheck.core.net.fetchMiniGameYesterdayWinner
import com.yehsung.aingcheck.core.net.fetchTokenBoard
import com.yehsung.aingcheck.core.net.fetchTokenUsageSettings
import com.yehsung.aingcheck.core.net.loadLeague as loadLeaguePage
import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.rules.insights.TeamLeagueWeekNavigator
import com.yehsung.aingcheck.core.rules.insights.TokenBoardMonthNavigator
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.minigame.miniGameServiceErrorFacts
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.GroupVisibility
import com.yehsung.aingcheck.core.wire.models.MiniGameAllTimeEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.MiniGameWinner
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankBoardQuery
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.TeamLeagueDisplay
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry
import com.yehsung.aingcheck.core.wire.models.TokenUsageDayKey
import com.yehsung.aingcheck.core.wire.models.TokenUsageMonthKey
import com.yehsung.aingcheck.core.wire.models.leagueDisplay
import com.yehsung.aingcheck.core.wire.models.sortedByTotalDescending
import com.yehsung.aingcheck.core.wire.models.sortedForLeague
import com.yehsung.aingcheck.core.wire.models.sortedForMiniGameAllTimeBoard
import com.yehsung.aingcheck.core.wire.models.sortedForMiniGameBoard
import com.yehsung.aingcheck.core.wire.models.toTokenBoardEntries
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch

/**
 * 한 판(리그·토큰·미니게임)의 불러오기 상태. 맥의 `…Loaded / …Loading / …Failed` 세 깃발과 같은 뜻이다 —
 * "로드 전"·"진행 중"·"실패"를 가르지 않으면 빈 목록 자리에 엉뚱한 문구가 뜬다.
 */
data class RankingsLoadState(
    /** 한 번이라도 성공했다(빈 목록이어도). */
    val hasLoaded: Boolean = false,
    val isLoading: Boolean = false,
    /** 마지막 조회가 실패로 끝났다. */
    val hasFailed: Boolean = false,
    /** 마지막 성공 시각(스토어 시계). 신선도 판정에 쓴다. */
    val loadedAt: SwiftDate? = null,
)

/**
 * 순위 탭 스토어(SPEC-ios §3.4) — 그룹 리그(`team_league` · legacy 에서 함수가 없으면 `team_weekly_leaderboard`) · 사람별(`team_person_ranking`, group) ·
 * AI 토큰(`token_usage_board`, 달 넘기기) · 미니게임(`minigame_board` + `minigame_yesterday_winner`). 순위판은 **읽기**다(C§4 #13 — 폰 금지 호출 0).
 * 〔판 10〕 쓰기는 둘뿐: '전체 순위 공개' 켜기(`set_rank_visibility` — [switches]) · 그룹 이름 신고(`report_target`).
 *
 * **공유 Codex 비율은 서버값만 쓴다**(G §2-3 W2-b ③ · 기억 `shared-codex-split-lives-only-in-the-server`): 토큰 보드 행의
 * `codex_effective`(계정 우선 규칙으로 서버가 나눈 몫) · `codex_account_month`(이미 나눈 내 몫) · `total` 을 **그대로** 그린다. 이 스토어는
 * 비율을 다시 재지 않는다(`TokenRowDisplayRule.accountShareRatio` · `scaledAccountBucket` 은 데스크톱 로컬 스캐너 몫 — 여기서 부르지 않는다,
 * 구조 시험 RankingsServerShareTest). 정렬도 서버 `total` 로만 한다.
 *
 * 수명: 생성(네트워크 없음) · [appDidBecomeActive](탭이 보이면 낡은 판을 다시 읽는다) · [appDidEnterBackground] · [reset] · [badgeCount] 0.
 * 탭 화면이 [tabDidAppear]/[tabDidDisappear] 를 부른다. **보이지 않는 탭은 서버를 두드리지 않는다.** 주기 폴링은 없다.
 *
 * 늦은 응답 가드(맥 performLoad… 관용): 세대(로그아웃) · 요청 순번(같은 판을 연달아 부르면 마지막 것만) · 보고 있는 주/달/게임 종류.
 */
class RankingsStore(
    val context: SessionContext,
    parentScope: CoroutineScope,
    /** 이름 비교(Swift `localizedStandardCompare`). */
    private val collation: Collation,
    /** 〔판 10〕 순위 스위치 여섯(나 탭 설정 · 게임 탭 대결 순위가 이 값 하나를 함께 본다). 기본은 이 스토어가 하나 만든다. */
    val switches: RankSwitchesStore = RankSwitchesStore(context, parentScope),
) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    // ---------------------------------------------------------------- 〔판 10〕 범위 · 사람별

    /** 판마다 고른 범위(B안 맨 위 [전체 | 내 그룹]). 처음 값: 리그 = 전체(그룹 리그) · 토큰 · 미니게임 = [boardDefaultScope]. */
    var leagueScope: RankingsScope by mutableStateOf(RankingsScope.all)
        private set

    /** 토큰 · 미니게임에서 사용자가 **고른** 범위(null = 아직 안 골랐다 — [boardDefaultScope] 를 따른다). */
    private var tokenScopeChoice: RankingsScope? by mutableStateOf(null)
    private var miniGameRankScopeChoice: RankingsScope? by mutableStateOf(null)

    val tokenScope: RankingsScope get() = tokenScopeChoice ?: boardDefaultScope
    val miniGameRankScope: RankingsScope get() = miniGameRankScopeChoice ?: boardDefaultScope

    /**
     * 〔판 10 · WP-10 검토〕 토큰 · 미니게임 처음 범위. 그룹이 있으면 [내 그룹](내 모든 그룹), group 모드에서 소속을 읽었고 그룹이 0개인 개인은 [전체]
     * (§2-2 '개인(그룹 0) — 내 전체 스위치를 켜면 전체 순위, 안 켰으면 켜기 안내') — [내 그룹] 이 자기 줄 하나뿐이라 처음 화면으로 뜻이 없다.
     * 소속을 아직 모르면 [내 그룹](지어내지 않는다 — 읽고 나면 질의가 바뀐 것으로 보고 다시 받는다).
     */
    val boardDefaultScope: RankingsScope get() = if (isPersonal) RankingsScope.all else RankingsScope.group

    /** group 모드에서 소속을 읽었고 그룹이 없다(개인). legacy 는 늘 false. */
    val isPersonal: Boolean
        get() {
            if (!isGroupMode) return false
            val profile = context.sessionStore.profile ?: return false
            return profile.groupsLoaded && profile.groups.isEmpty()
        }

    /** 토큰 · 미니게임 [내 그룹] 칸이 '모든 그룹'(p_team_id 없음, A-11)인가 — 거짓이면 고른 그룹(지금 탭과 같은 값) 하나. */
    var boardGroupFilterAll: Boolean by mutableStateOf(true)
        private set

    /** 리그 판 [내 그룹] = 고른 그룹 사람별 순위. */
    val people: PersonRankingState = PersonRankingState(context)

    /** 리그 줄 신고 결과 한 줄(그룹 이름 신고). */
    var leagueNotice: String? by mutableStateOf(null)
        private set
    var leagueNoticeIsError: Boolean by mutableStateOf(false)
        private set

    /** 서버에 `report_target` 이 없다 — 신고 깃발을 숨긴다. */
    var reportAvailable: Boolean by mutableStateOf(true)
        private set

    var board: RankingsBoard by mutableStateOf(RankingsBoard.league)
        private set
    var isTabVisible: Boolean by mutableStateOf(false)
        private set

    // ---------------------------------------------------------------- 그룹 리그

    /** 서버가 준 전체 목록(서버 순위 · 옛 길이면 1인당 평균 내림차순). 표시 목록은 [leagueDisplay]. */
    var league: List<TeamLeaderboardEntry> by mutableStateOf(emptyList())
        private set
    var leagueState: RankingsLoadState by mutableStateOf(RankingsLoadState())
        private set

    /** 보고 있는 주(KST 월요일 'YYYY-MM-DD'). **오프셋이 아니라 절대 키다.** */
    var leagueWeekKey: String by mutableStateOf("")
        private set

    /** 서버가 `p_week_offset` 을 아는가. **조회마다 다시 판정한다.** */
    var leagueWeekOffsetSupported: Boolean by mutableStateOf(true)
        private set

    /** **그 주를 고른 시점의 '이번 주'** — 사용자가 고른 과거 주와 '이번 주 자체가 옮겨 간 것'을 가르는 유일한 값. */
    private var leagueWeekAnchor: String = ""

    // ---------------------------------------------------------------- AI 토큰

    /** 보고 있는 달(KST 'YYYY-MM'). 기본은 이번 달. */
    var tokenMonth: String by mutableStateOf("")
        private set
    var tokenBoard: List<TokenBoardEntry> by mutableStateOf(emptyList())
        private set
    var tokenState: RankingsLoadState by mutableStateOf(RankingsLoadState())
        private set

    /** 내 토큰 사용량 공개 여부(내 행 "비공개" 칩). null = 모른다. */
    var myTokenUsagePublic: Boolean? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 미니게임

    var miniGameKind: MiniGameKind by mutableStateOf(MiniGameKind.timingBar)
        private set
    var miniGameBoard: List<MiniGameBoardEntry> by mutableStateOf(emptyList())
        private set
    var miniGameWinner: MiniGameWinner? by mutableStateOf(null)
        private set
    var miniGameState: RankingsLoadState by mutableStateOf(RankingsLoadState())
        private set

    // ---------------------------------------------------------------- 미니게임 [오늘 | 역대]

    /**
     * 미니게임 판이 보여 주는 표. 앱이 떠 있는 동안만 기억한다 — 계정이 아니라 이 실행의 보기 선택이라 [reset] 이 되돌리지 않는다.
     * [게임] 탭의 `GamesMiniGameHub.boardScope` 와는 **별개의 값**이다(화면도 스토어도 따로다).
     */
    var miniGameScope: MiniGameBoardScope by mutableStateOf(MiniGameBoardScope.today)
        private set

    /** 보고 있는 게임의 역대 표(사람마다 한 줄). 받는 때는 [역대] 일 때뿐이다 — 고를 때 · 그 채로 게임을 바꿀 때 · 당겨서 새로고침 · 탭 재진입(낡았을 때). */
    var miniGameAllTime: List<MiniGameAllTimeEntry> by mutableStateOf(emptyList())
        private set
    var miniGameAllTimeState: RankingsLoadState by mutableStateOf(RankingsLoadState())
        private set

    /** 서버에 함수가 아직 없다. **실패가 아니다** — 문구는 "준비 중"이고 [다시 시도] 가 없다(사용자가 고칠 수 없는 일이다). */
    var miniGameAllTimeUnavailable: Boolean by mutableStateOf(false)
        private set

    /** 리그 · 토큰 · 미니게임을 마지막으로 받은 질의(모드 · 범위 · 그룹이 그 사이 바뀌었으면 낡은 것으로 본다 — 켜는 날 · 되돌리는 날 · 지금 탭 칩). */
    private var leagueLoadedGroupMode: Boolean? = null
    private var tokenLoadedQuery: RankBoardQuery? = null
    private var miniGameLoadedQuery: RankBoardQuery? = null
    private var miniGameAllTimeLoadedQuery: RankBoardQuery? = null

    /**
     * 〔판 10 · WP-10 검토〕 떠 있는 조회의 질의. 받은 질의가 아직 없을 때(첫 조회 중) 모드 · 문 · 고른 그룹이 바깥에서 바뀌면 이 값으로 낡음을 안다 —
     * 없으면 옛 질의의 줄이 도착해 새 질의 이름 아래 남고, 다시 묻는 사람이 없다(화면 효과는 조회 중이라 돌아섰다).
     */
    private var leagueInflightGroupMode: Boolean? = null
    private var tokenInflightQuery: RankBoardQuery? = null
    private var miniGameInflightQuery: RankBoardQuery? = null
    private var miniGameAllTimeInflightQuery: RankBoardQuery? = null

    private var leagueSerial = 0
    private var tokenSerial = 0
    private var miniGameSerial = 0
    private var miniGameAllTimeSerial = 0

    /** 사용자가 달을 옮기지 않았으면 true — 앱을 켜 둔 채 달이 바뀌면 새 달로 따라간다. */
    private var tokenMonthFollowsCurrent = true

    /** 나 탭이 공개 설정 저장 성공을 알린 횟수 — 토큰 판 조회가 떠날 때 찍고, 도착했을 때 달라졌으면 그 응답의 공개 여부는 저장 전 값이다. */
    private var privacyNoteSerial = 0
    private val inflight = ArrayList<Job>()

    init {
        // 주입 시계만 쓴다 — 시험이 일요일 23:59 에서 시작한다.
        val now = context.clock.now()
        tokenMonth = TokenUsageMonthKey.current(now)
        val currentWeek = TeamLeagueWeekNavigator.currentKey(now.timeIntervalSince1970)
        leagueWeekKey = currentWeek
        leagueWeekAnchor = currentWeek
    }

    private fun nowSeconds(): Double = context.clock.now().timeIntervalSince1970

    // ---------------------------------------------------------------- 자리 API

    fun appDidBecomeActive() {
        if (!isTabVisible) return
        refreshIfStale()
    }

    fun appDidEnterBackground() {}

    fun reset() {
        for (task in inflight) task.cancel()
        inflight.clear()
        leagueSerial += 1
        tokenSerial += 1
        miniGameSerial += 1
        miniGameAllTimeSerial += 1
        league = emptyList()
        leagueState = RankingsLoadState()
        leagueWeekKey = TeamLeagueWeekNavigator.currentKey(nowSeconds())
        leagueWeekAnchor = leagueWeekKey
        // 접힌 채 물려주면 db push 가 끝난 뒤에도 다음 계정이 화살표를 못 본다.
        leagueWeekOffsetSupported = true
        tokenMonth = TokenUsageMonthKey.current(context.clock.now())
        tokenMonthFollowsCurrent = true
        tokenBoard = emptyList()
        tokenState = RankingsLoadState()
        myTokenUsagePublic = null
        miniGameBoard = emptyList()
        miniGameWinner = null
        miniGameState = RankingsLoadState()
        clearMiniGameAllTime()
        board = RankingsBoard.league
        miniGameKind = MiniGameKind.timingBar
        // 〔판 10〕 범위 · 사람별 · 스위치도 계정 값이다(다음 계정은 그룹이 다르다).
        leagueScope = RankingsScope.all
        tokenScopeChoice = null
        miniGameRankScopeChoice = null
        boardGroupFilterAll = true
        people.reset()
        switches.reset()
        leagueNotice = null
        leagueNoticeIsError = false
        reportAvailable = true
        leagueLoadedGroupMode = null
        tokenLoadedQuery = null
        miniGameLoadedQuery = null
        miniGameAllTimeLoadedQuery = null
        leagueInflightGroupMode = null
        tokenInflightQuery = null
        miniGameInflightQuery = null
        miniGameAllTimeInflightQuery = null
    }

    val badgeCount: Int get() = 0

    /** 큰 제목 아래 한 줄. 미니게임은 판만으로 못 정한다 — 보고 있는 표를 함께 본다. */
    val boardSubtitle: String get() = RankingsText.boardSubtitle(board, miniGameScope)

    // ---------------------------------------------------------------- 화면 사건

    fun tabDidAppear() {
        isTabVisible = true
        // 여는 길은 전부 이번 주로 떨어뜨린다(탭 진입 · 보드 전환 · 재진입).
        syncLeagueWeekToCurrent()
        people.syncWeekToCurrent()
        // 〔판 10〕 '전체 순위 공개' 지금 값(켜기 안내 판정 — §13-6 H). legacy 는 부르지 않는다(판 9 와 같은 호출).
        if (globalRankOpen) switches.refreshIfStale()
        refreshIfStale()
    }

    fun tabDidDisappear() {
        isTabVisible = false
    }

    /** 딥링크(`aingcheck://rankings/<board>`). */
    fun open(target: RankingsBoard) = select(target)

    fun select(target: RankingsBoard) {
        if (board == target) {
            // 이미 리그인 채로 다시 고르는 딥링크도 명시적 "리그를 열어라"다.
            if (target == RankingsBoard.league) {
                syncLeagueWeekToCurrent()
                people.syncWeekToCurrent()
            }
            refreshIfStale()
            return
        }
        board = target
        if (target == RankingsBoard.league) {
            syncLeagueWeekToCurrent()
            people.syncWeekToCurrent()
        }
        refreshIfStale()
    }

    /** 당겨서 새로고침 · [다시 시도] — 지금 세그먼트를 신선도와 무관하게 다시 읽는다. */
    suspend fun refresh() {
        when (board) {
            RankingsBoard.league -> {
                val team = peopleTeamID
                if (showsPeople && team != null) people.load(team) else if (!showsPeople) loadLeague()
            }
            RankingsBoard.tokens -> loadTokens()
            RankingsBoard.minigame -> if (miniGameScope == MiniGameBoardScope.allTime) loadMiniGameAllTime() else loadMiniGame()
        }
    }

    // ---------------------------------------------------------------- 〔판 10〕 문 · 범위 · 그룹 고르기

    /** 그룹 화면 문(mode == group ∧ features.groups_ui). 닫히면 범위 칸 · 사람별 · 그룹 칩 · 신고 깃발을 모두 숨긴다(legacy = 판 9 화면). */
    val groupsOpen: Boolean get() = context.serverGate.groupsOpen

    /** 전체 순위 문(위 + features.global_rank). 닫히면 토큰 · 미니게임 [전체] 와 켜기 안내를 숨긴다. */
    val globalRankOpen: Boolean get() = context.serverGate.globalRankOpen

    /** group 모드인가(범위 키를 싣는가 — legacy 면 판 9 본문). */
    val isGroupMode: Boolean get() = context.serverGate.state.isGroupMode

    /** 내 그룹(처음 든 그룹 먼저 — 세션 프로필이 정본, 그룹 스토어와 같은 값). */
    val myGroups: List<GroupSummary> get() = context.sessionStore.profile?.groups.orEmpty()

    /** 내 그룹 id 모음(옛 길 리그 줄의 '우리 그룹' 판정 — 봉투 줄은 서버 `is_mine`). */
    val myGroupIDs: Set<String> get() = myGroups.mapTo(LinkedHashSet()) { it.teamId }

    /** 고른 그룹(지금 탭 칩과 같은 값). */
    val selectedGroupID: String? get() = context.sessionStore.profile?.selectedGroupID

    /** 지금 판에서 고른 범위(문이 닫혔거나 그 판에 없는 칸이면 실제로 쓰이는 값으로 접는다). */
    fun scopeFor(target: RankingsBoard): RankingsScope = when (target) {
        RankingsBoard.league -> if (groupsOpen) leagueScope else RankingsScope.all
        RankingsBoard.tokens -> if (globalRankOpen) tokenScope else RankingsScope.group
        RankingsBoard.minigame -> if (globalRankOpen) miniGameRankScope else RankingsScope.group
    }

    val currentScope: RankingsScope get() = scopeFor(board)

    /** 맨 위 [전체 | 내 그룹] 을 그리는가 — 리그는 그룹 화면 문, 토큰 · 미니게임은 전체 순위 문. */
    val showsScopePicker: Boolean get() = when (board) {
        RankingsBoard.league -> groupsOpen
        RankingsBoard.tokens, RankingsBoard.minigame -> globalRankOpen
    }

    /** [내 그룹] 아래 그룹 칩을 그리는가(그룹이 하나라도 있을 때). 토큰 · 미니게임은 첫 칩이 '모든 그룹'. */
    val showsGroupChips: Boolean get() = groupsOpen && currentScope == RankingsScope.group && myGroups.isNotEmpty()

    val groupChipsIncludeAll: Boolean get() = board != RankingsBoard.league

    /**
     * 〔판 14 · CONTRACT-GGL §6-2〕 미니게임 판에서 그룹 칩이 고른 그룹이 막아 둔 게임 — 그 칩에서는 게임 메뉴에서 숨긴다.
     * '모든 그룹' 칩 · 전체 범위는 숨기지 않는다(서버도 그 범위는 그대로). 칸은 켜짐일 때만 오므로 꺼짐이면 빈 집합.
     */
    val miniGameHiddenKinds: Set<MiniGameKind>
        get() {
            if (!groupsOpen || scopeFor(RankingsBoard.minigame) != RankingsScope.group || boardGroupFilterAll) return emptySet()
            val keys = peopleGroup?.gameBlocks ?: return emptySet()
            return MiniGameKind.entries.filterTo(LinkedHashSet()) { GameBlockKeys.covers(keys, it.rawValue) }
        }

    /** 리그 판이 사람별 순위를 보이는가. */
    val showsPeople: Boolean get() = board == RankingsBoard.league && scopeFor(RankingsBoard.league) == RankingsScope.group

    /** 사람별 순위의 그룹(고른 그룹 — 없으면 null: 그룹 없음 안내). */
    val peopleTeamID: String? get() = selectedGroupID?.takeIf { id -> myGroups.any { it.teamId == id } }

    val peopleGroup: GroupSummary? get() = peopleTeamID?.let { id -> myGroups.firstOrNull { it.teamId == id } }

    /** 그룹 칩에서 지금 켜진 칩(null = '모든 그룹'). */
    val selectedChipGroupID: String?
        get() = if (board != RankingsBoard.league && boardGroupFilterAll) null else peopleTeamID

    /** 지금 판의 범위를 고른다. 바뀌었으면 줄을 비우고 다시 읽는다. */
    fun selectScope(target: RankingsScope) {
        if (scopeFor(board) == target) return
        when (board) {
            RankingsBoard.league -> {
                if (!groupsOpen) return
                leagueScope = target
            }
            RankingsBoard.tokens -> {
                if (!globalRankOpen) return
                tokenScopeChoice = target
                clearTokens()
            }
            RankingsBoard.minigame -> {
                if (!globalRankOpen) return
                miniGameRankScopeChoice = target
                clearMiniGame()
            }
        }
        refreshIfStale()
    }

    /**
     * 그룹 칩을 고른다(null = '모든 그룹' — 토큰 · 미니게임만). 그룹을 고르면 **지금 탭과 같은 고른 그룹**이 바뀐다(세션 `selectGroup` — B안 보완).
     * 받는 일은 [refreshIfStale] 이 질의가 바뀐 것을 보고 낸다.
     */
    fun selectChip(teamID: String?) {
        if (!groupsOpen) return
        if (teamID == null) {
            if (board == RankingsBoard.league || boardGroupFilterAll) return
            boardGroupFilterAll = true
            clearBoardForQueryChange()
        } else {
            if (myGroups.none { it.teamId == teamID }) return
            val wasAll = boardGroupFilterAll
            val changed = selectedGroupID != teamID
            if (changed) context.sessionStore.selectGroup(teamID)
            if (board != RankingsBoard.league) {
                boardGroupFilterAll = false
                if (wasAll || changed) clearBoardForQueryChange()
            }
        }
        refreshIfStale()
    }

    private fun clearBoardForQueryChange() {
        when (board) {
            RankingsBoard.tokens -> clearTokens()
            RankingsBoard.minigame -> clearMiniGame()
            RankingsBoard.league -> Unit
        }
    }

    private fun clearTokens() {
        tokenSerial += 1
        tokenBoard = emptyList()
        tokenState = RankingsLoadState()
        tokenLoadedQuery = null
        tokenInflightQuery = null
    }

    private fun clearMiniGame() {
        miniGameSerial += 1
        miniGameBoard = emptyList()
        miniGameWinner = null
        miniGameState = RankingsLoadState()
        miniGameLoadedQuery = null
        miniGameInflightQuery = null
        miniGameAllTimeSerial += 1
        clearMiniGameAllTime()
    }

    /** 그 판의 서버 질의(legacy = 키 없음 · group = 범위 + 고른 그룹). */
    fun queryFor(target: RankingsBoard): RankBoardQuery {
        if (!isGroupMode) return RankBoardQuery.legacy
        return when (scopeFor(target)) {
            RankingsScope.all -> RankBoardQuery.global
            RankingsScope.group -> RankBoardQuery.group(if (boardGroupFilterAll) null else peopleTeamID)
        }
    }

    private fun boardKind(target: RankingsBoard): String? = when (target) {
        RankingsBoard.tokens -> RankBoardKind.token
        RankingsBoard.minigame -> RankBoardKind.minigame
        RankingsBoard.league -> null
    }

    /**
     * '전체 순위 공개를 켜면 볼 수 있어요' 카드를 그리는가(§13-6 H — 서버는 빈 배열, 판단은 내 스위치 `my_account.rank`). 내 값을 모르면 false
     * (지어내지 않는다 — 빈 배열이면 빈 표 문구).
     */
    fun needsOptIn(target: RankingsBoard): Boolean {
        val kind = boardKind(target) ?: return false
        return globalRankOpen && scopeFor(target) == RankingsScope.all && switches.knowsGlobalOff(kind)
    }

    val showsOptInCard: Boolean get() = needsOptIn(board)

    /** 켜기 안내 [켜기] — `set_rank_visibility(board, 'global', true)` 뒤 그 판을 다시 읽는다. */
    suspend fun optInGlobal() {
        val target = board
        val kind = boardKind(target) ?: return
        // 켜는 동안 '빈 표' 문구가 번쩍이지 않게 그 판을 '불러오는 중'으로 둔다(실패면 되돌린다).
        markBoardLoading(target, true)
        val ok = switches.set(kind, RankScope.global, true)
        if (!ok || target != board) {
            markBoardLoading(target, false)
            return
        }
        when (target) {
            RankingsBoard.tokens -> loadTokens()
            RankingsBoard.minigame -> if (miniGameScope == MiniGameBoardScope.allTime) loadMiniGameAllTime() else loadMiniGame()
            RankingsBoard.league -> Unit
        }
    }

    private fun markBoardLoading(target: RankingsBoard, loading: Boolean) {
        when (target) {
            RankingsBoard.tokens -> tokenState = tokenState.copy(isLoading = loading)
            RankingsBoard.minigame ->
                if (miniGameScope == MiniGameBoardScope.allTime) miniGameAllTimeState = miniGameAllTimeState.copy(isLoading = loading)
                else miniGameState = miniGameState.copy(isLoading = loading)
            RankingsBoard.league -> Unit
        }
    }

    /** 사람별 주 이동(리그 주 이동과 같은 규칙). */
    fun stepPeopleWeek(delta: Int) {
        val team = peopleTeamID ?: return
        if (people.step(delta)) launch { people.load(team) }
    }

    /** 리그 줄(내 그룹 줄)이 비공개 그룹인가 — '우리만 봐요' 칩(내 그룹 목록의 visibility). */
    fun isPrivateOurs(entry: TeamLeaderboardEntry): Boolean =
        groupsOpen && isMine(entry) && myGroups.firstOrNull { it.teamId == entry.id }?.visibility == GroupVisibility.private

    /** 리그 줄이 내 그룹인가(봉투 줄은 서버 `is_mine` — 여러 줄 · 옛 길은 내 그룹 id 모음). */
    fun isMine(entry: TeamLeaderboardEntry): Boolean = entry.isMine(myGroupIDs)

    /**
     * 리그 줄에 신고 깃발을 다는가(group · 서버에 함수가 있음 · 내 그룹 줄 아님 · 이름이 보임 — 운영자가 이미 가린 이름은 신고할 글이 없다).
     * 〔검토〕 가렸는지는 서버 깃발 `name_hidden`([TeamLeaderboardEntry.showsHiddenName] — 깃발이 없을 때만 빈 이름)으로 가른다.
     */
    fun canReport(entry: TeamLeaderboardEntry, photoTargets: Boolean = false): Boolean =
        groupsOpen && reportAvailable && !isMine(entry) && reportTargets(entry, photoTargets).isNotEmpty()

    /**
     * 〔판 13 · 그룹 사진 CONTRACT §8-3-4 · §8-5-3 · §8-7〕 리그 줄 깃발이 고를 것. 이름 가린 줄은 [그룹 이름]을 빼고 사진이 보이면 [그룹 사진]만.
     * [photoTargets] 는 화면 매개변수(안드로이드만 켠다 — Windows 는 꺼진 채 지금과 같다). 내 그룹 줄은 [canReport] 가 이미 빼므로 photoMine 은 거짓.
     */
    fun reportTargets(entry: TeamLeaderboardEntry, photoTargets: Boolean = false): List<GroupReportTarget> = GroupReportRules.targets(
        nameReportable = !entry.showsHiddenName,
        photoPath = entry.photoPath,
        photoGateOpen = photoTargets && context.serverGate.teamPhotoOpen,
        photoMine = false,
    )

    /**
     * '그룹 이름 신고' — `report_target('team_name', p_reason, p_team_id[, p_detail])`(기본값 있는 칸은 값이 있을 때만). 보냈으면(ok) true — 시트는 그때만 닫는다.
     * 〔다듬기 3〕 이유는 서버 넷 · '기타'면 직접 적기(200자 — 넘치면 보내지 않음, [GroupReportRules]) · 결과 문구는 [GroupReportText] 표 ·
     * 정지된 계정은 보내지 않는다(시트는 제보 탭 안내). 왕복은 스토어 범위에서 돈다(시트가 닫혀도 결과 한 줄은 선다).
     */
    suspend fun reportGroupName(teamID: String, reason: ContentReportReason, detail: String = "", kind: String = ReportTargetKind.teamName): Boolean {
        if (!groupsOpen || !reportAvailable) return false
        if (context.serverGate.isSuspended) {
            leagueNotice = BlockReportText.reportSuspended
            leagueNoticeIsError = true
            return false
        }
        GroupReportRules.overflowNotice(reason, detail)?.let {
            leagueNotice = it
            leagueNoticeIsError = true
            return false
        }
        val generation = context.generation
        val payload = GroupReportRules.detailPayload(reason, detail)
        val job = scope.async {
            val message = try {
                val response = context.withSessionRetry { s ->
                    context.service.reportTarget(s.accessToken, kind = kind, teamID = teamID, reason = reason.rawValue, detail = payload)
                }
                if (generation != context.generation) return@async false
                if (response == null) {
                    reportAvailable = false
                    GroupReportText.retryLater
                } else {
                    GroupReportText.result(response.status)
                }
            } catch (error: Throwable) {
                if (generation != context.generation) return@async false
                when (AuthErrorRules.classify(error)) {
                    AuthErrorDisposition.cancelled -> return@async false
                    AuthErrorDisposition.transient -> GroupListText.network
                    AuthErrorDisposition.fatal -> GroupReportText.retryLater
                }
            }
            val sent = message == GroupReportText.done
            leagueNotice = message
            leagueNoticeIsError = !sent
            sent
        }
        inflight += job
        return job.await()
    }

    fun dismissLeagueNotice() {
        leagueNotice = null
        leagueNoticeIsError = false
    }

    /** 지금 세그먼트가 한 번도 안 읽혔거나 낡았으면 다시 읽는다(작업 발사 — 화면 사건에서 부른다). */
    fun refreshIfStale() {
        if (!context.sessionStore.isSignedIn) return
        rollTokenMonthIfNeeded()
        // ① 롤오버가 먼저다 — 뒤집으면 아래 가드가 갱신을 영영 막는다.
        rollLeagueWeekIfNeeded()
        // 〔판 10〕 리그 판 [내 그룹] = 사람별(고른 그룹). 그룹이 없으면 안내만(요청 없음).
        if (board == RankingsBoard.league && showsPeople) {
            val team = peopleTeamID ?: return
            if (!people.needsLoad(team, staleSeconds)) return
            // '불러오는 중'을 여기서 먼저 세운다 — 같은 틱의 둘째 호출이 두 번째 요청을 내지 않게.
            people.markLoading(team)
            launch { people.load(team) }
            return
        }
        // 〔판 10〕 질의(모드 · 범위 · 그룹)가 받은 때와 다르면 신선도와 무관하게 다시 받는다 — 옛 질의의 줄을 새 질의 이름 아래 두지 않는다.
        // 떠 있는 조회가 있으면 그 질의가, 없으면 받은 질의가 기준이다(첫 조회 중에 바뀐 것도 놓치지 않게).
        val queryChanged = when (board) {
            RankingsBoard.league -> (leagueInflightGroupMode ?: leagueLoadedGroupMode).let { it != null && it != isGroupMode }
            RankingsBoard.tokens -> (tokenInflightQuery ?: tokenLoadedQuery).let { it != null && it != queryFor(RankingsBoard.tokens) }
            RankingsBoard.minigame -> {
                val pending = if (miniGameScope == MiniGameBoardScope.allTime) miniGameAllTimeInflightQuery ?: miniGameAllTimeLoadedQuery
                else miniGameInflightQuery ?: miniGameLoadedQuery
                pending != null && pending != queryFor(RankingsBoard.minigame)
            }
        }
        if (queryChanged) {
            when (board) {
                RankingsBoard.league -> {
                    leagueSerial += 1
                    league = emptyList()
                    leagueState = RankingsLoadState()
                    leagueLoadedGroupMode = null
                    leagueInflightGroupMode = null
                }
                RankingsBoard.tokens -> clearTokens()
                RankingsBoard.minigame -> clearMiniGame()
            }
        }
        val state = when (board) {
            RankingsBoard.league -> {
                // ② 과거 주는 종료된 기록만 세므로 다시 물어도 같은 표다 — 주기 갱신은 이번 주에만. 단 **아직 못 읽은 주는 예외**.
                if (!(TeamLeagueWeekNavigator.isCurrentWeek(leagueWeekKey, nowSeconds()) || leagueState.hasFailed || !leagueState.hasLoaded)) return
                leagueState
            }
            RankingsBoard.tokens -> tokenState
            RankingsBoard.minigame -> if (miniGameScope == MiniGameBoardScope.allTime) miniGameAllTimeState else miniGameState
        }
        if (state.isLoading) return
        val loadedAt = state.loadedAt
        if (loadedAt != null && context.clock.now().timeIntervalSince(loadedAt) < staleSeconds && !state.hasFailed) return
        // 무엇을 받을지는 **여기서 정한다** — 작업 안에서 refresh() 로 다시 읽으면 같은 틱의 전환을 따라가, 떠나려던 오늘 조회가 사라지고 역대 조회(또는 다른 판 조회)로 바뀐다.
        when (board) {
            RankingsBoard.league -> launch { loadLeague() }
            RankingsBoard.tokens -> launch { loadTokens() }
            RankingsBoard.minigame -> if (miniGameScope == MiniGameBoardScope.allTime) launchMiniGameAllTime() else launch { loadMiniGame() }
        }
    }

    // ---------------------------------------------------------------- 팀 리그

    /** 옛 꼴(고른 그룹 하나) — 시험 · 동결 데스크톱이 읽는다. 새 판정은 [isMine](여러 줄). */
    val myTeamID: String? get() = context.sessionStore.profile?.teamID

    /** 표시 목록 + 문구가 필요한 사실 둘(계산값이라 [league] 와 어긋날 수 없다). 내 그룹은 여럿일 수 있다(봉투 줄은 서버 `is_mine`). */
    val leagueDisplayPage: TeamLeagueDisplay get() = league.leagueDisplay(myGroupIDs, collation)

    /** 줄에 붙일 순위 숫자(서버 순위가 있으면 그것 — 0 합계 줄을 숨겨도 숫자가 밀리지 않는다, 없으면 차례). */
    fun leagueDisplayRank(index: Int, entry: TeamLeaderboardEntry): Int = entry.rank?.toInt() ?: (index + 1)

    /** 리그 머리 한 줄(group): 여러 그룹 근무는 그룹마다. */
    val leagueHeaderNote: String? get() = if (groupsOpen) RankingsText.leagueMultiGroupNote else null

    val leagueDisplay: List<TeamLeaderboardEntry> get() = leagueDisplayPage.entries

    /** 머리글·행·문구 함수가 **같은 '지금'** 을 본다. */
    val leagueNow: SwiftDate get() = context.clock.now()

    val leagueTitle: String get() = RankingsText.leagueTitle(leagueWeekKey, leagueNow, groupsOpen)
    val leagueWeekName: String get() = RankingsText.leagueWeekName(leagueWeekKey, leagueNow)
    val isLeaguePastWeek: Boolean get() = !TeamLeagueWeekNavigator.isCurrentWeek(leagueWeekKey, leagueNow.timeIntervalSince1970)
    val canStepLeagueWeekBack: Boolean get() = TeamLeagueWeekNavigator.canStepBack(leagueWeekKey, leagueNow.timeIntervalSince1970)
    val canStepLeagueWeekForward: Boolean get() = TeamLeagueWeekNavigator.canStepForward(leagueWeekKey, leagueNow.timeIntervalSince1970)
    val showsLeagueWeekNavigation: Boolean get() = leagueWeekOffsetSupported

    /** 보던 주를 이번 주로 되돌린다. **요청은 부르는 쪽이 낸다.** */
    private fun syncLeagueWeekToCurrent() {
        val current = TeamLeagueWeekNavigator.currentKey(nowSeconds())
        leagueWeekAnchor = current
        if (leagueWeekKey == current) return
        leagueSerial += 1
        leagueWeekKey = current
        league = emptyList()
        leagueState = RankingsLoadState()
    }

    /** 주 롤오버 되돌림(열어 둔 채 월요일 0시를 넘긴 경우). 판정은 **앵커**다. */
    private fun rollLeagueWeekIfNeeded() {
        if (leagueWeekAnchor == TeamLeagueWeekNavigator.currentKey(nowSeconds())) return
        syncLeagueWeekToCurrent()
    }

    /** 주 이동(`-1` = ◂ 과거 · `+1` = ▸ 현재 쪽). 값이 안 바뀌면 요청도 없다. */
    fun stepLeagueWeek(delta: Int) {
        if (!leagueWeekOffsetSupported) return
        val keyBeforeRoll = leagueWeekKey
        rollLeagueWeekIfNeeded()
        val snapped = leagueWeekKey != keyBeforeRoll
        val next = TeamLeagueWeekNavigator.step(leagueWeekKey, delta, nowSeconds())
        if (next == leagueWeekKey) {
            // 스냅이 행을 비웠으므로 채워 줄 사람이 여기밖에 없다(폰 리그엔 주기 타이머가 없다).
            if (snapped) {
                leagueState = leagueState.copy(isLoading = true)
                launch { loadLeague() }
            }
            return
        }
        leagueSerial += 1
        leagueWeekKey = next
        league = emptyList()
        leagueState = RankingsLoadState(isLoading = true)
        launch { loadLeague() }
    }

    suspend fun loadLeague() {
        if (!context.sessionStore.isSignedIn) return
        rollLeagueWeekIfNeeded()
        leagueSerial += 1
        val serial = leagueSerial
        val weekKey = leagueWeekKey
        val weekOffset = TeamLeagueWeekNavigator.offset(weekKey, nowSeconds())
        val generation = context.generation
        val groupMode = isGroupMode
        leagueInflightGroupMode = groupMode
        leagueState = leagueState.copy(isLoading = true, hasFailed = false)
        try {
            val service = context.service
            // 〔판 10〕 두 모드 모두 team_league 먼저 — legacy 에서만 함수 없음 · not_enabled 면 옛 team_weekly_leaderboard 로 한 번 접는다(§13-6 A).
            val page = context.withSessionRetry { session -> service.loadLeaguePage(session.accessToken, weekOffset.toLong(), groupMode) }
            if (generation != context.generation || serial != leagueSerial) return
            if (page == null) {
                if (weekKey != leagueWeekKey) return
                leagueState = leagueState.copy(hasFailed = true)
                return
            }
            leagueLoadedGroupMode = groupMode
            val sorted = page.entries.sortedForLeague(collation)
            val now = context.clock.now()
            // ── ① 옛 서버(p_week_offset 모름) ── 돌아온 행은 **이번 주**다. 추가 요청도 내지 않는다.
            if (!page.supportsWeekOffset) {
                leagueWeekOffsetSupported = false
                val current = TeamLeagueWeekNavigator.currentKey(now.timeIntervalSince1970)
                leagueWeekAnchor = current
                leagueWeekKey = current
                league = sorted
                leagueState = leagueState.copy(hasLoaded = true, hasFailed = false, loadedAt = now)
                return
            }
            leagueWeekOffsetSupported = true
            // ── ② 늦은 응답: 기다리는 사이 주를 옮겼으면 화면엔 안 꽂는다.
            if (weekKey != leagueWeekKey) return
            // ── ③ 서버가 답한 주를 따른다(조회 중 월요일 0시를 넘긴 경우의 유일한 어긋남).
            val answered = page.serverWeekStart ?: weekKey
            if (answered != leagueWeekKey) {
                leagueWeekKey = answered
                if (answered == TeamLeagueWeekNavigator.currentKey(now.timeIntervalSince1970)) leagueWeekAnchor = answered
            }
            if (league != sorted) league = sorted
            leagueState = leagueState.copy(hasLoaded = true, hasFailed = false, loadedAt = now)
        } catch (error: Throwable) {
            if (generation != context.generation || serial != leagueSerial || weekKey != leagueWeekKey) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            leagueState = leagueState.copy(hasFailed = true)
        } finally {
            // 순번만 본다 — 여기에 주 키를 넣으면 '서버 주 채택' 갈래에서 "불러오는 중"이 영영 남는다(맥이 두 번 고친 결함).
            if (serial == leagueSerial) {
                leagueState = leagueState.copy(isLoading = false)
                leagueInflightGroupMode = null
            }
        }
    }

    // ---------------------------------------------------------------- AI 토큰

    val myUserID: String? get() = context.sessionStore.userID

    /** 오늘(KST) 키 — 행의 "오늘 +N" 판정. */
    val todayKey: String get() = TokenUsageDayKey.current(context.clock.now())

    val isCurrentTokenMonth: Boolean get() = !TokenBoardMonthNavigator.canStepForward(tokenMonth, nowSeconds())

    val tokenTitle: String get() = RankingsText.tokenTitle(tokenMonth, context.clock.now())

    /** 달 이동(-1 과거 · +1 미래). 미래는 이번 달로 막힌다 — 값이 그대로면 요청도 없다. */
    fun stepTokenMonth(delta: Int) {
        val now = context.clock.now()
        val next = TokenBoardMonthNavigator.step(tokenMonth, delta, now.timeIntervalSince1970)
        if (next == tokenMonth) return
        tokenSerial += 1
        tokenMonth = next
        tokenMonthFollowsCurrent = next == TokenUsageMonthKey.current(now)
        // 이전 달 행이 '이번 달인 척' 남지 않게 비우고 로드 전으로 되돌린다.
        tokenBoard = emptyList()
        tokenState = RankingsLoadState(isLoading = true)
        launch { loadTokens() }
    }

    suspend fun loadTokens() {
        if (!context.sessionStore.isSignedIn) return
        rollTokenMonthIfNeeded()
        tokenSerial += 1
        val serial = tokenSerial
        val month = tokenMonth
        val generation = context.generation
        val privacyStamp = privacyNoteSerial
        val query = queryFor(RankingsBoard.tokens)
        // 〔판 10〕 [전체] 인데 내가 안 켰다고 안다 — 서버는 빈 배열을 줄 뿐이니 묻지 않고 켜기 안내를 세운다(§13-6 H).
        if (needsOptIn(RankingsBoard.tokens)) {
            tokenBoard = emptyList()
            tokenLoadedQuery = query
            tokenInflightQuery = null
            // 받은 시각을 찍지 않는다 — 다른 자리(나 탭 설정)에서 켜고 돌아오면 다음 refreshIfStale 이 곧바로 다시 판단한다(망 없이 끝나는 판단이라 값싸다).
            tokenState = RankingsLoadState(hasLoaded = true)
            return
        }
        tokenInflightQuery = query
        tokenState = tokenState.copy(isLoading = true, hasFailed = false)
        val service = context.service
        try {
            coroutineScope {
                // 공개 여부는 독립 실패(못 읽으면 칩만 안 그린다). GET 한 번 — focus_mode 칸도 딸려 오지만 읽기만 하고 버린다(PATCH 금지).
                val privacy = async {
                    runCatching {
                        context.withSessionRetry { session -> service.fetchTokenUsageSettings(session.accessToken, session.userID).isPublic }
                    }.getOrNull()
                }
                val rows = try {
                    context.withSessionRetry { session -> service.fetchTokenBoard(session.accessToken, month, query) }
                } catch (error: Throwable) {
                    privacy.await()
                    if (generation != context.generation || serial != tokenSerial || month != tokenMonth) return@coroutineScope
                    if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return@coroutineScope
                    tokenState = tokenState.copy(hasFailed = true)
                    return@coroutineScope
                }
                val isPublic = privacy.await()
                if (generation != context.generation || serial != tokenSerial || month != tokenMonth) return@coroutineScope
                // 서버 행 그대로(공유 Codex 몫 · 총합은 서버가 나눈 값) — 정렬도 서버 total 로만.
                val entries = rows.toTokenBoardEntries().sortedByTotalDescending(collation)
                if (tokenBoard != entries) tokenBoard = entries
                tokenLoadedQuery = query
                // 조회가 떠 있는 사이 나 탭 저장이 끝났으면(칩이 이미 새 값) 옛 공개 여부로 되돌리지 않는다.
                if (isPublic != null && privacyStamp == privacyNoteSerial) myTokenUsagePublic = isPublic
                tokenState = tokenState.copy(hasLoaded = true, hasFailed = false, loadedAt = context.clock.now())
            }
        } finally {
            if (serial == tokenSerial) {
                tokenState = tokenState.copy(isLoading = false)
                tokenInflightQuery = null
            }
        }
    }

    /** 나 탭에서 공개 설정을 바꿨다(서버 저장 성공 뒤) — 내 행 "비공개" 칩을 바로 맞춘다. */
    fun noteTokenUsagePublic(isPublic: Boolean) {
        privacyNoteSerial += 1
        myTokenUsagePublic = isPublic
    }

    private fun rollTokenMonthIfNeeded() {
        val current = TokenUsageMonthKey.current(context.clock.now())
        if (!tokenMonthFollowsCurrent || tokenMonth == current) return
        tokenMonth = current
        tokenBoard = emptyList()
        tokenState = RankingsLoadState()
    }

    // ---------------------------------------------------------------- 미니게임

    fun select(kind: MiniGameKind) {
        if (kind == miniGameKind) return
        miniGameKind = kind
        miniGameSerial += 1
        miniGameBoard = emptyList()
        miniGameWinner = null
        // 옛 게임의 역대 줄이 새 게임 이름을 달고 남지 않게 어느 보기든 비운다(순번을 올려 떠 있는 응답도 여기서 버린다).
        miniGameAllTimeSerial += 1
        clearMiniGameAllTime()
        if (miniGameScope == MiniGameBoardScope.allTime) {
            // 오늘 표는 안 받는다 — [오늘] 로 돌아갈 때 hasLoaded 가 없으니 그때 받는다.
            miniGameState = RankingsLoadState()
            launchMiniGameAllTime()
        } else {
            miniGameState = RankingsLoadState(isLoading = true)
            launch { loadMiniGame() }
        }
    }

    /**
     * 머리 [오늘 | 역대] 전환. 같은 쪽을 다시 누르면 아무 일도 없고, 받는 판단은 [refreshIfStale] 하나다 — 오가며 눌러도 30초 안의 표는 다시 묻지 않고,
     * 실패한 표는 다시 묻는다. 미니게임 판이 아니면 값만 기억한다(그 판을 열 때 받는다).
     */
    fun select(scope: MiniGameBoardScope) {
        if (scope == miniGameScope) return
        miniGameScope = scope
        if (board != RankingsBoard.minigame) return
        refreshIfStale()
    }

    /** 내 오늘 순위(1부터). 없으면 null. */
    val myMiniGameRank: Int?
        get() {
            val me = myUserID ?: return null
            val index = miniGameBoard.indexOfFirst { it.userID == me }
            return if (index >= 0) index + 1 else null
        }

    val miniGamePlayers: Int get() = miniGameBoard.size

    /** 오늘 한 사람 수를 **안다**(실패로 0 인 값을 "아무도 안 했다"로 말하지 않는다). */
    val knowsMiniGamePlayerCount: Boolean
        get() = MobileLoadKnowledge.knowsCount(miniGameBoard.isNotEmpty(), miniGameState.hasLoaded, miniGameState.hasFailed)

    /** 오늘 순위 + 어제 1등. 두 조회는 **독립 실패**. 함수가 없는 서버(PGRST202)는 실패가 아니라 "아직 없음"으로 조용히 접는다. */
    suspend fun loadMiniGame() {
        if (!context.sessionStore.isSignedIn) return
        miniGameSerial += 1
        val serial = miniGameSerial
        val kind = miniGameKind
        val generation = context.generation
        val query = queryFor(RankingsBoard.minigame)
        if (needsOptIn(RankingsBoard.minigame)) {
            miniGameBoard = emptyList()
            miniGameWinner = null
            miniGameLoadedQuery = query
            miniGameInflightQuery = null
            // 받은 시각을 찍지 않는다(토큰 판과 같은 까닭).
            miniGameState = RankingsLoadState(hasLoaded = true)
            return
        }
        miniGameInflightQuery = query
        miniGameState = miniGameState.copy(isLoading = true, hasFailed = false)
        val service = context.service
        try {
            try {
                val entries = context.withSessionRetry { session -> service.fetchMiniGameBoard(session.accessToken, kind.rawValue, null, query) }
                if (generation != context.generation || serial != miniGameSerial || kind != miniGameKind) return
                val sorted = entries.sortedForMiniGameBoard(collation)
                if (miniGameBoard != sorted) miniGameBoard = sorted
                miniGameLoadedQuery = query
                miniGameState = miniGameState.copy(hasLoaded = true, hasFailed = false, loadedAt = context.clock.now())
            } catch (error: Throwable) {
                if (generation != context.generation || serial != miniGameSerial || kind != miniGameKind) return
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
                miniGameState = if (error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
                    miniGameState.copy(hasLoaded = true, loadedAt = context.clock.now())
                } else {
                    miniGameState.copy(hasFailed = true)
                }
                return
            }
            val winner = runCatching {
                context.withSessionRetry { session -> service.fetchMiniGameYesterdayWinner(session.accessToken, kind.rawValue, query) }
            }.getOrNull()
            if (generation != context.generation || serial != miniGameSerial || kind != miniGameKind) return
            if (miniGameWinner != winner) miniGameWinner = winner
        } finally {
            if (serial == miniGameSerial) {
                miniGameState = miniGameState.copy(isLoading = false)
                miniGameInflightQuery = null
            }
        }
    }

    // ---------------------------------------------------------------- 미니게임 역대

    /** [역대] 빈 자리 문구. 판정은 [게임] 탭과 같은 한 벌이다(실패 → 준비 중 → 불러오는 중 → 아직 없음). */
    val miniGameAllTimeEmptyText: String
        get() = GamesMiniGameText.allTimeEmpty(miniGameAllTimeState.hasFailed, miniGameAllTimeState.hasLoaded, miniGameAllTimeUnavailable)

    /** [역대] 빈 자리에 [다시 시도] 를 다는가 — 한 번도 못 받았고 마지막 조회가 실패했을 때만. "준비 중"은 hasLoaded 라 여기 안 걸린다. */
    val miniGameAllTimeShowsRetry: Boolean get() = miniGameAllTimeState.hasFailed && !miniGameAllTimeState.hasLoaded

    /**
     * `minigame_alltime_board` 를 받아 보고 있는 게임의 역대 표에 반영한다. 버리는 응답: 계정 세대가 바뀌었다 · 뒤에 떠난 요청이 있다(순번) · 게임이 바뀌었다.
     * 실패는 셋으로 가른다.
     *  · 함수 없는 서버(PGRST202 · 본문 없는 404) → 준비 중(빈 표 + [miniGameAllTimeUnavailable]).
     *  · 그 밖 → 실패. 이미 그린 줄은 그대로 둔다.
     *  · 취소 → 아무것도 안 바꾼다. 떠날 때 지운 실패 표시까지 되돌린다 — 안 되돌리면 [다시 시도] 를 누른 조회가 취소됐을 때 버튼도 돌이도 없는 카드로 굳는다.
     */
    suspend fun loadMiniGameAllTime() {
        if (!context.sessionStore.isSignedIn) return
        miniGameAllTimeSerial += 1
        val serial = miniGameAllTimeSerial
        val kind = miniGameKind
        val generation = context.generation
        val failedBefore = miniGameAllTimeState.hasFailed
        val query = queryFor(RankingsBoard.minigame)
        if (needsOptIn(RankingsBoard.minigame)) {
            miniGameAllTime = emptyList()
            miniGameAllTimeLoadedQuery = query
            miniGameAllTimeInflightQuery = null
            // 받은 시각을 찍지 않는다(토큰 판과 같은 까닭).
            miniGameAllTimeState = RankingsLoadState(hasLoaded = true)
            return
        }
        miniGameAllTimeInflightQuery = query
        miniGameAllTimeState = miniGameAllTimeState.copy(isLoading = true, hasFailed = false)
        val service = context.service
        try {
            val entries = context.withSessionRetry { session -> service.fetchMiniGameAllTimeBoard(session.accessToken, kind.rawValue, query) }
            if (generation != context.generation || serial != miniGameAllTimeSerial || kind != miniGameKind) return
            val sorted = entries.sortedForMiniGameAllTimeBoard()
            if (miniGameAllTime != sorted) miniGameAllTime = sorted
            miniGameAllTimeLoadedQuery = query
            miniGameAllTimeUnavailable = false
            miniGameAllTimeState = miniGameAllTimeState.copy(hasLoaded = true, hasFailed = false, loadedAt = context.clock.now())
        } catch (error: Throwable) {
            if (generation != context.generation || serial != miniGameAllTimeSerial || kind != miniGameKind) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) {
                miniGameAllTimeState = miniGameAllTimeState.copy(hasFailed = failedBefore)
                return
            }
            if (BlockReportRules.isMissingFunction(miniGameServiceErrorFacts(error))) {
                miniGameAllTime = emptyList()
                miniGameAllTimeUnavailable = true
                miniGameAllTimeState = miniGameAllTimeState.copy(hasLoaded = true, loadedAt = context.clock.now())
            } else {
                miniGameAllTimeState = miniGameAllTimeState.copy(hasFailed = true)
            }
        } finally {
            if (serial == miniGameAllTimeSerial) {
                miniGameAllTimeState = miniGameAllTimeState.copy(isLoading = false)
                miniGameAllTimeInflightQuery = null
            }
        }
    }

    /** 조회를 띄운다. "불러오는 중"을 **여기서 먼저** 세운다 — [refreshIfStale] 의 isLoading 가드가 같은 틱의 둘째 호출을 막고, 첫 그림이 빈 표 문구로 깜빡이지 않는다. 뒤에서 다른 보기로 바뀌어도 이 조회는 끝까지 돌아 깃발을 내린다. */
    private fun launchMiniGameAllTime() {
        miniGameAllTimeState = miniGameAllTimeState.copy(isLoading = true)
        launch { loadMiniGameAllTime() }
    }

    private fun clearMiniGameAllTime() {
        miniGameAllTime = emptyList()
        miniGameAllTimeState = RankingsLoadState()
        miniGameAllTimeUnavailable = false
        miniGameAllTimeLoadedQuery = null
        miniGameAllTimeInflightQuery = null
    }

    // ---------------------------------------------------------------- 〔판 10〕 미니게임 상금 글자

    /** 상금 줄 아래 한 줄(group — 상금은 전체 순위를 켠 사람끼리, ⚑1). legacy 는 null(판 9 그대로). */
    val miniGamePrizeNote: String? get() = if (isGroupMode) RankingsText.prizeAmongGlobal else null

    /** 정족수 줄을 그리는가 — group 의 [내 그룹] 표는 상금 겨루는 사람(전체 순위 켠 사람)과 다른 모음이라 사람 수로 지급 조건을 말하지 않는다. */
    val showsMiniGameQuorum: Boolean get() = !isGroupMode || scopeFor(RankingsBoard.minigame) == RankingsScope.all

    /** 어제 1등 머리(group 은 보고 있는 범위 — [전체] = 상금 1등 · [내 그룹] = 그 범위 1등). */
    val yesterdayChampionTitle: String get() = RankingsText.yesterdayChampionTitle(isGroupMode, scopeFor(RankingsBoard.minigame))

    // ---------------------------------------------------------------- 내부

    private fun launch(body: suspend () -> Unit) {
        inflight.removeAll { it.isCancelled || it.isCompleted }
        inflight += scope.launch { body() }
        if (inflight.size > 8) repeat(inflight.size - 8) { inflight.removeAt(0) }
    }

    companion object {
        /** 이만큼 지난 판은 탭 표시·active 때 다시 읽는다. */
        const val staleSeconds: Double = 30.0
    }
}
