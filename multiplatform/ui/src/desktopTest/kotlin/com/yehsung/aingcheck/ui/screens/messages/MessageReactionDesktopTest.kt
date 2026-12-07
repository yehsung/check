// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §3 · 대표 결정 #d_3wiDGkXmO7pY("1대1 메세지에도 ㄱ")
// 〔판 13 · 반응〕 1:1 대화 화면의 반응 — 데스크톱 오프스크린(스텁 서버 · group 모드):
//  ① 받은 반응이 말풍선 밑 칩으로 서고 TalkBack 이 '하트 2명, 나도 누름' 으로 읽는다 · 칩을 누르면 내 반응을 뗀다(p_on:false)
//  ② 말풍선의 TalkBack 동작 [반응 달기]가 여섯 칸 고르개를 열고, 고르면 message_react(p_on:true) · 칩이 바뀐다
//  ③ 보낼 수 없는 사이(같은 그룹 아님)는 칩만 그리고 누를 수 없고 [반응 달기]도 없다
//  ④ 꺼진 조립(Windows 동결)은 묻지도 그리지도 않는다
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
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
class MessageReactionDesktopTest {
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
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")

    private fun TestScope.rig(
        gate: Boolean = true,
        canSend: Boolean = true,
        react: (RecordedRequest) -> String = {
            """{"status":"ok","changed":true,"reactions":[{"key":"heart","count":2,"mine":false},{"key":"laugh","count":1,"mine":true}]}"""
        },
    ): Rig {
        val history = """[{"id":"m-1","from_user":"$PEER","to_user":"${DemoFixtures.DEMO_USER}","body":"회의 자료 보셨어요?","created_at":null,"is_mine":false,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":1789617900,"read_by_peer":null,"unread":false,""" +
            """"kind":"message","can_send":$canSend}]"""
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> bootOn
                "message_reactions" -> """{"status":"ok","items":[{"message_id":"m-1","reactions":[{"key":"heart","count":3,"mine":true}]}]}"""
                "message_react" -> react(r)
                "message_history_with_pokes" -> history
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "message_page" -> "[]"
                "app_user_directory" -> "[]"
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, chatReactionsGate = gate)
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

    private fun ComposeUiTest.rowActions(): List<String> =
        onNodeWithTag(MessagesTags.bubble("m-1")).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions).orEmpty().map { it.label }

    // 없으면: 상대가 단 반응이 1:1 에 보이지 않거나 · TalkBack 이 칩을 무엇인지 말하지 않거나 · 내 반응 칩을 눌러도 떼지 못한다.
    @Test
    fun chipsShowWhatWasReactedAndTappingMineTakesItBack() = runTest {
        val r = rig(react = { """{"status":"ok","changed":true,"reactions":[{"key":"heart","count":2,"mine":false}]}""" })
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            settle(this@runTest)
            assertEquals(1, r.all("message_reactions").size, "대화가 서고 이력이 오면 한 번 묻는다")
            val chip = ChatReactionTags.chip("m-1", "heart")
            onNodeWithTag(chip, useUnmergedTree = true).assertContentDescriptionEquals("하트 3명, 나도 누름")
            val label = onNodeWithTag(chip, useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(SemanticsActions.OnClick)?.label
            assertEquals(ChatReactionText.removeAction, label, "내 반응 칩을 누르는 동작 이름")
            onNodeWithTag(chip, useUnmergedTree = true).performClick()
            settle(this@runTest)
            assertEquals("""{"p_message_id":"m-1","p_key":"heart","p_on":false}""", r.all("message_react").single().bodyText)
            onNodeWithTag(chip, useUnmergedTree = true).assertContentDescriptionEquals("하트 2명")
        }
    }

    // 없으면: 1:1 에서 반응을 달 길이 없다(글 도구 막대는 안드로이드만 · TalkBack 동작이 입구) · 고른 반응이 서버로 안 간다.
    @Test
    fun reactActionOpensThePickerAndPickingSends() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            settle(this@runTest)
            assertFalse(has(ChatReactionTags.picker("m-1")))
            val action = onNodeWithTag(MessagesTags.bubble("m-1")).fetchSemanticsNode().config[SemanticsActions.CustomActions]
                .first { it.label == ChatReactionText.addAction }
            runOnIdle { action.action() }
            settle(this@runTest)
            assertTrue(has(ChatReactionTags.picker("m-1")), "[반응 달기]가 고르개를 연다")
            onNodeWithTag(ChatReactionTags.pick("m-1", "heart"), useUnmergedTree = true).assertContentDescriptionEquals("하트, 내 반응")
            onNodeWithTag(ChatReactionTags.pick("m-1", "laugh"), useUnmergedTree = true).performClick()
            settle(this@runTest)
            assertFalse(has(ChatReactionTags.picker("m-1")), "고르면 닫힌다")
            assertEquals("""{"p_message_id":"m-1","p_key":"laugh","p_on":true}""", r.all("message_react").single().bodyText)
            onNodeWithTag(ChatReactionTags.chip("m-1", "laugh"), useUnmergedTree = true).assertContentDescriptionEquals("웃음 1명, 나도 누름")
            onNodeWithTag(ChatReactionTags.chip("m-1", "heart"), useUnmergedTree = true).assertContentDescriptionEquals("하트 2명")
        }
    }

    // 없으면: 같은 그룹이 아니게 된(읽기만) 대화에도 [반응 달기]가 서서 누르면 not_found 로 되돌아간다.
    @Test
    fun readOnlyConversationDrawsChipsButOffersNoReacting() = runTest {
        val r = rig(canSend = false)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            settle(this@runTest)
            val chip = onNodeWithTag(ChatReactionTags.chip("m-1", "heart"), useUnmergedTree = true)
            chip.assertContentDescriptionEquals("하트 3명, 나도 누름")
            assertEquals(null, chip.fetchSemanticsNode().config.getOrNull(SemanticsActions.OnClick), "읽기만이면 칩을 누를 수 없다")
            assertFalse(ChatReactionText.addAction in rowActions())
        }
        assertEquals(0, r.all("message_react").size)
        // 기준선: 같은 대화 · 보낼 수 있는 사이 — 동작이 선다.
        val ok = rig(canSend = true)
        runComposeUiTest {
            setContent { frame { ConversationScreen(ok.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            settle(this@runTest)
            assertTrue(ChatReactionText.addAction in rowActions())
        }
    }

    // 없으면: 기능 동결된 Windows 플라이아웃(같은 대화 화면)에 반응이 새어 나간다.
    @Test
    fun frozenAssemblyAsksNothingAndDrawsNothing() = runTest {
        val r = rig(gate = false)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            settle(this@runTest)
            assertFalse(has(ChatReactionTags.chips("m-1")))
            assertFalse(ChatReactionText.addAction in rowActions())
        }
        assertEquals(0, r.all("message_reactions").size)
    }

    private companion object {
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val W = 380
        const val H = 640
    }
}
