import Foundation
import Testing
@testable import CheckCore

// A45 '로그인한 기기' — 공용 몫(CheckCore `SignedInDeviceWire` · `SignedInDeviceRules` · `SignedInDeviceText` · 등록 응답 `reason` ·
// 새로 고침 오류 코드 둘). 맥 · 아이폰이 같이 쓴다. 정본: 계약 `A45-signed-in-devices-contract.md` · 안드로이드 `android-v14-a45-done.md`.

/// 계약 예(시험 DB 실제 응답 꼴) + 이름 없는 아이패드 · 모르는 종류 · id 없는 줄.
private let a45DevicesOK = """
{"status":"ok","devices":[
 {"device_id":"b2738650-0000-0000-0000-000000000001","platform":"ios","device_name":"iPhone","device_model":"iPhone15,2","os_version":"18.2",
  "app_version":"1.0.25","app_build":40,"last_seen_at":"2026-12-07T16:27:16.750051+00:00","registered_at":"2026-12-07T16:27:16.750051+00:00",
  "is_current":false,"push_on":true,"login":"active"},
 {"device_id":"328eabae-0000-0000-0000-000000000002","platform":"macos","device_name":null,"device_model":null,"os_version":null,
  "app_version":"0.4.6","app_build":150,"last_seen_at":"2026-12-07T15:27:16+00:00","registered_at":"2026-12-01T00:00:00+00:00",
  "is_current":true,"push_on":false,"login":"ended"},
 {"device_id":"33333333-0000-0000-0000-000000000003","platform":"ios","device_name":null,"device_model":"iPad13,1","os_version":"18.1",
  "app_version":null,"app_build":30,"last_seen_at":null,"registered_at":null,"is_current":false,"push_on":false,"login":"새값"},
 {"device_id":"44444444-0000-0000-0000-000000000004","platform":"tv","device_name":null,"device_model":null,"os_version":null,
  "app_version":null,"app_build":1,"last_seen_at":null,"registered_at":null,"is_current":false,"push_on":false,"login":"unknown"},
 {"device_id":"","platform":"ios","is_current":false,"push_on":false,"login":"active"}]}
"""

@Suite("A45 공용 — 목록 · 빼기 · 이름 적기 · 등록 까닭 · 새로 고침 오류")
struct A45SignedInDeviceCoreTests {
    @Test("목록: 계약 응답 그대로 읽기 · 모르는 종류 '기기' · 모르는 login unknown · id 없는 줄 버림 · 본문 키 하나")
    func readsDevices() async throws {
        let host = "a45-core-list.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, SignedInDeviceWire.myDevicesPath, a45DevicesOK)
        let fetch = try await ServerThreeStub.service(host).fetchMyDevices(accessToken: "t", installationID: "INSTALL-1")
        guard case let .loaded(devices) = fetch else { Issue.record("loaded 가 아니다: \(fetch)"); return }
        #expect(devices.count == 4, "id 없는 줄은 버린다")
        #expect(devices[0].platform == .ios && devices[0].name == "iPhone" && devices[0].model == "iPhone15,2")
        #expect(devices[0].appBuild == 40 && devices[0].pushOn && devices[0].login == .active)
        #expect(devices[0].lastSeenAt != nil)
        #expect(devices[1].isCurrent && devices[1].login == .ended && !devices[1].pushOn)
        #expect(devices[2].login == .unknown)
        #expect(devices[3].platform == .unknown)
        let sent = try #require(ServerThreeStub.log(host).last)
        #expect(sent.path == "/rest/v1/rpc/my_devices")
        #expect(sent.keys == ["p_installation_id"])
        #expect(sent.json?["p_installation_id"] as? String == "INSTALL-1")
    }

    @Test("목록 status 갈래 · 빼기 응답 · 이름 적기 응답 — 모르는 값은 접는다")
    func statusBranches() {
        let parse: (String) -> Date? = { _ in nil }
        #expect(SignedInDeviceWire.fetch(.init(status: "session_ended", devices: nil), parseDate: parse) == .sessionEnded)
        #expect(SignedInDeviceWire.fetch(.init(status: "unauthorized", devices: nil), parseDate: parse) == .unusable)
        #expect(SignedInDeviceWire.fetch(.init(status: "ok", devices: nil), parseDate: parse) == .loaded([]))

        func remove(_ status: String?, _ signOut: String? = nil) -> DeviceRemoveOutcome {
            SignedInDeviceWire.outcome(DeviceRemoveResponse(status: status, deviceId: "d", pushStopped: true, signOut: signOut))
        }
        #expect(remove("ok", "ended") == .removed(.ended))
        #expect(remove("ok", "already") == .removed(.already))
        #expect(remove("ok", "on_next_open") == .removed(.onNextOpen))
        #expect(remove("ok", "새값") == .removed(.onNextOpen), "모르는 sign_out 은 on_next_open 처럼")
        #expect(remove("is_current") == .isCurrent)
        #expect(remove("not_found") == .notFound)
        #expect(remove("session_ended") == .sessionEnded)
        #expect(remove("invalid") == .failed)
        #expect(remove("unauthorized") == .failed)
        #expect(remove("새값") == .failed)

        func describe(_ status: String?) -> DeviceDescribeOutcome {
            SignedInDeviceWire.outcome(DeviceDescribeResponse(status: status, deviceName: nil, deviceModel: nil, osVersion: nil))
        }
        #expect(describe("ok") == .saved)
        #expect(describe("invalid") == .invalid)
        #expect(describe("not_found") == .notFound)
        #expect(describe("session_ended") == .sessionEnded)
        #expect(describe("unauthorized") == .unusable)
    }

    @Test("빼기 · 이름 적기 본문: 키 집합 — 못 얻은 칸은 키째 빠진다")
    func requestBodies() async throws {
        let host = "a45-core-bodies.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, SignedInDeviceWire.removePath, #"{"status":"ok","device_id":"d","push_stopped":true,"sign_out":"ended"}"#)
        ServerThreeStub.reply(host, SignedInDeviceWire.describePath, #"{"status":"ok"}"#)
        let service = ServerThreeStub.service(host)
        #expect(try await service.removeDevice(accessToken: "t", deviceID: "D-1", installationID: "I-1") == .removed(.ended))
        let full = SignedInDeviceDescription(rawName: "예성의 MacBook Pro", rawModel: "Mac14,2", rawOSVersion: "15.2")
        #expect(try await service.describeDevice(accessToken: "t", installationID: "I-1", description: full) == .saved)
        let partial = SignedInDeviceDescription(rawName: "  ", rawModel: "Mac14,2", rawOSVersion: nil)
        #expect(try await service.describeDevice(accessToken: "t", installationID: "I-1", description: partial) == .saved)
        let log = ServerThreeStub.log(host)
        #expect(log.map(\.path) == ["/rest/v1/rpc/device_remove", "/rest/v1/rpc/device_describe", "/rest/v1/rpc/device_describe"])
        #expect(log[0].keys == ["p_device_id", "p_installation_id"])
        #expect(log[1].keys == ["p_device_model", "p_device_name", "p_installation_id", "p_os_version"])
        #expect(log[1].json?["p_device_name"] as? String == "예성의 MacBook Pro")
        #expect(log[2].keys == ["p_device_model", "p_installation_id"], "못 얻은 칸(빈 이름 · 판 없음)은 키째 뺀다")
    }

    @Test("등록 응답 reason: device_removed · session_ended 만 '끝났다' · 없거나 모르면 조용히(옛 판처럼)")
    func registrationReason() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        func end(_ json: String) throws -> DeviceSessionEnd? {
            SignedInDeviceWire.sessionEnd(try decoder.decode(RegisterDeviceResponse.self, from: Data(json.utf8)))
        }
        #expect(try end(#"{"status":"unauthorized","reason":"device_removed"}"#) == .deviceRemoved)
        #expect(try end(#"{"status":"unauthorized","reason":"session_ended"}"#) == .sessionEnded)
        #expect(try end(#"{"status":"unauthorized"}"#) == nil)
        #expect(try end(#"{"status":"unauthorized","reason":"새값"}"#) == nil)
        #expect(try end(#"{"status":"ok","device_id":"d","reason":"device_removed"}"#) == nil, "ok 면 reason 을 보지 않는다")
    }

    @Test("새로 고침 오류 코드 session_not_found · session_expired · refresh_token_not_found → 세션 만료(치명)")
    func refreshErrorCodes() async {
        let service = ServerThreeStub.service("a45-core-refresh.test")
        for code in ["session_not_found", "session_expired", "refresh_token_not_found"] {
            let error = await service.serviceError(statusCode: 403, data: Data(#"{"code":403,"error_code":"\#(code)","msg":"Session from session_id claim in JWT does not exist"}"#.utf8))
            #expect(error == .sessionExpired, "\(code)")
            #expect(AuthErrorRules.classify(error) == .fatal, "\(code)")
        }
        // 기준선 — 오류 코드가 다른 403 은 세션 만료가 아니다.
        let other = await service.serviceError(statusCode: 403, data: Data(#"{"code":403,"error_code":"not_admin","msg":"User not allowed"}"#.utf8))
        #expect(other != .sessionExpired)
    }
}

@Suite("A45 공용 — 화면 판정 · 다듬기 · 글")
struct A45SignedInDeviceRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("차례: 이 기기가 맨 앞 · 나머지는 서버 차례")
    func ordering() {
        let a = SignedInDevice(id: "a", platform: .ios)
        let b = SignedInDevice(id: "b", platform: .macos, isCurrent: true)
        let c = SignedInDevice(id: "c", platform: .android)
        #expect(SignedInDeviceRules.ordered([a, b, c]).map(\.id) == ["b", "a", "c"])
        #expect(SignedInDeviceRules.ordered([a, c]).map(\.id) == ["a", "c"])
    }

    @Test("제목 · 첫 줄 · 둘째 줄 · 칩 차례")
    func rowParts() {
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .ios, name: "예성의 iPhone")) == "예성의 iPhone")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .ios, model: "iPad13,1")) == "아이패드")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .ios, model: "iPhone15,2")) == "아이폰")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .android)) == "안드로이드 폰")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .macos)) == "맥")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .windows)) == "윈도우 PC")
        #expect(SignedInDeviceRules.title(SignedInDevice(id: "1", platform: .unknown)) == "기기")
        #expect(SignedInDeviceRules.detailLine(SignedInDevice(id: "1", platform: .android, model: "SM-S918N", appVersion: "1.0.0")) == "SM-S918N · 앱 1.0.0")
        #expect(SignedInDeviceRules.detailLine(SignedInDevice(id: "1", platform: .macos, appVersion: "0.4.6")) == "앱 0.4.6")
        #expect(SignedInDeviceRules.detailLine(SignedInDevice(id: "1", platform: .macos)) == nil)
        #expect(SignedInDeviceRules.lastSeenLine(SignedInDevice(id: "1", platform: .ios, lastSeenAt: now.addingTimeInterval(-3 * 3600 - 10)), now: now)
                == "마지막 접속 3시간 전")
        #expect(SignedInDeviceRules.lastSeenLine(SignedInDevice(id: "1", platform: .ios), now: now) == nil)
        #expect(SignedInDeviceRules.age(now.addingTimeInterval(-30), now: now) == "방금")
        #expect(SignedInDeviceRules.age(now.addingTimeInterval(-120), now: now) == "2분 전")
        #expect(SignedInDeviceRules.age(now.addingTimeInterval(-2 * 86_400), now: now) == "2일 전")
        let all = SignedInDevice(id: "1", platform: .ios, isCurrent: true, pushOn: true, login: .ended)
        #expect(SignedInDeviceRules.chips(all) == [.thisDevice, .pushOn, .loggedOut])
        #expect(SignedInDeviceRules.chips(SignedInDevice(id: "1", platform: .ios, login: .unknown)).isEmpty)
        #expect(SignedInDevicePlatform.macos.isComputer && SignedInDevicePlatform.windows.isComputer && !SignedInDevicePlatform.ios.isComputer)
    }

    @Test("확인 글(맥이면 한 줄 더) · 빼기 안내 셋 · 로그인 끝 안내 둘")
    func texts() {
        #expect(SignedInDeviceRules.confirmBody(SignedInDevice(id: "1", platform: .ios))
                == "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요.")
        #expect(SignedInDeviceRules.confirmBody(SignedInDevice(id: "1", platform: .macos))
                == "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요.\n그 맥이 근무 중이어도 로그아웃돼요.")
        #expect(SignedInDeviceRules.removedNotice(.ended) == "뺐어요. 알림은 바로 멈췄고, 그 기기는 길어도 1시간 안에 로그아웃돼요.")
        #expect(SignedInDeviceRules.removedNotice(.already) == "목록에서 지웠어요. 그 기기가 아직 로그인돼 있었다면 다음에 앱을 열 때 로그아웃돼요.")
        #expect(SignedInDeviceRules.removedNotice(.onNextOpen) == "뺐어요. 알림은 바로 멈췄고, 그 기기는 앱을 다시 열 때 로그아웃돼요.")
        #expect(SignedInDeviceRules.sessionEndNotice(.deviceRemoved) == "다른 기기에서 이 기기를 뺐어요")
        #expect(SignedInDeviceRules.sessionEndNotice(.sessionEnded) == "로그인이 끝났어요. 다시 로그인해 주세요.")
        #expect(SignedInDeviceText.confirmTitle == "이 기기를 뺄까요?")
        #expect(SignedInDeviceText.header == "빼면 그 기기로 가는 알림이 바로 멈추고, 그 기기는 로그아웃돼요.")
        #expect(SignedInDeviceText.notFound == "이미 빠진 기기예요. 목록을 새로 불러왔어요.")
        #expect(SignedInDeviceText.failed == "기기를 빼지 못했어요. 잠시 뒤 다시 해 주세요.")
        #expect(SignedInDeviceText.menuTitle == "로그인한 기기" && SignedInDeviceText.count(3) == "3대")
    }

    @Test("다듬기: 제어 글자는 빈칸 · 앞뒤 걷기 · 코드포인트 상한 · 비면 nil · 판 꼴 15.2")
    func sanitizing() {
        #expect(SignedInDeviceRules.sanitized("  예성\n의\t맥  ", max: 64) == "예성 의 맥")
        #expect(SignedInDeviceRules.sanitized(" \n\t ", max: 64) == nil)
        #expect(SignedInDeviceRules.sanitized(nil, max: 64) == nil)
        let emoji = String(repeating: "😀", count: 70)
        #expect(SignedInDeviceRules.sanitized(emoji, max: 64)?.unicodeScalars.count == 64, "UTF-16 이 아니라 코드포인트로 자른다")
        #expect(SignedInDeviceRules.sanitized(String(repeating: "가", count: 40), max: 32)?.count == 32)
        #expect(SignedInDeviceRules.osVersionText(major: 15, minor: 2, patch: 0) == "15.2")
        #expect(SignedInDeviceRules.osVersionText(major: 15, minor: 2, patch: 1) == "15.2.1")
        let d1 = SignedInDeviceDescription(rawName: "A", rawModel: "M", rawOSVersion: "1")
        let d2 = SignedInDeviceDescription(rawName: "A", rawModel: "M", rawOSVersion: "2")
        #expect(SignedInDeviceRules.describeSignature(userID: "u", installationID: "i", description: d1)
                != SignedInDeviceRules.describeSignature(userID: "u", installationID: "i", description: d2))
        #expect(SignedInDeviceRules.describeSignature(userID: "u", installationID: "i", description: d1)
                != SignedInDeviceRules.describeSignature(userID: "v", installationID: "i", description: d1))
    }
}
