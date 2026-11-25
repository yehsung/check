// 계약: server-contract.md §3-2(team_mine · team_create · team_public_list · team_preview · team_join) · checkcore-group-layer.md §4-2 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-03 뼈대〕 그룹 목록 · 만들기 · 공개 찾기 · 코드로 들어가기 목적지의 몸통 — **WP-07 몫**. 등록 자리(지금 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥐고,
// 화면 · 시트 모양(shellScreen ↔ dialog)과 몸통은 WP-07 이 이 파일만 고쳐 바꾼다. 지금은 자리표시다.
package com.yehsung.aingcheck.android.screens.groups

import androidx.navigation.NavGraphBuilder
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderLink
import com.yehsung.aingcheck.android.shell.PlaceholderScreen

private const val OWNER = "WP-07 그룹 목록"

/** 지금 탭 그래프 안: [Dest.Groups] · [Dest.GroupCreate] · [Dest.GroupFind] · [Dest.GroupJoin]. */
internal fun NavGraphBuilder.groupListEntries(deps: GroupNavDeps) {
    shellScreen<Dest.Groups> {
        PlaceholderScreen(
            "내 그룹", OWNER,
            links = listOf(
                PlaceholderLink("새 그룹 만들기") { deps.open(Dest.GroupCreate) },
                PlaceholderLink("공개 그룹 찾기") { deps.open(Dest.GroupFind) },
                PlaceholderLink("코드로 들어가기") { deps.open(Dest.GroupJoin()) },
            ),
        )
    }
    shellScreen<Dest.GroupCreate> { PlaceholderScreen("새 그룹 만들기", OWNER) }
    shellScreen<Dest.GroupFind> { PlaceholderScreen("공개 그룹 찾기", OWNER) }
    shellScreen<Dest.GroupJoin> { PlaceholderScreen("코드로 들어가기", OWNER, detail = it.toRoute<Dest.GroupJoin>().code) }
}
