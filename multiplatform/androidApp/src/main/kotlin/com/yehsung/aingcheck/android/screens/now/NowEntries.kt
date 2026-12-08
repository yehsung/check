// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 3bd04bd (NowTab — 경로 · 주간 목표 시트 · 위젯 탭 딥링크는 탭 자체)
//
// 지금 탭 진입 함수(조립 K11 이 NavGraph 의 자리표시 줄을 이것으로 바꾼다 — assembly.md). aingcheck://now(위젯 탭)는 탭 자체라 쌓는 화면이 없다.
package com.yehsung.aingcheck.android.screens.now

import com.yehsung.aingcheck.android.screens.stage.AingStage
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RankingsBoard
import com.yehsung.aingcheck.android.screens.groups.groupInviteDestination
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.session.app.AppLinks
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.theme.AingDimens

/**
 * 지금 탭 뿌리(Dest.NowHome). [openRoute] 는 다른 탭 화면을 연다(말 걸기 → 메시지 탭 대화 — 셸의 ShellNavigator.open).
 * [work] 는 폰 근무 문(W2-f NowStorePhoneWork — 없으면 버튼 줄 없음). [characterID] 는 나 탭이 아는 착용 캐릭터.
 *
 * 〔판 10 · WP-06〕 그룹 입구(B안): 칩 [+ 그룹] → 내 그룹 목록 · 카드 → 그룹 화면 · 톱니 → 그룹 설정 · [초대] → 초대 시트(WP-08 — 공유 시트는 그 안의
 * [초대 링크 보내기]) · [대화방] → 그 그룹 대화방(탭 막대를 숨기는 방이라 뒤로가 지금 탭으로 온다) · [순위] → 순위 탭(칩 고르기가 함께 움직인다) ·
 * 개인 안내 카드 → 만들기 · 찾기 · 코드. 목적지는 WP-03 이 등록했고 몸통은 각 WP 몫이다. 목표 시트 · 명단은 group 모드에서 고른 그룹 id 를 싣는다
 * (legacy = null — 판 9 지금 팀). [groups] · [teamChat] 은 앱 조립의 그룹 · 대화방 스토어(한 줄 알림 · [대화방 n] — 없으면 그 줄 · 단추 없음).
 * 〔판 10 · WP-17 검토〕 [focus] = 제목 오른쪽 위 [집중] 단추의 주인(메시지 스토어 — layout-B). 없으면 단추 없음.
 */
@Composable
fun NowHomeEntry(
    store: NowStore,
    work: NowWorkActions?,
    characterID: String?,
    open: (Any) -> Unit,
    openRoute: (AingRoute) -> Unit,
    modifier: Modifier = Modifier,
    groups: GroupsStore? = null,
    teamChat: TeamChatStore? = null,
    focus: MessagesStore? = null,
    personProfile: PersonProfileDeps? = null,
) {
    val context = LocalContext.current
    NowScreen(
        store = store,
        work = work,
        characterID = characterID,
        onTalk = { peer -> AingRoute.safeId(peer)?.let { openRoute(AingRoute.Message(it)) } },
        onEditGoal = { open(Dest.TeamGoalSheet(groupTeamID(store))) },
        onOpenTeamRoster = { open(Dest.TeamRoster(groupTeamID(store))) },
        groupNav = NowGroupNav(
            openGroups = { open(Dest.Groups) },
            openGroup = { teamId -> open(Dest.GroupDetail(teamId)) },
            openCreate = { open(Dest.GroupCreate) },
            openFind = { open(Dest.GroupFind) },
            openJoin = { open(Dest.GroupJoin()) },
            openChat = { teamId -> open(Dest.TeamChat(teamId)) },
            // [초대] = WP-08 초대 시트(그룹 상세 [초대하기] · 설정 [초대 코드 · 링크]와 같은 한 벌 — 코드 · 링크 공유 · 바꾸기 · 승인 · 요청을 역할별로).
            openInvite = { teamId -> open(groupInviteDestination(teamId)) },
            openRankings = { openRoute(AingRoute.Rankings(RankingsBoard.LEAGUE)) },
            openSettings = { teamId -> open(Dest.GroupSettings(teamId)) },
        ),
        groups = groups,
        teamChat = teamChat,
        focus = focus,
        personProfile = personProfile,
        // 〔새 디자인 2단계 · C18〕 내 카드 위 무대 = 살아 있는 아잉이(나 탭과 같은 재생기) — 받침 · 그림자 · 발밑 빛 없이(카드 뒤에 선다).
        stage = { spec, m -> AingStage(spec.characterId, spec.mood, m, artSize = spec.artSize, floor = spec.floor, shadow = spec.shadow, interactive = false) },
        // 업데이트 필요 화면과 같은 목적지(AppLinks — https 라 스토어 앱이 없어도 브라우저가 연다).
        onOpenUpdate = {
            AppLinks.updateDestination(ClientPlatform.ANDROID)?.let { url ->
                try {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (_: ActivityNotFoundException) {
                    // 열 앱이 없다 — 줄은 그대로 남는다.
                }
            }
        },
        modifier = modifier,
    )
}

/** 〔판 10〕 group 모드면 고른 그룹 id(목표 시트 · 명단 목적지 인자), legacy 는 null(판 9 지금 팀). */
internal fun groupTeamID(store: NowStore): String? = if (store.isGroupMode) store.membership?.teamID else null

/** 주간 목표 시트(Dest.TeamGoalSheet). 저장하면 닫는다. */
@Composable
fun TeamGoalSheetEntry(store: NowStore, dismiss: () -> Unit) {
    NowGoalSheet(store, onClose = dismiss)
}

/** 팀 합류 시트(Dest.TeamJoinSheet) — 무소속 카드와 같은 한 벌을 시트로. 팀이 정해지면 스토어가 지금 탭을 다시 그린다. */
@Composable
fun TeamJoinSheetEntry(store: NowStore, dismiss: () -> Unit) {
    Column {
        SheetHeader(NowText.noTeamTitle, dismiss, closeLabel = NowText.close)
        Box(Modifier.padding(horizontal = AingDimens.sideMargin)) { NowTeamJoinSection(store.teamJoin) }
    }
}

/** 우리 팀 전체 명단(Dest.TeamRoster). 〔프로필 12-05〕 [profile] 이 있으면 줄을 누르면 프로필 시트. */
@Composable
fun TeamRosterEntry(store: NowStore, onBack: () -> Unit, profile: PersonProfileDeps? = null) {
    TeamRosterScreen(store, onBack, profile = profile)
}
