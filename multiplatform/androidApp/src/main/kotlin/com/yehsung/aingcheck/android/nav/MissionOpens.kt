// 〔판 16 · 12-18 기능 조사 17번 · 대표 #d_wqMeLLwyqyGx "지금 하기"〕 미션 줄 → 그 게임 · 할 일. 맥 0.4.8 MissionDestination 과 같은 목적지 표.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.screens.games.hub.GamesRoutes
import com.yehsung.aingcheck.core.stores.me.MissionDestination

object MissionOpens {
    /** 목적지가 사는 탭과 그 위에 쌓을 셸 목적지(뿌리면 null). 게임은 게임 탭 칸을 누른 것과 같은 목적지([GamesRoutes.destination]). */
    fun plan(destination: MissionDestination): Pair<AingTab, Any?>? = when (destination) {
        is MissionDestination.Game -> GamesRoutes.destination(destination.destination)?.let { AingTab.GAMES to it }
        MissionDestination.GamesHome -> AingTab.GAMES to null
        // 폰의 할 일은 지금 탭 본문에 산다(따로 화면이 없다).
        MissionDestination.Todos -> AingTab.NOW to null
    }

    /**
     * 연다 — 다른 탭 그래프의 목적지라 그 탭으로 옮겨 그 탭 스택에 쌓는다(나 탭 '내 그룹' 줄과 같은 길 — MeDestinations.open). 뒤로는 그 탭 안에서 돈다.
     * [onTabChanged] = 탭을 옮겼을 때(폰 라우터의 고른 탭 — 탭 막대 누름과 같은 고리).
     */
    fun open(destination: MissionDestination, navigator: ShellNavigator, onTabChanged: (AingTab) -> Unit) {
        val (tab, child) = plan(destination) ?: return
        if (child == null) navigator.selectTab(tab) else navigator.openInTab(tab, child)
        onTabChanged(tab)
    }
}
