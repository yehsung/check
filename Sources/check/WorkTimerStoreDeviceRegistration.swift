import CheckCore
import Foundation

// MARK: - 맥 기기 등록 (그룹 개편 계약 판 1 §3-1 `register_device(…, p_platform)` 'macos' 허용 · §9 '기기 등록: 맥 macos')
//
// 새 맥도 `client_devices` 에 한 줄을 둔다 — 운영 숫자의 판 분포(§3-14, 30일) · 켜는 날 사전 확인 · 푸시 판정이 새 맥을 센다.
// 공용 함수는 CheckCore `registerDevice(…platform:…)`(Group/DeviceService)이고, 이 파일은 맥이 그것을 부르는 자리 하나다.
//
// · 부르는 때: 세션이 살아난 자리(`startStatusRefreshLoop` — 로그인 · 실행 때 저장 세션 활성화 · 가입 · 합류). 같은 사람은 이
//   실행에서 한 번이다(성공 · 옛 서버 거절 모두). 연결 실패 · 5xx · 429 만 10분이 지난 다음 기회에 다시 묻는다.
// · 토큰 없이 부른다(맥은 APNs 를 안 쓴다 — 토큰 · 환경 키가 실리지 않는다). installation id = 근무 기기 id(`deviceID`,
//   설계 정본 Q28 제안값 — 서버 칸이 uuid 라 UUID 모양이 아니면 부르지 않는다).
// · 빌드를 모르면(개발 빌드 · 시험 실행 — `service.clientIdentity == nil`) 부르지 않는다: 판 분포에 모르는 판이 섞이지 않고,
//   기존 시험의 요청 수가 흔들리지 않는다. 기기 신원이 없으면(`hasDeviceIdentity` 거짓) 부르지 않는다 — 유령 기기 행을 짓지 않는다.
// · 옛 서버: 지금 `register_device` 는 'ios' 밖의 플랫폼을 `{"status":"invalid"}` 로 돌려준다(mig 20261101100000 — 표 CHECK 에
//   닿으면 23514). 함수가 없으면 404. 셋 다 조용히 버린다 — 화면 · 문구 · 로그아웃 없음, 이 실행에서 다시 안 묻는다.
//   막힌 판(426)은 서비스가 걸쇠를 세운 뒤라 여기서는 버리기만 한다.
// · 응답의 알림 설정(push_prefs)은 쓰지 않는다 — 맥은 푸시를 안 받는다.
// · A45(12-08 계약 맥 몫): 로그아웃마다 장부를 푼다(`clearPersistedSession` — 새 로그인마다 다시 등록) · 로그아웃 때 이 줄을 지운다
//   (`signOut` 의 `unregister_device`, 장부 풀기와 짝) · 등록 응답 `unauthorized` + `reason` 이면 로그아웃 · `ok` 면 이름 적기.

/// 맥 기기 등록 장부(실행 동안만 — 저장하지 않는다. 다음 실행은 다시 한 번 등록해 `last_seen` 을 새로 한다).
struct MacDeviceRegistrationLedger {
    /// 이 실행에서 등록을 끝낸 사람(성공 · 옛 서버 거절 · 함수 없음). 같은 사람이면 다시 안 부른다.
    var settledUserID: String?
    /// 마지막 시도의 사람 · 시각 — 연결 실패 뒤 다시 묻는 하한(`macDeviceRegistrationRetrySeconds`).
    var lastAttemptUserID: String?
    var lastAttemptAt: Date = .distantPast
    /// 도는 등록(한 번에 하나).
    var task: Task<Void, Never>?
}

@MainActor
extension WorkTimerStore {
    /// 연결 실패 뒤 다시 묻기까지의 하한.
    nonisolated static let macDeviceRegistrationRetrySeconds: TimeInterval = 600

    /// 이 맥이 기기 줄을 두는 실행인가(등록 · 로그아웃 때 줄 지우기가 같은 문을 본다 — 등록하지 않는 실행은 지우지도 않는다).
    var macDeviceRegistrationInstallationID: String? {
        guard let identity = service.clientIdentity, identity.platform == .macos,
              hasDeviceIdentity, UUID(uuidString: deviceID) != nil else { return nil }
        return deviceID
    }

    /// 세션이 살아난 자리에서 부른다. 등록할 때가 아니면 아무 요청도 안 내고 nil. 반환 Task 는 시험이 끝을 기다리는 용도다.
    @discardableResult
    func registerMacDeviceIfDue(now: Date? = nil) -> Task<Void, Never>? {
        guard let userID = session?.userID, !userID.isEmpty,
              let identity = service.clientIdentity, identity.platform == .macos,
              hasDeviceIdentity, UUID(uuidString: deviceID) != nil else { return nil }
        guard macDeviceRegistration.settledUserID != userID, macDeviceRegistration.task == nil else { return nil }
        let at = now ?? clock()
        if macDeviceRegistration.lastAttemptUserID == userID,
           at.timeIntervalSince(macDeviceRegistration.lastAttemptAt) < Self.macDeviceRegistrationRetrySeconds {
            return nil
        }
        macDeviceRegistration.lastAttemptUserID = userID
        macDeviceRegistration.lastAttemptAt = at
        let generation = sessionGeneration
        let installationID = deviceID
        let version = identity.version.isEmpty ? nil : identity.version
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let settled: Bool
            var response: RegisterDeviceResponse?
            do {
                let service = self.service
                response = try await self.withSessionRetry { activeSession in
                    try await service.registerDevice(
                        accessToken: activeSession.accessToken, installationID: installationID, platform: .macos,
                        appBuild: identity.build, appVersion: version, apnsToken: nil, apnsEnvironment: nil)
                }
                // 옛 서버의 `{"status":"invalid"}`(모르는 플랫폼)도 여기다 — 다시 물어도 같은 답이라 끝낸다.
                settled = true
            } catch {
                settled = Self.macDeviceRegistrationSettles(after: error)
            }
            self.macDeviceRegistration.task = nil
            guard generation == self.sessionGeneration else { return }
            if settled { self.macDeviceRegistration.settledUserID = userID }
            guard let response else { return }
            // A45(12-08): 서버가 "이 기기 로그인이 끝났다"(다른 기기에서 뺌 · 끝난 로그인)고 하면 보통 로그아웃 길로 끝낸다.
            // reason 이 없거나 모르는 값이면 지금(옛 판)처럼 조용히 둔다.
            if let end = SignedInDeviceWire.sessionEnd(response) {
                self.endSessionByServer(end, generation: generation)
                return
            }
            // 등록이 된 뒤에만 이 맥의 이름 · 모델 · 판을 적는다(값이 바뀌었을 때만).
            if response.status == "ok" {
                await self.describeMacDeviceIfChanged(userID: userID, installationID: installationID, generation: generation)
            }
        }
        macDeviceRegistration.task = task
        return task
    }

    /// 이 오류 뒤에 이 실행에서 다시 묻지 않을 것인가. 다시 물어도 같은 답인 것(옛 서버 CHECK 23514 · 함수 없음 · 그 밖 4xx ·
    /// 막힌 판 426 · 모양이 다른 응답) = 끝. 연결 · 5xx · 429 · 취소 = 다음 기회(10분 하한).
    nonisolated static func macDeviceRegistrationSettles(after error: Error) -> Bool {
        if error is URLError || error is CancellationError { return false }
        guard let known = error as? SupabaseWorkServiceError else { return true }
        switch known {
        case .invalidResponse(let status) where status >= 500: return false
        case .rateLimited: return false
        default: return true
        }
    }
}
