import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 폰 가입(w16 · SPEC 작업 B → **1.0.20 계정만 — 명세 MV-03 · 계약 §3-1 · 안드로이드 판 10 WP-04 와 같은 규칙**).
///
/// 칸: 별명 · 이메일 · 비밀번호 + **[만 14세 이상이에요](필수)** + **[이용약관과 개인정보 처리방침에 동의해요](필수, 두 링크)** + 초대 코드(선택).
/// 소속 센터 칸 · 팀 만들기↔코드 전환 · '다른 센터 팀이에요' · 팀 없음 · 팀 만들어짐 단계는 없앴다(RG-01 · MI-03 — 센터는 그룹 개편에서 사라지고,
/// 서버 가입 트리거도 center 메타를 버린다 · G06). 팀이 없는 사람은 '지금' 탭 무소속 카드에서 든다(그 카드는 팀 칸 한 벌을 그대로 쓴다).
///
/// 흐름: `/auth/v1/signup {email, password, data:{display_name, age_14:true, terms_version}}`(center 없음) → 세션이 오면(또는 메일 코드 확인 뒤)
/// 초대 코드가 있을 때만 합류 한 번(legacy `join_team` · group `team_join` — 서버 모드로 고른다) → **합류 결과와 무관하게** 세션 스토어
/// `adoptSignedInSession`(로그인 성공과 같은 길). 초대 실패는 가입을 실패시키지 않는다(WBS A-21 — 계정은 이미 있다).
/// 합류를 세션 넘기기 **앞에** 두는 까닭: 넘기는 순간 소속 읽기가 뜬다 — 그 읽기가 방금 든 팀을 보게.
///
/// **켜는 날부터 새 가입은 구글·애플로만**(계약 §13-5): 서버 문 `features.social_login` 이 열리면 로그인 화면이 소셜 가입 화면으로 보내고,
/// 이 스토어도 이메일 가입을 가드에서 막는다(키보드 제출 길 포함). 메일 코드 확인 단계(옛 미확인 계정의 출구)는 그대로 산다.
///
/// 별명은 입력이 멈춘 뒤 `check_display_name`(anon)으로 미리 검사해 이유를 단추 **전에** 보인다(`nameLine`). 같은 이름이 거절됐으면 가드가 막는다
/// (서버 가입 트리거는 거절된 이름이어도 임시 별명으로 계정을 만든다 — 그 사람이 모른 채 '아잉이-xxxx' 가 되지 않게). 검사가 안 되면(망 · 함수 없음) 막지 않는다.
///
/// 버튼 비활성(`canSubmit`)과 제출 가드(`submit()` 의 nil)는 **둘 다** 둔다 — 키보드 제출 경로가 따로 있고 비활성만 두면 왜 막혔는지 말할 기회가 없다.
///
/// ## 가입 이메일 인증코드(w16 · SPEC-signup-otp 작업 P — 맥 `WorkTimerStoreSignUpOTP` 와 같은 규칙)
///
/// **두 서버 모드를 다 견딘다.** `signUp` 응답에 세션이 **있으면** 곧장 마무리로 가고, **없으면**(가입 확인을 켠 서버) 코드 화면으로 간다.
/// 세션이 생긴 뒤의 마무리는 **어느 갈래든 같은 함수**(`continueAfterSession`)다. 두 벌로 갈라지면 한쪽만 고쳐지는 날이 온다.
///
/// 실측한 서버 응답(2026-09-18 프로덕션에서 설정을 잠깐 켜고 직접 찍은 것)이 이 스토어의 갈래를 정한다:
/// - 이미 인증된 이메일로 가입하면 422 가 아니라 `identities: []` 인 **가짜 사용자**가 200 으로 온다 → 코어가
///   `.emailAlreadyRegistered` 로 던진다(세션 없음을 코드 화면으로 오해하면 영영 오지 않을 메일을 기다린다).
/// - 짧은 간격 재시도는 429 `over_email_send_rate_limit` — **오류가 아니라 "몇 초 뒤 다시"**다.
/// - 틀린 코드와 만료가 똑같이 403 `otp_expired` → 문구는 하나(재설정과 같은 상수).
/// - **재전송은 앞 코드를 무효화한다** → 재전송 안내가 그 사실을 말한다(`confirmResent`).
/// - `profiles` 행은 인증 전에 이미 있다(가입 트리거) → 인증 뒤에 프로필을 새로 만들지 않는다.
@MainActor
@Observable
package final class MobileSignUpStore {
    package enum Stage: Equatable, Sendable {
        /// 계정 칸(별명 · 이메일 · 비밀번호 · 초대 코드 · 체크 둘).
        case account
        /// 계정은 만들어졌는데 **아직 미확인**이다(가입 확인을 켠 서버 · 미확인 계정의 출구). 6자리 코드만 받는다.
        case confirmCode
    }

    /// 별명 미리 검사 한 번의 결과. 이름은 검사한 글자(앞뒤 공백 뺌) — 칸이 바뀌면 그 결과는 안 보인다.
    package enum NameCheck: Equatable, Sendable {
        case checking(String)
        case available(String)
        case rejected(String, message: String)

        var name: String {
            switch self {
            case .checking(let name), .available(let name), .rejected(let name, _): return name
            }
        }
    }

    /// 초대 코드 합류 한 번의 결과(가입 성패와 무관 — 시험 · 진단이 읽는다).
    package enum InviteOutcome: Equatable, Sendable {
        case joined
        /// 서버가 받지 않았다(not_found · expired · used_up · full · requested 등 낱말 그대로).
        case notJoined(String)
        /// 망 · 401 · 5xx — 가입은 이어 간다.
        case failed
    }

    package var displayName = ""
    package var email = ""
    package var password = ""
    /// [만 14세 이상이에요] — 기본 꺼짐(사람이 직접 체크해야 한다 — SF-09).
    package var ageConfirmed = false
    /// [이용약관과 개인정보 처리방침에 동의해요] — 기본 꺼짐.
    package var termsAgreed = false
    /// 초대 코드 칸(선택 — 코드 입력만 쓴다). 미리보기 · 정규화 규칙은 '지금' 탭 무소속 카드와 같은 물건(`MobileTeamJoinForm`)이다.
    @ObservationIgnored package let teamForm: MobileTeamJoinForm

    package var teamCode: String {
        get { teamForm.teamCode }
        set { teamForm.teamCode = newValue }
    }
    /// 미리보기 결과(nil = 미확인/불일치). **가입을 막지 않는다** — 코드는 선택이고, 합류 실패도 가입을 막지 않는다.
    package var joinPreview: TeamJoinPreview? {
        get { teamForm.joinPreview }
        set { teamForm.joinPreview = newValue }
    }
    package var joinPreviewMessage: String {
        get { teamForm.joinPreviewMessage }
        set { teamForm.joinPreviewMessage = newValue }
    }
    /// 화면 한 줄(거절 이유 · 실패 원인 · 코드 화면의 안내). 미리보기 문구는 `previewLine`, 별명 이유는 `nameLine` 으로 따로 간다.
    package private(set) var notice: String?
    package private(set) var isSubmitting = false
    /// 코드 재전송 왕복 중. 주 버튼(`isSubmitting`)과 나눠 둔다 — 재전송 때 주 버튼이 도는 것처럼 보이면 안 된다.
    package private(set) var isResending = false
    package private(set) var stage: Stage = .account
    /// 별명 미리 검사 결과(nil = 아직 · 검사 못 함). 화면은 `nameLine` 을 그린다.
    package private(set) var nameCheck: NameCheck?
    /// 코드를 보낸 **정규화된** 주소. verify 는 이 문자열을 그대로 써야 한다(서버가 아는 주소와 한 글자라도 다르면 403 이다).
    package private(set) var confirmSentEmail = ""
    /// >0 이면 재전송 잠금 + 남은 초 표시(재설정 화면과 같은 규칙).
    package private(set) var resendSeconds = 0
    /// 계정을 만들어 받은 세션. 초대 합류를 마치고 세션 스토어로 넘길 때까지 **여기서만** 쥔다. 테스트가 읽는다.
    @ObservationIgnored package private(set) var createdSession: SupabaseSession?
    /// 마지막 초대 합류의 결과(nil = 코드 없음 · 아직). 가입 성패와 무관하다.
    @ObservationIgnored package private(set) var inviteOutcome: InviteOutcome?
    @ObservationIgnored private var createdEmail = ""
    /// 코드 화면의 왕복 세대(늦은 응답 버리기). 미리보기와 따로 센다.
    @ObservationIgnored private var confirmGeneration = 0
    /// 발송 차수 — 0 이면 다음 잠금은 5초, 그 뒤는 60초(재설정 `consumeResendCooldownSeconds` 와 같은 규칙).
    @ObservationIgnored private var confirmSendCount = 0
    @ObservationIgnored private var cooldownTask: Task<Void, Never>?
    /// 별명 검사 재입력 경합(마지막 요청 우선).
    @ObservationIgnored private var nameSerial = 0
    /// 쿨다운 1초 대기. 테스트가 바꿔 60초를 실제로 자지 않는다(재설정 스토어와 같은 주입점).
    @ObservationIgnored package var sleep: @Sendable (Int) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(seconds))
    }

    @ObservationIgnored private let service: SupabaseWorkService
    @ObservationIgnored private let session: MobileSessionStore
    @ObservationIgnored private let clock: MobileClock

    package init(session: MobileSessionStore) {
        self.session = session
        self.service = session.service
        self.clock = session.clock
        self.teamForm = MobileTeamJoinForm(service: session.service)
        // 로그인 칸에 남아 있던 주소를 미리 채운다(가입하러 온 사람이 방금 로그인에 실패한 그 주소가 거의 항상 정답이다).
        if let stored = session.storedEmail { email = stored }
        // 〔1.0.20 · 명세 10〕 로그아웃 상태에서 받은 초대 링크의 코드를 '초대 코드' 칸에 미리 채운다.
        if let invite = session.signedOutInvite { teamForm.teamCode = invite.code }
    }

    // MARK: - 화면이 읽는 값

    /// 그룹 모드 서버인가(로그인 전 `client_release.mode` — 초대 코드 칸의 이름 · 합류 길이 갈린다).
    package var isGroupMode: Bool { session.serverMode.isGroup }

    /// 켜는 날부터(`features.social_login`) 이메일 새 가입은 받지 않는다(§13-5).
    package var emailSignUpClosed: Bool { session.socialLoginOpen }

    /// 가입 메타에 싣는 약관 판(로그인 전에는 게시한 판 — 맥 `GroupTermsVersion.fallback` 과 같다).
    package var termsVersion: String {
        session.bootstrap?.release?.termsVersion ?? MobileProfileCompletionText.fallbackTermsVersion
    }

    private var trimmedDisplayName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 지금 별명 칸 글자에 대한 거절(다른 글자에 대한 옛 결과는 무시).
    private var currentNameRejection: String? {
        if case .rejected(let name, let message)? = nameCheck, name == trimmedDisplayName { return message }
        return nil
    }

    /// 별명 칸 아래 한 줄 — 지금 칸 글자에 대한 검사 결과만(칸을 고치면 앞 결과는 사라진다).
    package var nameLine: (text: String, isError: Bool)? {
        guard let check = nameCheck, check.name == trimmedDisplayName, !trimmedDisplayName.isEmpty else { return nil }
        switch check {
        case .checking: return (MobileDisplayNameText.checking, false)
        case .available: return (MobileDisplayNameText.available, false)
        case .rejected(_, let message): return (message, true)
        }
    }

    /// 주 버튼을 **켜 둘** 수 있는가. 판정 자체는 `submit()` 의 가드에 있다(키보드 제출 길이 따로 있다).
    /// 코드 화면은 화면이 쥔 코드 6자리가 조건이라 여기서 못 판정한다 — `isPrimaryEnabled(code:)` 가 그 갈래를 덮는다.
    package var canSubmit: Bool {
        guard !isSubmitting, !isResending else { return false }
        switch stage {
        case .account: return !emailSignUpClosed && ageConfirmed && termsAgreed && currentNameRejection == nil
        case .confirmCode: return false
        }
    }

    /// 화면이 부르는 주 버튼 활성 조건. 코드 화면에서만 화면 상태(코드 칸)를 본다 — 나머지는 `canSubmit` 그대로.
    /// 빈 코드로 왕복해 레이트리밋을 태우지 않는다(재설정 `isPrimaryEnabled` 와 같은 이유).
    package func isPrimaryEnabled(code: String) -> Bool {
        guard stage == .confirmCode else { return canSubmit }
        guard !isSubmitting, !isResending else { return false }
        return MobilePasswordResetStore.normalizedCode(code).count == MobilePasswordResetStore.codeLength
    }

    package var primaryTitle: String {
        switch stage {
        case .account: return MobileSignUpText.signUp
        case .confirmCode: return MobileSignUpText.verifyCode
        }
    }

    package var headline: String {
        switch stage {
        case .account: return MobileSignUpText.subtitleAccount
        case .confirmCode: return MobileSignUpText.subtitleConfirm
        }
    }

    /// 머리 제목. 코드 화면만 다르다(가입 폼과 같은 제목을 달면 왜 코드 칸만 남았는지 알 수 없다).
    package var title: String {
        stage == .confirmCode ? MobileSignUpText.confirmTitle : MobileSignUpText.title
    }

    /// 초대 코드 칸 이름 · 도움말(legacy = 팀 코드 · group = 초대 코드 — 안드로이드 판 10 과 같은 글).
    package var inviteCodeLabel: String { isGroupMode ? MobileSignUpText.inviteCode : MobileSignUpText.teamCodeOptional }
    package var inviteCodeHelp: String { isGroupMode ? MobileSignUpText.inviteCodeHelp : MobileSignUpText.teamCodeHelp }

    /// 안내 줄을 **빨갛게** 그릴 것인가. 실패가 **아닌** 문구를 열거해 그 밖을 전부 오류로 본다
    /// (낱말 추정이 아니라 — 재설정 스토어 `noticeIsError` 와 같은 방향).
    package var noticeIsError: Bool {
        guard let notice else { return false }
        if notice.hasPrefix(MobileSignUpText.rateLimitedPrefix) { return false }
        switch notice {
        case MobileSignUpText.confirmSent, MobileSignUpText.confirmResent,
             MobilePasswordResetText.alreadySent, MobilePasswordResetText.cooldown:
            return false
        default:
            return true
        }
    }

    // MARK: - 미확인 계정의 출구(화면이 읽는다)

    /// 지금 안내가 "계정은 이미 있다"는 신호라 [인증 코드 받기] 출구를 달아야 하는가.
    /// **코어 매퍼(`AuthErrorRules`)의 문장을 그대로 읽는다** — 여기 글자를 따로 적으면 매퍼가 바뀌는 날 출구가 조용히 사라진다
    /// (맥 `offersSignUpConfirmationExit` 와 같은 근거).
    /// ★ **"이미 가입된 이메일"에는 달지 않는다**(2026-09-18 배포 전 검토). 그 문구가 뜨는 계정은 인증을 마친 계정이라
    ///   재전송해도 메일이 나가지 않는다 — 화면만 "새 코드를 보냈어요"라고 말하고 사람은 오지 않을 메일을 기다린다.
    package nonisolated static func offersConfirmationExit(for message: String) -> Bool {
        message == AuthErrorRules.message(for: SupabaseWorkServiceError.emailNotConfirmed, fallback: "")
    }

    /// 가입 화면(계정 칸)에서 출구를 보일 것인가 — 코드 화면에선 이미 그 안에 있으므로 달지 않는다.
    package var offersConfirmationExit: Bool {
        guard stage == .account, let notice else { return false }
        return Self.offersConfirmationExit(for: notice)
    }

    package var isResendEnabled: Bool { !isSubmitting && !isResending && resendSeconds <= 0 }
    package var resendTitle: String {
        resendSeconds > 0 ? "\(MobileSignUpText.resend) (\(resendSeconds)초)" : MobileSignUpText.resend
    }

    /// 초대 코드 칸 아래 한 줄: 안내/실패·확인 중(문구) · 찾은 팀 요약. 없으면 nil.
    /// **문구가 요약보다 먼저다** — 그 까닭은 `MobileTeamJoinForm.previewLine` 에 있다(w16 검증 결함).
    package var previewLine: (text: String, isSuccess: Bool)? { teamForm.previewLine }

    // MARK: - 초대 코드 미리보기(legacy 만 — 규칙은 `MobileTeamJoinForm`)

    /// 디바운스는 화면 몫이고 여기선 재입력 경합만 막는다(마지막 요청 우선). 테스트가 기다릴 수 있게 Task 를 돌려준다.
    /// group 모드 서버에서는 옛 미리보기(`lookup_team_by_code`)를 부르지 않는다 — 그날부터 옛 함수는 거둬진다(계약 §7 C). 합류 결과로 본다.
    @discardableResult
    package func previewTeamCode() -> Task<Void, Never> {
        guard !isGroupMode else {
            teamForm.cancelPendingPreview()
            joinPreview = nil
            joinPreviewMessage = ""
            return Task {}
        }
        return teamForm.previewTeamCode()
    }

    package func performPreviewTeamCode() async {
        guard !isGroupMode else { return }
        await teamForm.performPreviewTeamCode()
    }

    // MARK: - 별명 미리 검사(anon `check_display_name` — 소셜 첫 로그인 별명 화면과 같은 글자)

    /// 디바운스는 화면 몫(입력 멈춤 뒤 0.5초). 결과: ok → 쓸 수 있음 · 이유 낱말 넷 → 거절(가드가 막는다) ·
    /// 모르는 낱말 · 함수 없음 · 망 실패 → 아무 줄도 없음(가입 뒤 서버 결과로 본다).
    package func checkDisplayName() async {
        nameSerial += 1
        let serial = nameSerial
        let name = trimmedDisplayName
        guard !name.isEmpty else {
            nameCheck = nil
            return
        }
        nameCheck = .checking(name)
        let response = try? await service.checkDisplayName(name)
        guard serial == nameSerial else { return }
        guard let response = response ?? nil else {
            nameCheck = nil
            return
        }
        if response.status == .ok {
            nameCheck = .available(name)
        } else if let reason = MobileDisplayNameText.reason(response.status) {
            nameCheck = .rejected(name, message: reason)
        } else {
            nameCheck = nil
        }
    }

    // MARK: - 제출(가드: 길 → 입력 셋 → 별명 이유 → 만 14세 → 약관)

    /// 가드에 걸리면 **문구를 세우고 nil**(화면은 이 값을 보지 않고 부른다 — 막는 일은 여기서만).
    @discardableResult
    package func submit() -> Task<Void, Never>? {
        guard !isSubmitting, !isResending else { return nil }
        switch stage {
        case .confirmCode:
            // 코드 화면의 주 버튼은 `verifyCode(_:)` 다(코드는 화면이 쥔다 — 스토어에 남기지 않는다, 재설정과 같다).
            return nil
        case .account:
            // 켜는 날부터 새 가입은 구글·애플만 — 이메일 칸이 화면에 없어도 키보드 길로 새지 않게 여기서도 막는다(서버도 거절한다, §13-5).
            if emailSignUpClosed {
                notice = MobileSignUpText.emailSignUpClosed
                return nil
            }
            let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = trimmedDisplayName
            guard !trimmedEmail.isEmpty, !password.isEmpty, !name.isEmpty else {
                notice = MobileSignUpText.missingFields
                return nil
            }
            if let rejection = currentNameRejection {
                notice = rejection
                return nil
            }
            // 두 체크는 버튼을 끄지만 **키보드 제출 길이 따로 있다** — 그 길로 새면 나이·동의 기록 없는 계정이 생긴다.
            guard ageConfirmed else {
                notice = MobileSignUpText.ageRequired
                return nil
            }
            guard termsAgreed else {
                notice = MobileSignUpText.termsRequired
                return nil
            }
            notice = nil
            isSubmitting = true
            let password = password
            let terms = termsVersion
            return Task {
                await self.performSignUp(email: trimmedEmail, password: password, displayName: name, termsVersion: terms)
            }
        }
    }

    private func performSignUp(email: String, password: String, displayName: String, termsVersion: String) async {
        defer { isSubmitting = false }
        do {
            let created = try await service.signUp(email: email, password: password, displayName: displayName, termsVersion: termsVersion)
            // 어느 갈래든 비밀번호는 비운다(맥과 같다) — 계정은 이미 만들어졌고, 화면에 남길 이유가 없다.
            self.password = ""
            guard let created else {
                // ★ 세션 없이 200 = **가입 확인을 켠 서버**. 여기가 두 서버 모드의 유일한 갈림길이다(머리 주석).
                //   첫 메일은 가입 요청 자체가 보냈으므로 여기서 다시 보내지 않는다 — 코드 화면만 연다.
                enterConfirmation(email: email, message: MobileSignUpText.confirmSent)
                return
            }
            await continueAfterSession(created, email: email)
        } catch {
            switch AuthErrorRules.classify(error) {
            case .cancelled:
                return
            case .transient:
                // 429 는 오류가 아니라 "몇 초 뒤 다시"다(실측: 짧은 간격 재시도 = over_email_send_rate_limit).
                if let seconds = MobilePasswordResetStore.rateLimitSeconds(for: error) {
                    notice = MobileSignUpText.rateLimited(seconds: seconds)
                    return
                }
                notice = MobileSessionText.network
            case .fatal:
                notice = AuthErrorRules.message(for: error, fallback: MobileSignUpText.signUpFailed)
            }
        }
    }

    /// **세션이 생긴 시점의 유일한 마무리**(즉시 세션이 온 가입 · 코드 확인 뒤 — 두 갈래가 여기서 합류한다).
    /// 초대 코드가 있으면 합류를 **한 번** 해 보고, 결과와 무관하게 세션을 넘긴다(A-21 — 코드가 틀렸거나 서버가 막아도 계정은 이미 있다).
    private func continueAfterSession(_ created: SupabaseSession, email: String) async {
        createdSession = created
        createdEmail = email
        inviteOutcome = nil
        let code = SupabaseWorkService.normalizeInviteCode(teamCode)
        if !code.isEmpty {
            inviteOutcome = await joinWithInviteCode(code, accessToken: created.accessToken)
        }
        adopt(created, email: email)
    }

    /// 초대 코드 합류 한 번(legacy `join_team` · group `team_join` — 공용 층 합본). 실패를 삼킨다(방금 받은 세션이라 갱신 재시도가 없다).
    private func joinWithInviteCode(_ code: String, accessToken: String) async -> InviteOutcome {
        do {
            let response = try await service.joinGroupOrTeam(accessToken: accessToken, code: code, mode: session.serverMode)
            if response.status == .ok {
                session.noteInviteJoinedAtSignUp(code: code)
                return .joined
            }
            return .notJoined(response.status?.rawValue ?? "")
        } catch {
            return .failed
        }
    }

    // MARK: - 가입 이메일 인증코드(맥 WorkTimerStoreSignUpOTP 와 같은 규칙 · 재설정 화면의 코드 단계와 같은 문구)

    /// 코드 화면으로 넘어간다. 부르는 쪽이 **직전에 메일이 나갔다**는 것을 알고 있을 때만 쓴다(가입 요청 · 재전송 성공).
    /// 첫 잠금은 재설정과 같은 5초다 — 첫 메일이 실제로 안 오는 일이 있어 1분을 붙잡아 두면 할 수 있는 일이 없고,
    /// 서버 간격(60초)에 걸리면 429 가 주는 남은 초로 덮인다(`performResend`).
    private func enterConfirmation(email: String, message: String) {
        confirmSentEmail = MobilePasswordResetStore.normalizedEmail(email)
        createdEmail = confirmSentEmail
        stage = .confirmCode
        notice = message
        startCooldown(seconds: consumeResendCooldownSeconds())
    }

    /// 미확인 계정의 **출구**. 로그인 화면의 "이메일 확인 필요" · 가입 화면의 "이미 가입된 이메일"에서 온다.
    /// 계정은 이미 있으므로 이 흐름의 첫 발송은 **재전송**이다 — 보내고 나서 코드 화면에 선다.
    ///
    /// 주소가 형식에 안 맞으면 코드 화면을 열지 않는다(코드 화면엔 주소 칸이 없어 고칠 방법이 없다 — 맥과 같은 이유).
    package func beginConfirmation(email raw: String) async {
        let normalized = MobilePasswordResetStore.normalizedEmail(raw)
        guard MobilePasswordResetStore.isPlausibleEmail(normalized) else {
            notice = MobilePasswordResetText.invalidEmail
            return
        }
        cancelPendingWork()
        confirmSendCount = 0
        resendSeconds = 0
        confirmSentEmail = normalized
        createdEmail = normalized
        email = normalized
        stage = .confirmCode
        notice = nil
        await performResend()
    }

    /// [다시 받기]. 쿨다운은 **왕복 전에** 건다(헛왕복은 서버 카운터만 밀어 대기를 늘린다).
    package func resendCode() async {
        guard stage == .confirmCode, !confirmSentEmail.isEmpty else { return }
        guard !isSubmitting, !isResending else { return }
        guard resendSeconds <= 0 else {
            notice = MobilePasswordResetText.cooldown
            return
        }
        await performResend()
    }

    private func performResend() async {
        let email = confirmSentEmail
        guard !email.isEmpty else { return }
        // 이번 발송이 첫 발송인가(= 출구로 들어와 계정 존재를 모르는 상태인가). 재전송 안내가 갈린다.
        let isFirstSend = confirmSendCount == 0
        notice = nil
        isResending = true
        confirmGeneration &+= 1
        let generation = confirmGeneration
        defer { isResending = false }
        do {
            try await service.resendSignUpCode(email: email)
            guard generation == confirmGeneration else { return }
            // ★ **재전송은 앞 코드를 무효화한다**(실측) — 그걸 말하지 않으면 사용자는 첫 메일의 코드를 계속 넣고
            //   403 만 본다. 첫 발송(출구)에는 앞 코드가 없으므로 같은 말을 하면 안 된다.
            notice = isFirstSend ? MobileSignUpText.confirmSent : MobileSignUpText.confirmResent
            startCooldown(seconds: consumeResendCooldownSeconds())
        } catch {
            guard generation == confirmGeneration else { return }
            if case .cancelled = AuthErrorRules.classify(error) { return }
            // 어느 실패든 코드 화면에 머문다 — 물러날 주소 칸이 없고, 코드가 이미 메일함에 있을 수 있다.
            if let serverSeconds = MobilePasswordResetStore.rateLimitSeconds(for: error) {
                // 429 = 방금 이미 보냈다(가입 요청의 첫 메일이 간격 안이다). 남은 초는 **서버가 진실**이다.
                notice = MobilePasswordResetText.alreadySent
                consumeResendCooldownSeconds()
                startCooldown(seconds: serverSeconds)
                return
            }
            notice = failureMessage(error, fallback: MobileSignUpText.resendFailed)
        }
    }

    /// 방금 끝난 발송 뒤에 걸 쿨다운(초)을 정하고 차수를 한 칸 올린다(재설정 `consumeResendCooldownSeconds` 와 같은 규칙).
    @discardableResult
    private func consumeResendCooldownSeconds() -> Int {
        let seconds = confirmSendCount == 0
            ? MobilePasswordResetStore.firstResendDelaySeconds
            : MobilePasswordResetStore.resendCooldownSeconds
        confirmSendCount += 1
        return seconds
    }

    /// 남은 초는 **시계 기준 데드라인에서 매번 다시 계산**한다(잠자기·스케줄 지연이 누적 오차가 되지 않게 — 재설정과 같다).
    /// 쿨다운의 수명은 **Task 취소뿐**이다: 왕복 세대를 틱마다 견주면 코드를 틀린 순간(재전송 60초 안에 코드를 치는 게 보통이다)
    /// 루프가 남은 초를 남긴 채 빠져나가 [다시 받기 (48초)]가 영영 비활성이 된다(재설정에서 실측한 결함).
    private func startCooldown(seconds: Int) {
        let seconds = min(max(seconds, 1), 600)
        cooldownTask?.cancel()
        resendSeconds = seconds
        let deadline = clock.now().addingTimeInterval(TimeInterval(seconds))
        cooldownTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let remaining = Int(ceil(deadline.timeIntervalSince(self.clock.now())))
                guard remaining > 0 else {
                    if self.resendSeconds != 0 { self.resendSeconds = 0 }
                    return
                }
                if self.resendSeconds != remaining { self.resendSeconds = remaining }
                let sleep = self.sleep
                await sleep(1)
            }
        }
    }

    /// 6자리 코드 검증 → 세션 → **즉시 세션이 온 가입과 같은 마무리**(`continueAfterSession`).
    /// 6자리 미만은 왕복 전에 거른다. 실패하면 코드 화면에 그대로 머문다([다시 받기]가 거기 있다).
    package func verifyCode(_ code: String) async {
        guard stage == .confirmCode else { return }
        let normalizedCode = MobilePasswordResetStore.normalizedCode(code)
        guard normalizedCode.count == MobilePasswordResetStore.codeLength else {
            notice = MobilePasswordResetText.invalidCode
            return
        }
        let email = confirmSentEmail
        guard !email.isEmpty else {
            // 어느 주소로 보냈는지 모르면 검증할 수 없다(있을 수 없는 상태) — 가입 폼으로 되돌린다.
            stage = .account
            notice = MobilePasswordResetText.invalidEmail
            return
        }
        guard !isSubmitting, !isResending else { return }
        notice = nil
        isSubmitting = true
        confirmGeneration &+= 1
        let generation = confirmGeneration
        defer { isSubmitting = false }
        let verified: SupabaseSession
        do {
            verified = try await service.verifySignUpCode(email: email, code: normalizedCode)
        } catch {
            guard generation == confirmGeneration else { return }
            if case .cancelled = AuthErrorRules.classify(error) { return }
            // 틀린 코드와 만료가 똑같이 403 otp_expired 라 문구는 하나다(실측) — 둘을 가르는 척하면 거짓말이 된다.
            if MobilePasswordResetStore.rateLimitSeconds(for: error) != nil {
                notice = MobilePasswordResetText.cooldown
                return
            }
            notice = AuthErrorRules.classify(error) == .transient
                ? MobileSessionText.network
                : MobilePasswordResetText.codeRejected
            return
        }
        // 화면을 떠났거나(그 사람을 로그인시키면 안 된다) 그 사이 다른 로그인이 있었으면 이 세션은 버린다.
        guard generation == confirmGeneration, !session.isSignedIn else { return }
        cooldownTask?.cancel()
        cooldownTask = nil
        resendSeconds = 0
        confirmSentEmail = ""
        confirmSendCount = 0
        notice = nil
        // 여기부터는 즉시 세션이 온 가입과 한 줄도 다르지 않다 — 팀 합류/만들기가 그 함수 안이다.
        await continueAfterSession(verified, email: email)
    }

    /// 화면을 떠날 때. **상태(만들어진 계정 · 단계)는 그대로 두고** 날아가 있는 왕복과 카운트다운만 끊는다 —
    /// 서버의 계정은 미확인으로 남고, 다음에 로그인/가입을 시도하면 그 문구의 출구가 다시 코드 화면으로 데려온다.
    package func cancelPendingWork() {
        confirmGeneration &+= 1
        teamForm.cancelPendingPreview()
        cooldownTask?.cancel()
        cooldownTask = nil
    }

    private func failureMessage(_ error: Error, fallback: String) -> String? {
        MobileTeamJoinForm.failureMessage(error, fallback: fallback)
    }

    /// 로그인 성공과 같은 길(세션 스토어 `adoptSignedInSession`). 이미 다른 세션이 들어와 있으면(있을 수 없지만) 덮지 않는다.
    private func adopt(_ created: SupabaseSession, email: String) {
        guard !session.isSignedIn else { return }
        // 〔1.0.25 · A04〕 이 기기에서 새로 만든 계정 — 세션을 넘기기 **전에** 적는다(탭이 서기 전에 문이 첫 안내를 본다).
        // 바로 세션이 온 가입 · 코드 확인 가입이 모두 이 한 곳을 지난다.
        session.firstRunGuide.markNewAccount(created.userID)
        session.adoptSignedInSession(created, email: email)
        createdSession = nil
        notice = nil
    }
}

/// 가입 화면 문구. 맥과 뜻이 같은 가드 문구는 **맥 문장 그대로**(`WorkTimerStore.signUp()` · `WorkTimerStoreAuth`) —
/// 같은 입력에 두 앱이 다른 말을 하면 팀 안내 문서(docs/team-install.md)가 한쪽에서 틀린다.
package enum MobileSignUpText {
    package static let title = "가입하기"
    /// 〔1.0.20〕 계정만 만드는 가입(안드로이드 판 10 `SignUpText.subtitleAccount` 와 같은 글).
    package static let subtitleAccount = "별명과 이메일로 계정을 만들어요"
    package static let confirmTitle = "이메일 인증"
    package static let subtitleConfirm = "메일로 받은 6자리 코드를 넣어 주세요"

    // 〔1.0.20 · MV-03〕 체크 둘(필수 · 기본 꺼짐) — 소셜 첫 로그인 별명 화면과 같은 글.
    package static let ageCheck = MobileProfileCompletionText.ageCheck
    package static let termsCheck = MobileProfileCompletionText.termsCheck
    package static let ageRequired = MobileProfileCompletionText.ageRequired
    package static let termsRequired = MobileProfileCompletionText.termsRequired
    // 초대 코드 칸(선택). legacy = 팀 코드 · group = 초대 코드(안드로이드 판 10 과 같은 글).
    package static let inviteCode = "초대 코드 (선택)"
    package static let inviteCodeHelp = "초대 코드가 있으면 넣어 주세요 · 없어도 가입할 수 있어요"
    package static let teamCodeOptional = "팀 코드 (선택)"
    package static let teamCodeHelp = "팀 코드가 있으면 넣어 주세요 · 없어도 가입할 수 있어요"
    /// 켜는 날부터 이메일 새 가입은 닫힌다(§13-5 — 안드로이드 판 10 과 같은 글).
    package static let emailSignUpClosed = "이메일 가입은 더 받지 않아요 · 구글이나 애플로 가입해 주세요"

    // 약관 동의(앱스토어 심사 지침 1.2 — 사용자 생성 콘텐츠 앱은 약관에 동의를 받고, 그 약관에 무관용 규칙이 있어야 한다).
    // 1.0.20 부터 폰 가입 화면은 **체크 칸**(`termsCheck` — 그룹 개편 동의 판 기록 · MV-03)과 그 아래 두 링크를 쓴다. 아래 한 줄은
    // 맥 legacy 가입 화면이 같은 뜻의 문장으로 참조하고 링크 둘의 값 시험이 잰다 — 폰 화면에서는 더 그리지 않는다.
    // 두 링크는 실제로 열리는 페이지여야 한다(GitHub Pages — docs/terms.md · docs/privacy.md).
    package static let termsAgreement = "가입하면 이용약관과 개인정보 처리방침에 동의하는 것으로 봅니다"
    package static let termsLink = "이용약관"
    package static let privacyLink = "개인정보 처리방침"
    /// 나 → 설정의 이용약관 링크 · 맥과 같은 주소 — 코어 한 곳(`CheckAppLinks`)이다.
    package static let termsURL = CheckAppLinks.termsOfService
    /// 나 → 설정의 처리방침 링크와 **같은 주소**여야 한다(`MeText.privacyPolicyURL`).
    package static let privacyURL = URL(string: "https://yehsung.github.io/check/privacy")!

    /// 위 한 줄에 두 링크를 심은 것(화면이 그대로 그린다). 링크는 **글자 안**에 있다 — 줄 밑에 버튼 두 개를 따로 두면
    /// 가입 버튼 아래에 누를 것이 셋이 되어 주 동작이 흐려진다. 순수 값이라 macOS 테스트가 링크 둘을 값으로 잰다.
    package static var termsAgreementAttributed: AttributedString {
        var text = AttributedString(termsAgreement)
        if let range = text.range(of: termsLink) {
            text[range].link = termsURL
            text[range].underlineStyle = .single
        }
        if let range = text.range(of: privacyLink) {
            text[range].link = privacyURL
            text[range].underlineStyle = .single
        }
        return text
    }

    package static let signUp = "가입"
    // 아래 팀 칸 글자는 '지금' 탭 무소속 카드(`NowTeamJoinCard`)가 쓴다 — 1.0.20 가입 화면은 팀을 만들지 않는다.
    package static let createAndStart = "팀 만들고 시작하기"
    package static let join = "참여하기"
    package static let noCodePrompt = "팀 코드가 없나요?"
    package static let switchToCreate = "새 팀 만들기"
    package static let switchToCode = "코드로 참여하기"

    package static let displayName = "별명"
    package static let email = "이메일"
    package static let password = "비밀번호"
    package static let teamCode = "팀 코드"
    package static let teamName = "팀 이름"
    package static let weeklyGoal = "주간 목표"

    // 가드 문구(가입: 입력 셋 → 별명 이유 → 만 14세 → 약관 · 팀 칸 둘은 '지금' 탭 카드).
    package static let missingFields = "별명, 이메일, 비밀번호를 모두 입력해 주세요"
    package static let teamNameRequired = "팀 이름을 입력해 주세요"
    package static let codeUnverified = "팀 코드를 확인해 주세요"
    // 미리보기(맥 performPreviewTeamCode).
    package static let previewChecking = "확인 중"
    package static let previewMiss = "코드를 확인해 주세요"
    /// 코드는 맞았는데 합류가 0행일 때 — 맥 `teamlessJoinBlockedMessage` 와 같은 문장(서버 근거는 `join_team` 의 센터 게이트).
    package static let teamlessJoinBlocked = "다른 센터 팀이에요 — 같은 센터 코드인지 확인해 주세요"
    // 가입 이메일 인증코드(맥 `WorkTimerStore.signUpConfirm*Message` 와 같은 뜻).
    //
    // 예전엔 세션 없는 200 을 "확인 메일을 보냈어요 · 메일의 링크를 누른 뒤 로그인해 주세요"로 말했다. 그 링크는
    // `check://auth` 로 리다이렉트되는데 그 스킴을 등록한 앱이 없어 **죽은 링크**였다(비밀번호 재설정이 OTP 로 간 이유와 같다).
    /// 코드 화면의 첫 안내. "메일이 안 와요"의 첫 답은 스팸함이다 — 커스텀 SMTP 발신(aing-check)이라 실제로 그리로 간다.
    package static let confirmSent = "인증 코드를 보냈어요 · 안 오면 스팸함을 확인해 주세요"
    /// 재전송 성공. ★ **재전송은 앞 코드를 무효화한다**(실측) — 그 사실을 말하지 않으면 사용자는 첫 메일의 코드를 계속 넣는다.
    package static let confirmResent = "새 코드를 보냈어요 · 앞 코드는 이제 쓸 수 없어요, 마지막 메일의 코드를 넣어 주세요"
    /// 코드 화면에 늘 붙는 도움말. `resend` 는 **이미 인증된 계정에도 빈 200** 이라(GoTrue 가 계정 존재를 흘리지 않는다)
    /// 출구로 들어온 사람이 인증된 계정이면 메일은 영영 오지 않는다 — 그 사람이 할 일은 로그인이다.
    /// 안내 줄(사라지는 문구)이 아니라 **고정 도움말**로 두는 이유: 그 사실은 재전송 결과와 상관없이 늘 참이다.
    package static let confirmHelp = "이미 인증을 마친 계정이면 메일이 오지 않아요 · 그때는 로그인해 주세요"
    /// 미확인 계정의 출구 버튼("이미 가입된 이메일" · "이메일 확인 필요" 아래).
    package static let confirmExit = "인증 코드 받기"
    package static let verifyCode = "코드 확인"
    package static let resend = "다시 받기"
    package static let resendFailed = "코드를 보내지 못했어요 · 잠시 뒤 다시 시도해 주세요"
    /// 429(over_email_send_rate_limit). 오류가 아니라 "몇 초 뒤 다시"다 — 서버가 초를 주면 그 초를 그대로 보여 준다.
    /// 앞머리를 상수로 둔 이유: 안내/오류 색 판정(`noticeIsError`)이 초가 붙은 문장도 안내로 알아봐야 한다.
    package static let rateLimitedPrefix = "조금 뒤에 다시 시도해 주세요"
    package static func rateLimited(seconds: Int?) -> String {
        guard let seconds, seconds > 0 else { return rateLimitedPrefix }
        return "\(rateLimitedPrefix) (\(seconds)초)"
    }
    // 실패 폴백(맥 authMessage(for:fallback:) 의 fallback 그대로).
    package static let signUpFailed = "계정 생성 실패"
    package static let createTeamFailed = "팀 생성 실패"
    package static let joinFailed = "합류 실패"

    /// 맥 `TeamCodePreviewSlot` 과 같은 요약.
    package static func previewLine(_ preview: TeamJoinPreview) -> String {
        "팀 \(preview.name) · \(preview.memberCount)명 · 주 \(preview.weeklyGoalHours)시간"
    }

    package static func goalHours(_ hours: Int) -> String { "\(hours)시간" }
}
