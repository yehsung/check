// 〔판 14 · A04 · 대표 #d_L1GVZpIsbMRG "넘기는 네 장으로 넣기"〕 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 조립 셸을 잇고,
// 이 기기에서 방금 가입한 계정(첫 안내 표)이 로그인하면 탭 **앞**에 넘기는 네 장이 서는지 찍는다 — [다음] · 손가락으로 넘기기 · 시스템 뒤로(앞 장) ·
// 마지막 장 [알림 켜기] · [나중에] · 첫 장 [건너뛰기] → 탭 · 표가 지워진다. 이미 있던 계정(표 없음)은 곧바로 탭(안내를 한 번도 그리지 않는다).
// 그림은 알림 켜기 설명 시트와 같은 공급(settingscommon.LocalScreenArt 기본 = 앱 리소스). 밝은 · 어두운 모드는 색만 다르다(#r_HxsSbcUerv2o).
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuideTags
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuideText
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class FirstRunGuideDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    /** 네 장 · 넘기기 세 길 · 뒤로 · [나중에] → 탭(밝은 모드 그림 넷). */
    @Test
    fun newAccountSeesFourPagesBeforeTheTabs() {
        val a = signIn(dark = false, newAccount = true)
        waitFor(FirstRunGuideTags.SCREEN)
        assertFalse("안내 동안 탭 막대가 없다", exists("tab-bar"))
        settle()
        assertPage(0)
        assertTrue(exists(FirstRunGuideTags.SKIP))
        shot("a04-1")
        compose.onNodeWithTag(FirstRunGuideTags.NEXT).performClick()
        settle()
        assertPage(1)
        shot("a04-2")
        // 손가락으로 넘겨도 된다.
        compose.onNodeWithTag(FirstRunGuideTags.PAGER).performTouchInput { swipeLeft() }
        settle()
        assertPage(2)
        shot("a04-3")
        compose.onNodeWithTag(FirstRunGuideTags.NEXT).performClick()
        settle()
        assertPage(3)
        assertFalse("마지막 장은 [건너뛰기] 대신 아래 [나중에]", exists(FirstRunGuideTags.SKIP))
        assertFalse(exists(FirstRunGuideTags.NEXT))
        assertTrue(exists(FirstRunGuideTags.ALLOW) && exists(FirstRunGuideTags.LATER))
        shot("a04-4")
        // 시스템 뒤로 = 앞 장(앱을 닫지 않는다).
        instrumentation.runOnMainSync { compose.activity.onBackPressedDispatcher.onBackPressed() }
        settle()
        assertPage(2)
        compose.onNodeWithTag(FirstRunGuideTags.NEXT).performClick()
        settle()
        compose.onNodeWithTag(FirstRunGuideTags.LATER).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        assertFalse(exists(FirstRunGuideTags.SCREEN))
        assertFalse("끝냈으면 표를 지운다(다시 안 뜬다)", a.phone.session.firstRunGuide.isPending(StubPeople.ME))
    }

    /** 대표 상시 규칙 #r_HxsSbcUerv2o — 어두운 모드도 같은 자리 · 같은 글. 마지막 장 [알림 켜기] → 탭. */
    @Test
    fun sameLayoutInDarkAndAllowEndsTheGuide() {
        val a = signIn(dark = true, newAccount = true)
        waitFor(FirstRunGuideTags.SCREEN)
        repeat(4) { i ->
            settle()
            assertPage(i)
            shot("a04-dark-${i + 1}")
            if (i < 3) compose.onNodeWithTag(FirstRunGuideTags.NEXT).performClick()
        }
        compose.onNodeWithTag(FirstRunGuideTags.ALLOW).performClick()
        waitFor("tab-bar")
        assertFalse(a.phone.session.firstRunGuide.isPending(StubPeople.ME))
    }

    /** 첫 장 [건너뛰기] → 곧바로 탭 · 표가 지워진다. */
    @Test
    fun skipGoesStraightToTheTabs() {
        val a = signIn(dark = false, newAccount = true)
        waitFor(FirstRunGuideTags.SCREEN)
        settle()
        compose.onNodeWithTag(FirstRunGuideTags.SKIP).performClick()
        waitFor("tab-bar")
        assertFalse(exists(FirstRunGuideTags.SCREEN))
        assertFalse(a.phone.session.firstRunGuide.isPending(StubPeople.ME))
    }

    /** 이미 있던 계정(이 기기에서 가입하지 않음) — 안내를 한 번도 그리지 않는다(대표 카드: 이미 쓰던 사람은 보지 않는다). */
    @Test
    fun existingAccountNeverSeesTheGuide() {
        signIn(dark = false, newAccount = false)
        var sawGuide = false
        compose.waitUntil(20_000) {
            sawGuide = sawGuide || exists(FirstRunGuideTags.SCREEN)
            exists("tab-bar")
        }
        waitFor(NowTags.SCREEN)
        settle()
        assertFalse(sawGuide || exists(FirstRunGuideTags.SCREEN))
    }

    // ---------------------------------------------------------------- 조립

    private fun signIn(dark: Boolean, newAccount: Boolean): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true)
        app = a
        // 이 기기에서 방금 가입한 계정(가입 화면이 세션을 넘기기 직전에 적는 표와 같다 — 적는 곳은 FirstRunGuideStoreTest 가 잰다).
        if (newAccount) instrumentation.runOnMainSync { a.phone.session.firstRunGuide.markNewAccount(StubPeople.ME) }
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
        return a
    }

    private fun assertPage(index: Int) {
        compose.onNodeWithTag(FirstRunGuideTags.DOTS, useUnmergedTree = true)
            .assertContentDescriptionEquals(FirstRunGuideText.pageLabel(index, FirstRunGuideText.pages.size))
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(700)
        compose.waitForIdle()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { exists(tag) }

    private fun shot(name: String) {
        compose.waitForIdle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }
}
