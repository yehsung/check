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
        // 〔맥 0.4.6 GGL〕 나머지 혼자 게임 넷도 §2 키로 잠근다(테트리스 · 길건너는 1:1 과 한 키 — 계약 §2).
        case .timingBar: return GameBlockKey.timingBar
        case .flappy: return GameBlockKey.flappy
        case .tetris: return GameBlockKey.tetris
        case .crossy: return GameBlockKey.crossy
        }
    }

    /// 혼자 게임 칸의 막힘 까닭(사이드바 칸 자물쇠 · 캔버스 잠금 카드). nil = 막힘 없음.
    func miniGameSoloLockReason(_ kind: MiniGameKind) -> String? {
        Self.soloGameBlockKey(kind).flatMap { gameBlocks.reason($0) }
    }

    /// 〔GGL §7〕 일일 미션 줄의 자물쇠 까닭 — 서버가 `blocked` 로 준 줄만. 내 그룹 이름은 로컬 한 값에서(그룹을 아직 모르면 '내 그룹' 글).
    /// 막히지 않은 줄 · 막히기 전에 받은 줄은 nil(줄이 받음을 그린다).
    func dailyMissionLockReason(_ mission: DailyMissionStatus.Mission) -> String? {
        guard mission.blocked, !mission.row.claimed else { return nil }
        return gameBlocks.reason(mission.game) ?? GameBlockText.blockedFallback
    }

    /// 〔GGL §6-2〕 미니게임 순위의 [그룹] 판이 고른 그룹(= 지금 그룹)이 막은 게임이면 판 대신 그릴 한 줄. 맥은 순위에 게임 메뉴가 없고
    /// 사이드바가 고른 게임의 판을 그리므로, 안드로이드 · 아이폰의 '메뉴에서 뺌'을 '그 게임의 그룹 판을 그리지 않음'으로 옮긴다.
    /// 모두 막았으면 '이 그룹은 모든 게임을 막아 두어 순위가 없어요', 이 게임만이면 그 그룹의 까닭 글. [전체] 판 · 꺼짐 · 막지 않은 그룹은 nil.
    var miniGameGroupBoardBlockedLine: String? {
        guard groupGates.teamGameBlocks, showsRankScopePicker, rankScope == .group, let group = selectedGroup,
              let key = Self.soloGameBlockKey(miniGameKind) else { return nil }
        let keys = GameBlockKey.normalized(group.gameBlocks?.keys)
        if keys == [GameBlockKey.all] { return GameBlockText.rankingAllBlocked }
        return keys.contains(key) ? GameBlockText.reason(teamNames: [group.name]) : nil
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

// MARK: - 맥 0.4.6 GGL — 1:1 문 · 혼자 게임 · 조립 (12-08)
//
// 계약 §4-3 '하던 판은 끝까지': 그 게임에 하던 판(사람 판 · 서버가 말한 진행 판 id · 컴퓨터 상대 판 · 앉은 방 · 연습판)이 있으면 문을 열어 둔다 —
// 판이 끝나 로비로 오면 그때 자물쇠가 선다. 판정은 아이폰 1.0.25 `GamesStore.hasOngoingPlay` 와 같은 재료(같은 CheckCore 스토어)를 읽는다.
// 받은 신청 · 초대 배너는 미리 막지 않는다 — 수락하면 서버가 `game_blocked` 로 거절하고 고리가 까닭으로 바꾼다(안드로이드 '판단한 곳' 4).

extension MiniGameDuelDoor {
    /// 계약 §2 게임 키(빠짐없는 switch — 문이 늘면 여기가 컴파일로 막는다).
    var gameBlockKey: String {
        switch self {
        case .gomoku: GameBlockKey.gomoku
        case .chess: GameBlockKey.chess
        case .tetris: GameBlockKey.tetris
        case .rummy: GameBlockKey.rummy
        case .reversi: GameBlockKey.reversi
        case .mahjong: GameBlockKey.mahjong
        case .crossyDuel: GameBlockKey.crossy
        case .alkkagi: GameBlockKey.alkkagi
        case .yut: GameBlockKey.yut
        case .tug: GameBlockKey.tug
        case .hillDuel: GameBlockKey.hill
        case .bumpSoccer: GameBlockKey.bumpSoccer
        }
    }
}

extension WorkTimerStore {
    /// 1:1 문 하나의 막힘 까닭(하던 판이 있으면 nil). 사이드바 줄 · 문 함수가 이 한 곳을 읽는다.
    func duelDoorLockReason(_ door: MiniGameDuelDoor) -> String? {
        switch door {
        case .hillDuel: return hillDuelDoorLockReason
        case .bumpSoccer: return bumpSoccerDoorLockReason
        default:
            guard let reason = gameBlocks.reason(door.gameBlockKey) else { return nil }
            return duelHasOngoingPlay(door) ? nil : reason
        }
    }

    /// 그 게임에 하던 판이 있나(§4-3 — 컴퓨터 상대 · 연습 · 방 자리까지).
    func duelHasOngoingPlay(_ door: MiniGameDuelDoor) -> Bool {
        switch door {
        case .gomoku:
            if let match = gomoku.match, !match.isFinished { return true }
            return gomoku.activeMatchID != nil || gomoku.aiGame != nil
        case .chess:
            if let match = chess.match, !match.isFinished { return true }
            return chess.activeMatchID != nil || chess.aiGame != nil
        case .tetris:
            if let match = tetris.match, !match.isFinished { return true }
            return tetris.activeMatchID != nil
        case .rummy:
            // 들고 있는 판이 있으면 그 판으로(로비의 진행 판 id 는 낡을 수 있다) — 끝났거나 내가 기권했으면 자리가 없다(아이폰 `hasLiveRummyMatch`).
            if let match = rummy.match, match.id == rummy.activeMatchID || rummy.activeMatchID == nil {
                guard RummyStore.isUnsettled(match.status) else { return false }
                return match.status != .active || RummyExitPolicy.mySeat(rummy)?.state != .forfeit
            }
            return rummy.activeMatchID != nil
        case .reversi:
            if let match = reversi.match, !match.isFinished { return true }
            return reversi.activeMatchID != nil || reversi.isAIMatch
        case .mahjong:
            if mahjong.practice != nil { return true }
            if let header = mahjong.match?.match, mahjong.match?.mySeat != nil || header.matchStatus == .forming {
                return header.matchStatus == .forming || header.matchStatus == .active
            }
            return mahjong.lobbyRoom != nil
        case .crossyDuel:
            if crossyDuel.activeMatchID != nil { return true }
            return crossyDuel.match.map { !$0.isFinished } ?? false
        case .alkkagi:
            return alkkagi.state.map { $0.phase != .finished } ?? false
        case .yut:
            if yut.practice != nil { return true }
            if let match = yut.match, !match.isFinished, !match.isClosedRoom, match.mySeat != nil || match.isForming { return true }
            guard let me = yut.lobby?.me else { return false }
            return me.activeMatchId != nil || me.room != nil
        case .tug:
            if let match = tug.match, !match.isFinished { return true }
            return tug.lobby?.me?.activeMatchId != nil
        case .hillDuel: return hillDuel.match != nil
        case .bumpSoccer: return bumpSoccerDuel.match != nil
        }
    }

    /// 앱 조립 — 고리가 없던 열 스토어에 같은 고리를 단다(대기방 · 언덕 · 박치기 축구는 attach 자리에서 따로 단다).
    /// 고리가 있어야 `game_blocked` 가 내 그룹 이름 붙은 까닭으로 바뀌고 그룹 목록을 다시 읽으며, 컴퓨터 상대 · 연습판 시작이 막힌다(`localBlock`).
    func installGameBlockHooks() {
        gomoku.gameBlockHook = makeGameBlockHook()
        chess.gameBlockHook = makeGameBlockHook()
        tetris.gameBlockHook = makeGameBlockHook()
        rummy.gameBlockHook = makeGameBlockHook()
        reversi.gameBlockHook = makeGameBlockHook()
        mahjong.gameBlockHook = makeGameBlockHook()
        crossyDuel.gameBlockHook = makeGameBlockHook()
        alkkagi.gameBlockHook = makeGameBlockHook()
        yut.gameBlockHook = makeGameBlockHook()
        tug.gameBlockHook = makeGameBlockHook()
    }

    /// 미니게임 창을 열 때 `team_mine` 을 다시 읽는다(§5 — 30초에 한 번 · 스위치가 켜졌을 때만). 거절을 받은 때는 고리가 곧바로 다시 읽는다.
    func refreshGameBlocksIfStale(now: Date = Date()) {
        guard session != nil, groupGates.teamGameBlocks else { return }
        if let last = gameBlocksReadAt, now.timeIntervalSince(last) < Self.gameBlocksReadSeconds { return }
        gameBlocksReadAt = now
        Task { @MainActor [weak self] in await self?.reloadGroups() }
    }

    static let gameBlocksReadSeconds: TimeInterval = 30
}
