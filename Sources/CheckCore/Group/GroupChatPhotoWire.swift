import Foundation

// MARK: - 그룹 대화방 사진 (그룹 개편 · 결정 MS-02 '사진은 누구나' · MS-05 · SF-11)
//
// 계약 판 1: §1-11 버킷 `team-chat-photos`(비공개 5MB · 경로 `<team_id>/<uid>/<uuid>.jpg` · 읽기 = `team_chat_photo_readable`) ·
// §3-6 `team_chat_page.items[].photo{path,width,height}` · §13-7 `team_chat_send_photo(p_team_id, p_photo_path, p_width, p_height,
// p_client_message_id, p_body default null)`(서명 고침).
//
// **1:1 메시지 사진(`MessagePhotoWire.swift`, 맥 0.3.86)과 같은 꼴이다** — 줄이기(`MessagePhotoEncoder`) · 비공개 버킷 왕복
// (`SupabaseWorkServicePrivateStorage`) · 서명 주소 보기 · 그림 한 장 모양(`MessagePhotoAttachment` · `MessagePhotoLayout`)을 그대로 쓴다.
// 다른 것은 버킷 이름과 경로 모양(폴더가 둘 — 그룹 · 보낸 사람)뿐이다. 이 파일은 **더하기만** 한다(폰 호출 자리 무수정).
//
// ── 이 파일이 지키는 것 ──
//  ① 경로는 서버 정규식 `team_chat_photo_path_pattern()`과 **같은 모양**만 받는다(소문자 uuid 셋 · 확장자 넷). 이상한 값이
//     서명 주소를 엉뚱한 곳으로 돌리지 못하게 — 1:1 의 `MessagePhotoPath.isServerShaped` 와 같은 원칙.
//  ② 올리는 이름의 uuid 는 `p_client_message_id` 를 **겸한다**(1:1 과 같다) — 답을 못 받은 재시도가 같은 글로 접힌다
//     (서버는 같은 보낸 사람 · 같은 id · 같은 방 · 같은 사진이면 duplicate 로 돌려준다).
//  ③ 사진 · 경로는 로그로 흘리지 않는다(`print`/`Logger` 금지).

extension GroupChatPhotoPath {
    /// 서명 주소 유효 시간(초) — 1:1 사진과 같은 값(계약 v2 "보기는 서명 URL").
    package static let signedURLSeconds = MessagePhotoText.signedURLSeconds
    /// 맥은 언제나 jpg 로 올린다(서버는 jpg · png · heic · webp 를 받는다).
    package static let uploadExtension = MessagePhotoText.uploadExtension

    /// 올릴 경로 `<team_id 소문자>/<내 uid 소문자>/<id 소문자>.jpg`. 서버 정책은 첫 폴더를 그 그룹, 둘째 폴더를 `auth.uid()` 와 견준다.
    package static func uploadPath(teamID: String, userID: String, id: String) -> String {
        PrivateStorage.objectPath(
            folders: [teamID.lowercased(), userID.lowercased()], name: id.lowercased(), ext: uploadExtension
        )
    }

    /// 서버 정규식 `^<uuid>/<uuid>/<uuid>\.(jpg|png|heic|webp)$` 와 같은 판정(정규식 없이 — 소문자 16진 8-4-4-4-12).
    package static func isServerShaped(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, MessagePhotoPath.isLowercaseUUID(parts[0]), MessagePhotoPath.isLowercaseUUID(parts[1]) else {
            return false
        }
        let file = parts[2].split(separator: ".", omittingEmptySubsequences: false)
        guard file.count == 2, MessagePhotoPath.isLowercaseUUID(file[0]),
              MessagePhotoText.serverExtensions.contains(String(file[1])) else { return false }
        return PrivateStorage.isSafeObjectPath(path)
    }

    /// 그 경로가 그 그룹의 사진인가(경로의 첫 폴더). 받은 글의 사진이 다른 방 경로를 가리키면 그리지 않는다.
    package static func belongs(_ path: String, toTeam teamID: String) -> Bool {
        path.split(separator: "/", maxSplits: 1).first.map(String.init) == teamID.lowercased()
    }
}

extension MessagePhotoAttachment {
    /// 대화방 사진 → 사진 한 장(1:1 과 같은 모양 · 같은 크기 규칙을 쓰려고). 경로가 대화방 모양이 아니거나 크기가 범위 밖이면 nil.
    package init?(groupChatPath path: String?, width: Int?, height: Int?) {
        guard let path, GroupChatPhotoPath.isServerShaped(path),
              let width, let height,
              MessagePhotoText.sideRange.contains(width), MessagePhotoText.sideRange.contains(height)
        else { return nil }
        self.path = path
        self.width = width
        self.height = height
    }
}

extension GroupChatPhoto {
    /// 그릴 수 있는 사진(모양 규칙 ① 을 지날 때만). nil 이면 그 줄은 '사진을 볼 수 없어요' 자리표로 그린다.
    package var attachment: MessagePhotoAttachment? {
        MessagePhotoAttachment(groupChatPath: path, width: width, height: height)
    }
}

// MARK: - 서비스

extension SupabaseWorkService {
    /// 대화방 사진 JPEG 를 올리고 올린 경로를 돌려준다(`POST /storage/v1/object/team-chat-photos/<path>` · image/jpeg ·
    /// **x-upsert 없음**). `id` 는 파일 이름이자 `team_chat_send_photo` 의 `p_client_message_id` 다(②) — 재시도는 같은 값을 넘긴다.
    /// 실패 갈래는 버킷 도우미 그대로다: 정책 거절(그룹원 아님 · 한 시간 60장 · 문 닫힘) → `PrivateStorageError.forbidden` ·
    /// 같은 경로(우리의 앞 시도) → `.alreadyExists` · 5MB 넘침 → `.tooLarge` · 버킷 없음(G1 전) → `.databaseSchemaMissing` ·
    /// 만료 → `.sessionExpired`. Storage 라 '없는 함수(nil)'가 없다.
    @discardableResult
    package func uploadGroupChatPhoto(accessToken: String, teamID: String, userID: String, jpeg: Data,
                                      id: String = MessagePhotoPath.newID()) async throws -> String {
        let path = GroupChatPhotoPath.uploadPath(teamID: teamID, userID: userID, id: id)
        guard GroupChatPhotoPath.isServerShaped(path) else { throw PrivateStorageError.invalidPath }
        guard jpeg.count <= GroupChatPhotoPath.maxBytes else { throw PrivateStorageError.tooLarge }
        try await uploadPrivateObject(
            bucket: GroupChatPhotoPath.bucket,
            path: path,
            data: jpeg,
            contentType: PrivateStorage.jpegContentType,
            accessToken: accessToken
        )
        return path
    }

    /// 대화방 사진 바이트를 받는다(같은 버킷의 서명 주소 — 1:1 사진 보기와 같은 두 왕복). 경로가 서버 모양이 아니면 요청을 내지 않는다(①).
    /// 읽기 판정은 서버 정책(`team_chat_photo_readable` — 그 글이 나에게 보일 때만)이 한다. 안 보이면 서명에서 거절된다.
    package func fetchGroupChatPhotoData(accessToken: String, path: String) async throws -> Data {
        guard GroupChatPhotoPath.isServerShaped(path) else { throw PrivateStorageError.invalidPath }
        return try await downloadPrivateObjectViaSignedURL(
            bucket: GroupChatPhotoPath.bucket,
            path: path,
            expiresIn: GroupChatPhotoPath.signedURLSeconds,
            accessToken: accessToken
        )
    }
}
