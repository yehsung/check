// 계약: server-contract.md §13-5(새 판 화면 — `features.social_login` 일 때만 구글·애플 단추) · ◇20 · ◇42(로그인 전 문 = client_release.features) · WBS WP-16
//
// 〔판 10 WP-16 검토〕 켜는 날 전에 구글·애플 로그인을 손으로 시험하는 스위치 — **debug 변형과 QA 시험 판에서만** 산다.
// 로그인 전 단추는 `client_release('android').features.social_login` 을 보는데, 서버는 그 값을 켜는 날까지 anon(일반 쪽)에 false 로 준다(숨김 쪽 Phase B
// 값은 로그인 **뒤** app_bootstrap 에만 온다). 그래서 숨김 시험 계정도 켜는 날 전에는 안드로이드 소셜 로그인을 눌러 볼 길이 없다 — 이 스위치가 그 길이다.
//   켜기: `adb shell am start -n com.yehsung.aingcheck/com.yehsung.aingcheck.android.shell.MainActivity --ez com.yehsung.aingcheck.debug.FORCE_SOCIAL_LOGIN true`
//   끄기: 같은 명령에 `false` · 또는 프로세스를 끝냄(값은 메모리에만 — 설정 · 디스크에 남기지 않는다).
// stub · 보통 release 변형은 Intent 를 읽지도 않는다([honored] — 변형은 소스셋의 CurrentVariant 한 곳, QA 는 BuildConfig.QA_FORCE_SOCIAL 이 정한다).
// 보통 release 의 화면 판정은 그대로 서버 문 하나다.
// 바꾸는 것은 **로그인 화면의 단추 보이기뿐**이다(가입 화면의 길 · 서버 문 · 로그인 흐름 · 계정 삭제는 그대로). debug 조립의 서버 주소는 `.invalid`(§8-5)라
// 실서버 시험은 아래 QA 시험 판으로 한다(이 스위치가 주소를 바꾸지는 않는다).
//
// 〔11-28 QA 시험 판 — 대표 #d_f2ORsvVLohMK〕 release 변형 + BuildConfig.QA_FORCE_SOCIAL(Gradle 속성 aingcheck.qa.forceSocial — release-android.sh qa 만 켠다):
//   운영 서버를 가리키는 R8 판인데 **처음부터 켠 채로** 뜬다(adb 없이 앱만 띄우면 단추가 보인다). extra 도 받는다(`false` 로 닫힌 문 화면을 견줄 수 있다).
//   로그인 화면 오른쪽 위에 '시험용' 표식을 단다(SessionEntries.LoginEntry). 이 판은 Play 에 못 오른다 — 버리는 키 서명 · AAB 없음 ·
//   Play 판(release-android.sh build)의 dex 판정이 QA_FORCE_SOCIAL=false 를 요구한다.
package com.yehsung.aingcheck.android.auth

import android.content.Intent
import com.yehsung.aingcheck.android.BuildConfig
import com.yehsung.aingcheck.android.app.AppVariant
import com.yehsung.aingcheck.android.app.AppVariantKind
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

object SocialLoginDebugOverride {
    /** Intent extra(boolean). */
    const val EXTRA_FORCE_SOCIAL_LOGIN: String = "com.yehsung.aingcheck.debug.FORCE_SOCIAL_LOGIN"

    /** QA 시험 판 표식 글자 · 시험 꼬리표(로그인 화면 — [qaBuild] 일 때만). */
    const val QA_MARKER_TEXT: String = "시험용"
    const val QA_MARKER_TAG: String = "login:qaMarker"

    /**
     * QA 시험 판인가 — release 변형이고 BuildConfig.QA_FORCE_SOCIAL 이 켜졌을 때만(release-android.sh qa). debug · stub · 보통 release 는 false.
     * debug · stub 의 BuildConfig 값은 언제나 false 다(build.gradle.kts defaultConfig — QaBuildFlagTest).
     */
    fun qaBuild(variant: AppVariantKind = AppVariant.kind, qaForceSocial: Boolean = BuildConfig.QA_FORCE_SOCIAL): Boolean =
        variant == AppVariantKind.RELEASE && qaForceSocial

    /** 처음 값 — QA 시험 판은 켠 채로, 그 밖은 꺼진 채로 시작한다. */
    internal fun initiallyForced(variant: AppVariantKind = AppVariant.kind, qaForceSocial: Boolean = BuildConfig.QA_FORCE_SOCIAL): Boolean =
        qaBuild(variant, qaForceSocial)

    private val _forced = MutableStateFlow(initiallyForced())

    /** 로그인 화면이 서버 문과 상관없이 구글·애플 단추를 그릴까(debug 에서 켰을 때 · QA 시험 판에서 끄지 않았을 때만 true). */
    val forced: StateFlow<Boolean> = _forced.asStateFlow()

    /** 이 판이 스위치를 받는가 — debug · QA 시험 판만. stub · 보통 release 는 언제나 false(시험이 잰다). */
    fun honored(variant: AppVariantKind = AppVariant.kind, qaForceSocial: Boolean = BuildConfig.QA_FORCE_SOCIAL): Boolean =
        variant == AppVariantKind.DEBUG || qaBuild(variant, qaForceSocial)

    /** 들어온 Intent 의 스위치를 읽는다. 받지 않는 판이면 아무것도 안 한다 · extra 가 없으면 지금 값 그대로. */
    fun apply(intent: Intent?, variant: AppVariantKind = AppVariant.kind, qaForceSocial: Boolean = BuildConfig.QA_FORCE_SOCIAL) {
        if (!honored(variant, qaForceSocial)) return
        val incoming = intent ?: return
        if (!incoming.hasExtra(EXTRA_FORCE_SOCIAL_LOGIN)) return
        _forced.value = incoming.getBooleanExtra(EXTRA_FORCE_SOCIAL_LOGIN, false)
    }

    /** 시험 사이 되돌리기 — 그 판의 처음 값으로(호스트 시험은 debug 라 false). */
    internal fun resetForTest(variant: AppVariantKind = AppVariant.kind, qaForceSocial: Boolean = BuildConfig.QA_FORCE_SOCIAL) {
        _forced.value = initiallyForced(variant, qaForceSocial)
    }
}
