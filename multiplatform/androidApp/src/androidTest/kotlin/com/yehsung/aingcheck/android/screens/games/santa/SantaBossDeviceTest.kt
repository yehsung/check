// 〔12-21 · 대표 #d_DsRR0MIxBrlY〕 산타 보스전 기기 확인(에뮬레이터 — 창 없이 띄운 것). 세 기기 실제 화면 결재(#r_GE21jA0jrsU4)의 안드로이드 몫.
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇고, 서버 약속(xmas-aing/santa-boss-1221/README-1221.md
// '앱 약속')의 응답 꼴 그대로 event_boss_* 셋을 싣는다. 판 화면은 진짜 웹뷰에 이 APK 의 assets/santa-boss.html(세 기기 같은 파일)이다.
//   ① 상점: 잡기 전 산타 칸 = 잠긴 '산타 보스전' — 누르면 '산타 보스를 잡으면 받아요'.
//   ② 나 → [미션] → 맨 위 이벤트 묶음의 산타 줄(도전 · 'M월 D일까지') — 서버에 p_protocol 15.
//   ③ [도전] → 가로 판 화면(첫 화면 · 판 중) → 잡기(웹 시험 고리 __xg 로 기운 1 · 무적 — 서버 하한은 스텁이라 보지 않는다) → '이제 내 캐릭터예요'.
//   ③-2 VICTORY 뒤 다시 도전 → 지는 판('아쉬워요!' · [다시 도전] [나가기]) — 12-22 B 그림 판(#d_qNxn5QMLumEW) 결재 화면.
//   ④ 뒤로 → 방향 답이 세로 · (세로 시험) 서버가 가짐으로 말하면 산타 줄 부제 '잡았어요'.
// 밝은 · 어두운 두 벌. 찍기는 UiAutomation.takeScreenshot(화면 전체). PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다.
package com.yehsung.aingcheck.android.screens.games.santa

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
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
import androidx.compose.ui.test.performScrollTo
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
import com.yehsung.aingcheck.core.rules.santa.SantaBossCopy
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
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
class SantaBossDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @Volatile private var owned = false
    @Volatile private var tries = 2

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test fun rowAndShopLight() = portrait(dark = false)

    @Test fun rowAndShopDark() = portrait(dark = true)

    @Test fun gameLight() = game(dark = false)

    @Test fun gameDark() = game(dark = true)

    /** 세로 — 상점 잠긴 칸 · 미션 줄 · 잡은 뒤 줄(서버가 owned 로 바뀐 뒤 당겨서 새로 고침). */
    private fun portrait(dark: Boolean) {
        val mode = if (dark) "dark" else "light"
        val a = signIn(dark)

        // ① 상점 — 잡기 전 산타 칸.
        open(AingRoute.Shop)
        waitFor(ShopTags.SCREEN)
        waitFor(ShopTags.tile(SANTA))
        compose.onNodeWithTag(ShopTags.tile(SANTA)).performScrollTo()
        settle()
        assertTrue("잠긴 칸 글자가 없다", hasText(SantaBossCopy.lockedCaption))
        compose.onNodeWithTag(ShopTags.tile(SANTA)).performClick()
        compose.waitUntil(10_000) { hasText(SantaBossCopy.lockedHint) }
        settle()
        shot("1-shop-santa-locked-$mode")

        // ② 미션 화면 — 맨 위 묶음의 산타 줄.
        openMissions()
        waitFor(EventMissionTags.SANTA_ROW)
        settle()
        assertTrue("부제", hasText(SantaBossCopy.subtitle))
        assertTrue("기간", hasText("1월 6일까지"))
        assertEquals("이 APK 의 능력 번호(보스전 화면 있음)", 15, JSONObject(a.server.rpcCalls("event_boss_state").last().body).getInt("p_protocol"))
        shot("2-missions-santa-row-$mode")

        // ⑥ 잡은 뒤 — 서버가 가짐으로 말하면 부제만 바뀐다(줄은 남는다 · 또 도전).
        owned = true
        val top = compose.onNodeWithTag(EventMissionTags.SECTION).fetchSemanticsNode().boundsInWindow.top
        compose.onNodeWithTag(EventMissionTags.SECTION).performTouchInput { swipeDown(startY = top, endY = top + 600f) }
        compose.waitUntil(20_000) { hasText(SantaBossCopy.subtitleOwned) }
        settle()
        assertTrue("[도전] 은 남는다", exists(EventMissionTags.SANTA_PLAY))
        shot("6-missions-santa-owned-$mode")
    }

    /**
     * 가로 판 화면 — 시험 Activity(androidx ComponentActivity)는 돌면 다시 만들어져 화면이 사라진다(앱 MainActivity 는 configChanges 로 안 사라진다 —
     * RummyOrientationDeviceTest 가 잰다). 그래서 **먼저 가로로 돌린 뒤** 화면을 세우고, [도전] 으로 들어간 판 화면이 방향 답을 가로로 바꾸는지만 잰다.
     */
    private fun game(dark: Boolean) {
        val mode = if (dark) "dark" else "light"
        instrumentation.runOnMainSync { compose.activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE }
        waitOrientation(Configuration.ORIENTATION_LANDSCAPE)
        val a = signIn(dark)
        openMissions()
        waitFor(EventMissionTags.SANTA_ROW)
        assertEquals("들어가기 전은 세로 답", com.yehsung.aingcheck.core.stores.rummy.GamesRummyInterfaceOrientation.portrait, a.phone.games.rummyInterfaceOrientation)
        compose.onNodeWithTag(EventMissionTags.SANTA_PLAY).performClick()
        waitFor(SantaBossTags.SCREEN)
        compose.waitUntil(10_000) { a.phone.games.rummyInterfaceOrientation == com.yehsung.aingcheck.core.stores.rummy.GamesRummyInterfaceOrientation.landscape }
        assertTrue("판 화면이 떠 있다", a.phone.games.isSantaBossScreenVisible)
        waitPhase("ready")
        Thread.sleep(1_500)
        // 캔버스가 창 안에 다 들어와야 한다(웹뷰가 WRAP_CONTENT 면 body 높이 0 → 캔버스가 잘려 빈 화면 — 12-21 실측).
        assertEquals(
            "게임 캔버스가 웹뷰 안에 다 보인다",
            "true",
            js("(function(){var r=document.getElementById('c').getBoundingClientRect();var b=document.body.getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight+1&&r.left>=0&&r.right<=innerWidth+1&&b.height>=r.height;})()"),
        )
        gameShot("3-game-ready-$mode")

        js("window.__xg.act()")
        waitPhase("play")
        Thread.sleep(2_500)
        gameShot("4-game-play-$mode")
        assertEquals("시작 요청", 1, a.server.rpcCalls("event_boss_start").size)

        // 잡기 — 무적 · 기운 1 · 산타 밑을 따라가며 던진다(웹 시험 고리 __xg — 규칙 코드는 그대로).
        js(
            "(function(){var x=window.__xg;x.god(true);x.setHp(1);var n=0;var t=setInterval(function(){var s=x.st();x.setPtr(s.bx);" +
                "if(s.phase==='play'){x.act();}if(s.phase!=='play'||++n>400)clearInterval(t);},90);})()",
        )
        waitUntilJs(40_000, "(function(){var s=window.__xg.st();var c=window.__xg.clr();return s.phase==='won'&&!!c&&c.status==='ok';})()")
        Thread.sleep(1_500)
        gameShot("5-game-won-$mode")
        val clear = JSONObject(a.server.rpcCalls("event_boss_clear").single().body)
        assertEquals("표는 시작 응답의 것", TOKEN, clear.getString("p_token"))
        assertTrue("통계", clear.getJSONObject("p_stats").has("hits"))

        // 진 판 — VICTORY 에서 다시 도전 → 무적 끄고 하트 1 · 던지지 않고 산타 밑에 선다 → '아쉬워요!' 결과 화면.
        Thread.sleep(1_000)
        js("window.__xg.act()")
        waitPhase("play")
        js(
            "(function(){var x=window.__xg;x.god(false);x.setHearts(1);var n=0;var t=setInterval(function(){var s=x.st();x.setPtr(s.bx);" +
                "if(s.phase!=='play'||++n>600)clearInterval(t);},90);})()",
        )
        waitUntilJs(60_000, "(function(){var u=window.__xg.ui();return window.__xg.st().phase==='lost'&&u.scr==='panel'&&!!u.geo&&!!u.geo.exit;})()")
        Thread.sleep(1_500)
        gameShot("7-game-lost-$mode")
        assertEquals("다시 도전 = 시작 요청 2번째", 2, a.server.rpcCalls("event_boss_start").size)

        // 뒤로 = 닫기 → 방향 답이 세로로(시험 Activity 는 돌리지 않는다 — 돌면 다시 만들어진다).
        instrumentation.runOnMainSync { compose.activity.onBackPressedDispatcher.onBackPressed() }
        compose.waitUntil(10_000) { !a.phone.games.isSantaBossScreenVisible }
        assertEquals(com.yehsung.aingcheck.core.stores.rummy.GamesRummyInterfaceOrientation.portrait, a.phone.games.rummyInterfaceOrientation)
    }

    // ---------------------------------------------------------------- 서버(스텁)

    private fun state(extra: String = ""): String =
        """{"status":"ok","key":"xmas2026_santa","state":"open","off":false,"character_id":"$SANTA","starts_at":"2026-12-22T18:00:00+09:00",""" +
            """"ends_at":"2027-01-07T00:00:00+09:00","owned":$owned,"tries":$tries,"needs_update":false,"min_protocol":15,""" +
            """"server_now":"2026-12-23T10:11:12.345+09:00"$extra}"""

    private fun routes(): (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            "achievements_status" -> 200 to STATUS
            "event_boss_state" -> 200 to state()
            "event_boss_start" -> {
                tries += 1
                200 to state(""","token":"$TOKEN","expires_at":"2026-12-23T10:41:12+09:00"""")
            }
            "event_boss_clear" -> {
                owned = true
                200 to state(""","claimed_now":[{"key":"xmas2026_santa","character_id":"$SANTA"}]""")
            }
            "shop_state" -> 200 to shop(owned)
            else -> null
        }
    }

    // ---------------------------------------------------------------- 조립

    private fun signIn(dark: Boolean): AssembledStubApp {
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

    private fun openMissions() {
        open(AingRoute.Me)
        compose.waitUntil(20_000) { hasText("미션") }
        settle()
        // 가로(판 시험)에서는 나 탭의 [미션] 줄이 화면 아래에 있다 — 먼저 굴려 보이게 한다.
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performScrollTo().performClick()
        waitFor(EventMissionTags.SECTION)
    }

    private fun waitOrientation(want: Int) {
        repeat(150) {
            instrumentation.waitForIdleSync()
            if (compose.activity.resources.configuration.orientation == want) return
            Thread.sleep(100)
        }
        throw AssertionError("방향이 $want 로 돌지 않았다")
    }

    private fun webView(): WebView? {
        fun find(v: View): WebView? = when (v) {
            is WebView -> v
            is ViewGroup -> (0 until v.childCount).firstNotNullOfOrNull { find(v.getChildAt(it)) }
            else -> null
        }
        return find(compose.activity.window.decorView)
    }

    /** 판 화면 웹뷰에서 식 하나를 돌려 값(JSON 글)을 받는다. */
    private fun js(script: String): String? {
        val latch = CountDownLatch(1)
        var out: String? = null
        instrumentation.runOnMainSync {
            val w = webView()
            if (w == null) latch.countDown() else w.evaluateJavascript(script) { out = it; latch.countDown() }
        }
        latch.await(5, TimeUnit.SECONDS)
        return out
    }

    private fun waitUntilJs(timeoutMs: Long, script: String) {
        val until = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < until) {
            // 판 화면의 시작 · 잡기는 화면 코루틴(rememberCoroutineScope)이 서버를 부른다 — 시험 틀(v2)은 Compose 와 맞출 때만 그 코루틴을 돌린다.
            compose.waitForIdle()
            if (js(script) == "true") return
            Thread.sleep(200)
        }
        val web = js(
            "JSON.stringify({s:window.__xg&&window.__xg.st().phase,c:window.__xg&&window.__xg.clr(),m:window.__xg&&window.__xg.msg()," +
                "cfg:window.__xg&&window.__xg.cfg(),cv:(function(){var c=document.getElementById('c');var r=c.getBoundingClientRect();return [c.width,c.height,r.width,r.height];})()})",
        )
        val rpc = app?.server?.calls?.mapNotNull { it.rpc }?.takeLast(20)
        val starts = app?.server?.rpcCalls("event_boss_start")?.map { it.body }
        println("AINGCHECK-DIAG web=$web rpc=$rpc starts=$starts")
        throw AssertionError("웹 상태가 오지 않았다: $script → $web · rpc=$rpc · starts=$starts")
    }

    private fun waitPhase(phase: String) = waitUntilJs(30_000, "(function(){return !!window.__xg&&window.__xg.st().phase==='$phase';})()")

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

    /** 판 화면 찍기 — 웹뷰 그림은 Compose 가 창을 다시 그려야 화면에 오른다(시험 틀 v2 는 맞출 때만 그린다). 다시 그리게 한 뒤 찍는다. */
    private fun gameShot(name: String) {
        instrumentation.runOnMainSync {
            webView()?.invalidate()
            compose.activity.window.decorView.invalidate()
        }
        compose.waitForIdle()
        Thread.sleep(700)
        compose.waitForIdle()
        shot(name)
    }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val c = instrumentation.targetContext.resources.configuration
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "santa-$name-${c.screenWidthDp}x${c.screenHeightDp}.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
    }

    internal companion object {
        const val SANTA = "aing_santa"
        const val TOKEN = "tok-santa-1"

        /** 누적 미션 둘 + 순록 근무 미션(진행 7/20 — 12-22 에 많은 사람이 보는 모양). 일일 · 주간은 싣지 않는다. */
        fun shop(owned: Boolean): String =
            """{"ruby_balance":30,"characters":[{"id":"$SANTA","price":2007,"owned":$owned,"gacha_only":true,"gift_only":false},""" +
                """{"id":"aing_reindeer","price":2008,"owned":false,"gacha_only":true,"gift_only":false}]}"""

        val STATUS: String =
            """{"launch_at_ms":1795380650480,"missions":[""" +
                """{"key":"phone_login","series":"phone_login","tier":1,"title":"폰 앱에서 로그인하기","detail":"아이폰 앱에 같은 계정으로 로그인","reward":50,"target":1,"progress":1,"achieved":true,"claimed":true,"sort":10},""" +
                """{"key":"todo3","series":"todo","tier":1,"title":"할 일 3개 끝내기","detail":"할 일 목록에서 완료","reward":20,"target":3,"progress":1,"achieved":false,"claimed":false,"sort":20}""" +
                """],"claimable_count":0,"claimable_ruby":0,"ruby_balance":30,"streak_days":0,"character_missions":[],"event_missions":[""" +
                """{"key":"xmas2026_work20","character_id":"aing_reindeer","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",""" +
                """"target_seconds":72000,"progress_seconds":25200,"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00",""" +
                """"claim_until":"2027-01-01T00:00:00+09:00","state":"open","achieved":false,"claimed":false,"sort":10}]}"""
    }
}
