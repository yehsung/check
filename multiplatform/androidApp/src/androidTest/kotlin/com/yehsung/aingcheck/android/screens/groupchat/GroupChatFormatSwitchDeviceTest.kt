// 〔판 13 · 대표 #d_CJxxRfAyalfw "세 기기 새 판이 다 나온 날 한꺼번에 켜기" · 계약 MARKDOWN-SWITCH §4〕 그룹 대화방 굵게 · 제목 서버 스위치.
// 에뮬레이터(창 없이) · 스텁 서버(운영 호출 없음 — '켬'은 앱 안 스텁 응답으로만, 운영 스위치는 건드리지 않는다).
//  · 꺼짐(false): '**' · '#' 기호는 글자 그대로, 링크는 눌린다.
//  · 켬(true): 그룹 말풍선이 굵게 · 제목 · 서버가 다시 끄면(다음 app_bootstrap) 그 자리에서 글자째로 돌아간다.
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.groupchat

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontWeight
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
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
class GroupChatFormatSwitchDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private class RecordingUri : UriHandler {
        val opened = mutableListOf<String>()
        override fun openUri(uri: String) {
            opened += uri
        }
    }

    private lateinit var h: ScreenHarness

    private fun room(scope: TestScope, switch: String): TeamChatStore {
        h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        val bootstrap = ServerModeFixtures.withChatGroupFormat(ServerModeFixtures.appBootstrapGroup, switch)
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> bootstrap
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> if (r.bodyText.contains("p_before")) """{"status":"ok","items":[],"next":null}""" else PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        return store
    }

    // 없으면(판 13 첫 커밋 ead00a34 — 늘 켬): 서버가 끈 채여도 안드로이드만 굵게 · 제목으로 그린다.
    @Test
    fun switchOffKeepsSymbolsAsTextAndLinksStillOpen() {
        val scope = TestScope()
        val store = room(scope, "false")
        val uri = RecordingUri()
        open(store, uri, scope)
        assertEquals(OFF_1, textOf(1).second.layoutInput.text.text)
        assertEquals(OFF_2, textOf(2).second.layoutInput.text.text)
        assertFalse("꺼짐인데 굵게를 그렸다", bold(1) || bold(2))
        val (inner, layout) = textOf(1)
        val text = layout.layoutInput.text.text
        inner.performTouchInput { click(layout.getBoundingBox(text.indexOf("docs") + 1).center) }
        settle()
        assertEquals("꺼짐이어도 링크는 눌려야 한다", listOf("https://docs.example/a"), uri.opened)
        shot("group-format-1-off")
    }

    @Test
    fun switchOnDrawsBoldAndHeadingsAndTurningItOffGoesBackToText() {
        val scope = TestScope()
        val store = room(scope, "true")
        open(store, RecordingUri(), scope)
        assertEquals("회의 자료는 https://docs.example/a 에 있어요", textOf(1).second.layoutInput.text.text)
        assertEquals("공지\n오늘 회의 3시예요", textOf(2).second.layoutInput.text.text)
        assertTrue("켬인데 굵게 · 제목이 없다", bold(1) && bold(2))
        shot("group-format-2-on")

        // 서버가 다시 끈 뒤 다음 app_bootstrap — 열린 방의 말풍선이 글자째로 돌아간다.
        val current = h.context.serverGate.state.bootstrap!!
        instrumentation.runOnMainSync { h.context.serverGate.applyBootstrap(ME, current.copy(features = current.features!!.copy(chatGroupFormat = false))) }
        settle()
        assertEquals(OFF_1, textOf(1).second.layoutInput.text.text)
        assertEquals(OFF_2, textOf(2).second.layoutInput.text.text)
        assertFalse(bold(1) || bold(2))
        shot("group-format-3-turned-off")
    }

    private fun open(store: TeamChatStore, uri: UriHandler, scope: TestScope) {
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalUriHandler provides uri) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) { TeamChatRoomScreen(store, TEAM, onBack = {}) }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { compose.onAllNodesWithTag(TeamChatTags.text(2), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
    }

    private fun textOf(messageID: Long): Pair<androidx.compose.ui.test.SemanticsNodeInteraction, TextLayoutResult> {
        val node = compose.onNode(hasAnyAncestor(hasTestTag(TeamChatTags.text(messageID))) and hasText("회의", substring = true), useUnmergedTree = true)
        val layouts = mutableListOf<TextLayoutResult>()
        node.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
        return node to layouts.single()
    }

    private fun bold(messageID: Long): Boolean =
        textOf(messageID).second.layoutInput.text.spanStyles.any { (it.item.fontWeight?.weight ?: 0) >= FontWeight.Bold.weight }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(600)
        compose.waitForIdle()
    }

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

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
        const val OFF_1 = "**회의** 자료는 https://docs.example/a 에 있어요"
        const val OFF_2 = "# 공지\n오늘 **회의** 3시예요"

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private val FRIEND =
            """{"user_id":"a1111111-1111-4111-8111-111111111111","display_name":"새벽코더","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        /** 서버처럼 최신부터. 1 굵게 + 맨 주소 · 2 제목 줄 + 굵게. */
        val PAGE: String =
            """{"status":"ok","items":[""" +
                """{"message_id":2,"from":$FRIEND,"from_deleted":false,"body":"# 공지\n오늘 **회의** 3시예요","photo":null,"created_at":"2026-09-16T12:02:00Z","hidden":false},""" +
                """{"message_id":1,"from":$FRIEND,"from_deleted":false,"body":"$OFF_1","photo":null,"created_at":"2026-09-16T12:01:00Z","hidden":false}""" +
                """],"next":null}"""
    }
}
