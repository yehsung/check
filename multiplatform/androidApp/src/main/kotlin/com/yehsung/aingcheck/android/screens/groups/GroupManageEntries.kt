// 계약: server-contract.md §3-2(team_update · team_rotate_code · team_requests · team_request_decide · team_set_role · team_transfer_owner · team_kick ·
// team_leave · team_disband · team_set_my_prefs) · §3-3 team_status_board · §5-1 team · §13-2 ◇38 · §13-6 A·B·K · §13-7 ·
// checkcore-group-layer.md §4-2 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-08〕 그룹 상세 · 설정 · 받은 요청 · 그룹원 목적지의 몸통 + 초대 시트 목적지. 등록 자리(지금 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥔다.
// 앱 조립이 없으면(셸 시험 — deps.app == null) WP-03 자리표시를 그대로 그린다.
package com.yehsung.aingcheck.android.screens.groups

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.dialog
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderLink
import com.yehsung.aingcheck.android.shell.PlaceholderScreen
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupRequestsStore
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.ui.screens.groups.GroupGoneEffect
import com.yehsung.aingcheck.ui.screens.groups.GroupInfoActions
import com.yehsung.aingcheck.ui.screens.groups.GroupInfoScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupInvitePort
import com.yehsung.aingcheck.ui.screens.groups.GroupInviteSheet
import com.yehsung.aingcheck.ui.screens.groups.GroupMembersScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupGameBlocksScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupRequestsScreen
import androidx.activity.compose.BackHandler
import com.yehsung.aingcheck.ui.screens.groups.GroupSettingsActions
import com.yehsung.aingcheck.ui.screens.groups.GroupSettingsScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatEntryButton
import com.yehsung.aingcheck.ui.screens.groups.rememberGroupStore
import com.yehsung.aingcheck.ui.screens.messages.MessagesMegaphoneFeedPage
import kotlinx.coroutines.flow.first
import kotlinx.serialization.Serializable

private const val OWNER = "WP-08 그룹 관리"

/**
 * 〔WP-08〕 이 파일이 더한 목적지(뜨거운 파일 Destinations.kt 를 건드리지 않으려고 여기 둔다 — 타입 안전 라우트라 어느 파일이든 같다).
 * 지금 탭 그래프 안의 시트(dialog)다.
 */
object GroupManageDest {
    /** 초대 시트(코드 · 링크 공유 · 코드 바꾸기). */
    @Serializable data class Invite(val teamId: String)

    /** 〔WP-14〕 이 그룹의 지난 확성기(설정 톱니 '확성기 내리기' — 그 그룹 칩으로 연 지난 확성기 페이지). */
    @Serializable data class Megaphones(val teamId: String)

    /** 〔판 22 · 설정 줄이기〕 그룹 설정 › '막은 게임'. */
    @Serializable data class GameBlocks(val teamId: String)
}

/**
 * 초대 시트를 여는 목적지 — 지금 탭 고른 그룹 카드의 [초대](WP-06) · 그룹 상세 [초대하기] · 설정 [초대 코드 · 링크] 가 같은 한 벌을 연다:
 * `open(groupInviteDestination(teamId))`. 지금 탭 그래프 안에서만 쓴다(그 그래프에 등록돼 있다).
 */
fun groupInviteDestination(teamId: String): Any = GroupManageDest.Invite(teamId)

/** 지금 탭 그래프 안: [Dest.GroupDetail] · [Dest.GroupSettings] · [Dest.GroupRequests] · [Dest.GroupMembers] · [GroupManageDest.Invite]. 대화방([Dest.TeamChat])은 메시지 탭 그래프. */
internal fun NavGraphBuilder.groupManageEntries(deps: GroupNavDeps) {
    val app = deps.app
    if (app == null) {
        placeholderEntries(deps)
        return
    }
    val groups = app.groups
    shellScreen<Dest.GroupDetail> { entry ->
        val teamId = entry.toRoute<Dest.GroupDetail>().teamId
        val store = rememberGroupStore(groups, teamId, ::GroupSettingsStore)
        GroupGoneEffect(store, closeWhenOnTop(entry, deps.back))
        // 〔판 13 · 그룹 사진〕 큰 표지를 누르면 사진 고르기 → 자르기(칸 조건 · 단추 조건은 화면이 본다 — 스위치가 꺼지면 누를 수 없다).
        val pickPhoto = rememberGroupPhotoEditor(store)
        // 〔새 디자인 2단계 · 그룹 화면〕 이번 주 순위 · 그룹 평균 · 무대 = 그룹원 화면과 같은 team_status_board 스토어(이 화면에서 한 번 받는다).
        val board = rememberGroupStore(groups, teamId, ::GroupMembersStore)
        GroupInfoScreen(
            store,
            GroupInfoActions(
                onBack = deps.back,
                openSettings = { deps.open(Dest.GroupSettings(teamId)) },
                openInvite = { deps.open(groupInviteDestination(teamId)) },
                openRequests = { deps.open(Dest.GroupRequests(teamId)) },
                openMembers = { deps.open(Dest.GroupMembers(teamId)) },
                // [대화방 n] = WP-12 입구 단추(안 읽은 수 · 알림 끈 방 회색 — 대화방 스토어 한 곳). 방은 메시지 탭 그래프의 TeamChat.
                // 〔새 디자인 2단계〕 3열 줄의 같은 폭 단추(좁으면 기호 없이 — 지금 탭 그룹 카드와 같다).
                chatEntry = { icons ->
                    TeamChatEntryButton(app.phone.teamChat, teamId, Modifier.weight(1f), showsIcon = icons, horizontalPadding = 10.dp, fillsWidth = true) {
                        deps.open(Dest.TeamChat(teamId))
                    }
                },
                pickGroupPhoto = pickPhoto,
            ),
            board = board,
            profile = deps.profile,
        )
    }
    shellScreen<Dest.GroupSettings> { entry ->
        val teamId = entry.toRoute<Dest.GroupSettings>().teamId
        val store = rememberGroupStore(groups, teamId, ::GroupSettingsStore)
        GroupGoneEffect(store, closeWhenOnTop(entry, deps.back))
        // 〔판 13 · 그룹 사진〕 '그룹 사진' 칸 [사진 바꾸기]. 칸은 `features.team_photo` 가 켜졌을 때만 선다(꺼지면 서버를 부르지 않는다).
        val pickPhoto = rememberGroupPhotoEditor(store)
        GroupSettingsScreen(
            store,
            GroupSettingsActions(
                onBack = deps.back,
                openInvite = { deps.open(groupInviteDestination(teamId)) },
                openRequests = { deps.open(Dest.GroupRequests(teamId)) },
                openMembers = { deps.open(Dest.GroupMembers(teamId)) },
                openMegaphones = { deps.open(GroupManageDest.Megaphones(teamId)) },
                pickGroupPhoto = pickPhoto,
                openGameBlocks = { deps.open(GroupManageDest.GameBlocks(teamId)) },
            ),
        )
    }
    shellScreen<GroupManageDest.GameBlocks> { entry ->
        val teamId = entry.toRoute<GroupManageDest.GameBlocks>().teamId
        val store = rememberGroupStore(groups, teamId, ::GroupSettingsStore)
        GroupGoneEffect(store, closeWhenOnTop(entry, deps.back))
        GroupGameBlocksScreen(store, onBack = deps.back, systemBack = { enabled, onBack -> BackHandler(enabled = enabled, onBack = onBack) })
    }
    shellScreen<Dest.GroupRequests> { entry ->
        val teamId = entry.toRoute<Dest.GroupRequests>().teamId
        val store = rememberGroupStore(groups, teamId, ::GroupRequestsStore)
        GroupGoneEffect(store, closeWhenOnTop(entry, deps.back))
        // 〔WP-18〕 역할을 잃었으면(서버 `forbidden`) 그 그룹 상세로 돌아간다 — 가입 요청 푸시는 상세 위에 이 화면을 쌓는다(RoutePlans).
        val forbidden = store.forbidden
        LaunchedEffect(forbidden) { if (forbidden) closeWhenOnTop(entry, deps.back)() }
        GroupRequestsScreen(store, onBack = deps.back)
    }
    shellScreen<Dest.GroupMembers> { entry ->
        val teamId = entry.toRoute<Dest.GroupMembers>().teamId
        val store = rememberGroupStore(groups, teamId, ::GroupMembersStore)
        GroupGoneEffect(store, closeWhenOnTop(entry, deps.back))
        GroupMembersScreen(store, onBack = deps.back, profile = deps.profile) // 〔프로필 12-05〕 줄 → 프로필 · ⋯ → 관리 메뉴
    }
    dialog<GroupManageDest.Invite> { entry ->
        val teamId = entry.toRoute<GroupManageDest.Invite>().teamId
        InviteSheetEntry(groups, teamId, entry, deps.back)
    }
    // 〔WP-14〕 확성기 작성 시트 안의 지난 확성기 페이지와 같은 화면(같은 스토어) — 그 그룹 칩으로 연다.
    dialog<GroupManageDest.Megaphones> { entry ->
        val teamId = entry.toRoute<GroupManageDest.Megaphones>().teamId
        MessagesMegaphoneFeedPage(app.phone.messages, onBack = deps.back, initialTeamID = teamId, isPhone = true)
    }
}

@Composable
internal fun InviteSheetEntry(groups: GroupsStore, teamId: String, entry: NavBackStackEntry, back: () -> Unit) {
    val store = rememberGroupStore(groups, teamId, ::GroupSettingsStore)
    // 시트 아래 가입 요청 목록(B안) — 그룹장 · 부그룹장이고 승인제이거나 기다리는 요청이 있을 때만 시트가 읽는다.
    val requests = rememberGroupStore(groups, teamId, ::GroupRequestsStore)
    GroupGoneEffect(store, closeWhenOnTop(entry, back))
    val context = LocalContext.current
    val port = remember(context) { AndroidGroupInvitePort(context) }
    GroupInviteSheet(store, port, onClose = back, requests = requests)
}

/**
 * 사라진 그룹 화면 닫기: **이 목적지가 맨 위가 됐을 때만** 뒤로(맨 위 = RESUMED). 그룹 화면이 여러 장 쌓여 있으면 위 화면부터 차례로 닫힌다 —
 * 밑 화면은 위 화면이 닫혀 맨 위가 된 뒤에야 뒤로를 부른다(남의 목적지를 꺼내지 않게).
 */
internal fun closeWhenOnTop(entry: NavBackStackEntry, back: () -> Unit): suspend () -> Unit = {
    entry.lifecycle.currentStateFlow.first { it.isAtLeast(Lifecycle.State.RESUMED) }
    back()
}

/**
 * 안드로이드 공유 시트 · 붙여넣기판(설정 화면 '앱 공유'와 같은 길 — ACTION_SEND 고르개). 지금 탭 카드 [초대]도 이 시트로 오므로 그 카드가 쓰던 공유 길이
 * 여기 하나로 모인다 — 받을 앱이 없으면 아무 일도 없다(코드 [복사]가 남는다).
 */
internal class AndroidGroupInvitePort(private val context: Context) : GroupInvitePort {
    override fun share(text: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        try {
            context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: ActivityNotFoundException) {
        }
    }

    override fun copy(text: String) {
        val clipboard = context.getSystemService(ClipboardManager::class.java) ?: return
        clipboard.setPrimaryClip(ClipData.newPlainText(GroupManageText.inviteCodeLabel, text))
    }
}

/** 셸 시험(앱 조립 없음): WP-03 자리표시 그대로 + 초대 시트 자리표시. */
private fun NavGraphBuilder.placeholderEntries(deps: GroupNavDeps) {
    shellScreen<Dest.GroupDetail> {
        val teamId = it.toRoute<Dest.GroupDetail>().teamId
        PlaceholderScreen(
            "그룹", OWNER, detail = teamId,
            links = listOf(
                PlaceholderLink("설정") { deps.open(Dest.GroupSettings(teamId)) },
                PlaceholderLink("초대") { deps.open(groupInviteDestination(teamId)) },
                PlaceholderLink("가입 요청") { deps.open(Dest.GroupRequests(teamId)) },
                PlaceholderLink("그룹원") { deps.open(Dest.GroupMembers(teamId)) },
                PlaceholderLink("대화방") { deps.open(Dest.TeamChat(teamId)) },
            ),
        )
    }
    shellScreen<Dest.GroupSettings> { PlaceholderScreen("그룹 설정", OWNER, detail = it.toRoute<Dest.GroupSettings>().teamId) }
    shellScreen<Dest.GroupRequests> { PlaceholderScreen("가입 요청", OWNER, detail = it.toRoute<Dest.GroupRequests>().teamId) }
    shellScreen<Dest.GroupMembers> { PlaceholderScreen("그룹원", OWNER, detail = it.toRoute<Dest.GroupMembers>().teamId) }
    shellScreen<GroupManageDest.GameBlocks> { PlaceholderScreen("막은 게임", OWNER, detail = it.toRoute<GroupManageDest.GameBlocks>().teamId) }
    dialog<GroupManageDest.Invite> { PlaceholderScreen("그룹 초대", OWNER, detail = it.toRoute<GroupManageDest.Invite>().teamId) }
    dialog<GroupManageDest.Megaphones> { PlaceholderScreen("확성기 내리기", "WP-14 확성기", detail = it.toRoute<GroupManageDest.Megaphones>().teamId) }
}
