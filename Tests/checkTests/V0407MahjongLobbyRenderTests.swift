import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 아잉 마작 대기창 · 내 방(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-mahjong.png` · `st-room.png` 와 같은 꼴의 가짜 값(받은 초대 · 연습 · 기다리는 방 둘 ·
// 순위 셋 / 방 사람 넷 · 판돈 카드 · 부를 사람 넷)으로 실제 패널(`MahjongPanel`)을 그린다. 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만
// 남긴다(창은 띄우지 않는다). 단언은 크기(1640×1200 @2x) · 핵심 글 · 같은 장면에서 한 값만 바꾼 기준선과의 픽셀 차.

private let mlNowMs: Double = 1_793_660_908_000
private let mlNow = Date(timeIntervalSince1970: mlNowMs / 1_000)
private let mlLavender = lobbyAccentRGB   // 강조색(맥 파랑 · 이름은 라벤더 가지 때 그대로)
private let mlMe = "bbbbbbbb-0000-4000-8000-000000000009"

private struct MLPerson {
    let id: String
    let name: String
    let character: String?
}

private let mlJiwoo = MLPerson(id: mlMe, name: "지우", character: "aing")
private let mlMinsu = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000001", name: "민수", character: nil)
private let mlDal = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000002", name: "달토끼", character: "ghost")
private let mlBada = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000003", name: "바다", character: "shiba")
private let mlSom = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000004", name: "솜사탕", character: "fox")
private let mlGureum = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000005", name: "구름빵", character: nil)
private let mlHaneul = MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000006", name: "하늘", character: nil)

private func mlPeer(_ p: MLPerson) -> [String: Any] {
    var peer: [String: Any] = ["id": p.id, "display_name": p.name]
    if let character = p.character { peer["character"] = character }
    return peer
}

private func mlRoom(_ id: Int, host: MLPerson, stake: Int, format: String, joined: Int, expiresIn: Double?, isPublic: Bool) -> [String: Any] {
    var room: [String: Any] = [
        "id": "cccccccc-0000-4000-8000-\(String(format: "%012d", id))", "host": mlPeer(host), "stake": stake, "format": format,
        "is_public": isPublic, "max_seats": 4,
        "seats": (0..<joined).map { i in ["user": i == 0 ? mlPeer(host) : ["id": "dddddddd-0000-4000-8000-\(String(format: "%012d", id * 10 + i))",
                                                                           "display_name": "손님\(i)"], "state": "joined"] },
    ]
    if let expiresIn { room["expires_at_ms"] = mlNowMs + expiresIn * 1_000 }
    return room
}

private func mlUser(_ p: MLPerson, working: Bool = false, inMatch: Bool = false, capable: Bool = true, focus: Bool = false,
                    blocked: Bool = false) -> [String: Any] {
    var user = mlPeer(p)
    user["is_working"] = working
    user["in_match"] = inMatch
    user["capable"] = capable
    user["focus_mode"] = focus
    if blocked { user["game_blocked"] = true }
    return user
}

private func mlDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}

@MainActor
private enum MLRetention {
    /// 스토어는 host 를 약참조로 든다 — 시험이 버리면 곧바로 해제되어 내 id 를 모른다.
    static var owners: [WorkTimerStore] = []
}

/// 내 id(지우)를 아는 스토어 — 스텁 서비스(네트워크 0)에 물린다. 시각은 고정.
@MainActor
private func mlStore(_ label: String) -> MahjongStore {
    let host = "v0407-mj-lobby-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in nil }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: GomokuTestDefaults.make("v0407-mahjong-lobby"), workspaceNotifications: nil)
    owner.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: mlMe)
    MLRetention.owners.append(owner)
    let store = MahjongStore(clock: { mlNow })
    store.attach(host: owner)
    store.timersEnabled = false
    return store
}

/// 시안 m-mahjong 과 같은 로비. `invites` 가 거짓이면 받은 초대가 없다(기준선).
@MainActor
private func mlLobbyStore(invites: Bool = true, publicRooms: Bool = true, users: [[String: Any]] = []) throws -> MahjongStore {
    let store = mlStore("lobby")
    let lobby: [String: Any] = [
        "status": "ok", "server_now_ms": mlNowMs, "stakes": [0, 3, 5, 10], "formats": ["tonpuu", "hanchan"],
        "me": ["ruby_balance": 42, "record": ["games": 16, "firsts": 5, "seconds": 4, "thirds": 4, "fourths": 3, "avg_rank": 2.31]],
        "invites": invites ? [mlRoom(1, host: mlMinsu, stake: 5, format: "tonpuu", joined: 2, expiresIn: 252, isPublic: false)] : [],
        "public_rooms": publicRooms
            ? [mlRoom(2, host: mlDal, stake: 3, format: "hanchan", joined: 3, expiresIn: 460, isPublic: true),
               mlRoom(3, host: mlBada, stake: 0, format: "tonpuu", joined: 1, expiresIn: nil, isPublic: true)]
            : [],
        "users": users,
    ]
    store.applyLobby(try mlDecoder().decode(MahjongLobbyResponse.self, from: JSONSerialization.data(withJSONObject: lobby)))
    let ranking: [String: Any] = [
        "status": "ok", "me": ["rank": 2, "games": 16, "firsts": 5, "avg_rank": 2.31],
        "rows": [["rank": 1, "user_id": mlSom.id, "display_name": mlSom.name, "character": "fox", "games": 24, "avg_rank": 1.92],
                 ["rank": 2, "user_id": mlMe, "display_name": mlJiwoo.name, "character": "aing", "games": 16, "avg_rank": 2.31],
                 ["rank": 3, "user_id": mlGureum.id, "display_name": mlGureum.name, "games": 11, "avg_rank": 2.55]],
    ]
    store.ranking = try mlDecoder().decode(MahjongRankingResponse.self, from: JSONSerialization.data(withJSONObject: ranking))
    return store
}

/// 부를 사람 넷(시안 st-room — 솜사탕 들어옴 · 구름빵 부름 · 바다 · 하늘 같이 못 함).
private var mlInvitees: [[String: Any]] {
    [mlUser(mlSom, working: true), mlUser(mlGureum), mlUser(mlBada, working: true), mlUser(mlHaneul, blocked: true)]
}

/// 시안 st-room 과 같은 내 방 — 방장 나(지우) · 솜사탕 들어옴 · 구름빵 부름 · 빈 자리. `joined` 4 면 넷이 다 앉는다.
@MainActor
private func mlRoomStore(joined: Int = 2, iAmHost: Bool = true, users: [[String: Any]] = mlInvitees) throws -> MahjongStore {
    let store = try mlLobbyStore(invites: false, users: users)
    let host = iAmHost ? mlJiwoo : mlSom
    let others = iAmHost ? [mlSom, mlGureum, mlBada] : [mlJiwoo, mlGureum, mlBada]
    let people = [host] + others
    let state: [String: Any] = [
        "match": ["id": "99999999-2222-4333-8444-555555555555", "status": "forming", "stake": 5, "format": "tonpuu", "is_public": false,
                  "seq": 3, "phase": "room", "room_expires_ms": mlNowMs + 252_000, "host": mlPeer(host)] as [String: Any],
        "members": people.enumerated().map { i, p -> [String: Any] in
            ["user": mlPeer(p), "state": i < joined ? "joined" : "invited", "is_host": i == 0]
        }.prefix(joined == 4 ? 4 : 3).map { $0 },
        "seats": [] as [Any], "my_seat": NSNull(), "server_now_ms": mlNowMs,
    ]
    store.match = try mlDecoder().decode(MahjongStatePayload.self, from: JSONSerialization.data(withJSONObject: state))
    return store
}

@MainActor
private func mlPanel(_ store: MahjongStore, overlay: MahjongOverlay? = nil) -> some View {
    MahjongPanel(store: store, me: { ChessPlayerFace(name: "지우", avatarURL: nil, characterID: "aing") },
                 clipsOverflowInsteadOfScroll: true, previewOverlay: overlay,
                 guideDefaults: GomokuTestDefaults.make("v0407-mahjong-lobby-guide"), previewNow: mlNow)
}

/// `rect`(pt) 안에서 `target` 과 채널마다 `tolerance` 안쪽인 픽셀 수.
private func mlCount(_ bitmap: NSBitmapImageRep, near target: (Int, Int, Int), tolerance: Int = 20, in rect: CGRect) -> Int {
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
private func mlDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, in rect: CGRect) -> Int {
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
private var mlLeft: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight,
           width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
private var mlRight: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding + DuelLobbyLayout.columnWidth + DuelLobbyLayout.columnSpacing,
           y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
/// 왼쪽 칸 그림 띠 아래.
private var mlBelowBand: CGRect {
    CGRect(x: mlLeft.minX, y: mlLeft.minY + DuelLobbyLayout.columnTop + DuelLobbyLayout.bandHeight,
           width: mlLeft.width, height: mlLeft.height - DuelLobbyLayout.columnTop - DuelLobbyLayout.bandHeight)
}

@Suite("맥 0.4.7 · 아잉 마작 대기창 · 내 방", .serialized)
@MainActor
struct V0407MahjongLobbyRenderTests {
    @Test(.gomokuDefaultsCleanup)
    func lobby() throws {
        // 대기창 한 장 — 820×600 두 칸 · 받은 초대(시안 '민수님이 초대했어요') · 혼자 연습 줄 · 기다리는 방 둘 · 마작 순위 셋(시안 m-mahjong).
        let store = try mlLobbyStore()
        let rep = try LobbyKitRender.bitmap(mlPanel(store))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200, "대기창이 820×600 이 아니다(\(rep.pixelsWide)×\(rep.pixelsHigh))")
        try LobbyKitRender.save(rep, "mahjong-lobby")

        // 받은 초대의 [참가](라벤더 채움) — 초대가 없으면 그림 띠 아래에 라벤더가 거의 없다(같은 장면에서 초대만 뺀 기준선).
        let bare = try LobbyKitRender.bitmap(mlPanel(try mlLobbyStore(invites: false)))
        let invited = mlCount(rep, near: mlLavender, in: mlBelowBand)
        let none = mlCount(bare, near: mlLavender, in: mlBelowBand)
        print("[마작 대기창] 띠 아래 라벤더 \(invited)px · 초대 없음 \(none)px")
        #expect(invited > none + 2_000, "받은 초대 [참가] 가 안 보인다")
        // 오른쪽 칸은 초대와 상관없다(초대는 왼쪽 칸 — 옛 '받은 초대 · 공개 방' 한 줄에서 갈라졌다).
        #expect(mlDiff(rep, bare, in: mlRight) == 0, "받은 초대가 오른쪽 칸에도 섰다")

        // 글(시안과 같은 꼴 · 지금 글 그대로).
        #expect(MahjongText.record(avg: 2.31, games: 16) == "평균 2.31등 · 16판")
        #expect(MahjongText.record(avg: 2.0, games: 7) == "7판 · 10판부터 순위")
        #expect(MahjongText.inviteFrom("민수") == "민수님이 초대했어요" && MahjongText.roomOf("달토끼") == "달토끼님의 방")
        #expect(MahjongText.roomLineTail(stake: 5, joined: 2, seconds: 252) == "5 · 2/4명 · 남은 4분 12초")
        #expect(MahjongText.roomLineTail(stake: 0, joined: 1, seconds: nil) == "판돈 없이 · 1/4명")
        #expect(MahjongText.roomLineTail(stake: 3, joined: 3, seconds: 48) == "3 · 3/4명 · 남은 48초", "'남은 4:12' 꼴이 남았다(인계 §9)")
        #expect(MahjongText.rankingTitle == "마작 순위" && MahjongText.rankHeader == "평균 등수 순 · 10판 이상")
        #expect(MahjongText.practiceLine == "로봇 셋과 · 연습판은 루비·기록이 없어요")
        #expect(MahjongText.myRankLine(games: 7, untilRanked: 3) == "7판 · 3판 더 하면 순위에 올라요")
        #expect(MahjongText.myRankLine(games: 12, untilRanked: 0) == "12판")
        // 공개 방은 받은 초대 · 내가 든 판을 뺀다(옛 거르기 그대로).
        #expect(MahjongLobbyOthers.publicRooms(store).map { $0.host?.displayName } == ["달토끼", "바다"])
        // 방이 없으면 내 방 화면이 아니다.
        #expect(MahjongRoomSummary.of(store) == nil)
    }

    @Test(.gomokuDefaultsCleanup)
    func myRoom() throws {
        // 내 방(시안 st-room) — '아잉 마작 · 내 방' · 방 사람 넷(방장 · 참가 · 초대 중 · 빈 자리) · 판돈 카드 · 안내 · [나가기][시작] ·
        // 기다리며 혼자 연습 · 부를 사람(참가 · 초대함 딱지 · [초대] · 같이 못 하는 사람 꺼진 [초대] + 풀이 줄).
        let store = try mlRoomStore()
        let rep = try LobbyKitRender.bitmap(mlPanel(store))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "mahjong-room")
        let room = try #require(MahjongRoomSummary.of(store))
        #expect(room.iAmHost && room.joined == 2 && room.stake == 5 && room.format == .tonpuu && !room.isPublic)
        #expect(room.seats.map(\.state) == [.host, .joined, .invited, .empty])
        #expect(room.seats.map(\.isMe) == [true, false, false, false])
        #expect(room.seats.map { $0.peer?.displayName } == ["지우", "솜사탕", "구름빵", nil])
        #expect(room.seats.map { MahjongRoomSummary.line($0.state) }
                == ["방장 · 들어옴", "들어옴", "부르는 중 · 답을 기다려요", "부르거나 누가 들어오길 기다려요"])
        #expect(room.seats.map { MahjongRoomSummary.badge($0.state) } == ["방장", "참가", "초대 중", nil])
        #expect(room.detail == "동풍전 · 초대한 사람만")
        #expect(MahjongRoomSummary.caption(joined: 2, seconds: 252) == "2/4명 · 남은 4분 12초")
        #expect(MahjongRoomSummary.status(joined: 2, isHost: true) == ("4명이 모여야 시작해요 · 앱을 끈 사람은 시작할 때 빠져요", false))
        #expect(MahjongRoomSummary.status(joined: 4, isHost: true) == ("4명이 모였어요 · 앱을 끈 사람은 시작할 때 빠져요", true))
        #expect(MahjongRoomSummary.status(joined: 4, isHost: false) == ("방장이 시작하기를 기다리고 있어요 · 앱을 끈 사람은 시작할 때 빠져요", true))
        #expect(DuelLobbyText.myRoomTitle(MahjongText.title) == "아잉 마작 · 내 방")
        // 부를 사람 딱지 — 들어옴 '참가' · 부름 '초대함' · 아직 단추.
        let ids = try [mlSom, mlGureum, mlBada].map { try #require(UUID(uuidString: $0.id)) }
        #expect(ids.map(room.membership(of:)) == [true, false, nil])
        #expect(MahjongText.joinedTag == "참가" && MahjongText.invited == "초대함")

        // 머리 제목이 바뀐다(같은 장면에서 방만 뺀 기준선 — 머리 가운데).
        let lobby = try LobbyKitRender.bitmap(mlPanel(try mlLobbyStore(invites: false, users: mlInvitees)))
        let title = CGRect(x: 250, y: 0, width: 320, height: DuelLobbyLayout.headerHeight)
        #expect(mlDiff(rep, lobby, in: title) > 300, "방에 들었는데 머리가 '아잉 마작' 그대로다")
    }

    @Test(.gomokuDefaultsCleanup)
    func startTurnsOnOnlyForFourAtTheHost() throws {
        // 넷이 모인 방장만 [시작](라벤더 채움)이 켜진다 — 셋이면 같은 단추 흐림, 손님이면 [나가기] 하나(전체 폭)와 오른쪽 마작 순위.
        let four = try mlRoomStore(joined: 4)
        let three = try mlRoomStore(joined: 3)
        #expect(four.canStart && !three.canStart)
        let fourRep = try LobbyKitRender.bitmap(mlPanel(four))
        let threeRep = try LobbyKitRender.bitmap(mlPanel(three))
        try LobbyKitRender.save(fourRep, "mahjong-room-four")
        let fourLav = mlCount(fourRep, near: mlLavender, tolerance: 12, in: mlLeft)
        let threeLav = mlCount(threeRep, near: mlLavender, tolerance: 12, in: mlLeft)
        print("[마작 내 방] 왼쪽 칸 라벤더 넷 \(fourLav)px · 셋 \(threeLav)px")
        #expect(fourLav > threeLav + 2_000, "넷이 모였는데 [시작]이 안 켜졌다")
        let guest = try mlRoomStore(joined: 3, iAmHost: false)
        #expect(!guest.isHost)
        let guestRoom = try #require(MahjongRoomSummary.of(guest))
        #expect(!guestRoom.iAmHost && guestRoom.seats.first?.isMe == false && guestRoom.seats.contains { $0.isMe })
        let guestRep = try LobbyKitRender.bitmap(mlPanel(guest))
        try LobbyKitRender.save(guestRep, "mahjong-room-guest")
        // 손님 오른쪽 칸 = 마작 순위(1~3위 라벤더 숫자 · 내 줄 틴트) — 방장 그림의 부를 사람 칸과 다르다.
        #expect(mlDiff(guestRep, threeRep, in: mlRight) > 20_000, "손님에게도 부를 사람 칸이 섰다")
    }

    @Test(.gomokuDefaultsCleanup)
    func createRoomSheet() throws {
        // 마작 '판돈 시트' = 방 만들기(인계 §5.1 — 판돈 시트와 같은 꼴): 판돈 · 판 길이 · 공개 · 나눔 + '판돈은 …' · [닫기][만들기].
        let store = try mlLobbyStore()
        store.selectedStake = .five
        let rep = try LobbyKitRender.bitmap(mlPanel(store, overlay: .createRoom))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "mahjong-stake")
        let plain = try LobbyKitRender.bitmap(mlPanel(store))
        // 시트 = 머리 아래 420 폭 · 판돈 · 판 길이 · 공개 세 줄 + 나눔 두 줄 + [닫기][만들기](맨 아래 ≈ 52 + 390).
        let sheet = CGRect(x: (820 - DuelLobbyLayout.sheetWidth) / 2, y: DuelLobbyLayout.headerHeight,
                           width: DuelLobbyLayout.sheetWidth, height: 400)
        #expect(mlDiff(rep, plain, in: sheet) > 50_000, "방 만들기 시트가 안 내려왔다")
        // 고른 판돈 칸 글 · [만들기](라벤더 채움).
        #expect(mlCount(rep, near: mlLavender, in: sheet) > 2_000, "[만들기] · 고른 판돈이 라벤더가 아니다")
        #expect(store.offeredStakes.map(\.rawValue) == [0, 3, 5, 10], "서버가 0 을 주면 '판돈 없이'가 맨 앞")
        #expect(MahjongText.split(stake: 5) + " · " + MahjongText.createHint
                == "1위 +10 · 2위 본전 · 3·4위 −5 · 판돈은 시작할 때 모두에게서 걷고, 등수대로 나눠 가져요.")
        #expect(MahjongSheetChoices.formats.map(\.title) == ["동풍전", "반장전"])
        #expect(MahjongSheetChoices.format(at: MahjongSheetChoices.formatIndex(.hanchan)) == .hanchan)
    }

    @Test(.gomokuDefaultsCleanup)
    func rulesPracticeAndGuideSheets() throws {
        // 규칙 = 머리 책 → 시트(세 탭 그대로 · 맨 위에 로비에서 뺀 부제 · 안내 글) · 혼자 연습 = 420 시트 · '처음이에요' = 640×400 시트.
        let store = try mlLobbyStore()
        let plain = try LobbyKitRender.bitmap(mlPanel(store))
        let below = CGRect(x: 18, y: DuelLobbyLayout.headerHeight, width: 784, height: 420)
        for (tab, name) in [(MahjongRulesTab.rules, "mahjong-rules"), (.yaku, "mahjong-rules-yaku"), (.scores, "mahjong-rules-scores")] {
            let rep = try LobbyKitRender.bitmap(mlPanel(store, overlay: .rules(tab)))
            #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200, "\(name) 가 창을 넘었다")
            try LobbyKitRender.save(rep, name)
            #expect(mlDiff(rep, plain, in: below) > 80_000, "\(name) 시트가 안 내려왔다")
        }
        #expect(MahjongLobbyRulesSheet.width == 784, "규칙 시트가 대기창(820) 안에 안 든다")
        #expect(MahjongText.rulesTitle == "아잉 마작 규칙")
        let practice = try LobbyKitRender.bitmap(mlPanel(store, overlay: .practiceStart))
        try LobbyKitRender.save(practice, "mahjong-practice")
        let sheet = CGRect(x: (820 - DuelLobbyLayout.sheetWidth) / 2, y: DuelLobbyLayout.headerHeight,
                           width: DuelLobbyLayout.sheetWidth, height: 260)
        #expect(mlDiff(practice, plain, in: sheet) > 40_000, "혼자 연습 시트가 안 내려왔다")
        let guide = try LobbyKitRender.bitmap(mlPanel(store, overlay: .firstTime(page: 0, launch: MahjongPracticeLaunch(format: .tonpuu, timed: false))))
        try LobbyKitRender.save(guide, "mahjong-guide")
        let card = CGRect(x: (820 - MahjongFirstTimeGuideSheet.size.width) / 2, y: DuelLobbyLayout.headerHeight,
                          width: MahjongFirstTimeGuideSheet.size.width, height: MahjongFirstTimeGuideSheet.size.height)
        #expect(mlDiff(guide, plain, in: card) > 80_000, "'처음이에요'가 안 내려왔다")
    }

    @Test(.gomokuDefaultsCleanup)
    func gameBlocked() throws {
        // 게임 잠그기(GGL v2) — 같이 못 하는 사람 줄(흐림 · '이 게임 못 함' · [초대] 글 그대로 꺼짐) + 풀이 줄 + 경고 알림.
        let store = try mlRoomStore(users: mlInvitees + [mlUser(MLPerson(id: "bbbbbbbb-0000-4000-8000-000000000007", name: "서연",
                                                                          character: "ghost"), blocked: true)])
        store.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let rep = try LobbyKitRender.bitmap(mlPanel(store))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "mahjong-ggl")
        let blocked = try mlDecoder().decode(MahjongLobbyUser.self, from: JSONSerialization.data(withJSONObject: mlUser(mlHaneul, working: true,
                                                                                                                       blocked: true)))
        #expect(MahjongUserRow.statusLine(blocked) == .muted("이 게임 못 함"), "막힌 사람이 근무 상태를 먼저 말한다")
        #expect(store.visibleUsers.suffix(2).allSatisfy { $0.gameBlocked == true }, "같이 못 하는 사람이 맨 뒤가 아니다")
        #expect(DuelLobbyText.blockedLegend == "이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요")
        #expect(MahjongText.noticeKind("소마 그룹 사람끼리는 할 수 없는 게임이에요") == .warning)
        #expect(MahjongText.noticeKind(GameBlockText.blockedFallback) == .warning)
        #expect(MahjongText.noticeKind("초대를 보냈어요") == .info, "기준선: 보통 안내는 경고가 아니다")
        // 상태 글(같은 상태는 같은 글 — 인계 §9 · 옛 자물쇠 단추 대신 까닭 글 — §12 M6).
        func user(_ fields: [String: Any]) throws -> MahjongLobbyUser {
            try mlDecoder().decode(MahjongLobbyUser.self, from: JSONSerialization.data(withJSONObject: fields))
        }
        #expect(MahjongUserRow.statusLine(try user(mlUser(mlBada, inMatch: true))) == .plain("대결 중"))
        #expect(MahjongUserRow.statusLine(try user(mlUser(mlBada, capable: false))) == .plain("앱 업데이트가 필요해요"))
        #expect(MahjongUserRow.statusLine(try user(mlUser(mlBada, focus: true))) == .plain("집중 모드"))
        #expect(MahjongUserRow.statusLine(try user(mlUser(mlBada, working: true))) == .working("근무 중"))
        #expect(MahjongUserRow.statusLine(try user(mlUser(mlBada))) == .plain("근무 안 함"))
        // 알림은 창 아래 가운데 하나 — 칸 위가 아니다(안내를 빼면 아래 띠만 달라진다).
        store.notice = nil
        let quiet = try LobbyKitRender.bitmap(mlPanel(store))
        let bottom = CGRect(x: 0, y: 600 - 80, width: 820, height: 80)
        let upper = CGRect(x: 0, y: 0, width: 820, height: 600 - 90)
        #expect(mlDiff(rep, quiet, in: bottom) > 2_000, "경고 알림이 창 아래에 안 뜬다")
        #expect(mlDiff(rep, quiet, in: upper) == 0, "알림이 칸을 밀었다")
    }

    @Test(.gomokuDefaultsCleanup)
    func crampedScreenWarnsInTheLobbyAndShrinksOnlyTheBoard() throws {
        // 좁은 화면 — 옛 머리 부제 자리의 '화면이 좁아 마작 판이 잘려요'가 창 아래 경고 알림으로(§12 M4). 대기창은 줄지 않는다.
        let store = try mlLobbyStore()
        let box = MahjongWindowScaleBox()
        box.scale = 0.82
        box.cramped = true
        let cramped = try LobbyKitRender.bitmap(MahjongScaledRoot(box: box) { mlPanel(store) })
        #expect(cramped.pixelsWide == 1640 && cramped.pixelsHigh == 1200, "대기창이 배율에 따라 줄었다")
        let roomy = try LobbyKitRender.bitmap(MahjongScaledRoot(box: MahjongWindowScaleBox()) { mlPanel(store) })
        let bottom = CGRect(x: 0, y: 600 - 80, width: 820, height: 80)
        #expect(mlDiff(cramped, roomy, in: bottom) > 2_000, "좁은 화면 경고가 안 뜬다")
        #expect(MahjongText.crampedNotice == "화면이 좁아 마작 판이 잘려요")
    }

    @Test
    func stageSizes() throws {
        // 창 단계 — 대기창은 820×600, 판은 지금 판 크기 1240×700(작은 화면이면 그 배율로 내림).
        #expect(CheckMahjongWindowController.lobbyContentSize == NSSize(width: 820, height: 600))
        #expect(CheckMahjongWindowController.boardContentSize == NSSize(width: 1240, height: 700))
        #expect(MahjongWindowScale.boardContentSize(scale: 1) == CGSize(width: 1240, height: 700))
        #expect(MahjongWindowScale.boardContentSize(scale: 0.82) == CGSize(width: 1016, height: 574))
    }

    @Test
    func lobbyFacesCarryTheirOwnPerson() throws {
        // 없으면: 로비 얼굴 자리를 공용 얼굴로 옮기며 id 나 착용값을 빠뜨려도 초록이다(그 자리만 이니셜 · 남의 캐릭터가 선다).
        let url = CheckCoreSourceLayout.macDirectory.appendingCheckSourcePath("MahjongPanelLobby.swift")
        let code = try String(contentsOf: url, encoding: .utf8)
        for line in ["DuelLobbyFace(name: user.displayName ?? \"?\", userID: user.id.uuidString.lowercased(),",
                     "avatarURL: user.avatarUrl.flatMap(URL.init(string:)), characterHint: user.character,",
                     "DuelLobbyFace(name: peer?.displayName ?? \"?\", userID: peer?.id,",
                     "avatarURL: peer?.avatarUrl.flatMap(URL.init(string:)), characterHint: peer?.character)",
                     "DuelLobbyFace(name: row.displayName ?? \"?\", userID: row.userId,",
                     "avatarURL: row.avatarUrl.flatMap(URL.init(string:)), characterHint: row.character)"] {
            #expect(code.contains(line), "얼굴 한 곳의 배선이 빠졌다: \(line)")
        }
        let room = try String(contentsOf: CheckCoreSourceLayout.macDirectory.appendingCheckSourcePath("MahjongPanelRoom.swift"),
                              encoding: .utf8)
        let sites: [(String, String)] = [
            (code, "mahjongLobbyFace(peer: room.host)"), (code, "mahjongLobbyFace(user, showsWorking: true)"),
            (code, "mahjongLobbyFace(rank: row)"), (code, "mahjongMyFace(me, userID: myID)"),
            (room, "mahjongMyFace(me, userID: seat.peer?.id, server: seat.peer)"), (room, "mahjongLobbyFace(peer: seat.peer)"),
        ]
        for (text, site) in sites {
            #expect(text.contains(site), "대기창 얼굴 자리가 빠졌다: \(site)")
        }
    }
}
