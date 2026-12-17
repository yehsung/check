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

/// 〔C03 3차〕 스텁 서버(`URLProtocolStub` — 호스트로 응답을 고른다)를 보는 맥 스토어. 금고 · defaults 는 시험이 준비한 것.
@MainActor
private func v0409Store(defaults: UserDefaults, vault: TokenVault, host: String) -> WorkTimerStore {
    WorkTimerStore(
        service: SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!,
            anonKey: "anon-test-key",
            session: URLSession(configuration: .stubbed)
        ),
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults,
        tokenVault: vault,
        workspaceNotifications: nil
    )
}

/// 〔C03 3차〕 회전 persist 가 access 에서만 실패한 맥(갱신 · 정리 삭제가 함께 거절 → access 오염 · refresh write 는 성공)의 키체인과 표식 자리.
/// 다음 실행의 복원은 (만료 자리표시 access · 맞는 refresh-2)다(2차 `accessOnlyPoisonKeepsTheGoodRefresh` 와 같은 준비).
@MainActor
private func v0409AccessOnlyRotation(label: String) -> (V0409FakeKeychain, UserDefaults) {
    let defaults = CheckTestScratch.defaults(label)
    let keychain = V0409FakeKeychain()
    let vault = v0409Vault(keychain, markers: defaults)
    vault.write("access-1", key: WorkTimerStore.accessTokenKey)
    vault.write("refresh-1", key: WorkTimerStore.refreshTokenKey)
    vault.write("00000000-0000-0000-0000-000000000002", key: WorkTimerStore.userIDKey)
    keychain.failWrites(errSecInteractionNotAllowed)
    keychain.failDeletes(errSecInteractionNotAllowed)
    vault.write("access-2", key: WorkTimerStore.accessTokenKey)
    keychain.failWrites(nil)
    keychain.failDeletes(nil)
    vault.write("refresh-2", key: WorkTimerStore.refreshTokenKey)
    return (keychain, defaults)
}

private func v0409Bearer(_ request: URLRequest) -> String? {
    request.value(forHTTPHeaderField: "Authorization")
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

    // MARK: 2차(12-18 리뷰 nit 셋) — access 폴백 · access 만 오염 · 오염 규칙 밖의 칸

    @MainActor
    @Test("access 키가 이행 전부터 오염됐으면 defaults 의 옛 access 사본으로도 세우지 않는다 — 깨끗한 '로그인 필요'(기준선: access 표식이 없으면 옛 사본)")
    func poisonedAccessDoesNotFallBackToTheLegacyCopy() {
        // 리뷰 C03 nit(WorkTimerStore.swift:4519): 0.2.36 → 0.4.9 이행 때 키체인이 고장 나 두 키가 오염되고 옛 사본이 defaults 에 남은 맥은,
        // 키체인이 돌아온 다음 실행에서 0.2.36 시절의 만료된 access 와 refresh nil 로 '로그인됨'이 됐다 → 첫 요청 401 → 강제 로그아웃 길.
        let uid = "00000000-0000-0000-0000-000000000002"
        func seeded(_ label: String) -> UserDefaults {
            let defaults = CheckTestScratch.defaults(label)
            defaults.set("legacy-access", forKey: WorkTimerStore.accessTokenKey)
            defaults.set("legacy-refresh", forKey: WorkTimerStore.refreshTokenKey)
            defaults.set(uid, forKey: WorkTimerStore.userIDKey)
            return defaults
        }
        /// 앞 실행의 이행 write 가 `keys` 를 오염시킨 금고(키체인은 이제 멀쩡하다).
        func poisoned(_ keys: [String]) -> InMemoryTokenVault {
            let vault = InMemoryTokenVault()
            vault.failsWrites = true
            vault.failsDeletes = true
            for key in keys { vault.write("never-stored", key: key) }
            vault.failsWrites = false
            vault.failsDeletes = false
            return vault
        }

        let defaults = seeded("v0409-poisoned-access-both")
        let vault = poisoned([WorkTimerStore.accessTokenKey, WorkTimerStore.refreshTokenKey])
        let restored = WorkTimerStore.restoredSession(from: defaults, vault: vault)
        #expect(restored == nil, "옛 access 사본(\(restored?.accessToken ?? "nil"))으로 로그인 상태를 세웠다")
        // 이행이 옛 사본을 금고에 되살리지 않았다(되살리면 그 성공한 write 가 표식을 지운다).
        #expect(vault.isPoisoned(WorkTimerStore.accessTokenKey))
        #expect(defaults.string(forKey: WorkTimerStore.accessTokenKey) == "legacy-access")

        // ★ 기준선 갈림: refresh 만 오염(access 표식 없음)이면 옛 access 사본은 이행돼 그대로 산다 — 위 nil 은 access 표식이 막은 것이다.
        let accessOK = WorkTimerStore.restoredSession(from: seeded("v0409-poisoned-access-refresh-only"),
                                                      vault: poisoned([WorkTimerStore.refreshTokenKey]))
        #expect(accessOK?.accessToken == "legacy-access")
        #expect(accessOK?.refreshToken == nil)
    }

    @MainActor
    @Test("회전이 access 에서만 실패하고 refresh 는 써졌으면 세션을 버리지 않는다 — 만료된 자리표시 access + 맞는 refresh(기준선: refresh 도 오염이면 nil)")
    func accessOnlyPoisonKeepsTheGoodRefresh() throws {
        // 리뷰 C03 nit(MobileSessionStore.swift:1214 · 맥 같은 자리): access write 와 정리 삭제가 함께 거절되고 refresh write 는 성공한 뒤
        // 앱이 죽으면, 다음 실행이 access 가 없다고 맞는 refresh 를 버려 재로그인이 됐다(C03 전에는 낡은 access + 맞는 refresh 로 갱신해 살아남았다).
        let uid = "00000000-0000-0000-0000-000000000002"
        func rotate(refreshAlsoFails: Bool, label: String) -> (V0409FakeKeychain, UserDefaults) {
            let defaults = CheckTestScratch.defaults(label)
            let keychain = V0409FakeKeychain()
            let vault = v0409Vault(keychain, markers: defaults)
            vault.write("access-1", key: WorkTimerStore.accessTokenKey)
            vault.write("refresh-1", key: WorkTimerStore.refreshTokenKey)
            vault.write(uid, key: WorkTimerStore.userIDKey)
            keychain.failWrites(errSecInteractionNotAllowed)
            keychain.failDeletes(errSecInteractionNotAllowed)
            vault.write("access-2", key: WorkTimerStore.accessTokenKey)
            if !refreshAlsoFails {
                keychain.failWrites(nil)
                keychain.failDeletes(nil)
            }
            vault.write("refresh-2", key: WorkTimerStore.refreshTokenKey)
            keychain.failWrites(nil)
            keychain.failDeletes(nil)
            return (keychain, defaults)
        }

        let (keychain, defaults) = rotate(refreshAlsoFails: false, label: "v0409-access-only-rotation")
        #expect(keychain.stored(WorkTimerStore.accessTokenKey) == "access-1", "전제: 낡은 access 가 남았다")
        #expect(keychain.stored(WorkTimerStore.refreshTokenKey) == "refresh-2")
        let relaunched = v0409Store(defaults: defaults, vault: v0409Vault(keychain, markers: defaults))
        let session = try #require(relaunched.session, "맞는 refresh 가 금고에 있는데 로그인 화면으로 떨어졌다")
        #expect(session.refreshToken == "refresh-2")
        #expect(session.userID == uid)
        #expect(session.accessToken == SupabaseSession.expiredAccessTokenPlaceholder, "낡은 access(\(session.accessToken))를 실었다")
        // 자리표시는 '만료'로 읽혀야 갱신이 돈다(리얼타임 선제 갱신 · 폰 실행 갱신이 exp 를 본다).
        let expiry = try #require(JWTClaims.expiry(accessToken: session.accessToken))
        #expect(expiry < Date(timeIntervalSince1970: 1))

        // ★ 기준선 갈림: refresh 도 함께 거절된 회전이면 맞는 refresh 가 없다 — 그대로 nil(재로그인). 위 세션은 refresh 가 있어서다.
        let (bothKeychain, bothDefaults) = rotate(refreshAlsoFails: true, label: "v0409-both-rotation")
        let both = v0409Store(defaults: bothDefaults, vault: v0409Vault(bothKeychain, markers: bothDefaults))
        #expect(both.session == nil)
        // 자리표시 고르기 표: 있는 access 가 먼저 · 없으면 refresh 가 있을 때만 자리표시 · 빈 문자열은 없는 것.
        #expect(SupabaseSession.restoredAccessToken(stored: "a", refreshToken: "r") == "a")
        #expect(SupabaseSession.restoredAccessToken(stored: "a", refreshToken: nil) == "a")
        #expect(SupabaseSession.restoredAccessToken(stored: nil, refreshToken: "r") == SupabaseSession.expiredAccessTokenPlaceholder)
        #expect(SupabaseSession.restoredAccessToken(stored: "", refreshToken: "r") == SupabaseSession.expiredAccessTokenPlaceholder)
        #expect(SupabaseSession.restoredAccessToken(stored: nil, refreshToken: nil) == nil)
        #expect(SupabaseSession.restoredAccessToken(stored: nil, refreshToken: "") == nil)
    }

    @Test("오염 규칙 밖의 칸(staleTolerantKeys)은 갱신·삭제가 거절돼도 옛 값을 그대로 준다 — 토큰 칸은 그대로 감춘다")
    func staleTolerantKeysKeepTheOldValue() {
        // 리뷰 C03 nit(MobileSignOutCleanup.swift:40): 정리 장부 [E1, E2] 에서 E1 을 갚고 [E2] 를 쓰다 갱신·삭제가 함께 거절되면 오염돼
        // load 가 [] 를 주고, 다음 로그아웃의 성공한 write 가 [E3] 으로 덮어 E2 가 영영 사라졌다. 장부의 옛 값은 상위 집합이라 감출 까닭이 없다.
        let markers = CheckTestScratch.defaults()
        let keychain = V0409FakeKeychain()
        let vault = KeychainTokenVault(service: v0409Service, accessGroup: nil, markerDefaults: markers, api: keychain.api,
                                       staleTolerantKeys: ["ledger"])
        vault.write("[E1,E2]", key: "ledger")
        vault.write("t1", key: "token")
        keychain.failWrites(errSecInteractionNotAllowed)
        keychain.failDeletes(errSecInteractionNotAllowed)
        vault.write("[E2]", key: "ledger")
        vault.write("t2", key: "token")

        #expect(vault.read("ledger") == "[E1,E2]", "장부의 옛 값(상위 집합)을 감췄다 — 못 한 기기 해제가 사라진다")
        #expect(!vault.isPoisoned("ledger"))
        #expect(vault.read("token") == nil, "토큰 칸은 여전히 '없다 > 낡았다'다")
        #expect(v0409Markers(markers) == ["token"], "규칙 밖의 칸이 표식에 올랐다")

        // 한 겹 실패(갱신만 거절 · 삭제는 된다)에서도 옛 값을 지우지 않는다 — 지우면 장부가 통째로 사라진다.
        keychain.failDeletes(nil)
        vault.write("[E2]", key: "ledger")
        #expect(keychain.stored("ledger") == "[E1,E2]")
        #expect(vault.read("ledger") == "[E1,E2]")
        // delete 가 거절돼도 감추지 않는다(남은 장부를 다음 차례가 다시 갚는다 — 줄마다 다시 해도 되는 일이다).
        keychain.failWrites(nil)
        keychain.failDeletes(errSecInteractionNotAllowed)
        vault.delete("ledger")
        #expect(vault.read("ledger") == "[E1,E2]")
        #expect(!vault.isPoisoned("ledger"))
        // 키체인이 돌아오면 평소처럼 쓴다.
        keychain.failDeletes(nil)
        vault.write("[E2,E3]", key: "ledger")
        #expect(vault.read("ledger") == "[E2,E3]")

        // ★ 기준선 갈림: 같은 칸을 규칙 밖에 두지 않으면 같은 실패 쌍에서 nil 이다 — 위 값은 staleTolerantKeys 덕이다.
        let plainKeychain = V0409FakeKeychain()
        let plain = v0409Vault(plainKeychain, markers: CheckTestScratch.defaults("plain"))
        plain.write("[E1,E2]", key: "ledger")
        plainKeychain.failWrites(errSecInteractionNotAllowed)
        plainKeychain.failDeletes(errSecInteractionNotAllowed)
        plain.write("[E2]", key: "ledger")
        #expect(plain.read("ledger") == nil)

        // 메모리 금고도 같은 규칙을 흉내 낸다(폰 행동 시험용).
        let memory = InMemoryTokenVault()
        memory.staleTolerantKeys = ["ledger"]
        memory.write("[E1,E2]", key: "ledger")
        memory.failsWrites = true
        memory.failsDeletes = true
        memory.write("[E2]", key: "ledger")
        memory.delete("ledger")
        #expect(memory.read("ledger") == "[E1,E2]")
        #expect(!memory.isPoisoned("ledger"))
        memory.failsDeletes = false
        memory.write("[E2]", key: "ledger")
        #expect(memory.read("ledger") == "[E1,E2]", "한 겹 실패에서 장부를 지웠다")
    }

    // MARK: 3차(12-18 리뷰 important) — 자리표시가 서버에 닿으면 401 이 갱신으로 이어져야 한다

    @Test("서명 · 형식이 틀린 access token 의 서버 거절은 모두 '세션 만료'다 — PostgREST PGRST301(code) · GoTrue 403 bad_jwt · 옛 401 · 함수 게이트웨이(기준선: 권한 · 업무 거절은 아니다)")
    func jwtSignatureRejectionsMapToSessionExpired() async {
        // 리뷰 C03 2차 important(SupabaseWorkHTTP.swift:175): `serviceError` 가 message · error_code 만 봐서 PostgREST 의 `code` 를 못 봤다 —
        // 자리표시가 받는 401 PGRST301 'JWSError JWSInvalidSignature' 가 `.authMessage` 로 접혀 `withSessionRetry` 가 갱신하지 않았다.
        let service = SupabaseWorkService(
            projectURL: URL(string: "http://v0409-classify")!,
            anonKey: "anon-test-key",
            session: URLSession(configuration: .stubbed)
        )
        func mapped(_ status: Int, _ body: String) async -> SupabaseWorkServiceError {
            await service.serviceError(statusCode: status, data: Data(body.utf8))
        }
        // 자리표시(서명 가짜 · exp 0)가 PostgREST 에서 받는 답 — 서명 검사에서 먼저 떨어진다. 2차까지는 `.authMessage("JWSError JWSInvalidSignature")`.
        #expect(await mapped(401, #"{"code":"PGRST301","details":null,"hint":null,"message":"JWSError JWSInvalidSignature"}"#) == .sessionExpired)
        // 판이 바뀌어 문구가 달라도(jwt · expired 글자 없음) code 가 같으면 같은 갈래다.
        #expect(await mapped(401, #"{"code":"PGRST301","details":null,"hint":null,"message":"No suitable key or wrong key type"}"#) == .sessionExpired)
        // GoTrue: 지금 판은 403 bad_jwt(401 이 아니라 jwt 줄에 안 걸렸다) · 옛 판은 401 invalid JWT.
        #expect(await mapped(403, #"{"code":403,"error_code":"bad_jwt","msg":"invalid JWT: unable to parse or verify signature, token signature is invalid: signature is invalid"}"#) == .sessionExpired)
        #expect(await mapped(401, #"{"code":401,"msg":"invalid JWT: unable to parse or verify signature, signature is invalid"}"#) == .sessionExpired)
        // 함수 게이트웨이(verify_jwt) · 평소 만료(그대로).
        #expect(await mapped(401, #"{"code":401,"message":"Invalid JWT"}"#) == .sessionExpired)
        #expect(await mapped(401, #"{"code":"PGRST301","message":"JWT expired"}"#) == .sessionExpired)
        #expect(await mapped(401, #"{"code":"PGRST303","details":null,"hint":null,"message":"JWT expired"}"#) == .sessionExpired)

        // ★ 기준선: 같은 서버의 다른 거절은 세션 만료가 아니다 — 위 갈래는 code · error_code 가 고른 것이지 '4xx 면 만료'가 아니다.
        #expect(await mapped(403, #"{"code":"42501","details":null,"hint":null,"message":"permission denied for function team_mine"}"#) != .sessionExpired)
        #expect(await mapped(400, #"{"code":"P0001","details":null,"hint":null,"message":"not_member"}"#) == .authMessage("not_member"))
    }

    @MainActor
    @Test("자리표시로 복원한 세션의 요청이 401 PGRST301(서명 거절)을 받으면 갱신 · 재시도로 살아난다 — 새 토큰 write 가 표식도 지운다(기준선: 갱신마저 거절되면 1차처럼 로그아웃)")
    func placeholderSessionRecoversThroughTheServer401() async throws {
        // 실행 활성화의 갱신이 일시 실패(오프라인으로 켠 맥)했거나 그보다 먼저 나간 요청의 길이다. 2차까지는 모든 요청이 401 → `.authMessage` 로
        // 끝나 갱신이 한 번도 안 돌았다(다음 실행까지 동기화 실패).
        let placeholder = "Bearer \(SupabaseSession.expiredAccessTokenPlaceholder)"
        let host = "placeholder-expired-token"
        let (keychain, defaults) = v0409AccessOnlyRotation(label: "v0409-placeholder-401")
        let vault = v0409Vault(keychain, markers: defaults)
        let store = v0409Store(defaults: defaults, vault: vault, host: host)
        defer {
            store.tickerTask?.cancel()
            store.refreshTask?.cancel()
        }
        #expect(store.session?.accessToken == SupabaseSession.expiredAccessTokenPlaceholder, "전제: 자리표시로 복원했다")
        #expect(vault.isPoisoned(WorkTimerStore.accessTokenKey), "전제: access 표식이 남아 있다")
        store.currentTeamID = URLProtocolStub.stubTeamID

        await store.refreshTeamStatus()

        let session = try #require(store.session, "갱신하지 못하고 로그아웃했다(\(store.syncMessage))")
        #expect(session.accessToken == "refreshed-token",
                "자리표시를 쥔 채 남았다 — 401 이 갱신으로 이어지지 않았다(\(store.syncMessage))")
        #expect(session.refreshToken == "next-refresh-token")
        #expect(!store.teamMembers.isEmpty, "재시도한 읽기가 팀을 받지 못했다")
        #expect(vault.read(WorkTimerStore.accessTokenKey) == "refreshed-token")
        #expect(!vault.isPoisoned(WorkTimerStore.accessTokenKey), "새 토큰의 성공한 write 가 표식을 지우지 않았다")
        let exchanges = Array(zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)))
        #expect(exchanges.contains { $0.0.url?.path.hasPrefix("/rest/v1/") == true && v0409Bearer($0.0) == placeholder },
                "전제: 자리표시가 실제로 서버에 닿아 401 을 받았다")
        let grants = exchanges.filter { $0.0.url?.path == "/auth/v1/token" }
        #expect(grants.first?.1.contains(#""refresh_token":"refresh-2""#) == true, "금고의 맞는 refresh(refresh-2)로 갱신해야 한다")
        #expect(!grants.contains { $0.1.contains("refresh-1") }, "회전 전 refresh 로 grant 를 쳤다")
        #expect(exchanges.contains { $0.0.url?.path.hasPrefix("/rest/v1/") == true && v0409Bearer($0.0) == "Bearer refreshed-token" },
                "새 토큰으로 다시 묻지 않았다")

        // ★ 기준선 갈림: refresh 도 서버가 거절하면(회전 전 토큰 재사용 · 세션 가족 폐기) 1차처럼 로그아웃 — 세션 · 금고 토큰을 비운다.
        let revokedHost = "revoked-placeholder-expired-token"
        let (revokedKeychain, revokedDefaults) = v0409AccessOnlyRotation(label: "v0409-placeholder-401-revoked")
        let revokedVault = v0409Vault(revokedKeychain, markers: revokedDefaults)
        let revoked = v0409Store(defaults: revokedDefaults, vault: revokedVault, host: revokedHost)
        defer {
            revoked.tickerTask?.cancel()
            revoked.refreshTask?.cancel()
        }
        revoked.currentTeamID = URLProtocolStub.stubTeamID
        await revoked.refreshTeamStatus()
        #expect(URLProtocolStub.requests(forHost: revokedHost).contains { $0.url?.path == "/auth/v1/token" },
                "401 뒤 갱신을 시도하지 않았다")
        #expect(revoked.session == nil, "거절된 refresh 를 쥔 채 남았다")
        #expect(!revoked.isSignedIn)
        #expect(revokedVault.read(WorkTimerStore.refreshTokenKey) == nil)
        #expect(revokedVault.read(WorkTimerStore.accessTokenKey) == nil)
    }

    @MainActor
    @Test("맥 실행 활성화는 자리표시 세션을 어떤 요청보다 먼저 refresh 로 갱신한다 — 자리표시는 서버로 나가지 않는다(기준선: 갱신이 거절되면 1차처럼 로그아웃)")
    func launchActivationRefreshesThePlaceholderBeforeAnyRequest() async {
        // 2차 기록은 '맥은 실행 갱신이 없다'고 적었지만 `performActivateStoredSession` 이 실행마다 먼저 `refreshPersistedSessionIfPossible` 을 돈다.
        // 그 길에서는 자리표시가 기기를 떠나지 않는다 — 위 401 길은 그 갱신이 일시 실패했을 때의 뒷문이다.
        let placeholder = "Bearer \(SupabaseSession.expiredAccessTokenPlaceholder)"
        let host = "v0409-placeholder-launch"
        let (keychain, defaults) = v0409AccessOnlyRotation(label: "v0409-placeholder-launch")
        let vault = v0409Vault(keychain, markers: defaults)
        let store = v0409Store(defaults: defaults, vault: vault, host: host)
        defer {
            store.tickerTask?.cancel()
            store.refreshTask?.cancel()
        }

        await store.activateStoredSession()

        #expect(store.session?.accessToken == "refreshed-token")
        #expect(vault.read(WorkTimerStore.accessTokenKey) == "refreshed-token")
        #expect(!vault.isPoisoned(WorkTimerStore.accessTokenKey))
        let exchanges = Array(zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)))
        #expect(exchanges.contains { $0.0.url?.path == "/auth/v1/token" && $0.1.contains(#""refresh_token":"refresh-2""#) })
        #expect(!exchanges.contains { v0409Bearer($0.0) == placeholder }, "만료된 자리표시를 실은 요청이 나갔다")

        // ★ 기준선 갈림: 실행 갱신이 거절되면(치명) 1차처럼 로그아웃한다 — 자리표시는 그때도 나가지 않는다.
        let revokedHost = "revoked-v0409-placeholder-launch"
        let (revokedKeychain, revokedDefaults) = v0409AccessOnlyRotation(label: "v0409-placeholder-launch-revoked")
        let revokedVault = v0409Vault(revokedKeychain, markers: revokedDefaults)
        let revoked = v0409Store(defaults: revokedDefaults, vault: revokedVault, host: revokedHost)
        defer {
            revoked.tickerTask?.cancel()
            revoked.refreshTask?.cancel()
        }
        await revoked.activateStoredSession()
        #expect(revoked.session == nil)
        #expect(!revoked.isSignedIn)
        #expect(revokedVault.read(WorkTimerStore.refreshTokenKey) == nil)
        #expect(!URLProtocolStub.requests(forHost: revokedHost).contains { v0409Bearer($0) == placeholder })
    }
}
