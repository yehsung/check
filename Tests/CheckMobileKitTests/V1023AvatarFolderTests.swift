import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.23 · 결재 #d_G2p8Dz9grPbf〕 프로필 사진 새 경로 `avatars/<uid 소문자>/<무작위 소문자>.jpg`.
/// 12-01 켜는 날부터 옛 `<uid>.jpg` 쓰기 · 지우기 정책이 없어 옛 길(`uploadAvatar` · `removeAvatar`)은 막혔다(인계 group-photo-1206/avatar-upload-blocked-1206.md).
/// 본보기는 안드로이드 판 10 `RpcAvatarFolder.kt` · `AvatarPath.kt`. 스텁은 서버 정책을 흉내 내지 못한다 — 요청 모양(경로 소문자 · x-upsert 없음 ·
/// 순서)만 잰다. 실제 왕복은 로컬 시험 스택에서 따로 잰다(`V1023AvatarFolderLocalStackTests`).
@MainActor
@Suite("1.0.23 프로필 사진 새 경로")
struct V1023AvatarFolderTests {
    /// 대문자 uid — Swift `UUID().uuidString` 모양. 서버 정책은 소문자와 글자 그대로 견준다.
    nonisolated static let upperUID = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"
    nonisolated static let lowerUID = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
    /// 서버 정책 올리기 정규식(`^<uuid 소문자>/[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg$`).
    nonisolated static let serverUploadPattern = #"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg$"#

    nonisolated static func publicURL(_ host: String, _ path: String) -> String { "https://\(host)/storage/v1/object/public/avatars/\(path)" }

    /// 스텁 서비스 한 벌(응답기 → 없으면 404).
    final class Rig {
        let host = BaseStub.makeHost("avatar-folder")
        let service: SupabaseWorkService
        init(_ responder: @escaping @Sendable (MobileStubRequest) -> MobileStubResponse?) {
            service = BaseStub.makeService(host: host)
            MobileStubURLProtocol.register(host: host) { request in responder(request) ?? MobileStubResponse(status: 404, body: Data()) }
        }
        var requests: [MobileStubRequest] { baseRequests(host: host) }
        func tearDown() { MobileStubURLProtocol.unregister(host: host) }
    }

    @Test("경로 규칙(순수): 폴더 · 파일 이름은 소문자 · 무작위 이름은 서버 정규식 안 · 지워도 되는 것은 내 폴더 안 서버 모양 파일뿐")
    func pathRules() throws {
        #expect(AvatarPath.folderObjectPath(userID: Self.upperUID, fileID: "ABC_def-1") == "\(Self.lowerUID)/abc_def-1.jpg")
        let id = AvatarPath.newFileID()
        #expect(id == id.lowercased() && id.count == 36)
        let path = AvatarPath.folderObjectPath(userID: Self.upperUID, fileID: id)
        #expect(path.range(of: Self.serverUploadPattern, options: .regularExpression) != nil, "서버 올리기 정책에 안 맞는다: \(path)")
        #expect(AvatarPath.objectEndpoint(path) == "/storage/v1/object/avatars/\(path)")

        let host = "x.stub.invalid"
        #expect(AvatarPath.objectPath(avatarURL: Self.publicURL(host, "\(Self.lowerUID)/a.jpg?v=1#frag")) == "\(Self.lowerUID)/a.jpg")
        #expect(AvatarPath.objectPath(avatarURL: nil) == nil && AvatarPath.objectPath(avatarURL: "https://elsewhere/a.jpg") == nil)

        func owned(_ p: String, _ uid: String = V1023AvatarFolderTests.upperUID) -> String? { AvatarPath.ownedFolderObject(avatarURL: Self.publicURL(host, p), userID: uid) }
        #expect(owned("\(Self.lowerUID)/a1.jpg") == "\(Self.lowerUID)/a1.jpg", "내 폴더 파일을 못 알아본다(대문자 uid 로 물어도)")
        #expect(owned("\(Self.lowerUID).jpg") == nil, "옛 <uid>.jpg 를 폴더 파일로 봤다")
        #expect(owned("ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee/a1.jpg") == nil, "남의 폴더 파일을 지울 수 있다")
        #expect(owned("\(Self.lowerUID)/sub/a1.jpg") == nil && owned("\(Self.lowerUID)/../x/a1.jpg") == nil)
        #expect(owned("\(Self.lowerUID)/..jpg") == nil && owned("\(Self.lowerUID)/a%2F1.jpg") == nil && owned("\(Self.lowerUID)/_a.jpg") == nil)
        #expect(owned("\(Self.lowerUID)/a1.png") == nil)
        #expect(owned("\(Self.lowerUID)/a1.jpg", "") == nil && owned("\(Self.lowerUID)/a1.jpg", "u/../x") == nil)
        #expect(AvatarPath.isServerFileName(String(repeating: "a", count: 64) + ".jpg"))
        #expect(!AvatarPath.isServerFileName(String(repeating: "a", count: 65) + ".jpg"))
        #expect(AvatarPath.asciiLowercase("ÄB-Ç") == "Äb-Ç", "ASCII 밖 글자를 바꿨다")
    }

    @Test("올리기: 내 소문자 폴더에 새 이름으로(x-upsert 없음) → 지금 주소 읽기 → avatar_url PATCH(꼬리 ?v= 없음) → 내 폴더의 옛 파일만 지운다")
    func uploadFolder() async throws {
        let rig = Rig { request in
            if request.method == "POST", request.path.hasPrefix("/storage/v1/object/avatars/") { return .json(#"{"Key":"avatars/x.jpg"}"#) }
            if request.method == "GET", request.path == "/rest/v1/profiles" {
                return .json(#"[{"avatar_url":"\#(Self.publicURL(request.host, "\(Self.lowerUID)/old1.jpg?v=9"))"}]"#)
            }
            if request.method == "PATCH", request.path == "/rest/v1/profiles" { return MobileStubResponse(status: 204, body: Data()) }
            if request.method == "DELETE" { return .json("{}") }
            return nil
        }
        defer { rig.tearDown() }
        let url = try await rig.service.uploadFolderAvatar(accessToken: "t", userID: Self.upperUID, imageData: Data([0xFF, 0xD8]), fileID: "NEW1")
        #expect(url == Self.publicURL(rig.host, "\(Self.lowerUID)/new1.jpg"), "\(url)")
        #expect(!url.contains("?v="))
        let methods = rig.requests.map { "\($0.method) \($0.path)" }
        #expect(methods == [
            "POST /storage/v1/object/avatars/\(Self.lowerUID)/new1.jpg",
            "GET /rest/v1/profiles",
            "PATCH /rest/v1/profiles",
            "DELETE /storage/v1/object/avatars/\(Self.lowerUID)/old1.jpg",
        ], "\(methods)")
        let upload = try #require(rig.requests.first)
        #expect(upload.headers["x-upsert"] == nil, "새 경로에 덮기를 켰다")
        #expect(upload.headers["Content-Type"] == "image/jpeg")
        let patch = try #require(rig.requests.first { $0.method == "PATCH" })
        #expect(patch.bodyText.contains("new1.jpg") && patch.bodyText.contains("avatar_url"))
    }

    @Test("올리기: 지금 사진이 옛 <uid>.jpg · 남의 폴더 · 없음 · 읽기 실패면 아무것도 지우지 않는다(올리기는 성공)")
    func uploadDeletesOnlyOwnFolder() async throws {
        for current in [#"[{"avatar_url":"PUBLIC/\#(Self.lowerUID).jpg?v=1"}]"#, #"[{"avatar_url":"PUBLIC/ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee/x.jpg"}]"#,
                        #"[{"avatar_url":null}]"#, "[]", "FAIL"] {
            let rig = Rig { request in
                if request.method == "POST" { return .json("{}") }
                if request.method == "GET" {
                    if current == "FAIL" { return .networkFailure() }
                    return .json(current.replacingOccurrences(of: "PUBLIC/", with: "https://\(request.host)/storage/v1/object/public/avatars/"))
                }
                if request.method == "PATCH" { return MobileStubResponse(status: 204, body: Data()) }
                return .json("{}")
            }
            defer { rig.tearDown() }
            _ = try await rig.service.uploadFolderAvatar(accessToken: "t", userID: Self.lowerUID, imageData: Data([1]), fileID: "n2")
            #expect(!rig.requests.contains { $0.method == "DELETE" }, "\(current): 지우면 안 되는 파일을 지웠다")
            #expect(rig.requests.contains { $0.method == "PATCH" })
        }
    }

    @Test("올리기 403(저장소는 400 + 본문 statusCode 403): legacy 서버에서만 옛 길로 한 번 접는다 · group 서버는 던진다(PATCH 없음)")
    func uploadForbiddenFallback() async throws {
        let forbidden = MobileStubResponse.json(#"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#, status: 400)
        let rig = Rig { request in
            if request.method == "POST", request.path.contains("/\(Self.lowerUID)/") { return forbidden }
            if request.method == "POST" { return .json("{}") }
            if request.method == "PATCH" { return MobileStubResponse(status: 204, body: Data()) }
            return nil
        }
        defer { rig.tearDown() }
        let url = try await rig.service.uploadFolderAvatar(accessToken: "t", userID: Self.lowerUID, imageData: Data([1]), legacyFallbackOn403: true)
        #expect(url.contains("/avatars/\(Self.lowerUID).jpg?v="))
        let legacy = try #require(rig.requests.first { $0.path == "/storage/v1/object/avatars/\(Self.lowerUID).jpg" })
        #expect(legacy.headers["x-upsert"] == "true")

        MobileStubURLProtocol.clearRequests(host: rig.host)
        await #expect(throws: (any Error).self) {
            _ = try await rig.service.uploadFolderAvatar(accessToken: "t", userID: Self.lowerUID, imageData: Data([1]), legacyFallbackOn403: false)
        }
        #expect(!rig.requests.contains { $0.method == "PATCH" } && rig.requests.filter { $0.method == "POST" }.count == 1)
    }

    @Test("지우기: 지금 주소 읽기 → 내 폴더 파일 DELETE → 옛 <uid>.jpg DELETE → PATCH null → 옛 공개 주소가 안 보이면 removed")
    func removeFolder() async throws {
        let rig = Rig { request in
            if request.method == "GET" { return .json(#"[{"avatar_url":"\#(Self.publicURL(request.host, "\(Self.lowerUID)/cur.jpg"))"}]"#) }
            if request.method == "DELETE", request.path.hasSuffix("/cur.jpg") { return .json("[]") }
            if request.method == "DELETE" { return .json(#"{"statusCode":"404","error":"not_found","message":"Object not found"}"#, status: 400) }
            if request.method == "PATCH" { return MobileStubResponse(status: 204, body: Data()) }
            if request.method == "HEAD" { return MobileStubResponse(status: 400, body: Data()) }
            return nil
        }
        defer { rig.tearDown() }
        let outcome = try await rig.service.removeFolderAvatar(accessToken: "t", userID: Self.upperUID)
        #expect(outcome == .removed)
        let methods = rig.requests.map { "\($0.method) \($0.path)" }
        #expect(methods == [
            "GET /rest/v1/profiles",
            "DELETE /storage/v1/object/avatars/\(Self.lowerUID)/cur.jpg",
            "DELETE /storage/v1/object/avatars/\(Self.upperUID).jpg",
            "PATCH /rest/v1/profiles",
            "HEAD /storage/v1/object/public/avatars/\(Self.upperUID).jpg",
        ], "\(methods)")
        let patch = try #require(rig.requests.first { $0.method == "PATCH" })
        #expect(patch.bodyText.contains("\"avatar_url\":null"), "null 을 싣지 않았다: \(patch.bodyText)")
    }

    @Test("지우기: 옛 <uid>.jpg 가 공개 주소로 아직 보이면(켜는 날부터 앱은 그 파일을 못 지운다) '파일이 남았다' — 두 번째 눌러도 같은 답 · 폴더 파일 실패도 남았다")
    func removeLegacyStillPublic() async throws {
        for (current, headStatus, folderStatus) in [("LEGACY", 200, 200), ("NONE", 200, 200), ("FOLDER", 404, 500), ("NONE", -1, 200)] {
            let rig = Rig { request in
                if request.method == "GET" {
                    switch current {
                    case "LEGACY": return .json(#"[{"avatar_url":"\#(Self.publicURL(request.host, "\(Self.lowerUID).jpg?v=1"))"}]"#)
                    case "FOLDER": return .json(#"[{"avatar_url":"\#(Self.publicURL(request.host, "\(Self.lowerUID)/f.jpg"))"}]"#)
                    default: return .json(#"[{"avatar_url":null}]"#)
                    }
                }
                if request.method == "DELETE", request.path.hasSuffix("/f.jpg") { return MobileStubResponse(status: folderStatus, body: Data()) }
                if request.method == "DELETE" { return .json(#"{"statusCode":"404","error":"not_found","message":"Object not found"}"#, status: 400) }
                if request.method == "PATCH" { return MobileStubResponse(status: 204, body: Data()) }
                if request.method == "HEAD" { return headStatus < 0 ? .networkFailure() : MobileStubResponse(status: headStatus, body: Data()) }
                return nil
            }
            defer { rig.tearDown() }
            let outcome = try await rig.service.removeFolderAvatar(accessToken: "t", userID: Self.lowerUID)
            #expect(outcome == .tableClearedFileLeft, "\(current)/\(headStatus)/\(folderStatus): 파일이 남았는데 '되돌렸어요'")
            #expect(rig.requests.contains { $0.method == "PATCH" }, "표는 어느 쪽이든 비운다")
        }
    }

    @Test("지우기: 지금 주소를 못 읽으면 던지고 아무것도 지우거나 고치지 않는다(어디 있는지 모르면 지웠다고 말할 수 없다)")
    func removeNeedsCurrent() async throws {
        let rig = Rig { request in request.method == "GET" ? .networkFailure() : .json("{}") }
        defer { rig.tearDown() }
        await #expect(throws: (any Error).self) { _ = try await rig.service.removeFolderAvatar(accessToken: "t", userID: Self.lowerUID) }
        #expect(rig.requests.map(\.method) == ["GET"])
    }

    @Test("계정 삭제 앞 단계: 지금 사진이 내 폴더 안이면 그 파일만 지운다 · 어떤 실패도 던지지 않는다")
    func deleteFolderBeforeAccountDeletion() async throws {
        let rig = Rig { request in
            if request.method == "GET" { return .json(#"[{"avatar_url":"\#(Self.publicURL(request.host, "\(Self.lowerUID)/z9.jpg"))"}]"#) }
            if request.method == "DELETE" { return MobileStubResponse(status: 500, body: Data()) }
            return nil
        }
        defer { rig.tearDown() }
        await rig.service.deleteFolderAvatarIfAny(accessToken: "t", userID: Self.lowerUID)
        #expect(rig.requests.map { "\($0.method) \($0.path)" } == ["GET /rest/v1/profiles", "DELETE /storage/v1/object/avatars/\(Self.lowerUID)/z9.jpg"])
    }

    // MARK: 나 탭 스토어가 서버 문을 따라 고른다

    static func meHarness(avatarFolder: Bool, label: String) async -> RankMeHarness {
        let features = avatarFolder ? #"{"avatar_folder":true}"# : "{}"
        let harness = await RankMeHarness(label: label) { request in
            if request.rpcName == "app_bootstrap" {
                return .json(#"{"status":"ok","contract":1,"mode":"legacy","gate":"off","features":\#(features)}"#)
            }
            if request.method == "POST", request.path.hasPrefix("/storage/v1/object/avatars/") { return .json(#"{"Key":"avatars/x.jpg"}"#) }
            if request.method == "GET", request.path == "/rest/v1/profiles", request.queryValue("select") == "avatar_url" {
                return .json(#"[{"avatar_url":null}]"#)
            }
            if request.path == "/rest/v1/profiles", request.method == "PATCH" { return MobileStubResponse(status: 204, body: Data()) }
            if request.method == "DELETE", request.path.hasPrefix("/storage/v1/object/avatars/") {
                return .json(#"{"statusCode":"404","error":"not_found","message":"Object not found"}"#, status: 400)
            }
            if request.method == "HEAD" { return MobileStubResponse(status: 400, body: Data()) }
            return nil
        }
        await harness.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { harness.model.session.bootstrap != nil }
        return harness
    }

    @Test("나 탭: 서버 문 avatar_folder 가 열렸으면 새 경로로 올리고 지운다 · 닫혔으면 옛 길 그대로(옛 서버 요청 바이트를 지킨다)")
    func meStoreFollowsGate() async throws {
        let png = try MeStoreTests.pngData(width: 400, height: 400)
        let me = RankMeFixture.userID

        let open = await Self.meHarness(avatarFolder: true, label: "me-avatar-folder")
        defer { open.tearDown() }
        #expect(GroupGates(bootstrap: open.model.session.bootstrap).avatarFolder)
        await open.me.uploadAvatar(imageData: png)
        #expect(open.me.avatarNotice == MeText.avatarSaved, "\(String(describing: open.me.avatarNotice))")
        let upload = try #require(open.requests.first { $0.method == "POST" && $0.path.hasPrefix("/storage/v1/object/avatars/") })
        #expect(upload.path.hasPrefix("/storage/v1/object/avatars/\(me)/") && upload.headers["x-upsert"] == nil, "\(upload.path)")
        #expect(open.me.avatarURL?.absoluteString.contains("/storage/v1/object/public/avatars/\(me)/") == true)
        #expect(open.me.avatarURL?.absoluteString.contains("?v=") == false)
        await open.me.removeAvatar()
        #expect(open.me.avatarNotice == AvatarRemovalText.successMessage)
        #expect(open.requests.contains { $0.method == "HEAD" }, "새 경로 지우기를 안 탔다")
        open.expectNoForbiddenCalls()

        let closed = await Self.meHarness(avatarFolder: false, label: "me-avatar-legacy")
        defer { closed.tearDown() }
        await closed.me.uploadAvatar(imageData: png)
        let legacy = try #require(closed.requests.first { $0.method == "POST" && $0.path.hasPrefix("/storage/v1/object/avatars/") })
        #expect(legacy.path == "/storage/v1/object/avatars/\(me).jpg" && legacy.headers["x-upsert"] == "true")
        await closed.me.removeAvatar()
        #expect(!closed.requests.contains { $0.method == "HEAD" || ($0.method == "GET" && $0.queryValue("select") == "avatar_url") })
    }

    @Test("소스 계약: 나 탭 · 계정 삭제가 서버 문으로 새 경로를 고른다(맥과 같은 코어 함수)")
    func sourceContract() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let me = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/Me/MeStoreProfile.swift"), encoding: .utf8)
        #expect(me.contains("service.uploadFolderAvatar(") && me.contains("legacyFallbackOn403: !gates.isGroupMode"))
        #expect(me.contains("service.removeFolderAvatar("))
        let session = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/Session/MobileSessionStore.swift"), encoding: .utf8)
        #expect(session.contains("service.deleteFolderAvatarIfAny("))
    }
}
