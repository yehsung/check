import AppKit
import Foundation
import SwiftUI
import Testing
import CheckRenderTestSupport
@testable import check
@testable import CheckCore

// A45 로그인한 기기 — 맥 몫(스토어 · 설정 차단 · 계정 칸 줄 · 하위 화면 · 등록 응답 · 로그아웃). 공용 판정은 `A45SignedInDeviceCoreTests`.
// 정본: 계약 `A45-signed-in-devices-contract.md` 맥 몫 · 안드로이드 판 14 `android-v14-a45-done.md`. 이 스위트가 지키는 것:
//  ① 줄은 목록을 받은 뒤에만 선다 — 받기 전 · 되돌린 서버(404) · 첫 실패면 계정 칸이 **지금과 같은 그림**.
//  ② 계정 칸을 열 때 `my_devices` 한 번(설치 id = 근무 기기 id) · 로그인 안 했으면 0번.
//  ③ 빼기: 이 기기는 확인이 안 열린다 · 다른 기기는 확인 → `device_remove` 한 번 → 안내 → 다시 읽기. 갈래마다 안내 · 404 면 화면을 닫는다.
//  ④ 로그인이 끝남(목록 `session_ended` · 등록 `unauthorized`+reason) → 보통 로그아웃 길 + 로그인 화면 까닭. 옛 세대의 말은 무시.
//  ⑤ 등록 `ok` 뒤 이름 적기는 값이 바뀌었을 때만 · 로그아웃은 장부를 풀어 다시 로그인하면 다시 등록 · 로그아웃 때 이 맥 줄을 먼저 지운다.
// 네트워크는 `ServerThreeStub`(시험마다 고유 호스트). 그림은 ImageRenderer(창을 띄우지 않는다).

private let a45Me = "00000000-0000-0000-0000-0000000000a4"
private let a45Other = "00000000-0000-0000-0000-0000000000a5"
private let a45Identity = AingClientIdentity(platform: .macos, build: 150, version: "0.4.6")
private let a45Now = Date(timeIntervalSince1970: 1_796_000_000)
private let a45Phone = "b2738650-0000-0000-0000-000000000001"
private let a45Mac = "328eabae-0000-0000-0000-000000000002"
private let a45Droid = "33333333-0000-0000-0000-000000000003"

/// 이 맥(현재) · 아이폰(알림 받음) · 안드로이드(로그아웃됨). 이 맥이 둘째로 와도 맨 앞에 서야 한다.
private func a45Devices(_ ids: [String] = [a45Phone, a45Mac, a45Droid]) -> String {
    let rows: [String: String] = [
        a45Phone: #"{"device_id":"\#(a45Phone)","platform":"ios","device_name":"예성의 iPhone","device_model":"iPhone15,2","os_version":"18.2","app_version":"1.0.25","app_build":40,"last_seen_at":"2026-12-07T16:27:16+00:00","registered_at":"2026-12-01T00:00:00+00:00","is_current":false,"push_on":true,"login":"active"}"#,
        a45Mac: #"{"device_id":"\#(a45Mac)","platform":"macos","device_name":"작업 맥","device_model":"Mac14,2","os_version":"15.2","app_version":"0.4.6","app_build":150,"last_seen_at":"2026-12-07T16:27:16+00:00","registered_at":"2026-12-01T00:00:00+00:00","is_current":true,"push_on":false,"login":"active"}"#,
        a45Droid: #"{"device_id":"\#(a45Droid)","platform":"android","device_name":null,"device_model":"Pixel 8","os_version":"15","app_version":"14","app_build":14,"last_seen_at":"2026-12-01T00:00:00+00:00","registered_at":"2026-11-20T00:00:00+00:00","is_current":false,"push_on":false,"login":"ended"}"#,
    ]
    return #"{"status":"ok","devices":["# + ids.compactMap { rows[$0] }.joined(separator: ",") + "]}"
}

private let a45ListPath = SignedInDeviceWire.myDevicesPath
private let a45RemovePath = SignedInDeviceWire.removePath
private let a45DescribePath = SignedInDeviceWire.describePath
private let a45ReleasePath = SignedInDeviceWire.releasePath
private let a45RegisterPath = "/rest/v1/rpc/register_device"
private let a45LogoutPath = "/auth/v1/logout"
private let a45Missing = #"{"code":"PGRST202","message":"Could not find the function public.my_devices in the schema cache"}"#

@MainActor
private func a45Store(_ host: String, identity: AingClientIdentity? = nil, signedIn: Bool = true,
                      function: String = #function) -> WorkTimerStore {
    ServerThreeStub.reset(host)
    let store = WorkTimerStore(
        service: ServerThreeStub.service(host, identity: identity),
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: CheckTestScratch.defaults(host, function: function)
    )
    if signedIn {
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: a45Me)
    }
    return store
}

private func a45Sent(_ host: String, _ path: String) -> [ServerThreeStub.Sent] {
    ServerThreeStub.log(host).filter { $0.path == path }
}

/// 조건이 설 때까지(최대 3초). 서지 않으면 false.
@MainActor
private func a45Settle(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<300 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// 요청이 **안 나갔음**을 말하기 전의 짧은 여유.
private func a45Quiet() async {
    try? await Task.sleep(for: .milliseconds(150))
}

/// 눈에 같은 그림(크기 같고 채널 차 ≤2 — 호출 사이 디더 Δ1 은 넘긴다 · `CheckRenderDiff`).
private func a45LooksSame(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksSame == true
}

/// 눈에 다른 그림(크기가 다르거나 Δ>8 픽셀이 40 이상).
private func a45LooksDifferent(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksDifferent == true
}

@MainActor
private func a45Account(_ store: WorkTimerStore) throws -> NSBitmapImageRep {
    _ = try SettingsPaneTestKit.bitmap(store, .account)   // 첫 그림은 버린다(첫 두 장이 다를 수 있다).
    return try SettingsPaneTestKit.bitmap(store, .account)
}

@MainActor
private func a45PageHeight(_ store: WorkTimerStore) throws -> CGFloat {
    let view = CheckSignedInDevicesSettingsPage(store: store, now: { a45Now })
        .frame(width: SettingsPaneTestKit.width)
        .background(SettingsLook.background)
    _ = try SettingsPaneTestKit.render(view)
    return CGFloat(try SettingsPaneTestKit.render(view).pixelsHigh) / 2
}

@MainActor
@Suite("A45 로그인한 기기 — 맥(설정 차단 · 계정 · 등록 · 로그아웃)", .serialized)
struct A45SignedInDevicesMacTests {

    // 없으면: 함수가 없는 서버 · 첫 실패에서 줄이 서거나(눌러도 빈 화면) 계정 칸 모양이 바뀌는 결함, 반대로 받은 뒤에도 줄이 안 서는 결함이 초록.
    @Test("계정 칸: 받기 전 · 404 · 첫 500 은 지금 그림 그대로 · 받으면 '로그인한 기기 · 3대' 줄이 선다(기준선: 그림이 달라진다)")
    func accountRowOnlyAfterLoad() async throws {
        let host = "a45-row.test"
        let store = a45Store(host)
        let before = try a45Account(store)

        // 칸 열기(차단 목록도 다시 받는다)가 아니라 목록 받기만 — 그림 차이가 이 기능에서만 나게.
        ServerThreeStub.reply(host, a45ListPath, status: 404, a45Missing)
        await store.performLoadSignedInDevices()
        #expect(store.signedInDevicesMissing, "404 를 되돌린 서버로 읽지 않았다")
        #expect(!store.signedInDevicesMenuShown)
        #expect(a45LooksSame(before, try a45Account(store)), "되돌린 서버인데 계정 칸 그림이 바뀌었다")

        let fresh = a45Store("a45-row-500.test")
        ServerThreeStub.reply("a45-row-500.test", a45ListPath, status: 500, #"{"message":"boom"}"#)
        await fresh.performLoadSignedInDevices()
        #expect(!fresh.signedInDevicesLoaded && !fresh.signedInDevicesMissing && !fresh.signedInDevicesMenuShown)

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a45ListPath, a45Devices())
        await store.performLoadSignedInDevices()
        #expect(store.signedInDevicesMenuShown && !store.signedInDevicesMissing, "받았는데 줄이 안 선다")
        #expect(store.signedInDevices.map(\.id) == [a45Mac, a45Phone, a45Droid], "이 기기가 맨 앞이 아니다")
        let after = try a45Account(store)
        #expect(a45LooksDifferent(before, after), "기준선: 줄이 섰으면 그림이 달라야 한다")
        #expect(after.pixelsHigh > before.pixelsHigh)

        // 받은 뒤의 실패는 받은 목록을 그대로 둔다.
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a45ListPath, status: 500, #"{"message":"boom"}"#)
        await store.performLoadSignedInDevices()
        #expect(store.signedInDevicesMenuShown && store.signedInDevices.count == 3)
    }

    // 없으면: 계정 칸을 열 때 안 묻거나(줄이 영영 안 섬) · 설치 id 가 근무 기기 id 가 아니거나 · 로그아웃 상태에서 묻는 결함이 초록.
    @Test("계정 칸을 열면 my_devices 한 번 · 설치 id = 근무 기기 id · 키 하나 · 로그인 안 했으면 0번 · 다른 칸은 0번")
    func loadsWhenAccountPaneOpens() async throws {
        let host = "a45-open.test"
        let store = a45Store(host)
        #expect(store.hasDeviceIdentity && UUID(uuidString: store.deviceID) != nil, "전제: 근무 기기 id 가 없다")
        ServerThreeStub.reply(host, a45ListPath, a45Devices())
        store.selectSettingsPane(.work)
        await a45Quiet()
        #expect(a45Sent(host, a45ListPath).isEmpty, "근무 칸에서 목록을 물었다")
        store.selectSettingsPane(.account)
        #expect(await a45Settle { store.signedInDevicesLoaded })
        let sent = a45Sent(host, a45ListPath)
        #expect(sent.count == 1)
        #expect(sent.first?.keys == ["p_installation_id"])
        #expect(sent.first?.json?["p_installation_id"] as? String == store.deviceID)

        let out = a45Store("a45-open-out.test", signedIn: false)
        out.selectSettingsPane(.account)
        out.loadSignedInDevices()
        await a45Quiet()
        #expect(a45Sent("a45-open-out.test", a45ListPath).isEmpty, "로그인 안 했는데 물었다")
    }

    // 없으면: 이 기기에 확인이 열리거나 · 확인 없이 빼거나 · 빼고 안내 · 다시 읽기가 없거나 · 404 뒤 빈 화면에 갇히는 결함이 초록.
    @Test("빼기: 이 기기 확인 없음 · 다른 기기 확인 → device_remove 한 번(키 둘) → 줄 걷음 · 안내 · 다시 읽기 · 갈래별 안내 · 404 는 화면 닫기")
    func removeFlow() async throws {
        let host = "a45-remove.test"
        let store = a45Store(host)
        ServerThreeStub.reply(host, a45ListPath, a45Devices())
        store.openSignedInDevicesSettings()
        #expect(store.settingsSubpage == .signedInDevices && store.settingsPane == .account)
        #expect(await a45Settle { store.signedInDevices.count == 3 })

        store.askRemoveSignedInDevice(a45Mac)
        #expect(store.signedInDeviceConfirmID == nil, "이 기기에 [빼기] 확인이 열렸다")
        store.askRemoveSignedInDevice(a45Phone)
        #expect(store.signedInDeviceConfirmID == a45Phone)
        store.cancelRemoveSignedInDevice()
        #expect(store.signedInDeviceConfirmID == nil)
        #expect(a45Sent(host, a45RemovePath).isEmpty, "확인 전에 뺐다")

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a45RemovePath, #"{"status":"ok","device_id":"\#(a45Phone)","push_stopped":true,"sign_out":"ended"}"#)
        ServerThreeStub.reply(host, a45ListPath, a45Devices([a45Mac, a45Droid]))
        store.askRemoveSignedInDevice(a45Phone)
        await store.performRemoveSignedInDevice(a45Phone)
        let removed = a45Sent(host, a45RemovePath)
        #expect(removed.count == 1)
        #expect(removed.first?.keys == ["p_device_id", "p_installation_id"])
        #expect(removed.first?.json?["p_device_id"] as? String == a45Phone)
        #expect(removed.first?.json?["p_installation_id"] as? String == store.deviceID)
        #expect(!store.signedInDevices.contains { $0.id == a45Phone }, "뺀 줄이 남았다")
        #expect(store.signedInDevicesNotice == SignedInDeviceRules.removedNotice(.ended) && !store.signedInDevicesNoticeIsError)
        #expect(store.signedInDeviceRemovingID == nil && store.signedInDeviceConfirmID == nil)
        #expect(await a45Settle { a45Sent(host, a45ListPath).count == 1 }, "빼고 다시 읽지 않았다")

        let branches: [(String, String?, Bool)] = [
            (#"{"status":"not_found"}"#, SignedInDeviceText.notFound, false),
            (#"{"status":"invalid"}"#, SignedInDeviceText.failed, true),
        ]
        for (body, notice, isError) in branches {
            ServerThreeStub.reset(host)
            ServerThreeStub.reply(host, a45ListPath, a45Devices())
            ServerThreeStub.reply(host, a45RemovePath, body)
            await store.performRemoveSignedInDevice(a45Droid)
            #expect(store.signedInDevicesNotice == notice && store.signedInDevicesNoticeIsError == isError, "\(body)")
            #expect(store.session != nil)
        }

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a45RemovePath, status: 404, a45Missing)
        await store.performRemoveSignedInDevice(a45Droid)
        #expect(store.signedInDevicesMissing && store.settingsSubpage == nil && !store.signedInDevicesMenuShown, "404 뒤 화면에 갇혔다")
    }

    // 없으면: 서버가 로그인이 끝났다는데 앱이 로그인한 척하거나 · 까닭 없이 로그인 화면으로 가거나 · 로그아웃 길(줄 지우기 · logout)을 건너뛰거나
    // · 늦게 온 옛 말이 새 로그인을 끝내는 결함이 초록.
    @Test("로그인이 끝남: 목록 session_ended → 줄 지우기 · logout · '로그인이 끝났어요' · 옛 세대의 말은 무시")
    func sessionEndedSignsOut() async throws {
        let host = "a45-ended.test"
        let store = a45Store(host, identity: a45Identity)
        ServerThreeStub.reply(host, a45ListPath, #"{"status":"session_ended"}"#)
        await store.performLoadSignedInDevices()
        #expect(store.session == nil, "로그인이 끝났는데 로그인한 척한다")
        #expect(store.syncMessage == SignedInDeviceRules.sessionEndNotice(.sessionEnded))
        #expect(await a45Settle { !a45Sent(host, a45LogoutPath).isEmpty }, "보통 로그아웃 길(logout)을 안 탔다")
        let paths = ServerThreeStub.log(host).map(\.path)
        let release = try #require(paths.firstIndex(of: a45ReleasePath), "로그아웃 전에 이 맥 줄을 안 지웠다")
        #expect(release < (paths.firstIndex(of: a45LogoutPath) ?? -1))

        // 응답을 기다리는 사이 다시 로그인했으면(세대가 바뀜) 새 로그인을 끝내지 않는다.
        let late = "a45-ended-late.test"
        let again = a45Store(late)
        ServerThreeStub.reply(late, a45ListPath, delay: 0.3, #"{"status":"session_ended"}"#)
        let pending = Task { await again.performLoadSignedInDevices() }
        try? await Task.sleep(for: .milliseconds(60))
        again.signOut(notifyServer: false)
        again.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: a45Other)
        await pending.value
        #expect(again.session?.userID == a45Other, "옛 세대의 '끝남'이 새 로그인을 끝냈다")
    }

    // 없으면: 다른 기기에서 뺀 맥이 다음 등록에서 그 말을 못 알아듣고 계속 로그인한 척하거나 · 모르는 까닭에도 로그아웃하는 결함이 초록.
    @Test("등록 응답: unauthorized + device_removed → 로그아웃 · '다른 기기에서 이 기기를 뺐어요' · reason 없음 · 모르는 값은 그대로")
    func registrationReasonSignsOut() async throws {
        let cases: [(String, String?, Bool)] = [
            (#"{"status":"unauthorized","reason":"device_removed"}"#, SignedInDeviceRules.sessionEndNotice(.deviceRemoved), true),
            (#"{"status":"unauthorized","reason":"session_ended"}"#, SignedInDeviceRules.sessionEndNotice(.sessionEnded), true),
            (#"{"status":"unauthorized"}"#, nil, false),
            (#"{"status":"unauthorized","reason":"새값"}"#, nil, false),
        ]
        for (index, (body, notice, endsSession)) in cases.enumerated() {
            let host = "a45-reg-\(index).test"
            let store = a45Store(host, identity: a45Identity)
            store.macDeviceDescriber = { nil }
            ServerThreeStub.reply(host, a45RegisterPath, body)
            await store.registerMacDeviceIfDue()?.value
            #expect(a45Sent(host, a45RegisterPath).count == 1)
            #expect((store.session == nil) == endsSession, "\(body)")
            if let notice { #expect(store.syncMessage == notice, "\(body)") }
        }
    }

    // 없으면: 이름 적기를 등록마다 하거나(쓸데없는 쓰기) · 이름이 바뀌어도 안 적거나 · 이 맥 실제 이름 대신 지어낸 값을 싣거나 · 등록이 실패했는데
    // 적는 결함이 초록.
    @Test("이름 적기: 등록 ok 뒤 한 번(키 넷) · 같은 값이면 다시 안 적음 · 바뀌면 다시 · 못 얻은 칸은 키째 뺌 · 등록이 ok 가 아니면 안 적음")
    func describesOnlyWhenChanged() async throws {
        let host = "a45-describe.test"
        let store = a45Store(host, identity: a45Identity)
        var description = SignedInDeviceDescription(rawName: "작업 맥", rawModel: "Mac14,2", rawOSVersion: "15.2")
        store.macDeviceDescriber = { description }
        ServerThreeStub.reply(host, a45RegisterPath, #"{"status":"ok","device_id":"dev-1"}"#)
        ServerThreeStub.reply(host, a45DescribePath, #"{"status":"ok"}"#)
        await store.registerMacDeviceIfDue()?.value
        var sent = a45Sent(host, a45DescribePath)
        #expect(sent.count == 1, "등록 ok 뒤 이름을 안 적었다")
        #expect(sent.first?.keys == ["p_device_model", "p_device_name", "p_installation_id", "p_os_version"])
        #expect(sent.first?.json?["p_device_name"] as? String == "작업 맥")
        #expect(sent.first?.json?["p_installation_id"] as? String == store.deviceID)

        // 로그아웃 → 같은 사람이 다시 로그인: 장부가 풀려 다시 등록한다(새 로그인 고리) · 이름은 같으니 다시 안 적는다.
        store.signOut(notifyServer: false)
        store.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: a45Me)
        let second = try #require(store.registerMacDeviceIfDue(), "로그아웃 뒤 다시 로그인했는데 등록하지 않는다(장부가 안 풀렸다)")
        await second.value
        #expect(a45Sent(host, a45RegisterPath).count == 2)
        #expect(a45Sent(host, a45DescribePath).count == 1, "같은 값을 또 적었다")

        // 이름이 바뀌었다 + 모델을 못 얻었다 → 다시 적되 모델 키는 뺀다.
        description = SignedInDeviceDescription(rawName: "새 이름", rawModel: nil, rawOSVersion: "15.3")
        store.signOut(notifyServer: false)
        store.session = SupabaseSession(accessToken: "access-token-3", refreshToken: nil, userID: a45Me)
        await store.registerMacDeviceIfDue()?.value
        sent = a45Sent(host, a45DescribePath)
        #expect(sent.count == 2, "이름이 바뀌었는데 안 적었다")
        #expect(sent.last?.keys == ["p_device_name", "p_installation_id", "p_os_version"])

        // 등록이 ok 가 아니면(옛 서버 invalid) 적지 않는다.
        let old = "a45-describe-old.test"
        let oldStore = a45Store(old, identity: a45Identity)
        oldStore.macDeviceDescriber = { SignedInDeviceDescription(rawName: "작업 맥", rawModel: nil, rawOSVersion: nil) }
        ServerThreeStub.reply(old, a45RegisterPath, #"{"status":"invalid"}"#)
        await oldStore.registerMacDeviceIfDue()?.value
        await a45Quiet()
        #expect(a45Sent(old, a45DescribePath).isEmpty, "등록이 안 됐는데 이름을 적었다")
    }

    // 없으면: 로그아웃해도 이 맥 줄이 목록에 남거나(다른 기기에서 보면 '로그인됨') · 등록하지 않는 실행이 엉뚱한 줄을 지우거나 · 다음 사람이
    // 앞 사람의 기기 목록을 보는 결함이 초록.
    @Test("로그아웃: 이 맥 줄 지우기(unregister_device · 설치 id) → logout 차례 · 정체 없는 실행은 안 지움 · 목록 · 화면 · 장부를 비운다")
    func signOutReleasesAndResets() async throws {
        let host = "a45-out.test"
        let store = a45Store(host, identity: a45Identity)
        ServerThreeStub.reply(host, a45ListPath, a45Devices())
        store.openSignedInDevicesSettings()
        #expect(await a45Settle { store.signedInDevicesMenuShown })
        store.macDeviceRegistration.settledUserID = a45Me
        store.macDeviceRegistration.lastAttemptUserID = a45Me
        store.signOut()
        #expect(store.signedInDevices.isEmpty && !store.signedInDevicesLoaded && store.settingsSubpage == nil)
        #expect(store.macDeviceRegistration.settledUserID == nil && store.macDeviceRegistration.lastAttemptUserID == nil)
        #expect(await a45Settle { !a45Sent(host, a45LogoutPath).isEmpty })
        let release = try #require(a45Sent(host, a45ReleasePath).first, "로그아웃 때 이 맥 줄을 안 지웠다")
        #expect(release.keys == ["p_installation_id"] && release.json?["p_installation_id"] as? String == store.deviceID)
        let paths = ServerThreeStub.log(host).map(\.path)
        #expect((paths.firstIndex(of: a45ReleasePath) ?? .max) < (paths.firstIndex(of: a45LogoutPath) ?? -1), "logout 뒤에 지우면 토큰이 죽어 못 지운다")

        let plain = "a45-out-plain.test"
        let plainStore = a45Store(plain)
        plainStore.signOut()
        #expect(await a45Settle { !a45Sent(plain, a45LogoutPath).isEmpty })
        #expect(a45Sent(plain, a45ReleasePath).isEmpty, "등록하지 않는 실행이 줄을 지웠다")
    }

    // 없으면: 늦게 온 옛 목록이 빼고 다시 읽은 새 목록을 덮는(뺀 기기가 되살아나는) 결함이 초록.
    @Test("늦게 온 옛 목록은 새 목록을 덮지 않는다")
    func staleListIgnored() async throws {
        let host = "a45-stale.test"
        let store = a45Store(host)
        ServerThreeStub.reply(host, a45ListPath, delay: 0.3, a45Devices())
        ServerThreeStub.reply(host, a45ListPath, a45Devices([a45Mac]))
        let slow = Task { await store.performLoadSignedInDevices() }
        try? await Task.sleep(for: .milliseconds(60))
        await store.performLoadSignedInDevices()
        await slow.value
        #expect(store.signedInDevices.map(\.id) == [a45Mac], "옛 목록이 새 목록을 덮었다")
    }

    // 없으면: 줄이 칸 높이(432)를 넘어 창 밖으로 밀리거나 · 맥을 뺄 때 한 줄이 빠지는 결함이 초록.
    @Test("화면: 세 줄 + 확인이 칸 높이 안 · 열 줄은 목록만 스크롤 · 맥을 뺄 때 확인 본문에 한 줄 더")
    func pageFitsBudget() async throws {
        let host = "a45-page.test"
        let store = a45Store(host)
        ServerThreeStub.reply(host, a45ListPath, a45Devices())
        await store.performLoadSignedInDevices()
        store.showsSignedInDevicesInSettings = true
        let three = try a45PageHeight(store)
        store.askRemoveSignedInDevice(a45Phone)
        let confirming = try a45PageHeight(store)
        #expect(confirming > three, "기준선: 확인이 열리면 높아져야 한다")
        #expect(confirming <= SettingsPaneTestKit.budget, "세 줄 + 확인이 칸을 넘는다: \(confirming)")

        store.signedInDevices = (0..<10).map { index in
            SignedInDevice(id: "dddddddd-0000-0000-0000-0000000000\(String(format: "%02d", index))", platform: .macos,
                           name: "맥 \(index)", isCurrent: index == 0)
        }
        store.signedInDeviceConfirmID = nil
        #expect(try a45PageHeight(store) <= SettingsPaneTestKit.budget, "열 줄이 칸을 넘는다")

        let mac = SignedInDevice(id: "m", platform: .macos, name: "작업 맥")
        let phone = SignedInDevice(id: "p", platform: .ios, name: "아이폰")
        #expect(SignedInDeviceRules.confirmBody(mac).count > SignedInDeviceRules.confirmBody(phone).count)
    }
}
