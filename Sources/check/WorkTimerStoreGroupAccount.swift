import AppKit
import AuthenticationServices
import CheckCore
import Foundation
import Observation

// 그룹 개편 M4(맥 화면 2) — 가입 · 로그인 · 첫 로그인 한 번 묻기(계약 판 1 §3-1 · §13-5 · §13-6 M · §13-7, 결정 MV-03 · SF-09 · SF-13 ·
// AU-01 · AU-02 · AI-01). 그리는 쪽은 `CheckGroupAccountViews.swift`.
//
// 세 덩어리:
//  ① 가입 화면 — 로그인 **전** 문은 `client_release('macos')`(일반 쪽 모드 · features)다(로그인 뒤엔 `app_bootstrap` 이 이긴다, ◇42).
//     · `features.social_login` 참: 새 가입은 **구글 · 애플 단추만**, 이메일은 '기존 계정 로그인'만(§13-5).
//     · 거짓 + group 모드: 이메일 가입 — 팀 코드 · 센터 칸 없음, 초대 코드는 선택, 만 14세 확인 · 약관 동의(terms_version 을 가입 메타로).
//     · 거짓 + legacy(켜는 날 전 · 옛 서버 · 판을 모름): **지금 가입 화면 그대로**(팀 코드 · 센터 — 이 파일은 끼어들지 않는다).
//  ② 구글 · 애플 — 브라우저 PKCE(§9 · §13-6 M): `socialAuthorizeURL` → 시스템 로그인 시트(ASWebAuthenticationSession, **사용자가
//     단추를 누를 때만** 뜬다 — 시험은 `SocialAuthPresenting` 대역을 꽂는다) → 콜백 `aingcheck://auth/callback?code=` → `exchangePKCE`
//     → 지금 로그인 마무리(`completeSignIn`) 그대로. 콜백 주소는 안드로이드와 같은 글자다(서버 허용 목록 한 줄을 같이 쓴다).
//     ASWebAuthenticationSession 은 콜백 스킴을 스스로 가로채므로 Info.plist(CFBundleURLTypes) · entitlement 를 더하지 않는다.
//  ③ 첫 로그인 한 번 묻기(팀 카드 자리 — 근무 단추는 막지 않는다):
//     · 소셜 첫 로그인 · 별명 미정(`display_name_pending`) → 별명 · 만 14세 · 약관 → `complete_profile`(SF-13 · SF-09).
//     · 기존 사용자 · 나이 미확인 또는 약관 판이 바뀜(`release.terms_version ≠ me.terms_version`, §13-7) → `confirm_age(p_terms_version)`.
//     · AI 토큰 '모을까요'(`me.token_consent_needed`) → `set_token_collection(p_on)`. **답하기 전엔 토큰 숫자를 올리지 않는다**
//       (group 모드에서는 서버도 버린다 — §1-8). 설정 '내 정보'에 끄기 스위치.
//     셋 모두 그룹 화면 문(groups_ui)이 열렸을 때만 묻는다 — 켜는 날 전(legacy)엔 지금 화면 그대로다.

// MARK: - 상수

enum SocialLoginConfig {
    /// 브라우저 로그인 뒤 돌아올 주소. **서버(GoTrue) 허용 목록에 이 글자 그대로** 있어야 한다(안드로이드 §13-6 M 과 같은 값).
    static let redirectURL = "aingcheck://auth/callback"
    /// ASWebAuthenticationSession 이 가로챌 스킴(위 주소의 앞부분).
    static let callbackScheme = "aingcheck"
}

enum GroupTermsVersion {
    /// 로그인 전(가입 화면)에 쓸 약관 판 — 게시한 처리방침 · 이용약관 새 판의 시행일(2026-12-01). 로그인 뒤에는 서버 값
    /// (`app_bootstrap.release.terms_version`)이 이긴다. 시행일이 밀리면 서버 값이 먼저 바뀌고, 이 글자는 다음 판에서 맞춘다.
    static let fallback = "2026-12-01"
}

// MARK: - 상태 한 벌

@MainActor
@Observable
final class GroupAccountState {
    /// 로그인 전 판 정보(`client_release('macos')`). nil = 모름(옛 서버 · 아직 못 읽음) → 지금 가입 화면.
    /// **이 상태는 요청을 내지 않는다** — 값은 막기 갈래의 부트 주기(로그인 전 5분 박자)가 받은 것을 `adoptPreLoginRelease` 로 비춘다.
    var preLoginRelease: ClientRelease?

    /// 가입 화면(그룹 모드 이메일 · 소셜)의 확인 칸 둘과 초대 코드(선택).
    var signupAge14 = false
    var signupTermsAgreed = false
    var signupInviteCode = ""

    /// 브라우저 로그인 중인 공급자(단추 잠금).
    var socialInFlight: SocialProvider?
    /// 소셜 로그인의 결과 한 줄(실패만 — 취소는 아무것도 안 그린다).
    var socialMessage: String?

    /// 소셜 첫 로그인의 별명 정하기 단계를 그리는가.
    var profileNeeded = false
    var profileName = ""
    var profileAge14 = false
    var profileTermsAgreed = false
    var profileMessage: String?
    var profileInFlight = false

    /// 기존 사용자 한 번 확인.
    var ageConfirmChecked = false
    var ageConfirmInFlight = false
    /// 이 실행에서 확인을 마쳤다(부트가 다시 와서 같은 값을 말해도 다시 묻지 않는다).
    var ageConfirmDone = false
    var ageConfirmMessage: String?

    /// AI 토큰 '모을까요' 답(nil = 아직). 답하면 부트가 다시 오기 전까지 이 값이 이긴다.
    var tokenConsentAnswer: Bool?
    var tokenConsentInFlight = false
    var tokenConsentMessage: String?

    /// 브라우저 로그인 창 — 시험은 대역을 꽂는다(창을 띄우지 않는다).
    @ObservationIgnored var presenter: (any SocialAuthPresenting)?

    init() {}

    /// 로그아웃 — 계정의 것만(로그인 전 판 정보 · 시험 대역은 남긴다).
    func resetForSignOut() {
        signupAge14 = false
        signupTermsAgreed = false
        signupInviteCode = ""
        socialInFlight = nil
        socialMessage = nil
        profileNeeded = false
        profileName = ""
        profileAge14 = false
        profileTermsAgreed = false
        profileMessage = nil
        profileInFlight = false
        ageConfirmChecked = false
        ageConfirmInFlight = false
        ageConfirmDone = false
        ageConfirmMessage = nil
        tokenConsentAnswer = nil
        tokenConsentInFlight = false
        tokenConsentMessage = nil
    }
}

// MARK: - 브라우저 로그인 창

/// 브라우저 로그인 한 번 — 주소를 열고 콜백 주소를 돌려준다(취소면 `CancellationError`). 맥은 ASWebAuthenticationSession.
@MainActor
protocol SocialAuthPresenting: AnyObject {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL
}

/// 시스템 로그인 시트(사용자가 단추를 누른 순간에만 만든다). 시트는 앱 창 밖의 시스템 화면이다.
@MainActor
final class WebAuthSessionPresenter: NSObject, SocialAuthPresenting, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callback, error in
                Task { @MainActor in self?.session = nil }
                if let callback {
                    continuation.resume(returning: callback)
                } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                    continuation.resume(throwing: CancellationError())
                } else {
                    continuation.resume(throwing: error ?? URLError(.cancelled))
                }
            }
            session.presentationContextProvider = self
            // 브라우저에 이미 로그인한 구글 · 애플 계정을 쓰게 한다(매번 비밀번호를 다시 치지 않게).
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                self.session = nil
                continuation.resume(throwing: URLError(.cannotOpenFile))
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            NSApp.keyWindow ?? NSApp.windows.first { $0.isVisible } ?? ASPresentationAnchor()
        }
    }
}

// MARK: - 문구

enum GroupAccountCopy {
    static let google = "구글로 계속하기"
    static let apple = "애플로 계속하기"
    static let socialSignUpLead = "구글이나 애플 계정으로 가입해요"
    static let emailOnlyForExisting = "이메일로 가입한 기존 계정은 로그인에서 들어와요"
    static let emailSignInDivider = "또는 이메일로 로그인"
    static let age14 = "만 14세 이상이에요"
    static let terms = "이용약관과 개인정보 처리방침에 동의해요"
    static let inviteCodeOptional = "초대 코드(있으면)"
    static let inviteCodeNote = "초대 코드가 없으면 혼자 쓰다가 나중에 그룹에 들 수 있어요"
    static let groupCreateNote = "그룹을 만들려면 구글이나 애플로 가입해 주세요"
    static let needChecks = "만 14세 확인과 약관 동의를 체크해 주세요"
    static let socialFailed = "로그인하지 못했어요. 잠시 후 다시 해 주세요"
    static let socialNoCode = "로그인 창에서 돌아오지 못했어요. 다시 해 주세요"

    static let profileTitle = "처음 오셨네요"
    static let profileLead = "다른 사람에게 보일 별명을 정해 주세요"
    static let profileName = "별명"
    static let profileSubmit = "시작하기"

    static let ageTitle = "한 번만 확인할게요"
    static let ageLead = "새 이용약관과 개인정보 처리방침이 적용돼요. 만 14세 이상만 쓸 수 있어요"
    static let ageSubmit = "확인했어요"

    static let consentTitle = "AI 토큰 숫자를 모을까요?"
    static let consentLead = "이 맥의 AI 도구가 쓴 토큰 숫자만 모아 순위와 기록에 써요. 대화 내용은 읽지도 올리지도 않아요"
    static let consentYes = "모을게요"
    static let consentNo = "안 모을래요"
    static let consentSettingsTitle = "AI 토큰 숫자 모으기"
    static let consentSettingsDetail = "끄면 토큰 숫자를 올리지 않고, 이미 올린 숫자도 지워요."

    static func profileStatus(_ status: RPCStatus) -> String {
        switch status {
        case .taken: return "이미 쓰는 별명이에요"
        case .forbiddenWord: return "쓸 수 없는 낱말이 들어 있어요"
        case .impersonation: return "운영자로 보일 수 있는 별명은 쓸 수 없어요"
        case .invalid: return "별명을 확인해 주세요"
        case .ageRequired: return "만 14세 이상인지 확인해 주세요"
        case .termsRequired: return "약관에 동의해 주세요"
        default: return "잠시 후 다시 해 주세요"
        }
    }
}

// MARK: - 판정(화면이 묻는 것)

extension WorkTimerStore {
    /// 로그인 전 가입 화면이 소셜 단추만 쓰는가(§13-5 — `features.social_login`).
    var loginUsesSocialOnly: Bool {
        !isSignedIn && groupAccount.preLoginRelease?.socialLoginEnabled == true
    }

    /// 로그인 전 가입 화면이 그룹 모드 이메일 가입(팀 코드 · 센터 없음 · 초대 코드 선택 · 만 14세 · 약관)인가.
    var loginUsesGroupSignup: Bool {
        !isSignedIn && !loginUsesSocialOnly && groupAccount.preLoginRelease?.mode?.isGroup == true
    }

    /// 지금 약관 판(로그인 뒤 서버 값 → 없으면 게시한 판).
    var currentTermsVersion: String {
        appBootstrap?.release?.termsVersion ?? GroupTermsVersion.fallback
    }

    /// 그룹 모드 이메일 가입 단추를 켤 수 있는가.
    var canSubmitGroupSignUp: Bool {
        canSync && groupAccount.signupAge14 && groupAccount.signupTermsAgreed
    }

    /// 소셜 가입 단추를 켤 수 있는가(가입 쪽만 두 칸을 본다 — 로그인 쪽은 늘 켜짐).
    func canStartSocial(signUp: Bool) -> Bool {
        guard groupAccount.socialInFlight == nil else { return false }
        return !signUp || (groupAccount.signupAge14 && groupAccount.signupTermsAgreed)
    }

    /// 팀 카드 자리에 띄울 한 번 묻기(우선순위: 별명 → 나이 · 약관 → 토큰). nil = 없음.
    var pendingAccountQuestion: AccountQuestion? {
        guard asksAccountQuestions else { return nil }
        if groupAccount.profileNeeded || appBootstrap?.me?.displayNamePending == true { return .completeProfile }
        if needsAgeConfirmation { return .confirmAge }
        if tokenConsentPending { return .tokenConsent }
        return nil
    }

    /// 기존 사용자 한 번 확인이 필요한가 — 나이 미확인이거나 동의한 약관 판이 지금 판과 다르다(§13-7). 부트가 없으면 거짓.
    var needsAgeConfirmation: Bool {
        guard !groupAccount.ageConfirmDone, let me = appBootstrap?.me else { return false }
        if me.ageConfirmed == false { return true }
        if let current = appBootstrap?.release?.termsVersion, me.termsVersion != current { return true }
        return false
    }

    /// 한 번 묻기 카드를 세울 수 있는가 — 묻는 카드(`pendingAccountQuestion`)와 그 답을 기다리며 막는 문(`tokenConsentPending`)이
    /// **같은 술어**를 본다. 둘이 갈리면(예: mode=group 인데 groups_ui 가 빠진 부트) 묻지도 않고 토큰 올리기만 영영 멈춘다(검토 ui#11).
    var asksAccountQuestions: Bool { isSignedIn && showsGroupScreens }

    /// AI 토큰 '모을까요'에 아직 답하지 않았다(묻는 카드가 서는 판 · 서버가 물어 달라고 함). 참이면 **토큰 숫자를 올리지 않는다**.
    /// 카드가 못 서는 판에서는 막지 않는다 — 그 판에서 서버가 버리는 것(§1-8 group 모드 consent_at 없음)은 서버 몫이다.
    var tokenConsentPending: Bool {
        asksAccountQuestions && groupAccount.tokenConsentAnswer == nil && appBootstrap?.me?.tokenConsentNeeded == true
    }

    /// 설정 '내 정보'에 토큰 모으기 스위치를 세우는가(group 모드 — legacy 는 지금처럼 서버 설정만).
    var showsTokenCollectionSwitch: Bool { isSignedIn && showsGroupScreens && isGroupMode }
}

/// 팀 카드 자리의 한 번 묻기 종류.
enum AccountQuestion: Equatable {
    case completeProfile
    case confirmAge
    case tokenConsent
}

// MARK: - 흐름

extension WorkTimerStore {
    /// 로그인 전 판 정보를 받아 화면 문(소셜 · 그룹 가입)에 비춘다. **네트워크를 내지 않는다.**
    ///
    /// `client_release('macos')` 를 내는 곳은 막기 갈래(WorkTimerStoreBootstrap `refreshClientRelease` → `updateGate.clientRelease`)
    /// 한 곳이다 — 실행 때부터 5분 박자로 묻는다. 이 화면이 따로 물으면 같은 값을 두 벌로 들고 요청도 두 번 나간다(검토 ui#2).
    /// 합칠 때 그 함수가 받은 값(nil 포함)을 여기로 넘긴다. `updateGate.clientRelease` 는 관찰 밖(@ObservationIgnored)이라
    /// 가입 화면이 직접 읽으면 값이 와도 다시 그려지지 않는다 — 그래서 관찰되는 거울 한 칸을 둔다.
    /// 로그인 뒤엔 비춘 값을 쓰지 않는다(부트가 이긴다 — 판정 술어가 `!isSignedIn` 을 본다).
    func adoptPreLoginRelease(_ release: ClientRelease?) {
        if groupAccount.preLoginRelease != release { groupAccount.preLoginRelease = release }
    }

    /// 세션이 막 생긴 새 길(그룹 가입 · 소셜)에서 부트가 아직 없으면 한 번 읽는다 — 가입 직후 초대 코드 들어가기가 group 길(`team_join`)을
    /// 타게(부트 주기는 그 뒤에 돈다). 이미 있으면 아무것도 안 한다.
    func ensureBootstrapForFreshSession() async {
        guard appBootstrap == nil, let session else { return }
        guard let boot = try? await service.loadBootstrap(accessToken: session.accessToken) else { return }
        guard self.session?.userID == session.userID, appBootstrap == nil else { return }
        appBootstrap = boot
    }

    /// 그룹 모드 이메일 가입(§3-1 — 메타 `{display_name, age_14:true, terms_version}`, center 없음). 초대 코드는 선택 —
    /// 있으면 가입 뒤 곧바로 `team_join`(승인제면 요청), 없으면 개인으로 시작. 막는 조건은 여기서 말한다(Enter 길도 같은 문).
    @discardableResult
    func signUpGroupMode() -> Task<Void, Never>? {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty, !trimmedName.isEmpty else {
            syncMessage = "이메일, 비밀번호, 별명 필요"
            return nil
        }
        guard groupAccount.signupAge14, groupAccount.signupTermsAgreed else {
            syncMessage = GroupAccountCopy.needChecks
            return nil
        }
        let code = groupAccount.signupInviteCode
        let terms = currentTermsVersion
        let password = password
        return Task { @MainActor in
            syncMessage = "계정 생성 중"
            let generation = sessionGeneration
            do {
                guard let created = try await service.signUp(email: trimmedEmail, password: password, displayName: trimmedName,
                                                             termsVersion: terms) else {
                    guard generation == sessionGeneration else { return }
                    self.password = ""
                    syncMessage = "확인 메일 필요"
                    enterSignUpConfirmation(email: trimmedEmail, displayName: trimmedName, center: nil)
                    return
                }
                guard generation == sessionGeneration else { return }
                session = created
                await ensureBootstrapForFreshSession()
                guard generation == sessionGeneration else { return }
                // 초대 코드는 선택 — 가입 마무리의 '코드로 들어가기' 갈래가 group 길로 처리한다(없으면 개인).
                isCreateTeamMode = false
                signupTeamCode = GroupInviteInput.code(from: code)
                await completeSignUp(created, email: trimmedEmail, displayName: trimmedName, center: nil)
            } catch {
                guard generation == sessionGeneration else { return }
                syncMessage = authMessage(for: error, fallback: "계정 생성 실패")
            }
        }
    }

    /// 구글 · 애플로 계속하기(가입 · 로그인 같은 길 — 서버가 처음이면 계정을 만든다). `signUp` 이면 두 확인 칸을 본다.
    @discardableResult
    func beginSocialLogin(_ provider: SocialProvider, signUp: Bool) async -> Bool {
        guard !isSignedIn, groupAccount.socialInFlight == nil else { return false }
        if signUp, !(groupAccount.signupAge14 && groupAccount.signupTermsAgreed) {
            groupAccount.socialMessage = GroupAccountCopy.needChecks
            return false
        }
        groupAccount.socialInFlight = provider
        groupAccount.socialMessage = nil
        defer { groupAccount.socialInFlight = nil }
        let verifier = PKCE.makeVerifier()
        let generation = sessionGeneration
        do {
            let url = try service.socialAuthorizeURL(provider: provider, redirectTo: SocialLoginConfig.redirectURL,
                                                     codeChallenge: PKCE.challenge(for: verifier))
            let presenter = groupAccount.presenter ?? {
                let made = WebAuthSessionPresenter()
                groupAccount.presenter = made
                return made
            }()
            let callback = try await presenter.authenticate(url: url, callbackScheme: SocialLoginConfig.callbackScheme)
            guard generation == sessionGeneration, !isSignedIn else { return false }
            guard let code = Self.socialAuthCode(from: callback) else {
                groupAccount.socialMessage = GroupAccountCopy.socialNoCode
                return false
            }
            syncMessage = "로그인 중"
            let signedIn = try await service.exchangePKCE(authCode: code, codeVerifier: verifier)
            guard generation == sessionGeneration else { return false }
            session = signedIn
            await ensureBootstrapForFreshSession()
            guard generation == sessionGeneration else { return false }
            await completeSignIn(signedIn, email: nil)
            await checkProfileAfterSocialLogin(carryChecks: signUp)
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            groupAccount.socialMessage = authMessage(for: error, fallback: GroupAccountCopy.socialFailed)
            if syncMessage == "로그인 중" { syncMessage = "로그인 필요" }
            return false
        }
    }

    /// 콜백 주소에서 code 를 꺼낸다(쿼리 · 조각 둘 다 본다 — GoTrue 는 쿼리로 준다). 없거나 error 가 있으면 nil.
    nonisolated static func socialAuthCode(from callback: URL) -> String? {
        guard let components = URLComponents(url: callback, resolvingAgainstBaseURL: false) else { return nil }
        var items = components.queryItems ?? []
        if let fragment = components.fragment {
            var probe = URLComponents()
            probe.query = fragment
            items += probe.queryItems ?? []
        }
        if items.contains(where: { $0.name == "error" }) { return nil }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return nil }
        return code
    }

    /// 소셜 로그인 뒤 — 별명을 아직 안 정한 계정이면(서버 임시 별명) 별명 정하기를 띄운다. 가입 쪽에서 체크한 두 칸은 이어 받는다.
    func checkProfileAfterSocialLogin(carryChecks: Bool) async {
        guard let session else { return }
        let generation = sessionGeneration
        guard let account = try? await service.fetchMyAccount(accessToken: session.accessToken) else { return }
        guard generation == sessionGeneration else { return }
        if account.displayNamePending == true || account.ageConfirmed == false {
            groupAccount.profileNeeded = true
            if account.displayNamePending != true, let name = account.displayName { groupAccount.profileName = name }
            if carryChecks {
                groupAccount.profileAge14 = groupAccount.signupAge14
                groupAccount.profileTermsAgreed = groupAccount.signupTermsAgreed
            }
        }
    }

    /// [시작하기] — 소셜 첫 로그인의 별명 · 만 14세 · 약관(`complete_profile`).
    @discardableResult
    func submitCompleteProfile() async -> Bool {
        guard let session, !groupAccount.profileInFlight else { return false }
        let name = groupAccount.profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            groupAccount.profileMessage = GroupAccountCopy.profileStatus(.invalid)
            return false
        }
        guard groupAccount.profileAge14, groupAccount.profileTermsAgreed else {
            groupAccount.profileMessage = GroupAccountCopy.needChecks
            return false
        }
        groupAccount.profileInFlight = true
        groupAccount.profileMessage = nil
        defer { groupAccount.profileInFlight = false }
        let generation = sessionGeneration
        do {
            let response = try await service.completeProfile(accessToken: session.accessToken, displayName: name, ageConfirmed: true,
                                                             termsVersion: currentTermsVersion)
            guard generation == sessionGeneration else { return false }
            guard let response else {
                // 함수가 없는 서버 — 소셜이 없는 서버라 올 일이 없다. 묻기를 접는다(별명은 설정에서 바꿀 수 있다).
                finishProfileQuestion(name: nil)
                return true
            }
            let status = response.status ?? .ok
            guard status == .ok else {
                groupAccount.profileMessage = GroupAccountCopy.profileStatus(status)
                return false
            }
            finishProfileQuestion(name: response.displayName ?? name)
            return true
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            groupAccount.profileMessage = authMessage(for: error, fallback: "잠시 후 다시 해 주세요")
            return false
        }
    }

    private func finishProfileQuestion(name: String?) {
        groupAccount.profileNeeded = false
        groupAccount.ageConfirmDone = true
        if var boot = appBootstrap, var me = boot.me {
            me.displayNamePending = false
            me.ageConfirmed = true
            me.termsVersion = currentTermsVersion
            boot.me = me
            appBootstrap = boot
        }
        if let name {
            displayName = name
            if let session { persistSession(session, displayName: name) }
        }
    }

    /// [확인했어요] — 기존 사용자 한 번 확인(`confirm_age(p_terms_version)`).
    @discardableResult
    func submitAgeConfirmation() async -> Bool {
        guard let session, !groupAccount.ageConfirmInFlight else { return false }
        guard groupAccount.ageConfirmChecked else {
            groupAccount.ageConfirmMessage = GroupAccountCopy.needChecks
            return false
        }
        groupAccount.ageConfirmInFlight = true
        groupAccount.ageConfirmMessage = nil
        defer { groupAccount.ageConfirmInFlight = false }
        let terms = appBootstrap?.release?.termsVersion
        let generation = sessionGeneration
        do {
            let response = try await service.confirmAge(accessToken: session.accessToken, termsVersion: terms)
            guard generation == sessionGeneration else { return false }
            if let response, let status = response.status, status != .ok {
                groupAccount.ageConfirmMessage = GroupAccountCopy.profileStatus(status)
                return false
            }
            // 함수가 없는 서버(nil)면 묻기를 접는다 — 확인 화면을 띄울 서버가 아니다.
            groupAccount.ageConfirmDone = true
            if var boot = appBootstrap, var me = boot.me {
                me.ageConfirmed = true
                if let terms { me.termsVersion = terms }
                boot.me = me
                appBootstrap = boot
            }
            return true
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            groupAccount.ageConfirmMessage = authMessage(for: error, fallback: "잠시 후 다시 해 주세요")
            return false
        }
    }

    /// AI 토큰 '모을까요' 답 · 설정 스위치(`set_token_collection(p_on)` — 끄면 서버가 올린 숫자를 지운다).
    /// 근무 쓰기 갈래(restructure/mac-work)의 `SupabaseWorkService.setTokenCollection` 과 같은 RPC 다 — 합칠 때 그 함수로 바꾼다.
    @discardableResult
    func setTokenCollection(_ on: Bool) async -> Bool {
        guard let session, !groupAccount.tokenConsentInFlight else { return false }
        groupAccount.tokenConsentInFlight = true
        groupAccount.tokenConsentMessage = nil
        defer { groupAccount.tokenConsentInFlight = false }
        let generation = sessionGeneration
        do {
            let response: RPCStatusResponse? = try await service.optionalRPC(
                "set_token_collection", body: TokenCollectionBody(pOn: on), accessToken: session.accessToken
            )
            guard generation == sessionGeneration else { return false }
            if let response, let status = response.status, status != .ok {
                groupAccount.tokenConsentMessage = "바꾸지 못했어요. 잠시 후 다시 해 주세요"
                return false
            }
            // 함수가 없는 서버(nil)면 지금처럼(서버 설정만) — 답은 이 실행 동안 기억해 다시 묻지 않는다.
            groupAccount.tokenConsentAnswer = on
            if tokenUsageCollect != on { tokenUsageCollect = on }
            if var boot = appBootstrap, var me = boot.me {
                me.tokenConsentNeeded = false
                boot.me = me
                appBootstrap = boot
            }
            return true
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            groupAccount.tokenConsentMessage = authMessage(for: error, fallback: "바꾸지 못했어요. 잠시 후 다시 해 주세요")
            return false
        }
    }
}

/// `set_token_collection(p_on)` 본문(인코더가 `p_on` 으로 낸다).
struct TokenCollectionBody: Encodable, Sendable {
    let pOn: Bool
}
