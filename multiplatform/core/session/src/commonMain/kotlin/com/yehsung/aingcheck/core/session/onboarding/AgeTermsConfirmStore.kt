// 계약: server-contract.md §1-8 · §3-1 `confirm_age(p_terms_version default null)` · §13-6 A(legacy 에서도 ok) · §13-7(2026-11-26 약관 판 글자)
//       checkcore-group-layer.md §4-1(confirmAge — 함수 없음 → 확인 화면 안 띄움) · WBS WP-04 · A-22 · A-23
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.confirmAge
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.session.SessionStore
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
 * 탭 대신 확인 화면을 그린다. [확인] → `confirm_age(p_terms_version)` → ok 면 이 계정·판을 '마침'으로 적고 서버 문을 다시 읽는다
 * (다시 읽기가 `me.age_confirmed=true` · `me.terms_version` 을 가져올 때까지 화면이 깜박여 되돌아오지 않게).
 *
 * - 함수 없는 서버(404 · PGRST202 → null): 이 실행 동안 이 계정에는 띄우지 않는다(checkcore §4-1 — 사람을 막을 근거가 없다).
 * - ok 아닌 상태 · 망 실패: 화면에 머물고 한 줄로 알린다(다시 누를 수 있다 — 아이폰처럼 어느 실패든 같은 한 줄 [AgeTermsText.failed]).
 * - 늦은 답(로그아웃 · 계정 바뀜)은 버린다.
 *
 * 단계(아이폰 `GroupConsentState.Stage` 와 같다): [Stage.ask](체크 둘 · [확인] · [만 14세가 안 됐어요]) ↔ [Stage.under14](쓸 수 없다는 안내 +
 * [로그아웃] [계정 삭제] [돌아가기] — 대표 #d_OmMkwSxy2YaR). under14 는 **confirm_age 를 부르지 않는다** — 서버의 `age_confirmed` 가 false 로
 * 남아 로그아웃 뒤 다시 로그인해도 확인 화면이 다시 선다. 고른 단계는 (계정 · 판 · 세션 세대)에 묶인다: 판이 바뀌거나([syncPending] · [stage]) 로그아웃하면 ask 로 돌아간다.
 */
class AgeTermsConfirmStore(private val session: SessionStore) {
    /** 이 계정에서 확인을 마쳤거나(판 있음) 띄울 수 없는 서버였다(판 null). */
    data class Settled(val userID: String, val termsVersion: String?)

    /** 확인 화면의 단계(아이폰 `GroupConsentState.Stage`). */
    @Suppress("EnumEntryName")
    enum class Stage {
        /** 체크 둘 · [확인] · [만 14세가 안 됐어요]. */
        ask,

        /** '만 14세가 안 됐어요'를 골랐다 — 쓸 수 없다는 안내 + [로그아웃] [계정 삭제] [돌아가기]. */
        under14,
    }

    /** '만 14세가 안 됐어요'를 고른 계정 · 그때의 판 · 세션 세대(로그아웃하면 세대가 올라 저절로 풀린다). */
    data class Under14Choice(val userID: String, val termsVersion: String, val generation: Int)

    val ageConfirmed: MutableStateFlow<Boolean> = MutableStateFlow(false)
    val termsAgreed: MutableStateFlow<Boolean> = MutableStateFlow(false)

    private val _notice = MutableStateFlow<String?>(null)
    private val _isSubmitting = MutableStateFlow(false)
    private val _settled = MutableStateFlow<Settled?>(null)
    private val _under14 = MutableStateFlow<Under14Choice?>(null)

    val notice: String? get() = _notice.value
    val noticeFlow: StateFlow<String?> = _notice.asStateFlow()
    val isSubmitting: Boolean get() = _isSubmitting.value
    val isSubmittingFlow: StateFlow<Boolean> = _isSubmitting.asStateFlow()

    /** 화면이 구독한다(마친 뒤 서버 문 다시 읽기가 오기 전에도 확인 화면을 내리려고). */
    val settledFlow: StateFlow<Settled?> = _settled.asStateFlow()

    /** 화면이 구독한다(단계를 다시 그리려고). 값 자체보다 [stage] 판정을 쓴다. */
    val under14Flow: StateFlow<Under14Choice?> = _under14.asStateFlow()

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

    /**
     * 지금 단계. [termsVersion] 은 화면에 선 판(셸이 고른 [pendingTermsVersion]). 고른 판과 다르거나 · 다른 계정이거나 · 로그아웃(세대가 오름)했으면 ask
     * (아이폰: 새 판이 오면 새 상태 = ask, 로그아웃 사슬이 상태를 지운다).
     */
    fun stage(termsVersion: String?, choice: Under14Choice? = _under14.value): Stage {
        if (termsVersion == null || choice == null) return Stage.ask
        val same = choice.termsVersion == termsVersion && choice.userID == session.userID && choice.generation == session.sessionGeneration
        return if (same) Stage.under14 else Stage.ask
    }

    /** '만 14세가 안 됐어요'(아이폰 `chooseUnder14`). **confirm_age 를 부르지 않는다.** 보내는 중에는 막는다(아이폰은 그 단추가 꺼진다). */
    fun chooseUnder14(termsVersion: String) {
        if (_isSubmitting.value) return
        val user = session.userID ?: return
        _under14.value = Under14Choice(user, termsVersion, session.sessionGeneration)
    }

    /** [돌아가기](아이폰 `backFromUnder14`) — 체크 단계로. */
    fun backFromUnder14() {
        _under14.value = null
    }

    /**
     * 셸이 띄울 판이 바뀔 때마다 부른다. 판이 내려갔거나(null — legacy 로 돌아감 · 마침) 다른 판이면 고른 단계를 지운다 —
     * 아이폰 `applyConsent` 처럼 같은 판이 다시 서도 ask 부터(같은 판이면 그대로 둔다).
     */
    fun syncPending(termsVersion: String?) {
        val choice = _under14.value ?: return
        if (choice.termsVersion != termsVersion) _under14.value = null
    }

    /** 체크가 덜 됐거나(단추가 꺼져 있다) 띄울 것이 없으면(이미 마침 · legacy) null. */
    fun submit(): Job? {
        if (_isSubmitting.value) return null
        val state = session.serverGate.state
        val version = pendingTermsVersion(state) ?: return null
        val user = state.accountID ?: return null
        if (!ageConfirmed.value || !termsAgreed.value) return null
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
            // 아이폰은 실패를 한 줄로 접는다(망 · 서버 구분 없이 "확인하지 못했어요 …") — 같은 글자.
            _notice.value = when (AuthErrorRules.classify(error)) {
                AuthErrorDisposition.cancelled -> null
                AuthErrorDisposition.transient, AuthErrorDisposition.fatal -> AgeTermsText.failed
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
