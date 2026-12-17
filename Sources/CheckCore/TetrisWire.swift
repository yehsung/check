import Foundation

// 1:1 테트리스 RPC 의 와이어 타입(요청·응답)과 서비스 호출 10개 — `/rest/v1/rpc/tetris_*` (v0.3.60 · 관전 둘은 v0.3.64).
// 계약의 정본은 설계서 §2.4·§2.5 이고, 서버 레인이 같은 계약으로 SQL(20261021120000_tetris_duel.sql)을 쓴다.
// **키 이름을 바꾸지 마라** — 디코더가 snake_case → camelCase 로 접으므로 `garbage_sent` 는 `garbageSent` 다.
//
// ── 오목·체스 와이어의 규약을 그대로 베낀다 ──
//  ① **status 만 필수이고 나머지는 전부 Optional 이다.** 비옵셔널 한 칸이면 서버가 키를 늘리기 전·db push 전 창에서
//     디코드가 통째로 throw 해 대결 창이 죽는다. nil 은 "모른다" 다.
//  ② **모르는 status 는 `.unknown` 으로 접는다.** 서버가 어휘를 넓히는 날 디코드 실패로 떨어지면 실패 이유가
//     통째로 사라진다 — 접으면 화면은 일반 실패 문구를 말한다(문구 표는 `TetrisDuelNoticeText` 한 곳).
//  ③ 시각은 전부 epoch **밀리초**이고 `Double` 로 읽는다. 기기 시계 보정은 스토어 몫이다.
//  ④ 요청 본문은 **빈 `{}` 가 아니다** — `p_protocol` 을 언제나 싣는다(PostgREST 는 본문의 키 집합으로 함수를 고른다).
//
// ── 테트리스가 체스와 다른 자리 ──
//  · **상태는 `state` 키에 들어온다(펼치지 않는다).** 체스는 상태를 최상위에 펼치고 `state` 에 한 번 더 실었지만
//    테트리스는 `{status, state}` 한 모양이다. 그래서 응답 타입은 `state` 키를 그대로 읽는다.
//  · **로비가 신청을 통째로 준다.** `me.incoming` 은 배열(`{match_id, from{id,display_name}, stake, expires_at_ms}`),
//    `me.outgoing` 은 하나(`to`) — 체스처럼 id 만 받아 상태를 한 번 더 부르지 않는다.
//  · 사람 행의 id 키가 `user_id` 가 아니라 **`id`** 다(로비 users · 순위 rows · state me/opponent 전부).
//  · 비로그인은 `unauthorized` 가 아니라 **`not_signed_in`** 이다.

/// 테트리스 RPC 프로토콜 버전. 서버 `tetris_protocol()` 이 1 이고, 이보다 **작으면** `unsupported_client` 다.
package nonisolated enum TetrisWire {
    package static let protocolVersion = 1
    /// 판 표시 프레임을 아는 기기가 **`tetris_report` 에만** 싣는 번호(명세 §11 서버 층 — 자리 단위 능력 협상).
    /// 서버는 이 값을 `tetris_players.frames_v` 에 같은 UPDATE 로 적고, 두 자리가 모두 2 를 보냈고 서버 스위치가 켜져 있으면
    /// `state.frames` 를 내린다. **`protocolVersion` 을 2로 올리지 마라** — 서버 `tetris_protocol()` 은 1 그대로이고 비교가 `<` 라
    /// 2 는 통과하지만, 그 상수를 올리면 다른 아홉 요청도 2 를 싣는다(서버가 그 값을 안 보더라도 "보고에만"이 계약이다).
    package static let framesProtocolVersion = 2

    /// `tetris_report` 의 `p_protocol`. 프레임 소켓을 실제로 열 수 있는 기기(프레임 켠 빌드 + `RealtimeFeature.isEnabled`)만 2 다 —
    /// 소켓을 못 여는 기기가 2를 보내면 상대가 헛되이 소켓을 연다(§11).
    package static func reportProtocol(framesCapable: Bool) -> Int {
        framesCapable ? framesProtocolVersion : protocolVersion
    }
}

/// 테트리스 RPC 의 status 어휘. **모르는 값은 `.unknown`** 이다(머리말 ②). 집합은 설계서 §2.4 에서 베꼈다.
package nonisolated enum TetrisRPCStatus: String, Equatable, Hashable, Sendable, Decodable {
    case ok
    case notSignedIn = "not_signed_in"
    case unsupportedClient = "unsupported_client"
    case invalid
    case blackout
    case targetFocused = "target_focused"
    case targetOutdated = "target_outdated"
    case busy
    case targetBusy = "target_busy"
    case alreadyPending = "already_pending"
    case insufficient
    case notFound = "not_found"
    case notPending = "not_pending"
    case expired
    case notActive = "not_active"
    /// 보고 seq 가 서버 저장값 이하이거나 판이 active 가 아니다. **쓰지 않았고** `state` 는 실려 온다 —
    /// 클라가 할 일은 그 상태를 옮기고 seq 를 따라잡는 것 하나다.
    case stale
    /// 보고·기권이 **이 판을 연 기기의 것이 아니다**(서버 20261103124000 — 한 판 한 기기). 같은 계정의 다른 기기가 신청·수락한
    /// 판이거나, 보낸 누계(지운 줄·공격)가 서버 값보다 뒤로 갔다. 서버는 **쓰지도 정산하지도 않았고** `state` 는 실려 온다.
    /// 클라는 판 루프를 멈추고 그 판에서 물러난다(`yieldMatchToOtherDevice`). 옛 코어(≤ 0.3.68)는 `.unknown` 으로 접는다.
    case otherDevice = "other_device"
    /// 부르는 사람이 이용 정지다(그룹 개편 계약 판 1 §13-7 · 대결 05e — 두 모드 다). 신청 · 수락(수락만 — 거절 · 취소는 열림) · 대기방이
    /// 맨 앞에서 낸다. 문구는 대결 8종 공용 `DuelGroupText.suspended`(안드로이드 판 10 과 같은 글).
    case suspended
    /// 〔GGL v2 §6〕 나와 이 사람이 함께 든 그룹이 이 게임을 막았다(같은 그룹 사람끼리 — 보는 사람 기준 · 그룹 이름은 응답에 없다). 켜짐일 때만 온다.
    /// 기존 문(정지 · 옛 판 · 잘못된 값 · 시간 · 집중 · 상대 옛 판) 뒤, `busy` 앞. 글은 `GameBlockText` — 받으면 `team_mine` 을 다시 읽는다.
    case gameBlocked = "game_blocked"
    /// 〔GGL v1 이름 — v2 서버는 보내지 않는다〕 옛 서버가 보내도 `game_blocked` 와 같은 글(`GameBlockText.targetBlocked`).
    case targetGameBlocked = "target_game_blocked"
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(계약 CONTRACT-game-switch §4 — 새 판 시작만 막는다 · 거절 · 취소 · 판 중은 그대로).
    /// 그룹 막기(`game_blocked`)보다 먼저 온다. 글은 `GameSwitchText.off` — 받으면 `GameBlockHook` 이 스위치를 다시 읽게 한다.
    case gameOff = "game_off"
    case unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TetrisRPCStatus(rawValue: raw) ?? .unknown
    }
}

// MARK: - 요청 본문

/// tetris_lobby / tetris_ranking 본문. { p_protocol }.
package struct TetrisProtocolRequest: Encodable {
    package var pProtocol = TetrisWire.protocolVersion
}

/// tetris_challenge 본문. { p_protocol, p_opponent, p_stake }.
package struct TetrisChallengeRequest: Encodable {
    package var pProtocol = TetrisWire.protocolVersion
    package let pOpponent: String
    package let pStake: Int
}

/// tetris_cancel / tetris_state / tetris_resign 본문. { p_protocol, p_match_id }.
package struct TetrisMatchRequest: Encodable {
    package var pProtocol = TetrisWire.protocolVersion
    package let pMatchId: String
}

/// tetris_respond 본문. { p_protocol, p_match_id, p_accept }.
package struct TetrisRespondRequest: Encodable {
    package var pProtocol = TetrisWire.protocolVersion
    package let pMatchId: String
    package let pAccept: Bool
}

/// tetris_report 본문(하트비트 겸 — 기본 1초, 판 표시 프레임이 양쪽에서 확인된 동안 3초). 값은 전부 **누계**라 한 보고가 사라져도
/// 다음 보고가 같은 사실을 다시 싣는다. `p_seq` 가 서버 저장값 이하면 `stale` 로 버려진다(쓰지 않는다).
/// `p_protocol` 은 이 요청만 1 또는 2 다(`TetrisWire.reportProtocol(framesCapable:)`) — 다른 요청은 언제나 1.
package struct TetrisReportRequest: Encodable {
    package var pProtocol: Int
    package let pMatchId: String
    package let pSeq: Int
    /// 보이는 판 200글자(`TetrisDuelBoard`).
    package let pBoard: String
    package let pLines: Int
    package let pGarbageSent: Int
    package let pGarbageApplied: Int
    package let pPending: Int
    package let pToppedOut: Bool

    /// - Parameter framesCapable: 이 기기가 판 표시 프레임 소켓을 열 수 있다. 참이면 `p_protocol` 2, 아니면 1(기본 — 옛 본문과 같은 키·값이다).
    package init(matchID: String, report: TetrisDuelReport, framesCapable: Bool = false) {
        pProtocol = TetrisWire.reportProtocol(framesCapable: framesCapable)
        pMatchId = matchID
        pSeq = report.seq
        pBoard = report.board
        pLines = report.lines
        pGarbageSent = report.garbageSent
        pGarbageApplied = report.garbageApplied
        pPending = report.pending
        pToppedOut = report.toppedOut
    }
}

// MARK: - 응답 행

/// 이름 정도만 실린 사람(신청의 `from`·`to` · 로비 matches 의 `a`·`b`).
package struct TetrisPeerRow: Decodable, Equatable, Sendable {
    package var id: String?
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?

    package init(id: String? = nil, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
    }
}

/// 로비 `users[]` 한 줄. `capable` 이 nil 이면 **불가**로 읽는다(스토어) — 모르는 상대에게 신청해
/// `target_outdated` 를 받는 것보다 낫다.
package struct TetrisUserRow: Decodable, Equatable, Sendable {
    /// 그룹 개편(받기만): 나와 함께 든 그룹 id(`reach__peers` — 그룹 밖 · legacy 는 빈 배열 · 옛 서버는 nil).
    package var teamIds: [String]?
    /// 그룹 개편(받기만): 'operator' = 운영자 계정(`person__card` — 흉내 낸 별명과 구별).
    package var badge: String?
    package var id: String?
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var isWorking: Bool?
    /// 오목·체스·테트리스 중 하나라도 진행 중인가(서버 `chess__busy` — 한 사람은 한 판만).
    package var inMatch: Bool?
    package var capable: Bool?
    package var focusMode: Bool?
    /// 〔GGL §6-1〕 이 사람은 이 게임을 못 한다(그가 든 그룹이 막음 — 켜짐일 때만 · 그룹 이름 없음). **목록에서 빼지 않는다** —
    /// 화면은 흐리게 · '이 게임 못 함'(`GameBlockText.lobbyUserBlocked`) · 신청 단추를 막는다. 칸이 없으면 막지 않음.
    package var gameBlocked: Bool?
}

/// 신청 한 건. 받은 것은 `from`, 보낸 것은 `to` 가 실린다.
package struct TetrisInviteRow: Decodable, Equatable, Sendable {
    package var matchId: String?
    package var from: TetrisPeerRow?
    package var to: TetrisPeerRow?
    package var stake: Int?
    package var expiresAtMs: Double?
}

/// 로비 `me`.
package struct TetrisLobbyMe: Decodable, Equatable, Sendable {
    package var rubyBalance: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var activeMatchId: String?
    package var incoming: [TetrisInviteRow]?
    package var outgoing: TetrisInviteRow?
}

/// 로비 "지금 대결 중" 한 줄. 판 내용은 없다(관전 화면이 `tetris_watch` 로 따로 읽는다). a/b 는 uuid 오름차순이다.
package struct TetrisLobbyMatchRow: Decodable, Equatable, Sendable {
    package var id: String?
    package var a: TetrisPeerRow?
    package var b: TetrisPeerRow?
    package var stake: Int?
    package var startedAtMs: Double?
    /// 지금 이 판을 보고 있는 사람 수(v0.3.64 — `match__watchers`). **옛 서버엔 없다 → nil → 0 으로 읽는다.**
    package var watchers: Int?
}

/// tetris_lobby 응답.
package struct TetrisLobbyResponse: Decodable, Equatable, Sendable {
    package let status: TetrisRPCStatus
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var me: TetrisLobbyMe?
    package var users: [TetrisUserRow]?
    package var matches: [TetrisLobbyMatchRow]?
}

/// 판 상태의 한 사람(`me`·`opponent` 같은 모양). 부르는 사람 기준이다.
package struct TetrisPlayerRow: Decodable, Equatable, Sendable {
    package var id: String?
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    /// 첫 보고(준비)를 냈는가.
    package var ready: Bool?
    /// 서버에 저장된 마지막 보고 번호.
    package var seq: Int?
    /// 보이는 판 200글자(아직 보고가 없으면 null).
    package var board: String?
    package var lines: Int?
    /// 보낸 공격 누계(서버가 단조·상한으로 자른 값).
    package var garbageSent: Int?
    /// 상대 공격 중 받아들였다고 보고한 누계.
    package var garbageApplied: Int?
    package var pending: Int?
    package var lastSeenMs: Double?
    package var toppedOut: Bool?
}

/// 판 상태 묶음(§2.5) — report · state · respond · resign 공통. `me`/`opponent` 는 부르는 사람 기준이다.
package struct TetrisStatePayload: Decodable, Equatable, Sendable {
    package var matchId: String?
    /// 'pending' | 'active' | 'finished' | 'declined' | 'cancelled' | 'expired'.
    package var status: String?
    package var stake: Int?
    /// 수락 때 서버가 뽑은 판 시드(0…2147483647). 두 사람이 같은 값으로 엔진을 만든다 → 조각 순서가 같다.
    package var seed: Int?
    package var serverNowMs: Double?
    package var acceptedAtMs: Double?
    /// null = 아직 둘 다 준비하지 않았다.
    package var startAtMs: Double?
    /// 수락 + 30초. 그때까지 둘 다 준비하지 않으면 서버가 무승부(no_show)로 판돈을 돌려준다.
    package var readyDeadlineMs: Double?
    /// start_at + 480초(판 상한).
    package var maxEndMs: Double?
    package var finishedAtMs: Double?
    package var me: TetrisPlayerRow?
    package var opponent: TetrisPlayerRow?
    /// 'challenger_win' | 'opponent_win' | 'draw' — 내 기준이 아니다. 내 승패는 `winner` 로 가른다.
    package var result: String?
    /// 이긴 사람의 uuid(무승부면 null).
    package var winner: String?
    package var endReason: String?
    package var rubyBalance: Int?
    /// 지금 **내 판**을 보고 있는 사람 수(v0.3.64 — 빌더 `tetris__state` 가 싣는다). 옛 서버엔 없다 → nil → 0.
    package var watchers: Int?
    /// 이 판의 내 자리를 **이 기기가** 두는가(서버 20261103124000 — 부르는 토큰의 로그인 세션을 그 자리를 연 세션과 견준다).
    /// 'this' | 'other' | nil. nil 은 "모른다" 다(옛 서버 · 기록 없는 판 · 세션 없는 토큰) — 스토어가 '이 기기가 연 판' 기록으로 가른다.
    package var myDevice: String?
    /// 판 표시 프레임(명세 §11·§12-4). 진행 중 판에서 서버 스위치가 켜져 있고 **두 자리 모두** 프레임을 아는 기기(`p_protocol` 2)가
    /// 마지막으로 보고했고 이 기기가 그 판을 두면 `{on:true, topic:"tetris:<match>"}`, 아니면 null. 옛 서버엔 없다 → nil → 끔(1초 보고).
    package var frames: TetrisFramesRow?
}

/// `state.frames` 한 칸. **전 칸 Optional 이고 디코드가 절대 throw 하지 않는다** — 이 칸이 깨져 와도(타입이 다르다 · 객체가 아니다)
/// 판 상태 전체가 디코드 실패로 죽으면 대결 창이 죽는다(머리말 ①). 깨진 칸은 "꺼짐"으로 읽는다(1초 보고 = 지금과 같다).
package struct TetrisFramesRow: Decodable, Equatable, Sendable {
    package var on: Bool?
    /// 조인할 토픽(접두사 `realtime:` 없음). **서버가 조립한 글자를 그대로 쓴다** — 클라가 만들면 한쪽만 고쳐지는 날 조용히 죽는다
    /// (`RealtimeTransport.swift` 머리말 채널명 규약).
    package var topic: String?

    package init(on: Bool? = nil, topic: String? = nil) {
        self.on = on
        self.topic = topic
    }

    private enum CodingKeys: String, CodingKey { case on, topic }

    package init(from decoder: any Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        on = try? container?.decodeIfPresent(Bool.self, forKey: .on)
        topic = try? container?.decodeIfPresent(String.self, forKey: .topic)
    }

    /// 켜졌으면 조인할 토픽, 아니면 nil. `tetris:` 로 시작하지 않는 토픽은 꺼짐으로 읽는다 — 프레임을 `poke:` 채널에 쓰면 구버전 맥이
    /// 프레임마다 take_pokes 를 한 번 더 부른다(§4). 접두사가 바뀌면 프레임이 안 열릴 뿐 판은 1초 보고로 그대로 돈다(안전한 쪽).
    package var activeTopic: String? {
        guard on == true, let topic, topic.hasPrefix(Self.topicPrefix), topic.count > Self.topicPrefix.count else { return nil }
        return topic
    }

    /// 서버 `'tetris:' || m.id::text` 의 접두사.
    package static let topicPrefix = "tetris:"
}

/// 쓰기·조회 공용 응답(challenge · cancel · respond · report · state · resign).
/// 상태는 **`state` 키**에 실려 온다(머리말 — 펼치지 않는다).
package struct TetrisActionResponse: Decodable, Equatable, Sendable {
    package let status: TetrisRPCStatus
    package var state: TetrisStatePayload?
    /// respond ok — 수락이면 true, 거절이면 false.
    package var accepted: Bool?
    /// challenge ok / already_pending.
    package var matchId: String?
    package var expiresAtMs: Double?
    /// insufficient — 'me' | 'challenger'(respond 만).
    package var side: String?
    package var need: Int?
    package var have: Int?
    /// invalid — 서버가 받는 판돈 집합.
    package var stakes: [Int]?
    /// not_pending — 그때 판의 status(로그용).
    package var matchStatus: String?
    package var rubyBalance: Int?
    package var serverNowMs: Double?
}

// MARK: - 관전 (v0.3.64)

/// 관전 응답의 사람 한 칸(`a.user` · `b.user`). 대국자 전용 칸이 **하나도 없다** — 관전 봉투는 참가자가 불러도 같은 모양이다.
/// `center` 는 서버가 싣지만 `TetrisDuelUser` 에 자리가 없어 지금은 읽기만 한다(계약 기록용).
package struct TetrisWatchUserRow: Decodable, Equatable, Sendable {
    package var id: String?
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var center: String?
}

/// 관전 응답의 `match`. **참가자 기준 값이 없다** — `my_*`·`ruby_balance`·`pending_for_me` 는 싣지 않는다.
///
/// ★ `result`/`reason` 은 **서버가 판을 닫았을 때만** 찬다. `status == "active"` 인데 시간이 다 돼 보여도
///   여기서 결과를 지어내지 마라 — 그 판은 대국자의 다음 조회나 매분 cron(`tetris_settle_expired`)이 닫는다.
package struct TetrisWatchMatchRow: Decodable, Equatable, Sendable {
    package var id: String?
    package var stake: Int?
    package var startedMs: Double?
    /// 'active' | 'finished'. 그 밖은 서버가 `not_found` 로 접는다.
    package var status: String?
    /// 'challenger_win' | 'opponent_win' | 'draw'. **a/b 는 uuid 순이라 이 값만으로 누가 이겼는지는 모른다**
    /// (관전 봉투에 challenger 표시가 없다 — 지어내지 말고 그대로 들고 있어라).
    package var result: String?
    /// 이긴 사람의 uuid. 무승부·진행 중이면 null. **승자를 아는 길은 이 칸 하나뿐이다** —
    /// `result` 로 역산하면 관전자에게 거짓말이 된다(위 주석). 서버 `chess`·`gomoku` 관전은 black_user/white_user
    /// 가 있어 자리를 알지만 테트리스 봉투는 a/b 가 uuid 순이라 이 칸이 없으면 영영 모른다.
    package var winner: String?
    package var reason: String?
    package var finishedMs: Double?
}

/// 관전 응답의 한 자리(`a` · `b`, **uuid 오름차순** — 색이 아니라 자리다).
package struct TetrisWatchSideRow: Decodable, Equatable, Sendable {
    package var user: TetrisWatchUserRow?
    /// `tetris_players.board` 그대로(200글자 또는 null). **가공하지 않는다** — 그리는 쪽이 읽는다.
    package var board: String?
    package var lines: Int?
    package var pending: Int?
    package var garbageSent: Int?
    package var toppedOut: Bool?
    package var lastSeenMs: Double?
}

/// `tetris_watch` · `tetris_watch_live` 응답(명세 §1.6). 둘은 **같은 모양**이고 `watchers` 한 칸만 다르다 —
/// `tetris_watch` 는 그 칸을 안 싣는다(nil → 0, 화면은 안 그린다).
package struct TetrisWatchResponse: Decodable, Equatable, Sendable {
    package let status: TetrisRPCStatus
    package var serverNowMs: Double?
    package var match: TetrisWatchMatchRow?
    package var a: TetrisWatchSideRow?
    package var b: TetrisWatchSideRow?
    /// `tetris_watch_live` 만 싣는다. 없으면 0 으로 읽는다(옛 서버·접힌 길).
    package var watchers: Int?
}

/// 순위표 한 줄. 순위는 **서버가 매긴 값**이고 배열 순서도 서버 것이다(재정렬 금지).
package struct TetrisRankRow: Decodable, Equatable, Sendable {
    package var rank: Int?
    package var id: String?
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var points: Int?
}

/// 순위표의 `me`(0판이면 rank null).
package struct TetrisRankingMe: Decodable, Equatable, Sendable {
    package var rank: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var points: Int?
}

/// tetris_ranking 응답.
package struct TetrisRankingResponse: Decodable, Equatable, Sendable {
    package let status: TetrisRPCStatus
    package var serverNowMs: Double?
    package var recordSinceMs: Double?
    package var me: TetrisRankingMe?
    package var rows: [TetrisRankRow]?
}

// MARK: - 서비스 호출

/// 테트리스 RPC 10개. 몸통은 공용 `duelRPC`(DuelRPC.swift) 하나다.
/// 교착 재시도는 **쓰기 전부 + 상태 조회**에 켠다(`tetris_state` 는 시간 판정 `tetris__due` 를 돌리고 지갑 잠금을 쥔다).
/// 로비·순위는 읽기 전용이라 끈다.
extension SupabaseWorkService {
    package func tetrisLobby(accessToken: String) async throws -> TetrisLobbyResponse {
        try await duelRPC("tetris_lobby", body: TetrisProtocolRequest(), accessToken: accessToken)
    }

    package func tetrisChallenge(
        accessToken: String, opponentID: String, stake: Int
    ) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_challenge", body: TetrisChallengeRequest(pOpponent: opponentID, pStake: stake),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    package func tetrisCancel(accessToken: String, matchID: String) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_cancel", body: TetrisMatchRequest(pMatchId: matchID),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    package func tetrisRespond(
        accessToken: String, matchID: String, accept: Bool
    ) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_respond", body: TetrisRespondRequest(pMatchId: matchID, pAccept: accept),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    /// 판 보고(하트비트 겸 — 기본 1초, 프레임 확인 중 3초). 첫 보고가 준비다.
    /// - Parameter framesCapable: 이 기기가 판 표시 프레임 소켓을 열 수 있다(프레임 켠 빌드 + `RealtimeFeature.isEnabled`).
    ///   참이면 이 요청만 `p_protocol` 2 를 싣는다(§11 — 서버가 `frames_v` 로 적는다).
    package func tetrisReport(
        accessToken: String, matchID: String, report: TetrisDuelReport, framesCapable: Bool = false
    ) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_report",
            body: TetrisReportRequest(matchID: matchID, report: report, framesCapable: framesCapable),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    /// 상태(참가자 전용). 읽기처럼 보이지만 서버가 시간 판정(침묵·상한·준비 마감)을 돌려 판을 닫을 수 있다.
    package func tetrisState(accessToken: String, matchID: String) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_state", body: TetrisMatchRequest(pMatchId: matchID),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    package func tetrisResign(accessToken: String, matchID: String) async throws -> TetrisActionResponse {
        try await duelRPC(
            "tetris_resign", body: TetrisMatchRequest(pMatchId: matchID),
            accessToken: accessToken, retriesDeadlockOnce: true)
    }

    package func tetrisRanking(accessToken: String) async throws -> TetrisRankingResponse {
        try await duelRPC("tetris_ranking", body: TetrisProtocolRequest(), accessToken: accessToken)
    }

    /// 관전 + 생존 신호(v0.3.64). 읽기 전용 `tetris_watch` 를 그대로 싣고 `watchers` 한 칸을 더한다.
    /// **`tetris_state` 를 대신 부르지 마라** — 참가자 게이트에 걸려 관전자는 not_found 만 받는다.
    /// 교착 재시도는 끈다(정산·잠금이 0건인 읽기 경로다 — ping 의 upsert 는 자기 한 행뿐이다).
    package func tetrisWatchLive(accessToken: String, matchID: String) async throws -> TetrisWatchResponse {
        try await duelRPC(
            "tetris_watch_live", body: TetrisMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    /// 관전(읽기 전용 · 관전자 수 없음). `tetris_watch_live` 가 아직 없는 서버로 한 번 접을 때 쓴다.
    package func tetrisWatch(accessToken: String, matchID: String) async throws -> TetrisWatchResponse {
        try await duelRPC(
            "tetris_watch", body: TetrisMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }
}
