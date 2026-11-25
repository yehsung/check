// 계약: server-contract.md §1-8 · §3-1 `confirm_age(p_terms_version default null)` · §13-6 A(legacy 에서도 ok) · §13-7(2026-11-26 약관 판 글자)
//       checkcore-group-layer.md §4-1(confirmAge — 함수 없음 → 확인 화면 안 띄움) · WBS WP-04 · A-22 · A-23
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.confirmAge
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.app.TermsVersion
import com.yehsung.aingcheck.core.session.rethrowIfOwnCancellation
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * 한 번 확인을 띄울지의 순수 판정(시험이 표로 잰다).
 *
 * | 조건 | 결과 |
 * |---|---|
 * | 로그아웃 · 이 계정의 `app_bootstrap` 을 쥔 적 없음(`me` 없음) | 안 띄움 |
 * | legacy 모드(A-22 — 켜기 전에는 옛 판과 같은 화면) | 안 띄움 |
 * | `me.age_confirmed == false` | 띄움 |
 * | 서버 판(`release.terms_version`)이 있고 `me.terms_version` 이 그와 다름(null 포함 — §13-7) | 띄움 |
 * | 그 밖(칸이 없어 모름 포함) | 안 띄움 — 모르는 것으로 사람을 막지 않는다 |
 *
 * 띄울 때 싣는 판은 서버 판, 없으면 [TermsVersion.current](A-23).
 */
object AgeTermsConfirmRules {
    /** 서버가 지금 시행 중이라는 판(이 계정의 `app_bootstrap.release.terms_version`). 없거나 빈 글자면 null. */
    fun serverTermsVersion(state: ServerGateState): String? {
        if (state.accountID == null) return null
        return state.bootstrap?.release?.termsVersion?.trim()?.takeIf { it.isNotEmpty() }
    }

    /** 띄울 판(null = 안 띄움). */
    fun pendingTermsVersion(state: ServerGateState): String? {
        val me = state.me ?: return null
        if (!state.isGroupMode) return null
        val server = serverTermsVersion(state)
        val ageMissing = me.ageConfirmed == false
        val termsBehind = server != null && me.termsVersion?.trim() != server
        if (!ageMissing && !termsBehind) return null
        return TermsVersion.resolve(server)
    }
}

/**
 * 기존 사용자 **한 번 확인**(만 14세 + 새 약관 판 — SF-09). 셸의 온보딩 문(별명 정하기[WP-16] → 이 확인 → 탭)이 [pendingTermsVersion] 이 있으면
 * 탭 대신 확인 화면을 그린다. [확인했어요] → `confirm_age(p_terms_version)` → ok 면 이 계정·판을 '마침'으로 적고 서버 문을 다시 읽는다
 * (다시 읽기가 `me.age_confirmed=true` · `me.terms_version` 을 가져올 때까지 화면이 깜박여 되돌아오지 않게).
 *
 * - 함수 없는 서버(404 · PGRST202 → null): 이 실행 동안 이 계정에는 띄우지 않는다(checkcore §4-1 — 사람을 막을 근거가 없다).
 * - ok 아닌 상태 · 망 실패: 화면에 머물고 한 줄로 알린다(다시 누를 수 있다).
 * - 늦은 답(로그아웃 · 계정 바뀜)은 버린다.
 */
class AgeTermsConfirmStore(private val session: SessionStore) {
    /** 이 계정에서 확인을 마쳤거나(판 있음) 띄울 수 없는 서버였다(판 null). */
    data class Settled(val userID: String, val termsVersion: String?)

    val ageConfirmed: MutableStateFlow<Boolean> = MutableStateFlow(false)
    val termsAgreed: MutableStateFlow<Boolean> = MutableStateFlow(false)

    private val _notice = MutableStateFlow<String?>(null)
    private val _isSubmitting = MutableStateFlow(false)
    private val _settled = MutableStateFlow<Settled?>(null)

    val notice: String? get() = _notice.value
    val noticeFlow: StateFlow<String?> = _notice.asStateFlow()
    val isSubmitting: Boolean get() = _isSubmitting.value
    val isSubmittingFlow: StateFlow<Boolean> = _isSubmitting.asStateFlow()

    /** 화면이 구독한다(마친 뒤 서버 문 다시 읽기가 오기 전에도 확인 화면을 내리려고). */
    val settledFlow: StateFlow<Settled?> = _settled.asStateFlow()

    /** 띄울 판(null = 안 띄움). [state] 는 서버 문 상태(화면은 흐름에서 받은 값을 넘긴다). */
    fun pendingTermsVersion(state: ServerGateState = session.serverGate.state, settled: Settled? = _settled.value): String? {
        val version = AgeTermsConfirmRules.pendingTermsVersion(state) ?: return null
        val user = state.accountID ?: return null
        if (settled != null && settled.userID == user && (settled.termsVersion == null || settled.termsVersion == version)) return null
        return version
    }

    val needsConfirm: Boolean get() = pendingTermsVersion() != null

    /** 주 버튼을 켜 둘까(막는 일은 [submit] 의 가드). */
    val canSubmit: Boolean get() = !_isSubmitting.value && ageConfirmed.value && termsAgreed.value

    /** 가드에 걸리면 문구를 세우고 null. 띄울 것이 없으면(이미 마침 · legacy) null. */
    fun submit(): Job? {
        if (_isSubmitting.value) return null
        val state = session.serverGate.state
        val version = pendingTermsVersion(state) ?: return null
        val user = state.accountID ?: return null
        if (!ageConfirmed.value) {
            _notice.value = AgeTermsText.ageRequired
            return null
        }
        if (!termsAgreed.value) {
            _notice.value = AgeTermsText.termsRequired
            return null
        }
        _notice.value = null
        _isSubmitting.value = true
        val generation = session.sessionGeneration
        val job = session.scope.launch(start = CoroutineStart.LAZY) { perform(user, version, generation) }
        job.start()
        return job
    }

    private suspend fun perform(user: String, version: String, generation: Int) {
        val response = try {
            session.withSessionRetry { s -> session.service.confirmAge(s.accessToken, version) }
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            if (generation != session.sessionGeneration) return
            _isSubmitting.value = false
            _notice.value = when (AuthErrorRules.classify(error)) {
                AuthErrorDisposition.cancelled -> null
                AuthErrorDisposition.transient -> SessionText.network
                AuthErrorDisposition.fatal -> AgeTermsText.failed
            }
            return
        }
        // 늦은 답: 그 사이 로그아웃했거나 다른 계정으로 바뀌었다 — 그 사람의 화면을 바꾸지 않는다.
        if (generation != session.sessionGeneration || session.userID != user) return
        _isSubmitting.value = false
        when {
            response == null -> {
                _settled.value = Settled(user, null)
                clearChecks()
            }
            response.isOK -> {
                _settled.value = Settled(user, version)
                clearChecks()
                session.recheckServerGate(ServerGateRecheckReason.signedIn)
            }
            else -> _notice.value = AgeTermsText.failed
        }
    }

    /**
     * 마친 뒤 두 체크를 내린다. 같은 실행에서 새 약관 판이 와 화면이 다시 서면(§13-7) **새 판 동의는 사람이 다시 직접 체크해야 한다** —
     * 앞 판의 체크가 남아 있으면 미리 체크된 동의가 된다(SF-09, 가입 화면 체크도 기본 꺼짐).
     */
    private fun clearChecks() {
        ageConfirmed.value = false
        termsAgreed.value = false
    }
}
