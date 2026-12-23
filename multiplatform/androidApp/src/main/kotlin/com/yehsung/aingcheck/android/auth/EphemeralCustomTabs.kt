// 계약: 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기" · 권고안 server-drafts/notes/social-reauth-delete-limits.md ① 안드로이드 줄 ·
//       WBS WP-16 A-20(androidx.browser 는 새 의존성이라 쓰지 않는다 — AAB 예산 96.6%, 11-27)
//
// 〔판 10 · 11-27〕 계정 삭제 다시 확인 창 = **저장된 로그인을 쓰지 않는 Custom Tab**(Ephemeral Custom Tabs — Chrome 136+). androidx.browser 1.9 의
// `CustomTabsIntent.Builder.setEphemeralBrowsingEnabled(true)` 가 만드는 Intent 를 문서의 extra 그대로 손으로 만든다:
//   VIEW + 주소 + 브라우저 패키지 + `android.support.customtabs.extra.SESSION`(세션 없음 = null 바인더 — 이 extra 가 있어야 Custom Tab 이다)
//   + `androidx.browser.customtabs.extra.ENABLE_EPHEMERAL_BROWSING = true`.
// 지원 판정은 **보수적으로** — 모르는 브라우저는 extra 를 조용히 무시하고 쿠키가 남은 창을 연다(그러면 대표 결정이 무너진다). 그래서
//   Chrome 계열 네 패키지(정식 · 베타 · 개발 · 카나리) ∧ 켜져 있음 ∧ https VIEW 를 받음 ∧ Custom Tabs 서비스를 냄 ∧ 판 이름 앞자리 ≥ 136 일 때만 믿는다.
//   androidx `CustomTabsClient.isEphemeralBrowsingSupported` 는 서비스에 붙어(AIDL) 묻는데, 그 길은 라이브러리 없이 바인더 거래 번호를 손으로 맞춰야 해
//   쓰지 않는다 — 판 번호가 그 질문의 답과 같은 문턱(Chrome 136 에서 켜짐)이다. 삼성 인터넷 · 엣지 · 브레이브 등은 지원해도 믿지 않는다(모르면 잠금 확인 길).
// 기본 브라우저가 조건을 맞추면 그것을, 아니면 깔린 Chrome 계열 중 앞 차례를 고른다(기본 브라우저가 다른 앱이어도 이 창 하나는 Chrome 으로 연다).
// 패키지 공개 범위(targetSdk 30+): 매니페스트 <queries> 의 intent 둘(https VIEW · Custom Tabs 서비스)이 브라우저를 보이게 한다 — 패키지 이름 줄 · QUERY_ALL_PACKAGES 없음.
package com.yehsung.aingcheck.android.auth

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle

object EphemeralCustomTabs {
    /** Custom Tabs 서비스 action(androidx `CustomTabsService.ACTION_CUSTOM_TABS_CONNECTION`). */
    const val ACTION_CUSTOM_TABS_CONNECTION: String = "android.support.customtabs.action.CustomTabsService"

    /** Custom Tab 표시 extra(androidx `CustomTabsIntent.EXTRA_SESSION`) — 값은 세션 바인더, 세션이 없으면 null. */
    const val EXTRA_SESSION: String = "android.support.customtabs.extra.SESSION"

    /** 저장된 로그인을 쓰지 않는 창(androidx 1.9 `CustomTabsIntent.EXTRA_ENABLE_EPHEMERAL_BROWSING`). */
    const val EXTRA_ENABLE_EPHEMERAL_BROWSING: String = "androidx.browser.customtabs.extra.ENABLE_EPHEMERAL_BROWSING"

    /** Ephemeral Custom Tabs 가 켜진 첫 Chrome 판(권고안 ① — Chrome 136+). */
    const val MIN_CHROME_MAJOR: Int = 136

    /** 믿는 패키지(차례 = 기본 브라우저가 아닐 때 고르는 차례). */
    val chromeFamily: List<String> = listOf("com.android.chrome", "com.chrome.beta", "com.chrome.dev", "com.chrome.canary")

    /** 지원을 가르는 재료(패키지 관리자에서 모은다 — 시험은 손으로 만든다). */
    data class Browser(
        val packageName: String,
        val versionName: String?,
        val enabled: Boolean,
        /** `https://` VIEW(BROWSABLE)를 받는다. */
        val handlesView: Boolean,
        /** Custom Tabs 서비스를 낸다. */
        val customTabsService: Boolean,
    )

    data class Inventory(val browsers: List<Browser>, val defaultBrowser: String?)

    /** 판 이름 앞자리("136.0.7103.60" → 136). 못 읽으면 null(믿지 않는다). */
    fun majorVersion(versionName: String?): Int? = versionName?.trim()?.takeWhile { it.isDigit() }?.takeIf { it.isNotEmpty() }?.toIntOrNull()

    /** 이 브라우저로 저장된 로그인을 쓰지 않는 창을 확실히 열 수 있는가. */
    fun supports(browser: Browser): Boolean =
        browser.packageName in chromeFamily && browser.enabled && browser.handlesView && browser.customTabsService &&
            (majorVersion(browser.versionName) ?: 0) >= MIN_CHROME_MAJOR

    /** 열 패키지 — 기본 브라우저가 조건을 맞추면 그것, 아니면 [chromeFamily] 차례로 첫 번째. 없으면 null(잠금 확인 → 일반 브라우저). */
    fun choose(inventory: Inventory): String? {
        val ok = inventory.browsers.filter(::supports).map { it.packageName }.toSet()
        inventory.defaultBrowser?.takeIf { it in ok }?.let { return it }
        return chromeFamily.firstOrNull { it in ok }
    }

    /**
     * 여는 Intent(시험이 모양을 잰다). [newTask] 는 Activity 없이(앱 문맥으로) 열 때만 — Activity 에서 열면 탭이 이 앱 작업 위에 쌓여, 복귀
     * (`aingcheck://auth/callback` → singleTask MainActivity)가 그 위의 탭을 걷어 낸다.
     */
    fun intent(url: String, packageName: String, newTask: Boolean): Intent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(packageName)
        intent.putExtras(Bundle().apply { putBinder(EXTRA_SESSION, null) })
        intent.putExtra(EXTRA_ENABLE_EPHEMERAL_BROWSING, true)
        if (newTask) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return intent
    }

    /** 패키지 관리자에서 재료를 모은다(공개 범위 밖 · 없는 패키지는 빠진다 — 빠지면 믿지 않는다). */
    fun inventory(pm: PackageManager): Inventory {
        val probe = Intent(Intent.ACTION_VIEW, Uri.parse(PROBE_URL)).addCategory(Intent.CATEGORY_BROWSABLE)
        val viewers = queryActivities(pm, probe, PackageManager.MATCH_ALL).mapNotNull { it.activityInfo?.packageName }.toSet()
        val services = queryServices(pm, Intent(ACTION_CUSTOM_TABS_CONNECTION)).mapNotNull { it.serviceInfo?.packageName }.toSet()
        // 기본 브라우저가 없으면 고르기 창(패키지 "android")이 돌아온다 — 그 이름은 Chrome 계열이 아니라 저절로 빠진다.
        val default = resolveActivity(pm, probe)?.activityInfo?.packageName
        val browsers = chromeFamily.mapNotNull { name ->
            val info = packageInfo(pm, name) ?: return@mapNotNull null
            Browser(name, info.versionName, info.applicationInfo?.enabled == true, name in viewers, name in services)
        }
        return Inventory(browsers, default)
    }

    /** 브라우저를 묻는 주소(가져오지 않는다 — 누가 https 를 받는지만 본다). */
    internal const val PROBE_URL = "https://example.invalid/"

    internal fun queryActivities(pm: PackageManager, intent: Intent, flags: Int): List<ResolveInfo> = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(intent, flags)
        }
    } catch (_: RuntimeException) {
        emptyList()
    }

    internal fun queryServices(pm: PackageManager, intent: Intent): List<ResolveInfo> = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentServices(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentServices(intent, 0)
        }
    } catch (_: RuntimeException) {
        emptyList()
    }

    internal fun resolveActivity(pm: PackageManager, intent: Intent): ResolveInfo? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.resolveActivity(intent, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)
        }
    } catch (_: RuntimeException) {
        null
    }

    private fun packageInfo(pm: PackageManager, name: String): PackageInfo? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(name, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(name, 0)
        }
    } catch (_: PackageManager.NameNotFoundException) {
        null
    } catch (_: RuntimeException) {
        null
    }
}
