// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-6 · 아이폰 인계 .claude/phone-1024/HANDOFF-A46-ios-1206.md §2 · §3
// 〔판 13 · A46〕 에뮬레이터(창 없이 띄운 것)에서 그룹장의 대화방 글 가리기를 진짜 그리기 · 손짓으로 잰다(스텁 서버 — 운영 호출 없음).
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
//  ① 그룹장이 가린 자리표('그룹장이 가린 글이에요')를 길게 누르면 [다시 보이기] → 확인 창(아이폰 글자) → [취소]
//  ② 남의 글을 길게 눌러 고르면 시스템 도구 막대에 [신고] · [가리기] · [차단] — 내 글은 [가리기]만
//  ③ [가리기] → 확인 창 → [가리기] → team_chat_hide(p_hidden:true) → 그 자리가 자리표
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class TeamChatHideDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Test
    fun ownerHidesFromTheToolbarAndSeesUnhideOnTheLeaderPlaceholder() {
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
                "team_chat_hide" -> """{"status":"ok","message_id":1,"hidden":true,"changed":true,"hidden_kind":"leader"}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        instrumentation.runOnMainSync { groups.refresh() }
        pump(scope)
        show { TeamChatRoomScreen(store, TEAM, onBack = {}) }
        pump(scope)
        compose.waitUntil(15_000) { compose.onAllNodesWithText("오늘 회의 3시에 해요", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
        shot("hide-1-room")

        // ① 그룹장이 가린 자리표 — 길게 누르면 [다시 보이기] · 확인 창 · [취소].
        compose.onNodeWithText(TeamChatHideText.leaderHiddenBody).performTouchInput { longClick() }
        settle()
        compose.waitUntil(5_000) { exists(TeamChatTags.unhideItem(3)) }
        shot("hide-2-unhide-menu")
        compose.onNodeWithTag(TeamChatTags.unhideItem(3)).performClick()
        settle()
        compose.onNodeWithText(TeamChatHideText.unhideConfirmTitle).assertExists()
        shot("hide-3-unhide-confirm")
        compose.onNodeWithTag(GroupManageTags.CONFIRM_CANCEL).performClick()
        settle()
        assertEquals(0, h.requests.count { it.rpcName == "team_chat_hide" })

        // ② 내 글 — 도구 막대에 [가리기]는 있고 [신고]는 없다.
        compose.onNodeWithText("네 갈게요", useUnmergedTree = true).performTouchInput { longClick(Offset(width * 0.12f, height / 2f), durationMillis = 1_000) }
        settle()
        assertTrue("내 글 도구 막대: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(TeamChatHideText.hideAction)))
        assertFalse(TeamChatText.reportAction in TextToolbarProbe.labels(instrumentation))
        compose.onNodeWithText("저도 갈게요!", useUnmergedTree = true).performClick()
        settle()

        // ③ 남의 글 — [신고] · [가리기] · [차단] → [가리기] → 확인 → 자리표.
        compose.onNodeWithText("오늘 회의 3시에 해요", useUnmergedTree = true).performTouchInput { longClick(Offset(width * 0.12f, height / 2f), durationMillis = 1_000) }
        settle()
        val wanted = setOf(TeamChatText.reportAction, TeamChatHideText.hideAction, TeamChatText.blockAction)
        assertTrue("도구 막대: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, wanted))
        shot("hide-4-toolbar")
        assertTrue(TextToolbarProbe.click(instrumentation, TeamChatHideText.hideAction))
        settle()
        compose.onNodeWithText(TeamChatHideText.hideConfirmTitle).assertExists()
        shot("hide-5-confirm")
        compose.onNodeWithTag(GroupManageTags.CONFIRM).performClick()
        pump(scope)
        compose.waitUntil(5_000) { compose.onAllNodesWithText(TeamChatHideText.leaderHiddenBody).fetchSemanticsNodes().size == 2 }
        assertEquals("""{"p_team_id":"$TEAM","p_message_id":1,"p_hidden":true}""", h.requests.single { it.rpcName == "team_chat_hide" }.bodyText)
        settle()
        shot("hide-6-hidden")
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

        val BOOT_ON = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"team_chat_hide\":true")

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"owner","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String, character: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        val FRIEND = card(FRIEND_ID, "새벽코더", "aing")
        val SPROUT = card(SPROUT_ID, "새싹", "fox")
        val MYSELF = card(ME, "나", "aing")

        val PAGE = """{"status":"ok","items":[""" + listOf(
            """{"message_id":4,"from":$SPROUT,"from_deleted":false,"body":"저도 갈게요!","photo":null,"created_at":"2026-09-16T10:04:00Z","hidden":false,"reactions":[]}""",
            """{"message_id":3,"from":$SPROUT,"from_deleted":false,"body":null,"photo":null,"created_at":"2026-09-16T10:03:00Z","hidden":true,"hidden_kind":"leader","reactions":[]}""",
            """{"message_id":2,"from":$MYSELF,"from_deleted":false,"body":"네 갈게요","photo":null,"created_at":"2026-09-16T10:02:00Z","hidden":false,"reactions":[]}""",
            """{"message_id":1,"from":$FRIEND,"from_deleted":false,"body":"오늘 회의 3시에 해요","photo":null,"created_at":"2026-09-16T10:01:00Z","hidden":false,"reactions":[]}""",
        ).joinToString(",") + """],"next":null}"""
    }
}
