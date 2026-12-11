// 게임 고르기(새 디자인 1단계) — 이 빌드에 서는 칸 목록. 정본: .claude/mobile-design-1207/spec/GAMES-HUB.md §1 · §3 · §7-1.
// 목록 · 칸 폭 · 딱지 차례 · 글은 두 폰이 같이 쓰는 `GamesHubCatalog` 한 벌이다. 판단(…EntryBlock · 받은 신청 수 · 전적 · 그룹 잠그기)은
// 옛 카드와 **같은 스토어 값을 그대로 읽고 자리만 옮긴다**(클라 게이트는 짝 — 딥링크 쪽은 `GamesStore.routeStep`).
// 안드로이드 `PhoneGamesHub.kt` 의 `phoneHubTiles` 와 같은 꼴. 화면(`GamesHubViews.swift`)은 아이폰 전용이고, 이 파일은 맥 스위트가 잰다.
import CheckCore
import Foundation

/// 칸 하나 = 목록 칸 + 이 빌드의 입구 + 사실 + 막힘 글(잠김 까닭 · 다른 판 두 줄).
package struct PhoneHubTile: Equatable, Sendable, Identifiable {
    package let entry: GamesHubEntry
    package let destination: GamesDestination
    package let facts: GamesHubTileFacts
    /// 그룹이 막은 까닭 한 줄(`duelGroupLock` · `miniGameGroupLock` — 그룹 이름 포함).
    package var lockReason: String? = nil
    /// 다른 판 때문에 막혔을 때 토스트 두 줄(`ChessPhoneText.entryBlockNotice`).
    package var busyNotice: String? = nil

    package var id: String { entry.id }
    package var state: GamesHubTileState { GamesHubTileState.resolve(entry, facts) }
    /// 들어가지 못할 때 토스트 · 읽는 힌트.
    package var refusal: String? { state.opens ? nil : (lockReason ?? busyNotice) }

    /// 칸 딱지 글. 혼자 판 오늘 기록은 게임 점수 글자(`kind.scoreText` — 언덕 "1,985 m" · 탱크 "13번째 판 · 1:23.4")를 쓴다 —
    /// 공용 목록 글(`GamesHubText.todayShort`)은 'N점' 게임만 맞다. 'N점' 게임은 목록 글 그대로("1위 · 692" / "692점").
    package var badgeShort: String? {
        guard let badge = state.badge else { return nil }
        if let (rank, text) = unitScore(badge) { return rank.map { "\($0)위 · " + text } ?? text }
        return badge.short
    }

    /// 칸 읽는 말(§1-5): "{전체 이름}, {딱지 긴 말}".
    package var spoken: String {
        guard let badge = state.badge else { return entry.fullName }
        if let (rank, text) = unitScore(badge) {
            return entry.fullName + ", " + (rank.map { "오늘 최고 \(text), \($0)위" } ?? "오늘 최고 \(text)")
        }
        return GamesHubText.tileSpoken(entry, badge: badge)
    }

    /// 점수 단위가 'N점' 이 아닌 미니게임의 오늘 기록(순위 · 점수 글자). 그 밖엔 nil.
    private func unitScore(_ badge: GamesHubBadge) -> (Int?, String)? {
        guard case let .todayRank(rank, score) = badge, case let .miniGame(kind) = destination else { return nil }
        let text = kind.scoreText(score)
        return text == String(score) + "점" ? nil : (rank, text)
    }
}

/// 게임 고르기 접근성 식별자(시험 · 계측). 칸은 옛 `games.hub.tile.<id>` 꼴을 잇는다(안드로이드 `PhoneGamesHubTags` 와 같은 글자).
package enum GamesHubTags {
    package static func tile(_ id: String) -> String { "games.hub.tile.\(id)" }
    package static func group(_ group: GamesHubGroup) -> String { "games.hub.group.\(group.rawValue)" }
    package static func shelf(_ group: GamesHubGroup) -> String { "games.hub.shelf.\(group.rawValue)" }
    package static let band = "games.hub.band"
    package static let prize = "games.hub.prize"
    package static let toast = "games.hub.toast"
    package static let grid = "games.hub.grid"
}

/// 게임 고르기 값(시계 · 상금 읽는 말).
package enum GamesHubClock {
    /// 자정(서울) 상금까지 남은 분. 서울은 서머타임이 없다(UTC+9 고정).
    package static func prizeMinutesLeft(_ now: Date) -> Int {
        let seoul = (Int(now.timeIntervalSince1970.rounded(.down)) + 9 * 3600) % 86_400
        let day = seoul < 0 ? seoul + 86_400 : seoul
        return (86_400 - day) / 60
    }

    /// 상금 줄 읽는 말(§1-5): "자정에 1·2·3등에게 루비 20·10·5, N시간 남음".
    package static func prizeSpoken(minutesLeft: Int) -> String {
        GamesMiniGameText.prizeCaption + ", " + GamesHubText.prizeRemaining(minutes: minutesLeft)
    }

    /// 상금 줄 머리 글.
    package static let prizeLabel = "상금"

    /// 상금 숫자 "20·10·5".
    package static var prizes: String { GamesMiniGameText.rubyPrizes.map(String.init).joined(separator: "·") }
}

extension GamesStore {
    /// 이 빌드에 서는 칸(목록 차례). 입구가 없는 칸 — 서버 문 닫힘(1:1 언덕 `showsHillDuelCard`) · 폰에서 안 도는 미니게임 — 은 서지 않고
    /// 무리 머리 개수에서도 빠진다.
    package var hubTiles: [PhoneHubTile] { GamesHubCatalog.entries.compactMap(hubTile) }

    /// 오늘 순위표를 하나라도 불러오지 못했다(§3-2 — 상금 자리에 "기록을 불러오지 못했어요"). 당겨서 다시 받는다.
    package var hubBoardsFailed: Bool {
        MiniGameKind.phoneCases.contains { (miniGames.boards[$0] ?? GamesMiniGameBoard()).placeholder == .failed }
    }

    /// 진행 중 내 판(띠 §1-9 — 한 사람 한 판이라 많아야 하나). 혼자 판은 띠에 안 넣는다.
    package func hubLiveTile(_ tiles: [PhoneHubTile]) -> PhoneHubTile? {
        tiles.first { $0.facts.mine && $0.entry.group != .solo }
    }

    private func hubTile(_ e: GamesHubEntry) -> PhoneHubTile? {
        if let kind = MiniGameKind(rawValue: e.id) {
            guard kind.isPhoneSupported else { return nil }
            let lock = miniGameGroupLock(kind)
            let facts = GamesHubTileFacts(blocked: lock != nil, todayRank: miniGames.myRank(kind), todayScore: miniGames.myTodayBest(kind))
            return PhoneHubTile(entry: e, destination: .miniGame(kind), facts: facts, lockReason: lock)
        }
        switch e.id {
        case "gomoku":
            let r = context.gomoku.record
            return duelTile(e, .gomoku, .gomoku, block: gomokuEntryBlock, mine: hasLiveGomokuMatch, incoming: gomokuIncomingCount,
                            outgoing: context.gomoku.outgoing != nil, wins: r?.wins, losses: r?.losses, draws: r?.draws)
        case "chess":
            let r = chess.record
            return duelTile(e, .chess, .chess, block: chessEntryBlock, mine: hasLiveChessMatch, incoming: chess.visibleIncoming == nil ? 0 : 1,
                            outgoing: chess.outgoing != nil, wins: r?.wins, losses: r?.losses, draws: r?.draws)
        case "tetris.duel":
            let r = tetris.record
            return duelTile(e, .tetrisDuel, .tetris, block: tetrisEntryBlock, mine: hasLiveTetrisMatch, incoming: tetris.visibleIncomingInvites.count,
                            outgoing: tetris.outgoing != nil, wins: r?.wins, losses: r?.losses, draws: r?.draws)
        case "crossy.duel":
            return duelTile(e, .crossyDuel, .crossyDuel, block: crossyDuelEntryBlock, mine: hasLiveCrossyDuelMatch,
                            incoming: crossyDuel.visibleIncomingInvites.count)
        case "alkkagi":
            return duelTile(e, .alkkagi, .alkkagi, block: alkkagiEntryBlock, mine: hasLiveAlkkagiMatch, incoming: alkkagi.visibleIncomingInvites.count)
        case "reversi":
            let r = reversi.record
            return duelTile(e, .reversi, .reversi, block: reversiEntryBlock, mine: hasLiveReversiMatch, incoming: reversi.visibleIncomingInvites.count,
                            outgoing: reversi.outgoing != nil, wins: r?.wins, losses: r?.losses, draws: r?.draws)
        case "yut":
            return duelTile(e, .yut, .yut, block: yutEntryBlock, mine: hasLiveYutMatch, incoming: yut.visibleInvites.count)
        case "tug":
            return duelTile(e, .tug, .tug, block: tugEntryBlock, mine: hasLiveTugMatch, incoming: tug.visibleInvites.count)
        case "hill.duel":
            // 서버 문(`hill_duel_ios_min_build`)이 열렸거나 이 기기가 두는 판이 흐를 때만 선다(옛 카드와 같은 문).
            guard showsHillDuelCard else { return nil }
            return duelTile(e, .hillDuel, .hillDuel, block: hillDuelEntryBlock, mine: hasLiveHillDuelMatch, incoming: hillDuel.visibleInvites.count)
        case "bump_soccer":
            // 늘 선다 — 연습은 서버 없이 돈다. **막지 않는다**(1:1 신청 · 수락만 화면 안에서 `bumpSoccerEntryBlock` 으로 막는다).
            guard showsBumpSoccerCard else { return nil }
            return duelTile(e, .bumpSoccer, .bumpSoccer, block: nil, mine: hasLiveBumpSoccerMatch, incoming: bumpSoccer.visibleInvites.count)
        case "rummy":
            return duelTile(e, .rummy, .rummy, block: rummyEntryBlock, mine: hasLiveRummyMatch, incoming: rummy.incomingInvites.count)
        case "mahjong":
            return duelTile(e, .mahjong, .mahjong, block: mahjongEntryBlock, mine: hasLiveMahjongSeat, incoming: mahjong.visibleInvites.count)
        default:
            return nil
        }
    }

    private func duelTile(
        _ e: GamesHubEntry, _ destination: GamesDestination, _ game: GamesBusyGame, block: GamesBusyGame?, mine: Bool, incoming: Int,
        outgoing: Bool = false, wins: Int? = nil, losses: Int? = nil, draws: Int? = nil
    ) -> PhoneHubTile {
        let lock = duelGroupLock(game)
        let facts = GamesHubTileFacts(
            blocked: lock != nil, busyElsewhere: block != nil, mine: mine, incoming: incoming, outgoing: outgoing,
            wins: wins ?? 0, losses: losses ?? 0, draws: draws ?? 0
        )
        return PhoneHubTile(
            entry: e, destination: destination, facts: facts, lockReason: lock,
            busyNotice: ChessPhoneText.entryBlockNotice(playing: block?.text, blocked: game.text)
        )
    }
}
