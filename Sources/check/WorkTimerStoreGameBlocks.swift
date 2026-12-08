import CheckCore
import Foundation

// 〔GGL — 그룹 게임 잠그기〕 맥 세션의 막힘 한 값 + 언덕 드라이브 입구 판정(대표 #d_kYCWMB54nmSW — 언덕을 게임 잠그기와 같은 판:
// 맥 0.4.6 · 아이폰 1.0.25 · 안드로이드 판 14). 계약 `.claude/group-game-limit-1207/CONTRACT-GGL.md` §1 스위치 · §3-3 `blocked_games` ·
// §4-3 하던 판은 끊지 않음 · §5 거절 → `team_mine` 다시 읽기.
//
// ★ 맥 0.4.6 GGL 이 이 값을 그대로 쓰거나 바꿔도 됨. 언덕 갈래가 쓸 **가장 작은 한 값**만 먼저 뒀다 — 다른 게임 스토어의 고리 ·
//   다른 혼자 게임 넷 · 미션 줄 · 그룹 설정 칸은 이 파일이 하지 않는다(맥 묶는 담당 몫). 아이폰 `MobileSessionStore.gameBlocks` 와 같은 식.

extension WorkTimerStore {
    /// 내게 걸린 막힘 한 값(스위치 `features.team_game_blocks` ∧ `team_mine.blocked_games`). 로그아웃 · legacy · 꺼짐 · 옛 서버면 `.none`
    /// — 그러면 모든 입구가 지금과 같다.
    var gameBlocks: GameBlocks {
        guard session != nil else { return .none }
        return .of(switchOn: groupGates.teamGameBlocks, rows: groupState.list?.blockedGameRows)
    }

    /// 앱 조립 — 게임 스토어의 거절 고리(`game_blocked` → 내 그룹 이름 붙은 까닭 + 그룹 목록 다시 읽기). 지금은 언덕 1:1 하나가 쓴다.
    func makeGameBlockHook() -> GameBlockHook {
        GameBlockHook(blocks: { [weak self] in self?.gameBlocks ?? .none },
                      onRefusal: { [weak self] in self?.reloadGroupsAfterGameBlockRefusal() })
    }

    /// 서버가 `game_blocked` 로 거절했다 — 기존 그룹 목록 다시 읽기(`team_mine`)로 자물쇠를 맞춘다(§5).
    func reloadGroupsAfterGameBlockRefusal() {
        Task { @MainActor [weak self] in await self?.reloadGroups() }
    }

    /// 혼자 게임 → 막힘 키. **지금은 언덕만**(맥 0.4.6 GGL 이 나머지 넷을 더한다 — 그때까지 넷은 지금과 같다).
    static func soloGameBlockKey(_ kind: MiniGameKind) -> String? {
        switch kind {
        case .hill: return GameBlockKey.hill
        // 아잉 탱크는 아직 임시 자리(`miniGameBlockReason` · GroupGameBlockTank)를 읽는다 — 진짜 코어로 바꾸는 갈래가 여기를 잇는다(맥 0.4.6 합치기).
        case .tank: return nil
        case .timingBar, .flappy, .tetris, .crossy: return nil
        }
    }

    /// 혼자 게임 칸의 막힘 까닭(사이드바 칸 자물쇠 · 캔버스 잠금 카드). nil = 막힘 없음.
    func miniGameSoloLockReason(_ kind: MiniGameKind) -> String? {
        Self.soloGameBlockKey(kind).flatMap { gameBlocks.reason($0) }
    }

    /// 혼자 판 캔버스를 잠글까(순수) — 막혔고(까닭) **하던 판이 없을 때만**(§4-3: 진행 · 정지 · 그 판의 결과 카드는 그대로).
    nonisolated static func soloCanvasLock(reason: String?, roundOpen: Bool) -> String? {
        roundOpen ? nil : reason
    }

    /// 언덕 1:1 문(미니게임 사이드바 줄)의 자물쇠 까닭 — 막혔고 하던 판(`hillDuel.match`)이 없을 때만. 있으면 문은 열려 있다(§4-3).
    var hillDuelDoorLockReason: String? {
        guard let reason = gameBlocks.reason(GameBlockKey.hill) else { return nil }
        return hillDuel.match == nil ? reason : nil
    }
}
