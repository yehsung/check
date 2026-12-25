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
//     · AI 토큰 '모을까요'(`me.token_consent_needed`) → `set_token_collection(p_on)`. **답하기 전엔 토큰 숫자를 올리지 않는다**
//       (group 모드에서는 서버도 버린다 — §1-8). 설정 '내 정보'에 끄기 스위치.
//     둘 다 그룹 화면 문(groups_ui)이 열렸을 때만 묻는다 — 켜는 날 전(legacy)엔 지금 화면 그대로다.
//  ⑤ 기존 사용자 나이 · 약관 한 번 확인(SF-09 · 명세 14-4 — 세 기기 같은 규칙, 판정 · 문구 정본은 CheckCore `GroupConsent`):
//     · **그룹 모드에서만**(부트 mode='group') · 나이 미확인 또는 약관 판이 바뀜(`release.terms_version ≠ me.terms_version`, §13-7).
//       legacy · 부트 없음 · 판 모름이면 띄우지 않는다(`GroupConsentRules.needsConfirm`).
//     · 팝오버 **전체를 덮는 닫을 수 없는 화면**(`CheckGroupConsentCover` — 막기 문지기 `UpdateGatedMenuContent` 가 세운다). 팀 카드
//       한 칸이 아니다 — 다른 화면으로 비켜 갈 길이 없어야 '다시 들어와도 막힘'이 지켜진다(대표 #d_OmMkwSxy2YaR).
//     · 대결 판이 흐르면(확성기 배너 미룸과 같은 신호) 판이 끝난 뒤에 선다. 한번 선 화면은 판이 시작돼도 내리지 않는다.
//     · [확인] = `confirm_age(p_terms_version)`. [만 14세가 안 됐어요] → '쓸 수 없어요' + [로그아웃] [계정 삭제] [돌아가기].
//       로그아웃하면 상태를 지운다 — 다시 로그인하면 부트가 또 확인을 요구해 또 덮인다.
//  ④ 별명 미리 확인(①의 그룹 이메일 가입 · ③의 별명 정하기 칸): 칸이 바뀌면 0.5초 쉬었다가 `check_display_name` 한 번 →
//     '쓸 수 있어요 / 이미 있는 별명이에요 / 쓸 수 없는 낱말이 들어 있어요' 한 줄. '이미 있음'만 단추를 잠근다. 함수가 없으면(옛 서버)
//     아무것도 안 보인다. legacy 가입 화면은 묻지 않는다(`appliesDisplayNameCheck`).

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
    /// 그 단계를 세운 까닭에 별명(서버 임시 별명)이 들었다 — 거짓이면 나이 · 약관만 모자랐던 것이라 확인 덮개가 받으면 접는다.
    var profileNamePending = false
    var profileName = ""
    var profileAge14 = false
    var profileTermsAgreed = false
    var profileMessage: String?
    var profileInFlight = false

    /// 기존 사용자 한 번 확인(덮개) — 체크 둘(아이폰과 같은 글 `GroupConsentText.ageCheck` · `termsCheck`).
    var ageConfirmAge14 = false
    var ageConfirmTerms = false
    var ageConfirmInFlight = false
    /// 이 실행에서 확인을 마쳤다(부트가 다시 와서 같은 값을 말해도 다시 묻지 않는다).
    var ageConfirmDone = false
    var ageConfirmMessage: String?
    /// 덮개 단계 — 체크(`.ask`) · '만 14세가 안 됐어요' 안내(`.under14`). 단계 낱말은 공용 `GroupConsentState.Stage`.
    var consentStage: GroupConsentState.Stage = .ask
    /// 덮개가 지금 팝오버에 서 있다(덮개 뷰의 onAppear/onDisappear). 서 있으면 대결 판이 시작돼도 내리지 않는다.
    var consentOnScreen = false

    /// AI 토큰 '모을까요' 답(nil = 아직). 답하면 부트가 다시 오기 전까지 이 값이 이긴다.
    var tokenConsentAnswer: Bool?
    var tokenConsentInFlight = false
    var tokenConsentMessage: String?

    /// 가입 전 별명 미리 확인(`check_display_name` — 계약 §3-1 · ◇31 허용 경로) 한 줄. 칸이 바뀌면 지우고, 쉬었다가 다시 채운다.
    var signupNameCheck: DisplayNameCheckLine?
    var profileNameCheck: DisplayNameCheckLine?
    /// 이 서버에 `check_display_name` 이 없다(옛 서버) — 더 묻지 않고 줄 자리도 접는다. 로그인 전 판 정보가 바뀌면 다시 물어 본다.
    var nameCheckUnavailable = false
    /// 입력이 멎고 이만큼 쉰 뒤에 묻는다(글자마다 묻지 않게 — 서버도 0.2초 쉰다). 시험이 줄인다.
    @ObservationIgnored var nameCheckDelay: Duration = .milliseconds(500)
    @ObservationIgnored var nameCheckTasks: [DisplayNameCheckSlot: Task<Void, Never>] = [:]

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
        profileNamePending = false
        profileName = ""
        profileAge14 = false
        profileTermsAgreed = false
        profileMessage = nil
        profileInFlight = false
        ageConfirmAge14 = false
        ageConfirmTerms = false
        ageConfirmInFlight = false
        ageConfirmDone = false
        ageConfirmMessage = nil
        consentStage = .ask
        consentOnScreen = false
        tokenConsentAnswer = nil
        tokenConsentInFlight = false
        tokenConsentMessage = nil
        for task in nameCheckTasks.values { task.cancel() }
        nameCheckTasks = [:]
        signupNameCheck = nil
        profileNameCheck = nil
    }

    func nameCheckLine(_ slot: DisplayNameCheckSlot) -> DisplayNameCheckLine? {
        switch slot {
        case .signUp: return signupNameCheck
        case .profile: return profileNameCheck
        }
    }

    func setNameCheckLine(_ line: DisplayNameCheckLine?, _ slot: DisplayNameCheckSlot) {
        switch slot {
        case .signUp: if signupNameCheck != line { signupNameCheck = line }
        case .profile: if profileNameCheck != line { profileNameCheck = line }
        }
    }
}

// MARK: - 별명 미리 확인

/// 별명 칸 둘 — 그룹 모드 이메일 가입(`store.displayName`) · 소셜 첫 로그인 별명 정하기(`groupAccount.profileName`).
enum DisplayNameCheckSlot: Hashable, Sendable {
    case signUp
    case profile
}

/// 별명 칸 아래 한 줄(`check_display_name` 결과).
struct DisplayNameCheckLine: Equatable, Sendable {
    enum Tone: Equatable, Sendable {
        case available
        case problem
    }

    let text: String
    let tone: Tone
    /// 가입 단추를 잠그는가 — **이미 있는 별명만**. 다른 이유(금칙어 · 사칭 · 길이)는 알려만 주고, 가입 때 서버가 다시 본다.
    let blocksSubmit: Bool
}

// MARK: - 브라우저 로그인 창

/// 브라우저 로그인 한 번 — 주소를 열고 콜백 주소를 돌려준다(취소면 `CancellationError`). 맥은 ASWebAuthenticationSession.
/// `ephemeral` = 저장된 로그인(쿠키)을 쓰지 않는 창 — **계정 삭제 다시 확인만** true(대표 #d_HTFKRoLs8AMI, `AccountDeletionReauth`).
/// `cancel()` = 떠 있는 창을 닫고 기다리던 `authenticate` 를 `CancellationError` 로 끝낸다(창이 없으면 아무것도 안 한다) — 삭제 화면
/// [뒤로] · 덮개 [로그아웃] · 시간 제한이 부른다(권고 ③).
@MainActor
protocol SocialAuthPresenting: AnyObject {
    func authenticate(url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL
    func cancel()
}

/// 시스템 로그인 시트(사용자가 단추를 누른 순간에만 만든다). 시트는 앱 창 밖의 시스템 화면이다.
/// 기다림은 **한 번만** 끝난다(`finish`) — 시스템 완료 처리기 · `cancel()` · 시작 실패 가운데 먼저 온 것. `cancel()` 을 누른 뒤 시스템이
/// 늦게 부르는 완료 처리기(또는 끝내 부르지 않는 경우)가 다음 로그인의 기다림을 건드리지 않게 회차(`attempt`)로 가린다.
@MainActor
final class WebAuthSessionPresenter: NSObject, SocialAuthPresenting, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private var pending: CheckedContinuation<URL, Error>?
    private var attempt = 0

    func authenticate(url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL {
        // 앞선 창이 아직 떠 있으면 닫는다(두 기다림이 한 창을 붙잡지 않게).
        cancel()
        attempt += 1
        let mine = attempt
        return try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            // ★ 완료 처리기는 `@Sendable` — 이 클래스가 @MainActor 라 그냥 두면 처리기가 메인 격리로 추론되고, 맥 시스템이 메인 밖에서
            //   부르는 순간(마침 · 창 닫기 · 오류) 실행 자리 검사에 걸려 앱이 꺼진다(아이폰 6eb522e75 와 같은 덫). 결과만 들고 메인으로 넘어간다.
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { @Sendable [weak self] callback, error in
                let result: Result<URL, Error>
                if let callback {
                    result = .success(callback)
                } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                    result = .failure(CancellationError())
                } else {
                    result = .failure(error ?? URLError(.cancelled))
                }
                Task { @MainActor in self?.finish(mine, result) }
            }
            session.presentationContextProvider = self
            // 평소 로그인: 브라우저에 이미 로그인한 구글 · 애플 계정을 쓰게 한다(매번 비밀번호를 다시 치지 않게).
            // 계정 삭제 다시 확인: 저장된 로그인을 쓰지 않는다 — 잠금 풀린 맥을 집은 사람이 비밀번호 없이 지우지 못하게.
            session.prefersEphemeralWebBrowserSession = ephemeral
            self.session = session
            if !session.start() {
                finish(mine, .failure(URLError(.cannotOpenFile)))
            }
        }
    }

    func cancel() {
        guard pending != nil || session != nil else { return }
        let open = session
        finish(attempt, .failure(CancellationError()))
        open?.cancel()
    }

    private func finish(_ id: Int, _ result: Result<URL, Error>) {
        guard id == attempt else { return }
        session = nil
        guard let continuation = pending else { return }
        pending = nil
        continuation.resume(with: result)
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

    // 나이 · 약관 확인 덮개의 글은 세 기기 공용 `GroupConsentText`(CheckCore)다 — 여기 따로 두지 않는다.

    static let consentTitle = "AI 토큰 숫자를 모을까요?"
    static let consentLead = "이 맥의 AI 도구가 쓴 토큰 숫자만 모아 순위와 기록에 써요. 대화 내용은 읽지도 올리지도 않아요"
    static let consentYes = "모을게요"
    static let consentNo = "안 모을래요"
    static let consentSettingsTitle = "AI 토큰 숫자 모으기"
    static let consentSettingsDetail = "끄면 토큰 숫자를 올리지 않고, 이미 올린 숫자도 지워요."

    static let nameAvailable = "쓸 수 있어요"
    static let nameTaken = "이미 있는 별명이에요"
    static let nameForbiddenWord = "쓸 수 없는 낱말이 들어 있어요"
    static let nameImpersonation = "운영자로 보일 수 있는 별명은 쓸 수 없어요"
    static let nameInvalid = "별명을 확인해 주세요"
    static func nameTooLong(_ max: Int?) -> String {
        guard let max, max > 0 else { return "별명이 너무 길어요" }
        return "별명은 \(max)자까지 쓸 수 있어요"
    }

    /// `check_display_name` 결과 → 별명 칸 아래 한 줄. nil = 아무것도 안 그린다(빈 칸 · 모르는 상태값).
    static func nameCheckLine(_ response: DisplayNameCheckResponse) -> DisplayNameCheckLine? {
        guard let status = response.status else { return nil }
        switch status {
        case .ok: return DisplayNameCheckLine(text: nameAvailable, tone: .available, blocksSubmit: false)
        case .taken: return DisplayNameCheckLine(text: nameTaken, tone: .problem, blocksSubmit: true)
        case .forbiddenWord: return DisplayNameCheckLine(text: nameForbiddenWord, tone: .problem, blocksSubmit: false)
        case .impersonation: return DisplayNameCheckLine(text: nameImpersonation, tone: .problem, blocksSubmit: false)
        case .invalid:
            switch response.reason {
            case "empty": return nil
            case "too_long": return DisplayNameCheckLine(text: nameTooLong(response.maxLength), tone: .problem, blocksSubmit: false)
            default: return DisplayNameCheckLine(text: nameInvalid, tone: .problem, blocksSubmit: false)
            }
        default: return nil
        }
    }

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
        canSync && groupAccount.signupAge14 && groupAccount.signupTermsAgreed && groupAccount.signupNameCheck?.blocksSubmit != true
    }

    /// 소셜 첫 로그인 별명 정하기의 [시작하기]를 켤 수 있는가(이미 있는 별명이면 잠금).
    var canSubmitCompleteProfile: Bool {
        let state = groupAccount
        return !state.profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!completeProfileAsksChecks || (state.profileAge14 && state.profileTermsAgreed)) && !state.profileInFlight
            && state.profileNameCheck?.blocksSubmit != true
    }

    /// 별명 정하기가 만 14세 · 약관 체크 둘까지 받는가. 확인 덮개가 이 실행에서 이미 받았거나(`ageConfirmDone`) 서버가 지금 판으로
    /// 받아 둔 계정이면(나이 확인 · 동의 판 == 지금 판) **별명만** 묻는다 — 덮개 다음에 같은 체크를 또 묻지 않게(검토 consent#1).
    /// 지금 판을 모르면 묻는다(체크 없이 `p_age_confirmed: true` 를 싣지 않는다).
    var completeProfileAsksChecks: Bool {
        if groupAccount.ageConfirmDone { return false }
        guard let me = appBootstrap?.me, me.ageConfirmed == true,
              let current = appBootstrap?.release?.termsVersion, !current.isEmpty, me.termsVersion == current else { return true }
        return false
    }

    /// 이 칸에서 별명을 미리 확인하는가 — 그룹 모드 이메일 가입 화면 · 소셜 첫 로그인 별명 묻기일 때만.
    /// **legacy 가입 화면(지금 화면)은 묻지 않는다**(요청 바이트 그대로 — LegacyBaselineTests).
    func appliesDisplayNameCheck(_ slot: DisplayNameCheckSlot) -> Bool {
        switch slot {
        case .signUp: return loginUsesGroupSignup
        case .profile: return pendingAccountQuestion == .completeProfile
        }
    }

    /// 별명 칸 아래 한 줄 자리를 세우는가 — 문이 열렸고 이 서버에 함수가 있을(또는 아직 모를) 때. 함수가 없으면 자리도 없다.
    func showsDisplayNameCheckSlot(_ slot: DisplayNameCheckSlot) -> Bool {
        appliesDisplayNameCheck(slot) && !groupAccount.nameCheckUnavailable
    }

    func displayNameCheckFieldValue(_ slot: DisplayNameCheckSlot) -> String {
        let raw = slot == .signUp ? displayName : groupAccount.profileName
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 소셜 가입 단추를 켤 수 있는가(가입 쪽만 두 칸을 본다 — 로그인 쪽은 늘 켜짐).
    func canStartSocial(signUp: Bool) -> Bool {
        guard groupAccount.socialInFlight == nil else { return false }
        return !signUp || (groupAccount.signupAge14 && groupAccount.signupTermsAgreed)
    }

    /// 팀 카드 자리에 띄울 한 번 묻기(우선순위: 별명 → 토큰). nil = 없음. 나이 · 약관 확인은 이 칸이 아니라 팝오버 전체 덮개다
    /// (`showsGroupConsentCover`) — 덮개가 서 있는 동안 별명 · 토큰 물음은 그 뒤에 기다린다.
    var pendingAccountQuestion: AccountQuestion? {
        guard asksAccountQuestions else { return nil }
        if completeProfilePending { return .completeProfile }
        if tokenConsentPending { return .tokenConsent }
        return nil
    }

    /// 소셜 첫 로그인 별명 정하기를 물을 차례인가. 나이 · 약관 확인이 필요한 계정이면 **확인 덮개가 먼저 선다**(덮개가 팝오버를 가려
    /// 이 카드는 그 뒤에 기다린다 — 별명이 남았다고 막기를 건너뛰지 않는다, 검토 consent#1). 덮개가 받은 뒤엔 별명만 묻는다.
    private var completeProfilePending: Bool {
        asksAccountQuestions && (groupAccount.profileNeeded || appBootstrap?.me?.displayNamePending == true)
    }

    /// 기존 사용자 한 번 확인이 필요한가 — 판정은 세 기기 공용 `GroupConsentRules.needsConfirm`(그룹 모드에서만 · 나이 미확인이거나
    /// 동의한 약관 판이 지금 판과 다름). legacy · 부트 없음 · 지금 판을 모름이면 거짓. 이 실행에서 이미 확인했으면 거짓.
    var needsAgeConfirmation: Bool {
        guard isSignedIn, !groupAccount.ageConfirmDone, let boot = appBootstrap, let me = boot.me else { return false }
        return GroupConsentRules.needsConfirm(mode: boot.mode, ageConfirmed: me.ageConfirmed, myTerms: me.termsVersion,
                                              currentTerms: boot.release?.termsVersion)
    }

    /// 확인 덮개가 기다리는가 — 별명 정하기가 남아도 예외 없이(아이폰 `applyConsent` 와 같다 · 브리프 #2 식 그대로).
    /// 예외를 두면 서버 임시 별명인 새 소셜 계정이 막지 않는 팀 카드만 받고 앱을 계속 쓴다(만 14세 미만도 — 검토 consent#1).
    var groupConsentPending: Bool { needsAgeConfirmation }

    /// 팝오버 전체를 확인 덮개로 덮는가(`UpdateGatedMenuContent`) — 공용 `GroupConsentRules.shouldPresent`.
    ///  · 대결 판이 흐르는 신호 = 확성기 배너 미룸(`isMegaphoneBannerDeferred` — 1:1 대결 진행 단계 · 미니게임 판). 판이 끝나면 선다.
    ///  · `matchScreenVisible` 은 거짓 — 맥의 대결 화면은 팝오버 밖 제 창이라 이 덮개가 가리지 않는다(판 신호만 본다).
    ///  · 이미 서 있으면(`consentOnScreen`) 판이 시작돼도 내리지 않는다.
    var showsGroupConsentCover: Bool {
        GroupConsentRules.shouldPresent(pending: groupConsentPending, onScreen: groupAccount.consentOnScreen,
                                        matchScreenVisible: false, liveMatch: isMegaphoneBannerDeferred)
    }

    /// [확인]을 누를 수 있나(체크 둘 · 보내는 중 아님 — 공용 규칙).
    var canSubmitAgeConfirmation: Bool {
        GroupConsentRules.canConfirm(age: groupAccount.ageConfirmAge14, terms: groupAccount.ageConfirmTerms,
                                     isSubmitting: groupAccount.ageConfirmInFlight)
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

/// 팀 카드 자리의 한 번 묻기 종류(나이 · 약관 확인은 팝오버 전체 덮개 — `showsGroupConsentCover`).
enum AccountQuestion: Equatable {
    case completeProfile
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
        guard groupAccount.preLoginRelease != release else { return }
        groupAccount.preLoginRelease = release
        // 서버 판이 바뀌었다 — '별명 확인 함수 없음'은 그 판의 사실이었으니 다음 입력 때 다시 물어 본다.
        groupAccount.nameCheckUnavailable = false
    }

    /// 별명 칸이 바뀌었다(`.onChange`) — 지난 줄을 지우고, 입력이 멎으면(0.5초) `check_display_name` 을 **한 번** 묻는다. 마지막 입력만 반영한다.
    ///
    ///  · 문(`appliesDisplayNameCheck`)이 닫혀 있으면 아무것도 안 낸다 — legacy 가입 화면은 지금 그대로.
    ///  · 함수가 없으면(옛 서버, nil) 줄도 자리도 접고 다시 묻지 않는다. 연결 실패 · 서버 오류도 아무것도 안 그린다(가입 결과가 말한다).
    ///  · 소셜 첫 로그인 칸은 로그인한 사람으로 묻는다 — 서버가 내 지금 별명을 '이미 있음'으로 치지 않게(가입 칸은 anon).
    /// 반환 Task 는 시험이 끝을 기다리는 용도다.
    @discardableResult
    func displayNameFieldDidChange(_ slot: DisplayNameCheckSlot) -> Task<Void, Never>? {
        let state = groupAccount
        state.nameCheckTasks[slot]?.cancel()
        state.nameCheckTasks[slot] = nil
        state.setNameCheckLine(nil, slot)
        guard appliesDisplayNameCheck(slot), !state.nameCheckUnavailable else { return nil }
        let name = displayNameCheckFieldValue(slot)
        guard !name.isEmpty else { return nil }
        let token = slot == .profile ? session?.accessToken : nil
        if slot == .profile, token == nil { return nil }
        let delay = state.nameCheckDelay
        let generation = sessionGeneration
        let task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            let response: DisplayNameCheckResponse?
            do {
                response = try await self.service.checkDisplayName(name, accessToken: token)
            } catch {
                return
            }
            guard !Task.isCancelled, generation == self.sessionGeneration, self.appliesDisplayNameCheck(slot),
                  self.displayNameCheckFieldValue(slot) == name else { return }
            guard let response else {
                self.groupAccount.nameCheckUnavailable = true
                return
            }
            self.groupAccount.setNameCheckLine(GroupAccountCopy.nameCheckLine(response), slot)
        }
        state.nameCheckTasks[slot] = task
        return task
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
        // 미리 확인에서 이미 있는 별명이었다(줄은 칸이 바뀌면 지워지므로 지금 칸의 결과다) — 단추가 잠긴 것과 같은 판정(Enter 길도 이 문).
        guard groupAccount.signupNameCheck?.blocksSubmit != true else {
            syncMessage = GroupAccountCopy.nameTaken
            return nil
        }
        let code = groupAccount.signupInviteCode
        let terms = currentTermsVersion
        let password = password
        guard beginAuthRequest() else { return nil }
        return Task { @MainActor in
            syncMessage = "계정 생성 중"
            let generation = sessionGeneration
            let ticket = authRequest
            do {
                let answer = try await service.signUp(email: trimmedEmail, password: password, displayName: trimmedName,
                                                      termsVersion: terms)
                endAuthRequest(ticket)
                guard let created = answer else {
                    guard generation == sessionGeneration else { return }
                    self.password = ""
                    syncMessage = "확인 메일 필요"
                    enterSignUpConfirmation(email: trimmedEmail, displayName: trimmedName, center: nil)
                    return
                }
                guard generation == sessionGeneration else { return }
                session = created
                self.password = ""   // 이어지는 준비를 기다리는 동안 같은 가입이 다시 나갈 틈을 없앤다
                await ensureBootstrapForFreshSession()
                guard generation == sessionGeneration else { return }
                // 초대 코드는 선택 — 가입 마무리의 '코드로 들어가기' 갈래가 group 길로 처리한다(없으면 개인).
                isCreateTeamMode = false
                signupTeamCode = GroupInviteInput.code(from: code)
                await completeSignUp(created, email: trimmedEmail, displayName: trimmedName, center: nil)
            } catch {
                endAuthRequest(ticket)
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
            let callback = try await presenter.authenticate(url: url, callbackScheme: SocialLoginConfig.callbackScheme,
                                                            ephemeral: false)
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
            groupAccount.profileNamePending = account.displayNamePending == true
            welcomeRubyPendingProfile = account.displayNamePending == true
            if account.displayNamePending != true, let name = account.displayName { groupAccount.profileName = name }
            if carryChecks {
                groupAccount.profileAge14 = groupAccount.signupAge14
                groupAccount.profileTermsAgreed = groupAccount.signupTermsAgreed
                // 그룹 모드면 확인 덮개가 먼저 선다 — 가입 쪽에서 방금 체크한 두 칸을 덮개에도 이어 준다(별명 칸과 같은 대접).
                groupAccount.ageConfirmAge14 = groupAccount.signupAge14
                groupAccount.ageConfirmTerms = groupAccount.signupTermsAgreed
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
        guard !completeProfileAsksChecks || (groupAccount.profileAge14 && groupAccount.profileTermsAgreed) else {
            groupAccount.profileMessage = GroupAccountCopy.needChecks
            return false
        }
        guard groupAccount.profileNameCheck?.blocksSubmit != true else {
            groupAccount.profileMessage = GroupAccountCopy.nameTaken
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
            // 소셜로 새로 만든 계정이 별명까지 정했다 — 개인 홈에 가입 보상 한 줄(셋째 판 4-4-4 4번).
            if welcomeRubyPendingProfile { showsWelcomeRuby = true; welcomeRubyPendingProfile = false }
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
        groupAccount.profileNamePending = false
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

    /// 덮개의 [확인] — 기존 사용자 한 번 확인(`confirm_age(p_terms_version)`).
    @discardableResult
    func submitAgeConfirmation() async -> Bool {
        guard let session, !groupAccount.ageConfirmInFlight else { return false }
        guard groupAccount.ageConfirmAge14, groupAccount.ageConfirmTerms else {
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
            groupAccount.consentStage = .ask
            if var boot = appBootstrap, var me = boot.me {
                me.ageConfirmed = true
                if let terms { me.termsVersion = terms }
                boot.me = me
                appBootstrap = boot
            }
            // 별명 정하기가 나이 · 약관 때문에만 서 있었다면 이제 물을 것이 없다(별명이 남았으면 별명만 묻는다 — completeProfileAsksChecks).
            if groupAccount.profileNeeded, !groupAccount.profileNamePending, appBootstrap?.me?.displayNamePending != true {
                groupAccount.profileNeeded = false
            }
            return true
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            groupAccount.ageConfirmMessage = authMessage(for: error, fallback: GroupConsentText.failed)
            return false
        }
    }

    /// [만 14세가 안 됐어요] — 쓸 수 없다는 안내 단계로(대표 #d_OmMkwSxy2YaR). 보내는 중이면 무시한다.
    func chooseConsentUnder14() {
        guard !groupAccount.ageConfirmInFlight else { return }
        groupAccount.ageConfirmMessage = nil
        groupAccount.consentStage = .under14
    }

    /// [돌아가기] — 체크 단계로. 열어 둔 계정 삭제 화면이 있으면 닫는다(삭제 왕복 중이면 그대로 — `closeAccountDeletionSettings`).
    func backFromConsentUnder14() {
        if showsAccountDeletionInSettings {
            closeAccountDeletionSettings()
            if showsAccountDeletionInSettings { return }
        }
        groupAccount.consentStage = .ask
    }

    /// [계정 삭제] — 맥에 이미 있는 계정 삭제 화면(v0.3.51 `CheckAccountDeletionSettingsPage`)을 덮개 안에 그대로 세운다.
    /// 지우면 그 흐름이 로그아웃까지 하고(덮개도 내려간다), [뒤로]면 안내 단계로 돌아온다.
    func openConsentAccountDeletion() {
        guard groupAccount.consentStage == .under14 else { return }
        openAccountDeletionSettings()
    }

    /// [로그아웃] — 평소 로그아웃 그대로(계정은 남는다). 확인 상태는 로그아웃 정리(`resetForSignOut`)가 지운다 —
    /// 다시 로그인하면 부트가 또 확인을 요구해 덮개가 다시 선다.
    /// 〔권고 ③〕 계정 삭제 다시 확인 창이 떠 있어도 늘 된다 — 그 창을 먼저 닫고(그만둠 = 지우지 않음) 로그아웃. 창이 닫힌 뒤
    /// 사진 · RPC 가 도는 짧은 동안만 지금처럼 기다린다(지운 뒤엔 그 흐름이 로그아웃까지 한다).
    func signOutFromConsent() {
        let cancelledReauth = cancelAccountDeletionReauth()
        guard !AccountDeletionReauth.closeLocked(isDeleting: isDeletingAccount, reauthenticating: cancelledReauth) else { return }
        if showsAccountDeletionInSettings { dismissAccountDeletionPage() }
        signOut()
    }

    /// AI 토큰 '모을까요' 답 · 설정 스위치(`set_token_collection(p_on)` — 끄면 서버가 올린 숫자를 지운다).
    @discardableResult
    func setTokenCollection(_ on: Bool) async -> Bool {
        guard let session, !groupAccount.tokenConsentInFlight else { return false }
        groupAccount.tokenConsentInFlight = true
        groupAccount.tokenConsentMessage = nil
        defer { groupAccount.tokenConsentInFlight = false }
        let generation = sessionGeneration
        do {
            let response = try await service.setTokenCollection(accessToken: session.accessToken, on: on)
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

