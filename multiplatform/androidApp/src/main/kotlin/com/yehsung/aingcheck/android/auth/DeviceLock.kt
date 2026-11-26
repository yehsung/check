// 계약: 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기"('그게 안 되면 브라우저를 열기 전에 기기 잠금을 한 번 더') · 권고안 social-reauth-delete-limits.md ①
//
// 〔판 10 · 11-27〕 저장된 로그인을 쓰지 않는 창(EphemeralCustomTabs)을 확실히 열 수 없는 기기에서, 계정 삭제 다시 확인의 일반 브라우저를 열기 **전에**
// 기기 잠금을 한 번 확인한다. 플랫폼 API 만 쓴다(androidx.biometric 은 새 의존성 — 쓰지 않는다):
//   - API 30+ · USE_BIOMETRIC 권한 · `BiometricManager.canAuthenticate(BIOMETRIC_STRONG or DEVICE_CREDENTIAL)` 이 SUCCESS →
//     `android.hardware.biometrics.BiometricPrompt`(BIOMETRIC_STRONG or DEVICE_CREDENTIAL — 지문 · 얼굴 · PIN · 패턴 · 비밀번호 중 하나). 취소되면 CancellationSignal 로 닫는다.
//   - 그 밖(API 26~29 — 조합 BIOMETRIC_STRONG|DEVICE_CREDENTIAL 이 30 전에는 없다 · 위 조건이 하나라도 안 맞음) → `KeyguardManager.createConfirmDeviceCredentialIntent`
//     (기기 잠금 확인 화면 — MainActivity 의 결과 받개로 RESULT_OK 를 본다). 이 화면은 앱이 닫을 수 없어 그만두면 늦은 답만 버린다.
//   - 잠금이 아예 없는 기기(`KeyguardManager.isDeviceSecure` 거짓) → NO_SECURE_LOCK(일반 브라우저를 그대로 연다 — 확인할 것이 없다. 코어 SocialReauthWindow 머리말).
//   - 확인 화면을 띄울 Activity 가 없음 · 시스템 서비스 없음 · 사용자 취소 → DECLINED(열지 않는다 — 확인 못 하면 지우지 않는다).
//   - 〔11-27 검토〕 BiometricPrompt 가 사람의 취소가 아닌 오류(하드웨어 없음 · 잠김 · 띄우기 실패 등)로 끝나면 KeyguardManager 확인 화면으로 한 번 넘어간다
//     — 기기 탓에 늘 실패하는 BiometricPrompt 때문에 그 기기에서 계정을 영영 못 지우는 일이 없게(삭제 경로는 늘 열려 있어야 한다).
package com.yehsung.aingcheck.android.auth

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import androidx.annotation.RequiresApi
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.social.DeviceLockResult
import com.yehsung.aingcheck.core.session.social.SocialText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.lang.ref.WeakReference
import kotlin.coroutines.resume

/** 기기 잠금 확인 길 고르기(순수 — 시험이 표로 잰다). */
object DeviceLockRules {
    enum class Route {
        /** 잠금이 없다 — 확인할 것이 없다(일반 브라우저를 그대로 연다). */
        NONE,

        /** API 30+ 시스템 BiometricPrompt(BIOMETRIC_STRONG or DEVICE_CREDENTIAL). */
        BIOMETRIC_PROMPT,

        /** KeyguardManager 기기 잠금 확인 화면(API 26~29 · BiometricPrompt 를 쓸 수 없을 때). */
        KEYGUARD_INTENT,
    }

    /** BiometricPrompt 오류 중 '사람이 그만둠'(BIOMETRIC_ERROR_CANCELED 5 · USER_CANCELED 10 · NEGATIVE_BUTTON 13) — 이것만 DECLINED, 나머지는 KeyguardManager 로 넘어간다. */
    private val userCancelErrors: Set<Int> = setOf(5, 10, 13)

    fun biometricErrorFallsBackToKeyguard(errorCode: Int): Boolean = errorCode !in userCancelErrors

    /** `setAllowedAuthenticators`(BIOMETRIC_STRONG | DEVICE_CREDENTIAL 조합)가 생긴 판(Build.VERSION_CODES.R). */
    const val BIOMETRIC_PROMPT_MIN_SDK: Int = 30

    /**
     * [biometricPromptUsable] = USE_BIOMETRIC 권한이 있고 `canAuthenticate(BIOMETRIC_STRONG or DEVICE_CREDENTIAL)` 가 SUCCESS(부르는 쪽이 API 30+ 에서만 잰다).
     * 매니페스트에서 USE_BIOMETRIC 을 빼면 이 값이 거짓이 되어 모든 판이 KEYGUARD_INTENT 로 간다(되돌리기 한 줄).
     */
    fun route(sdkInt: Int, deviceSecure: Boolean, biometricPromptUsable: Boolean): Route = when {
        !deviceSecure -> Route.NONE
        sdkInt >= BIOMETRIC_PROMPT_MIN_SDK && biometricPromptUsable -> Route.BIOMETRIC_PROMPT
        else -> Route.KEYGUARD_INTENT
    }
}

/**
 * 다시 확인 창이 쓰는 지금 Activity(MainActivity 가 onCreate 에 걸고 onDestroy 에 거둔다). 기기 잠금 확인 화면(BiometricPrompt · KeyguardManager)과
 * Custom Tab 을 이 Activity 에서 띄운다 — 앱 문맥으로 띄우면 탭이 다른 작업에 남고, 확인 화면은 결과를 받을 곳이 없다.
 */
class ReauthActivityHost {
    private var current: WeakReference<Activity>? = null
    private var confirmer: (suspend (Intent) -> Boolean)? = null

    /** 살아 있는 Activity(끝나는 중 · 부서진 것은 없음으로 본다). */
    val activity: Activity?
        get() = current?.get()?.takeUnless { it.isFinishing || it.isDestroyed }

    /** KeyguardManager 확인 화면을 띄우고 RESULT_OK 인지 돌려주는 길(MainActivity 의 결과 받개). Activity 가 없으면 null. */
    val credentialConfirmer: (suspend (Intent) -> Boolean)?
        get() = confirmer.takeIf { activity != null }

    fun attach(activity: Activity, confirmCredential: suspend (Intent) -> Boolean) {
        current = WeakReference(activity)
        confirmer = confirmCredential
    }

    fun detach(activity: Activity) {
        if (current?.get() === activity) {
            current = null
            confirmer = null
        }
    }
}

/**
 * 기기 잠금 확인 한 번(위 머리말). 메인 스레드에서 돈다. [biometricPromptUsable] 은 시험이 갈래(BiometricPrompt ↔ KeyguardManager)를 고르려고 바꾼다
 * (Robolectric 은 지문 하드웨어를 흉내 내지 않는다). 기본값 = API 30+ ∧ USE_BIOMETRIC ∧ canAuthenticate(BIOMETRIC_STRONG or DEVICE_CREDENTIAL) == SUCCESS.
 */
class AndroidDeviceLock(
    private val app: Context,
    private val host: ReauthActivityHost,
    private val biometricPromptUsable: () -> Boolean = { defaultBiometricPromptUsable(app) },
) {
    suspend fun confirm(provider: SocialProvider): DeviceLockResult = withContext(Dispatchers.Main.immediate) {
        val keyguard = app.getSystemService(KeyguardManager::class.java) ?: return@withContext DeviceLockResult.DECLINED
        val sdk = Build.VERSION.SDK_INT
        val usable = sdk >= DeviceLockRules.BIOMETRIC_PROMPT_MIN_SDK && biometricPromptUsable()
        when (DeviceLockRules.route(sdk, keyguard.isDeviceSecure, usable)) {
            DeviceLockRules.Route.NONE -> DeviceLockResult.NO_SECURE_LOCK
            DeviceLockRules.Route.BIOMETRIC_PROMPT -> {
                val activity = host.activity ?: return@withContext DeviceLockResult.DECLINED
                biometricPrompt(activity, provider) ?: keyguardConfirm(keyguard, provider)
            }
            DeviceLockRules.Route.KEYGUARD_INTENT -> keyguardConfirm(keyguard, provider)
        }
    }

    private suspend fun keyguardConfirm(keyguard: KeyguardManager, provider: SocialProvider): DeviceLockResult {
        @Suppress("DEPRECATION") // API 29 에서 권장 해제 — 26~28 에는 다른 길이 없고, 30+ 는 BiometricPrompt 를 못 쓸 때만 온다.
        // null 은 플랫폼이 '잠금 없음'일 때만 준다 — 방금 잠금이 있다고 했으니 어긋남이다: 확인 못 했으면 열지 않는다.
        val intent = keyguard.createConfirmDeviceCredentialIntent(SocialText.deviceLockTitle, SocialText.deviceLockDescription(provider))
            ?: return DeviceLockResult.DECLINED
        val launch = host.credentialConfirmer ?: return DeviceLockResult.DECLINED
        return if (launch(intent)) DeviceLockResult.CONFIRMED else DeviceLockResult.DECLINED
    }


    /** CONFIRMED · DECLINED(사람이 그만둠), 또는 null = 사람 탓이 아닌 오류로 못 띄움/못 끝냄 → 부르는 쪽이 KeyguardManager 로 넘어간다. */
    @RequiresApi(30)
    private suspend fun biometricPrompt(activity: Activity, provider: SocialProvider): DeviceLockResult? =
        suspendCancellableCoroutine { cont ->
            val signal = CancellationSignal()
            val prompt = BiometricPrompt.Builder(activity)
                .setTitle(SocialText.deviceLockTitle)
                .setDescription(SocialText.deviceLockDescription(provider))
                .setAllowedAuthenticators(AUTHENTICATORS)
                .build()
            val callback = object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) {
                    if (cont.isActive) cont.resume(DeviceLockResult.CONFIRMED)
                }

                // 사람이 그만둠 → DECLINED(열지 않는다). 잠김(시도 초과) · 하드웨어 없음 · 그 밖 → null(KeyguardManager 로 한 번 더).
                // 한 번 틀린 지문(onAuthenticationFailed)은 창이 그대로 다시 받는다.
                override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                    if (cont.isActive) {
                        cont.resume(if (DeviceLockRules.biometricErrorFallsBackToKeyguard(errorCode)) null else DeviceLockResult.DECLINED)
                    }
                }
            }
            cont.invokeOnCancellation { signal.cancel() }
            try {
                prompt.authenticate(signal, activity.mainExecutor, callback)
            } catch (_: RuntimeException) {
                if (cont.isActive) cont.resume(null)
            }
        }

    companion object {
        /** 컴파일 때 박히는 정수(BIOMETRIC_STRONG 0x0F · DEVICE_CREDENTIAL 0x8000) — API 30+ 길에서만 쓴다. */
        private const val AUTHENTICATORS: Int = BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL

        fun defaultBiometricPromptUsable(app: Context): Boolean {
            if (Build.VERSION.SDK_INT < DeviceLockRules.BIOMETRIC_PROMPT_MIN_SDK) return false
            if (app.checkSelfPermission(Manifest.permission.USE_BIOMETRIC) != PackageManager.PERMISSION_GRANTED) return false
            return canAuthenticate(app)
        }

        @RequiresApi(30)
        private fun canAuthenticate(app: Context): Boolean = try {
            val manager = app.getSystemService(BiometricManager::class.java)
            manager?.canAuthenticate(AUTHENTICATORS) == BiometricManager.BIOMETRIC_SUCCESS
        } catch (_: RuntimeException) {
            false
        }
    }
}
