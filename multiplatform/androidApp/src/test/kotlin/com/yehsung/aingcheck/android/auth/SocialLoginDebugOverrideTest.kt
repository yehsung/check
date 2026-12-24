// 계약: server-contract.md §13-5 · ◇20 · ◇42 · WBS WP-16 (Kotlin 전용)
// 〔판 10 WP-16 검토〕 켜는 날 전 구글·애플 단추 시험 스위치는 debug 변형에서만 산다 — release · stub 은 Intent 를 읽지도 않는다(release 화면 판정은
//   서버 문 `social_login` 하나 그대로). debug 는 MainActivity 가 받은 extra 로 켜고 끈다. 값은 메모리에만.
// 〔11-28 QA 시험 판 — 대표 #d_f2ORsvVLohMK〕 예외 하나: release + BuildConfig.QA_FORCE_SOCIAL(release-android.sh qa 만 켠다)은 켠 채로 뜨고 extra 도 받으며
//   로그인 화면에 '시험용' 표식을 단다. 깃발이 꺼진 release(Play 판)는 위 그대로다.
package com.yehsung.aingcheck.android.auth

import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.android.app.AppVariant
import com.yehsung.aingcheck.android.app.AppVariantKind
import com.yehsung.aingcheck.android.screens.session.LoginEntry
import com.yehsung.aingcheck.android.shell.MainActivity
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.SocialSignInActions
import com.yehsung.aingcheck.ui.screens.session.SocialTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.TestScope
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

    // 〔11-28 QA 시험 판〕 없으면: 보통 release(Play 판 — QA 깃발 꺼짐)가 extra 하나로, 또는 처음부터 켠 채로 켜는 날 전 소셜 단추를 꺼낸다.
    @Test
    fun releaseConfigDefaultIgnoresTheOverride() {
        assertFalse(SocialLoginDebugOverride.qaBuild(AppVariantKind.RELEASE, qaForceSocial = false))
        assertFalse(SocialLoginDebugOverride.honored(AppVariantKind.RELEASE, qaForceSocial = false))
        assertFalse("보통 release 는 꺼진 채로 뜬다", SocialLoginDebugOverride.initiallyForced(AppVariantKind.RELEASE, qaForceSocial = false))
        SocialLoginDebugOverride.resetForTest(AppVariantKind.RELEASE, qaForceSocial = false)
        SocialLoginDebugOverride.apply(forcing(true), AppVariantKind.RELEASE, qaForceSocial = false)
        assertFalse("보통 release 는 extra 를 읽지 않는다", SocialLoginDebugOverride.forced.value)
        // 기본 인자(이 판의 BuildConfig.QA_FORCE_SOCIAL)도 같은 답 — 호스트 시험은 debug 라 깃발이 false 다(QaBuildFlagTest).
        assertFalse(SocialLoginDebugOverride.honored(AppVariantKind.RELEASE))
        assertFalse(SocialLoginDebugOverride.qaBuild())
    }

    // 없으면: QA 시험 판(release + aingcheck.qa.forceSocial=true)이 운영 서버의 닫힌 문 그대로 떠, 이 맥 에뮬레이터에서 구글·애플을 눌러 볼 길이 없다.
    @Test
    fun qaFlagMakesSocialVisibleOnReleaseOnly() {
        assertTrue(SocialLoginDebugOverride.qaBuild(AppVariantKind.RELEASE, qaForceSocial = true))
        assertFalse("debug 는 QA 판이 아니다(깃발은 release 몫)", SocialLoginDebugOverride.qaBuild(AppVariantKind.DEBUG, qaForceSocial = true))
        assertFalse("stub 은 언제나 아니다", SocialLoginDebugOverride.qaBuild(AppVariantKind.STUB, qaForceSocial = true))
        assertFalse(SocialLoginDebugOverride.honored(AppVariantKind.STUB, qaForceSocial = true))
        assertTrue(SocialLoginDebugOverride.honored(AppVariantKind.RELEASE, qaForceSocial = true))
        assertTrue("QA 판은 켠 채로 뜬다(adb 없이)", SocialLoginDebugOverride.initiallyForced(AppVariantKind.RELEASE, qaForceSocial = true))
        SocialLoginDebugOverride.resetForTest(AppVariantKind.RELEASE, qaForceSocial = true)
        assertTrue(SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(forcing(null), AppVariantKind.RELEASE, qaForceSocial = true)
        assertTrue("extra 없는 Intent 는 그대로", SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(forcing(false), AppVariantKind.RELEASE, qaForceSocial = true)
        assertFalse("QA 판도 extra 로 끌 수 있다(닫힌 문 화면 견주기)", SocialLoginDebugOverride.forced.value)
        SocialLoginDebugOverride.apply(forcing(true), AppVariantKind.RELEASE, qaForceSocial = true)
        assertTrue(SocialLoginDebugOverride.forced.value)
    }

    /**
     * 부르는 자리(LoginEntry): QA 판은 문이 닫힌 서버에서도 구글·애플 단추와 '시험용' 표식을 그리고 이메일은 글 단추 다음이다.
     * 기준선(다른 입력): 보통 release 의 값(깃발 꺼짐 · 표식 없음)이면 같은 서버에서 단추 · 표식이 없다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun qaLoginEntryShowsSocialAndMarkerWhileTheGateIsClosed() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(
            com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse(status = "ok", features = com.yehsung.aingcheck.core.wire.models.AppBootstrap.Features(socialLogin = false)),
        )
        assertTrue("장면: 서버 문이 닫혀 있다", h.session.serverGate.stateFlow.value.socialLoginClosed)
        SocialLoginDebugOverride.resetForTest(AppVariantKind.RELEASE, qaForceSocial = true)
        val qa = mutableStateOf(true)
        try {
            runComposeUiTest {
                setContent {
                    AingTheme(dark = false) {
                        LoginEntry(
                            h.session, {}, {}, {},
                            social = SocialSignInActions(google = {}, apple = {}),
                            socialForced = SocialLoginDebugOverride.forced.collectAsState().value,
                            qaBuild = qa.value,
                        )
                    }
                }
                waitForIdle()
                onNodeWithTag(SocialTags.SLOT).assertExists()
                onNodeWithTag(SocialTags.GOOGLE).assertExists()
                onNodeWithTag(SocialTags.APPLE).assertExists()
                onNodeWithTag(SocialLoginDebugOverride.QA_MARKER_TAG).assertExists()
                onNodeWithText(SocialLoginDebugOverride.QA_MARKER_TEXT).assertExists()
                onNodeWithTag(SessionTags.EMAIL_SIGN_IN).assertExists()
                onNodeWithTag(SessionTags.EMAIL).assertDoesNotExist()
                runOnUiThread {
                    SocialLoginDebugOverride.resetForTest(AppVariantKind.RELEASE, qaForceSocial = false)
                    qa.value = false
                }
                waitForIdle()
                onNodeWithTag(SocialTags.SLOT).assertDoesNotExist()
                onNodeWithTag(SocialLoginDebugOverride.QA_MARKER_TAG).assertDoesNotExist()
                onNodeWithTag(SessionTags.EMAIL).assertExists()
            }
        } finally {
            scope.cancel()
        }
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
