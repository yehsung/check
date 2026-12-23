import CheckCore
import CheckMobileShared
import Foundation

/// 앱 모델을 조립하는 재료(서비스 · 금고 · 저장소 · 시계 · 소켓 · 위젯 새로고침). 프로덕션은 `live()`, 데모는 `MobileDemo`,
/// 테스트는 스텁 서비스·메모리 금고·임시 저장소로 직접 만든다.
@MainActor
package struct MobileEnvironment {
    package var service: SupabaseWorkService
    package var vault: TokenVault
    package var storage: AingSharedStorage
    package var appInfo: MobileAppInfo
    package var clock: MobileClock
    package var installationID: String
    /// nil = 실시간 없음(테스트·데모·킬스위치). 링은 `.idle(.disabled)` 로 태어나 움직이지 않는다.
    package var realtimeTransport: RealtimeTransport?
    /// 벽시계 타이머(실시간 틱·토큰 선제 갱신)를 띄울지. 테스트는 false.
    package var runsTimers: Bool
    package var reloadWidgetTimelines: @MainActor () -> Void
    /// 데모 실행이면 시작 라우트(`-AingCheckDemoRoute`). nil = 실제 서버.
    package var demoRoute: String?
    /// 화면 모드(`MobileAppearanceStore`)를 두는 곳 — 계정과 무관한 기기 설정이라 로그아웃이 치우는 키 밖에 둔다.
    /// 프로덕션은 앱 자신의 `.standard`(위젯은 읽지 않는다), 데모는 실행마다 비우는 전용 suite. nil(테스트 기본)이면 `storage.defaults`.
    package var appearanceDefaults: UserDefaults?
    /// 〔1.0.25 · A48〕 '내 주간 목표' 켠 뒤 미리 보기 — **디버그 빌드만** 참(`live()`). 출시 빌드 · 시험 · 데모는 거짓
    /// (서버 스위치가 꺼져 있으면 설정 줄이 없고 고리는 지금 규칙 — 켜기 전에 사용자에게 보이면 안 된다).
    package var weeklyGoalPreview = false

    package init(
        service: SupabaseWorkService,
        vault: TokenVault,
        storage: AingSharedStorage,
        appInfo: MobileAppInfo,
        clock: MobileClock,
        installationID: String,
        realtimeTransport: RealtimeTransport?,
        runsTimers: Bool,
        reloadWidgetTimelines: @escaping @MainActor () -> Void,
        demoRoute: String? = nil,
        appearanceDefaults: UserDefaults? = nil
    ) {
        self.service = service
        self.vault = vault
        self.storage = storage
        self.appInfo = appInfo
        self.clock = clock
        self.installationID = installationID
        self.realtimeTransport = realtimeTransport
        self.runsTimers = runsTimers
        self.reloadWidgetTimelines = reloadWidgetTimelines
        self.demoRoute = demoRoute
        self.appearanceDefaults = appearanceDefaults
    }

    package var isDemo: Bool { demoRoute != nil }

    /// 프로덕션 조립: 번들 `CheckConfig.plist` 의 anon 키 · 공유 키체인 · App Group · 실소켓(킬스위치 존중).
    package static func live(bundle: Bundle = .main) -> MobileEnvironment {
        let storage = AingSharedStorage.live()
        storage.ensureDirectory()
        let vault = makeVault(markerDefaults: storage.defaults)
        #if DEBUG
        MobileKeychainProbe.warnIfEntitlementsMissing(storage: storage)
        #endif
        var env = MobileEnvironment(
            service: SupabaseWorkService(anonKey: SupabaseConfig.anonKey(bundle: bundle)),
            vault: vault,
            storage: storage,
            appInfo: .fromBundle(bundle),
            clock: .system,
            installationID: InstallationID.current(store: vault, fallback: storage.defaults),
            realtimeTransport: RealtimeFeature.isEnabled(defaults: storage.defaults) ? LiveRealtimeTransport() : nil,
            runsTimers: true,
            reloadWidgetTimelines: MobileWidgetTimelines.reloadAll,
            appearanceDefaults: .standard
        )
        #if DEBUG
        env.weeklyGoalPreview = true
        #endif
        #if DEBUG
        // 〔1.0.30〕 손가락 시험(`AingCheckColdStartUITests`) — 운영 서버 대신 이 컴퓨터 안의 가짜 서버만 본다. Release 에는 이 갈래가 없다.
        if let local = localTestServer(defaults: .standard) {
            env.service = SupabaseWorkService(projectURL: local, anonKey: "local-test")
            env.realtimeTransport = nil
        }
        #endif
        return env
    }

    #if DEBUG
    package static let localTestServerKey = "AingCheckLocalServer"

    /// `-AingCheckLocalServer http://127.0.0.1:<포트>` — 한 번 주면 이 설치에 남는다(링크 · 알림으로 켜지는 실행에는 인자를 줄 수 없다).
    /// 이 컴퓨터(127.0.0.1) 주소만 받는다 — 다른 주소면 없는 것으로 본다.
    package static func localTestServer(defaults: UserDefaults) -> URL? {
        guard let raw = defaults.string(forKey: localTestServerKey), let url = URL(string: raw),
              url.scheme == "http", url.host() == "127.0.0.1" else { return nil }
        defaults.set(raw, forKey: localTestServerKey)
        return url
    }
    #endif

    /// 앱 프로세스의 금고 조립(`live` 가 부른다 — 시험은 가짜 `KeychainAPI` 로 **같은 조립**을 잰다).
    /// 〔C03〕 오염 표식(키 이름만)은 App Group suite 에 둔다 — 위젯의 금고(`WidgetSharedData.live`)도 같은 표식을 봐서,
    /// 앱의 회전 write 와 정리 삭제가 함께 거절된 뒤 남은 낡은 access token 을 위젯이 읽지 않는다.
    /// 〔C03 2차〕 로그아웃 정리 장부 · 설치 식별자는 그 규칙 밖이다(`AingKeychain.staleTolerantKeys` — 낡은 값이 없는 값보다 안전하다).
    package static func makeVault(markerDefaults: UserDefaults, api: KeychainAPI = .live) -> KeychainTokenVault {
        KeychainTokenVault(service: AingKeychain.service, accessGroup: AingKeychain.accessGroup,
                           markerDefaults: markerDefaults, api: api, staleTolerantKeys: AingKeychain.staleTolerantKeys)
    }
}

extension KeychainTokenVault: AingSecretStore {}
extension InMemoryTokenVault: AingSecretStore {}
