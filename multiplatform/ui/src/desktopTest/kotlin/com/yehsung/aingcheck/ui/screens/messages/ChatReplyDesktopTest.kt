// 정본: phone-1020/pics-1218/HANDOFF-pics-1218.md '## 답장'(안 B) · 그림 reply-menu-* · reply-strip-* · reply-b-* · 글 .claude/mobile-dev-1217/reply-1218/STRINGS-reply.md
// 〔판 16 다음 · 답장〕 1:1 대화 답장 — 스텁 서버(ScreenHarness group 모드)로 대화를 그려 잰다:
//  ① 길게 누르기 카드 맨 위 [답장] → 쓰기 칸 위 띠('민트님에게 답장' · 원글) → [보내기]에 p_reply_to · 띠가 내려간다
//  ② 스위치가 꺼져 있으면 [답장]이 없다(받은 답장은 그대로 그린다)
//  ③ 받은 답장 말풍선 안 위쪽에 라벨 · 원글 한 줄 · TalkBack [원래 글 보기] · ✕ 는 띠만 내린다(쓰던 글은 그대로)
//  ④ 두 모드 실제 화면(같은 배치 · 색만 다름) — 골든 ui/snapshots/chat-reply/desktop/conversation-{dark,light}.png
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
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
class ChatReplyDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(dark: Boolean = false, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(dark, art, Modifier.size(W.dp, H.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private class Rig(val h: ScreenHarness, val store: MessagesStore) {
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reply\":true")

    private fun quoted(id: String, mine: Boolean, preview: String): String {
        val who = if (mine) DemoFixtures.DEMO_USER else PEER
        return """{"message_id":"$id","user_id":"$who","name":"${if (mine) "나" else "민트"}","mine":$mine,"kind":"text","preview":"$preview","gone":false}"""
    }

    private fun row(id: String, mine: Boolean, body: String, epoch: Long, replyTo: String = "null"): String {
        val me = DemoFixtures.DEMO_USER
        return """{"id":"$id","from_user":"${if (mine) me else PEER}","to_user":"${if (mine) PEER else me}","body":"$body","created_at":null,"is_mine":$mine,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":$epoch,"read_by_peer":${if (mine) "true" else "null"},""" +
            """"unread":${if (mine) "null" else "false"},"kind":"message","can_send":true,"reply_to":$replyTo}"""
    }

    // 시험 시계 = 1789621500(05:05Z · 14:05 KST).
    private val history = "[" + listOf(
        row("m-1", false, "오후에 디자인 리뷰 10분만 가능할까요?", 1_789_617_900),
        row("m-2", true, "네 2시 반 어때요?", 1_789_618_500),
        row("m-3", false, "좋아요, 2시 반에 봬요", 1_789_620_900, quoted("m-2", true, "네 2시 반 어때요?")),
        row("m-4", true, "자료는 미리 보내 드릴게요", 1_789_621_440, quoted("m-1", false, "오후에 디자인 리뷰 10분만 가능할까요?")),
    ).joinToString(",") + "]"

    private fun TestScope.rig(boot: String = bootOn): Rig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> boot
                "message_history_with_pokes" -> history
                "send_message" -> """{"status":"ok","message_id":"srv-9"}"""
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "message_page" -> "[]"
                "app_user_directory" -> "[]"
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, store)
    }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(3) {
            waitForIdle()
            scope.testScheduler.advanceUntilIdle()
        }
        waitForIdle()
    }

    private fun ComposeUiTest.has(tag: String): Boolean = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun ComposeUiTest.rows(): List<String> = listOf(ChatPressTags.REPLY, ChatPressTags.COPY, ChatPressTags.REPORT, ChatPressTags.DELETE)
        .filter { has(it) }.sortedBy { onNodeWithTag(it, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top }

    private fun ComposeUiTest.longPress(id: String, mine: Boolean) {
        onNodeWithTag(MessagesTags.bubble(id)).performTouchInput {
            longClick(if (mine) centerRight - Offset(80f, 0f) else centerLeft + Offset(80f, 0f))
        }
    }

    // 없으면: [답장]이 카드에 없거나 맨 위가 아니거나 · 띠가 안 서거나 · 보낸 글에 원글이 안 실려 보통 글로 가거나 · 보낸 뒤에도 띠가 남는다.
    @Test
    fun replyIsFirstInTheCardAndTheStripRidesIntoSend() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        val field = TextFieldState()
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = field, isPhone = true, press = press) }() }
            settle(this@runTest)
            assertFalse(has(ChatReplyTags.STRIP), "기준선: 누르기 전엔 띠 없음")
            longPress("m-1", mine = false)
            settle(this@runTest)
            assertEquals(listOf(ChatPressTags.REPLY, ChatPressTags.COPY, ChatPressTags.REPORT), rows())
            onNodeWithTag(ChatPressTags.REPLY).performClick()
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM), "[답장]을 누르면 덮개가 닫힌다")
            assertTrue(has(ChatReplyTags.STRIP))
            // 말풍선 m-4 의 라벨 하나 + 띠 하나.
            assertEquals(2, onAllNodesWithText("민트님에게 답장", useUnmergedTree = true).fetchSemanticsNodes().size)
            field.setTextAndPlaceCursorAtEnd("좋아요")
            settle(this@runTest)
            onNodeWithTag(MessagesTags.SEND).performClick()
            settle(this@runTest)
            val sent = r.all("send_message").single().bodyText
            assertTrue(sent.contains("\"p_reply_to\":\"m-1\""), sent)
            assertFalse(has(ChatReplyTags.STRIP), "보냈는데 띠가 남았다")
        }
    }

    // 없으면: 스위치가 꺼진 날에도 [답장]이 서거나 · 꺼졌다고 받은 답장의 원글까지 사라진다.
    @Test
    fun switchOffHidesTheMenuButKeepsReceivedQuotes() = runTest {
        val r = rig(boot = ServerModeFixtures.appBootstrapGroup)
        val press = ChatPressState(translator = null)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = TextFieldState(), isPhone = true, press = press) }() }
            settle(this@runTest)
            longPress("m-1", mine = false)
            settle(this@runTest)
            assertEquals(listOf(ChatPressTags.COPY, ChatPressTags.REPORT), rows())
            assertTrue(onAllNodesWithText(ChatReplyText.toMe, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty(), "받은 답장의 라벨이 사라졌다")
        }
    }

    // 없으면: 받은 답장이 보통 글로 보이거나 · TalkBack 으로 원글에 못 가거나 · ✕ 가 쓰던 글까지 지운다.
    @Test
    fun receivedReplyShowsTheQuoteAndCancelKeepsTheText() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        val field = TextFieldState()
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = field, isPhone = true, press = press) }() }
            settle(this@runTest)
            onNodeWithText(ChatReplyText.toMe, useUnmergedTree = true).assertExists()
            onNodeWithText("민트님에게 답장", useUnmergedTree = true).assertExists()
            val actions = onNodeWithTag(MessagesTags.bubble("m-3")).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions).orEmpty().map { it.label }
            assertTrue(ChatReplyText.jumpAction in actions && ChatReplyText.action in actions, actions.toString())
            r.store.startReply(PEER, r.store.quote(r.store.history.single { it.id == "m-3" }))
            field.setTextAndPlaceCursorAtEnd("쓰던 글")
            settle(this@runTest)
            assertTrue(has(ChatReplyTags.STRIP))
            onNodeWithTag(ChatReplyTags.STRIP_CANCEL).performClick()
            settle(this@runTest)
            assertFalse(has(ChatReplyTags.STRIP))
            assertEquals("쓰던 글", field.text.toString())
        }
    }

    // 없으면: 두 모드의 배치가 갈리거나(상시 규칙) · 안 B 말풍선 · 띠가 그려지지 않아도 모른다. 기준선 = 띠를 내린 같은 장면.
    @Test
    fun darkModeMatchesTheGolden() = runTest { modeMatchesTheGolden(dark = true) }

    @Test
    fun lightModeMatchesTheGolden() = runTest { modeMatchesTheGolden(dark = false) }

    /** 기준선 = 띠가 다른 글(내 글 m-2 — '나에게 답장')을 가리키는 같은 장면(띠 두 줄만 다르다 · 목록 자리는 같다). */
    private fun TestScope.modeMatchesTheGolden(dark: Boolean) {
        run {
            val r = rig()
            r.store.conversationDidAppear(PEER, "t-$PEER")
            advanceUntilIdle()
            r.store.startReply(PEER, r.store.quote(r.store.history.single { it.id == "m-2" }))
            val withStrip = rig()
            withStrip.store.conversationDidAppear(PEER, "t-$PEER")
            advanceUntilIdle()
            withStrip.store.startReply(PEER, withStrip.store.quote(withStrip.store.history.single { it.id == "m-3" }))
            W4cDesktopSnapshots.check(
                "chat-reply", "conversation-${if (dark) "dark" else "light"}", W, H,
                frame(dark) { ConversationScreen(withStrip.store, PEER, onBack = {}, composerState = TextFieldState(), isPhone = true, press = ChatPressState()) },
                frame(dark) { ConversationScreen(r.store, PEER, onBack = {}, composerState = TextFieldState(), isPhone = true, press = ChatPressState()) },
            )
        }
    }

    private companion object {
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val W = 390
        const val H = 720
    }
}
