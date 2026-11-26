// 계약: 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기" · 권고안 social-reauth-delete-limits.md ① 안드로이드 줄(구글 · 애플 같음 — 둘 다 웹 흐름)
//
// 〔판 10 · 11-27〕 코어 SocialReauthWindow 의 Android 몫(계정 삭제 다시 확인에서만 — 평소 로그인은 BrowserAuthLauncher 그대로):
//   ① [openEphemeral] — 저장된 로그인을 쓰지 않는 Custom Tab 을 확실히 열 수 있을 때만 연다(EphemeralCustomTabs — Chrome 계열 136+). 못 하면 false.
//   ② [confirmDeviceLock] — ① 이 false 면 코어가 일반 브라우저를 열기 전에 부른다(AndroidDeviceLock — BiometricPrompt · KeyguardManager).
// 판정 재료([inventory])와 잠금 확인([lock])은 꽂을 수 있다 — 시험이 패키지 관리자 없이 갈래를 잰다.
package com.yehsung.aingcheck.android.auth

import android.content.ActivityNotFoundException
import android.content.Context
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.social.DeviceLockResult
import com.yehsung.aingcheck.core.session.social.SocialReauthWindow

class AndroidSocialReauthWindow(
    /** 앱 문맥(Activity 가 없을 때 새 작업으로 연다). */
    private val app: Context,
    private val host: ReauthActivityHost,
    private val inventory: () -> EphemeralCustomTabs.Inventory = { EphemeralCustomTabs.inventory(app.packageManager) },
    private val lock: suspend (SocialProvider) -> DeviceLockResult = AndroidDeviceLock(app, host)::confirm,
) : SocialReauthWindow {
    override fun openEphemeral(url: String): Boolean {
        val target = EphemeralCustomTabs.choose(inventory()) ?: return false
        val activity = host.activity
        val intent = EphemeralCustomTabs.intent(url, target, newTask = activity == null)
        return try {
            (activity ?: app).startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            // 판정과 여는 사이에 꺼졌다 — 코어가 잠금 확인 → 일반 브라우저로 간다.
            false
        } catch (_: SecurityException) {
            false
        }
    }

    override suspend fun confirmDeviceLock(provider: SocialProvider): DeviceLockResult = lock(provider)
}
