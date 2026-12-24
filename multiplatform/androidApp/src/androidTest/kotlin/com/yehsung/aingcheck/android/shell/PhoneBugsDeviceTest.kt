// 〔판 20〕 직접 써 보다 찾은 고장(.claude/full-review-1222/handoff/phone-bugs-1223.md 안드로이드 몫) — 진짜 자판을 띄워 놓고 잰다.
//  ① 이메일 로그인의 [로그인] · 별명 화면의 [시작하기]가 자판 위에 있다 ② '지금'의 할 일 칸과 바로 아래 한 줄이 자판 위에 있다(누른 뒤 · 한 줄 적은 뒤)
//  ③ 설정 화면에 제목과 뒤로가 있다. -e dark true|false 로 두 모드. 그림은 앱 외부 파일 폴더 evidence/.
package com.yehsung.aingcheck.android.shell

import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheetTags
import com.yehsung.aingcheck.ui.screens.groups.GroupTags
import com.yehsung.aingcheck.ui.screens.me.ProfileTags
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsTags
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionTags
import java.util.concurrent.atomic.AtomicBoolean
import android.graphics.Bitmap
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.missions.MissionTags
import com.yehsung.aingcheck.ui.screens.session.ProfileCompletionContent
import com.yehsung.aingcheck.ui.screens.session.ProfileCompletionTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class PhoneBugsDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val dark get() = InstrumentationRegistry.getArguments().getString("dark") == "true"
    private val mode get() = if (dark) "dark" else "light"
    private var app: AssembledStubApp? = null

    /** 앱(MainActivity)과 같은 창: 막대 뒤까지 그리고 자판 높이는 인셋으로 받는다. */
    @Before
    fun sameWindowAsTheApp() = instrumentation.runOnMainSync {
        compose.activity.enableEdgeToEdge()
        @Suppress("DEPRECATION")
        compose.activity.window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
    }

    @After
    fun tearDown() = instrumentation.runOnMainSync { app?.close() }

    @Test
    fun signInButtonStaysAboveTheKeyboard() {
        assemble()
        waitFor(SessionTags.LOGIN_SCREEN)
        for (field in listOf(SessionTags.EMAIL, SessionTags.PASSWORD)) {
            compose.onNodeWithTag(field).performScrollTo().performClick()
            keyboard()
            shot("bugs-login-${field.substringAfterLast('-')}-$mode")
            aboveKeyboard(field, "입력 칸")
            aboveKeyboard(SessionTags.SIGN_IN, "[로그인]")
        }
    }

    @Test
    fun startButtonStaysAboveTheKeyboard() {
        compose.setContent { AingTheme(dark = dark) { Nickname() } }
        compose.onNodeWithTag(ProfileCompletionTags.NAME).performClick()
        keyboard()
        compose.onNodeWithTag(ProfileCompletionTags.NAME).performTextInput("새벽")
        settle()
        shot("bugs-nickname-$mode")
        aboveKeyboard(ProfileCompletionTags.NAME, "별명 칸")
        aboveKeyboard(ProfileCompletionTags.START, "[시작하기]")
    }

    @Test
    fun todoFieldAndTheRowBelowStayAboveTheKeyboard() {
        signIn()
        compose.onNodeWithTag(NowTags.TODO_FIELD).performScrollTo()
        // 겨우 보이는 자리는 아래 탭 막대에 덮여 있다 — 사람처럼 조금 더 올리고 누른다.
        compose.onNodeWithTag(NowTags.SCREEN).performTouchInput { swipeUp(startY = height * 0.6f, endY = height * 0.45f, durationMillis = 500) }
        settle()
        shot("bugs-todo-before-$mode")
        compose.onNodeWithTag(NowTags.TODO_FIELD).performClick()
        keyboard()
        shot("bugs-todo-open-$mode")
        aboveKeyboard(NowTags.TODO_FIELD, "할 일 칸", below = ROW)
        for (line in listOf("회의 자료 정리", "답장 보내기")) {
            compose.onNodeWithTag(NowTags.TODO_FIELD).performTextInput(line)
            compose.onNodeWithTag(NowTags.TODO_FIELD).performImeAction()
            settle()
        }
        shot("bugs-todo-added-$mode")
        aboveKeyboard(NowTags.TODO_FIELD, "할 일 칸", below = ROW)
    }

    @Test
    fun settingsHasATitleAndABackButton() {
        val a = signIn()
        a.requests.trySend(RouteRequest(AingRoute.Settings, accept = false))
        compose.waitUntil(20_000) { shows(MeText.settingsTitle) }
        settle()
        shot("bugs-settings-$mode")
        compose.onNode(hasContentDescription("뒤로")).performClick()
        settle()
        assertTrue("뒤로를 눌러도 설정이 남아 있다", !shows(MeText.privacyPolicy))
    }

    /** 〔판 20 · 막힘〕 아래 세 단추(뒤로 · 홈 · 최근)를 쓰는 폰 — 돌리기 전에 기기를 세 단추로 바꾼다(cmd overlay enable …navbar.threebutton). */
    @Test
    fun loginFooterClearsTheThreeButtonBar() {
        assemble()
        waitFor(SessionTags.LOGIN_SCREEN)
        settle()
        shot("bugs-login-three-button-$mode")
        val bar = bottomInset(WindowInsetsCompat.Type.navigationBars())
        assertTrue("세 단추 막대가 아니다($bar) — 이 시험은 아무것도 재지 않는다", bar >= 40 * compose.density.density)
        val box = compose.onNodeWithTag(SessionTags.FORGOT, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val edge = compose.activity.window.decorView.height - bar
        assertTrue("[비밀번호를 잊었어요]가 아래 단추에 깔린다: 아래 끝 ${box.bottom} · 막대 위 끝 $edge", box.height > 0 && box.bottom <= edge)
    }

    /** 〔판 20〕 계정 삭제의 비밀번호 칸이 자판 뒤로 숨어 무엇을 치는지 안 보였다. */
    @Test
    fun deletionPasswordStaysAboveTheKeyboard() {
        openDeletion()
        compose.onNodeWithTag(AccountDeletionTags.PASSWORD).performScrollTo().performClick()
        keyboard()
        shot("bugs-deletion-password-$mode")
        aboveKeyboard(AccountDeletionTags.PASSWORD, "비밀번호 칸")
        compose.onNodeWithTag(AccountDeletionTags.CONFIRM).performScrollTo()
        settle()
        aboveKeyboard(AccountDeletionTags.CONFIRM, "[영구 삭제]")
    }

    /** 〔판 20〕 프로필의 상태 메시지 칸도 같다. */
    @Test
    fun statusFieldStaysAboveTheKeyboard() {
        signIn()
        app!!.requests.trySend(RouteRequest(AingRoute.Me, accept = false))
        compose.waitUntil(20_000) { shows("프로필") }
        settle()
        compose.onAllNodesWithText("프로필", substring = true, useUnmergedTree = true)[0].performScrollTo().performClick()
        waitFor(ProfileTags.STATUS_FIELD)
        settle()
        compose.onNodeWithTag(ProfileTags.STATUS_FIELD).performScrollTo().performClick()
        keyboard()
        shot("bugs-status-$mode")
        aboveKeyboard(ProfileTags.STATUS_FIELD, "상태 메시지 칸")
    }

    /** 〔판 20〕 새 그룹 만들기: 이름을 치는 동안 [만들기]까지 굴려 갈 수 있다(예전에는 자판 뒤에서 멈췄다). */
    @Test
    fun createGroupButtonCanBeReachedAboveTheKeyboard() {
        signIn()
        app!!.requests.trySend(RouteRequest(AingRoute.Groups, accept = false))
        waitFor(GroupTags.CREATE)
        settle()
        compose.onNodeWithTag(GroupTags.CREATE).performScrollTo().performClick()
        waitFor(GroupTags.NAME)
        settle()
        compose.onNodeWithTag(GroupTags.NAME).performScrollTo().performClick()
        keyboard()
        aboveKeyboard(GroupTags.NAME, "그룹 이름 칸")
        compose.onNodeWithTag(GroupTags.SUBMIT).performScrollTo()
        settle()
        shot("bugs-group-create-$mode")
        aboveKeyboard(GroupTags.SUBMIT, "[만들기]")
    }

    /** 〔판 20 · 막힘〕 지우는 도중 다른 탭으로 갔다 오면 삭제 화면의 ✕ · 뒤로 · 칸이 모두 잠겨 앱을 껐다 켜야 했다. */
    @Test
    fun leavingWhileDeletingDoesNotTrapTheScreen() {
        val deleting = AtomicBoolean(false)
        openDeletion { call ->
            if (call.rpc != "delete_my_account") return@openDeletion null
            deleting.set(true)
            Thread.sleep(4_000)
            503 to "{}"
        }
        compose.onNodeWithTag(AccountDeletionTags.PASSWORD).performScrollTo().performTextInput("pw-123456")
        compose.onNodeWithTag(AccountDeletionTags.CONFIRM).performScrollTo().performClick()
        compose.waitUntil(10_000) { deleting.get() }
        compose.onNodeWithTag(ShellTabTags.tab(AingTab.NOW)).performClick()
        Thread.sleep(6_000)
        settle()
        compose.onNodeWithTag(ShellTabTags.tab(AingTab.ME)).performClick()
        settle()
        shot("bugs-deletion-return-$mode")
        if (compose.onAllNodesWithTag(AccountDeletionTags.CLOSE).fetchSemanticsNodes().isEmpty()) return // 나 탭 첫 화면으로 돌아왔다 — 갇히지 않았다.
        compose.onNodeWithTag(AccountDeletionTags.CLOSE).performClick()
        settle()
        assertTrue("돌아온 삭제 화면이 닫히지 않는다", compose.onAllNodesWithTag(AccountDeletionTags.CLOSE).fetchSemanticsNodes().isEmpty())
    }

    /** 〔판 20 · 막힘〕 느린 망에서 [근무 시작] · [근무 종료]를 누르고 바로 다른 탭으로 가면 요청이 끊기고 화면만 바뀐 채 남았다. */
    @Test
    fun workPressSurvivesLeavingTheTab() {
        val open = AtomicBoolean(false)
        signIn { call ->
            when (call.rpc) {
                "my_work_state" -> 200 to myWorkState(open.get())
                "work_phone_start" -> { Thread.sleep(3_000); open.set(true); 200 to workAnswer(ended = false) }
                "work_phone_stop" -> { Thread.sleep(3_000); open.set(false); 200 to workAnswer(ended = true) }
                else -> group(call)
            }
        }
        waitFor(NowTags.WORK_START)
        compose.onNodeWithTag(NowTags.WORK_START).performScrollTo().performClick()
        leaveAndComeBack()
        assertTrue("서버가 시작을 받지 못했다 — 떠나면서 끊겼다", open.get())
        waitFor(NowTags.WORK_STOP)
        shot("bugs-work-start-$mode")
        compose.onNodeWithTag(NowTags.WORK_STOP).performScrollTo().performClick()
        waitFor(ConfirmSheetTags.CONFIRM)
        settle()
        compose.onNodeWithTag(ConfirmSheetTags.CONFIRM).performClick()
        leaveAndComeBack()
        assertTrue("서버가 종료를 받지 못했다 — 떠나면서 끊겼다", !open.get())
        waitFor(NowTags.WORK_START)
        shot("bugs-work-stop-$mode")
    }

    /** 누르자마자(1초 안) 메시지 탭으로 갔다가 답이 온 뒤 지금 탭으로 돌아온다. */
    private fun leaveAndComeBack() {
        Thread.sleep(300)
        compose.onNodeWithTag(ShellTabTags.tab(AingTab.MESSAGES)).performClick()
        compose.waitForIdle()
        Thread.sleep(4_500)
        compose.onNodeWithTag(ShellTabTags.tab(AingTab.NOW)).performClick()
        settle()
    }

    private fun myWorkState(open: Boolean) =
        """{"status":"ok","server_now":"${java.time.Instant.now()}","week_start":"2026-12-21","open_session":${if (open) """{"id":"dev-work","started_at":"${java.time.Instant.now().minusSeconds(5)}","source":"phone"}""" else "null"},"today_seconds":0,"week_seconds":0,"presence":"${if (open) "working" else "off_work"}","stale":false}"""

    private fun workAnswer(ended: Boolean) =
        """{"status":"ok","session":{"id":"dev-work","started_at":"${java.time.Instant.now().minusSeconds(5)}","origin":"phone"${if (ended) ""","ended_at":"${java.time.Instant.now()}"""" else ""}},"check_after_seconds":9000}"""

    /** 〔대표 12-23〕 이미 받은 줄의 '+5' 가 미션 화면에 들어갈 때마다 다시 떠올랐다 — 받은 순간 한 번만. 나갔다 들어오기 · 목록 새로 받기. */
    @Test
    fun claimedRubyFloatsOnlyOnce() {
        signIn(missionRoutes())
        openMissions()
        val row = MissionTags.row("daily_gomoku")
        compose.onNodeWithTag(row, useUnmergedTree = true).performScrollTo()
        settle()
        compose.mainClock.autoAdvance = false
        compose.onNode(hasClickAction() and hasAnyAncestor(hasTestTag(row)), useUnmergedTree = true).performClick()
        var seen = 0
        for (i in 0 until 200) {
            compose.mainClock.advanceTimeByFrame()
            Thread.sleep(5)
            if (burst()) seen += 1 else if (seen > 0) break
            if (seen == 20) shot("bugs-mission-claim-$mode")
        }
        assertTrue("받은 순간 '+5' 가 떠오르지 않았다", seen in 30..70)
        compose.mainClock.autoAdvance = true
        settle()
        compose.onNode(hasContentDescription("뒤로")).performClick()
        settle()
        compose.mainClock.autoAdvance = false
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performClick()
        noBurstFor(90, "나갔다 들어오니")
        compose.mainClock.autoAdvance = true
        settle()
        shot("bugs-mission-again-$mode")
        val before = statusCalls
        compose.onNodeWithTag(MissionTags.DAILY).performTouchInput { swipeDown(startY = 10f, endY = 900f, durationMillis = 500) }
        noBurstFor(60, "목록을 새로 받으니")
        compose.waitUntil(10_000) { statusCalls > before }
        noBurstFor(60, "목록을 새로 받은 뒤")
    }

    // ---------------------------------------------------------------- 도우미

    private fun burst() = compose.onAllNodesWithTag("missions.burst", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun noBurstFor(frames: Int, whenever: String) = repeat(frames) {
        if (compose.mainClock.autoAdvance) Thread.sleep(16) else compose.mainClock.advanceTimeByFrame()
        assertTrue("$whenever 이미 받은 '+5' 가 다시 떠올랐다", !burst())
    }

    @Volatile private var statusCalls = 0

    private fun missionRoutes(): (StubCall) -> Pair<Int, String>? {
        val dir = File(requireNotNull(InstrumentationRegistry.getArguments().getString("fixtures")) { "-e fixtures 가 없다" })
        var claimed = false
        return { call ->
            when (call.rpc) {
                "achievements_status" -> {
                    statusCalls += 1
                    200 to if (claimed) File(dir, "rpc.daily_mission_claim.json").readText().replace("\"claimed_now\"", "\"_claimed_before\"") else File(dir, "rpc.achievements_status.json").readText()
                }
                "daily_mission_claim" -> { claimed = true; 200 to File(dir, "rpc.daily_mission_claim.json").readText() }
                "shop_state" -> 200 to """{"ruby_balance":${if (claimed) 125 else 120},"characters":[]}"""
                else -> null
            }
        }
    }

    private fun openMissions() {
        app!!.requests.trySend(RouteRequest(AingRoute.Me, accept = false))
        compose.waitUntil(20_000) { compose.onAllNodesWithText("미션", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performClick()
        waitFor(MissionTags.DAILY)
        settle()
    }

    @Composable
    private fun Nickname() = ProfileCompletionContent(
        name = rememberTextFieldState(), nameLine = null, age = true, terms = true, notice = null, submitting = false, canSubmit = true,
        onAge = {}, onTerms = {}, onSubmit = {}, onSignOut = {},
    )

    private fun openDeletion(extra: ((StubCall) -> Pair<Int, String>?)? = null) {
        val a = signIn { call -> extra?.invoke(call) ?: if (call.rpc == "my_account") 200 to MY_ACCOUNT else group(call) }
        a.requests.trySend(RouteRequest(AingRoute.Settings, accept = false))
        waitFor(SettingsTags.ACCOUNT_DELETION_ROW)
        settle()
        compose.onNodeWithTag(SettingsTags.ACCOUNT_DELETION_ROW).performScrollTo().performClick()
        waitFor(AccountDeletionTags.PASSWORD)
        settle()
    }

    private fun imeBottom(): Int = bottomInset(WindowInsetsCompat.Type.ime())

    private fun bottomInset(type: Int): Int {
        var out = 0
        instrumentation.runOnMainSync {
            out = ViewCompat.getRootWindowInsets(compose.activity.window.decorView)?.getInsets(type)?.bottom ?: 0
        }
        return out
    }

    /** 자판이 실제로 떴다(뜨지 않으면 이 시험은 아무것도 재지 않는다). */
    private fun keyboard() {
        compose.waitUntil(15_000) { imeBottom() > 300 }
        settle()
    }

    private fun aboveKeyboard(tag: String, what: String, below: Float = 0f) {
        val height = compose.activity.window.decorView.height
        val top = height - imeBottom()
        val box = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val need = box.bottom + below * compose.density.density
        println("AINGCHECK-KEYBOARD $tag bottom=${box.bottom} need=$need keyboardTop=$top")
        assertTrue("$what 이(가) 자판에 가린다: 아래 끝 $need · 자판 위 끝 $top", box.height > 0 && box.top >= 0 && need <= top)
    }

    private fun assemble(extra: ((StubCall) -> Pair<Int, String>?)? = null): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = { call -> extra?.invoke(call) ?: group(call) })
        app = a
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        // 앱(MainActivity)은 로그인보다 먼저 '앞에 섬'을 알린다 — 그래야 로그인 순간 이 계정의 할 일 파일이 열린다.
        instrumentation.runOnMainSync { a.phone.start(); a.phone.sceneDidBecomeActive() }
        return a
    }

    /** 그룹이 있는 계정 — 소속을 모르면 지금 탭이 '불러오는 중'에 머물고 할 일 칸이 잠긴다. */
    private fun group(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
        ServerModeFixtures.TEAM_MINE -> 200 to ServerModeFixtures.teamMineGroup
        else -> if (call.path == "/rest/v1/work_sessions" || call.path == "/rest/v1/work_statuses") 200 to "[]" else null
    }

    private fun signIn(extra: ((StubCall) -> Pair<Int, String>?)? = null): AssembledStubApp {
        val a = assemble(extra)
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        settle()
        return a
    }

    private fun shows(text: String) = compose.onAllNodesWithText(text, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        /** 칸 바로 아래 목록 한 줄(최소 50) — 칸만 보이면 방금 적은 줄이 안 보인다. */
        const val ROW = 50f

        /** 이메일로 만든 계정(삭제는 비밀번호 길). */
        val MY_ACCOUNT = """{"status":"ok","user_id":"${StubPeople.ME}","providers":["email"]}"""
    }
}
