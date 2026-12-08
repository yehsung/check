import Foundation

// MARK: - 원격 그림 캐릭터 — 번들에 그림을 굽지 않고 Storage 에서 받아 그리는 캐릭터 (A13 눈사람 아잉이 · 12-08)
//
// 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기". 정본은 안드로이드 판 14
// (`.claude/feature-survey-1206/android/android-v14-a13-done.md` §1 · §2 · §4 — 안드로이드 `RemoteArtCharacters.kt` · `RemoteCharacterArtRules.kt`),
// 계약은 `.claude/feature-survey-1206/server/A13-snowman-winter-event-contract.md` '★ 12-08 대표 결정' · '지금 앱 몫' 1~6 · '그림' 절.
// 대표가 다듬을 그림이라 앱에 굽지 않는다(기억 assets-users-iterate-must-not-be-baked-in). 받기 전 · 404 · 실패면 **아잉 기본 초상**이다
// (빈 그림 · 물음표 · 이니셜 금지). 그림 받기 · 캐시 · 대체 초상은 기기마다 따로다(아이폰 `MobileRemoteCharacterArt` · 맥은 걷는 몸이 들어갈 때).
// 이 파일은 공용 값과 순수 판정만 둔다.

/// 원격 그림 캐릭터 명단. 이 목록은 "**이 빌드에 그 캐릭터를 그리는 코드(받기 · 대체 초상)가 들어 있다**"는 선언이다 —
/// 상점 능력 번호의 '그릴 수 있다'(번들 실재 목록 ∪ 이 목록 — `drawableIDs(bundled:)`)에 캐시 · 망 상태와 **상관없이** 늘 들어간다
/// (캐시 유무로 넣었다 뺐다 하면 번호가 12 ↔ 13 으로 흔들려, 가진 사람의 칸이 사라졌다 나타나고 받기가 `needs_update` 가 된다).
///
/// ★ 이 목록은 고르기 · 상점 자리표시에 **칸을 세우지 않는다**(앱 혼자 눈사람 칸 금지 — 칸은 서버가 실어 줄 때만, 12-08 운영 서버는 안 싣는다).
///   이름 · 착용값 접기 · 남의 착용 그리기 · 그릴 수 있는 목록에만 쓴다.
package nonisolated enum RemoteArtCharacters {
    /// `id` = 서버 캐릭터 id · `displayName` = 카드 이름 · `storageFolder` = `game-art/<folder>/`(앱 캐시 자리 `check.game-art/<folder>`).
    package struct Entry: Equatable, Sendable {
        package let id: String
        package let displayName: String
        package let storageFolder: String
    }

    /// 눈사람 아잉이(A13 — 능력 번호 13 · 얻는 길은 행사를 정할 때).
    package static let snowman = Entry(id: "aing_snowman", displayName: "눈사람 아잉이", storageFolder: "snowman")

    /// 이 빌드가 그리는 원격 그림 캐릭터 전부(순서 = 표시 순서).
    package static let all: [Entry] = [snowman]

    package static var ids: [String] { all.map(\.id) }

    /// 정확히 그 id 만(공백 · 대소문자를 봐주지 않는다 — 서버 값은 정확히 그 id 다).
    package static func entry(_ id: String?) -> Entry? {
        all.first { $0.id == id }
    }

    /// Storage 그림 이름 = 표정(`neutral` · `negative` — 순록 번들 `aing_reindeer-<mood>.png` 의 mood 둘과 같다).
    package static let pictureNames = ["neutral", "negative"]

    /// 공개 주소의 경로 부분(`<projectURL>/storage/v1/object/public/` 뒤).
    package static func publicObjectPath(_ entry: Entry, pictureName: String) -> String {
        "game-art/\(entry.storageFolder)/\(pictureName).png"
    }

    /// 공개 주소 — `<projectURL>/storage/v1/object/public/game-art/<folder>/<name>.png`.
    package static func remoteURL(_ entry: Entry, pictureName: String, projectURL: URL) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/" + publicObjectPath(entry, pictureName: pictureName))
    }

    /// 앱 캐시 안의 폴더 이름(맥 · 아이폰 `Caches/check.game-art/<folder>/` — 아잉 큐브 그림 `check.game-art/rummy` 와 같은 줄기).
    package static func cacheFolderPath(_ entry: Entry) -> String {
        "check.game-art/\(entry.storageFolder)"
    }

    /// 그릴 수 있는 목록 = **번들 실재 목록 ∪ `remote`**(순서: 번들 그대로, 그 뒤 원격 중 번들에 없는 것).
    ///
    /// ★ 빈 번들 집합 함정(안드로이드에서 잡음): 번들 초상 목록을 못 읽은 호출(빈 집합)에 원격 목록을 더하면 `[aing_snowman]` 하나짜리가 되어,
    ///   '빈 집합은 쥐지 않고 다음에 다시 읽는다' 규칙이 깨지고 그 실행 내내 번호가 0 이 된다. 그래서 **번들이 비면 원격을 더하지 않고 빈 목록**이다.
    package static func drawableIDs(bundled: [String], remote: [String] = ids) -> [String] {
        guard !bundled.isEmpty else { return [] }
        return bundled + remote.filter { !bundled.contains($0) }
    }
}

/// 원격 그림 캐릭터 초상의 받기 판정(세 기기 같은 규칙 — 안드로이드 `RemoteCharacterArtRules`).
/// 아잉 큐브 그림(`GamesRummyArtRules`)과 달리 **404 에도 캐시를 지우지 않는다**(계약 — 받아 둔 눈사람이 아잉으로 돌아가지 않게).
package nonisolated enum RemoteCharacterArtRules {
    package enum Outcome: Equatable, Sendable {
        /// 그대로(304 · 404 · 5xx · 망 실패 · 깨진 · 못 쓰는 그림).
        case keep
        /// 새 그림으로 바꾼다(캐시에 쓰고 화면도).
        case replace
    }

    /// 받는 그림 상한(바이트) — 512px 투명 PNG 는 수백 KB 다. 넘으면 받지 않는다(캐시 그대로).
    package static let maxBytes = 4 * 1024 * 1024
    /// 앱 초상 최소 변(px — 계약 '앱 초상 192px 이상').
    package static let minSide = 192

    /// 받은 그림을 써도 되나 — 정사각 · `minSide` 이상(계약 '정사각 · 투명 PNG. 512px 권장, 앱 초상 192px 이상').
    package static func isAcceptable(pixelWidth: Int, pixelHeight: Int) -> Bool {
        pixelWidth >= minSide && pixelWidth == pixelHeight
    }

    /// 응답 판단. `pixels` = 200 본문을 그림으로 읽어 낸 크기(못 읽었으면 nil). 200 이고 쓸 만할 때만 바꾸고, 그 밖은 그대로.
    package static func outcome(status: Int, byteCount: Int, pixels: (width: Int, height: Int)?) -> Outcome {
        guard status == 200, (1...maxBytes).contains(byteCount), let pixels,
              isAcceptable(pixelWidth: pixels.width, pixelHeight: pixels.height) else { return .keep }
        return .replace
    }
}
