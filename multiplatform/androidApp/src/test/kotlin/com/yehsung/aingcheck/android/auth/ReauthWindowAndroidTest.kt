// 계약: 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기" · 권고안 social-reauth-delete-limits.md ① 안드로이드 줄 (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 · 11-27〕 계정 삭제 다시 확인 창의 Android 몫:
//   ① 저장된 로그인을 쓰지 않는 Custom Tab 지원 판정(Chrome 계열 · 136+ · 켜짐 · https VIEW · Custom Tabs 서비스 — 하나라도 모르면 믿지 않는다) · 고르는 차례
//   ② 여는 Intent 모양(문서 extra 둘 · 패키지 · Activity 가 없을 때만 새 작업) · 못 열면 false
//   ③ 기기 잠금 확인 길(API · 잠금 유무 · BiometricPrompt 를 쓸 수 있나) · 잠금 없음 = 그대로 연다 · 확인 화면을 띄울 곳이 없으면 열지 않는다.
package com.yehsung.aingcheck.android.auth

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.ResolveInfo
import android.content.pm.ServiceInfo
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.social.DeviceLockResult
import kotlinx.coroutines.runBlocking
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
class ReauthWindowAndroidTest {
    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()

    @Before
    fun placeholderShell() {
        app.container.usePlaceholderShell()
    }

    private val url = "https://golden.invalid/auth/v1/authorize?provider=google&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback" +
        "&code_challenge=c&code_challenge_method=s256&prompt=select_account"

    private fun chrome(
        name: String = "com.android.chrome",
        version: String? = "136.0.7103.60",
        enabled: Boolean = true,
        view: Boolean = true,
        service: Boolean = true,
    ) = EphemeralCustomTabs.Browser(name, version, enabled, view, service)

    // 없으면: 136 전 Chrome · 꺼진 Chrome · 다른 브라우저가 extra 를 조용히 무시하고 저장된 로그인이 남은 창을 연다(대표 결정이 무너진다) — 잠금 확인도 없이.
    @Test
    fun ephemeralSupportIsConservative() {
        assertTrue(EphemeralCustomTabs.supports(chrome()))
        assertTrue(EphemeralCustomTabs.supports(chrome(version = "140.0.1.2")))
        assertTrue(EphemeralCustomTabs.supports(chrome(name = "com.chrome.beta", version = "137.0")))
        assertFalse("135 는 아직 없다", EphemeralCustomTabs.supports(chrome(version = "135.0.7049.111")))
        assertFalse("판을 모르면 믿지 않는다", EphemeralCustomTabs.supports(chrome(version = null)))
        assertFalse(EphemeralCustomTabs.supports(chrome(version = "beta")))
        assertFalse("꺼진 Chrome", EphemeralCustomTabs.supports(chrome(enabled = false)))
        assertFalse("https 를 안 받는다", EphemeralCustomTabs.supports(chrome(view = false)))
        assertFalse("Custom Tabs 서비스가 없다", EphemeralCustomTabs.supports(chrome(service = false)))
        assertFalse("다른 브라우저는 지원해도 믿지 않는다", EphemeralCustomTabs.supports(chrome(name = "com.sec.android.app.sbrowser", version = "200.0")))
        assertFalse(EphemeralCustomTabs.supports(chrome(name = "com.microsoft.emmx", version = "140.0")))
        assertEquals(136, EphemeralCustomTabs.majorVersion("136.0.7103.60"))
        assertEquals(140, EphemeralCustomTabs.majorVersion(" 140"))
        assertNull(EphemeralCustomTabs.majorVersion(""))
        assertNull(EphemeralCustomTabs.majorVersion("v136"))
    }

    // 기본 브라우저가 조건을 맞추면 그것, 아니면 Chrome 계열 차례(정식 → 베타 → 개발 → 카나리). 아무도 못 맞추면 null(잠금 확인 길).
    @Test
    fun chooseTheDefaultThenTheChromeOrder() {
        val all = listOf(chrome(name = "com.chrome.canary", version = "150"), chrome(name = "com.chrome.beta", version = "137"), chrome(version = "130"))
        assertEquals("com.chrome.beta", EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(all, defaultBrowser = "com.sec.android.app.sbrowser")))
        assertEquals("com.chrome.canary", EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(all, defaultBrowser = "com.chrome.canary")))
        assertEquals("기본이 낡은 Chrome 이면 다음 차례", "com.chrome.beta", EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(all, defaultBrowser = "com.android.chrome")))
        assertEquals("기본이 없음(고르기 창)", "com.chrome.beta", EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(all, defaultBrowser = "android")))
        assertNull(EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(listOf(chrome(version = "120")), "com.android.chrome")))
        assertNull(EphemeralCustomTabs.choose(EphemeralCustomTabs.Inventory(emptyList(), null)))
    }

    // androidx 1.9 setEphemeralBrowsingEnabled(true) 와 같은 Intent: SESSION extra(null 바인더 — Custom Tab 표시) · ENABLE_EPHEMERAL_BROWSING=true · 패키지 고름.
    // 없으면: Custom Tab 이 아니라 일반 브라우저 창이 되거나(SESSION 없음) · 저장된 로그인이 그대로 쓰이거나 · 판정과 다른 브라우저가 연다.
    @Test
    fun intentCarriesTheDocumentedExtras() {
        val intent = EphemeralCustomTabs.intent(url, "com.android.chrome", newTask = false)
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals(Uri.parse(url), intent.data)
        assertEquals("com.android.chrome", intent.`package`)
        assertTrue(intent.hasExtra("android.support.customtabs.extra.SESSION"))
        assertNull(intent.extras!!.getBinder("android.support.customtabs.extra.SESSION"))
        assertTrue(intent.getBooleanExtra("androidx.browser.customtabs.extra.ENABLE_EPHEMERAL_BROWSING", false))
        assertEquals(0, intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK)
        assertTrue(EphemeralCustomTabs.intent(url, "com.android.chrome", newTask = true).flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }

    @Test
    fun windowOpensTheEphemeralTabOnlyWhenSupported() {
        val host = ReauthActivityHost()
        val supported = AndroidSocialReauthWindow(app, host, inventory = { EphemeralCustomTabs.Inventory(listOf(chrome()), null) }, lock = { DeviceLockResult.CONFIRMED })
        assertTrue(supported.openEphemeral(url))
        val started = shadowOf(app).nextStartedActivity
        assertEquals("com.android.chrome", started.`package`)
        assertTrue(started.getBooleanExtra(EphemeralCustomTabs.EXTRA_ENABLE_EPHEMERAL_BROWSING, false))
        assertTrue("Activity 가 없으면 새 작업으로", started.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)

        // Activity 가 걸려 있으면 그 Activity 에서(새 작업 없이 — 복귀가 탭을 걷어 낸다).
        val controller = Robolectric.buildActivity(ComponentActivity::class.java).setup()
        try {
            val activity: Activity = controller.get()
            host.attach(activity) { true }
            assertTrue(supported.openEphemeral(url))
            val fromActivity = shadowOf(activity).nextStartedActivity
            assertEquals("com.android.chrome", fromActivity.`package`)
            assertEquals(0, fromActivity.flags and Intent.FLAG_ACTIVITY_NEW_TASK)
            host.detach(activity)
            assertNull(host.activity)
        } finally {
            controller.pause().stop().destroy()
        }

        // 못 믿으면 열지 않는다(코어가 잠금 확인 → 일반 브라우저로 간다).
        val unsupported = AndroidSocialReauthWindow(app, host, inventory = { EphemeralCustomTabs.Inventory(listOf(chrome(version = "120")), null) }, lock = { DeviceLockResult.CONFIRMED })
        assertFalse(unsupported.openEphemeral(url))
        assertNull(shadowOf(app).nextStartedActivity)
        // 판정과 여는 사이에 꺼졌다 → false.
        val gone = object : ContextWrapper(app) {
            override fun startActivity(intent: Intent?) = throw ActivityNotFoundException("gone")
        }
        val racing = AndroidSocialReauthWindow(gone, host, inventory = { EphemeralCustomTabs.Inventory(listOf(chrome()), null) }, lock = { DeviceLockResult.CONFIRMED })
        assertFalse(racing.openEphemeral(url))
    }

    // 패키지 관리자에서 모으기: 판 이름 · 켜짐 · https VIEW · Custom Tabs 서비스 · 기본 브라우저. 깔리지 않은 패키지는 빠진다.
    @Test
    fun inventoryReadsThePackageManager() {
        val pm = shadowOf(app.packageManager)
        pm.installPackage(
            PackageInfo().apply {
                packageName = "com.android.chrome"
                versionName = "136.0.7103.60"
                applicationInfo = ApplicationInfo().apply {
                    packageName = "com.android.chrome"
                    enabled = true
                }
            },
        )
        val probe = Intent(Intent.ACTION_VIEW, Uri.parse(EphemeralCustomTabs.PROBE_URL)).addCategory(Intent.CATEGORY_BROWSABLE)
        pm.addResolveInfoForIntent(probe, ResolveInfo().apply { activityInfo = ActivityInfo().apply { packageName = "com.android.chrome"; name = "Main" } })
        pm.addResolveInfoForIntent(
            Intent(EphemeralCustomTabs.ACTION_CUSTOM_TABS_CONNECTION),
            ResolveInfo().apply { serviceInfo = ServiceInfo().apply { packageName = "com.android.chrome"; name = "CustomTabs" } },
        )
        val inventory = EphemeralCustomTabs.inventory(app.packageManager)
        assertEquals(listOf(chrome()), inventory.browsers)
        assertEquals("com.android.chrome", EphemeralCustomTabs.choose(inventory))
    }

    // API · 잠금 유무 · BiometricPrompt 를 쓸 수 있나(권한 · canAuthenticate)의 표. 26~29 는 늘 KeyguardManager 확인 화면.
    @Test
    fun deviceLockRouteTable() {
        val r = DeviceLockRules
        assertEquals(DeviceLockRules.Route.NONE, r.route(36, deviceSecure = false, biometricPromptUsable = true))
        assertEquals(DeviceLockRules.Route.NONE, r.route(26, deviceSecure = false, biometricPromptUsable = false))
        assertEquals(DeviceLockRules.Route.BIOMETRIC_PROMPT, r.route(30, deviceSecure = true, biometricPromptUsable = true))
        assertEquals(DeviceLockRules.Route.BIOMETRIC_PROMPT, r.route(36, deviceSecure = true, biometricPromptUsable = true))
        assertEquals(DeviceLockRules.Route.KEYGUARD_INTENT, r.route(36, deviceSecure = true, biometricPromptUsable = false))
        for (sdk in 26..29) assertEquals("$sdk", DeviceLockRules.Route.KEYGUARD_INTENT, r.route(sdk, deviceSecure = true, biometricPromptUsable = true))
        // 〔11-27 검토〕 사람이 그만둔 것(5 · 10 · 13)만 끝 — 잠김(7 · 9) · 하드웨어 없음(1 · 12) · 그 밖은 KeyguardManager 로 한 번 더(삭제 길이 막히지 않게).
        for (code in listOf(5, 10, 13)) assertFalse("$code", r.biometricErrorFallsBackToKeyguard(code))
        for (code in listOf(1, 2, 3, 4, 7, 8, 9, 11, 12, 14, 15)) assertTrue("$code", r.biometricErrorFallsBackToKeyguard(code))
    }

    // 잠금이 없는 기기 = 확인할 것이 없다 → 그대로 연다. 잠금이 있으면 확인 화면 결과(RESULT_OK)만 '확인' · 띄울 Activity 가 없으면 열지 않는다.
    @Test
    fun deviceLockOutcomes() = runBlocking {
        val keyguard = shadowOf(app.getSystemService(KeyguardManager::class.java))
        val host = ReauthActivityHost()
        keyguard.setIsDeviceSecure(false)
        assertEquals(DeviceLockResult.NO_SECURE_LOCK, AndroidDeviceLock(app, host, biometricPromptUsable = { true }).confirm(SocialProvider.GOOGLE))

        keyguard.setIsDeviceSecure(true)
        assertEquals("Activity 가 없으면 BiometricPrompt 를 못 띄운다", DeviceLockResult.DECLINED, AndroidDeviceLock(app, host, biometricPromptUsable = { true }).confirm(SocialProvider.GOOGLE))
        assertEquals("확인 화면 받개가 없다", DeviceLockResult.DECLINED, AndroidDeviceLock(app, host, biometricPromptUsable = { false }).confirm(SocialProvider.GOOGLE))

        val controller = Robolectric.buildActivity(ComponentActivity::class.java).setup()
        try {
            var answer = true
            val shown = mutableListOf<Intent>()
            host.attach(controller.get()) { intent -> shown += intent; answer }
            val keyguardOnly = AndroidDeviceLock(app, host, biometricPromptUsable = { false })
            assertEquals(DeviceLockResult.CONFIRMED, keyguardOnly.confirm(SocialProvider.APPLE))
            answer = false
            assertEquals(DeviceLockResult.DECLINED, keyguardOnly.confirm(SocialProvider.APPLE))
            assertEquals(2, shown.size)
        } finally {
            controller.pause().stop().destroy()
        }
    }
}
