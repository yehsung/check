import CheckCore
import CheckMobileShared
import Foundation

/// 프로필 편집: 사진(`storage` 업로드 + `profiles.avatar_url` PATCH — 코어 `uploadAvatar`) · 별명(`set_display_name`, 12자 · 7일 쿨타임).
///
/// 맥은 성공 뒤 `refreshTeamStatus()` 를 부르는데 그 반영 경로가 근무 세션 쓰기(R2)로 이어진다 — 폰은 머리만 서버 응답으로 바꾼다.
extension MeStore {
    package static var displayNameMaxLength: Int { CheckCoreShared.displayNameMaxLength }

    /// 편집 화면을 열 때: 지금 이름으로 입력을 채우고, 쿨타임 기준 시각을 다시 읽는다.
    package func profileDidAppear() {
        isProfileVisible = true
        if displayNameDraft.isEmpty, let displayName { displayNameDraft = displayName }
        refreshDisplayNameLockNotice()
        // 상태메시지 입력은 받아 둔 값으로 채운다(아직 모르면 GET 이 도착할 때 채운다 — loadStatusMessage).
        if statusMessageDraft.isEmpty, let statusMessage { statusMessageDraft = statusMessage }
        guard context.session.isSignedIn else { return }
        launch { [weak self] in await self?.loadDisplayNameCooldown() }
        launch { [weak self] in await self?.loadStatusMessage() }
    }

    package func profileDidDisappear() {
        isProfileVisible = false
        displayNameDraft = ""
        if !isUpdatingDisplayName {
            displayNameNotice = nil
            isDisplayNameNoticeError = false
        }
        if !isUploadingAvatar, !isRemovingAvatar {
            avatarNotice = nil
            isAvatarNoticeError = false
            isAvatarNoticeWarning = false
        }
        statusMessageDraft = ""
        if !isUpdatingStatusMessage {
            statusMessageNotice = nil
            isStatusMessageNoticeError = false
        }
    }

    package func loadDisplayNameCooldown() async {
        guard context.session.isSignedIn else { return }
        let serial = nextSerial("nameCooldown")
        let generation = context.generation
        let service = context.service
        let nameStamp = writeStamp(Self.displayNameWriteKey)
        // 컬럼이 없는 서버·네트워크 실패는 조용히(맥과 같다 — 서버가 set_display_name 에서 어차피 거른다).
        guard case .success(let changedAt) = await attempt({ session in
            try await service.fetchDisplayNameChangedAt(accessToken: session.accessToken, userID: session.userID)
        }) else { return }
        // 저장 중에 도착했거나(결과가 곧 덮는다) · 이 GET 이 떠 있는 사이 별명 저장이 성공했으면(옛 기준 시각이라 방금 생긴 잠금을 푼다) 버린다.
        guard generation == context.generation, isCurrent("nameCooldown", serial), !isUpdatingDisplayName,
              writeStamp(Self.displayNameWriteKey) == nameStamp else { return }
        displayNameChangedAt = changedAt
        displayNameAvailableAt = changedAt.map { MeText.displayNameUnlockDate(changedAt: $0) }
        refreshDisplayNameLockNotice()
    }

    /// 지금 별명을 바꿀 수 없는가(쿨타임).
    package var isDisplayNameLocked: Bool {
        guard let availableAt = displayNameAvailableAt else { return false }
        return context.clock.now() < availableAt
    }

    package var displayNameDraftLength: Int { MeText.displayNameLength(displayNameDraft) }

    /// 저장 버튼을 살릴 조건: 잠기지 않았고, 비지 않았고, 상한 이하이고, 지금 이름과 다르다.
    package var canSaveDisplayName: Bool {
        let name = MeText.normalizedDisplayName(displayNameDraft)
        return !isUpdatingDisplayName && !isDisplayNameLocked && !name.isEmpty
            && name.unicodeScalars.count <= Self.displayNameMaxLength && name != displayName
    }

    private func refreshDisplayNameLockNotice() {
        if isDisplayNameLocked, let availableAt = displayNameAvailableAt {
            // 잠겨 있으면 여는 그 자리에서 언제 가능한지 말한다(버튼만 죽이면 왜 못 누르는지 모른다 — 맥 beginEditingDisplayName).
            displayNameNotice = MeText.displayNameCooldownMessage(availableAt: availableAt)
            isDisplayNameNoticeError = false
        }
    }

    /// 별명 저장(맥 `updateDisplayName` 과 같은 사전 검증·결과 문구). 성공이면 true.
    @discardableResult
    package func saveDisplayName() async -> Bool {
        guard context.session.isSignedIn, !isUpdatingDisplayName else { return false }
        let name = MeText.normalizedDisplayName(displayNameDraft)
        guard !name.isEmpty else {
            displayNameNotice = MeText.displayNameEmpty
            isDisplayNameNoticeError = true
            return false
        }
        guard name.unicodeScalars.count <= Self.displayNameMaxLength else {
            displayNameNotice = MeText.displayNameTooLong(Self.displayNameMaxLength)
            isDisplayNameNoticeError = true
            return false
        }
        isUpdatingDisplayName = true
        let generation = context.generation
        defer { if generation == context.generation { isUpdatingDisplayName = false } }
        let service = context.service
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.setDisplayName(accessToken: session.accessToken, name: name)
            }
            guard generation == context.generation else { return false }
            switch DisplayNameChangeOutcome(response: response) {
            case .ok(let applied):
                let stored = applied.isEmpty ? name : applied
                // 떠 있던 머리·쿨타임 GET 은 저장 전 값이다 — 도착해도 이 이름·잠금을 덮지 않게 표를 올린다(rankme-verify R3).
                noteLocalWrite(Self.displayNameWriteKey)
                displayName = stored
                displayNameDraft = stored
                let now = context.clock.now()
                displayNameChangedAt = now
                displayNameAvailableAt = MeText.displayNameUnlockDate(changedAt: now)
                displayNameNotice = MeText.displayNameSaved
                isDisplayNameNoticeError = false
                return true
            case .unchanged:
                displayNameNotice = nil
                isDisplayNameNoticeError = false
                return true
            case .taken:
                displayNameNotice = MeText.displayNameTaken
                isDisplayNameNoticeError = true
                return false
            case .cooldown(let retryAfterSeconds):
                let availableAt = context.clock.now().addingTimeInterval(TimeInterval(retryAfterSeconds))
                displayNameAvailableAt = availableAt
                displayNameNotice = MeText.displayNameCooldownMessage(availableAt: availableAt)
                isDisplayNameNoticeError = false // 쿨타임은 오류가 아니라 상태다.
                return false
            case .tooLong(let maxLength):
                displayNameNotice = MeText.displayNameTooLong(maxLength)
                isDisplayNameNoticeError = true
                return false
            case .empty:
                displayNameNotice = MeText.displayNameEmpty
                isDisplayNameNoticeError = true
                return false
            case .invalid:
                displayNameNotice = MeText.displayNameInvalid
                isDisplayNameNoticeError = true
                return false
            }
        } catch {
            guard generation == context.generation else { return false }
            if AuthErrorRules.classify(error) == .cancelled { return false }
            displayNameNotice = MeText.displayNameNetwork
            isDisplayNameNoticeError = true
            return false
        }
    }

    /// 사진 올리기. `imageData` 는 PhotosPicker 가 준 원본 — 여기서 256px JPEG 로 줄인다(메인 액터 밖).
    package func uploadAvatar(imageData: Data) async {
        guard context.session.isSignedIn, !isUploadingAvatar, !isRemovingAvatar else { return }
        isUploadingAvatar = true
        avatarNotice = nil
        isAvatarNoticeError = false
        isAvatarNoticeWarning = false
        let generation = context.generation
        defer { if generation == context.generation { isUploadingAvatar = false } }
        let jpeg = await Task.detached(priority: .userInitiated) { MeAvatarImage.jpegData(from: imageData) }.value
        guard generation == context.generation else { return }
        guard let jpeg else {
            avatarNotice = MeText.avatarUnreadable
            isAvatarNoticeError = true
            return
        }
        let service = context.service
        // 〔1.0.23 · #d_G2p8Dz9grPbf〕 서버 문 `features.avatar_folder` 가 열렸으면 새 경로(`avatars/<uid 소문자>/<무작위>.jpg`) — 12-01 켜는 날부터
        // 옛 `<uid>.jpg` 쓰기 정책이 없어 옛 길은 막힌다. legacy 서버에서만 새 경로 403 을 옛 길로 한 번 접는다(안드로이드 판 10 과 같다).
        let gates = GroupGates(bootstrap: context.session.bootstrap)
        do {
            let url = try await context.withMobileSessionRetry { session in
                if gates.avatarFolder {
                    return try await service.uploadFolderAvatar(accessToken: session.accessToken, userID: session.userID, imageData: jpeg,
                                                                legacyFallbackOn403: !gates.isGroupMode)
                }
                return try await service.uploadAvatar(accessToken: session.accessToken, userID: session.userID, imageData: jpeg)
            }
            guard generation == context.generation else { return }
            // 떠 있던 머리 GET 은 업로드 전 사진 URL(캐시버스터 없음)이다 — 도착해도 덮지 않게(rankme-verify R5).
            noteLocalWrite(Self.avatarWriteKey)
            avatarURL = URL(string: url)
            avatarNotice = MeText.avatarSaved
            isAvatarNoticeError = false
        } catch {
            guard generation == context.generation else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            avatarNotice = AuthErrorRules.message(for: error, fallback: MeText.avatarFailed)
            isAvatarNoticeError = true
        }
    }

    /// 사진 지우기(기본 캐릭터로 되돌리기 — 맥 설정 [프로필 사진] 행과 같은 코어 `removeAvatar`). 확인은 화면이 받고 여기는 지우기만 한다.
    ///
    /// 사진 유무를 묻지 않는다: 사진이 없어도 서버가 404 를 "없다"로 읽어 성공이고, 파일만 남은 사람은 표가 비어(`avatarURL` nil) 있어도
    /// 다시 눌러야 하기 때문이다 — 유무로 막으면 "잠시 후 다시 시도해 주세요"가 거짓말이 된다.
    /// 표를 못 비웠으면 코어가 던지고 사진은 그대로다. 표를 비웠으면 파일이 남았어도 화면은 기본 캐릭터가 맞고, 안내만 경고로 말한다.
    package func removeAvatar() async {
        guard !isRemovingAvatar, !isUploadingAvatar else { return }
        avatarNotice = nil
        isAvatarNoticeError = false
        isAvatarNoticeWarning = false
        guard context.session.isSignedIn else {
            avatarNotice = AvatarRemovalText.signedOutMessage
            isAvatarNoticeError = true
            return
        }
        isRemovingAvatar = true
        let generation = context.generation
        defer { if generation == context.generation { isRemovingAvatar = false } }
        let service = context.service
        // 새 경로 서버면 지금 사진(내 폴더 파일)을 지운다 — 옛 길은 `<uid>.jpg` 만 지워 폴더 파일이 공개 주소로 남는다.
        let folder = GroupGates(bootstrap: context.session.bootstrap).avatarFolder
        do {
            let outcome = try await context.withMobileSessionRetry { session in
                folder ? try await service.removeFolderAvatar(accessToken: session.accessToken, userID: session.userID)
                       : try await service.removeAvatar(accessToken: session.accessToken, userID: session.userID)
            }
            guard generation == context.generation else { return }
            // 떠 있던 머리 GET 은 지우기 전 사진 URL 이다 — 도착해도 덮지 않게(올리기와 같은 표).
            noteLocalWrite(Self.avatarWriteKey)
            avatarURL = nil
            switch outcome {
            case .removed:
                avatarNotice = AvatarRemovalText.successMessage
            case .tableClearedFileLeft:
                avatarNotice = AvatarRemovalText.fileLeftMessage
                isAvatarNoticeWarning = true
            }
        } catch {
            guard generation == context.generation else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            avatarNotice = AvatarRemovalText.failureMessage
            isAvatarNoticeError = true
        }
    }
}
