import Foundation
import CheckCore
import SystemConfiguration

// MARK: - 설정 › 차단 · 계정 › 로그인한 기기 · 다른 기기 원격으로 빼기(A45 12-08 · 맥 0.4.6)
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/A45-signed-in-devices-contract.md`(검토 반영판) '앱 몫' · 안드로이드 판 14
// `android-v14-a45-done.md`. 판정 · 글은 공용 `SignedInDeviceRules` · `SignedInDeviceText`(CheckCore — 아이폰과 같은 표)다.
//
// ── 맥에서 다른 곳 ──
// · 목록을 받는 때: 설정 창에서 **차단 · 계정 칸을 열 때** 한 번(안드로이드는 설정을 열 때 — 맥 설정 창은 프로필 칸부터 열리고 줄은 이 칸에만
//   있어서, 줄이 보일 때만 묻는다) · 하위 화면을 열 때 한 번.
// · 이 기기 줄의 [로그아웃]은 팝오버 푸터의 로그아웃과 같은 길(`signOutLeavingRummy`)이다 — 맥에는 로그아웃 확인 대화상자가 없다.
// · 다른 기기 [빼기]의 확인은 줄 아래 펼침(설정 창의 다른 2단 확인과 같은 꼴 — 대화상자 창을 띄우지 않는다).
// · 설치 id = 근무 기기 id(`deviceID`, 등록과 같은 값). 기기 신원이 없거나 UUID 모양이 아니면 부르지 않는다(유령 줄을 짓지 않는다).
//
// ── 로그인이 끝났을 때(넷: 목록 · 빼기 · 이름 적기의 `session_ended`, 등록 `unauthorized` + `reason`) ──
// 보통 로그아웃 길(`signOut` — `unregister_device` → `logout?scope=local`)로 끝내고 로그인 화면에 까닭 한 줄. 응답을 받은 사이 다시
// 로그인했으면(세대가 바뀜) 새 로그인을 끝내지 않는다.

/// 이 맥의 이름 · 모델 · 판(운영체제가 준 값 그대로 — 지어내지 않는다). `Host.current()` 는 이름 풀이로 멈출 수 있어 쓰지 않는다.
enum MacDeviceDescription {
    static func current() -> SignedInDeviceDescription? {
        let name = SCDynamicStoreCopyComputerName(nil, nil) as String?
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let description = SignedInDeviceDescription(
            rawName: name,
            rawModel: hardwareModel(),
            rawOSVersion: SignedInDeviceRules.osVersionText(
                major: version.majorVersion, minor: version.minorVersion, patch: version.patchVersion
            )
        )
        return description.isEmpty ? nil : description
    }

    /// `sysctl hw.model`(예 `Mac14,2`). 못 읽으면 nil.
    static func hardwareModel() -> String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return nil }
        return String(cString: bytes)
    }
}

@MainActor
extension WorkTimerStore {
    /// 이름 적기 서명(사람 · 설치 · 세 값)을 남기는 자리.
    static let deviceDescribeSignatureKey = "check.devices.describeSignature"

    // MARK: 파생값

    /// 이 기기 설치 id(등록과 같은 근무 기기 id). 확인 못 하면 nil — 그때는 목록 · 빼기를 부르지 않는다.
    var signedInDevicesInstallationID: String? {
        guard hasDeviceIdentity, UUID(uuidString: deviceID) != nil else { return nil }
        return deviceID
    }

    /// 계정 칸에 '로그인한 기기 · N대' 줄을 세우나 — 목록을 한 번이라도 받았고 서버에 함수가 있을 때만.
    var signedInDevicesMenuShown: Bool {
        session != nil && signedInDevicesLoaded && !signedInDevicesMissing
    }

    // MARK: 받기

    func loadSignedInDevices() {
        Task { @MainActor in await performLoadSignedInDevices() }
    }

    func performLoadSignedInDevices() async {
        guard session != nil, let installationID = signedInDevicesInstallationID else { return }
        let generation = sessionGeneration
        signedInDevicesSerial += 1
        let serial = signedInDevicesSerial
        do {
            let fetch = try await withSessionRetry { activeSession in
                try await service.fetchMyDevices(accessToken: activeSession.accessToken, installationID: installationID)
            }
            guard generation == sessionGeneration, serial == signedInDevicesSerial else { return }
            switch fetch {
            case let .loaded(devices):
                let ordered = SignedInDeviceRules.ordered(devices)
                if signedInDevices != ordered { signedInDevices = ordered }
                if !signedInDevicesLoaded { signedInDevicesLoaded = true }
                if signedInDevicesMissing { signedInDevicesMissing = false }
            case .sessionEnded:
                endSessionByServer(.sessionEnded, generation: generation)
            case .unusable:
                break
            }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration, serial == signedInDevicesSerial else { return }
            // 되돌린 서버면 줄째 숨긴다. 그 밖 실패는 받은 목록을 그대로 둔다(처음이면 줄이 안 선 채로).
            if ServerCapability.isMissingFunction(error) { signedInDevicesMissing = true }
        }
    }

    // MARK: 화면

    /// 차단 · 계정 › 로그인한 기기를 연다(본문 자리 바꿈).
    func openSignedInDevicesSettings() {
        guard session != nil else { return }
        if settingsPane != .account { settingsPane = .account }
        signedInDeviceConfirmID = nil
        signedInDevicesNotice = nil
        signedInDevicesNoticeIsError = false
        showsSignedInDevicesInSettings = true
        loadSignedInDevices()
    }

    func closeSignedInDevicesSettings() {
        if showsSignedInDevicesInSettings { showsSignedInDevicesInSettings = false }
        if signedInDeviceConfirmID != nil { signedInDeviceConfirmID = nil }
        if signedInDevicesNotice != nil { signedInDevicesNotice = nil }
    }

    /// [빼기] — 줄 아래 확인을 연다(이 기기 줄에는 [빼기]가 없다).
    func askRemoveSignedInDevice(_ id: String) {
        guard signedInDeviceRemovingID == nil,
              let device = signedInDevices.first(where: { $0.id == id }), !device.isCurrent else { return }
        signedInDeviceConfirmID = id
    }

    func cancelRemoveSignedInDevice() {
        if signedInDeviceConfirmID != nil { signedInDeviceConfirmID = nil }
    }

    // MARK: 빼기

    /// 확인의 [빼기]. 한 번에 하나.
    func removeSignedInDevice(_ id: String) {
        guard session != nil, signedInDeviceRemovingID == nil, signedInDevicesInstallationID != nil else { return }
        Task { @MainActor in await performRemoveSignedInDevice(id) }
    }

    func performRemoveSignedInDevice(_ id: String) async {
        guard session != nil, signedInDeviceRemovingID == nil, let installationID = signedInDevicesInstallationID else { return }
        let generation = sessionGeneration
        signedInDeviceConfirmID = nil
        signedInDeviceRemovingID = id
        signedInDevicesNotice = nil
        defer { if generation == sessionGeneration, signedInDeviceRemovingID != nil { signedInDeviceRemovingID = nil } }
        do {
            let outcome = try await withSessionRetry { activeSession in
                try await service.removeDevice(accessToken: activeSession.accessToken, deviceID: id, installationID: installationID)
            }
            guard generation == sessionGeneration else { return }
            switch outcome {
            case let .removed(signOut):
                // 다시 읽기 답 전에 그 줄을 바로 걷는다(같은 로그인의 옛 줄은 다시 읽기가 함께 걷는다).
                signedInDevices.removeAll { $0.id == id }
                showSignedInDevicesNotice(SignedInDeviceRules.removedNotice(signOut), isError: false)
                loadSignedInDevices()
            case .notFound:
                showSignedInDevicesNotice(SignedInDeviceText.notFound, isError: false)
                loadSignedInDevices()
            case .isCurrent:
                loadSignedInDevices()
            case .sessionEnded:
                endSessionByServer(.sessionEnded, generation: generation)
            case .failed:
                showSignedInDevicesNotice(SignedInDeviceText.failed, isError: true)
            }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            if ServerCapability.isMissingFunction(error) {
                signedInDevicesMissing = true
                closeSignedInDevicesSettings()
            } else {
                showSignedInDevicesNotice(SignedInDeviceText.failed, isError: true)
            }
        }
    }

    private func showSignedInDevicesNotice(_ text: String, isError: Bool) {
        signedInDevicesNotice = text
        signedInDevicesNoticeIsError = isError
    }

    // MARK: 이름 적기(등록 `ok` 뒤)

    /// 운영체제가 준 이름 · 모델 · 판을 적는다 — **세 값이 바뀌었을 때만**(사람 · 설치 · 세 값 서명). 못 얻은 칸은 키째 뺀다.
    func describeMacDeviceIfChanged(userID: String, installationID: String, generation: Int) async {
        guard generation == sessionGeneration, let description = macDeviceDescriber(), !description.isEmpty else { return }
        let signature = SignedInDeviceRules.describeSignature(userID: userID, installationID: installationID, description: description)
        guard defaults.string(forKey: Self.deviceDescribeSignatureKey) != signature else { return }
        do {
            let outcome = try await withSessionRetry { activeSession in
                try await service.describeDevice(accessToken: activeSession.accessToken, installationID: installationID,
                                                 description: description)
            }
            guard generation == sessionGeneration else { return }
            switch outcome {
            case .saved, .invalid:
                // `invalid` 도 남긴다 — 같은 값을 다시 보내도 같은 거절이다.
                defaults.set(signature, forKey: Self.deviceDescribeSignatureKey)
            case .sessionEnded:
                endSessionByServer(.sessionEnded, generation: generation)
            case .notFound, .unusable:
                break   // 다음 등록 뒤 다시.
            }
        } catch {
            // 망 실패 · 되돌린 서버 — 조용히(다음 등록 뒤 다시).
        }
    }

    // MARK: 로그인이 끝났을 때

    /// 서버가 "이 기기 로그인이 끝났다"고 했다 — 보통 로그아웃 길로 끝내고 로그인 화면에 까닭 한 줄. 옛 세대의 말이면 아무것도 안 한다.
    func endSessionByServer(_ end: DeviceSessionEnd, generation: Int) {
        guard generation == sessionGeneration, session != nil else { return }
        signOut()
        syncMessage = SignedInDeviceRules.sessionEndNotice(end)
    }

    // MARK: 비우기

    func resetSignedInDevicesState() {
        signedInDevices = []
        signedInDevicesLoaded = false
        signedInDevicesMissing = false
        showsSignedInDevicesInSettings = false
        signedInDeviceConfirmID = nil
        signedInDeviceRemovingID = nil
        signedInDevicesNotice = nil
        signedInDevicesNoticeIsError = false
        signedInDevicesSerial += 1
    }
}
