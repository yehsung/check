import Foundation
import Security

/// access/refresh 토큰의 보관 계약. v0.2.36 까지 토큰이 UserDefaults 평문
/// (~/Library/Preferences/kingcheck.plist)에 남아 같은 맥의 비샌드박스 프로세스·Time Machine 백업·
/// 공용 맥에서 refresh token 만 집어 가면 영구 계정 탈취가 가능했다(전면 감사 P0). v0.2.37 부터
/// 비밀값(access/refresh 토큰)은 이 계약 뒤의 금고로만 드나든다 — userID/email 같은 비밀 아닌 값은
/// 여전히 defaults 에 남는다(WorkTimerStore.persistSession).
///
/// 에러 규약: **삼킨다**(throw 없음 — 토큰 저장 실패로 앱을 죽이지 않는다). 대신 write 가 실패한 키는
/// read 가 반드시 nil 을 돌려준다 — 실패를 삼키고 **낡은 토큰**을 돌려주면 회전 전의 refresh token 으로
/// grant 를 치게 되고, GoTrue reuse-detection 이 근무 중 강제 로그아웃을 만든다. '없다'는 재로그인
/// 화면으로 이어질 뿐이지만 '낡았다'는 사고로 이어진다.
///
/// 〔C03 · 12-18〕 '없다 > 낡았다' 의 마지막 구멍: 키체인이 갱신과 **정리 삭제를 함께** 거절하면 낡은 값이 그대로 남는다.
/// 그런 키는 **오염됐다**(poisoned)고 적고, 다음에 성공한 write 가 지울 때까지 read 가 nil 을 돌려준다.
package protocol TokenVault {
    func read(_ key: String) -> String?
    func write(_ value: String, key: String)
    func delete(_ key: String)
    /// 이 키의 금고 값이 낡았을 수 있는가(실패한 write/delete 뒤 남은 값을 지우지 못했다). 참이면 read 는 nil 이고,
    /// 맥 `restoredSession` 은 defaults 의 옛 refresh 사본으로도 되살리지 않는다 — 그 사본은 실패한 write 보다 더 낡았다.
    func isPoisoned(_ key: String) -> Bool
}

extension TokenVault {
    /// 실패를 모르는 금고(defaults 백킹 테스트 금고 등)는 오염될 일이 없다.
    package func isPoisoned(_ key: String) -> Bool { false }
}

extension SupabaseSession {
    /// 〔C03 2차 · 12-18〕 **이미 만료된**(exp = 1970-01-01) 자리표시 access token. 서명은 가짜라 서버는 늘 거절한다(401 → 세션 만료).
    ///
    /// 쓰는 곳은 실행 복원 하나다(맥 `WorkTimerStore.restoredSession` · 폰 `MobileSessionStore.restoredSession`): 회전 write 가 access 에서만
    /// 실패해(갱신·정리 삭제 함께 거절 → 오염, 또는 정리 삭제로 비었다) 금고에 access 는 없고 **맞는 refresh 는 있을 때** 세션을 버리지 않고
    /// 이 값으로 세운다. 폰은 실행 갱신(만료 임박이면 먼저 갱신)이, 맥은 실행 활성화(`refreshPersistedSessionIfPossible`)가 요청보다 먼저
    /// 그 refresh 로 새 토큰을 받는다. 그 갱신이 일시 실패하면(오프라인 실행) 자리표시가 서버에 닿는다 — PostgREST 는 401 PGRST301
    /// (JWSInvalidSignature) · GoTrue 는 403 bad_jwt 로 거절하고 `serviceError` 가 둘 다 `.sessionExpired` 로 접어(C03 3차) 401 재시도가
    /// 갱신한다. 밤새 꺼 둔 기기가 만료된 access 로 켜지는 평소 길과 같다. 받은 새 토큰의 성공한 write 가 오염 표식도 지운다.
    /// 위젯은 금고를 읽으므로 이 값을 보지 않는다(봐도 exp 가 지나 `usableAccessToken` 이 버린다).
    package static let expiredAccessTokenPlaceholder =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJleHAiOjB9.expired-placeholder"

    /// 실행 복원의 access 고르기: 금고(또는 맥의 defaults 폴백)에서 읽은 access 가 있으면 그것, 없는데 refresh 가 있으면
    /// `expiredAccessTokenPlaceholder`, 둘 다 없으면 nil(= 로그인 필요). 빈 문자열은 없는 것이다.
    package static func restoredAccessToken(stored: String?, refreshToken: String?) -> String? {
        if let stored, !stored.isEmpty { return stored }
        guard let refreshToken, !refreshToken.isEmpty else { return nil }
        return expiredAccessTokenPlaceholder
    }
}

/// Security.framework 의 네 호출을 묶은 얇은 심(C03). 프로덕션은 `.live`(실제 `SecItem*` 그대로)이고 단위테스트만 가짜를 넣는다 —
/// 서명 안 된 테스트 러너가 실제 키체인을 건드리지 않고 '갱신과 삭제가 함께 거절되는' 키체인을 재현하려고 둔다.
/// 호출마다 클로저 한 겹이 더해질 뿐이라 토큰 회전 경로의 비용은 그대로다.
package struct KeychainAPI: Sendable {
    package var copyMatching: @Sendable (_ query: [String: Any]) -> (status: OSStatus, data: Data?)
    package var update: @Sendable (_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus
    package var add: @Sendable (_ attributes: [String: Any]) -> OSStatus
    package var delete: @Sendable (_ query: [String: Any]) -> OSStatus

    package init(
        copyMatching: @escaping @Sendable (_ query: [String: Any]) -> (status: OSStatus, data: Data?),
        update: @escaping @Sendable (_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus,
        add: @escaping @Sendable (_ attributes: [String: Any]) -> OSStatus,
        delete: @escaping @Sendable (_ query: [String: Any]) -> OSStatus
    ) {
        self.copyMatching = copyMatching
        self.update = update
        self.add = add
        self.delete = delete
    }

    /// 실제 키체인. 요청 바이트는 심이 생기기 전과 같다(같은 쿼리 사전을 그대로 CFDictionary 로 넘긴다).
    package static let live = KeychainAPI(
        copyMatching: { query in
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? Data)
        },
        update: { query, attributes in SecItemUpdate(query as CFDictionary, attributes as CFDictionary) },
        add: { attributes in SecItemAdd(attributes as CFDictionary, nil) },
        delete: { query in SecItemDelete(query as CFDictionary) }
    )
}

/// 프로덕션 금고: macOS 로그인 키체인의 generic password(service "kingcheck", account = 키 이름).
///
/// 파일 키체인(로그인 키체인)을 쓰고 **kSecUseDataProtectionKeychain 은 절대 켜지 않는다** — 이 앱은
/// Developer ID 서명에 entitlements 파일이 없어(scripts/package-notarized.sh) data protection 키체인이
/// errSecMissingEntitlement(-34018)로 거절된다(이 맥에서 실측). 켜는 순간 38명 전원이 재시작마다
/// 로그아웃된다. kSecAttrAccessibleAfterFirstUnlock 은 add 속성에 함께 넣는다 — 파일 키체인 add 에서
/// 에러 없이 수용됨을 같은 프로브로 실측했고(status 0 + 왕복 성공), 항목이 언젠가 data protection
/// 키체인으로 옮겨질 때의 접근 등급 의도를 지금 남겨 둔다.
///
/// 단위테스트는 이 타입을 **실제 키체인으로는** 절대 만들지 않는다(서명 안 된 테스트 러너가 실제 키체인을 오염시킨다) —
/// 가짜 `KeychainAPI` 를 넣을 때만 만든다. 테스트 프로세스의 기본 금고 선택은 WorkTimerStore.defaultTokenVault 가 한다.
///
/// 〔C03〕 오염 표식: write 의 갱신·추가가 실패하고 정리 삭제까지 거절되면(성공·없음이 아닌 status) 그 키를 오염됐다고 적는다.
/// delete 가 거절돼도 같다. 오염된 키의 read 는 nil 이다. 표식은 두 겹이다 — 이 인스턴스의 메모리(잠금 아래)와 `markerDefaults`
/// (키 이름만 · 비밀 아님 — 다음 실행과 폰 위젯도 본다). 지우는 것은 **그 키의 다음 성공한 write 하나뿐**이다.
/// 삭제 재시도(read 때)는 이 인스턴스가 직접 실패를 겪은 키에만 한다 — 남의 표식(위젯이 보는 앱의 표식)으로 지우면
/// 그 사이 앱이 새로 쓴 값을 위젯이 지울 수 있다(위젯은 토큰을 쓰지도 지우지도 않는다 — R5).
package final class KeychainTokenVault: TokenVault {
    private let service: String
    /// 키체인 접근 그룹(D-base · 폰 앱과 위젯이 같은 토큰을 읽는다 — SPEC-ios §2). **맥은 nil 이다** — 식별 쿼리에
    /// 키가 아예 안 실리므로 맥의 요청 바이트는 이 인자가 생기기 전과 같다(entitlement 없는 맥이 그룹을 실으면 -34018).
    /// iOS 는 늘 data protection 키체인이라 그룹이 곧 엔타이틀먼트 `keychain-access-groups` 의 값이다.
    private let accessGroup: String?

    /// 키체인 호출 심. 프로덕션은 늘 `.live` 다.
    private let api: KeychainAPI
    /// 오염 표식을 두는 defaults. 맥은 `.standard`(앱 자신의 도메인), 폰은 App Group suite — 위젯의 금고도 같은 표식을 본다.
    private let markerDefaults: UserDefaults
    /// 이 인스턴스가 직접 실패를 겪은 키(메모리 표식). `lock` 아래에서만 읽고 쓴다.
    private var poisonedHere: Set<String> = []
    /// 〔C03 2차〕 '없다 > 낡았다' 를 따르지 **않는** 키 — 낡은 값이 없는 값보다 안전한 칸(폰의 로그아웃 정리 장부 · 설치 식별자).
    /// write 가 실패해도 옛 값을 지우지 않고, delete 가 거절돼도 오염으로 적지 않으며, read 는 남은 값을 그대로 준다.
    /// 장부의 옛 값은 갚을 일의 **상위 집합**이라(줄마다 다시 해도 되는 일) 지우거나 감추면 못 한 기기 해제가 사라진다 — 그러면 로그아웃한
    /// 폰 잠금 화면에 앞 계정의 메시지가 계속 뜬다. 설치 식별자는 낡을 수 없는 값이라(한 번 정하면 그대로) 감추면 새 id 로 기기 행이 는다.
    /// 토큰 칸(access · refresh)은 절대 넣지 않는다 — 회전 전 토큰은 reuse-detection 사고다. 맥은 빈 집합이다.
    private let staleTolerantKeys: Set<String>
    /// 세 연산과 표식을 한 줄로 세운다 — '성공한 write 가 표식을 지움'과 'read 의 삭제 재시도'가 한 프로세스 안에서 엇갈리지 않게.
    private let lock = NSLock()

    /// `service` 기본값은 **판마다 다르다**(`MacEdition.keychainService` — brew 판 `kingcheck`, 앱스토어 판 `kingcheck.mas`).
    /// 같은 맥의 다른 판이 만든 항목을 찾으면 그 항목의 ACL 이 남의 서명을 믿어 접근 창이 뜨거나 호출이 멈춘다. 폰·위젯은
    /// service 를 늘 명시하므로(`AingKeychain`) 이 기본값을 타지 않는다.
    package init(service: String = MacEdition.current.keychainService, accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
        self.api = .live
        self.markerDefaults = .standard
        self.staleTolerantKeys = []
    }

    /// 〔C03〕 표식 자리(`markerDefaults`)와 키체인 호출(`api` — 테스트는 가짜)을 주입하는 문. 폰 앱·위젯은 App Group suite 를 넘긴다.
    /// 〔C03 2차〕 `staleTolerantKeys` 는 오염 규칙을 따르지 않는 칸(위 프로퍼티 주석). 폰 앱은 `AingKeychain.staleTolerantKeys` 를 넘긴다.
    package init(service: String, accessGroup: String?, markerDefaults: UserDefaults, api: KeychainAPI = .live,
                 staleTolerantKeys: Set<String> = []) {
        self.service = service
        self.accessGroup = accessGroup
        self.api = api
        self.markerDefaults = markerDefaults
        self.staleTolerantKeys = staleTolerantKeys
    }

    /// 오염 표식의 defaults 키. 값은 **키 이름 배열**뿐이다(토큰 값은 절대 안 들어간다). service 를 붙여 판·기기끼리 안 섞이게 한다.
    package static func poisonMarkerKey(service: String) -> String { "tokenVault.poisonedKeys.\(service)" }

    private var markerKey: String { Self.poisonMarkerKey(service: service) }

    /// 삭제 결과가 '금고에 그 키의 값이 남지 않았다'를 뜻하는가(지웠다 · 원래 없었다).
    private static func deleteLeftNothing(_ status: OSStatus) -> Bool {
        status == errSecSuccess || status == errSecItemNotFound
    }

    /// 세 연산이 공유하는 식별 쿼리. 식별을 한곳에 두어 read 가 찾는 항목과 write 가 만드는 항목이
    /// 어긋나지 않게 한다(service/account 가 한 글자라도 갈리면 '저장은 되는데 복원이 안 되는' 금고가 된다).
    /// 접근 그룹도 식별의 일부다 — 쓰기만 그룹에 넣고 읽기가 빠지면 위젯이 앱 토큰을 못 찾는다.
    private func identity(_ key: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    package func read(_ key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if staleTolerantKeys.contains(key) { return copyValue(key) }
        if poisonedHere.contains(key) {
            // 낡은 값이 남아 있을 수 있다 — 돌려주지 않고 지우기를 한 번 더 해 본다. 지워져도 표식은 다음 성공한 write 까지 남는다
            // (맥은 그 표식으로 defaults 의 옛 사본도 막는다).
            _ = api.delete(identity(key))
            return nil
        }
        if persistedMarkers().contains(key) { return nil }
        return copyValue(key)
    }

    /// 키체인에서 그 키의 값을 읽는다(표식은 보지 않는다 — 부르는 쪽이 먼저 본다). `lock` 을 쥔 채로만 부른다.
    private func copyValue(_ key: String) -> String? {
        var query = identity(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, data) = api.copyMatching(query)
        guard status == errSecSuccess, let data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    package func write(_ value: String, key: String) {
        lock.lock()
        defer { lock.unlock() }
        let data = Data(value.utf8)
        // 업데이트 우선, 없으면(errSecItemNotFound, 이 맥 실측 -25300) add 폴백. add 를 먼저 치면
        // 기존 항목에서 errSecDuplicateItem 이 나 매 회전마다 삭제-재생성을 하게 된다.
        let updateStatus = api.update(identity(key), [kSecValueData as String: data])
        if updateStatus == errSecSuccess {
            clearPoison(key)
            return
        }
        if updateStatus == errSecItemNotFound {
            var attributes = identity(key)
            attributes[kSecValueData as String] = data
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            if api.add(attributes) == errSecSuccess {
                clearPoison(key)
                return
            }
        }
        // 실패는 삼키되 계약을 지킨다: 낡은 값이 남아 있으면 read 가 회전 전 토큰을 돌려주므로 지운다
        // (write 실패 ⇒ read nil). 프로토콜 주석의 '없다 > 낡았다' 규약이 이 한 줄의 근거다.
        // 〔C03〕 그 삭제마저 거절되면(잠긴 키체인 · ACL) 낡은 값이 남는다 — 그 키를 오염됐다고 적어 read 가 감추게 한다.
        // 〔C03 2차〕 낡은 값이 없는 값보다 나은 칸은 지우지도 감추지도 않는다 — 옛 값이 그대로 남아 다음 read 가 그것을 준다.
        if staleTolerantKeys.contains(key) { return }
        if !Self.deleteLeftNothing(api.delete(identity(key))) {
            poison(key)
        }
    }

    package func delete(_ key: String) {
        lock.lock()
        defer { lock.unlock() }
        // errSecItemNotFound 는 성공이다 — 삭제는 멱등이어야 한다
        // (clearPersistedSession 이 강제 로그아웃 경로에서 몇 번이고 탈 수 있다).
        // 〔C03〕 그 밖의 거절은 값이 남았다는 뜻이라 오염 표식을 남긴다(로그아웃한 앞 세션의 토큰을 다음 실행이 읽지 않게).
        // 〔C03 2차〕 낡은 값이 나은 칸은 적지 않는다 — 남은 값을 다음 read 가 그대로 준다(장부라면 갚을 일이 다시 돈다).
        if !Self.deleteLeftNothing(api.delete(identity(key))), !staleTolerantKeys.contains(key) {
            poison(key)
        }
    }

    package func isPoisoned(_ key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if staleTolerantKeys.contains(key) { return false }
        return poisonedHere.contains(key) || persistedMarkers().contains(key)
    }

    // MARK: 오염 표식 — 아래 셋은 `lock` 을 쥔 채로만 부른다.

    private func persistedMarkers() -> [String] {
        markerDefaults.stringArray(forKey: markerKey) ?? []
    }

    private func poison(_ key: String) {
        poisonedHere.insert(key)
        var markers = persistedMarkers()
        guard !markers.contains(key) else { return }
        markers.append(key)
        markerDefaults.set(markers, forKey: markerKey)
    }

    private func clearPoison(_ key: String) {
        poisonedHere.remove(key)
        var markers = persistedMarkers()
        guard let index = markers.firstIndex(of: key) else { return }
        markers.remove(at: index)
        if markers.isEmpty {
            markerDefaults.removeObject(forKey: markerKey)
        } else {
            markerDefaults.set(markers, forKey: markerKey)
        }
    }
}

/// 테스트용 금고. 실제 키체인을 건드리지 않고 계약(왕복/삭제/write 실패 ⇒ read nil)을 그대로 흉내 낸다.
package final class InMemoryTokenVault: TokenVault {
    private var storage: [String: String] = [:]
    private var poisoned: Set<String> = []
    /// true 면 write 가 키체인 고장 환경처럼 행동한다: 값이 저장되지 않고, 그 키의 기존 값도 지워진다
    /// (KeychainTokenVault.write 의 실패 분기와 같은 계약 — 낡은 토큰을 돌려주지 않는다).
    package var failsWrites = false
    /// 〔C03〕 true 면 삭제도 거절된다(잠긴 키체인 · ACL). `failsWrites` 와 함께면 실제 키체인의 '갱신과 정리 삭제가 함께 실패'다 —
    /// 기존 값이 **남고** 그 키는 오염돼 read 가 nil 을 준다. 다음 성공한 write 가 오염을 지운다.
    package var failsDeletes = false
    /// 〔C03 2차〕 `KeychainTokenVault` 의 `staleTolerantKeys` 와 같은 칸: 실패해도 옛 값을 지우지도 감추지도 않는다.
    package var staleTolerantKeys: Set<String> = []

    /// D-base: 폰 데모·테스트(다른 모듈)가 만든다 — 합성 init 은 internal 이라 명시했다.
    package init() {}

    package func read(_ key: String) -> String? {
        guard !poisoned.contains(key) || staleTolerantKeys.contains(key) else {
            // KeychainTokenVault 처럼 지우기를 다시 해 본다(성공해도 오염은 다음 성공한 write 까지 남는다).
            if !failsDeletes { storage[key] = nil }
            return nil
        }
        return storage[key]
    }

    package func write(_ value: String, key: String) {
        guard !failsWrites else {
            if staleTolerantKeys.contains(key) {
                // 옛 값을 그대로 둔다(KeychainTokenVault 와 같다).
            } else if failsDeletes {
                poisoned.insert(key)
            } else {
                storage[key] = nil
            }
            return
        }
        storage[key] = value
        poisoned.remove(key)
    }

    package func delete(_ key: String) {
        guard !failsDeletes else {
            if !staleTolerantKeys.contains(key) { poisoned.insert(key) }
            return
        }
        storage[key] = nil
    }

    package func isPoisoned(_ key: String) -> Bool {
        poisoned.contains(key) && !staleTolerantKeys.contains(key)
    }

    /// 시험용: 금고에 **실제로 남아 있는** 값(오염돼 read 가 감추는 낡은 값까지). read 와 달리 아무것도 바꾸지 않는다.
    package func storedValue(_ key: String) -> String? {
        storage[key]
    }
}

/// 레거시 호환 금고: 토큰을 v0.2.36 이하와 **똑같이** 주입받은 defaults 에 둔다.
///
/// **테스트 프로세스 전용이다.** 존재 이유: 이 저장소의 기존 스위트(LaunchActivationTests·
/// WorkTimerStoreTests 등)는 defaults 에 토큰을 시딩하고 **defaults 에서 토큰을 단언**하는 계약으로
/// 굳어 있고, 그 파일들은 이번 작업에서 손댈 수 없다. 테스트 기본 금고를 InMemory 로 두면 그 단언들이
/// 전부 빨개지고, Keychain 으로 두면 서명 안 된 테스트 러너가 실제 로그인 키체인을 오염시킨다.
/// 이 금고는 두 함정을 모두 피하면서 기존 계약을 바이트 단위로 보존한다(같은 키, 같은 defaults).
///
/// 프로덕션이 이 금고를 잡는 일은 없다 — 선택 지점은 WorkTimerStore.defaultTokenVault 한 곳뿐이고,
/// 그 분기는 CheckPanelVisibility.isRunningTests(테스트 번들 로드 여부, 프로덕션에서 상시 false — 그 파일
/// 주석의 실측 근거 참조)로만 갈린다. V0237KeychainTests 의 소스 계약 테스트가 이 사실을 되묻는다.
package final class UserDefaultsTokenVault: TokenVault {
    private let defaults: UserDefaults

    package init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    package func read(_ key: String) -> String? {
        defaults.string(forKey: key)
    }

    package func write(_ value: String, key: String) {
        defaults.set(value, forKey: key)
    }

    package func delete(_ key: String) {
        defaults.removeObject(forKey: key)
    }
}
