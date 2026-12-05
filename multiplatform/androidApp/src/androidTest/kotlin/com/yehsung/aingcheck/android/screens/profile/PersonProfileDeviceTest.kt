// 〔다음 판 · 프로필 12-05〕 프로필 시트 기기 확인(에뮬레이터 — 창 없이 띄운 것 · 인계 .claude/profile-1205/handoff-android.md §7 기기 확인).
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 group 모드로 잇고 사람을 눌러 본다:
//   ① 그룹원 → 프로필(반 높이 · 맨 아래 단추가 보인다) → [메시지 보내기] → 1:1 → 뒤로 = 메시지 목록.
//   ② 대화방 얼굴 → 프로필 → [메시지 보내기] → 1:1 → 뒤로 = 대화방.
//   ③ 내 줄 → [내 프로필 고치기] → 나 탭 프로필 화면.
//   ④ [신고하고 차단] → 사유 → 보내기 → 그룹원 화면에 '신고를 받았어요' 한 줄 · 서버엔 신고 다음 차단.
//   ⑤ 큰 글자(1.3) → 시트가 처음부터 펼친 높이.   ⑥ 앞서 차단한 사람 → '차단한 사람' 모양.   ⑦ 어두운 화면.
// 찍기는 UiAutomation.takeScreenshot(화면 전체 — 시트 창 포함). PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다.
// 이름 · 글은 지어낸 것이다(실제 사용자 아님).
package com.yehsung.aingcheck.android.screens.profile

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMenuItem
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.GroupReportTags
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.me.ProfileTags
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class PersonProfileDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    // ---------------------------------------------------------------- 장면

    @Test
    fun membersProfileMessageBackLandsOnMessagesList() {
        val a = signIn()
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        val top = compose.onNodeWithTag(PersonProfileTags.SHEET).getBoundsInRoot().top.value
        println("AINGCHECK-PROFILE normal sheet top=${top}dp half=${instrumentation.targetContext.resources.configuration.screenHeightDp / 2f}dp")
        // 반 높이로 떠도 맨 아래 [메시지 보내기]가 화면 안에 보인다(시트 맨 아래 붙임).
        assertVisibleOnScreen(PersonProfileTags.MESSAGE)
        shot("profile-members-light")
        compose.onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
        waitFor(MessagesTags.CONVERSATION_SCREEN)
        settle()
        shot("profile-message-opened-light")
        // 1:1 머리 이름표 → 같은 시트 → 뒤로(시트만 닫힘). 그 사이 '지난 대화 더 받기'가 다시 불리지 않는다(인계 6-6).
        val older = a.server.rpcCalls("message_page").size
        compose.onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
        waitProfile()
        shot("profile-dm-header-light")
        back()
        compose.waitUntil(10_000) { !exists(PersonProfileTags.SHEET) }
        settle()
        assertTrue("시트를 닫았는데 대화 화면을 떠났다", exists(MessagesTags.CONVERSATION_SCREEN))
        assertEquals("시트를 열고 닫는 사이 지난 대화를 다시 받았다", older, a.server.rpcCalls("message_page").size)
        back()
        waitFor(MessagesTags.LIST_SCREEN)
        assertTrue("시트가 남았다", !exists(PersonProfileTags.SHEET))
        assertTrue("프로필을 여는데 서버에 쓰는 호출이 나갔다", a.server.calls.none { it.rpc == "report_target" || it.rpc == "block_user" })
    }

    @Test
    fun chatFaceProfileMessageBackLandsOnRoom() {
        val a = signIn()
        open(AingRoute.TeamChat(TEAM))
        waitFor(TeamChatTags.ROOM_SCREEN)
        compose.waitUntil(20_000) { exists(TeamChatTags.avatar(11)) }
        settle()
        // 얼굴 → 시트 → 뒤로(시트만 닫힘): 그 사이 방이 쪽을 다시 받지 않는다(인계 6-6 '맨 위 닿음').
        val pages = a.server.rpcCalls("team_chat_page").size
        compose.onNodeWithTag(TeamChatTags.avatar(11), useUnmergedTree = true).performClick()
        waitProfile()
        back()
        compose.waitUntil(10_000) { !exists(PersonProfileTags.SHEET) }
        settle()
        assertTrue("시트를 닫았는데 방을 떠났다", exists(TeamChatTags.ROOM_SCREEN))
        assertEquals("시트를 열고 닫는 사이 방이 쪽을 다시 받았다", pages, a.server.rpcCalls("team_chat_page").size)
        compose.onNodeWithTag(TeamChatTags.avatar(11), useUnmergedTree = true).performClick()
        waitProfile()
        shot("profile-chat-light")
        compose.onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
        waitFor(MessagesTags.CONVERSATION_SCREEN)
        back()
        waitFor(TeamChatTags.ROOM_SCREEN)
        assertTrue("대화방으로 돌아오지 않았다", exists(TeamChatTags.ROOM_SCREEN) && !exists(MessagesTags.CONVERSATION_SCREEN))
        shot("profile-chat-back-to-room-light")
    }

    @Test
    fun myRowEditGoesToMyProfileInMeTab() {
        signIn()
        openMembers()
        openProfileOf(StubPeople.ME)
        assertTrue("내 프로필에 신고 · 차단 메뉴가 섰다", !exists(PersonProfileTags.MENU))
        shot("profile-me-light")
        compose.onNodeWithTag(PersonProfileTags.EDIT).performClick()
        waitFor(ProfileTags.NAME_FIELD)
        shot("profile-me-edit-opened-light")
    }

    @Test
    fun reportAndBlockLeavesNoticeOnMembersScreen() {
        val a = signIn()
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        compose.onNodeWithTag(PersonProfileTags.MENU).performClick()
        waitFor(PersonProfileTags.menuItem(PersonProfileMenuItem.ReportAndBlock))
        shot("profile-menu-light")
        compose.onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.ReportAndBlock)).performClick()
        waitFor(GroupReportTags.reason("spam"))
        compose.onNodeWithTag(GroupReportTags.reason("spam")).performClick()
        shot("profile-report-sheet-light")
        compose.onNodeWithTag(GroupReportTags.SUBMIT).performClick()
        waitFor(PersonProfileTags.NOTICE)
        compose.waitUntil(10_000) { !exists(PersonProfileTags.SHEET) }
        settle()
        shot("profile-report-block-notice-light")
        val order = a.server.calls.mapNotNull { it.rpc }.filter { it == "report_target" || it == "block_user" }
        assertEquals("신고가 받아진 뒤에만 차단", listOf("report_target", "block_user"), order)
    }

    @Test
    fun largeTextOpensSheetExpanded() {
        signIn(fontScale = 1.3f)
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        assertVisibleOnScreen(PersonProfileTags.MESSAGE)
        val top = compose.onNodeWithTag(PersonProfileTags.SHEET).getBoundsInRoot().top.value
        shot("profile-members-large-text")
        // 반 높이(부분 펼침)는 위끝이 화면 한가운데다 — 그보다 넉넉히 위면 펼친 높이.
        val half = instrumentation.targetContext.resources.configuration.screenHeightDp / 2f
        println("AINGCHECK-PROFILE large-text sheet top=${top}dp half=${half}dp")
        assertTrue("큰 글자는 처음부터 펼친 높이여야 한다(위끝 ${top}dp · 화면 반 ${half}dp)", top < half * 0.9f)
    }

    @Test
    fun previouslyBlockedPersonShowsBlockedShape() {
        signIn(blocked = setOf(StubPeople.SORA))
        openMembers()
        openProfileOf(StubPeople.SORA)
        waitFor(PersonProfileTags.TAG_BLOCKED)
        assertTrue("차단한 사람에게 [메시지 보내기]가 섰다", !exists(PersonProfileTags.MESSAGE))
        shot("profile-blocked-light")
    }

    @Test
    fun darkMembersProfile() {
        signIn(dark = true)
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        assertVisibleOnScreen(PersonProfileTags.MESSAGE)
        shot("profile-members-dark")
    }

    // ---------------------------------------------------------------- 조립

    private fun routes(blocked: Set<String>): (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            ServerModeFixtures.TEAM_MINE -> 200 to TEAM_MINE
            "team_status_board" -> 200 to BOARD
            "team_person_ranking" -> 200 to RANKING
            "team_chat_page" -> 200 to CHAT_PAGE
            "team_chat_mark_read" -> 200 to """{"status":"ok"}"""
            "team_chat_unread" -> 200 to """{"status":"ok","items":[]}"""
            "report_target" -> 200 to """{"status":"ok","report_id":"r-1"}"""
            "list_blocks" -> 200 to blocked.joinToString(",", "[", "]") { """{"user_id":"$it","display_name":"소라","avatar_url":null}""" }
            else -> null
        }
    }

    private fun signIn(dark: Boolean = false, fontScale: Float? = null, blocked: Set<String> = emptySet()): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes(blocked))
        app = a
        compose.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale ?: base.fontScale)) {
                AingTheme(dark = dark) {
                    CompositionLocalProvider(LocalScreenTicking provides false) {
                        val phase by a.phone.session.phaseFlow.collectAsState()
                        val flow = remember { a.requests.receiveAsFlow() }
                        AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                    }
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        return a
    }

    private fun openMembers() {
        open(AingRoute.Group(TEAM))
        waitFor(GroupManageTags.ROW_MEMBERS)
        compose.onNodeWithTag(GroupManageTags.ROW_MEMBERS).performClick()
        compose.waitUntil(20_000) { exists(GroupManageTags.memberRow(StubPeople.HANGYEOL)) && exists(GroupManageTags.memberRow(StubPeople.ME)) }
        settle()
    }

    private fun openProfileOf(id: String) {
        compose.onNodeWithTag(GroupManageTags.memberRow(id)).performClick()
        waitProfile()
    }

    /** 시트가 서고 판정이 다 들어올 때까지(이름 · 순위 또는 꼬리표). 시트가 올라오는 움직임이 끝나게 잠깐 더 기다린다. */
    private fun waitProfile() {
        waitFor(PersonProfileTags.SHEET)
        compose.waitUntil(20_000) { exists(PersonProfileTags.NAME) && !exists(PersonProfileTags.LOADING) }
        settle()
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun assertVisibleOnScreen(tag: String) {
        val node = compose.onNodeWithTag(tag).fetchSemanticsNode()
        val screen = instrumentation.targetContext.resources.displayMetrics.heightPixels
        val box = node.boundsInWindow
        assertTrue("$tag 가 화면 밖이다(${box.top}..${box.bottom} / $screen)", box.bottom <= screen && box.top >= 0f && box.height > 0f)
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { exists(tag) }

    /** 진짜 시스템 뒤로 키(앞에 있는 창이 받는다 — 시트가 떠 있으면 시트 창). 액티비티 디스패처에 바로 넣으면 시트 창을 건너뛴다. */
    private fun back() {
        compose.waitForIdle()
        instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        const val TEAM = "d0000000-0000-4000-8000-000000007ea1"
        const val ME = StubPeople.ME

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
                """"invite_by_members":false}],"requests_out":[]}"""

        private fun boardRow(id: String, name: String, role: String, character: String, working: Boolean, status: String?, today: Long, week: Long) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character",""" +
                """"status_message":${status?.let { "\"$it\"" } ?: "null"},"role":"$role","center":"seoul","focus_mode":false,"badge":null,""" +
                """"work":{"visible":true,"is_working":$working,"working_since":${if (working) "\"2026-09-17T03:10:00Z\"" else "null"},""" +
                """"today_seconds":$today,"week_seconds":$week,"stale":false}}"""

        val BOARD =
            """{"status":"ok","team":{"team_id":"$TEAM","name":"새벽반","member_count":3,"my_role":"member"},"members":[""" +
                boardRow(ME, "나", "member", "aing", false, null, 3_600, 36_000) + "," +
                boardRow(StubPeople.HANGYEOL, "한결", "owner", "fox", true, "오늘은 회의 많은 날", 11_580, 48_000) + "," +
                boardRow(StubPeople.SORA, "소라", "deputy", "shiba", false, null, 0, 20_000) + "]}"

        private fun person(id: String, name: String, rank: Int, week: Long) =
            """{"person":{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},""" +
                """"week_seconds":$week,"rank":$rank}"""

        val RANKING =
            """{"status":"ok","week_start":"2026-09-14","rows":[""" +
                person(StubPeople.HANGYEOL, "한결", 1, 48_000) + "," + person(ME, "나", 2, 36_000) + "," + person(StubPeople.SORA, "소라", 3, 20_000) + "]}"

        private fun card(id: String, name: String, character: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        val CHAT_PAGE =
            """{"status":"ok","items":[""" +
                """{"message_id":11,"from":${card(StubPeople.HANGYEOL, "한결", "fox")},"from_deleted":false,"body":"오늘 회의 자료 올렸어요","photo":null,"created_at":"2026-09-17T04:50:00Z","hidden":false},""" +
                """{"message_id":12,"from":${card(ME, "나", "aing")},"from_deleted":false,"body":"고마워요!","photo":null,"created_at":"2026-09-17T04:55:00Z","hidden":false}""" +
                """],"next":null}"""
    }
}
