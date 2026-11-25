// 계약: server-contract.md §13-5 · ◇20 · ◇42 · WBS WP-16 (Kotlin 전용)
// 〔판 10 WP-16 검토〕 켜는 날 전 구글·애플 단추 시험 스위치는 debug 변형에서만 산다 — release · stub 은 Intent 를 읽지도 않는다(release 화면 판정은
//   서버 문 `social_login` 하나 그대로). debug 는 MainActivity 가 받은 extra 로 켜고 끈다. 값은 메모리에만.
package com.yehsung.aingcheck.android.auth

import android.content.Intent
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.android.app.AppVariant
import com.yehsung.aingcheck.android.app.AppVariantKind
import com.yehsung.aingcheck.android.shell.MainActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h740dp-xhdpi")
class SocialLoginDebugOverrideTest {
    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()

    @Before
    fun placeholderShell() {
        SocialLoginDebugOverride.resetForTest()
        app.container.usePlaceholderShell()
    }

    @After
    fun reset() {
        SocialLoginDebugOverride.resetForTest()
    }

    private fun forcing(on: Boolean?): Intent =
        Intent(Intent.ACTION_MAIN).apply { if (on != null) putExtra(SocialLoginDebugOverride.EXTRA_FORCE_SOCIAL_LOGIN, on) }

    // 없으면: 출시 판에서 아무 앱이나 extra 하나로 켜는 날 전 소셜 단추를 꺼낸다(서버 문 우회 — §13-5 · ◇20).
    @Test
    fun releaseAndStubIgnoreTheSwitch() {
        assertFalse(SocialLoginDebugOverride.honored(AppVariantKind.RELEASE))
        assertFalse(SocialLoginDebugOverride.honored(AppVariantKind.STUB))
        assertTrue(SocialLoginDebugOverride.honored(AppVariantKind.DEBUG))
        SocialLoginDebugOverride.apply(forcing(true), AppVariantKind.RELEASE)
        assertFalse("release 는 extra 를 읽지 않는다", SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(forcing(true), AppVariantKind.STUB)
        assertFalse("stub 도 읽지 않는다", SocialLoginDebugOverride.forced.value)
    }

    /** release 변형의 표식은 소스셋 한 곳(CurrentVariant)이다 — 그 파일이 RELEASE 가 아니게 바뀌면 위 판정이 release 에서 풀린다. */
    @Test
    fun releaseVariantSourceSetSaysRelease() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        val release = File(mp, "androidApp/src/release/kotlin/com/yehsung/aingcheck/android/app/CurrentVariant.kt").readText()
        assertTrue(release.contains("val kind: AppVariantKind = AppVariantKind.RELEASE"))
        val stub = File(mp, "androidApp/src/stub/kotlin/com/yehsung/aingcheck/android/app/CurrentVariant.kt").readText()
        assertTrue(stub.contains("val kind: AppVariantKind = AppVariantKind.STUB"))
    }

    @Test
    fun debugTurnsItOnAndOffFromTheIntent() {
        assertEquals("호스트 시험은 debug 변형", AppVariantKind.DEBUG, AppVariant.kind)
        SocialLoginDebugOverride.apply(forcing(true))
        assertTrue(SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(forcing(null))
        assertTrue("extra 없는 Intent(런처 · 딥링크)는 값을 그대로 둔다", SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(Intent(Intent.ACTION_VIEW, Uri.parse("aingcheck://auth/callback?code=c")))
        assertTrue(SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(null)
        SocialLoginDebugOverride.apply(forcing(false))
        assertFalse(SocialLoginDebugOverride.forced.value)
    }

    // 없으면: 스위치가 있어도 Activity 가 extra 를 안 읽어 켤 길이 없다(adb am start --ez …).
    @Test
    fun mainActivityReadsTheSwitchOnLaunchAndNewIntent() {
        val launch = Intent(Intent.ACTION_MAIN, null, app, MainActivity::class.java).putExtra(SocialLoginDebugOverride.EXTRA_FORCE_SOCIAL_LOGIN, true)
        val controller = Robolectric.buildActivity(MainActivity::class.java, launch).setup()
        try {
            assertTrue(SocialLoginDebugOverride.forced.value)
            controller.newIntent(Intent(Intent.ACTION_MAIN, null, app, MainActivity::class.java).putExtra(SocialLoginDebugOverride.EXTRA_FORCE_SOCIAL_LOGIN, false))
            assertFalse(SocialLoginDebugOverride.forced.value)
        } finally {
            controller.pause().stop().destroy()
        }
    }
}
