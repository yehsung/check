import CheckCore
import Foundation

// 프로필 사진 올리기 · 지우기가 어느 길을 탈지 — 서버 문(계약 §13-2 ◇41 `features.avatar_folder`) 하나로 가른다.
// 12-01 켜는 날부터 운영은 새 경로 `avatars/<uid 소문자>/<무작위>.jpg` 에만 올리기를 허락한다(옛 `<uid>.jpg` 는 막힘 — 12-06 서버 안정화 확인,
// `.claude/group-photo-1206/avatar-upload-blocked-1206.md`). 문이 닫힌(칸이 없는) 서버에서는 지금 길을 요청 바이트 그대로 탄다.
// 결재 #d_G2p8Dz9grPbf '1.0.23 · 0.4.3에 함께 넣어 고치기'. 본보기: 안드로이드 판 10(나 탭 스토어가 같은 문으로 고른다).
extension WorkTimerStore {
    /// 사진 올리기 한 번. 반환: profiles 에 적은 사진 주소.
    /// 옛 모드(legacy)에서 문이 열렸는데 새 경로가 거절되면 옛 길로 한 번 접는다(서버 말이 틀렸을 때의 안전망 — 그룹 모드에선 옛 길이 막혀 소용없다).
    func uploadAvatarForServer(accessToken: String, userID: String, imageData: Data) async throws -> String {
        let gates = groupGates
        guard gates.avatarFolder else {
            return try await service.uploadAvatar(accessToken: accessToken, userID: userID, imageData: imageData)
        }
        return try await service.uploadFolderAvatar(
            accessToken: accessToken, userID: userID, imageData: imageData, legacyFallbackOn403: !gates.isGroupMode)
    }

    /// 사진 지우기(기본 캐릭터로 되돌리기) 한 번. 새 길은 지금 주소를 읽고 내 폴더 파일 · 옛 파일을 지운 뒤 표를 비운다 —
    /// 옛 자리 파일이 공개 주소에 남았으면 '되돌렸어요'가 아니라 '파일이 남았다'를 돌려준다(`removeFolderAvatar` 주석).
    func removeAvatarForServer(accessToken: String, userID: String) async throws -> SupabaseWorkService.AvatarRemovalOutcome {
        if groupGates.avatarFolder {
            return try await service.removeFolderAvatar(accessToken: accessToken, userID: userID)
        }
        return try await service.removeAvatar(accessToken: accessToken, userID: userID)
    }
}
