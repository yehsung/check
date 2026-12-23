// 〔판 16 · 12-18 19번 · 대표 #d_1UMHOlkU391t〕 구글 · 애플 로그인을 브라우저 앱 대신 **앱 위 창**(Custom Tab)으로 연다 — 로그인이 끝나면
// 복귀(`aingcheck://auth/callback` → singleTask MainActivity)가 그 창을 걷어 낸다. 아이폰은 이미 앱 위 창이다.
// 새 의존성 없음(androidx.browser 안 씀 — [EphemeralCustomTabs] 처럼 문서의 extra 를 손으로): VIEW + 주소 + 브라우저 패키지 + `customtabs.extra.SESSION`(null).
// 계정 삭제 다시 확인과 달리 **저장된 로그인을 그대로 쓰는** 보통 창이다(ephemeral extra 없음 — 매번 비밀번호를 치지 않게).
// 고르는 차례: 기본 브라우저가 Custom Tabs 서비스를 내면 그것 → Chrome 계열 → 서비스를 내는 아무 브라우저. 하나도 없거나 열다 실패하면 지금처럼 브라우저로([fallback]).
// 세 기기 브라우저 PKCE 방식은 그대로(social-login-keys-1126).
package com.yehsung.aingcheck.android.auth

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher

object AuthCustomTabs {
    /** Custom Tabs 서비스를 내면서 https 를 여는 브라우저 패키지들 · 기본 브라우저. */
    data class Inventory(val browsers: List<String>, val defaultBrowser: String?)

    fun choose(inventory: Inventory): String? {
        val ok = inventory.browsers.toSet()
        inventory.defaultBrowser?.takeIf { it in ok }?.let { return it }
        EphemeralCustomTabs.chromeFamily.firstOrNull { it in ok }?.let { return it }
        return inventory.browsers.firstOrNull()
    }

    /** 여는 Intent(시험이 모양을 잰다). [newTask] 는 Activity 없이 열 때만. */
    fun intent(url: String, packageName: String, newTask: Boolean): Intent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(packageName)
        intent.putExtras(Bundle().apply { putBinder(EphemeralCustomTabs.EXTRA_SESSION, null) })
        if (newTask) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return intent
    }

    fun inventory(pm: PackageManager): Inventory {
        val probe = Intent(Intent.ACTION_VIEW, Uri.parse(EphemeralCustomTabs.PROBE_URL)).addCategory(Intent.CATEGORY_BROWSABLE)
        val viewers = EphemeralCustomTabs.queryActivities(pm, probe, PackageManager.MATCH_ALL).mapNotNull { it.activityInfo?.packageName }
        val services = EphemeralCustomTabs.queryServices(pm, Intent(EphemeralCustomTabs.ACTION_CUSTOM_TABS_CONNECTION))
            .mapNotNull { it.serviceInfo?.packageName }.toSet()
        val default = EphemeralCustomTabs.resolveActivity(pm, probe)?.activityInfo?.packageName
        return Inventory(viewers.filter { it in services }.distinct(), default)
    }
}

/** 로그인 주소를 앱 위 창으로 연다 — 못 열면 [fallback](시스템 브라우저). */
class CustomTabAuthLauncher(
    private val app: Context,
    private val host: ReauthActivityHost,
    private val fallback: SocialBrowserLauncher,
    private val inventory: () -> AuthCustomTabs.Inventory = { AuthCustomTabs.inventory(app.packageManager) },
) : SocialBrowserLauncher {
    override fun open(url: String): Boolean {
        val target = AuthCustomTabs.choose(inventory()) ?: return fallback.open(url)
        val activity = host.activity
        return try {
            (activity ?: app).startActivity(AuthCustomTabs.intent(url, target, newTask = activity == null))
            true
        } catch (_: ActivityNotFoundException) {
            fallback.open(url)
        } catch (_: SecurityException) {
            fallback.open(url)
        }
    }
}
