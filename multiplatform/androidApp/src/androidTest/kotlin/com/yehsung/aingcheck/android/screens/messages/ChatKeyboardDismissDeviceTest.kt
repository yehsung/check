// 〔판 13 · 대표 12-06 #72E864D8〕 "모바일에서 채팅창 올라왔을때 손으로 드래그 하거나 위에 채팅창 빈곳 누르면 채팅창 내려가게끔 개선해줘"
// 증거(에뮬레이터 — 창 없이 · 봉인해 띄운 것, 진짜 소프트 키보드). 1:1 대화 · 그룹 대화방을 스텁 서버(ScreenHarness — 운영 호출 없음)로 채우고
// 입력칸을 눌러 키보드를 올린 뒤 진짜 손가락으로:
//  ① 목록을 아래로 조금 끌면 키보드가 내려간다
//  ② 말풍선 옆 빈 곳을 짧게 누르면 내려간다 · 말풍선을 누르면 그대로다
//  ③ 대화방 말풍선을 길게 누르면 메뉴(복사 · 신고)가 그대로 선다
//  ④ 키보드를 내린 뒤에도 위로 올려 읽으면 지난 글을 저절로 부른다(자동 불러오기와 안 겹침)
// 이름 · 글은 지어낸 것이다(실제 사용자 아님). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다(am instrument 로 돌린다).
package com.yehsung.aingcheck.android.screens.messages

import android.graphics.Bitmap
import android.os.SystemClock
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
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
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
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class ChatKeyboardDismissDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    // ---------------------------------------------------------------- 1:1 대화

    @Test
    fun conversationKeyboardGoesDownOnDragAndEmptyTap() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r -> conversationReply(r) }
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        // 폰 조립(PhoneAppModel)처럼 서식 켠 스토어 — 글 말풍선이 고르기 칸이다(판 7). 손가락 한 번 누름이 고르기 칸에서 키보드를 내리지 않는지 본다.
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, chatMarkdown = true)
        instrumentation.runOnMainSync { store.appDidBecomeActive() }
        pump(scope)
        show { ConversationScreen(store, MINT, onBack = {}, composerState = rememberTextFieldState()) }
        pump(scope)
        compose.waitUntil(15_000) { exists(MessagesTags.bubble("h-3")) }

        // ② 말풍선 누름은 그대로 · 말풍선 옆 빈 곳 누름은 내림(목록이 바닥에 있을 때 — 끌기 전)
        raiseKeyboard(MessagesTags.COMPOSER_FIELD)
        shot("keyboard-conversation-1-up")
        tapRow(MessagesTags.bubble("h-3")) // 받은 말풍선(왼쪽 붙음)의 글자 위
        settle()
        assertTrue("말풍선을 눌렀는데 키보드가 내려갔다", keyboardShown())
        tapRow(MessagesTags.bubble("h-2")) // 내 말풍선 줄(오른쪽 붙음)의 왼쪽 빈 곳
        waitKeyboard(false, "말풍선 옆 빈 곳을 눌렀는데 키보드가 남았다")
        shot("keyboard-conversation-2-after-empty-tap")

        // ① 끌기
        raiseKeyboard(MessagesTags.COMPOSER_FIELD)
        list().performTouchInput { swipeDown(startY = top + height * 0.40f, endY = top + height * 0.55f, durationMillis = 300) }
        waitKeyboard(false, "목록을 아래로 끌었는데 키보드가 남았다")
        shot("keyboard-conversation-3-after-drag")

        // ④ 키보드를 내린 뒤 위로 올려 읽으면 지난 쪽을 저절로 부른다
        fun pages() = h.requests.filter { it.rpcName == "message_page" }
        val first = pages().size
        val loaded = swipeUntil(scope) { pages().size > first }
        assertTrue("키보드를 내린 뒤 위로 올려도 지난 쪽을 부르지 않았다(${pages().size})", loaded)
    }

    private fun conversationReply(r: RecordedRequest): String? = when (r.rpcName) {
        "message_history_with_pokes" -> "[" + listOf(
            head("h-1", 3_000, mine = false, body = "오늘은 어디서 공부해요?"),
            head("h-2", 2_400, mine = true, body = "센터 3층이요"),
            head("h-3", 1_800, mine = false, body = "저도 갈게요!"),
        ).joinToString(",") + "]"
        "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
        "app_user_directory" -> "[" + person(MINT, "민트초코") + "]"
        "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
        "message_threads" -> "[]"
        "message_page" ->
            if (r.bodyText.contains("\"p_before_us\":null")) "[" + (1..50).joinToString(",") { page("p1-%02d".format(it), it) } + "]"
            else "[" + (1..30).joinToString(",") { page("p2-%02d".format(it), 50 + it) } + "]"
        else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
    }

    // ---------------------------------------------------------------- 그룹 대화방

    @Test
    fun groupRoomKeyboardGoesDownOnDragAndEmptyTapButMenusStay() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> if (r.bodyText.contains("p_before")) roomPage(1L..50L, next = null) else roomPage(51L..100L, next = 51)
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
        compose.waitUntil(15_000) { exists(TeamChatTags.bubble(100)) }

        // ② 말풍선 누름은 그대로 · 내 말풍선 옆 빈 곳 누름은 내림(목록이 바닥에 있을 때 — 끌기 전)
        raiseKeyboard(TeamChatTags.COMPOSER_FIELD)
        shot("keyboard-group-1-up")
        compose.onNodeWithText("그룹 글 100", useUnmergedTree = true).performClick()
        settle()
        assertTrue("말풍선을 눌렀는데 키보드가 내려갔다", keyboardShown())
        tapRow(TeamChatTags.bubble(99))
        waitKeyboard(false, "내 말풍선 옆 빈 곳을 눌렀는데 키보드가 남았다")
        shot("keyboard-group-2-after-empty-tap")

        // ③ 길게 누르면 글 고르기 + 시스템 도구 막대([복사] · … · [신고] · [차단] — 판 13 말풍선 교체)가 그대로(키보드가 올라와 있을 때도)
        raiseKeyboard(TeamChatTags.COMPOSER_FIELD)
        compose.onNodeWithText("그룹 글 100", useUnmergedTree = true).performTouchInput { longClick(durationMillis = 1_000) }
        settle()
        assertTrue("길게 눌렀는데 도구 막대가 뜨지 않았다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(TeamChatText.blockAction)))
        settle()
        shot("keyboard-group-3-longpress-menu")
        assertTrue(TextToolbarProbe.has(instrumentation, TextToolbarProbe.COPY))
        assertTrue(TextToolbarProbe.has(instrumentation, TeamChatText.reportAction))
        // 막대 · 고르기는 빈 곳 누름으로 걷는다(뒤로 가기는 막대가 먼저 닫혔으면 화면을 닫는다).
        tapRow(TeamChatTags.bubble(99))
        TextToolbarProbe.waitFor(instrumentation, setOf(TeamChatText.blockAction), shown = false)
        settle()

        // ① 끌기
        if (!keyboardShown()) raiseKeyboard(TeamChatTags.COMPOSER_FIELD)
        list().performTouchInput { swipeDown(startY = top + height * 0.40f, endY = top + height * 0.55f, durationMillis = 300) }
        waitKeyboard(false, "대화방 목록을 아래로 끌었는데 키보드가 남았다")
        shot("keyboard-group-4-after-drag")

        // ④ 위로 올려 읽으면 지난 쪽을 저절로 부른다
        fun older() = h.requests.count { it.rpcName == "team_chat_page" && it.bodyText.contains("p_before") }
        assertEquals("열자마자 지난 쪽을 불렀다", 0, older())
        val loaded = swipeUntil(scope) { older() > 0 }
        assertTrue("키보드를 내린 뒤 위로 올려도 지난 쪽을 부르지 않았다", loaded)
    }

    // ---------------------------------------------------------------- 공용

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) {
        // 앱(MainActivity · 매니페스트 adjustResize)처럼 창을 가장자리까지 · 키보드가 오면 창을 밀지 않고 줄인다 — 키보드 높이를 Compose 가 받아
        // 입력칸을 올린다(imePadding). 시험 액티비티의 기본(밀어 올리기)이면 머리 막대가 화면 밖으로 밀려 앱과 다른 그림이 찍힌다.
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

    private fun keyboardShown(): Boolean {
        var shown = false
        instrumentation.runOnMainSync {
            shown = ViewCompat.getRootWindowInsets(compose.activity.window.decorView)?.isVisible(WindowInsetsCompat.Type.ime()) == true
        }
        return shown
    }

    private fun waitKeyboard(shown: Boolean, message: String) {
        val deadline = SystemClock.uptimeMillis() + 8_000
        while (SystemClock.uptimeMillis() < deadline) {
            if (keyboardShown() == shown) {
                settle()
                return
            }
            Thread.sleep(100)
        }
        throw AssertionError(message)
    }

    private fun raiseKeyboard(field: String) {
        compose.onNodeWithTag(field).performClick()
        waitKeyboard(true, "입력칸을 눌렀는데 키보드가 올라오지 않았다")
    }

    /** 줄의 왼쪽 끝에서 48px 안쪽을 짧게 누른다 — 받은 줄이면 말풍선 위, 내 줄(오른쪽 붙음)이면 빈 곳. */
    private fun tapRow(rowTag: String) {
        val row = compose.onAllNodesWithTag(rowTag, useUnmergedTree = true).fetchSemanticsNodes().first().boundsInWindow
        val listBounds = list().fetchSemanticsNode().boundsInWindow
        list().performTouchInput { click(Offset(row.left - listBounds.left + 48f, row.center.y - listBounds.top)) }
    }

    private fun swipeUntil(scope: TestScope, done: () -> Boolean): Boolean {
        repeat(60) {
            if (done()) return true
            list().performTouchInput { swipeDown() }
            compose.waitForIdle()
            pump(scope)
        }
        return done()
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

        fun page(id: String, n: Int): String {
            val at = NOW - 2 * 86_400L - n * 600L
            val mine = n % 2 == 0
            val from = if (mine) ME else MINT
            val to = if (mine) MINT else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"지난 말 $id","is_megaphone":false,"is_mine":$mine,""" +
                """"created_epoch_ms":${at * 1000},"created_epoch_us":${at * 1_000_000},"read_by_peer":${if (mine) "true" else "null"},"unread_for_me":false}"""
        }

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"소마","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":80,"member_cap":80,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        private val FRIEND = card("a1111111-1111-4111-8111-111111111111", "새벽코더")
        private val MYSELF = card(ME, "나")

        /** 글 id 가 클수록 최근. 3의 배수는 내 글. 서버처럼 최신부터 내려 준다. */
        fun roomPage(ids: LongRange, next: Long?): String {
            val lines = ids.reversed().map { id ->
                val minutes = id * 3
                val at = "2026-09-16T%02d:%02d:00Z".format(12 + minutes / 60, minutes % 60)
                """{"message_id":$id,"from":${if (id % 3 == 0L) MYSELF else FRIEND},"from_deleted":false,"body":"그룹 글 $id","photo":null,"created_at":"$at","hidden":false}"""
            }
            return """{"status":"ok","items":[""" + lines.joinToString(",") + """],"next":${next ?: "null"}}"""
        }
    }
}
