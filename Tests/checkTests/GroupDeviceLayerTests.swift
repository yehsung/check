import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 공용 층 — 기기 등록을 CheckCore 로(계약 판 1 §3-1 `register_device(…, p_platform)` · §9 '맥 macos 도 등록').
// 지키는 것: (1) 맥은 'macos' 로 **토큰 없이** 등록한다(토큰 · 환경 키가 실리지 않는다), (2) 아이폰 전달 함수는 늘 'ios'
// (CheckMobileKitTests 의 BaseSessionTests · PushCoordinatorTests 가 세션 길로 같은 것을 잰다), (3) 알림 설정의 새 칸
// `team_chat` 은 없으면 켜짐이고, 값이 없을 때는 보낼 때 키가 빠져 지금 바이트 그대로다.

private let gdEncoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    encoder.outputFormatting = .sortedKeys
    return encoder
}()

private let gdDecoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}()

private func gdBytes<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try gdEncoder.encode(value), as: UTF8.self)
}

@Suite struct GroupDeviceLayerTests {
    @Test("등록 본문 — 맥은 토큰 · 환경 키 없음 · 토큰과 환경은 함께 싣거나 함께 뺀다")
    func registerBodies() throws {
        let mac = RegisterDeviceRequest(installationID: "i", platform: .macos, appBuild: 142, appVersion: nil, apnsToken: nil, apnsEnvironment: nil)
        #expect(try gdBytes(mac) == #"{"p_app_build":142,"p_installation_id":"i","p_platform":"macos"}"#)
        let half = RegisterDeviceRequest(installationID: "i", platform: .ios, appBuild: 36, appVersion: "1.0.20", apnsToken: "tok", apnsEnvironment: nil)
        #expect(try gdBytes(half) == #"{"p_app_build":36,"p_app_version":"1.0.20","p_installation_id":"i","p_platform":"ios"}"#,
                "환경 없이 토큰만 실렸다(서버 제약: 둘 다 null 이거나 둘 다 값)")
        let full = RegisterDeviceRequest(installationID: "i", platform: .ios, appBuild: 36, appVersion: nil, apnsToken: "tok", apnsEnvironment: "production")
        #expect(try gdBytes(full) == #"{"p_apns_env":"production","p_apns_token":"tok","p_app_build":36,"p_installation_id":"i","p_platform":"ios"}"#)
    }

    @Test("서비스 — rpc/register_device · 넘긴 플랫폼 그대로(시험 호스트의 current 가 아니다) · 응답의 알림 설정")
    func registerService() async throws {
        let host = "gd-register"
        GomokuStubProtocol.register(host: host) { _, _, _ in
            .init(body: #"{"status":"ok","device_id":"dev-1","push_prefs":{"message":true,"gomoku_invite":false,"feedback_reply":true,"team_chat":false}}"#)
        }
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon", session: GomokuStubProtocol.session(),
                                          clientIdentity: nil)
        let mac = try await service.registerDevice(accessToken: "t", installationID: "mac-1", platform: .macos, appBuild: 142,
                                                   appVersion: "0.4.0", apnsToken: nil, apnsEnvironment: nil)
        #expect(mac.deviceId == "dev-1" && mac.pushPrefs?.gomokuInvite == false && mac.pushPrefs?.isTeamChatOn == false)
        _ = try await service.registerDevice(accessToken: "t", installationID: "phone-1", platform: .ios, appBuild: 36,
                                             appVersion: nil, apnsToken: "tok", apnsEnvironment: "development")
        let calls = GomokuStubProtocol.calls(host: host, rpc: "register_device")
        #expect(calls.count == 2)
        #expect(calls[0].json["p_platform"] as? String == "macos")
        #expect(Set(calls[0].json.keys) == ["p_installation_id", "p_platform", "p_app_build", "p_app_version"], "맥 등록에 토큰 키가 실렸다")
        #expect(calls[1].json["p_platform"] as? String == "ios" && calls[1].json["p_apns_env"] as? String == "development")
    }

    @Test("알림 설정 — team_chat 없으면 켜짐 · 값이 없으면 보낼 때 키가 빠진다(지금 바이트)")
    func pushPrefsTeamChat() throws {
        let old = try gdDecoder.decode(PushPrefs.self, from: Data(#"{"message":false}"#.utf8))
        #expect(old == PushPrefs(message: false), "옛 응답 = 지금 값과 같다(새 칸 nil)")
        #expect(old.teamChat == nil && old.isTeamChatOn)
        let off = try gdDecoder.decode(PushPrefs.self, from: Data(#"{"team_chat":false}"#.utf8))
        #expect(off.teamChat == false && !off.isTeamChatOn && off.message)
        let odd = try gdDecoder.decode(PushPrefs.self, from: Data(#"{"team_chat":"yes"}"#.utf8))
        #expect(odd.teamChat == nil, "모양이 이상한 새 칸은 버리고(켜짐) 줄은 산다")
        #expect(try gdBytes(PushPrefs()) == #"{"feedback_reply":true,"gomoku_invite":true,"message":true}"#, "새 칸이 nil 인데 실렸다")
        #expect(try gdBytes(PushPrefs(teamChat: false)) == #"{"feedback_reply":true,"gomoku_invite":true,"message":true,"team_chat":false}"#)
    }

    @Test("소스: 아이폰 전달 함수는 'ios' 를 넘기고 몸통(경로)은 CheckCore 한 곳")
    func phoneForwarderPassesIOS() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let phone = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/Session/MobileDeviceService.swift"), encoding: .utf8)
        let core = try String(contentsOf: root.appendingPathComponent("Sources/CheckCore/Group/DeviceService.swift"), encoding: .utf8)
        #expect(phone.contains("platform: .ios,"), "폰 전달 함수가 'ios' 를 안 넘긴다")
        #expect(!phone.contains("\"/rest/v1/rpc/register_device\""), "폰 파일에 등록 몸통(경로)이 남았다 — 두 벌")
        #expect(core.contains("\"/rest/v1/rpc/register_device\""))
        #expect(!core.contains("app_build") && !core.contains("app_version"), "아이폰 바이너리 금지 글자(check-release-app.sh)가 리터럴로 있다")
    }
}
