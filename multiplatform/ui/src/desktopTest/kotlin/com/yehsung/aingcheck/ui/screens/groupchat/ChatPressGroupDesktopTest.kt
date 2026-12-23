// 정본: phone-1020/pics-1218/HANDOFF-pics-1218.md 'A06 · 말풍선 꾹 누르기(새 메뉴)' 절 · 그림 a06v3-group-theirs-* · a06-group-done-*
// 〔판 16 다음 · 미룬 A06 둘째 판〕 그룹 대화방 길게 누르기 덮개 — 스텁 서버(ScreenHarness group 모드)로 방을 그려 잰다:
//  ① 남의 글: 흐린 막 · 반응 막대 · 카드('오늘 14:04' · 복사 · 번역 · 이 글 신고하기 · 가리기 · 차단 차례) · [가리기] 누르면 덮개가 닫히고 확인 창
//  ② 내 글 10분 안: [복사] · [지우기]만(그룹장이어도 [가리기] 대신 [지우기]) · 번역 앱이 없으면 [번역] 없음 · [지우기] → 확인 창(그룹 글) →
//     team_chat_unsend → 그 자리 '지운 글이에요' → 내 자리표를 길게 눌러도 아무것도 열리지 않는다
//  ③ 덮개가 없는 조립(Windows)은 예전 그대로(길게 눌러도 덮개 없음)
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.rules.text.ChatPressText
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.ChatPressState
import com.yehsung.aingcheck.ui.screens.messages.ChatPressTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class ChatPressGroupDesktopTest {
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"owner","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false,"admin_managed":false}]}"""

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    // 시험 시계 = 2026-09-17 05:05:00Z(14:05 KST) — 두 글 모두 1분 안쪽.
    private fun item(id: Long, from: String, name: String, body: String) =
        """{"message_id":$id,"from":${card(from, name)},"from_deleted":false,"body":"$body","photo":null,""" +
            """"created_at":"2026-09-17T05:04:3${id}Z","hidden":false,"hidden_kind":null,"reactions":[]}"""

    /** 1 = 가나 글 · 2 = 내 글. */
    private val page = """{"status":"ok","items":[""" + item(1, GANA, "가나", "회의 3시예요") + "," + item(2, me, "나", "네 갈게요") + """],"next":null}"""

    private val boot = ServerModeFixtures.appBootstrapGroup.replace(
        "\"avatar_folder\":true", "\"avatar_folder\":true,\"team_chat_hide\":true,\"chat_reactions\":true,\"chat_unsend\":true",
    )

    private class Rig(val h: ScreenHarness, val store: TeamChatStore) {
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private fun TestScope.rig(): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> boot
                "team_mine" -> teamMine
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "team_chat_unsend" -> """{"status":"ok","message_id":2,"changed":true,"body":"${ChatUnsendText.placeholder}"}"""
                "list_blocks" -> "[]"
                else -> null
            }
        }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        val store = TeamChatStore(h.context, groups, h.storeScope)
        advanceUntilIdle()
        check(store.gateOpen) { "시험 조립: 대화방 문" }
        return Rig(h, store)
    }

    private val kitArt: ScreenArt by lazy { ScreenArt.bundledOnly() }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(false, 390, 900) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(4) {
            scope.testScheduler.advanceUntilIdle()
            waitForIdle()
        }
    }

    private fun ComposeUiTest.has(tag: String): Boolean = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** 카드 줄 꼬리표를 위에서 아래 차례로. */
    private fun ComposeUiTest.rows(): List<String> = listOf(
        ChatPressTags.COPY, ChatPressTags.TRANSLATE, ChatPressTags.REPORT, ChatPressTags.HIDE, ChatPressTags.UNHIDE, ChatPressTags.BLOCK, ChatPressTags.DELETE,
    ).filter { has(it) }.sortedBy { onNodeWithTag(it, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top }

    // 없으면: 길게 누르면 예전처럼 낱말이 골라지고 작은 메뉴만 뜨거나 · 카드 차례가 아이폰과 다르거나 · 줄을 눌러도 덮개가 남는다.
    @Test
    fun theirMessageLiftsWithBarAndCardInIphoneOrder() = runTest {
        val r = rig()
        var translated: String? = null
        val press = ChatPressState(translator = { translated = it })
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, press = press) }() }
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM), "기준선: 누르기 전엔 덮개 없음")
            onNodeWithTag(TeamChatTags.text(1)).performTouchInput { longClick() }
            settle(this@runTest)
            assertTrue(has(ChatPressTags.SCRIM) && has(ChatPressTags.BAR) && has(ChatPressTags.CARD))
            onNodeWithText("오늘 14:04").assertExists()
            assertEquals(listOf(ChatPressTags.COPY, ChatPressTags.TRANSLATE, ChatPressTags.REPORT, ChatPressTags.HIDE, ChatPressTags.BLOCK), rows())
            onNodeWithText(ChatPressText.reportGroup).assertExists()
            // [번역] — 기기 번역 창에 말풍선 글 그대로.
            onNodeWithTag(ChatPressTags.TRANSLATE).performClick()
            settle(this@runTest)
            assertEquals("회의 3시예요", translated)
            assertFalse(has(ChatPressTags.SCRIM), "줄을 누르면 덮개가 닫힌다")
            // [가리기] → 덮개가 닫히고 지금 확인 창.
            onNodeWithTag(TeamChatTags.text(1)).performTouchInput { longClick() }
            settle(this@runTest)
            onNodeWithTag(ChatPressTags.HIDE).performClick()
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM))
            onNodeWithText(TeamChatHideText.hideConfirmTitle).assertExists()
        }
    }

    // 없으면: 내 글에 [지우기]가 없거나 · 그룹장이라 [가리기]가 같이 서거나 · 확인 없이 지워지거나 · 지운 뒤에도 원문이 남거나 · 자리표에 또 메뉴가 뜬다.
    @Test
    fun myRecentMessageDeletesAfterConfirmAndBecomesThePlaceholder() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, press = press) }() }
            settle(this@runTest)
            onNodeWithTag(TeamChatTags.text(2)).performTouchInput { longClick() }
            settle(this@runTest)
            assertEquals(listOf(ChatPressTags.COPY, ChatPressTags.DELETE), rows(), "번역 앱 없음 · 내 글 10분 안은 [지우기]만")
            onNodeWithTag(ChatPressTags.DELETE).performClick()
            settle(this@runTest)
            onNodeWithText(ChatUnsendText.confirmTitle).assertExists()
            onNodeWithText(ChatUnsendText.confirmBodyGroup).assertExists()
            assertEquals(0, r.all("team_chat_unsend").size, "확인 전엔 묻지 않는다")
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            settle(this@runTest)
            assertEquals(1, r.all("team_chat_unsend").size)
            assertTrue(r.all("team_chat_unsend").single().bodyText.contains("\"p_message_id\":2"))
            onNodeWithText(ChatUnsendText.placeholder).assertExists()
            onNodeWithText("네 갈게요").assertDoesNotExist()
            onNodeWithText(ChatUnsendText.placeholder).performTouchInput { longClick() }
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM), "내 자리표는 아무것도 열지 않는다")
        }
    }

    // 없으면: Windows(덮개를 안 넘기는 조립)에서도 덮개가 뜬다.
    @Test
    fun withoutPressStateTheOldLongPressStays() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            onNodeWithTag(TeamChatTags.text(1)).performTouchInput { longClick() }
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM))
        }
    }

    companion object {
        const val GANA = "aaaaaaaa-0000-4000-8000-00000000000a"
    }
}
