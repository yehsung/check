// 원본: Sources/CheckMobileKit/Me/MeTab.swift @ 3bd04bd (MeTab — 탭 수명 · 하위 화면 목적지 · navigationDestination 표)
//
// 나 탭 껍데기(Android). 공용 루트(ui …/screens/me MeHomeScreen)를 감싸 탭 수명(tabDidAppear/Disappear)과 하위 화면 목적지(MeDestination → Dest)를 잇는다.
// 무대 자리([stage])는 W5-c 살아 있는 미리보기(androidApp …/screens/stage)가 채운다 — 크기 계약은 ui MeStageSpec(칸 138×144 dp).
// 조립(K11)은 NavGraph 의 MeHomePlaceholder 줄을 이 화면으로 바꾸고 [open] 에 NavController.navigate(MeDestinations.dest(it)) 를 넘긴다(assembly.md).
package com.yehsung.aingcheck.android.screens.me

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.MeDestination
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.ui.screens.me.MeHomeRules
import com.yehsung.aingcheck.ui.screens.me.MeHomeScreen
import com.yehsung.aingcheck.ui.screens.me.MeStageContent
import com.yehsung.aingcheck.ui.screens.me.MeStageDefaults

@Composable
fun MeHomeRouteScreen(
    store: MeStore,
    presence: MeStageMood?,
    open: (MeDestination) -> Unit,
    modifier: Modifier = Modifier,
    stage: MeStageContent = MeStageDefaults.Static,
    cakeGiftRow: @Composable () -> Unit = {},
    /** 〔판 10 · WP-03〕 내 그룹 소속('내 그룹' 줄). null 이면 지금처럼 팀 이름 줄(셸 시험 · 그룹 없는 조립). */
    groups: GroupsStore? = null,
) {
    val scope = rememberCoroutineScope()
    DisposableEffect(store) {
        store.tabDidAppear()
        onDispose { store.tabDidDisappear() }
    }
    // 서버 문은 StateFlow 라 모아서 읽는다(켜는 날 app_config 로 문이 열리면 줄이 바로 바뀐다). 목록 · 고른 그룹은 스토어의 화면 상태.
    val myGroups = groups?.let { g ->
        val gate = g.context.serverGate.stateFlow.collectAsState().value
        MeHomeRules.myGroupsRow(gate.groupsOpen, g.groups, g.selectedGroupID)
    }
    MeHomeScreen(store, presence, open, scope, modifier, stage = stage, cakeGiftRow = cakeGiftRow, myGroups = myGroups)
}

/** 나 탭 하위 화면(MeDestination) → 내비 목적지(Dest). 목적지가 아직 없는 화면은 null(보고 — 조립이 Dest 를 더한다). */
object MeDestinations {
    fun dest(destination: MeDestination): Any? = when (destination) {
        MeDestination.Shop -> Dest.Shop
        MeDestination.Characters -> Dest.CharacterPicker
        MeDestination.Profile -> Dest.Profile
        MeDestination.Feedback -> Dest.Feedback()
        MeDestination.Settings -> Dest.Settings
        MeDestination.Blocked -> Dest.BlockedPeople
        is MeDestination.Grass -> Dest.GrassDetail(destination.axis.name)
        // v1.0.13 「미션」 화면(W4-c ui/missions) — 7차 조립(K11)이 Dest.Missions 를 더해 이었다.
        MeDestination.Missions -> Dest.Missions
        // 〔판 10 · WP-03〕 '내 그룹' 줄 → 내 그룹 목록(지금 탭 그래프 — B안: 그룹 고르기 · 카드는 지금 탭에 산다).
        MeDestination.Groups -> Dest.Groups
    }
}
