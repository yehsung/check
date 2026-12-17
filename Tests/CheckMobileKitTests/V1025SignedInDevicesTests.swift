@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · A45 로그인한 기기 · 다른 기기 원격으로 빼기 — 서버 #d_z4QSuTzlzLFN〕 아이폰 몫(세션 · 스토어 · 부르기).
/// 정본 `.claude/feature-survey-1206/android/android-v14-a45-done.md`(안드로이드 `A45DeviceSessionTest` · `A45SignedInDevicesStoreTest` 를 옮김) ·
/// 계약 `server/A45-signed-in-devices-contract.md` 앱 몫 · 아이폰 절. 와이어 · 판정 · 글은 공용(`A45SignedInDeviceCoreTests`)이 잰다.
/// 화면(설정 메뉴 줄 · 기기 화면)은 새 디자인 0단계 뒤에 붙인다 — 여기서는 동작만.
@MainActor
@Suite("1.0.25 A45 — 로그인한 기기: 서버가 끝낸 로그인 · 이름 적기 · 목록 · 빼기", .serialized)
struct V1025SignedInDevicesTests {
    private static let removedNotice = "다른 기기에서 이 기기를 뺐어요"
    private static let endedNotice = "로그인이 끝났어요. 다시 로그인해 주세요."

    private static func launched(register: String? = nil, describer: SignedInDeviceDescription? = nil,
                                 stubs: [String: MobileStubResponse] = [:]) async -> PushHarness {
        let h = PushHarness(label: "a45-devices")
        h.rpc.mutate {
            if let register { $0["register_device"] = .json(register) }
            for (k, v) in stubs { $0[k] = v }
        }
        if let describer { h.model.session.deviceDescriber = { describer } }
        await h.launchSignedIn()
        return h
    }

    private static func body(_ request: MobileStubRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8))) as? [String: Any] ?? [:]
    }

    private static func logouts(_ h: PushHarness) -> Int { h.requests().filter { $0.path == "/auth/v1/logout" }.count }

    private static let pixel = SignedInDeviceDescription(rawName: "예성의 iPhone", rawModel: "iPhone15,2", rawOSVersion: "18.2")

    private static func devicesJSON(_ rows: [String]) -> MobileStubResponse { .json(#"{"status":"ok","devices":[\#(rows.joined(separator: ","))]}"#) }
    private static func row(_ id: String, platform: String = "android", current: Bool = false, name: String? = nil) -> String {
        let nameField = name.map { #""device_name":"\#($0)","# } ?? ""
        return #"{"device_id":"\#(id)","platform":"\#(platform)",\#(nameField)"device_model":"SM-S918N","app_version":"1.0.0","app_build":14,"last_seen_at":"2026-12-08T03:00:00Z","is_current":\#(current),"push_on":true,"login":"active"}"#
    }

    // MARK: 서버가 끝낸 로그인

    @Test("등록 unauthorized + device_removed → 보통 로그아웃 길(unregister_device → logout) · 로그인 화면 '다른 기기에서 이 기기를 뺐어요' · 이메일 비움")
    func registrationDeviceRemoved() async {
        let h = await Self.launched(register: #"{"status":"unauthorized","reason":"device_removed"}"#)
        defer { h.tearDown() }
        #expect(await baseWaitUntil { h.calls("unregister_device").count == 1 && Self.logouts(h) == 1 }, "정리 장부 길을 안 탔다")
        #expect(h.model.session.phase == .signedOut && !h.model.session.isSignedIn)
        #expect(h.model.session.notice == Self.removedNotice)
        #expect(h.storage.defaults.string(forKey: AingSharedKeys.email) == nil, "스스로 로그아웃과 같이 이메일 칸을 비운다")
    }

    @Test("등록 unauthorized + session_ended → 같은 길 · '로그인이 끝났어요…' / reason 없음 · 모르는 값이면 지금처럼 로그인 유지")
    func registrationSessionEndedAndLegacy() async {
        let ended = await Self.launched(register: #"{"status":"unauthorized","reason":"session_ended"}"#)
        #expect(await baseWaitUntil { ended.calls("unregister_device").count == 1 })
        #expect(ended.model.session.notice == Self.endedNotice && !ended.model.session.isSignedIn)
        ended.tearDown()
        for legacy in [#"{"status":"unauthorized"}"#, #"{"status":"unauthorized","reason":"martian"}"#] {
            let h = await Self.launched(register: legacy)
            #expect(h.model.session.isSignedIn, "reason 이 없거나 모르는 값인데 로그아웃했다: \(legacy)")
            #expect(h.calls("unregister_device").isEmpty)
            h.tearDown()
        }
    }

    @Test("늦은 '끝났다' — 응답을 기다리는 사이 세대가 바뀌었으면(로그아웃 → 다시 로그인) 새 로그인을 끝내지 않는다")
    func lateServerEndDoesNotEndANewerLogin() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let old = h.model.session.generation
        await h.model.session.signOut()
        await h.model.session.signIn(email: "push@aing-check.invalid", password: "pw")
        #expect(h.model.session.isSignedIn && h.model.session.generation != old)
        #expect(h.model.session.endSessionByServer(.deviceRemoved, generation: old) == nil)
        #expect(h.model.session.isSignedIn && h.model.session.notice == nil, "옛 세대의 '끝났다'가 새 로그인을 끝냈다")
    }

    // MARK: 이름 적기

    @Test("이름 적기 — 등록 ok 뒤 한 번 · 본문 키 넷 · 같은 값이면 다시 안 보냄 · 값이 바뀌면 다시 · 못 얻은 칸은 키째 뺌")
    func describeOnlyWhenChanged() async throws {
        let h = await Self.launched(describer: Self.pixel, stubs: ["device_describe": .json(#"{"status":"ok"}"#)])
        defer { h.tearDown() }
        #expect(await baseWaitUntil { h.calls("device_describe").count == 1 })
        let first = Self.body(try #require(h.calls("device_describe").first))
        #expect(Set(first.keys) == ["p_installation_id", "p_device_name", "p_device_model", "p_os_version"])
        #expect(first["p_installation_id"] as? String == h.model.session.installationID)
        #expect(first["p_device_name"] as? String == "예성의 iPhone" && first["p_device_model"] as? String == "iPhone15,2" && first["p_os_version"] as? String == "18.2")
        h.model.session.requestDeviceRegistration(.apnsTokenChanged)
        await h.settle()
        #expect(h.calls("register_device").count >= 2, "전제: 다시 등록했다")
        #expect(h.calls("device_describe").count == 1, "같은 값을 다시 보냈다")
        h.model.session.deviceDescriber = { SignedInDeviceDescription(rawName: nil, rawModel: "iPhone15,2", rawOSVersion: "18.3") }
        h.model.session.requestDeviceRegistration(.apnsTokenChanged)
        await h.settle()
        #expect(h.calls("device_describe").count == 2, "값이 바뀌었는데 안 보냈다")
        let second = Self.body(try #require(h.calls("device_describe").last))
        #expect(Set(second.keys) == ["p_installation_id", "p_device_model", "p_os_version"], "못 얻은 이름 칸을 키째 빼지 않았다: \(second.keys)")
    }

    @Test("이름 적기 not_found → 서명 안 남김(다음 등록 뒤 다시) · invalid → 남김 · describer 없으면 안 부름")
    func describeOutcomes() async {
        let notFound = await Self.launched(describer: Self.pixel, stubs: ["device_describe": .json(#"{"status":"not_found"}"#)])
        #expect(await baseWaitUntil { notFound.calls("device_describe").count == 1 })
        notFound.model.session.requestDeviceRegistration(.apnsTokenChanged)
        await notFound.settle()
        #expect(notFound.calls("device_describe").count == 2, "not_found 인데 서명을 남겼다")
        notFound.tearDown()
        let invalid = await Self.launched(describer: Self.pixel, stubs: ["device_describe": .json(#"{"status":"invalid"}"#)])
        #expect(await baseWaitUntil { invalid.calls("device_describe").count == 1 })
        invalid.model.session.requestDeviceRegistration(.apnsTokenChanged)
        await invalid.settle()
        #expect(invalid.calls("device_describe").count == 1, "invalid 인데 같은 값을 다시 보냈다")
        invalid.tearDown()
        let none = await Self.launched()
        defer { none.tearDown() }
        #expect(none.calls("register_device").count >= 1 && none.calls("device_describe").isEmpty, "시험 · 데모처럼 describer 가 없는데 불렀다")
    }

    @Test("이름 적기 session_ended → 보통 로그아웃 길 · '로그인이 끝났어요…'")
    func describeSessionEnded() async {
        let h = await Self.launched(describer: Self.pixel, stubs: ["device_describe": .json(#"{"status":"session_ended"}"#)])
        defer { h.tearDown() }
        #expect(await baseWaitUntil { h.calls("unregister_device").count == 1 })
        #expect(!h.model.session.isSignedIn && h.model.session.notice == Self.endedNotice)
    }

    // MARK: 목록 · 메뉴

    @Test("설정을 열면 my_devices 한 번(이 기기 설치 id) · 받은 뒤에만 메뉴 · 'N대' · 이 기기 맨 앞 · 함수 없는 서버면 숨김")
    func settingsLoadsMenu() async throws {
        let missing = await Self.launched()
        missing.model.me.settingsDidAppear()
        #expect(await baseWaitUntil { missing.calls("my_devices").count == 1 })
        await baseYield(turns: 10)
        #expect(!missing.model.me.showsSignedInDevicesMenu && missing.model.me.signedInDevicesCountText == nil, "함수 없는 서버에서 메뉴가 섰다")
        missing.tearDown()

        let h = await Self.launched(stubs: ["my_devices": Self.devicesJSON([Self.row("d-mac", platform: "macos", name: "맥북"),
                                                                             Self.row("d-me", platform: "ios", current: true),
                                                                             Self.row("d-and")])])
        defer { h.tearDown() }
        let me = h.model.me
        #expect(!me.showsSignedInDevicesMenu, "받기 전에 메뉴가 섰다")
        me.settingsDidAppear()
        #expect(await baseWaitUntil { me.showsSignedInDevicesMenu })
        #expect(h.calls("my_devices").count == 1)
        #expect(Self.body(try #require(h.calls("my_devices").first))["p_installation_id"] as? String == h.model.session.installationID)
        #expect(me.signedInDevicesCountText == "3대")
        #expect(me.signedInDevices?.map(\.id) == ["d-me", "d-mac", "d-and"], "이 기기가 맨 앞이 아니다")
        // 받은 뒤 실패(망 · 5xx)는 목록을 그대로 둔다.
        h.rpc.mutate { $0["my_devices"] = .json(#"{"message":"boom"}"#, status: 500) }
        await me.loadSignedInDevices()
        #expect(me.signedInDevices?.count == 3, "받은 뒤 실패에 목록을 버렸다")
        // 되돌린 서버(함수 없음)면 메뉴째 숨긴다.
        h.rpc.mutate { $0["my_devices"] = .missingFunction("my_devices") }
        await me.loadSignedInDevices()
        #expect(!me.showsSignedInDevicesMenu)
    }

    @Test("목록 session_ended → 보통 로그아웃 길 · '로그인이 끝났어요…'")
    func listSessionEnded() async {
        let h = await Self.launched(stubs: ["my_devices": .json(#"{"status":"session_ended"}"#)])
        defer { h.tearDown() }
        await h.model.me.loadSignedInDevices()
        #expect(await baseWaitUntil { h.calls("unregister_device").count == 1 })
        #expect(!h.model.session.isSignedIn && h.model.session.notice == Self.endedNotice)
    }

    // MARK: 빼기

    @Test("빼기 ok — 다시 읽기 답 전에 그 줄이 사라지고 · 안내(sign_out 셋) · 다시 읽기 · 본문 키 둘")
    func removeOK() async throws {
        let rows = [Self.row("d-me", platform: "ios", current: true), Self.row("d-and")]
        let h = await Self.launched(stubs: ["my_devices": Self.devicesJSON(rows),
                                            "device_remove": .json(#"{"status":"ok","device_id":"d-and","push_stopped":true,"sign_out":"ended"}"#)])
        defer { h.tearDown() }
        let me = h.model.me
        await me.loadSignedInDevices()
        let target = try #require(me.signedInDevices?.last)
        // 다시 읽기가 실패해도(5xx — 받은 목록 유지) 뺀 줄은 이미 사라져 있어야 한다 = 다시 읽기 답을 기다리지 않고 먼저 걷는다.
        h.rpc.mutate { $0["my_devices"] = .json(#"{"message":"boom"}"#, status: 500) }
        let before = h.calls("my_devices").count
        await me.removeSignedInDevice(target)
        let body = Self.body(try #require(h.calls("device_remove").first))
        #expect(Set(body.keys) == ["p_device_id", "p_installation_id"] && body["p_device_id"] as? String == "d-and")
        #expect(me.signedInDevices?.map(\.id) == ["d-me"])
        #expect(me.signedInDevicesNotice == "뺐어요. 알림은 바로 멈췄고, 그 기기는 길어도 1시간 안에 로그아웃돼요." && !me.signedInDevicesNoticeIsError)
        #expect(h.calls("my_devices").count == before + 1, "빼고 목록을 다시 읽지 않았다")
        #expect(me.removingDeviceID == nil)
        for (raw, text) in [("already", "목록에서 지웠어요. 그 기기가 아직 로그인돼 있었다면 다음에 앱을 열 때 로그아웃돼요."),
                            ("on_next_open", "뺐어요. 알림은 바로 멈췄고, 그 기기는 앱을 다시 열 때 로그아웃돼요.")] {
            h.rpc.mutate { $0["device_remove"] = .json(#"{"status":"ok","device_id":"d-and","push_stopped":true,"sign_out":"\#(raw)"}"#) }
            await me.removeSignedInDevice(target)
            #expect(me.signedInDevicesNotice == text, "\(raw)")
        }
    }

    @Test("빼기 not_found · 실패 · is_current · 함수 없음 · session_ended · 한 번에 하나 · 이 기기 줄은 안 부름")
    func removeOtherOutcomes() async throws {
        let rows = [Self.row("d-me", platform: "ios", current: true), Self.row("d-and")]
        let h = await Self.launched(stubs: ["my_devices": Self.devicesJSON(rows), "device_remove": .json(#"{"status":"not_found"}"#)])
        defer { h.tearDown() }
        let me = h.model.me
        await me.loadSignedInDevices()
        let other = try #require(me.signedInDevices?.last)
        let current = try #require(me.signedInDevices?.first)
        var reads = h.calls("my_devices").count
        await me.removeSignedInDevice(other)
        #expect(me.signedInDevicesNotice == "이미 빠진 기기예요. 목록을 새로 불러왔어요." && h.calls("my_devices").count == reads + 1)
        for failure in [MobileStubResponse.json(#"{"status":"invalid"}"#), .json(#"{"status":"unauthorized"}"#), .json(#"{"status":"martian"}"#),
                        .json(#"{"message":"boom"}"#, status: 500)] {
            h.rpc.mutate { $0["device_remove"] = failure }
            await me.removeSignedInDevice(other)
            #expect(me.signedInDevicesNotice == "기기를 빼지 못했어요. 잠시 뒤 다시 해 주세요." && me.signedInDevicesNoticeIsError)
            #expect(me.signedInDevices?.count == 2, "실패인데 줄을 걷었다")
        }
        h.rpc.mutate { $0["device_remove"] = .json(#"{"status":"is_current"}"#) }
        reads = h.calls("my_devices").count
        await me.removeSignedInDevice(other)
        #expect(h.calls("my_devices").count == reads + 1, "is_current 면 목록을 다시 읽는다")
        let removes = h.calls("device_remove").count
        await me.removeSignedInDevice(current)
        #expect(h.calls("device_remove").count == removes, "이 기기 줄에 빼기를 불렀다")
        me.removingDeviceID = "busy"
        await me.removeSignedInDevice(other)
        #expect(h.calls("device_remove").count == removes, "빼는 중인데 또 불렀다")
        me.removingDeviceID = nil
        h.rpc.mutate { $0["device_remove"] = .missingFunction("device_remove") }
        await me.removeSignedInDevice(other)
        #expect(!me.showsSignedInDevicesMenu, "함수 없는 서버면 메뉴째 숨긴다")
        h.rpc.mutate { $0["device_remove"] = .json(#"{"status":"session_ended"}"#) }
        await me.loadSignedInDevices()
        await me.removeSignedInDevice(other)
        #expect(await baseWaitUntil { h.calls("unregister_device").count == 1 })
        #expect(!h.model.session.isSignedIn && h.model.session.notice == Self.endedNotice)
        #expect(me.signedInDevices == nil && me.signedInDevicesNotice == nil, "로그아웃 뒤 목록 · 안내가 남았다(reset)")
    }

    @Test("새로 고침 오류 코드 session_not_found · session_expired 도 '세션 만료'(공용 분류 — 아이폰 새로 고침도 이 길) · 치명")
    func refreshErrorCodes() {
        #expect(AuthErrorRules.classify(SupabaseWorkServiceError.sessionExpired) == .fatal, "전제: 세션 만료는 치명(로그아웃)")
    }

    @Test("앱 조립 — 데모는 이름 적기를 걸지 않는다 · 앱 델리게이트가 건다 · 모델 식별자는 iPhone/iPad 꼴만")
    func assembly() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let delegate = try String(contentsOf: root.appendingPathComponent("ios/App/AppDelegate.swift"), encoding: .utf8)
        #expect(delegate.contains("model.installDeviceDescriber()"))
        let source = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/Session/MobileDeviceDescription.swift"), encoding: .utf8)
            .filter { !$0.isWhitespace }
        #expect(source.contains("funcinstallDeviceDescriber(){guard!context.isDemoelse{return}"), "데모가 이름 적기를 건다")
        if let machine = MobileDeviceDescription.machine() {
            #expect(machine.hasPrefix("iPhone") || machine.hasPrefix("iPad") || machine.hasPrefix("iPod"))
        }
    }
}
