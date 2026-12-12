// 〔판 13 · 대표 12-06 #72E864D8〕 "모바일에서 채팅창 올라왔을때 손으로 드래그 하거나 위에 채팅창 빈곳 누르면 채팅창 내려가게끔"
//
// 1:1 대화(ConversationScreen) · 그룹 대화방(TeamChatRoomScreen)의 글 목록 손짓을 데스크톱 오프스크린에서 잰다. 키보드 숨기기는 입력칸 초점 풀기와
// 짝이므로(초점이 남으면 안드로이드가 다시 올린다) 여기서는 초점으로 잰다 — 진짜 키보드는 기기 시험(ChatKeyboardDismissDeviceTest)이 본다.
//  ① 목록을 아래로 끌면 초점이 풀린다 · 위로 끌면 그대로
//  ② 목록 빈 곳을 짧게 누르면 풀린다 · 말풍선을 누르면 그대로(말풍선이 누름을 받는다)
//  (대화방 말풍선 길게 누르기 = 글 고르기 — 판 13 말풍선 교체 · TeamChatBubbleSelectableDesktopTest 가 잰다)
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
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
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

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class ChatKeyboardDismissDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val me = DemoFixtures.DEMO_USER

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

    // ---------------------------------------------------------------- 1:1

    private fun TestScope.conversation(): MessagesStore {
        val history = """[{"id":"m-1","from_user":"$PEER","to_user":"$me","body":"회의 자료 보셨어요?","created_at":null,"is_mine":false,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":1789617900,"read_by_peer":null,"unread":false,"kind":"message"}]"""
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.override = { r ->
            when {
                r.rpcName == "message_history_with_pokes" -> history
                r.rpcName == "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                r.rpcName == "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                r.rpcName == "message_page" -> "[]"
                r.rpcName == "app_user_directory" -> "[]"
                r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.second == "focus_mode" } -> """[{"focus_mode":false}]"""
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
        store.appDidBecomeActive()
        advanceUntilIdle()
        return store
    }

    private fun ComposeUiTest.showConversation(store: MessagesStore, scope: TestScope) {
        setContent { frame { ConversationScreen(store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
        scope.testScheduler.advanceUntilIdle()
        waitForIdle()
        onNodeWithText("회의 자료 보셨어요?", useUnmergedTree = true).assertExists()
    }

    private fun ComposeUiTest.focus(field: String) {
        onNodeWithTag(field).performClick()
        waitForIdle()
        onNodeWithTag(field).assertIsFocused()
    }

    private fun ComposeUiTest.list() = onNode(hasScrollToIndexAction())

    /** 목록 맨 위 근처 — 짧은 대화라 글은 입력칸 쪽(아래)에 붙고 위는 비어 있다. */
    private fun ComposeUiTest.tapEmptyTop(y: Float = 40f) = list().performTouchInput { click(Offset(centerX, top + y)) }

    // 없으면(손짓을 안 달면): 아래로 끌어도 · 빈 곳을 눌러도 입력칸 초점이 남아 키보드가 그대로 떠 있다.
    @Test
    fun conversationDragDownAndEmptyTapDismissButUpDragAndBubbleTapKeep() = runTest {
        val store = conversation()
        runComposeUiTest {
            showConversation(store, this@runTest)
            val field = MessagesTags.COMPOSER_FIELD

            focus(field)
            list().performTouchInput { swipeDown(startY = top + 60f, endY = bottom - 60f) }
            waitForIdle()
            onNodeWithTag(field).assertIsNotFocused()

            focus(field)
            list().performTouchInput { swipeUp(startY = bottom - 60f, endY = top + 60f) }
            waitForIdle()
            onNodeWithTag(field).assertIsFocused()

            tapEmptyTop()
            waitForIdle()
            onNodeWithTag(field).assertIsNotFocused()

            focus(field)
            onNodeWithText("회의 자료 보셨어요?", useUnmergedTree = true).performClick()
            waitForIdle()
            onNodeWithTag(field).assertIsFocused()
        }
    }

    // ---------------------------------------------------------------- 그룹 대화방

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private val page: String by lazy {
        val ga = card(OTHER, "가나")
        val mine = card(me, "나")
        """{"status":"ok","items":[""" +
            """{"message_id":1,"from":$ga,"from_deleted":false,"body":"첫 말","photo":null,"created_at":"2026-12-01T00:05:01Z","hidden":false},""" +
            """{"message_id":2,"from":$mine,"from_deleted":false,"body":"내 말","photo":null,"created_at":"2026-12-01T00:06:00Z","hidden":false},""" +
            """{"message_id":3,"from":$ga,"from_deleted":false,"body":"가린 말","photo":null,"created_at":"2026-12-01T00:07:00Z","hidden":true}""" +
            """],"next":null}"""
    }

    private fun TestScope.room(): TeamChatStore {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE ->
                    """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
                        """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
                        """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        h.signIn()
        advanceUntilIdle()
        return store
    }

    // 없으면: 대화방도 1:1 과 같다 — 끌거나 빈 곳을 눌러도 키보드가 남는다. 말풍선 누름(고르기 칸 · 링크)은 손짓을 달아도 그대로여야 한다.
    @Test
    fun roomDragDownAndEmptyTapDismissButBubblesKeepTheirPresses() = runTest {
        val store = room()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(store, "team-1", onBack = {}) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("첫 말", useUnmergedTree = true).assertExists()
            val field = TeamChatTags.COMPOSER_FIELD

            focus(field)
            list().performTouchInput { swipeDown(startY = top + 60f, endY = bottom - 60f) }
            waitForIdle()
            onNodeWithTag(field).assertIsNotFocused()

            focus(field)
            list().performTouchInput { swipeUp(startY = bottom - 60f, endY = top + 60f) }
            waitForIdle()
            onNodeWithTag(field).assertIsFocused()

            // 〔판 14 출시 전 R06〕 방 맨 위 안내가 한 줄(위 8 + 한 줄 + 아래 4)이 되어 40 아래는 첫 말풍선이다 — 빈 곳은 안내 한 줄 자리.
            tapEmptyTop(y = 14f)
            waitForIdle()
            onNodeWithTag(field).assertIsNotFocused()

            // 말풍선이 누름을 받으면 그대로. 글 말풍선(판 13 고르기 칸)은 데스크톱 시험 누름을 마우스처럼 받아 고르기 칸이 초점을 가져간다 — 손가락 누름은
            // 기기 시험(ChatKeyboardDismissDeviceTest)이 본다. 여기서는 스스로 누름을 받는 가린 글 말풍선(예전 길게 누르기 칸)으로 잰다.
            focus(field)
            onNodeWithText(TeamChatText.hiddenBody, useUnmergedTree = true).performClick()
            waitForIdle()
            onNodeWithTag(field).assertIsFocused()
        }
    }

    private companion object {
        const val W = 390
        const val H = 760
        const val PEER = "11111111-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
    }
}
