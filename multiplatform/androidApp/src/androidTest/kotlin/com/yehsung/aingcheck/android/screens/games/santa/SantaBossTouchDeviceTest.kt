// 〔12-21 · 대표 상시 규칙 r_xIFgOU2arRYq〕 산타 보스전을 사람처럼 손가락으로 한 판 끝까지 — 에뮬레이터(창 없이 띄운 것)에서 화면 좌표에 진짜 터치를 넣는다.
// 터치는 UiAutomation.injectInputEvent(터치스크린 MotionEvent) — `adb shell input` 과 같은 입력 길(시스템 입력 → 창 → 웹뷰 → 페이지 pointer 이벤트)이다.
// 판 진행을 '눈으로 보는' 자리만 웹 상태(__xg.st — 산타 x · 판 단계)를 읽는다. 조작은 전부 손가락이다(웹 함수 act() 를 부르지 않는다).
//   조작 시험(밝은 모드): [도전] 누르기 → 시작 단추 → 왼쪽 조작 원 밀기(끝까지 · 조금만 · 원 밖까지 끌기 · 떼기 · 양 끝까지) → 화면 다른 곳 누르기 · 끌기(던지기만) →
//                        [던지기] 단추(제자리) → 두 손가락(밀며 던지기 · 던지는 손가락을 댄 채 밀기) → 화면 왼쪽 끝에서 원으로 밀기(뒤로 가기가 되지 않는지) →
//                        뒤로 키로 닫기 → 다시 [도전] → 앱이 뒤로 가면 잠깐 멈춤 · 화면 눌러 이어 하기.
//   판 시험(어두운 모드): 도움 없는 한 판(왼손 원 · 오른손 던지기 · 날아오는 것을 보고 피한다) → 졌으면 [다시 도전] 단추 → '무적' 시험 값으로 이기는 판 →
//                        잡기(서버 인정) → VICTORY [다시 도전] 단추 → 던지지 않고 버텨 지는 판 → 결과 화면 [나가기] 단추로 닫기 →
//                        미션 줄 '이미 잡았어요' → 다시 [도전] → ✕ 로 닫기.
// 〔12-23 · 폰 조작 원〕 '누른 자리로 캐릭터가 간다'가 없어졌다 — 움직이기는 왼쪽 원을 쥐고 미는 것뿐이다. 자리는 웹이 알려 준다:
//   __xg.touch() = 원 · 던지기 자리(CSS px) · 최고 속도 · 지금 속도, __xg.at(x,y,겹화면) = 게임 좌표 → CSS px(판이 화면 전체라 캔버스 비율로 셈하지 않는다).
// 〔12-22 · 대표 #d_qNxn5QMLumEW 'B 판타지 액션 RPG로'〕 새 그림 판의 새 입력 둘([던지기] 단추 · 결과 화면 [나가기])을 더했다 — 누를 자리는 __xg.ui() 로 읽는다.
// 결과 줄(AINGCHECK-TOUCH …)과 판 사진은 evidence/ 에. 화면 영상은 호스트가 screenrecord 로 따로 찍는다.
package com.yehsung.aingcheck.android.screens.games.santa

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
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
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.screens.games.rummy.RummyOrientationDriver
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.android.shell.ShellTabTags
import com.yehsung.aingcheck.core.rules.santa.SantaBossCopy
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyInterfaceOrientation
import com.yehsung.aingcheck.core.stores.me.refreshSantaBossState
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubGroup
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.missions.EventMissionTags
import com.yehsung.aingcheck.ui.shop.ShopTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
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
import kotlin.math.abs

@RunWith(AndroidJUnit4::class)
class SantaBossTouchDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @Volatile private var owned = false
    @Volatile private var off = false
    @Volatile private var tries = 2
    private val fingers = mutableListOf<Fingers>()

    @After
    fun tearDown() {
        // 시험이 손가락을 댄 채 실패하면 기기가 다음 시험의 누름을 거절한다(12-23 실측).
        fingers.forEach { runCatching { it.liftAll() } }
        instrumentation.runOnMainSync { app?.close() }
    }

    // ------------------------------------------------------------------ 조작 하나하나

    @Test
    fun touchControlsLight() {
        val a = enterGame(dark = MODE_LIGHT == "dark", mode = MODE_LIGHT)
        val starts0 = a.server.rpcCalls("event_boss_start").size

        // 시작 단추를 손가락으로.
        gameShot("touch-0-ready-$MODE_LIGHT")
        tapUi("start")
        waitPhase("play")
        assertEquals("손가락 시작 = 시작 요청 1번", starts0 + 1, a.server.rpcCalls("event_boss_start").size)
        report("start", "시작 단추 손가락 → 판 시작(서버 시작 요청 1번)")
        // 시험 값: 무적(맞아도 하트가 줄지 않음) — 조작 시험은 피하지 않으니 20초쯤이면 판이 져서 끝난다(12-22 실측: 두 손가락 끌기 도중 '아쉬워요!').
        // 판 결과는 아래 판 시험(도움 없는 판 · 지는 판)이 본다.
        js("window.__xg.god(true)")
        report("test-value", "조작 시험만 무적 켬(판이 도중에 끝나지 않게)")

        val pad = pad()
        report("pad", "조작 원 CSS (${pad.x.toInt()},${pad.y.toInt()}) 반지름 ${pad.r.toInt()} · 던지기 (${pad.throwX.toInt()},${pad.throwY.toInt()}) · 최고 속도 ${pad.top.toInt()}")
        // 앱이 웹뷰를 이미 안전한 자리 안에 놓는다 → 웹이 안전 여백을 또 빼면 원이 두 번 밀린다. 카메라 구멍이 왼쪽이든 오른쪽이든 원 왼쪽 끝은 40.
        val webInset = js("parseFloat(getComputedStyle(document.getElementById('x')).marginLeft)||0")!!.toDouble()
        report("stick-left", "원 왼쪽 끝 CSS ${"%.1f".format(pad.x - pad.r)} · 웹이 읽은 왼쪽 안전 여백 $webInset · 웹뷰 왼쪽 ${geometry().webX}px · 화면 돌림 ${displayRotation()}(1 · 3)")
        assertTrue("원 왼쪽 끝이 40 이 아니다: ${pad.x - pad.r} · 웹 안전 여백 $webInset", abs(pad.x - pad.r - 40) <= 1.0)
        val hand = Fingers()

        // 조작 원: 끝까지 밀면 최고 속도로 간다(게임 시계로 재서 에뮬레이터가 느려도 맞다) · 조금 밀면 느리다 · 떼면 선다.
        recordPointerEvents()
        hand.press(LEFT, pad.at(0.0))
        Thread.sleep(400)
        val xCenter = st().getDouble("plx")
        hand.slide(LEFT, pad.at(0.0), pad.at(1.0))
        Thread.sleep(200)
        val a1 = st()
        Thread.sleep((150 / pad.top * 1000).toLong().coerceIn(200, 900)) // 빠르기가 바뀌어도 벽에 닿기 전에 잰다
        val a2 = st()
        gameShot("touch-1-stick-right-$MODE_LIGHT")
        val fullSpeed = (a2.getDouble("plx") - a1.getDouble("plx")) / (a2.getDouble("clk") - a1.getDouble("clk"))
        hand.slide(LEFT, pad.at(1.0), pad.at(-0.45))
        Thread.sleep(500)
        val halfSpeed = vx()
        // 손가락이 원 밖으로 멀리 나가도 이어진다(취소되지 않는다).
        hand.slide(LEFT, pad.at(-0.45), pad.at(-1.6, dy = -1.0))
        Thread.sleep(500)
        val outsideSpeed = vx()
        hand.lift(LEFT)
        Thread.sleep(400)
        val stop1 = st().getDouble("plx")
        Thread.sleep(500)
        val stop2 = st().getDouble("plx")
        val stickEvents = pointerEventSummary()
        report(
            "stick",
            "가운데 누름 x ${xCenter.toInt()}(그대로) · 끝까지 오른쪽 초당 ${fullSpeed.toInt()} · 조금 왼쪽 ${halfSpeed.toInt()} · 원 밖까지 왼쪽 ${outsideSpeed.toInt()} · " +
                "뗀 뒤 ${"%.1f".format(stop1)}→${"%.1f".format(stop2)} · 페이지 이벤트 $stickEvents",
        )
        assertTrue("원 가운데를 누르기만 했는데 움직였다: $xCenter", abs(xCenter - 400) <= 2)
        assertTrue("끝까지 밀었는데 최고 속도(${pad.top})가 아니다: $fullSpeed", abs(fullSpeed - pad.top) <= pad.top * 0.12)
        assertTrue("조금 민 속도가 끝까지 민 것보다 충분히 느리지 않다: $halfSpeed", halfSpeed < -5 && halfSpeed > -pad.top * 0.6)
        assertTrue("손가락이 원 밖으로 나가자 끊겼다: $outsideSpeed", outsideSpeed < -pad.top * 0.9)
        assertTrue("손가락을 뗐는데 계속 움직인다: $stop1 → $stop2", abs(stop2 - stop1) <= 1)
        assertTrue("원에서 시작한 끌기가 취소됐다: $stickEvents", !stickEvents.contains("cancel"))

        // 양 끝까지 — 판 밖으로 나가지 않는다.
        hand.press(LEFT, pad.at(-1.0))
        waitUntilJs(15_000, "window.__xg.st().plx<=31")
        val leftEnd = st().getDouble("plx")
        hand.slide(LEFT, pad.at(-1.0), pad.at(1.0))
        waitUntilJs(15_000, "window.__xg.st().plx>=769")
        val rightEnd = st().getDouble("plx")
        hand.lift(LEFT)
        report("ends", "왼쪽 끝 ${leftEnd.toInt()} · 오른쪽 끝 ${rightEnd.toInt()}")
        assertTrue("판 밖으로 나갔다: $leftEnd ~ $rightEnd", leftEnd >= 29 && rightEnd <= 771)
        Thread.sleep(400)

        // 〔12-23 대표 "화면 클릭한다고 쏘는게 아니라 오른쪽 하단 눈덩이 버튼 누를때만"〕 버튼 밖은 어디를 눌러도 · 끌어도 던지지 않고 움직이지도 않는다.
        val away0 = st().getDouble("plx")
        val shots0 = stats().getInt("shots")
        val outside = listOf(
            "판 왼쪽" to field(200.0, 300.0), "판 가운데" to field(500.0, 300.0), "산타 자리" to field(st().getDouble("bx"), 120.0), "내 캐릭터" to field(away0, 370.0),
            "버튼 바로 왼쪽" to cssToScreen(pad.throwX - pad.offButton, pad.throwY), "버튼 바로 위" to cssToScreen(pad.throwX, pad.throwY - pad.offButton),
        )
        val fired = outside.map { (name, at) ->
            val n0 = stats().getInt("shots")
            tapScreen(at.first, at.second)
            Thread.sleep(400)
            name to stats().getInt("shots") - n0
        }
        gameShot("touch-2-outside-$MODE_LIGHT")
        hand.press(LEFT, field(200.0, 300.0))
        hand.slide(LEFT, field(200.0, 300.0), field(560.0, 300.0))
        Thread.sleep(400)
        // 밖에서 댄 손가락이 버튼 위로 미끄러져 들어와도 누른 것이 아니다.
        hand.slide(LEFT, field(560.0, 300.0), pad.throwPoint)
        Thread.sleep(400)
        hand.lift(LEFT)
        val shots1 = stats().getInt("shots")
        val away1 = st().getDouble("plx")
        report("outside", "버튼 밖 여섯 곳 누름 → 눈덩이 ${fired.joinToString { "${it.first} ${it.second}" }} · 밖에서 끌어 버튼 위까지 → 모두 ${shots1 - shots0}개 · 캐릭터 x ${away0.toInt()}→${away1.toInt()}(그대로)")
        assertEquals("버튼 밖을 눌렀는데 눈덩이가 나갔다: $fired", shots0, shots1)
        assertTrue("원 밖을 끌었는데 캐릭터가 움직였다: $away0 → $away1", abs(away1 - away0) <= 1)

        // [던지기] 단추 — 누르면 그 자리에서 하나 던진다.
        val shotsSk0 = stats().getInt("shots")
        hand.press(RIGHT, pad.throwPoint)
        Thread.sleep(60)
        hand.lift(RIGHT)
        Thread.sleep(500)
        val shotsSk1 = stats().getInt("shots")
        val xAfterSkill = st().getDouble("plx")
        gameShot("touch-2b-skill-button-$MODE_LIGHT")
        report("skill", "[던지기] 단추 누름 → 눈덩이 ${shotsSk1 - shotsSk0}개 · 캐릭터 x ${away1.toInt()}→${xAfterSkill.toInt()}(제자리)")
        assertEquals("[던지기] 단추 한 번 = 눈덩이 하나", shotsSk0 + 1, shotsSk1)
        assertTrue("[던지기] 단추로 캐릭터가 움직였다: $away1 → $xAfterSkill", abs(xAfterSkill - away1) <= 1)

        // 보이는 버튼의 가장자리를 눌러도 던진다 · 빠르게 두 번 누르면(던지는 사이 0.15초 안) 두 개 다 나간다.
        val rim0 = stats().getInt("shots")
        tapScreen(cssToScreen(pad.throwX - pad.throwR * 0.95, pad.throwY).first, pad.throwPoint.second)
        Thread.sleep(500)
        val rim1 = stats().getInt("shots")
        repeat(2) {
            hand.press(RIGHT, pad.throwPoint)
            Thread.sleep(25)
            hand.lift(RIGHT)
            Thread.sleep(25)
        }
        Thread.sleep(500)
        val quick = stats().getInt("shots")
        report("skill-edge", "버튼 가장자리 누름 → ${rim1 - rim0}개 · 빠르게 두 번 → ${quick - rim1}개 · 눌리는 반지름 ${pad.hitR.toInt()}(보이는 것 ${pad.throwR.toInt()})")
        assertEquals("버튼 가장자리를 눌렀는데 안 던졌다", rim0 + 1, rim1)
        assertEquals("빠르게 두 번 눌렀는데 하나가 사라졌다", rim1 + 2, quick)

        // 두 손가락 ① 왼손으로 밀며 오른손으로 다섯 번 던진다 — 던질 때마다 움직임이 끊기지 않는다.
        recordPointerEvents()
        val two0 = st().getDouble("plx")
        val shotsTwo0 = stats().getInt("shots")
        var dir = -1.0
        hand.press(LEFT, pad.at(dir))
        Thread.sleep(200)
        val speeds = mutableListOf<Double>() // 미는 쪽 속도(벽에 닿을 것 같으면 반대로 민다)
        repeat(5) {
            if (st().getDouble("plx") + dir * pad.top * 0.45 !in 40.0..760.0) {
                hand.slide(LEFT, pad.at(dir), pad.at(-dir), steps = 5)
                dir = -dir
                Thread.sleep(200)
            }
            hand.press(RIGHT, pad.throwPoint)
            Thread.sleep(60)
            speeds += vx() * dir
            hand.lift(RIGHT)
            Thread.sleep(200)
            speeds += vx() * dir
        }
        gameShot("touch-2c-two-fingers-$MODE_LIGHT")
        val two1 = st().getDouble("plx")
        val shotsTwo1 = stats().getInt("shots")
        hand.lift(LEFT)
        val twoEvents = pointerEventSummary()
        report("two-fingers", "왼손으로 밀며 다섯 번 던짐 → 눈덩이 ${shotsTwo1 - shotsTwo0}개 · x ${two0.toInt()}→${two1.toInt()} · 가장 느렸을 때 ${speeds.min().toInt()} · 이벤트 $twoEvents")
        assertEquals("움직이며 다섯 번 던지면 눈덩이 다섯", shotsTwo0 + 5, shotsTwo1)
        assertTrue("던지는 동안 움직임이 끊겼다: $speeds", speeds.all { it > pad.top * 0.8 })
        assertTrue("두 손가락 가운데 하나가 취소됐다: $twoEvents", !twoEvents.contains("cancel"))
        Thread.sleep(400)

        // 두 손가락 ② 던지는 손가락을 댄 채 다른 손가락으로 원을 민다 · 던지는 손가락을 끌어도 안 움직인다(순서를 바꾼 것).
        hand.press(RIGHT, pad.throwPoint)
        hand.slide(RIGHT, pad.throwPoint, field(500.0, 300.0))
        Thread.sleep(400)
        val throwDragSpeed = vx()
        val back = if (st().getDouble("plx") < 400) 1.0 else -1.0
        hand.press(LEFT, pad.at(back))
        Thread.sleep(300)
        val reversed = vx() * back
        hand.lift(RIGHT)
        Thread.sleep(150)
        val afterThrowLift = vx() * back
        hand.lift(LEFT)
        report("two-reversed", "던지는 손가락 끌기 속도 ${throwDragSpeed.toInt()} · 그 손가락을 댄 채 원 밀기 ${reversed.toInt()} · 던지는 손가락을 뗀 뒤 ${afterThrowLift.toInt()}")
        assertTrue("던지는 손가락을 끌었는데 움직였다: $throwDragSpeed", abs(throwDragSpeed) <= 1)
        assertTrue("던지는 손가락을 댄 채로는 원이 안 먹는다: $reversed", reversed > pad.top * 0.9)
        assertTrue("던지는 손가락을 떼자 움직임이 끊겼다: $afterThrowLift", afterThrowLift > pad.top * 0.9)
        assertEquals("조작 시험 내내 판이 이어진다", "play", st().getString("phase"))
        Thread.sleep(400)

        // 조작 원은 화면 왼쪽 끝에 붙어 있다 — 엄지가 끝에서 시작해 밀어도 시스템 '뒤로'가 되어 판이 닫히면 안 된다(몸짓 내비게이션일 때만 뜻이 있다).
        val navMode = android.provider.Settings.Secure.getInt(instrumentation.targetContext.contentResolver, "navigation_mode", -1)
        val gesture = systemGestureInsetsDp()
        // 원 높이 · 손가락을 받는 곳의 맨 위(안드로이드는 가장자리마다 아래쪽 200dp 까지만 '뒤로'에서 빼 준다 — 맨 위가 가장 위험하다).
        for ((where, dy) in listOf("원 높이" to 0.0, "받는 곳 맨 위" to -1.4)) {
            val edge = 3f to pad.at(0.0, dy).second
            // 왼쪽 벽에서 시작해야 오른쪽으로 미는 동안의 속도를 잴 수 있다.
            hand.press(LEFT, pad.at(-1.0))
            waitUntilJs(15_000, "window.__xg.st().plx<=60")
            hand.lift(LEFT)
            Thread.sleep(300)
            recordPointerEvents()
            hand.press(LEFT, edge)
            hand.slide(LEFT, edge, pad.at(1.0, dy), steps = 8, stepMs = 25)
            Thread.sleep(500)
            val edgeSpeed = vx()
            hand.lift(LEFT)
            val edgeEvents = pointerEventSummary()
            // 웹뷰가 화면 왼쪽 끝부터일 때(카메라 구멍이 오른쪽)만 끝에서 댄 손가락이 게임에 닿는다 — '뒤로' 몸짓이 판은 안 닫고 손가락만 끊는지 본다.
            if (geometry().webX == 0) {
                report("edge-hold", "끝에서 대고 민 손가락($where) → 속도 ${edgeSpeed.toInt()} · 이벤트 $edgeEvents")
                assertTrue("끝에서 민 손가락이 원을 못 밀었다($where): $edgeSpeed", edgeSpeed > pad.top * 0.9)
                assertTrue("'뒤로' 몸짓이 손가락을 끊었다($where): $edgeEvents", !edgeEvents.contains("cancel"))
            } else {
                report("edge-hold", "안 잼($where) — 웹뷰가 화면 왼쪽에서 ${geometry().webX}px 안쪽이라 끝에서 댄 손가락이 게임에 닿지 않는다")
            }
            Thread.sleep(1_200)
            val open = a.phone.games.isSantaBossScreenVisible
            report("edge-swipe", "화면 왼쪽 끝에서 원 쪽으로 밀기($where) → 판이 그대로 열려 있음 $open · 내비게이션 방식 $navMode(2 = 몸짓) · $gesture · 원 왼쪽 끝 CSS ${(pad.x - pad.r).toInt()}")
            assertTrue("왼쪽 끝에서 민 엄지가 '뒤로'가 되어 판이 닫혔다($where · 내비게이션 $navMode)", open)
        }

        // 뒤로 키 = 닫기 → 미션 줄 · 방향 답 세로.
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        compose.waitUntil(10_000) { !a.phone.games.isSantaBossScreenVisible }
        waitFor(EventMissionTags.SANTA_ROW)
        assertEquals(GamesRummyInterfaceOrientation.portrait, a.phone.games.rummyInterfaceOrientation)
        report("back", "뒤로 키 → 판 화면 닫힘 · 미션 줄로 · 방향 세로")

        // 다시 [도전](손가락) → 시작 → 홈 버튼으로 앱을 뒤로 보냈다 돌아오기 = 잠깐 멈춤 → 화면 눌러 이어 하기.
        tapChallenge(a)
        cachedGeometry = null
        // 이번에는 준비 화면에서 [도전 시작] 대신 원 자리를 바로 누른다 = 판이 시작되고 그 손가락이 원을 쥔다.
        waitPhase("ready")
        val readyPad = pad()
        val thumb = Fingers()
        thumb.press(LEFT, readyPad.at(0.0))
        waitPhase("play")
        js("window.__xg.god(true)")
        val x0 = st().getDouble("plx")
        thumb.slide(LEFT, readyPad.at(0.0), readyPad.at(1.0))
        Thread.sleep(500)
        val x1 = st().getDouble("plx")
        thumb.lift(LEFT)
        report("ready-stick", "준비 화면에서 원 자리 누름 → 판 시작 · 떼지 않고 밀기 x ${x0.toInt()}→${x1.toInt()}")
        assertTrue("시작하며 누른 손가락이 원을 못 쥐었다: $x0 → $x1", x1 > x0 + 30)
        tapField(200.0, 300.0)
        Thread.sleep(600)
        // 원을 왼쪽 끝까지 민 채 홈으로 나간다 — 돌아왔을 때 '눌린 채로 남아' 저절로 움직이면 안 된다.
        thumb.press(LEFT, readyPad.at(-1.0))
        Thread.sleep(300)
        val vxHeld = vx()
        injectKey(KeyEvent.KEYCODE_HOME)
        val wentBack = waitLifecycle(15_000) { !it.isAtLeast(androidx.lifecycle.Lifecycle.State.STARTED) }
        runCatching { thumb.lift(LEFT) } // 나가면서 시스템이 이미 끊었을 수 있다
        val pausedWhileAway = js("window.__xg.paused()") == "true"
        val clkAway1 = st().getDouble("clk")
        Thread.sleep(2_000)
        val clkAway2 = st().getDouble("clk")
        // 돌아오기 — 최근 앱에서 다시 고르는 것과 같은 길(작업을 앞으로).
        instrumentation.runOnMainSync {
            instrumentation.targetContext.startActivity(
                android.content.Intent(instrumentation.targetContext, ComponentActivity::class.java)
                    .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK or android.content.Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
            )
        }
        val cameBack = waitLifecycle(15_000) { it.isAtLeast(androidx.lifecycle.Lifecycle.State.RESUMED) }
        Thread.sleep(1_000)
        gameShot("touch-3-paused-after-home-$MODE_LIGHT")
        report(
            "pause",
            "홈 버튼 → 앱 뒤로 감 $wentBack · 그동안 멈춤 $pausedWhileAway · 판 시계 ${"%.1f".format(clkAway1)}→${"%.1f".format(clkAway2)}초 · 다시 앞으로 $cameBack",
        )
        assertTrue("홈 버튼으로 앱이 뒤로 갔다", wentBack)
        assertTrue("앱이 뒤로 가면 판이 멈춘다", pausedWhileAway)
        assertTrue("앱이 다시 앞으로 왔다", cameBack)
        assertTrue("판 화면이 그대로다", a.phone.games.isSantaBossScreenVisible)
        assertEquals("돌아와도 멈춤", "true", js("window.__xg.paused()"))
        tapField(400.0, 300.0)
        waitUntilJs(5_000, "window.__xg.paused()===false&&window.__xg.st().phase==='play'")
        report("resume", "돌아와 화면 누름 → 이어 함(판 그대로 · 가로)")
        val back0 = st().getDouble("plx")
        Thread.sleep(500)
        val vxBack = vx()
        val back1 = st().getDouble("plx")
        val push = if (back1 < 400) 1.0 else -1.0
        val again = Fingers()
        again.press(LEFT, readyPad.at(push))
        Thread.sleep(300)
        val vxAgain = vx() * push
        again.lift(LEFT)
        report("home-while-held", "원을 민 채(속도 ${vxHeld.toInt()}) 홈 → 돌아와 이어 함: 0.5초 뒤 속도 ${vxBack.toInt()} · x ${"%.1f".format(back0)}→${"%.1f".format(back1)} · 새로 쥐고 밀기 ${vxAgain.toInt()}")
        assertTrue("홈으로 나가기 전에 원을 밀고 있지 않았다: $vxHeld", vxHeld < -readyPad.top * 0.9)
        assertTrue("돌아왔는데 원이 눌린 채로 남았다: 속도 $vxBack · $back0 → $back1", abs(vxBack) <= 1 && abs(back1 - back0) <= 1)
        assertTrue("돌아온 뒤 원이 안 먹는다: $vxAgain", vxAgain > readyPad.top * 0.9)
    }

    // ------------------------------------------------------------------ 한 판 끝까지(이기는 판 · 지는 판)

    @Test
    fun touchFullRoundsDark() {
        val a = enterGame(dark = MODE_DARK == "dark", mode = MODE_DARK)

        // 1판 — 도움 없이(무적 · 기운 깎기 없음). 왼손으로 원을 밀어 산타 밑을 따라가고 피하며, 오른손으로 던진다.
        tapUi("start")
        waitPhase("play")
        val first = playRound(label = "1-honest", fire = true, timeoutMs = 170_000)
        report("round1", first.line)

        if (first.outcome == "lost") {
            gameShot("touch-5-round1-lost-$MODE_DARK")
            // 진 판 [다시 도전] 단추 → 2판 — 이기는 판. 시험 값: 무적(맞아도 하트가 줄지 않음)만 켠다. 산타 기운(60)은 그대로 — 손가락으로 다 깎는다.
            tapUiAfterEnd("again")
            waitPhase("play")
            report("again-lost", "진 판 [다시 도전] 단추 손가락 → 다시 시작")
            js("window.__xg.god(true)")
            val second = playRound(label = "2-win-god", fire = true, timeoutMs = 170_000)
            report("round2", second.line + " · 시험 값: 무적")
            assertEquals("무적 판은 이긴다", "won", second.outcome)
        } else {
            assertEquals("도움 없는 판이 끝났다", "won", first.outcome)
        }
        waitCleared()
        assertTrue("잡기 요청이 나갔다", a.server.rpcCalls("event_boss_clear").isNotEmpty())
        assertEquals("표는 시작 응답의 것", TOKEN, JSONObject(a.server.rpcCalls("event_boss_clear").last().body).getString("p_token"))
        // VICTORY 단추([다시 도전] · [나가기])는 서버 인정(표)을 받은 뒤 선다.
        waitUntilJs(10_000, "(function(){var u=window.__xg.ui();return u.scr==='vic'&&!!u.geo&&!!u.geo.again&&!!u.geo.exit;})()")
        Thread.sleep(800)
        gameShot("touch-6-victory-$MODE_DARK")
        report("victory", "잡기 → 서버 인정(표 ok) → VICTORY · [다시 도전] [나가기] 단추")

        // VICTORY [다시 도전] → 3판 — 지는 판. 무적을 끄고, 던지지 않고 산타 밑에 서 있는다(산타 공격이 그대로 맞는다).
        val startsBefore = a.server.rpcCalls("event_boss_start").size
        tapUiAfterEnd("again")
        waitPhase("play")
        assertEquals("VICTORY [다시 도전] = 시작 요청 1번", startsBefore + 1, a.server.rpcCalls("event_boss_start").size)
        report("again-victory", "VICTORY [다시 도전] 단추 손가락 → 다시 시작(서버 시작 요청 1번)")
        js("window.__xg.god(false)")
        val startsBeforeLose = a.server.rpcCalls("event_boss_start").size // 3판 시작까지 센 값
        // 〔12-22 웹 W1〕 결과가 뜬 그 순간(0.9초 안) 누른 [나가기]는 먹지 않는다 — 판 중 연타가 곧바로 닫기 · 새 판이 되지 않게.
        var earlyTapMs = -1L
        val third = playRound(label = "3-lose", fire = false, timeoutMs = 170_000) { lastAliveAt ->
            // 맥이 느려 결과를 늦게 알아챘으면(12-23 실측 3.9초) 이른 누름이 아니다 — 누르지 않고 '안 잼'이라고 적는다.
            if (SystemClock.uptimeMillis() - lastAliveAt < 500) {
                tapUi("exit")
                earlyTapMs = SystemClock.uptimeMillis() - lastAliveAt
            }
        }
        report("round3", third.line)
        assertEquals("던지지 않으면 진다", "lost", third.outcome)
        Thread.sleep(400)
        val stillOpen = a.phone.games.isSantaBossScreenVisible && st().getString("phase") == "lost"
        report("early-tap", if (earlyTapMs < 0) "안 잼 — 결과를 늦게 알아채 이른 누름이 아니다(통과로 세지 않는다)" else "결과가 뜬 뒤 늦어도 ${earlyTapMs}ms 에 [나가기] 누름 → 닫히지 않음 $stillOpen · 새 판 요청 ${a.server.rpcCalls("event_boss_start").size - startsBeforeLose}번")
        assertTrue("결과가 뜬 순간 누른 [나가기]가 화면을 닫았다(${earlyTapMs}ms)", stillOpen)
        assertEquals("결과가 뜬 순간 누름이 새 판을 열었다", startsBeforeLose, a.server.rpcCalls("event_boss_start").size)
        waitUntilJs(5_000, "(function(){var u=window.__xg.ui();return u.scr==='panel'&&!!u.geo&&!!u.geo.exit;})()")
        Thread.sleep(1_200)
        gameShot("touch-7-lost-$MODE_DARK")

        // 결과 화면 [나가기] 단추 → close(✕ 와 같은 길) → 미션 줄 '이미 잡았어요'.
        tapUi("exit")
        compose.waitUntil(10_000) { !a.phone.games.isSantaBossScreenVisible }
        waitFor(EventMissionTags.SANTA_ROW)
        compose.waitUntil(20_000) { hasText(SantaBossCopy.subtitleOwned) }
        assertEquals(GamesRummyInterfaceOrientation.portrait, a.phone.games.rummyInterfaceOrientation)
        report("exit", "진 판 [나가기] 단추 손가락 → 판 화면 닫힘 · 방향 세로 · 미션 줄 '${SantaBossCopy.subtitleOwned}'")

        // 다시 열기 → ✕ 를 손가락으로 → 닫힘.
        tapChallenge(a)
        cachedGeometry = null
        gameShot("touch-8-reopen-$MODE_DARK")
        val x = JSONObject(js("JSON.stringify(document.getElementById('x').getBoundingClientRect())")!!.unquote())
        tapCss(x.getDouble("left") + x.getDouble("width") / 2, x.getDouble("top") + x.getDouble("height") / 2)
        compose.waitUntil(10_000) { !a.phone.games.isSantaBossScreenVisible }
        waitFor(EventMissionTags.SANTA_ROW)
        report("close", "다시 [도전] → ✕ 손가락 → 닫힘 · 미션 줄로")
    }

    /**
     * 〔12-23 · 대표 #d_V4bzaYoVdSR2〕 새로 들어가는 길 둘을 손가락으로. 앱과 같은 방향 코드(RummyOrientationDriver)로 화면이 실제로 돈다.
     *  ① 게임 탭 → 맨 위 산타 카드 → 한 판을 끝까지 → [나가기] → 게임 화면 · 세로
     *  ② 상점 → 잠긴 산타 칸 → 막대의 [도전] → 도움 없는 판(지면 [다시 도전]으로 시험 값: 무적) → [나가기] → 상점 · 세로 · 안내 막대 걷힘
     *     ①에서 잡으면 ②가 없다 → `-e entryFirst lose` 는 ①에서 던지지 않아 지고 ②를 꼭 지난다.
     *  ③ 게임 탭 카드가 '이미 잡았어요' → 다시 들어가 ✕ → 게임 화면
     */
    @Test
    fun touchEntryRounds() {
        val a = signIn(MODE_LIGHT == "dark")
        followAppOrientation(a)
        gamesByFinger()
        gameShot("entry-1-games-$MODE_LIGHT")
        tapInto(a, PhoneGamesHubTags.SANTA)
        assertEquals("판 화면이 실제로 가로다", Configuration.ORIENTATION_LANDSCAPE, compose.activity.resources.configuration.orientation)
        report("entry-games", "게임 탭 손가락 → 산타 카드 손가락 → 판 화면(가로) · $MODE_LIGHT")
        tapUi("start")
        waitPhase("play")
        val throwFirst = InstrumentationRegistry.getArguments().getString("entryFirst") != "lose"
        val first = playRound(label = "entry-games", fire = throwFirst, timeoutMs = 170_000)
        if (first.outcome == "won") waitCleared()
        waitUntilJs(10_000, "(function(){var u=window.__xg.ui();return !!u.geo&&!!u.geo.exit;})()")
        gameShot("entry-2-end-$MODE_LIGHT")
        tapUiAfterEnd("exit")
        backAt(a, PhoneGamesHubTags.SANTA)
        gameShot("entry-3-games-back-$MODE_LIGHT")
        report("entry-games-back", first.line + " → [나가기] 손가락 → 게임 화면 · 세로")

        if (!owned) {
            open(AingRoute.Shop)
            waitFor(ShopTags.tile(SANTA))
            settle()
            compose.onNodeWithTag(ShopTags.tile(SANTA), useUnmergedTree = true).performScrollTo()
            tapNode(ShopTags.tile(SANTA))
            waitFor(ShopTags.SANTA_PLAY)
            settle()
            gameShot("entry-4-shop-$MODE_LIGHT")
            tapInto(a, ShopTags.SANTA_PLAY)
            report("entry-shop", "상점 산타 칸 손가락 → [도전] 손가락 → 판 화면(가로)")
            tapUi("start")
            waitPhase("play")
            var help = "도움 없음"
            var second = playRound(label = "entry-shop", fire = true, timeoutMs = 170_000)
            if (second.outcome != "won") {
                report("entry-shop-lost", second.line)
                tapUiAfterEnd("again")
                waitPhase("play")
                js("window.__xg.god(true)")
                help = "시험 값: 무적"
                second = playRound(label = "entry-shop", fire = true, timeoutMs = 170_000)
            }
            assertEquals("상점에서 들어간 판을 잡는다", "won", second.outcome)
            waitCleared()
            waitUntilJs(10_000, "(function(){var u=window.__xg.ui();return u.scr==='vic'&&!!u.geo&&!!u.geo.exit;})()")
            tapUiAfterEnd("exit")
            backAt(a, ShopTags.SCREEN)
            assertTrue("잡고 돌아온 상점에 얻는 길 안내가 남아 있다", !hasText(SantaBossCopy.lockedHint) && !exists(ShopTags.SANTA_PLAY))
            gameShot("entry-5-shop-back-$MODE_LIGHT")
            report("entry-shop-back", second.line + " · $help → [나가기] 손가락 → 상점 · 세로 · 안내 막대 걷힘")
            open(AingRoute.Games)
        }
        waitFor(PhoneGamesHubTags.SANTA)
        compose.waitUntil(10_000) { hasText(SantaBossCopy.subtitleOwned) }
        settle()
        gameShot("entry-6-games-owned-$MODE_LIGHT")
        tapInto(a, PhoneGamesHubTags.SANTA)
        val x = JSONObject(js("JSON.stringify(document.getElementById('x').getBoundingClientRect())")!!.unquote())
        tapCss(x.getDouble("left") + x.getDouble("width") / 2, x.getDouble("top") + x.getDouble("height") / 2)
        backAt(a, PhoneGamesHubTags.SANTA)
        report("entry-close", "카드 '${SantaBossCopy.subtitleOwned}' → 다시 들어가 ✕ 손가락 → 게임 화면 · 세로")
    }

    /**
     * 〔입력 연결 검토 12-23〕 새 길 둘 다: 빠르게 두 번 눌러도 판은 하나 · 준비 화면에서 원이 바로 잡힘 · 뒤로 키 한 번에 들어온 화면(세로)으로 ·
     * 닫은 뒤 그 화면의 밀어 넘기기와 누르기가 그대로 된다.
     */
    @Test
    fun touchEntryEdges() {
        val a = signIn(MODE_LIGHT == "dark")
        followAppOrientation(a)
        tapNode(ShellTabTags.icon(AingTab.GAMES))
        doubleTapStickBack(a, PhoneGamesHubTags.SANTA, home = PhoneGamesHubTags.SANTA, label = "games")
        // 게임 화면이 그대로 산다: 줄을 밀면 넘어가고, 되밀어 칸을 누르면 그 게임이 열린다.
        val tile = PhoneGamesHubTags.tile("timing_bar")
        val still = left(tile)
        slideAcross(PhoneGamesHubTags.shelf(GamesHubGroup.solo), from = 0.8f, to = 0.35f)
        val moved = left(tile)
        assertTrue("닫은 뒤 게임 줄이 밀리지 않는다($still → $moved)", moved == null || moved < still!! - 60)
        slideAcross(PhoneGamesHubTags.shelf(GamesHubGroup.solo), from = 0.3f, to = 0.95f)
        tapNode(tile)
        compose.waitUntil(10_000) { !exists(PhoneGamesHubTags.SANTA) }
        report("after-games", "닫은 뒤 게임 줄 밀기 $still → $moved px · 칸 누르기 → 그 게임 열림")

        open(AingRoute.Shop)
        waitFor(ShopTags.tile(SANTA))
        settle()
        compose.onNodeWithTag(ShopTags.tile(SANTA), useUnmergedTree = true).performScrollTo()
        tapNode(ShopTags.tile(SANTA))
        doubleTapStickBack(a, ShopTags.SANTA_PLAY, home = ShopTags.SCREEN, label = "shop")
        compose.onNodeWithTag(ShopTags.tile(SANTA), useUnmergedTree = true).performScrollTo()
        tapNode(ShopTags.tile(SANTA))
        waitFor(ShopTags.SANTA_PLAY)
        report("after-shop", "닫은 뒤 상점 산타 칸 누르기 → [도전] 다시 나옴")
    }

    private fun doubleTapStickBack(a: AssembledStubApp, entry: String, home: String, label: String) {
        cachedGeometry = null
        tapInto(a, entry, times = 2)
        val pad = pad()
        val thumb = Fingers()
        thumb.press(LEFT, pad.at(0.0))
        waitPhase("play")
        js("window.__xg.god(true)")
        val x0 = st().getDouble("plx")
        thumb.slide(LEFT, pad.at(0.0), pad.at(1.0))
        Thread.sleep(500)
        val x1 = st().getDouble("plx")
        thumb.lift(LEFT)
        assertTrue("$label: 준비 화면에서 누른 손가락이 원을 못 쥐었다: $x0 → $x1", x1 > x0 + 30)
        injectKey(KeyEvent.KEYCODE_BACK)
        backAt(a, home)
        report("edges-$label", "빠르게 두 번 누름 → 판 하나 · 준비 화면에서 원 바로 잡힘 x ${x0.toInt()}→${x1.toInt()} · 뒤로 키 한 번 → 들어온 화면 · 세로")
    }

    private fun left(tag: String): Float? =
        compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull()?.positionInWindow?.x // 화면 밖으로 나가도 잘리지 않은 자리

    private fun slideAcross(tag: String, from: Float, to: Float) {
        val b = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val hand = Fingers()
        val start = b.left + b.width * from to b.top + b.height * 0.35f
        hand.press(LEFT, start)
        hand.slide(LEFT, start, b.left + b.width * to to start.second)
        hand.lift(LEFT)
        settle()
    }

    /**
     * 서버가 산타를 끄거나 행사가 끝나면 카드 · [도전]이 빈 자리 없이 사라지고, 다시 켜지면 돌아온다. 큰 글자 · 좁은 폭 화면도 이 시험으로 찍는다.
     */
    @Test
    fun entryFoldsWhenServerTurnsOff() {
        val a = signIn(MODE_LIGHT == "dark")
        gamesByFinger()
        gameShot("fold-1-on-$MODE_LIGHT")
        val solo = PhoneGamesHubTags.group(GamesHubGroup.solo)
        val card = compose.onNodeWithTag(PhoneGamesHubTags.SANTA, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val before = compose.onNodeWithTag(solo, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow.top
        fun refresh() {
            instrumentation.runOnMainSync { a.phone.me.refreshSantaBossState() }
            settle()
        }
        // 음성 대조(`-e foldControl keep`): 끄지 않고 같은 시험을 돌리면 여기서 실패해야 한다 — '사라짐'을 정말 재는지 본다.
        off = InstrumentationRegistry.getArguments().getString("foldControl") != "keep"
        refresh()
        assertTrue("꺼졌는데 카드가 남았다", !exists(PhoneGamesHubTags.SANTA))
        val after = compose.onNodeWithTag(solo, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow.top
        assertTrue("카드 자리가 비어 있다($before → $after)", before - after >= card.height - 1)
        gameShot("fold-2-off-$MODE_LIGHT")
        off = false
        refresh()
        waitFor(PhoneGamesHubTags.SANTA)

        open(AingRoute.Shop)
        waitFor(ShopTags.tile(SANTA))
        settle()
        compose.onNodeWithTag(ShopTags.tile(SANTA), useUnmergedTree = true).performScrollTo()
        tapNode(ShopTags.tile(SANTA))
        waitFor(ShopTags.SANTA_PLAY)
        settle()
        gameShot("fold-3-shop-on-$MODE_LIGHT")
        off = true
        refresh()
        assertTrue("꺼졌는데 상점 [도전]이 남았다", !exists(ShopTags.SANTA_PLAY))
        assertTrue("얻는 길 글은 남는다", hasText(SantaBossCopy.lockedHint))
        gameShot("fold-4-shop-off-$MODE_LIGHT")
        report("fold", "서버 끔 → 게임 화면 카드 · 상점 [도전] 사라짐(빈 자리 없음 $before → $after px) · 다시 켜면 돌아옴")
    }

    /** 상점을 한 번 지나(루비 숫자를 받는다) 게임 탭을 손가락으로 연다. 상태 표시줄 글자색도 앱처럼 모드를 따른다. */
    private fun gamesByFinger() {
        instrumentation.runOnMainSync {
            val w = compose.activity.window
            androidx.core.view.WindowCompat.getInsetsController(w, w.decorView).isAppearanceLightStatusBars = MODE_LIGHT != "dark"
        }
        open(AingRoute.Shop)
        waitFor(ShopTags.tile(SANTA))
        settle()
        injectKey(KeyEvent.KEYCODE_BACK) // 상점에서는 탭 막대가 숨는다 — 나와야 탭을 누를 수 있다
        waitFor(ShellTabTags.icon(AingTab.GAMES))
        tapNode(ShellTabTags.icon(AingTab.GAMES))
        waitFor(PhoneGamesHubTags.SANTA)
        settle()
    }

    /** 앱(MainActivity)과 같은 방향 코드로 이 화면을 돌린다. */
    private fun followAppOrientation(a: AssembledStubApp) = instrumentation.runOnMainSync {
        RummyOrientationDriver.install(a.phone.games, a.scope) {
            compose.activity.requestedOrientation = RummyOrientationDriver.activityOrientation(it, compose.activity.resources.configuration.smallestScreenWidthDp)
        }
    }

    /** 판 화면이 닫히고 [tag] 가 보이는 세로 화면으로 돌아왔다. */
    private fun backAt(a: AssembledStubApp, tag: String) {
        compose.waitUntil(10_000) { !a.phone.games.isSantaBossScreenVisible }
        waitFor(tag)
        waitOrientation(Configuration.ORIENTATION_PORTRAIT)
        cachedGeometry = null
        settle()
        assertTrue("판 화면이 남아 있다", !exists(SantaBossTags.SCREEN))
    }

    private data class Round(val outcome: String, val line: String)

    /**
     * 〔12-23 대표 "보스가 페이즈 바뀌면서 잠시 멈춰있을때 너무 무방비로 연타맞기 좋아"〕 단계가 바뀌며 산타가 멈춘 동안 방패가 있어 연타해도 기운이 안 준다.
     * 방패가 걷히면 산타가 바로 움직이고, 다시 맞으면 준다. 단계 바뀜 두 번(1→2 · 2→3)을 손가락으로 던져 넘긴다. 시험 값: 무적.
     */
    @Test
    fun touchPhaseShield() {
        enterGame(dark = MODE_DARK == "dark", mode = MODE_DARK)
        tapUi("start")
        waitPhase("play")
        js("window.__xg.god(true)")
        val pad = pad()
        val hand = Fingers()
        hand.press(LEFT, pad.at(0.0))
        // 산타 밑으로 밀며 쉬지 않고 던진다(한 걸음 = 누르고 떼기 한 번).
        fun step(s: JSONObject) {
            hand.move(LEFT, pad.at(((s.getDouble("bx") - s.getDouble("plx")) / 36).coerceIn(-1.0, 1.0)))
            hand.press(RIGHT, pad.throwPoint)
            Thread.sleep(30)
            hand.lift(RIGHT)
            Thread.sleep(30)
        }
        for (next in 2..3) {
            val until = SystemClock.uptimeMillis() + 90_000
            var s = st()
            while (s.getInt("ph") < next && SystemClock.uptimeMillis() < until) {
                step(s)
                s = st()
            }
            assertEquals("단계 $next 로 안 넘어갔다", next, s.getInt("ph"))
            val hp0 = s.getInt("hp")
            val shots0 = stats().getInt("shots")
            val held = mutableListOf<JSONObject>()
            while (s.getDouble("rage") > 0) {
                held += s
                step(s)
                if (held.size == 5) gameShot("touch-shield-ph$next-$MODE_DARK")
                s = st()
            }
            val hpHeld = held.map { it.getInt("hp") }.distinct()
            val shotsHeld = stats().getInt("shots") - shots0
            val stood = held.first().getDouble("bx")
            // 방패가 걷힌 뒤 — 0.7초 안에 움직이거나 공격한다.
            val clk0 = s.getDouble("clk")
            var awake = false
            while (!awake && s.getDouble("clk") - clk0 < 0.7) {
                awake = abs(s.getDouble("bx") - stood) > 4 || s.getJSONArray("pats").length() > 0
                s = st()
            }
            val again = SystemClock.uptimeMillis() + 30_000
            while (s.getInt("hp") >= hp0 && SystemClock.uptimeMillis() < again) {
                step(s)
                s = st()
            }
            report(
                "shield-ph$next",
                "단계 $next: 멈춘 동안(${"%.1f".format(held.first().getDouble("rage"))}초 남았을 때부터 ${held.size}번 봄) 눈덩이 ${shotsHeld}개 던짐 → 산타 기운 $hp0 그대로 $hpHeld · " +
                    "방패 ${held.all { it.getDouble("shield") > 0 }} · 걷힌 뒤 바로 움직임 $awake · 다시 맞아 ${s.getInt("hp")}",
            )
            assertTrue("멈춘 동안을 못 봤다: ${held.size}", held.size >= 4 && shotsHeld >= 3)
            assertTrue("멈춘 동안 방패가 없다", held.all { it.getDouble("shield") > 0 })
            assertEquals("멈춘 동안 맞아 기운이 줄었다", listOf(hp0), hpHeld)
            assertTrue("방패가 걷혔는데 가만히 있다", awake)
            assertTrue("방패가 걷힌 뒤에도 안 맞는다", s.getInt("hp") < hp0)
        }
        hand.liftAll()
    }

    /**
     * 한 판: 왼손 = 조작 원, 오른손 = [던지기]. [fire] 면 날아오는 것을 피해 산타 밑으로 가며 던지고, 아니면 던지지 않고 산타 밑에 선다(지는 판).
     * 어디로 갈지(눈과 판단)만 웹 상태로 셈하고, 움직이고 던지는 것은 모두 손가락이다. 4초마다 사진. 끝 = capture/won/lost.
     */
    private fun playRound(label: String, fire: Boolean, timeoutMs: Long, onEnd: ((lastAliveAt: Long) -> Unit)? = null): Round {
        js(PLAN_SCRIPT)
        val pad = pad()
        val hand = Fingers()
        val begin = SystemClock.uptimeMillis()
        var lastShot = begin
        var frame = 0
        var throws = 0
        var loop = 0
        var push = 0.0
        var lastAlive = begin // 판이 아직 살아 있던 것을 마지막으로 본 때
        hand.press(LEFT, pad.at(0.0))
        while (SystemClock.uptimeMillis() - begin < timeoutMs) {
            val askedAt = SystemClock.uptimeMillis()
            val s = JSONObject(js("JSON.stringify(window.__plan(${pad.top},$fire))")!!.unquote())
            val phase = s.getString("phase")
            if (phase == "capture" || phase == "won" || phase == "lost") {
                hand.liftAll()
                onEnd?.invoke(lastAlive)
                break
            }
            lastAlive = askedAt
            // 엄지는 한 번에 확 꺾이지 않는다 — 한 걸음에 0.45 까지만 옮긴다.
            val gap = s.getDouble("to") - s.getDouble("plx")
            val want = if (abs(gap) < 8) 0.0 else (gap / 36).coerceIn(-1.0, 1.0)
            push += (want - push).coerceIn(-0.45, 0.45)
            hand.move(LEFT, pad.at(push))
            if (fire && loop % 3 == 0 && abs(s.getDouble("bx") - s.getDouble("plx")) < 90) {
                hand.press(RIGHT, pad.throwPoint)
                Thread.sleep(35)
                hand.lift(RIGHT)
                throws += 1
            }
            loop += 1
            if (SystemClock.uptimeMillis() - lastShot > 4_000) {
                lastShot = SystemClock.uptimeMillis()
                frame += 1
                gameShot("touch-round$label-${"%02d".format(frame)}-$MODE_DARK")
            }
            Thread.sleep(30)
        }
        hand.liftAll()
        // 잡는 장면(capture)은 2.8초 뒤 won 이 된다.
        waitUntilJs(15_000, "(function(){var p=window.__xg.st().phase;return p==='won'||p==='lost'||p==='play';})()")
        val s = st()
        val st = stats()
        val outcome = s.getString("phase")
        val secs = (SystemClock.uptimeMillis() - begin) / 1000
        return Round(
            outcome = outcome,
            line = "판 $label: 결과 $outcome · ${secs}초 · 던지기 누름 ${throws}번 · 눈덩이 ${st.getInt("shots")}개 중 ${st.getInt("hits")}개 맞힘 · " +
                "산타 기운 ${s.getInt("hp")}/${s.getInt("max")} · 남은 하트 ${s.getInt("hearts")}",
        )
    }

    /** 끝난 화면의 단추 — 끝난 뒤 0.9초는 누름을 안 받는다(실수 방지). */
    private fun tapUiAfterEnd(key: String) {
        Thread.sleep(1_200)
        tapUi(key)
    }

    /** 웹이 그린 단추 자리(__xg.ui().geo — 판 좌표 [x,y,w,h]) 가운데를 손가락으로. */
    private fun tapUi(key: String) {
        val r = ui().getJSONObject("geo").getJSONArray(key)
        val p = webPoint(r.getDouble(0) + r.getDouble(2) / 2, r.getDouble(1) + r.getDouble(3) / 2, overlay = true)
        tapScreen(p.first, p.second)
    }

    private fun waitCleared() =
        waitUntilJs(30_000, "(function(){var c=window.__xg.clr();return window.__xg.st().phase==='won'&&!!c&&c.status==='ok';})()")

    // ------------------------------------------------------------------ 들어가기(진짜 터치로 [도전])

    private fun enterGame(dark: Boolean, mode: String): AssembledStubApp {
        val a = signIn(dark) // 앱처럼 세로에서 로그인한다(작은 화면을 눕히면 키보드가 단추를 가린다)
        instrumentation.runOnMainSync { compose.activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE }
        waitOrientation(Configuration.ORIENTATION_LANDSCAPE)
        open(AingRoute.Me)
        compose.waitUntil(20_000) { hasText("미션") }
        settle()
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performScrollTo().performClick()
        waitFor(EventMissionTags.SANTA_PLAY)
        settle()
        tapChallenge(a)
        assertEquals(
            "게임 캔버스가 웹뷰 안에 다 보인다",
            "true",
            js("(function(){var r=document.getElementById('c').getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight+1&&r.left>=0&&r.right<=innerWidth+1;})()"),
        )
        report("enter", "[도전] 손가락 → 판 화면(가로) · $mode")
        return a
    }

    /** [도전] — 화면 좌표에 손가락 → 판 화면 · 가로 답 · 첫 화면. */
    private fun tapChallenge(a: AssembledStubApp) = tapInto(a, EventMissionTags.SANTA_PLAY)

    /** 화면에 보이는 것의 가운데를 손가락으로 누른다(화면 좌표). */
    private fun tapNode(tag: String, times: Int = 1) {
        waitFor(tag)
        settle()
        val b = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        val win = IntArray(2).also { loc -> instrumentation.runOnMainSync { compose.activity.window.decorView.getLocationOnScreen(loc) } }
        repeat(times) {
            if (it > 0) Thread.sleep(70)
            tapScreen(win[0] + b.center.x, win[1] + b.center.y)
        }
    }

    private fun tapInto(a: AssembledStubApp, tag: String, times: Int = 1) {
        tapNode(tag, times)
        waitFor(SantaBossTags.SCREEN)
        compose.waitUntil(10_000) { a.phone.games.rummyInterfaceOrientation == GamesRummyInterfaceOrientation.landscape }
        waitPhase("ready")
        // 사람은 첫 화면(시작 단추)을 본 뒤에 누른다. 웹 상태가 ready 여도 웹뷰가 첫 장을 그리기 전의 손가락은 페이지에 닿지 않는다
        // (12-22 실측 — 다시 연 화면이 그려지기 0.5초쯤 전에 누른 시작이 버려졌다 · 영상으로 확인). 그림이 30장 돈 뒤 사람 반응 시간만큼 기다린다.
        js("(function(){window.__fr=0;(function f(){window.__fr++;if(window.__fr<600)requestAnimationFrame(f);})();})()")
        waitUntilJs(10_000, "window.__fr>=30")
        Thread.sleep(700)
    }

    private fun injectKey(code: Int) {
        val now = SystemClock.uptimeMillis()
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            val e = KeyEvent(now, now, action, code, 0, 0, android.view.KeyCharacterMap.VIRTUAL_KEYBOARD, 0, 0, InputDevice.SOURCE_KEYBOARD)
            assertTrue("키를 넣지 못했다($code)", instrumentation.uiAutomation.injectInputEvent(e, true))
        }
    }

    private fun waitLifecycle(timeoutMs: Long, ok: (androidx.lifecycle.Lifecycle.State) -> Boolean): Boolean {
        val until = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < until) {
            var state = androidx.lifecycle.Lifecycle.State.INITIALIZED
            instrumentation.runOnMainSync { state = compose.activity.lifecycle.currentState }
            if (ok(state)) return true
            Thread.sleep(150)
        }
        return false
    }

    // ------------------------------------------------------------------ 손가락

    // 손가락 = 도구 종류 FINGER(진짜 화면 · `adb shell input` 과 같다). 12-22 실측: 종류를 안 주면(UNKNOWN) 페이지 pointerType 이 빈 글이고,
    // 그 손가락을 댄 채 FINGER 손가락을 더하면 웹뷰가 첫 손가락을 취소(pointercancel)하고 둘째 손가락은 버린다 — 시험 틀의 잘못이지 게임 잘못이 아니다.
    private fun touch(action: Int, p: Pair<Float, Float>, downTime: Long) = touchN(action, listOf(LEFT to p), downTime)

    /** 화면에 댄 손가락들(번호 → 자리). 하나가 움직이거나 떼어져도 나머지는 댄 채로 있다 — 사람 두 손과 같다. */
    private inner class Fingers {
        private val down = mutableListOf<Pair<Int, Pair<Float, Float>>>()
        private var downTime = 0L

        init {
            fingers += this
        }

        fun press(id: Int, p: Pair<Float, Float>) {
            if (down.isEmpty()) downTime = SystemClock.uptimeMillis()
            down += id to p
            val index = down.lastIndex
            send(if (index == 0) MotionEvent.ACTION_DOWN else MotionEvent.ACTION_POINTER_DOWN or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT))
        }

        fun move(id: Int, p: Pair<Float, Float>) {
            down[indexOf(id)] = id to p
            send(MotionEvent.ACTION_MOVE)
        }

        fun slide(id: Int, from: Pair<Float, Float>, to: Pair<Float, Float>, steps: Int = 10, stepMs: Long = 20) {
            for (i in 1..steps) {
                Thread.sleep(stepMs)
                move(id, (from.first + (to.first - from.first) * i / steps) to (from.second + (to.second - from.second) * i / steps))
            }
        }

        fun lift(id: Int) {
            val index = indexOf(id)
            send(if (down.size == 1) MotionEvent.ACTION_UP else MotionEvent.ACTION_POINTER_UP or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT))
            down.removeAt(index)
        }

        fun liftAll() {
            while (down.isNotEmpty()) lift(down.last().first)
        }

        private fun indexOf(id: Int): Int = down.indexOfFirst { it.first == id }.also { check(it >= 0) { "대지 않은 손가락 $id" } }

        private fun send(action: Int) = touchN(action, down, downTime)
    }

    private fun touchN(action: Int, points: List<Pair<Int, Pair<Float, Float>>>, downTime: Long) {
        val props = Array(points.size) { i -> MotionEvent.PointerProperties().apply { id = points[i].first; toolType = MotionEvent.TOOL_TYPE_FINGER } }
        val coords = points.map { (_, p) -> MotionEvent.PointerCoords().apply { x = p.first; y = p.second; pressure = 1f; size = 1f } }.toTypedArray()
        val e = MotionEvent.obtain(downTime, SystemClock.uptimeMillis(), action, points.size, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
        assertTrue("터치를 넣지 못했다($action · 손가락 ${points.size})", instrumentation.uiAutomation.injectInputEvent(e, true))
        e.recycle()
    }

    private fun tapScreen(x: Float, y: Float) {
        val down = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, x to y, down)
        Thread.sleep(40)
        touch(MotionEvent.ACTION_UP, x to y, down)
    }

    /** 판 안의 자리(게임 좌표 800×450)를 손가락으로. */
    private fun tapField(gx: Double, gy: Double) {
        val p = field(gx, gy)
        tapScreen(p.first, p.second)
    }

    private fun field(gx: Double, gy: Double): Pair<Float, Float> = webPoint(gx, gy, overlay = false)

    private fun tapCss(cx: Double, cy: Double) {
        val g = geometry()
        tapScreen((g.webX + cx * g.dpr).toFloat(), (g.webY + cy * g.dpr).toFloat())
    }

    /** 시스템이 '뒤로'로 읽는 양옆 폭(dp) — 원을 얼마나 띄워야 하는지의 근거. */
    private fun systemGestureInsetsDp(): String {
        var out = ""
        instrumentation.runOnMainSync {
            val v = compose.activity.window.decorView
            val d = v.resources.displayMetrics.density
            val i = androidx.core.view.ViewCompat.getRootWindowInsets(v)?.getInsets(androidx.core.view.WindowInsetsCompat.Type.systemGestures())
            out = "'뒤로' 폭 왼쪽 ${((i?.left ?: 0) / d).toInt()}dp · 오른쪽 ${((i?.right ?: 0) / d).toInt()}dp · 아래 ${((i?.bottom ?: 0) / d).toInt()}dp"
        }
        return out
    }

    private fun displayRotation(): Int {
        var r = -1
        @Suppress("DEPRECATION")
        instrumentation.runOnMainSync { r = compose.activity.windowManager.defaultDisplay.rotation }
        return r
    }

    private data class Geometry(val webX: Int, val webY: Int, val dpr: Double)

    private var cachedGeometry: Geometry? = null

    /** 웹뷰의 화면 자리 + devicePixelRatio(CSS px → 화면 픽셀). */
    private fun geometry(): Geometry {
        cachedGeometry?.let { return it }
        val loc = IntArray(2)
        instrumentation.runOnMainSync { webView()!!.getLocationOnScreen(loc) }
        return Geometry(loc[0], loc[1], js("devicePixelRatio")!!.toDouble()).also {
            cachedGeometry = it
            report("geometry", "웹뷰 화면 자리 (${loc[0]},${loc[1]}) · 배율 ${it.dpr}")
        }
    }

    private fun cssToScreen(cx: Double, cy: Double): Pair<Float, Float> {
        val g = geometry()
        return (g.webX + cx * g.dpr).toFloat() to (g.webY + cy * g.dpr).toFloat()
    }

    /** 게임 좌표 → 화면 픽셀. 셈은 웹이 한다(`__xg.at`). [overlay] = 시작 · 결과 겹화면의 단추 자리. */
    private fun webPoint(gx: Double, gy: Double, overlay: Boolean): Pair<Float, Float> {
        val p = JSONObject(js("JSON.stringify({p:window.__xg.at($gx,$gy,$overlay)})")!!.unquote()).getJSONArray("p")
        return cssToScreen(p.getDouble(0), p.getDouble(1))
    }

    /** 조작 원과 던지기 자리(CSS px) · 최고 속도(게임 칸/초). */
    private inner class Pad(val x: Double, val y: Double, val r: Double, val throwX: Double, val throwY: Double, val throwR: Double, val hitR: Double, val top: Double) {
        /** 버튼을 비켜 간 거리 — 눌리는 자리(보이는 버튼보다 넓다) 바로 밖. */
        val offButton: Double get() = maxOf(throwR * 1.8, hitR + 6)
        /** 원 가운데에서 가로로 반지름의 [push] 배, 세로로 [dy] 배 떨어진 화면 자리. */
        fun at(push: Double, dy: Double = 0.0): Pair<Float, Float> = cssToScreen(x + r * push, y + r * dy)
        val throwPoint: Pair<Float, Float> get() = cssToScreen(throwX, throwY)
    }

    private fun pad(): Pad {
        val t = touchState()
        val k = t.getJSONObject("stick")
        val b = t.getJSONArray("skill")
        return Pad(k.getDouble("x"), k.getDouble("y"), k.getDouble("r"), b.getDouble(0), b.getDouble(1), b.getDouble(2), t.optDouble("throwR", b.getDouble(2)), t.getDouble("spd"))
    }

    // ------------------------------------------------------------------ 웹 읽기(눈)

    private fun touchState(): JSONObject = JSONObject(js("JSON.stringify(window.__xg.touch())")!!.unquote())

    /** 지금 캐릭터 속도(게임 칸/초 · 왼쪽이 음수). */
    private fun vx(): Double = touchState().getDouble("vx")

    private fun st(): JSONObject = JSONObject(js("JSON.stringify(window.__xg.st())")!!.unquote())

    /** 페이지가 받는 pointer 이벤트를 센다(한 번만 붙이고, 부를 때마다 0부터). */
    private fun recordPointerEvents() {
        js(
            "(function(){window.__pe=[];if(window.__peOn)return;window.__peOn=1;['pointerdown','pointermove','pointerup','pointercancel'].forEach(function(t){" +
                "document.addEventListener(t,function(e){window.__pe.push(t.slice(7)+'#'+e.pointerId+'/'+e.pointerType+'/b'+e.buttons);},true);});})()",
        )
    }

    private fun pointerEventSummary(): String =
        js("(function(){var c={};(window.__pe||[]).forEach(function(k){c[k]=(c[k]||0)+1;});return Object.keys(c).map(function(k){return k+'×'+c[k];}).join(' ');})()")
            ?.unquote() ?: ""

    private fun ui(): JSONObject = JSONObject(js("JSON.stringify(window.__xg.ui())")!!.unquote())

    private fun stats(): JSONObject = JSONObject(js("JSON.stringify(window.__xg.stats())")!!.unquote())

    private fun String.unquote(): String = JSONObject("{\"v\":$this}").getString("v")

    private fun webView(): WebView? {
        fun find(v: View): WebView? = when (v) {
            is WebView -> v
            is ViewGroup -> (0 until v.childCount).firstNotNullOfOrNull { find(v.getChildAt(it)) }
            else -> null
        }
        return find(compose.activity.window.decorView)
    }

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
            compose.waitForIdle()
            if (js(script) == "true") return
            Thread.sleep(150)
        }
        throw AssertionError("웹 상태가 오지 않았다: $script → ${js("JSON.stringify({s:window.__xg.st().phase,m:window.__xg.msg(),c:window.__xg.clr()})")}")
    }

    private fun waitPhase(phase: String) = waitUntilJs(30_000, "(function(){return !!window.__xg&&window.__xg.st().phase==='$phase';})()")

    // ------------------------------------------------------------------ 기록

    private fun report(key: String, line: String) {
        println("AINGCHECK-TOUCH $key | $line")
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "touch-results.txt").appendText("$key | $line\n")
    }

    private fun gameShot(name: String) {
        instrumentation.runOnMainSync { webView()?.invalidate() }
        compose.waitForIdle()
        val bitmap = instrumentation.uiAutomation.takeScreenshot() ?: return
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "santa-$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    // ------------------------------------------------------------------ 조립(SantaBossDeviceTest 와 같은 스텁)

    private fun state(extra: String = ""): String =
        """{"status":"ok","key":"xmas2026_santa","state":"open","off":$off,"character_id":"$SANTA","starts_at":"2026-12-22T18:00:00+09:00",""" +
            """"ends_at":"2027-01-07T00:00:00+09:00","owned":$owned,"tries":$tries,"needs_update":false,"min_protocol":15,""" +
            """"server_now":"2026-12-23T10:11:12.345+09:00"$extra}"""

    private fun routes(): (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            "achievements_status" -> 200 to SantaBossDeviceTest.STATUS
            "shop_state" -> 200 to SantaBossDeviceTest.shop(owned)
            "event_boss_state" -> 200 to state()
            "event_boss_start" -> {
                tries += 1
                200 to state(""","token":"$TOKEN","expires_at":"2026-12-23T10:41:12+09:00"""")
            }
            "event_boss_clear" -> {
                owned = true
                200 to state(""","claimed_now":[{"key":"xmas2026_santa","character_id":"$SANTA"}]""")
            }
            else -> null
        }
    }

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

    private fun waitOrientation(want: Int) {
        repeat(150) {
            instrumentation.waitForIdleSync()
            if (compose.activity.resources.configuration.orientation == want) return
            Thread.sleep(100)
        }
        throw AssertionError("방향이 $want 로 돌지 않았다")
    }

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

    private companion object {
        const val SANTA = SantaBossDeviceTest.SANTA
        const val TOKEN = SantaBossDeviceTest.TOKEN
        /** 조작 시험은 밝은 모드, 판 시험은 어두운 모드가 기본. `-e dark true|false` 를 주면 두 시험 모두 그 모드로 돈다. */
        private val askedDark = InstrumentationRegistry.getArguments().getString("dark")
        val MODE_LIGHT = if (askedDark == "true") "dark" else "light"
        val MODE_DARK = if (askedDark == "false") "light" else "dark"

        /** 손가락 번호 — 왼손(조작 원) · 오른손(던지기). */
        const val LEFT = 0
        const val RIGHT = 1

        /**
         * 사람의 눈과 판단 대신: 어디로 갈지(to)만 정한다 — 움직이지는 않는다. 날아오는 것(ebs)과 사탕 기둥 경고(warn)가 1.2초 안에 닿을 자리를 피하고,
         * 그 가운데 산타 밑에 가까운 곳을 고른다. fire 가 거짓이면 피하지 않고 산타 밑. (버그 개선 stick-1223/play.js 의 셈을 옮김)
         */
        const val PLAN_SCRIPT =
            "(function(){window.__plan=function(spd,fire){var o=__xg.st(),plx=o.plx,best=Math.max(40,Math.min(760,o.bx)),bv=1e9;" +
                "if(fire)for(var x=30;x<=770;x+=20){var c=Math.abs(x-plx)*.02+(o.shield>0?0:Math.abs(x-o.bx)*.12);" +
                "o.warn.forEach(function(l){if(Math.abs(l*80+40-x)<66)c+=300;});" +
                "o.ebs.forEach(function(b){for(var t=0;t<=1.2;t+=.05){var T=t+.03,y=b[1]+b[3]*T+b[4]*T*T/2,px=plx+Math.sign(x-plx)*Math.min(Math.abs(x-plx),spd*t)," +
                "lo=b[5]==='cane'?y+30:y,hi=b[5]==='cane'?y-30:y;" +
                "if(lo>328&&hi<404){if(Math.abs(b[0]+b[2]*T-px)<b[6]+8){c+=(b[5]==='cane'?300:200)*(1.4-t);break;}}else if(b[3]>0&&hi>=404)break;}});" +
                "if(c<bv){bv=c;best=x;}}" +
                "return {phase:o.phase,plx:plx,bx:o.bx,to:best};};return 1;})()"
    }
}
