// 원본: 없음 — 언덕 드라이브 안드로이드 화면 증거(에뮬레이터 · 창 없음). 설계서 SPEC-v0.1 §5.3 · 지시 A 체크리스트(시작 · 달리는 중 · 결과 PNG).
//
// 조립 셸(AingShell — 진짜 라우트 · 허브 · 화면)을 기기 스텁 서버(망 0)로 띄워 로그인 → 딥링크 `games/hill` → 시작 카드 → 가속 페달을
// **실제 손가락 입력**으로 누른 채 4초 → [일시정지] → [그만두기] → 결과 카드. 장면마다 로그 표식(HillEvidence: SHOT <이름>)을 찍고 잠시 멈춘다 —
// 호스트가 그 표식을 보고 `adb exec-out screencap -p` 로 찍는다(멈춘 동안 시험 시계를 안 밀어서 판이 그대로다). 기기 안 사진(uiAutomation)도 함께 남긴다.
// 운영 서버 · 운영 DB 를 건드리지 않는다(스텁 서버 · 가짜 이름).
package com.yehsung.aingcheck.android.screens.games.minigame

import android.graphics.Bitmap
import android.os.SystemClock
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingMiniGame
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class HillEvidenceDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null
    private var tokens = 0

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    /** 미니게임 스텁: 토큰 · 제출 · 오늘 순위(가짜 이름 셋 — 'm' 단위가 순위 줄에 보이게) · 공개. */
    private fun routes(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        "minigame_start_round" -> 200 to """{"status":"ok","token":"t${++tokens}"}"""
        // 제출한 거리를 그대로 최고로 돌려준다(머리 줄 '최고 N m' 이 결과 카드와 같은 수로 선다).
        "minigame_submit_score" -> 200 to """{"status":"ok","best_score":${call.field("p_score") ?: "0"},"plays":1,"improved":true}"""
        "minigame_board" -> 200 to """[{"user_id":"u-evidence-1","display_name":"지윤","best_score":2871},""" +
            """{"user_id":"u-evidence-2","display_name":"민서","best_score":2410},{"user_id":"u-evidence-3","display_name":"하준","best_score":1560}]"""
        "minigame_yesterday_winner" -> 200 to "[]"
        else -> if (call.path == "/rest/v1/profiles" && call.method == "GET") 200 to """[{"minigame_public":true}]""" else null
    }

    @Test
    fun startRunningResultThroughTheShell() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes)
        app = a
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(NowTags.SCREEN) }

        // 딥링크 games/hill → 라우트 → 허브 → 언덕 화면(페달 줄).
        a.requests.trySend(RouteRequest(AingRoute.MiniGame(AingMiniGame.HILL), accept = false))
        compose.waitUntil(20_000) { exists(HillPedalTags.GAS) && exists(MiniGameScreenTags.CANVAS) }
        val hub = a.phone.games.miniGames
        compose.waitUntil(20_000) { hub.roundToken != null }
        compose.waitForIdle()
        SystemClock.sleep(1_500) // 순위 · 아잉 그림이 들어올 틈
        compose.waitForIdle()
        val c = requireNotNull(hub.controller)
        assertEquals(MiniGameKind.hill, c.kind)
        assertEquals(HillGame.Phase.Ready, c.hill.phase)
        shot("start")

        // 가속 페달을 손가락으로 누른 채 4초(시험 시계로 240프레임).
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        repeat(240) {
            compose.mainClock.advanceTimeByFrame()
            if (it % 30 == 0) SystemClock.sleep(5)
        }
        instrumentation.runOnMainSync {
            assertEquals("가속 누름이 판을 켜지 않았다", HillGame.Phase.Running, c.hill.phase)
            assertTrue("누른 채인데 가속이 엔진에 없다", c.hill.gasHeld)
            assertTrue("4초를 달렸는데 거리가 0 이다", c.score > 0)
        }
        shot("running")

        // 손을 떼고 [일시정지] → [그만두기] = 그 거리로 확정 → 결과 카드.
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        repeat(3) { compose.mainClock.advanceTimeByFrame() }
        compose.onNodeWithTag(MiniGameScreenTags.PAUSE).performSemanticsAction(SemanticsActions.OnClick)
        repeat(3) { compose.mainClock.advanceTimeByFrame() }
        compose.onNodeWithTag(MiniGameScreenTags.QUIT).performSemanticsAction(SemanticsActions.OnClick)
        repeat(30) { compose.mainClock.advanceTimeByFrame() }
        SystemClock.sleep(1_000)
        repeat(3) { compose.mainClock.advanceTimeByFrame() }
        instrumentation.runOnMainSync {
            assertEquals("[그만두기] 가 결과로 가지 않았다", HillGame.Phase.Result, c.hill.phase)
            assertFalse("결과에 페달이 밟힌 채 남았다", c.hill.gasHeld || c.hill.brakeHeld)
        }
        shot("result")
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** 기기 안 사진을 남기고, 호스트 screencap 용 표식을 찍은 뒤 잠시 멈춘다(그동안 시험 시계를 안 민다 — 화면이 그대로다). */
    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "hill-$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        Log.i(TAG, "SHOT $name")
        SystemClock.sleep(HOLD_MS)
    }

    private companion object {
        const val TAG = "HillEvidence"
        const val HOLD_MS = 6_000L
    }
}
