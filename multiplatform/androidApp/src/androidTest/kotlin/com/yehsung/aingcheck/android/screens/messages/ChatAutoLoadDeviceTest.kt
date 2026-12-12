// 〔다음 판 12-05 · 대표 "애초에 지난 대화 더보기 버튼을 없애고 자동으로 최근 일정 대화 수 까지만 처음 불러오고 위로 올려볼려하면 그때 또
// 과거 대화수 몇개까지만 추가로딩 하고 이런식으로 방식좀 바꾸자"〕 증거(에뮬레이터 — 창 없이 · 봉인해 띄운 것):
// 1:1 대화 · 그룹 대화방을 스텁 서버(ScreenHarness — 운영 호출 없음)로 채우고 **진짜 손가락 쓸기**로 위로 올린다. 재는 것:
//  ① 처음엔 최근 한 쪽만(1:1 = message_page 한 번 · 그룹 = team_chat_page 첫 쪽 한 번) ② 위 끝 근처에서 그 위 한 쪽을 저절로 한 번
//  ③ 붙는 순간 보던 말풍선의 자리가 그대로(튀지 않는다) ④ 맨 끝에 닿은 뒤 더 쓸어도 더 부르지 않는다 ⑤ 단추 글자가 없다.
// 이름 · 글은 지어낸 것이다(실제 사용자 아님). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다(am instrument 로 돌린다).
package com.yehsung.aingcheck.android.screens.messages

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.conversationMessages
import com.yehsung.aingcheck.core.stores.messages.olderRowState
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
import kotlin.math.abs

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class ChatAutoLoadDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    /** 둘째 쪽을 못 부르고 멈췄을 때 남길 상태 한 줄. */
    private var diagnose: () -> String = { "" }

    /** 지금 지난 쪽을 받는 중인가(찍기 · 진단용). */
    private var isLoadingNow: () -> Boolean = { false }

    // ---------------------------------------------------------------- 1:1 대화

    @Test
    fun conversationLoadsOlderPagesWhileScrollingUp() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = { r -> conversationReply(r) }
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        instrumentation.runOnMainSync {
            store.appDidBecomeActive()
            store.listDidAppear()
        }
        pump(scope)
        instrumentation.runOnMainSync { store.listDidDisappear() }
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        ConversationScreen(store, MINT, onBack = {}, composerState = rememberTextFieldState())
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { exists(MessagesTags.bubble("h-3")) }
        fun pages() = h.requests.filter { it.rpcName == "message_page" }
        assertEquals("열 때 최근 한 쪽만 받아야 한다", 1, pages().size)
        assertTrue("첫 쪽에 커서가 실렸다", pages().single().bodyText.contains("\"p_before_us\":null"))
        assertTrue("첫 쪽 크기가 50이 아니다", pages().single().bodyText.contains("\"p_limit\":${MessageNoticeText.olderPageLimit}"))
        assertTrue("[이전 대화 더 보기] 단추가 남았다", compose.onAllNodesWithText(MessageNoticeText.olderButtonTitle).fetchSemanticsNodes().isEmpty())
        shot("autoload-conversation-1-open")

        val anchors = (1..50).map { "p1-%02d".format(it) } + listOf("h-1", "h-2", "h-3")
        diagnose = {
            val shown = anchors.filter { displayed(MessagesTags.bubble(it)) != null }
            "row=${store.olderRowState(MINT)} more=${store.olderHasMore} loading=${store.olderLoading} failed=${store.olderFailed} " +
                "available=${store.olderAvailable} items=${store.conversationMessages(MINT).size} shown=${shown.firstOrNull()}..${shown.lastOrNull()} " +
                "olderRowNode=${exists(MessagesTags.OLDER_ROW)}"
        }
        isLoadingNow = { store.olderLoading }
        val jump = scrollUntilSecondPage(scope, anchors.map(MessagesTags::bubble), { pages().size }, "conversation")
        assertEquals("두 번째 쪽을 한 번만 불러야 한다", 2, pages().size)
        assertTrue("두 번째 쪽 커서가 없다", pages()[1].bodyText.contains("\"p_before_id\":\"p1-50\""))
        assertTrue("두 번째 쪽을 붙이며 보던 말풍선이 ${jump}px 움직였다", jump <= 2f)
        shot("autoload-conversation-2-second-page")

        // 끝까지 올린다 — 끝 줄이 보이고, 더 쓸어도 더 부르지 않는다.
        val reached = swipeUntil(scope, 60) { textShown(MessageNoticeText.olderEnd) }
        assertTrue("맨 위 끝 줄('${MessageNoticeText.olderEnd}')에 닿지 못했다", reached)
        assertTrue("가장 옛 말이 안 보인다", displayed(MessagesTags.bubble("p2-30")) != null)
        repeat(4) { swipe(scope) }
        assertEquals("끝에 닿은 뒤 또 불렀다", 2, pages().size)
        shot("autoload-conversation-3-end")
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
    fun groupRoomLoadsOlderPagesWhileScrollingUp() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" ->
                    if (r.bodyText.contains("p_before")) roomPage(1L..50L, next = null) else roomPage(51L..100L, next = 51)
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        TeamChatRoomScreen(store, TEAM, onBack = {})
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.bubble(100)) }
        // 첫 쪽(p_before 없음)은 방 열기 · 화면 다시 그리기로 겹쳐 다시 읽힐 수 있다(예전부터 — 같은 쪽을 다시 읽어 잇는다). 재는 것은 **지난 쪽**(p_before)이다.
        fun pages() = h.requests.filter { it.rpcName == "team_chat_page" && it.bodyText.contains("p_before") }
        fun trail(): String {
            val shown = (1L..100L).filter { displayed(TeamChatTags.bubble(it)) != null }
            val composed = (1L..100L).filter { exists(TeamChatTags.bubble(it)) }
            val axis = compose.onAllNodes(hasScrollToIndexAction())[0].fetchSemanticsNode().config
                .getOrNull(androidx.compose.ui.semantics.SemanticsProperties.VerticalScrollAxisRange)
            return h.requests.filter { it.rpcName == "team_chat_page" }.joinToString(" | ") { it.bodyText } +
                " · ids=${store.messages.firstOrNull()?.messageId}..${store.messages.lastOrNull()?.messageId}(${store.messages.size}) next=${store.nextBefore}" +
                " · shown=${shown.firstOrNull()}..${shown.lastOrNull()} composed=${composed.firstOrNull()}..${composed.lastOrNull()}(${composed.size})" +
                " · axis=${axis?.value?.invoke()}/${axis?.maxValue?.invoke()} rev=${axis?.reverseScrolling} rows=${store.rows(TEAM).size}"
        }
        assertEquals("열자마자 지난 쪽을 불렀다 — ${trail()}", 0, pages().size)
        assertTrue("첫 쪽 크기를 앱이 정했다(서버 기본 50)", h.requests.filter { it.rpcName == "team_chat_page" }.none { it.bodyText.contains("p_limit") })
        assertTrue("[이전 글 더 보기] 단추가 남았다", compose.onAllNodesWithText("이전 글 더 보기").fetchSemanticsNodes().isEmpty())
        shot("autoload-group-1-open")

        isLoadingNow = { store.isLoadingOlder }
        val jump = scrollUntilSecondPage(scope, (51L..100L).map(TeamChatTags::bubble), { pages().size }, "group")
        assertEquals("지난 쪽을 한 번만 불러야 한다 — ${trail()}", 1, pages().size)
        assertTrue("지난 쪽 커서가 첫 쪽의 가장 옛 글이 아니다", pages()[0].bodyText.contains("\"p_before\":51"))
        assertTrue("두 번째 쪽을 붙이며 보던 말풍선이 ${jump}px 움직였다", jump <= 2f)
        shot("autoload-group-2-second-page")

        // 〔아이폰 1.0.23 과 맞춤〕 30일 끝이면 1:1 과 같은 '더 이전 대화가 없어요' 줄 — 그 위에 방 안내.
        val reached = swipeUntil(scope, 60) { textShown(TeamChatText.noReadReceiptsNote) }
        assertTrue("방 맨 위 안내에 닿지 못했다", reached)
        assertTrue("방 끝 줄('${MessageNoticeText.olderEnd}')이 안 보인다 — ${trail()}", textShown(MessageNoticeText.olderEnd))
        assertTrue("방 맨 위 줄에 1:1 과 다른 글이 남았다", compose.onAllNodesWithText("이전 글을", substring = true).fetchSemanticsNodes().isEmpty())
        assertTrue("가장 옛 글이 안 보인다 — ${trail()}", displayed(TeamChatTags.bubble(1)) != null)
        repeat(4) { swipe(scope) }
        assertEquals("끝에 닿은 뒤 또 불렀다 — ${trail()}", 1, pages().size)
        shot("autoload-group-3-end")
    }

    // ---------------------------------------------------------------- 공용

    /**
     * 손가락으로 조금씩 위로 쓸며, 매번 스토어를 돌리기 **전** 보이는 말풍선 하나의 자리를 적는다. 그 돌림에서 둘째 쪽이 붙었으면
     * 같은 말풍선의 자리를 다시 재 움직인 거리(px)를 돌려준다.
     */
    private fun scrollUntilSecondPage(scope: TestScope, candidates: List<String>, pageCount: () -> Int, label: String = "x"): Float {
        repeat(60) {
            compose.onAllNodes(hasScrollToIndexAction())[0].performTouchInput { swipeDown(startY = top + height * 0.35f, endY = top + height * 0.65f) }
            compose.waitForIdle()
            val before = pageCount()
            // 쓸기 뒤 미끄러짐이 다 멈춘 뒤에 잰다(두 번 잰 자리가 같을 때까지) — 아직 움직이는 중에 재면 미끄러짐을 '튐'으로 센다.
            var anchor = candidates.firstOrNull { displayed(it) != null }
            var at = anchor?.let(::displayed)
            for (settle in 0 until 20) {
                Thread.sleep(120)
                compose.waitForIdle()
                val again = anchor?.let(::displayed)
                if (again == at) break
                anchor = candidates.firstOrNull { displayed(it) != null }
                at = anchor?.let(::displayed)
            }
            val loadingNow = isLoadingNow()
            if (loadingNow) shot("autoload-$label-before-append")
            pump(scope)
            if (pageCount() > before) {
                checkNotNull(anchor) { "둘째 쪽이 붙을 때 보이는 말풍선이 없었다" }
                if (!loadingNow) shot("autoload-$label-before-append-missed")
                shot("autoload-$label-after-append")
                val after = checkNotNull(displayed(anchor)) { "둘째 쪽이 붙은 뒤 보던 말풍선($anchor)이 화면에서 사라졌다" }
                println("AINGCHECK-JUMP $label anchor=$anchor before=${at!!.top} after=${after.top} loadingSeen=$loadingNow")
                return abs(after.top - at.top)
            }
        }
        shot("autoload-debug-stuck")
        error("위로 60번 쓸어도 둘째 쪽을 부르지 않았다 — ${diagnose()}")
    }

    private fun swipe(scope: TestScope) {
        compose.onAllNodes(hasScrollToIndexAction())[0].performTouchInput { swipeDown() }
        compose.waitForIdle()
        pump(scope)
    }

    private fun swipeUntil(scope: TestScope, max: Int, done: () -> Boolean): Boolean {
        repeat(max) {
            if (done()) return true
            swipe(scope)
        }
        return done()
    }

    /**
     * 글자가 **목록 안에 보이는가**. 지연 목록은 화면 밖으로 나간 줄을 한동안 그린 채 둬서(나무에는 있다) '있다'로는 맨 위에 닿았는지 모른다
     * (12-05: 둘째 쪽이 붙어 방 안내가 50줄 위로 밀려났는데도 나무에 남아 '맨 위에 닿았다'로 셌다).
     */
    private fun textShown(text: String): Boolean {
        val list = compose.onAllNodes(hasScrollToIndexAction())[0].fetchSemanticsNode().boundsInWindow
        return compose.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().any {
            val r = it.boundsInWindow
            r.height > 0f && r.top >= list.top && r.bottom <= list.bottom
        }
    }

    /** 화면에 그려진 말풍선의 창 안 자리(없거나 화면 밖이면 null). */
    private fun displayed(tag: String): Rect? {
        val node = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull() ?: return null
        val r = node.boundsInWindow
        val list = compose.onAllNodes(hasScrollToIndexAction())[0].fetchSemanticsNode().boundsInWindow
        return if (r.height > 0f && r.top >= list.top && r.bottom <= list.bottom) r else null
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

        /** 24시간 머리 한 줄(secondsAgo 초 전). */
        fun head(id: String, secondsAgo: Long, mine: Boolean, body: String): String {
            val from = if (mine) ME else MINT
            val to = if (mine) MINT else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"$body","created_at":null,"is_mine":$mine,""" +
                """"peer_user_id":"$MINT","peer_display_name":"민트초코","peer_avatar_url":null,"created_epoch":${NOW - secondsAgo},""" +
                """"read_by_peer":${if (mine) "true" else "null"},"unread":${if (mine) "null" else "false"},"kind":"message"}"""
        }

        /** 지난 쪽 한 줄 — n 이 클수록 옛 말(이틀 전부터 10분씩 뒤로). 홀수는 상대, 짝수는 나. */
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

        /** 글 id 가 클수록 최근 — 9-16 12:00 UTC 부터 3분씩. 서버처럼 최신부터 내려 준다. */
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
