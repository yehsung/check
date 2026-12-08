import Foundation

// 그룹 게임 막기(계약 `.claude/group-game-limit-1207/CONTRACT-GGL.md` §3-3 · §4) — 기기 쪽 **자리**.
//
// 서버를 거치지 않는 판(박치기 축구 연습 · 컴퓨터 상대)은 기기가 `team_mine().blocked_games` 로 막는다. 그 칸은 서버 스위치
// `team_game_blocks_on` 이 켜졌을 때만 실려 온다(꺼지면 칸 자체가 없다 = 막힘 없음). 12-07 지금 이 가지에는 `team_mine` 의 그 칸을
// 읽는 코드가 아직 없다 — 그래서 **값을 넣으면 잠기는 함수**만 둔다(앱이 값을 넣는 배선은 그룹 게임 막기 갈래 몫):
//   `GroupGameBlock.reason(for:in:)` — 키가 막혔으면 한 줄 까닭, 아니면 nil.
// 까닭 글(세 기기 같은 글자): "○○ 그룹이 막아 둔 게임이에요" · 둘 이상이면 첫 이름 + " 외 N" · 운영자가 가린 이름(null)은 "그룹".

/// `team_mine().blocked_games` 한 줄.
package nonisolated struct GroupGameBlockRow: Decodable, Equatable, Sendable {
    package var key: String
    package var teamIds: [String]?
    package var teamNames: [String?]?

    package init(key: String, teamIds: [String]? = nil, teamNames: [String?]? = nil) {
        self.key = key
        self.teamIds = teamIds
        self.teamNames = teamNames
    }
}

package nonisolated enum GroupGameBlock {
    /// 박치기 축구 키(영문 고정 — 계약 GGL §2).
    package static let bumpSoccerKey = "bump_soccer"
    /// 이름을 가린 그룹(운영자 숨김)을 부르는 일반 말.
    package static let unnamedTeam = "그룹"

    /// 이 게임이 막혔으면 한 줄 까닭, 아니면 nil.
    /// - Parameters:
    ///   - rows: `team_mine().blocked_games`. nil = 칸이 없음(스위치 꺼짐 · 아직 모름) = 막힘 없음.
    package static func reason(for key: String, in rows: [GroupGameBlockRow]?) -> String? {
        guard let rows, let row = rows.first(where: { $0.key == key }) else { return nil }
        let names = (row.teamNames ?? []).map { name -> String in
            let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? unnamedTeam : trimmed
        }
        return reasonLine(teamNames: names.isEmpty ? Array(repeating: unnamedTeam, count: max(1, row.teamIds?.count ?? 1)) : names)
    }

    /// "○○ 그룹이 막아 둔 게임이에요" · 둘 이상이면 "○○ 외 N 그룹이 …". 이름이 없으면 "그룹이 막아 둔 게임이에요".
    package static func reasonLine(teamNames: [String]) -> String {
        guard let first = teamNames.first else { return "그룹이 막아 둔 게임이에요" }
        if first == unnamedTeam && teamNames.count == 1 { return "그룹이 막아 둔 게임이에요" }
        let head = teamNames.count > 1 ? "\(first) 외 \(teamNames.count - 1)" : first
        return "\(head) 그룹이 막아 둔 게임이에요"
    }
}
