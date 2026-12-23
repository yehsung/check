// 계약: server-contract.md §3-6(team_chat_page · team_chat_send · team_chat_mark_read · team_chat_unread) · §5-1 team_chat · checkcore-group-layer.md §4-4 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-12〕 그룹 대화방 한 방 목적지의 몸통. 등록 자리(메시지 탭 그래프)는 NavGraph 가 이 함수 한 줄로 쥔다(WP-03 뼈대). 탭 막대 숨김은
// ShellTabBarRules 의 [Dest.TeamChat] 줄(1:1 대화와 같다). 앱 모델이 없는 셸 시험(GroupNavDeps.app == null)은 자리표시 그대로.
package com.yehsung.aingcheck.android.screens.groupchat

import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import androidx.navigation.NavGraphBuilder
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GroupNavDeps
import com.yehsung.aingcheck.android.nav.shellScreen
import com.yehsung.aingcheck.android.shell.PlaceholderScreen
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val OWNER = "WP-12 그룹 대화방"

/** 메시지 탭 그래프 안: [Dest.TeamChat]. */
internal fun NavGraphBuilder.teamChatEntries(deps: GroupNavDeps) {
    shellScreen<Dest.TeamChat> { entry ->
        val teamId = entry.toRoute<Dest.TeamChat>().teamId
        val store = deps.app?.phone?.teamChat
        if (store == null) PlaceholderScreen("그룹 대화방", OWNER, detail = teamId) else TeamChatRoomEntry(store, teamId, deps.back, deps.profile, openGroup = { deps.open(Dest.GroupDetail(teamId)) })
    }
}

/**
 * 방 화면 + 시스템 사진 고르기(PickVisualMedia — 권한 창 없음, 1:1 대화와 같은 길). 원본은 메인 밖에서 읽어 스토어에 넘긴다(줄이기 · HEIC→JPEG ·
 * 5MB 상한은 스토어). 못 읽었으면 빈 자료로 넘겨 '사진을 읽지 못했어요'를 세운다.
 */
@Composable
fun TeamChatRoomEntry(store: TeamChatStore, teamId: String, back: () -> Unit, profile: PersonProfileDeps? = null, openGroup: (() -> Unit)? = null) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val data = withContext(Dispatchers.IO) {
                runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            }
            store.preparePhoto(data ?: ByteArray(0), teamId)
        }
    }
    // 〔판 14 출시 전 R06〕 머리 ⋯ → '그룹 화면'(지금 탭 그래프의 그룹 화면을 이 탭 위에 연다 — 아이폰 router.push(on: selectedTab) 와 같다).
    // 〔A06 둘째 판〕 말풍선 길게 누르기 덮개 — 뒤로 가기는 덮개부터 닫고, [번역]은 기기 번역 창(없으면 줄 없음).
    val translator = androidx.compose.runtime.remember(context) { com.yehsung.aingcheck.android.screens.messages.ChatTranslateIntent.find(context) }
    val press = com.yehsung.aingcheck.ui.screens.messages.rememberChatPressState(translator)
    androidx.activity.compose.BackHandler(enabled = press.isOpen) { press.close() }
    TeamChatRoomScreen(store, teamId, onBack = back, profile = profile, onOpenGroup = openGroup, press = press, onPickPhoto = {
        picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    })
}
