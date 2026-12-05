import Foundation

/// 그룹 사진(계약 group-photo-1206 §2-1 · §3). 순수 — 세 기기 같은 판정.
///
/// 서버가 주는 것은 경로(`photo_path` — `<소문자 v4 uuid>.jpg`, 폴더 없음)뿐이고, 공개 버킷 `team-photos` 의 주소는 앱이 만든다.
/// 꼴이 틀린 경로는 주소를 지어내지 않고 nil 이다(받기 요청도 내지 않는다 — 화면은 첫 글자 네모).
/// 사진을 바꾸면 경로가 새것이라 주소가 바뀐다 — 캐시 깨기(`?v=`)를 붙이지 않는다.
package enum GroupPhoto {
    package static let bucket = "team-photos"
    /// 공개 주소 머리. 한 리터럴로 둔다 — 릴리스 문구 게이트(`check-release-app.sh` §5)가 이 글자를 잰다
    /// (버킷 이름을 끼워 넣어 만들면 바이너리에 이 글자가 없어 게이트가 0회로 막는다).
    package static let publicPathPrefix = "/storage/v1/object/public/team-photos/"

    /// 서버 `team_photo_path_pattern()` = `^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.jpg$` 와 같은 판정
    /// (정규식 없이). `PrivateStorage.isSafeObjectPath` 는 조각 둘 이상을 요구해 평평한 경로를 거절하므로 쓰지 않는다.
    package static func isValidPath(_ path: String) -> Bool {
        let parts = path.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1] == "jpg", MessagePhotoPath.isLowercaseUUID(parts[0]) else { return false }
        let groups = parts[0].split(separator: "-", omittingEmptySubsequences: false)
        guard groups.count == 5, groups[2].first == "4", let variant = groups[3].first, "89ab".contains(variant) else { return false }
        return true
    }

    /// 꼴 검사 → `<projectURL 끝 / 뗀 것><publicPathPrefix><path>`. 꼴이 틀리거나 nil 이면 nil(지어내지 않는다).
    /// 기본값은 맥 화면 코드가 `GroupPhoto.url(path:)` 로 부르게 둔 것이다. 아이폰은 늘 서비스의 `projectURL` 을 넘긴다.
    package static func url(path: String?, projectURL: URL = SupabaseConfig.projectURL) -> URL? {
        guard let path, isValidPath(path) else { return nil }
        var base = projectURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        return URL(string: base + publicPathPrefix + path)
    }
}
