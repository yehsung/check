// 게임 고르기(새 디자인 1단계) — 두 폰이 같이 도는 게임 목록 한 벌 · 칸 폭 공식 · 딱지 우선순위 · 칸 글.
// 정본: .claude/mobile-design-1207/spec/GAMES-HUB.md §1-2 · §2 · §3-1 · §4. 두 폰이 나눠 쓰는 커밋(HANDOFF §0-2 ②) —
// 안드로이드 `ui/games/minigame/hub/GamesHubCatalog.kt` 와 같은 값이고, 안드로이드 `GamesHubCatalogSwiftContractTest` 가 이 파일을
// 읽어 칸마다(id · 차례 · 무리 · 이름 · 그림 · 바탕 · 막힘 키 · 인원)와 글 상수를 대조한다. 한쪽만 바꾸면 빨강 — 두 파일과 대조 맵을 한 커밋에.
// 이 파일은 Foundation 만 쓴다(입구 · 스토어 · 화면은 기기마다 — 칸 id 로 잇는다).
import Foundation

/// 무리(GAMES-HUB §2-1 `group`). 차례 = 화면 차례(혼자 → 1:1 대결 → 여럿이).
public enum GamesHubGroup: String, CaseIterable, Sendable {
    case solo, duel, multi

    /// 무리 머리 이름.
    public var title: String {
        switch self {
        case .solo: GamesHubText.groupSolo
        case .duel: GamesHubText.groupDuel
        case .multi: GamesHubText.groupMulti
        }
    }
}

/// 게임 칸 하나(GAMES-HUB §2-1). 입구 · 한 사람 한 판 값 · 보이는 조건은 기기 코드가 [id] 로 잇는다.
public struct GamesHubEntry: Equatable, Sendable {
    /// 칸 id — 목록 안에서 하나뿐(`tetris.duel` 처럼 판 갈래를 붙인다).
    public let id: String
    public let group: GamesHubGroup
    /// 칸 이름(§2-3 — '1:1' 앞머리 없음 · 띄어쓰기 빼고 7음절 이하).
    public let tileName: String
    /// 보이스오버 · 토스트 · 로비 제목 — 지금 글자 그대로.
    public let fullName: String
    /// '1:1' 딱지 + 그림 좌우 뒤집기(같은 게임이 '혼자'에도 있을 때만).
    public let variantBadge: Bool
    /// 그림 이름 — Storage `game-art/hub/<artKey>.webp` · 앱 안 `hub-<artKey>.webp`.
    public let artKey: String
    /// 그림 오기 전 · 실패 때 칠하는 단색 0xRRGGBB(§6-2 '지금 그림 동안' — 그림 바탕 실측).
    public let backdrop: UInt32
    /// 그룹 게임 잠그기 키(그룹 제한 인계 §2 — 영문 고정).
    public let blockKey: String
    /// 여럿이 인원 글(딱지 · 읽는 말). 혼자 · 1:1 은 nil.
    public let players: String?
    /// 〔B15〕 처음 낸 날 'YYYY-MM-DD'(서울) — 그날부터 `GamesHubCatalog.newGameDays`일 동안 '새 게임' 딱지. 옛 게임은 nil.
    public let since: String?
}

public enum GamesHubCatalog {
    /// 19칸(서로 다른 게임 15 — 〔12-18〕 아잉 탱크 1:1 `tank.duel` 을 더했다. 혼자 `tank` 칸은 `GamesTakedown.hiddenSolo` 가 숨긴다). 배열 차례가 곧 무리 안 기본 차례(출시 순 — 1:1 앞 여섯은 시안 차례).
    public static let entries: [GamesHubEntry] = [
        GamesHubEntry(id: "timing_bar", group: .solo, tileName: "타이밍 바", fullName: "타이밍 바", variantBadge: false, artKey: "timing", backdrop: 0x18294B, blockKey: "timing_bar", players: nil, since: nil),
        GamesHubEntry(id: "flappy", group: .solo, tileName: "플래피 아잉", fullName: "플래피 아잉", variantBadge: false, artKey: "flappy", backdrop: 0x2C7077, blockKey: "flappy", players: nil, since: nil),
        GamesHubEntry(id: "tetris", group: .solo, tileName: "테트리스", fullName: "테트리스", variantBadge: false, artKey: "tetris", backdrop: 0x282F68, blockKey: "tetris", players: nil, since: nil),
        GamesHubEntry(id: "crossy", group: .solo, tileName: "길건너 아잉이", fullName: "길건너 아잉이", variantBadge: false, artKey: "crossy", backdrop: 0x2E4C1F, blockKey: "crossy", players: nil, since: nil),
        GamesHubEntry(id: "hill", group: .solo, tileName: "언덕 드라이브", fullName: "아잉 언덕 드라이브", variantBadge: false, artKey: "hill", backdrop: 0x3F4B1E, blockKey: "hill", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "tank", group: .solo, tileName: "아잉 탱크", fullName: "아잉 탱크", variantBadge: false, artKey: "tank", backdrop: 0x5B4027, blockKey: "tank", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "gomoku", group: .duel, tileName: "오목", fullName: "1:1 오목", variantBadge: false, artKey: "gomoku", backdrop: 0x875126, blockKey: "gomoku", players: nil, since: nil),
        GamesHubEntry(id: "chess", group: .duel, tileName: "체스", fullName: "1:1 체스", variantBadge: false, artKey: "chess", backdrop: 0x40291A, blockKey: "chess", players: nil, since: nil),
        GamesHubEntry(id: "tetris.duel", group: .duel, tileName: "테트리스", fullName: "1:1 테트리스", variantBadge: true, artKey: "tetris", backdrop: 0x282F68, blockKey: "tetris", players: nil, since: nil),
        GamesHubEntry(id: "crossy.duel", group: .duel, tileName: "길건너 아잉이", fullName: "1:1 길건너", variantBadge: true, artKey: "crossy", backdrop: 0x2E4C1F, blockKey: "crossy", players: nil, since: nil),
        GamesHubEntry(id: "alkkagi", group: .duel, tileName: "알까기", fullName: "1:1 알까기", variantBadge: false, artKey: "alkkagi", backdrop: 0x325079, blockKey: "alkkagi", players: nil, since: nil),
        GamesHubEntry(id: "reversi", group: .duel, tileName: "아잉 뒤집기", fullName: "아잉 뒤집기", variantBadge: false, artKey: "reversi", backdrop: 0x234A36, blockKey: "reversi", players: nil, since: nil),
        GamesHubEntry(id: "yut", group: .duel, tileName: "아잉 윷놀이", fullName: "아잉 윷놀이", variantBadge: false, artKey: "yut", backdrop: 0x524420, blockKey: "yut", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "tug", group: .duel, tileName: "아잉 줄다리기", fullName: "아잉 줄다리기", variantBadge: false, artKey: "tug", backdrop: 0x224D49, blockKey: "tug", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "hill.duel", group: .duel, tileName: "언덕 드라이브", fullName: "1:1 언덕 드라이브", variantBadge: true, artKey: "hill", backdrop: 0x3F4B1E, blockKey: "hill", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "bump_soccer", group: .duel, tileName: "박치기 축구", fullName: "아잉 박치기 축구", variantBadge: false, artKey: "bump_soccer", backdrop: 0x234D28, blockKey: "bump_soccer", players: nil, since: "2026-12-11"),
        GamesHubEntry(id: "tank.duel", group: .duel, tileName: "아잉 탱크", fullName: "아잉 탱크", variantBadge: true, artKey: "tank", backdrop: 0x5B4027, blockKey: "tank", players: nil, since: "2026-12-18"),
        GamesHubEntry(id: "rummy", group: .multi, tileName: "아잉 큐브", fullName: "아잉 큐브", variantBadge: false, artKey: "rummy", backdrop: 0x50244F, blockKey: "rummy", players: "2~4명", since: nil),
        GamesHubEntry(id: "mahjong", group: .multi, tileName: "아잉 마작", fullName: "아잉 마작", variantBadge: false, artKey: "mahjong", backdrop: 0x216563, blockKey: "mahjong", players: "4명", since: nil),
    ]

    public static func entry(_ id: String) -> GamesHubEntry? { entries.first { $0.id == id } }

    public static func entries(in group: GamesHubGroup) -> [GamesHubEntry] { entries.filter { $0.group == group } }

    /// 〔B15 · 정함 12-08 #d_9hEwOpsxynWy〕 '새 게임' 딱지를 다는 날 수 — `since` 날이 1일째, 15일째부터 없다.
    public static let newGameDays = 14

    /// 'YYYY-MM-DD' → 1970-01-01 부터 날 수(시간대 없는 달력 셈). 꼴이 틀리면 nil.
    public static func dayNumber(_ ymd: String) -> Int? {
        let p = ymd.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        let y = p[1] <= 2 ? p[0] - 1 : p[0]
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * ((p[1] + 9) % 12) + 2) / 5 + p[2] - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// 서울 날짜의 날 수(서울은 서머타임이 없다 — UTC+9 고정).
    public static func seoulDay(epochSeconds: Double) -> Int { Int(((epochSeconds + 9 * 3600) / 86_400).rounded(.down)) }

    /// 오늘(서울 날 수)이 `entry` 의 `since` 날부터 `newGameDays`일 안인가.
    public static func isNew(_ entry: GamesHubEntry, today: Int) -> Bool {
        guard let since = entry.since, let start = dayNumber(since) else { return false }
        return (0..<newGameDays).contains(today - start)
    }
}

/// 자리 값(GAMES-HUB §1-1 · §1-2 · §1-3 · §1-8). 칸 폭은 시안 비율(390 → 128, 셋째 칸 약 73%)을 폭마다 지킨다.
public enum GamesHubLayout {
    /// 글줄(제목 · 무리 머리 · 상금) 시작 x.
    public static let titleMargin = 20
    /// 면(띠 · 그림) 시작 x · 줄 양끝 안쪽 여백.
    public static let sideMargin = 16
    /// 줄 칸 사이 · 격자 칸 사이(가로).
    public static let tileSpacing = 12
    /// 무리 화면 격자 줄 사이.
    public static let gridRowSpacing = 20
    /// 그림 반지름(`radius.tile`).
    public static let tileRadius = 22
    /// 그림 아래 이름까지.
    public static let nameGap = 8
    /// 딱지가 그림 가장자리에서 떨어지는 거리(상태 딱지 왼쪽 아래 · '1:1' 딱지 오른쪽 위).
    public static let badgeInset = 8
    /// 큰 글자 기준(안드로이드 fontScale ≥ 1.3 · 아이폰 접근성 크기).
    public static let largeTextFontScale = 1.3

    /// 줄 칸 폭 — 기본 `clamp(floor((W − 40) / 2.73), 116, 148)` · 큰 글자 `clamp(floor((W − 40) / 2.2), 140, 200)`. W = 줄이 놓인 바깥 폭.
    public static func shelfTileWidth(screenWidth: Int, largeText: Bool) -> Int {
        let inner = Double(screenWidth - 40)
        return largeText ? clamp(Int((inner / 2.2).rounded(.down)), 140, 200) : clamp(Int((inner / 2.73).rounded(.down)), 116, 148)
    }

    /// 무리 화면 칸 폭 — 3열 `floor((W − 56) / 3)` · 큰 글자 2열 `floor((W − 44) / 2)`.
    public static func gridTileWidth(screenWidth: Int, largeText: Bool) -> Int {
        largeText ? (screenWidth - 44) / 2 : (screenWidth - 56) / 3
    }

    public static func gridColumns(largeText: Bool) -> Int { largeText ? 2 : 3 }

    private static func clamp(_ v: Int, _ lo: Int, _ hi: Int) -> Int { min(max(v, lo), hi) }
}

/// 칸 하나의 사실(기기 스토어가 채운다). 판단 함수(…EntryBlock · 받은 신청 수 · 전적 · 그룹 제한)는 그대로 부르고 값만 넘긴다.
public struct GamesHubTileFacts: Equatable, Sendable {
    /// 그룹장이 막은 게임(`blocked_games` 에 blockKey — 서버 스위치가 꺼져 있으면 늘 false).
    public var blocked: Bool = false
    /// 다른 판 때문에 들어갈 수 없다(B8 — `{game}EntryBlock != nil`).
    public var busyElsewhere: Bool = false
    /// 진행 중 내 판이 이 칸이다(1:1 = 대결 중 · 여럿이 = 방에 있음).
    public var mine: Bool = false
    /// 내 판이고 내 차례다(차례를 아는 게임만).
    public var myTurn: Bool = false
    /// 받은 신청(1:1) · 받은 초대(여럿이) 수. 안드로이드 판돈 꺼짐이면 0 을 넘긴다.
    public var incoming: Int = 0
    /// 보낸 신청이 답을 기다린다. 안드로이드 판돈 꺼짐이면 false.
    public var outgoing: Bool = false
    /// 혼자 — 오늘 순위표 내 줄(순위 nil = 순위 밖, 점수만).
    public var todayRank: Int? = nil
    public var todayScore: Int? = nil
    /// 1:1 — 내 전적(0판이면 딱지 없음).
    public var wins: Int = 0
    public var losses: Int = 0
    public var draws: Int = 0
    /// 〔B15〕 `since` 부터 14일 안(`GamesHubCatalog.isNew`).
    public var isNew: Bool = false

    public init(
        blocked: Bool = false, busyElsewhere: Bool = false, mine: Bool = false, myTurn: Bool = false, incoming: Int = 0, outgoing: Bool = false,
        todayRank: Int? = nil, todayScore: Int? = nil, wins: Int = 0, losses: Int = 0, draws: Int = 0, isNew: Bool = false
    ) {
        self.blocked = blocked; self.busyElsewhere = busyElsewhere; self.mine = mine; self.myTurn = myTurn
        self.incoming = incoming; self.outgoing = outgoing; self.todayRank = todayRank; self.todayScore = todayScore
        self.wins = wins; self.losses = losses; self.draws = draws; self.isNew = isNew
    }
}

/// 칸 딱지(칸마다 하나만 — §3-1). '새 게임'(제안 7번)은 아직 정하지 않아 없다.
public enum GamesHubBadge: Equatable, Sendable {
    case locked
    case myTurn
    case inMatch
    case inRoom
    case incoming(Int)
    case invites(Int)
    case outgoing
    /// 〔B15〕 '새 게임'(§3-1 7번 — 기록 딱지보다 앞).
    case newGame
    case todayRank(rank: Int?, score: Int)
    case record(wins: Int, losses: Int, draws: Int)
    case players(String)

    /// 칸 위 짧은 글.
    public var short: String {
        switch self {
        case .locked: GamesHubText.locked
        case .myTurn: GamesHubText.myTurn
        case .inMatch: GamesHubText.inMatch
        case .inRoom: GamesHubText.inRoom
        case let .incoming(n): GamesHubText.incomingShort(n)
        case let .invites(n): GamesHubText.invitesShort(n)
        case .outgoing: GamesHubText.outgoingShort
        case .newGame: GamesHubText.newGame
        case let .todayRank(rank, score): GamesHubText.todayShort(rank: rank, score: score)
        case let .record(w, l, _): GamesHubText.recordShort(wins: w, losses: l)
        case let .players(p): p
        }
    }

    /// 읽는 말(보이스오버 · TalkBack). 잠김의 까닭(그룹 이름)은 기기 그룹 제한 글이 붙인다.
    public var spoken: String {
        switch self {
        case .locked: GamesHubText.locked
        case .myTurn: GamesHubText.myTurn
        case .inMatch: GamesHubText.inMatch
        case .inRoom: GamesHubText.inRoom
        case let .incoming(n): GamesHubText.incomingSpoken(n)
        case let .invites(n): GamesHubText.invitesSpoken(n)
        case .outgoing: GamesHubText.outgoingSpoken
        case .newGame: GamesHubText.newGame
        case let .todayRank(rank, score): GamesHubText.todaySpoken(rank: rank, score: score)
        case let .record(w, l, d): GamesHubText.recordSpoken(wins: w, losses: l, draws: d)
        case let .players(p): GamesHubText.playersSpoken(p)
        }
    }

    /// 글을 강조색(라벤더) + 점으로 — 할 일(받은 신청 · 초대 · 내 차례).
    public var isTodo: Bool {
        switch self {
        case .myTurn, .incoming, .invites: true
        default: false
        }
    }
}

/// 칸 상태 = 딱지 하나 + 흐림 + 들어갈 수 있는가.
public struct GamesHubTileState: Equatable, Sendable {
    public let badge: GamesHubBadge?
    /// 그림 · 이름 불투명도 .45(잠김 · 다른 판으로 막힘).
    public let dimmed: Bool
    /// 누르면 들어가는가(잠김 · 막힘이면 토스트만).
    public let opens: Bool

    /// §3-1 차례: 잠김 → 다른 판으로 막힘(딱지 없음) → 내 차례 → 내 판 → 받은 신청 · 초대 → 보낸 신청 → 새 게임 → 기록 → 없음.
    public static func resolve(_ entry: GamesHubEntry, _ f: GamesHubTileFacts) -> GamesHubTileState {
        if f.blocked { return GamesHubTileState(badge: .locked, dimmed: true, opens: false) }
        if f.busyElsewhere && !f.mine { return GamesHubTileState(badge: nil, dimmed: true, opens: false) }
        let badge: GamesHubBadge?
        if f.mine && f.myTurn {
            badge = .myTurn
        } else if f.mine {
            badge = entry.group == .multi ? .inRoom : .inMatch
        } else if f.incoming > 0 && entry.group != .solo {
            badge = entry.group == .multi ? .invites(f.incoming) : .incoming(f.incoming)
        } else if f.outgoing && entry.group == .duel {
            badge = .outgoing
        } else if f.isNew {
            badge = .newGame
        } else {
            switch entry.group {
            case .solo: badge = f.todayScore.map { .todayRank(rank: f.todayRank, score: $0) }
            case .duel: badge = f.wins + f.losses + f.draws > 0 ? .record(wins: f.wins, losses: f.losses, draws: f.draws) : nil
            case .multi: badge = entry.players.map { .players($0) }
            }
        }
        return GamesHubTileState(badge: badge, dimmed: false, opens: true)
    }

    /// 무리 안 차례(§2-4): 받은 신청 · 초대 딱지 칸이 맨 앞 → '새 게임' 딱지 칸(B15) → 나머지 자리 그대로. 각 무더기 안은 목록 차례.
    public static func ordered<T>(_ items: [T], state: (T) -> GamesHubTileState) -> [T] {
        let todo = items.filter { isRequest(state($0).badge) }
        let rest = items.filter { !isRequest(state($0).badge) }
        return todo + rest.filter { state($0).badge == .newGame } + rest.filter { state($0).badge != .newGame }
    }

    private static func isRequest(_ badge: GamesHubBadge?) -> Bool {
        switch badge {
        case .incoming, .invites: true
        default: false
        }
    }
}

/// 칸 · 무리 머리 · 띠 글 한곳(GAMES-HUB §4).
public enum GamesHubText {
    public static let groupSolo = "혼자"
    public static let groupDuel = "1:1 대결"
    public static let groupMulti = "여럿이"
    public static let locked = "잠김"
    public static let myTurn = "내 차례"
    public static let inMatch = "대결 중"
    public static let inRoom = "방에 있어요"
    public static let outgoingShort = "신청 보냄"
    public static let outgoingSpoken = "보낸 신청의 답을 기다리고 있어요"
    public static let tileHint = "열어요"
    public static let bandHint = "판으로 가요"
    public static let duelBadge = "1:1"
    public static let newGame = "새 게임"

    public static func incomingShort(_ n: Int) -> String { "신청 \(n)" }
    public static func incomingSpoken(_ n: Int) -> String { "받은 신청 \(n)건" }
    public static func invitesShort(_ n: Int) -> String { "초대 \(n)" }
    public static func invitesSpoken(_ n: Int) -> String { "받은 초대 \(n)건" }
    /// 점수에 자리 구분 쉼표 없음(맥 게임 표기와 같다).
    public static func todayShort(rank: Int?, score: Int) -> String { rank.map { "\($0)위 · \(score)" } ?? "\(score)점" }
    public static func todaySpoken(rank: Int?, score: Int) -> String { rank.map { "오늘 최고 \(score)점, \($0)위" } ?? "오늘 최고 \(score)점" }
    public static func recordShort(wins: Int, losses: Int) -> String { "\(wins)승 \(losses)패" }
    public static func recordSpoken(wins: Int, losses: Int, draws: Int) -> String {
        "내 전적 \(wins)승 \(losses)패" + (draws > 0 ? " \(draws)무" : "")
    }
    public static func playersSpoken(_ players: String) -> String { "\(players)이 함께 해요" }

    /// 무리 머리 읽는 말 · 힌트.
    public static func groupSpoken(_ group: GamesHubGroup, count: Int) -> String { "\(group.title), 게임 \(count)개" }
    public static func groupHint(_ group: GamesHubGroup) -> String { "\(group.title) 게임을 모두 봐요" }

    /// 칸 읽는 말: "{전체 이름}, {딱지 긴 말}".
    public static func tileSpoken(_ entry: GamesHubEntry, badge: GamesHubBadge?) -> String {
        [entry.fullName, badge?.spoken].compactMap { $0 }.joined(separator: ", ")
    }

    /// 상금 줄 남은 시간 — 1시간 이상 "N시간 남음", 그 아래 "N분 남음"(1분마다 갱신).
    public static func prizeRemaining(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)시간 남음" : "\(max(minutes, 0))분 남음"
    }

    /// 진행 중 내 대결 띠: "{상대}과/와 대결 중"(받침 따라) · 여럿이 "{칸 이름} 방에서 기다리는 중".
    public static func bandVersus(_ opponent: String) -> String { "\(opponent)\(withParticle(opponent)) 대결 중" }
    public static func bandRoom(_ tileName: String) -> String { "\(tileName) 방에서 기다리는 중" }

    /// 받침이 있으면 '과', 없거나 한글이 아니면 '와'.
    static func withParticle(_ word: String) -> String {
        guard let last = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return "와" }
        return (last.value - 0xAC00) % 28 == 0 ? "와" : "과"
    }
}
