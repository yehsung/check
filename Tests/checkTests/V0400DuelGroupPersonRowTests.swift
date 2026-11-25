// 그룹 개편 대결 묶음 ③ 사람 칸 · 같은 그룹 신청 — 계약 §2-1 person__card(그룹 밖 = 별명 · 캐릭터만, 사진 · 상태메시지 · 근무 중 ·
// 집중 · 센터 = null) · §2-2 대결 신청 줄(그룹 밖 = 지금 '대상 없음' invalid) · 결정 SF-04 · DU-01.
// 없으면 어떤 결함이 초록으로 통과하는가:
//  · 그룹 밖 상대 줄의 null 칸 하나 때문에 로비 응답 전체가 디코드 실패 → 대기방에서 만난 상대 · 순위가 통째로 사라진다
//    → `lobbyRowsSurviveNullPersonFields` · `alkkagiOneBadRowDoesNotKillTheList`.
//  · 새 칸(team_ids · badge)이 들어와 디코드가 깨진다 → 같은 시험(받기만).
//  · group 모드에서 invalid 가 '신청할 수 없는 상대예요' 그대로면 사용자는 왜 막혔는지 모른다 → `sameGroupNoticeOnlyInGroupMode`
//    (스토어가 주입된 GroupGates 로 그 인자를 넘기는지는 V0400DuelGroupClientFixTests).
//  · legacy 에서 '같은 그룹' 문구가 나가면 켜는 날 전 사용자가 헷갈린다 → 같은 시험의 legacy 쪽.
import Foundation
import Testing
@testable import CheckCore

private func snake<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(type, from: Data(json.utf8))
}

/// 그룹 밖 상대(person__card): 별명 · 캐릭터만, 나머지 null. + 새 칸 둘.
private let outsider = #""display_name":"멀리","avatar_url":null,"status_message":null,"center":null,"character":"fox","is_working":null,"focus_mode":null,"in_match":null,"capable":true,"team_ids":[],"badge":null"#
/// 캐릭터까지 null(안 고른 사람) + 운영자 표시.
private let bare = #""display_name":"운영","avatar_url":null,"status_message":null,"center":null,"character":null,"is_working":null,"team_ids":["aaaaaaaa-0000-0000-0000-00000000000b"],"badge":"operator""#
private let uid1 = "11111111-1111-1111-1111-111111111111"
private let uid2 = "22222222-2222-2222-2222-222222222222"

@Suite("그룹 개편 · 사람 칸 · 같은 그룹 신청")
struct V0400DuelGroupPersonRowTests {
    @Test("여덟 게임 로비 — null 사람 칸 · 새 칸이 와도 줄이 산다")
    func lobbyRowsSurviveNullPersonFields() throws {
        let gomoku = try snake(GomokuLobbyResponse.self, #"{"status":"ok","users":[{"user_id":"\#(uid1)",\#(outsider)},{"user_id":"\#(uid2)",\#(bare)}]}"#)
        #expect(gomoku.users?.count == 2 && gomoku.users?.first?.avatarUrl == nil && gomoku.users?.first?.character == "fox")

        let chess = try snake(ChessLobbyResponse.self, #"{"status":"ok","users":[{"user_id":"\#(uid1)",\#(outsider)},{"user_id":"\#(uid2)",\#(bare)}]}"#)
        #expect(chess.users?.count == 2 && chess.users?.last?.badge == "operator" && chess.users?.first?.teamIds == [])

        let tetris = try snake(TetrisLobbyResponse.self, #"{"status":"ok","users":[{"id":"\#(uid1)",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(tetris.users?.count == 2 && tetris.users?.last?.teamIds?.count == 1)

        let reversi = try snake(ReversiLobbyResponse.self, #"{"status":"ok","users":[{"id":"\#(uid1)",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(reversi.users?.count == 2 && reversi.users?.first?.center == nil)

        let crossy = try snake(CrossyDuelLobbyResponse.self, #"{"status":"ok","users":[{"id":"\#(uid1)",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(crossy.users?.count == 2 && crossy.users?.last?.badge == "operator")

        let rummy = try snake(RummyLobby.self, #"{"status":"ok","users":[{"id":"\#(uid1)",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(rummy.users?.count == 2)

        let mahjong = try snake(MahjongLobbyResponse.self, #"{"status":"ok","users":[{"id":"\#(uid1)",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(mahjong.users?.count == 2 && mahjong.users?.last?.badge == "operator")

        let alk = try snake(AlkkagiResponse.self, #"{"status":"ok","protocol":2,"server_now_ms":1,"users":[{"id":"\#(uid1)","character_id":"fox",\#(outsider)},{"id":"\#(uid2)",\#(bare)}]}"#)
        #expect(alk.users?.count == 2 && alk.users?.first?.isWorking == false, "근무 칸 null = 근무 중 아님으로 읽는다")
    }

    @Test("방 · 상대 · 관전 · 순위 줄 — null 사람 칸")
    func otherPersonRowsSurviveNulls() throws {
        let host = #"{"user_id":"\#(uid1)","display_name":"멀리","avatar_url":null,"character":null,"center":null}"#
        let rooms = try snake(DuelRoomsResponse.self, #"{"status":"ok","rooms":[{"id":"r1","game":"chess","stake":0,"status":"open","created_ms":1,"host":\#(host)}]}"#)
        #expect(rooms.rooms?.first?.host?.displayName == "멀리" && rooms.rooms?.first?.stake == 0)

        let rank = try snake(GomokuRankingResponse.self, #"{"status":"ok","rows":[{"rank":1,"user_id":"\#(uid1)","display_name":"멀리","avatar_url":null,"character":null,"center":null,"wins":1,"losses":0,"draws":0,"points":1}],"need_opt_in":false}"#)
        #expect(GomokuStore.rankingBoard(from: rank).entries.count == 1, "순위 줄이 사진 · 센터 없이도 산다")

        let chessRank = try snake(ChessRankingResponse.self, #"{"status":"ok","rows":[{"rank":1,"user_id":"\#(uid1)","display_name":"멀리","avatar_url":null,"character":null,"center":null,"wins":1,"losses":0,"draws":0}]}"#)
        #expect(chessRank.rows?.count == 1)

        let live = try snake(ChessLobbyResponse.self, #"{"status":"ok","matches":[{"match_id":"m1","a":{"user_id":"\#(uid1)","display_name":"멀리","avatar_url":null},"b":{"user_id":"\#(uid2)","display_name":"가까이"},"stake":0,"watchers":0}]}"#)
        #expect(live.matches?.first?.stake == 0 && live.matches?.first?.a?.avatarUrl == nil)
    }

    @Test("알까기 — 깨진 사람 줄 하나가 목록 전체를 지우지 않는다")
    func alkkagiOneBadRowDoesNotKillTheList() throws {
        let alk = try snake(AlkkagiResponse.self, #"{"status":"ok","protocol":2,"server_now_ms":1,"users":[{"id":"\#(uid1)","display_name":"멀리"},{"id":"\#(uid2)","display_name":null},{"display_name":"id 없음"}],"incoming":[{"id":"x"}],"matches":[{"id":"m"}]}"#)
        #expect(alk.users?.map(\.id) == [uid1, uid2], "id 없는 줄만 빠진다 — 별명 null 은 다른 게임처럼 \"\" 로 산다")
        #expect(alk.users?.last?.displayName == "")
        let peer = try snake(AlkkagiPeer.self, #"{"id":"\#(uid2)","display_name":null}"#)
        #expect(peer.displayName == "", "진행 중 판의 black · white 가 별명 null 하나로 통째 사라지지 않는다")
        #expect(alk.incoming == [] && alk.matches == [], "깨진 신청 · 대결 중 줄도 응답을 죽이지 않는다")
    }

    @Test("같은 그룹 신청 — invalid 는 group 모드에서만 같은 그룹 안내(새 상태값 없음)")
    func sameGroupNoticeOnlyInGroupMode() {
        let legacy = "신청할 수 없는 상대예요"
        #expect(DuelGroupText.challengeInvalid(legacy: legacy, groupMode: false) == legacy)
        #expect(DuelGroupText.challengeInvalid(legacy: legacy, groupMode: true) == "같은 그룹 사람에게만 신청할 수 있어요")
        #expect(DuelGroupText.inviteInvalid(legacy: "초대할 수 없는 사람이에요", groupMode: true) == "같은 그룹 사람만 초대할 수 있어요")
        // 모드 인자를 안 넘기면(기본 legacy) 여덟 게임 문구가 지금 그대로다.
        #expect(GomokuNoticeText.challenge(.invalid) == legacy)
        #expect(ChessNoticeText.challenge(.invalid) == legacy)
        #expect(TetrisDuelNoticeText.challenge(.invalid) == legacy)
        #expect(ReversiNoticeText.challenge(.invalid) == legacy)
        #expect(CrossyDuelNoticeText.challenge(.invalid) == legacy)
        #expect(AlkkagiNoticeText.challenge(.invalid) == legacy)
        #expect(RummyNoticeText.status(.invalid, for: .invite) == "초대할 수 없는 사람이에요")
        #expect(MahjongNoticeText.status(.invalid, for: .invite) == "초대할 수 없는 사람이에요")
        #expect(RummyNoticeText.status(.invalid, for: .create) == "고를 수 없는 판돈이에요", "초대 밖 invalid 는 그대로")
    }

    @Test("모드 값 — 공용 층 GroupGates 가 정본: bootstrap 'group' 만 group, 모르는 값 · nil 은 legacy")
    func modeComesFromGroupGates() {
        #expect(!GroupGates(bootstrap: nil).isGroupMode)
        #expect(!GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .legacy)).isGroupMode)
        #expect(!GroupGates(bootstrap: AppBootstrap(status: .ok, mode: ServerMode(rawValue: "brand_new"))).isGroupMode)
        #expect(GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .group)).isGroupMode)
    }
}
