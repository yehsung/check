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

        /// 게임 탭이 쌓을 화면.
        package var destination: GamesDestination {
            switch self {
            case .mahjongLobby, .mahjongPractice, .mahjongResult: .mahjong
            case .alkkagiLobby, .alkkagiPractice: .alkkagi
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
