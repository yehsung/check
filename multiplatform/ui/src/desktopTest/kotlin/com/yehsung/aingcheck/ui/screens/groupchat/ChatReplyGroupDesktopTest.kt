// 정본: phone-1020/pics-1218/HANDOFF-pics-1218.md '## 답장'(안 B — 그룹은 말풍선 안 라벨 '○○님에게 답장') · 계약 .claude/mobile-dev-1217/reply-1218/CONTRACT-reply-server.md §1 · §2
// 〔판 16 다음 · 답장〕 그룹 대화방 답장 — 스텁 서버(ScreenHarness group 모드)로 방을 그려 잰다:
//  ① 남의 글 길게 누르기 카드 맨 위 [답장] → 띠 '가나님에게 답장' → [보내기]에 p_reply_to(숫자) · 띠가 내려간다
//  ② 받은 답장 · 보낸 답장 말풍선 안 위쪽에 라벨 · 원글 · 가린 글엔 원글이 새지 않는다
//  ③ 두 모드 실제 화면 — 골든 ui/snapshots/chat-reply/desktop/group-{dark,light}.png
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.ChatPressState
import com.yehsung.aingcheck.ui.screens.messages.ChatPressTags
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyTags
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
class ChatReplyGroupDesktopTest {
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"member","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false,"admin_managed":false}]}"""

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun quoted(id: Long, from: String, name: String, mine: Boolean, preview: String) =
        """{"message_id":$id,"user_id":"$from","name":"$name","mine":$mine,"kind":"text","preview":"$preview","gone":false}"""

    // 시험 시계 = 2026-09-17 05:05:00Z(14:05 KST).
    private fun item(id: Long, from: String, name: String, body: String, at: String, replyTo: String = "null", hidden: Boolean = false) =
        """{"message_id":$id,"from":${card(from, name)},"from_deleted":false,"body":"$body","photo":null,""" +
            """"created_at":"2026-09-17T$at","hidden":$hidden,"hidden_kind":null,"reactions":[],"reply_to":$replyTo}"""

    private val page = """{"status":"ok","items":[""" + listOf(
        item(1, GANA, "가나", "오늘 회의 3시 맞죠?", "04:40:00Z"),
        item(2, me, "나", "네 3시예요", "04:42:00Z"),
        item(3, DANA, "다나", "회의실은 어디예요?", "04:50:00Z", replyTo = quoted(2, me, "나", true, "네 3시예요")),
        item(4, me, "나", "2층 큰 방이에요", "04:58:00Z", replyTo = quoted(3, DANA, "다나", false, "회의실은 어디예요?")),
    ).joinToString(",") + """],"next":null}"""

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reply\":true")

    private class Rig(val h: ScreenHarness, val store: TeamChatStore) {
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private fun TestScope.rig(): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> bootOn
                "team_mine" -> teamMine
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "team_chat_send" -> """{"status":"ok","message_id":9,"created_at":"2026-09-17T05:05:00Z"}"""
                "list_blocks" -> "[]"
                else -> null
            }
        }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        val store = TeamChatStore(h.context, groups, h.storeScope)
        advanceUntilIdle()
        check(store.gateOpen) { "시험 조립: 대화방 문" }
        return Rig(h, store)
    }

    private val kitArt: ScreenArt by lazy { ScreenArt.bundledOnly() }

    private fun frame(dark: Boolean = false, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(dark, W, H) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(4) {
            scope.testScheduler.advanceUntilIdle()
            waitForIdle()
        }
    }

    private fun ComposeUiTest.has(tag: String): Boolean = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun ComposeUiTest.firstRow(): String = listOf(ChatPressTags.REPLY, ChatPressTags.COPY, ChatPressTags.REPORT)
        .filter { has(it) }.minBy { onNodeWithTag(it, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top }

    // 없으면: 대화방에 [답장]이 없거나 · 띠가 안 서거나 · 원글 id 가 글자로 실려 서버가 거절하거나 · 보낸 뒤 띠가 남는다.
    @Test
    fun replyFromTheCardSendsTheNumericOriginal() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, press = press) }() }
            settle(this@runTest)
            onNodeWithTag(TeamChatTags.text(1)).performTouchInput { longClick() }
            settle(this@runTest)
            assertEquals(ChatPressTags.REPLY, firstRow())
            onNodeWithTag(ChatPressTags.REPLY).performClick()
            settle(this@runTest)
            assertTrue(has(ChatReplyTags.STRIP))
            assertEquals(1, onAllNodesWithText("가나님에게 답장", useUnmergedTree = true).fetchSemanticsNodes().size)
            onNodeWithTag(TeamChatTags.COMPOSER_FIELD).performTextInput("좋아요")
            settle(this@runTest)
            onNodeWithTag(TeamChatTags.SEND).performClick()
            settle(this@runTest)
            val sent = r.all("team_chat_send").single().bodyText
            assertTrue(sent.contains("\"p_reply_to\":1"), sent)
            assertFalse(has(ChatReplyTags.STRIP), "보냈는데 띠가 남았다")
        }
    }

    // 없으면: 받은 답장 · 보낸 답장이 보통 글로 보인다.
    @Test
    fun repliesShowTheirQuoteInsideTheBubble() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, press = ChatPressState()) }() }
            settle(this@runTest)
            assertTrue(has(ChatReplyTags.quote("3")) && has(ChatReplyTags.quote("4")))
            assertFalse(has(ChatReplyTags.quote("1")))
            assertTrue(onAllNodesWithText(ChatReplyText.toMe, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
            assertTrue(onAllNodesWithText("다나님에게 답장", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        }
    }

    @Test
    fun darkModeMatchesTheGolden() = runTest { modeMatchesTheGolden(dark = true) }

    @Test
    fun lightModeMatchesTheGolden() = runTest { modeMatchesTheGolden(dark = false) }

    /**
     * 그릴 때마다 새로 연 방 한 벌(방 화면이 내려가면 스토어가 글을 비운다 — 세 번 그려 같아야 한다). 띠는 [quoteID] 글에 답하는 중.
     * 기준선 = 띠가 다른 글(내 글 2 — '나에게 답장')을 가리키는 같은 방(띠 두 줄만 다르다).
     */
    private fun TestScope.roomScenes(dark: Boolean, quoteID: Long, count: Int): @Composable () -> Unit {
        val pool = ArrayDeque(List(count) {
            val r = rig()
            r.store.open("g-1")
            advanceUntilIdle()
            r.store.startReply("g-1", r.store.quote(r.store.rows("g-1").single { it.messageID == quoteID }))
            r
        })
        return frame(dark) {
            val r = androidx.compose.runtime.remember { pool.removeFirst() }
            TeamChatRoomScreen(r.store, "g-1", onBack = {}, press = ChatPressState())
        }
    }

    private fun TestScope.modeMatchesTheGolden(dark: Boolean) {
        W4cDesktopSnapshots.check(
            "chat-reply", "group-${if (dark) "dark" else "light"}", W, H,
            roomScenes(dark, quoteID = 1, count = 3),
            roomScenes(dark, quoteID = 2, count = 1),
        )
    }

    private companion object {
        const val GANA = "e0000000-0000-4000-8000-0000000000b1"
        const val DANA = "e0000000-0000-4000-8000-0000000000b2"
        const val W = 390
        const val H = 720
    }
}
