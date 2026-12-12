import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 아잉 큐브 대기창 · 내 탁자(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-rummy.png` · `st-room.png` · `mock-all/out/shots/cube-*.png` 와 같은 꼴의 가짜 값
// (받은 초대 · 열린 탁자 둘 · 큐브 순위 셋 / 탁자 사람 · 판돈 카드 · 부를 사람)으로 실제 패널(`RummyPanel`)을 그린다. 그림은
// CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다(창은 띄우지 않는다). 단언은 크기(1640×1200 @2x) · 핵심 글 · 한 값만 바꾼 기준선과의 픽셀 차.

private let rlNowMs: Double = 1_793_660_908_000
private let rlNow = Date(timeIntervalSince1970: rlNowMs / 1_000)
private let rlMeFace = ChessPlayerFace(name: "지우", avatarURL: nil, characterID: "aing")

private struct RLPerson {
    let id: String
    let name: String
    let character: String?
}

private let rlJiwoo = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000009", name: "지우", character: "aing")
private let rlGureum = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000001", name: "구름빵", character: nil)
private let rlDal = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000002", name: "달토끼", character: "ghost")
private let rlBada = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000003", name: "바다", character: "shiba")
private let rlSom = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000004", name: "솜사탕", character: "fox")
private let rlHaneul = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000005", name: "하늘", character: nil)
private let rlOld = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000006", name: "구판", character: "squirrel")
private let rlGuest = RLPerson(id: "eeeeeeee-0000-4000-8000-000000000007", name: "다은", character: "fox")
private let rlRoomID = "eeeeeeee-1111-4000-8000-000000000068"

private func rlPerson(_ p: RLPerson) -> [String: Any] {
    var person: [String: Any] = ["id": p.id, "display_name": p.name, "avatar_url": NSNull()]
    if let character = p.character { person["character"] = character }
    return person
}

private func rlSeat(_ p: RLPerson, _ state: String, _ seatNo: Int?) -> [String: Any] {
    var seat: [String: Any] = ["user_id": p.id, "display_name": p.name, "avatar_url": NSNull(), "state": state,
                               "seat_no": seatNo.map { $0 as Any } ?? NSNull()]
    if let character = p.character { seat["character"] = character }
    return seat
}

private func rlRoom(_ n: Int, host: RLPerson, stake: Int, isPublic: Bool, expiresIn: Double, seats: [[String: Any]]) -> [String: Any] {
    ["id": "eeeeeeee-2222-4000-8000-\(String(format: "%012d", n))", "host": rlPerson(host), "stake": stake, "is_public": isPublic,
     "expires_at_ms": rlNowMs + expiresIn * 1_000, "max_seats": 4, "seats": seats]
}

private func rlUser(_ p: RLPerson, working: Bool = false, inMatch: Bool = false, capable: Bool = true, focus: Bool = false,
                    blocked: Bool = false) -> [String: Any] {
    var user = rlPerson(p)
    user["is_working"] = working
    user["in_match"] = inMatch
    user["capable"] = capable
    user["focus_mode"] = focus
    if blocked { user["game_blocked"] = true }
    return user
}

private func rlDecode<T: Decodable>(_ type: T.Type, _ object: [String: Any]) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: object))
}

/// 시안 m-rummy 의 받은 초대(구름빵 · 💎3 · 2/4명 · 남은 9분 12초).
private var rlInvite: [String: Any] {
    rlRoom(1, host: rlGureum, stake: 3, isPublic: false, expiresIn: 552,
           seats: [rlSeat(rlGureum, "joined", 0), rlSeat(rlGuest, "joined", 1), rlSeat(rlJiwoo, "invited", nil)])
}

/// 시안 m-rummy 의 열린 탁자 둘(달토끼 💎5 빈자리 2 · 바다 판돈 없이 빈자리 1).
private var rlPublicRooms: [[String: Any]] {
    [rlRoom(2, host: rlDal, stake: 5, isPublic: true, expiresIn: 420,
            seats: [rlSeat(rlDal, "joined", 0), rlSeat(rlGuest, "joined", 1)]),
     rlRoom(3, host: rlBada, stake: 0, isPublic: true, expiresIn: 580,
            seats: [rlSeat(rlBada, "joined", 0), rlSeat(rlSom, "joined", 1), rlSeat(rlGuest, "joined", 2)])]
}

/// 부를 사람(시안 st-room — 솜사탕 근무 중 · 구름빵 · 바다 근무 중 · 하늘 같이 못 함 · 구판 업데이트 필요).
private var rlUsers: [[String: Any]] {
    [rlUser(rlSom, working: true), rlUser(rlGureum), rlUser(rlBada, working: true), rlUser(rlHaneul, blocked: true),
     rlUser(rlOld, capable: false)]
}

private func rlLobby(invites: Bool = true, publicRooms: Bool = true, users: [[String: Any]] = rlUsers) throws -> RummyLobby {
    try rlDecode(RummyLobby.self, [
        "status": "ok", "server_now_ms": rlNowMs, "stakes": [0, 3, 5, 10], "turn_seconds": 60, "room_ttl_seconds": 600,
        "me": ["ruby_balance": 42, "games": 12, "wins": 4, "room": NSNull(), "active_match_id": NSNull()],
        "invites": invites ? [rlInvite] : [], "public_rooms": publicRooms ? rlPublicRooms : [], "users": users,
    ])
}

private func rlRanking() throws -> RummyRanking {
    try rlDecode(RummyRanking.self, [
        "status": "ok", "server_now_ms": rlNowMs, "me": ["games": 12, "wins": 4, "rank": 2],
        "rows": [["id": rlSom.id, "display_name": rlSom.name, "character": "fox", "games": 20, "wins": 9, "rank": 1],
                 ["id": rlJiwoo.id, "display_name": rlJiwoo.name, "character": "aing", "games": 12, "wins": 4, "rank": 2],
                 ["id": rlGureum.id, "display_name": rlGureum.name, "games": 15, "wins": 3, "rank": 3]],
    ])
}

/// 탁자(forming) — 방장 나(지우) · 솜사탕 앉음 · 구름빵 부름 · 빈 자리. `iAmHost` 가 거짓이면 구름빵 방장 · 나는 손님.
private func rlForming(iAmHost: Bool = true, expiresIn: Double = 522, stake: Int = 5) throws -> RummyMatchState {
    let seats: [[String: Any]] = iAmHost
        ? [rlMatchSeat(rlJiwoo, "joined", 0), rlMatchSeat(rlSom, "joined", 1), rlMatchSeat(rlGureum, "invited", nil)]
        : [rlMatchSeat(rlGureum, "joined", 0), rlMatchSeat(rlJiwoo, "joined", 1)]
    return try rlDecode(RummyMatchState.self, [
        "id": rlRoomID, "status": "forming", "host_id": iAmHost ? rlJiwoo.id : rlGureum.id, "stake": stake, "is_public": false,
        "seat_count": 2, "max_seats": 4, "server_now_ms": rlNowMs, "seq": 3, "expires_at_ms": rlNowMs + expiresIn * 1_000,
        "seats": seats, "my_seat_no": iAmHost ? 0 : 1,
    ])
}

private func rlMatchSeat(_ p: RLPerson, _ state: String, _ seatNo: Int?) -> [String: Any] {
    var seat = rlSeat(p, state, seatNo)
    seat["rack_count"] = 0
    return seat
}

@MainActor
private func rlPanel(lobby: RummyLobby?, match: RummyMatchState? = nil, overlay: RummyPreviewOverlay? = nil, notice: String? = nil,
                     reactions: [RummyReactionBubble]? = nil, store: RummyStore = RummyStore()) throws -> some View {
    RummyPanel(store: store, me: { rlMeFace }, clipsOverflowInsteadOfScroll: true, previewPhase: match == nil ? .lobby : nil,
               previewLobby: lobby, previewMatch: match, previewRanking: try rlRanking(), previewNow: rlNow, previewNotice: notice,
               previewMyUserID: UUID(uuidString: rlJiwoo.id), previewOverlay: overlay, previewReactions: reactions)
}

/// 강조색(지금 `CheckTheme.accent`) 0~255 — 결재에 따라 바뀌어도 시험이 같은 뜻을 잰다.
private var rlAccent: (Int, Int, Int) {
    let c = NSColor(CheckTheme.accent).usingColorSpace(.sRGB) ?? .systemBlue
    return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
}

/// `rect`(pt) 안에서 `target` 과 채널마다 `tolerance` 안쪽인 픽셀 수.
private func rlCount(_ bitmap: NSBitmapImageRep, near target: (Int, Int, Int), tolerance: Int = 20, in rect: CGRect) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return -1 }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2))
    guard x0 <= x1, y0 <= y1 else { return 0 }
    var hits = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            if abs(Int(data[o]) - target.0) <= tolerance, abs(Int(data[o + 1]) - target.1) <= tolerance,
               abs(Int(data[o + 2]) - target.2) <= tolerance { hits += 1 }
        }
    }
    return hits
}

/// 두 그림에서 채널 차가 24 를 넘는 픽셀 수(`rect` 안).
private func rlDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, in rect: CGRect) -> Int {
    guard let da = a.bitmapData, let db = b.bitmapData, a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return -1 }
    let spp = a.samplesPerPixel, bpr = a.bytesPerRow
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(a.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(a.pixelsHigh - 1, Int(rect.maxY * 2))
    var differ = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            if (0..<3).contains(where: { abs(Int(da[o + $0]) - Int(db[o + $0])) > 24 }) { differ += 1 }
        }
    }
    return differ
}

/// 두 칸 자리(pt) — 공용 틀 값에서만 나온다.
private var rlLeft: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight,
           width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
private var rlRight: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding + DuelLobbyLayout.columnWidth + DuelLobbyLayout.columnSpacing,
           y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
/// 왼쪽 칸 그림 띠 아래.
private var rlBelowBand: CGRect {
    CGRect(x: rlLeft.minX, y: rlLeft.minY + DuelLobbyLayout.columnTop + DuelLobbyLayout.bandHeight,
           width: rlLeft.width, height: rlLeft.height - DuelLobbyLayout.columnTop - DuelLobbyLayout.bandHeight)
}
private let rlTitle = CGRect(x: 250, y: 0, width: 320, height: DuelLobbyLayout.headerHeight)
private var rlSheet: CGRect {
    CGRect(x: (820 - DuelLobbyLayout.sheetWidth) / 2, y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.sheetWidth, height: 300)
}

@Suite("맥 0.4.7 · 아잉 큐브 대기창 · 내 탁자", .serialized)
@MainActor
struct V0407RummyLobbyRenderTests {
    @Test(.gomokuDefaultsCleanup)
    func lobby() throws {
        // 대기창 한 장 — 820×600 두 칸 · 그림 띠('판 수 12 · 1등 4' · 💎42) · 받은 초대('구름빵님이 불렀어요' · [거절][참가]) ·
        // 열린 탁자 둘([앉기]) · 큐브 순위 셋(시안 m-rummy).
        let lobby = try rlLobby()
        let rep = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200, "대기창이 820×600 이 아니다(\(rep.pixelsWide)×\(rep.pixelsHigh))")
        try LobbyKitRender.save(rep, "rummy-lobby")

        // 받은 초대의 [참가](강조 채움) — 초대가 없으면 그림 띠 아래에 강조색이 거의 없다(같은 장면에서 초대만 뺀 기준선).
        let bare = try LobbyKitRender.bitmap(try rlPanel(lobby: try rlLobby(invites: false)))
        let invited = rlCount(rep, near: rlAccent, in: rlBelowBand)
        let none = rlCount(bare, near: rlAccent, in: rlBelowBand)
        print("[큐브 대기창] 띠 아래 강조 \(invited)px · 초대 없음 \(none)px")
        #expect(invited > none + 1_500, "받은 초대 [참가] 가 안 보인다")
        // 오른쪽 칸은 초대와 상관없다(초대는 왼쪽 칸 — 옛 '받은 초대 + 공개 탁자' 한 줄 카드에서 갈라졌다).
        #expect(rlDiff(rep, bare, in: rlRight) == 0, "받은 초대가 오른쪽 칸에도 섰다")
        // 열린 탁자가 없으면 오른쪽 칸 위가 빈 글 한 줄로 바뀐다(기준선).
        let noTables = try LobbyKitRender.bitmap(try rlPanel(lobby: try rlLobby(publicRooms: false)))
        #expect(rlDiff(rep, noTables, in: CGRect(x: rlRight.minX, y: rlRight.minY, width: rlRight.width, height: 160)) > 5_000,
                "열린 탁자 줄이 안 보인다")
        // 탁자 먼저(인계 §5.5): 로비에는 사람 목록이 없다 — 접속한 사람이 있든 없든 오른쪽 칸(열린 탁자 → 큐브 순위)은 같다.
        // 사람을 부르는 길은 '+ 탁자 열기' → 탁자 열기 시트 → 내 탁자 부를 사람 [초대] 하나다(아래 myTable 이 방장 칸을 잰다).
        let nobody = try LobbyKitRender.bitmap(try rlPanel(lobby: try rlLobby(users: [])))
        #expect(rlDiff(rep, nobody, in: rlRight) == 0, "방 없는 로비에 사람 목록이 섰다")
        #expect(rlDiff(rep, nobody, in: rlLeft) == 0, "방 없는 로비 왼쪽 칸이 사람 목록에 따라 바뀐다")

        // 글(시안과 같은 꼴 · 지금 글 그대로).
        let scene = RummyScene(phase: .lobby, availability: .available, lobby: lobby, match: nil, editor: nil, isMyTurn: false,
                               otherDraft: nil, notice: nil, isWorking: false, ranking: nil, myUserID: UUID(uuidString: rlJiwoo.id),
                               fixedNow: rlNow, isPreview: true)
        #expect(RummyText.record(games: 12, wins: 4) == "판 수 12 · 1등 4")
        #expect(scene.lobbyInvites.map { RummyLobbyText.called(by: $0.host?.displayName ?? "") } == ["구름빵님이 불렀어요"])
        #expect(RummyLobbyText.inviteLine(stake: 3, joined: 2, max: 4, seconds: 552) == "3 · 2/4명 · 남은 9분 12초")
        #expect(RummyLobbyText.inviteLine(stake: 0, joined: 1, max: 4, seconds: nil) == "판돈 없이 · 1/4명")
        #expect(scene.lobbyPublicRooms.map { RummyLobbyText.publicTable(of: $0.host?.displayName ?? "") }
                == ["달토끼님의 공개 탁자", "바다님의 공개 탁자"])
        #expect(RummyLobbyText.publicLine(stake: 5, free: 2) == "5 · 빈자리 2")
        #expect(RummyLobbyText.publicLine(stake: 0, free: 1) == "판돈 없이 · 빈자리 1")
        #expect(RummyLobbyText.rankingTitle == "큐브 순위" && RummyText.rankHeader == "1등 많은 순")
        #expect(RummyLobbyText.rankGames(20) == "판 수 20" && RummyLobbyText.rankWins(9) == "1등 9")
        #expect(DuelLobbyText.openTables == "열린 탁자" && RummyLobbyText.openTable == "탁자 열기" && RummyLobbyText.take == "앉기")
        #expect(RummyRoomSeats.title(room: nil, amHost: false) == "아잉 큐브")
        // 받을 것 거르기(옛 한 목록 그대로): 받은 초대에 든 탁자 · 지금 앉은 탁자는 공개 탁자 줄에서 뺀다.
        let doubled = try rlDecode(RummyLobby.self, [
            "status": "ok", "invites": [rlInvite], "public_rooms": [rlInvite] + rlPublicRooms, "users": [] as [Any],
        ])
        var dupScene = scene
        dupScene.lobby = doubled
        #expect(dupScene.lobbyPublicRooms.count == 2, "받은 초대가 열린 탁자에도 두 번 섰다")
    }

    @Test(.gomokuDefaultsCleanup)
    func myTable() throws {
        // 내 탁자(시안 st-room · cube-urgent) — '아잉 큐브 · 내 탁자' · 탁자 사람(방장 · 들어옴 · 부르는 중 · 빈 자리) · 판돈 카드
        // '판돈 💎5 × 2명 = 10' + 등수 분배 · [나가기][2명으로 시작] · 부를 사람([초대] · '참가함' · '초대함' 딱지 · 같이 못 하는 사람 꺼짐).
        let lobby = try rlLobby(invites: false)
        let match = try rlForming()
        let rep = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "rummy-room")
        let room = try #require(RummyStore.shownRoom(match: match, lobby: lobby))
        let lines = RummyRoomSeats.lines(room: room, myUserID: UUID(uuidString: rlJiwoo.id))
        #expect(lines.map(\.state) == [.host, .joined, .invited, .empty])
        #expect(lines.map(\.isMe) == [true, false, false, false])
        #expect(lines.map { $0.seat?.displayName } == ["지우", "솜사탕", "구름빵", nil])
        #expect(lines.map { RummyRoomSeats.line($0.state) }
                == ["방장", "들어옴", "부르는 중 · 답을 기다려요", "부르거나 누가 앉길 기다려요"])
        #expect(lines.map { RummyRoomSeats.badge($0.state) } == ["방장", "참가", "초대 중", nil])
        #expect(RummyRoomSeats.title(room: room, amHost: true) == "아잉 큐브 · 내 탁자")
        #expect(RummyLobbyText.roomCaption(joined: 2, max: 4, seconds: 522) == "2/4명 · 8분 42초 뒤 닫혀요")
        #expect(RummyLobbyText.closesIn(58) == "58초 뒤 닫혀요", "'0:58 뒤 닫혀요' 꼴이 남았다(인계 §9)")
        #expect(RummyLobbyText.pot(stake: 5, players: 2) == "5 × 2명 = 10")
        #expect(RummyText.split(seatCount: 2, stake: 5) == "1등 10" && RummyText.split(seatCount: 3, stake: 5) == "1등 10 · 2등 5")
        #expect(RummyLobbyText.startWith(2) == "2명으로 시작" && RummyText.startHintHost == "2명 이상 모이면 시작할 수 있어요")

        // 머리 제목이 바뀐다(같은 장면에서 탁자만 뺀 기준선 — 머리 가운데).
        let plain = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby))
        #expect(rlDiff(rep, plain, in: rlTitle) > 300, "탁자에 들었는데 머리가 '아잉 큐브' 그대로다")
        // 방장은 [N명으로 시작](강조 채움)이 켜진다 — 손님은 [나가기] 하나(전체 폭)와 오른쪽 큐브 순위.
        let guestMatch = try rlForming(iAmHost: false)
        let guest = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: guestMatch))
        try LobbyKitRender.save(guest, "rummy-room-guest")
        let guestRoom = try #require(RummyStore.shownRoom(match: guestMatch, lobby: lobby))
        #expect(RummyRoomSeats.title(room: guestRoom, amHost: false) == "아잉 큐브 · 구름빵님의 탁자")
        #expect(RummyRoomSeats.lines(room: guestRoom, myUserID: UUID(uuidString: rlJiwoo.id)).map(\.isMe) == [false, true, false, false])
        let hostLeft = rlCount(rep, near: rlAccent, tolerance: 12, in: rlLeft)
        let guestLeft = rlCount(guest, near: rlAccent, tolerance: 12, in: rlLeft)
        print("[큐브 내 탁자] 왼쪽 칸 강조 방장 \(hostLeft)px · 손님 \(guestLeft)px")
        #expect(hostLeft > guestLeft + 2_000, "방장의 [N명으로 시작] 이 안 켜졌다")
        #expect(rlDiff(guest, rep, in: rlRight) > 20_000, "손님에게도 부를 사람 칸이 섰다")
        // 부를 사람 차례 — 부를 수 있는 사람 → 바쁜 사람 → 같이 못 하는 사람(맨 뒤) · 업데이트가 필요한 사람은 접힘 줄로.
        let ordered = RummyInviteesSection.ordered(lobby.users ?? []).map(\.displayName)
        #expect(ordered == ["솜사탕", "구름빵", "바다", "하늘"], "\(ordered)")
    }

    @Test(.gomokuDefaultsCleanup)
    func closingSoonTurnsRed() throws {
        // 닫히기 60초 안이면 칸 머리 오른쪽 '58초 뒤 닫혀요'가 빨강(지금 문턱 그대로 · 인계 §12 #2) — 기준선 = 같은 탁자 8분 42초.
        let lobby = try rlLobby(invites: false)
        let urgent = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: try rlForming(expiresIn: 58)))
        try LobbyKitRender.save(urgent, "rummy-room-urgent")
        let calm = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: try rlForming()))
        let danger = NSColor(CheckTheme.danger).usingColorSpace(.sRGB) ?? .systemRed
        let red = (Int(danger.redComponent * 255), Int(danger.greenComponent * 255), Int(danger.blueComponent * 255))
        let caption = CGRect(x: rlLeft.maxX - 200, y: rlLeft.minY, width: 200, height: 28)
        let hot = rlCount(urgent, near: red, tolerance: 40, in: caption)
        let cool = rlCount(calm, near: red, tolerance: 40, in: caption)
        print("[큐브 내 탁자] 머리 빨강 58초 \(hot)px · 8분 42초 \(cool)px")
        #expect(hot > cool + 150, "닫히기 1분 안인데 남은 시간이 빨갛지 않다")
    }

    @Test(.gomokuDefaultsCleanup)
    func openTableSheet() throws {
        // 큐브 '판돈 시트' = 탁자 열기(인계 §5.1 — 판돈 시트와 같은 꼴): 판돈(서버 목록 · 0 이면 '판돈 없이' 맨 앞) + 한 줄 ·
        // 공개(초대한 사람만 │ 누구나 참가) · '판돈은 시작할 때 …' · [닫기][탁자 열기].
        let lobby = try rlLobby()
        let store = RummyStore()
        store.selectedStake = 5
        let rep = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, overlay: .openTable, store: store))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "rummy-stake")
        let plain = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, store: store))
        #expect(rlDiff(rep, plain, in: rlSheet) > 50_000, "탁자 열기 시트가 안 내려왔다")
        #expect(rlCount(rep, near: rlAccent, in: rlSheet) > 1_500, "[탁자 열기] · 고른 판돈이 강조색이 아니다")
        #expect(DuelStakeInts.offered(serverStakes: lobby.stakes) == [0, 3, 5, 10], "서버가 0 을 주면 '판돈 없이'가 맨 앞")
        #expect(RummyLobbyText.stakeCaption(5) == "판돈 5 · 끝나면 등수대로 · 한 차례 60초")
        #expect(RummyLobbyText.stakeCaption(0) == "판돈 없이 · 한 차례 60초")
        #expect(RummyText.createHint == "판돈은 시작할 때 모두에게서 걷고, 등수대로 나눠 가져요.")
        // 공개를 고르면 시트 안 고르기 칸만 바뀐다(가게 값 `createPublic` 그대로).
        store.createPublic = true
        let open = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, overlay: .openTable, store: store))
        #expect(rlDiff(open, rep, in: rlSheet) > 300, "공개 고르기가 시트에 안 보인다")
    }

    @Test(.gomokuDefaultsCleanup)
    func rulesAndLeaveSheets() throws {
        // 규칙 = 머리 책 → 시트(784 · 두 칸 격자 예시 타일 · 맨 위에 로비에서 뺀 부제). [나가기] · 창 닫기 확인 = 같은 위 시트(§12 #4 · #5).
        let lobby = try rlLobby()
        let plain = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby))
        let rules = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, overlay: .rules))
        #expect(rules.pixelsWide == 1640 && rules.pixelsHigh == 1200, "규칙 시트가 창을 넘었다")
        try LobbyKitRender.save(rules, "rummy-rules")
        #expect(rlDiff(rules, plain, in: CGRect(x: 18, y: DuelLobbyLayout.headerHeight, width: 784, height: 420)) > 80_000,
                "규칙 시트가 안 내려왔다")
        for color in 0..<4 {
            let ink = (RummyTilePalette.inks[color].r, RummyTilePalette.inks[color].g, RummyTilePalette.inks[color].b)
            #expect(rlCount(rules, near: ink, tolerance: 22, in: CGRect(x: 0, y: 0, width: 820, height: 600)) > 40,
                    "규칙 시트에 색 \(color) 예시 타일이 없다")
        }
        #expect(RummyRulesSheet.width <= 820 - 36, "규칙 시트가 대기창(820) 안에 안 든다")
        #expect(RummyText.subtitle == "2~4명이 숫자 타일로 묶음을 만들어 랙을 먼저 비우는 게임")

        let match = try rlForming()
        let room = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match))
        let leave = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match, overlay: .confirmLeave))
        try LobbyKitRender.save(leave, "rummy-leave")
        #expect(rlDiff(leave, room, in: CGRect(x: rlSheet.minX, y: rlSheet.minY, width: rlSheet.width, height: 140)) > 30_000,
                "[나가기] 확인 시트가 안 내려왔다")
        let close = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match, overlay: .closeRoom))
        try LobbyKitRender.save(close, "rummy-close-room")
        #expect(rlDiff(close, leave, in: CGRect(x: rlSheet.minX, y: rlSheet.minY, width: rlSheet.width, height: 140)) > 1_000,
                "창 닫기 확인이 [나가기] 확인과 같은 글이다")
        #expect(RummyText.closeRoomTitle == "방을 닫을까요?" && RummyExitText.closeRoomTitle == "창을 닫으면 방이 닫혀요")
        #expect(RummyExitText.closeRoomButton == "방 닫고 닫기" && RummyText.keepPlaying == "계속하기")
    }

    @Test(.gomokuDefaultsCleanup)
    func gameBlockedAndNotice() throws {
        // 게임 잠그기(GGL v2) — 같이 못 하는 사람 줄(흐림 · '이 게임 못 함' · [초대] 글 그대로 꺼짐) + 풀이 줄 + 거절 글은 아래 경고 알림.
        let lobby = try rlLobby(invites: false, users: rlUsers + [rlUser(RLPerson(id: "eeeeeeee-0000-4000-8000-000000000008", name: "서연",
                                                                                character: "ghost"), working: true, blocked: true)])
        let match = try rlForming()
        let notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let rep = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match, notice: notice))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "rummy-ggl")
        func user(_ fields: [String: Any]) throws -> RummyLobbyUser { try rlDecode(RummyLobbyUser.self, fields) }
        #expect(RummyUserRow.statusLine(try user(rlUser(rlHaneul, working: true, blocked: true))) == .muted("이 게임 못 함"),
                "막힌 사람이 근무 상태를 먼저 말한다")
        #expect(RummyInviteesSection.ordered(lobby.users ?? []).suffix(2).allSatisfy { $0.gameBlocked == true },
                "같이 못 하는 사람이 맨 뒤가 아니다")
        #expect(DuelLobbyText.blockedLegend == "이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요")
        #expect(RummyLobbyText.noticeKind(notice) == .warning && RummyLobbyText.noticeKind(GameBlockText.blockedFallback) == .warning)
        #expect(RummyLobbyText.noticeKind("초대를 보냈어요") == .info, "기준선: 보통 안내는 경고가 아니다")
        // 상태 글(같은 상태는 같은 글 — 인계 §9).
        #expect(RummyUserRow.statusLine(try user(rlUser(rlBada, inMatch: true))) == .plain("대결 중"))
        #expect(RummyUserRow.statusLine(try user(rlUser(rlBada, capable: false))) == .plain("앱 업데이트가 필요해요"))
        #expect(RummyUserRow.statusLine(try user(rlUser(rlBada, focus: true))) == .plain("집중 모드"))
        #expect(RummyUserRow.statusLine(try user(rlUser(rlBada, working: true))) == .working("근무 중"))
        #expect(RummyUserRow.statusLine(try user(rlUser(rlBada))) == .plain("근무 안 함"))
        // 알림은 창 아래 가운데 하나 — 칸 위가 아니다(안내를 빼면 아래 띠만 달라진다).
        let quiet = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match))
        #expect(rlDiff(rep, quiet, in: CGRect(x: 0, y: 600 - 80, width: 820, height: 80)) > 2_000, "경고 알림이 창 아래에 안 뜬다")
        #expect(rlDiff(rep, quiet, in: CGRect(x: 0, y: 0, width: 820, height: 600 - 90)) == 0, "알림이 칸을 밀었다")
        // 업데이트가 필요한 사람 — 접힘 줄(지금 글) · 펼치면 흐린 줄로.
        #expect(RummyLobbyText.outdatedFold(1, expanded: false) == "업데이트가 필요한 사람 1명")
        let opened = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match, overlay: .outdatedExpanded))
        #expect(rlDiff(opened, quiet, in: rlRight) > 3_000, "업데이트가 필요한 사람을 펼쳐도 그대로다")
    }

    @Test(.gomokuDefaultsCleanup)
    func unavailableAndReactions() throws {
        // 못 여는 때(인계 §12 #9) — 같은 창 · 같은 머리 · 가운데 한 줄(지금 글). 받은 반응은 그 사람 줄 위(의자 자리 대신 — §12 #6).
        let lobby = try rlLobby(invites: false)
        let match = try rlForming()
        let bubbles = [RummyReactionBubble(id: 1, seatNo: 1, sticker: .heart, isMine: false, receivedAt: rlNow.addingTimeInterval(-0.6))]
        let reacted = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match, reactions: bubbles))
        try LobbyKitRender.save(reacted, "rummy-room-reaction")
        let plain = try LobbyKitRender.bitmap(try rlPanel(lobby: lobby, match: match))
        let diff = rlDiff(reacted, plain, in: rlLeft)
        #expect(diff > 3_000, "받은 반응이 탁자 사람 줄에 안 섰다(\(diff))")
        #expect(rlDiff(reacted, plain, in: rlRight) == 0, "반응 말풍선이 오른쪽 칸으로 넘었다")
        let scene = RummyScene(phase: .lobby, availability: .serverMissing, lobby: nil, match: nil, editor: nil, isMyTurn: false,
                               otherDraft: nil, notice: nil, isWorking: false, ranking: nil, myUserID: nil, fixedNow: rlNow, isPreview: true)
        #expect(RummyUnavailableLobby.text(scene) == "아잉 큐브를 아직 열 수 없어요")
        var update = scene
        update.availability = .updateRequired
        #expect(RummyUnavailableLobby.text(update) == "앱을 업데이트해 주세요")
        update.notice = "새 판을 하려면 앱을 업데이트해 주세요"
        #expect(RummyUnavailableLobby.text(update) == "새 판을 하려면 앱을 업데이트해 주세요", "스토어 안내가 먼저다")
        let closed = try LobbyKitRender.bitmap(RummyUnavailableLobby(scene: scene, isLive: false, sheet: nil, onRules: {}, onDismissSheet: {}))
        #expect(closed.pixelsWide == 1640 && closed.pixelsHigh == 1200)
        try LobbyKitRender.save(closed, "rummy-closed")
    }

    @Test
    func stageSizes() throws {
        // 창 단계 — 대기창(로비 · 내 탁자)은 820×600, 판 · 결과는 지금 판 크기 1240×700.
        #expect(CheckRummyWindowController.lobbyContentSize == NSSize(width: 820, height: 600))
        #expect(CheckRummyWindowController.boardContentSize == NSSize(width: 1240, height: 700))
        func scene(_ phase: RummyStore.Phase, status: RummyMatchStatus?) throws -> RummyScene {
            let match = try status.map { try rlDecode(RummyMatchState.self, ["id": rlRoomID, "status": $0.rawValue]) }
            return RummyScene(phase: phase, availability: .available, lobby: nil, match: match, editor: nil, isMyTurn: false,
                              otherDraft: nil, notice: nil, isWorking: false, ranking: nil, myUserID: nil, fixedNow: nil, isPreview: true)
        }
        #expect(try !RummyPanel.isBoardStage(scene(.lobby, status: nil)))
        #expect(try !RummyPanel.isBoardStage(scene(.room, status: .forming)), "탁자(forming)는 대기창이다")
        #expect(try RummyPanel.isBoardStage(scene(.playing, status: .active)))
        #expect(try RummyPanel.isBoardStage(scene(.finished, status: .finished)), "결과는 판 단계(지금 화면 그대로)")
        #expect(try !RummyPanel.isBoardStage(scene(.playing, status: nil)), "판 state 가 아직 없으면 대기창")
    }

    @Test
    func lobbyFacesCarryTheirOwnPerson() throws {
        // 없으면: 로비 얼굴 자리를 공용 얼굴로 옮기며 id 나 착용값을 빠뜨려도 초록이다(그 자리만 이니셜 · 남의 캐릭터가 선다).
        let code = try String(contentsOf: CheckCoreSourceLayout.macDirectory.appendingCheckSourcePath("RummyPanelLobby.swift"),
                              encoding: .utf8)
        for line in ["DuelLobbyFace(name: user.displayName ?? \"?\", userID: user.id.uuidString.lowercased(),",
                     "avatarURL: user.avatarUrl.flatMap(URL.init(string:)), characterHint: user.character,",
                     "DuelLobbyFace(name: host?.displayName ?? \"?\", userID: host?.id.uuidString.lowercased(),",
                     "avatarURL: host?.avatarUrl.flatMap(URL.init(string:)), characterHint: host?.character)",
                     "DuelLobbyFace(name: row.displayName ?? \"?\", userID: row.id.uuidString.lowercased(),",
                     "avatarURL: row.avatarUrl.flatMap(URL.init(string:)), characterHint: row.character)",
                     "DuelLobbyFace(name: seat.displayName ?? \"?\", userID: seat.userId.uuidString.lowercased(),",
                     "avatarURL: seat.avatarUrl.flatMap(URL.init(string:)), characterHint: seat.character)"] {
            #expect(code.contains(line), "얼굴 한 곳의 배선이 빠졌다: \(line)")
        }
        let room = try String(contentsOf: CheckCoreSourceLayout.macDirectory.appendingCheckSourcePath("RummyPanelRoom.swift"),
                              encoding: .utf8)
        let sites: [(String, String)] = [
            (code, "rummyLobbyFace(host: room.host)"), (code, "rummyLobbyFace(user)"), (code, "rummyLobbyFace(rank: row)"),
            (code, "rummyMyFace(me, userID: myID)"),
            (room, "rummyMyFace(me, userID: scene.myUserID, server: line.seat)"), (room, "rummyLobbyFace(seat: seat)"),
        ]
        for (text, site) in sites {
            #expect(text.contains(site), "대기창 얼굴 자리가 빠졌다: \(site)")
        }
    }
}
