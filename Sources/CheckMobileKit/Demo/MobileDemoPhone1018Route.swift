#if DEBUG
import CheckCore
import Foundation

/// 데모 스크린샷 라우트 `games/mahjong…` · `games/alkkagi…`(폰 1.0.18 — 아잉 마작 · 1:1 알까기)를 **값으로 푼 것**(DEBUG 전용).
/// 왜 `Demo/` 안이고 파일 통째가 `#if DEBUG` 인가는 `MobileDemoTetrisRoute` 머리말과 같다(출시 게이트 · 맥 스위트가 값으로 재는 자리).
///
/// 두 게임 모두 **서버 없이 서는 장면만** 둔다 — 마작 혼자 연습(봇 셋)과 알까기 한 폰 연습은 기기 안에서만 돈다(픽스처가 필요 없다).
/// 시뮬레이터 화면을 손으로 누르지 않고(합성 입력 금지) 판 화면을 캡처로 확인하려고 만든 길이다.
///
/// | 라우트                    | 쌓는 화면   | 그 밖                                      |
/// | ------------------------- | ----------- | ------------------------------------------ |
/// | `games/mahjong`           | `.mahjong`  | 로비(픽스처 없음 — 빈 로비)                 |
/// | `games/mahjong/practice`  | `.mahjong`  | 로비가 서면 동풍전 · 시간 제한 없음 연습을 연다(가로 판) |
/// | `games/alkkagi`           | `.alkkagi`  | 로비(픽스처 없음 — 빈 로비)                 |
/// | `games/alkkagi/practice`  | `.alkkagi`  | 한 폰 둘이 번갈아 하는 연습 판을 연다        |
///
/// 실행:
/// ```
/// xcrun simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute games/mahjong/practice
/// ```
package struct MobileDemoPhone1018Route: Hashable, Sendable {
    package enum Scene: String, Hashable, Sendable, CaseIterable {
        case mahjongLobby = "games/mahjong"
        case mahjongPractice = "games/mahjong/practice"
        /// 끝난 4인 판의 결과 덮개(1.0.25 B14 캡처 — 서버 없이 끝난 판 상태 하나를 얹는다 · 나는 3등).
        case mahjongResult = "games/mahjong/result"
        case alkkagiLobby = "games/alkkagi"
        case alkkagiPractice = "games/alkkagi/practice"
        /// 아잉 줄다리기 새 판(1.0.26 · 디자인 확정 #d_GyLV4nDDYMBE) — 연습(살아 있는 판) · 서버 판 셋(시각을 멈춘 장면: 판 중 · 판 사이 쉼 · 이김 2:1).
        /// 새 로비(12-11 #d_SsvLtxgNl7Wz) — 픽스처 `Fixtures/games/_games-tug…` · `_games-yut…`(지어낸 사람 · 서버 시각 고정).
        case tugLobby = "games/tug"
        /// 같은 로비를 맨 아래(줄다리기 순위)까지 내린 모습.
        case tugLobbyBottom = "games/tug/bottom"
        case yutLobby = "games/yut"
        /// 내가 만든 방(방장 · 한 자리 빔 · 한 사람 부름).
        case yutRoom = "games/yut/room"
        case tugPractice = "games/tug/practice"
        case tugPlaying = "games/tug/match/playing"
        case tugBreak = "games/tug/match/break"
        case tugWon = "games/tug/match/won"
        /// 아잉 윷놀이 새 판(1.0.26) — 연습(살아 있는 판) · 만든 연습 상태 여섯(말 고름 · 던지는 중 · 결과 크게 · 업힘 · 잡기 · 이김).
        case yutPractice = "games/yut/practice"
        case yutPick = "games/yut/match/pick"
        /// 손가락 시험(12-22 검토 ②): 고른 수(개)의 도착 고리가 **내 말 위**(업기 자리) — 3 의 내 말이 5 의 내 말에 업힌다.
        case yutPickStack = "games/yut/match/pick-stack"
        /// 손가락 시험(12-22 검토 ②): 고른 수(걸)가 **나는 수**라 도착 고리가 참먹이(0)에 서고, 그 참먹이에 내 다른 말이 서 있다.
        case yutPickGoal = "games/yut/match/pick-goal"
        case yutThrow = "games/yut/match/throw"
        case yutLanded = "games/yut/match/landed"
        case yutStack = "games/yut/match/stack"
        case yutCapture = "games/yut/match/capture"
        case yutWon = "games/yut/match/won"

        /// 게임 탭이 쌓을 화면.
        package var destination: GamesDestination {
            switch self {
            case .mahjongLobby, .mahjongPractice, .mahjongResult: .mahjong
            case .alkkagiLobby, .alkkagiPractice: .alkkagi
            case .tugLobby, .tugLobbyBottom, .tugPractice, .tugPlaying, .tugBreak, .tugWon: .tug
            case .yutLobby, .yutRoom, .yutPractice, .yutPick, .yutPickStack, .yutPickGoal, .yutThrow, .yutLanded, .yutStack, .yutCapture,
                 .yutWon: .yut
            }
        }
    }

    package let scene: Scene

    /// 라우트 글자 → 값. 두 게임의 라우트가 아니면 nil(빈 칸 · 앞뒤 슬래시 · 대문자는 다듬는다 — 다른 데모 라우트와 같은 규약).
    package init?(demoRoute raw: String) {
        let path = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        guard let scene = Scene(rawValue: path) else { return nil }
        self.scene = scene
    }

    /// 마작 화면이 서면 연습을 열어야 하는가.
    package var opensMahjongPractice: Bool { scene == .mahjongPractice }

    /// 마작 화면이 서면 끝난 판 하나를 얹어야 하는가(결과 덮개 캡처).
    package var opensMahjongResult: Bool { scene == .mahjongResult }

    /// 알까기 화면이 서면 연습 판으로 시작하는가.
    package var opensAlkkagiPractice: Bool { scene == .alkkagiPractice }

    /// 줄다리기 로비를 순위까지 내려 두는가(캡처 — 손으로 넘기지 않는다).
    package var scrollsLobbyToBottom: Bool { scene == .tugLobbyBottom }

    /// 줄다리기 화면이 서면 세울 장면(없으면 nil).
    package var tugScene: Scene? {
        switch scene {
        case .tugPractice, .tugPlaying, .tugBreak, .tugWon: scene
        default: nil
        }
    }

    /// 윷놀이 화면이 서면 세울 장면(없으면 nil).
    package var yutScene: Scene? {
        switch scene {
        case .yutPractice, .yutPick, .yutPickStack, .yutPickGoal, .yutThrow, .yutLanded, .yutStack, .yutCapture, .yutWon: scene
        default: nil
        }
    }

    /// 윷 장면의 연습판 상태 · 멈춰 그릴 움직임(시작부터 초) · 첫 움직임을 골라 둘지. 연습 장면은 nil(새 판).
    package static func yutScene(_ scene: Scene) -> (game: YutGameState, event: GamesYutEvent?, elapsed: Double, picks: Bool)? {
        var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
        func at(_ pos: Int, prev: Int = -1) -> YutPiece { YutPiece(pos: pos, prev: prev) }
        let home = YutPiece()
        g.pieces = [[at(3), home, home, home], [at(5), at(13), at(13), home]]
        g.turnSeat = 0
        g.turnIndex = 6
        g.lastThrow = .gae
        switch scene {
        case .yutPick:
            g.phase = .moving
            g.pending = [.gae]
            g.throwsLeft = 0
            return (g, nil, 0, true)
        case .yutPickStack:
            g.pieces = [[at(3), at(5), home, home], [at(13), at(13), home, home]]
            g.phase = .moving
            g.pending = [.gae]
            g.throwsLeft = 0
            return (g, nil, 0, true)
        case .yutPickGoal:
            g.pieces = [[at(18), at(0, prev: 19), home, home], [at(5), at(13), home, home]]
            g.lastThrow = .geol
            g.phase = .moving
            g.pending = [.geol]
            g.throwsLeft = 0
            return (g, nil, 0, true)
        case .yutThrow, .yutLanded:
            g.phase = .moving
            g.pending = [.gae]
            g.throwsLeft = 0
            return (g, .thrown(.gae), scene == .yutThrow ? 0.62 : 1.75, false)
        case .yutStack:
            g.pieces = [[at(18), at(18), home, home], [at(5), at(13), at(13), home]]
            g.phase = .throwing
            g.pending = []
            g.throwsLeft = 1
            g.turnSeat = 1
            let move = GamesYutMove(side: 0, pieces: [1], from: 16, path: [17, 18], captured: [], stackedCount: 2)
            return (g, .moved(move), 0.95, false)
        case .yutCapture:
            g.pieces = [[at(5), home, home, home], [home, at(13), at(13), home]]
            g.phase = .throwing
            g.pending = []
            g.throwsLeft = 1
            let move = GamesYutMove(side: 0, pieces: [0], from: 3, path: [4, 5], captured: [(side: 1, piece: 0, at: 5)], stackedCount: nil)
            return (g, .moved(move), 0.6 + 0.36, false)
        case .yutWon:
            g.pieces = [[at(YutBoard.out), at(YutBoard.out), at(YutBoard.out), at(YutBoard.out)], [at(9), at(13), at(13), home]]
            g.phase = .throwing
            g.pending = []
            g.winnerSide = 0
            return (g, nil, 0, false)
        default:
            return nil
        }
    }

    /// 줄다리기 서버 판 장면의 state 원문(서버 `tug__state` 모양 · 나 = 신청자). `nowMs` = 지금 서버 시각.
    package static func tugStateJSON(_ scene: Scene, myID: String, nowMs: Double) -> String? {
        let opponent = "00000000-0000-4000-8000-0000000000d2"
        let me: [Int?] = [0, 30, nil, 80, -20, 0, 140, 10, 0, 40, -60, 0, 20, nil, 0, 10, 0]
        let them: [Int?] = [60, nil, 90, 150, nil, 30, 0, nil, 120, 80, nil, 40, 0, 160, nil, 90]
        func arr(_ a: [Int?]) -> String { "[" + a.map { $0.map(String.init) ?? "null" }.joined(separator: ",") + "]" }
        func zeros(_ n: Int) -> String { "[" + Array(repeating: "0", count: n).joined(separator: ",") + "]" }
        let status: String
        var start: Double
        var round = 2
        var results = #"["me"]"#
        var tail = #""result": null, "winner": null, "end_reason": null, "final": null"#
        var meHits = me
        var opHits = them
        switch scene {
        case .tugPlaying:
            status = "active"
            start = nowMs - 8_700
        case .tugBreak:
            status = "active"
            start = nowMs + 2_400
            meHits = []
            opHits = []
        case .tugWon:
            status = "finished"
            start = nowMs - 30_000
            round = 3
            results = #"["me","op","me"]"#
            tail = #""result": "challenger_win", "winner": "\#(myID)", "end_reason": "rounds", "final": {"pos": 15, "decided_beat": 12}"#
        default:
            return nil
        }
        return """
        {"match_id": "aaaaaaaa-0000-4000-8000-00000000d0d0", "status": "\(status)", "stake": 5,
         "server_now_ms": \(Int(nowMs)), "accepted_at_ms": \(Int(start - 5000)), "start_at_ms": \(Int(start)),
         "beats": 41, "line": 15, "duration_ms": 20000, "report_ms": 1000, "countdown_ms": 3000,
         "rounds": 3, "round_no": \(round), "round_break_ms": 4000, "round_results": \(results),
         "me": {"id": "\(myID)", "display_name": "나", "ready": true, "seq": 9, "hits": \(arr(meHits)), "extras": \(zeros(meHits.count))},
         "opponent": {"id": "\(opponent)", "display_name": "솜사탕", "ready": true, "seq": 9, "hits": \(arr(opHits)), "extras": \(zeros(opHits.count))},
         \(tail), "my_device": null, "frames": null, "ruby_balance": 120}
        """
    }
}
/// `games/mahjong/result` 의 끝난 판 — 맥 시험 픽스처 `mahjong_state__finished`(실서버에서 뜬 끝난 판)의 state 에 이름만 데모 이름으로 바꾼 것.
package enum MobileDemoMahjongResult {
    package static func payload() -> MahjongStatePayload? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(MahjongStatePayload.self, from: Data(json.utf8))
    }

    private static let json = #"{"match":{"id":"d33f2d85-6a64-4c5f-b5ed-bccd5a8781e8","seq":2,"host":{"id":"03364ce8-1ea1-4e35-b88d-bc7b138b8fd7","character":null,"avatar_url":null,"display_name":"아잉러"},"honba":0,"phase":"finished","round":0,"stake":5,"format":"tonpuu","status":"finished","base_ms":5000,"hand_no":0,"kyotaku":0,"grace_ms":1000,"extension":false,"is_public":false,"kan_count":0,"turn_seat":null,"wake_seat":null,"created_ms":1793699162353,"end_reason":"target_reached","hand_index":0,"started_ms":1793699162359,"wake_at_ms":null,"dealer_seat":0,"finished_ms":1793699162364,"backup_at_ms":null,"bank_full_ms":20000,"next_hand_ms":null,"wall_remaining":null,"dora_indicators":[113],"room_expires_ms":1793699762353},"seats":[{"away":false,"user":{"center":null,"user_id":"31fb4f28-175e-4936-9405-e5374f7d79fa","character":null,"avatar_url":null,"display_name":"초코칩"},"wind":"E","melds":[],"score":32000,"payout":15,"riichi":false,"deleted":false,"seat_no":0,"discards":[],"is_dealer":true,"final_rank":1,"hand_count":14,"final_score":32000},{"away":false,"user":{"center":null,"user_id":"0dbc7c77-d6ed-4350-a19e-c69c99b44da1","character":null,"avatar_url":null,"display_name":"민트별"},"wind":"S","melds":[],"score":28000,"payout":5,"riichi":false,"deleted":false,"seat_no":1,"discards":[],"is_dealer":false,"final_rank":2,"hand_count":13,"final_score":28000},{"away":false,"user":{"center":null,"user_id":"03364ce8-1ea1-4e35-b88d-bc7b138b8fd7","character":null,"avatar_url":null,"display_name":"아잉러"},"wind":"W","melds":[],"score":22000,"payout":0,"riichi":false,"deleted":false,"seat_no":2,"discards":[],"is_dealer":false,"final_rank":3,"hand_count":13,"final_score":22000},{"away":false,"user":{"center":null,"user_id":"88789e03-03c1-4108-a706-38675345dc7c","character":null,"avatar_url":null,"display_name":"구름빵"},"wind":"N","melds":[],"score":18000,"payout":0,"riichi":false,"deleted":false,"seat_no":3,"discards":[],"is_dealer":false,"final_rank":4,"hand_count":13,"final_score":18000}],"events":[],"members":[],"my_away":null,"my_hand":[11,20,21,22,27,32,44,59,66,92,93,95,120],"my_seat":2,"my_drawn":null,"my_waits":[],"last_hand":null,"reactions":[],"my_furiten":[],"my_decision":null,"ruby_balance":95,"server_now_ms":1793699162365}"#
}
#endif
