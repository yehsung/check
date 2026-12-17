import CheckCore
import Foundation

// 〔A45 · 1.0.25〕 설정 › '로그인한 기기' · 다른 기기 원격으로 빼기 — 안드로이드 판 14 `MeStoreSignedInDevices.kt` 와 같은 규칙
// (정본 `.claude/feature-survey-1206/android/android-v14-a45-done.md` 1~3절 · 계약 `server/A45-signed-in-devices-contract.md` 앱 몫).
// 와이어 · 판정 · 글은 공용 CheckCore `SignedInDeviceWire`(맥 5688f0a3 을 그대로 가져옴).
//  - 부르기: 설정을 열 때 한 번(메뉴 줄 · 개수) · 기기 화면을 열 때 한 번 · [빼기] 확인 뒤(한 번에 하나).
//  - 메뉴는 목록을 **한 번이라도 받은 뒤에만**. 처음 받기 전 · 함수 없는 서버(404 · PGRST202)면 숨김, 받은 뒤 실패는 목록 유지.
//  - `session_ended` → 세션 스토어 `endSessionByServer`(보통 로그아웃 길 · 로그인 화면 까닭 한 줄).
extension MeStore {
    /// 설정의 '로그인한 기기' 줄이 서는가.
    package var showsSignedInDevicesMenu: Bool { signedInDevices != nil }

    /// 메뉴 오른쪽 'N대'.
    package var signedInDevicesCountText: String? { signedInDevices.map { SignedInDeviceText.count($0.count) } }

    /// 기기 화면이 열릴 때(안내는 앞 화면 것을 지운다).
    package func signedInDevicesDidAppear() {
        signedInDevicesNotice = nil
        signedInDevicesNoticeIsError = false
        launch { [weak self] in await self?.loadSignedInDevices() }
    }

    /// `my_devices(이 기기 설치 id)`. 늦게 온 옛 응답이 새 목록을 덮지 않게 차례 번호를 본다.
    package func loadSignedInDevices() async {
        guard context.session.isSignedIn else { return }
        let serial = nextSerial("signedInDevices")
        let generation = context.generation
        let service = context.service
        let installationID = context.session.installationID
        do {
            let fetch = try await context.withMobileSessionRetry { session in
                try await service.fetchMyDevices(accessToken: session.accessToken, installationID: installationID)
            }
            guard isCurrent("signedInDevices", serial), generation == context.generation else { return }
            switch fetch {
            case .loaded(let devices): signedInDevices = SignedInDeviceRules.ordered(devices)
            case .sessionEnded: context.session.endSessionByServer(.sessionEnded, generation: generation)
            case .unusable: break
            }
        } catch {
            guard isCurrent("signedInDevices", serial), generation == context.generation else { return }
            // 되돌린 서버(함수 없음)면 메뉴째 숨긴다. 그 밖의 실패는 받은 목록을 그대로 둔다(처음이면 여전히 숨김).
            if Self.isMissingDevicesFunction(error) { signedInDevices = nil }
        }
    }

    /// [빼기] 확인 뒤. 이 기기 줄 · 빼는 중이면 부르지 않는다(이 기기는 [로그아웃] — 화면이 확인을 거쳐 세션 로그아웃).
    package func removeSignedInDevice(_ device: SignedInDevice) async {
        guard context.session.isSignedIn, removingDeviceID == nil, !device.isCurrent else { return }
        let generation = context.generation
        let service = context.service
        let installationID = context.session.installationID
        removingDeviceID = device.id
        let outcome: DeviceRemoveOutcome
        do {
            outcome = try await context.withMobileSessionRetry { session in
                try await service.removeDevice(accessToken: session.accessToken, deviceID: device.id, installationID: installationID)
            }
        } catch {
            guard generation == context.generation else { return }
            removingDeviceID = nil
            if Self.isMissingDevicesFunction(error) {
                signedInDevices = nil
                return
            }
            showSignedInDevicesNotice(SignedInDeviceText.failed, isError: true)
            return
        }
        guard generation == context.generation else { return }
        removingDeviceID = nil
        switch outcome {
        case .removed(let signOut):
            // 다시 읽기 답을 기다리지 않고 그 줄을 바로 걷는다(같은 로그인의 옛 줄은 다시 읽기가 걷는다).
            signedInDevices = signedInDevices?.filter { $0.id != device.id }
            showSignedInDevicesNotice(SignedInDeviceRules.removedNotice(signOut), isError: false)
            await loadSignedInDevices()
        case .notFound:
            showSignedInDevicesNotice(SignedInDeviceText.notFound, isError: false)
            await loadSignedInDevices()
        case .isCurrent:
            await loadSignedInDevices()
        case .failed:
            showSignedInDevicesNotice(SignedInDeviceText.failed, isError: true)
        case .sessionEnded:
            context.session.endSessionByServer(.sessionEnded, generation: generation)
        }
    }

    /// 되돌린 서버(함수 없음 — 404 PGRST202 · 본문 없는 404).
    nonisolated static func isMissingDevicesFunction(_ error: any Error) -> Bool {
        (error as? SupabaseWorkServiceError).map(BlockReportRules.isMissingFunction) == true
    }

    private func showSignedInDevicesNotice(_ text: String, isError: Bool) {
        signedInDevicesNotice = text
        signedInDevicesNoticeIsError = isError
    }
}
