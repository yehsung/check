// 정본: phone-1020/pics-1218/HANDOFF-pics-1218.md 'A06' 절 · 그림 a06v3-mine-* · reply-menu-* · a06-confirm-* · a06-done-*
// 〔판 16 다음 · 미룬 A06 둘째 판〕 1:1 대화 길게 누르기 덮개 — 스텁 서버(ScreenHarness group 모드)로 대화를 그려 잰다:
//  ① 받은 글: 반응 막대 · 카드 [복사] · [이 메시지 신고하기](번역 앱 없음 → [번역] 없음)
//  ② 내 글 10분 안: [복사] · [지우기] → 확인 창(1:1 글) → message_unsend → 그 자리 '지운 글이에요' → 내 자리표는 길게 눌러도 아무것도 없다
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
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
class ChatPressDirectDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private class Rig(val h: ScreenHarness, val store: MessagesStore) {
        var unsent = false
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private val boot = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true,\"chat_unsend\":true")

    private fun row(id: String, mine: Boolean, body: String, epoch: Long): String {
        val me = DemoFixtures.DEMO_USER
        return """{"id":"$id","from_user":"${if (mine) me else PEER}","to_user":"${if (mine) PEER else me}","body":"$body","created_at":null,"is_mine":$mine,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":$epoch,"read_by_peer":${if (mine) "false" else "null"},""" +
            """"unread":${if (mine) "null" else "false"},"kind":"message","can_send":true}"""
    }

    private fun TestScope.rig(): Rig {
        lateinit var rig: Rig
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> boot
                "message_reactions" -> """{"status":"ok","items":[]}"""
                // 시험 시계 = 1789621500(05:05Z) — 받은 글은 한 시간 전 · 내 글은 1분 전.
                "message_history_with_pokes" -> "[" + row("m-1", false, "회의 자료 보셨어요?", 1_789_617_900) + "," +
                    row("m-2", true, if (rig.unsent) ChatUnsendText.placeholder else "네 2시 반 어때요?", 1_789_621_440) + "]"
                "message_unsend" -> {
                    rig.unsent = true
                    """{"status":"ok","message_id":"m-2","changed":true,"body":"${ChatUnsendText.placeholder}"}"""
                }
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "message_page" -> "[]"
                "app_user_directory" -> "[]"
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, chatReactionsGate = true)
        store.appDidBecomeActive()
        advanceUntilIdle()
        rig = Rig(h, store)
        return rig
    }

    private fun ComposeUiTest.settle(scope: TestScope) {
        repeat(3) {
            waitForIdle()
            scope.testScheduler.advanceUntilIdle()
        }
        waitForIdle()
    }

    private fun ComposeUiTest.has(tag: String): Boolean = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun ComposeUiTest.rows(): List<String> = listOf(
        ChatPressTags.COPY, ChatPressTags.TRANSLATE, ChatPressTags.REPORT, ChatPressTags.HIDE, ChatPressTags.BLOCK, ChatPressTags.DELETE,
    ).filter { has(it) }.sortedBy { onNodeWithTag(it, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top }

    /** 말풍선 줄은 화면 폭 전체 — 말풍선이 있는 쪽 끝 가까이를 길게 누른다. */
    private fun ComposeUiTest.longPress(id: String, mine: Boolean) {
        onNodeWithTag(MessagesTags.bubble(id)).performTouchInput {
            longClick(if (mine) centerRight - Offset(80f, 0f) else centerLeft + Offset(80f, 0f))
        }
    }

    // 없으면: 받은 글을 길게 눌러도 예전처럼 낱말만 골라지거나 · 신고 줄이 빠진다.
    @Test
    fun receivedMessageOffersCopyAndReportUnderTheReactionBar() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState(), press = press) }() }
            settle(this@runTest)
            longPress("m-1", mine = false)
            settle(this@runTest)
            assertTrue(has(ChatPressTags.SCRIM) && has(ChatPressTags.BAR))
            assertEquals(listOf(ChatPressTags.COPY, ChatPressTags.REPORT), rows())
            onNodeWithText(BlockReportText.reportMessageAction).assertExists()
        }
    }

    // 없으면: 내 글에 [지우기]가 없거나 · 확인 없이 지워지거나 · 지운 뒤 원문이 남거나 · 내 자리표에 또 덮개가 뜬다.
    @Test
    fun myRecentMessageDeletesAfterConfirm() = runTest {
        val r = rig()
        val press = ChatPressState(translator = null)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState(), press = press) }() }
            settle(this@runTest)
            longPress("m-2", mine = true)
            settle(this@runTest)
            assertEquals(listOf(ChatPressTags.COPY, ChatPressTags.DELETE), rows())
            onNodeWithTag(ChatPressTags.DELETE).performClick()
            settle(this@runTest)
            onNodeWithText(ChatUnsendText.confirmBodyDirect).assertExists()
            assertEquals(0, r.all("message_unsend").size)
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            settle(this@runTest)
            assertEquals(1, r.all("message_unsend").size)
            onNodeWithText(ChatUnsendText.placeholder, useUnmergedTree = true).assertExists()
            onNodeWithText("네 2시 반 어때요?", useUnmergedTree = true).assertDoesNotExist()
            longPress("m-2", mine = true)
            settle(this@runTest)
            assertFalse(has(ChatPressTags.SCRIM), "내 자리표는 아무것도 열지 않는다")
        }
    }

    private companion object {
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val W = 380
        const val H = 640
    }
}
