// 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앱을 보고 있을 때 다른 대화 · 그룹 방 새 글 → 위에서 내려오는 앱 안 배너(시스템 알림 대신)를 찍는다.
// 〔판 14 · B49 · #d_8TIkINy21S33〕 제보 화면 안내 줄이 '연결 상태'를 밝히고, 내 제보 목록이 기계가 붙인 줄 없이 사람 글만 보이는지 찍는다.
// 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 조립 셸을 잇는다. 푸시는 조정자 입구(PhonePushCoordinator.didReceive — FCM 서비스 → 다리가 넘기는 그 자리)로 넣는다.
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import com.yehsung.aingcheck.feature.phone.push.PhonePushPresentation
import com.yehsung.aingcheck.feature.phone.push.PhonePushPreview
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.screens.me.FeedbackTags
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
class InAppBannerAndFeedbackDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun chatBannersOnTheGamesAndMeTabsLight() {
        val a = signIn(dark = false)
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        assertEquals(PhonePushPresentation.hidden, receive(a, DM))
        compose.waitUntil(10_000) { hasText(DM_BODY) }
        settle()
        shot("b10-1-dm-banner-games-tab")

        open(AingRoute.Me)
        settle()
        assertEquals(PhonePushPresentation.hidden, receive(a, ROOM))
        compose.waitUntil(10_000) { hasText(ROOM_BODY) }
        settle()
        shot("b10-2-group-banner-me-tab")
        // 5초 뒤 스스로 올라간다.
        compose.waitUntil(9_000) { !hasText(ROOM_BODY) }

        // 누르면 그 대화가 열린다(알림 탭과 같은 곳).
        receive(a, DM)
        compose.waitUntil(10_000) { hasText(DM_BODY) }
        compose.onNodeWithTag(MessageBannerTags.CARD).performClick()
        compose.waitUntil(10_000) { a.phone.router.visibleConversationPeerID == StubPeople.HANGYEOL }
        settle()
        shot("b10-3-tapped-opens-conversation")
    }

    /** 대표 상시 규칙 #r_HxsSbcUerv2o — 어두운 모드도 같은 자리 · 같은 글 · 같은 구성. */
    @Test
    fun chatBannerSameLayoutInDark() {
        val a = signIn(dark = true)
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        receive(a, DM)
        compose.waitUntil(10_000) { hasText(DM_BODY) }
        settle()
        shot("b10-dark-1-dm-banner-games-tab")
    }

    @Test
    fun feedbackNoticeNamesTheConnectionStateLight() = feedback(dark = false, prefix = "b49")

    @Test
    fun feedbackNoticeNamesTheConnectionStateDark() = feedback(dark = true, prefix = "b49-dark")

    private fun feedback(dark: Boolean, prefix: String) {
        signIn(dark)
        open(AingRoute.Feedback(null))
        waitFor(FeedbackTags.LIST)
        compose.waitUntil(10_000) { hasText(MY_REPORT) }
        settle()
        shot("$prefix-1-my-report-user-text-only")
        assertTrue("기계가 붙인 줄이 내 제보에 보인다", !hasText("자동 첨부", substring = true) && !hasText("초인종", substring = true))
        compose.onNodeWithTag(FeedbackTags.LIST).performScrollToNode(hasTestTag(FeedbackTags.SEND))
        compose.waitUntil(10_000) { hasText("연결 상태 정보가 함께 전송돼요", substring = true) }
        settle()
        shot("$prefix-2-notice-names-connection-state")
    }

    private fun receive(a: AssembledStubApp, content: PhonePushContent): PhonePushPresentation {
        var answer: PhonePushPresentation? = null
        instrumentation.runOnMainSync {
            a.phone.push.appDidBecomeActive()
            answer = a.phone.push.didReceive(content)
        }
        return answer!!
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            "feedback_list" -> 200 to """[{"id":"$REPORT","user_id":"${StubPeople.ME}","kind":"bug","body":"$MY_REPORT_WIRE","status":"open",""" +
                """"app_version":"Android 1.0.0 (14)","os_version":"Android 16","created_at":"2026-09-17T04:30:00Z","updated_at":"2026-09-17T04:30:00Z","display_name":"나"}]"""
            "feedback_reply_latest" -> 200 to "null"
            "feedback_shots" -> 200 to "[]"
            else -> null
        }
    }

    private fun signIn(dark: Boolean): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = routes)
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
        instrumentation.runOnMainSync { a.phone.start() }
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        return a
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(600)
        compose.waitForIdle()
    }

    private fun hasText(text: String, substring: Boolean = false) =
        compose.onAllNodesWithText(text, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        compose.waitForIdle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        const val DM_BODY = "오늘 저녁 같이 먹어요?"
        const val ROOM_BODY = "민지: 회의 5분 전이에요"
        val DM = PhonePushContent.Message(StubPeople.HANGYEOL, preview = PhonePushPreview("한결", DM_BODY))
        val ROOM = PhonePushContent.TeamChat("team-1", preview = PhonePushPreview("새벽반", ROOM_BODY))
        const val REPORT = "e0000000-0000-4000-8000-0000000000b9"
        const val MY_REPORT = "알림이 가끔 늦게 와요"
        const val MY_REPORT_WIRE = "$MY_REPORT\\n\\n— 자동 첨부(연결 상태) —\\n알림 권한 허용\\n알림 기기 토큰 있음 · 서버 등록 09-17 13:20\\n초인종 subscribed"
    }
}
