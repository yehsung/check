import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 켜는 날 전(legacy) 기준선 — **바꾸기 전 판(d190aabe, 개편 맥 통합 가지의 첫 칸)** 에서 그린 그림 · 낸 요청과 지금 판을 견준다
// (검토 ui#5). 새 코드끼리 견주면(그룹 상태가 없는 판 vs 넣은 판) 조건 없이 들어간 변화는 두 그림에 똑같이 생겨 영원히 초록이다.
//
// 기준선은 Fixtures/legacy-baseline/ 에 있다(그림 셋 · 요청 목록 하나). 다시 쓰려면 **이 파일을 그대로** d190aabe 사본의
// Tests/checkTests/ 에 넣고 `CHECK_LEGACY_BASELINE_RECORD=<폴더>` 로 이 스위트만 돌린 뒤 그 폴더의 파일을 옮긴다 —
// 그래서 이 파일은 **두 판에 다 있는 API 만** 쓴다(그룹 스텁 · 그룹 픽스처를 쓰지 않는다).
// 지금 판에서 기록 모드로 돌리면 기준선이 지금 판이 되어 시험이 뜻을 잃는다 — 기록은 d190aabe 사본에서만 한다.

/// 요청을 전부 적는 스텁(호스트별). 기록 한 줄 = `METHOD 경로?질의 본문`(시각 · 무작위 id 는 자리표로 바꾼다).
final class LegacyBaselineStub: URLProtocol {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var recordsByHost: [String: [String]] = [:]

    static func register(host: String) {
        lock.lock()
        defer { lock.unlock() }
        recordsByHost[host] = []
    }

    static func records(host: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordsByHost[host] ?? []
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LegacyBaselineStub.self]
        return URLSession(configuration: configuration)
    }

    static let teamA = "a0000000-0000-0000-0000-00000000000a"
    static let me = "00000000-0000-0000-0000-0000000000aa"
    static let minji = "00000000-0000-0000-0000-0000000000cc"

    /// 같은 응답을 두 판에 준다. 모르는 RPC 는 '없는 함수'(옛 서버), 표 GET 은 빈 배열.
    static func reply(path: String) -> (Int, String) {
        switch path {
        case "/rest/v1/memberships":
            return (200, #"[{"team_id":"\#(teamA)","role":"owner","teams":{"name":"아잉팀","weekly_goal_hours":50}}]"#)
        case "/rest/v1/rpc/my_team_invite_code":
            return (200, #"[{"invite_code":"AINGTEAM"}]"#)
        case "/rest/v1/rpc/work_tick":
            return (200, #"{"v":1,"server_now":"2026-11-26T03:00:00+00:00","team_id":"\#(teamA)","statuses":[],"sessions_active":[],"sessions_weekly":[],"devices":[],"away":null}"#)
        default:
            if path.hasPrefix("/rest/v1/rpc/") {
                let name = path.dropFirst("/rest/v1/rpc/".count)
                return (404, #"{"code":"PGRST202","message":"Could not find the function public.\#(name) in the schema cache"}"#)
            }
            return (200, "[]")
        }
    }

    /// 시각(ISO · 날짜) · 무작위 uuid 를 자리표로 — 두 판이 다른 날 · 다른 기기에서 돌아도 같은 줄이 되게.
    static func normalize(_ raw: String) -> String {
        let fixed: Set<String> = [teamA, me, minji]
        var text = raw.removingPercentEncoding ?? raw
        text = text.replacingOccurrences(of: #"\d{4}-\d{2}-\d{2}[T ][0-9:.]+(Z|[+-]\d{2}:?\d{2})?"#, with: "<t>",
                                         options: .regularExpression)
        text = text.replacingOccurrences(of: #"\d{4}-\d{2}-\d{2}"#, with: "<d>", options: .regularExpression)
        let uuid = try! NSRegularExpression(pattern: #"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"#)
        let ns = text as NSString
        var out = ""
        var cursor = 0
        for match in uuid.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let found = ns.substring(with: match.range)
            out += fixed.contains(found.lowercased()) ? found.lowercased() : "<uuid>"
            cursor = match.range.location + match.range.length
        }
        out += ns.substring(from: cursor)
        return out
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let host = url.host ?? ""
        let body = Self.canonicalBody(Self.bodyData(from: request))
        let target = url.query.map { "\(url.path)?\($0)" } ?? url.path
        let line = Self.normalize("\(request.httpMethod ?? "GET") \(target) \(body)")
        Self.lock.lock()
        Self.recordsByHost[host, default: []].append(line)
        Self.lock.unlock()
        let (status, text) = Self.reply(path: url.path)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// 본문 JSON 은 키를 정렬해 다시 쓴다 — 인코더의 키 순서는 실행마다 다를 수 있다(값 · 키 이름만 견준다).
    private static func canonicalBody(_ data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
           let sorted = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed]) {
            return String(decoding: sorted, as: UTF8.self)
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func bodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1024)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 1024)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

/// 두 판이 같은 손으로 짓는 장면.
@MainActor
enum LegacyBaselineScene {
    static let fixtureDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/legacy-baseline", isDirectory: true)

    static var recordDirectory: URL? {
        ProcessInfo.processInfo.environment["CHECK_LEGACY_BASELINE_RECORD"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// legacy 부트(켜는 날 전 서버가 주는 값) — 두 판 모두 `AppBootstrap` 이 있다.
    static func legacyBootstrap() -> AppBootstrap {
        let json = #"{"status":"ok","contract":1,"mode":"legacy","gate":"off","server_bundle":9,"features":{"groups_ui":false,"person_work":false},"me":{"can_create_team":true},"limits":{"teams_max":1,"team_member_cap_default":50}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(AppBootstrap.self, from: Data(json.utf8))
    }

    static func store(_ host: String, function: String = #function) -> WorkTimerStore {
        LegacyBaselineStub.register(host: host)
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: LegacyBaselineStub.session())
        let home = CheckTestScratch.directory("token-\(host)", function: function)
        let tokens = TokenUsageStore(
            defaults: CheckTestScratch.defaults("token-\(host)", function: function),
            homeDirectory: home.appendingPathComponent("home", isDirectory: true),
            cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
        )
        let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: CheckTestScratch.defaults(host, function: function), tokenUsage: tokens)
        store.isMenuPresented = true
        return store
    }

    static func stop(_ store: WorkTimerStore) {
        store.tickerTask?.cancel()
        store.refreshTask?.cancel()
    }

    /// 팀 있는 legacy 홈(지금 그림 그대로여야 하는 첫 화면).
    static func home(_ host: String, bootstrap: AppBootstrap?) -> WorkTimerStore {
        let store = store(host)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: LegacyBaselineStub.me)
        store.appBootstrap = bootstrap
        store.currentTeamID = LegacyBaselineStub.teamA
        store.teamName = "아잉팀"
        store.teamMembers = [
            TeamMemberStatus(id: LegacyBaselineStub.me, name: "예성", status: .offWork, updatedAt: nil, currentSessionStartedAt: nil,
                             weeklyDurationSeconds: 7_200),
            TeamMemberStatus(id: LegacyBaselineStub.minji, name: "민지", status: .offWork, updatedAt: nil,
                             currentSessionStartedAt: nil, weeklyDurationSeconds: 3_600),
        ]
        return store
    }

    /// 로그아웃 상태(로그인 · 가입 화면).
    static func signedOut(_ host: String) -> WorkTimerStore {
        let store = store(host)
        store.session = nil
        store.syncMessage = "로그인 필요"
        return store
    }

    static func bitmap(_ view: some View) -> NSBitmapImageRep? {
        CheckRenderSettle.bitmap(view.fixedSize(), scale: 2)
    }

    static func characterDefaults(_ label: String, function: String = #function) -> UserDefaults {
        CheckTestScratch.defaults("character-\(label)", function: function)
    }
}

@Suite(.serialized)
@MainActor
struct LegacyBaselineTests {
    /// 기록 모드면 그림을 쓰고 참, 아니면 기준선과 견준다.
    private func check(_ name: String, _ bitmap: NSBitmapImageRep) throws {
        if let dir = LegacyBaselineScene.recordDirectory {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: dir.appendingPathComponent("\(name).png"))
            return
        }
        let url = LegacyBaselineScene.fixtureDirectory.appendingPathComponent("\(name).png")
        let baseline = try #require(NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                                    "기준선 그림이 없다: \(url.path)")
        let now = try #require(bitmap.cgImage)
        let diff = try #require(CheckRenderDiff(baseline, now))
        #expect(diff.looksSame, "legacy \(name) 이 바꾸기 전 판(d190aabe)과 다르다: \(diff)")
    }

    @Test("legacy 홈 그림 = d190aabe 그림(부트 없음 · legacy 부트 둘 다)")
    func legacyHomeMatchesBaseline() throws {
        for (label, bootstrap) in [("none", nil), ("legacy", LegacyBaselineScene.legacyBootstrap())] as [(String, AppBootstrap?)] {
            let store = LegacyBaselineScene.home("legacy-baseline-home-\(label)", bootstrap: bootstrap)
            defer { LegacyBaselineScene.stop(store) }
            let view = CheckMenuView(store: store, characterDefaults: LegacyBaselineScene.characterDefaults("home-\(label)"))
            let bitmap = try #require(LegacyBaselineScene.bitmap(view))
            // 기준선은 부트 없는 판 한 장 — legacy 부트도 같은 그림이어야 한다.
            if label == "none" { try check("home", bitmap) } else if LegacyBaselineScene.recordDirectory == nil { try check("home", bitmap) }
        }
    }

    @Test("legacy 로그인 · 가입 화면 그림 = d190aabe 그림")
    func legacyLoginMatchesBaseline() throws {
        let signIn = LegacyBaselineScene.signedOut("legacy-baseline-signin")
        let signUp = LegacyBaselineScene.signedOut("legacy-baseline-signup")
        defer { LegacyBaselineScene.stop(signIn); LegacyBaselineScene.stop(signUp) }
        try check("signin", try #require(LegacyBaselineScene.bitmap(
            CheckMenuView(store: signIn, characterDefaults: LegacyBaselineScene.characterDefaults("signin")))))
        try check("signup", try #require(LegacyBaselineScene.bitmap(
            CheckMenuView(store: signUp, initialAuthMode: .signUp, characterDefaults: LegacyBaselineScene.characterDefaults("signup")))))
    }

    @Test("legacy 30초 길 요청 전부(경로 · 질의 · 본문) = d190aabe 목록 — 멤버십 확정 · 팀 상태 · 박자 · 팝오버 즉시 새로고침")
    func legacyRequestsMatchBaseline() async throws {
        var lines: [String] = []
        for (label, bootstrap) in [("none", nil), ("legacy", LegacyBaselineScene.legacyBootstrap())] as [(String, AppBootstrap?)] {
            let host = "legacy-baseline-requests-\(label)"
            let store = LegacyBaselineScene.store(host)
            defer { LegacyBaselineScene.stop(store) }
            store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: LegacyBaselineStub.me)
            store.appBootstrap = bootstrap
            await store.confirmMembership()
            await store.refreshTeamStatus()
            _ = await store.workTickIfPossible()
            await store.refreshTeamStatusOnDemand()
            try? await Task.sleep(for: .milliseconds(100))
            lines.append("== \(label)")
            // 같은 계기의 배경 요청은 순서가 섞일 수 있다 — 줄 모음으로 견준다(빠지거나 더 생긴 줄 · 바뀐 본문을 잡는다).
            lines += LegacyBaselineStub.records(host: host).sorted()
        }
        let text = lines.joined(separator: "\n") + "\n"
        if let dir = LegacyBaselineScene.recordDirectory {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try text.write(to: dir.appendingPathComponent("requests.txt"), atomically: true, encoding: .utf8)
            return
        }
        let url = LegacyBaselineScene.fixtureDirectory.appendingPathComponent("requests.txt")
        let baseline = try String(contentsOf: url, encoding: .utf8)
        #expect(text == baseline, "legacy 요청이 바꾸기 전 판(d190aabe)과 다르다\n--- 기준선\n\(baseline)--- 지금\n\(text)")
    }
}
