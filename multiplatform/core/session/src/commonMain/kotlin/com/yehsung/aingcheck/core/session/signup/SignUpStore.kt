// 원본: Sources/CheckMobileKit/Session/MobileSignUpStore.swift @ 1b8260d
// 〔판 10 WP-04〕 계약: server-contract.md §3-1(가입 메타 · check_display_name) · §13-5(새 가입은 구글·애플로만) · §13-6 A · WBS WP-04 · A-21 · A-23
package com.yehsung.aingcheck.core.session.signup

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.net.checkDisplayName
import com.yehsung.aingcheck.core.net.resendSignUpCode
import com.yehsung.aingcheck.core.net.signUpWithTerms
import com.yehsung.aingcheck.core.net.verifySignUpCode
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.app.TermsVersion
import com.yehsung.aingcheck.core.session.reset.PasswordResetStore
import com.yehsung.aingcheck.core.session.reset.PasswordResetText
import com.yehsung.aingcheck.core.session.rethrowIfOwnCancellation
import com.yehsung.aingcheck.core.session.team.TeamJoinForm
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.ceil

/**
 * 가입(Swift `MobileSignUpStore` — 〔판 10 WP-04〕 계정만, MV-03).
 *
 * 칸: 별명 · 이메일 · 비밀번호 + **[만 14세 이상이에요](필수)** + **[이용약관과 개인정보 처리방침에 동의해요](필수, 두 링크)** + 초대 코드(선택).
 * 센터 칸 · 팀 만들기↔코드 전환 · '다른 센터 팀이에요' · 팀 만들어짐 단계는 없앴다(RG-01 · MI-03).
 *
 * 흐름: `/auth/v1/signup {email, password, data:{display_name, age_14:true, terms_version}}`(center 없음 — 계약 §3-1) → 세션이 오면(또는 메일 코드 확인 뒤)
 * 초대 코드가 있을 때만 합류 한 번(legacy `join_team` · group `team_join` — 길은 팀 칸 한 벌이 서버 모드로 고른다) → **합류 결과와 무관하게**
 * 세션 스토어 `adoptSignedInSession`(로그인 성공과 같은 길). 초대 실패는 가입을 실패시키지 않는다(WBS A-21 — 팀 없는 사람은 지금 탭 카드에서 다시 든다).
 *
 * **켜는 날부터 새 가입은 구글·애플로만**(계약 §13-5): 서버 문 `features.social_login` 이 true 면 [path] 가 [Path.social] — 화면은 소셜 단추 자리만
 * 그리고, 이 스토어는 이메일 가입을 가드에서 막는다(키보드 제출 길 포함). 메일 코드 확인 단계(옛 미확인 계정의 출구)는 두 길 모두 그대로 산다.
 *
 * 별명은 입력이 멈춘 뒤 `check_display_name`(anon)으로 미리 검사해 이유를 단추 **전에** 보인다([nameLine]). 같은 이름이 거절됐으면 가드가 막는다
 * (서버 가입 트리거는 거절된 이름이어도 임시 별명으로 계정을 만든다 — 그 사람이 모른 채 '아잉이-xxxx' 가 되지 않게). 검사가 안 되면(망 · 함수 없음) 막지 않는다.
 *
 * 가입 이메일 인증코드: **두 서버 모드를 다 견딘다.** `signUp` 응답에 세션이 있으면 곧장 마무리로, 없으면 코드 화면으로(C§4 #8 —
 * 세션 없음 = "메일 보냄", `identities: []` = 이미 있는 계정은 net 이 [SupabaseWorkServiceError.EmailAlreadyRegistered] 로 던진다).
 * 세션이 생긴 뒤의 마무리는 어느 갈래든 같은 함수([continueAfterSession])다.
 */
class SignUpStore(private val session: SessionStore) {
    /** 윈도우 데스크톱(동결 — DV-13)의 `SignUpStore(session, false)` 호출 자리가 그대로 컴파일되게. 팀 만들기 모드는 판 10 에서 없어져 값은 버린다. */
    @Suppress("UNUSED_PARAMETER")
    constructor(session: SessionStore, createTeam: Boolean) : this(session)

    sealed interface Stage {
        /** 계정 칸(이메일 가입) 또는 구글·애플 단추 자리([path]). */
        data object Account : Stage

        /** 계정은 만들어졌는데 **아직 미확인**이다. 6자리 코드만 받는다. */
        data object ConfirmCode : Stage
    }

    /** 새 가입을 받는 길(계약 §13-5). */
    @Suppress("EnumEntryName")
    enum class Path {
        /** 켜기 전(`social_login=false`): 이메일 가입 화면. */
        email,

        /** 켜는 날부터(`social_login=true`): 구글·애플 단추만. 이메일은 로그인 화면의 '기존 계정 로그인'만 남는다. */
        social,
    }

    /** 별명 미리 검사 한 번의 결과. [name] 은 검사한 글자(앞뒤 공백 뺌) — 칸이 바뀌면 그 결과는 안 보인다. */
    sealed interface NameCheck {
        val name: String

        data class Checking(override val name: String) : NameCheck
        data class Available(override val name: String) : NameCheck

        /** 서버가 이 이름을 받지 않는다(taken · forbidden_word · impersonation · invalid). [message] 는 [DisplayNameText.reason]. */
        data class Rejected(override val name: String, val status: String, val message: String) : NameCheck
    }

    /** 별명 칸 아래 한 줄. */
    data class NameLine(val text: String, val isError: Boolean)

    private val service: SupabaseWorkService = session.service
    private val clock = session.clock

    val displayName: MutableStateFlow<String> = MutableStateFlow("")
    val email: MutableStateFlow<String> = MutableStateFlow(session.storedEmail ?: "")
    val password: MutableStateFlow<String> = MutableStateFlow("")

    /** [만 14세 이상이에요] — 기본 꺼짐(사람이 직접 체크해야 한다 — SF-09). */
    val ageConfirmed: MutableStateFlow<Boolean> = MutableStateFlow(false)

    /** [이용약관과 개인정보 처리방침에 동의해요] — 기본 꺼짐. */
    val termsAgreed: MutableStateFlow<Boolean> = MutableStateFlow(false)

    /** 초대 코드 칸(선택 — 코드 입력만 쓴다). 길은 서버 모드로 고른다(legacy 옛 RPC · group 새 RPC). */
    val teamForm: TeamJoinForm = TeamJoinForm(service, session.scope, mode = { session.serverGate.mode })

    private val _notice = MutableStateFlow<String?>(null)
    private val _isSubmitting = MutableStateFlow(false)
    private val _isResending = MutableStateFlow(false)
    private val _stage = MutableStateFlow<Stage>(Stage.Account)
    private val _resendSeconds = MutableStateFlow(0)
    private val _nameCheck = MutableStateFlow<NameCheck?>(null)

    /** 화면 한 줄(거절 이유 · 실패 원인 · 코드 화면 안내). 미리보기 문구는 팀 칸의 previewLine, 별명 이유는 [nameLine] 으로 따로 간다. */
    val notice: String? get() = _notice.value
    val noticeFlow: StateFlow<String?> = _notice.asStateFlow()
    val isSubmitting: Boolean get() = _isSubmitting.value
    val isSubmittingFlow: StateFlow<Boolean> = _isSubmitting.asStateFlow()

    /** 코드 재전송 왕복 중. 주 버튼과 나눠 둔다 — 재전송 때 주 버튼이 도는 것처럼 보이면 안 된다. */
    val isResending: Boolean get() = _isResending.value
    val isResendingFlow: StateFlow<Boolean> = _isResending.asStateFlow()
    val stage: Stage get() = _stage.value
    val stageFlow: StateFlow<Stage> = _stage.asStateFlow()

    /** >0 이면 재전송 잠금 + 남은 초. */
    val resendSeconds: Int get() = _resendSeconds.value
    val resendSecondsFlow: StateFlow<Int> = _resendSeconds.asStateFlow()

    /** 별명 미리 검사 결과(null = 아직 · 검사 못 함). 화면은 [nameLine] 을 그린다. */
    val nameCheck: NameCheck? get() = _nameCheck.value
    val nameCheckFlow: StateFlow<NameCheck?> = _nameCheck.asStateFlow()

    /** 코드를 보낸 **정규화된** 주소. verify 는 이 글자를 그대로 써야 한다(서버가 아는 주소와 한 글자라도 다르면 403). */
    var confirmSentEmail: String = ""
        private set

    /**
     * 〔판 10 · WP-13〕 가입이 초대 칸의 코드로 합류를 해 봤다(결과와 무관 — A-21). 조립(가입 화면 진입)이 앱 모델의 '로그인 전에 받은 초대 링크'를
     * 지우는 데 쓴다 — 안 지우면 방금 든 그룹의 들어가기 시트(group) · '곧 열려요' 한 줄(legacy)이 로그인 직후 또 뜬다.
     */
    var onInviteCodeUsed: (() -> Unit)? = null

    /** 계정을 만들어 받은 세션. 초대 합류를 마치고 세션 스토어로 넘길 때까지 **여기서만** 쥔다. 시험이 읽는다. */
    var createdSession: SupabaseSession? = null
        private set

    /** 마지막 초대 합류의 결과(null = 코드 없음 · 아직). 가입 성패와 무관하다 — 시험·진단이 읽는다. */
    var inviteOutcome: TeamJoinForm.Outcome? = null
        private set
    private var createdEmail = ""
    private var confirmGeneration = 0
    private var confirmSendCount = 0
    private var cooldownJob: Job? = null
    private var nameGeneration = 0

    /** 쿨다운 1초 대기(재설정 스토어와 같은 주입점). */
    var sleep: suspend (Int) -> Unit = { seconds -> delay(seconds * 1_000L) }

    // ------------------------------------------------------------------ 화면이 읽는 값

    /** 이 화면이 받는 길(서버 문 — 로그인 전은 `client_release.features.social_login`). 화면은 [serverGateFlow] 가 바뀔 때 다시 읽는다. */
    val path: Path get() = pathFor(session.serverGate.state)

    /** 서버 문 흐름(화면이 구독한다 — 켜는 날 `app_config` 신호 · 앞으로 올 때 다시 묻기로 social_login 이 바뀌면 화면이 바로 바뀐다). */
    val serverGateFlow: StateFlow<ServerGateState> get() = session.serverGate.stateFlow

    /** 가입 메타에 싣는 약관 판(서버가 주면 그 값 — 로그인 전에는 상수, A-23). */
    val termsVersion: String get() = TermsVersion.resolve(session.serverGate.state.bootstrap?.release?.termsVersion)

    /** 지금 별명 칸 글자에 대한 거절(다른 글자에 대한 옛 결과는 무시). */
    private val currentNameRejection: NameCheck.Rejected?
        get() = (_nameCheck.value as? NameCheck.Rejected)?.takeIf { it.name == displayName.value.trim() }

    /** 별명 칸 아래 한 줄 — 지금 칸 글자에 대한 검사 결과만(칸을 고치면 앞 결과는 사라진다). */
    val nameLine: NameLine?
        get() {
            val check = _nameCheck.value ?: return null
            if (check.name != displayName.value.trim() || check.name.isEmpty()) return null
            return when (check) {
                is NameCheck.Checking -> NameLine(DisplayNameText.checking, isError = false)
                is NameCheck.Available -> NameLine(DisplayNameText.available, isError = false)
                is NameCheck.Rejected -> NameLine(check.message, isError = true)
            }
        }

    /** 주 버튼을 **켜 둘** 수 있는가. 판정 자체는 [submit] 의 가드에 있다(키보드 제출 길이 따로 있다). */
    val canSubmit: Boolean
        get() {
            if (_isSubmitting.value || _isResending.value) return false
            return when (_stage.value) {
                Stage.Account -> path == Path.email && ageConfirmed.value && termsAgreed.value && currentNameRejection == null
                Stage.ConfirmCode -> false
            }
        }

    /** 코드 화면에서만 화면 상태(코드 칸)를 본다 — 빈 코드로 왕복해 레이트리밋을 태우지 않는다. */
    fun isPrimaryEnabled(code: String): Boolean {
        if (_stage.value != Stage.ConfirmCode) return canSubmit
        if (_isSubmitting.value || _isResending.value) return false
        return PasswordResetStore.normalizedCode(code).length == PasswordResetStore.CODE_LENGTH
    }

    val primaryTitle: String
        get() = when (_stage.value) {
            Stage.Account -> SignUpText.signUp
            Stage.ConfirmCode -> SignUpText.verifyCode
        }

    val headline: String
        get() = when (_stage.value) {
            Stage.Account -> if (path == Path.social) SignUpText.subtitleSocial else SignUpText.subtitleAccount
            Stage.ConfirmCode -> SignUpText.subtitleConfirm
        }

    val title: String get() = if (_stage.value == Stage.ConfirmCode) SignUpText.confirmTitle else SignUpText.title

    /** 안내 줄을 **빨갛게** 그릴까. 실패가 **아닌** 문구를 열거해 그 밖을 전부 오류로 본다. */
    val noticeIsError: Boolean
        get() {
            val text = _notice.value ?: return false
            if (text.startsWith(SignUpText.rateLimitedPrefix)) return false
            return when (text) {
                SignUpText.confirmSent, SignUpText.confirmResent,
                PasswordResetText.alreadySent, PasswordResetText.cooldown,
                -> false
                else -> true
            }
        }

    /** 가입 화면(계정 칸)에서 출구를 보일까 — 코드 화면에선 이미 그 안에 있으므로 달지 않는다. */
    val offersConfirmationExit: Boolean
        get() {
            val text = _notice.value ?: return false
            return _stage.value == Stage.Account && offersConfirmationExit(text)
        }

    val isResendEnabled: Boolean get() = !_isSubmitting.value && !_isResending.value && _resendSeconds.value <= 0
    val resendTitle: String
        get() = if (_resendSeconds.value > 0) "${SignUpText.resend} (${_resendSeconds.value}초)" else SignUpText.resend

    /** 초대 코드 칸 아래 한 줄(문구가 요약보다 먼저 — 팀 칸 한 벌의 규칙). */
    val previewLine: TeamJoinForm.PreviewLine? get() = teamForm.previewLine

    // ------------------------------------------------------------------ 초대 코드 미리보기 · 별명 미리 검사

    fun previewTeamCode(): Job = teamForm.previewTeamCode()

    suspend fun performPreviewTeamCode() = teamForm.performPreviewTeamCode()

    /** 별명 미리 검사. 디바운스는 화면 몫(입력 멈춤 뒤)이고 여기선 재입력 경합만 막는다(마지막 요청 우선). 시험이 기다릴 수 있게 작업을 돌려준다. */
    fun checkDisplayName(): Job {
        nameGeneration += 1
        return session.scope.launch { performCheckDisplayName() }
    }

    /**
     * `check_display_name(p_name)`(anon · 문지기 허용 경로). 보내는 글자는 가입 메타와 같은 것(앞뒤 공백 뺌). 결과:
     * ok → 쓸 수 있음 · 이유 낱말 넷 → 거절(가드가 막는다) · 모르는 낱말 · 함수 없음 · 망 실패 → 아무 줄도 없음(가입 뒤 서버 결과로 본다 — checkcore §4-1).
     */
    suspend fun performCheckDisplayName() {
        val generation = nameGeneration
        val name = displayName.value.trim()
        if (name.isEmpty()) {
            _nameCheck.value = null
            return
        }
        _nameCheck.value = NameCheck.Checking(name)
        val response = try {
            service.checkDisplayName(name)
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
            RPCStatus.isOK(status) -> NameCheck.Available(name)
            status != null && reason != null -> NameCheck.Rejected(name, status, reason)
            else -> null
        }
    }

    // ------------------------------------------------------------------ 제출(가드: 길 → 입력 셋 → 별명 이유 → 만 14세 → 약관)

    /** 가드에 걸리면 **문구를 세우고 null**(화면은 이 값을 보지 않고 부른다 — 막는 일은 여기서만). */
    fun submit(): Job? {
        if (_isSubmitting.value || _isResending.value) return null
        return when (_stage.value) {
            // 코드 화면의 주 버튼은 verifyCode 다(코드는 화면이 쥔다). 여기로 새는 길이 있으면 코드 없이 왕복한다.
            Stage.ConfirmCode -> null
            Stage.Account -> submitAccount()
        }
    }

    private fun submitAccount(): Job? {
        // 켜는 날부터 새 가입은 구글·애플만 — 이메일 칸이 화면에 없어도 키보드·데모 길로 새지 않게 여기서도 막는다(서버도 거절한다, §13-5).
        if (path == Path.social) {
            _notice.value = SignUpText.emailSignUpClosed
            return null
        }
        val trimmedEmail = email.value.trim()
        val trimmedDisplayName = displayName.value.trim()
        if (trimmedEmail.isEmpty() || password.value.isEmpty() || trimmedDisplayName.isEmpty()) {
            _notice.value = SignUpText.missingFields
            return null
        }
        currentNameRejection?.let {
            _notice.value = it.message
            return null
        }
        // 두 체크는 버튼을 끄지만 **키보드 제출 길이 따로 있다** — 그 길로 새면 나이·동의 기록 없는 계정이 생긴다.
        if (!ageConfirmed.value) {
            _notice.value = SignUpText.ageRequired
            return null
        }
        if (!termsAgreed.value) {
            _notice.value = SignUpText.termsRequired
            return null
        }
        _notice.value = null
        _isSubmitting.value = true
        val pw = password.value
        val terms = termsVersion
        return launchNow { performSignUp(trimmedEmail, pw, trimmedDisplayName, terms) }
    }

    private fun launchNow(block: suspend () -> Unit): Job {
        val job = session.scope.launch(start = CoroutineStart.LAZY) { block() }
        job.start()
        return job
    }

    private suspend fun performSignUp(email: String, password: String, displayName: String, termsVersion: String) {
        try {
            val created = service.signUpWithTerms(email, password, displayName, termsVersion)
            // 어느 갈래든 비밀번호는 비운다 — 계정은 이미 만들어졌고, 화면에 남길 이유가 없다.
            this.password.value = ""
            if (created == null) {
                // INV-MobileSignUpStore-4900f2c6 이식: 세션 없이 200 = **가입 확인을 켠 서버**. 여기가 두 서버 모드의 유일한 갈림길이다.
                //   첫 메일은 가입 요청 자체가 보냈으므로 다시 보내지 않는다 — 코드 화면만 연다(이미 인증된 계정의 가짜 사용자 200 은
                //   net 의 signUp 이 emailAlreadyRegistered 로 던져 아래 catch 로 간다).
                enterConfirmation(email, SignUpText.confirmSent)
                return
            }
            continueAfterSession(created, email)
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            when (AuthErrorRules.classify(error)) {
                AuthErrorDisposition.cancelled -> return
                AuthErrorDisposition.transient -> {
                    // 429 는 오류가 아니라 "몇 초 뒤 다시"다(실측: 짧은 간격 재시도 = over_email_send_rate_limit).
                    val seconds = PasswordResetStore.rateLimitSeconds(error)
                    _notice.value = if (seconds != null) SignUpText.rateLimited(seconds) else SessionText.network
                }
                AuthErrorDisposition.fatal -> _notice.value = AuthErrorRules.message(error, SignUpText.signUpFailed)
            }
        } finally {
            _isSubmitting.value = false
        }
    }

    /**
     * **세션이 생긴 시점의 유일한 마무리**(즉시 세션이 온 가입 · 코드 확인 뒤). 초대 코드가 있으면 합류를 **한 번** 해 보고, 결과와 무관하게
     * 세션을 넘긴다(A-21 — 코드가 틀렸거나 만료됐거나 서버가 막아도 계정은 이미 있다. 무소속으로 남겨 다시 치게 하던 판 9 단계는 없앴다).
     * 합류를 세션 넘기기 **앞에** 두는 까닭: 넘기는 순간 소속 읽기가 뜬다 — 그 읽기가 방금 든 팀을 보게.
     */
    private suspend fun continueAfterSession(created: SupabaseSession, email: String) {
        createdSession = created
        createdEmail = email
        inviteOutcome = null
        if (teamForm.hasCode) {
            // 실패를 삼키는 갈래(방금 받은 세션이라 갱신 재시도가 없다). 401·5xx·망 실패도 가입은 이어 간다.
            inviteOutcome = teamForm.performTeamStep(created.accessToken)
            // 〔판 10 · WP-13〕 초대 칸으로 합류를 해 봤다 — 들고 온 초대 링크(앱 모델)는 다 썼다. 로그인 상태가 되기 **전에** 알린다(그 순간 앱이 붙잡은 링크를 연다).
            onInviteCodeUsed?.invoke()
        }
        adopt(created, email)
    }

    // ------------------------------------------------------------------ 가입 이메일 인증코드

    /** 코드 화면으로 넘어간다. 부르는 쪽이 **직전에 메일이 나갔다**는 것을 알 때만 쓴다(가입 요청 · 재전송 성공). 첫 잠금은 5초. */
    private fun enterConfirmation(email: String, message: String) {
        confirmSentEmail = PasswordResetStore.normalizedEmail(email)
        createdEmail = confirmSentEmail
        _stage.value = Stage.ConfirmCode
        _notice.value = message
        startCooldown(consumeResendCooldownSeconds())
    }

    /**
     * 미확인 계정의 **출구**(로그인 화면의 "이메일 확인 필요" · 가입 화면). 계정은 이미 있으므로 이 흐름의 첫 발송은 **재전송**이다.
     * 주소가 형식에 안 맞으면 코드 화면을 열지 않는다(코드 화면엔 주소 칸이 없어 고칠 방법이 없다).
     */
    suspend fun beginConfirmation(raw: String) {
        val normalized = PasswordResetStore.normalizedEmail(raw)
        if (!PasswordResetStore.isPlausibleEmail(normalized)) {
            _notice.value = PasswordResetText.invalidEmail
            return
        }
        cancelPendingWork()
        confirmSendCount = 0
        _resendSeconds.value = 0
        confirmSentEmail = normalized
        createdEmail = normalized
        email.value = normalized
        _stage.value = Stage.ConfirmCode
        _notice.value = null
        performResend()
    }

    /** [다시 받기]. 쿨다운은 **왕복 전에** 건다(헛왕복은 서버 카운터만 밀어 대기를 늘린다). */
    suspend fun resendCode() {
        if (_stage.value != Stage.ConfirmCode || confirmSentEmail.isEmpty()) return
        if (_isSubmitting.value || _isResending.value) return
        if (_resendSeconds.value > 0) {
            _notice.value = PasswordResetText.cooldown
            return
        }
        performResend()
    }

    private suspend fun performResend() {
        val address = confirmSentEmail
        if (address.isEmpty()) return
        // 이번 발송이 첫 발송인가(= 출구로 들어와 계정 존재를 모르는 상태인가). 재전송 안내가 갈린다.
        val isFirstSend = confirmSendCount == 0
        _notice.value = null
        _isResending.value = true
        confirmGeneration += 1
        val generation = confirmGeneration
        try {
            service.resendSignUpCode(address)
            if (generation != confirmGeneration) return
            // INV-MobileSignUpStore-9dd2a9a0 이식: **재전송은 앞 코드를 무효화한다**(실측) — 그걸 말하지 않으면 사용자는 첫 메일의 코드를
            //   계속 넣고 403 만 본다. 첫 발송(출구)에는 앞 코드가 없으므로 같은 말을 하면 안 된다.
            _notice.value = if (isFirstSend) SignUpText.confirmSent else SignUpText.confirmResent
            startCooldown(consumeResendCooldownSeconds())
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            if (generation != confirmGeneration) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            // 어느 실패든 코드 화면에 머문다 — 물러날 주소 칸이 없고, 코드가 이미 메일함에 있을 수 있다.
            val serverSeconds = PasswordResetStore.rateLimitSeconds(error)
            if (serverSeconds != null) {
                // 429 = 방금 이미 보냈다(가입 요청의 첫 메일이 간격 안이다). 남은 초는 **서버가 진실**이다.
                _notice.value = PasswordResetText.alreadySent
                consumeResendCooldownSeconds()
                startCooldown(serverSeconds)
                return
            }
            _notice.value = TeamJoinForm.failureMessage(error, SignUpText.resendFailed)
        } finally {
            _isResending.value = false
        }
    }

    /** 방금 끝난 발송 뒤에 걸 쿨다운(초)을 정하고 차수를 한 칸 올린다(재설정과 같은 규칙). */
    private fun consumeResendCooldownSeconds(): Long {
        val seconds = if (confirmSendCount == 0) PasswordResetStore.FIRST_RESEND_DELAY_SECONDS else PasswordResetStore.RESEND_COOLDOWN_SECONDS
        confirmSendCount += 1
        return seconds
    }

    /** 남은 초는 시계 기준 데드라인에서 매번 다시 계산한다. 쿨다운의 수명은 **작업 취소뿐**이다(재설정과 같은 이유). */
    private fun startCooldown(seconds: Long) {
        val clamped = seconds.coerceIn(1, 600)
        cooldownJob?.cancel()
        _resendSeconds.value = clamped.toInt()
        val deadline = clock.now().addingTimeInterval(clamped.toDouble())
        cooldownJob = session.scope.launch {
            while (isActive) {
                val remaining = ceil(deadline.timeIntervalSince(clock.now())).toInt()
                if (remaining <= 0) {
                    if (_resendSeconds.value != 0) _resendSeconds.value = 0
                    return@launch
                }
                if (_resendSeconds.value != remaining) _resendSeconds.value = remaining
                sleep(1)
            }
        }
    }

    /**
     * 6자리 코드 검증 → 세션 → **즉시 세션이 온 가입과 같은 마무리**([continueAfterSession]). 6자리 미만은 왕복 전에 거른다.
     * 실패하면 코드 화면에 그대로 머문다([다시 받기]가 거기 있다).
     */
    suspend fun verifyCode(code: String) {
        if (_stage.value != Stage.ConfirmCode) return
        val normalizedCode = PasswordResetStore.normalizedCode(code)
        if (normalizedCode.length != PasswordResetStore.CODE_LENGTH) {
            _notice.value = PasswordResetText.invalidCode
            return
        }
        val address = confirmSentEmail
        if (address.isEmpty()) {
            // 어느 주소로 보냈는지 모르면 검증할 수 없다(있을 수 없는 상태) — 가입 폼으로 되돌린다.
            _stage.value = Stage.Account
            _notice.value = PasswordResetText.invalidEmail
            return
        }
        if (_isSubmitting.value || _isResending.value) return
        _notice.value = null
        _isSubmitting.value = true
        confirmGeneration += 1
        val generation = confirmGeneration
        try {
            val verified: SupabaseSession = try {
                service.verifySignUpCode(address, normalizedCode)
            } catch (error: Throwable) {
                rethrowIfOwnCancellation(error)
                if (generation != confirmGeneration) return
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
                // 틀린 코드와 만료가 똑같이 403 otp_expired 라 문구는 하나다(실측) — 둘을 가르는 척하면 거짓말이 된다.
                _notice.value = when {
                    PasswordResetStore.rateLimitSeconds(error) != null -> PasswordResetText.cooldown
                    AuthErrorRules.classify(error) == AuthErrorDisposition.transient -> SessionText.network
                    else -> PasswordResetText.codeRejected
                }
                return
            }
            // 화면을 떠났거나(그 사람을 로그인시키면 안 된다) 그 사이 다른 로그인이 있었으면 이 세션은 버린다.
            if (generation != confirmGeneration || session.isSignedIn) return
            cooldownJob?.cancel()
            cooldownJob = null
            _resendSeconds.value = 0
            confirmSentEmail = ""
            confirmSendCount = 0
            _notice.value = null
            // 여기부터는 즉시 세션이 온 가입과 한 줄도 다르지 않다 — 초대 합류가 그 함수 안이다.
            continueAfterSession(verified, address)
        } finally {
            _isSubmitting.value = false
        }
    }

    /** 화면을 떠날 때. **상태(만들어진 계정 · 단계)는 그대로 두고** 날아가 있는 왕복과 카운트다운만 끊는다. */
    fun cancelPendingWork() {
        confirmGeneration += 1
        nameGeneration += 1
        teamForm.cancelPendingPreview()
        cooldownJob?.cancel()
        cooldownJob = null
    }

    /** 로그인 성공과 같은 길(세션 스토어 adoptSignedInSession). 이미 다른 세션이 들어와 있으면 덮지 않는다. */
    private fun adopt(created: SupabaseSession, email: String) {
        if (session.isSignedIn) return
        // 〔판 14 · A04〕 이 기기에서 새 계정이 생겼다 — 세션을 넘기기 **전에** 적는다(넘기는 순간 온보딩 문이 첫 안내 여부를 읽는다).
        session.firstRunGuide.markNewAccount(created.userID)
        session.adoptSignedInSession(created, email)
        createdSession = null
        _notice.value = null
    }

    companion object {
        /** 서버 문 상태 → 가입 길(§13-5 — `social_login` 이면 구글·애플만). 받은 적 없음 · 모르는 값 = 꺼짐 = 이메일(켜기 전 그대로). */
        fun pathFor(state: ServerGateState): Path = if (state.socialLoginOpen) Path.social else Path.email

        /**
         * 지금 안내가 "계정은 이미 있다"는 신호라 [인증 코드 받기] 출구를 달아야 하는가. **코어 매퍼(AuthErrorRules)의 문장을 그대로
         * 읽는다** — 여기 글자를 따로 적으면 매퍼가 바뀌는 날 출구가 조용히 사라진다.
         *
         * INV-MobileSignUpStore-8b6a03d1 이식: **"이미 가입된 이메일"에는 달지 않는다.** 그 문구가 뜨는 계정은 인증을 마친 계정이라 재전송해도
         *   메일이 나가지 않는다 — 화면만 "새 코드를 보냈어요"라고 말하고 사람은 오지 않을 메일을 기다린다. 미확인 계정은 로그인하면
         *   "이메일 확인 필요"가 떠서 그 문구가 출구를 단다.
         */
        fun offersConfirmationExit(message: String): Boolean =
            message == AuthErrorRules.message(SupabaseWorkServiceError.EmailNotConfirmed, "")
    }
}
