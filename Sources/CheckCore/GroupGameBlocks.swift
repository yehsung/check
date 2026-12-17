import Foundation

// 그룹 게임 잠그기(GGL v2 · 12-11) — 그룹장 · 부그룹장이 고른 게임을 **그 그룹 사람끼리** 1:1 · 대기방 · 방에서 함께 할 수 없게 한다.
// 혼자 · 컴퓨터 상대 · 그 그룹 밖 사람과 · 관전 · 일일 미션 · 그룹 순위는 막지 않는다.
// 근거: 대표 #d_7cormrLxxfAD "막은 그룹 사람끼리만 못 하게 바꾸기" · #d_HrSigZXx2cNw "추천대로 만들되, 세 판을 늦춰 새 규칙까지 넣기"
// (맥 0.4.6 · 아이폰 1.0.25 · 안드로이드 판 14). 앞 결정 '늘 잠그기'(#d_kB9uzStygEhX) · 미션 잠금(#d_LzkrZT0yEu8U)은 이 규칙이 대신한다.
// 계약: `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6(v2 — CONTRACT-GGL.md 를 서버 담당이 v2 로 고친다).
// 공용 코어(맥 · 아이폰이 같이 쓴다 — 이번엔 맥이 만들고 아이폰이 가져간다). 글자는 세 기기 같은 글자.
//
// 스위치(`features.team_game_blocks`)가 꺼져 있으면 서버는 새 칸을 하나도 싣지 않는다 — 이 파일의 값은 모두
// "칸이 없으면 막힘 없음"으로 읽힌다.

/// 막을 수 있는 게임 키(정본은 서버 `team_game_block_keys()`). **영문 고정 · 이름 바꾸기 금지 · 새 게임은 끝에 더한다.**
/// v2 는 **함께 하는 판(1:1 · 방)이 있는 게임만** 고른다 — 혼자뿐인 타이밍 바 · 플래피 · 탱크는 서버가 정규화에서 빼고 앱은 모르는 키로 무시한다.
/// `ordered` 차례가 서버가 돌려주는 차례이고 설정 화면 체크 줄 차례다.
package enum GameBlockKey {
    package static let all = "all"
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
    /// 아잉 탱크(1:1 판 이름 `tank_duel` → 키 `tank` — 서버 `team_game_block_key_of`). 서버 쌍 키 목록 끝(탱크 1:1 서버 초안 §7).
    package static let tank = "tank"

    /// 키 · 이름(세 기기 같은 글자). 함께 하는 판이 있는 열셋.
    package static let ordered: [(key: String, name: String)] = [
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
        (tank, "아잉 탱크"),
    ]

    private static let names: [String: String] = Dictionary(ordered.map { ($0.key, $0.name) }, uniquingKeysWith: { a, _ in a })

    /// 키 → 이름(모르는 키 = nil — 옛 판 · 혼자뿐인 게임 · 다음에 더해질 게임은 무시한다).
    package static func name(_ key: String) -> String? { names[key] }

    /// 판 · 방 이름 → 키: 앞의 `daily_` 와 끝의 `_duel` 을 뗀다(`daily_tetris_duel` → `tetris`, `crossy_duel` → `crossy`).
    package static func keyOf(_ name: String) -> String {
        var key = Substring(name)
        if key.hasPrefix("daily_") { key = key.dropFirst("daily_".count) }
        if key.hasSuffix("_duel") { key = key.dropLast("_duel".count) }
        return String(key)
    }

    /// 한 그룹의 `game_blocks` 가 이 게임을 막는가(`all` 포함 — 앞으로 더해질 게임까지). 칸이 없으면(꺼짐 · 옛 서버) 거짓.
    package static func covers(_ keys: [String]?, game: String) -> Bool {
        let shown = normalized(keys)
        return shown.contains(all) || shown.contains(keyOf(game))
    }

    /// 서버 값을 화면 값으로: `all` 이 있으면 `["all"]` 하나(서버도 그렇게 바꾼다), 아니면 아는 키만 · 겹침 하나로 · 차례대로.
    /// nil · 빈 배열 = 빈 목록(막힘 없음). 설정 저장에 보낼 값도 이 모양이다.
    package static func normalized(_ keys: [String]?) -> [String] {
        guard let keys, !keys.isEmpty else { return [] }
        if keys.contains(all) { return [all] }
        let set = Set(keys)
        return ordered.map(\.key).filter { set.contains($0) }
    }
}

/// 세 기기 같은 글자(v2 — 대표 카드 #d_HrSigZXx2cNw 의 글 그대로 + CHANGE 파일 §6). 글자를 바꾸면 세 기기를 같이 바꾼다.
package enum GameBlockText {
    /// 서버 `game_blocked` — 같은 그룹 사람끼리라 이 게임을 함께 할 수 없다. 그룹 이름을 모를 때(그 키를 막은 내 그룹이 둘 이상 ·
    /// 이름 가림 · 아직 그룹 목록을 못 읽음)의 글이자 스토어 글표가 `game_blocked` 에 주는 글 — 고리가 이름 붙은 글로 바꾼다.
    package static let blockedFallback = "같은 그룹 사람끼리는 할 수 없는 게임이에요"
    /// 옛 이름 `target_game_blocked`(v2 서버는 보내지 않는다 — 쌍 판정이라 '누가 막혔나'가 없다). 와도 같은 글.
    package static let targetBlocked = blockedFallback
    /// 로비 사람 줄 — 나와 같은 그룹이라 이 게임을 함께 할 수 없는 사람(서버 `game_blocked` 가 보는 사람 기준 · 그룹 이름 없음).
    package static let lobbyUserBlocked = "이 게임 못 함"
    /// 뒤집기 로비 아래 풀이 한 줄.
    package static let reversiLobbyLegend = "이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요"

    /// 그룹 설정 칸 제목 · 모두 막기 · 안내.
    package static let settingsTitle = "막은 게임"
    package static let settingsAll = "모두 막기"
    package static let settingsAllDetail = "앞으로 더해질 게임까지 막아요"
    package static let settingsLeaderNote = "고른 게임은 이 그룹 사람끼리 1:1 · 대기방에서 함께 할 수 없어요. 혼자 · 컴퓨터 상대 · 다른 사람과는 할 수 있어요. 하던 판은 끝까지 해요."
    package static let settingsMemberNote = "그룹장 · 부그룹장이 고른 게임은 이 그룹 사람끼리 할 수 없어요."
    package static let settingsNone = "막은 게임이 없어요"
    package static let settingsAllOn = "모든 게임을 막아 두었어요"
    package static let settingsSave = "막은 게임 저장"
    package static let saved = "막은 게임을 저장했어요"
    /// 서버 `invalid`(스위치가 그사이 꺼졌거나 모르는 키) — 값은 그대로다. 권한 거절 · 망 실패는 그룹 설정 다른 칸과 같은 글.
    package static let saveFailed = "막은 게임을 저장하지 못했어요 · 잠시 뒤 다시 해 주세요"

    /// 읽기만 요약(그룹원 · 설정 칸) — 이름을 ` · ` 로. `all` = '모든 게임을 막아 두었어요' · 없음 = '막은 게임이 없어요'.
    package static func settingsSummary(_ keys: [String]?) -> String {
        let shown = GameBlockKey.normalized(keys)
        if shown == [GameBlockKey.all] { return settingsAllOn }
        let names = shown.compactMap(GameBlockKey.name)
        return names.isEmpty ? settingsNone : names.joined(separator: " · ")
    }

    /// 같은 그룹 사람끼리 막힌 까닭 한 줄(거절 · 받은 신청 · 방). `teamNames` = 이 게임을 막은 **내** 그룹들(내가 든 차례 · nil = 가림).
    ///  - 한 그룹 · 이름 있음: "○○ 그룹 사람끼리는 할 수 없는 게임이에요"(이름이 이미 '그룹'으로 끝나면 "○○ 사람끼리는 …")
    ///  - 둘 이상(상대와 함께 든 그룹이 어느 것인지 앱은 모른다) · 이름 가림 · 없음: `blockedFallback`
    package static func pairReason(teamNames: [String?]) -> String {
        guard teamNames.count == 1,
              let name = teamNames[0]?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return blockedFallback }
        let subject = name.hasSuffix("그룹") ? name : "\(name) 그룹"
        return "\(subject) 사람끼리는 할 수 없는 게임이에요"
    }

    /// 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 · 로그인 전 코드). 아는 키만 차례대로:
    /// "오목·체스는 이 그룹 사람끼리 할 수 없어요"(가운뎃점 붙여 씀) · 넷 이상이면 셋 + "외 N개는" · `all` 이면
    /// "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요". 막힘 없음 · 모르는 키뿐이면 nil(줄을 그리지 않는다).
    /// 조사는 마지막 이름의 받침을 따른다 — "체스·오목은" · "오목·체스는"(12-12 고침: 전에는 늘 '는'이라 "오목는" · "마작는"이 나갔다).
    package static func preJoinLine(_ keys: [String]?) -> String? {
        let shown = GameBlockKey.normalized(keys)
        if shown.isEmpty { return nil }
        if shown == [GameBlockKey.all] { return "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요" }
        let names = shown.compactMap(GameBlockKey.name)
        if names.isEmpty { return nil }
        let head = names.prefix(3).joined(separator: "·")
        return names.count <= 3
            ? "\(head)\(KoreanParticle.topic(head)) 이 그룹 사람끼리 할 수 없어요"
            : "\(head) 외 \(names.count - 3)개는 이 그룹 사람끼리 할 수 없어요"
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

private struct GameBlockLossyString: Decodable {
    let value: String?
    init(from decoder: any Decoder) throws {
        value = try? decoder.singleValueContainer().decode(String.self)
    }
}

// MARK: - 내 그룹들이 막은 게임(한 값)

/// 내가 든 그룹들이 막은 게임(스위치 ∧ `team_mine.teams[].game_blocks`) — 거절 글에 **어느 그룹**인지 붙이는 데만 쓴다.
/// v2 에서 막힘은 상대와의 쌍 판정이라 서버만 안다(거절 · 로비 `game_blocked`) — 이 값으로 입구를 미리 잠그지 않는다.
package struct GameBlocks: Equatable, Sendable {
    package struct Group: Equatable, Sendable {
        package let name: String?
        package let keys: [String]

        package init(name: String?, keys: [String]?) {
            self.name = name
            self.keys = GameBlockKey.normalized(keys)
        }
    }

    /// 무엇이든 막은 내 그룹(내가 든 차례).
    package let groups: [Group]

    private init(groups: [Group]) { self.groups = groups.filter { !$0.keys.isEmpty } }

    package static let none = GameBlocks(groups: [])

    /// 스위치가 꺼졌으면 늘 `none`(서버도 칸을 싣지 않는다).
    package static func of(switchOn: Bool, groups: [Group]) -> GameBlocks {
        guard switchOn else { return .none }
        return GameBlocks(groups: groups)
    }

    /// 무엇이든 막은 내 그룹이 있나.
    package var any: Bool { !groups.isEmpty }

    /// 이 게임(키 — 판 · 방 이름이면 `GameBlockKey.keyOf` 로 접는다)을 막은 내 그룹들의 이름(nil = 가림). 빈 배열 = 막은 그룹 없음.
    package func blockingGroupNames(_ game: String) -> [String?] {
        groups.filter { GameBlockKey.covers($0.keys, game: game) }.map(\.name)
    }

    /// 같은 그룹 사람끼리 막힌 까닭(서버 `game_blocked` 를 받은 뒤의 글). 막은 내 그룹이 없으면(앱이 아직 모름) 이름 없는 글.
    package func pairReason(_ game: String) -> String {
        GameBlockText.pairReason(teamNames: blockingGroupNames(game))
    }
}

// MARK: - 게임 스토어의 거절 고리

/// 게임 스토어가 서버 `game_blocked` 거절을 받았을 때 — 안내줄 글을 **이름 붙은 까닭**으로 바꾸고 `team_mine` 을 다시 읽게 한다
/// (그사이 그룹장이 막았으면 그룹 이름을 알게 된다). 스토어는 안내줄 한 문(`setNotice` 등)에서 `resolve` 만 부른다.
/// 앱 조립(맥 · 아이폰)이 지금 값(`blocks`)과 다시 읽기(`onRefusal`)를 넣는다. 고리가 없으면 이름 없는 글 그대로다.
/// v2 는 혼자 · 컴퓨터 상대 · 연습판을 막지 않는다 — 앱이 미리 잠그는 문(v1 `localBlock`)은 없다.
///
/// 〔게임 스위치 12-12〕 같은 문이 서버 `game_off`(스토어 글표 = `GameSwitchText.off`)도 본다 — 글은 그대로 두고 `onSwitchOff`
/// (앱 조립이 `GameSwitchStore.refresh(force: true)` 를 넣는다)를 부른다. 1:1 · 대기방 · 여럿 스토어가 모두 이 문을 지나므로
/// 스토어마다 다시 읽기를 따로 꽂지 않는다(계약 CONTRACT-game-switch §5). GGL 글 · 다시 읽기와는 섞이지 않는다.
@MainActor
package final class GameBlockHook {
    private let blocks: @MainActor () -> GameBlocks
    private let onRefusal: @MainActor () -> Void
    private let onSwitchOff: @MainActor () -> Void

    package init(blocks: @escaping @MainActor () -> GameBlocks, onRefusal: @escaping @MainActor () -> Void = {},
                 onSwitchOff: @escaping @MainActor () -> Void = {}) {
        self.blocks = blocks
        self.onRefusal = onRefusal
        self.onSwitchOff = onSwitchOff
    }

    /// 이 게임이 같은 그룹 사람끼리 막혔을 때의 까닭 한 줄(이름 붙은 글 — 다시 읽기는 부르지 않는다). 받은 신청 카드가 쓴다.
    package func pairReason(_ game: String) -> String {
        blocks().pairReason(game)
    }

    /// 안내줄 글 하나를 지난다. `GameBlockText.blockedFallback`(= 스토어 글표가 `game_blocked` 에 주는 글)일 때만 이 게임의
    /// 까닭으로 바꾸고 다시 읽기를 부른다. 〔게임 스위치〕 `GameSwitchText.off`(= 글표가 `game_off` 에 주는 글)면 글은 그대로 ·
    /// 스위치 다시 읽기(`onSwitchOff`)를 부른다. 그 밖의 글은 그대로 돌려준다.
    package func resolve(_ text: String?, game: String) -> String? {
        if text == GameSwitchText.off {
            onSwitchOff()
            return text
        }
        guard text == GameBlockText.blockedFallback else { return text }
        onRefusal()
        return blocks().pairReason(game)
    }
}
