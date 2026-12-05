import Foundation

// MARK: - 그룹 사진 바꾸기 — 전선 · 서비스 (CheckCore 커밋 B · 그룹 사진 계약 §2-2 · §2-3 · §8-1-8)
//
// 흐름(세 기기 같음): 만들기(`GroupPhotoRenderer`) → `team_photo_begin` → 공개 버킷 `team-photos/<path>` 올리기 → `team_set_photo`
// → 응답 `team`(= `team__mine_row`, `photo_mine` 포함)으로 표지를 고친다. 지우기는 `team_remove_photo` RPC 만 — 파일은 청소가 지운다.
// 맥 0.4.4 · 아이폰 1.0.24 가 **이 커밋을 같이 쓴다**(맥이 먼저 만들고 아이폰이 cherry-pick — 총괄 12-06). 화면 코드는 섞지 않는다.

/// `team_photo_begin` → `{status, path, expires_at, reason, retry_after_seconds}`.
/// status: ok · unauthorized · not_enabled · forbidden{reason} · suspended · rate_limited{retry_after_seconds}.
package struct TeamPhotoBeginResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    /// 이번에 올릴 경로(`<소문자 v4 uuid>.jpg` — 폴더 없음). 꼴이 틀리면 올리기가 요청 없이 던진다.
    package var path: String?
    /// 이 경로를 `team_set_photo` 로 적을 수 있는 끝(1시간).
    package var expiresAt: ServerInstant?
    /// forbidden 의 까닭(`photo_locked` 등). 새 낱말도 디코드가 깨지지 않게 글자로 둔다.
    package var reason: String?
    package var retryAfterSeconds: Int?

    package init(status: RPCStatus?, path: String? = nil, expiresAt: ServerInstant? = nil, reason: String? = nil,
                 retryAfterSeconds: Int? = nil) {
        self.status = status
        self.path = path
        self.expiresAt = expiresAt
        self.reason = reason
        self.retryAfterSeconds = retryAfterSeconds
    }
}

/// `team_set_photo` · `team_remove_photo` → `{status, team, reason}`.
/// `invalid_photo` 의 reason = `bad_path` · `missing` · `used` · `expired` · `bad_file`(계약 §8-1-8) — 글자로 둔다.
package struct TeamPhotoWriteResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var team: GroupSummary?
    package var reason: String?

    package init(status: RPCStatus?, team: GroupSummary? = nil, reason: String? = nil) {
        self.status = status
        self.team = team
        self.reason = reason
    }
}

/// `team_set_photo(p_team_id, p_path)` 요청.
package struct TeamPhotoSetRequest: Encodable, Equatable, Sendable {
    package let pTeamId: String
    package let pPath: String

    package init(pTeamId: String, pPath: String) {
        self.pTeamId = pTeamId
        self.pPath = pPath
    }
}

extension SupabaseWorkService {
    /// 버킷 한도(512KB). 만들기 상한(`GroupPhotoRenderer.maxBytes` 480KB)보다 넉넉하다 — 넘으면 요청 없이 `.tooLarge`.
    package nonisolated static let teamPhotoUploadMaxBytes = 524_288

    /// 올릴 자리 받기. 함수가 없는 서버(404 · PGRST202)는 nil.
    package func beginTeamPhoto(accessToken: String, teamID: String) async throws -> TeamPhotoBeginResponse? {
        try await optionalRPC("team_photo_begin", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }

    /// `POST /storage/v1/object/team-photos/<path>`(`image/jpeg`). **`x-upsert` · `cache-control` 을 싣지 않는다** — 매번 새 경로라
    /// 덮을 것이 없고, 덮기를 켜면 같은 이름을 노린 쓰기를 덮는다. 머리글은 `authorizedRequest` 한 곳에서(`x-aing-client` 포함).
    /// 보내기 전에 막는 것: 꼴이 틀린 경로 → `.invalidPath` · 512KB 넘음 → `.tooLarge`(둘 다 요청 0건).
    /// 실패는 `privateStorageError(… .upload)` 로 가른다(409 `.alreadyExists` · 413 `.tooLarge` · 403 `.forbidden` · 만료 `.sessionExpired`).
    /// 바이트 · 경로를 로그로 흘리지 않는다.
    package func uploadTeamPhoto(accessToken: String, path: String, jpeg: Data) async throws {
        guard GroupPhoto.isValidPath(path) else { throw PrivateStorageError.invalidPath }
        guard jpeg.count <= Self.teamPhotoUploadMaxBytes else { throw PrivateStorageError.tooLarge }
        guard anonKey != nil else { throw SupabaseWorkServiceError.missingAnonKey }
        var request = try authorizedRequest(
            url: try url(path: "/storage/v1/object/\(GroupPhoto.bucket)/\(path)", queryItems: []),
            method: "POST",
            accessToken: accessToken,
            contentType: PrivateStorage.jpegContentType
        )
        request.httpBody = jpeg
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard 200..<300 ~= status else {
            throw Self.privateStorageError(statusCode: status, data: data, operation: .upload)
        }
    }

    /// 올린 경로를 그룹 사진으로 적는다. 함수가 없는 서버는 nil.
    package func setTeamPhoto(accessToken: String, teamID: String, path: String) async throws -> TeamPhotoWriteResponse? {
        try await optionalRPC("team_set_photo", body: TeamPhotoSetRequest(pTeamId: teamID, pPath: path), accessToken: accessToken)
    }

    /// 그룹 사진 지우기(첫 글자 표지로). 파일은 앱이 지우지 않는다(청소가 지움). 함수가 없는 서버는 nil.
    package func removeTeamPhoto(accessToken: String, teamID: String) async throws -> TeamPhotoWriteResponse? {
        try await optionalRPC("team_remove_photo", body: TeamIDRequest(pTeamId: teamID), accessToken: accessToken)
    }
}
