import CheckCore
import CheckMobileShared
import Foundation

// 게임 끄고 켜기 스위치 — 아이폰 몫(1.0.26). 서버 표 `public.game_off` 에 줄이 있으면 그 게임은 꺼짐(기본 = 모두 켜짐).
// 근거: 대표 글 #1750DF1B "그리고 앞으로 게임 출시할때 언제든 게임 막을 수 있게 해놓자." · 상시 규칙 #r_YBPkONiO6CrC
// ("게임을 낼 때는 서버에서 언제든 그 게임을 막을 수 있게(세 기기 모두) 해 두고 낸다").
// 계약: `.claude/game-switch-1212/CONTRACT-game-switch.md` · 아이폰 할 일 `devices/TODO-iphone.md` · 공용 코어 `CheckCore/GameSwitches.swift`.
//
// 이 파일이 지키는 것(`#if os(iOS)` 밖 — 맥 `swift test` 가 잰다. 저장소 메모 '폰 뷰는 맥 스위트가 못 본다'):
//  ① 칸 키 = 칸 id 의 `.duel` → `_duel`, 나머지는 id 그대로(`GamesHubEntry.switchKey`). **`blockKey` 를 쓰지 마라** — 1:1 테트리스 · 길건너 ·
//     언덕의 그룹 잠그기 키가 혼자 하기와 같은 글자라, 1:1 테트리스만 껐는데 혼자 테트리스까지 숨는다(`GamesTakedown.hides` 도 같은 함정).
//  ② 꺼진 칸은 **통째로 숨긴다**(회색 · 자물쇠 · '쉬는 중' 글 없음 — 상시 규칙 #r_eoxzJhKTCAvx '꼭 필요한 것만'). 단 **내 판이 흐르는 동안은 남긴다**
//     (계약 §5 '하던 판은 끝까지' — 판 화면을 떠난 사람이 돌아갈 입구). 판이 끝나고 허브로 오면 그때 사라진다.
//  ③ 박치기 축구 칸은 '연습은 늘 보임'으로 짜여 있지만(`showsBumpSoccerCard`) 스위치가 이긴다 — `bump_soccer` 가 꺼지면 연습까지 숨긴다(연습 중 제외).
//  ④ `GamesTakedown`(윷 · 줄 내림)과 **합치지 않는다** — 내림은 '없는 게임'(판 · 초인종도 끊음), 스위치는 '잠깐 쉬는 게임'(판 · 신호 · 바쁨 판정은 산다).
//  ⑤ 받은 신청 · 탭 배지 · 대기방 줄은 코어 스토어 깃발(`isSwitchedOff` → `isHiddenBySwitch`)이 비운다 — 앱은 값을 넣기만 한다(`apply`).

extension GamesHubEntry {
    /// 이 칸의 스위치 키(계약 §2 — 칸 하나 = 키 하나). 모르는 칸이면 nil(숨기지 않는다).
    package var switchKey: GameSwitchKey? { GamesSwitchRules.key(tileID: id) }
}

package enum GamesSwitchRules {
    /// 칸 id → 스위치 키. `.duel` → `_duel`(tetris.duel → tetris_duel · crossy.duel → crossy_duel · hill.duel → hill_duel), 나머지는 그대로.
    /// 단 혼자 언덕 칸 `hill` 은 `hill_stunt`(12-19 묘기 코스 — `MiniGameKind.hill.switchKey`).
    package static func key(tileID id: String) -> GameSwitchKey? {
        if id == MiniGameKind.hill.rawValue { return MiniGameKind.hill.switchKey }
        return GameSwitchKey(rawValue: id.replacingOccurrences(of: ".duel", with: "_duel"))
    }

    /// 링크 · 알림의 대결 게임 → 스위치 키(테트리스 링크 글자 `tetris` 는 1:1 이다 — `tetris_duel`).
    package static func key(_ game: AingRoute.DuelGame) -> GameSwitchKey {
        switch game {
        case .chess: .chess
        case .tetris: .tetrisDuel
        case .reversi: .reversi
        case .crossy: .crossyDuel
        case .alkkagi: .alkkagi
        case .rummy: .rummy
        case .mahjong: .mahjong
        }
    }

    /// 링크의 혼자 게임(`aingcheck://games/<game>`) → 스위치 키.
    package static func key(_ game: AingRoute.MiniGame) -> GameSwitchKey {
        switch game {
        case .timing: .timingBar
        case .flappy: .flappy
        case .tetris: .tetris
        case .crossy: .crossy
        case .hill: MiniGameKind.hill.switchKey
        case .tank: .tank
        }
    }

    /// 대결 신청 알림 → 그 게임 키(신청 알림이 아니면 nil).
    package static func key(_ content: PushPayload.Content) -> GameSwitchKey? {
        switch content {
        case .gomokuInvite: .gomoku
        case .duelInvite(let game, _): key(game)
        default: nil
        }
    }

    /// 혼자 게임 시작 · 결과 카드의 아래 줄(v2 — 모바일 디자인 12-12 · 안드로이드와 같게). 켜짐 = 그 게임 글('화면을 탭해서 시작' · '톡 해서 다시') + 손가락,
    /// 꺼짐 = 같은 자리에 안내 한 줄(손가락 없음). 판 시작 거절일 때만이 아니라 꺼진 동안 늘 — 머리 줄 빨간 안내는 쓰지 않는다(같은 말을 두 번 하지 않기).
    package static func cardActionLine(_ action: String, newRoundsOff: Bool) -> (text: String, showsTapHint: Bool) {
        newRoundsOff ? (GameSwitchText.off, false) : (action, true)
    }

    /// 칸을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(머리말 ②).
    package static func hidesTile(off: Bool, holdsActivity: Bool) -> Bool { off && !holdsActivity }

    /// 꺼진 값을 열두 게임 스토어 · 대기방에 넣는다(앱 조립 — 처음 한 번 + `GameSwitchStore.onChange`). 같은 값이면 쓰지 않는다
    /// (관찰자가 같은 값으로 다시 그리지 않게). 이 깃발이 받은 신청 카드 · 배너 · 탭 배지 · 대기방 줄을 비운다(코어 `isHiddenBySwitch`).
    @MainActor
    package static func apply(_ off: Set<GameSwitchKey>, to context: MobileContext) {
        func set(_ current: Bool, _ key: GameSwitchKey, _ write: (Bool) -> Void) {
            let next = off.contains(key)
            if current != next { write(next) }
        }
        set(context.gomoku.isSwitchedOff, .gomoku) { context.gomoku.isSwitchedOff = $0 }
        set(context.chess.isSwitchedOff, .chess) { context.chess.isSwitchedOff = $0 }
        set(context.tetris.isSwitchedOff, .tetrisDuel) { context.tetris.isSwitchedOff = $0 }
        set(context.reversi.isSwitchedOff, .reversi) { context.reversi.isSwitchedOff = $0 }
        set(context.crossyDuel.isSwitchedOff, .crossyDuel) { context.crossyDuel.isSwitchedOff = $0 }
        set(context.alkkagi.isSwitchedOff, .alkkagi) { context.alkkagi.isSwitchedOff = $0 }
        set(context.hillDuel.isSwitchedOff, .hillDuel) { context.hillDuel.isSwitchedOff = $0 }
        set(context.bumpSoccer.isSwitchedOff, .bumpSoccer) { context.bumpSoccer.isSwitchedOff = $0 }
        set(context.tankDuel.isSwitchedOff, .tankDuel) { context.tankDuel.isSwitchedOff = $0 }
        set(context.rummy.isSwitchedOff, .rummy) { context.rummy.isSwitchedOff = $0 }
        set(context.mahjong.isSwitchedOff, .mahjong) { context.mahjong.isSwitchedOff = $0 }
        set(context.yut.isSwitchedOff, .yut) { context.yut.isSwitchedOff = $0 }
        set(context.tug.isSwitchedOff, .tug) { context.tug.isSwitchedOff = $0 }
        let rooms = Set(DuelRoomGame.allCases.filter { off.contains($0.switchKey) })
        if context.duelRooms.switchedOffGames != rooms { context.duelRooms.switchedOffGames = rooms }
    }
}

extension GamesStore {
    /// 서버가 지금 끈 게임(앱에 하나).
    package var gameSwitches: GameSwitchStore { context.gameSwitches }

    /// 이 게임이 지금 꺼졌는가(판 중이어도 참 — '다시' 단추 · 새 판 문이 읽는다).
    package func isSwitchedOff(_ key: GameSwitchKey) -> Bool { gameSwitches.isOff(key) }

    /// 스위치를 읽는다(평소 60초 스로틀 · `force` 는 바로 — 당겨서 새로고침). 못 읽으면 값 유지(코어).
    package func refreshGameSwitches(force: Bool = false) {
        let switches = gameSwitches
        Task { @MainActor in await switches.refresh(force: force) }
    }

    /// 이 칸을 스위치가 숨기는가(머리말 ② ③).
    package func switchHidesTile(_ tile: PhoneHubTile) -> Bool {
        guard let key = tile.entry.switchKey else { return false }
        return GamesSwitchRules.hidesTile(off: gameSwitches.isOff(key), holdsActivity: switchHoldsActivity(tile))
    }

    /// 이 칸의 게임에서 **내 판이 흐르는가** — 칸 사실(`facts.mine` — 다른 기기 판 포함)이나 코어 스토어의 '흐름'
    /// (`isHiddenBySwitch` 가 거짓 = 꺼졌어도 판이 흐른다 — 컴퓨터 상대 · 모으는 방 포함) 중 하나라도 참이면 남긴다.
    private func switchHoldsActivity(_ tile: PhoneHubTile) -> Bool {
        if tile.facts.mine { return true }
        switch tile.destination {
        case .miniGame(let kind):
            // 혼자 판: 이 게임 판이 화면에서 돌고 있다(허브는 그 뒤에 서 있다 — 판이 끝나고 돌아오면 사라진다).
            guard let controller = miniGames.controller, controller.kind == kind else { return false }
            return controller.isPlaying
        case .gomoku: return !context.gomoku.isHiddenBySwitch
        case .chess: return !context.chess.isHiddenBySwitch
        case .tetrisDuel: return !context.tetris.isHiddenBySwitch
        case .reversi: return !context.reversi.isHiddenBySwitch
        case .crossyDuel: return !context.crossyDuel.isHiddenBySwitch
        case .alkkagi: return !context.alkkagi.isHiddenBySwitch
        case .hillDuel: return !context.hillDuel.isHiddenBySwitch
        case .bumpSoccer: return soccerPractice.isActive || !context.bumpSoccer.isHiddenBySwitch
        case .tankDuel: return !context.tankDuel.isHiddenBySwitch
        case .rummy: return !context.rummy.isHiddenBySwitch
        case .mahjong: return !context.mahjong.isHiddenBySwitch
        case .yut: return !context.yut.isHiddenBySwitch
        case .tug: return !context.tug.isHiddenBySwitch
        case .group: return false
        }
    }

    /// 링크 · 알림으로 열려는 게임 칸이 스위치로 숨었는가(칸 id 로 — 허브 칸과 같은 판정). 칸이 서지 않는 게임(문 닫힘 등)은 여기서 보지 않는다.
    package func switchHidesRoute(tileID: String) -> Bool {
        guard let key = GamesSwitchRules.key(tileID: tileID), gameSwitches.isOff(key) else { return false }
        guard let entry = GamesHubCatalog.entry(tileID), let tile = hubTileForSwitch(entry) else { return true }
        return switchHidesTile(tile)
    }

    /// 꺼진 게임으로 가려던 링크 · 알림 — 게임 탭 첫 화면 + 안내 한 줄(계약 §5 '허브로 보내고 같은 안내 한 줄').
    /// 안내 칸은 알림으로 연 신청 확인의 한 줄(`duelInviteNotice` — 게임 탭 위 · 3초 뒤 지움)을 같이 쓴다.
    package func switchedOffRouteStep() -> GamesRouteStep {
        duelInviteProbe?.cancel()
        duelInviteProbe = nil
        pendingGomokuFocusID = nil
        duelInviteNotice = GameSwitchText.off
        return .popToRoot
    }

    /// 알림의 오목 [수락]이 꺼진 게임이면 — `respond` 를 부르지 않고 게임 탭 첫 화면 + 안내 한 줄.
    package func showSwitchedOffNotice() {
        _ = switchedOffRouteStep()
    }
}
