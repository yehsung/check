import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 세션 단계(SPEC-ios §2). 화면은 이 값 하나로 로그인·업데이트 필요·탭을 가른다.
package enum MobileSessionPhase: Equatable, Sendable {
    /// 실행 직후(client_release · 키체인 복원 · 만료 토큰 갱신 중).
    case launching
    /// 이 빌드가 서버 최소 빌드보다 낮다 — TestFlight 로 보낸다.
    case needsUpdate(minBuild: Int)
    case signedOut
    case signedIn
}

/// 로그인한 사람의 최소 정보. 탭이 더 필요한 것은 각자 읽는다(이름·아바타·센터는 지금/나 탭 몫).
package struct MobileProfile: Equatable, Sendable {
    package var userID: String
    package var email: String?
    package var teamID: String?
    package var teamName: String?
    package var teamGoalHours: Int?
    package var teamRole: String?

    package init(userID: String, email: String?, teamID: String? = nil, teamName: String? = nil, teamGoalHours: Int? = nil, teamRole: String? = nil) {
        self.userID = userID
        self.email = email
        self.teamID = teamID
        self.teamName = teamName
        self.teamGoalHours = teamGoalHours
        self.teamRole = teamRole
    }
}

/// register_device 를 부르는 이유. 로그인 직후는 스로틀을 무시하고, 포그라운드는 1시간 스로틀, APNs 토큰이 바뀌면 즉시.
package enum DeviceRegistrationReason: Equatable, Sendable {
    case signIn
    case foreground
    case apnsTokenChanged
}

/// 폰 세션의 **유일한 주인**(SPEC-ios §2 전부).
///
/// 지키는 것
/// - **살아 있는 세션**의 갱신 주체는 이 스토어의 `SessionRefreshCoordinator` 하나다(401 재시도 · 실행 직후 만료 토큰 · 실시간 선제 갱신이
///   모두 같은 문). 위젯은 갱신하지 않는다(R5 — 두 프로세스가 refresh token 을 돌리면 GoTrue 재사용 감지로 강제 로그아웃).
///   로그아웃한 세션의 서버 정리(`MobileSignOutCleanup`)는 그 세션 토큰을 혼자 쥔 장부가 직렬로 한 번 갱신한다 — 결과를 스토어
///   세션에 쓰지 않으므로 세대 가드와 조정자의 "적용은 한 곳" 규칙이 그대로다.
/// - **치명 오류만 로그아웃**한다(`AuthErrorRules.classify` — 맥과 같은 판정). 네트워크·5xx·429 는 세션을 유지한다.
/// - 세대(`generation`)는 로그아웃·치명 만료 때 오른다. 모든 스토어가 응답을 적용하기 전에 캡처한 세대와 비교한다.
/// - 이 스토어는 **폰 금지 호출을 하지 않는다**: app_build PATCH·ultra_wallet_sync·캐릭터 밀어넣기·근무 루프 없음
///   (맥 `completeSignIn` 이 하던 일은 하나도 가져오지 않았다 — ios-inventory R1·R8·R10).
@MainActor
@Observable
package final class MobileSessionStore {
    package private(set) var phase: MobileSessionPhase = .launching
    /// 〔1.0.20 · DV-14 · 명세 10〕 로그아웃 상태에서 받은 그룹 초대(링크를 보관한 앱 모델이 놓는다 — `noteSignedOutInvite`).
    /// 로그인 화면 띠 · 가입 화면 초대 코드 칸이 읽는다. 로그인하면 앱 모델이 비운다.
    package internal(set) var signedOutInvite: MobileSignedOutInvite?
    /// 가입하며 이 초대 코드(다듬은 값)로 들어갔다 — 로그인 뒤 같은 초대 시트를 다시 띄우지 않는다(명세 10 '가입하며 코드를 넣음').
    package internal(set) var inviteJoinedAtSignUp: String?
    @ObservationIgnored var invitePreviewSerial = 0
    package private(set) var session: SupabaseSession?
    package private(set) var profile: MobileProfile?
    /// 로그아웃·치명 만료마다 +1. 늦게 도착한 응답을 버리는 기준.
    package private(set) var generation = 0
    /// 로그인 화면 한 줄(실패 원인 · "다시 로그인 필요").
    package var notice: String?
    package private(set) var isSigningIn = false
    /// 지금 로그인 상태가 **로그인 폼 제출**로 시작됐는가(실행 복원이면 false). 폼을 제출한 직후에는 시스템 "암호를 저장하겠습니까?" 창이
    /// 앱 위에 뜰 수 있어 푸시 설명 시트가 그 창을 기다린다(`PushCoordinator` — w6 실측).
    @ObservationIgnored package private(set) var signedInViaForm = false
    /// 마지막으로 받은 알림 설정(register_device 응답). 나 탭 설정 화면이 읽는다.
    package private(set) var pushPrefs: PushPrefs?
    /// 서버가 알려 준 최신 빌드(업데이트 안내 — 최소 빌드 이상이면 막지는 않는다).
    package private(set) var latestBuild: Int?
    /// 〔1.0.20 · 명세 15 · 계약 §7-3 A〕 서버 문지기가 이 판을 거절해(426 · `AING_UPDATE_REQUIRED`) 막혔을 때 막기 화면 본문 —
    /// 서버 문구 그대로(없으면 `UpdateGate.defaultMessage(.ios)`). 최소 빌드로 막혔거나 막히지 않았으면 nil(지금 글).
    package private(set) var updateMessage: String?
    /// 막기 화면의 [다시 확인]이 도는 중.
    package private(set) var isRecheckingServerGate = false
    /// 마지막 `client_release` 의 구글 · 애플 문(로그인 전 문 — 계약 §13-2 ◇42).
    package private(set) var releaseSocialLogin = false
    /// 데모 캡처용(`-AingCheckDemoSocial YES`) — 단추를 늘 세운다.
    @ObservationIgnored package var debugSocialLogin = false
    /// 데모 캡처용(`-AingCheckDemoAccountDeletion apple|google`) — 계정 삭제 시트의 본인 확인 길을 고정한다.
    @ObservationIgnored package var debugAccountDeletionMethod: MobileAccountDeletionMethod?

    /// 서버 모드(로그인 뒤 이 계정의 `app_bootstrap.mode`, 그 전엔 `client_release.mode`). 모르면 legacy(지금 화면 그대로가 안전한 쪽).
    package var serverMode: ServerMode { bootstrap?.mode ?? lastRelease?.mode ?? .legacy }

    /// 〔1.0.20 · 명세 14-1 · 계약 §13-5〕 구글 · 애플 단추를 세우는가. 로그인 뒤에는 이 계정의 `app_bootstrap.features`,
    /// 그 전(또는 부트를 아직 못 받았으면)엔 `client_release.features`. 켜는 날부터 새 가입은 이 단추로만 받는다.
    package var socialLoginOpen: Bool {
        if debugSocialLogin { return true }
        if let features = bootstrap?.features { return features.socialLogin ?? false }
        return releaseSocialLogin
    }
    /// 〔1.0.20 · 계약 판 1 §3-1 · §7-2〕 이 계정의 `app_bootstrap` 마지막 답(2xx — 상태값과 무관). nil = 아직 모름(함수 없는 서버 ·
    /// 실패 · 로그인 전) = legacy. 로그인 직후 · 앞으로 올 때 이 스토어가 묻고, 5분 박자 · `app_config` 신호는 그룹 연결(`GroupsSync`)이
    /// 이 스토어를 시켜 묻는다(묻는 곳이 하나라 로그인 때 두 번 나가지 않는다 — 안드로이드 `SessionStore` 와 같은 자리).
    package private(set) var bootstrap: AppBootstrap?
    /// 〔1.0.20 · 계약 §3-2 · §13-6 B〕 내 그룹 목록(`team_mine` — legacy 에서도 같은 모양. 함수 없는 옛 서버면 memberships 한 줄을
    /// 같은 모양으로). 마지막 성공값. 프로필의 팀 칸(`profile.team…`)은 이 목록의 첫 그룹(처음 든 그룹)에서 끌어낸다.
    package private(set) var groupList: GroupList?
    /// 〔1.0.25 · 그룹 게임 잠그기(GGL v2 · 12-11 — 대표 #d_7cormrLxxfAD · #d_HrSigZXx2cNw)〕 내 그룹들이 막은 게임 **한 값**:
    /// 스위치(group 모드 ∧ `features.team_game_blocks`) ∧ `team_mine.teams[].game_blocks`. v2 에서 막힘은 상대와의 쌍 판정이라 서버만 안다 —
    /// 이 값은 서버 거절(`game_blocked`) 글에 **어느 그룹**인지 붙이는 데만 쓴다(입구를 미리 잠그지 않는다 · 맥 `WorkTimerStore.gameBlocks` 와 같은 식).
    /// 로그아웃이면 없음(`forgetAccountReads`).
    package var gameBlocks: GameBlocks {
        guard isSignedIn else { return .none }
        return .of(switchOn: GroupGates(bootstrap: bootstrap).teamGameBlocks, groups: groupList?.gameBlockGroups ?? [])
    }

    @ObservationIgnored package let service: SupabaseWorkService
    @ObservationIgnored package let appInfo: MobileAppInfo
    @ObservationIgnored package let storage: AingSharedStorage
    @ObservationIgnored package let installationID: String
    @ObservationIgnored private let vault: TokenVault
    /// 세션 시계. 로그인 아래 화면(재설정 쿨다운)이 같은 시계를 쓴다 — 데모는 멈춘 시계, 테스트는 조작 시계.
    @ObservationIgnored package let clock: MobileClock
    @ObservationIgnored package let refreshCoordinator = SessionRefreshCoordinator()
    /// 〔1.0.25 · A04〕 처음 쓰는 사람 첫 안내 표(기기 값 — 로그아웃해도 남는다). 가입 · 소셜 첫 로그인 별명 단계가 적고, 안내가 지운다.
    @ObservationIgnored package let firstRunGuide: MobileFirstRunGuideStore

    /// 위젯 타임라인 새로고침(iOS 조립이 `WidgetCenter.reloadAllTimelines` 를 넣는다). 로그아웃 뒤 부른다.
    @ObservationIgnored package var reloadWidgetTimelines: @MainActor () -> Void = {}
    /// 로그인 상태가 된 순간(실행 복원 포함). 앱 모델이 실시간·탭 스토어를 깨운다.
    @ObservationIgnored package var onSignedIn: (@MainActor () -> Void)?
    /// 로그아웃·치명 만료로 세대가 바뀐 순간. 앱 모델이 모든 스토어를 `reset()` 한다.
    @ObservationIgnored package var onSignedOut: (@MainActor () -> Void)?
    /// 토큰이 갱신된 순간(어느 경로든). 실시간 러너가 채널에 새 토큰을 민다.
    @ObservationIgnored package var onAccessTokenChanged: (@MainActor (String) -> Void)?
    /// 〔1.0.20〕 이 계정의 `app_bootstrap` 답을 적은 순간. 그룹 연결이 화면 문(groups_ui) · 나이 확인 · 상한을 놓는다.
    @ObservationIgnored package var onBootstrap: (@MainActor (AppBootstrap) -> Void)?
    /// 〔1.0.20〕 내 그룹 목록을 새로 적은 순간(로그인 직후 읽기 · 다시 읽기 모두). 그룹 연결이 (문이 열려 있으면) 화면 값으로 비춘다.
    @ObservationIgnored package var onGroupsLoaded: (@MainActor (GroupList) -> Void)?
    /// 〔1.0.20〕 로그인 상태에서 막기 화면으로 갔다(로그아웃이 아니다 — 세션 · 키체인 · 푸시 토큰은 그대로). 앱 모델이 폴링 · 실시간을 멈춘다.
    /// 풀리면 로그인 상태로 다시 들어가며 `onSignedIn` 이 울린다.
    @ObservationIgnored package var onUpdateBlocked: (@MainActor () -> Void)?

    /// 1시간 스로틀(SPEC-ios §2).
    package nonisolated static let deviceRegistrationThrottleSeconds: TimeInterval = 3600
    /// 실행 직후 이 초 안에 만료되는 토큰은 먼저 갱신한다.
    package nonisolated static let launchRefreshLeadSeconds: TimeInterval = 60
    /// 실행 때 client_release 를 기다리는 상한(dbase-fix · 검증 V4). 운영 URLSession 은 요청 15초·리소스 30초라, 느린 망에서는
    /// 키체인에 멀쩡한 세션이 있어도 첫 화면이 그만큼 스피너에 머물렀다. 넘으면 "모름"으로 접고 복원으로 넘어간다(오프라인과 같은 관용).
    package nonisolated static let defaultClientReleaseTimeoutSeconds: TimeInterval = 3

    /// client_release 대기 상한(테스트가 줄인다). 0 이하면 상한 없음.
    @ObservationIgnored package var clientReleaseTimeoutSeconds: TimeInterval = MobileSessionStore.defaultClientReleaseTimeoutSeconds

    @ObservationIgnored private var registrationTask: Task<Void, Never>?
    @ObservationIgnored private var registrationQueued: DeviceRegistrationReason?
    @ObservationIgnored private var cleanupTask: Task<Void, Never>?
    @ObservationIgnored private var cleanupRerunRequested = false
    /// 도는 서버 문 읽기 · 소속 읽기(시험 · 세션 골든이 기다린다). 로그아웃 · 만료 때 놓는다(늦은 답은 세대 가드가 버린다).
    @ObservationIgnored package private(set) var pendingBootstrap: Task<AppBootstrap?, Never>?
    @ObservationIgnored package private(set) var pendingProfileRefresh: Task<GroupList?, Never>?
    @ObservationIgnored private var bootstrapQueued = false
    @ObservationIgnored private var profileQueued = false
    /// 위 두 일의 몇 번째 판인가 — 로그아웃 뒤 새 계정의 일을 앞 계정의 늦은 꼬리가 지우지 않게.
    @ObservationIgnored private var bootstrapSerial = 0
    @ObservationIgnored private var profileSerial = 0
    /// 서버 문 다시 확인(client_release + app_bootstrap → 막기 판정) 한 벌. 시험이 기다린다.
    @ObservationIgnored package private(set) var pendingServerGateCheck: Task<Void, Never>?
    @ObservationIgnored private var gateQueued = false
    @ObservationIgnored private var gateQueuedRelease = false
    @ObservationIgnored private var gateQueuedMayUnblock = false
    @ObservationIgnored private var gateSerial = 0
    /// 마지막으로 받은 `client_release`(실행 · 다시 확인). 막기 판정의 재료.
    @ObservationIgnored private var lastRelease: ClientReleaseResponse?

    package init(
        service: SupabaseWorkService,
        vault: TokenVault,
        storage: AingSharedStorage,
        appInfo: MobileAppInfo,
        installationID: String,
        clock: MobileClock
    ) {
        self.service = service
        self.vault = vault
        self.storage = storage
        self.appInfo = appInfo
        self.installationID = installationID
        self.clock = clock
        self.firstRunGuide = MobileFirstRunGuideStore(defaults: storage.defaults)
    }

    package var isSignedIn: Bool { phase == .signedIn && session != nil }
    package var userID: String? { session?.userID }
    /// 마지막으로 받은 APNs 토큰(hex 소문자). 실행 사이에 공용 suite 에 남는다.
    package var apnsToken: String? { storage.defaults.string(forKey: AingSharedKeys.apnsToken) }

    // MARK: - 실행

    /// 실행 순서: client_release(anon, 상한 `clientReleaseTimeoutSeconds`) → 빌드 < 최소면 업데이트 화면 → 키체인 복원 → 곧 만료면 갱신 → 로그인 상태.
    /// client_release 를 한 번 지난 뒤(결과와 무관) 지난 로그아웃의 못 한 서버 정리를 뒤에서 갚기 시작한다.
    package func launch() async {
        phase = .launching
        let startGeneration = generation

        // 함수가 없는 서버·네트워크 실패·상한 초과는 **막지 않는다**. 모르는 채로 사람을 가두는 편이 더 나쁘다
        // (최소 빌드 검사는 서버가 기능을 바꿀 때를 위한 안전장치이지, 로그인의 조건이 아니다).
        let release = await fetchClientReleaseWithinLimit()
        guard startGeneration == generation else { return }
        settleSignOutCleanup()
        if let release {
            latestBuild = release.latestBuild
            lastRelease = release
            releaseSocialLogin = release.socialLoginEnabled
        }
        // 막기 판정은 세 기기 같은 순수 함수(`UpdateGate.decide` — 최소 빌드 · 426 걸쇠). 응답 없음 · 함수 없음은 막지 않는다.
        if case .blocked(let block) = updateGateDecision() {
            enterUpdateBlock(block)
            return
        }
        await restoreAndEnter(startGeneration: startGeneration)
    }

    /// 실행의 뒤 절반: 키체인 복원 → 곧 만료면 갱신 → 로그인 상태. 실행이 막기에서 멈췄다가 [다시 확인]으로 풀릴 때도 여기서 잇는다
    /// (막힌 실행은 키체인을 열지 않았다).
    private func restoreAndEnter(startGeneration: Int) async {
        guard let restored = restoredSession() else {
            phase = .signedOut
            return
        }
        session = restored

        if let expiry = JWTClaims.expiry(accessToken: restored.accessToken),
           expiry.timeIntervalSince(clock.now()) < Self.launchRefreshLeadSeconds {
            do {
                _ = try await refreshViaCoordinator(generation: generation)
            } catch {
                guard startGeneration == generation else { return }
                switch AuthErrorRules.classify(error) {
                case .fatal:
                    expireSession(message: AuthErrorRules.message(for: error, fallback: "다시 로그인 필요"))
                    return
                case .cancelled, .transient:
                    // 세션을 유지한다 — 다음 요청의 401 재시도가 다시 갱신한다(비행기 모드로 켠 폰이 로그아웃되지 않게).
                    break
                }
            }
        }
        guard startGeneration == generation, session != nil else { return }
        // 복원 · 갱신 사이에 어떤 요청이 문지기 거절을 받았으면(걸쇠) 로그인 상태로 들어가지 않고 막는다.
        if case .blocked(let block) = updateGateDecision() {
            enterUpdateBlock(block)
            return
        }
        enterSignedIn()
    }

    /// client_release 를 상한 안에서만 기다린다. 응답이면 그 값, 실패·상한 초과면 nil(= 모름). 상한을 넘으면 요청은 취소한다 —
    /// 늦게 온 결과로 이미 로그인한 화면을 업데이트 화면으로 뒤집지 않는다(다음 실행이 다시 본다).
    private func fetchClientReleaseWithinLimit() async -> ClientReleaseResponse? {
        let service = self.service
        let limit = clientReleaseTimeoutSeconds
        return await withTaskGroup(of: ClientReleaseResponse?.self) { group in
            group.addTask { try? await service.fetchClientRelease() }
            if limit > 0 {
                group.addTask {
                    try? await Task.sleep(for: .seconds(limit))
                    return nil
                }
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // MARK: - 로그인 · 로그아웃

    package func signIn(email: String, password: String) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            notice = MobileSessionText.missingCredentials
            return
        }
        guard !isSigningIn else { return }
        isSigningIn = true
        notice = nil
        let startGeneration = generation
        defer { isSigningIn = false }
        do {
            let signedIn = try await service.signIn(email: trimmedEmail, password: password)
            guard startGeneration == generation else { return }
            adoptSignedInSession(signedIn, email: trimmedEmail)
        } catch {
            guard startGeneration == generation else { return }
            switch AuthErrorRules.classify(error) {
            case .cancelled:
                return
            case .transient:
                notice = MobileSessionText.network
            case .fatal:
                notice = AuthErrorRules.message(for: error, fallback: MobileSessionText.signInFailed)
            }
        }
    }

    /// 세션을 손에 넣은 직후의 **공통 마무리**(맥 `completeSignIn` 과 같은 뜻의 자리 — 가져온 일은 폰 몫뿐이다).
    /// 비밀번호 로그인·가입(w16 `MobileSignUpStore`)·비밀번호 재설정(w16 `MobilePasswordResetStore`)이 세션을 얻는 길은 셋이지만
    /// 로그인 이후의 일(키체인 저장 · 이메일 기억 · 기기 등록 · 소속 읽기 · 못 한 로그아웃 정리)은 반드시 여기 한 곳을 지난다 —
    /// 복제하면 언젠가 갈리고, 갈린 쪽은 "로그인은 됐는데 위젯이 비어 있다 / 푸시가 안 온다"처럼 화면상 정상으로 보이는 결함으로만 드러난다.
    ///
    /// 호출하는 쪽이 세대 가드를 지난 뒤 부른다(이 안에서는 세대를 다시 보지 않는다 — 두 번 재면 호출부의 가드가 공허해진다).
    package func adoptSignedInSession(_ signedIn: SupabaseSession, email: String) {
        persist(signedIn)
        storage.defaults.set(email, forKey: AingSharedKeys.email)
        session = signedIn
        enterSignedIn(registrationReason: .signIn)
        // 네트워크가 확실히 있는 순간 — 지난 로그아웃의 못 한 정리를 갚는다(같은 계정이면 새 기기 행은 건드리지 않는다).
        settleSignOutCleanup()
    }

    /// 로그아웃(SPEC-ios §2): 세대를 올리고 **로컬을 먼저 비운 뒤** 서버에 unregister_device → logout?scope=local 순서로 알린다.
    ///
    /// 로컬을 먼저 비우는 이유: 두 요청을 기다리는 동안 화면은 이미 로그인 화면이어야 하고, 그 사이에 다시 로그인하면
    /// 늦게 끝난 정리가 **새 계정의 키체인을 지우는** 창이 생긴다. 서버 요청은 캡처한 토큰으로 나가므로 순서만 지키면 된다.
    ///
    /// 서버 정리는 **장부에 먼저 적고** 갚는다(dbase-fix · 검증 V2): access token 이 만료됐으면(401) 붙잡아 둔 refresh token 으로 한 번
    /// 갱신해 다시 부르고, 오프라인·5xx 면 장부에 남겨 다음 실행·active·로그인 때 다시 한다. 예전처럼 한 번 부르고 실패를 삼키면
    /// 기기 행이 남아 로그아웃한 폰에 앞 계정의 메시지 푸시(보낸 사람·본문)가 계속 왔다.
    package func signOut() async {
        guard let current = session else {
            phase = .signedOut
            return
        }
        let cleanup = MobileSignOutCleanup(
            userID: current.userID,
            accessToken: current.accessToken,
            refreshToken: current.refreshToken,
            createdAt: clock.now()
        )
        endSession(cleanup: cleanup)

        await settleSignOutCleanup()?.value
    }

    /// 이 기기에서 세션을 끝내는 **단 하나의 길**(로그아웃 · 계정 삭제 공용). 세대를 올리고 · 갱신·등록을 멈추고 · (있으면) 서버 정리를
    /// 장부에 적고 · 키체인·공용 suite·위젯 스냅샷·이메일을 지우고 · 로그인 화면으로 · 앱 모델에 알린다(모든 스토어 `reset()` —
    /// 푸시 코디네이터가 배지 0 · 원격 등록 해제 · 도착한 알림 제거까지 한다).
    ///
    /// `cleanup` 이 nil 인 쪽은 계정 삭제다 — 서버 행(client_devices · 세션)이 이미 cascade 로 사라졌으므로 알릴 것이 없고,
    /// 지운 계정의 refresh token 을 장부에 30일 남겨 두는 것 자체가 "다 지웠다"는 약속에 어긋난다.
    /// 두 경로가 이 함수를 나눠 쓰는 이유: 정리를 두 벌로 쓰면 한쪽이 빠뜨린 키가 다음 계정 화면에 남는다.
    private func endSession(cleanup: MobileSignOutCleanup?) {
        generation += 1
        refreshCoordinator.invalidate()
        registrationTask?.cancel()
        registrationTask = nil
        registrationQueued = nil
        if let cleanup {
            MobileSignOutCleanupLedger.update(vault) { $0.append(cleanup) }
        }
        clearLocalUserData()
        // 스스로 로그아웃하면 이메일도 잊는다(폰을 넘기거나 계정을 바꿀 때 앞 사람 이메일이 로그인 칸에 남지 않게 — e2e 결함 2).
        // 치명 만료(`expireSession`)는 같은 사람이 다시 들어오는 길이라 남긴다.
        storage.defaults.removeObject(forKey: AingSharedKeys.email)
        session = nil
        profile = nil
        pushPrefs = nil
        forgetAccountReads()
        notice = nil
        phase = .signedOut
        onSignedOut?()
    }

    // MARK: - 계정 삭제

    /// 계정 삭제가 도는 중(재인증 → RPC → 로컬 정리). 화면은 이 동안 버튼을 잠근다.
    package private(set) var isDeletingAccount = false
    /// 〔1.0.20〕 이 계정의 로그인 수단(`my_account.providers`) — 계정 id 와 같이 쥔다(다른 계정의 값을 쓰지 않게).
    private var deletionProviders: (user: String, providers: [String])?

    /// 〔1.0.20 · 계약 §3-1 · 안드로이드 판 10 WP-16 과 같은 규칙〕 다시 확인할 길. 정본은 삭제 화면이 열릴 때 읽은 `my_account.providers`,
    /// 아직 안 읽었으면 지금 토큰(JWT)의 `app_metadata.providers`, 그것도 모르면 지금처럼 비밀번호. 'email' 이 없는 구글 · 애플만 계정이면
    /// 그 공급자 재로그인(애플이 있으면 애플 — 삭제 때 애플 연결도 끊어야 한다).
    package var accountDeletionMethod: MobileAccountDeletionMethod {
        if let debug = debugAccountDeletionMethod { return debug }
        guard let user = userID else { return .password }
        let providers: [String]?
        if let stored = deletionProviders, stored.user == user {
            providers = stored.providers
        } else {
            providers = session.flatMap { AccountProviders.fromAccessToken($0.accessToken) }
        }
        guard AccountProviders.isSocialOnly(providers), let provider = AccountProviders.reauthProvider(providers) else {
            return .password
        }
        return .social(provider, revokesApple: providers?.contains(SocialProvider.apple.rawValue) == true)
    }

    /// 삭제 화면이 열릴 때 로그인 수단을 서버에서 읽는다(`my_account` — 함수가 없거나 실패하면 토큰 값 그대로). 늦은 답(로그아웃 · 계정 바뀜)은 버린다.
    @discardableResult
    package func loadAccountDeletionMethod() async -> MobileAccountDeletionMethod {
        guard isSignedIn, let user = userID else { return .password }
        let startGeneration = generation
        let service = self.service
        let account = try? await withMobileSessionRetry { current in
            try await service.fetchMyAccount(accessToken: current.accessToken)
        }
        guard startGeneration == generation, userID == user else { return accountDeletionMethod }
        if let providers = (account ?? nil)?.providers { deletionProviders = (user, providers) }
        return accountDeletionMethod
    }

    /// **계정을 영구 삭제한다**(앱스토어 5.1.1(v)). 순서가 계약이다:
    ///  1. 재인증 — 저장된 이메일 + 입력한 비밀번호로 `signIn` 한 번. 실패하면 **RPC 를 부르지 않는다**(틀린 비밀번호로 남의 폰에서
    ///     계정을 지우는 일이 없게 — 잠금 해제된 폰을 집은 사람이 로그인 상태만으로는 못 지운다).
    ///  2. `delete_my_account` — 재인증으로 받은 **새 토큰**으로 부른다(방금 발급돼 401 재시도가 필요 없다).
    ///  3. 성공하면 로그아웃과 같은 로컬 정리(`endSession`) — 장부 없이. 실패하면 로그인 상태를 **그대로** 두고 이유를 돌려준다
    ///     (서버가 아직 함수를 모르는 404 포함 — 앱이 db push 보다 먼저 나갈 수 있다).
    ///
    /// 재인증이 만든 두 번째 서버 세션은 RPC 가 실패했을 때 `logout?scope=local` 로 닫는다(성공했으면 cascade 로 이미 없다).
    /// 결과 문구는 여기서 만들지 않는다 — 갈래(`MobileAccountDeletionFailure`)만 돌려주고 문장은 나 탭(`MeText`)이 고른다.
    package func deleteAccount(password: String) async -> MobileAccountDeletionOutcome {
        guard isSignedIn, let me = userID else { return .failed(.notSignedIn) }
        guard !isDeletingAccount else { return .failed(.alreadyRunning) }
        // 〔1.0.20〕 구글 · 애플로만 든 계정은 비밀번호가 없다 — 요청 없이 재로그인 길로(화면은 `deleteSocialAccount`).
        if case .social = accountDeletionMethod { return .failed(.socialReauthRequired) }
        guard !password.isEmpty else { return .failed(.passwordRequired) }
        guard let email = profile?.email ?? storedEmail, !email.isEmpty else { return .failed(.emailUnknown) }
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        let startGeneration = generation

        let reauth: SupabaseSession
        do {
            reauth = try await service.signIn(email: email, password: password)
        } catch {
            guard startGeneration == generation else { return .failed(.notSignedIn) }
            switch AuthErrorRules.classify(error) {
            case .cancelled, .transient:
                return .failed(.network)
            case .fatal:
                if (error as? SupabaseWorkServiceError) == .invalidLoginCredentials { return .failed(.wrongPassword) }
                return .failed(.reauthRejected(AuthErrorRules.message(for: error, fallback: MobileSessionText.signInFailed)))
            }
        }
        guard startGeneration == generation else {
            // 그 사이 로그아웃·치명 만료 — 재인증 세션만 닫고 물러난다(계정은 그대로다).
            await service.signOut(accessToken: reauth.accessToken)
            return .failed(.notSignedIn)
        }
        // 〔1.0.20 · 안전 — 맥 `deleteMyAccount` · 안드로이드 판 10 a2236909 와 같다〕 재인증이 **다른 계정**을 가리키면(로그인 칸 · 저장된 메일이
        // 다른 계정 것) 지우지 않는다 — 그 토큰으로 사진 · `delete_my_account` 가 나가면 **그 계정**이 지워진다. 재인증 세션만 닫는다.
        guard reauth.userID == me else {
            await service.signOut(accessToken: reauth.accessToken)
            return .failed(.accountMismatch)
        }

        return await finishAccountDeletion(reauth: reauth, startGeneration: startGeneration, appleAuthorizationCode: nil)
    }

    /// 〔1.0.20 · 앱스토어 5.1.1(v) · 계약 §3-1 `account-delete-apple`〕 구글 · 애플로만 든 계정의 영구 삭제. 순서가 계약이다:
    ///  1. 재인증 = `reauthenticate`(그 공급자로 한 번 더 로그인 — 받은 세션은 들이지 않는다). 창을 닫으면 아무것도 지우지 않는다.
    ///  2. **같은 사람인지** — 다른 구글 · 애플 계정이면 그 세션만 닫고 멈춘다(지금 계정 · 그 계정 둘 다 지우지 않는다). 다시 확인이 방금 만든
    ///     빈 계정이면 닫기 전에 `discard_reauth_account` 로 서버에 지워 달라 한다(서버 G11).
    ///  3. 뒤는 비밀번호 길과 한 벌(`finishAccountDeletion`): 사진 → 애플이면 애플 연결 끊기(기기 안 로그인이 준 코드) → `delete_my_account` → 로컬 정리.
    package func deleteSocialAccount(reauthenticate: (SocialProvider) async -> MobileSocialReauthOutcome) async -> MobileAccountDeletionOutcome {
        guard isSignedIn, let me = userID else { return .failed(.notSignedIn) }
        guard !isDeletingAccount else { return .failed(.alreadyRunning) }
        guard case .social(let provider, let revokesApple) = accountDeletionMethod else { return .failed(.passwordRequired) }
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        let startGeneration = generation

        let reauth: SupabaseSession
        let appleCode: String?
        switch await reauthenticate(provider) {
        case .reauthenticated(let signedIn, let code):
            reauth = signedIn
            appleCode = code
        case .cancelled:
            return .failed(.socialReauthCancelled)
        case .failed(let message):
            guard startGeneration == generation else { return .failed(.notSignedIn) }
            return .failed(.reauthRejected(message))
        }
        guard reauth.userID == me else {
            // 다른 계정으로 들어왔다. 가입 안 된 ID 면 GoTrue 가 방금 빈 계정을 만들었다 — 그 세션 토큰으로 서버에 지워 달라 하고(서버 G11 ·
            // 지울지는 서버가 다시 본다 · 대표 #d_AA6lS3Yjfs7e), 답과 상관없이 그 세션만 닫는다 — 공용 층 `closeDeletionReauth` 한 벌(세 기기 같은 순서).
            // 세대가 바뀌어도(그 사이 로그아웃) 정리는 하고, 안내 글은 세대가 같을 때만. 애플 연결 끊기는 부르지 않는다(다른 ID 의 코드다).
            await service.closeDeletionReauth(reauth, accountUserID: me)
            return startGeneration == generation ? .failed(.socialAccountMismatch) : .failed(.notSignedIn)
        }
        guard startGeneration == generation else {
            await service.signOut(accessToken: reauth.accessToken)
            return .failed(.notSignedIn)
        }
        return await finishAccountDeletion(reauth: reauth, startGeneration: startGeneration,
                                           appleAuthorizationCode: revokesApple ? appleCode : nil)
    }

    /// 재인증 뒤 단계 한 벌(비밀번호 · 구글 · 애플 공용): 사진 → (애플 코드가 있으면 애플 연결 끊기) → `delete_my_account`(재인증 토큰) → 로컬 정리.
    /// 애플 연결 끊기는 **삭제의 조건이 아니다**(안드로이드 판 10 · 계약 11-26 결정과 같다 — 함수가 아직 없거나 애플이 잠시 안 되어도 앱 안 삭제는
    /// 돼야 한다). 함수가 탈퇴까지 마쳤다고 하면(`deleted:true`) `delete_my_account` 를 다시 부르지 않는다 — 그래서 사진이 먼저다.
    private func finishAccountDeletion(reauth: SupabaseSession, startGeneration: Int, appleAuthorizationCode: String?) async -> MobileAccountDeletionOutcome {
        // 아잉 큐브 판·방은 여기서 나가지 않는다 — 서버 `delete_my_account` 가 같은 트랜잭션에서 기권·방 정리를 한다(`rummy_leave` 를 먼저 보내면 삭제가 실패해도 기권이 안 되돌아간다).

        // 사진 먼저(실측 2026-09-18): 서버 함수는 Storage 표에 직접 못 써서 avatars/<uid>.jpg 를 남긴다. 실패는 무시한다 —
        // 사진 한 장 때문에 계정 삭제가 막히면 애플이 요구하는 '앱 안에서 계정 삭제'가 통째로 깨진다.
        await service.deleteAvatarIfAny(accessToken: reauth.accessToken, userID: reauth.userID)
        // 〔1.0.23〕 새 경로 서버면 내 폴더의 지금 사진도(서버 함수의 폴더 지우기는 운영 Storage 가 SQL 삭제를 막아 하루 뒤 청소로 미뤄진다).
        if GroupGates(bootstrap: bootstrap).avatarFolder {
            await service.deleteFolderAvatarIfAny(accessToken: reauth.accessToken, userID: reauth.userID)
        }

        // 애플 토큰 철회(앱스토어: 애플 로그인 계정을 지울 때 철회). 기기 안 로그인이 준 코드는 5분 · 한 번이라 지금 바로 쓴다.
        var deletedByAppleFunction = false
        if let code = appleAuthorizationCode, !code.isEmpty {
            let revoke = await service.revokeAppleBeforeDeletion(accessToken: reauth.accessToken, authorizationCode: code,
                                                                 clientID: MobileSocialSignInStore.appleClientID)
            deletedByAppleFunction = revoke == .deleted
        }

        if !deletedByAppleFunction {
            do {
                try await service.deleteMyAccount(accessToken: reauth.accessToken)
            } catch {
                await service.signOut(accessToken: reauth.accessToken)
                guard startGeneration == generation else { return .failed(.notSignedIn) }
                if MobileDeviceRPC.isMissingFunction(error) { return .failed(.serverNotReady) }
                switch AuthErrorRules.classify(error) {
                case .cancelled, .transient:
                    return .failed(.network)
                case .fatal:
                    return .failed(.rejected)
                }
            }
        }
        // 미니게임 점수 인편은 로컬 정리가 일부러 남기는 값이다(같은 계정이 돌아오면 올린다). 지운 계정은 돌아오지 않는다.
        GamesMiniGameHub.forgetPendingSubmits(userID: reauth.userID, in: storage.defaults)
        // 서버가 지웠다. 그 사이 세대가 바뀌었으면(예: 실시간 갱신이 치명으로 끝나 이미 로그아웃) 로컬은 이미 비었다 — 다시 비우지 않는다.
        if startGeneration == generation {
            endSession(cleanup: nil)
        }
        return .deleted
    }

    /// 치명 만료(refresh token 무효 등). 서버에 알릴 토큰이 없으므로 로컬만 정리한다.
    package func expireSession(message: String = MobileSessionText.signInAgain) {
        guard session != nil || phase == .signedIn else { return }
        generation += 1
        refreshCoordinator.invalidate()
        registrationTask?.cancel()
        registrationTask = nil
        registrationQueued = nil
        clearLocalUserData()
        session = nil
        profile = nil
        pushPrefs = nil
        forgetAccountReads()
        notice = message
        phase = .signedOut
        onSignedOut?()
    }

    // MARK: - 401 재시도

    /// 맥 `withSessionRetry` 와 같은 모양: 세션 가드 → 세대 캡처 → 호출 → `.sessionExpired` 면 조정자 경유 갱신 1회 → 재시도.
    /// 갱신이 **치명**으로 실패할 때만 로그아웃하고, 일시 실패면 세션을 유지한 채 원래 오류를 던진다.
    package func withMobileSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let current = session else {
            throw SupabaseWorkServiceError.sessionExpired
        }
        let startGeneration = generation
        do {
            return try await operation(current)
        } catch let refused as SupabaseWorkServiceError where refused.isUpdateRequired {
            // 〔1.0.20〕 문지기가 이 판을 거절했다(426) — 로그아웃하지 않고 막기 화면으로(걸쇠는 서비스가 이미 세웠다).
            didReceiveUpdateRequired()
            throw refused
        } catch let originalError as SupabaseWorkServiceError where originalError == .sessionExpired {
            guard startGeneration == generation else { throw originalError }
            guard current.refreshToken != nil else {
                expireSession()
                throw originalError
            }
            let refreshed: SupabaseSession
            do {
                refreshed = try await refreshViaCoordinator(generation: startGeneration)
            } catch {
                guard startGeneration == generation else { throw originalError }
                if AuthErrorRules.classify(error) == .fatal {
                    expireSession()
                }
                throw originalError
            }
            guard startGeneration == generation else { throw originalError }
            do {
                return try await operation(refreshed)
            } catch let refused as SupabaseWorkServiceError where refused.isUpdateRequired {
                didReceiveUpdateRequired()
                throw refused
            }
        }
    }

    /// 실시간 선제·강제 갱신. 성공하면 새 access token, 실패하면 (fatal 여부) — fatal 이면 세션도 여기서 만료시킨다.
    ///
    /// 갱신이 도는 사이 세대가 바뀌었으면(로그아웃 → 재로그인) 결과는 **stale** 이다 — 지금 링의 일이 아니므로 러너가 버린다
    /// (dbase-fix · 검증 V3: 예전에는 fatal 로 돌려줘 새 세션의 소켓을 내렸다).
    package func refreshForRealtime() async -> Result<String, RealtimeRefreshFailure> {
        guard session?.refreshToken != nil else { return .failure(RealtimeRefreshFailure(fatal: session == nil)) }
        let startGeneration = generation
        do {
            let refreshed = try await refreshViaCoordinator(generation: startGeneration)
            guard startGeneration == generation else { return .failure(.stale) }
            return .success(refreshed.accessToken)
        } catch {
            guard startGeneration == generation else { return .failure(.stale) }
            switch AuthErrorRules.classify(error) {
            case .fatal:
                expireSession()
                return .failure(RealtimeRefreshFailure(fatal: true))
            case .cancelled, .transient:
                return .failure(RealtimeRefreshFailure(fatal: false))
            }
        }
    }

    package struct RealtimeRefreshFailure: Error, Equatable {
        package let fatal: Bool
        /// 갱신을 띄운 세대가 끝났다 — 결과를 어디에도 반영하지 않는다(fatal 도 아니다).
        package let stale: Bool

        package init(fatal: Bool, stale: Bool = false) {
            self.fatal = fatal
            self.stale = stale
        }

        package static let stale = RealtimeRefreshFailure(fatal: false, stale: true)
    }

    private func refreshViaCoordinator(generation startGeneration: Int) async throws -> SupabaseSession {
        try await refreshCoordinator.refresh(
            generation: startGeneration,
            // 호출 시점에 읽는다 — 합류하지 못한 순차 호출이 이미 회전된 옛 토큰을 재사용하지 않게(조정자 주석 ①).
            tokenProvider: { [weak self] in self?.session?.refreshToken },
            refresh: { [service] token in try await service.refreshSession(refreshToken: token) },
            apply: { [weak self] refreshed in
                guard let self, startGeneration == self.generation else { return }
                self.session = refreshed
                self.persist(refreshed)
                self.onAccessTokenChanged?(refreshed.accessToken)
            }
        )
    }

    // MARK: - 기기 등록

    /// 포그라운드 진입. 못 한 로그아웃 정리가 있으면 갚고(로그인 여부와 무관), 로그인 상태면 1시간 스로틀로 register_device ·
    /// 〔1.0.20〕 서버 문을 다시 묻는다(계약 §7-2 '앞으로 올 때'). 실행 중(.launching)에는 묻지 않는다 — 실행이 로그인 상태로 들어가며 묻는다.
    package func appDidBecomeActive() {
        settleSignOutCleanup()
        // 〔1.0.20 · 계약 §7-2〕 앞으로 올 때 서버 문을 다시 묻는다(client_release + 로그인 상태면 app_bootstrap) — 막혀 있으면 풀릴 수도 있다.
        recheckServerGate(.foreground)
        guard isSignedIn else { return }
        requestDeviceRegistration(.foreground)
    }

    /// APNs 토큰(hex 소문자)이 새로 왔다(푸시 코디네이터가 부른다). 값이 바뀌었으면 즉시 등록한다.
    package func updateAPNsToken(_ hex: String?) {
        let normalized = hex?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = normalized.flatMap { $0.range(of: "^[0-9a-f]{32,200}$", options: .regularExpression) != nil ? $0 : nil }
        guard valid != apnsToken else { return }
        if let valid {
            storage.defaults.set(valid, forKey: AingSharedKeys.apnsToken)
        } else {
            storage.defaults.removeObject(forKey: AingSharedKeys.apnsToken)
        }
        guard isSignedIn else { return }
        requestDeviceRegistration(.apnsTokenChanged)
    }

    /// 〔1.0.24 · B49〕 제보 진단 '알림 기기' 값 — 토큰 **값**은 싣지 않고 있음 · 없음과, 지금 토큰 · 계정 · 판으로 서버에 등록된 시각만.
    /// 서명(계정 · 판 · 토큰 · 환경)이 지금과 다르면 '서버 등록 안 됨'(토큰이 바뀐 뒤 아직 못 보냈다 등).
    package var deviceRegistrationDiagnostics: String {
        let token = apnsToken == nil ? "토큰 없음" : "토큰 있음"
        guard let current = session,
              storage.defaults.string(forKey: AingSharedKeys.deviceRegisteredSignature) == registrationSignature(userID: current.userID),
              let at = storage.defaults.object(forKey: AingSharedKeys.deviceRegisteredAt) as? Date
        else { return "\(token) · 서버 등록 안 됨" }
        return "\(token) · 서버 등록 \(MeFeedbackDiagnostics.registeredAt(at))"
    }

    /// 등록 요청. 진행 중이면 한 번만 줄 세운다(연달아 온 사건이 요청을 쌓지 않게).
    package func requestDeviceRegistration(_ reason: DeviceRegistrationReason) {
        guard isSignedIn else { return }
        if registrationTask != nil {
            // 로그인·토큰 변경은 스로틀을 무시해야 하므로 더 강한 이유가 이긴다.
            if registrationQueued == nil || reason != .foreground { registrationQueued = reason }
            return
        }
        registrationTask = Task { [weak self] in
            await self?.performDeviceRegistration(reason)
            guard let self else { return }
            self.registrationTask = nil
            if let queued = self.registrationQueued {
                self.registrationQueued = nil
                self.requestDeviceRegistration(queued)
            }
        }
    }

    /// 테스트가 기다릴 수 있게 진행 중 등록을 돌려준다.
    package var pendingDeviceRegistration: Task<Void, Never>? { registrationTask }

    private func registrationSignature(userID: String) -> String {
        [userID, String(appInfo.build), appInfo.version, apnsToken ?? "-", appInfo.apnsEnvironment ?? "-"].joined(separator: "|")
    }

    private func performDeviceRegistration(_ reason: DeviceRegistrationReason) async {
        guard let current = session else { return }
        let defaults = storage.defaults
        let signature = registrationSignature(userID: current.userID)
        let now = clock.now()
        // 스로틀은 알림 종류 설정을 이미 알 때만 건다 — 설정은 이 응답으로만 오므로, 1시간 안에 재실행한 프로세스가
        // 건너뛰면 나 탭 토글이 최대 1시간 잠긴다(e2e 결함 1). 프로세스당 한 번 더 보내는 비용뿐이다.
        if reason == .foreground,
           pushPrefs != nil,
           defaults.string(forKey: AingSharedKeys.deviceRegisteredSignature) == signature,
           let last = defaults.object(forKey: AingSharedKeys.deviceRegisteredAt) as? Date,
           now.timeIntervalSince(last) < Self.deviceRegistrationThrottleSeconds,
           now >= last {
            return
        }
        let startGeneration = generation
        let token = apnsToken
        let env = appInfo.apnsEnvironment
        do {
            let response = try await withMobileSessionRetry { [service, installationID, appInfo] session in
                try await service.registerDevice(
                    accessToken: session.accessToken,
                    installationID: installationID,
                    appBuild: appInfo.build,
                    appVersion: appInfo.version,
                    apnsToken: token,
                    apnsEnvironment: env
                )
            }
            guard startGeneration == generation else { return }
            // 〔A45 · 계약 앱 몫 4〕 `unauthorized` + `reason`(다른 기기에서 뺌 · 로그인 줄 없음) → 보통 로그아웃 길. reason 이 없거나 모르면 지금처럼 조용히.
            if let end = SignedInDeviceWire.sessionEnd(response) {
                endSessionByServer(end, generation: startGeneration)
                return
            }
            if response.status == "ok" {
                defaults.set(now, forKey: AingSharedKeys.deviceRegisteredAt)
                defaults.set(signature, forKey: AingSharedKeys.deviceRegisteredSignature)
                if let prefs = response.pushPrefs { pushPrefs = prefs }
                await describeDeviceIfChanged(generation: startGeneration)
            }
        } catch {
            // 함수가 없는 서버·일시 실패는 조용히 — 다음 포그라운드가 다시 시도한다(스탬프를 안 찍었으므로).
        }
    }

    // MARK: - 〔A45〕 로그인한 기기 — 이름 적기 · 서버가 끝낸 로그인

    /// 운영체제가 준 이름 · 모델 · 판(앱 시작이 넣는다 — `MobileAppModel.installDeviceDescriber`). 시험 · 데모 · 위젯은 넣지 않는다 → 부르지 않음.
    @ObservationIgnored package var deviceDescriber: (@MainActor () -> SignedInDeviceDescription)?
    /// 마지막으로 서버가 받은(또는 거절한) 이름 적기 서명 — 사람 · 설치 · 세 값이 같으면 다시 보내지 않는다.
    package nonisolated static let deviceDescribedSignatureKey = "a45.deviceDescribedSignature"

    /// 등록 `ok` 뒤 — 세 값이 바뀌었을 때만 `device_describe`(못 얻은 칸은 키째 뺀다 · 셋 다 없으면 안 보냄).
    /// `ok` · `invalid` 면 서명을 남기고, `not_found` · 모름 · 망 실패면 안 남겨 다음 등록 뒤 다시. `session_ended` 면 보통 로그아웃 길.
    private func describeDeviceIfChanged(generation expected: Int) async {
        guard let describer = deviceDescriber, let current = session, expected == generation else { return }
        let description = describer()
        guard !description.isEmpty else { return }
        let signature = SignedInDeviceRules.describeSignature(userID: current.userID, installationID: installationID, description: description)
        let defaults = storage.defaults
        guard defaults.string(forKey: Self.deviceDescribedSignatureKey) != signature else { return }
        do {
            let outcome = try await withMobileSessionRetry { [service, installationID] session in
                try await service.describeDevice(accessToken: session.accessToken, installationID: installationID, description: description)
            }
            guard expected == generation else { return }
            switch outcome {
            case .saved, .invalid: defaults.set(signature, forKey: Self.deviceDescribedSignatureKey)
            case .sessionEnded: endSessionByServer(.sessionEnded, generation: expected)
            case .notFound, .unusable: break
            }
        } catch {
            // 함수가 없는 서버 · 망 실패는 조용히 — 서명을 안 남겼으니 다음 등록 뒤 다시.
        }
    }

    /// 〔A45 · 계약 앱 몫 4〕 서버가 '이 기기 로그인이 끝났다'를 말했다(`my_devices` · `device_remove` · `device_describe` 의 `session_ended`,
    /// 등록 `unauthorized` + `reason`). **보통 로그아웃 길**(정리 장부: `unregister_device` → `logout?scope=local`)로 끝내고 로그인 화면에 까닭 한 줄.
    /// 치명 만료(`expireSession`)는 기기 줄을 안 지우므로 쓰지 않는다. 응답을 기다리는 사이 세대가 바뀌었으면(로그아웃 → 다시 로그인) 새 로그인을 끝내지 않는다.
    /// 스스로 로그아웃과 같이 이메일 칸은 비운다(`endSession`). 돌려주는 작업 = 서버 정리(시험이 기다린다).
    @discardableResult
    package func endSessionByServer(_ end: DeviceSessionEnd, generation expected: Int) -> Task<Void, Never>? {
        guard expected == generation, let current = session else { return nil }
        let cleanup = MobileSignOutCleanup(
            userID: current.userID,
            accessToken: current.accessToken,
            refreshToken: current.refreshToken,
            createdAt: clock.now()
        )
        endSession(cleanup: cleanup)
        notice = SignedInDeviceRules.sessionEndNotice(end)
        return settleSignOutCleanup()
    }

    /// 알림 설정 저장(나 탭 → PushCoordinator 공개 API 가 부른다). 성공하면 새 설정.
    package func savePushPrefs(_ prefs: PushPrefs) async throws -> PushPrefs? {
        let startGeneration = generation
        let response = try await withMobileSessionRetry { [service, installationID] session in
            try await service.setPushPrefs(accessToken: session.accessToken, installationID: installationID, prefs: prefs)
        }
        guard startGeneration == generation else { return nil }
        if response.status == "ok", let saved = response.pushPrefs {
            pushPrefs = saved
            return saved
        }
        return nil
    }

    // MARK: - 로그아웃 서버 정리(장부)

    /// 장부에 못 한 정리가 남아 있는가(키체인을 읽는다 — 진단·테스트).
    package var hasPendingSignOutCleanup: Bool { !MobileSignOutCleanupLedger.load(vault).isEmpty }

    /// 진행 중인 정리(테스트가 기다린다).
    package var pendingSignOutCleanup: Task<Void, Never>? { cleanupTask }

    /// 장부를 갚는다. 이미 돌고 있으면 한 바퀴 더 돌게 표시하고 그 작업을 돌려준다(직렬 — 같은 refresh token 을 두 번 쓰지 않는다).
    /// 장부가 비었으면 아무 요청도 만들지 않고 nil.
    @discardableResult
    package func settleSignOutCleanup() -> Task<Void, Never>? {
        if let running = cleanupTask {
            cleanupRerunRequested = true
            return running
        }
        guard hasPendingSignOutCleanup else { return nil }
        let task = Task { [weak self] in
            guard let self else { return }
            var finished = true
            repeat {
                self.cleanupRerunRequested = false
                finished = await self.settleCleanupPass()
            } while finished && self.cleanupRerunRequested
            self.cleanupTask = nil
        }
        cleanupTask = task
        return task
    }

    /// 장부 한 바퀴. 일시 실패를 만나면 거기서 멈추고 false(오프라인이면 나머지도 어차피 실패한다).
    private func settleCleanupPass() async -> Bool {
        let now = clock.now()
        MobileSignOutCleanupLedger.update(vault) { entries in
            entries.removeAll { now.timeIntervalSince($0.createdAt) > MobileSignOutCleanupLedger.maxAgeSeconds }
        }
        for entry in MobileSignOutCleanupLedger.load(vault) {
            switch await settle(entry) {
            case .settled:
                MobileSignOutCleanupLedger.update(vault) { $0.removeAll { $0.id == entry.id } }
            case .retryLater(let updated):
                MobileSignOutCleanupLedger.update(vault) { entries in
                    if let index = entries.firstIndex(where: { $0.id == updated.id }) { entries[index] = updated }
                }
                return false
            }
        }
        return true
    }

    /// 정리 한 건: unregister_device(이 설치) → logout?scope=local. 401 은 한 번 갱신해 다시, 일시 실패는 나중에.
    private func settle(_ start: MobileSignOutCleanup) async -> MobileSignOutCleanupOutcome {
        var entry = start
        var refreshed = false

        // 같은 계정으로 다시 로그인해 있으면 이 설치의 기기 행은 **새 세션의 것**이다 — 지우지 않고 옛 세션만 끊는다.
        if !entry.deviceUnregistered, isSignedIn, session?.userID == entry.userID {
            entry.deviceUnregistered = true
        }

        unregister: while !entry.deviceUnregistered {
            do {
                _ = try await service.unregisterDevice(accessToken: entry.accessToken, installationID: installationID)
                entry.deviceUnregistered = true
                // 이 요청이 떠 있는 사이 같은 계정으로 다시 로그인해 행을 새로 올렸을 수 있다 — 방금 지웠으니 다시 올린다.
                if isSignedIn, session?.userID == entry.userID {
                    requestDeviceRegistration(.signIn)
                }
            } catch {
                switch await cleanupStep(after: error, entry: &entry, refreshed: &refreshed) {
                case .retry: continue unregister
                case .later: return .retryLater(entry)
                case .giveUp: return .settled
                case .skip: entry.deviceUnregistered = true
                }
            }
        }

        while true {
            do {
                try await service.logoutLocalScope(accessToken: entry.accessToken)
                return .settled
            } catch {
                switch await cleanupStep(after: error, entry: &entry, refreshed: &refreshed) {
                case .retry: continue
                case .later: return .retryLater(entry)
                case .giveUp, .skip: return .settled
                }
            }
        }
    }

    private enum CleanupStep { case retry, later, giveUp, skip }

    /// 정리 실패의 처분.
    /// - 네트워크 · 5xx · 429 · 취소 → later(장부에 남긴다)
    /// - 401(만료) → 붙잡아 둔 refresh token 으로 **한 번** 갱신해 retry. 회전한 토큰은 곧바로 장부에 쓴다(여기서 앱이 죽어도 옛 토큰을
    ///   다시 쓰지 않게). 갱신이 치명(invalid_grant — 서버에서 이미 끝난 세션)이거나 이미 한 번 갱신했으면 giveUp(알릴 방법이 없다).
    /// - 그 밖(함수 없는 서버 404 · 400 · 403) → skip(이 단계는 할 수 없다 — 다음 단계로)
    private func cleanupStep(after error: Error, entry: inout MobileSignOutCleanup, refreshed: inout Bool) async -> CleanupStep {
        guard AuthErrorRules.classify(error) == .fatal else { return .later }
        guard (error as? SupabaseWorkServiceError) == .sessionExpired else { return .skip }
        guard !refreshed, let refreshToken = entry.refreshToken else { return .giveUp }
        refreshed = true
        do {
            let fresh = try await service.refreshSession(refreshToken: refreshToken)
            entry.accessToken = fresh.accessToken
            entry.refreshToken = fresh.refreshToken
            let rotated = entry
            MobileSignOutCleanupLedger.update(vault) { entries in
                if let index = entries.firstIndex(where: { $0.id == rotated.id }) { entries[index] = rotated }
            }
            return .retry
        } catch {
            return AuthErrorRules.classify(error) == .fatal ? .giveUp : .later
        }
    }

    // MARK: - 프로필 · 서버 문(1.0.20)

    /// 내 소속을 읽어 프로필을 채운다(읽기만). 실패는 조용히 — 앞 값을 그대로 두고 nil.
    ///
    /// 〔1.0.20 · 계약 판 1 §3-2 · §13-6 A·B〕 `team_mine` 을 먼저 묻고(두 모드 같은 모양), **legacy 동안만** 함수 없음 · `not_enabled` 이면
    /// 옛 길(memberships 끼워 읽기)로 한 번 접는다 — group 모드에서는 옛 길을 부르지 않는다(안드로이드 `SessionStore.loadMyGroups` 와 같은 규칙).
    /// 겹치면: `joinsRunning` 이면 도는 읽기의 답을 같이 받고, 아니면(가입 · 나가기 뒤처럼 바뀐 값이 필요할 때) 도는 읽기 뒤에 한 번 더 읽는다.
    @discardableResult
    package func refreshProfile(joinsRunning: Bool = false) async -> GroupList? {
        await startProfileRefresh(joinsRunning: joinsRunning)?.value
    }

    /// `refreshProfile` 의 동기 입구 — 도는 읽기에 합류했는지 새로 띄웠는지가 부르는 순간 정해진다(그룹 연결이 같은 읽기를 두 번 비추지 않게 센다).
    @discardableResult
    package func startProfileRefresh(joinsRunning: Bool = false) -> Task<GroupList?, Never>? {
        guard session != nil else { return nil }
        if let running = pendingProfileRefresh {
            if !joinsRunning { profileQueued = true }
            return running
        }
        profileSerial += 1
        let serial = profileSerial
        let task = Task { [weak self] () -> GroupList? in
            guard let self else { return nil }
            var last: GroupList?
            repeat {
                self.profileQueued = false
                if let list = await self.loadProfileOnce() { last = list }
            } while self.profileQueued && self.profileSerial == serial
            if self.profileSerial == serial { self.pendingProfileRefresh = nil }
            return last
        }
        pendingProfileRefresh = task
        return task
    }

    private func loadProfileOnce() async -> GroupList? {
        guard let current = session else { return nil }
        let startGeneration = generation
        let list = try? await loadMyGroups()
        guard startGeneration == generation, session?.userID == current.userID, let list else { return nil }
        var next = profile ?? MobileProfile(userID: current.userID, email: storedEmail)
        // 프로필 팀 칸 = 처음 든 그룹(legacy 면 지금 팀 하나). 빈 칸은 옛 길(`membership(from:)`)과 같은 기본값 — 판 9 와 갈리지 않게.
        let first = list.groups.first
        next.teamID = first?.teamId
        next.teamName = first.map { $0.name ?? "팀" }
        next.teamGoalHours = first.map { $0.weeklyGoalHours ?? TeamWeeklyGoal.defaultGoalHours }
        next.teamRole = first.map { $0.role?.rawValue ?? "member" }
        profile = next
        groupList = list
        onGroupsLoaded?(list)
        return list
    }

    /// 합본 한 번: team_mine → (legacy 에서만) 옛 길. nil = 이번엔 모름.
    private func loadMyGroups() async throws -> GroupList? {
        let mine = try await withMobileSessionRetry { [service] session in
            try await service.fetchGroups(accessToken: session.accessToken)
        }
        if let mine, mine.status?.isOK == true { return mine }
        let isGroupMode = bootstrap?.resolvedMode.isGroup == true
        guard !isGroupMode, mine == nil || mine?.status == .notEnabled else { return nil }
        let membership = try await withMobileSessionRetry { [service] session in
            try await service.fetchOwnMembership(accessToken: session.accessToken, userID: session.userID)
        }
        guard let membership else { return GroupList(status: .ok, mode: .legacy, teams: []) }
        var row = GroupSummary(teamId: membership.teamID, name: membership.teamName, role: GroupRole(rawValue: membership.role),
                               weeklyGoalHours: membership.goalHours)
        row.memberCap = nil
        return GroupList(status: .ok, mode: .legacy, teams: [row])
    }

    /// 이 계정의 서버 문(`app_bootstrap(p_platform, p_build, p_version)`)을 묻는다(계약 §3-1 · §7-2 — 로그인 직후 · 앞으로 올 때 · 5분 · `app_config`).
    ///
    /// - 판 번호는 **앱 정보**(`appInfo`)에서 싣는다 — 서비스의 `clientIdentity`(시험 실행이면 nil 이라 부르지 않는다)와 달리 늘 있다.
    ///   그래서 시험 · 세션 골든에서도 같은 바이트가 나가고, 안드로이드 `SessionStore` 와 같은 요청이 된다.
    /// - 겹치면: `joinsRunning`(로그인 · 앞으로 올 때 · 5분)이면 도는 바퀴에 합류, 아니면(`app_config` 신호 — 바뀐 뒤의 값이 필요) 도는 바퀴 뒤에 한 바퀴 더.
    /// - 함수 없음(G01 전) · 실패는 아무것도 바꾸지 않는다(마지막 답 유지 — group→legacy 깜박임 없음). 늦은 답(로그아웃 · 계정 바뀜)은 버린다.
    @discardableResult
    package func refreshBootstrap(joinsRunning: Bool = true) -> Task<AppBootstrap?, Never>? {
        guard session != nil else { return nil }
        if let running = pendingBootstrap {
            if !joinsRunning { bootstrapQueued = true }
            return running
        }
        bootstrapSerial += 1
        let serial = bootstrapSerial
        let task = Task { [weak self] () -> AppBootstrap? in
            guard let self else { return nil }
            var last: AppBootstrap?
            repeat {
                self.bootstrapQueued = false
                if let boot = await self.fetchBootstrapOnce() { last = boot }
            } while self.bootstrapQueued && self.bootstrapSerial == serial
            if self.bootstrapSerial == serial { self.pendingBootstrap = nil }
            return last
        }
        pendingBootstrap = task
        return task
    }

    private func fetchBootstrapOnce() async -> AppBootstrap? {
        guard let current = session else { return nil }
        let startGeneration = generation
        let identity = AingClientIdentity(platform: .ios, build: appInfo.build, version: appInfo.version)
        let fetched = try? await withMobileSessionRetry { [service] session in
            try await service.fetchAppBootstrap(accessToken: session.accessToken, identity: identity)
        }
        guard startGeneration == generation, session?.userID == current.userID, let boot = fetched else { return nil }
        bootstrap = boot
        onBootstrap?(boot)
        return boot
    }

    /// 로그아웃 · 만료: 이 계정의 서버 문 · 그룹 목록을 잊고 도는 읽기를 놓는다(늦은 답은 세대 가드가 버린다 · 꼬리는 판 번호로 막는다).
    private func forgetAccountReads() {
        deletionProviders = nil
        bootstrapSerial += 1
        profileSerial += 1
        pendingBootstrap = nil
        pendingProfileRefresh = nil
        bootstrapQueued = false
        profileQueued = false
        bootstrap = nil
        groupList = nil
        gateSerial += 1
        pendingServerGateCheck = nil
        gateQueued = false
        gateQueuedRelease = false
        gateQueuedMayUnblock = false
        isRecheckingServerGate = false
    }

    // MARK: - 서버 문 다시 확인 · 옛 판 막기(1.0.20 · 명세 15 · 계약 §7-2 · §7-3 A · 공용 층 `UpdateGate`)

    /// 서버 문을 다시 묻는 까닭. 로그인 직후는 실행이 방금 client_release 를 거쳤으므로 app_bootstrap 만 묻는다.
    package enum ServerGateRecheck: Sendable {
        case signedIn, foreground, periodic, appConfig, updateRequired, manual
    }

    /// 서버 문을 다시 묻는다: `client_release`(anon — 로그인 직후는 빼고) + 세션이 있으면 `app_bootstrap` → 막기 판정.
    /// 부르는 때(계약 §7-2): 로그인 직후 · 앞으로 올 때 · 앞에 있는 동안 5분마다(그룹 연결의 박자) · `app_config` 신호 · 426 직후 · 막기 화면 [다시 확인].
    /// - 실행 중(.launching)에는 부르지 않는다 — 실행이 같은 일을 한다.
    /// - 겹치면 하나로: 도는 중이면 뒤따르는 한 바퀴로 합친다.
    /// - 426 직후 바퀴는 막기를 풀지도 걸쇠를 비우지도 않는다(app_bootstrap 만 통과하는 서버에서 막기 ↔ 풀기가 쉬지 않고 돌지 않게).
    /// - 실패 · 함수 없음은 아무것도 바꾸지 않는다(모르면 막지 않는다 — 걸쇠가 서 있으면 그대로 막는다).
    @discardableResult
    package func recheckServerGate(_ reason: ServerGateRecheck) -> Task<Void, Never>? {
        guard phase != .launching else { return nil }
        let wantsRelease = reason != .signedIn
        let mayUnblock = reason != .updateRequired
        if reason == .manual { isRecheckingServerGate = true }
        if let running = pendingServerGateCheck {
            gateQueued = true
            gateQueuedRelease = gateQueuedRelease || wantsRelease
            gateQueuedMayUnblock = gateQueuedMayUnblock || mayUnblock
            return running
        }
        // 첫 바퀴의 부트 읽기는 지금 띄운다(도는 것이 있으면 합류 — `pendingBootstrap` 이 이 순간 선다: 시험 · 세션 골든이 기다린다).
        let firstBoot = session != nil ? refreshBootstrap(joinsRunning: reason != .appConfig) : nil
        gateSerial += 1
        let serial = gateSerial
        let task = Task { [weak self] in
            guard let self else { return }
            var includeRelease = wantsRelease
            var unblocks = mayUnblock
            var boot = firstBoot
            repeat {
                // 이 일이 돌기 시작하기 전에 줄 선 요청(로그인 바퀴를 띄운 같은 메인 차례에 앞으로 옴 · [다시 확인] 등)은 이 바퀴에 합친다.
                // 그냥 지우면 그 요청의 판 정보 묻기가 사라진다(12-07 — 바쁜 전체 시험에서 앞으로 옴의 client_release 가 0번).
                includeRelease = includeRelease || self.gateQueuedRelease
                unblocks = unblocks || self.gateQueuedMayUnblock
                self.gateQueued = false
                self.gateQueuedRelease = false
                self.gateQueuedMayUnblock = false
                await self.serverGateRound(includeRelease: includeRelease, mayUnblock: unblocks, boot: boot)
                includeRelease = self.gateQueuedRelease
                unblocks = self.gateQueuedMayUnblock
                boot = self.gateQueued && self.session != nil ? self.refreshBootstrap(joinsRunning: false) : nil
            } while self.gateQueued && self.gateSerial == serial
            if self.gateSerial == serial {
                self.pendingServerGateCheck = nil
                self.isRecheckingServerGate = false
            }
        }
        pendingServerGateCheck = task
        return task
    }

    private func serverGateRound(includeRelease: Bool, mayUnblock: Bool, boot: Task<AppBootstrap?, Never>?) async {
        let startGeneration = generation
        if includeRelease {
            let release = try? await service.fetchClientRelease()
            guard startGeneration == generation else { return }
            if let release {
                latestBuild = release.latestBuild
                lastRelease = release
                releaseSocialLogin = release.socialLoginEnabled
            }
        }
        let answered = await boot?.value
        guard startGeneration == generation else { return }
        // 허용 경로가 아닌 app_bootstrap 이 ok 로 왔다 — 서버가 더는 거절하지 않는다(공용 층 `loadBootstrap` 과 같은 규칙). 426 직후 바퀴는 비우지 않는다.
        if mayUnblock, answered?.status == .ok { service.updateRequiredLatch.clear() }
        switch updateGateDecision() {
        case .blocked(let block):
            enterUpdateBlock(block)
        case .open:
            if mayUnblock, case .needsUpdate = phase { await leaveUpdateBlock(startGeneration: startGeneration) }
        }
    }

    /// 막기 판정 한 번(세 기기 같은 순수 함수). 빌드를 모르면(0 이하) 판 비교로는 막지 않는다.
    private func updateGateDecision() -> UpdateGateDecision {
        UpdateGate.decide(myBuild: appInfo.build > 0 ? appInfo.build : nil, release: lastRelease, bootstrap: bootstrap,
                          refusal: service.updateRequiredLatch.snapshot)
    }

    /// 426 을 받았다(`withMobileSessionRetry`). 곧바로 막고, 판 정보를 다시 읽는다(이 바퀴는 풀지 않는다). 이미 거절로 막혀 있으면 그대로.
    private func didReceiveUpdateRequired() {
        guard phase != .launching else { return }
        if case .needsUpdate = phase, updateMessage != nil { return }
        if case .blocked(let block) = updateGateDecision() { enterUpdateBlock(block) }
        recheckServerGate(.updateRequired)
    }

    /// 막기로 간다 — **로그아웃이 아니다**(세션 · 키체인 · 푸시 토큰 · 폰 근무는 그대로). 로그인 상태에서 왔으면 앱 모델에 알린다.
    private func enterUpdateBlock(_ block: UpdateBlock) {
        let wasSignedIn = phase == .signedIn
        updateMessage = block.reason == .serverRefused ? (block.serverMessage ?? UpdateGate.defaultMessage(for: .ios)) : nil
        let next = MobileSessionPhase.needsUpdate(minBuild: block.minBuild ?? 0)
        if phase != next { phase = next }
        if wasSignedIn { onUpdateBlocked?() }
    }

    /// 다시 확인이 통과했다 — 세션이 있으면 그대로 로그인 상태로(앱 모델이 실시간 · 스토어를 다시 깨운다), 없으면(막힌 실행) 키체인 복원부터.
    private func leaveUpdateBlock(startGeneration: Int) async {
        updateMessage = nil
        if session != nil {
            enterSignedIn(checksServerGate: false)
        } else {
            phase = .launching
            await restoreAndEnter(startGeneration: startGeneration)
        }
    }

    // MARK: - 저장

    package var storedEmail: String? { storage.defaults.string(forKey: AingSharedKeys.email) }

    private func enterSignedIn(registrationReason: DeviceRegistrationReason = .foreground, checksServerGate: Bool = true) {
        guard let current = session else { return }
        if profile?.userID != current.userID {
            profile = MobileProfile(userID: current.userID, email: storedEmail)
        }
        notice = nil
        signedInViaForm = registrationReason == .signIn
        phase = .signedIn
        onSignedIn?()
        requestDeviceRegistration(registrationReason)
        // 소속 읽기(team_mine → legacy 면 옛 길)와 〔1.0.20〕 이 계정의 서버 문(app_bootstrap)을 함께 띄운다(계약 §3-1 · §13-6).
        // client_release 는 실행이 방금 거쳤다. 앱 모델이 위 `onSignedIn` 에서 깨운 그룹 연결도 같은 읽기에 합류한다(두 번 나가지 않는다).
        startProfileRefresh(joinsRunning: true)
        if checksServerGate { recheckServerGate(.signedIn) } else { refreshBootstrap() }
    }

    /// 〔C03 2차 · 12-18〕 회전 write 가 access 에서만 실패하고(갱신·정리 삭제 함께 거절 → 오염, 또는 정리 삭제로 비었다) refresh 는 써졌으면
    /// 금고에 맞는 refresh 가 있다 — access 가 없다고 버리면 멀쩡한 사람이 다시 로그인해야 한다. 이미 만료된 자리표시
    /// (`SupabaseSession.expiredAccessTokenPlaceholder`)로 세우면 `restoreAndEnter` 의 실행 갱신(만료 임박이면 먼저 갱신)이 그 refresh 로
    /// 새 토큰을 받고, 그 성공한 write 가 오염 표식도 지운다. refresh 도 없으면(로그아웃 · 둘 다 오염) 그대로 nil(로그인 화면)이다.
    /// 폰에는 defaults 토큰 사본이 없다 — 오염된 access 는 금고 read 가 이미 nil 로 감춘다(맥의 defaults 폴백 막기와 같은 몫).
    private func restoredSession() -> SupabaseSession? {
        guard let userID = storage.defaults.string(forKey: AingSharedKeys.userID), !userID.isEmpty else { return nil }
        let refresh = vault.read(AingKeychain.refreshTokenKey)
        guard let access = SupabaseSession.restoredAccessToken(
            stored: vault.read(AingKeychain.accessTokenKey), refreshToken: refresh
        ) else { return nil }
        return SupabaseSession(accessToken: access, refreshToken: refresh, userID: userID)
    }

    private func persist(_ session: SupabaseSession) {
        vault.write(session.accessToken, key: AingKeychain.accessTokenKey)
        if let refresh = session.refreshToken {
            vault.write(refresh, key: AingKeychain.refreshTokenKey)
        } else {
            vault.delete(AingKeychain.refreshTokenKey)
        }
        storage.defaults.set(session.userID, forKey: AingSharedKeys.userID)
    }

    /// 키체인 토큰 · 공용 suite 의 사용자 키 · 위젯 스냅샷을 지우고 위젯을 새로 그리게 한다.
    /// 할 일 파일(`todos.<uid>.json`)은 남긴다 — 사용자별 파일이고 아직 못 올린 변경이 들어 있을 수 있다(맥과 같은 관용).
    /// 위젯은 userID 키가 없으면 할 일을 그리지 않는다.
    private func clearLocalUserData() {
        vault.delete(AingKeychain.accessTokenKey)
        vault.delete(AingKeychain.refreshTokenKey)
        for key in AingSharedKeys.userScopedKeys {
            storage.defaults.removeObject(forKey: key)
        }
        WidgetSnapshotCodec.remove(at: storage.widgetSnapshotURL)
        reloadWidgetTimelines()
    }
}

/// 계정 삭제 한 번의 결과. 문장은 여기 없다(나 탭 `MeText.deleteAccountFailure` 가 고른다).
package enum MobileAccountDeletionOutcome: Equatable, Sendable {
    /// 서버가 지웠고 이 기기도 비웠다(로그인 화면).
    case deleted
    /// 지우지 않았다 — 로그인 상태 그대로.
    case failed(MobileAccountDeletionFailure)
}

/// 계정 삭제가 멈춘 이유(어느 단계에서 · 왜). 원문 서버 예외는 싣지 않는다.
package enum MobileAccountDeletionFailure: Equatable, Sendable {
    /// 로그인 상태가 아니다(그 사이 로그아웃·치명 만료).
    case notSignedIn
    /// 이미 한 번 도는 중(재탭).
    case alreadyRunning
    case passwordRequired
    /// 재인증에 쓸 이메일이 없다(있을 수 없는 상태지만 — 없으면 지어내지 않는다).
    case emailUnknown
    /// 재인증 거절 — 비밀번호가 틀렸다. RPC 는 나가지 않았다.
    case wrongPassword
    /// 재인증이 다른 이유로 거절됐다(맥과 같은 문장 — `AuthErrorRules.message`). RPC 는 나가지 않았다.
    case reauthRejected(String)
    /// 네트워크 · 5xx · 429 · 취소.
    case network
    /// 서버에 `delete_my_account` 가 아직 없다(앱이 db push 보다 먼저 나간 창).
    case serverNotReady
    /// 서버가 거절했다(그 밖의 4xx).
    case rejected
    /// 〔1.0.20〕 구글 · 애플로만 든 계정에 비밀번호 길로 들어왔다(화면은 재로그인 길로). 요청은 나가지 않았다.
    case socialReauthRequired
    /// 〔1.0.20〕 재로그인 창을 닫았다(아무것도 지우지 않았다).
    case socialReauthCancelled
    /// 〔1.0.20〕 재로그인이 다른 사람이었다(그 세션만 닫았다 · 방금 생긴 빈 계정이면 서버에 지워 달라 했다).
    case socialAccountMismatch
    /// 〔1.0.20〕 비밀번호 재인증이 지금 계정과 다른 계정이었다(재인증 세션만 닫았다 — 어느 계정도 지우지 않았다).
    case accountMismatch
}

/// 〔1.0.20〕 계정 삭제 전 본인 확인 길.
package enum MobileAccountDeletionMethod: Equatable, Sendable {
    /// 비밀번호 다시 입력(이메일 계정 · 모를 때).
    case password
    /// 그 공급자로 다시 로그인(구글 · 애플로만 든 계정). `revokesApple` = 애플이 이어져 있어 삭제 때 애플 연결도 끊는다.
    case social(SocialProvider, revokesApple: Bool)
}

/// 세션 화면 문구. 맥과 뜻이 같은 것은 코어 `AuthErrorRules` 의 문장을 그대로 쓴다.
package enum MobileSessionText {
    package static let missingCredentials = "이메일과 비밀번호를 입력해 주세요"
    package static let signInFailed = "로그인 실패"
    package static let signInAgain = "다시 로그인 필요"
    /// 탭 공용 연결 안내와 같은 문장(`MobileLoadText.checkConnection` — 통합에서 "네트워크를…"·"연결을…" 두 갈래를 하나로).
    package static let network = MobileLoadText.checkConnection
    /// 로그인 화면 맨 아래 두 길(w16 — 예전엔 "가입은 맥 앱에서 해요 / 재설정은 맥 앱에서" 두 줄이었다. 맥이 없는 사용자가 생긴다).
    package static let signUpPrompt = "계정이 없나요?"
    package static let signUpAction = "가입하기"
    package static let forgotPassword = "비밀번호를 잊었어요"
    package static let updateTitle = "새 버전이 필요해요"
    package static let updateBody = "이 버전은 더 이상 서버와 맞지 않아요. App Store 에서 최신 버전으로 업데이트해 주세요."
    package static let updateButton = "App Store 열기"
    /// 막기 화면 작은 단추(명세 15 ◇ — 서버가 되돌렸을 때 다시 켜지 않고 풀려나는 길).
    package static let updateRecheck = "다시 확인"

    /// 이 앱의 App Store 번호. **글자로 다시 적지 않는다** — 출처는 `CheckCore` 의 `CheckAppLinks` 한 곳이고
    /// 여기는 그 별명이다(맥 공지 카드·설정 QR 도 같은 곳을 쓴다). 두 곳에 적히면 스토어 주소 규칙이 바뀌는 날
    /// 한쪽만 고쳐진다 — `V0340AppNoticeTests.theAppStoreAddressAndIDLiveInCheckAppLinksOnly` 가 그걸 잡는다.
    package static let appStoreID = CheckAppLinks.iosAppStoreID

    /// 업데이트 화면의 목적지.
    ///
    /// ★ **예전엔 `itms-beta://`(TestFlight) 였고, 그것이 막다른 길이었다.** TestFlight 만 있던 시절엔 맞았지만
    ///   1.0 이 App Store 에 공개된 뒤로는 **스토어로 받은 사람이 다수**이고 그들에겐 TestFlight 가 없다 —
    ///   그 스킴은 처리할 앱이 없으면 시스템이 **아무것도 하지 않아서**, 서버 최소 빌드를 올리는 순간
    ///   버튼을 눌러도 화면이 그대로인 자리에 갇힌다(`docs/appstore.md` 결함 6).
    ///
    /// ★ **`itms-apps://` 가 아니라 `https://` 다.** 둘 다 App Store 앱을 열지만, 이 버튼의 결함이 애초에
    ///   "아무 일도 안 일어난다"였다. https 는 유니버설 링크라 App Store 앱이 열리고, 기기 제한 등으로 못 열려도
    ///   최소한 Safari 가 그 페이지를 보여 준다 — **무반응으로 되돌아갈 갈래가 없다.**
    ///
    /// ★ **지역 코드를 넣지 않는다.** 애플이 보는 사람 지역 스토어로 보낸다(실측: 이 맥에서 `/us/` 로 리다이렉트).
    ///   판매 지역이 175개라 `/kr/` 로 박으면 해외 사용자가 엉뚱한 지역 페이지를 본다.
    /// 주소도 `CheckAppLinks` 에서 온다(위 별명과 같은 이유). 위의 세 ★ 판단은 그 파일의 주석과 한 벌이다.
    package static let appStoreURL = CheckAppLinks.iosAppStore
}

extension SupabaseWorkServiceError {
    /// 서버 문지기가 이 판을 거절했다(426 · `AING_UPDATE_REQUIRED`) — 세션 스토어가 막기 화면으로 간다(로그아웃하지 않음).
    var isUpdateRequired: Bool {
        if case .updateRequired = self { return true }
        return false
    }
}
