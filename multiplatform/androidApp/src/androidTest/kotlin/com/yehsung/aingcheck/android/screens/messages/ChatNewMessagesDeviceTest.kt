// 〔판 13 · 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게 해주세요" — HANDOFF-대화방-손보기.md 6번〕
// 에뮬레이터(창 없이 띄운 것)에서 진짜 스크롤로 잰다(스텁 서버 — 운영 호출 없음). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
// 그룹 대화방:
//  ① 맨 밑에서 새 글 둘이 한꺼번에 와도 따라 내려가 보인다(예전 '줄 번호 ≤ 1' 판정은 여기서 못 따라갔다)
//  ② 올려 읽는 중 새 글이 오면 보던 말풍선 자리가 그대로이고 '새 글 2개 ↓' — 하나 더 오면 '새 글 3개 ↓' — 누르면 맨 밑 · 단추 사라짐
//  ③ 올려 읽는 중 내 글이 (남의 글과 함께) 오면 맨 밑으로 간다
// 1:1 대화:
//  ④ 올려 읽는 중 새 말이 오면 자리가 그대로이고 '새 글 1개 ↓'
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
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.conversationMessages
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.ConversationScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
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
import kotlin.math.abs

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class ChatNewMessagesDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    // ---------------------------------------------------------------- 그룹 대화방

    /** 서버가 내려 줄 최신 쪽(글 id 1..[last]) · 내 글 id. */
    private var last = 60L
    private val mine = mutableSetOf(3L, 6L, 30L)

    @Test
    fun groupRoomFollowsAtTheBottomButKeepsPlaceWhileReading() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                // 첫 쪽만(최신 60줄까지) — 지난 쪽은 없다(위 끝 저절로 불러오기와 섞이지 않게).
                "team_chat_page" -> if (r.bodyText.contains("p_before")) """{"status":"ok","items":[],"next":null}""" else roomPage(1L..last)
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        show { TeamChatRoomScreen(store, TEAM, onBack = {}) }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.bubble(60)) }
        settle()
        assertTrue("처음 열면 맨 밑", fullyShown(TeamChatTags.bubble(60)))

        fun arrive(vararg ids: Long, minePart: Set<Long> = emptySet()) {
            mine += minePart
            last = ids.max()
            instrumentation.runOnMainSync { store.handleSignal() }
            pump(scope)
            // 스토어에 닿을 때까지(올려 읽는 중이면 새 말풍선은 화면 밖이라 그려지지 않는다).
            compose.waitUntil(10_000) { store.rows(TEAM).lastOrNull()?.messageID == last }
            settle()
        }

        // ① 맨 밑에서 남의 새 글 둘이 한꺼번에 → 따라 내려가 둘 다 보인다.
        arrive(61, 62)
        assertTrue("맨 밑에서 새 글 둘이 왔는데 따라가지 않았다", fullyShown(TeamChatTags.bubble(62)))
        assertFalse(exists(TeamChatTags.NEW_MESSAGE_BUTTON))
        shot("new-messages-group-1-followed-at-bottom")

        // ② 올려 읽는 중 → 자리 그대로 · '새 글 2개 ↓' → 하나 더 '새 글 3개 ↓' → 누르면 맨 밑
        readUp(scope)
        val anchor = visibleBubble()
        val before = bounds(anchor)
        arrive(63, 64)
        assertTrue("읽던 자리가 움직였다(${before.top} → ${bounds(anchor).top})", abs(bounds(anchor).top - before.top) < 3f)
        assertEquals("새 글 2개 ↓", buttonText())
        shot("new-messages-group-2-button-while-reading")
        arrive(65)
        assertTrue(abs(bounds(anchor).top - before.top) < 3f)
        assertEquals("새 글 3개 ↓", buttonText())
        compose.onNodeWithTag(TeamChatTags.NEW_MESSAGE_BUTTON).performClick()
        settle()
        assertTrue("단추를 눌렀는데 맨 밑이 아니다", fullyShown(TeamChatTags.bubble(65)))
        assertFalse(exists(TeamChatTags.NEW_MESSAGE_BUTTON))
        shot("new-messages-group-3-after-tap")

        // ③ 올려 읽는 중 내 글이 남의 글과 함께 오면(내 글 뒤에 남의 글이 바로 붙어 맨 아래가 남의 글이어도) 맨 밑으로
        readUp(scope)
        arrive(66, 67, minePart = setOf(66))
        assertTrue("내 글이 왔는데 맨 밑으로 가지 않았다", fullyShown(TeamChatTags.bubble(67)))
        assertFalse(exists(TeamChatTags.NEW_MESSAGE_BUTTON))
    }

    // ---------------------------------------------------------------- 1:1 대화

    private var heads = (1..30).map { it }

    @Test
    fun conversationKeepsPlaceAndCountsWhileReading() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r -> conversationReply(r) }
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, chatMarkdown = true)
        instrumentation.runOnMainSync { store.appDidBecomeActive() }
        pump(scope)
        show { ConversationScreen(store, MINT, onBack = {}, composerState = rememberTextFieldState()) }
        pump(scope)
        compose.waitUntil(15_000) { exists(MessagesTags.bubble("h-30")) }
        settle()

        readUp(scope)
        val anchor = visibleBubble(prefix = "bubble-")
        val before = bounds(anchor)
        heads = (1..31).map { it }
        instrumentation.runOnMainSync { store.requestActivityRefresh(includeHistory = true) }
        pump(scope)
        compose.waitUntil(10_000) { store.conversationMessages(MINT).any { it.id == "h-31" } }
        settle()
        assertTrue("읽던 자리가 움직였다", abs(bounds(anchor).top - before.top) < 3f)
        assertEquals("새 글 1개 ↓", buttonText(MessagesTags.NEW_MESSAGE_BUTTON))
        shot("new-messages-conversation-1-button-while-reading")
        compose.onNodeWithTag(MessagesTags.NEW_MESSAGE_BUTTON).performClick()
        settle()
        assertTrue(fullyShown(MessagesTags.bubble("h-31")))
    }

    private fun conversationReply(r: RecordedRequest): String? = when (r.rpcName) {
        "message_history_with_pokes" -> "[" + heads.reversed().joinToString(",") { n -> head("h-$n", (40 - n) * 60L, mine = n % 5 == 0, body = "지난 이야기 $n") } + "]"
        "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
        "app_user_directory" -> "[" + person(MINT, "민트초코") + "]"
        "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
        "message_threads" -> "[]"
        "message_page" -> "[]"
        else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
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

    private fun list() = compose.onAllNodes(hasScrollToIndexAction())[0]

    private fun listBounds(): Rect = list().fetchSemanticsNode().boundsInWindow

    private fun bounds(tag: String): Rect = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().first().boundsInWindow

    private fun fullyShown(tag: String): Boolean {
        val nodes = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes()
        if (nodes.isEmpty()) return false
        val b = nodes.first().boundsInWindow
        val l = listBounds()
        return b.top >= l.top - 1f && b.bottom <= l.bottom + 1f
    }

    /** 화면 가운데쯤 보이는 말풍선 하나의 표지(읽던 자리 기준점). */
    private fun visibleBubble(prefix: String = "team-chat-bubble:"): String {
        val l = listBounds()
        val mid = (l.top + l.bottom) / 2f
        return compose.onAllNodes(androidx.compose.ui.test.SemanticsMatcher("bubble") { n ->
            n.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(prefix) == true
        }, useUnmergedTree = true).fetchSemanticsNodes()
            .filter { it.boundsInWindow.top > l.top && it.boundsInWindow.bottom < l.bottom }
            .minBy { abs((it.boundsInWindow.top + it.boundsInWindow.bottom) / 2f - mid) }
            .config[SemanticsProperties.TestTag]
    }

    /** 위로 올려 읽는다(지난 글 쪽으로 몇 번 끈다 — 맨 위까지는 가지 않는다). */
    private fun readUp(scope: TestScope) {
        repeat(2) {
            list().performTouchInput { swipeDown(startY = top + height * 0.30f, endY = top + height * 0.70f, durationMillis = 400) }
            compose.waitForIdle()
            pump(scope)
        }
        settle()
        assertFalse("올렸는데 단추가 이미 떠 있다", exists(TeamChatTags.NEW_MESSAGE_BUTTON) || exists(MessagesTags.NEW_MESSAGE_BUTTON))
    }

    private fun buttonText(tag: String = TeamChatTags.NEW_MESSAGE_BUTTON): String {
        compose.waitUntil(5_000) { exists(tag) }
        return compose.onNodeWithTag(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString("") { it.text }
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

    private fun roomPage(ids: LongRange): String {
        val lines = ids.reversed().map { id ->
            val at = "2026-09-16T%02d:%02d:00Z".format(10 + id / 60, id % 60)
            """{"message_id":$id,"from":${if (id in mine) MYSELF else FRIEND},"from_deleted":false,"body":"그룹 글 $id","photo":null,"created_at":"$at","hidden":false}"""
        }
        return """{"status":"ok","items":[""" + lines.joinToString(",") + """],"next":null}"""
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val MINT = "d0000000-0000-4000-8000-0000000000a1"
        const val TEAM = "team-1"
        /** 데모 시계(2026-09-17 14:05 KST). */
        const val NOW = 1_789_621_500L

        fun person(id: String, name: String): String =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":true,"message_capable":true,"center":null,""" +
                """"status_message":null,"focus_mode":false,"team_ids":["$TEAM"]}"""

        fun head(id: String, secondsAgo: Long, mine: Boolean, body: String): String {
            val from = if (mine) ME else MINT
            val to = if (mine) MINT else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"$body","created_at":null,"is_mine":$mine,""" +
                """"peer_user_id":"$MINT","peer_display_name":"민트초코","peer_avatar_url":null,"created_epoch":${NOW - secondsAgo},""" +
                """"read_by_peer":${if (mine) "true" else "null"},"unread":${if (mine) "null" else "false"},"kind":"message"}"""
        }

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"소마","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":80,"member_cap":80,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        private val FRIEND = card("a1111111-1111-4111-8111-111111111111", "새벽코더")
        private val MYSELF = card(ME, "나")
    }
}
