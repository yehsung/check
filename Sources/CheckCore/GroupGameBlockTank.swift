import Foundation

// 그룹 게임 막기 — 아잉 탱크 몫(설계서 v0.2 §4 · `.claude/minigames-1206/GROUP-GAME-BLOCK.md`).
//
// `GroupGameBlock.swift` 는 박치기 축구 갈래(`feat/bump-soccer-mac-1206`)의 파일을 **글자 하나 안 바꾸고** 옮겨 왔다 — 두 갈래가
// 합쳐질 때 같은 파일이 겹쳐도 충돌이 없게. 탱크가 더하는 것은 이 파일에만 둔다.
//
// 12-07 지금 맥에는 `team_mine().blocked_games` 를 읽는 코드가 없다(그룹 게임 막기 갈래 몫). 그래서 스토어의 칸
// `miniGameBlockedGames` 는 시험 · 렌더만 채우고, 앱이 값을 넣는 배선이 오면 그 칸 하나만 채우면 사이드바 자물쇠 · 시작 카드
// 까닭 한 줄 · 시작 막기가 함께 선다(`MiniGameKind.groupBlockKey` → `GroupGameBlock.reason(for:in:)`).

extension GroupGameBlock {
    /// 아잉 탱크 키(영문 고정 — 계약 GGL §2 · 서버 `team_game_block_keys()` 의 'tank').
    package static let tankKey = "tank"
    /// 자물쇠 칸의 보이스오버 꼬리('아잉 탱크 — 그룹이 막아 둔 게임').
    package static let lockedAccessibility = "그룹이 막아 둔 게임"
}

extension MiniGameKind {
    /// 그룹이 막을 수 있는 게임이면 그 키. 앞의 넷(타이밍 바 · 플래피 · 테트리스 · 길건너)은 그룹 막기 대상이 아니다
    /// (서버 `team_game_block_keys()` 에 없다 — 키가 없는 게임은 막힐 수 없다).
    package var groupBlockKey: String? {
        switch self {
        case .tank: GroupGameBlock.tankKey
        // 언덕 드라이브는 이 임시 자리가 아니라 진짜 GGL 코어(`WorkTimerStore.soloGameBlockKey` → `GameBlockKey.hill`)가 맡는다(맥 0.4.6 합치기).
        case .hill: nil
        case .timingBar, .flappy, .tetris, .crossy: nil
        }
    }

    /// 이 게임이 막혔으면 한 줄 까닭(`rows` = `team_mine().blocked_games`, nil = 칸 없음 = 막힘 없음).
    package func groupBlockReason(in rows: [GroupGameBlockRow]?) -> String? {
        guard let key = groupBlockKey else { return nil }
        return GroupGameBlock.reason(for: key, in: rows)
    }
}
