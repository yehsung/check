import CheckCore
import CheckMobileShared
import CheckWidgetsKit
import Foundation
import Security
import Testing
@testable import CheckMobileKit

/// 1.0.27 C03(2026-11-10 리뷰): 키체인이 갱신과 정리 삭제를 **함께** 거절하면 회전 전 토큰이 남는다. 코어 `KeychainTokenVault` 가
/// 그 키를 오염됐다고 적고(메모리 + App Group suite 의 키 이름 표식) 다음 성공한 write 까지 read 가 nil 을 준다. 폰에서는 **위젯의 금고도
/// 같은 표식을 봐야** 낡은 access token 을 쓰지 않는다 — 그 조립(`MobileEnvironment.live` · `WidgetSharedData.live` 가 같은 suite)을
/// 행동으로 잰다. 실제 키체인은 부르지 않는다(가짜 `KeychainAPI`).
@MainActor
@Suite(.serialized) struct V1027TokenVaultPoisonTests {

    /// 가짜 키체인: account → 값. 쓰기(갱신·추가)와 삭제를 원하는 status 로 거절하게 할 수 있다.
    final class FakeKeychain: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String: Data] = [:]
        private var writeFailure: OSStatus?
        private var deleteFailure: OSStatus?
        private var readFailure: OSStatus?

        func stored(_ account: String) -> String? {
            lock.lock(); defer { lock.unlock() }
            return items[account].flatMap { String(data: $0, encoding: .utf8) }
        }

        func fail(writes: OSStatus?, deletes: OSStatus?, reads: OSStatus? = nil) {
            lock.lock(); defer { lock.unlock() }
            writeFailure = writes
            deleteFailure = deletes
            readFailure = reads
        }

        private static func account(_ query: [String: Any]) -> String { query[kSecAttrAccount as String] as? String ?? "" }

        var api: KeychainAPI {
            KeychainAPI(
                copyMatching: { [self] query in
                    lock.lock(); defer { lock.unlock() }
                    if let readFailure { return (readFailure, nil) }
                    guard let data = items[Self.account(query)] else { return (errSecItemNotFound, nil) }
                    return (errSecSuccess, data)
                },
                update: { [self] query, attributes in
                    lock.lock(); defer { lock.unlock() }
                    if let writeFailure { return writeFailure }
                    let account = Self.account(query)
                    guard items[account] != nil else { return errSecItemNotFound }
                    items[account] = attributes[kSecValueData as String] as? Data
                    return errSecSuccess
                },
                add: { [self] attributes in
                    lock.lock(); defer { lock.unlock() }
                    if let writeFailure { return writeFailure }
                    items[Self.account(attributes)] = attributes[kSecValueData as String] as? Data
                    return errSecSuccess
                },
                delete: { [self] query in
                    lock.lock(); defer { lock.unlock() }
                    if let deleteFailure { return deleteFailure }
                    return items.removeValue(forKey: Self.account(query)) == nil ? errSecItemNotFound : errSecSuccess
                }
            )
        }
    }

    private func vault(_ keychain: FakeKeychain, storage: AingSharedStorage) -> KeychainTokenVault {
        KeychainTokenVault(service: AingKeychain.service, accessGroup: nil, markerDefaults: storage.defaults, api: keychain.api)
    }

    @Test("앱 금고가 오염시킨 access token 을 위젯 금고(같은 App Group suite)도 없다고 본다 · 앱의 다음 성공한 write 뒤에는 새 토큰을 쓴다")
    func widgetHonoursTheAppsPoisonMarker() {
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: "none", storage: storage) }
        let now = MobileClock.demoInstant
        storage.defaults.set("u1", forKey: AingSharedKeys.userID)
        let keychain = FakeKeychain()
        let app = vault(keychain, storage: storage)
        let widget = WidgetSharedData(storage: storage, vault: vault(keychain, storage: storage), now: { now })

        let old = BaseStub.jwt(exp: now.addingTimeInterval(600), salt: "old")
        app.write(old, key: AingKeychain.accessTokenKey)
        #expect(widget.usableAccessToken() == old)

        keychain.fail(writes: errSecInteractionNotAllowed, deletes: errSecInteractionNotAllowed)
        app.write(BaseStub.jwt(exp: now.addingTimeInterval(3600), salt: "rotated"), key: AingKeychain.accessTokenKey)
        #expect(keychain.stored(AingKeychain.accessTokenKey) == old, "전제: 낡은 토큰이 키체인에 남았다")
        #expect(widget.usableAccessToken() == nil, "위젯이 앱이 못 지운 낡은 토큰을 썼다")

        // ★ 기준선 갈림: 표식 자리가 다른 금고(다른 suite)로는 같은 키체인에서 낡은 토큰이 그대로 보인다.
        let otherStorage = BaseStub.makeStorage("other")
        defer { BaseStub.tearDown(host: "none", storage: otherStorage) }
        otherStorage.defaults.set("u1", forKey: AingSharedKeys.userID)
        let blind = WidgetSharedData(storage: otherStorage, vault: vault(keychain, storage: otherStorage), now: { now })
        #expect(blind.usableAccessToken() == old)

        keychain.fail(writes: nil, deletes: nil)
        let fresh = BaseStub.jwt(exp: now.addingTimeInterval(3600), salt: "fresh")
        app.write(fresh, key: AingKeychain.accessTokenKey)
        #expect(widget.usableAccessToken() == fresh)
    }

    @Test("회전한 refresh 의 write 와 정리 삭제가 함께 거절된 뒤 실행 복원은 낡은 refresh 를 싣지 않는다")
    func launchDoesNotRestoreAPoisonedRefreshToken() async {
        let host = BaseStub.makeHost("v1027-poison")
        MobileStubURLProtocol.register(host: host, responder: BaseSessionHardeningTests.server())
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: host, storage: storage) }
        let vault = InMemoryTokenVault()
        vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600)), key: AingKeychain.accessTokenKey)
        vault.write("r1", key: AingKeychain.refreshTokenKey)
        storage.defaults.set("user-1", forKey: AingSharedKeys.userID)
        vault.failsWrites = true
        vault.failsDeletes = true
        vault.write("r2", key: AingKeychain.refreshTokenKey)
        vault.failsWrites = false
        vault.failsDeletes = false
        #expect(vault.storedValue(AingKeychain.refreshTokenKey) == "r1", "전제: 회전 전 refresh 가 남았다")

        let session = MobileSessionStore(
            service: BaseStub.makeService(host: host), vault: vault, storage: storage, appInfo: BaseStub.appInfo,
            installationID: BaseSessionHardeningTests.installation, clock: BaseTestClock().clock)
        session.clientReleaseTimeoutSeconds = 0
        await session.launch()

        #expect(session.phase == .signedIn)
        #expect(session.session?.refreshToken == nil, "회전 전 refresh(\(session.session?.refreshToken ?? "nil"))로 복원했다")
    }

    // MARK: 2차(12-18 리뷰 nit) — access 만 오염 · 정리 장부 · 설치 식별자

    @Test("회전이 access 에서만 실패하고 refresh 는 써졌으면 실행이 그 refresh 로 갱신해 로그인을 지킨다(기준선: refresh 도 오염이면 로그인 화면)")
    func launchRefreshesWhenOnlyTheAccessKeyIsPoisoned() async throws {
        // 리뷰 C03 nit(MobileSessionStore.swift:1214): access write 와 정리 삭제가 함께 거절되고 refresh write 는 성공한 뒤 앱이 죽으면,
        // 다음 실행의 restoredSession 이 access 가 없다고 맞는 refresh 를 버려 재로그인이 됐다.
        let fresh = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(7200), salt: "fresh")
        func launch(refreshAlsoFails: Bool, label: String) async -> (MobileSessionStore, InMemoryTokenVault, [MobileStubRequest]) {
            let host = BaseStub.makeHost(label)
            MobileStubURLProtocol.register(host: host, responder: BaseSessionHardeningTests.server { request in
                request.path == "/auth/v1/token" ? BaseStub.authResponse(access: fresh, refresh: "r3", userID: "user-1") : nil
            })
            let storage = BaseStub.makeStorage(label)
            defer { BaseStub.tearDown(host: host, storage: storage) }
            let vault = InMemoryTokenVault()
            vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), salt: "a1"), key: AingKeychain.accessTokenKey)
            vault.write("r1", key: AingKeychain.refreshTokenKey)
            storage.defaults.set("user-1", forKey: AingSharedKeys.userID)
            // 회전 persist(): access 먼저 — 갱신·정리 삭제가 함께 거절된다. 이어서 refresh(키체인이 풀렸으면 성공).
            vault.failsWrites = true
            vault.failsDeletes = true
            vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(7200), salt: "a2"), key: AingKeychain.accessTokenKey)
            if !refreshAlsoFails {
                vault.failsWrites = false
                vault.failsDeletes = false
            }
            vault.write("r2", key: AingKeychain.refreshTokenKey)
            vault.failsWrites = false
            vault.failsDeletes = false

            let session = MobileSessionStore(
                service: BaseStub.makeService(host: host), vault: vault, storage: storage, appInfo: BaseStub.appInfo,
                installationID: BaseSessionHardeningTests.installation, clock: BaseTestClock().clock)
            session.clientReleaseTimeoutSeconds = 0
            await session.launch()
            await session.pendingDeviceRegistration?.value
            await session.pendingProfileRefresh?.value
            await session.pendingBootstrap?.value
            return (session, vault, baseRequests(host: host))
        }

        let (session, vault, requests) = await launch(refreshAlsoFails: false, label: "v1027-access-only")
        #expect(vault.isPoisoned(AingKeychain.accessTokenKey) == false, "갱신한 새 토큰의 write 가 표식을 지우지 않았다")
        #expect(session.phase == .signedIn, "맞는 refresh 가 있는데 로그인 화면으로 떨어졌다(\(session.phase))")
        #expect(session.session?.accessToken == fresh)
        #expect(session.session?.refreshToken == "r3")
        #expect(vault.read(AingKeychain.accessTokenKey) == fresh)
        let grant = try #require(requests.first { $0.path == "/auth/v1/token" }, "실행이 갱신하지 않았다")
        #expect(grant.bodyText.contains(#""refresh_token":"r2""#), "금고의 맞는 refresh(r2)로 갱신해야 한다")
        // 자리표시는 서버로 나가지 않았다 — 실행 갱신이 먼저 돌았다.
        let placeholder = SupabaseSession.expiredAccessTokenPlaceholder
        #expect(!requests.contains { BaseStub.bearer($0).contains(placeholder) }, "만료된 자리표시를 실은 요청이 나갔다")

        // ★ 기준선 갈림: refresh 도 함께 거절됐으면 맞는 refresh 가 없다 — 로그인 화면 · 갱신 요청 없음.
        let (both, _, bothRequests) = await launch(refreshAlsoFails: true, label: "v1027-both")
        #expect(both.phase == .signedOut)
        #expect(!bothRequests.contains { $0.path == "/auth/v1/token" })
    }

    @Test("로그아웃 정리 장부는 갱신·삭제가 함께 거절돼도 못 갚은 줄을 잃지 않는다 — 앱 금고 조립(makeVault) 기준(기준선: 규칙 밖에 두지 않으면 E2 가 사라진다)")
    func signOutLedgerKeepsPendingEntriesUnderADoubleFailure() {
        // 리뷰 C03 nit(MobileSignOutCleanup.swift:40): [E1, E2] 에서 E1 을 갚고 [E2] 를 쓰다 갱신·삭제가 함께 거절되면 오염돼 load 가 [] 를 주고,
        // 다음 로그아웃의 성공한 write 가 [E3] 으로 덮어 E2 가 영영 사라졌다 — 그 계정의 기기 행이 APNs 토큰을 든 채 남아 앞 계정 메시지가 잠금 화면에 뜬다.
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: "none", storage: storage) }
        let now = MobileClock.demoInstant
        func entry(_ id: String) -> MobileSignOutCleanup {
            MobileSignOutCleanup(id: id, userID: "user-\(id)", accessToken: "a-\(id)", refreshToken: "r-\(id)", createdAt: now)
        }
        /// 장부 시나리오 한 판: [E1, E2] → E1 갚음(이중 실패) → 키체인 회복 → 다음 로그아웃이 E3 을 더한다.
        func ledgerIDs(after vault: KeychainTokenVault, _ keychain: FakeKeychain) -> (afterFailure: [String], afterNextSignOut: [String]) {
            MobileSignOutCleanupLedger.save([entry("E1"), entry("E2")], to: vault)
            keychain.fail(writes: errSecInteractionNotAllowed, deletes: errSecInteractionNotAllowed)
            MobileSignOutCleanupLedger.update(vault) { $0.removeAll { $0.id == "E1" } }
            let afterFailure = MobileSignOutCleanupLedger.load(vault).map(\.id)
            keychain.fail(writes: nil, deletes: nil)
            MobileSignOutCleanupLedger.update(vault) { $0.append(entry("E3")) }
            return (afterFailure, MobileSignOutCleanupLedger.load(vault).map(\.id))
        }

        let keychain = FakeKeychain()
        let app = MobileEnvironment.makeVault(markerDefaults: storage.defaults, api: keychain.api)
        let kept = ledgerIDs(after: app, keychain)
        #expect(kept.afterFailure == ["E1", "E2"], "못 갚은 E2 가 든 옛 장부를 감췄다")
        #expect(kept.afterNextSignOut == ["E1", "E2", "E3"], "E2 가 사라졌다 — 그 기기 행은 다시 안 지워진다")
        #expect(!app.isPoisoned(AingKeychain.signOutCleanupKey))
        // 토큰 칸은 같은 금고에서 여전히 '없다 > 낡았다'다.
        app.write("t1", key: AingKeychain.accessTokenKey)
        keychain.fail(writes: errSecInteractionNotAllowed, deletes: errSecInteractionNotAllowed)
        app.write("t2", key: AingKeychain.accessTokenKey)
        keychain.fail(writes: nil, deletes: nil)
        #expect(app.read(AingKeychain.accessTokenKey) == nil)

        // ★ 기준선 갈림: 장부 칸을 규칙 밖에 두지 않은 금고(1차 조립)로는 같은 순서에서 E2 가 사라진다 — 위 결과는 staleTolerantKeys 덕이다.
        let otherStorage = BaseStub.makeStorage("plain")
        defer { BaseStub.tearDown(host: "none", storage: otherStorage) }
        let plainKeychain = FakeKeychain()
        let lost = ledgerIDs(after: vault(plainKeychain, storage: otherStorage), plainKeychain)
        #expect(lost.afterFailure.isEmpty)
        #expect(lost.afterNextSignOut == ["E3"])
    }

    @Test("잠긴 키체인 실행(첫 잠금 해제 전 백그라운드)에서 설치 식별자를 못 읽어도 다음 실행은 원래 id 를 쓴다(기준선: 오염 규칙이면 새 id 로 바뀐다)")
    func installationIDSurvivesALockedLaunch() {
        // 무음 푸시로 첫 잠금 해제 전에 깨면 키체인 읽기·쓰기·삭제가 다 거절된다(errSecInteractionNotAllowed). 1차 C03 에서는 그때의 새 id write
        // 실패가 설치 식별자 칸을 오염시켜, 잠금 해제 뒤 실행이 원래 id 를 감추고 새 id 를 키체인에 써 기기 행이 하나 늘었다(C03 전에는 원래 id).
        let original = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        let fresh = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!
        func relaunchedID(_ makeVault: (UserDefaults, KeychainAPI) -> KeychainTokenVault, label: String) -> (locked: String, next: String) {
            let storage = BaseStub.makeStorage(label)
            defer { BaseStub.tearDown(host: "none", storage: storage) }
            let keychain = FakeKeychain()
            makeVault(storage.defaults, keychain.api).write(original, key: AingKeychain.installationIDKey)
            keychain.fail(writes: errSecInteractionNotAllowed, deletes: errSecInteractionNotAllowed, reads: errSecInteractionNotAllowed)
            let locked = InstallationID.current(store: makeVault(storage.defaults, keychain.api), fallback: storage.defaults,
                                                makeUUID: { fresh })
            keychain.fail(writes: nil, deletes: nil, reads: nil)
            let next = InstallationID.current(store: makeVault(storage.defaults, keychain.api), fallback: storage.defaults,
                                              makeUUID: { UUID() })
            return (locked, next)
        }

        let app = relaunchedID({ MobileEnvironment.makeVault(markerDefaults: $0, api: $1) }, label: "v1027-install-app")
        #expect(app.locked == fresh.uuidString.lowercased(), "전제: 잠긴 실행은 원래 id 를 못 읽었다")
        #expect(app.next == original, "잠금 해제 뒤 실행이 원래 설치 식별자를 버렸다 — 기기 행이 는다")

        // ★ 기준선 갈림: 설치 식별자 칸을 규칙 밖에 두지 않은 금고(1차 조립)로는 잠긴 실행의 표식이 원래 id 를 감춘다.
        let plain = relaunchedID({ KeychainTokenVault(service: AingKeychain.service, accessGroup: nil, markerDefaults: $0, api: $1) },
                                 label: "v1027-install-plain")
        #expect(plain.next == fresh.uuidString.lowercased())
    }

    @Test("실제 앱 조립(live)은 금고를 makeVault 로 만든다 — 위 시험이 재는 조립이 출시 조립이다")
    func liveEnvironmentBuildsTheVaultThroughMakeVault() throws {
        // live() 는 실제 키체인 · App Group 을 만져 시험에서 부를 수 없다 — 조립 줄을 소스 계약으로 묶는다(주석은 걷고 본다).
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let raw = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/App/MobileEnvironment.swift"), encoding: .utf8)
        let code = stripComments(raw).filter { !$0.isWhitespace }
        let live = try #require(code.range(of: "packagestaticfunclive("), "live() 조립을 못 찾았다")
        let body = code[live.lowerBound...]
        #expect(body.contains("letvault=makeVault(markerDefaults:storage.defaults)"), "live() 가 makeVault 를 지나지 않는다")
        #expect(code.components(separatedBy: "KeychainTokenVault(").count - 1 == 1, "앱 금고를 만드는 자리가 makeVault 밖에 또 있다")
        #expect(code.contains("staleTolerantKeys:AingKeychain.staleTolerantKeys"))
        #expect(AingKeychain.staleTolerantKeys == [AingKeychain.signOutCleanupKey, AingKeychain.installationIDKey])
        #expect(!AingKeychain.staleTolerantKeys.contains(AingKeychain.accessTokenKey))
        #expect(!AingKeychain.staleTolerantKeys.contains(AingKeychain.refreshTokenKey))
    }

    // MARK: 3차(12-18 리뷰 important) — 실행 갱신이 일시 실패해 자리표시가 서버에 닿아도 401 이 갱신으로 이어진다

    @Test("실행 갱신이 오프라인으로 실패해 자리표시를 쥔 채 들어가도 서버의 401 PGRST301(서명 거절)이 갱신 · 재시도로 이어진다(기준선: 그 갱신이 치명이면 1차처럼 로그아웃)")
    func placeholderRecoversThroughTheServer401AfterAnOfflineLaunch() async throws {
        // 리뷰 C03 2차 important: 코어 `serviceError` 가 PostgREST `code` 를 못 봐 자리표시가 받는 401 PGRST301 'JWSError JWSInvalidSignature' 를
        // `.authMessage` 로 접었다 — `withMobileSessionRetry` 가 갱신하지 않아 다음 실행까지 모든 요청이 실패했다(실행 갱신이 일시 실패한 길).
        let fresh = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(7200), salt: "fresh")
        let placeholder = "Bearer \(SupabaseSession.expiredAccessTokenPlaceholder)"
        let signatureRejected = MobileStubResponse.json(
            #"{"code":"PGRST301","details":null,"hint":null,"message":"JWSError JWSInvalidSignature"}"#, status: 401)
        func launch(afterOffline grant: MobileStubResponse, label: String) async -> (MobileSessionStore, InMemoryTokenVault, [MobileStubRequest]) {
            let host = BaseStub.makeHost(label)
            let grants = BaseLockedBox(0)
            MobileStubURLProtocol.register(host: host, responder: BaseSessionHardeningTests.server { request in
                if request.path == "/auth/v1/token" {
                    var attempt = 0
                    grants.mutate { $0 += 1; attempt = $0 }
                    // 첫 grant(실행 갱신)는 오프라인 — 일시 실패라 자리표시를 쥔 채 로그인 상태로 들어간다.
                    return attempt == 1 ? .networkFailure() : grant
                }
                return BaseStub.bearer(request) == placeholder ? signatureRejected : nil
            })
            let storage = BaseStub.makeStorage(label)
            defer { BaseStub.tearDown(host: host, storage: storage) }
            let vault = InMemoryTokenVault()
            vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), salt: "a1"), key: AingKeychain.accessTokenKey)
            vault.write("r1", key: AingKeychain.refreshTokenKey)
            storage.defaults.set("user-1", forKey: AingSharedKeys.userID)
            // 회전 persist(): access 의 갱신 · 정리 삭제가 함께 거절되고(오염) refresh write 는 성공했다.
            vault.failsWrites = true
            vault.failsDeletes = true
            vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(7200), salt: "a2"), key: AingKeychain.accessTokenKey)
            vault.failsWrites = false
            vault.failsDeletes = false
            vault.write("r2", key: AingKeychain.refreshTokenKey)

            let session = MobileSessionStore(
                service: BaseStub.makeService(host: host), vault: vault, storage: storage, appInfo: BaseStub.appInfo,
                installationID: BaseSessionHardeningTests.installation, clock: BaseTestClock().clock)
            session.clientReleaseTimeoutSeconds = 0
            await session.launch()
            await session.pendingDeviceRegistration?.value
            await session.pendingProfileRefresh?.value
            await session.pendingBootstrap?.value
            return (session, vault, baseRequests(host: host))
        }

        let (session, vault, requests) = await launch(
            afterOffline: BaseStub.authResponse(access: fresh, refresh: "r3", userID: "user-1"), label: "v1027-placeholder-401")
        #expect(requests.contains { $0.path != "/auth/v1/token" && BaseStub.bearer($0) == placeholder },
                "전제: 실행 갱신이 실패해 자리표시가 서버에 닿았다")
        #expect(session.phase == .signedIn, "맞는 refresh 가 있는데 로그인 화면으로 떨어졌다(\(session.phase))")
        #expect(session.session?.accessToken == fresh, "자리표시를 쥔 채 남았다 — 401 이 갱신으로 이어지지 않았다")
        #expect(session.session?.refreshToken == "r3")
        #expect(vault.read(AingKeychain.accessTokenKey) == fresh)
        #expect(vault.isPoisoned(AingKeychain.accessTokenKey) == false, "갱신한 새 토큰의 write 가 표식을 지우지 않았다")
        let grants = requests.filter { $0.path == "/auth/v1/token" }
        #expect(grants.count >= 2, "401 뒤 갱신하지 않았다(grant \(grants.count)번)")
        #expect(grants.dropFirst().first?.bodyText.contains(#""refresh_token":"r2""#) == true, "금고의 맞는 refresh(r2)로 갱신해야 한다")
        #expect(requests.contains { $0.path != "/auth/v1/token" && BaseStub.bearer($0) == "Bearer \(fresh)" }, "새 토큰으로 다시 묻지 않았다")

        // ★ 기준선 갈림: 401 뒤 갱신이 치명(회전 전 토큰 · 세션 가족 폐기)이면 1차처럼 로그아웃 — 금고의 토큰도 비운다.
        let (revoked, revokedVault, revokedRequests) = await launch(afterOffline: BaseStub.invalidGrant, label: "v1027-placeholder-401-revoked")
        #expect(revokedRequests.filter { $0.path == "/auth/v1/token" }.count >= 2, "401 뒤 갱신을 시도하지 않았다")
        #expect(revoked.phase == .signedOut, "거절된 refresh 를 쥔 채 남았다(\(revoked.phase))")
        #expect(revoked.session == nil)
        #expect(revokedVault.read(AingKeychain.accessTokenKey) == nil)
        #expect(revokedVault.read(AingKeychain.refreshTokenKey) == nil)
    }
}
