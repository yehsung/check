// 계약: server-contract.md §3-2(team_update · team_requests · team_request_decide · team_set_role · team_kick · team_leave · team_disband · team_set_my_prefs) · checkcore-group-layer.md §4-2 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-03 뼈대〕 그룹 상세 · 설정 · 받은 요청 · 그룹원 목적지의 몸통 — **WP-08 몫**. 등록 자리(지금 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥐고,
// 몸통은 WP-08 이 이 파일만 고쳐 바꾼다. 지금은 자리표시다.
package com.yehsung.aingcheck.android.screens.groups

import androidx.navigation.NavGraphBuilder
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderLink
import com.yehsung.aingcheck.android.shell.PlaceholderScreen

private const val OWNER = "WP-08 그룹 관리"

/** 지금 탭 그래프 안: [Dest.GroupDetail] · [Dest.GroupSettings] · [Dest.GroupRequests] · [Dest.GroupMembers]. 대화방([Dest.TeamChat])은 메시지 탭 그래프. */
internal fun NavGraphBuilder.groupManageEntries(deps: GroupNavDeps) {
    shellScreen<Dest.GroupDetail> {
        val teamId = it.toRoute<Dest.GroupDetail>().teamId
        PlaceholderScreen(
            "그룹", OWNER, detail = teamId,
            links = listOf(
                PlaceholderLink("설정") { deps.open(Dest.GroupSettings(teamId)) },
                PlaceholderLink("가입 요청") { deps.open(Dest.GroupRequests(teamId)) },
                PlaceholderLink("그룹원") { deps.open(Dest.GroupMembers(teamId)) },
                PlaceholderLink("대화방") { deps.open(Dest.TeamChat(teamId)) },
            ),
        )
    }
    shellScreen<Dest.GroupSettings> { PlaceholderScreen("그룹 설정", OWNER, detail = it.toRoute<Dest.GroupSettings>().teamId) }
    shellScreen<Dest.GroupRequests> { PlaceholderScreen("가입 요청", OWNER, detail = it.toRoute<Dest.GroupRequests>().teamId) }
    shellScreen<Dest.GroupMembers> { PlaceholderScreen("그룹원", OWNER, detail = it.toRoute<Dest.GroupMembers>().teamId) }
}
