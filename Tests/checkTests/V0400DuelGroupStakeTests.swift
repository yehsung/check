// 그룹 개편 대결 묶음 ① 판돈 없이(0) — 계약 §1-10 판돈 CHECK (0,3,5,10) · §3-9 `p_stake` 0 · 결정 DU-04.
// 없으면 어떤 결함이 초록으로 통과하는가:
//  · enum 에 0 이 없으면 0 판 신청 · 관전 줄을 `X(rawValue:)` 로 옮기는 자리가 줄째 버린다 → `everyStakeEnumTakesZero`.
//  · `allCases` 에 0 을 넣으면 legacy 서버 앞에서도 화면이 '판돈 없이' 단추를 그린다 → `allCasesKeepsPaidButtonsOnly`.
//  · 서버 `stakes` 에 0 이 없는데 '판돈 없이'를 내면 옛 서버가 invalid 로 접는다 → `offeredFollowsServerStakes`.
//  · 0 판 문구가 "이기면 +0" 이면 사용자에게 거짓말 → `freeStakeTextNeverSaysPlusZero`.
import Foundation
import Testing
@testable import CheckCore

private func snake<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(type, from: Data(json.utf8))
}

@Suite("그룹 개편 · 판돈 없이(0)")
struct V0400DuelGroupStakeTests {
    @Test("일곱 판돈 enum 이 모두 0 을 받는다(rawValue 0 → free)")
    func everyStakeEnumTakesZero() {
        #expect(GomokuStake(rawValue: 0) == .free && GomokuStake.free.isFree)
        #expect(ChessStake(rawValue: 0) == .free && ChessStake.free.isFree)
        #expect(TetrisDuelStake(rawValue: 0) == .free && TetrisDuelStake.free.isFree)
        #expect(ReversiStake(rawValue: 0) == .free && ReversiStake.free.isFree)
        #expect(CrossyDuelStake(rawValue: 0) == .free && CrossyDuelStake.free.isFree)
        #expect(AlkkagiStake(rawValue: 0) == .free && AlkkagiStake.free.isFree)
        #expect(MahjongStake(rawValue: 0) == .free && MahjongStake.free.isFree)
        #expect(!GomokuStake.three.isFree && GomokuStake(rawValue: 7) == nil, "enum 밖 값은 여전히 없다")
    }

    @Test("allCases 는 늘 보이는 단추 3·5·10 뿐(화면이 allCases 로 단추를 그린다)")
    func allCasesKeepsPaidButtonsOnly() {
        let paid = [3, 5, 10]
        #expect(GomokuStake.allCases.map(\.rawValue) == paid)
        #expect(ChessStake.allCases.map(\.rawValue) == paid)
        #expect(TetrisDuelStake.allCases.map(\.rawValue) == paid)
        #expect(ReversiStake.allCases.map(\.rawValue) == paid)
        #expect(CrossyDuelStake.allCases.map(\.rawValue) == paid)
        #expect(AlkkagiStake.allCases.map(\.rawValue) == paid)
        #expect(MahjongStake.allCases.map(\.rawValue) == paid)
    }

    @Test("고를 수 있는 판돈 = 서버 stakes 를 따른다(0 이 있을 때만 '판돈 없이')")
    func offeredFollowsServerStakes() {
        #expect(GomokuStake.offered(serverStakes: nil) == [.three, .five, .ten], "옛 서버(칸 없음)")
        #expect(GomokuStake.offered(serverStakes: []) == [.three, .five, .ten])
        #expect(GomokuStake.offered(serverStakes: [3, 5, 10]) == [.three, .five, .ten], "legacy 서버는 0 을 안 내린다")
        #expect(GomokuStake.offered(serverStakes: [0, 3, 5, 10]) == [.free, .three, .five, .ten], "group 서버")
        #expect(MahjongStake.offered(serverStakes: [3, 5, 10, 0]) == [.free, .three, .five, .ten], "0 은 맨 앞")
        #expect(AlkkagiStake.offered(serverStakes: [0, 5]) == [.free, .five], "서버가 줄인 목록 그대로")
        #expect(ChessStake.offered(serverStakes: [7]) == [.three, .five, .ten], "모르는 값뿐이면 지금 단추")
        #expect(DuelStakeInts.offered(serverStakes: nil) == [3, 5, 10])
        #expect(DuelStakeInts.offered(serverStakes: [0, 3, 5, 10]) == [0, 3, 5, 10], "큐브는 Int 그대로")
    }

    @Test("판돈 없음은 잔액을 보지 않는다(루비 0 이어도 고를 수 있다) · 수수료 0")
    func freeStakeIgnoresBalance() {
        #expect(ReversiStake.free.affordable(balance: 0))
        #expect(!ReversiStake.three.affordable(balance: 2))
        #expect(ReversiStake.three.affordable(balance: 3))
        #expect(DuelStakeInts.affordable(0, balance: 0) && !DuelStakeInts.affordable(5, balance: 4))
        #expect(DuelFee.fee(stake: 0) == 0 && DuelFee.winnerPayout(stake: 0) == 0 && DuelFee.winnerNet(stake: 0) == 0)
    }

    @Test("0 판 문구는 '판돈 없이' — '+0'·'0 루비'를 말하지 않는다")
    func freeStakeTextNeverSaysPlusZero() {
        #expect(DuelGroupText.stakeLine(0) == "판돈 없이")
        #expect(DuelRoomText.stakeLine(0) == "판돈 없이")
        #expect(DuelRoomText.stakeLine(5) == "5 · 이기면 +5", "유료 판은 지금 문구 그대로")
        #expect(DuelGroupText.stakeLabel(0) == "판돈 없이" && DuelGroupText.stakeLabel(10) == "판돈 10")
        #expect(GomokuStake.free.line == "판돈 없이")
        let free = DuelGroupText.settlementLine(stake: 0, delta: 0)
        #expect(free == DuelGroupText.stakeFreeResult && !free.contains("+"))
        #expect(DuelGroupText.settlementLine(stake: 5, delta: 5) == "루비 +5")
        #expect(DuelGroupText.settlementLine(stake: 5, delta: -5) == "루비 -5")
        let room = try? snake(RummyRoom.self, #"{"id":"11111111-2222-3333-4444-555555555555","host":{"id":"11111111-2222-3333-4444-666666666666","display_name":"민수"},"stake":0}"#)
        let line = room.map(RummyNoticeText.invitation) ?? ""
        #expect(line == "민수님이 아잉 큐브에 초대했어요 · 판돈 없이", "큐브 초대 말풍선")
        #expect(!line.contains("판돈 0"))
    }

    @Test("로비 stakes [0,3,5,10] 디코드 — 여덟 게임 응답이 0 을 그대로 싣는다")
    func lobbyFixturesCarryZero() throws {
        let stakes = #""stakes":[0,3,5,10]"#
        #expect(try snake(GomokuLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(ChessLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(TetrisLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(ReversiLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(CrossyDuelLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(AlkkagiResponse.self, #"{"status":"ok","protocol":2,"server_now_ms":1,\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(RummyLobby.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(MahjongLobbyResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
        #expect(try snake(DuelRoomsResponse.self, #"{"status":"ok",\#(stakes)}"#).stakes == [0, 3, 5, 10])
    }

    @MainActor
    @Test("스토어가 로비 stakes 를 들고 '판돈 없이'를 연다 — legacy 로비면 그대로 3·5·10")
    func storesOfferFreeAfterGroupLobby() async throws {
        let gomoku = GomokuStore()
        gomoku.applyLobby(try snake(GomokuLobbyResponse.self, #"{"status":"ok","stakes":[3,5,10]}"#))
        #expect(gomoku.offeredStakes == [.three, .five, .ten] && !gomoku.duelGroup.offersFreeStake)
        gomoku.applyLobby(try snake(GomokuLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(gomoku.offeredStakes.first == .free && gomoku.duelGroup.offersFreeStake)
        gomoku.applyLobby(try snake(GomokuLobbyResponse.self, #"{"status":"unsupported_client","stakes":[3]}"#))
        #expect(gomoku.duelGroup.serverStakes == [0, 3, 5, 10], "거절 응답은 목록을 바꾸지 않는다")

        let reversi = ReversiStore()
        reversi.applyLobby(try snake(ReversiLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(reversi.offeredStakes == [.free, .three, .five, .ten])

        let mahjong = MahjongStore()
        mahjong.applyLobby(try snake(MahjongLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(mahjong.offeredStakes.first == .free && mahjong.selectedStake == .three, "고른 값은 그대로(3 이 목록에 있다)")

        let chess = ChessStore()
        await chess.applyLobby(try snake(ChessLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(chess.offeredStakes.first == .free)

        let tetris = TetrisDuelStore()
        await tetris.applyLobby(try snake(TetrisLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(tetris.offeredStakes.first == .free)

        let crossy = CrossyDuelStore()
        await crossy.applyLobby(try snake(CrossyDuelLobbyResponse.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(crossy.offeredStakes.first == .free)

        let rummy = RummyStore()
        await rummy.applyLobby(try snake(RummyLobby.self, #"{"status":"ok","stakes":[0,3,5,10]}"#))
        #expect(rummy.offeredStakes == [0, 3, 5, 10] && rummy.selectedStake == 3)
    }

    @Test("판돈 0 은 본문에 그대로 0 으로 실린다(대기방 열기 · 알까기 신청)")
    func zeroStakeGoesOnTheWire() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let room = String(decoding: try encoder.encode(DuelRoomCall.open(.reversi, stake: 0).body), as: UTF8.self)
        #expect(room.contains(#""p_stake":0"#))
        let alk = AlkkagiCall.challenge(opponentID: UUID(), stake: AlkkagiStake.free.rawValue, actionID: UUID()).parameters
        let alkText = String(decoding: try encoder.encode(alk), as: UTF8.self)
        #expect(alkText.contains(#""p_stake":0"#))
    }

    @MainActor
    @Test("대기방 스토어가 서버 stakes 의 0 을 그대로 쓴다")
    func duelRoomStoreKeepsZero() async throws {
        let script = DRScript()
        script.on("duel_rooms_list", DuelRoomsResponse(status: .ok, stakes: [0, 3, 5, 10], doorOpen: true, rooms: []))
        let store = DuelRoomStore(service: script)
        await store.refresh(.chess)
        #expect(store.stakes == [0, 3, 5, 10])
        #expect(store.stakes.map(DuelRoomText.stakeLine).first == "판돈 없이")
    }
}
