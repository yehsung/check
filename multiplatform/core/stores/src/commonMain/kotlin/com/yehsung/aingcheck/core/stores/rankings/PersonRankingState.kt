// 계약: server-contract.md §3-3 `team_person_ranking(p_team_id, p_week_offset 0~6)` — 그 그룹에 보이기 켠 사람만 · 보는 사람이 들어온 주보다
//       앞선 주는 `rows:[]`(not_member 아님) · status ok · not_member · invalid · §13-6 A(legacy = not_enabled) · §13-6 I(rows[].person 중첩) (g1)
//       · WBS WP-10 '사람별 순위' · layout-B.md(순위 탭 그룹 칩 = 그 그룹 사람별 순위 · 지금 탭과 고르기 함께 움직임)
package com.yehsung.aingcheck.core.stores.rankings

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchPersonRanking
import com.yehsung.aingcheck.core.rules.insights.TeamLeagueWeekNavigator
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ServerInstant

/**
 * 그룹 안 사람별 이번 주(또는 지난 6주) 근무 순위 — 순위 탭 리그 판의 [내 그룹] 칸(group 모드 · 그룹 화면 문이 열렸을 때만). 순위 스토어가 쥐고
 * 조회를 띄운다. 어느 그룹인지는 **지금 탭과 같은 고른 그룹**(세션 `selectedGroupID`)이다 — 이 상태는 [teamID] 로 '줄이 어느 그룹 것인지'만 든다.
 *
 * 주 이동은 리그 주 이동과 같은 규칙(KST 월요일 키 · 0~6주 · 앵커 — [TeamLeagueWeekNavigator])을 쓰되 값은 따로 든다(리그와 사람별을 오가도 서로의
 * 주를 끌지 않는다). 정렬은 서버 `rank`(없으면 서버 순서 그대로).
 */
class PersonRankingState internal constructor(private val context: SessionContext) {
    /** 지금 [rows] 가 어느 그룹 것인가(null = 아직 안 읽음). */
    var teamID: String? by mutableStateOf(null)
        private set

    var rows: List<PersonRankRow> by mutableStateOf(emptyList())
        private set

    var state: RankingsLoadState by mutableStateOf(RankingsLoadState())
        private set

    /** 서버가 `not_member` 라고 했다(나가게 됐거나 내보내짐) — 소속을 다시 읽게 한다. */
    var notMember: Boolean by mutableStateOf(false)
        private set

    /** 보고 있는 주(KST 월요일 'YYYY-MM-DD'). */
    var weekKey: String by mutableStateOf("")
        private set

    private var weekAnchor: String = ""
    private var serial = 0

    init {
        val current = TeamLeagueWeekNavigator.currentKey(nowSeconds())
        weekKey = current
        weekAnchor = current
    }

    private fun nowSeconds(): Double = context.clock.now().timeIntervalSince1970

    val now: SwiftDate get() = context.clock.now()
    val isPastWeek: Boolean get() = !TeamLeagueWeekNavigator.isCurrentWeek(weekKey, nowSeconds())
    val canStepBack: Boolean get() = TeamLeagueWeekNavigator.canStepBack(weekKey, nowSeconds())
    val canStepForward: Boolean get() = TeamLeagueWeekNavigator.canStepForward(weekKey, nowSeconds())

    /** 표에 그릴 줄(서버 순위 순 — 순위가 없으면 받은 차례). */
    val ordered: List<PersonRankRow> get() = rows.withIndex().sortedWith(compareBy({ it.value.rank ?: Long.MAX_VALUE }, { it.index })).map { it.value }

    /** 보이는 순위 숫자(서버 순위, 없으면 차례). */
    fun displayRank(index: Int, row: PersonRankRow): Int = row.rank?.toInt() ?: (index + 1)

    /**
     * 보고 있는 주가 내가 그 그룹에 들어온 주보다 앞선가(`joined_at` 은 team_mine). 모르면 false — '들어오기 전'을 지어내지 않는다.
     * 경계는 KST 월요일(서버와 같은 달력).
     */
    fun isBeforeJoin(joinedAt: String?): Boolean {
        val joined = ServerInstant.parse(joinedAt) ?: return false
        val joinWeek = TeamLeagueWeekNavigator.currentKey(joined.timeIntervalSince1970)
        return weekKey < joinWeek
    }

    fun emptyText(joinedAt: String?): String = RankingsText.peopleEmptyText(
        state.hasLoaded, state.isLoading, state.hasFailed, notMember, beforeJoin = state.hasLoaded && rows.isEmpty() && isBeforeJoin(joinedAt),
    )

    /** 이 그룹 · 이 주를 다시 읽어야 하나(다른 그룹 · 못 읽음 · 실패 · 이번 주가 낡음). 과거 주는 끝난 기록이라 한 번 읽으면 그대로다. */
    fun needsLoad(teamID: String, staleSeconds: Double): Boolean {
        rollWeekIfNeeded()
        if (state.isLoading && teamID == this.teamID) return false
        if (teamID != this.teamID || !state.hasLoaded || state.hasFailed) return true
        if (isPastWeek) return false
        val at = state.loadedAt ?: return true
        return context.clock.now().timeIntervalSince(at) >= staleSeconds
    }

    /** 이번 주로 되돌린다(탭 진입 · 판 고르기). 바뀌었으면 줄을 비우고 true. */
    fun syncWeekToCurrent(): Boolean {
        val current = TeamLeagueWeekNavigator.currentKey(nowSeconds())
        weekAnchor = current
        if (weekKey == current) return false
        serial += 1
        weekKey = current
        rows = emptyList()
        state = RankingsLoadState()
        return true
    }

    private fun rollWeekIfNeeded() {
        if (weekAnchor == TeamLeagueWeekNavigator.currentKey(nowSeconds())) return
        syncWeekToCurrent()
    }

    /** 주 이동(-1 = 과거 · +1 = 이번 주 쪽). 값이 바뀌었으면 줄을 비우고 '불러오는 중'으로 세운 뒤 true — 부르는 쪽이 [load] 를 띄운다. */
    fun step(delta: Int): Boolean {
        rollWeekIfNeeded()
        val next = TeamLeagueWeekNavigator.step(weekKey, delta, nowSeconds())
        if (next == weekKey) return false
        serial += 1
        weekKey = next
        rows = emptyList()
        notMember = false
        state = RankingsLoadState(isLoading = true)
        return true
    }

    /** 조회를 띄우기 직전 — 그룹을 맞추고 '불러오는 중'을 먼저 세운다. */
    internal fun markLoading(teamID: String) {
        beginGroup(teamID)
        if (!state.isLoading) state = state.copy(isLoading = true)
    }

    /** 고른 그룹이 바뀌었다 — 옛 그룹 줄이 새 그룹 이름 아래 남지 않게 비운다. */
    fun beginGroup(teamID: String) {
        if (teamID == this.teamID) return
        serial += 1
        this.teamID = teamID
        rows = emptyList()
        notMember = false
        state = RankingsLoadState(isLoading = true)
    }

    /**
     * `team_person_ranking(teamID, 주)` 를 읽는다. 버리는 응답: 세대가 바뀜 · 뒤에 떠난 요청이 있음(순번) · 주나 그룹이 바뀜.
     * 함수 없음(legacy · 옛 서버) · `not_enabled` · `invalid` 는 실패로, `not_member` 는 [notMember] 로 + 소속 다시 읽기.
     */
    suspend fun load(teamID: String) {
        if (!context.sessionStore.isSignedIn) return
        rollWeekIfNeeded()
        beginGroup(teamID)
        serial += 1
        val mine = serial
        val week = weekKey
        val offset = TeamLeagueWeekNavigator.offset(week, nowSeconds())
        val generation = context.generation
        state = state.copy(isLoading = true, hasFailed = false)
        try {
            val page = context.withSessionRetry { s -> context.service.fetchPersonRanking(s.accessToken, teamID, offset.toLong()) }
            if (generation != context.generation || mine != serial || week != weekKey || teamID != this.teamID) return
            when {
                page == null -> state = state.copy(hasFailed = true)
                page.status == RPCStatus.notMember -> {
                    rows = emptyList()
                    notMember = true
                    state = state.copy(hasLoaded = true, hasFailed = false, loadedAt = context.clock.now())
                    context.sessionStore.refreshProfile()
                }
                !RPCStatus.isOK(page.status) -> state = state.copy(hasFailed = true)
                else -> {
                    val next = page.rows.orEmpty()
                    if (rows != next) rows = next
                    notMember = false
                    state = state.copy(hasLoaded = true, hasFailed = false, loadedAt = context.clock.now())
                }
            }
        } catch (error: Throwable) {
            if (generation != context.generation || mine != serial || week != weekKey || teamID != this.teamID) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            state = state.copy(hasFailed = true)
        } finally {
            if (mine == serial) state = state.copy(isLoading = false)
        }
    }

    fun reset() {
        serial += 1
        teamID = null
        rows = emptyList()
        state = RankingsLoadState()
        notMember = false
        val current = TeamLeagueWeekNavigator.currentKey(nowSeconds())
        weekKey = current
        weekAnchor = current
    }
}
