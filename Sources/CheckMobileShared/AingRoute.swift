import Foundation

/// 폰 앱의 딥링크(`aingcheck://…`) ↔ 화면. 푸시·위젯·데모 실행 인자가 모두 이 값 하나로 화면을 연다.
///
/// URL 모양(SPEC-ios §3 의 다섯 개 + 탭·하위 화면):
///
///     aingcheck://now
///     aingcheck://messages                 aingcheck://message/<peer>
///     aingcheck://rankings/league|tokens|minigame
///     aingcheck://games                    aingcheck://games/timing|flappy|tetris|crossy
///     aingcheck://gomoku/lobby             aingcheck://gomoku/invite/<match>    aingcheck://gomoku/match[/<match>]
///     aingcheck://me                       aingcheck://me/shop    aingcheck://me/settings
///     aingcheck://feedback[/<report>]
///     aingcheck://g/<초대 코드>              https://aing-check.vercel.app/g/<초대 코드>(유니버설 링크 — 1.0.20)
///     aingcheck://teams                    aingcheck://team/<그룹>    aingcheck://team/<그룹>/chat|requests(1.0.20)
///     aingcheck://tetris|reversi|crossy|alkkagi|rummy|mahjong|chess/invite/<판>(대결 신청 · 방 초대 — 1.0.20)
///
/// 1.0.20 그룹 · 대결 신청 글자는 **안드로이드 판 10 과 같은 글자**다(check 개발 11-26 — 안드로이드 `AingRoute.kt` · WP-13).
/// 푸시는 글자가 아니라 `type` + id 로 오고 두 기기가 각자 이 글자로 바꾼다(계약 §5-2) — 글자를 맞춰 두면 링크 · 진단 · 문서가 한 벌이다.
/// 안드로이드에 없는 것은 `chess/invite/<판>` 하나다(서버는 이미 `chess_invite` 푸시를 보낸다 — 아이폰은 1.0.20 부터 연다).
///
/// 모르는 모양은 nil 이다(조용히 "지금" 탭으로 접지 않는다 — 푸시 페이로드가 틀렸다는 사실을 호출부가 알아야 한다).
public enum AingRoute: Hashable, Sendable {
    case now
    case messages
    case message(peerID: String)
    case rankings(RankingsBoard)
    case games
    case miniGame(MiniGame)
    case gomokuLobby
    case gomokuInvite(matchID: String)
    /// nil = 지금 진행 중인 판(데모·"대국으로 돌아가기").
    case gomokuMatch(matchID: String?)
    case me
    case shop
    /// nil = 제보 목록.
    case feedback(reportID: String?)
    case settings
    /// 그룹 초대 링크(1.0.20 · DV-14). 랜딩 `https://aing-check.vercel.app/g/<코드>` 가 유니버설 링크로 앱에 들어오면 이 값이다.
    /// 로그아웃 상태에서도 보관했다가 로그인 뒤 연다(`MobileAppModel.handleOpenURL`) — 남의 화면을 여는 링크가 아니라서.
    case groupInvite(code: String)
    /// 내 그룹 목록(`aingcheck://teams` — 1.0.20). 가입이 거절됐다는 푸시(team_join_result approved=false)가 연다.
    case myGroups
    /// 그 그룹(`team/<그룹>`) — 지금 탭에서 칩이 그 그룹을 고른다. 가입 승인 푸시가 연다.
    case group(teamID: String)
    /// 그 그룹 대화방(`team/<그룹>/chat`) — 메시지 탭. team_chat 푸시가 연다.
    case groupChat(teamID: String)
    /// 그 그룹의 가입 요청 목록(`team/<그룹>/requests`) — 지금 탭 › 그룹 화면 › 초대 시트. team_join_request 푸시가 연다.
    case groupRequests(teamID: String)
    /// 받은 대결 신청 · 방 초대(`<게임>/invite/<판>` — 1.0.20). 대결 신청 푸시가 연다. 오목은 지금처럼 `gomokuInvite` 다.
    case duelInvite(game: DuelGame, matchID: String)

    public enum RankingsBoard: String, CaseIterable, Sendable {
        case league, tokens, minigame
    }

    /// 딥링크가 여는 미니게임(`aingcheck://games/<rawValue>`).
    ///
    /// ⚠️ **이 열거와 `MiniGameKind.phoneCases` 는 언제나 같이 넓힌다.** 한쪽만 넓히면 `GamesStore.routeStep` 이
    /// 모르는 값을 **조용히 다른 게임으로 오배달**한다 — 값이 없으니 컴파일 경고도 안 난다.
    /// 예전에 그 접는 식이 `game == .timing ? .timingBar : .flappy` 였고, `tetris` 를 여기만 더했다면
    /// 테트리스 딥링크가 전부 플래피를 열었을 것이다. 지금은 `routeStep` 이 **빠짐없는 switch** 라
    /// 여기에 값을 더하면 거기가 컴파일 에러로 막는다 — 그 구조를 되돌리지 마라.
    public enum MiniGame: String, CaseIterable, Sendable {
        case timing, flappy
        /// v0.3.38(2026-09-23 폰 노출과 같은 커밋).
        case tetris
        /// 폰 1.0.15(길건너 아잉이 폰 노출과 같은 커밋 — `MiniGameKind.phoneCases` 와 **같이** 넓혔다).
        case crossy
        /// 2026-12-06 아잉 언덕 드라이브(폰 1.0.24 후보 — `MiniGameKind.phoneCases` 와 **같이** 넓혔다). 글자는 서버 `game` 값과 같다.
        case hill
        /// 폰 1.0.24(아잉 탱크 폰 노출과 같은 커밋 — `MiniGameKind.phoneCases` 와 **같이** 넓혔다).
        case tank
    }

    /// 대결 신청 링크의 게임(`<rawValue>/invite/<판>`). 글자는 안드로이드 판 10 과 같다 — 길건너는 `crossy`(푸시 kind 는 `crossy_duel_invite`).
    /// ★ `games/<…>` 가 아니라 게임 이름이 머리다: `games/tetris` 는 이미 **솔로** 테트리스 링크다(`MiniGame.tetris` — 위 주석).
    public enum DuelGame: String, CaseIterable, Sendable {
        case chess, tetris, reversi, crossy, alkkagi, rummy, mahjong
    }

    /// 그룹 문이 닫혀 있으면 지금 탭으로 접히는 라우트(안드로이드와 같은 규칙 — 접는 곳은 `MobileRouter.routeResolver`).
    /// 초대 링크(`groupInvite`)는 여기 없다 — 숨김 동안에도 받아 두고 지금 탭이 스스로 다룬다.
    public var isGroupRoute: Bool {
        switch self {
        case .myGroups, .group, .groupChat, .groupRequests: return true
        default: return false
        }
    }

    public static let scheme = "aingcheck"
    /// 초대 링크를 받는 랜딩 도메인 둘(연결 도메인 `applinks:` 두 줄과 같은 값). 이 호스트들의 `/g/<코드>` 만 받는다.
    /// 1.0.27 — 새 홈페이지 주소 `aing-check.com` 을 더한다(대표 #d_LCBeItklxsfC). 옛 주소는 이미 보낸 링크 때문에 남긴다.
    /// `www.` 는 받지 않는다(바깥 주소로 308 만 하고, 앱 링크 확인은 넘기기를 따라가지 않는다) — 안드로이드 판 16 과 같은 판정 표.
    public static let inviteHosts: Set<String> = ["aing-check.vercel.app", "aing-check.com"]

    /// 이 화면이 속한 탭.
    public var tab: AingTab {
        switch self {
        case .now, .groupInvite, .myGroups, .group, .groupRequests: return .now
        case .messages, .message, .groupChat: return .messages
        case .rankings: return .rankings
        case .games, .miniGame, .gomokuLobby, .gomokuInvite, .gomokuMatch, .duelInvite: return .games
        case .me, .shop, .feedback, .settings: return .me
        }
    }

    // MARK: URL ↔ 값

    public init?(url: URL) {
        if let invite = Self.inviteRoute(url) {
            self = invite
            return
        }
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        // aingcheck://message/<peer> 에서 host 가 "message", path 가 "/<peer>" 다.
        var segments: [String] = []
        if let host = url.host(percentEncoded: false), !host.isEmpty { segments.append(host) }
        segments.append(contentsOf: url.path(percentEncoded: false).split(separator: "/").map(String.init))
        guard let route = Self.parse(segments) else { return nil }
        self = route
    }

    /// `https://aing-check.com/g/<코드>` · `https://aing-check.vercel.app/g/<코드>`(대소문자 · 끝 `/` · 쿼리 · `:443` 무시) → `.groupInvite`.
    /// 다른 호스트(www · 꼬리 붙인 가짜 · 비슷한 이름) · 다른 포트 · 경로 · http 는 nil.
    private static func inviteRoute(_ url: URL) -> AingRoute? {
        guard url.scheme?.lowercased() == "https",
              let host = url.host(percentEncoded: false)?.lowercased(), inviteHosts.contains(host),
              url.port == nil || url.port == 443
        else { return nil }
        let parts = url.path(percentEncoded: false).split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0].lowercased() == "g", let code = safeID(parts[1]) else { return nil }
        return .groupInvite(code: code)
    }

    /// 데모 실행 인자(`-AingCheckDemoRoute messages/<peer>`)와 URL 이 같은 해석을 지난다.
    /// 데모 전용 표기(`messages/<peer>` · `games/gomoku/lobby` · `games/gomoku/match` · `me/feedback`)도 받는다.
    public init?(path: String) {
        guard let route = Self.parse(path.split(separator: "/").map(String.init)) else { return nil }
        self = route
    }

    private static func parse(_ raw: [String]) -> AingRoute? {
        var s = raw.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // 데모 표기 games/gomoku/… 는 gomoku/… 와 같다.
        if s.count >= 2, s[0].lowercased() == "games", s[1].lowercased() == "gomoku" {
            s.removeFirst()
        }
        guard let head = s.first?.lowercased() else { return nil }
        let rest = Array(s.dropFirst())
        if let game = DuelGame(rawValue: head) {
            guard rest.count == 2, rest[0].lowercased() == "invite" else { return nil }
            return safeID(rest[1]).map { .duelInvite(game: game, matchID: $0) }
        }
        switch (head, rest.count) {
        case ("now", 0): return .now
        case ("messages", 0): return .messages
        case ("messages", 1), ("message", 1):
            return safeID(rest[0]).map { .message(peerID: $0) }
        case ("rankings", 0): return .rankings(.league)
        case ("rankings", 1):
            return RankingsBoard(rawValue: rest[0].lowercased()).map { .rankings($0) }
        case ("games", 0): return .games
        case ("games", 1):
            return MiniGame(rawValue: rest[0].lowercased()).map { .miniGame($0) }
        case ("gomoku", 0): return .gomokuLobby
        case ("gomoku", 1):
            switch rest[0].lowercased() {
            case "lobby": return .gomokuLobby
            case "match": return .gomokuMatch(matchID: nil)
            default: return nil
            }
        case ("gomoku", 2):
            guard let id = safeID(rest[1]) else { return nil }
            switch rest[0].lowercased() {
            case "invite": return .gomokuInvite(matchID: id)
            case "match": return .gomokuMatch(matchID: id)
            default: return nil
            }
        case ("me", 0): return .me
        case ("me", 1):
            switch rest[0].lowercased() {
            case "shop": return .shop
            case "settings": return .settings
            case "feedback": return .feedback(reportID: nil)
            default: return nil
            }
        case ("g", 1): return safeID(rest[0]).map { .groupInvite(code: $0) }
        case ("teams", 0): return .myGroups
        case ("team", 1): return safeID(rest[0]).map { .group(teamID: $0) }
        case ("team", 2):
            guard let id = safeID(rest[0]) else { return nil }
            switch rest[1].lowercased() {
            case "chat": return .groupChat(teamID: id)
            case "requests": return .groupRequests(teamID: id)
            default: return nil
            }
        case ("feedback", 0): return .feedback(reportID: nil)
        case ("feedback", 1):
            return safeID(rest[0]).map { .feedback(reportID: $0) }
        default:
            return nil
        }
    }

    /// 정규 URL. `AingRoute(url: route.url) == route` 가 모든 값에서 성립한다(테스트가 못 박는다).
    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        let segments: [String]
        switch self {
        case .now: segments = ["now"]
        case .messages: segments = ["messages"]
        case .message(let peer): segments = ["message", peer]
        case .rankings(let board): segments = ["rankings", board.rawValue]
        case .games: segments = ["games"]
        case .miniGame(let game): segments = ["games", game.rawValue]
        case .gomokuLobby: segments = ["gomoku", "lobby"]
        case .gomokuInvite(let id): segments = ["gomoku", "invite", id]
        case .gomokuMatch(let id): segments = ["gomoku", "match"] + (id.map { [$0] } ?? [])
        case .me: segments = ["me"]
        case .shop: segments = ["me", "shop"]
        case .feedback(let id): segments = ["feedback"] + (id.map { [$0] } ?? [])
        case .settings: segments = ["me", "settings"]
        case .groupInvite(let code): segments = ["g", code]
        case .myGroups: segments = ["teams"]
        case .group(let id): segments = ["team", id]
        case .groupChat(let id): segments = ["team", id, "chat"]
        case .groupRequests(let id): segments = ["team", id, "requests"]
        case .duelInvite(let game, let id): segments = [game.rawValue, "invite", id]
        }
        components.host = segments[0]
        components.path = segments.count > 1 ? "/" + segments.dropFirst().joined(separator: "/") : ""
        return components.url ?? URL(string: "\(Self.scheme)://now")!
    }

    /// 경로에 실리는 id 는 서버 uuid·정수 id 모양만 받는다(`..`·공백·퍼센트 인코딩된 제어 문자는 거절).
    static func safeID(_ raw: String) -> String? {
        guard !raw.isEmpty, raw.count <= 64,
              raw.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        return raw
    }
}

/// 탭 다섯 개(SPEC-ios §3). 순서가 곧 탭 막대 순서다.
public enum AingTab: String, CaseIterable, Hashable, Sendable {
    case now, messages, rankings, games, me

    /// 탭 이름(한국어).
    public var title: String {
        switch self {
        case .now: return "지금"
        case .messages: return "메시지"
        case .rankings: return "순위"
        case .games: return "게임"
        case .me: return "나"
        }
    }

    /// SF Symbol 이름.
    public var systemImage: String {
        switch self {
        case .now: return "clock.fill"
        case .messages: return "bubble.left.and.bubble.right.fill"
        case .rankings: return "trophy.fill"
        case .games: return "gamecontroller.fill"
        case .me: return "person.crop.circle.fill"
        }
    }
}
