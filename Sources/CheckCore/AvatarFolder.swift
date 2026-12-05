import Foundation

// 〔아이폰 1.0.23 · 맥 0.4.3 · 결재 #d_G2p8Dz9grPbf〕 프로필 사진 새 경로 `avatars/<uid 소문자>/<무작위 소문자>.jpg`.
//
// 왜: 12-01 켜는 날(G09 `20261128100900_g1_09_switch_fns.sql`)에 옛 `<uid>.jpg` 쓰기 · 읽기 · 지우기 정책을 거뒀다(공개 버킷에서 주소를
// 지어낼 수 있음 · 계약 SF-04). 남은 avatars 정책은 넷 — `avatar folder owner can upload / update / read / delete` — 이고 모두
// `split_part(name,'/',1) = auth.uid()::text` ∧ 이름에 `/` 가 있어야 한다. 올리기 check 는 `^<uuid 소문자>/[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg$`.
// 그래서 옛 `uploadAvatar`(늘 `<uid>.jpg` + x-upsert)는 켜는 날부터 막혔다(서버 안정화 12-06 확인 · 인계 group-photo-1206/avatar-upload-blocked-1206.md).
//
// 본보기는 안드로이드 판 10 `RpcAvatarFolder.kt` · `AvatarPath.kt`(같은 계약 · 같은 판정). 옛 길(`uploadAvatar` · `removeAvatar` ·
// `deleteAvatarFile` · `deleteAvatarIfAny`)은 그대로 둔다 — 문(`features.avatar_folder`)이 닫힌 서버에서는 그것이 맞다. 고르는 것은 부르는 쪽이다
// (서버 문을 쥔 곳: 아이폰 나 탭 스토어 · 세션 스토어, 맥 WorkTimerStore).
//
// ★ uid 는 **소문자로**. 정책이 `auth.uid()::text`(소문자)와 글자 그대로 견주고 정규식도 소문자다 — Swift `UUID().uuidString` 은 대문자다
//   (스텁 시험은 보낸 값을 되돌려 줘 이 어긋남을 못 잡는다 — 그래서 무작위 이름도 소문자로 만든다).

/// 프로필 사진(공개 버킷 `avatars`) 경로 규칙 한 곳 — 순수. 안드로이드 `AvatarPath` 와 같은 판정.
package enum AvatarPath {
    package static let bucket = "avatars"
    package static let contentType = "image/jpeg"
    /// 공개 주소에서 버킷 안 경로가 시작하는 표지(서버 청소가 `'/avatars/'` 뒤 · `?`·`#` 앞을 보는 것과 같은 뜻).
    static let publicMarker = "/storage/v1/object/public/avatars/"
    /// 파일 이름 줄기 최대 글자(서버 정규식 `[A-Za-z0-9][A-Za-z0-9_-]{0,63}`).
    static let maxStem = 64

    /// 새 경로 `<uid 소문자>/<id 소문자>.jpg`.
    package static func folderObjectPath(userID: String, fileID: String) -> String {
        "\(asciiLowercase(userID))/\(asciiLowercase(fileID)).jpg"
    }

    /// 새 파일 이름 줄기 — 소문자 uuid(36자, 서버 정규식 안).
    package static func newFileID() -> String { asciiLowercase(UUID().uuidString) }

    /// Storage 객체 주소(올리기 · 지우기 — 앞에 프로젝트 주소가 붙는다).
    package static func objectEndpoint(_ objectPath: String) -> String { "/storage/v1/object/\(bucket)/\(objectPath)" }

    /// 공개 주소(profiles.avatar_url 에 싣는 값). 꼬리 `?v=` 없음 — 주소가 매번 새것이라 캐시 깨기가 필요 없다.
    package static func publicURL(projectURL: URL, objectPath: String) -> String {
        "\(projectURL.absoluteString)\(publicMarker)\(objectPath)"
    }

    /// avatar_url → 버킷 안 경로(표지 뒤 · `?`·`#` 앞). 표지가 없거나 비면 nil.
    package static func objectPath(avatarURL: String?) -> String? {
        guard let avatarURL, let range = avatarURL.range(of: publicMarker) else { return nil }
        let rest = avatarURL[range.upperBound...]
        let path = rest.prefix { $0 != "?" && $0 != "#" }
        return path.isEmpty ? nil : String(path)
    }

    /// avatar_url 이 **내 폴더**(`<uid 소문자>/`) 안 서버 모양 파일을 가리키면 그 경로, 아니면 nil — 지워도 되는 것은 이것뿐이다.
    /// 내 폴더 밖 · 경로 거슬러 오르기(`..`) · 퍼센트 글자 · 하위 폴더는 모두 nil.
    package static func ownedFolderObject(avatarURL: String?, userID: String) -> String? {
        let owner = asciiLowercase(userID)
        guard isSafeOwner(owner), let path = objectPath(avatarURL: avatarURL) else { return nil }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == owner, isServerFileName(String(parts[1])) else { return nil }
        return path
    }

    /// 서버 올리기 정책의 파일 이름 모양(`[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg`).
    package static func isServerFileName(_ name: String) -> Bool {
        guard name.hasSuffix(".jpg") else { return false }
        let stem = name.dropLast(4)
        guard let first = stem.first, stem.count <= maxStem, isASCIIAlnum(first) else { return false }
        return stem.allSatisfy { isASCIIAlnum($0) || $0 == "_" || $0 == "-" }
    }

    /// ASCII 대문자만 소문자로(로캘 · 유니코드 대소문자 규칙을 타지 않게).
    package static func asciiLowercase(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            ("A"..."Z").contains(scalar) ? Unicode.Scalar(scalar.value + 32)! : scalar
        }))
    }

    /// 폴더 이름으로 쓸 수 있는 내 uid(소문자 · 숫자 · `-` 만, 비지 않음).
    static func isSafeOwner(_ owner: String) -> Bool {
        !owner.isEmpty && owner.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    static func isASCIIAlnum(_ c: Character) -> Bool {
        guard let s = c.unicodeScalars.first, c.unicodeScalars.count == 1 else { return false }
        return ("a"..."z").contains(s) || ("A"..."Z").contains(s) || ("0"..."9").contains(s)
    }
}

extension SupabaseWorkService {
    private struct MyAvatarRow: Decodable { let avatarUrl: String? }

    /// 지금 `profiles.avatar_url`(서버 값 — 이 기기 값은 다른 기기가 바꿨을 수 있다). 행이 없거나 비었으면 nil. 실패는 던진다.
    package func fetchMyAvatarURL(accessToken: String, userID: String) async throws -> String? {
        let data = try await send(
            path: "/rest/v1/profiles",
            method: "GET",
            queryItems: [URLQueryItem(name: "id", value: "eq.\(userID)"), URLQueryItem(name: "select", value: "avatar_url")],
            body: Optional<EmptyBody>.none,
            accessToken: accessToken,
            prefer: nil
        )
        return try decoder.decode([MyAvatarRow].self, from: data).first?.avatarUrl
    }

    /// 새 경로로 올린다: `POST avatars/<uid 소문자>/<fileID 소문자>.jpg`(`image/jpeg` · **x-upsert 없음** — 매번 새 경로라 덮을 것이 없고,
    /// 덮기를 켜면 같은 이름을 노린 쓰기를 덮는다) → 지금 avatar_url 을 읽고 → `PATCH profiles{avatar_url: 공개 주소}` →
    /// 옛 사진이 **내 폴더** 안이었을 때만 그 파일을 지운다(최선 노력 · 실패는 무시 — 남으면 서버 청소가 치운다).
    /// 옛 `<uid>.jpg` 는 여기서 지우지 않는다(켜는 날부터 앱에는 그 파일을 지울 권한이 없다 · avatar_url 이 폴더로 옮겨 가면 서버 청소가 치운다 — g1_06 ①).
    ///
    /// `legacyFallbackOn403` = 새 경로 올리기가 403(저장소는 HTTP 400 본문 `"statusCode":"403"` 으로도 준다)이면 옛 길(`uploadAvatar`)로 **한 번** 접는다.
    /// 부르는 쪽이 legacy 모드에서만 켠다(켜는 날부터는 옛 경로 쓰기가 거둬져 접어도 소용없다).
    /// 반환: profiles 에 적은 사진 주소.
    package func uploadFolderAvatar(
        accessToken: String,
        userID: String,
        imageData: Data,
        fileID: String = AvatarPath.newFileID(),
        legacyFallbackOn403: Bool = false
    ) async throws -> String {
        let objectPath = AvatarPath.folderObjectPath(userID: userID, fileID: fileID)
        // 상태코드를 직접 본다 — 공용 매핑(`serviceError`)은 저장소의 403 본문을 `.authMessage` 로 접어 다른 4xx 와 못 가른다.
        guard anonKey != nil else { throw SupabaseWorkServiceError.missingAnonKey }
        var request = try authorizedRequest(
            url: try url(path: AvatarPath.objectEndpoint(objectPath), queryItems: []),
            method: "POST",
            accessToken: accessToken,
            contentType: AvatarPath.contentType
        )
        request.httpBody = imageData
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        if !(200..<300 ~= status) {
            if legacyFallbackOn403, Self.isStorageForbidden(statusCode: status, data: data) {
                return try await uploadAvatar(accessToken: accessToken, userID: userID, imageData: imageData)
            }
            throw serviceError(statusCode: status, data: data)
        }
        // 옛 사진 자리는 PATCH 바로 앞의 서버 값에서 뽑는다. 못 읽으면 지우지 않는다(올리기는 성공이다).
        let previous = try? await fetchMyAvatarURL(accessToken: accessToken, userID: userID)
        let avatarURL = AvatarPath.publicURL(projectURL: projectURL, objectPath: objectPath)
        try await sendNoBody(
            path: "/rest/v1/profiles",
            method: "PATCH",
            queryItems: [URLQueryItem(name: "id", value: "eq.\(userID)")],
            body: AvatarUpdateRequest(avatarUrl: avatarURL),
            accessToken: accessToken,
            prefer: "return=minimal"
        )
        if let old = AvatarPath.ownedFolderObject(avatarURL: previous ?? nil, userID: userID), old != objectPath {
            _ = await deleteAvatarObject(accessToken: accessToken, objectPath: old)
        }
        return avatarURL
    }

    /// 새 경로 서버에서 사진 지우기(기본 캐릭터로 되돌리기): 지금 avatar_url 을 읽고(실패하면 던진다 — 어디 있는지 모르면 지웠다고 말할 수 없다) →
    /// 그것이 내 폴더 안이면 그 파일 DELETE → 옛 `<uid>.jpg` DELETE(옛 길과 같은 요청) → `PATCH profiles{avatar_url: null}`(키를 빼지 않는다).
    ///
    /// 결과: 옛 파일과 (지금 사진이 내 폴더 안이었으면) 그 파일이 **둘 다** 없어졌을 때만 `.removed`, 아니면 `.tableClearedFileLeft`.
    /// ★ 옛 `<uid>.jpg` 의 '없다'는 공개 주소로 **한 번 더 확인한다**(`legacyFileStillPublic`). 켜는 날부터 앱에는 그 파일을 읽거나 지울 정책이 없어
    /// Storage 가 not_found 로 답하지만(정책이 못 보게 해서) 파일은 공개 버킷에 그대로 남는다 — 안드로이드 판 10 은 이 not_found 를 '없다'로 읽어
    /// "되돌렸어요"라고 말한다(서버 안정화 12-06 §4 · 거짓 성공). 표를 비운 뒤에는 서버 청소도 그 파일을 치우지 않는다(g1_06 ① — avatar_url 이
    /// 폴더로 옮겨 갔을 때만). 그래서 남았으면 남았다고 말한다(다시 눌러도 같은 답 — 두 번째 누름에서 거짓 성공이 나지 않게).
    /// 내 폴더 밖 파일은 어떤 경우에도 지우지 않는다.
    package func removeFolderAvatar(accessToken: String, userID: String) async throws -> AvatarRemovalOutcome {
        let current = try await fetchMyAvatarURL(accessToken: accessToken, userID: userID)
        let folderObject = AvatarPath.ownedFolderObject(avatarURL: current, userID: userID)
        var folderFile: AvatarFileDeletion?
        if let folderObject { folderFile = await deleteAvatarObject(accessToken: accessToken, objectPath: folderObject) }
        let legacyFile = await deleteAvatarFile(accessToken: accessToken, userID: userID)
        try await sendNoBody(
            path: "/rest/v1/profiles",
            method: "PATCH",
            queryItems: [URLQueryItem(name: "id", value: "eq.\(userID)")],
            body: AvatarUpdateRequest(avatarUrl: nil),
            accessToken: accessToken,
            prefer: "return=minimal"
        )
        guard legacyFile == .gone, folderFile == nil || folderFile == .gone else { return .tableClearedFileLeft }
        return await legacyFileStillPublic(userID: userID) ? .tableClearedFileLeft : .removed
    }

    /// 계정 삭제 직전 단계(옛 `<uid>.jpg` 지우기 `deleteAvatarIfAny` 와 **따로** 부르는 최선 노력): 지금 avatar_url 이 내 폴더 안이면 그 파일을 지운다.
    /// 서버 함수의 `<uid>/` 폴더 지우기는 운영 Storage 가 SQL 삭제를 막아 매일 청소로 미뤄지므로(g1_06 ③), 얼굴이 공개 주소로 하루 더 보이지 않게 먼저 지운다.
    /// 어떤 실패도 던지지 않는다(계정 삭제를 막지 않는다 — 애플 5.1.1(v)).
    package func deleteFolderAvatarIfAny(accessToken: String, userID: String) async {
        guard let current = try? await fetchMyAvatarURL(accessToken: accessToken, userID: userID),
              let objectPath = AvatarPath.ownedFolderObject(avatarURL: current, userID: userID)
        else { return }
        _ = await deleteAvatarObject(accessToken: accessToken, objectPath: objectPath)
    }

    /// Storage DELETE 한 객체. 판정은 옛 `deleteAvatarFile` 과 같다: 2xx · 404 · 본문의 not_found 는 '없다'(gone), 그 밖 · 전송 실패는 left.
    /// `objectPath` 는 `AvatarPath.ownedFolderObject` 를 지난 것만 넘긴다(내 폴더 밖을 지우지 않게 — 이 함수는 다시 재지 않는다).
    func deleteAvatarObject(accessToken: String, objectPath: String) async -> AvatarFileDeletion {
        guard let requestURL = try? url(path: AvatarPath.objectEndpoint(objectPath), queryItems: []),
              let request = try? authorizedRequest(url: requestURL, method: "DELETE", accessToken: accessToken)
        else { return .left }
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else { return .left }
        if 200..<300 ~= http.statusCode || http.statusCode == 404 { return .gone }
        let body = String(decoding: data, as: UTF8.self)
        if body.contains("\"error\":\"not_found\"") || body.contains("\"statusCode\":\"404\"") { return .gone }
        return .left
    }

    /// 옛 `<uid>.jpg` 가 공개 주소로 아직 보이는가(HEAD · 공개 버킷은 정책 없이 내준다). 2xx = 남았다. 404 · not_found = 없다.
    /// 확인이 안 되면(전송 실패 · 그 밖 상태) 남았다고 본다 — 모를 때는 사용자에게 덜 위험한 쪽(`deleteAvatarFile` 과 같은 원칙).
    package func legacyFileStillPublic(userID: String) async -> Bool {
        let path = "/storage/v1/object/public/\(AvatarPath.bucket)/\(userID).jpg"
        guard let requestURL = try? url(path: path, queryItems: []),
              let request = try? authorizedRequest(url: requestURL, method: "HEAD", accessToken: nil, accept: "*/*")
        else { return true }
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else { return true }
        if 200..<300 ~= http.statusCode { return true }
        if http.statusCode == 404 { return false }
        let body = String(decoding: data, as: UTF8.self)
        if http.statusCode == 400, body.isEmpty || body.contains("not_found") || body.contains("\"statusCode\":\"404\"") { return false }
        return true
    }

    /// 저장소 정책 거절(403 — 저장소는 HTTP 400 에 본문 `"statusCode":"403"` 으로도 싣는다).
    static func isStorageForbidden(statusCode: Int, data: Data) -> Bool {
        statusCode == 403 || String(decoding: data, as: UTF8.self).contains("\"statusCode\":\"403\"")
    }
}
