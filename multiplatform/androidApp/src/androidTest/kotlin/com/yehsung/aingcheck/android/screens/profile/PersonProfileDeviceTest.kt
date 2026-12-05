// 〔다음 판 · 프로필 12-05〕 프로필 시트 기기 확인(에뮬레이터 — 창 없이 띄운 것 · 인계 .claude/profile-1205/handoff-android.md §7 기기 확인).
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 group 모드로 잇고 사람을 눌러 본다:
//   ① 그룹원 → 프로필(반 높이 · 맨 아래 단추가 보인다) → [메시지 보내기] → 1:1 → 뒤로 = 메시지 목록.
//   ② 대화방 얼굴 → 프로필 → [메시지 보내기] → 1:1 → 뒤로 = 대화방.
//   ③ 내 줄 → [내 프로필 고치기] → 나 탭 프로필 화면.
//   ④ [신고하고 차단] → 사유 → 보내기 → 그룹원 화면에 '신고를 받았어요' 한 줄 · 서버엔 신고 다음 차단.
//   ⑤ 큰 글자(1.3) → 시트가 처음부터 펼친 높이.   ⑥ 앞서 차단한 사람 → '차단한 사람' 모양.   ⑦ 어두운 화면.
//   〔검토 12-05〕 ⑧ 반 높이에서 신고 · 차단 걸음으로 가도 확인 단추가 화면 안(A-2 — 360×800 에서 돌린다) ⑨ 1:1 머리: 같은 그룹이면 보통 모양 ·
//   아니면 이름만(C-2) ⑩ 지난 대화 더 받기 셈이 살아 있음을 먼저 보이고(+1) 같은 자리에서 시트를 열고 닫아도 그대로(C-3).
// 그림 이름 끝에 화면 크기(dp)를 붙인다 — 같은 시험을 큰 화면(411×914)과 작은 화면(wm size 로 360×800)에서 돌려 둘 다 남긴다.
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
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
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
import com.yehsung.aingcheck.ui.screens.session.kit.KitTags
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
        // 〔검토 C-3〕 셈이 살아 있음을 먼저 보인다: 위로 밀면 지난 대화 한 쪽을 저절로 더 받는다(+1).
        val first = a.server.rpcCalls("message_page").size
        assertTrue("위로 밀어도 지난 대화를 더 받지 않았다(셈이 죽어 있다)", swipeUntil(40) { a.server.rpcCalls("message_page").size > first })
        settle()
        // 그 자리에서 1:1 머리 이름표 → 같은 시트 → 뒤로(시트만 닫힘). 그 사이 '지난 대화 더 받기'가 다시 불리지 않는다(인계 6-6).
        val older = a.server.rpcCalls("message_page").size
        compose.onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
        waitProfile()
        // 〔검토 C-2〕 같은 그룹 사람(디렉터리 team_ids 에 이 그룹)은 1:1 머리에서도 보통 모양 — 세 칸 · 근무 줄 · 역할 칩 · ⋯ 신고.
        waitFor(PersonProfileTags.TILES)
        assertTrue("1:1 머리에서 연 같은 그룹 사람에 근무 줄이 없다", exists(PersonProfileTags.WORK))
        assertTrue("1:1 머리에서 연 같은 그룹 사람에 역할 칩이 없다", compose.onAllNodesWithText("그룹장", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        shot("profile-dm-header-light")
        compose.onNodeWithTag(PersonProfileTags.MENU).performClick()
        waitFor(PersonProfileTags.menuItem(PersonProfileMenuItem.Report))
        back()
        compose.waitUntil(10_000) { !exists(PersonProfileTags.menuItem(PersonProfileMenuItem.Report)) }
        assertTrue("메뉴만 닫으려다 시트가 닫혔다", exists(PersonProfileTags.SHEET))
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
        compose.waitUntil(20_000) { exists(TeamChatTags.avatar(HANGYEOL_LINE)) }
        settle()
        // 얼굴 → 시트 → 뒤로(시트만 닫힘): 그 사이 방이 쪽을 다시 받지 않는다(인계 6-6 '맨 위 닿음').
        val pages = a.server.rpcCalls("team_chat_page").size
        compose.onNodeWithTag(TeamChatTags.avatar(HANGYEOL_LINE), useUnmergedTree = true).performClick()
        waitProfile()
        back()
        compose.waitUntil(10_000) { !exists(PersonProfileTags.SHEET) }
        settle()
        assertTrue("시트를 닫았는데 방을 떠났다", exists(TeamChatTags.ROOM_SCREEN))
        assertEquals("시트를 열고 닫는 사이 방이 쪽을 다시 받았다", pages, a.server.rpcCalls("team_chat_page").size)
        compose.onNodeWithTag(TeamChatTags.avatar(HANGYEOL_LINE), useUnmergedTree = true).performClick()
        waitProfile()
        shot("profile-chat-light")
        compose.onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
        waitFor(MessagesTags.CONVERSATION_SCREEN)
        back()
        waitFor(TeamChatTags.ROOM_SCREEN)
        assertTrue("대화방으로 돌아오지 않았다", exists(TeamChatTags.ROOM_SCREEN) && !exists(MessagesTags.CONVERSATION_SCREEN))
        shot("profile-chat-back-to-room-light")
        // 〔검토 C-3〕 셈이 살아 있음을 먼저 보인다: 위로 밀면 방이 지난 쪽을 저절로 한 번 받는다(+1 — 첫 쪽은 next 가 있다).
        fun olderPages() = a.server.rpcCalls("team_chat_page").count { it.body.contains("p_before") }
        val before = olderPages()
        assertTrue("위로 밀어도 방이 지난 쪽을 받지 않았다(셈이 죽어 있다)", swipeUntil(40) { olderPages() > before })
        settle()
        val afterOlder = olderPages()
        // 그 자리에서 보이는 한결 얼굴로 시트를 열고 닫는다 → 지난 쪽을 더 받지 않는다(지난 쪽에도 next 가 있어 더 받을 수 있는 자리).
        val face = (1L..ROOM_NEWEST).filter { it % 2 == 1L && it != ROOM_NEWEST }.firstOrNull { shown(TeamChatTags.avatar(it)) }
            ?: error("밀어 올린 자리에 한결 얼굴이 안 보인다")
        compose.onNodeWithTag(TeamChatTags.avatar(face), useUnmergedTree = true).performClick()
        waitProfile()
        back()
        compose.waitUntil(10_000) { !exists(PersonProfileTags.SHEET) }
        settle()
        assertEquals("밀어 올린 자리에서 시트를 열고 닫는 사이 방이 지난 쪽을 또 받았다", afterOlder, olderPages())
    }

    /** 〔검토 C-2〕 같은 그룹이 아닌 사람(디렉터리 team_ids 가 비었다)은 1:1 머리에서 이름 · 얼굴 · ⋯[차단]만 — 세 칸 · 근무 줄이 없다. */
    @Test
    fun dmHeaderOutsideShowsNameOnly() {
        signIn(directoryTeams = emptyList())
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        compose.onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
        waitFor(MessagesTags.CONVERSATION_SCREEN)
        settle()
        compose.onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
        waitProfile()
        assertTrue("같은 그룹이 아닌데 세 칸이 섰다", !exists(PersonProfileTags.TILES))
        assertTrue("같은 그룹이 아닌데 근무 줄이 섰다", !exists(PersonProfileTags.WORK))
        shot("profile-dm-header-outside-light")
        compose.onNodeWithTag(PersonProfileTags.MENU).performClick()
        waitFor(PersonProfileTags.menuItem(PersonProfileMenuItem.Block))
        assertTrue("같은 그룹이 아닌데 신고 항목이 섰다", !exists(PersonProfileTags.menuItem(PersonProfileMenuItem.Report)))
    }

    /**
     * 〔검토 A-2〕 반 높이로 뜬 프로필에서 ⋯ → [차단] · [신고하고 차단](+'기타')으로 가도 확인 단추가 화면 안(내비게이션 막대 위)에 있다.
     * 걸음이 반 높이를 물려받으면 360×800 에서 [신고하고 차단]이 화면 밖으로 밀렸다. 큰 화면에서도 같은 단언이 서야 한다.
     */
    @Test
    fun reportStepsKeepConfirmButtonsOnScreen() {
        signIn()
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        shot("profile-members-half")
        compose.onNodeWithTag(PersonProfileTags.MENU).performClick()
        waitFor(PersonProfileTags.menuItem(PersonProfileMenuItem.Block))
        compose.onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Block)).performClick()
        waitFor(MessagesTags.BLOCK_CONFIRM)
        settle()
        shot("profile-block-confirm")
        assertAboveNavigationBar(MessagesTags.BLOCK_CONFIRM)
        compose.onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
        waitFor(PersonProfileTags.NAME)
        settle()
        compose.onNodeWithTag(PersonProfileTags.MENU).performClick()
        waitFor(PersonProfileTags.menuItem(PersonProfileMenuItem.ReportAndBlock))
        compose.onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.ReportAndBlock)).performClick()
        waitFor(GroupReportTags.reason("other"))
        compose.onNodeWithTag(GroupReportTags.reason("other")).performClick()
        settle()
        shot("profile-report-other")
        assertAboveNavigationBar(GroupReportTags.SUBMIT)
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
        // 메뉴가 펼쳐지는 움직임이 끝난 뒤 찍는다(검토 C-6 — 누른 자국만 찍혔다).
        settle()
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

    /**
     * 〔재검토 R-2〕 기기 글자 크기(설정 font_scale — 호스트가 단계별로 바꿔 돌린다)에서 시트를 끝까지 올려 세 칸을 찍는다. 값이 한 칸에 안 들면
     * 세로로 쌓여 '분'까지 보여야 한다(가로 한 줄로 남아 잘리는지는 그림으로 본다 · 판정은 PersonProfileSnapshotTest.tilesStackOnlyWhenAValueDoesNotFit).
     */
    @Test
    fun tilesAtDeviceFontScale() {
        signIn()
        openMembers()
        openProfileOf(StubPeople.HANGYEOL)
        compose.onNodeWithTag(PersonProfileTags.SHEET).performTouchInput { swipeUp(startY = top + 40f, endY = top - height) }
        settle()
        waitFor(PersonProfileTags.TILES)
        assertVisibleOnScreen(PersonProfileTags.TILE_WEEK)
        val today = compose.onNodeWithTag(PersonProfileTags.TILE_TODAY).fetchSemanticsNode().boundsInWindow
        val week = compose.onNodeWithTag(PersonProfileTags.TILE_WEEK).fetchSemanticsNode().boundsInWindow
        val scale = instrumentation.targetContext.resources.configuration.fontScale
        println("AINGCHECK-PROFILE tiles fontScale=$scale stacked=${week.top >= today.bottom} today=${today.width}px ${screenTag()}")
        shot("profile-tiles-font" + "%.2f".format(java.util.Locale.ROOT, scale).replace(".", ""))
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

    private fun routes(blocked: Set<String>, directoryTeams: List<String>): (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            "app_user_directory" -> 200 to directory(directoryTeams)
            "message_page" -> 200 to messagePage(call.body)
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            ServerModeFixtures.TEAM_MINE -> 200 to TEAM_MINE
            "team_status_board" -> 200 to BOARD
            "team_person_ranking" -> 200 to RANKING
            "team_chat_page" -> 200 to roomPage(call.body)
            "team_chat_mark_read" -> 200 to """{"status":"ok"}"""
            "team_chat_unread" -> 200 to """{"status":"ok","items":[]}"""
            "report_target" -> 200 to """{"status":"ok","report_id":"r-1"}"""
            "list_blocks" -> 200 to blocked.joinToString(",", "[", "]") { """{"user_id":"$it","display_name":"소라","avatar_url":null}""" }
            else -> null
        }
    }

    private fun signIn(
        dark: Boolean = false,
        fontScale: Float? = null,
        blocked: Set<String> = emptySet(),
        directoryTeams: List<String> = listOf(TEAM),
    ): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes(blocked, directoryTeams))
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

    /** 확인 단추가 화면 안 · 내비게이션 막대 위에 다 들어 있다(창 높이 − 막대). 시트 창은 화면 전체를 덮어 창 안 자리 = 화면 자리. */
    private fun assertAboveNavigationBar(tag: String) {
        val box = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        var height = 0
        var nav = 0
        instrumentation.runOnMainSync {
            val decor = compose.activity.window.decorView
            height = decor.height
            nav = androidx.core.view.ViewCompat.getRootWindowInsets(decor)
                ?.getInsets(androidx.core.view.WindowInsetsCompat.Type.navigationBars())?.bottom ?: 0
        }
        println("AINGCHECK-PROFILE $tag bottom=${box.bottom} limit=${height - nav} (window $height · nav $nav · ${screenTag()})")
        assertTrue("$tag 가 화면 밖이다(아래끝 ${box.bottom}px > ${height - nav}px · ${screenTag()})", box.height > 0f && box.top >= 0f && box.bottom <= height - nav)
    }

    /** 가장 큰 스크롤 목록을 손가락으로 위(지난 쪽)로 쓴다 — [done] 이 될 때까지 최대 [max] 번. */
    private fun swipeUntil(max: Int, done: () -> Boolean): Boolean {
        repeat(max) {
            if (done()) return true
            val lists = compose.onAllNodes(hasScrollToIndexAction()).fetchSemanticsNodes()
            val index = lists.indices.maxByOrNull { lists[it].boundsInWindow.height } ?: return false
            compose.onAllNodes(hasScrollToIndexAction())[index].performTouchInput { swipeDown(startY = top + height * 0.3f, endY = top + height * 0.8f) }
            compose.waitForIdle()
            Thread.sleep(300)
            compose.waitForIdle()
        }
        return done()
    }

    /** 화면 안에 그려졌나(지연 목록이 화면 밖 줄을 남겨 두어도 '있다'로 세지 않게). */
    private fun shown(tag: String): Boolean {
        val node = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull() ?: return false
        val r = node.boundsInWindow
        var height = 0
        instrumentation.runOnMainSync { height = compose.activity.window.decorView.height }
        return r.height > 0f && r.top >= 200f && r.bottom <= height - 300f
    }

    private fun screenTag(): String {
        val c = instrumentation.targetContext.resources.configuration
        return "${c.screenWidthDp}x${c.screenHeightDp}"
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
        val file = File(dir, "$name-${screenTag()}.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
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

        /** 방 맨 끝(가장 최근) 글 id · 그 바로 위 한결 글(얼굴을 누르는 줄). */
        const val ROOM_NEWEST = 90L
        const val HANGYEOL_LINE = 89L

        /** 방 글 한 줄: id 가 클수록 최근(9-17 00:00 UTC 부터 1분씩). 맨 끝은 나 · 그 위는 한결 '오늘 회의 자료' · 나머지는 한결(홀수) · 소라(짝수). */
        private fun roomLine(id: Long): String {
            val from = when {
                id == ROOM_NEWEST -> card(ME, "나", "aing")
                id % 2 == 1L -> card(StubPeople.HANGYEOL, "한결", "fox")
                else -> card(StubPeople.SORA, "소라", "shiba")
            }
            val body = when (id) {
                ROOM_NEWEST -> "고마워요!"
                HANGYEOL_LINE -> "오늘 회의 자료 올렸어요"
                else -> "지난 글 $id"
            }
            val at = "2026-09-17T%02d:%02d:00Z".format(id / 60, id % 60)
            return """{"message_id":$id,"from":$from,"from_deleted":false,"body":"$body","photo":null,"created_at":"$at","hidden":false}"""
        }

        /**
         * 〔검토 C-3〕 넘치는 방: 첫 쪽 41..90(next 41) → 지난 쪽 11..40(next 11 — 아직 더 있다) → 1..10(끝). 서버처럼 최신부터 내려 준다.
         * 첫 쪽만 주고 next 를 null 로 두면 '더 받기'가 꺼져 시트를 열고 닫는 사이 다시 받는지 재지 못한다.
         */
        fun roomPage(body: String): String {
            val (ids, next) = when {
                body.contains("\"p_before\":41") -> 11L..40L to "11"
                body.contains("\"p_before\":11") -> 1L..10L to "null"
                else -> 41L..ROOM_NEWEST to "41"
            }
            return """{"status":"ok","items":[""" + ids.reversed().joinToString(",") { roomLine(it) } + """],"next":$next}"""
        }

        /** 데모 시계(2026-09-17 14:05 KST) — 1:1 지난 쪽 줄의 시각 기준. */
        private const val NOW = 1_789_621_500L

        /** 1:1 지난 쪽 한 줄 — n 이 클수록 옛 말(이틀 전부터 10분씩 뒤로). 홀수는 한결, 짝수는 나. */
        private fun pageLine(id: String, n: Int): String {
            val at = NOW - 2 * 86_400L - n * 600L
            val mine = n % 2 == 0
            val from = if (mine) ME else StubPeople.HANGYEOL
            val to = if (mine) StubPeople.HANGYEOL else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"지난 말 $id","is_megaphone":false,"is_mine":$mine,""" +
                """"created_epoch_ms":${at * 1000},"created_epoch_us":${at * 1_000_000},"read_by_peer":${if (mine) "true" else "null"},"unread_for_me":false}"""
        }

        /** 〔검토 C-3〕 50줄 쪽과 커서: 첫 쪽 50 → 둘째 쪽 50(꽉 차 아직 더 있다) → 셋째 쪽 30(끝). */
        fun messagePage(body: String): String = when {
            body.contains("\"p_before_us\":null") -> "[" + (1..50).joinToString(",") { pageLine("p1-%02d".format(it), it) } + "]"
            body.contains("p1-50") -> "[" + (1..50).joinToString(",") { pageLine("p2-%02d".format(it), 50 + it) } + "]"
            else -> "[" + (1..30).joinToString(",") { pageLine("p3-%02d".format(it), 100 + it) } + "]"
        }

        /** 〔검토 C-2〕 사람 목록(app_user_directory): 한결 · 소라에 이 그룹 team_ids(같은 그룹 아님 장면은 빈 목록). */
        fun directory(teams: List<String>): String {
            val ids = teams.joinToString(",") { "\"$it\"" }
            return """[{"user_id":"${StubPeople.HANGYEOL}","display_name":"한결","avatar_url":null,"is_working":true,"message_capable":true,"center":"seoul",""" +
                """"status_message":"오늘은 회의 많은 날","focus_mode":false,"team_ids":[$ids]},""" +
                """{"user_id":"${StubPeople.SORA}","display_name":"소라","avatar_url":null,"is_working":false,"message_capable":true,"center":"busan",""" +
                """"status_message":null,"focus_mode":false,"team_ids":[$ids]}]"""
        }
    }
}
