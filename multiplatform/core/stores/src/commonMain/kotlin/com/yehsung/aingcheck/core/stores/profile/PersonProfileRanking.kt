// 계약: server-contract.md §3-3 team_person_ranking(p_team_id, p_week_offset 0) — 순위 탭이 이미 부르는 함수(새 RPC 아님)
//
// 〔다음 판 · 프로필 12-05〕 프로필 시트의 '이번 주 순위' 칸 재료. 순위 탭 상태(`RankingsStore.people`)는 건드리지 않는다 — `PersonRankingState.beginGroup` 이
// 줄을 비우고, 순위 탭이 지난주를 보고 있을 수도 있다(인계 §6-3). 그래서 순위 탭이 같은 그룹 이번 주를 이미 읽었으면 그 줄을 쓰고([fromRankings]),
// 아니면 이 작은 도우미가 따로 한 번 읽는다.
package com.yehsung.aingcheck.core.stores.profile

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchPersonRanking
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.core.wire.models.RPCStatus

class PersonProfileRanking(private val context: SessionContext) {
    var teamID: String? by mutableStateOf(null)
        private set
    var rows: List<PersonRankRow> by mutableStateOf(emptyList())
        private set
    var load: PersonProfileLoad by mutableStateOf(PersonProfileLoad.Loading)
        private set
    private var serial = 0

    /** 이 그룹 이번 주 순위를 읽는다(`team_person_ranking(teamID, 0)`). 늦게 온 앞 요청 · 세대가 바뀐 응답은 버린다. */
    suspend fun load(teamID: String) {
        serial += 1
        val mine = serial
        this.teamID = teamID
        rows = emptyList()
        load = PersonProfileLoad.Loading
        if (!context.sessionStore.isSignedIn) {
            load = PersonProfileLoad.Failed
            return
        }
        val generation = context.generation
        try {
            val page = context.withSessionRetry { s -> context.service.fetchPersonRanking(s.accessToken, teamID, 0) }
            if (generation != context.generation || mine != serial) return
            if (page == null || !RPCStatus.isOK(page.status)) {
                load = PersonProfileLoad.Failed
                return
            }
            rows = page.rows.orEmpty()
            load = PersonProfileLoad.Loaded
        } catch (error: Throwable) {
            if (generation != context.generation || mine != serial) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) throw error
            load = PersonProfileLoad.Failed
        }
    }

    companion object {
        /** 순위 탭이 같은 그룹 · 이번 주를 이미 읽어 두었으면 그 줄(아니면 null — 따로 읽는다). */
        fun fromRankings(rankings: RankingsStore?, teamID: String): List<PersonRankRow>? {
            val people = rankings?.people ?: return null
            if (people.teamID == null || !PersonProfileRules.sameID(people.teamID, teamID)) return null
            if (people.isPastWeek || !people.state.hasLoaded || people.state.hasFailed || people.notMember) return null
            return people.ordered
        }
    }
}
