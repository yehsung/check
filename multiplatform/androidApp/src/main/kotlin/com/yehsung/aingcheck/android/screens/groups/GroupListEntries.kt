// 계약: server-contract.md §3-2(team_mine · team_create · team_public_list · team_preview · team_join) · checkcore-group-layer.md §4-2 (g1) · 화면 자리 layout-B.md(B안)
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member — 11-26 서버 안정화 더함)
// 〔판 10 · WP-07〕 그룹 목록 · 만들기 · 공개 찾기 · 코드로 들어가기 목적지의 몸통. 등록 자리(지금 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥔다(WP-03 뼈대).
//   [GroupNavDeps.app] 이 없으면(셸 시험 — 스토어 없음) 자리표시를 그대로 그린다. 있으면 화면마다 스토어 하나(core/stores/groups — 양식이 짧게 산다)를
//   만들고, 공유(ACTION_SEND) · 붙여넣기판 · 내비 이동만 여기서 잇는다. 판정은 스토어, 그리기는 ui/screens/groups.
package com.yehsung.aingcheck.android.screens.groups

import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.navigation.NavGraphBuilder
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderLink
import com.yehsung.aingcheck.android.shell.PlaceholderScreen
import com.yehsung.aingcheck.core.stores.groups.GroupCreateStore
import com.yehsung.aingcheck.core.stores.groups.GroupDiscoverStore
import com.yehsung.aingcheck.core.stores.groups.GroupJoinStore
import com.yehsung.aingcheck.core.stores.groups.GroupListStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.ui.screens.groups.GroupCreateActions
import com.yehsung.aingcheck.ui.screens.groups.GroupCreateScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupDiscoverScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupJoinSheet
import com.yehsung.aingcheck.ui.screens.groups.GroupListActions
import com.yehsung.aingcheck.ui.screens.groups.GroupListScreen

private const val OWNER = "WP-07 그룹 목록"

/** 지금 탭 그래프 안: [Dest.Groups] · [Dest.GroupCreate] · [Dest.GroupFind] · [Dest.GroupJoin]. */
internal fun NavGraphBuilder.groupListEntries(deps: GroupNavDeps) {
    val app = deps.app
    if (app == null) {
        placeholderEntries(deps)
        return
    }
    val groups = app.groups
    shellScreen<Dest.Groups> { GroupsEntry(groups, deps) }
    shellScreen<Dest.GroupCreate> { GroupCreateEntry(groups, deps) }
    shellScreen<Dest.GroupFind> { GroupFindEntry(groups, deps) }
    shellScreen<Dest.GroupJoin> { GroupJoinEntry(groups, it.toRoute<Dest.GroupJoin>().code, deps) }
}

/** 셸 시험(스토어 없음) — WP-03 자리표시 그대로(목적지 등록 시험이 이 제목을 찾는다). */
private fun NavGraphBuilder.placeholderEntries(deps: GroupNavDeps) {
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

/** 이 화면을 닫고 그룹 상세로(만들기 · 들어가기 뒤 — 뒤로는 목록으로 간다). */
private fun GroupNavDeps.replaceWithDetail(teamID: String) {
    back()
    open(Dest.GroupDetail(teamID))
}

@Composable
private fun GroupsEntry(groups: GroupsStore, deps: GroupNavDeps) {
    val store = remember(groups) { GroupListStore(groups) }
    val actions = remember(deps) {
        object : GroupListActions {
            override fun back() = deps.back()
            override fun openGroup(teamID: String) = deps.open(Dest.GroupDetail(teamID))
            override fun openJoin(code: String?) = deps.open(Dest.GroupJoin(code?.takeIf { it.isNotEmpty() }))
            override fun openFind() = deps.open(Dest.GroupFind)
            override fun openCreate() = deps.open(Dest.GroupCreate)
        }
    }
    GroupListScreen(store, actions)
}

@Composable
private fun GroupCreateEntry(groups: GroupsStore, deps: GroupNavDeps) {
    // 〔판 14 · 그룹 만들 때 사진 필수〕 안드로이드는 사진 고르기 길을 넘긴다(사진 문이 열려 있을 때만 필수 — 스토어가 가른다).
    val store = remember(groups) { GroupCreateStore(groups, photoPicking = true) }
    val pickPhoto = rememberGroupCreatePhotoPicker(store)
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val actions = remember(deps, context, clipboard) {
        object : GroupCreateActions {
            override fun back() = deps.back()
            override fun openGroup(teamID: String) = deps.replaceWithDetail(teamID)
            override fun copy(text: String) = clipboard.setText(AnnotatedString(text))
            override fun share(text: String) {
                // 공유 글의 링크는 서버가 준 값 그대로(◇38 — 스토어가 짓지 않는다). 받을 앱이 없으면 아무 일도 없다(코드 복사가 남는다).
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                try {
                    context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (_: ActivityNotFoundException) {
                }
            }
        }
    }
    GroupCreateScreen(store, actions, pickPhoto = pickPhoto, reduceMotion = com.yehsung.aingcheck.android.screens.shop.rememberReduceMotion())
}

@Composable
private fun GroupFindEntry(groups: GroupsStore, deps: GroupNavDeps) {
    val store = remember(groups) { GroupDiscoverStore(groups) }
    GroupDiscoverScreen(store, onBack = deps.back)
}

/**
 * 코드로 들어가기 · 초대 링크(`/g/<code>` — RoutePlan 이 이 목적지로 연다)가 같은 시트다. 〔WP-22〕 이미 든 그룹이면 [열기] = 서버 id 의 그룹 상세,
 * id 를 모르면 그룹 목록(짐작하지 않는다).
 */
@Composable
private fun GroupJoinEntry(groups: GroupsStore, code: String?, deps: GroupNavDeps) {
    val store = remember(groups, code) { GroupJoinStore(groups, code) }
    GroupJoinSheet(
        store,
        onClose = deps.back,
        onOpenGroup = { deps.replaceWithDetail(it) },
        onOpenGroups = {
            deps.back()
            deps.open(Dest.Groups)
        },
    )
}
