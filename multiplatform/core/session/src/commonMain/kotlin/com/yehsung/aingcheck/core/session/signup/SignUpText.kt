// 원본: Sources/CheckMobileKit/Session/MobileSignUpStore.swift:539-640(MobileSignUpText) @ 1b8260d
// 〔판 10 WP-04〕 가입은 계정만(MV-03) — 센터 칸 · 팀 만들기↔코드 전환 · '다른 센터 팀이에요' · 팀 만들어짐 단계 문구를 뺐다. 만 14세 · 약관 동의 체크,
//   별명 미리 검사(check_display_name) 이유, 선택 초대 코드, 켜는 날부터의 구글·애플 가입 자리(§13-5) 문구를 더했다.
package com.yehsung.aingcheck.core.session.signup

import com.yehsung.aingcheck.core.session.app.AppLinks
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.TeamJoinPreview

/**
 * 가입 화면 문구(Swift `MobileSignUpText`). 맥과 뜻이 같은 가드 문구는 **맥 문장 그대로** — 같은 입력에 두 앱이 다른 말을 하면
 * 팀 안내 문서가 한쪽에서 틀린다. 약관 동의 줄의 링크 꾸미기는 화면 몫이다 — 여기는 글자와 주소만.
 *
 * 팀 칸 문구(코드 · 팀 이름 · 주간 목표 · 만들기 전환 · 만들어짐 카드)는 '지금' 탭 무소속 카드(legacy 판 9 화면)가 계속 쓴다 — 가입 화면은 초대 코드 칸만 쓴다.
 */
object SignUpText {
    const val title: String = "가입하기"

    /** 이메일 가입 화면 머리(켜기 전 — `features.social_login=false`). */
    const val subtitleAccount: String = "별명과 이메일로 계정을 만들어요"

    /** 구글·애플 가입 화면 머리(켜는 날부터 — `features.social_login=true`, 계약 §13-5). */
    const val subtitleSocial: String = "구글이나 애플 계정으로 가입해요"

    const val confirmTitle: String = "이메일 인증"
    const val subtitleConfirm: String = "메일로 받은 6자리 코드를 넣어 주세요"

    /** '지금' 탭 무소속 카드에서 팀을 만들었을 때(legacy) — 가입 화면에는 이 단계가 없다. */
    const val createdTitle: String = "팀이 만들어졌어요"
    const val createdBody: String = "팀원에게 이 코드를 전달하세요"

    // ---------------------------------------------------------------- 만 14세 · 약관(체크 칸 — 계약 §3-1 가입 메타 age_14 · terms_version)

    /** 만 14세 확인 체크(필수 — SF-09). */
    const val ageCheck: String = "만 14세 이상이에요"

    /** 약관·처리방침 동의 체크(필수). 두 낱말은 따로 눌러 연다(화면 몫). */
    const val termsCheck: String = "이용약관과 개인정보 처리방침에 동의해요"
    const val termsLink: String = "이용약관"
    const val privacyLink: String = "개인정보 처리방침"
    const val termsURL: String = AppLinks.termsOfService

    /** 나 → 설정의 처리방침 링크와 **같은 주소**여야 한다(AppLinks 한 곳). */
    const val privacyURL: String = AppLinks.privacyPolicy

    const val ageRequired: String = "만 14세 이상만 가입할 수 있어요"
    const val termsRequired: String = "이용약관과 개인정보 처리방침에 동의해 주세요"

    // ---------------------------------------------------------------- 단추 · 칸

    const val signUp: String = "가입"
    const val join: String = "참여하기"
    const val copy: String = "복사"
    const val copied: String = "복사됨"
    const val noCodePrompt: String = "팀 코드가 없나요?"
    const val switchToCreate: String = "새 팀 만들기"
    const val switchToCode: String = "코드로 참여하기"

    const val displayName: String = "별명"
    const val email: String = "이메일"
    const val password: String = "비밀번호"
    const val teamCode: String = "팀 코드"
    const val teamName: String = "팀 이름"
    const val weeklyGoal: String = "주간 목표"

    /** 가입 화면의 초대 코드 칸(선택 — 비워도 가입된다, A-21). 그룹 화면 문이 열렸을 때(group) 글자. */
    const val inviteCode: String = "초대 코드 (선택)"
    const val inviteCodeHelp: String = "초대 코드가 있으면 넣어 주세요 · 없어도 가입할 수 있어요"

    /** 〔WP-19〕 같은 칸의 legacy 글자(DV-09 — 켜기 전은 판 9 낱말 '팀 코드'). */
    const val teamCodeOptional: String = "팀 코드 (선택)"
    const val teamCodeHelp: String = "팀 코드가 있으면 넣어 주세요 · 없어도 가입할 수 있어요"

    /** 〔WP-19〕 [group] = `ServerGateState.groupWording`(로그인 전은 `client_release` 문). */
    fun inviteCodeLabel(group: Boolean): String = if (group) inviteCode else teamCodeOptional
    fun inviteCodeHelpText(group: Boolean): String = if (group) inviteCodeHelp else teamCodeHelp

    // ---------------------------------------------------------------- 가드 문구(입력 셋 → 별명 이유 → 만 14세 → 약관)

    const val missingFields: String = "별명, 이메일, 비밀번호를 모두 입력해 주세요"
    const val teamNameRequired: String = "팀 이름을 입력해 주세요"
    const val codeUnverified: String = "팀 코드를 확인해 주세요"

    // 미리보기(맥 performPreviewTeamCode).
    const val previewChecking: String = "확인 중"
    const val previewMiss: String = "코드를 확인해 주세요"

    // group 모드 미리보기(team_preview)의 실패 이유(계약 §3-2 상태값).
    const val previewExpired: String = "기한이 지난 코드예요"
    const val previewUsedUp: String = "더 쓸 수 없는 코드예요"
    const val previewFull: String = "인원이 다 찬 그룹이에요"

    /**
     * 〔판 10 · WP-13〕 켜기 전(legacy) `team_preview` 는 어떤 코드에도 `not_enabled` 다(계약 §13 ◇39) — 초대 링크로 채운 코드에 '코드를 확인해 주세요'를
     * 세우면 맞는 링크를 틀렸다고 말한다. 중립 한 줄(그룹 들어가기 시트 `GroupListText.joinNotEnabled` 와 같은 글자).
     */
    const val previewNotEnabled: String = "아직 그룹에 들어갈 수 없어요 · 곧 열려요"

    /** legacy `join_team` 0행 — 서버가 받지 않았다(코드가 바뀌었거나 들 수 없는 팀). 무소속 카드에서 같은 코드로 헛왕복하지 않게 미리보기를 비운다. */
    const val joinRejected: String = "들어가지 못했어요 · 코드를 다시 확인해 주세요"

    /** group `team_join` 이 `requested` — 승인제 그룹(무소속 카드 한 줄). */
    const val joinRequested: String = "가입 요청을 보냈어요 · 승인되면 들어가요"

    /** group 모드에서 무소속 카드의 팀 만들기(옛 create_team) — 새 그룹 만들기는 그룹 화면(WP-07) 몫이다. */
    const val createUnavailable: String = "새 그룹은 그룹 화면에서 만들 수 있어요"

    // ---------------------------------------------------------------- 구글·애플 가입(켜는 날부터 — 계약 §13-5)

    const val continueWithGoogle: String = "구글로 계속하기"
    const val continueWithApple: String = "애플로 계속하기"

    /** 소셜 로그인이 이어지지 않은 조립(Windows 데스크톱)의 한 줄. 단추는 꺼져 있다. Android 는 WP-16 부터 단추가 켜져 이 줄이 없다. */
    const val socialPreparing: String = "구글·애플 가입을 준비하고 있어요 · 조금만 기다려 주세요"

    /** 소셜 가입 화면 아래 — 이메일은 '기존 계정 로그인'만 남는다. */
    const val existingEmailHelp: String = "이메일로 가입한 계정은 로그인 화면에서 그대로 로그인해요"
    const val backToLogin: String = "로그인으로 돌아가기"

    /** 켜는 날 뒤 이메일 가입을 누른 길(키보드 제출 등)의 가드 — 서버 거절 문구와 같은 뜻(§13-5). */
    const val emailSignUpClosed: String = "이메일 가입은 더 받지 않아요 · 구글이나 애플로 가입해 주세요"

    // ---------------------------------------------------------------- 가입 이메일 인증코드

    /** 코드 화면의 첫 안내. "메일이 안 와요"의 첫 답은 스팸함이다. */
    const val confirmSent: String = "인증 코드를 보냈어요 · 안 오면 스팸함을 확인해 주세요"

    // INV-MobileSignUpStore-65f4ca6b 이식: 재전송 성공 문구는 **재전송이 앞 코드를 무효화한다**(실측)는 사실을 말한다 — 말하지 않으면
    //   사용자는 첫 메일의 코드를 계속 넣는다.
    const val confirmResent: String = "새 코드를 보냈어요 · 앞 코드는 이제 쓸 수 없어요, 마지막 메일의 코드를 넣어 주세요"

    /** 코드 화면 고정 도움말 — resend 는 이미 인증된 계정에도 빈 200 이라(계정 존재를 흘리지 않는다) 메일이 영영 안 올 수 있다. */
    const val confirmHelp: String = "이미 인증을 마친 계정이면 메일이 오지 않아요 · 그때는 로그인해 주세요"
    const val confirmExit: String = "인증 코드 받기"
    const val verifyCode: String = "코드 확인"
    const val resend: String = "다시 받기"
    const val resendFailed: String = "코드를 보내지 못했어요 · 잠시 뒤 다시 시도해 주세요"

    /** 429(over_email_send_rate_limit)는 오류가 아니라 "몇 초 뒤 다시"다. 앞머리를 상수로 둔 이유: 안내/오류 색 판정이 초가 붙은 문장도 안내로 알아봐야 한다. */
    const val rateLimitedPrefix: String = "조금 뒤에 다시 시도해 주세요"

    fun rateLimited(seconds: Long?): String =
        if (seconds == null || seconds <= 0) rateLimitedPrefix else "$rateLimitedPrefix (${seconds}초)"

    // 실패 폴백(맥 authMessage(for:fallback:) 의 fallback 그대로).
    const val signUpFailed: String = "계정 생성 실패"
    const val createTeamFailed: String = "팀 생성 실패"
    const val joinFailed: String = "합류 실패"

    /** 맥 `TeamCodePreviewSlot` 과 같은 요약(legacy `lookup_team_by_code`). */
    fun previewLine(preview: TeamJoinPreview): String = "팀 ${preview.name} · ${preview.memberCount}명 · 주 ${preview.weeklyGoalHours}시간"

    /**
     * group `team_preview` 요약. 운영자가 가린 이름(`name:null`)은 이름 없이, 승인제면 끝에 한 마디. 칸이 빠지면 그 조각만 뺀다
     * (서버 칸은 lossy — 한 칸이 없다고 줄 전체를 버리지 않는다).
     */
    fun groupPreviewLine(preview: GroupPreview): String {
        val parts = mutableListOf(preview.name?.let { "그룹 $it" } ?: "그룹")
        preview.memberCount?.let { parts += "${it}명" }
        preview.weeklyGoalHours?.let { parts += "주 ${it}시간" }
        if (preview.joinPolicy == GroupJoinPolicy.approval) parts += "승인 뒤 들어가요"
        return parts.joinToString(" · ")
    }

    /** group `team_preview` 의 ok 아닌 상태 → 코드 칸 아래 한 줄(모르는 낱말은 '코드를 확인해 주세요'로 접는다 · not_enabled 는 중립 '곧 열려요' — ◇39). */
    fun groupPreviewFailure(status: String?): String = when (status) {
        RPCStatus.expired -> previewExpired
        RPCStatus.usedUp -> previewUsedUp
        RPCStatus.full -> previewFull
        RPCStatus.notEnabled -> previewNotEnabled
        else -> previewMiss
    }

    fun goalHours(hours: Long): String = "${hours}시간"
}

/**
 * 별명 상태값 문구(계약 §3-1 `check_display_name` · `set_display_name` · `complete_profile` 의 taken · forbidden_word · impersonation · invalid).
 * **가입 화면과 나 → 프로필이 같은 문장**을 쓴다(나 탭 `MeText.displayName*` 이 이 값을 가리킨다) — 같은 이름에 두 화면이 다른 이유를 대지 않게.
 */
object DisplayNameText {
    const val checking: String = "확인 중"
    const val available: String = "쓸 수 있는 별명이에요"
    const val taken: String = "이미 쓰고 있는 별명이에요"
    const val forbiddenWord: String = "쓸 수 없는 말이 들어 있어요"
    const val impersonation: String = "운영자로 오해할 수 있는 별명은 쓸 수 없어요"
    const val invalid: String = "쓸 수 없는 별명이에요"

    /** `check_display_name` 상태 → 이유 한 줄(ok 면 null — 쓸 수 있음은 [available] 로 따로 그린다). 모르는 낱말은 null(가입 뒤 결과로 본다). */
    fun reason(status: String?): String? = when (status) {
        RPCStatus.taken -> taken
        RPCStatus.forbiddenWord -> forbiddenWord
        RPCStatus.impersonation -> impersonation
        RPCStatus.invalid -> invalid
        else -> null
    }
}
