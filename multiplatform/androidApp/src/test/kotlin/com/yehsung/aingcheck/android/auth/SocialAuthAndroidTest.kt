// 계약: server-contract.md §13-6 M · 인계 android-social-login-handoff.md §2 · WBS WP-16(A-20 — 시스템 브라우저 ACTION_VIEW, 새 의존성 없음)
// 〔판 10 WP-16〕 Android 몫: 브라우저 여는 Intent 모양(VIEW · BROWSABLE · 새 작업 · 패키지 안 고름) · 브라우저가 없으면 false · 복귀 Intent 가르기 ·
//   셸이 복귀를 라우트로 열지 않고 주소를 지운다(다른 aingcheck:// 링크는 그대로 열린다).
package com.yehsung.aingcheck.android.auth

import android.content.ActivityNotFoundException
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.android.shell.MainActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h740dp-xhdpi")
class SocialAuthAndroidTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()

    /** 셸만 잰다(조립 화면 없이 — 다른 셸 시험과 같은 자리표시 셸). */
    @Before
    fun placeholderShell() {
        app.container.usePlaceholderShell()
    }

    private val authorize = "https://golden.invalid/auth/v1/authorize?provider=google&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback" +
        "&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=s256"

    // 없으면: WebView · 특정 패키지로 열려 구글이 막거나 · 앱 작업 위에 브라우저가 쌓여 복귀가 엉킨다.
    @Test
    fun launcherOpensTheSystemBrowserInANewTask() {
        assertTrue(BrowserAuthLauncher(app).open(authorize))
        val started = shadowOf(app).nextStartedActivity
        assertEquals(Intent.ACTION_VIEW, started.action)
        assertEquals(Uri.parse(authorize), started.data)
        assertTrue(started.hasCategory(Intent.CATEGORY_BROWSABLE))
        assertTrue(started.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
        assertNull("브라우저를 고르지 않는다(사용자의 기본 브라우저)", started.`package`)
        assertNull(started.component)
    }

    @Test
    fun launcherReportsNoBrowser() {
        val noBrowser = object : ContextWrapper(app) {
            override fun startActivity(intent: Intent?) = throw ActivityNotFoundException("no browser")
        }
        assertFalse(BrowserAuthLauncher(noBrowser).open(authorize))
    }

    @Test
    fun callbackIntentTable() {
        assertEquals("aingcheck://auth/callback?code=c", AuthCallbackIntents.callbackURL(Intent.ACTION_VIEW, "aingcheck://auth/callback?code=c"))
        assertEquals("aingcheck://auth/callback?error=x", AuthCallbackIntents.callbackURL(Intent.ACTION_VIEW, "aingcheck://auth/callback?error=x"))
        assertNull("라우트는 라우트 길로", AuthCallbackIntents.callbackURL(Intent.ACTION_VIEW, "aingcheck://now"))
        assertNull(AuthCallbackIntents.callbackURL(Intent.ACTION_MAIN, "aingcheck://auth/callback?code=c"))
        assertNull(AuthCallbackIntents.callbackURL(Intent.ACTION_VIEW, null))
        val consumed = AuthCallbackIntents.consumed(Intent(Intent.ACTION_VIEW, Uri.parse("aingcheck://auth/callback?code=c")))
        assertNull("처리한 Intent 에 코드가 남았다", consumed.data)
    }

    // 없으면: 복귀 주소가 모르는 라우트로 셸에 넘어가거나 · 처리한 Intent 에 코드가 남아 다시 읽힌다 · 다른 aingcheck:// 링크가 죽는다.
    // ActivityScenario 는 띄운 Intent 와 Activity 의 Intent 가 같아야 Activity 를 알아본다 — 셸이 복귀 주소를 지우므로 컨트롤러로 띄운다.
    @Test
    fun shellConsumesTheCallbackAndKeepsOtherDeepLinks() {
        val callback = Intent(Intent.ACTION_VIEW, Uri.parse("aingcheck://auth/callback?code=secret-code"), app, MainActivity::class.java)
        val controller = Robolectric.buildActivity(MainActivity::class.java, callback).setup()
        try {
            compose.waitForIdle()
            compose.onNodeWithTag("tab:now").assertIsSelected()
            compose.onNodeWithText("aingcheck://auth/callback", substring = true).assertDoesNotExist()
            assertNull("처리한 복귀 Intent 에 코드가 남았다", controller.get().intent.data)
            // 앱이 떠 있는 동안 온 복귀(onNewIntent)도 라우트로 열지 않는다.
            controller.newIntent(Intent(Intent.ACTION_VIEW, Uri.parse("aingcheck://auth/callback?error=access_denied"), app, MainActivity::class.java))
            compose.waitForIdle()
            compose.onNodeWithTag("tab:now").assertIsSelected()
            // 다른 aingcheck:// 딥링크는 그대로 열린다(복귀 가르기가 스킴을 통째로 먹지 않는다).
            controller.newIntent(Intent(Intent.ACTION_VIEW, Uri.parse("aingcheck://rankings/tokens"), app, MainActivity::class.java))
            compose.onNodeWithText("aingcheck://rankings/tokens").assertExists()
            compose.onNodeWithTag("tab:rankings").assertIsSelected()
        } finally {
            controller.pause().stop().destroy()
        }
    }
}
