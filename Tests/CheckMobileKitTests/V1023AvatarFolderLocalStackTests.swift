import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.23 · #d_G2p8Dz9grPbf〕 프로필 사진 새 경로의 **실제 왕복** — 로컬 Supabase 시험 스택(Storage · PostgREST · Auth)에 진짜 요청을 보낸다.
/// 스텁은 서버 정책(소문자 비교 · 이름 정규식 · 공개 버킷 읽기)을 흉내 내지 못한다(메모리 stub-tests-hide-roundtrip-bugs).
///
/// 켜는 법(평소 `swift test` 에서는 건너뛴다): `AVATAR_STACK_URL=http://127.0.0.1:<kong 포트>` · `AVATAR_STACK_ANON` · `AVATAR_STACK_SR`.
/// ★ 주소가 로컬(127.0.0.1 · localhost)이 아니면 돌지 않는다 — 운영에 시험 사진을 올리지 않는다.
/// 시험 계정 하나를 만들고 끝에 지운다(사진 파일도 다 지운다). 버킷이 없던 스택이면 만들었다가 비우고 지운다.
@MainActor
@Suite("1.0.23 프로필 사진 새 경로 — 로컬 스택 실제 왕복", .serialized)
struct V1023AvatarFolderLocalStackTests {
    struct Stack {
        let url: URL
        let anon: String
        let serviceRole: String

        static var fromEnvironment: Stack? {
            let env = ProcessInfo.processInfo.environment
            guard let raw = env["AVATAR_STACK_URL"], let url = URL(string: raw), let host = url.host,
                  ["127.0.0.1", "localhost"].contains(host),
                  let anon = env["AVATAR_STACK_ANON"], !anon.isEmpty, let sr = env["AVATAR_STACK_SR"], !sr.isEmpty
            else { return nil }
            return Stack(url: url, anon: anon, serviceRole: sr)
        }
    }

    nonisolated static let enabled = Stack.fromEnvironment != nil

    /// 관리자 요청 한 장(service_role). 본문은 JSON.
    static func admin(_ stack: Stack, _ method: String, _ path: String, json: Any? = nil) async throws -> (Int, Data) {
        var request = URLRequest(url: URL(string: stack.url.absoluteString + path)!)
        request.httpMethod = method
        request.setValue(stack.serviceRole, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(stack.serviceRole)", forHTTPHeaderField: "Authorization")
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? -1, data)
    }

    /// 공개 주소를 읽는다(로그인 없이) — 상태코드와 바이트.
    static func fetchPublic(_ urlString: String) async throws -> (Int, Data) {
        var request = URLRequest(url: URL(string: urlString)!)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? -1, data)
    }

    static func avatarURLInTable(_ stack: Stack, _ uid: String) async throws -> String? {
        let (_, data) = try await admin(stack, "GET", "/rest/v1/profiles?id=eq.\(uid)&select=avatar_url")
        let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        return rows?.first?["avatar_url"] as? String
    }

    @Test("새 경로 왕복: 올리기(대문자 uid 로 불러도 소문자 폴더) → 공개 주소로 같은 바이트 → 다시 올리면 옛 폴더 파일이 사라짐 → 지우기는 파일까지 사라지고 removed · 계정 삭제 앞 단계도 지움",
          .enabled(if: enabled))
    func folderRoundTrip() async throws {
        let stack = try #require(Stack.fromEnvironment)
        // 버킷(없던 스택이면 만들고 끝에 지운다).
        let (bucketStatus, _) = try await Self.admin(stack, "GET", "/storage/v1/bucket/avatars")
        let createdBucket = !(200..<300 ~= bucketStatus)
        if createdBucket {
            let (made, body) = try await Self.admin(stack, "POST", "/storage/v1/bucket", json: ["id": "avatars", "name": "avatars", "public": true])
            #expect(200..<300 ~= made, "버킷을 못 만들었다: \(String(decoding: body, as: UTF8.self))")
        }
        // 시험 계정(메일 안 나감 · 끝에 지움).
        let email = "avatar-e2e-\(UUID().uuidString.lowercased().prefix(8))@example.invalid"
        let password = "Pw-\(UUID().uuidString)"
        let (made, userData) = try await Self.admin(stack, "POST", "/auth/v1/admin/users",
                                                    json: ["email": email, "password": password, "email_confirm": true,
                                                           "user_metadata": ["display_name": "사진시험"]])
        let user = try #require(try JSONSerialization.jsonObject(with: userData) as? [String: Any])
        let uid = try #require(user["id"] as? String, "계정을 못 만들었다(\(made)): \(String(decoding: userData, as: UTF8.self))")
        let objects = { () async throws -> [String] in
            let (_, data) = try await Self.admin(stack, "POST", "/storage/v1/object/list/avatars", json: ["prefix": "\(uid)/", "limit": 100])
            return ((try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
        }
        do {
            let service = SupabaseWorkService(projectURL: stack.url, anonKey: stack.anon, session: URLSession(configuration: .ephemeral))
            let session = try await service.signIn(email: email, password: password)
            #expect(session.userID == uid)
            if try await Self.avatarURLInTable(stack, uid) == nil {
                // 프로필 줄이 있어야 PATCH 가 닿는다(가입 트리거가 만든다 — 없으면 시험이 무의미).
                let (_, rows) = try await Self.admin(stack, "GET", "/rest/v1/profiles?id=eq.\(uid)&select=id")
                #expect(String(decoding: rows, as: UTF8.self).contains(uid), "가입 트리거가 프로필 줄을 안 만들었다")
            }
            let token = session.accessToken
            let upper = uid.uppercased()
            let first = Data((0..<200).map { UInt8($0 % 251) })
            let second = Data((0..<300).map { UInt8(($0 * 7) % 251) })

            // ① 올리기 — 대문자 uid 로 불러도 서버 정책(소문자 비교)을 지난다.
            let url1 = try await service.uploadFolderAvatar(accessToken: token, userID: upper, imageData: first)
            #expect(url1.contains("/storage/v1/object/public/avatars/\(uid)/") && !url1.contains("?v="), "\(url1)")
            let table1 = try await Self.avatarURLInTable(stack, uid)
            #expect(table1 == url1)
            let (s1, b1) = try await Self.fetchPublic(url1)
            #expect(s1 == 200 && b1 == first, "공개 주소로 같은 바이트가 안 나온다(\(s1))")

            // ② 다시 올리기 — 앞 파일은 지워지고 새 파일만 남는다.
            let url2 = try await service.uploadFolderAvatar(accessToken: token, userID: uid, imageData: second)
            let table2 = try await Self.avatarURLInTable(stack, uid)
            #expect(url2 != url1 && table2 == url2)
            let old1 = try await Self.fetchPublic(url1).0
            #expect(old1 != 200, "다시 올렸는데 앞 사진 파일이 공개 주소로 남았다")
            let bytes2 = try await Self.fetchPublic(url2).1
            #expect(bytes2 == second)
            let names2 = try await objects()
            #expect(names2.count == 1, "내 폴더에 파일이 하나가 아니다: \(names2)")

            // ③ 지우기 — 표도 비고 파일도 실제로 사라진다.
            let outcome = try await service.removeFolderAvatar(accessToken: token, userID: uid)
            #expect(outcome == .removed)
            let table3 = try await Self.avatarURLInTable(stack, uid)
            #expect(table3 == nil)
            let after2 = try await Self.fetchPublic(url2).0
            #expect(after2 != 200, "지웠다고 했는데 사진 파일이 공개 주소로 남았다")
            let names3 = try await objects()
            #expect(names3.isEmpty)

            // ④ 계정 삭제 앞 단계 — 지금 폴더 사진을 지운다.
            let url3 = try await service.uploadFolderAvatar(accessToken: token, userID: uid, imageData: first)
            await service.deleteFolderAvatarIfAny(accessToken: token, userID: uid)
            let after3 = try await Self.fetchPublic(url3).0
            #expect(after3 != 200)

            // ⑤ 옛 파일 확인(HEAD) — 공개 주소에 있으면 '남았다', 없으면 '없다'(실제 저장소의 HEAD 응답 모양으로 잰다).
            let noLegacy = await service.legacyFileStillPublic(userID: uid)
            #expect(noLegacy == false, "없는 옛 파일을 남았다고 본다")
            let (put, putBody) = try await Self.admin(stack, "POST", "/storage/v1/object/avatars/\(uid).jpg", json: ["x": 1])
            if 200..<300 ~= put {
                let hasLegacy = await service.legacyFileStillPublic(userID: uid)
                #expect(hasLegacy == true, "공개 주소에 있는 옛 파일을 못 본다")
                _ = try await Self.admin(stack, "DELETE", "/storage/v1/object/avatars/\(uid).jpg")
            } else {
                Issue.record("옛 파일을 못 만들었다(\(put)): \(String(decoding: putBody, as: UTF8.self))")
            }
        } catch {
            Issue.record("왕복 중 실패: \(error)")
        }
        // 뒷정리: 남은 파일 · 계정 · (만들었으면) 버킷.
        for name in (try? await objects()) ?? [] { _ = try? await Self.admin(stack, "DELETE", "/storage/v1/object/avatars/\(uid)/\(name)") }
        _ = try? await Self.admin(stack, "DELETE", "/storage/v1/object/avatars/\(uid).jpg")
        let (gone, _) = try await Self.admin(stack, "DELETE", "/auth/v1/admin/users/\(uid)")
        #expect(200..<300 ~= gone, "시험 계정을 못 지웠다")
        if createdBucket {
            _ = try? await Self.admin(stack, "POST", "/storage/v1/bucket/avatars/empty")
            let (dropped, _) = try await Self.admin(stack, "DELETE", "/storage/v1/bucket/avatars")
            #expect(200..<300 ~= dropped, "만든 버킷을 못 지웠다")
        }
    }
}
