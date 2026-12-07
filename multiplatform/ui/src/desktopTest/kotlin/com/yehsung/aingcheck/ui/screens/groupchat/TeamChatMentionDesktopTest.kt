// 계약: .claude/chat-asks-1206/server/MENTION-contract.md · 대표 결재 #d_KTgASmLvh9MM "추천안대로 만들기"
// 〔판 13 · 멘션〕 그룹 대화방 '@이름' 화면 — 스텁 서버(ScreenHarness group 모드)로 방 · 목록을 그려 잰다:
//  ① 입력칸에 '@가' 를 치면 고르기 목록(나 · 차단한 사람 · 이름이 안 맞는 사람 빼고)이 서고, 고르면 '@가나 ' 로 바뀌어 보낼 때 p_mentions 에 실린다
//  ② 서버가 준 부른 자리가 말풍선에서 칠해진다(받은 글 = 링크 색 · 내 글 = 굵게) · 나를 부른 글은 상태 설명 '나를 불렀어요'
//  ③ 칠한 '@이름' 은 TalkBack 동작 '프로필 보기: @이름' 으로 그 사람 프로필을 연다
//  ④ 메시지 탭 대화방 줄에 나를 부른 안 읽은 글이 있으면 '@' 표시(알림 끈 방도)
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.runtime.Composable
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.text.font.FontWeight
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.loadBlocks
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import kotlinx.serialization.json.Json
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import androidx.compose.runtime.CompositionLocalProvider
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class TeamChatMentionDesktopTest {
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun teamMine(chatMuted: Boolean = false) = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"member","visibility":"public","join_policy":"open","member_count":4,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":$chatMuted,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false}]}"""

    private fun boardRow(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"role":"member","center":null,""" +
            """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false}}"""

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    /** 1 = 가나가 나를 부른 글 · 2 = 내가 가나를 부른 글 · 3 = 부름 없는 글. */
    private val page: String
        get() = """{"status":"ok","items":[""" +
            """{"message_id":1,"from":${card(GANA, "가나")},"from_deleted":false,"body":"@나 회의 3시에 와요","photo":null,"created_at":"2026-12-01T00:00:01Z","hidden":false,""" +
            """"mentions":[{"user_id":"$me","start":0,"length":2}],"mentions_me":true},""" +
            """{"message_id":2,"from":${card(me, "나")},"from_deleted":false,"body":"@가나 네 갈게요","photo":null,"created_at":"2026-12-01T00:00:02Z","hidden":false,""" +
            """"mentions":[{"user_id":"$GANA","start":0,"length":3}],"mentions_me":false},""" +
            """{"message_id":3,"from":${card(GANA, "가나")},"from_deleted":false,"body":"그냥 글","photo":null,"created_at":"2026-12-01T00:00:03Z","hidden":false}""" +
            """],"next":null}"""

    private class Rig(val h: ScreenHarness, val groups: GroupsStore, val store: TeamChatStore, val deps: PersonProfileDeps)

    private fun TestScope.rig(unread: String = """{"status":"ok","items":[]}""", chatMuted: Boolean = false): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r: RecordedRequest ->
            when (r.rpcName) {
                "team_mine" -> teamMine(chatMuted)
                "team_status_board" -> """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":4,"my_role":"member"},"members":[""" +
                    listOf(boardRow(me, "나"), boardRow(GANA, "가나"), boardRow(GADA, "가다"), boardRow(MINT, "민트")).joinToString(",") + "]}"
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> unread
                "team_chat_send" -> """{"status":"ok","message_id":9,"created_at":"2026-12-01T00:00:09Z","mentions":[{"user_id":"$GANA","start":3,"length":3}]}"""
                "list_blocks" -> """[{"user_id":"$GADA","display_name":"가다","avatar_url":null}]"""
                else -> null
            }
        }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        val messages = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
        val store = TeamChatStore(h.context, groups, h.storeScope)
        store.blockedPeerIDs = { messages.blockedPeople.map { it.userID }.toSet() }
        store.loadBlockedPeers = { messages.loadBlocks() }
        advanceUntilIdle()
        check(store.gateOpen) { "시험 조립: 대화방 문" }
        return Rig(h, groups, store, PersonProfileDeps(messages, groups, openConversation = {}, openMyProfile = {}))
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

    private fun ComposeUiTest.fieldText(): String =
        onNodeWithTag(TeamChatTags.COMPOSER_FIELD).fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()

    // 없으면: '@' 를 쳐도 고르기 목록이 안 서거나 · 나 · 차단한 사람이 목록에 뜨거나 · 고른 이름이 글에 안 들어가거나 · 보낼 때 p_mentions 가 빠져
    //   불린 사람에게 알림이 안 간다.
    @Test
    fun typingAtOpensThePickerAndPickingInsertsTheNameAndSendsTheID() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, profile = r.deps) }() }
            settle(this@runTest)
            assertFalse(has(TeamChatTags.MENTION_PICKER), "'@' 를 치기 전엔 목록이 없다")
            onNodeWithTag(TeamChatTags.COMPOSER_FIELD).performTextInput("회의 @가")
            settle(this@runTest)
            assertTrue(has(TeamChatTags.MENTION_PICKER), "'@가' 를 치면 목록이 선다")
            assertTrue(has(TeamChatTags.mentionRow(GANA)))
            assertFalse(has(TeamChatTags.mentionRow(GADA)), "차단한 사람은 뜨지 않는다")
            assertFalse(has(TeamChatTags.mentionRow(MINT)), "이름이 안 맞는 사람은 뜨지 않는다")
            assertFalse(has(TeamChatTags.mentionRow(me)), "나는 뜨지 않는다")
            assertEquals(1, r.h.requests.count { it.rpcName == "team_status_board" }, "명단은 한 번")

            onNodeWithTag(TeamChatTags.mentionRow(GANA), useUnmergedTree = true).performClick()
            settle(this@runTest)
            assertEquals("회의 @가나 ", fieldText())
            assertFalse(has(TeamChatTags.MENTION_PICKER), "고르면 목록이 닫힌다")

            onNodeWithTag(TeamChatTags.COMPOSER_FIELD).performTextInput("3시")
            settle(this@runTest)
            onNodeWithTag(TeamChatTags.SEND).performClick()
            settle(this@runTest)
            val sent = Json.parseToJsonElement(r.h.requests.last { it.rpcName == "team_chat_send" }.bodyText) as JsonObject
            assertEquals(JsonPrimitive("회의 @가나 3시"), sent["p_body"])
            assertEquals(JsonArray(listOf(JsonPrimitive(GANA))), sent["p_mentions"])
            assertEquals("", fieldText())
        }
    }

    // 없으면: 서버가 준 부른 자리가 말풍선에서 안 칠해지거나(받은 글 링크 색 · 내 글 굵게) · 나를 부른 글이 TalkBack 으로 구분되지 않거나 ·
    //   칠한 이름에서 그 사람 프로필로 갈 길이 없다.
    @Test
    fun bubblesPaintMentionsAndOpenTheProfile() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { TeamChatRoomScreen(r.store, "g-1", onBack = {}, profile = r.deps) }() }
            settle(this@runTest)
            val received = onNodeWithTag(TeamChatTags.text(1)).fetchSemanticsNode().config
            val receivedText = received.getOrNull(SemanticsProperties.Text).orEmpty().single()
            val paint = receivedText.spanStyles.firstOrNull { it.start == 0 && it.end == 2 && it.item.fontWeight == FontWeight.SemiBold }
            assertNotNull(paint, "받은 글의 '@나' 가 칠해지지 않았다: ${receivedText.spanStyles}")
            assertEquals(TeamChatText.mentionsMeState, received.getOrNull(SemanticsProperties.StateDescription))

            val mine = onNodeWithTag(TeamChatTags.text(2)).fetchSemanticsNode().config
            val mineText = mine.getOrNull(SemanticsProperties.Text).orEmpty().single()
            assertTrue(mineText.spanStyles.any { it.start == 0 && it.end == 3 && it.item.fontWeight == FontWeight.Bold }, "내 글의 '@가나' 가 굵지 않다")
            assertEquals(null, mine.getOrNull(SemanticsProperties.StateDescription), "내 글엔 '나를 불렀어요' 가 없다")

            val plain = onNodeWithTag(TeamChatTags.text(3)).fetchSemanticsNode().config
            assertTrue(plain.getOrNull(SemanticsProperties.Text).orEmpty().single().spanStyles.isEmpty(), "부름 없는 글은 칠하지 않는다")
            assertFalse(plain.getOrNull(SemanticsActions.CustomActions).orEmpty().any { it.label.startsWith(TeamChatText.mentionProfileActionPrefix) })

            val action = mine[SemanticsActions.CustomActions].first { it.label == TeamChatText.mentionProfileActionPrefix + "@가나" }
            runOnIdle { action.action() }
            settle(this@runTest)
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            onNodeWithTag(PersonProfileTags.NAME).assertTextContains("가나")
        }
    }

    // 없으면: 나를 부른 안 읽은 글이 있어도 메시지 탭 대화방 줄에 표시가 없다(알림 끈 방이면 더욱 놓친다) · 없을 때도 '@' 가 선다.
    @Test
    fun roomRowShowsTheMentionMarkEvenWhenMuted() = runTest {
        for ((mentions, expected) in listOf(2 to true, 0 to false)) {
            val r = rig(
                unread = """{"status":"ok","items":[{"team_id":"g-1","unread":3,"mentions_unread":$mentions,"last":{"message_id":1,"from_display_name":"가나","preview":"@나 회의"}}]}""",
                chatMuted = true,
            )
            r.store.listDidAppear()
            advanceUntilIdle()
            runComposeUiTest {
                setContent { frame { TeamChatListSection(r.store, onOpen = {}) }() }
                settle(this@runTest)
                assertEquals(expected, has(TeamChatTags.mentionMark("g-1")), "mentions_unread=$mentions")
                val row = onNodeWithTag(TeamChatTags.row("g-1")).fetchSemanticsNode().config
                val said = row.getOrNull(SemanticsProperties.ContentDescription).orEmpty().joinToString(" ")
                assertEquals(expected, said.contains(TeamChatText.mentionUnreadLabel), "읽어 주는 글: $said")
            }
        }
    }

    private companion object {
        const val GANA = "aaaaaaaa-0000-4000-8000-00000000000a"
        const val GADA = "bbbbbbbb-0000-4000-8000-00000000000b"
        const val MINT = "cccccccc-0000-4000-8000-00000000000c"
    }
}
