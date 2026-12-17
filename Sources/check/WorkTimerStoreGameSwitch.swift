import CheckCore
import Foundation

// 〔게임 스위치 · 맥 12-12〕 서버 표 `public.game_off` 에 줄이 있으면 그 게임은 꺼짐(기본 = 모두 켜짐).
// 근거: 대표 글 "그리고 앞으로 게임 출시할때 언제든 게임 막을 수 있게 해놓자." · 상시 규칙 #r_YBPkONiO6CrC
// ("게임을 낼 때는 서버에서 언제든 그 게임을 막을 수 있게(세 기기 모두) 해 두고 낸다").
// 계약 `.claude/game-switch-1212/CONTRACT-game-switch.md` · 맥 할 일 `devices/TODO-mac.md` · 공용 코어 `CheckCore/GameSwitches.swift`.
//
// 0.4.6.1 의 '세 게임 숨김'(코드에 박은 집합)을 이것으로 바꿨다 — 서버에서 켜면 새 판 없이 다시 보인다.
//
// 이 파일이 지키는 것:
//  ① 키는 칸마다 따로다(`MiniGameKind.switchKey` · `MiniGameDuelDoor.switchKey`). 그룹 잠그기 키(`GameBlockKey`)를 쓰지 않는다 —
//     1:1 테트리스 · 길건너 · 언덕이 혼자 하기와 같은 글자라 1:1 만 껐는데 혼자 칸까지 숨는다.
//  ② 꺼진 칸 · 문은 **통째로 숨긴다**(회색 · 자물쇠 · '쉬는 중' 글 없음 — 상시 규칙 #r_eoxzJhKTCAvx). 단 **내 판이 흐르는 동안은 남긴다**
//     (계약 §5 '하던 판은 끝까지' — 판 창으로 돌아갈 길). 판이 끝나면 사라진다.
//  ③ 받은 신청 · 배너 · 말풍선 · 메뉴바 점은 코어 스토어 깃발(`isSwitchedOff` → `isHiddenBySwitch`)이 비운다 — 앱은 값을 넣기만 한다.
//  ④ 고른 게임이 꺼지면 판이 안 돌 때 켜진 게임으로 옮긴다. **저장값은 덮지 않는다**(다시 켜면 그 게임으로 돌아온다).
//  ⑤ 윷 · 줄 내림(`MiniGameDuelDoor.hiddenFromSidebar`)과 합치지 않는다 — 내림은 '없는 게임', 스위치는 '잠깐 쉬는 게임'.

extension MiniGameDuelDoor {
    /// 같이 하기 문의 스위치 키(계약 §2 — 문 하나 = 키 하나). 그룹용 `gameBlockKey` 와 따로다(테트리스 → `tetris_duel` 등).
    var switchKey: GameSwitchKey {
        switch self {
        case .gomoku: .gomoku
        case .chess: .chess
        case .tetris: .tetrisDuel
        case .rummy: .rummy
        case .reversi: .reversi
        case .mahjong: .mahjong
        case .crossyDuel: .crossyDuel
        case .alkkagi: .alkkagi
        case .yut: .yut
        case .tug: .tug
        case .hillDuel: .hillDuel
        case .bumpSoccer: .bumpSoccer
        case .tankDuel: .tankDuel
        }
    }
}

extension WorkTimerStore {
    /// 클라 게이트 박자에서 스위치를 읽는 간격(5분 — 계약 §3 ①). 앞으로 올 때 · 게임 창 열 때 · `game_off` 는 따로 읽는다.
    static let gameSwitchReadInterval: TimeInterval = 5 * 60

    /// 앱 조립 — 처음 값(지난번 읽은 값 · 없으면 모두 켜짐)을 게임 스토어 깃발에 넣고, 값이 바뀔 때마다 다시 맞춘다.
    /// 코어 `onChange` 는 **값이 바뀔 때만** 부르므로 처음 값은 여기서 한 번 직접 넣는다.
    func installGameSwitches() {
        applyGameSwitchFlags(gameSwitches.off)
        gameSwitches.onChange = { [weak self] off in
            self?.applyGameSwitchFlags(off)
            self?.reconcileMiniGameSwitchSelection()
        }
    }

    /// 꺼진 값을 열두 게임 스토어 · 대기방에 넣는다. 같은 값이면 쓰지 않는다(관찰자가 같은 값으로 다시 그리지 않게).
    func applyGameSwitchFlags(_ off: Set<GameSwitchKey>) {
        func set(_ current: Bool, _ key: GameSwitchKey, _ write: (Bool) -> Void) {
            let next = off.contains(key)
            if current != next { write(next) }
        }
        set(gomoku.isSwitchedOff, .gomoku) { gomoku.isSwitchedOff = $0 }
        set(chess.isSwitchedOff, .chess) { chess.isSwitchedOff = $0 }
        set(tetris.isSwitchedOff, .tetrisDuel) { tetris.isSwitchedOff = $0 }
        set(rummy.isSwitchedOff, .rummy) { rummy.isSwitchedOff = $0 }
        set(reversi.isSwitchedOff, .reversi) { reversi.isSwitchedOff = $0 }
        set(mahjong.isSwitchedOff, .mahjong) { mahjong.isSwitchedOff = $0 }
        set(crossyDuel.isSwitchedOff, .crossyDuel) { crossyDuel.isSwitchedOff = $0 }
        set(alkkagi.isSwitchedOff, .alkkagi) { alkkagi.isSwitchedOff = $0 }
        set(yut.isSwitchedOff, .yut) { yut.isSwitchedOff = $0 }
        set(tug.isSwitchedOff, .tug) { tug.isSwitchedOff = $0 }
        set(hillDuel.isSwitchedOff, .hillDuel) { hillDuel.isSwitchedOff = $0 }
        set(bumpSoccerDuel.isSwitchedOff, .bumpSoccer) { bumpSoccerDuel.isSwitchedOff = $0 }
        set(tankDuel.isSwitchedOff, .tankDuel) { tankDuel.isSwitchedOff = $0 }
        let rooms = Set(DuelRoomGame.allCases.filter { off.contains($0.switchKey) })
        if duelRooms.switchedOffGames != rooms { duelRooms.switchedOffGames = rooms }
    }

    /// 스위치를 읽는다(앱 켤 때 · 5분 박자 · 게임 창 열 때는 60초 스로틀, `game_off` 를 받았을 때는 `force`).
    /// 그리기는 기다리지 않는다 — 지난 값으로 먼저 그리고 받으면 다시 그린다.
    func refreshGameSwitches(force: Bool = false) {
        Task { @MainActor [weak self] in await self?.gameSwitches.refresh(force: force) }
    }

    /// 이 혼자 게임이 지금 꺼졌는가.
    func isMiniGameSwitchedOff(_ kind: MiniGameKind) -> Bool { gameSwitches.isOff(kind.switchKey) }

    /// 사이드바 혼자 하기 칸 — 꺼진 게임은 뺀다. 단 지금 판이 도는 그 게임은 남긴다(②).
    func visibleMiniGameKinds(isPlaying: Bool) -> [MiniGameKind] {
        MiniGameKind.macCases.filter { !isMiniGameSwitchedOff($0) || (isPlaying && $0 == miniGameKind) }
    }

    /// 사이드바에서 뺄 같이 하기 문 — 꺼짐 ∧ 내 판이 흐르지 않음(스토어 `isHiddenBySwitch`).
    /// 박치기 축구 연습은 창 안에서만 돌고, 그 창이 떠 있는 동안 이 창은 내려가 있다 — 판 중 문은 1:1 판만 보면 된다.
    var switchHiddenDuelDoors: Set<MiniGameDuelDoor> {
        Set(MiniGameDuelDoor.allCases.filter(duelDoorHiddenBySwitch))
    }

    func duelDoorHiddenBySwitch(_ door: MiniGameDuelDoor) -> Bool {
        switch door {
        case .gomoku: gomoku.isHiddenBySwitch
        case .chess: chess.isHiddenBySwitch
        case .tetris: tetris.isHiddenBySwitch
        case .rummy: rummy.isHiddenBySwitch
        case .reversi: reversi.isHiddenBySwitch
        case .mahjong: mahjong.isHiddenBySwitch
        case .crossyDuel: crossyDuel.isHiddenBySwitch
        case .alkkagi: alkkagi.isHiddenBySwitch
        case .yut: yut.isHiddenBySwitch
        case .tug: tug.isHiddenBySwitch
        case .hillDuel: hillDuel.isHiddenBySwitch
        case .bumpSoccer: bumpSoccerDuel.isHiddenBySwitch
        case .tankDuel: tankDuel.isHiddenBySwitch
        }
    }

    /// 앱이 켜질 때 고른 게임 — 지난번 고른 게임이 꺼져 있으면 켜진 첫 게임(④ 저장값은 그대로).
    static func initialMiniGameKind(stored: MiniGameKind, off: Set<GameSwitchKey>) -> MiniGameKind {
        if !off.contains(stored.switchKey) { return stored }
        return MiniGameKind.macCases.first { !off.contains($0.switchKey) } ?? stored
    }

    /// 고른 게임을 스위치에 맞춘다(값이 바뀐 뒤 · 판이 끝난 뒤). 판이 도는 동안은 손대지 않는다(하던 판은 끝까지).
    /// 사람이 고른 게임(저장값)이 다시 켜졌으면 그리로 돌아가고, 지금 게임이 꺼졌으면 켜진 첫 게임으로 옮긴다 — **저장값은 덮지 않는다**.
    func reconcileMiniGameSwitchSelection() {
        if let round = miniGameLiveRound, !round.settled { return }
        let stored = MiniGameKind(rawValue: defaults.string(forKey: Self.miniGameKindKey) ?? "") ?? .timingBar
        let target: MiniGameKind
        if !isMiniGameSwitchedOff(stored) {
            target = stored
        } else if !isMiniGameSwitchedOff(miniGameKind) {
            target = miniGameKind
        } else {
            target = MiniGameKind.macCases.first { !isMiniGameSwitchedOff($0) } ?? miniGameKind
        }
        guard target != miniGameKind else { return }
        // 고르기와 같은 길(판 접기 · 토큰 · 순위 다시 받기)을 지나되, 사람의 선택(저장값)은 되돌려 둔다.
        let saved = defaults.string(forKey: Self.miniGameKindKey)
        selectMiniGame(target)
        if let saved { defaults.set(saved, forKey: Self.miniGameKindKey) } else { defaults.removeObject(forKey: Self.miniGameKindKey) }
    }

    /// 혼자 판 시작이 `game_off` 였다 — 백오프하지 않는다(옛 판은 30분 동안 30초마다 다시 청했다 · 계약 OLD-APPS §2).
    /// 그 게임의 **토큰 기다리는 인편만** 지우고(토큰 든 인편은 남김 — 제출은 꺼져도 받는다), 안내 한 줄 + 스위치를 바로 다시 읽는다.
    func handleMiniGameStartSwitchedOff(kind: MiniGameKind) {
        loadMiniGamePendingSubmitsIfNeeded()
        if miniGamePendingSubmits.removeTokenWaits(for: kind) > 0 {
            persistMiniGamePendingSubmits()
            scheduleMiniGamePendingRetry()
        }
        if kind == miniGameKind { miniGameSubmitNotice = GameSwitchText.off }
        refreshGameSwitches(force: true)
    }
}
