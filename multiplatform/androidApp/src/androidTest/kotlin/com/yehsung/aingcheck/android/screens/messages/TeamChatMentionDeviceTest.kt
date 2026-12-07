// 계약: .claude/chat-asks-1206/server/MENTION-contract.md · 대표 결재 #d_KTgASmLvh9MM
// 〔판 13 · 멘션〕 에뮬레이터(창 없이 띄운 것)에서 그룹 대화방 '@이름' 을 진짜 그리기 · 입력으로 잰다(스텁 서버 — 운영 호출 없음).
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
//  ① 나를 부른 글(금색 테두리 · 링크 색 이름) · 내가 부른 글(굵은 이름)이 그려진다
//  ② 입력칸에 '@새' 를 치면 입력줄 위에 고르기 목록(나 빼고 '새' 가 든 사람)이 선다
//  ③ 고르면 '@새벽코더 ' 로 바뀌고, 보내면 p_mentions 에 그 사람 id 가 실린다
//  ④ 메시지 탭 대화방 줄 — 알림 끈 방이라도 나를 부른 안 읽은 글이 있으면 '@' 표시
package com.yehsung.aingcheck.android.screens.messages

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.font.FontWeight
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class TeamChatMentionDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private fun rig(scope: TestScope, chatMuted: Boolean, unread: String): Pair<ScreenHarness, TeamChatStore> {
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> teamMine(chatMuted)
                "team_status_board" -> BOARD
                "team_chat_page" -> if (r.bodyText.contains("p_before")) """{"status":"ok","items":[],"next":null}""" else PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> unread
                "team_chat_send" -> """{"status":"ok","message_id":9,"created_at":"2026-09-16T10:09:00Z","mentions":[{"user_id":"$FRIEND_ID","start":0,"length":5}]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        return h to store
    }

    @Test
    fun roomPaintsMentionsPickerInsertsAndSendSendsTheID() {
        val scope = TestScope()
        val (h, store) = rig(scope, chatMuted = false, unread = """{"status":"ok","items":[]}""")
        show { TeamChatRoomScreen(store, TEAM, onBack = {}) }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.bubble(3)) }
        settle()

        // ① 그려진 모양
        val received = compose.onNodeWithTag(TeamChatTags.text(1)).fetchSemanticsNode().config
        assertEquals(TeamChatText.mentionsMeState, received.getOrNull(SemanticsProperties.StateDescription))
        assertTrue(received.getOrNull(SemanticsProperties.Text).orEmpty().single().spanStyles.any { it.start == 0 && it.end == 2 && it.item.fontWeight == FontWeight.SemiBold })
        val mine = compose.onNodeWithTag(TeamChatTags.text(2)).fetchSemanticsNode().config
        assertTrue(mine.getOrNull(SemanticsProperties.Text).orEmpty().single().spanStyles.any { it.start == 0 && it.end == 5 && it.item.fontWeight == FontWeight.Bold })
        shot("mention-1-room")

        // ② '@새' → 고르기 목록
        compose.onNodeWithTag(TeamChatTags.COMPOSER_FIELD).performTextInput("@새")
        pump(scope)
        compose.waitUntil(10_000) { exists(TeamChatTags.MENTION_PICKER) }
        settle()
        assertTrue(exists(TeamChatTags.mentionRow(FRIEND_ID)))
        assertTrue(exists(TeamChatTags.mentionRow(SPROUT_ID)))
        assertFalse("나는 목록에 없다", exists(TeamChatTags.mentionRow(ME)))
        assertFalse("'새' 가 없는 사람은 없다", exists(TeamChatTags.mentionRow(MINT_ID)))
        shot("mention-2-picker")

        // ③ 고르기 → 글에 이름 → 보내기
        compose.onNodeWithTag(TeamChatTags.mentionRow(FRIEND_ID), useUnmergedTree = true).performClick()
        settle()
        assertEquals("@새벽코더 ", fieldText())
        assertFalse(exists(TeamChatTags.MENTION_PICKER))
        compose.onNodeWithTag(TeamChatTags.COMPOSER_FIELD).performTextInput("확인했어요")
        settle()
        shot("mention-3-picked")
        compose.onNodeWithTag(TeamChatTags.SEND).performClick()
        pump(scope)
        compose.waitUntil(10_000) { h.requests.any { it.rpcName == "team_chat_send" } }
        val sent = Json.parseToJsonElement(h.requests.last { it.rpcName == "team_chat_send" }.bodyText) as JsonObject
        assertEquals(JsonPrimitive("@새벽코더 확인했어요"), sent["p_body"])
        assertEquals(JsonArray(listOf(JsonPrimitive(FRIEND_ID))), sent["p_mentions"])
    }

    @Test
    fun listRowShowsTheMentionMarkInAMutedRoom() {
        val scope = TestScope()
        val (_, store) = rig(
            scope, chatMuted = true,
            unread = """{"status":"ok","items":[{"team_id":"$TEAM","unread":3,"mentions_unread":1,"last":{"message_id":3,"from_display_name":"새벽코더","preview":"@나 오늘 회의 3시에 와요","mentions_me":true}}]}""",
        )
        instrumentation.runOnMainSync { store.listDidAppear() }
        pump(scope)
        show { TeamChatListSection(store, onOpen = {}) }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.row(TEAM)) }
        settle()
        assertTrue("알림 끈 방도 '@' 표시", exists(TeamChatTags.mentionMark(TEAM)))
        shot("mention-4-list-mark-muted")
    }

    // ---------------------------------------------------------------- 공용

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) {
        compose.runOnUiThread {
            compose.activity.enableEdgeToEdge()
            @Suppress("DEPRECATION")
            compose.activity.window.setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        }
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) { content() }
                }
            }
        }
    }

    private fun fieldText(): String =
        compose.onNodeWithTag(TeamChatTags.COMPOSER_FIELD).fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(700)
        compose.waitForIdle()
    }

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(400)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val TEAM = "team-1"
        const val FRIEND_ID = "a1111111-1111-4111-8111-111111111111"
        const val SPROUT_ID = "a2222222-2222-4222-8222-222222222222"
        const val MINT_ID = "a3333333-3333-4333-8333-333333333333"

        fun teamMine(chatMuted: Boolean) =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":$chatMuted,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String, character: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        private fun boardRow(id: String, name: String, character: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"role":"member","center":null,""" +
                """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false}}"""

        val BOARD = """{"status":"ok","team":{"team_id":"$TEAM","name":"새벽반","member_count":4,"my_role":"member"},"members":[""" +
            listOf(boardRow(ME, "나", "aing"), boardRow(FRIEND_ID, "새벽코더", "aing"), boardRow(SPROUT_ID, "새싹", "fox"), boardRow(MINT_ID, "민트", "aing"))
                .joinToString(",") + "]}"

        private val FRIEND = card(FRIEND_ID, "새벽코더", "aing")
        private val MYSELF = card(ME, "나", "aing")

        val PAGE = """{"status":"ok","items":[""" + listOf(
            """{"message_id":3,"from":$FRIEND,"from_deleted":false,"body":"그냥 이야기예요","photo":null,"created_at":"2026-09-16T10:03:00Z","hidden":false}""",
            """{"message_id":2,"from":$MYSELF,"from_deleted":false,"body":"@새벽코더 네 갈게요","photo":null,"created_at":"2026-09-16T10:02:00Z","hidden":false,""" +
                """"mentions":[{"user_id":"$FRIEND_ID","start":0,"length":5}],"mentions_me":false}""",
            """{"message_id":1,"from":$FRIEND,"from_deleted":false,"body":"@나 오늘 회의 3시에 와요","photo":null,"created_at":"2026-09-16T10:01:00Z","hidden":false,""" +
                """"mentions":[{"user_id":"$ME","start":0,"length":2}],"mentions_me":true}""",
        ).joinToString(",") + """],"next":null}"""
    }
}
