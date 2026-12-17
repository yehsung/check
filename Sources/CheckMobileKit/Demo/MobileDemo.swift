#if DEBUG
import CheckCore
import CheckMobileShared
import Foundation

/// 데모 모드(SPEC-ios-build §1-8) — **DEBUG 빌드에서만 컴파일된다.** Release 바이너리에는 이 파일도, 스텁 서버도 없다.
///
/// 실행: `simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute <라우트>`
/// - 서버: `MobileStubURLProtocol`(호스트 `demo.aingcheck.invalid`)이 `Demo/Fixtures/**` 의 고정 JSON 을 돌려준다.
/// - 시계: 2026-09-17 14:05 KST 에 멈춰 있다(`MobileClock.demoInstant`).
/// - 세션: 로그인된 데모 계정(라우트 `login` · `signup` · `signup/create` · `reset` 이면 로그아웃 상태, `update` 면 업데이트 필요 화면).
/// - 실시간 없음(소켓 nil) · 키체인·App Group 을 건드리지 않는다(메모리 금고 · 임시 저장소 — 실행마다 비운다).
/// - 화면 모드: `-AingCheckDemoAppearance light|dark|system`(없으면 시스템). 실행 중 바꾸기는 `MobileAppearanceDemo`(Darwin 알림).
///
/// 라우트: `now|now/teamless|messages|messages/<peer>|rankings/league|rankings/tokens|rankings/minigame|games|games/timing|games/flappy|
/// games/gomoku/lobby|games/gomoku/match|me|me/shop|me/feedback|me/settings|login|update` (`AingRoute(path:)` 로 연다).
/// AI 대국 장면 `games/gomoku/ai[/white|/thinking|/result|/pick]` 은 `AingRoute` 가 모르는 데모 전용 표기다 — 앱 모델이 오목 로비로
/// 열고 오목 화면이 대본대로 판을 세운다(`MobileDemoGomokuAI` — AI 판은 서버에 닿지 않으므로 픽스처가 필요 없다).
/// 상점 뽑기 시트 장면 `me/shop/odds`(확률표가 열린 채) · `me/shop/exchange`(조각 교환이 열린 채)도 `AingRoute` 가 모르는
/// 데모 전용 표기다 — 값(`MobileDemoShopSheetRoute`)이 **라우트를 `me/shop` 으로 바꿔** 열고(장면도 `_me-shop`)
/// 시트 이름만 `MeDemoHooks.gachaAction()` 에 내준다(깃발 `-AingCheckDemoMeGacha` 와 같은 자리로 온다).
/// 도전 미션 · 주간 받기 장면 `me/missions[/claimable|/progress|/claimed|/fresh]` · `me/weekly[/done|/legacy]` 도
/// `AingRoute` 가 모르는 데모 전용 표기다 — 값(`MobileDemoMissionsRoute`)이 **기존 장면 + 픽스처 바늘**로 풀고 나 탭을 연다
/// (새 장면 폴더를 만들지 않는 까닭은 그 파일 머리말에 있다).
/// 우리 팀 전체 명단 장면 `now/team[/empty|/failed|/loading|/noteam|/entry-off]` 도 `AingRoute` 가 모르는 데모 전용 표기다 —
/// 값(`MobileDemoTeamRosterRoute`)이 기존 장면 + 픽스처 바늘로 풀고 지금 탭 위에 명단 화면을 쌓는다.
/// `now/teamless` 는 **탭 라우트가 아니라 서버 상태 장면**이다(`update` 와 같은 갈래) — 소속 픽스처가 빈 배열이라 지금 탭이
/// 무소속 합류 카드로 선다. `AingRoute` 로 열리지 않으므로 라우터는 기본 탭(지금)에 그대로 머문다.
/// 로그인 아래 화면(w16 — 앱스토어 스크린샷): `signup`(코드 합류) · `signup/create`(팀 만들기) ·
/// `signup/confirm`(가입 이메일 인증코드 — 미확인 계정의 출구) · `reset`(비밀번호 재설정) —
/// `MobileAuthRoute.demo` 가 열고, 픽스처는 `Demo/Fixtures/session/`(가입·합류·생성·재설정 3단 · 인증코드 재전송/검증 응답).
/// `_signup-confirm` 장면의 `auth.signup.post.json` 만 **세션 없는 가입 응답**(설정을 켠 서버)이라 코드 단계를 재현한다.
///
/// ## 픽스처 규칙(탭 작업자가 자기 폴더에 더한다 — `Demo/Fixtures/<탭>/…json`)
/// 1. 파일 이름(확장자 뺀 것)이 **요청 키**다. 폴더 이름은 소유 구분일 뿐 키에 들어가지 않는다 — 키는 모든 폴더에서 유일해야 한다
///    (`BaseDemoFixtureTests` 가 중복을 잡는다).
///    - RPC `POST /rest/v1/rpc/<fn>` → `rpc.<fn>`
///    - 표 `<METHOD> /rest/v1/<table>` → `rest.<table>.<method 소문자>` (예: `rest.memberships.get`)
///    - 인증 `<METHOD> /auth/v1/<a>/<b>` → `auth.<a>.<b>.<method 소문자>` (예: `auth.token.post`, `auth.logout.post`)
///    - 저장소 `<METHOD> /storage/v1/...` → `storage.<method 소문자>`
/// 2. 변형: `<키>@<바늘>.json` 은 요청 본문이나 쿼리에 `<바늘>` 글자가 들어 있을 때 기본 파일보다 먼저 고른다(바늘이 긴 것 우선).
///    예: `rpc.gomoku_state@match-live-1.json`.
/// 3. 장면: `_<장면>` 폴더 안의 파일은 그 장면일 때만 쓰고, 같은 키의 바깥 파일보다 우선한다. 장면 이름 = 라우트의 `/` 를 `-` 로 바꾼 것
///    (예: 라우트 `games/gomoku/match` → `_games-gomoku-match`, `update` → `_update`).
/// 4. 파일이 JSON 객체이고 `"__status"` 키가 있으면 그 상태 코드와 `"__body"` 값을 응답으로 쓴다(오류 재현).
/// 5. 키에 맞는 파일이 없으면 404 PGRST202(함수·표 없음)로 답한다 — 스토어는 "옛 서버"처럼 조용히 접어야 한다.
/// 6. 금지 호출(`MobileForbiddenCalls`)은 403 으로 답하고 콘솔에 `[AingCheckDemo] 금지 호출` 을 찍는다.
/// 7. 사람 이름은 지어낸 값만(실사용자 이름 금지). 데모 사용자 id 는 `MobileDemo.userID`.
package enum MobileDemo {
    package static let host = "demo.aingcheck.invalid"
    package static let userID = "d0000000-0000-4000-8000-000000000001"
    /// 데모 계정 주소. 값 자체는 `MobileAuthRoute` 가 쥔다 — 라우트 해석(`signup/confirm`)이 이 주소로 코드 화면을 여는데
    /// 그 파일은 릴리스 빌드에도 들어가고 이 파일은 DEBUG 전용이라 거꾸로 참조할 수 없다(두 곳에 적으면 갈린다).
    package static let email = MobileAuthRoute.demoEmail
    package static let installationID = "d0000000-0000-4000-8000-0000000000aa"

    /// 실행 인자 → 데모 라우트. 데모가 아니면 nil.
    package static func launchRoute(arguments: [String]) -> String? {
        guard value(of: "-AingCheckDemo", in: arguments).map(isTruthy) == true else { return nil }
        let route = value(of: "-AingCheckDemoRoute", in: arguments)?.trimmingCharacters(in: .whitespaces)
        return (route?.isEmpty == false) ? route! : "now"
    }

    /// 데모 조립. 데모가 아니면 nil.
    @MainActor
    package static func environment(arguments: [String]) -> MobileEnvironment? {
        guard let requested = launchRoute(arguments: arguments) else { return nil }
        // 상점 뽑기 시트 장면(`me/shop/odds` · `me/shop/exchange`)은 **라우트를 상점으로 바꿔** 푼다 — 그러면 아래 장면 이름도
        // `me-shop` 으로 제대로 풀린다(바꾸지 않으면 장면이 `me-shop-odds` 가 되어 픽스처가 하나도 안 닿는다).
        // 열어 둘 시트 이름은 `MeDemoHooks.gachaAction()` 이 같은 값에서 따로 읽는다(까닭은 그 값의 머리말에).
        // 생일 선물 축하 시트 장면(`me/gift…`)도 **라우트를 나 탭으로 바꿔** 푼다(장면 `me` — 기존 장면만 쓴다). 열린 선물은 바늘로 고른다
        // (아래 스텁 응답기 — 까닭은 `MobileDemoCakeGiftRoute` 머리말), 시트에 시킬 일은 `MeDemoHooks.cakeGiftAction()` 이 읽는다.
        let cakeGift = MobileDemoCakeGiftRoute(demoRoute: requested)
        // 우리 팀 명단 장면(`now/team…`)도 **라우트를 지금 탭으로 바꿔** 풀고 장면 · 바늘은 값이 쥔다(`MobileDemoTeamRosterRoute` 머리말).
        let teamRoster = MobileDemoTeamRosterRoute(demoRoute: requested)
        let route = teamRoster?.openRoute ?? cakeGift?.openRoute ?? MobileDemoShopSheetRoute(demoRoute: requested)?.openRoute ?? requested
        let scenario = teamRoster?.scene ?? route.replacingOccurrences(of: "/", with: "-").lowercased()
        let index = MobileDemoFixtures.load()
        // 도전 미션 · 주간 받기 장면(`me/missions…` · `me/weekly…`)은 **기존 장면 + 픽스처 바늘**로 푼다.
        // 새 장면 폴더를 만들지 않는 까닭과 바늘을 본문 꼬리에 붙이는 까닭은 `MobileDemoMissionsRoute` 머리말에 있다.
        let missions = MobileDemoMissionsRoute(demoRoute: route)
        // 선물 장면의 수령 기록 — 받은 뒤 요청은 받은 뒤 바늘로 고른다(받은 것만 보유 · 선물 없음 — `MobileDemoCakeGiftRoute` 머리말).
        let giftLedger = cakeGift?.makeLedger() ?? MobileDemoCakeGiftRoute.Ledger()
        // 〔게임 스위치 12-12〕 `-AingCheckDemoGameSwitchesOff hill,hill_duel,bump_soccer,tank` — 서버가 그 게임들을 끈 것처럼 `game_switches` 에 답한다
        // (앱의 진짜 읽기 길 · 저장 · 칸 숨김을 그대로 지난다). 인자가 없으면 픽스처가 없어 404 = 옛 서버 → 모두 켜짐.
        // `-AingCheckDemoGameSwitchesOffAfter <초>` 를 더하면 서버가 실행 그 초 뒤에 끈 것처럼 답한다(그 전엔 모두 켜짐) — 판 시작도 그때부터 `game_off`.
        let switches = MobileDemoGameSwitches(arguments: arguments, launchedAt: Date())
        MobileStubURLProtocol.register(host: host) { raw in
            if let reply = switches?.reply(to: raw, now: Date()) { return reply }
            // 선물 장면이면 바늘(`demo-gift` · 받은 뒤 `demo-gift-got-…`)을 먼저 붙인다 — 그 뒤는 다른 장면과 같은 길이다.
            let request = teamRoster?.rewrite(raw) ?? cakeGift.map { $0.rewrite(raw, ledger: giftLedger) } ?? raw
            var response = index.response(for: missions?.rewrite(request) ?? request, scenario: missions?.scene ?? scenario)
            if let teamRoster { response.delay = teamRoster.responseDelay(for: request) }
            if cakeGift != nil { giftLedger.record(raw, response: response) }
            return response
        }

        let storage = AingSharedStorage.temporary(name: "demo")
        try? FileManager.default.removeItem(at: storage.directory)
        if let suite = storage.defaultsSuiteName {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        storage.ensureDirectory()

        // 화면 모드: 기기 설정(`.standard`)을 건드리지 않게 전용 suite 에 두고 실행마다 시작값으로 되돌린다.
        let appearanceDefaults = UserDefaults(suiteName: appearanceSuiteName) ?? storage.defaults
        seedAppearance(arguments: arguments, into: appearanceDefaults)

        let vault = InMemoryTokenVault()
        // 로그인·가입·재설정 장면은 로그아웃 상태로 시작한다(세션을 심지 않는다) — 그 밖은 로그인된 데모 계정.
        if !MobileAuthRoute.startsSignedOut(demoRoute: route) {
            vault.write(accessToken, key: AingKeychain.accessTokenKey)
            vault.write("demo-refresh-token", key: AingKeychain.refreshTokenKey)
            storage.defaults.set(userID, forKey: AingSharedKeys.userID)
            storage.defaults.set(email, forKey: AingSharedKeys.email)
        }

        return MobileEnvironment(
            service: SupabaseWorkService(
                projectURL: URL(string: "https://\(host)")!,
                anonKey: "demo-anon-key",
                session: MobileStubURLProtocol.makeSession()
            ),
            vault: vault,
            storage: storage,
            appInfo: MobileAppInfo(build: 1, version: "0.1.0", osVersion: MobileAppInfo.fromBundle().osVersion, apnsEnvironment: nil),
            clock: .fixed(MobileClock.demoInstant),
            installationID: installationID,
            realtimeTransport: nil,
            runsTimers: false,
            reloadWidgetTimelines: {},
            // 미션 · 주간 라우트는 `AingRoute` 가 모르는 글자다 — 앱에는 **나 탭**(`me`)을 넘긴다(안 넘기면
            // `openDemoRouteIfNeeded` 가 돌아서서 기본 탭에 머물고 미션 절이 화면에 없다).
            demoRoute: missions?.openRoute ?? route,
            appearanceDefaults: appearanceDefaults
        )
    }

    package static let appearanceSuiteName = "com.yehsung.aingcheck.scratch.demo-appearance"

    /// 〔게임 스위치〕 `-AingCheckDemoGameSwitchesOff <키,키…>` → 끈 키(쉼표로 가름 · 빈 값이면 모두 켜짐). 인자가 없으면 nil.
    package static func gameSwitchesOffKeys(arguments: [String]) -> [String]? {
        guard let raw = value(of: "-AingCheckDemoGameSwitchesOff", in: arguments) else { return nil }
        return raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// `game_switches` 응답 본문(서버와 같은 모양).
    package static func gameSwitchesBody(off keys: [String]) -> String {
        let off = keys.map { "\"\($0)\"" }.joined(separator: ",")
        let all = GameSwitchKey.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        return #"{"v":1,"off":[\#(off)],"keys":[\#(all)]}"#
    }

    /// `-AingCheckDemoGameSwitchesOffAfter <초>` — 서버가 실행 그 초 뒤에 끈 것처럼. 없거나 틀리면 nil(처음부터 꺼짐).
    package static func gameSwitchesOffAfter(arguments: [String]) -> TimeInterval? {
        value(of: "-AingCheckDemoGameSwitchesOffAfter", in: arguments).flatMap(TimeInterval.init).map { max(0, $0) }
    }

    /// 〔게임 스위치 · 캡처〕 `-AingCheckDemoGameSwitchesReadAfter <초>` — 실행 그 초 뒤에 스위치를 한 번 다시 읽는다(당겨서 새로고침과 같은 `refresh(force:)`).
    /// 데모 시계는 멈춰 있어 앞으로 오기(60초 스로틀)가 다시 읽지 못한다 — 판 시작 거절이 아닌 길로 꺼짐을 아는 장면을 찍으려고 둔다. 없거나 틀리면 nil.
    package static func gameSwitchesReadAfter(arguments: [String]) -> TimeInterval? {
        value(of: "-AingCheckDemoGameSwitchesReadAfter", in: arguments).flatMap(TimeInterval.init).map { max(0, $0) }
    }

    /// 〔게임 스위치 · 캡처〕 `-AingCheckDemoOpenLink <url>`(+ `-AingCheckDemoOpenLinkAfter <초>` · 없으면 4초) — 실행 뒤 그 링크를 연다.
    /// 앱 모델이 바깥 링크와 **같은 문**(`handleOpenURL` — `onOpenURL` 이 부르는 자리)으로 넘긴다. 링크 · 초가 틀리면 nil.
    package static func openLink(arguments: [String]) -> (url: URL, after: TimeInterval)? {
        guard let raw = value(of: "-AingCheckDemoOpenLink", in: arguments), let url = URL(string: raw), url.scheme != nil else { return nil }
        let after = value(of: "-AingCheckDemoOpenLinkAfter", in: arguments).flatMap(TimeInterval.init) ?? 4
        return (url, max(0, after))
    }

    /// 데모 실행의 화면 모드 시작값: `-AingCheckDemoAppearance light|dark|system` 이면 그 값, 없으면 지난 실행에서 고른 값을 지워 시스템.
    package static func seedAppearance(arguments: [String], into defaults: UserDefaults) {
        defaults.removeObject(forKey: MobileAppearanceStore.defaultsKey)
        if let raw = value(of: "-AingCheckDemoAppearance", in: arguments)?.lowercased() {
            defaults.set(raw, forKey: MobileAppearanceStore.defaultsKey)
        }
    }

    /// exp 가 2100-01-01 인 가짜 JWT(서명 없음 — 데모 스텁은 검증하지 않는다). 실행 직후 갱신이 돌지 않게 한다.
    package static let accessToken: String = {
        func b64(_ text: String) -> String {
            Data(text.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return b64(#"{"alg":"none","typ":"JWT"}"#) + "." + b64(#"{"sub":"\#(userID)","exp":4102444800,"role":"authenticated"}"#) + ".demo"
    }()

    private static func value(of flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private static func isTruthy(_ raw: String) -> Bool {
        ["yes", "1", "true"].contains(raw.lowercased())
    }
}

/// 〔게임 스위치 · 데모 스텁〕 서버 스위치 흉내 — `game_switches` 답 + 꺼진 혼자 게임의 판 시작 거절(`minigame_start_round` → `game_off`, 계약 §4).
/// `-AingCheckDemoGameSwitchesOffAfter <초>` 가 있으면 실행 그 초 뒤에 끈 것처럼 답한다(그 전엔 모두 켜짐) — 앱이 켜짐으로 읽어 둔 사이
/// 서버가 끄는 장면(링크 · 혼자 게임 화면) 캡처용. 앱 쪽은 아무것도 흉내 내지 않는다(읽기 · 거절 · 다시 읽기 · 숨김 모두 진짜 길).
package struct MobileDemoGameSwitches: Sendable {
    /// 끈 키(서버 글자 그대로).
    package let off: [String]
    /// 서버가 끈 때. nil = 처음부터 꺼짐.
    package let flipAt: Date?

    package init?(arguments: [String], launchedAt: Date) {
        guard let off = MobileDemo.gameSwitchesOffKeys(arguments: arguments) else { return nil }
        self.off = off
        flipAt = MobileDemo.gameSwitchesOffAfter(arguments: arguments).map { launchedAt.addingTimeInterval($0) }
    }

    /// 스위치가 답할 요청이면 그 답(아니면 nil — 픽스처 길로 간다).
    package func reply(to request: MobileStubRequest, now: Date) -> MobileStubResponse? {
        let flipped = flipAt.map { now >= $0 } ?? true
        switch request.rpcName {
        case "game_switches":
            return .json(MobileDemo.gameSwitchesBody(off: flipped ? off : []))
        case "minigame_start_round":
            // 꺼진 혼자 게임은 서버가 판 시작을 `game_off` 로 거절한다(토큰 없음). 켜진 게임은 픽스처 길 그대로.
            guard flipped, let game = Self.startRoundGame(request), off.contains(game) else { return nil }
            return .json(#"{"status":"game_off"}"#)
        default:
            return nil
        }
    }

    private static func startRoundGame(_ request: MobileStubRequest) -> String? {
        let object = (try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8))) as? [String: Any]
        return object?["p_game"] as? String
    }
}

/// 픽스처 색인(읽기 전용 — 한 번 만들고 여러 스레드가 읽는다).
package final class MobileDemoFixtures: Sendable {
    package struct Entry: Sendable, Equatable {
        package let key: String
        package let needle: String?
        package let scenario: String?
        package let relativePath: String
        package let data: Data
    }

    package let entries: [Entry]

    package init(entries: [Entry]) {
        self.entries = entries
    }

    /// 패키지 리소스 `Fixtures` 폴더 전체를 읽는다.
    package static func load(bundle: Bundle = .module) -> MobileDemoFixtures {
        guard let root = bundle.url(forResource: "Fixtures", withExtension: nil) else {
            return MobileDemoFixtures(entries: [])
        }
        return load(root: root)
    }

    package static func load(root: URL) -> MobileDemoFixtures {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return MobileDemoFixtures(entries: [])
        }
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        var entries: [Entry] = []
        for case let url as URL in enumerator where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url) else { continue }
            let full = url.standardizedFileURL.resolvingSymlinksInPath().path
            let relative = full.hasPrefix(rootPath) ? String(full.dropFirst(rootPath.count + 1)) : url.lastPathComponent
            let folders = relative.split(separator: "/").dropLast()
            let scenario = folders.last(where: { $0.hasPrefix("_") }).map { String($0.dropFirst()).lowercased() }
            let name = url.deletingPathExtension().lastPathComponent
            let parts = name.split(separator: "@", maxSplits: 1).map(String.init)
            entries.append(Entry(
                key: parts[0],
                needle: parts.count > 1 ? parts[1] : nil,
                scenario: scenario,
                relativePath: relative,
                data: data
            ))
        }
        return MobileDemoFixtures(entries: entries.sorted { $0.relativePath < $1.relativePath })
    }

    /// 요청 → 픽스처 키(파일 이름 규칙 1).
    package static func key(for request: MobileStubRequest) -> String {
        let method = request.method.lowercased()
        if let rpc = request.rpcName { return "rpc.\(rpc)" }
        let segments = request.path.split(separator: "/").map(String.init)
        if segments.count >= 3, segments[0] == "rest", segments[1] == "v1" {
            return "rest.\(segments[2]).\(method)"
        }
        if segments.count >= 3, segments[0] == "auth", segments[1] == "v1" {
            return (["auth"] + segments.dropFirst(2) + [method]).joined(separator: ".")
        }
        if segments.first == "storage" { return "storage.\(method)" }
        return "unknown.\(method)"
    }

    /// 같은 장면·같은 키 안에서 바늘이 같은 파일이 두 개 이상이면 그 목록(테스트가 0 을 단언한다).
    package var duplicateKeys: [String] {
        var seen: [String: String] = [:]
        var dupes: [String] = []
        for entry in entries {
            let id = "\(entry.scenario ?? "")|\(entry.key)|\(entry.needle ?? "")"
            if let first = seen[id] {
                dupes.append("\(first) ↔ \(entry.relativePath)")
            } else {
                seen[id] = entry.relativePath
            }
        }
        return dupes
    }

    package func entry(for request: MobileStubRequest, scenario: String?) -> Entry? {
        let key = Self.key(for: request)
        let haystack = request.bodyText + "&" + request.query
        let candidates = entries.filter { $0.key == key && ($0.scenario == nil || $0.scenario == scenario) }
        func matches(_ entry: Entry) -> Bool { entry.needle.map { haystack.contains($0) } ?? true }
        // 장면 파일 > 바깥 파일, 그 안에서 바늘(긴 것) > 기본.
        let ranked = candidates.filter(matches).sorted { lhs, rhs in
            let ls = lhs.scenario != nil ? 1 : 0, rs = rhs.scenario != nil ? 1 : 0
            if ls != rs { return ls > rs }
            return (lhs.needle?.count ?? -1) > (rhs.needle?.count ?? -1)
        }
        return ranked.first
    }

    package func response(for request: MobileStubRequest, scenario: String?) -> MobileStubResponse {
        if let violation = MobileForbiddenCalls.violation(request) {
            print("[AingCheckDemo] 금지 호출: \(violation)")
            return .json(#"{"message":"forbidden on phone"}"#, status: 403)
        }
        guard let entry = entry(for: request, scenario: scenario) else {
            // 통합 점검용 한 줄: 데모 라우트마다 어떤 키가 픽스처 없이 404 로 접혔는지 콘솔(simctl launch --stdout)에서 센다.
            print("[AingCheckDemo] 픽스처 없음: \(Self.key(for: request)) 장면=\(scenario ?? "-")")
            return .missingFunction(Self.key(for: request))
        }
        if let object = try? JSONSerialization.jsonObject(with: entry.data) as? [String: Any],
           let status = object["__status"] as? Int {
            let body = object["__body"].flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed]) } ?? Data("{}".utf8)
            return MobileStubResponse(status: status, body: body)
        }
        return MobileStubResponse(status: 200, body: entry.data)
    }
}
#endif
