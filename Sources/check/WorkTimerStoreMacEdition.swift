import CheckCore
import Foundation

// MARK: - 맥 앱스토어 판의 동의 · 계정 삭제 (v0.3.51)
//
// 두 덩어리다.
//  ① **AI 도구 기록 읽기 동의**(앱스토어 판만). 판정은 `aiToolDataAllowed` 하나이고, 토큰 업로드·일별 업로드·스캔 하트비트·
//     배경 스캔·Codex 계정 프로브·리밋 읽기·리밋 값 업로드가 전부 이 값을 본다(스캔 자체의 입구는 `TokenUsageStore.startScan` 이
//     같은 키를 따로 본다 — 두 자리가 같은 키 `AIToolDataConsent.key` 를 읽는다). Developer ID 판은 언제나 참이다.
//  ② **계정 삭제**(두 판 모두 — 심사 지침 5.1.1(v): 앱에서 가입할 수 있으면 앱에서 지울 수도 있어야 한다).
//     폰(`MobileSessionStore.deleteAccount`)과 같은 순서·같은 서버 함수다: 비밀번호로 재로그인 → 사진 → `delete_my_account` →
//     로컬 정리. 재로그인이 실패하면 RPC 를 부르지 않는다(잠금 풀린 맥을 집은 사람이 로그인 상태만으로 계정을 못 지운다).
//     〔그룹 개편 · 12-01〕 구글 · 애플로만 든 계정(비밀번호 없음)은 비밀번호 대신 **그 공급자로 다시 로그인**한다(아이폰 1.0.20
//     095904ec 와 같은 규칙 — 판정은 CheckCore `AccountProviders`). 다시 확인 = 로그인과 같은 브라우저 PKCE 길, 뒤는 비밀번호 길과 한 벌.

/// 계정 삭제 화면의 문구 한 벌. **순수 값이라 테스트가 글자 그대로 되묻는다** — 폰의 문장(`MeText`)과 같은 결이고,
/// 다른 것은 "아이폰 앱도 같이 로그아웃돼요"(폰은 "맥 앱도") 한 줄뿐이다.
enum AccountDeletionText {
    /// 설정 '내 정보' 머리 줄의 링크 · 이 화면의 제목.
    static let entry = "계정 삭제"
    static let title = "계정 삭제"
    static let lede = "이 계정의 모든 것이 서버에서 지워져요."
    /// 지워지는 것(서버 계약 — FK cascade). 순서는 사용자가 아까워할 것부터(폰과 같다).
    static let items = ["근무 기록", "메시지", "할 일", "캐릭터와 루비", "순위 기록"]
    static let irreversible = "되돌릴 수 없어요. 아이폰 앱도 같이 로그아웃돼요."
    /// 제보는 `feedback_reports.user_id` 가 set null 이라 내용만 익명으로 남는다(서버 계약). 숨기지 않고 밝힌다.
    static let feedbackNote = "보낸 제보는 작성자 없이 내용만 남아요."
    static let passwordPrompt = "비밀번호 확인"
    static let passwordHelp = "본인 확인을 위해 비밀번호를 다시 입력해 주세요."
    /// 1단계 버튼. 누르면 같은 자리가 [취소]+[영구 삭제]로 바뀐다(설정 창의 2단 확인 관례 — 사진 되돌리기·차단 해제).
    static let action = "계정 삭제"
    static let confirmQuestion = "정말 지울까요? 누르면 바로 지워지고 되돌릴 수 없어요."
    /// 구글 · 애플로만 든 계정 — [영구 삭제]가 곧바로 지우지 않고 그 공급자 로그인 창을 연다(바로 위 본인 확인 줄과 어긋나지 않게).
    static func confirmQuestion(social provider: SocialProvider?) -> String {
        guard let provider else { return confirmQuestion }
        return "정말 지울까요? \(AccountDeletionSocialText.providerName(provider))로 다시 로그인하면 바로 지워지고 되돌릴 수 없어요."
    }
    static let confirm = "영구 삭제"
    static let cancel = "취소"
    static let inFlight = "지우는 중…"
    static let back = "설정으로"

    static let signedOut = "로그인하면 계정을 지울 수 있어요"
    static let passwordRequired = "비밀번호를 입력해 주세요"
    static let emailUnknown = "로그인 이메일을 알 수 없어요 — 로그아웃한 뒤 다시 로그인해서 시도해 주세요"
    static let wrongPassword = "비밀번호가 맞지 않아요"
    /// 세 기기 같은 글자(공용 `AccountDeletionCommonText`).
    static let accountMismatch = AccountDeletionCommonText.accountMismatch
    static let network = "연결을 확인한 뒤 다시 시도해 주세요"
    /// 앱이 서버 배포보다 먼저 나간 창 — "고장"이 아니라 "아직"이라고 말한다(폰과 같은 문장).
    static let serverNotReady = "계정 삭제가 아직 서버에 준비되지 않았어요 — 잠시 뒤 다시 시도하거나 제보로 알려 주세요"
    static let rejected = "계정을 지우지 못했어요 — 잠시 뒤 다시 시도해 주세요"
}

extension WorkTimerStore {
    /// 로그인 화면 상태줄에 남기는 결과 한 줄(삭제가 끝나면 설정 화면이 사라지고 로그인 화면이 선다).
    /// `AuthMessageKind` 가 이 상수를 **성공**으로 분류한다 — 없으면 기본값(빨간 경고)으로 그려진다.
    static let accountDeletedMessage = "계정을 지웠어요"

    // MARK: AI 도구 기록 읽기 동의

    /// 지금 AI 도구 기록을 읽고 그 숫자를 올려도 되는가. **Developer ID 판은 언제나 참**(지금 동작 그대로)이고,
    /// 앱스토어 판은 사용자가 첫 실행 안내나 설정에서 켰을 때만 참이다.
    ///
    /// 물러난 실행(v0.3.53 — 같은 맥에 설치된 앱스토어 판이 있다)은 판과 무관하게 **거짓**이다. 이 값 하나가 토큰 스캔·업로드·
    /// 일별 업로드·스캔 하트비트·Codex 계정 프로브·리밋 읽기를 함께 막는다(그 판에는 이 갈래가 없다).
    var aiToolDataAllowed: Bool {
        #if !CHECK_MAS
        if retiredForAppStoreEdition { return false }
        #endif
        return !macEdition.asksBeforeReadingAITools || aiToolDataConsent
    }

    /// 앱스토어 판의 동의 스위치. 첫 실행 안내의 [허용]/[나중에]와 설정 스위치가 **이 함수만** 부른다.
    ///
    /// 끄면: 키를 내리고(토큰 스캐너가 같은 키를 본다), 리밋 축을 **마스터 끄기**로 잠재운다 — 끄기는 그 순간 올라가 있던 리밋 행을
    /// 비우는 행으로 덮으므로(`setAILimitsVisible`) 폰·위젯에서도 사라진다. 그때 마스터가 켜져 있었다는 사실을 따로 적어 둔다.
    /// 켜면: 동의 때문에 꺼 둔 마스터만 되살린다(사용자가 원래 꺼 둔 마스터는 건드리지 않는다). 그 사이 사용자가 설정에서 마스터를
    /// 직접 만졌으면 표식이 지워져 있어(`setAILimitsVisible` 가 지운다) 그 선택을 덮지 않는다.
    /// Developer ID 판에서는 아무 일도 하지 않는다(그 판에는 이 스위치가 없다).
    ///
    /// ★ 마스터를 바꾸는 길은 설정 스위치와 **같은 문**(`setAILimitsVisible`) 하나다 — 따로 `aiLimits` 를 만지면 "끈 순간 서버 행을
    ///   비운다"가 빠진다(V0347 의 호출 지점 계약이 이 파일의 한 자리를 함께 센다).
    func setAIToolDataConsent(_ granted: Bool) {
        guard macEdition.asksBeforeReadingAITools else { return }
        defaults.set(granted, forKey: AIToolDataConsent.key)
        guard aiToolDataConsent != granted else { return }
        aiToolDataConsent = granted
        let pausedByConsent = defaults.bool(forKey: Self.aiLimitsPausedByConsentKey)
        let master: Bool?
        if granted {
            master = pausedByConsent ? true : nil
        } else {
            master = aiLimits.visibility.masterEnabled ? false : nil
        }
        guard let master else { return }
        setAILimitsVisible(master)
        if !master { defaults.set(true, forKey: Self.aiLimitsPausedByConsentKey) }
    }

    /// 동의를 거두면서 리밋 마스터를 **우리가** 껐다는 표식(켜면 그것만 되살린다).
    static let aiLimitsPausedByConsentKey = "check.mas.aiLimitsPausedByConsent"

    // MARK: 계정 삭제

    /// 설정 → [계정 삭제]를 연다(본문 자리 바꿈). 로그인 전이면 열지 않는다(지울 계정이 없다).
    func openAccountDeletionSettings() {
        guard session != nil else { return }
        resetAccountDeletionState()
        if settingsPane != .account { settingsPane = .account }
        showsAccountDeletionInSettings = true
    }

    /// 설정 본문으로 돌아간다(설정 창이 열릴 때·닫힐 때도 부른다 — 다시 열면 본문부터, 비밀번호 칸은 비어 있다).
    /// 삭제 왕복이 도는 동안에는 닫지 않는다(닫힌 뒤 성공하면 사용자가 왜 로그인 화면인지 모른다).
    /// 〔그룹 개편 · 권고 ③〕 단, 다시 확인 로그인 창이 떠 있는 동안이면 그 창을 닫고(그만둠 = 지우지 않음) 돌아간다.
    func closeAccountDeletionSettings() {
        let cancelledReauth = cancelAccountDeletionReauth()
        guard !AccountDeletionReauth.closeLocked(isDeleting: isDeletingAccount, reauthenticating: cancelledReauth) else { return }
        dismissAccountDeletionPage()
    }

    /// 화면만 내린다(잠금 판단은 부르는 쪽 — `closeAccountDeletionSettings` · `signOutFromConsent`).
    func dismissAccountDeletionPage() {
        if showsAccountDeletionInSettings { showsAccountDeletionInSettings = false }
        resetAccountDeletionState()
    }

    /// 〔그룹 개편 · 12-01 · 권고 ③〕 다시 확인을 그만둔다 — 기다리던 삭제 흐름은 '취소'로 끝나 아무것도 지우지 않는다.
    /// 로그인 창이 떠 있으면 닫고, 창이 닫힌 뒤 코드를 바꾸는 중이면 '그만둠'만 적는다(늦게 온 세션은 흐름이 `closeDeletionReauth` 로 닫는다 —
    /// 11-27 아이폰 514b5fc2 · 안드로이드 70801eef 와 같게). 다시 확인 중이 아니면(전 · 이미 사진 · RPC 단계) 아무것도 안 하고 false.
    /// [뒤로] · 덮개 [로그아웃] · [취소] · 로그아웃 · 시간 제한이 부른다.
    @discardableResult
    func cancelAccountDeletionReauth() -> Bool {
        guard accountDeletionReauthInFlight else { return false }
        accountDeletionReauthInFlight = false
        accountDeletionReauthCancelled = true
        groupAccount.presenter?.cancel()
        return true
    }

    private func resetAccountDeletionState() {
        if !accountDeletionPassword.isEmpty { accountDeletionPassword = "" }
        if isConfirmingAccountDeletion { isConfirmingAccountDeletion = false }
        if accountDeletionNotice != nil { accountDeletionNotice = nil }
        if accountDeletionProviders != nil { accountDeletionProviders = nil }
    }

    /// [영구 삭제]를 누를 수 있는가(버튼 활성 전용 — 막는 일은 `deleteMyAccount` 가 한 번 더 한다).
    /// 구글 · 애플로만 든 계정은 비밀번호가 없어 칸이 비어도 켜진다(누르면 그 공급자 로그인 창이 열린다).
    var canDeleteAccount: Bool {
        guard session != nil, !isDeletingAccount else { return false }
        return !accountDeletionPassword.isEmpty || accountDeletionSocialProvider != nil
    }

    /// 〔그룹 개편 · 12-01 · 계약 §3-1〕 비밀번호 대신 다시 로그인할 공급자. nil 이면 지금처럼 비밀번호 길(이메일 계정 · 모름).
    /// 판정은 CheckCore `AccountProviders` 한 곳(아이폰 · 안드로이드 판 10 과 같은 규칙): 삭제 화면이 열릴 때 읽은 `my_account.providers`
    /// (같은 계정일 때만) → 없으면 지금 토큰(JWT)의 `app_metadata.providers` → 그것도 모르면 nil.
    var accountDeletionSocialProvider: SocialProvider? {
        guard let session else { return nil }
        let known = accountDeletionProviders.flatMap { $0.userID == session.userID ? $0.providers : nil }
        return AccountProviders.socialReauthProvider(accountProviders: known, accessToken: session.accessToken)
    }

    /// 삭제 화면이 열릴 때 로그인 수단을 서버에서 읽는다(`my_account` — 화면의 `.task`). 함수가 없거나 실패하면 토큰 값 그대로다.
    /// **토큰이 이미 'email' 을 말하면 묻지 않는다** — 이메일 계정은 비밀번호 길이 그대로라(맥은 이메일 신원을 떼는 길이 없다) 지금 사용자
    /// 전부의 요청이 한 글자도 안 바뀐다. 늦은 답(로그아웃 · 계정 바뀜 · 화면 닫힘)은 버린다.
    func loadAccountDeletionProviders() async {
        guard let current = session, showsAccountDeletionInSettings else { return }
        if AccountProviders.fromAccessToken(current.accessToken)?.contains("email") == true { return }
        let generation = sessionGeneration
        guard let account = try? await withSessionRetry({ activeSession in
            try await service.fetchMyAccount(accessToken: activeSession.accessToken)
        }) else { return }
        guard generation == sessionGeneration, session?.userID == current.userID, showsAccountDeletionInSettings,
              (account.status ?? .ok) == .ok, let providers = account.providers
        else { return }
        accountDeletionProviders = AccountDeletionProviders(userID: current.userID, providers: providers)
    }

    /// **계정을 영구 삭제한다**(심사 지침 5.1.1(v)). 성공하면 true — 로그인 화면으로 돌아가 있다.
    ///
    /// 순서가 계약이다(폰 `MobileSessionStore.deleteAccount` 와 같다):
    ///  1. 재로그인 — 저장된 로그인 이메일 + 입력한 비밀번호로 `signIn` 한 번. 실패하면 **RPC 를 부르지 않는다.**
    ///     받은 세션의 userID 가 지금 계정과 다르면 거기서 멈춘다(엉뚱한 계정을 지우지 않는다).
    ///  2. 프로필 사진 — 서버 함수가 Storage 를 못 지워 `avatars/<uid>.jpg` 가 남는다. 실패는 무시한다(사진 한 장이 계정 삭제를
    ///     막으면 '앱 안에서 지울 수 있다'가 통째로 깨진다).
    ///  3. `delete_my_account` — 재로그인으로 받은 **새 토큰**으로(방금 발급돼 401 재시도가 필요 없다).
    ///  4. 성공하면 로그아웃과 같은 로컬 정리 — 서버에 로그아웃을 알리지 않는다(세션이 cascade 로 이미 없다). 로그인 이메일·
    ///     표시 이름도 잊는다(지운 계정의 이메일이 로그인 칸에 남지 않게). 실패하면 로그인 상태를 **그대로** 두고 이유를 말한다.
    /// 재로그인이 만든 두 번째 서버 세션은 RPC 가 실패했을 때 닫는다(성공했으면 cascade 로 이미 없다).
    ///
    /// 〔그룹 개편 · 12-01〕 구글 · 애플로만 든 계정(`accountDeletionSocialProvider`)은 1 이 비밀번호 대신 그 공급자로 다시 로그인이다
    /// (`deleteSocialAccount`). 2~4 는 같은 한 벌(`finishAccountDeletion`)이다.
    @discardableResult
    func deleteMyAccount() async -> Bool {
        guard let current = session else {
            accountDeletionNotice = AccountDeletionText.signedOut
            return false
        }
        guard !isDeletingAccount else { return false }
        if let provider = accountDeletionSocialProvider {
            return await deleteSocialAccount(current: current, provider: provider)
        }
        let password = accountDeletionPassword
        guard !password.isEmpty else {
            accountDeletionNotice = AccountDeletionText.passwordRequired
            return false
        }
        let loginEmail = (defaults.string(forKey: Self.emailKey) ?? email).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !loginEmail.isEmpty else {
            accountDeletionNotice = AccountDeletionText.emailUnknown
            return false
        }
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        accountDeletionNotice = nil
        let generation = sessionGeneration

        let reauth: SupabaseSession
        do {
            reauth = try await service.signIn(email: loginEmail, password: password)
        } catch {
            guard generation == sessionGeneration else { return false }
            switch classifyAuthError(error) {
            case .cancelled, .transient:
                accountDeletionNotice = AccountDeletionText.network
            case .fatal:
                accountDeletionNotice = (error as? SupabaseWorkServiceError) == .invalidLoginCredentials
                    ? AccountDeletionText.wrongPassword
                    : authMessage(for: error, fallback: AccountDeletionText.rejected)
            }
            return false
        }
        // 그 사이 로그아웃·계정 전환이 있었거나, 재로그인이 다른 계정을 가리키면 **지우지 않는다** — 재로그인 세션만 닫는다.
        guard generation == sessionGeneration, reauth.userID == current.userID else {
            await service.signOut(accessToken: reauth.accessToken)
            if generation == sessionGeneration { accountDeletionNotice = AccountDeletionText.accountMismatch }
            return false
        }

        return await finishAccountDeletion(reauth: reauth, generation: generation)
    }

    /// 〔그룹 개편 · 12-01 · 심사 지침 5.1.1(v) · 계약 §3-1〕 구글 · 애플로만 든 계정의 영구 삭제 — 비밀번호 대신 그 공급자로 다시 로그인.
    /// 순서가 계약이다(아이폰 1.0.20 `deleteSocialAccount` 와 같다):
    ///  1. 다시 확인 = 로그인(`beginSocialLogin`)과 **같은 브라우저 PKCE 길**: `socialAuthorizeURL` → 로그인 창(`groupAccount.presenter` —
    ///     시험은 대역) → 콜백 code → `exchangePKCE`. 받은 세션은 **들이지 않는다**(삭제 단계만 그 새 토큰을 쓴다).
    ///     창을 닫으면(취소) 아무것도 지우지 않는다 — 요청 0.
    ///  2. **같은 사람인지** — 다른 구글 · 애플 계정이면 그 세션만 닫고(signOut) 멈춘다(지금 계정 · 그 계정 둘 다 지우지 않는다).
    ///  3. 뒤는 비밀번호 길과 한 벌(`finishAccountDeletion`): 사진 → `delete_my_account`(새 토큰) → 로컬 정리.
    ///
    /// ★ 애플 연결 끊기(Edge `account-delete-apple`)는 **부르지 않는다.** 맥의 애플 로그인은 브라우저 PKCE 라 애플이 준
    ///   `authorization_code` 를 GoTrue 가 콜백에서 먼저 써 버린다(안드로이드 판 10 과 같은 처지) — 우리 손에 남는 코드가 없고, 코드 없이
    ///   빈 본문으로 부르지 않는다(아이폰 `MobileAccountDeletionSocial.swift` 머리말 그대로). 애플 연결 끊기는 최선 노력이고 삭제의 조건이
    ///   아니다(계약 11-26 결정). 기기 안 애플 로그인으로 코드를 쥐는 아이폰만 철회한다.
    private func deleteSocialAccount(current: SupabaseSession, provider: SocialProvider) async -> Bool {
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        accountDeletionNotice = nil
        let generation = sessionGeneration
        let verifier = PKCE.makeVerifier()

        let reauth: SupabaseSession
        do {
            let loginURL = try service.socialAuthorizeURL(provider: provider, redirectTo: SocialLoginConfig.redirectURL,
                                                          codeChallenge: PKCE.challenge(for: verifier))
            let url = AccountDeletionReauth.authorizeURL(loginURL, provider: provider)
            let presenter = groupAccount.presenter ?? {
                let made = WebAuthSessionPresenter()
                groupAccount.presenter = made
                return made
            }()
            // ① 저장된 로그인을 쓰지 않는 창(대표 #d_HTFKRoLs8AMI) · ③ 다시 확인 중(창이 떠 있는 동안 + 창이 닫힌 뒤 코드를 바꾸는 동안)엔
            // [뒤로] · [로그아웃] · [취소] · 시간 제한으로 그만둔다(`AccountDeletionReauth.closeLocked` — 세 기기 같은 규칙).
            accountDeletionReauthInFlight = true
            accountDeletionReauthCancelled = false
            let timeout = accountDeletionReauthTimeout
            let watchdog = Task { @MainActor [weak self] in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                self?.cancelAccountDeletionReauth()
            }
            defer {
                watchdog.cancel()
                accountDeletionReauthInFlight = false
            }
            let callback = try await presenter.authenticate(url: url, callbackScheme: SocialLoginConfig.callbackScheme,
                                                            ephemeral: AccountDeletionReauth.prefersEphemeralBrowser)
            guard generation == sessionGeneration else { return false }
            // 창이 답을 막 돌려준 순간에 그만뒀다 — 코드를 바꾸지 않는다(요청 0).
            if accountDeletionReauthCancelled { throw CancellationError() }
            guard let code = Self.socialAuthCode(from: callback) else {
                accountDeletionNotice = AccountDeletionSocialText.reauthFailed(provider)
                return false
            }
            let exchanged = try await service.exchangePKCE(authCode: code, codeVerifier: verifier)
            // 코드를 바꾸는 사이 그만뒀다 — 늦게 온 세션은 쓰지 않고 닫는다(다른 사람이면 정리 → 로그아웃, 같은 사람이면 로그아웃만).
            if accountDeletionReauthCancelled {
                await service.closeDeletionReauth(exchanged, accountUserID: current.userID)
                throw CancellationError()
            }
            reauth = exchanged
        } catch is CancellationError {
            // [뒤로]로 화면을 떠났으면 남길 자리가 없다(다시 열면 깨끗하게 시작).
            if generation == sessionGeneration, showsAccountDeletionInSettings {
                accountDeletionNotice = AccountDeletionSocialText.cancelled
            }
            return false
        } catch {
            guard generation == sessionGeneration, showsAccountDeletionInSettings else { return false }
            // 아이폰과 같은 글: 창을 닫았으면 '마치지 않아', 그 밖(창이 안 열림 · 교환 실패 · 망)은 '로그인을 마치지 못했어요'.
            // 창이 안 열린 것(URLError.cannotOpenFile)을 망 문제로 보이지 않게 transient 도 같은 글로 접는다.
            // 코드를 바꾸는 사이 그만뒀으면 교환이 어떻게 끝났든 '마치지 않아'(그만둔 사람에게 실패를 말하지 않는다).
            if accountDeletionReauthCancelled {
                accountDeletionNotice = AccountDeletionSocialText.cancelled
            } else if case .cancelled = classifyAuthError(error) {
                accountDeletionNotice = AccountDeletionSocialText.cancelled
            } else {
                accountDeletionNotice = AccountDeletionSocialText.reauthFailed(provider)
            }
            return false
        }
        // 그 사이 로그아웃 · 계정 전환이 있었거나 다시 로그인이 다른 계정이면 **지우지 않는다** — 다시 로그인 세션만 닫는다.
        // 다른 사람이면 그 세션으로 먼저 `discard_reauth_account()`(G11 — 방금 생긴 빈 소셜 계정이면 서버가 지운다), 답과 상관없이
        // 그 세션만 로그아웃(공용 `closeDeletionReauth` — 아이폰 · 안드로이드와 같은 순서). 같은 사람이면 로그아웃만.
        guard generation == sessionGeneration, reauth.userID == current.userID else {
            await service.closeDeletionReauth(reauth, accountUserID: current.userID)
            if generation == sessionGeneration, reauth.userID != current.userID {
                accountDeletionNotice = AccountDeletionSocialText.mismatch
            }
            return false
        }
        return await finishAccountDeletion(reauth: reauth, generation: generation)
    }

    /// 다시 확인 뒤 단계 한 벌(비밀번호 · 구글 · 애플 공용 — 동작 · 요청 바이트는 v0.3.51 그대로): 사진 → `delete_my_account`(다시 확인으로
    /// 받은 새 토큰) → 로컬 정리. 부르는 쪽이 `isDeletingAccount` 를 쥐고, 같은 사람인지는 이미 봤다.
    private func finishAccountDeletion(reauth: SupabaseSession, generation: Int) async -> Bool {
        await service.deleteAvatarIfAny(accessToken: reauth.accessToken, userID: reauth.userID)
        // 새 경로 사진(<uid>/…)도 먼저 지운다 — 서버 함수의 폴더 지우기는 운영 Storage 가 막아 하루 뒤 청소로 미뤄진다(아이폰과 같은 순서).
        if groupGates.avatarFolder {
            await service.deleteFolderAvatarIfAny(accessToken: reauth.accessToken, userID: reauth.userID)
        }

        do {
            try await service.deleteMyAccount(accessToken: reauth.accessToken)
        } catch {
            await service.signOut(accessToken: reauth.accessToken)
            guard generation == sessionGeneration else { return false }
            if let serviceError = error as? SupabaseWorkServiceError, BlockReportRules.isMissingFunction(serviceError) {
                accountDeletionNotice = AccountDeletionText.serverNotReady
                return false
            }
            switch classifyAuthError(error) {
            case .cancelled, .transient:
                accountDeletionNotice = AccountDeletionText.network
            case .fatal:
                accountDeletionNotice = AccountDeletionText.rejected
            }
            return false
        }

        // 서버가 지웠다. 그 사이 세대가 바뀌었으면(이미 로그아웃) 로컬은 이미 비었다 — 다시 비우지 않는다.
        guard generation == sessionGeneration else { return true }
        showsAccountDeletionInSettings = false
        resetAccountDeletionState()
        signOut(notifyServer: false)
        email = ""
        defaults.removeObject(forKey: Self.emailKey)
        displayName = ""
        defaults.removeObject(forKey: Self.displayNameKey)
        syncMessage = Self.accountDeletedMessage
        return true
    }
}

/// 삭제 화면이 읽은 `my_account.providers` 와 그 계정 id(다른 계정의 값을 쓰지 않게 — 아이폰 `deletionProviders` 와 같은 쌍).
struct AccountDeletionProviders: Equatable, Sendable {
    let userID: String
    let providers: [String]
}
