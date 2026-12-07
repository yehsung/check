// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md · 대표 결정 #d_3wiDGkXmO7pY
// 〔판 13 · 반응〕 에뮬레이터(창 없이 띄운 것)에서 그룹 대화방 · 1:1 이모지 반응을 진짜 그리기 · 손짓으로 잰다(스텁 서버 — 운영 호출 없음).
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
//  ① 그룹 방: 말풍선 밑 칩(내 반응은 강조색) → 글을 길게 눌러 뜬 시스템 도구 막대의 [반응 달기] → 여섯 칸 고르개 → 고르면 team_chat_react
//  ② 칩을 길게 누르면 누른 사람 시트(묶음 머리 · 이름)
//  ③ 1:1: 같은 칩 · 도구 막대 [반응 달기] → 고르개 → message_react
package com.yehsung.aingcheck.android.screens.messages

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.ChatReactionTags
import com.yehsung.aingcheck.ui.screens.messages.ConversationScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class ChatReactionDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Test
    fun groupRoomChipsToolbarPickerAndPeopleSheet() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> BOOT_ON
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> if (r.bodyText.contains("p_before")) """{"status":"ok","items":[],"next":null}""" else PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                "team_chat_react" -> """{"status":"ok","message_id":2,"changed":true,"reactions":[{"key":"thumbs_up","count":1,"mine":true}]}"""
                "team_chat_reaction_people" ->
                    """{"status":"ok","message_id":1,"items":[{"key":"heart","count":3,"people":[$MYSELF,$FRIEND,$SPROUT]},{"key":"laugh","count":1,"people":[$SPROUT]}]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        show { TeamChatRoomScreen(store, TEAM, onBack = {}) }
        pump(scope)
        compose.waitUntil(15_000) { exists(ChatReactionTags.chip("1", "heart")) }
        settle()
        assertEquals("하트 3명, 나도 누름", description(ChatReactionTags.chip("1", "heart")))
        shot("reaction-1-group-chips")

        // 글을 길게 눌러 고르면 시스템 도구 막대 — 맨 앞에 [반응 달기].
        // 가운데는 띄어쓰기에 걸릴 수 있다(빈칸을 길게 누르면 고를 낱말이 없어 막대가 안 뜬다) — 첫 글자 쪽을 누른다.
        compose.onNodeWithText("네 갈게요", useUnmergedTree = true).performTouchInput { longClick(Offset(width * 0.12f, height / 2f), durationMillis = 1_000) }
        settle()
        assertTrue("도구 막대에 [반응 달기]가 없다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(ChatReactionText.addAction)))
        shot("reaction-2-group-toolbar")
        assertTrue(TextToolbarProbe.click(instrumentation, ChatReactionText.addAction))
        compose.waitUntil(5_000) { exists(ChatReactionTags.picker("2")) }
        settle()
        shot("reaction-3-group-picker")
        compose.onNodeWithTag(ChatReactionTags.pick("2", "thumbs_up"), useUnmergedTree = true).performClick()
        pump(scope)
        compose.waitUntil(5_000) { exists(ChatReactionTags.chip("2", "thumbs_up")) }
        assertEquals("""{"p_team_id":"$TEAM","p_message_id":2,"p_key":"thumbs_up","p_on":true}""", h.requests.last { it.rpcName == "team_chat_react" }.bodyText)

        // 칩을 길게 누르면 누른 사람.
        compose.onNodeWithTag(ChatReactionTags.chip("1", "heart"), useUnmergedTree = true).performTouchInput { longClick() }
        pump(scope)
        compose.waitUntil(5_000) { exists(TeamChatTags.REACTION_PEOPLE) }
        settle()
        compose.onNodeWithText("❤️ 하트 3명", useUnmergedTree = true).assertExists()
        shot("reaction-4-group-people")
    }

    @Test
    fun directConversationChipsToolbarAndPicker() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> BOOT_ON
                "message_history_with_pokes" -> "[" + listOf(
                    head("h-3", 60, mine = false, body = "내일 회의 10시로 옮겼어요"),
                    head("h-2", 120, mine = true, body = "좋아요, 자료 올려 둘게요"),
                    head("h-1", 180, mine = false, body = "자료 고마워요"),
                ).joinToString(",") + "]"
                "message_reactions" -> """{"status":"ok","items":[{"message_id":"h-2","reactions":[{"key":"heart","count":1,"mine":false}]},""" +
                    """{"message_id":"h-1","reactions":[{"key":"check","count":1,"mine":true}]}]}"""
                "message_react" -> """{"status":"ok","changed":true,"reactions":[{"key":"wow","count":1,"mine":true}]}"""
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "app_user_directory" -> "[" + person(MINT, "민트초코") + "]"
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "message_threads" -> "[]"
                "message_page" -> "[]"
                else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
            }
        }
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, chatMarkdown = true, chatReactionsGate = true)
        instrumentation.runOnMainSync { store.appDidBecomeActive() }
        pump(scope)
        show { ConversationScreen(store, MINT, onBack = {}, composerState = rememberTextFieldState()) }
        pump(scope)
        compose.waitUntil(15_000) { exists(ChatReactionTags.chip("h-1", "check")) }
        settle()
        assertEquals("확인 1명, 나도 누름", description(ChatReactionTags.chip("h-1", "check")))
        shot("reaction-5-dm-chips")

        compose.onNodeWithText("내일 회의 10시로 옮겼어요", useUnmergedTree = true).performTouchInput { longClick(Offset(width * 0.12f, height / 2f), durationMillis = 1_000) }
        settle()
        assertTrue("도구 막대에 [반응 달기]가 없다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(ChatReactionText.addAction)))
        assertTrue(TextToolbarProbe.click(instrumentation, ChatReactionText.addAction))
        compose.waitUntil(5_000) { exists(ChatReactionTags.picker("h-3")) }
        settle()
        shot("reaction-6-dm-picker")
        compose.onNodeWithTag(ChatReactionTags.pick("h-3", "wow"), useUnmergedTree = true).performClick()
        pump(scope)
        compose.waitUntil(5_000) { exists(ChatReactionTags.chip("h-3", "wow")) }
        assertEquals("""{"p_message_id":"h-3","p_key":"wow","p_on":true}""", h.requests.last { it.rpcName == "message_react" }.bodyText)
        settle()
        shot("reaction-7-dm-reacted")
        assertTrue(exists(MessagesTags.bubble("h-3")))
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

    private fun description(tag: String): String? =
        compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull()?.config?.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull()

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
        const val MINT = "d0000000-0000-4000-8000-0000000000a1"
        const val FRIEND_ID = "a1111111-1111-4111-8111-111111111111"
        const val SPROUT_ID = "a2222222-2222-4222-8222-222222222222"
        /** 데모 시계(2026-09-17 14:05 KST). */
        const val NOW = 1_789_621_500L

        val BOOT_ON = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String, character: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        val FRIEND = card(FRIEND_ID, "새벽코더", "aing")
        val SPROUT = card(SPROUT_ID, "새싹", "fox")
        val MYSELF = card(ME, "나", "aing")

        val PAGE = """{"status":"ok","items":[""" + listOf(
            """{"message_id":3,"from":$SPROUT,"from_deleted":false,"body":"저도 갈게요!","photo":null,"created_at":"2026-09-16T10:03:00Z","hidden":false,""" +
                """"reactions":[]}""",
            """{"message_id":2,"from":$MYSELF,"from_deleted":false,"body":"네 갈게요","photo":null,"created_at":"2026-09-16T10:02:00Z","hidden":false,"reactions":[]}""",
            """{"message_id":1,"from":$FRIEND,"from_deleted":false,"body":"오늘 회의 3시에 해요","photo":null,"created_at":"2026-09-16T10:01:00Z","hidden":false,""" +
                """"reactions":[{"key":"thumbs_up","count":2,"mine":false},{"key":"heart","count":3,"mine":true},{"key":"laugh","count":1,"mine":false}]}""",
        ).joinToString(",") + """],"next":null}"""

        fun person(id: String, name: String): String =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":true,"message_capable":true,"center":null,""" +
                """"status_message":null,"focus_mode":false,"team_ids":["$TEAM"]}"""

        fun head(id: String, secondsAgo: Long, mine: Boolean, body: String): String {
            val from = if (mine) ME else MINT
            val to = if (mine) MINT else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"$body","created_at":null,"is_mine":$mine,""" +
                """"peer_user_id":"$MINT","peer_display_name":"민트초코","peer_avatar_url":null,"created_epoch":${NOW - secondsAgo},""" +
                """"read_by_peer":${if (mine) "true" else "null"},"unread":${if (mine) "null" else "false"},"kind":"message","can_send":true}"""
        }
    }
}
