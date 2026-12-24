// 〔판 13 · A01〕 크리스마스 근무 미션(순록 아잉이) 기기 확인(에뮬레이터 — 창 없이 띄운 것). 기능 조사 결재 #d_KHHsREmO0EVL "추천한 11가지부터 하기".
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇고, 서버 초안(xmas-aing/reindeer-server/NOTES.md)이 찍은
// 응답 꼴 그대로 event_missions 를 싣는다. 이 APK 에 실린 진짜 초상 목록이 능력 번호를 정한다(순록까지 → 12).
//   ① 나 → [미션] → 맨 위 「크리스마스 이벤트」(진행 7/20시간) → 채운 응답으로 당겨서 새로 고침 → [받기] → '받음' + 안내줄 · 서버에 p_protocol 12.
//   ② 상점: 받기 전 순록 칸은 잠긴 '크리스마스 이벤트' — 누르면 얻는 길(기간 글자).
//   ③ 어두운 화면.
// 찍기는 UiAutomation.takeScreenshot(화면 전체). PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다.
package com.yehsung.aingcheck.android.screens.missions

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.ui.missions.EventMissionTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.shop.ShopTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class EventMissionDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    /** 지금 서버가 말하는 이벤트 칸(시험이 바꿔 낀다). */
    @Volatile private var event: String = item(progress = 25_200, achieved = false)
    @Volatile private var reindeerOwned = false

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun missionsShowTheEventAndClaimTheReindeer() {
        val a = signIn()
        openMissions()
        waitFor(EventMissionTags.row(KEY))
        settle()
        assertTrue("진행 숫자가 없다", hasText("7/20시간"))
        assertTrue("이벤트 카드가 미션 화면 맨 위가 아니다", top(EventMissionTags.SECTION) < firstOtherCardTop())
        shot("event-in-progress-light")

        // 20시간을 채운 서버 — 미션 화면을 아래로 당겨 새로 고치면 [받기]가 선다(다시 들어오기는 짧은 시간 안엔 다시 읽지 않는다).
        event = item(progress = 72_000, achieved = true)
        compose.onNodeWithTag(EventMissionTags.SECTION).performTouchInput { swipeDown(startY = top, endY = top + 600f) }
        compose.waitUntil(20_000) { compose.onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
        assertTrue("맨 위에 받을 보상 칸이 없다", hasText("받을 보상"))
        shot("event-claimable-light")

        compose.onNode(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).performClick()
        compose.waitUntil(20_000) { hasText("순록 아잉이를 받았어요! [캐릭터]에서 입어 보세요") }
        settle()
        assertTrue("받은 줄이 '받음'이 아니다", hasText("받음"))
        val claim = a.server.rpcCalls("event_mission_claim").single()
        val body = JSONObject(claim.body)
        assertEquals("받기 키", KEY, body.getString("p_key"))
        assertEquals("이 APK 의 능력 번호(순록 초상까지 실림)", 12, body.getInt("p_protocol"))
        shot("event-claimed-light")
    }

    @Test
    fun shopShowsTheLockedReindeerCellWithItsWay() {
        signIn()
        open(AingRoute.Shop)
        waitFor(ShopTags.SCREEN)
        waitFor(ShopTags.tile(REINDEER))
        settle()
        assertTrue("잠긴 칸 글자가 없다", hasText("크리스마스 이벤트"))
        compose.onNodeWithTag(ShopTags.tile(REINDEER)).performClick()
        compose.waitUntil(10_000) { hasText("12/14~12/25 근무 20시간이면 받아요") }
        settle()
        shot("shop-reindeer-locked-light")
    }

    @Test
    fun darkMissions() {
        event = item(progress = 72_000, achieved = true)
        signIn(dark = true)
        openMissions()
        compose.waitUntil(20_000) { compose.onAllNodes(hasContentDescription("받기, 순록 아잉이"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
        shot("event-claimable-dark")
    }

    // ---------------------------------------------------------------- 조립

    private fun routes(): (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            "achievements_status" -> 200 to status(event)
            "event_mission_claim" -> {
                event = item(progress = 72_000, achieved = true, claimed = true)
                reindeerOwned = true
                200 to status(event, extra = ""","status":"ok","claimed_now":[{"key":"$KEY","title":"크리스마스 근무 미션","character_id":"$REINDEER"}]""")
            }
            "shop_state" -> 200 to """{"ruby_balance":30,"characters":[{"id":"$REINDEER","price":2008,"owned":$reindeerOwned,"gacha_only":true,"gift_only":false}]}"""
            else -> null
        }
    }

    private fun signIn(dark: Boolean = false): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes())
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

    /** 나 탭 → [미션] 줄(배지 · 보조 글자는 바뀌므로 제목 글자로 찾는다). */
    private fun openMissions() {
        open(AingRoute.Me)
        compose.waitUntil(20_000) { hasText("미션") }
        settle()
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performClick()
        waitFor(EventMissionTags.SECTION)
    }

    private fun top(tag: String): Float = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow.top

    /** 이벤트 카드가 아닌 첫 미션 카드(누적)의 윗끝. */
    private fun firstOtherCardTop(): Float =
        compose.onAllNodesWithTag("missions.achievements", useUnmergedTree = true).fetchSemanticsNodes().firstOrNull()?.boundsInWindow?.top ?: Float.MAX_VALUE

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun hasText(text: String) = compose.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { exists(tag) }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val c = instrumentation.targetContext.resources.configuration
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name-${c.screenWidthDp}x${c.screenHeightDp}.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
    }

    private companion object {
        const val KEY = "xmas2026_work20"
        const val REINDEER = "aing_reindeer"

        fun item(progress: Long, achieved: Boolean, claimed: Boolean = false, state: String = "open") =
            """{"key":"$KEY","character_id":"$REINDEER","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",""" +
                """"target_seconds":72000,"progress_seconds":$progress,"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00",""" +
                """"claim_until":"2027-01-01T00:00:00+09:00","state":"$state","achieved":$achieved,"claimed":$claimed,"sort":10}"""

        /** 누적 미션 둘(받은 줄 · 진행 줄) + 이벤트 칸. 일일 · 주간은 싣지 않는다(이 장면은 이벤트 카드만 본다). */
        fun status(event: String, extra: String = ""): String =
            """{"launch_at_ms":1795380650480,"missions":[""" +
                """{"key":"phone_login","series":"phone_login","tier":1,"title":"폰 앱에서 로그인하기","detail":"아이폰 앱에 같은 계정으로 로그인","reward":50,"target":1,"progress":1,"achieved":true,"claimed":true,"sort":10},""" +
                """{"key":"todo3","series":"todo","tier":1,"title":"할 일 3개 끝내기","detail":"할 일 목록에서 완료","reward":20,"target":3,"progress":1,"achieved":false,"claimed":false,"sort":20}""" +
                """],"claimable_count":0,"claimable_ruby":0,"ruby_balance":30,"streak_days":0,"character_missions":[],"event_missions":[$event]$extra}"""
    }
}
