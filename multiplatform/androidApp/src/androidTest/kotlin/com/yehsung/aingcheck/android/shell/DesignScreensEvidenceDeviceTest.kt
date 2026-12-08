// 새 디자인 기준점 증거(에뮬레이터, HANDOFF §0-1): **조립된 셸**(AssemblyDeviceTest 와 같은 스텁 앱 한 벌 — 운영 서버 안 씀)로
// 로그인 화면 → 로그인 → 탭 다섯(지금 · 메시지 · 순위 · 게임 고르기 · 나) → 설정을 밝음 · 어두움으로 찍는다.
// v14-pre-design(디자인 전)과 단계마다 같은 시험으로 찍어 '기능 탓 / 디자인 탓'을 가른다. 찍기는 UiAutomation.takeScreenshot(화면 전체).
// PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다(TabBarEvidenceDeviceTest 와 같은 절차 — am instrument 로 돌린다).
// 판정은 하지 않는다(그림만) — 화면이 섰는지만 표식으로 기다린다.
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class DesignScreensEvidenceDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test fun light() = screens(dark = false)
    @Test fun dark() = screens(dark = true)

    private fun screens(dark: Boolean) {
        val mode = if (dark) "dark" else "light"
        val label = System.getProperty("aingcheck.evidence.label") ?: InstrumentationRegistry.getArguments().getString("label") ?: "shot"
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true)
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
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        settle()
        shot("$label-login-$mode")
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(ShellTabTags.BAR) && exists(NowTags.SCREEN) }
        settle(2_000)
        for (tab in AingTab.entries) {
            compose.onNodeWithTag(ShellTabTags.icon(tab), useUnmergedTree = true).performClick()
            settle(1_500)
            shot("$label-tab-${tab.name.lowercase()}-$mode")
        }
        a.requests.trySend(RouteRequest(AingRoute.Settings))
        settle(1_500)
        shot("$label-settings-$mode")
        // 〔새 디자인 2단계 나 탭 안쪽〕 하위 머리줄(C12)이 상태 막대와 겹치지 않는지 — 골든은 본문만 그려 머리를 못 본다.
        for ((name, route) in listOf("shop" to AingRoute.Shop, "feedback" to AingRoute.Feedback(null))) {
            a.requests.trySend(RouteRequest(route))
            settle(1_500)
            shot("$label-$name-$mode")
        }
    }

    private fun settle(ms: Long = 800) {
        compose.waitForIdle()
        Thread.sleep(ms)
        compose.waitForIdle()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }
}
