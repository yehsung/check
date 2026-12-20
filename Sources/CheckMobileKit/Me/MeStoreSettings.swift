import CheckCore
import CheckMobileShared
import Foundation

/// 설정: 공개 설정 2개(`profiles` 자기 행 PATCH — token_usage_public · minigame_public) · 알림(**푸시 코디네이터 공개 API 하나** —
/// 시스템 권한 상태 · 권한 요청 · 종류별 3토글 → 직렬화된 `set_push_prefs`) · 화면 모드(기기 설정 — 서버 없음) · 팀 코드(`my_team_invite_code`) ·
/// 로그아웃(세션) · 버전.
///
/// 공개 토글은 맥과 같은 **낙관 반영 → 실패 시 원복**이다. 공개 설정 GET 에 딸려 오는 `focus_mode` 는 읽고 버린다(폰은 집중 모드를
/// 바꾸지 않는다 — R9 의 PATCH 경로가 여기에 없다).
extension MeStore {
    package func settingsDidAppear() {
        guard context.session.isSignedIn else { return }
        launch { [weak self] in await self?.loadSettings() }
        // 〔A45〕 '로그인한 기기 · N대' 메뉴 줄을 세울지 · 개수(받은 뒤에만 선다).
        launch { [weak self] in await self?.loadSignedInDevices() }
        // 〔1.0.25 · A48〕 내 주간 목표 — 아직 못 받았으면 한 번(group 모드만 · 받아 둔 값이 있으면 안 부른다).
        if let now = context.links.now { now.weeklyGoal.settingsDidAppear(teamID: now.weeklyGoalTeamID) }
        // 〔1.0.20〕 그룹 모드면 순위 공개 스위치의 지금 값(`my_account.rank` — 60초 하한). legacy 는 부르지 않는다(판 9 와 같은 호출).
        if let groups = context.links.groups, groups.isVisible { groups.needs(.rankSwitches) }
    }

    package func settingsDidDisappear() {
        settingsNotice = nil
        context.links.push?.prefsNotice = nil
    }

    /// 공개 설정 두 칸 + 팀 코드. 셋은 독립 실패다.
    ///
    /// 공개 설정은 **떠날 때 찍은 표**(`privacyReadStamp`)가 그대로일 때만 스위치에 옮긴다 — 저장 중에 도착한 응답도, 저장이 끝난 뒤
    /// 도착한 옛 응답도 방금 바꾼 스위치를 되돌리지 않는다. 실패는 칸마다 깃발로 남겨 화면이 '불러오는 중…'·죽은 스위치에 머물지 않고
    /// 원인과 [다시 시도]를 말한다(SPEC-ios §0.5 · rankme-verify 낮음 3).
    package func loadSettings() async {
        guard context.session.isSignedIn else { return }
        let serial = nextSerial("settings")
        let generation = context.generation
        let service = context.service
        isLoadingSettings = true
        tokenUsagePublicLoadFailed = false
        miniGamePublicLoadFailed = false
        inviteCodeLoadFailed = false
        centerLoadFailed = false
        defer { if isCurrent("settings", serial) { isLoadingSettings = false } }

        let tokenStamp = privacyReadStamp("token")
        let token = await attempt { session in
            try await service.fetchTokenUsageSettings(accessToken: session.accessToken, userID: session.userID)
        }
        guard generation == context.generation, isCurrent("settings", serial) else { return }
        switch token {
        case .success(let value):
            if canApplyPrivacyRead("token", stamp: tokenStamp) {
                tokenUsagePublic = value.isPublic
                tokenUsagePublicLoaded = true
            }
        case .failure(let error):
            if AuthErrorRules.classify(error) == .cancelled { return }
            tokenUsagePublicLoadFailed = true
        }

        let miniGameStamp = privacyReadStamp("minigame")
        let miniGame = await attempt { session in
            try await service.fetchMiniGamePublic(accessToken: session.accessToken, userID: session.userID)
        }
        guard generation == context.generation, isCurrent("settings", serial) else { return }
        switch miniGame {
        case .success(let value):
            if canApplyPrivacyRead("minigame", stamp: miniGameStamp) {
                // 컬럼·행이 없으면 nil → 공개로 본다(맥 fetchMiniGamePublic 주석).
                miniGamePublic = value ?? true
                miniGamePublicLoaded = true
            }
        case .failure(let error):
            if AuthErrorRules.classify(error) == .cancelled { return }
            miniGamePublicLoadFailed = true
        }

        // 〔1.0.21 · 대표 #d_5wgKMze9n56e〕 group 모드는 옛 팀 초대 코드(`my_team_invite_code` — 켠 뒤 회수)를 묻지 않는다.
        // 그때 설정의 '팀' 칸은 서지 않고(그룹 칸이 대신 — `MeSettingsView`), 초대는 그룹 화면의 초대 링크가 맡는다.
        if !context.session.serverMode.isGroup {
            let code = await attempt { session in
                try await service.fetchMyInviteCode(accessToken: session.accessToken)
            }
            guard generation == context.generation, isCurrent("settings", serial) else { return }
            switch code {
            case .success(let value):
                inviteCode = value
                inviteCodeLoaded = true
            case .failure(let error):
                if AuthErrorRules.classify(error) == .cancelled { return }
                inviteCodeLoadFailed = true
            }
        }

        // 소속 센터 행. 나 탭 머리가 이미 받았으면 묻지 않는다(머리를 건너뛰고 설정만 열리는 길 · 머리의 센터 조회가 실패한 사람을 위한 자리다).
        guard !centerLoaded else { return }
        let center = await attempt { session in
            try await service.fetchMyCenter(accessToken: session.accessToken, userID: session.userID)
        }
        guard generation == context.generation, isCurrent("settings", serial) else { return }
        switch center {
        case .success(let value):
            centerServerValue = value
            centerLoaded = true
        case .failure(let error):
            if AuthErrorRules.classify(error) == .cancelled { return }
            centerLoadFailed = true
        }
    }

    /// 소속 센터 행의 상태(코어 판정 — 맥과 한 벌). **모르는 것을 '미지정'으로 그리지 않는다.**
    package var centerRowState: CenterSettingsRowState {
        .of(loaded: centerLoaded, center: centerServerValue)
    }

    /// 센터를 아직 못 읽었고 마지막 조회가 실패했다(행 대신 실패 줄 · [다시 시도]).
    package var centerFailed: Bool {
        centerLoadFailed && !centerLoaded
    }

    /// 공개 설정을 **아직 한 번도** 못 읽었고 마지막 조회가 실패했다(스위치가 죽어 있는 이유를 말한다).
    package var privacyLoadFailed: Bool {
        (tokenUsagePublicLoadFailed && !tokenUsagePublicLoaded) || (miniGamePublicLoadFailed && !miniGamePublicLoaded)
    }

    /// 팀 코드를 아직 못 읽었고 마지막 조회가 실패했다.
    package var inviteCodeFailed: Bool {
        inviteCodeLoadFailed && !inviteCodeLoaded
    }

    /// [다시 시도] — 떠 있는 조회가 있으면 새로 내지 않는다. 누르는 즉시 '불러오는 중'으로 바꿔 연타가 요청을 겹치지 않게 한다.
    package func retrySettings() {
        guard context.session.isSignedIn, !isLoadingSettings else { return }
        isLoadingSettings = true
        launch { [weak self] in await self?.loadSettings() }
    }

    // MARK: 공개 설정

    package func setTokenUsagePublic(_ isPublic: Bool) {
        guard tokenUsagePublic != isPublic, context.session.isSignedIn else { return }
        let previous = tokenUsagePublic
        tokenUsagePublic = isPublic
        tokenUsagePublicLoaded = true
        settingsNotice = nil
        let generation = context.generation
        let service = context.service
        let serial = nextSerial("privacy.token")
        launch { [weak self] in
            guard let self else { return }
            do {
                try await self.context.withMobileSessionRetry { session in
                    try await service.updateTokenUsagePublic(accessToken: session.accessToken, userID: session.userID, isPublic: isPublic)
                }
                guard generation == self.context.generation else { return }
                self.context.links.rankings?.noteTokenUsagePublic(isPublic)
            } catch {
                guard generation == self.context.generation, self.isCurrent("privacy.token", serial) else { return }
                if AuthErrorRules.classify(error) == .cancelled { return }
                self.tokenUsagePublic = previous
                self.settingsNotice = MeText.privacySaveFailed
            }
            if self.isCurrent("privacy.token", serial) { self.savingPrivacyKeys.remove("token") }
        }
        savingPrivacyKeys.insert("token")
    }

    package func setMiniGamePublic(_ isPublic: Bool) {
        guard miniGamePublic != isPublic, context.session.isSignedIn else { return }
        let previous = miniGamePublic
        miniGamePublic = isPublic
        miniGamePublicLoaded = true
        settingsNotice = nil
        let generation = context.generation
        let service = context.service
        let serial = nextSerial("privacy.minigame")
        launch { [weak self] in
            guard let self else { return }
            do {
                try await self.context.withMobileSessionRetry { session in
                    try await service.updateMiniGamePublic(accessToken: session.accessToken, userID: session.userID, isPublic: isPublic)
                }
            } catch {
                guard generation == self.context.generation, self.isCurrent("privacy.minigame", serial) else { return }
                if AuthErrorRules.classify(error) == .cancelled { return }
                self.miniGamePublic = previous
                self.settingsNotice = MeText.privacySaveFailed
            }
            if self.isCurrent("privacy.minigame", serial) { self.savingPrivacyKeys.remove("minigame") }
        }
        savingPrivacyKeys.insert("minigame")
    }

    // MARK: 알림

    /// 알림 설정의 유일한 구현(푸시 코디네이터). 권한 상태 · 권한 요청 · 종류별 저장(직렬) · 저장 실패 문구를 모두 거기서 읽고 부른다 —
    /// 나 탭은 따로 저장하지 않는다(예전 `session.savePushPrefs` 직접 저장은 통합에서 걷어냈다). 앱 모델이 만든 뒤에만 채워진다.
    package var push: PushCoordinator? { context.links.push }

    // MARK: 화면 모드

    /// 화면 모드(기기 설정 — `context.appearance`). 계정 값이 아니라 `reset()` 이 건드리지 않고, 서버 요청도 없다.
    package var appearanceMode: MobileAppearanceMode { context.appearance.mode }

    /// 고르는 즉시 저장하고 앱 전체(모든 창)에 건다 — 재실행 없음.
    package func selectAppearance(_ mode: MobileAppearanceMode) {
        context.appearance.select(mode)
    }

    // MARK: 계정

    /// 〔1.0.27 · 9번〕 로그아웃을 물을 때 근무도 물어야 하는가 — 지금 탭이 '근무 중'이다(`MeSignOutRules`).
    package var signOutAsksAboutWork: Bool {
        #if DEBUG
        // 〔1.0.27 · 9번〕 캡처 전용(`-AingCheckDemo1027 signout`) — 설정으로 바로 들어온 데모는 근무 상태를 아직 안 읽었다.
        if context.isDemo, MobileDemoGroups.scene1027() == "signout" { return true }
        #endif
        guard let now = context.links.now else { return false }
        return MeSignOutRules.asksAboutWork(isWorkOpen: now.isMyWorkOpen)
    }

    /// 로그아웃. `endingWork` 면(〔1.0.27 · 9번〕 '근무도 끝내고 로그아웃') 지금 쓰는 근무 종료(`NowStore.clockOut`)로 서버 근무를 먼저 닫는다 —
    /// 못 닫았으면(연결 · 실패) 로그아웃하지 않고 한 줄로 알린다(근무가 열린 채 나가지 않게 — 맥 B08 이 못 보낸 기록을 버리지 않고 멈추는 것과 같은 뜻).
    package func signOut(endingWork: Bool = false) async {
        guard context.session.isSignedIn, !isSigningOut else { return }
        isSigningOut = true
        signOutNotice = nil
        if endingWork, let now = context.links.now, now.isMyWorkOpen {
            let generation = context.session.generation
            await now.clockOut()
            guard context.session.generation == generation else {
                isSigningOut = false
                return
            }
            if now.isMyWorkOpen {
                signOutNotice = MeText.signOutWorkStopFailed
                isSigningOut = false
                return
            }
        }
        // 아잉 큐브 판·방 중이면 `rummy_leave`(최대 2초)를 먼저 보낸다 — 세션을 먼저 지우면 이탈 요청이 토큰 없이 떠나 판이
        // '플레이 중'으로 남는다(맥 `signOutLeavingRummy` 와 같다). 놀던 기기는 아무것도 안 보낸다.
        let generation = context.session.generation
        await GamesRummyExit.leaveBeforeSessionEnds(context.rummy)
        // 그 2초 사이 다른 길(치명 만료)이 이미 세션을 내렸으면 두 번 내리지 않는다.
        guard context.session.generation == generation else {
            isSigningOut = false
            return
        }
        await context.session.signOut()
        // 세션이 세대를 올리며 앱 모델이 reset() 을 불렀다 — 깃발은 거기서 이미 내려갔다.
        isSigningOut = false
    }

    // MARK: 계정 삭제 (앱스토어 5.1.1(v))

    /// 〔1.0.20〕 본인 확인 길(세션 스토어가 고른다 — 비밀번호 · 구글 · 애플).
    package var accountDeletionMethod: MobileAccountDeletionMethod { context.session.accountDeletionMethod }

    /// 구글 · 애플로만 든 계정이라 비밀번호 대신 재로그인으로 지우는가(그 길이 꽂혀 있을 때만).
    package var accountDeletionIsSocial: Bool {
        guard socialReauth != nil, case .social = accountDeletionMethod else { return false }
        return true
    }

    /// 소셜 갈래의 본인 확인 줄(비밀번호 칸 자리). 비밀번호 길이면 nil.
    package var accountDeletionSocialHelp: String? {
        guard accountDeletionIsSocial, case .social(let provider, _) = accountDeletionMethod else { return nil }
        return MeText.deleteAccountSocialHelp(provider)
    }

    /// [영구 삭제] 를 누를 수 있는가 — (비밀번호 길이면) 비밀번호를 쳤고 · 도는 중이 아니고 · 로그인 상태. 화면은 이 값으로 버튼을 잠그고,
    /// `deleteAccount()` 는 같은 조건을 **다시** 본다(비활성만 두면 왜 막혔는지 말할 기회가 없다 — 맥 가입 폼과 같은 이유).
    package var canDeleteAccount: Bool {
        guard !isDeletingAccount, context.session.isSignedIn else { return false }
        return accountDeletionIsSocial || !accountDeletionPassword.isEmpty
    }

    /// 시트 ✕ 를 잠글까 — 서버에 지우기를 보내는 몇 초만. 다시 확인 창이 떠 있는 동안 · 창이 닫힌 뒤 코드를 바꾸는 동안은 풀어 둔다
    /// (누르면 `cancelAccountDeletionReauth`). 판정은 공용 층 한 곳(`AccountDeletionReauth.closeLocked` — 9물결 956374f0).
    package var accountDeletionLocksClose: Bool {
        AccountDeletionReauth.closeLocked(isDeleting: isDeletingAccount, reauthenticating: isReauthenticatingForDeletion)
    }

    /// 〔1.0.20 · 권고안 ③〕 다시 확인 창이 떠 있으면 닫는다 — 흐름은 '다시 로그인을 마치지 않아 지우지 않았어요'로 끝난다. 아니면 아무 일도 없다.
    package func cancelAccountDeletionReauth() {
        guard isReauthenticatingForDeletion else { return }
        socialReauthCancel?()
    }

    /// 시트가 열렸다 — 로그인 수단을 서버에서 다시 읽는다(`my_account.providers`). 그 전에는 토큰 값으로 이미 고른 길이 보인다.
    /// 앞서 ✕ 로 다시 확인을 그만두고 닫았으면 그 '취소' 한 줄이 늦게 남을 수 있어 새로 열 때 비운다.
    package func accountDeletionDidAppear() async {
        if !isDeletingAccount { accountDeletionNotice = nil }
        guard context.session.isSignedIn else { return }
        await context.session.loadAccountDeletionMethod()
    }

    /// 영구 삭제. 재인증 → RPC → 로컬 정리는 전부 세션 스토어(`MobileSessionStore.deleteAccount` · 구글 · 애플이면 `deleteSocialAccount`)가
    /// 한다 — 나 탭은 문구와 깃발만. 성공하면 true(세션이 세대를 올려 `reset()` 이 이미 돌았다 — 초안·깃발은 거기서 비워졌다).
    /// 실패하면 로그인 상태 그대로 + 이유 한 줄.
    @discardableResult
    package func deleteAccount() async -> Bool {
        guard context.session.isSignedIn, !isDeletingAccount else { return false }
        let outcome: MobileAccountDeletionOutcome
        if accountDeletionIsSocial, let reauth = socialReauth {
            isDeletingAccount = true
            accountDeletionNotice = nil
            outcome = await context.session.deleteSocialAccount { [weak self] provider in
                // 창이 떠 있는 동안만 ✕ 를 풀어 둔다(취소 = 지우지 않음). 창이 닫히면 서버 단계(몇 초)는 지금처럼 잠근다.
                self?.isReauthenticatingForDeletion = true
                defer { self?.isReauthenticatingForDeletion = false }
                return await reauth(provider)
            }
        } else {
            let password = accountDeletionPassword
            guard !password.isEmpty else {
                accountDeletionNotice = MeText.deleteAccountFailure(.passwordRequired)
                return false
            }
            isDeletingAccount = true
            accountDeletionNotice = nil
            outcome = await context.session.deleteAccount(password: password)
        }
        switch outcome {
        case .deleted:
            return true
        case .failed(let reason):
            isDeletingAccount = false
            accountDeletionNotice = MeText.deleteAccountFailure(reason)
            return false
        }
    }

    /// 시트가 닫혔다 — 비밀번호와 실패 문구를 비운다(도는 중이면 시트가 닫히지 않으므로 깃발은 건드릴 것이 없다).
    package func accountDeletionDidDisappear() {
        accountDeletionPassword = ""
        accountDeletionNotice = nil
    }

    package var versionLine: String {
        MeText.versionLine(version: context.appInfo.version, build: context.appInfo.build)
    }
}

/// 〔1.0.27 · 9번 · 대표 #d_io31pa62n43h〕 근무 중 로그아웃 판정(순수 — 맥 스위트가 잰다).
package enum MeSignOutRules {
    /// 근무도 물어야 하는가 — 지금 근무 중이다(어느 기기가 열었든 — 안드로이드 판 16 과 같은 문 '근무 중이 아니면 지금 확인창 그대로').
    /// 고르는 것은 사람이다: [근무는 두고 로그아웃]이면 근무는 예전처럼 그대로 남는다.
    package static func asksAboutWork(isWorkOpen: Bool) -> Bool { isWorkOpen }
}
