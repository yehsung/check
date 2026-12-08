import Foundation

// MARK: - A45 '로그인한 기기' 목록 · 원격으로 빼기(12-08 · 대표 #d_hcXXBBWI5Dn7 "지금 하기" · 운영 #d_z4QSuTzlzLFN
//         "지금 운영에 넣기 (기기 이름은 기기에 설정된 이름 그대로)")
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/A45-signed-in-devices-contract.md`(검토 반영판) · 화면 · 글은 안드로이드 판 14
// (`android-v14-a45-done.md`). **맥 · 아이폰이 같이 쓰는 몫은 전부 이 파일에 있다**: 경로 · 본문 · 응답 · 판정(`SignedInDeviceRules`) ·
// 글(`SignedInDeviceText`) · 등록 응답의 '이 기기 로그인이 끝났다' 읽기. 스위치 없음 — 새 RPC 셋은 지금 운영에서 된다.
//
// ── 지키는 것 ──
// ① 디코더는 `convertFromSnakeCase` — 응답 모델은 낙타 표기.
// ② `device_describe` 는 **못 얻은 칸을 키째 뺀다**(서버 기본값 null — 빈 글자도 null 로 덮어쓴다). 값을 지어내지 않는다
//    (메모 device-identity-must-not-be-invented).
// ③ 이 목록은 `client_devices` 만 본다 — 맥의 근무 기기 · 토큰 집계 기기 · AI 리밋 기기 고르개와 다른 것이다. 섞지 않는다.
// ④ 404 · PGRST202(되돌린 서버)는 던진다 — 호출부가 `ServerCapability.isMissingFunction` 으로 '로그인한 기기' 메뉴를 숨긴다.

package enum SignedInDeviceWire {
    package static let myDevicesPath = "/rest/v1/rpc/my_devices"
    package static let removePath = "/rest/v1/rpc/device_remove"
    package static let describePath = "/rest/v1/rpc/device_describe"
    /// 이 기기의 등록 줄을 지운다(로그아웃 · 서버가 '이 기기 로그인이 끝났다'고 할 때). 폰은 CheckMobileKit 에 같은 호출이 따로 있다.
    package static let releasePath = "/rest/v1/rpc/unregister_device"

    /// 이름 · 모델 상한(코드포인트), 운영체제 판 상한.
    package static let nameMax = 64
    package static let modelMax = 64
    package static let osVersionMax = 32
}

// MARK: - 본문

/// `my_devices(p_installation_id)` · `unregister_device(p_installation_id)` 본문.
package struct DeviceInstallationRequest: Encodable, Equatable, Sendable {
    package let pInstallationId: String

    package init(installationID: String) {
        pInstallationId = installationID
    }
}

/// `device_remove(p_device_id, p_installation_id)` 본문.
package struct DeviceRemoveRequest: Encodable, Equatable, Sendable {
    package let pDeviceId: String
    package let pInstallationId: String

    package init(deviceID: String, installationID: String) {
        pDeviceId = deviceID
        pInstallationId = installationID
    }
}

/// `device_describe(p_installation_id, p_device_name, p_device_model, p_os_version)` 본문 — 값이 없는 칸은 **키째 뺀다**(②).
package struct DeviceDescribeRequest: Encodable, Equatable, Sendable {
    package let pInstallationId: String
    package let pDeviceName: String?
    package let pDeviceModel: String?
    package let pOsVersion: String?

    package init(installationID: String, description: SignedInDeviceDescription) {
        pInstallationId = installationID
        pDeviceName = description.name
        pDeviceModel = description.model
        pOsVersion = description.osVersion
    }

    private enum CodingKeys: String, CodingKey {
        case pInstallationId, pDeviceName, pDeviceModel, pOsVersion
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pInstallationId, forKey: .pInstallationId)
        try container.encodeIfPresent(pDeviceName, forKey: .pDeviceName)
        try container.encodeIfPresent(pDeviceModel, forKey: .pDeviceModel)
        try container.encodeIfPresent(pOsVersion, forKey: .pOsVersion)
    }
}

// MARK: - 응답

package struct MyDevicesResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let devices: [SignedInDeviceRow]?
}

/// `devices[]` 한 줄 — 계약의 열둘뿐이다(설치 id · 세션 id · 토큰은 나가지 않는다).
package struct SignedInDeviceRow: Decodable, Equatable, Sendable {
    package let deviceId: String?
    package let platform: String?
    package let deviceName: String?
    package let deviceModel: String?
    package let osVersion: String?
    package let appVersion: String?
    package let appBuild: Int?
    package let lastSeenAt: String?
    package let registeredAt: String?
    package let isCurrent: Bool?
    package let pushOn: Bool?
    package let login: String?
}

package struct DeviceRemoveResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let deviceId: String?
    package let pushStopped: Bool?
    package let signOut: String?
}

package struct DeviceDescribeResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let deviceName: String?
    package let deviceModel: String?
    package let osVersion: String?
}

package struct DeviceReleaseResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let removed: Bool?
}

// MARK: - 값

package enum SignedInDevicePlatform: String, Equatable, Sendable {
    case ios
    case android
    case macos
    case windows
    /// 모르는 종류(나중에 늘 수 있다) — '기기'로 접어 보인다.
    case unknown

    package init(raw: String?) {
        self = raw.flatMap(SignedInDevicePlatform.init(rawValue:)) ?? .unknown
    }

    /// 모니터 모양 아이콘(맥 · 윈도우), 아니면 폰 모양.
    package var isComputer: Bool { self == .macos || self == .windows }
}

package enum SignedInDeviceLogin: String, Equatable, Sendable {
    case active
    case ended
    case unknown

    package init(raw: String?) {
        self = raw.flatMap(SignedInDeviceLogin.init(rawValue:)) ?? .unknown
    }
}

/// 목록의 기기 하나.
package struct SignedInDevice: Identifiable, Equatable, Sendable {
    package let id: String
    package let platform: SignedInDevicePlatform
    package let name: String?
    package let model: String?
    package let osVersion: String?
    package let appVersion: String?
    package let appBuild: Int?
    package let lastSeenAt: Date?
    package let registeredAt: Date?
    package let isCurrent: Bool
    package let pushOn: Bool
    package let login: SignedInDeviceLogin

    package init(id: String, platform: SignedInDevicePlatform, name: String? = nil, model: String? = nil, osVersion: String? = nil,
                 appVersion: String? = nil, appBuild: Int? = nil, lastSeenAt: Date? = nil, registeredAt: Date? = nil,
                 isCurrent: Bool = false, pushOn: Bool = false, login: SignedInDeviceLogin = .unknown) {
        self.id = id
        self.platform = platform
        self.name = name
        self.model = model
        self.osVersion = osVersion
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.lastSeenAt = lastSeenAt
        self.registeredAt = registeredAt
        self.isCurrent = isCurrent
        self.pushOn = pushOn
        self.login = login
    }
}

/// 운영체제가 준 기기 값(다듬은 뒤). 못 얻은 칸은 nil.
package struct SignedInDeviceDescription: Equatable, Sendable {
    package let name: String?
    package let model: String?
    package let osVersion: String?

    /// 날 값을 다듬어 담는다(`SignedInDeviceRules.sanitized`).
    package init(rawName: String?, rawModel: String?, rawOSVersion: String?) {
        name = SignedInDeviceRules.sanitized(rawName, max: SignedInDeviceWire.nameMax)
        model = SignedInDeviceRules.sanitized(rawModel, max: SignedInDeviceWire.modelMax)
        osVersion = SignedInDeviceRules.sanitized(rawOSVersion, max: SignedInDeviceWire.osVersionMax)
    }

    /// 보낼 값이 하나도 없나.
    package var isEmpty: Bool { name == nil && model == nil && osVersion == nil }
}

/// 빼기 뒤 그 기기 로그인이 어떻게 됐나(`sign_out`).
package enum DeviceSignOut: Equatable, Sendable {
    case ended
    case already
    /// 옛 앱 줄이라 세션을 몰랐다 — 모르는 값도 이리로 접는다.
    case onNextOpen

    package init(raw: String?) {
        switch raw {
        case "ended": self = .ended
        case "already": self = .already
        default: self = .onNextOpen
        }
    }
}

/// 이 기기의 로그인이 서버 쪽에서 끝났다 — 보통 로그아웃 길(`unregister_device` → `logout?scope=local`)로 끝낸다(계약 앱 몫 4).
package enum DeviceSessionEnd: Equatable, Sendable {
    /// 다른 기기에서 이 기기를 뺐다(등록 `reason: device_removed`).
    case deviceRemoved
    /// 이 기기의 로그인이 이미 끝났다(새 RPC 셋의 `session_ended` · 등록 `reason: session_ended`).
    case sessionEnded
}

package enum MyDevicesFetch: Equatable, Sendable {
    case loaded([SignedInDevice])
    case sessionEnded
    /// 로그인 없음 · 모르는 status — 목록을 바꾸지 않는다.
    case unusable
}

package enum DeviceRemoveOutcome: Equatable, Sendable {
    case removed(DeviceSignOut)
    /// 지금 이 기기다 — 서버는 아무것도 안 했다(낡은 목록일 때만 — 목록 다시 읽기).
    case isCurrent
    case notFound
    case sessionEnded
    /// invalid · unauthorized · 모르는 값.
    case failed
}

package enum DeviceDescribeOutcome: Equatable, Sendable {
    /// 저장됨 — 서명을 남긴다.
    case saved
    /// 거절(길이 · 제어 글자) — 같은 값을 다시 보내지 않게 서명을 남긴다.
    case invalid
    /// 이 설치의 등록 줄이 없다 — 서명을 남기지 않는다(다음 등록 뒤 다시).
    case notFound
    case sessionEnded
    /// 로그인 없음 · 모르는 값 — 서명을 남기지 않는다.
    case unusable
}

// MARK: - 응답 → 값

extension SignedInDeviceWire {
    package static func device(_ row: SignedInDeviceRow, parseDate: (String) -> Date?) -> SignedInDevice? {
        guard let id = row.deviceId?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else { return nil }
        return SignedInDevice(
            id: id,
            platform: SignedInDevicePlatform(raw: row.platform),
            name: nonEmpty(row.deviceName),
            model: nonEmpty(row.deviceModel),
            osVersion: nonEmpty(row.osVersion),
            appVersion: nonEmpty(row.appVersion),
            appBuild: row.appBuild,
            lastSeenAt: row.lastSeenAt.flatMap(parseDate),
            registeredAt: row.registeredAt.flatMap(parseDate),
            isCurrent: row.isCurrent ?? false,
            pushOn: row.pushOn ?? false,
            login: SignedInDeviceLogin(raw: row.login)
        )
    }

    package static func fetch(_ response: MyDevicesResponse, parseDate: (String) -> Date?) -> MyDevicesFetch {
        switch response.status {
        case "ok": return .loaded((response.devices ?? []).compactMap { device($0, parseDate: parseDate) })
        case "session_ended": return .sessionEnded
        default: return .unusable
        }
    }

    package static func outcome(_ response: DeviceRemoveResponse) -> DeviceRemoveOutcome {
        switch response.status {
        case "ok": return .removed(DeviceSignOut(raw: response.signOut))
        case "is_current": return .isCurrent
        case "not_found": return .notFound
        case "session_ended": return .sessionEnded
        default: return .failed
        }
    }

    package static func outcome(_ response: DeviceDescribeResponse) -> DeviceDescribeOutcome {
        switch response.status {
        case "ok": return .saved
        case "invalid": return .invalid
        case "not_found": return .notFound
        case "session_ended": return .sessionEnded
        default: return .unusable
        }
    }

    /// 등록(`register_device` · `register_device_fcm`) 응답이 '이 기기 로그인이 끝났다'를 말하나.
    /// `unauthorized` 인데 `reason` 이 없거나 모르는 값이면 nil — 지금(옛 판)처럼 조용히 둔다.
    package static func sessionEnd(_ response: RegisterDeviceResponse) -> DeviceSessionEnd? {
        guard response.status == "unauthorized" else { return nil }
        switch response.reason {
        case "device_removed": return .deviceRemoved
        case "session_ended": return .sessionEnded
        default: return nil
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

// MARK: - 판정(세 기기 같은 표 — 안드로이드 `SignedInDeviceRules`)

package enum SignedInDeviceRules {
    /// 표시 칩(차례 고정).
    package enum Chip: Equatable, Sendable {
        case thisDevice
        case pushOn
        case loggedOut
    }

    /// 차례: `is_current` 줄이 맨 앞(많아야 하나), 나머지는 서버 차례(마지막 접속 최근 순). id 없는 줄은 이미 버렸다.
    package static func ordered(_ devices: [SignedInDevice]) -> [SignedInDevice] {
        guard let index = devices.firstIndex(where: \.isCurrent) else { return devices }
        var rest = devices
        let current = rest.remove(at: index)
        return [current] + rest
    }

    /// 줄 제목 — 이름, 없으면 종류 이름(아이폰인데 모델이 `iPad` 로 시작하면 아이패드).
    package static func title(_ device: SignedInDevice) -> String {
        if let name = device.name { return name }
        return kindName(device.platform, model: device.model)
    }

    package static func kindName(_ platform: SignedInDevicePlatform, model: String?) -> String {
        switch platform {
        case .ios: return model?.hasPrefix("iPad") == true ? "아이패드" : "아이폰"
        case .android: return "안드로이드 폰"
        case .macos: return "맥"
        case .windows: return "윈도우 PC"
        case .unknown: return "기기"
        }
    }

    /// 첫 줄 `모델 · 앱 판`(빈 칸은 뺀다). 둘 다 없으면 nil.
    package static func detailLine(_ device: SignedInDevice) -> String? {
        let parts = [device.model, device.appVersion.map { "앱 \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 둘째 줄 `마지막 접속 3시간 전`. 시각이 없으면 줄째 없다.
    package static func lastSeenLine(_ device: SignedInDevice, now: Date) -> String? {
        device.lastSeenAt.map { "마지막 접속 \(age($0, now: now))" }
    }

    /// '방금 · N분 전 · N시간 전 · N일 전'(제보 화면과 같은 눈금).
    package static func age(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(seconds / 60)분 전" }
        if seconds < 86_400 { return "\(seconds / 3600)시간 전" }
        return "\(seconds / 86_400)일 전"
    }

    package static func chips(_ device: SignedInDevice) -> [Chip] {
        var chips: [Chip] = []
        if device.isCurrent { chips.append(.thisDevice) }
        if device.pushOn { chips.append(.pushOn) }
        if device.login == .ended { chips.append(.loggedOut) }
        return chips
    }

    /// 빼기 확인 본문 — 맥이면 한 줄을 더한다.
    package static func confirmBody(_ device: SignedInDevice) -> String {
        device.platform == .macos
            ? SignedInDeviceText.confirmBody + "\n" + SignedInDeviceText.confirmMacLine
            : SignedInDeviceText.confirmBody
    }

    package static func removedNotice(_ signOut: DeviceSignOut) -> String {
        switch signOut {
        case .ended: return "뺐어요. 알림은 바로 멈췄고, 그 기기는 길어도 1시간 안에 로그아웃돼요."
        case .already: return "목록에서 지웠어요. 그 기기가 아직 로그인돼 있었다면 다음에 앱을 열 때 로그아웃돼요."
        case .onNextOpen: return "뺐어요. 알림은 바로 멈췄고, 그 기기는 앱을 다시 열 때 로그아웃돼요."
        }
    }

    package static func sessionEndNotice(_ end: DeviceSessionEnd) -> String {
        switch end {
        case .deviceRemoved: return "다른 기기에서 이 기기를 뺐어요"
        case .sessionEnded: return "로그인이 끝났어요. 다시 로그인해 주세요."
        }
    }

    /// 보낼 값 다듬기: 제어 글자(줄바꿈 · 탭)는 빈칸으로 · 앞뒤 공백 걷기 · 상한(**코드포인트**)을 넘으면 앞에서 자름 · 비면 nil.
    package static func sanitized(_ raw: String?, max: Int) -> String? {
        guard let raw else { return nil }
        let replaced = String(String.UnicodeScalarView(raw.unicodeScalars.map {
            CharacterSet.controlCharacters.contains($0) ? " " : $0
        }))
        let trimmed = replaced.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cut = String(String.UnicodeScalarView(trimmed.unicodeScalars.prefix(max)))
        let final = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        return final.isEmpty ? nil : final
    }

    /// 이름 적기 서명 — 사람 · 설치 · 세 값이 같으면 다시 보내지 않는다.
    package static func describeSignature(userID: String, installationID: String, description: SignedInDeviceDescription) -> String {
        [userID, installationID, description.name ?? "", description.model ?? "", description.osVersion ?? ""]
            .joined(separator: "\u{1F}")
    }

    /// 운영체제 판을 `15.2` 꼴로(패치가 0 이면 뺀다).
    package static func osVersionText(major: Int, minor: Int, patch: Int) -> String {
        patch == 0 ? "\(major).\(minor)" : "\(major).\(minor).\(patch)"
    }
}

// MARK: - 글(세 기기 같은 글 — 안드로이드 판 14)

package enum SignedInDeviceText {
    package static let menuTitle = "로그인한 기기"
    package static func count(_ n: Int) -> String { "\(n)대" }
    package static let header = "빼면 그 기기로 가는 알림이 바로 멈추고, 그 기기는 로그아웃돼요."
    package static let thisDevice = "이 기기"
    package static let pushOn = "알림 받음"
    package static let loggedOut = "로그아웃됨"
    package static let remove = "빼기"
    package static let signOut = "로그아웃"
    package static let cancel = "취소"
    package static let confirmTitle = "이 기기를 뺄까요?"
    package static let confirmBody = "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요."
    package static let confirmMacLine = "그 맥이 근무 중이어도 로그아웃돼요."
    package static let notFound = "이미 빠진 기기예요. 목록을 새로 불러왔어요."
    package static let failed = "기기를 빼지 못했어요. 잠시 뒤 다시 해 주세요."
}

// MARK: - 서비스

extension SupabaseWorkService {
    /// 내 기기 목록. 이 기기 설치 id 를 **꼭** 보낸다(‘이 기기’ 판정).
    package func fetchMyDevices(accessToken: String, installationID: String) async throws -> MyDevicesFetch {
        let data = try await send(
            path: SignedInDeviceWire.myDevicesPath,
            method: "POST",
            body: DeviceInstallationRequest(installationID: installationID),
            accessToken: accessToken,
            prefer: nil
        )
        return SignedInDeviceWire.fetch(try decoder.decode(MyDevicesResponse.self, from: data)) { parseDate($0) }
    }

    /// 다른 기기를 원격으로 뺀다.
    package func removeDevice(accessToken: String, deviceID: String, installationID: String) async throws -> DeviceRemoveOutcome {
        let data = try await send(
            path: SignedInDeviceWire.removePath,
            method: "POST",
            body: DeviceRemoveRequest(deviceID: deviceID, installationID: installationID),
            accessToken: accessToken,
            prefer: nil
        )
        return SignedInDeviceWire.outcome(try decoder.decode(DeviceRemoveResponse.self, from: data))
    }

    /// 운영체제가 준 기기 이름 · 모델 · 판을 적는다(등록 `ok` 뒤 · 값이 바뀌었을 때만).
    package func describeDevice(accessToken: String, installationID: String,
                                description: SignedInDeviceDescription) async throws -> DeviceDescribeOutcome {
        let data = try await send(
            path: SignedInDeviceWire.describePath,
            method: "POST",
            body: DeviceDescribeRequest(installationID: installationID, description: description),
            accessToken: accessToken,
            prefer: nil
        )
        return SignedInDeviceWire.outcome(try decoder.decode(DeviceDescribeResponse.self, from: data))
    }

    /// 이 기기의 등록 줄을 지운다(로그아웃 길 — 결과 · 실패는 호출부가 버린다).
    package func releaseDeviceRegistration(accessToken: String, installationID: String) async throws -> DeviceReleaseResponse {
        let data = try await send(
            path: SignedInDeviceWire.releasePath,
            method: "POST",
            body: DeviceInstallationRequest(installationID: installationID),
            accessToken: accessToken,
            prefer: nil
        )
        return (try? decoder.decode(DeviceReleaseResponse.self, from: data)) ?? DeviceReleaseResponse(status: nil, removed: nil)
    }
}
