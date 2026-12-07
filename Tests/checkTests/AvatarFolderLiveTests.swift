import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 프로필 사진 새 경로 — 로컬 시험 서버 왕복(평소엔 건너뜀)
//
// 스텁은 보낸 것을 되돌려 줄 뿐이라 서버 정책(소문자 폴더 · 파일 이름 정규식 · 지운 뒤 정말 사라지는지)을 못 잰다
// (메모: 스텁 시험은 서버 정규화를 원리적으로 못 잡는다). 그래서 진짜 Storage · PostgREST · Auth 에 맥 코드 그대로 왕복한다.
//
// 켜는 법: CHECK_AVATAR_LIVE=1 · CHECK_AVATAR_LIVE_URL(로컬 주소만 — 127.0.0.1/localhost 가 아니면 멈춘다) ·
//          CHECK_AVATAR_LIVE_ANON_KEY_FILE · CHECK_AVATAR_LIVE_SERVICE_KEY_FILE(키 원문은 출력하지 않는다).
// 이 시험이 만드는 것: 시험 전용 계정 하나(avatar-rt-*@example.invalid)와 그 사람 폴더의 사진 · 옛 자리 사진. 끝나면 다 지운다.
// **운영 서버에는 절대 돌리지 않는다**(주소 검사로 막는다).

private enum AvatarLive {
    static let env = ProcessInfo.processInfo.environment
    static let enabled = env["CHECK_AVATAR_LIVE"] == "1"

    struct Config {
        let url: URL
        let anonKey: String
        let serviceKey: String
    }

    static func config() throws -> Config {
        let raw = try #require(env["CHECK_AVATAR_LIVE_URL"], "CHECK_AVATAR_LIVE_URL 이 없다")
        let url = try #require(URL(string: raw))
        guard ["127.0.0.1", "localhost"].contains(url.host ?? "") else {
            throw LiveStop("로컬 시험 서버가 아니다 — 운영에는 돌리지 않는다")
        }
        func key(_ name: String) throws -> String {
            let path = try #require(env[name], "\(name) 이 없다")
            return try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return Config(url: url, anonKey: try key("CHECK_AVATAR_LIVE_ANON_KEY_FILE"),
                      serviceKey: try key("CHECK_AVATAR_LIVE_SERVICE_KEY_FILE"))
    }

    struct LiveStop: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// 관리 요청(서비스 키) · 공개 읽기(머리글 없음 — 앱이 그림을 받는 방식). 상태코드와 본문만 돌려준다.
    static func request(_ config: Config, _ method: String, _ path: String, json: Any? = nil, data: Data? = nil,
                        contentType: String? = nil, headers: [String: String] = [:], admin: Bool = true) async throws -> (Int, Data) {
        // 경로에 붙은 `?질의` 는 따로 단다(`appending(path:)` 는 `?` 를 글자로 바꿔 버린다).
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        var components = URLComponents(url: config.url.appending(path: parts[0]), resolvingAgainstBaseURL: false)!
        if parts.count == 2 { components.percentEncodedQuery = parts[1] }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        if admin {
            request.setValue(config.serviceKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(config.serviceKey)", forHTTPHeaderField: "Authorization")
        }
        if let json {
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else if let data {
            request.httpBody = data
            request.setValue(contentType ?? "image/jpeg", forHTTPHeaderField: "Content-Type")
        }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (body, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? -1, body)
    }

    /// 사람 폴더 안 파일 이름들(서비스 키 목록).
    static func folder(_ config: Config, _ uid: String) async throws -> [String] {
        let (status, body) = try await request(config, "POST", "/storage/v1/object/list/avatars",
                                               json: ["prefix": "\(uid)/", "limit": 100])
        guard status == 200 else { throw LiveStop("목록 \(status): \(String(decoding: body, as: UTF8.self))") }
        let rows = (try JSONSerialization.jsonObject(with: body) as? [[String: Any]]) ?? []
        return rows.compactMap { $0["name"] as? String }.filter { !$0.isEmpty && $0 != ".emptyFolderPlaceholder" }.sorted()
    }

    /// 공개 주소로 읽히는가(앱이 그림을 받는 방식 — 머리글 없음).
    static func publiclyReadable(_ config: Config, _ objectPath: String) async throws -> Bool {
        let (status, _) = try await request(config, "GET", "/storage/v1/object/public/avatars/\(objectPath)", admin: false)
        return 200..<300 ~= status
    }

    static func objectPath(_ publicURL: String) throws -> String {
        try #require(AvatarPath.objectPath(avatarURL: publicURL))
    }
}

@Suite("프로필 사진 새 경로 — 로컬 시험 서버 왕복", .serialized, .enabled(if: AvatarLive.enabled))
struct AvatarFolderLiveTests {
    @Test("올리기 · 바꾸기 · 지우기가 서버 정책과 맞고, 지운 파일은 공개 주소에서도 사라지며, '되돌렸어요'는 옛 자리 파일이 정말 없을 때만")
    func roundTrip() async throws {
        let config = try AvatarLive.config()
        let stamp = "\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(6).lowercased())"
        let email = "avatar-rt-\(stamp)@example.invalid"
        let password = "Rt-\(UUID().uuidString)"
        let (created, createdBody) = try await AvatarLive.request(config, "POST", "/auth/v1/admin/users", json: [
            "email": email, "password": password, "email_confirm": true,
            "user_metadata": ["display_name": "사진시험\(stamp.suffix(6))"],
        ])
        #expect(created == 200, "시험 계정 만들기 \(created): \(String(decoding: createdBody, as: UTF8.self))")
        let userObject = try #require(try JSONSerialization.jsonObject(with: createdBody) as? [String: Any])
        let uid = try #require(userObject["id"] as? String)
        print("AVATAR-LIVE| 시험 계정 \(email) 만듦")

        var failure: (any Error)?
        do {
            try await exercise(config: config, email: email, password: password, uid: uid)
        } catch {
            failure = error
        }
        // 뒤정리 — 실패해도 한다: 이 사람 폴더 · 옛 자리 파일 · 계정.
        let leftovers = (try? await AvatarLive.folder(config, uid)) ?? []
        let prefixes = leftovers.map { "\(uid)/\($0)" } + ["\(uid).jpg"]
        let (cleaned, _) = try await AvatarLive.request(config, "DELETE", "/storage/v1/object/avatars", json: ["prefixes": prefixes])
        let (deleted, _) = try await AvatarLive.request(config, "DELETE", "/auth/v1/admin/users/\(uid)")
        print("AVATAR-LIVE| 뒤정리: 파일 \(prefixes.count)개 지우기 \(cleaned) · 계정 지우기 \(deleted)")
        #expect(deleted == 200, "시험 계정을 지우지 못했다 — 손으로 지워야 한다: \(email)")
        if let failure { throw failure }
    }

    private func exercise(config: AvatarLive.Config, email: String, password: String, uid: String) async throws {
        let service = SupabaseWorkService(projectURL: config.url, anonKey: config.anonKey,
                                          session: URLSession(configuration: .ephemeral))
        let session = try await service.signIn(email: email, password: password)
        #expect(session.userID == uid)
        let token = session.accessToken
        let jpeg1 = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data("first-\(UUID().uuidString)".utf8)
        let jpeg2 = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data("second-\(UUID().uuidString)".utf8)

        // ① 올리기 — 맥이 만드는 대문자 UUID 이름 그대로 넘긴다(코드가 소문자로 내려야 정책을 지난다).
        let url1 = try await service.uploadFolderAvatar(accessToken: token, userID: session.userID, imageData: jpeg1)
        let path1 = try AvatarLive.objectPath(url1)
        #expect(path1.hasPrefix("\(uid)/"))
        #expect(try await service.fetchMyAvatarURL(accessToken: token, userID: session.userID) == url1)
        #expect(try await AvatarLive.folder(config, uid) == [String(path1.dropFirst(uid.count + 1))])
        let (read1, body1) = try await AvatarLive.request(config, "GET", "/storage/v1/object/public/avatars/\(path1)", admin: false)
        #expect(read1 == 200 && body1 == jpeg1, "공개 주소로 방금 올린 사진이 그대로 읽힌다(\(read1))")
        print("AVATAR-LIVE| ① 올리기 \(path1.split(separator: "/").last ?? "") · 공개 읽기 \(read1)")

        // ② 바꾸기 — 새 이름으로 올리고 옛 폴더 파일은 지운다.
        let url2 = try await service.uploadFolderAvatar(accessToken: token, userID: session.userID, imageData: jpeg2)
        let path2 = try AvatarLive.objectPath(url2)
        #expect(path2 != path1)
        #expect(try await AvatarLive.folder(config, uid) == [String(path2.dropFirst(uid.count + 1))], "옛 폴더 파일이 남았다")
        #expect(try await AvatarLive.publiclyReadable(config, path2))
        #expect(!(try await AvatarLive.publiclyReadable(config, path1)), "바꾼 뒤 옛 사진이 공개 주소에 남았다")
        print("AVATAR-LIVE| ② 바꾸기 — 폴더에 새 파일 하나만 · 옛 파일 공개 읽기 막힘")

        // ③ 서버가 거절해야 하는 자리 — 대문자 폴더 · 남의 폴더 · 정규식 밖 이름. 코드가 이것들을 만들지 않는다는 것의 대조군.
        let other = UUID().uuidString.lowercased()
        for path in ["\(uid.uppercased())/x.jpg", "\(other)/x.jpg", "\(uid)/_bad.jpg", "\(uid)/a.png"] {
            let (status, _) = try await AvatarLive.request(config, "POST", "/storage/v1/object/avatars/\(path)", data: jpeg1,
                                                           headers: ["apikey": config.anonKey, "Authorization": "Bearer \(token)"], admin: false)
            #expect(!(200..<300 ~= status), "서버가 \(path) 올리기를 받았다(\(status)) — 정책이 생각과 다르다")
        }
        #expect(try await AvatarLive.folder(config, uid).count == 1)
        print("AVATAR-LIVE| ③ 대문자 폴더 · 남의 폴더 · 이름 모양 밖은 모두 거절")

        // ④ 지우기 — 폴더 파일이 정말 사라지고 표가 빈다.
        #expect(try await service.removeFolderAvatar(accessToken: token, userID: session.userID) == .removed)
        #expect(try await AvatarLive.folder(config, uid).isEmpty, "지운 뒤 폴더에 파일이 남았다")
        #expect(!(try await AvatarLive.publiclyReadable(config, path2)), "지운 사진이 공개 주소로 읽힌다")
        #expect(try await service.fetchMyAvatarURL(accessToken: token, userID: session.userID) == nil)
        // 사진 없는 사람이 다시 눌러도 성공.
        #expect(try await service.removeFolderAvatar(accessToken: token, userID: session.userID) == .removed)
        print("AVATAR-LIVE| ④ 지우기 — 폴더 비고 공개 읽기 막힘 · 표 null · 두 번째도 removed")

        // ⑤ 옛 자리 사진(12-01 전에 올린 14명 모양) — 서비스 키로 심고 표가 가리키게 한 뒤 지우기.
        //    이 서버에 옛 지우기 정책이 있으면 지워져 removed, 없으면(운영 — 켜는 날 뒤) 남아 tableClearedFileLeft 여야 한다.
        //    어느 쪽이든 **앱의 말과 공개 주소의 사실이 같아야 한다**.
        let legacy = "\(uid).jpg"
        let (planted, plantBody) = try await AvatarLive.request(config, "POST", "/storage/v1/object/avatars/\(legacy)", data: jpeg1,
                                                                headers: ["x-upsert": "true"])
        #expect(planted == 200, "옛 자리 사진 심기 \(planted): \(String(decoding: plantBody, as: UTF8.self))")
        let legacyURL = AvatarPath.publicURL(projectURL: config.url, objectPath: legacy) + "?v=1"
        let (patched, _) = try await AvatarLive.request(config, "PATCH", "/rest/v1/profiles?id=eq.\(uid)", json: ["avatar_url": legacyURL],
                                                        headers: ["Prefer": "return=minimal"])
        #expect(200..<300 ~= patched)
        #expect(await service.legacyFileStillPublic(userID: session.userID), "있는 옛 파일을 '없다'고 봤다")
        let outcome = try await service.removeFolderAvatar(accessToken: token, userID: session.userID)
        let stillPublic = try await AvatarLive.publiclyReadable(config, legacy)
        #expect((outcome == .removed) == !stillPublic, "앱은 \(outcome) 라는데 공개 주소 읽기는 \(stillPublic)")
        #expect(try await service.fetchMyAvatarURL(accessToken: token, userID: session.userID) == nil)
        print("AVATAR-LIVE| ⑤ 옛 자리 사진 지우기 — 앱 결과 \(outcome) · 공개 주소 \(stillPublic ? "아직 읽힘" : "사라짐")")
    }
}
