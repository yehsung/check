import Foundation

// 그룹 게임 잠그기(GGL) — 그룹장 · 부그룹장이 고른 게임을 그 그룹 모든 사람에게 늘 잠근다.
// 계약: `.claude/group-game-limit-1207/CONTRACT-GGL.md` §2 · §3-3 · §4-1 · 인계 `HANDOFF-그룹-게임-제한.md` §1 · §4.
// 근거: 대표 #d_kB9uzStygEhX "고른 게임이 그룹원에게 늘 잠기게 만들기" · #d_LzkrZT0yEu8U(미션 잠금) · 판 #d_DwF5mRmQiwMt
// (맥 0.4.6 · 아이폰 1.0.25 · 안드로이드 판 14). 세 기기 가운데 **안드로이드가 처음** — 아래 글자 · 규칙은 안드로이드
// `core/rules/.../groupgames/GameBlocks.kt`(f8a9a723) 를 그대로 옮겼다(`android-ggl-done.md` 글자 표). 맥 · 아이폰이 같이 쓴다.
//
// 스위치(`features.team_game_blocks`)가 꺼져 있으면 서버는 새 칸을 하나도 싣지 않는다(§1) — 이 파일의 값은 모두
// "칸이 없으면 막힘 없음"으로 읽힌다.

/// 막을 수 있는 게임 키(§2 — 정본은 서버 `team_game_block_keys()`). **영문 고정 · 이름 바꾸기 금지 · 새 게임은 끝에 더한다.**
/// `ordered` 차례가 서버가 돌려주는 차례이고 설정 화면 체크 줄 차례다.
package enum GameBlockKey {
    package static let all = "all"
    package static let timingBar = "timing_bar"
    package static let flappy = "flappy"
    package static let tetris = "tetris"
    package static let crossy = "crossy"
    package static let gomoku = "gomoku"
    package static let chess = "chess"
    package static let reversi = "reversi"
    package static let alkkagi = "alkkagi"
    package static let rummy = "rummy"
    package static let mahjong = "mahjong"
    package static let yut = "yut"
    package static let tug = "tug"
    package static let hill = "hill"
    package static let bumpSoccer = "bump_soccer"
    package static let tank = "tank"

    /// 키 · 이름(§2 표 그대로 — 세 기기 같은 글자).
    package static let ordered: [(key: String, name: String)] = [
        (timingBar, "타이밍 바"),
        (flappy, "플래피 아잉"),
        (tetris, "테트리스"),
        (crossy, "길건너 아잉이"),
        (gomoku, "오목"),
        (chess, "체스"),
        (reversi, "아잉 뒤집기"),
        (alkkagi, "알까기"),
        (rummy, "아잉 큐브"),
        (mahjong, "마작"),
        (yut, "아잉 윷놀이"),
        (tug, "아잉 줄다리기"),
        (hill, "언덕 드라이브"),
        (bumpSoccer, "박치기 축구"),
        (tank, "탱크"),
    ]

    private static let names: [String: String] = Dictionary(ordered.map { ($0.key, $0.name) }, uniquingKeysWith: { a, _ in a })

    /// 키 → 이름(모르는 키 = nil — 옛 판 · 다음에 더해질 게임은 무시한다, §2).
    package static func name(_ key: String) -> String? { names[key] }

    /// 판 · 방 · 미션 이름 → 키: 앞의 `daily_` 와 끝의 `_duel` 을 뗀다(`daily_tetris_duel` → `tetris`, `crossy_duel` → `crossy`).
    package static func keyOf(_ name: String) -> String {
        var key = Substring(name)
        if key.hasPrefix("daily_") { key = key.dropFirst("daily_".count) }
        if key.hasSuffix("_duel") { key = key.dropLast("_duel".count) }
        return String(key)
    }

    /// 〔§6-2〕 한 그룹의 `game_blocks` 가 이 게임을 막는가(`all` 포함). 칸이 없으면(꺼짐 · 옛 서버) 거짓.
    package static func covers(_ keys: [String]?, game: String) -> Bool {
        let shown = normalized(keys)
        return shown.contains(all) || shown.contains(keyOf(game))
    }

    /// 서버 값을 화면 값으로: `all` 이 있으면 `["all"]` 하나(§2 — 서버도 그렇게 바꾼다), 아니면 아는 키만 · 겹침 하나로 · §2 차례.
    /// nil · 빈 배열 = 빈 목록(막힘 없음). 설정 저장에 보낼 값도 이 모양이다.
    package static func normalized(_ keys: [String]?) -> [String] {
        guard let keys, !keys.isEmpty else { return [] }
        if keys.contains(all) { return [all] }
        let set = Set(keys)
        return ordered.map(\.key).filter { set.contains($0) }
    }
}

/// 세 기기 같은 글자(안드로이드에서 정한 값 — 맥 · 아이폰이 옮긴다). 글자를 바꾸면 세 기기를 같이 바꾼다.
package enum GameBlockText {
    /// `target_game_blocked` — 상대가 이 게임을 할 수 없다. **그룹 이름 · 까닭을 넣지 않는다**(§4-1).
    package static let targetBlocked = "상대가 이 게임을 할 수 없어요"
    /// 자물쇠 곁 짧은 표(게임 칸 · 대결 카드).
    package static let lockedBadge = "잠김"
    /// 로비 사람 줄 — 이 사람은 이 게임을 못 한다(§6-1 · 그룹 이름 없음).
    package static let lobbyUserBlocked = "이 게임 못 함"
    /// 뒤집기 로비 아래 풀이 한 줄(안드로이드 글자 표).
    package static let reversiLobbyLegend = "이 게임 못 함 · 지금은 이 게임을 함께 할 수 없는 사람이에요"

    /// 그룹 설정 칸 제목 · 모두 막기 · 안내.
    package static let settingsTitle = "막은 게임"
    package static let settingsAll = "모두 막기"
    package static let settingsAllDetail = "앞으로 더해질 게임까지 막아요"
    package static let settingsLeaderNote = "고른 게임은 이 그룹 사람 모두(그룹장 · 부그룹장 포함)가 혼자 · 컴퓨터 상대 · 1:1 · 대기방 · 관전까지 할 수 없어요. 하던 판은 끝까지 해요."
    package static let settingsMemberNote = "그룹장 · 부그룹장이 고른 게임은 이 그룹에 있는 동안 할 수 없어요."
    package static let settingsNone = "막은 게임이 없어요"
    package static let settingsAllOn = "모든 게임을 막아 두었어요"
    package static let settingsSave = "막은 게임 저장"
    package static let saved = "막은 게임을 저장했어요"
    /// 서버 `invalid`(스위치가 그사이 꺼졌거나 모르는 키) — 값은 그대로다. 권한 거절 · 망 실패는 그룹 설정 다른 칸과 같은 글.
    package static let saveFailed = "막은 게임을 저장하지 못했어요 · 잠시 뒤 다시 해 주세요"

    /// 〔§6-2〕 순위 그룹 칩이 고른 그룹이 미니게임을 모두 막았을 때 순위 자리 한 줄.
    package static let rankingAllBlocked = "이 그룹은 모든 게임을 막아 두어 순위가 없어요"

    /// 내 앱이 아직 막힘을 모를 때 서버 `game_blocked` 를 받으면(그룹 이름은 `team_mine` 을 다시 읽은 뒤에야 안다).
    package static let blockedFallback = "내 그룹이 막아 둔 게임이에요"

    /// 읽기만 요약(그룹원 · 설정 칸) — 이름을 ` · ` 로. `all` = '모든 게임을 막아 두었어요' · 없음 = '막은 게임이 없어요'.
    package static func settingsSummary(_ keys: [String]?) -> String {
        let shown = GameBlockKey.normalized(keys)
        if shown == [GameBlockKey.all] { return settingsAllOn }
        let names = shown.compactMap(GameBlockKey.name)
        return names.isEmpty ? settingsNone : names.joined(separator: " · ")
    }

    /// 내게 걸린 막힘의 까닭 한 줄(`game_blocked` · 자물쇠 · 미션 줄 — §3-3 · §4-1). `teamNames` 는 `blocked_games` 의 그 키 줄
    /// (내가 든 차례 · nil = 운영자가 이름을 가린 그룹). `groupCount` 는 막은 그룹 수(team_ids 길이 — 이름 칸과 다르면 큰 쪽).
    ///  - 한 그룹: "○○ 그룹이 막아 둔 게임이에요"(이름이 이미 '그룹'으로 끝나면 "○○이 …" — '그룹 그룹' 겹침을 피함)
    ///  - 둘 이상: 첫 이름 + "외 N곳" — "○○ 그룹 외 1곳이 막아 둔 게임이에요"(사람 수와 헷갈리지 않게 '곳')
    ///  - 이름을 모두 모름(가림): "내 그룹이 …" · 둘 이상이면 "내 그룹 N곳이 …"
    package static func reason(teamNames: [String?], groupCount: Int? = nil) -> String {
        let count = max(groupCount ?? teamNames.count, teamNames.count, 1)
        let first = teamNames.lazy
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        guard let first else {
            return count == 1 ? blockedFallback : "내 그룹 \(count)곳이 막아 둔 게임이에요"
        }
        let subject = first.hasSuffix("그룹") ? first : "\(first) 그룹"
        return count == 1 ? "\(subject)이 막아 둔 게임이에요" : "\(subject) 외 \(count - 1)곳이 막아 둔 게임이에요"
    }

    /// 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 · 로그인 전 코드 — 인계 §1 '가입 전'). 아는 키만 §2 차례로:
    /// "오목·체스 게임을 막아 둔 그룹이에요"(가운뎃점 붙여 씀) · 넷 이상이면 셋 + "외 N개" · `all` 이면 "모든 게임을 막아 둔 그룹이에요".
    /// 막힘 없음 · 모르는 키뿐이면 nil(줄을 그리지 않는다).
    package static func preJoinLine(_ keys: [String]?) -> String? {
        let shown = GameBlockKey.normalized(keys)
        if shown.isEmpty { return nil }
        if shown == [GameBlockKey.all] { return "모든 게임을 막아 둔 그룹이에요" }
        let names = shown.compactMap(GameBlockKey.name)
        if names.isEmpty { return nil }
        let head = names.prefix(3).joined(separator: "·")
        return names.count <= 3 ? "\(head) 게임을 막아 둔 그룹이에요" : "\(head) 외 \(names.count - 3)개 게임을 막아 둔 그룹이에요"
    }
}

// MARK: - 선(관대한 디코드 — 이 칸 하나 때문에 응답 전체가 죽지 않는다)

/// 한 그룹의 `game_blocks`(`team_mine.teams[]` · `requests_out[]` · `team_preview.team` · `team_public_list.items[]` — 켜짐일 때만 온다).
/// 배열이 아니면 빈 목록, 글자가 아닌 칸은 버린다. **화면은 `GameBlockKey.normalized(keys)` 로 읽는다**(모르는 키 무시 · `all` 하나로).
package struct GameBlockList: Decodable, Equatable, Sendable {
    package var keys: [String]

    package init(_ keys: [String]) { self.keys = keys }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        keys = ((try? c.decode([GameBlockLossyString].self)) ?? []).compactMap(\.value)
    }
}

/// `team_mine.blocked_games[]` 한 줄 — 내가 든 그룹(해산 안 됨) 가운데 이 키를 막은 그룹들(§3-3).
/// `teamNames` 의 nil = 운영자가 이름을 가린 그룹(그 자리를 지키려고 글자가 아닌 칸도 nil 로 남긴다 — `teamIds` 와 같은 차례).
package struct GroupBlockedGame: Decodable, Equatable, Sendable {
    package var key: String
    package var teamIds: [String]
    package var teamNames: [String?]

    package init(key: String, teamIds: [String] = [], teamNames: [String?] = []) {
        self.key = key
        self.teamIds = teamIds
        self.teamNames = teamNames
    }

    private enum CodingKeys: String, CodingKey { case key, teamIds, teamNames }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = (try? c.decode(String.self, forKey: .key)) ?? ""
        teamIds = ((try? c.decodeIfPresent([GameBlockLossyString].self, forKey: .teamIds)) ?? nil)?.compactMap(\.value) ?? []
        teamNames = ((try? c.decodeIfPresent([GameBlockLossyString].self, forKey: .teamNames)) ?? nil)?.map(\.value) ?? []
    }
}

/// `team_mine.blocked_games` 전체 — 줄 하나가 이상해도 그 줄만 버린다(키 없는 줄 · 객체 아닌 줄). 배열이 아니면 빈 목록.
package struct GroupBlockedGameList: Decodable, Equatable, Sendable {
    package var rows: [GroupBlockedGame]

    package init(_ rows: [GroupBlockedGame]) { self.rows = rows }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = (try? c.decode([GameBlockLossyRow].self)) ?? []
        rows = raw.compactMap(\.row).filter { !$0.key.isEmpty }
    }
}

private struct GameBlockLossyString: Decodable {
    let value: String?
    init(from decoder: any Decoder) throws {
        value = try? decoder.singleValueContainer().decode(String.self)
    }
}

private struct GameBlockLossyRow: Decodable {
    let row: GroupBlockedGame?
    init(from decoder: any Decoder) throws {
        row = try? GroupBlockedGame(from: decoder)
    }
}

// MARK: - 내게 걸린 막힘(한 값)

/// 내게 걸린 막힘(스위치 ∧ `team_mine.blocked_games`) — **모든 게임 입구가 이 값 하나를 같이 읽는다**(§3-3 · 그룹마다 다시 세지 않는다).
/// 컴퓨터 상대 · 연습처럼 서버를 거치지 않는 판은 이 값으로만 막을 수 있다.
package struct GameBlocks: Equatable, Sendable {
    private let byKey: [String: GroupBlockedGame]
    /// 막힌 키(§2 차례가 아니라 서버가 준 차례 — 진단 · 시험용).
    package let keys: [String]

    private init(rows: [GroupBlockedGame]) {
        var map: [String: GroupBlockedGame] = [:]
        var order: [String] = []
        for row in rows where !row.key.isEmpty && map[row.key] == nil {
            map[row.key] = row
            order.append(row.key)
        }
        byKey = map
        keys = order
    }

    package static let none = GameBlocks(rows: [])

    /// 스위치가 꺼졌으면 늘 `none`(서버도 칸을 싣지 않는다 — §1). 같은 키가 둘 오면 앞의 것.
    package static func of(switchOn: Bool, rows: [GroupBlockedGame]?) -> GameBlocks {
        guard switchOn, let rows, !rows.isEmpty else { return .none }
        let value = GameBlocks(rows: rows)
        return value.keys.isEmpty ? .none : value
    }

    /// 막힌 키가 하나라도 있나.
    package var any: Bool { !byKey.isEmpty }

    /// 이 게임(키 — 판 · 방 · 미션 이름이면 `GameBlockKey.keyOf` 로 접어 넣는다)이 막혔나.
    package func isBlocked(_ game: String) -> Bool { byKey[GameBlockKey.keyOf(game)] != nil }

    /// 막혔으면 까닭 한 줄, 아니면 nil.
    package func reason(_ game: String) -> String? {
        byKey[GameBlockKey.keyOf(game)].map { GameBlockText.reason(teamNames: $0.teamNames, groupCount: $0.teamIds.count) }
    }
}

// MARK: - 게임 스토어의 거절 고리

/// 게임 스토어가 서버 `game_blocked` 거절을 받았을 때 — 안내줄 글을 **이름 붙은 까닭**으로 바꾸고 `team_mine` 을 다시 읽게 한다
/// (§5 — "거절을 받으면 `team_mine` 을 한 번 다시 읽어 자물쇠를 맞춘다"). 스토어는 안내줄 한 문(`setNotice` 등)에서 `resolve` 만 부른다.
/// 앱 조립(맥 · 아이폰)이 지금 막힘(`blocks`)과 다시 읽기(`onRefusal`)를 넣는다. 고리가 없으면 이름 없는 글 그대로다.
@MainActor
package final class GameBlockHook {
    private let blocks: @MainActor () -> GameBlocks
    private let onRefusal: @MainActor () -> Void

    package init(blocks: @escaping @MainActor () -> GameBlocks, onRefusal: @escaping @MainActor () -> Void = {}) {
        self.blocks = blocks
        self.onRefusal = onRefusal
    }

    /// 안내줄 글 하나를 지난다. `GameBlockText.blockedFallback`(= 스토어 글표가 `game_blocked` 에 주는 글)일 때만 이 게임의
    /// 까닭으로 바꾸고 다시 읽기를 부른다 — 앱이 아직 막힘을 모르면 이름 없는 글 그대로. 그 밖의 글은 그대로 돌려준다.
    /// 서버를 거치지 않는 판(컴퓨터 상대 · 연습)의 막힘 — 막혔으면 까닭 한 줄, 아니면 nil. 서버가 막을 수 없는 판이라 **앱만** 막는다(§3-3).
    /// 다시 읽기는 부르지 않는다(앱이 이미 아는 값으로 판정한다). 안드로이드 `GameBlockHook.localBlock` 과 같은 문.
    package func localBlock(_ game: String) -> String? {
        blocks().reason(game)
    }

    package func resolve(_ text: String?, game: String) -> String? {
        guard text == GameBlockText.blockedFallback else { return text }
        onRefusal()
        return blocks().reason(game) ?? GameBlockText.blockedFallback
    }
}
