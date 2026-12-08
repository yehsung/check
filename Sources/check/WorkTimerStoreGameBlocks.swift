import CheckCore
import Foundation

// 〔GGL — 그룹 게임 잠그기〕 맥 세션의 막힘 한 값 + 언덕 드라이브 입구 판정(대표 #d_kYCWMB54nmSW — 언덕을 게임 잠그기와 같은 판:
// 맥 0.4.6 · 아이폰 1.0.25 · 안드로이드 판 14). 계약 `.claude/group-game-limit-1207/CONTRACT-GGL.md` §1 스위치 · §3-3 `blocked_games` ·
// §4-3 하던 판은 끊지 않음 · §5 거절 → `team_mine` 다시 읽기.
//
// ★ 맥 0.4.6 GGL 이 이 값을 그대로 쓰거나 바꿔도 됨. 언덕 갈래가 쓸 **가장 작은 한 값**만 먼저 뒀다 — 다른 게임 스토어의 고리 ·
//   다른 혼자 게임 넷 · 미션 줄 · 그룹 설정 칸은 이 파일이 하지 않는다(맥 묶는 담당 몫). 아이폰 `MobileSessionStore.gameBlocks` 와 같은 식.
// 박치기 축구(연습 · 1:1) · 아잉 탱크(혼자)도 이 한 값을 읽는다(대표 #d_ln8ChyZNC6hy — 임시 자리 GroupGameBlock · GroupGameBlockTank 를 걷고).

extension WorkTimerStore {
    /// 내게 걸린 막힘 한 값(스위치 `features.team_game_blocks` ∧ `team_mine.blocked_games`). 로그아웃 · legacy · 꺼짐 · 옛 서버면 `.none`
    /// — 그러면 모든 입구가 지금과 같다.
    var gameBlocks: GameBlocks {
        guard session != nil else { return .none }
        return .of(switchOn: groupGates.teamGameBlocks, rows: groupState.list?.blockedGameRows)
    }

    /// 앱 조립 — 게임 스토어의 거절 고리(`game_blocked` → 내 그룹 이름 붙은 까닭 + 그룹 목록 다시 읽기). 언덕 1:1 · 박치기 축구 1:1 ·
    /// 대기방(`duelRooms` — 게임마다 그 키로 푼다)이 쓴다.
    func makeGameBlockHook() -> GameBlockHook {
        GameBlockHook(blocks: { [weak self] in self?.gameBlocks ?? .none },
                      onRefusal: { [weak self] in self?.reloadGroupsAfterGameBlockRefusal() })
    }

    /// 서버가 `game_blocked` 로 거절했다 — 기존 그룹 목록 다시 읽기(`team_mine`)로 자물쇠를 맞춘다(§5).
    func reloadGroupsAfterGameBlockRefusal() {
        Task { @MainActor [weak self] in await self?.reloadGroups() }
    }

    /// 혼자 게임 → 막힘 키. **언덕 · 탱크**(맥 0.4.6 GGL 이 나머지 넷을 더한다 — 그때까지 넷은 지금과 같다).
    static func soloGameBlockKey(_ kind: MiniGameKind) -> String? {
        switch kind {
        case .hill: return GameBlockKey.hill
        // 아잉 탱크(혼자 — 대표 #d_ln8ChyZNC6hy). 서버를 거치는 판이라 시작 때 서버도 막는다(`minigame_start_round` → game_blocked) —
        // 앱은 시작 카드 자물쇠 + 까닭 · 시작 안 함(TankScreen `blocked`) · 하던 판은 그대로(§4-3).
        case .tank: return GameBlockKey.tank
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

    /// 아잉 박치기 축구 문(미니게임 사이드바 줄 — 연습 · 1:1 이 함께 사는 창)의 자물쇠 까닭 — 막혔고 하던 1:1 판(`bumpSoccerDuel.match`)이
    /// 없을 때만. 있으면 문은 열려 있다(§4-3). 연습 판은 그 창 안에서만 돌므로(창이 떠 있으면 사이드바를 거치지 않는다) 여기서 따로 보지 않는다.
    var bumpSoccerDoorLockReason: String? {
        guard let reason = gameBlocks.reason(GameBlockKey.bumpSoccer) else { return nil }
        return bumpSoccerDuel.match == nil ? reason : nil
    }

    /// 받은 박치기 축구 신청(팝오버 띠 · 로비 카드)의 까닭 — 수락이 `game_blocked` 로 거절됐거나(코어 `inviteBlockReason`) 내 그룹이
    /// 박치기 축구를 막았으면 한 줄, 아니면 nil(지금과 같다). 있으면 [수락]을 빼고 [거절]만(§4-3).
    func bumpSoccerInviteBlockReason(_ matchID: String) -> String? {
        bumpSoccerDuel.inviteBlockReason(matchID) ?? gameBlocks.reason(GameBlockKey.bumpSoccer)
    }

    /// 언덕 1:1 문(미니게임 사이드바 줄)의 자물쇠 까닭 — 막혔고 하던 판(`hillDuel.match`)이 없을 때만. 있으면 문은 열려 있다(§4-3).
    var hillDuelDoorLockReason: String? {
        guard let reason = gameBlocks.reason(GameBlockKey.hill) else { return nil }
        return hillDuel.match == nil ? reason : nil
    }
}
