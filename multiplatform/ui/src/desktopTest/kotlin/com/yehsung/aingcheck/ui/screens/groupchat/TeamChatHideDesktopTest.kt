// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-6 · 아이폰 인계 .claude/phone-1024/HANDOFF-A46-ios-1206.md §2 · §3
// 〔판 13 · A46〕 그룹장 · 부그룹장 대화방 글 가리기 화면 — 스텁 서버(ScreenHarness group 모드)로 방을 그려 잰다:
//  ① 그룹장에게 글 말풍선 동작이 [신고] · [가리기] · [차단] 차례로 서고(내 글은 [가리기]만) · [가리기] → 확인 창(아이폰 글자) → team_chat_hide → 자리표
//  ② 그룹장이 가린 자리표를 길게 누르면 [다시 보이기]만(판 14 — [차단] 없음, 아이폰과 같게) → 확인 창 → team_chat_hide(p_hidden:false) + team_chat_items([id]) → 글이 돌아온다
//  ③ 그룹원 · 스위치 꺼짐에는 [가리기]가 없고 요청 0
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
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
class TeamChatHideDesktopTest {
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun teamMine(role: String) = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"$role","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false,"admin_managed":false}]}"""

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun item(id: Long, from: String, name: String, body: String?, hiddenKind: String? = null) =
        """{"message_id":$id,"from":${card(from, name)},"from_deleted":false,"body":${body?.let { "\"$it\"" } ?: "null"},"photo":null,""" +
            """"created_at":"2026-12-01T00:00:0${id}Z","hidden":${hiddenKind != null},"hidden_kind":${hiddenKind?.let { "\"$it\"" } ?: "null"},"reactions":[]}"""

    /** 1 = 가나 글 · 2 = 내 글 · 3 = 그룹장이 가린 가나 글. */
    private val page = """{"status":"ok","items":[""" +
        item(1, GANA, "가나", "회의 3시예요") + "," + item(2, me, "나", "네 갈게요") + "," + item(3, GANA, "가나", null, "leader") +
        """],"next":null}"""

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"team_chat_hide\":true")

    private class Rig(val h: ScreenHarness, val store: TeamChatStore) {
        fun all(rpc: String): List<RecordedRequest> = h.requests.filter { it.rpcName == rpc }
    }

    private fun TestScope.rig(role: String = "owner", bootstrap: String = bootOn): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> bootstrap
                "team_mine" -> teamMine(role)
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "team_chat_hide" ->
                    if (r.bodyText.contains("\"p_hidden\":true")) """{"status":"ok","message_id":1,"hidden":true,"changed":true,"hidden_kind":"leader"}"""
                    else """{"status":"ok","message_id":3,"hidden":false,"changed":true,"hidden_kind":null}"""
                "team_chat_items" -> """{"status":"ok","items":[${item(3, GANA, "가나", "되살아난 글")}]}"""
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

    private fun ComposeUiTest.actions(id: Long): List<String> =
        onNodeWithTag(TeamChatTags.text(id)).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions).orEmpty().map { it.label }

    // 없으면: 그룹장이 글을 가릴 길이 없거나 · 확인 없이 바로 가려지거나 · 가린 뒤에도 본문이 남는다 · 메뉴 차례가 아이폰과 다르다.
    @Test
    fun ownerHidesAfterConfirmingAndTheRowBecomesThePlaceholder() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            val others = actions(1).filter { it in listOf(TeamChatText.reportAction, TeamChatHideText.hideAction, TeamChatText.blockAction) }
            assertEquals(listOf(TeamChatText.reportAction, TeamChatHideText.hideAction, TeamChatText.blockAction), others, "[신고] · [가리기] · [차단]")
            assertTrue(TeamChatHideText.hideAction in actions(2), "내 글도 가릴 수 있다")
            assertFalse(TeamChatText.reportAction in actions(2))

            val hide = onNodeWithTag(TeamChatTags.text(1)).fetchSemanticsNode().config[SemanticsActions.CustomActions]
                .first { it.label == TeamChatHideText.hideAction }
            runOnIdle { hide.action() }
            settle(this@runTest)
            onNodeWithText(TeamChatHideText.hideConfirmTitle).assertExists()
            onNodeWithText(TeamChatHideText.hideConfirmBody).assertExists()
            assertEquals(0, r.all("team_chat_hide").size, "확인 전엔 보내지 않는다")
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            settle(this@runTest)
            assertEquals("""{"p_team_id":"g-1","p_message_id":1,"p_hidden":true}""", r.all("team_chat_hide").single().bodyText)
            assertEquals(2, onAllNodesWithText(TeamChatHideText.leaderHiddenBody, useUnmergedTree = true).fetchSemanticsNodes().size, "1 도 자리표가 됐다")
            assertFalse(has(TeamChatTags.text(1)), "본문 말풍선이 걷혔다")
            onNodeWithText(TeamChatHideText.hidden, useUnmergedTree = true).assertExists()
        }
    }

    // 없으면: 그룹장이 가린 글을 되돌릴 길이 없거나 · 되돌린 뒤에도 자리표가 남아 방을 다시 열어야 글이 보인다.
    @Test
    fun leaderPlaceholderLongPressOffersUnhideAndTheTextComesBack() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
            settle(this@runTest)
            val longPress = onNodeWithText(TeamChatHideText.leaderHiddenBody).fetchSemanticsNode().config[SemanticsActions.OnLongClick]
            runOnIdle { longPress.action?.invoke() }
            settle(this@runTest)
            assertTrue(has(TeamChatTags.unhideItem(3)), "[다시 보이기]")
            assertFalse(has(TeamChatTags.hideItem(3)))
            // 〔판 14 · 아이폰과 맞추기〕 그 메뉴는 [다시 보이기]뿐 — [차단]이 서지 않는다(아이폰 1.0.24).
            assertTrue(onAllNodesWithText(TeamChatText.blockAction).fetchSemanticsNodes().isEmpty(), "그룹장 가림 자리표 메뉴에 [차단] 없음")
            onNodeWithTag(TeamChatTags.unhideItem(3)).performClick()
            settle(this@runTest)
            onNodeWithText(TeamChatHideText.unhideConfirmTitle).assertExists()
            onNodeWithText(TeamChatHideText.unhideConfirmBody).assertExists()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            settle(this@runTest)
            assertEquals("""{"p_team_id":"g-1","p_message_id":3,"p_hidden":false}""", r.all("team_chat_hide").single().bodyText)
            assertEquals("""{"p_team_id":"g-1","p_ids":[3]}""", r.all("team_chat_items").single().bodyText)
            onNodeWithText("되살아난 글", useUnmergedTree = true).assertExists()
            assertTrue(onAllNodesWithText(TeamChatHideText.leaderHiddenBody).fetchSemanticsNodes().isEmpty())
            onNodeWithText(TeamChatHideText.unhidden, useUnmergedTree = true).assertExists()
        }
    }

    // 없으면: 그룹원에게 · 운영 스위치가 꺼진 날에도 [가리기]가 선다.
    @Test
    fun memberOrSwitchOffGetsNoHide() = runTest {
        for ((role, boot) in listOf("member" to bootOn, "owner" to ServerModeFixtures.appBootstrapGroup)) {
            val r = rig(role = role, bootstrap = boot)
            runComposeUiTest {
                setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}) }() }
                settle(this@runTest)
                assertFalse(TeamChatHideText.hideAction in actions(1), "$role · 스위치")
                assertFalse(TeamChatHideText.hideAction in actions(2))
                // 그룹장 가림 자리표 길게 누르기 — [다시 보이기] 없음.
                onNodeWithText(TeamChatHideText.leaderHiddenBody).fetchSemanticsNode().config.getOrNull(SemanticsActions.OnLongClick)?.action?.let { press ->
                    runOnIdle { press() }
                    settle(this@runTest)
                }
                assertFalse(has(TeamChatTags.unhideItem(3)))
            }
            assertEquals(0, r.all("team_chat_hide").size)
        }
    }

    private companion object {
        const val GANA = "aaaaaaaa-0000-4000-8000-00000000000a"
    }
}
