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

        func stored(_ account: String) -> String? {
            lock.lock(); defer { lock.unlock() }
            return items[account].flatMap { String(data: $0, encoding: .utf8) }
        }

        func fail(writes: OSStatus?, deletes: OSStatus?) {
            lock.lock(); defer { lock.unlock() }
            writeFailure = writes
            deleteFailure = deletes
        }

        private static func account(_ query: [String: Any]) -> String { query[kSecAttrAccount as String] as? String ?? "" }

        var api: KeychainAPI {
            KeychainAPI(
                copyMatching: { [self] query in
                    lock.lock(); defer { lock.unlock() }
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
}
