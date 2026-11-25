// 계약: server-contract.md §13-6 M(안드로이드 = 구글·애플 모두 브라우저 PKCE · 복귀 aingcheck://auth/callback · 기기 id_token 없음) ·
//       인계 android-social-login-handoff.md §2-2(WebView 금지 — 구글이 내장 웹뷰 로그인을 막는다) · WBS WP-16 A-20(시스템 브라우저 `Intent.ACTION_VIEW` —
//       androidx.browser(Custom Tabs)는 새 의존성이라 쓰지 않는다)
//
// 〔판 10 WP-16〕 구글·애플 로그인의 Android 몫 셋:
//   ① [BrowserAuthLauncher] — 로그인 주소를 시스템 브라우저로 연다(새 작업 · 열 앱이 없으면 false → 스토어가 한 줄).
//   ② [AuthCallbackIntents] — 들어온 VIEW Intent 가 로그인 복귀(`aingcheck://auth/callback`)인지 가른다. 복귀는 라우트가 아니라 소셜 로그인 스토어로 간다
//      (매니페스트의 `aingcheck` 스킴 filter 하나가 이미 받는다 — 호스트 · 경로 filter 를 따로 두지 않는다, MergedManifestTest).
//   ③ [SecureRandomBytes] — PKCE verifier 의 32바이트(플랫폼 CSPRNG).
// 코드 · verifier 는 로그에 싣지 않는다(셸 라우트 로그 줄보다 먼저 빠진다).
package com.yehsung.aingcheck.android.auth

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.yehsung.aingcheck.core.session.social.SocialAuthCallback
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher
import java.security.SecureRandom

/** 시스템 브라우저로 연다. [context] 는 앱 문맥(새 작업으로 띄운다 — 브라우저가 이 앱 작업 위에 쌓이지 않게). */
class BrowserAuthLauncher(private val context: Context) : SocialBrowserLauncher {
    override fun open(url: String): Boolean = try {
        context.startActivity(intent(url))
        true
    } catch (_: ActivityNotFoundException) {
        // 브라우저가 없거나 모두 꺼졌다 — 스토어가 '브라우저를 찾지 못했어요' 한 줄을 세운다.
        false
    } catch (_: SecurityException) {
        false
    }

    companion object {
        /** 여는 Intent(시험이 모양을 잰다): VIEW + BROWSABLE + 새 작업. 패키지를 고르지 않는다(사용자의 기본 브라우저). */
        fun intent(url: String): Intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            .addCategory(Intent.CATEGORY_BROWSABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}

/** 들어온 Intent 가 로그인 복귀인지. */
object AuthCallbackIntents {
    /** VIEW + `aingcheck://auth/callback…` 이면 그 주소(스토어가 읽는다), 아니면 null(지금 라우트 길로). */
    fun callbackURL(action: String?, dataString: String?): String? {
        if (action != Intent.ACTION_VIEW) return null
        val url = dataString ?: return null
        return url.takeIf { SocialAuthCallback.parse(it) != null }
    }

    fun callbackURL(intent: Intent?): String? = intent?.let { callbackURL(it.action, it.dataString) }

    /** 처리한 복귀 Intent 에서 주소를 지운 사본(같은 Activity 가 다시 읽어도 코드가 남지 않게 — setIntent 로 바꾼다). */
    fun consumed(intent: Intent): Intent = Intent(intent).setData(null)
}

/** PKCE verifier 의 무작위 바이트(프로세스에 하나 — SecureRandom 은 스레드 안전). */
object SecureRandomBytes : (Int) -> ByteArray {
    private val random = SecureRandom()

    override fun invoke(size: Int): ByteArray = ByteArray(size).also(random::nextBytes)
}
