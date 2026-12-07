// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §0 · §2-1 ~ §2-3 · 대표 결정 #d_3wiDGkXmO7pY
// 〔판 13 · 반응〕 그룹 대화방 반응 화면 — 스텁 서버(ScreenHarness group 모드)로 방을 그려 잰다:
//  ① 글에 실린 반응이 말풍선 밑 칩으로 서고 TalkBack 이 '하트 3명, 나도 누름' 으로 읽는다 · 누르면 team_chat_react(p_on:false)
//  ② 칩의 '누른 사람 보기' 가 시트를 열어 묶음 머리 '❤️ 하트 2명' 과 이름을 보인다
//  ③ 글 말풍선의 TalkBack 동작 [반응 달기] → 고르개 → team_chat_react(p_on:true)
//  ④ 운영 스위치가 꺼진 날은 칩을 그리기만 하고(누름 · 동작 없음) 요청 0
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.ChatReactionTags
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
class TeamChatReactionDesktopTest {
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"member","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false}]}"""

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    /** 1 = 가나 글(하트 3 · 내 것, 좋아요 1) · 2 = 내 글(반응 없음). */
    private val page = """{"status":"ok","items":[""" +
        """{"message_id":1,"from":${card(GANA, "가나")},"from_deleted":false,"body":"회의 3시예요","photo":null,"created_at":"2026-12-01T00:00:01Z","hidden":false,""" +
        """"reactions":[{"key":"thumbs_up","count":1,"mine":false},{"key":"heart","count":3,"mine":true}]},""" +
        """{"message_id":2,"from":${card(me, "나")},"from_deleted":false,"body":"네 갈게요","photo":null,"created_at":"2026-12-01T00:00:02Z","hidden":false,"reactions":[]}""" +
        """],"next":null}"""

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")

    private class Rig(val h: ScreenHarness, val store: TeamChatStore) {
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private fun TestScope.rig(
        bootstrap: String = bootOn,
        react: (RecordedRequest) -> String = { """{"status":"ok","message_id":1,"changed":true,"reactions":[{"key":"thumbs_up","count":1,"mine":false},{"key":"heart","count":2,"mine":false}]}""" },
    ): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> bootstrap
                "team_mine" -> teamMine
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "team_chat_react" -> react(r)
                "team_chat_reaction_people" ->
                    """{"status":"ok","message_id":1,"items":[{"key":"heart","count":2,"people":[${card(GANA, "가나")},${card(MINT, "민트")}]},""" +
                        """{"key":"thumbs_up","count":1,"people":[${card(GANA, "가나")}]}]}"""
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

    // 없으면: 받은 반응이 방에 보이지 않거나 · TalkBack 이 칩을 말하지 않거나 · 내 반응 칩을 눌러도 떼지 못하거나 · 누가 눌렀는지 볼 길이 없다.
    @Test
    fun chipsReadOutTapTakesMineBackAndPeopleSheetShowsWho() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            val heart = ChatReactionTags.chip("1", "heart")
            onNodeWithTag(heart, useUnmergedTree = true).assertContentDescriptionEquals("하트 3명, 나도 누름")
            onNodeWithTag(ChatReactionTags.chip("1", "thumbs_up"), useUnmergedTree = true).assertContentDescriptionEquals("좋아요 1명")
            assertFalse(has(ChatReactionTags.chips("2")), "반응 없는 글엔 칩 줄이 없다")
            assertEquals(ChatReactionText.removeAction, onNodeWithTag(heart, useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(SemanticsActions.OnClick)?.label)

            onNodeWithTag(heart, useUnmergedTree = true).performClick()
            settle(this@runTest)
            assertEquals("""{"p_team_id":"g-1","p_message_id":1,"p_key":"heart","p_on":false}""", r.all("team_chat_react").single().bodyText)
            onNodeWithTag(heart, useUnmergedTree = true).assertContentDescriptionEquals("하트 2명")

            val people = onNodeWithTag(heart, useUnmergedTree = true).fetchSemanticsNode().config[SemanticsActions.CustomActions]
                .first { it.label == ChatReactionText.peopleAction }
            runOnIdle { people.action() }
            settle(this@runTest)
            assertTrue(has(TeamChatTags.REACTION_PEOPLE), "누른 사람 시트")
            onNodeWithText("❤️ 하트 2명", useUnmergedTree = true).assertExists()
            onNodeWithText("민트", useUnmergedTree = true).assertExists()
            assertEquals(1, r.all("team_chat_reaction_people").size)
        }
    }

    // 없으면: 그룹 대화방에서 반응을 달 길이 없다(글 도구 막대는 안드로이드만 · TalkBack 동작이 입구) · 고른 반응이 서버로 안 간다.
    @Test
    fun reactActionOpensThePickerAndPickingSends() = runTest {
        val r = rig(react = { """{"status":"ok","message_id":2,"changed":true,"reactions":[{"key":"check","count":1,"mine":true}]}""" })
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            val action = onNodeWithTag(TeamChatTags.text(2)).fetchSemanticsNode().config[SemanticsActions.CustomActions]
                .first { it.label == ChatReactionText.addAction }
            runOnIdle { action.action() }
            settle(this@runTest)
            assertTrue(has(ChatReactionTags.picker("2")))
            onNodeWithTag(ChatReactionTags.pick("2", "check"), useUnmergedTree = true).performClick()
            settle(this@runTest)
            assertFalse(has(ChatReactionTags.picker("2")), "고르면 닫힌다")
            assertEquals("""{"p_team_id":"g-1","p_message_id":2,"p_key":"check","p_on":true}""", r.all("team_chat_react").single().bodyText)
            onNodeWithTag(ChatReactionTags.chip("2", "check"), useUnmergedTree = true).assertContentDescriptionEquals("확인 1명, 나도 누름")
        }
    }

    // 없으면: 운영 스위치를 끈 날(세 기기 새 판 전)에도 안드로이드만 반응을 달게 둔다.
    @Test
    fun switchOffDrawsChipsOnlyAndOffersNoReacting() = runTest {
        val r = rig(bootstrap = ServerModeFixtures.appBootstrapGroup)
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            val heart = onNodeWithTag(ChatReactionTags.chip("1", "heart"), useUnmergedTree = true)
            heart.assertContentDescriptionEquals("하트 3명, 나도 누름")
            assertEquals(null, heart.fetchSemanticsNode().config.getOrNull(SemanticsActions.OnClick), "꺼지면 누를 수 없다")
            assertEquals(null, heart.fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions), "꺼지면 누른 사람도 없다")
            val actions = onNodeWithTag(TeamChatTags.text(2)).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions).orEmpty().map { it.label }
            assertFalse(ChatReactionText.addAction in actions)
        }
        assertEquals(0, r.all("team_chat_react").size)
        assertEquals(0, r.all("team_chat_reaction_people").size)
    }

    private companion object {
        const val GANA = "aaaaaaaa-0000-4000-8000-00000000000a"
        const val MINT = "cccccccc-0000-4000-8000-00000000000c"
    }
}
