// 게임 고르기(새 디자인 1단계) — 이 빌드에 서는 칸 목록. 정본: .claude/mobile-design-1207/spec/GAMES-HUB.md §1 · §3 · §7-1.
// 목록 · 칸 폭 · 딱지 차례 · 글은 두 폰이 같이 쓰는 `GamesHubCatalog` 한 벌이다. 판단(…EntryBlock · 받은 신청 수 · 전적 · 그룹 잠그기)은
// 옛 카드와 **같은 스토어 값을 그대로 읽고 자리만 옮긴다**(클라 게이트는 짝 — 딥링크 쪽은 `GamesStore.routeStep`).
// 안드로이드 `PhoneGamesHub.kt` 의 `phoneHubTiles` 와 같은 꼴. 화면(`GamesHubViews.swift`)은 아이폰 전용이고, 이 파일은 맥 스위트가 잰다.
import CheckCore
import Foundation

/// 〔B8 · 새 디자인 동작 바뀜〕 진행 중 내 사람 판의 상대 — 게임 고르기 띠(얼굴 32 사진 우선 · '{상대}과 대결 중' · 내 차례면 '● 내 차례')와
/// 그 칸 딱지('내 차례')가 읽는다. `myTurn` 은 차례를 아는 게임(오목 · 체스 · 뒤집기 · 알까기 · 윷)만 참일 수 있다(안드로이드 `GamesLiveOpponent`).
package struct GamesLiveOpponent: Equatable, Sendable {
    package var name: String
    package var userID: String?
    package var avatarURL: String?
    package var characterID: String?
    package var myTurn: Bool = false

    package init(name: String, userID: String?, avatarURL: String?, characterID: String?, myTurn: Bool = false) {
        self.name = name
        self.userID = userID
        self.avatarURL = avatarURL
        self.characterID = characterID
        self.myTurn = myTurn
    }
}

/// 칸 하나 = 목록 칸 + 이 빌드의 입구 + 사실 + 막힘 글(다른 판 두 줄).
package struct PhoneHubTile: Equatable, Sendable, Identifiable {
    package let entry: GamesHubEntry
    package let destination: GamesDestination
    package var facts: GamesHubTileFacts
    /// 다른 판 때문에 막혔을 때 토스트 두 줄(`ChessPhoneText.entryBlockNotice`).
    package var busyNotice: String? = nil
    /// 〔B8〕 내 판이면 그 상대(띠 얼굴 · 이름 · 차례). 모르면 nil — 띠는 그 게임 그림 + '대결 중'.
    package var opponent: GamesLiveOpponent? = nil

    package var id: String { entry.id }
    package var state: GamesHubTileState { GamesHubTileState.resolve(entry, facts) }
    /// 들어가지 못할 때 토스트 · 읽는 힌트.
    package var refusal: String? { state.opens ? nil : busyNotice }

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

    /// 〔B8〕 띠의 상대(여럿이는 늘 nil — 띠는 그 게임 그림 + '방에 있어요').
    package var bandRival: GamesLiveOpponent? { entry.group == .multi ? nil : opponent }

    /// 〔B8〕 띠 뒤 글: 여럿이 '방에 있어요' · 상대를 알면 '{상대}과/와 대결 중' · 모르면 '대결 중'.
    package var bandDetail: String {
        if entry.group == .multi { return GamesHubText.inRoom }
        return bandRival.map { GamesHubText.bandVersus($0.name) } ?? GamesHubText.inMatch
    }

    /// 〔B8〕 띠 끝 '● 내 차례'.
    package var bandMyTurn: Bool { bandRival?.myTurn == true }

    /// 〔B8〕 띠 읽는 말 — "1:1 체스, 민준과 대결 중, 내 차례"(얼굴의 읽는 말은 지운다 — 이름이 여기 있다).
    package var bandSpoken: String {
        ([entry.fullName, bandDetail] + (bandMyTurn ? [GamesHubText.myTurn] : [])).joined(separator: ", ")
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
    package var hubTiles: [PhoneHubTile] {
        // 〔B15〕 '새 게임' 딱지는 앱 시계의 서울 날로 센다(안드로이드 `phoneHubTiles(today =)` 와 같음).
        let today = GamesHubCatalog.seoulDay(epochSeconds: context.clock.now().timeIntervalSince1970)
        // 〔12-11 · 12-12 내림〕 내린 게임(`GamesTakedown` — 윷놀이 · 줄다리기 · 언덕 드라이브(혼자 · 1:1) · 박치기 축구 · 아잉 탱크)은 칸이 서지 않는다 —
        // 입구 · '새 게임' 딱지 · 무리 머리 개수 · 진행 중 띠 모두 빠짐.
        // 〔게임 스위치 12-12〕 서버가 끈 게임 칸도 통째로 숨는다(회색 · 자물쇠 없음) — 단 내 판이 흐르는 칸은 남긴다(`GamesSwitch.swift` 머리말 ②).
        // 내림과 따로 판정한다(내림 = 없는 게임 · 스위치 = 잠깐 쉬는 게임). 칸은 **내리지 않았고 ∧ 스위치가 켠** 게임만 선다 —
        // 서버가 내린 게임을 켜도 이 빌드에선 서지 않는다. '새 게임' 딱지 · 무리 머리 개수 · 진행 중 띠는 이 목록을 따라간다.
        return GamesHubCatalog.entries.filter { !GamesTakedown.hidesEntry($0) }.compactMap { hubTile($0, today: today) }
            .filter { !switchHidesTile($0) }
    }

    /// 스위치 판정이 링크 쪽에서 칸 사실(내 판)을 읽는 문(`switchHidesRoute`) — 칸 목록과 같은 칸을 짓는다.
    func hubTileForSwitch(_ e: GamesHubEntry) -> PhoneHubTile? { hubTile(e) }

    /// 오늘 순위표를 하나라도 불러오지 못했다(§3-2 — 상금 자리에 "기록을 불러오지 못했어요"). 당겨서 다시 받는다.
    package var hubBoardsFailed: Bool {
        // 〔12-12 내림〕 내린 혼자 게임(`GamesTakedown`)의 표는 받지 않으므로 세지 않는다.
        GamesTakedown.shown(MiniGameKind.phoneCases).contains { (miniGames.boards[$0] ?? GamesMiniGameBoard()).placeholder == .failed }
    }

    /// 진행 중 내 판(띠 §1-9 — 한 사람 한 판이라 많아야 하나). 혼자 판은 띠에 안 넣는다.
    package func hubLiveTile(_ tiles: [PhoneHubTile]) -> PhoneHubTile? {
        tiles.first { $0.facts.mine && $0.entry.group != .solo }
    }

    private func hubTile(_ e: GamesHubEntry, today: Int) -> PhoneHubTile? {
        guard var tile = hubTile(e) else { return nil }
        tile.facts.isNew = GamesHubCatalog.isNew(e, today: today)
        return tile
    }

    private func hubTile(_ e: GamesHubEntry) -> PhoneHubTile? {
        if let kind = MiniGameKind(rawValue: e.id) {
            guard kind.isPhoneSupported else { return nil }
            let facts = GamesHubTileFacts(todayRank: miniGames.myRank(kind), todayScore: miniGames.myTodayBest(kind))
            return PhoneHubTile(entry: e, destination: .miniGame(kind), facts: facts)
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
        case "tank.duel":
            // 아잉 탱크 1:1(12-18) — 다른 1:1 과 같이 다른 판이 흐르면 막는다. 서버 문이 열렸을 때만 서고(`showsTankDuelCard`),
            // 서버 스위치 `tank_duel` 이 꺼지면 칸이 숨는다(`switchHidesTile`).
            guard showsTankDuelCard else { return nil }
            return duelTile(e, .tankDuel, .tankDuel, block: tankDuelEntryBlock, mine: hasLiveTankDuelMatch, incoming: tankDuel.visibleInvites.count,
                            outgoing: tankDuel.outgoing != nil)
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
        // 〔B8〕 내 판이면 상대 · 차례를 붙인다(차례를 아는 게임이 내 차례면 칸 딱지도 '내 차례' — §3-1 3번). 여럿이는 부르지 않는다.
        let rival = mine && e.group != .multi ? hubLiveOpponent(e.id) : nil
        let facts = GamesHubTileFacts(
            busyElsewhere: block != nil, mine: mine, myTurn: rival?.myTurn ?? false, incoming: incoming, outgoing: outgoing,
            wins: wins ?? 0, losses: losses ?? 0, draws: draws ?? 0
        )
        return PhoneHubTile(
            entry: e, destination: destination, facts: facts,
            busyNotice: ChessPhoneText.entryBlockNotice(playing: block?.text, blocked: game.text), opponent: rival
        )
    }

    /// 〔B8〕 진행 중 내 사람 판의 상대 — 칸 id 로 그 게임 스토어에서 **읽기만** 한다(판정 없음 · 안드로이드 `hubLiveOpponent` 와 같은 갈래).
    /// 판을 아직 안 들었거나(서버가 id 만 말함) 연습 · AI 판 · 끝난 판 · 이름 없음이면 nil. 윷은 두 자리 판만(셋 · 넷이면 nil — 띠는 그 게임 그림).
    /// 윷 · 줄다리기 게임 코드는 건드리지 않는다(스토어 값을 읽기만).
    package func hubLiveOpponent(_ id: String) -> GamesLiveOpponent? {
        func of(_ name: String?, _ userID: String?, _ avatar: String?, _ character: String?, myTurn: Bool = false) -> GamesLiveOpponent? {
            guard let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return GamesLiveOpponent(name: name, userID: userID?.lowercased(), avatarURL: avatar, characterID: character, myTurn: myTurn)
        }
        switch id {
        case "gomoku":
            let gomoku = context.gomoku
            guard let m = gomoku.match, !m.isFinished, !gomoku.isAIMatch else { return nil }
            return of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID, myTurn: m.turn == m.myColor)
        case "chess":
            guard let m = chess.match, !m.isFinished, !chess.isAIMatch else { return nil }
            return of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID, myTurn: m.isMyTurn)
        case "tetris.duel":
            guard let m = tetris.match, !m.isFinished else { return nil }
            return of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID)
        case "reversi":
            guard let m = reversi.match, !m.isFinished, !m.isAI else { return nil }
            return of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID, myTurn: m.isMyTurn)
        case "crossy.duel":
            guard let m = crossyDuel.match, !m.isFinished else { return nil }
            return of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID)
        case "alkkagi":
            guard let s = alkkagi.state, s.phase != .finished else { return nil }
            let peer = s.myColor == .black ? s.white : s.black
            return of(peer.displayName, peer.id, peer.avatarURL, peer.characterID, myTurn: alkkagi.isMyTurn)
        case "yut":
            guard let m = yut.match, m.isActive, let mine = m.mySeat else { return nil }
            let others = (m.seats ?? []).filter { $0.seatNo != mine }
            guard others.count == 1, let user = others[0].user else { return nil }
            return of(user.displayName, user.userId, user.avatarUrl, user.character, myTurn: m.isMyTurn)
        case "tug":
            guard let m = tug.match, !m.isPractice, !m.isFinished else { return nil }
            return of(m.opponentName, m.opponentID, nil, m.opponentCharacter)
        case "hill.duel":
            guard let m = hillDuel.match, !m.isFinished else { return nil }
            return of(m.opponentName, m.opponentID, m.opponentAvatarURL, m.opponentCharacter)
        case "bump_soccer":
            guard let m = bumpSoccer.match, !m.isFinished else { return nil }
            return of(m.opponentName, m.opponentID, m.opponentAvatarURL, m.opponentCharacter)
        case "tank.duel":
            guard let m = tankDuel.match, !m.isFinished else { return nil }
            return of(m.opponentName, m.opponentID, m.opponentAvatarURL, m.opponentCharacter)
        default:
            return nil
        }
    }
}
