// 계약: server-contract.md §3-1(`complete_profile(p_display_name, p_age_confirmed, p_terms_version)` — ok · taken · forbidden_word · impersonation ·
//       invalid · age_required · terms_required · `check_display_name`) · §13-5(켜는 날 뒤 별명·나이·약관은 소셜 첫 로그인의 complete_profile 하나) ·
//       §13-7(약관 판 = release.terms_version) · 인계 android-social-login-handoff.md §2-5 · §2-7(애플은 이름을 안 줄 수 있다 — 별명 화면은 꼭) · WBS WP-16
//
// 〔판 10 WP-16〕 구글·애플 **첫 로그인**의 별명 정하기 + 만 14세 + 약관 한 화면(`me.display_name_pending`). 셸의 온보딩 문이 탭 앞에 세우고
// ok 가 올 때까지 탭을 막는다. 별명은 입력이 멈춘 뒤 `check_display_name` 으로 미리 검사한다(가입 화면과 같은 문장 — DisplayNameText).
// ok 면 이 계정을 '마침'으로 적고(서버 문 다시 읽기가 `display_name_pending=false` · 동의 판을 가져오기 전에도 화면이 되돌아오지 않게) 서버 문을 다시 읽는다.
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.checkDisplayName
import com.yehsung.aingcheck.core.net.completeProfile
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.app.TermsVersion
import com.yehsung.aingcheck.core.session.rethrowIfOwnCancellation
import com.yehsung.aingcheck.core.session.signup.DisplayNameText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** 별명 정하기 화면 문구(해요체). 체크 두 칸 · 별명 이유는 가입 화면과 같은 문장이다. */
object ProfileCompletionText {
    const val title: String = "별명을 정해 주세요"
    const val body: String = "그룹 사람들이 보는 이름이에요 · 나 탭에서 바꿀 수 있어요"
    const val displayName: String = SignUpText.displayName
    const val start: String = "시작하기"
    const val signOut: String = "로그아웃"

    const val nameRequired: String = "별명을 입력해 주세요"
    const val ageRequired: String = SignUpText.ageRequired
    const val termsRequired: String = SignUpText.termsRequired
    const val failed: String = "별명을 저장하지 못했어요 · 잠시 뒤 다시 시도해 주세요"

    /** `complete_profile` 상태 → 한 줄(ok 면 null). 일곱 낱말 + 모르는 낱말(저장 못 함). */
    fun line(status: String?): String? = when (status) {
        RPCStatus.ok -> null
        RPCStatus.taken -> DisplayNameText.taken
        RPCStatus.forbiddenWord -> DisplayNameText.forbiddenWord
        RPCStatus.impersonation -> DisplayNameText.impersonation
        RPCStatus.invalid -> DisplayNameText.invalid
        RPCStatus.ageRequired -> ageRequired
        RPCStatus.termsRequired -> termsRequired
        else -> failed
    }
}

/** 별명 단계를 띄울지(순수 — 시험이 잰다). */
object ProfileCompletionRules {
    /** 이 계정이 아직 별명을 안 정했고(`me.display_name_pending`) 이 실행에서 마치지 않았다. 모드와 무관하다(소셜 가입은 숨김 쪽 Phase B 부터). */
    fun needsProfile(state: ServerGateState, settled: ProfileCompletionStore.Settled?): Boolean {
        val user = state.accountID ?: return false
        if (state.me?.displayNamePending != true) return false
        return settled?.userID != user
    }
}

class ProfileCompletionStore(private val session: SessionStore) {
    /** 이 계정에서 별명 단계를 마쳤다(동의한 약관 판 — 한 번 확인 화면이 같은 판을 다시 묻지 않게). */
    data class Settled(val userID: String, val termsVersion: String?)

    val displayName: MutableStateFlow<String> = MutableStateFlow("")
    val ageConfirmed: MutableStateFlow<Boolean> = MutableStateFlow(false)
    val termsAgreed: MutableStateFlow<Boolean> = MutableStateFlow(false)

    private val _notice = MutableStateFlow<String?>(null)
    private val _isSubmitting = MutableStateFlow(false)
    private val _settled = MutableStateFlow<Settled?>(null)
    private val _nameCheck = MutableStateFlow<SignUpStore.NameCheck?>(null)
    private var nameGeneration = 0

    val notice: String? get() = _notice.value
    val noticeFlow: StateFlow<String?> = _notice.asStateFlow()
    val isSubmitting: Boolean get() = _isSubmitting.value
    val isSubmittingFlow: StateFlow<Boolean> = _isSubmitting.asStateFlow()
    val settledFlow: StateFlow<Settled?> = _settled.asStateFlow()
    val nameCheck: SignUpStore.NameCheck? get() = _nameCheck.value
    val nameCheckFlow: StateFlow<SignUpStore.NameCheck?> = _nameCheck.asStateFlow()

    /** 싣는 약관 판(이 계정의 `release.terms_version` — 없으면 상수 판, A-23). */
    val termsVersion: String get() = TermsVersion.resolve(session.serverGate.state.bootstrap?.release?.termsVersion)

    fun needsProfile(state: ServerGateState = session.serverGate.state, settled: Settled? = _settled.value): Boolean =
        ProfileCompletionRules.needsProfile(state, settled)

    private val trimmedName: String get() = displayName.value.trim()

    /** 지금 칸 글자에 대한 검사 결과만(칸을 고치면 앞 결과는 사라진다 — 가입 화면과 같은 규칙). */
    val nameLine: SignUpStore.NameLine?
        get() {
            val check = _nameCheck.value ?: return null
            if (check.name != trimmedName || check.name.isEmpty()) return null
            return when (check) {
                is SignUpStore.NameCheck.Checking -> SignUpStore.NameLine(DisplayNameText.checking, isError = false)
                is SignUpStore.NameCheck.Available -> SignUpStore.NameLine(DisplayNameText.available, isError = false)
                is SignUpStore.NameCheck.Rejected -> SignUpStore.NameLine(check.message, isError = true)
            }
        }

    private val currentNameRejection: SignUpStore.NameCheck.Rejected?
        get() = (_nameCheck.value as? SignUpStore.NameCheck.Rejected)?.takeIf { it.name == trimmedName }

    /** 주 단추를 켜 둘까(막는 일은 [submit] 의 가드). */
    val canSubmit: Boolean
        get() = !_isSubmitting.value && trimmedName.isNotEmpty() && currentNameRejection == null && ageConfirmed.value && termsAgreed.value

    /** 별명 미리 검사(디바운스는 화면 몫 — 여기선 재입력 경합만 막는다: 마지막 요청 우선). */
    fun checkDisplayName(): Job {
        nameGeneration += 1
        return session.scope.launch { performCheckDisplayName() }
    }

    /** `check_display_name(p_name)`(로그인 토큰). ok → 쓸 수 있음 · 이유 넷 → 거절 · 모르는 낱말 · 함수 없음 · 망 실패 → 줄 없음(저장 결과로 본다). */
    suspend fun performCheckDisplayName() {
        val generation = nameGeneration
        val name = trimmedName
        if (name.isEmpty()) {
            _nameCheck.value = null
            return
        }
        _nameCheck.value = SignUpStore.NameCheck.Checking(name)
        val response = try {
            session.withSessionRetry { s -> session.service.checkDisplayName(name, s.accessToken) }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Throwable) {
            if (generation == nameGeneration) _nameCheck.value = null
            return
        }
        if (generation != nameGeneration) return
        val status = response?.status
        val reason = DisplayNameText.reason(status)
        _nameCheck.value = when {
            response == null -> null
            RPCStatus.isOK(status) -> SignUpStore.NameCheck.Available(name)
            status != null && reason != null -> SignUpStore.NameCheck.Rejected(name, status, reason)
            else -> null
        }
    }

    /** 가드(별명 → 미리 검사 거절 → 만 14세 → 약관)에 걸리면 한 줄을 세우고 null. 띄울 것이 없으면 null. */
    fun submit(): Job? {
        if (_isSubmitting.value) return null
        val state = session.serverGate.state
        if (!needsProfile(state)) return null
        val user = state.accountID ?: return null
        val name = trimmedName
        when {
            name.isEmpty() -> {
                _notice.value = ProfileCompletionText.nameRequired
                return null
            }
            currentNameRejection != null -> {
                _notice.value = currentNameRejection?.message
                return null
            }
            !ageConfirmed.value -> {
                _notice.value = ProfileCompletionText.ageRequired
                return null
            }
            !termsAgreed.value -> {
                _notice.value = ProfileCompletionText.termsRequired
                return null
            }
        }
        _notice.value = null
        _isSubmitting.value = true
        val version = termsVersion
        val generation = session.sessionGeneration
        val job = session.scope.launch(start = CoroutineStart.LAZY) { perform(user, name, version, generation) }
        job.start()
        return job
    }

    private suspend fun perform(user: String, name: String, version: String, generation: Int) {
        val response = try {
            session.withSessionRetry { s -> session.service.completeProfile(s.accessToken, name, ageConfirmed = true, termsVersion = version) }
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            if (generation != session.sessionGeneration) return
            _isSubmitting.value = false
            _notice.value = when (AuthErrorRules.classify(error)) {
                AuthErrorDisposition.cancelled -> null
                AuthErrorDisposition.transient -> SessionText.network
                AuthErrorDisposition.fatal -> ProfileCompletionText.failed
            }
            return
        }
        // 늦은 답: 로그아웃 · 계정 바뀜 — 그 사람의 화면을 바꾸지 않는다.
        if (generation != session.sessionGeneration || session.userID != user) return
        _isSubmitting.value = false
        if (response == null) {
            // 함수 없는 서버(옛 묶음) — 이 단계로 사람을 가두지 않는다(한 번 확인과 같은 규칙 — checkcore §4-1).
            session.firstRunGuide.markNewAccount(user)
            _settled.value = Settled(user, null)
            return
        }
        val status = response.status
        if (RPCStatus.isOK(status)) {
            // 〔판 14 · A04〕 구글·애플 첫 로그인(별명 단계는 새 계정에만 선다) — 첫 안내를 이 계정에 한 번. '마침'보다 먼저 적는다(문이 곧바로 다음 단계를 고른다).
            session.firstRunGuide.markNewAccount(user)
            _settled.value = Settled(user, version)
            session.recheckServerGate(ServerGateRecheckReason.signedIn)
            return
        }
        // 별명 이유 넷은 칸 아래 줄에도 세운다(같은 글자를 다시 누르지 않게 — 가드가 막는다).
        val reason = DisplayNameText.reason(status)
        if (status != null && reason != null) _nameCheck.value = SignUpStore.NameCheck.Rejected(name, status, reason)
        _notice.value = ProfileCompletionText.line(status)
    }
}
