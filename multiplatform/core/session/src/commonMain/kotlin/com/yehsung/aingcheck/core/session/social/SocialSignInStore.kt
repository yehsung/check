// 계약: server-contract.md §3-1(GoTrue `/authorize` + `token?grant_type=pkce` — 받은 세션은 adoptSignedInSession 길) · §9 · §13-5 · §13-6 M ·
//       인계 android-social-login-handoff.md §2 · WBS WP-16(A-20 — 시스템 브라우저 PKCE · verifier 한 번 · 늦은 복귀는 세대로 버림)
//
// 〔판 10 WP-16〕 구글·애플 로그인 한 번의 주인(앱에 하나 — 로그인 화면 · 계정 삭제 재로그인이 같은 것을 쓴다).
//   ① [start] — 로그인 한 번마다 새 verifier(플랫폼 CSPRNG 32바이트) · challenge → 로그인 주소를 브라우저로 연다(열 앱이 없으면 한 줄).
//   ② [handleCallback] — 셸이 `aingcheck://auth/callback` 을 넘긴다. 기다리는 로그인이 **없으면 버린다**(남이 지어낸 코드 · 늦은 복귀 · 두 번째 복귀).
//      코드면 그 로그인의 verifier 와 **한 번만** 교환한다 → 비밀번호 로그인과 같은 `adoptSignedInSession`. 오류면 한 줄.
//   ③ [browserDidReturn] — 복귀 없이 앱이 앞으로 왔다(사용자가 브라우저를 닫음) → 기다림을 버리고 단추 화면 그대로.
//   ④ [reauthenticate] — 계정 삭제 직전 같은 공급자로 다시 로그인(받은 세션은 들이지 않고 돌려준다 — 삭제가 그 토큰으로 나간다).
// 세대(serial)는 로그인마다 오른다. 교환이 끝났을 때 그 로그인이 이미 버려졌으면(새 로그인 · 취소 · 세션 바뀜) 받은 세션을 들이지 않고 닫는다.
// 코드 · verifier · 토큰은 어디에도 적지 않는다(로그 · 설정 없음 — 프로세스 메모리에만, 한 번 쓰면 버린다).
package com.yehsung.aingcheck.core.session.social

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.PKCE
import com.yehsung.aingcheck.core.net.SocialAuthPaths
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.net.exchangePKCE
import com.yehsung.aingcheck.core.net.signOut
import com.yehsung.aingcheck.core.net.socialAuthorizeURL
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.rethrowIfOwnCancellation
import com.yehsung.aingcheck.core.wire.SupabaseSession
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** 로그인 주소를 시스템 브라우저로 연다(Android `Intent.ACTION_VIEW` — WebView 금지). 열 앱이 없으면 false. */
fun interface SocialBrowserLauncher {
    fun open(url: String): Boolean
}

/** 삭제 직전 재로그인의 결과. */
sealed interface SocialReauthOutcome {
    /** 같은 공급자로 다시 로그인했다 — 이 세션(새 토큰)으로 삭제를 부른다. 같은 사람인지는 부르는 쪽(세션 스토어)이 잰다. */
    data class Reauthenticated(val session: SupabaseSession) : SocialReauthOutcome

    /** 사용자가 브라우저를 닫았다 · 다른 로그인이 이 기다림을 덮었다 — 아무 줄도 없이 그대로. */
    data object Cancelled : SocialReauthOutcome

    /** 열 브라우저가 없음 · 공급자 거절 · 교환 실패 — [message] 한 줄. */
    data class Failed(val message: String) : SocialReauthOutcome
}

/** 소셜 로그인 문구(해요체). */
object SocialText {
    fun providerName(provider: SocialProvider): String = when (provider) {
        SocialProvider.GOOGLE -> "구글"
        SocialProvider.APPLE -> "애플"
    }

    const val noBrowser: String = "로그인할 브라우저를 찾지 못했어요 · 브라우저 앱을 켠 뒤 다시 시도해 주세요"

    fun failed(provider: SocialProvider): String = "${providerName(provider)} 로그인을 마치지 못했어요 · 다시 시도해 주세요"

    fun cancelled(provider: SocialProvider): String = "${providerName(provider)} 로그인을 취소했어요"

    /**
     * 실패 복귀 한 줄. 사용자 취소(`access_denied`)는 취소 문구, 그 밖은 공급자 문구 — **복귀 주소의 글자(`error_description`)는 화면에 싣지 않는다.**
     * 〔WP-16 검토〕 `aingcheck://auth/callback?error=…&error_description=…` 은 아무 앱 · 아무 웹 페이지(BROWSABLE)나 쏠 수 있어, 로그인을 기다리는 동안
     * 남이 지은 한국어 문장('비밀번호를 …로 보내 주세요')이 이 앱의 안내 줄로 보이게 된다. 소셜 가입에 한국어 문구를 싣는 서버 거절은 계약에 없다
     * (§13-5 가입 전 훅은 이메일 가입만 거절).
     */
    fun callbackFailure(provider: SocialProvider, error: String?): String =
        if (error == "access_denied") cancelled(provider) else failed(provider)
}

class SocialSignInStore(
    private val session: SessionStore,
    private val launcher: SocialBrowserLauncher,
    /** 플랫폼 CSPRNG(Android `SecureRandom.nextBytes`). 시험은 고정 바이트를 넘긴다. */
    private val randomBytes: (Int) -> ByteArray,
    private val redirectTo: String = SocialAuthPaths.androidRedirect,
) {
    @Suppress("EnumEntryName")
    enum class Phase {
        /** 기다리는 로그인 없음. */
        idle,

        /** 브라우저를 열었고 복귀를 기다린다(단추는 켜 둔다 — 다시 누르면 새 로그인이 앞 것을 덮는다). */
        awaitingBrowser,

        /** 코드를 받아 교환 중(단추를 끈다). */
        exchanging,
    }

    private sealed interface Purpose {
        data object SignIn : Purpose
        class Reauth(val result: CompletableDeferred<SocialReauthOutcome>) : Purpose
    }

    private class Attempt(val serial: Int, val provider: SocialProvider, val verifier: String, val purpose: Purpose, val sessionGeneration: Int)

    private var attempt: Attempt? = null
    private var serial = 0

    /** 앞으로 온 뒤 걸어 둔 '기다림 버리기'(틈 — [browserDidReturn]). 새 로그인 · 끝 · 앱이 다시 뒤로 가면 거둔다. */
    private var returnWatch: Job? = null
    private val _phase = MutableStateFlow(Phase.idle)
    private val _notice = MutableStateFlow<String?>(null)
    private val _provider = MutableStateFlow<SocialProvider?>(null)

    val phase: Phase get() = _phase.value
    val phaseFlow: StateFlow<Phase> = _phase.asStateFlow()

    /** 로그인 화면 한 줄(로그인 길만 — 재로그인 결과는 [reauthenticate] 가 돌려준다). */
    val notice: String? get() = _notice.value
    val noticeFlow: StateFlow<String?> = _notice.asStateFlow()

    /** 지금 도는 로그인의 공급자(없으면 null). */
    val providerFlow: StateFlow<SocialProvider?> = _provider.asStateFlow()

    private val _signedInAccount = MutableStateFlow<String?>(null)

    /**
     * 이 실행에서 구글·애플 로그인으로 들인 마지막 계정 id. 셸의 온보딩 문이 그 계정의 첫 `app_bootstrap` 을 잠깐 기다린다(새 소셜 가입자가
     * 별명 화면 전에 탭을 한 번 보지 않게 — `me.display_name_pending` 은 그 응답에만 있다).
     */
    val signedInAccountFlow: StateFlow<String?> = _signedInAccount.asStateFlow()

    /** 단추를 끌까 — 교환 중일 때만(브라우저를 기다리는 동안은 켜 둔다: 복귀 신호를 못 받은 기기에서 단추가 영영 꺼지지 않게). */
    val isBusy: Boolean get() = _phase.value == Phase.exchanging

    /** 시험이 기다리는 마지막 교환 작업. */
    internal var lastExchange: Job? = null
        private set

    /** 로그인 화면의 [구글로 계속하기] · [애플로 계속하기]. 브라우저를 열었으면 true. 로그인 상태 · 교환 중이면 아무것도 안 한다. */
    fun start(provider: SocialProvider): Boolean {
        if (session.isSignedIn || _phase.value == Phase.exchanging) return false
        return begin(provider, Purpose.SignIn)
    }

    /**
     * 계정 삭제 직전 재로그인. 브라우저를 열고 복귀를 기다렸다가 받은 세션을 돌려준다(들이지 않는다). 로그인 상태가 아니면 실패.
     * 부르는 작업이 취소되면 기다림도 버린다.
     */
    suspend fun reauthenticate(provider: SocialProvider): SocialReauthOutcome {
        if (!session.isSignedIn) return SocialReauthOutcome.Failed(SessionText.signInAgain)
        if (_phase.value == Phase.exchanging) return SocialReauthOutcome.Failed(SocialText.failed(provider))
        val result = CompletableDeferred<SocialReauthOutcome>()
        val purpose = Purpose.Reauth(result)
        if (!begin(provider, purpose)) return SocialReauthOutcome.Failed(SocialText.noBrowser)
        try {
            return result.await()
        } finally {
            // 부른 쪽이 취소됐으면 이 기다림을 버린다(늦은 복귀가 아무 데도 닿지 않게).
            if (attempt?.purpose === purpose) clear()
        }
    }

    private fun begin(provider: SocialProvider, purpose: Purpose): Boolean {
        // 앞 로그인은 덮는다(재로그인을 기다리던 쪽에는 '취소').
        attempt?.let { finish(it, SocialReauthOutcome.Cancelled) }
        serial += 1
        val verifier = PKCE.verifier(randomBytes(PKCE.VERIFIER_BYTES))
        val url = session.service.socialAuthorizeURL(provider, redirectTo, PKCE.challenge(verifier))
        val next = Attempt(serial, provider, verifier, purpose, session.sessionGeneration)
        attempt = next
        _provider.value = provider
        _phase.value = Phase.awaitingBrowser
        if (purpose is Purpose.SignIn) _notice.value = null
        val opened = try {
            launcher.open(url)
        } catch (error: Throwable) {
            if (error is kotlin.coroutines.cancellation.CancellationException) throw error
            false
        }
        if (!opened) {
            clear()
            if (purpose is Purpose.SignIn) _notice.value = SocialText.noBrowser
            if (purpose is Purpose.Reauth) purpose.result.complete(SocialReauthOutcome.Failed(SocialText.noBrowser))
            return false
        }
        return true
    }

    /**
     * 셸이 받은 `aingcheck://…` 하나. 로그인 복귀 주소면 **true**(다른 라우트로 넘기지 않는다 — 버린 복귀도 true), 아니면 false.
     * 기다리는 로그인이 없거나(늦은 · 두 번째 · 지어낸 복귀) 세션 세대가 바뀌었으면 버린다.
     */
    fun handleCallback(url: String): Boolean {
        val callback = SocialAuthCallback.parse(url) ?: return false
        val current = attempt ?: return true
        if (_phase.value != Phase.awaitingBrowser) return true
        if (current.sessionGeneration != session.sessionGeneration) {
            finish(current, SocialReauthOutcome.Cancelled)
            return true
        }
        when (callback) {
            is SocialAuthCallback.Failure -> {
                val line = SocialText.callbackFailure(current.provider, callback.error)
                finish(current, SocialReauthOutcome.Failed(line))
                if (current.purpose is Purpose.SignIn) _notice.value = line
            }
            is SocialAuthCallback.Code -> {
                _phase.value = Phase.exchanging
                lastExchange = session.scope.launch { exchange(current, callback.code) }
            }
        }
        return true
    }

    private suspend fun exchange(current: Attempt, code: String) {
        val grant = try {
            session.service.exchangePKCE(code, current.verifier)
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            if (attempt !== current) return
            val line = when (AuthErrorRules.classify(error)) {
                AuthErrorDisposition.cancelled -> null
                AuthErrorDisposition.transient -> SessionText.network
                AuthErrorDisposition.fatal -> SocialText.failed(current.provider)
            }
            finish(current, line?.let { SocialReauthOutcome.Failed(it) } ?: SocialReauthOutcome.Cancelled)
            if (current.purpose is Purpose.SignIn) _notice.value = line
            return
        }
        // 늦은 교환: 그 사이 새 로그인 · 취소 · 로그아웃(세대) — 받은 세션을 들이지 않고 서버 쪽만 닫는다.
        if (attempt !== current || current.sessionGeneration != session.sessionGeneration) {
            if (attempt === current) finish(current, SocialReauthOutcome.Cancelled)
            session.service.signOut(grant.session.accessToken)
            return
        }
        when (val purpose = current.purpose) {
            Purpose.SignIn -> {
                clear()
                if (session.isSignedIn) {
                    // 그 사이 다른 길(비밀번호)로 이미 들어왔다 — 두 번째 세션은 닫는다.
                    session.service.signOut(grant.session.accessToken)
                    return
                }
                _signedInAccount.value = grant.session.userID
                session.adoptSignedInSession(grant.session, grant.email)
            }
            is Purpose.Reauth -> {
                clear()
                purpose.result.complete(SocialReauthOutcome.Reauthenticated(grant.session))
            }
        }
    }

    /**
     * 복귀 없이 앱이 앞으로 왔다(브라우저를 닫음 · 뒤로가기). 기다리던 로그인을 [RETURN_GRACE_MILLIS] 뒤에 버린다 — 교환 중이면 그대로 둔다.
     * 〔WP-16 검토〕 바로 버리지 않는다: 앞으로 오기가 복귀 Intent 보다 먼저 닿는 기기 · 브라우저(느린 리디렉트가 막 넘어오는 중에 사용자가 앱을
     * 먼저 연 경우)에서 진짜 코드가 버려져 '아무 일도 안 일어난' 로그인이 된다. 그 틈 안에 온 복귀는 받는다. 틈 안에 앱이 다시 뒤로 가면
     * ([appDidLeaveForeground] — 브라우저로 돌아감) 버리기를 거둔다. 단추는 기다리는 동안에도 켜져 있어(다시 누르면 새 로그인) 틈이 화면을 막지 않는다.
     */
    fun browserDidReturn() {
        val current = attempt ?: return
        if (_phase.value != Phase.awaitingBrowser) return
        returnWatch?.cancel()
        returnWatch = session.scope.launch {
            delay(RETURN_GRACE_MILLIS)
            if (attempt === current && _phase.value == Phase.awaitingBrowser) finish(current, SocialReauthOutcome.Cancelled)
        }
    }

    /** 앱이 다시 뒤로 갔다(브라우저로 돌아감 · 다른 앱) — 앞으로 온 뒤 걸어 둔 '버리기'를 거둔다. 기다리는 로그인은 그대로(복귀를 계속 받는다). */
    fun appDidLeaveForeground() {
        returnWatch?.cancel()
        returnWatch = null
    }

    /** 화면을 떠남 · 로그아웃 — 기다림과 한 줄을 버린다(교환 중이면 늦은 교환이 세션을 들이지 않게 된다). */
    fun cancel() {
        attempt?.let { finish(it, SocialReauthOutcome.Cancelled) }
        _notice.value = null
    }

    /** 로그인 화면 한 줄 지우기(다른 단추를 눌렀을 때). */
    fun clearNotice() {
        _notice.value = null
    }

    private fun finish(current: Attempt, outcome: SocialReauthOutcome) {
        if (attempt === current) clear()
        (current.purpose as? Purpose.Reauth)?.result?.complete(outcome)
    }

    private fun clear() {
        attempt = null
        _phase.value = Phase.idle
        _provider.value = null
        returnWatch?.cancel()
        returnWatch = null
    }

    companion object {
        /**
         * 앞으로 온 뒤 복귀를 더 기다리는 틈. 브라우저의 리디렉트 → 복귀 Intent 는 보통 앞으로 오기와 같은 순간(onNewIntent 가 onResume 앞)이라
         * 짧게 둔다 — 브라우저를 닫은 사람에게 재로그인(계정 삭제) '취소' 줄이 늦게 서는 것 말고는 보이는 차이가 없다.
         */
        const val RETURN_GRACE_MILLIS: Long = 1_500
    }
}
