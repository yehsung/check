// 계약: server-contract.md §3-6(team_chat_page · team_chat_send · team_chat_mark_read · team_chat_unread) · §5-1 team_chat · checkcore-group-layer.md §4-4 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-03 뼈대〕 그룹 대화방 한 방 목적지의 몸통 — **WP-12 몫**. 등록 자리(메시지 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥐고, 몸통은 WP-12 가
// 이 파일만 고쳐 바꾼다. 탭 막대 숨김은 ShellTabBarRules 의 [Dest.TeamChat] 줄(1:1 대화와 같다). 지금은 자리표시다.
package com.yehsung.aingcheck.android.screens.groupchat

import androidx.navigation.NavGraphBuilder
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderScreen

private const val OWNER = "WP-12 그룹 대화방"

/** 메시지 탭 그래프 안: [Dest.TeamChat]. */
internal fun NavGraphBuilder.teamChatEntries(deps: GroupNavDeps) {
    shellScreen<Dest.TeamChat> { PlaceholderScreen("그룹 대화방", OWNER, detail = it.toRoute<Dest.TeamChat>().teamId) }
}
