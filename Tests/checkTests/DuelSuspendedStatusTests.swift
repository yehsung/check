import Foundation
import Testing
@testable import CheckCore

// 그룹 개편 대결 묶음 — 정지된 사람의 대결 길(계약 판 1 §13-7 · 서버 05e, 운영 11-26 08:08).
//  · 서버는 신청 · 수락(수락만) · 대기방 열기/들어가기 · 큐브 · 마작 초대/만들기/자리/시작에서 부르는 사람이 정지면 정확히
//    {"status":"suspended"} 를 낸다(두 모드 다).
//  · 대결 8종 스토어가 그 글자를 알아듣고(모르는 값 .unknown 으로 접지 않고) 같은 문구 `DuelGroupText.suspended` 를 띄운다.
//    큐브(RummyRPCStatus)는 버그 개선이 4물결에서 먼저 넣었다 — 같이 잰다.
//  · 기준선: 옛 판은 suspended 를 .unknown 으로 접어 '잠시 뒤에 다시' 류를 띄웠다(그 문구와 다름을 같이 잰다).

private func decodeStatus<T: Decodable>(_ type: T.Type, _ raw: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data("\"\(raw)\"".utf8))
}

@Suite
struct DuelSuspendedStatusTests {
    private let text = DuelGroupText.suspended

    @Test("상태 글자 'suspended' 를 대결 8종이 모두 알아듣는다(.unknown 으로 접지 않는다)")
    func everyDuelStatusDecodesSuspended() throws {
        #expect(try decodeStatus(GomokuRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(ChessRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(TetrisRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(ReversiRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(CrossyDuelRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(AlkkagiRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(RummyRPCStatus.self, "suspended") == .suspended)
        #expect(try decodeStatus(MahjongRPCStatus.self, "suspended") == .suspended)
        #expect(DuelRoomStatus(rawValue: "suspended") == .suspended)
        // 모르는 값은 지금처럼 .unknown(이 시험이 '무엇이든 suspended' 로 읽는 파서를 통과시키지 않게).
        #expect(try decodeStatus(GomokuRPCStatus.self, "suspended_x") == .unknown)
        #expect(try decodeStatus(MahjongRPCStatus.self, "suspended_x") == .unknown)
    }

    @Test("1:1 여섯 — 신청 · 수락이 suspended 면 정지 문구(거절 · 취소는 서버가 막지 않으므로 문구도 없다)")
    func oneOnOneNoticesSaySuspended() {
        #expect(GomokuNoticeText.challenge(.suspended) == text)
        #expect(GomokuNoticeText.respond(accept: true, .suspended) == text)
        #expect(ChessNoticeText.challenge(.suspended) == text)
        #expect(ChessNoticeText.respond(accept: true, .suspended) == text)
        #expect(TetrisDuelNoticeText.challenge(.suspended) == text)
        #expect(TetrisDuelNoticeText.respond(accept: true, .suspended) == text)
        #expect(ReversiNoticeText.challenge(.suspended) == text)
        #expect(ReversiNoticeText.respond(accept: true, .suspended) == text)
        #expect(CrossyDuelNoticeText.challenge(.suspended) == text)
        #expect(CrossyDuelNoticeText.respond(accept: true, .suspended) == text)
        #expect(AlkkagiNoticeText.challenge(.suspended) == text)
        #expect(AlkkagiNoticeText.respond(accept: true, .suspended) == text)
        // group 모드여도 같은 글(정지는 두 모드 다).
        #expect(GomokuNoticeText.challenge(.suspended, groupMode: true) == text)
        // 기준선: 옛 판이 접던 .unknown 의 문구와 다르다.
        #expect(GomokuNoticeText.challenge(.unknown) != text)
        #expect(AlkkagiNoticeText.challenge(.unknown) != text)
    }

    @Test("큐브 · 마작 — 초대 · 만들기 · 들어가기 · 시작이 suspended 면 정지 문구")
    func roomGamesSaySuspended() {
        for action in [MahjongNoticeText.Action.invite, .create, .join, .start] {
            #expect(MahjongNoticeText.status(.suspended, for: action) == text, "마작 \(action)")
        }
        #expect(MahjongNoticeText.status(.unknown, for: .create) != text, "기준선: 마작 .unknown 문구와 같다")
        for action in [RummyNoticeText.Action.invite, .create, .join, .start] {
            #expect(RummyNoticeText.status(.suspended, for: action) == text, "큐브 \(action)")
        }
    }

    @Test("대기방 — 열기 · 들어가기가 suspended 면 정지 문구(방장이 정지면 서버가 방을 닫아 room_gone)")
    func duelRoomsSaySuspended() {
        #expect(DuelRoomText.notice(.suspended) == text)
        #expect(DuelRoomText.notice(.roomGone) == "방이 닫혔어요")
        #expect(DuelRoomText.notice(.unknown) != text)
    }
}
