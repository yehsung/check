// 〔판 16 · 12-18 19번 · #d_1UMHOlkU391t〕 구글 · 애플 로그인 = 앱 위 창(Custom Tab, 저장된 로그인 그대로) · 못 열면 예전 브라우저.
package com.yehsung.aingcheck.android.auth

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class AuthCustomTabsTest {
    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()

    @Before
    fun placeholderShell() {
        app.container.usePlaceholderShell()
    }

    private val url = "https://golden.invalid/auth/v1/authorize?provider=google&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback&code_challenge=c&code_challenge_method=s256"

    private class Fallback : SocialBrowserLauncher {
        val opened = mutableListOf<String>()
        override fun open(url: String): Boolean { opened += url; return true }
    }

    @Test
    fun chooseTheDefaultThenChromeThenAnyCustomTabsBrowser() {
        assertEquals("com.sec.android.app.sbrowser", AuthCustomTabs.choose(AuthCustomTabs.Inventory(listOf("com.android.chrome", "com.sec.android.app.sbrowser"), "com.sec.android.app.sbrowser")))
        assertEquals("com.android.chrome", AuthCustomTabs.choose(AuthCustomTabs.Inventory(listOf("org.mozilla.firefox", "com.android.chrome"), "android")))
        assertEquals("org.mozilla.firefox", AuthCustomTabs.choose(AuthCustomTabs.Inventory(listOf("org.mozilla.firefox"), null)))
        assertNull(AuthCustomTabs.choose(AuthCustomTabs.Inventory(emptyList(), "com.android.chrome")))
    }

    @Test
    fun theIntentIsAPlainCustomTabThatKeepsSavedLogins() {
        val intent = AuthCustomTabs.intent(url, "com.android.chrome", newTask = false)
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals(Uri.parse(url), intent.data)
        assertEquals("com.android.chrome", intent.`package`)
        assertTrue(intent.hasExtra(EphemeralCustomTabs.EXTRA_SESSION))
        assertFalse("계정 삭제 확인과 달리 저장된 로그인을 쓴다", intent.hasExtra(EphemeralCustomTabs.EXTRA_ENABLE_EPHEMERAL_BROWSING))
        assertEquals(0, intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    @Test
    fun opensOverTheAppAndFallsBackToTheBrowser() {
        val host = ReauthActivityHost()
        val fallback = Fallback()
        val launcher = CustomTabAuthLauncher(app, host, fallback, inventory = { AuthCustomTabs.Inventory(listOf("com.android.chrome"), "com.android.chrome") })
        val controller = Robolectric.buildActivity(ComponentActivity::class.java).setup()
        try {
            val activity: Activity = controller.get()
            host.attach(activity) { true }
            assertTrue(launcher.open(url))
            val started = shadowOf(activity).nextStartedActivity
            assertEquals("com.android.chrome", started.`package`)
            assertEquals("앱 작업 위에 쌓인다(복귀가 걷어 낸다)", 0, started.flags and Intent.FLAG_ACTIVITY_NEW_TASK)
            host.detach(activity)
        } finally {
            controller.pause().stop().destroy()
        }
        assertTrue(fallback.opened.isEmpty())
        // Custom Tabs 를 내는 브라우저가 없다 → 예전처럼 브라우저.
        val none = CustomTabAuthLauncher(app, host, fallback, inventory = { AuthCustomTabs.Inventory(emptyList(), null) })
        assertTrue(none.open(url))
        assertEquals(listOf(url), fallback.opened)
        // 고른 사이에 사라졌다 → 브라우저.
        val gone = object : ContextWrapper(app) {
            override fun startActivity(intent: Intent?) = throw ActivityNotFoundException("gone")
        }
        val racing = CustomTabAuthLauncher(gone, host, fallback, inventory = { AuthCustomTabs.Inventory(listOf("com.android.chrome"), null) })
        assertTrue(racing.open(url))
        assertEquals(2, fallback.opened.size)
    }
}
