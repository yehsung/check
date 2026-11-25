// 계약: server-contract.md §13-5(새 판 화면 — `features.social_login` 일 때만 구글·애플 단추) · ◇20 · ◇42(로그인 전 문 = client_release.features) · WBS WP-16
//
// 〔판 10 WP-16 검토〕 켜는 날 전에 구글·애플 로그인을 손으로 시험하는 스위치 — **debug 변형에서만** 산다.
// 로그인 전 단추는 `client_release('android').features.social_login` 을 보는데, 서버는 그 값을 켜는 날까지 anon(일반 쪽)에 false 로 준다(숨김 쪽 Phase B
// 값은 로그인 **뒤** app_bootstrap 에만 온다). 그래서 숨김 시험 계정도 켜는 날 전에는 안드로이드 소셜 로그인을 눌러 볼 길이 없다 — 이 스위치가 그 길이다.
//   켜기: `adb shell am start -n com.yehsung.aingcheck/com.yehsung.aingcheck.android.shell.MainActivity --ez com.yehsung.aingcheck.debug.FORCE_SOCIAL_LOGIN true`
//   끄기: 같은 명령에 `false` · 또는 프로세스를 끝냄(값은 메모리에만 — 설정 · 디스크에 남기지 않는다).
// release · stub 변형은 Intent 를 읽지도 않는다([honored] — 변형은 소스셋의 CurrentVariant 한 곳이 정한다). release 의 화면 판정은 그대로 서버 문 하나다.
// 바꾸는 것은 **로그인 화면의 단추 보이기뿐**이다(가입 화면의 길 · 서버 문 · 로그인 흐름 · 계정 삭제는 그대로). debug 조립의 서버 주소는 `.invalid`(§8-5)라
// 실서버 시험에는 실서버를 가리키는 debug 조립이 따로 필요하다(이 스위치가 주소를 바꾸지는 않는다).
package com.yehsung.aingcheck.android.auth

import android.content.Intent
import com.yehsung.aingcheck.android.app.AppVariant
import com.yehsung.aingcheck.android.app.AppVariantKind
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

object SocialLoginDebugOverride {
    /** Intent extra(boolean). */
    const val EXTRA_FORCE_SOCIAL_LOGIN: String = "com.yehsung.aingcheck.debug.FORCE_SOCIAL_LOGIN"

    private val _forced = MutableStateFlow(false)

    /** 로그인 화면이 서버 문과 상관없이 구글·애플 단추를 그릴까(debug 에서 켰을 때만 true). */
    val forced: StateFlow<Boolean> = _forced.asStateFlow()

    /** 이 변형이 스위치를 받는가 — debug 만. release · stub 은 언제나 false(시험이 잰다). */
    fun honored(variant: AppVariantKind = AppVariant.kind): Boolean = variant == AppVariantKind.DEBUG

    /** 들어온 Intent 의 스위치를 읽는다. 받지 않는 변형이면 아무것도 안 한다 · extra 가 없으면 지금 값 그대로. */
    fun apply(intent: Intent?, variant: AppVariantKind = AppVariant.kind) {
        if (!honored(variant)) return
        val incoming = intent ?: return
        if (!incoming.hasExtra(EXTRA_FORCE_SOCIAL_LOGIN)) return
        _forced.value = incoming.getBooleanExtra(EXTRA_FORCE_SOCIAL_LOGIN, false)
    }

    /** 시험 사이 되돌리기. */
    internal fun resetForTest() {
        _forced.value = false
    }
}
