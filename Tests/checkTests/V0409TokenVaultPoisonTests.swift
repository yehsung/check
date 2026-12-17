import Foundation
import Security
import Testing
@testable import check
@testable import CheckCore

// MARK: - 0.4.9 C03: 키체인이 갱신과 정리 삭제를 **함께** 거절하면 낡은 토큰이 남는다
//
// 재현하는 결함(2026-11-10 리뷰 C03): `KeychainTokenVault.write` 는 갱신·추가가 실패하면 낡은 값을 지우려고 `SecItemDelete` 를
// 부르지만 그 결과를 보지 않았다. 삭제까지 거절되면(잠긴 키체인 · ACL) 회전 전 refresh token 이 그대로 남고, 다음 실행의 복원이
// 그것으로 grant 를 쳐 GoTrue reuse-detection 이 근무 중 강제 로그아웃을 만든다. 테스트 금고(InMemory)는 실패하면 늘 지워서
// 이 조합을 흉내 낼 수 없었다.
//
// 여기 테스트는 **실제 키체인을 절대 부르지 않는다** — `KeychainAPI` 에 가짜를 넣는다(서명 안 된 러너가 로그인 키체인을 오염시키지 않게).

/// 가짜 키체인: account → 값. 갱신·추가·삭제·읽기를 각각 원하는 status 로 거절하게 할 수 있다.
private final class V0409FakeKeychain: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    private var updateFailure: OSStatus?
    private var addFailure: OSStatus?
    private var deleteFailure: OSStatus?
    private(set) var deleteCalls = 0

    func seed(_ value: String, account: String) {
        lock.lock(); defer { lock.unlock() }
        items[account] = Data(value.utf8)
    }

    /// 실제로 남아 있는 값(금고가 감추는 낡은 값까지).
    func stored(_ account: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return items[account].flatMap { String(data: $0, encoding: .utf8) }
    }

    func failWrites(_ status: OSStatus?) {
        lock.lock(); defer { lock.unlock() }
        updateFailure = status
        addFailure = status
    }

    func failDeletes(_ status: OSStatus?) {
        lock.lock(); defer { lock.unlock() }
        deleteFailure = status
    }

    var deletes: Int {
        lock.lock(); defer { lock.unlock() }
        return deleteCalls
    }

    private static func account(_ query: [String: Any]) -> String {
        query[kSecAttrAccount as String] as? String ?? ""
    }

    var api: KeychainAPI {
        KeychainAPI(
            copyMatching: { [self] query in
                lock.lock(); defer { lock.unlock() }
                guard let data = items[Self.account(query)] else { return (errSecItemNotFound, nil) }
                return (errSecSuccess, data)
            },
            update: { [self] query, attributes in
                lock.lock(); defer { lock.unlock() }
                if let updateFailure { return updateFailure }
                let account = Self.account(query)
                guard items[account] != nil else { return errSecItemNotFound }
                items[account] = attributes[kSecValueData as String] as? Data
                return errSecSuccess
            },
            add: { [self] attributes in
                lock.lock(); defer { lock.unlock() }
                if let addFailure { return addFailure }
                let account = Self.account(attributes)
                guard items[account] == nil else { return errSecDuplicateItem }
                items[account] = attributes[kSecValueData as String] as? Data
                return errSecSuccess
            },
            delete: { [self] query in
                lock.lock(); defer { lock.unlock() }
                deleteCalls += 1
                if let deleteFailure { return deleteFailure }
                return items.removeValue(forKey: Self.account(query)) == nil ? errSecItemNotFound : errSecSuccess
            }
        )
    }
}

private let v0409Service = "kingcheck.v0409-test"

private func v0409Vault(_ keychain: V0409FakeKeychain, markers: UserDefaults) -> KeychainTokenVault {
    KeychainTokenVault(service: v0409Service, accessGroup: nil, markerDefaults: markers, api: keychain.api)
}

private func v0409Markers(_ defaults: UserDefaults) -> [String] {
    defaults.stringArray(forKey: KeychainTokenVault.poisonMarkerKey(service: v0409Service)) ?? []
}

@MainActor
private func v0409Store(defaults: UserDefaults, vault: TokenVault) -> WorkTimerStore {
    WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: defaults,
        tokenVault: vault,
        workspaceNotifications: nil
    )
}

@Suite("0.4.9 C03 — 갱신·삭제가 함께 거절된 키는 오염 표식으로 감춘다")
struct V0409TokenVaultPoisonTests {

    @Test("갱신과 정리 삭제가 함께 거절되면 read 는 nil 이다 — 낡은 값은 가짜 키체인에 남아 있다(기준선: 삭제가 되면 오염도 없다)")
    func updateAndDeleteDoubleFailureHidesTheStaleValue() {
        let markers = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let vault = v0409Vault(keychain, markers: markers)
        vault.write("v1", key: "k")
        #expect(vault.read("k") == "v1")

        keychain.failWrites(errSecInteractionNotAllowed)
        keychain.failDeletes(errSecInteractionNotAllowed)
        vault.write("v2", key: "k")

        #expect(keychain.stored("k") == "v1", "전제: 낡은 값이 정말 남았다(남지 않았으면 이 시험은 아무것도 재지 않는다)")
        #expect(vault.read("k") == nil, "회전 전 값을 돌려줬다 — 다음 grant 가 reuse-detection 으로 세션 가족을 죽인다")
        #expect(vault.isPoisoned("k"))
        // 표식은 키 이름뿐이다(비밀 값이 defaults 평문으로 새지 않는다).
        #expect(v0409Markers(markers) == ["k"])
        let plist = markers.dictionaryRepresentation().values.map { "\($0)" }.joined(separator: " ")
        #expect(!plist.contains("v1") && !plist.contains("v2"), "토큰 값이 defaults 에 적혔다")

        // ★ 기준선 갈림: 정리 삭제가 되면(옛 계약) 오염 없이 그냥 비어 있다.
        let cleanKeychain = V0409FakeKeychain()
        let cleanMarkers = CheckTestScratch.defaults("clean")
        let clean = v0409Vault(cleanKeychain, markers: cleanMarkers)
        clean.write("v1", key: "k")
        cleanKeychain.failWrites(errSecInteractionNotAllowed)
        clean.write("v2", key: "k")
        #expect(cleanKeychain.stored("k") == nil)
        #expect(clean.read("k") == nil)
        #expect(!clean.isPoisoned("k"))
        #expect(v0409Markers(cleanMarkers).isEmpty)
    }

    @Test("오염된 키의 read 는 지우기를 다시 해 보고, 다음 성공한 write 가 표식을 지운다")
    func successfulWriteClearsThePoison() {
        let markers = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let vault = v0409Vault(keychain, markers: markers)
        vault.write("v1", key: "k")
        keychain.failWrites(errSecInteractionNotAllowed)
        keychain.failDeletes(errSecInteractionNotAllowed)
        vault.write("v2", key: "k")
        #expect(vault.read("k") == nil)

        // 키체인이 돌아왔다: read 가 낡은 값을 지운다 — 그래도 표식은 다음 성공한 write 까지 남는다.
        keychain.failWrites(nil)
        keychain.failDeletes(nil)
        let deletesBefore = keychain.deletes
        #expect(vault.read("k") == nil)
        #expect(keychain.deletes == deletesBefore + 1, "오염된 키의 read 가 지우기를 다시 해 보지 않았다")
        #expect(keychain.stored("k") == nil)
        #expect(vault.isPoisoned("k"))

        vault.write("v3", key: "k")
        #expect(vault.read("k") == "v3")
        #expect(!vault.isPoisoned("k"))
        #expect(v0409Markers(markers).isEmpty, "성공한 write 뒤에도 표식이 남았다")
    }

    @Test("delete 가 거절돼도 오염이다 — 로그아웃한 앞 세션의 토큰을 다음 read 가 돌려주지 않는다")
    func deleteFailurePoisons() {
        let markers = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let vault = v0409Vault(keychain, markers: markers)
        vault.write("v1", key: "k")
        keychain.failDeletes(errSecInteractionNotAllowed)

        vault.delete("k")

        #expect(keychain.stored("k") == "v1")
        #expect(vault.read("k") == nil)
        #expect(v0409Markers(markers) == ["k"])
        // 없는 항목의 삭제(errSecItemNotFound)는 성공이다 — 멱등 삭제가 오염을 만들지 않는다.
        keychain.failDeletes(nil)
        vault.delete("other")
        #expect(!vault.isPoisoned("other"))
    }

    @Test("표식은 새 인스턴스(다음 실행 · 폰 위젯)도 지킨다 — 남의 표식으로는 지우지 않는다 · 성공한 write 까지")
    func markerSurvivesANewInstance() {
        let markers = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let first = v0409Vault(keychain, markers: markers)
        first.write("v1", key: "k")
        keychain.failWrites(errSecInteractionNotAllowed)
        keychain.failDeletes(errSecInteractionNotAllowed)
        first.write("v2", key: "k")

        // 다음 실행: 키체인은 멀쩡해졌고 낡은 값은 그대로 있다.
        keychain.failWrites(nil)
        keychain.failDeletes(nil)
        let relaunched = v0409Vault(keychain, markers: markers)
        let deletesBefore = keychain.deletes
        #expect(relaunched.read("k") == nil, "새 인스턴스가 낡은 값을 돌려줬다(표식을 안 본다)")
        #expect(relaunched.isPoisoned("k"))
        #expect(keychain.deletes == deletesBefore, "남의 표식만 보고 지웠다 — 위젯이 앱이 새로 쓴 값을 지울 수 있다")
        #expect(keychain.stored("k") == "v1")

        relaunched.write("v3", key: "k")
        #expect(relaunched.read("k") == "v3")
        #expect(v0409Markers(markers).isEmpty)
        // ★ 기준선 갈림: 표식 자리가 다르면(다른 suite) 새 인스턴스는 표식을 모른다 — 위 nil 은 표식 덕이다.
        let elsewhere = v0409Vault(keychain, markers: CheckTestScratch.defaults("elsewhere"))
        #expect(elsewhere.read("k") == "v3")
    }

    @Test("InMemoryTokenVault 의 failsDeletes 가 그 실패 쌍을 흉내 낸다(폰·맥 행동 시험용)")
    func inMemoryVaultModelsTheFailurePair() {
        let vault = InMemoryTokenVault()
        vault.write("v1", key: "k")
        vault.failsWrites = true
        vault.failsDeletes = true
        vault.write("v2", key: "k")
        #expect(vault.storedValue("k") == "v1")
        #expect(vault.read("k") == nil)
        #expect(vault.isPoisoned("k"))

        vault.failsWrites = false
        vault.write("v3", key: "k")
        #expect(vault.read("k") == "v3")
        #expect(!vault.isPoisoned("k"))

        vault.delete("k")   // failsDeletes 그대로 — 값이 남고 오염
        #expect(vault.storedValue("k") == "v3")
        #expect(vault.read("k") == nil)
    }

    // MARK: 맥 복원 — defaults 의 옛 refresh 사본도 표식을 따른다

    @MainActor
    @Test("refresh 키가 오염됐으면 restoredSession 은 금고의 낡은 값도 defaults 의 옛 사본도 쓰지 않는다(기준선: 오염이 없으면 옛 사본 폴백)")
    func restoredSessionDoesNotFallBackToTheLegacyCopyForAPoisonedRefresh() {
        let defaults = CheckTestScratch.defaults()
        defaults.set("legacy-refresh", forKey: WorkTimerStore.refreshTokenKey)
        defaults.set("00000000-0000-0000-0000-000000000002", forKey: WorkTimerStore.userIDKey)
        let vault = InMemoryTokenVault()
        vault.write("vault-access", key: WorkTimerStore.accessTokenKey)
        vault.write("rotated-1", key: WorkTimerStore.refreshTokenKey)
        // 회전한 rotated-2 를 쓰다가 갱신·정리 삭제가 함께 거절됐다.
        vault.failsWrites = true
        vault.failsDeletes = true
        vault.write("rotated-2", key: WorkTimerStore.refreshTokenKey)
        vault.failsWrites = false
        vault.failsDeletes = false

        let restored = WorkTimerStore.restoredSession(from: defaults, vault: vault)

        #expect(restored?.accessToken == "vault-access")
        #expect(restored?.refreshToken == nil, "낡은 refresh(\(restored?.refreshToken ?? "nil"))로 복원했다")
        // 이행이 옛 사본을 금고에 되살리지 않았다(되살리면 그 성공한 write 가 표식을 지운다).
        #expect(vault.isPoisoned(WorkTimerStore.refreshTokenKey))
        #expect(defaults.string(forKey: WorkTimerStore.refreshTokenKey) == "legacy-refresh")

        // ★ 기준선 갈림: 같은 자리에서 오염이 없으면 폴백이 옛 사본을 집는다 — 위 nil 은 표식이 막은 것이다.
        let healthyDefaults = CheckTestScratch.defaults("healthy")
        healthyDefaults.set("legacy-refresh", forKey: WorkTimerStore.refreshTokenKey)
        healthyDefaults.set("00000000-0000-0000-0000-000000000002", forKey: WorkTimerStore.userIDKey)
        let healthyVault = InMemoryTokenVault()
        healthyVault.write("vault-access", key: WorkTimerStore.accessTokenKey)
        healthyVault.failsWrites = true
        let fallback = WorkTimerStore.restoredSession(from: healthyDefaults, vault: healthyVault)
        #expect(fallback?.refreshToken == "legacy-refresh")
    }

    @MainActor
    @Test("다음 실행(새 금고 인스턴스 · 같은 defaults)의 스토어도 오염된 refresh 로 복원하지 않는다")
    func relaunchedStoreHonoursThePersistedMarker() {
        let defaults = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let session = SupabaseSession(accessToken: "access-1", refreshToken: "refresh-1",
                                      userID: "00000000-0000-0000-0000-000000000002")
        let first = v0409Store(defaults: defaults, vault: v0409Vault(keychain, markers: defaults))
        first.persistSession(session)
        keychain.failWrites(errSecInteractionNotAllowed)
        keychain.failDeletes(errSecInteractionNotAllowed)
        first.persistSession(SupabaseSession(accessToken: "access-2", refreshToken: "refresh-2", userID: session.userID))
        #expect(keychain.stored(WorkTimerStore.refreshTokenKey) == "refresh-1", "전제: 낡은 refresh 가 남았다")

        keychain.failWrites(nil)
        keychain.failDeletes(nil)
        let relaunched = v0409Store(defaults: defaults, vault: v0409Vault(keychain, markers: defaults))

        // 갱신이 통째로 거절된 회전이라 access · refresh 둘 다 오염됐다 — 세션을 세우지 않는다(재로그인 화면 = '없다').
        #expect(relaunched.session == nil, "다음 실행이 회전 전 토큰(\(relaunched.session?.refreshToken ?? "nil"))으로 복원했다")

        // ★ 기준선 갈림: 표식을 모르는 금고(다른 suite)로는 같은 키체인에서 회전 전 refresh-1 이 그대로 살아난다 — 위 nil 은 표식 덕이다.
        let blind = v0409Store(defaults: defaults, vault: v0409Vault(keychain, markers: CheckTestScratch.defaults("blind")))
        #expect(blind.session?.refreshToken == "refresh-1")
    }

    @MainActor
    @Test("이번 실행의 이행 write 가 오염시킨 refresh 는 폴백을 막지 않는다 — 그 사본이 방금 쓰려던 값이다(다음 실행부터 막는다)")
    func migrationFailureThisLaunchStillUsesTheLegacyCopy() {
        let defaults = CheckTestScratch.defaults()
        defaults.set("legacy-access", forKey: WorkTimerStore.accessTokenKey)
        defaults.set("legacy-refresh", forKey: WorkTimerStore.refreshTokenKey)
        defaults.set("00000000-0000-0000-0000-000000000002", forKey: WorkTimerStore.userIDKey)
        let vault = InMemoryTokenVault()
        vault.failsWrites = true
        vault.failsDeletes = true

        let restored = WorkTimerStore.restoredSession(from: defaults, vault: vault)
        #expect(restored?.refreshToken == "legacy-refresh")
        #expect(vault.isPoisoned(WorkTimerStore.refreshTokenKey))

        let next = WorkTimerStore.restoredSession(from: defaults, vault: vault)
        #expect(next?.refreshToken == nil)
    }
}
