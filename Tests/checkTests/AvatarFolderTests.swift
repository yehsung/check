import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 프로필 사진 새 경로(12-06 · 결재 #d_G2p8Dz9grPbf '1.0.23 · 0.4.3에 함께 넣어 고치기')
//
// 12-01 켜는 날부터 서버는 `avatars/<uid 소문자>/<이름>.jpg` 에만 올리기를 허락한다(G09 가 옛 `<uid>.jpg` 정책을 거둠). 맥은 옛 자리로
// 올려 사진 바꾸기가 막혔고, '지우기'는 옛 파일을 못 보고 not_found 를 받아 "되돌렸어요"라고 말했다(서버 안정화 인계
// `.claude/group-photo-1206/avatar-upload-blocked-1206.md`). 이 스위트가 지키는 것:
//  ① 경로 — uid · 파일 이름을 **소문자로**(정책이 `auth.uid()::text` 와 글자 그대로 견준다 · Swift UUID 는 대문자), 서버 정규식 모양.
//  ② 올리기 — x-upsert 없음 · `image/jpeg` · PATCH 주소에 `?v=` 없음 · 옛 사진이 **내 폴더** 안이었을 때만 지움.
//  ③ 지우기 — 읽기 → 폴더 파일 → 옛 파일 → 표 → 옛 공개 주소 확인 순서. 옛 파일은 공개 주소로 **확인한 뒤에만** '없음'.
// 공용 코어(`Sources/CheckCore/AvatarFolder.swift`)는 아이폰 1.0.23 몫과 같은 파일이다(모바일 개발 12-06 — 두 기기 같은 판정 · 같은 문구).
//  ④ 스토어 — 서버 문(`features.avatar_folder`)이 열렸을 때만 새 길, 닫혔으면 옛 길(요청 바이트 그대로).
// 스텁은 보낸 것을 되돌려 줄 뿐이라 서버 정책과의 왕복은 못 잰다 — 그 몫은 `AvatarFolderLiveTests`(로컬 시험 서버, 평소엔 건너뜀).

// MARK: - 스텁

/// 요청마다 머리글 · 본문까지 남기고, 응답은 호스트별 처리기가 정한다(자물쇠 뒤 — 시험이 병렬로 돈다).
final class AvatarFolderStubProtocol: URLProtocol {
    struct Reply: Sendable {
        var status: Int = 200
        var body: String = "[]"
    }

    struct Call: Sendable {
        let url: URL
        let method: String
        let headers: [String: String]
        let body: Data

        var path: String { url.path }
        var query: String { url.query ?? "" }
        func header(_ name: String) -> String? {
            headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
        var json: [String: Any] { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:] }
        /// 한 줄 요약(순서 단언용): "POST /storage/v1/object/avatars/…".
        var line: String { "\(method) \(path)" }
    }

    typealias Handler = @Sendable (_ call: Call) -> Reply?

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    private nonisolated(unsafe) static var callsByHost: [String: [Call]] = [:]

    static func register(host: String, handler: @escaping Handler) {
        lock.lock()
        defer { lock.unlock() }
        handlers[host] = handler
        callsByHost[host] = []
    }

    static func calls(host: String) -> [Call] {
        lock.lock()
        defer { lock.unlock() }
        return callsByHost[host] ?? []
    }

    /// 사진에 닿는 요청만(스토리지 · profiles). 스토어 시험의 배경 요청(현황 · 순위 등)은 뺀다.
    static func avatarCalls(host: String) -> [Call] {
        calls(host: host).filter { $0.path.hasPrefix("/storage/v1/object/") || $0.path == "/rest/v1/profiles" }
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AvatarFolderStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let call = Call(url: request.url!, method: request.httpMethod ?? "GET",
                        headers: request.allHTTPHeaderFields ?? [:], body: Self.bodyData(from: request))
        Self.lock.lock()
        Self.callsByHost[host, default: []].append(call)
        let handler = Self.handlers[host]
        Self.lock.unlock()
        let reply = handler?(call) ?? Reply()
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let size = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: size)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

private enum AF {
    /// 서버가 주는 uid 는 소문자다. 대문자 쪽은 '소문자로 내린다'를 재려고 일부러 둔다.
    static let me = "0a1b2c3d-0000-4000-8000-00000000ab12"
    static let meUpper = "0A1B2C3D-0000-4000-8000-00000000AB12"
    static let other = "0f0f0f0f-0000-4000-8000-0000000000ff"
    static let fileID = "C0FFEE00-1111-4222-8333-444455556666"
    static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])

    static let notFound = AvatarFolderStubProtocol.Reply(status: 400, body: #"{"statusCode":"404","error":"not_found","message":"Object not found"}"#)
    static let forbidden = AvatarFolderStubProtocol.Reply(status: 400, body: #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#)

    static func publicURL(_ host: String, _ path: String) -> String { "http://\(host)/storage/v1/object/public/avatars/\(path)" }
    static func avatarRow(_ url: String?) -> AvatarFolderStubProtocol.Reply {
        AvatarFolderStubProtocol.Reply(body: url.map { #"[{"avatar_url":"\#($0)"}]"# } ?? #"[{"avatar_url":null}]"#)
    }

    static func service(host: String) -> SupabaseWorkService {
        SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                            session: AvatarFolderStubProtocol.session())
    }

    /// 서버 올리기 정책(`avatar folder owner can upload` check)과 매일 청소(`storage_purge_candidates` ②)의 이름 정규식 그대로.
    static let serverFolderPattern = #"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg$"#
    static func matchesServer(_ name: String) -> Bool { name.range(of: serverFolderPattern, options: .regularExpression) != nil }
}

// MARK: - ① 경로

@Suite("프로필 사진 새 경로 — 경로 규칙")
struct AvatarPathTests {
    @Test("새 경로는 uid · 파일 이름을 소문자로 내리고 서버 정책 정규식에 맞는다 · 옛 경로는 바이트 그대로")
    func folderPathMatchesServerRule() {
        let path = AvatarPath.folderObjectPath(userID: AF.meUpper, fileID: AF.fileID)
        #expect(path == "\(AF.me)/c0ffee00-1111-4222-8333-444455556666.jpg")
        #expect(AF.matchesServer(path))
        // Swift 가 만드는 무작위 이름(대문자 UUID)도 내려서 맞는다 — 열 번.
        for _ in 0..<10 {
            #expect(AF.matchesServer(AvatarPath.folderObjectPath(userID: UUID().uuidString, fileID: UUID().uuidString)))
        }
        // 내리지 않은 경로는 서버가 거절한다(이 시험이 정규식을 제대로 쥐고 있는지 — 대조군).
        #expect(!AF.matchesServer("\(AF.meUpper)/x.jpg"))
        #expect(AF.matchesServer(AvatarPath.folderObjectPath(userID: AF.me, fileID: AvatarPath.newFileID())))
        #expect(AvatarPath.objectEndpoint("a/b.jpg") == "/storage/v1/object/avatars/a/b.jpg")
        #expect(AvatarPath.publicURL(projectURL: URL(string: "https://p.supabase.co")!, objectPath: "a/b.jpg")
                == "https://p.supabase.co/storage/v1/object/public/avatars/a/b.jpg")
    }

    @Test("주소 → 경로: 표지 뒤 · ?·# 앞 · 표지 없거나 비면 nil")
    func objectPathFromURL() {
        let base = "https://p.supabase.co/storage/v1/object/public/avatars/"
        #expect(AvatarPath.objectPath(avatarURL: base + "\(AF.me).jpg?v=123-abc") == "\(AF.me).jpg")
        #expect(AvatarPath.objectPath(avatarURL: base + "\(AF.me)/x.jpg#f") == "\(AF.me)/x.jpg")
        #expect(AvatarPath.objectPath(avatarURL: base) == nil)
        #expect(AvatarPath.objectPath(avatarURL: "https://elsewhere.example/a.jpg") == nil)
        #expect(AvatarPath.objectPath(avatarURL: nil) == nil)
    }

    @Test("지워도 되는 것은 내 폴더 안 서버 모양 파일뿐 — 남의 폴더 · 옛 경로 · 거슬러 오르기 · 퍼센트 · 긴 이름은 nil")
    func ownedFolderObjectIsStrict() {
        let base = "https://p.supabase.co/storage/v1/object/public/avatars/"
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/abc.jpg", userID: AF.me) == "\(AF.me)/abc.jpg")
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/ABC_x-1.jpg?v=1", userID: AF.meUpper) == "\(AF.me)/ABC_x-1.jpg")
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.other)/abc.jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me).jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/../\(AF.other)/a.jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/a/b.jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/%2e%2e.jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/_a.jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/a.png", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/" + String(repeating: "a", count: 64) + ".jpg", userID: AF.me) != nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: base + "\(AF.me)/" + String(repeating: "a", count: 65) + ".jpg", userID: AF.me) == nil)
        #expect(AvatarPath.ownedFolderObject(avatarURL: nil, userID: AF.me) == nil)
    }
}

// MARK: - ② 올리기 · ③ 지우기 (서비스)

@Suite("프로필 사진 새 경로 — 서버 요청")
struct AvatarFolderServiceTests {
    @Test("올리기: 내 폴더 새 이름으로 POST(x-upsert 없음 · image/jpeg) → 지금 주소 읽기 → PATCH(?v= 없음) → 내 폴더의 옛 사진만 지움")
    func uploadShape() async throws {
        let host = "af-upload"
        let previous = AF.publicURL(host, "\(AF.me)/old123.jpg")
        AvatarFolderStubProtocol.register(host: host) { call in
            if call.method == "GET", call.path == "/rest/v1/profiles" { return AF.avatarRow(previous) }
            if call.method == "PATCH" { return .init(status: 204, body: "") }
            return .init(body: #"{"Key":"ok"}"#)
        }
        let url = try await AF.service(host: host).uploadFolderAvatar(
            accessToken: "access-token", userID: AF.meUpper, imageData: AF.jpeg, fileID: AF.fileID)

        let newPath = "\(AF.me)/c0ffee00-1111-4222-8333-444455556666.jpg"
        #expect(url == AF.publicURL(host, newPath))
        let calls = AvatarFolderStubProtocol.avatarCalls(host: host)
        #expect(calls.map(\.line) == [
            "POST /storage/v1/object/avatars/\(newPath)",
            "GET /rest/v1/profiles",
            "PATCH /rest/v1/profiles",
            "DELETE /storage/v1/object/avatars/\(AF.me)/old123.jpg",
        ])
        let post = calls[0]
        #expect(post.header("x-upsert") == nil, "새 경로는 덮기를 켜지 않는다")
        #expect(post.header("Content-Type") == "image/jpeg")
        #expect(post.header("Authorization") == "Bearer access-token")
        #expect(post.body == AF.jpeg)
        #expect(calls[1].query.contains("select=avatar_url"))
        let patch = calls[2].json
        #expect(patch.count == 1)
        #expect(patch["avatar_url"] as? String == url)
        #expect(!url.contains("?"), "새 경로 주소에는 ?v= 가 없다 — 경로가 매번 새것이다")
    }

    @Test("올리기: 옛 사진이 옛 경로 · 남의 폴더 · 없음 · 못 읽음이면 아무것도 지우지 않는다")
    func uploadDeletesOnlyMyFolder() async throws {
        let cases: [(String, AvatarFolderStubProtocol.Reply)] = [
            ("af-up-legacy", AF.avatarRow(AF.publicURL("af-up-legacy", "\(AF.me).jpg?v=1"))),
            ("af-up-other", AF.avatarRow(AF.publicURL("af-up-other", "\(AF.other)/x.jpg"))),
            ("af-up-none", AF.avatarRow(nil)),
            ("af-up-readfail", .init(status: 500, body: #"{"message":"boom"}"#)),
        ]
        for (host, row) in cases {
            AvatarFolderStubProtocol.register(host: host) { call in
                if call.method == "GET", call.path == "/rest/v1/profiles" { return row }
                if call.method == "PATCH" { return .init(status: 204, body: "") }
                return .init(body: "{}")
            }
            _ = try await AF.service(host: host).uploadFolderAvatar(
                accessToken: "t", userID: AF.me, imageData: AF.jpeg, fileID: "abc")
            let lines = AvatarFolderStubProtocol.avatarCalls(host: host).map(\.line)
            #expect(!lines.contains { $0.hasPrefix("DELETE") }, "\(host): \(lines)")
            #expect(lines.contains("PATCH /rest/v1/profiles"), "\(host): 올리기가 됐으면 표는 고친다")
        }
    }

    @Test("올리기 거절(400 본문 403): 옛 모드에서만 옛 길로 한 번 접고, 그 밖엔 던지고 표를 고치지 않는다")
    func uploadRefusal() async throws {
        let host = "af-up-refused"
        AvatarFolderStubProtocol.register(host: host) { call in
            if call.method == "POST", call.path.contains("/storage/v1/object/avatars/\(AF.me)/") { return AF.forbidden }
            if call.method == "PATCH" { return .init(status: 204, body: "") }
            return .init(body: "{}")
        }
        await #expect(throws: (any Error).self) {
            _ = try await AF.service(host: host).uploadFolderAvatar(accessToken: "t", userID: AF.me, imageData: AF.jpeg, fileID: "abc")
        }
        #expect(!AvatarFolderStubProtocol.avatarCalls(host: host).contains { $0.method == "PATCH" })

        let fallbackHost = "af-up-fallback"
        AvatarFolderStubProtocol.register(host: fallbackHost) { call in
            if call.method == "POST", call.path.contains("/storage/v1/object/avatars/\(AF.me)/") { return AF.forbidden }
            if call.method == "PATCH" { return .init(status: 204, body: "") }
            return .init(body: "{}")
        }
        let url = try await AF.service(host: fallbackHost).uploadFolderAvatar(
            accessToken: "t", userID: AF.me, imageData: AF.jpeg, fileID: "abc", legacyFallbackOn403: true)
        let calls = AvatarFolderStubProtocol.avatarCalls(host: fallbackHost)
        let legacyPost = try #require(calls.first { $0.line == "POST /storage/v1/object/avatars/\(AF.me).jpg" })
        #expect(legacyPost.header("x-upsert") == "true")
        #expect(url.contains("/avatars/\(AF.me).jpg?v="))
    }

    @Test("지우기(지금 사진이 내 폴더): 읽기 → 폴더 파일 → 옛 파일 → 표 null → 옛 공개 주소 확인, 다 없어졌으면 removed")
    func removeFolderPhoto() async throws {
        let host = "af-rm-folder"
        let current = AF.publicURL(host, "\(AF.me)/cur1.jpg")
        AvatarFolderStubProtocol.register(host: host) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(current)
            case ("DELETE", "/storage/v1/object/avatars/\(AF.me)/cur1.jpg"): return .init(body: #"[{"name":"x"}]"#)
            case ("DELETE", _): return AF.notFound
            case ("HEAD", _): return .init(status: 400, body: "")   // 옛 파일 공개 주소 — 없다(HEAD 는 본문 없이 400)
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        let outcome = try await AF.service(host: host).removeFolderAvatar(accessToken: "t", userID: AF.me)
        #expect(outcome == .removed)
        let calls = AvatarFolderStubProtocol.avatarCalls(host: host)
        #expect(calls.map(\.line) == [
            "GET /rest/v1/profiles",
            "DELETE /storage/v1/object/avatars/\(AF.me)/cur1.jpg",
            "DELETE /storage/v1/object/avatars/\(AF.me).jpg",
            "PATCH /rest/v1/profiles",
            "HEAD /storage/v1/object/public/avatars/\(AF.me).jpg",
        ])
        #expect(calls[3].json["avatar_url"] is NSNull)
        #expect(calls[4].header("Authorization") == "Bearer anon-test-key", "공개 주소 확인은 내 토큰 없이(그림을 받는 사람과 같은 자리에서) 본다")
    }

    @Test("지우기(지금 사진이 옛 경로 · 켜는 날 뒤): 옛 파일 DELETE 가 not_found 여도 공개 주소가 읽히면 '파일이 남았다' — 되돌렸다고 말하지 않는다")
    func removeLegacyPhotoIsHonest() async throws {
        let host = "af-rm-legacy"
        AvatarFolderStubProtocol.register(host: host) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(AF.publicURL(host, "\(AF.me).jpg?v=9"))
            case ("DELETE", _): return AF.notFound                          // 정책이 주인에게도 안 보이게 함
            case ("HEAD", _): return .init(status: 200, body: "")          // 공개 주소로는 아직 읽힌다
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        let outcome = try await AF.service(host: host).removeFolderAvatar(accessToken: "t", userID: AF.me)
        #expect(outcome == .tableClearedFileLeft)
        let lines = AvatarFolderStubProtocol.avatarCalls(host: host).map(\.line)
        #expect(!lines.contains { $0.hasPrefix("DELETE /storage/v1/object/avatars/\(AF.me)/") }, "폴더 파일이 없으면 폴더를 건드리지 않는다")
        #expect(lines.contains("PATCH /rest/v1/profiles"), "표는 비운다(화면에서는 기본 캐릭터)")
    }

    @Test("지우기 갈래 — 옛 파일을 지웠고 공개 주소에서도 사라졌으면 removed · 폴더 파일 403 이면 left · 사진 없던 사람은 removed · 남의 폴더는 안 지움")
    func removeBranches() async throws {
        // 옛 파일을 실제로 지웠다(켜는 날 전 서버) → 공개 주소에서도 사라졌으면 removed.
        let deletedHost = "af-rm-legacy-deleted"
        AvatarFolderStubProtocol.register(host: deletedHost) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(AF.publicURL(deletedHost, "\(AF.me).jpg?v=1"))
            case ("DELETE", _): return .init(body: #"[{"name":"x"}]"#)
            case ("HEAD", _): return .init(status: 404, body: "")
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        #expect(try await AF.service(host: deletedHost).removeFolderAvatar(accessToken: "t", userID: AF.me) == .removed)

        // 폴더 파일을 못 지움(403) → left.
        let refusedHost = "af-rm-folder-refused"
        AvatarFolderStubProtocol.register(host: refusedHost) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(AF.publicURL(refusedHost, "\(AF.me)/a.jpg"))
            case ("DELETE", "/storage/v1/object/avatars/\(AF.me)/a.jpg"): return AF.forbidden
            case ("DELETE", _): return AF.notFound
            case ("HEAD", _): return .init(status: 400, body: "")
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        #expect(try await AF.service(host: refusedHost).removeFolderAvatar(accessToken: "t", userID: AF.me) == .tableClearedFileLeft)

        // 사진이 없던 사람 → removed(이 단추는 사진 유무와 상관없이 늘 같은 자리에 있다).
        let noneHost = "af-rm-none"
        AvatarFolderStubProtocol.register(host: noneHost) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(nil)
            case ("DELETE", _): return AF.notFound
            case ("HEAD", _): return .init(status: 400, body: "")
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        #expect(try await AF.service(host: noneHost).removeFolderAvatar(accessToken: "t", userID: AF.me) == .removed)

        // 표가 남의 폴더를 가리켜도 그 파일은 지우지 않는다.
        let otherHost = "af-rm-other"
        AvatarFolderStubProtocol.register(host: otherHost) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(AF.publicURL(otherHost, "\(AF.other)/x.jpg"))
            case ("DELETE", _): return AF.notFound
            case ("HEAD", _): return .init(status: 400, body: "")
            case ("PATCH", _): return .init(status: 204, body: "")
            default: return nil
            }
        }
        _ = try await AF.service(host: otherHost).removeFolderAvatar(accessToken: "t", userID: AF.me)
        #expect(!AvatarFolderStubProtocol.avatarCalls(host: otherHost).contains { $0.path.contains(AF.other) })
    }

    @Test("지우기: 지금 주소를 못 읽으면 던지고 아무것도 지우거나 비우지 않는다")
    func removeNeedsCurrentURL() async throws {
        let host = "af-rm-readfail"
        AvatarFolderStubProtocol.register(host: host) { call in
            call.method == "GET" ? .init(status: 500, body: #"{"message":"boom"}"#) : .init(status: 204, body: "")
        }
        await #expect(throws: (any Error).self) {
            _ = try await AF.service(host: host).removeFolderAvatar(accessToken: "t", userID: AF.me)
        }
        #expect(AvatarFolderStubProtocol.avatarCalls(host: host).map(\.method) == ["GET"])
    }
}

// MARK: - ④ 스토어가 서버 문으로 고른다

@MainActor
private func avatarStore(host: String, avatarFolder: Bool?, handler: @escaping AvatarFolderStubProtocol.Handler) -> WorkTimerStore {
    AvatarFolderStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: AvatarFolderStubProtocol.session())
    let suite = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"], defaults: defaults)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: AF.me)
    let folder = avatarFolder.map { #","avatar_folder":\#($0)"# } ?? ""
    let json = #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true\#(folder)},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    store.appBootstrap = try! decoder.decode(AppBootstrap.self, from: Data(json.utf8))
    return store
}

@MainActor
@Suite("프로필 사진 새 경로 — 맥 스토어", .serialized)
struct AvatarFolderStoreTests {
    private static func reply(_ host: String, current: String?) -> AvatarFolderStubProtocol.Handler {
        { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(current)
            case ("PATCH", "/rest/v1/profiles"): return .init(status: 204, body: "")
            case ("DELETE", let p) where p.hasPrefix("/storage/"): return AF.notFound
            case ("HEAD", let p) where p.hasPrefix("/storage/"): return .init(status: 400, body: "")
            case ("POST", let p) where p.hasPrefix("/storage/"): return .init(body: #"{"Key":"ok"}"#)
            default: return nil
            }
        }
    }

    @Test("서버 문이 열렸으면(avatar_folder) 사진 바꾸기는 내 폴더 새 이름으로 올린다 — 옛 <uid>.jpg 로는 안 올린다")
    func updateUsesFolderWhenOpen() async {
        let host = "af-store-up-open"
        let store = avatarStore(host: host, avatarFolder: true, handler: Self.reply(host, current: nil))
        defer { store.tickerTask?.cancel(); store.refreshTask?.cancel() }
        await store.performAvatarUpdate(imageData: AF.jpeg)
        let posts = AvatarFolderStubProtocol.avatarCalls(host: host).filter { $0.method == "POST" }
        #expect(posts.count == 1)
        #expect(posts.first.map { AF.matchesServer(String($0.path.dropFirst("/storage/v1/object/avatars/".count))) } == true,
                "\(posts.map(\.path))")
        #expect(store.syncMessage == "프로필 사진 변경됨")
    }

    @Test("서버 문이 닫혔거나 칸이 없으면 지금 길 그대로(옛 <uid>.jpg · x-upsert)")
    func updateKeepsLegacyWhenClosed() async {
        for (host, flag) in [("af-store-up-closed", Optional(false)), ("af-store-up-absent", nil)] {
            let store = avatarStore(host: host, avatarFolder: flag, handler: Self.reply(host, current: nil))
            defer { store.tickerTask?.cancel(); store.refreshTask?.cancel() }
            await store.performAvatarUpdate(imageData: AF.jpeg)
            let posts = AvatarFolderStubProtocol.avatarCalls(host: host).filter { $0.method == "POST" }
            #expect(posts.map(\.path) == ["/storage/v1/object/avatars/\(AF.me).jpg"], "\(host)")
            #expect(posts.first?.header("x-upsert") == "true")
        }
    }

    @Test("서버 문이 열렸으면 '기본 캐릭터로 되돌리기'는 지금 주소를 읽고 내 폴더 파일을 지운다 · 닫혔으면 지금 길(읽기 없음)")
    func removalFollowsGate() async {
        let openHost = "af-store-rm-open"
        let store = avatarStore(host: openHost, avatarFolder: true,
                                handler: Self.reply(openHost, current: AF.publicURL(openHost, "\(AF.me)/cur.jpg")))
        defer { store.tickerTask?.cancel(); store.refreshTask?.cancel() }
        #expect(await store.performAvatarRemoval())
        let lines = AvatarFolderStubProtocol.avatarCalls(host: openHost).map(\.line)
        #expect(Array(lines.prefix(2)) == ["GET /rest/v1/profiles", "DELETE /storage/v1/object/avatars/\(AF.me)/cur.jpg"], "\(lines)")
        #expect(store.avatarRemovalNotice == AvatarRemovalText.successMessage)

        let closedHost = "af-store-rm-closed"
        let legacyStore = avatarStore(host: closedHost, avatarFolder: false, handler: Self.reply(closedHost, current: nil))
        defer { legacyStore.tickerTask?.cancel(); legacyStore.refreshTask?.cancel() }
        _ = await legacyStore.performAvatarRemoval()
        // 뒤따르는 현황 새로고침의 요청은 이 시험의 몫이 아니다 — 앞 두 줄만 본다.
        #expect(Array(AvatarFolderStubProtocol.avatarCalls(host: closedHost).map(\.line).prefix(2))
                == ["DELETE /storage/v1/object/avatars/\(AF.me).jpg", "PATCH /rest/v1/profiles"])
    }

    @Test("옛 자리 사진을 지우려 할 때(켜는 날 뒤) 설정 행은 '되돌렸어요'가 아니라 '사진 파일이 아직 남아 있어요'")
    func legacyRemovalSaysFileLeft() async {
        let host = "af-store-rm-legacy"
        let store = avatarStore(host: host, avatarFolder: true) { call in
            switch (call.method, call.path) {
            case ("GET", "/rest/v1/profiles"): return AF.avatarRow(AF.publicURL(host, "\(AF.me).jpg?v=1"))
            case ("PATCH", "/rest/v1/profiles"): return .init(status: 204, body: "")
            case ("DELETE", _): return AF.notFound
            case ("HEAD", let p) where p.hasPrefix("/storage/"): return .init(status: 200, body: "")
            default: return nil
            }
        }
        defer { store.tickerTask?.cancel(); store.refreshTask?.cancel() }
        #expect(!(await store.performAvatarRemoval()))
        #expect(store.avatarRemovalNotice == AvatarRemovalText.fileLeftMessage)
    }

    @Test("계정 삭제는 옛 파일 지우기 뒤 · 계정 지우기 앞에 내 폴더 사진 지우기를 한 번 부른다(서버 문이 열렸을 때만 · 아이폰과 같은 순서 · 주석을 걷고 본다)")
    func accountDeletionWiring() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appending(path: "Sources/check/WorkTimerStoreMacEdition.swift"), encoding: .utf8)
        let code = source.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let range = line.range(of: "//") else { return line }
                return line[..<range.lowerBound]
            }
            .joined(separator: "\n")
        let start = try #require(code.range(of: "private func finishAccountDeletion("))
        let body = code[start.upperBound...]
        let folder = try #require(body.range(of: "deleteFolderAvatarIfAny("), "계정 삭제가 폴더 사진을 지우지 않는다")
        let legacy = try #require(body.range(of: "deleteAvatarIfAny("))
        let account = try #require(body.range(of: "deleteMyAccount("))
        #expect(legacy.lowerBound < folder.lowerBound && folder.lowerBound < account.lowerBound)
        #expect(body[legacy.upperBound..<folder.lowerBound].contains("groupGates.avatarFolder"), "폴더 지우기는 서버 문이 열렸을 때만")
    }
}
