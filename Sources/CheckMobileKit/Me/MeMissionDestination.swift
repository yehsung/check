import CheckCore
import Foundation

// MARK: - 미션 줄 → 그 게임 · 할 일 (1.0.27 · 12-18 기능 조사 17번 · 대표 #d_wqMeLLwyqyGx "지금 하기")
//
// 미션 화면에서 **아직 안 한**(진행 중) 일일 · 도전 미션 줄을 누르면 그 미션을 하는 곳으로 바로 간다. 받을 수 있는 줄은 [받기] 그대로,
// 받은 줄도 그대로(줄 누름 없음). 새 표시(› 등)는 없다 — 누를 수 있는 줄은 읽는 힌트 '하러 가기'만 붙는다.
// 목적지 표는 맥 0.4.8 `MissionDestination`(Sources/check/CheckAchievementRows.swift @ 96766e2a3)과 같고, 안드로이드 판 16
// `MissionDestinations.kt`(7961a56ac)와 같은 규칙이다:
//  · 일일 줄(그 줄이 세는 게임): 미니게임 → 그 게임 화면 · 1:1(맥 `duelGames` 열 개) → 그 게임 대기실.
//  · 도전 줄(키 앞부분): todo → 지금 탭 '오늘 할 일' · minigame → 게임 탭 첫 화면 · gomoku/chess/alkkagi → 그 게임 대기실.
//  · 빼는 것: 콕 · 울트라(찌르기 — 폰에서 못 한다) · 받을 수 있는 줄 · 받은 줄 · 이 빌드에서 내린 게임(`GamesTakedown`) ·
//    폰에 입구가 없는 미니게임(`MiniGameKind.phoneCases` 밖) · 서버가 끈 게임(게임 스위치) · 모르는 키. 근무 · 연속 · 팀 · 주간 · 이벤트 줄도 없다.
// `#if os(iOS)` 밖이다 — 맥 `swift test` 가 값으로 잰다(`V1027MissionGoTests`). 여는 일은 `MeStore.openMission` · `GamesStore.missionStep`.

/// 미션 줄을 누르면 가는 곳.
package enum MeMissionDestination: Equatable, Sendable {
    /// 그 게임(미니게임이면 그 게임 화면, 1:1 이면 대기실) — 게임 탭 칸을 누른 것과 같은 목적지.
    case game(GamesDestination)
    /// 게임 탭 첫 화면(도전 '미니게임' 줄 — 어느 게임인지 정해지지 않은 줄).
    case gamesHome
    /// 지금 탭 '오늘 할 일'(폰의 할 일은 지금 탭 본문에 산다).
    case todos

    /// 일일 미션 game 값 → 1:1 대기실(맥 `MissionDestination.duelGames` 와 같은 열 개 — 글자가 게임 스위치 키와 같다).
    package static let duelGames: [String: GamesDestination] = [
        "gomoku": .gomoku, "chess": .chess, "tetris_duel": .tetrisDuel, "rummy": .rummy, "reversi": .reversi,
        "mahjong": .mahjong, "crossy_duel": .crossyDuel, "alkkagi": .alkkagi, "yut": .yut, "tug": .tug,
    ]

    /// 폰에서 못 하는 도전 미션 계열(찌르기) — 맥 표에는 있지만 폰은 누름 없음(F12 '맥에서 할 수 있어요'가 그 줄의 말이다).
    package static let macOnlyPrefixes = ["ultra", "poke"]

    /// 도전 미션 키 앞부분 → 가는 곳(맥 표 차례 · 찌르기 뺌). 1:1 은 일일과 같은 문을 지난다.
    private static let achievementTable: [(prefix: String, to: AchievementTarget)] = [
        ("todo", .todos),
        ("minigame", .gamesHome),
        ("gomoku", .duel("gomoku")),
        ("chess", .duel("chess")),
        ("alkkagi", .duel("alkkagi")),
    ]

    private enum AchievementTarget {
        case todos, gamesHome
        case duel(String)
    }

    /// 일일 줄(`game` = 서버 `daily_mission_defs().game`). `isOpen` = 그 스위치 키의 게임을 지금 열 수 있는가(서버가 끄면 거짓).
    package static func daily(game: String, state: AchievementStatus.RowState,
                              isOpen: (GameSwitchKey) -> Bool) -> MeMissionDestination? {
        guard state == .inProgress else { return nil }
        return gameDestination(game, isOpen: isOpen)
    }

    /// 도전(누적) 줄(`key` = 서버 미션 키 — "gomoku1" · "todo50" · "poke10" …).
    package static func achievement(key: String, state: AchievementStatus.RowState,
                                    isOpen: (GameSwitchKey) -> Bool) -> MeMissionDestination? {
        guard state == .inProgress else { return nil }
        guard !macOnlyPrefixes.contains(where: key.hasPrefix) else { return nil }
        guard let to = achievementTable.first(where: { key.hasPrefix($0.prefix) })?.to else { return nil }
        switch to {
        case .todos: return .todos
        case .gamesHome: return .gamesHome
        case .duel(let name): return gameDestination(name, isOpen: isOpen)
        }
    }

    /// 게임 이름 → 그 게임(내린 게임 · 폰에 없는 미니게임 · 꺼진 게임 · 모르는 게임은 nil).
    private static func gameDestination(_ game: String, isOpen: (GameSwitchKey) -> Bool) -> MeMissionDestination? {
        guard !GamesTakedown.hides(game) else { return nil }
        if let kind = MiniGameKind(rawValue: game) {
            // 혼자 판만 숨긴 게임(`hiddenSolo` — 12-18 탱크: 1:1 만 연다)도 열지 않는다.
            guard kind.isPhoneSupported, !GamesTakedown.hidesSolo(kind), isOpen(kind.switchKey) else { return nil }
            return .game(.miniGame(kind))
        }
        guard let duel = duelGames[game], let key = GameSwitchKey(rawValue: game), isOpen(key) else { return nil }
        return .game(duel)
    }
}

extension MeStore {
    /// 이 일일 줄을 누르면 가는 곳(없으면 누를 수 없는 줄).
    package func missionDestination(daily mission: DailyMissionStatus.Mission) -> MeMissionDestination? {
        MeMissionDestination.daily(game: mission.game, state: mission.row.state, isOpen: missionGameIsOpen)
    }

    /// 이 도전 줄을 누르면 가는 곳(없으면 누를 수 없는 줄).
    package func missionDestination(achievement mission: AchievementStatus.Mission) -> MeMissionDestination? {
        MeMissionDestination.achievement(key: mission.key, state: mission.state, isOpen: missionGameIsOpen)
    }

    /// 게임을 지금 열 수 있는가 — 게임 탭이 조립돼 있고 서버가 끄지 않았다.
    private func missionGameIsOpen(_ key: GameSwitchKey) -> Bool {
        context.links.games != nil && !context.gameSwitches.isOff(key)
    }

    /// 연다 — 그 탭을 고르고(떠나는 문을 지난다) 그 탭 경로를 비운 뒤 쌓는다(`GroupPersonSheet.editMyProfile` 과 같은 길).
    /// 게임은 게임 탭 칸과 같은 입구(`GamesStore.missionStep`)를 지난다 — 다른 판이 흐르면 첫 화면(진행 중 띠가 그 판을 말한다),
    /// 그 사이 꺼졌으면 첫 화면 + '지금은 쉬는 중인 게임이에요'.
    package func openMission(_ destination: MeMissionDestination) {
        let router = context.router
        switch destination {
        case .game(let game):
            guard let games = context.links.games else { return }
            router.selectTab(.games)
            guard router.selectedTab == .games else { return }
            router.popToRoot(.games)
            if case .push(let step) = games.missionStep(for: game) { router.push(step, on: .games) }
        case .gamesHome:
            router.selectTab(.games)
            guard router.selectedTab == .games else { return }
            router.popToRoot(.games)
        case .todos:
            router.selectTab(.now)
            guard router.selectedTab == .now else { return }
            router.popToRoot(.now)
            context.links.now?.focusTodos()
        }
    }
}

extension GamesStore {
    /// 미션 줄 → 그 게임(1.0.27 · 17번). 게임 탭 칸을 누른 것과 같은 입구 — 그 칸(`hubTiles`)이 없으면(그 사이 서버가 껐다) 첫 화면 +
    /// 쉬는 중 안내 한 줄(`switchedOffRouteStep`), 다른 판 때문에 막혔으면(칸 `refusal`) 첫 화면, 아니면 그 칸 목적지.
    package func missionStep(for destination: GamesDestination) -> GamesRouteStep {
        guard let tile = hubTiles.first(where: { $0.destination == destination }) else { return switchedOffRouteStep() }
        guard tile.refusal == nil else { return .popToRoot }
        return .push(tile.destination)
    }
}
