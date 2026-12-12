import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 아잉 박치기 축구 대기창(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-soccer.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` · `st-ggl-recv.png` 와
// 같은 꼴의 값으로 실제 `BumpSoccerPanel` 을 그린다(창은 띄우지 않는다 — `bumpSoccerClipsListInsteadOfScroll` 갈래는 칸 · 시트를 잘라 그린다).
// 스토어는 진짜(`BumpSoccerDuelStore`) — 서비스 없음(네트워크 없음) · 시험이 쥔 시계.
// 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다: soccer-lobby · soccer-lobby-more · soccer-lobby-closed · soccer-stake · soccer-rules · soccer-ggl.
// 단언은 크기(1640×1200 @2x) · 칸이 실제로 내용을 그리는가(기준선이 갈리는 짝) · 핵심 글(값으로) · 창 단계(대기창 ↔ 판).

// MARK: - 픽스처

private let bslNowMs = 1_800_000_000_000.0

private func bslID(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }

private func bslUser(_ name: String, _ n: Int, _ character: String? = nil, working: Bool = false, capable: Bool? = true,
                     inMatch: Bool = false, focused: Bool = false, blocked: Bool = false) -> BumpSoccerDuelUserRow {
    BumpSoccerDuelUserRow(id: bslID(n), displayName: name, character: character, isWorking: working, inMatch: inMatch,
                          capable: capable, focusMode: focused, gameBlocked: blocked)
}

private func bslPeer(_ user: BumpSoccerDuelUserRow) -> BumpSoccerDuelPeerRow {
    BumpSoccerDuelPeerRow(id: user.id, displayName: user.displayName, character: user.character)
}

private let bslJunho = bslUser("준호", 6, "squirrel", working: true)
private let bslSky = bslUser("하늘", 8, focused: true)
private let bslOld = bslUser("옛폰", 4, capable: false)
private let bslChallenger = bslUser("도전자", 2)
private let bslSeoyeon = bslUser("서연", 7, "ghost")
private let bslCotton = bslUser("솜사탕", 1, "fox", working: true)
private let bslJelly = bslUser("해파리", 3, "jellyfish", working: true, inMatch: true)

private func bslInvite(from user: BumpSoccerDuelUserRow, _ n: Int, stake: Int, seconds: Double, engine: Int? = nil) -> BumpSoccerDuelInviteRow {
    BumpSoccerDuelInviteRow(matchId: bslID(800 + n), from: bslPeer(user), stake: stake, expiresAtMs: bslNowMs + seconds * 1000,
                            engineVersion: engine)
}

private let bslSentRow = BumpSoccerDuelInviteRow(matchId: bslID(810), to: bslPeer(bslCotton), stake: 0, expiresAtMs: bslNowMs + 38_000)

/// 시안 m-soccer 와 같은 꼴의 가게(그림 띠 '2승 1패 0무 · 5등' · 💎42 · 받은 신청 도전자 '판돈 없이 · 42초' · 상대 셋).
@MainActor
private func bslStore(incoming: [BumpSoccerDuelInviteRow]? = nil, sent: Bool = false,
                      users: [BumpSoccerDuelUserRow]? = nil, stakes: [Int] = [0], wins: Int? = 2) -> BumpSoccerDuelStore {
    let store = BumpSoccerDuelStore()
    store.clock = { Date(timeIntervalSince1970: bslNowMs / 1000) }
    store.uptime = { 1_000 }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.doorOpen = true
    store.lobby = BumpSoccerDuelLobbyResponse(
        status: .ok, serverNowMs: bslNowMs, stakes: stakes,
        me: BumpSoccerDuelLobbyMe(rubyBalance: 42, wins: wins, losses: 1, draws: 0,
                                  incoming: incoming ?? [bslInvite(from: bslChallenger, 0, stake: 0, seconds: 42)],
                                  outgoing: sent ? bslSentRow : nil),
        users: users ?? [bslJunho, bslSky, bslOld])
    store.ranking = BumpSoccerDuelRankingResponse(status: .ok, me: BumpSoccerDuelRankingMe(rank: 5, wins: 2, losses: 1, draws: 0))
    return store
}

/// 기다리는 방 하나(시안 '달토끼 · 판돈 없이 · 1분째 기다림').
@MainActor
private func bslRooms(door: Bool = true) -> DuelRoomStore {
    let nowSeconds = bslNowMs / 1000
    let store = DuelRoomStore(clock: { Date(timeIntervalSince1970: nowSeconds) })
    store.doorOpen = door
    let now = nowSeconds * 1000
    store.rooms[.bumpSoccer] = [
        DuelRoom(id: "00000000-0000-4000-8000-000000000b71", game: .bumpSoccer, stake: 0, createdMs: now - 65_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000171", displayName: "달토끼", character: "ghost")),
    ]
    store.loadedGames.insert(.bumpSoccer)
    store.rubyBalanceSource = { 42 }
    return store
}

private func bslArt() -> BumpSoccerArt {
    BumpSoccerArt(cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("bsl-no-art-\(UUID().uuidString)"),
                  readsCache: false, usesNetwork: false)
}

@MainActor
private func bslPanel(_ store: BumpSoccerDuelStore?, model: BumpSoccerPracticeModel? = nil,
                      stakeTarget: BumpSoccerDuelUserRow? = nil, rules: Bool = false) -> some View {
    let me = ChessPlayerFace(name: "콩이", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
    return BumpSoccerPanel(model: model ?? BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bsl-panel")), me: { me },
                           art: bslArt(), players: BumpSoccerFaces.players(), duel: store,
                           previewStakeTarget: stakeTarget, previewRules: rules)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
}

/// 칸 자리(pt) — 머리 52 아래 · 좌우 여백 18 · 칸 383.
private let bslLeftColumn = CGRect(x: 18, y: 52, width: 383, height: 548)
private let bslRightColumn = CGRect(x: 419, y: 52, width: 383, height: 548)
private let bslBand = CGRect(x: 18, y: 56, width: 383, height: 132)
private let bslSheetBox = CGRect(x: 200, y: 52, width: 420, height: 230)

/// 사각형(pt) 안에서 두 그림의 채널 최대 차.
private func bslDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let da = a.bitmapData, let db = b.bitmapData, a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return -1 }
    let spp = a.samplesPerPixel, bpr = a.bytesPerRow
    var worst = 0
    for y in stride(from: Int(rect.minY * 2), to: min(Int(rect.maxY * 2), a.pixelsHigh), by: 2) {
        for x in stride(from: Int(rect.minX * 2), to: min(Int(rect.maxX * 2), a.pixelsWide), by: 2) {
            let o = y * bpr + x * spp
            for c in 0..<3 { worst = max(worst, abs(Int(da[o + c]) - Int(db[o + c]))) }
        }
    }
    return worst
}

/// 색 근처 픽셀 수(채널마다 ±tolerance).
private func bslCount(_ bitmap: NSBitmapImageRep, rect: CGRect, rgb: (Int, Int, Int), tolerance: Int) -> Int {
    guard let data = bitmap.bitmapData else { return 0 }
    let spp = bitmap.samplesPerPixel, bpr = bitmap.bytesPerRow
    var hits = 0
    for y in max(0, Int(rect.minY * 2))..<min(Int(rect.maxY * 2), bitmap.pixelsHigh) {
        for x in max(0, Int(rect.minX * 2))..<min(Int(rect.maxX * 2), bitmap.pixelsWide) {
            let o = y * bpr + x * spp
            if abs(Int(data[o]) - rgb.0) <= tolerance && abs(Int(data[o + 1]) - rgb.1) <= tolerance
                && abs(Int(data[o + 2]) - rgb.2) <= tolerance { hits += 1 }
        }
    }
    return hits
}

/// 강조색(공용 토큰 `DuelLobbyTheme.accent` — 지금 값이 무엇이든) 근처 픽셀 수.
@MainActor
private func bslAccent(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let accent = NSColor(DuelLobbyTheme.accent).usingColorSpace(.sRGB) else { return 0 }
    return bslCount(bitmap, rect: rect,
                    rgb: (Int(accent.redComponent * 255), Int(accent.greenComponent * 255), Int(accent.blueComponent * 255)),
                    tolerance: 18)
}

/// 주석을 걷은 소스(소스 계약 — 주석 속 낱말에 속지 않게).
private func bslStripped(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
        guard let range = line.range(of: "//") else { return String(line) }
        return String(line[..<range.lowerBound])
    }.joined(separator: "\n")
}

// MARK: - 그림

@Suite("맥 0.4.7 · 아잉 박치기 축구 대기창", .serialized)
@MainActor
struct V0407BumpSoccerLobbyRenderTests {
    /// 1:1 문을 열고(앱 배선 `BumpSoccerDuelSlot.isOpen` 과 같은 자리) 방 스토어를 끼운 채 몸을 돌린다.
    private func withDoor<T>(open: Bool = true, rooms: DuelRoomStore?, _ body: () throws -> T) rethrows -> T {
        let saved = (DuelRoomsHub.store, BumpSoccerDuelSlot.isOpen)
        defer { DuelRoomsHub.store = saved.0; BumpSoccerDuelSlot.isOpen = saved.1 }
        DuelRoomsHub.store = rooms
        BumpSoccerDuelSlot.isOpen = { open }
        return try body()
    }

    @Test("대기창 = 820×600 두 칸 — 시안 m-soccer 와 같은 칸(그림 띠 · 받은 신청 · 연습 | 기다리는 방 · 상대 고르기 — 관전 · 순위 없음)",
          .gomokuDefaultsCleanup)
    func lobbyMatchesTheMock() throws {
        let store = bslStore()
        defer { store.reset() }
        let lobby = try withDoor(rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(store)) }
        try LobbyKitRender.save(lobby, "soccer-lobby")
        #expect(lobby.pixelsWide == 1640 && lobby.pixelsHigh == 1200, "대기창이 \(lobby.pixelsWide)×\(lobby.pixelsHigh)px 다")

        // ★ 기준선이 갈린다: 받은 신청이 없으면 왼쪽 칸 띠 아래가, 방 문이 닫히면 오른쪽 칸 위가 달라진다(칸이 실제로 그 내용을 그린다).
        let bare = bslStore(incoming: [])
        defer { bare.reset() }
        let noInvites = try withDoor(rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(bare)) }
        #expect(bslDiff(lobby, noInvites, rect: CGRect(x: 18, y: 190, width: 383, height: 120)) > 60, "받은 신청이 왼쪽 칸에 안 그려졌다")
        #expect(bslDiff(lobby, noInvites, rect: bslBand) < 8, "받은 신청을 뺐는데 그림 띠가 바뀌었다")
        #expect(bslDiff(lobby, noInvites, rect: bslRightColumn) < 8, "받은 신청을 뺐는데 상대 칸이 바뀌었다")
        let roomsClosed = try withDoor(rooms: bslRooms(door: false)) { try LobbyKitRender.bitmap(bslPanel(store)) }
        #expect(bslDiff(lobby, roomsClosed, rect: CGRect(x: 419, y: 52, width: 383, height: 140)) > 60,
                "방 문이 열렸는데 오른쪽 칸 맨 위에 '기다리는 방' 이 안 섰다")
        // 연습 카드는 늘 선다 — 1:1 문이 닫혀도(옛 연습 카드처럼). 문이 닫히면 오른쪽 칸은 킥오프 장면 한 장이고 띠 딱지가 없다.
        let closed = try withDoor(open: false, rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(store)) }
        try LobbyKitRender.save(closed, "soccer-lobby-closed")
        #expect(bslDiff(lobby, closed, rect: bslRightColumn) > 60, "1:1 문이 닫혔는데 오른쪽 칸에 상대 칸이 남았다")
        #expect(bslDiff(lobby, closed, rect: CGRect(x: 18, y: 150, width: 383, height: 36)) > 60, "1:1 문이 닫혔는데 띠 딱지(전적 · 루비)가 남았다")
        #expect(bslDiff(closed, try withDoor(open: false, rooms: nil) { try LobbyKitRender.bitmap(bslPanel(nil)) }, rect: bslLeftColumn) < 8,
                "스토어 없는 창과 문 닫힌 창의 왼쪽 칸이 다르다")

        // 강조색(공용 토큰)이 실제로 그려진다 — [수락] 채운 단추 · 고른 세기 칸 글 · [참가] · [신청] 틴트 · '+ 방 만들기'.
        let accent = (left: bslAccent(lobby, rect: bslLeftColumn), right: bslAccent(lobby, rect: bslRightColumn))
        print("[축구 대기창] 강조색 왼쪽 \(accent.left)px · 오른쪽 \(accent.right)px")
        #expect(accent.left > 400, "왼쪽 칸에 강조색이 없다([수락] · 고른 세기)")
        #expect(accent.right > 100, "오른쪽 칸에 강조색이 없다(+ 방 만들기 · [참가] · [신청])")
        // 옛 로비의 게임 전용 단추 · 칸 연보라(#BAA3FF — `BumpSoccerInk.me`)는 대기창에서 걷었다. 그림 띠(아래 188pt 까지) 밑만 센다.
        // 강조색이 그 연보라 근처면(토큰 값) 재지 않는다.
        let accentIsOldInk = NSColor(DuelLobbyTheme.accent).usingColorSpace(.sRGB)
            .map { abs($0.redComponent * 255 - 0xBA) < 8 && abs($0.greenComponent * 255 - 0xA3) < 8 && abs($0.blueComponent * 255 - 0xFF) < 8 } ?? false
        if !accentIsOldInk {
            let ink = bslCount(lobby, rect: CGRect(x: 0, y: 190, width: 820, height: 410), rgb: (0xBA, 0xA3, 0xFF), tolerance: 5)
            #expect(ink < 40, "대기창에 옛 축구 단추 연보라(#BAA3FF)가 \(ink)px 남았다")
        }
        // 칸 차례 · 글(값으로) — 탭 · 판돈 줄 · '1:1 대결' 머리 · '연습 · 기록 없음' 딱지 · '내 전적' 줄은 대기창에 없다.
        #expect(store.visibleInvites.count == 1 && store.outgoing == nil && store.visibleUsers.count == 3)
        #expect(BumpSoccerPanelText.bandRecord(me: store.lobby?.me, rank: store.ranking?.me?.rank) == "2승 1패 0무 · 5등")
        #expect(BumpSoccerPanelText.rubyBalance(store) == 42)
        #expect(!BumpSoccerStakeSheet.isNeeded(store), "서버 판돈이 하나([0])인데 판돈 시트를 연다")
    }

    @Test("받은 신청 여럿(N건) · 보낸 신청 · 상대 칸 빈 글 · 띠 딱지(전적 없으면 없음)", .gomokuDefaultsCleanup)
    func lobbyVariants() throws {
        let more = bslStore(incoming: [bslInvite(from: bslChallenger, 0, stake: 0, seconds: 42),
                                       bslInvite(from: bslSeoyeon, 1, stake: 0, seconds: 65)], sent: true)
        defer { more.reset() }
        let moreImage = try withDoor(rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(more)) }
        try LobbyKitRender.save(moreImage, "soccer-lobby-more")
        let one = bslStore()
        defer { one.reset() }
        let oneImage = try withDoor(rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(one)) }
        #expect(bslDiff(moreImage, oneImage, rect: CGRect(x: 18, y: 190, width: 383, height: 410)) > 60,
                "둘째 받은 신청 · 보낸 신청이 왼쪽 칸에 안 그려졌다")
        #expect(more.visibleInvites.count == 2 && more.outgoing != nil)
        // 보낸 신청이 있으면 모든 [신청]이 꺼진다(지금 조건) — 오른쪽 칸 [신청] 틴트가 꺼진 꼴로 바뀐다.
        #expect(!BumpSoccerOpponentList.canChallenge(bslJunho, store: more) && BumpSoccerOpponentList.canChallenge(bslJunho, store: one))
        let challengeButtons = CGRect(x: 720, y: 190, width: 90, height: 360)
        #expect(bslAccent(moreImage, rect: challengeButtons) + 100 < bslAccent(oneImage, rect: challengeButtons),
                "보낸 신청이 있는데 [신청]이 켜진 꼴이다")
        // 받은 로비에 사람이 없으면 카드 안에 지금 빈 글 — 칸은 그대로 선다(머리 '상대 고르기').
        let empty = bslStore(incoming: [], users: [])
        defer { empty.reset() }
        #expect(BumpSoccerOpponentList.emptyText(empty) == BumpSoccerDuelText.noPeople)
        empty.lobbyLoadFailed = true
        #expect(BumpSoccerOpponentList.emptyText(empty) == BumpSoccerDuelText.checkConnection)
        empty.lobbyLoadFailed = false
        let emptyImage = try withDoor(rooms: nil) { try LobbyKitRender.bitmap(bslPanel(empty)) }
        let full = bslStore(incoming: [])
        defer { full.reset() }
        #expect(bslDiff(emptyImage, try withDoor(rooms: nil) { try LobbyKitRender.bitmap(bslPanel(full)) }, rect: bslRightColumn) > 60,
                "★ 기준선: 사람이 있는 로비와 빈 로비의 오른쪽 칸이 같다")
        // 전적이 아직 없으면 띠 딱지를 세우지 않는다(옛 '내 전적' 줄도 값이 없었다).
        #expect(BumpSoccerPanelText.bandRecord(me: BumpSoccerDuelLobbyMe(rubyBalance: 3), rank: 1) == nil)
        #expect(BumpSoccerPanelText.bandRecord(me: BumpSoccerDuelLobbyMe(wins: 1), rank: nil) == "1승 0패 0무")
    }

    @Test("판돈 시트 — 서버가 판돈을 둘 이상 줄 때만 [신청] 뒤 '준호님에게 신청' · 서버 판돈 그대로 · 지난 값 미리 고름 · '5 걸고 신청하기'",
          .gomokuDefaultsCleanup)
    func stakeSheet() throws {
        // 보낸 신청이 있으면 [신청]이 꺼져 시트를 열 수 없다(지금 조건) — 시트가 서는 가게는 보낸 신청이 없다.
        let store = bslStore(stakes: [0, 3, 5, 10])
        defer { store.reset() }
        store.selectedStake = 5
        #expect(BumpSoccerStakeSheet.isNeeded(store), "서버 판돈이 넷인데 시트를 안 연다")
        let (sheet, plain, three) = try withDoor(rooms: bslRooms()) { () throws -> (NSBitmapImageRep, NSBitmapImageRep, NSBitmapImageRep) in
            let sheet = try LobbyKitRender.bitmap(bslPanel(store, stakeTarget: bslJunho))
            let plain = try LobbyKitRender.bitmap(bslPanel(store))
            store.selectedStake = 3
            let three = try LobbyKitRender.bitmap(bslPanel(store, stakeTarget: bslJunho))
            store.selectedStake = 5
            return (sheet, plain, three)
        }
        try LobbyKitRender.save(sheet, "soccer-stake")
        #expect(sheet.pixelsWide == 1640 && sheet.pixelsHigh == 1200)
        #expect(bslDiff(sheet, plain, rect: bslSheetBox) > 60, "판돈 시트가 안 그려졌다")
        #expect(bslAccent(sheet, rect: bslSheetBox) > 300, "확인 단추 '5 걸고 신청하기'(강조색 채움)가 안 보인다")
        // 지난 값 미리 고름 — 기억한 판돈이 바뀌면 시트가 갈린다(기준선: 3).
        #expect(bslDiff(sheet, three, rect: bslSheetBox) > 60, "기억한 판돈이 시트에 미리 골라져 있지 않다")
        #expect(BumpSoccerStakeSheet.initialStake(store) == 5)
        // 서버가 판돈 하나만 주면(처음 [0]) 시트 없이 지금처럼 바로 보낸다. 지난 값이 목록에 없으면 고르지 않은 채 연다.
        let single = bslStore(stakes: [0])
        defer { single.reset() }
        #expect(!BumpSoccerStakeSheet.isNeeded(single))
        let hold = bslStore(stakes: [3, 5])
        defer { hold.reset() }
        hold.selectedStake = 0
        #expect(BumpSoccerStakeSheet.isNeeded(hold) && BumpSoccerStakeSheet.initialStake(hold) == nil, "목록에 없는 지난 값(0)을 골라 둔 채 열었다")
        // 글 — [신청] 게임의 확인 단추 꼴 · 제목.
        #expect(BumpSoccerPanelText.challengeWithStake(5) == "5 걸고 신청하기"
                && BumpSoccerPanelText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(DuelLobbyText.challengeTitle(bslJunho.name) == "준호님에게 신청")
        // 시트 확인 단추가 켜지는 조건 = 옛 [신청] 조건 그대로(대결 중 · 앱 업데이트 · 보낸 신청이 있으면 꺼짐).
        #expect(BumpSoccerOpponentList.canChallenge(bslJunho, store: store), "★ 기준선: 보낸 신청이 없으면 [신청]이 켜진다")
        let pending = bslStore(sent: true, stakes: [0, 3, 5, 10])
        defer { pending.reset() }
        #expect(!BumpSoccerOpponentList.canChallenge(bslJunho, store: pending), "보낸 신청이 있는데 [신청]이 켜졌다")
        let pendingSheet = try withDoor(rooms: bslRooms()) { try LobbyKitRender.bitmap(bslPanel(pending, stakeTarget: bslJunho)) }
        #expect(bslAccent(pendingSheet, rect: bslSheetBox) < bslAccent(sheet, rect: bslSheetBox) / 2,
                "보낸 신청이 있는데 확인 단추가 켜진 꼴이다")
        #expect(!BumpSoccerOpponentList.canChallenge(bslOld, store: store) && !BumpSoccerOpponentList.canChallenge(bslJelly, store: store)
                && !BumpSoccerOpponentList.canChallenge(bslSky, store: store))
    }

    @Test("규칙 시트 — 머리 책 단추 · '규칙' · 대기창에서 뺀 규칙 한 줄 · 키 줄 넷(옛 조작 줄과 같은 글)", .gomokuDefaultsCleanup)
    func rulesSheet() throws {
        let store = bslStore()
        defer { store.reset() }
        let (rules, plain) = try withDoor(rooms: bslRooms()) {
            (try LobbyKitRender.bitmap(bslPanel(store, rules: true)), try LobbyKitRender.bitmap(bslPanel(store)))
        }
        try LobbyKitRender.save(rules, "soccer-rules")
        #expect(rules.pixelsWide == 1640 && rules.pixelsHigh == 1200)
        #expect(bslDiff(rules, plain, rect: CGRect(x: 200, y: 52, width: 420, height: 220)) > 60, "규칙 시트가 안 그려졌다")
        #expect(BumpSoccerPanelText.rulesParagraphs == ["60초 · 먼저 5골 · 같으면 연장 30초"], "대기창에서 뺀 규칙 한 줄")
        #expect(BumpSoccerPanelText.rulesParagraphs.first == BumpSoccerDuelText.tagline)
        // 키 줄 넷은 옛 미리보기 아래 조작 줄(키 모양 + 뜻)과 같은 키 · 같은 글 — 이으면 보이스오버 글의 키 차례와 같다.
        let joined = BumpSoccerPanelText.controlKeys.map { "\($0.keys) \($0.meaning)" }.joined(separator: " · ")
        #expect(joined == "← → 이동 · ↑ 점프 · 스페이스 차기 · esc 정지", "키 줄이 옛 조작 줄과 다르다: \(joined)")
        #expect(BumpSoccerDuelText.controlsLine + " · esc 정지" == joined, "1:1 조작 줄 + 연습 정지와 같은 글이어야 한다")
        #expect(DuelLobbyText.rulesButton == "규칙")
    }

    @Test("게임 잠그기(GGL v2) — 같이 못 하는 사람 줄은 맨 뒤 · 흐리게 · '이 게임 못 함' · [신청] 꺼짐 + 풀이 줄 · 거절된 받은 신청은 [거절]만 + 까닭 · 경고 알림",
          .gomokuDefaultsCleanup)
    func gameBlockedRows() throws {
        let blockedSky = bslUser("하늘", 8, blocked: true)
        let blockedSeoyeon = bslUser("서연", 7, "ghost", blocked: true)
        let blockedInvite = bslInvite(from: bslSeoyeon, 1, stake: 0, seconds: 41)
        let store = bslStore(incoming: [bslInvite(from: bslChallenger, 0, stake: 0, seconds: 42), blockedInvite],
                             users: [blockedSky, bslJunho, blockedSeoyeon, bslOld])
        defer { store.reset() }
        let blocks = GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.bumpSoccer])])
        store.gameBlockHook = GameBlockHook(blocks: { blocks })
        store.blockedInviteIDs.insert(blockedInvite.matchId.lowercased())
        store.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let ggl = try withDoor(rooms: nil) { try LobbyKitRender.bitmap(bslPanel(store)) }
        try LobbyKitRender.save(ggl, "soccer-ggl")
        #expect(ggl.pixelsWide == 1640 && ggl.pixelsHigh == 1200)
        // ★ 기준선: 같은 사람 · 같은 신청이 막히지 않은 가게.
        let open = bslStore(incoming: [bslInvite(from: bslChallenger, 0, stake: 0, seconds: 42), blockedInvite],
                            users: [bslUser("하늘", 8), bslJunho, bslSeoyeon, bslOld])
        defer { open.reset() }
        let openImage = try withDoor(rooms: nil) { try LobbyKitRender.bitmap(bslPanel(open)) }
        #expect(bslDiff(ggl, openImage, rect: bslRightColumn) > 60, "같이 못 하는 사람 줄 · 풀이 줄이 안 그려졌다")
        #expect(bslDiff(ggl, openImage, rect: CGRect(x: 18, y: 190, width: 383, height: 200)) > 60,
                "거절된 받은 신청이 [거절]만 + 까닭으로 안 바뀌었다")
        #expect(bslDiff(ggl, openImage, rect: CGRect(x: 130, y: 530, width: 560, height: 60)) > 60, "막힘 알림이 안 떴다")
        // 줄 차례 · 꼴: 못 하는 사람은 맨 뒤 · 단추 글은 '신청' 그대로 꺼짐 · 상태 글은 흐린 '이 게임 못 함'.
        let lastTwoBlocked = store.visibleUsers.suffix(2).allSatisfy { $0.isGameBlocked }
        #expect(lastTwoBlocked, "같이 못 하는 사람이 맨 뒤가 아니다")
        #expect(!BumpSoccerOpponentList.canChallenge(blockedSky, store: store))
        #expect(BumpSoccerOpponentRow.rowLine(blockedSky) == .muted(DuelLobbyText.blockedStatus))
        #expect(BumpSoccerOpponentRow.isDimmed(blockedSky) && !BumpSoccerOpponentRow.isDimmed(bslOld), "바쁜 · 옛 앱 줄은 흐리지 않는다(지금 그대로)")
        // 거절된 받은 신청의 까닭 = 지금 스토어 값(그룹 이름 붙은 글) · 막히지 않은 신청은 까닭 없음.
        #expect(store.inviteBlockReason(blockedInvite.matchId) == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(BumpSoccerIncomingRow(store: store, row: blockedInvite, blockReason: store.inviteBlockReason(blockedInvite.matchId))
            .lockReason == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(store.inviteBlockReason(bslID(800)) == nil)
        // 이 앱 판 번호로 못 받는 신청(옛 '업데이트 전' 글)도 [수락] 대신 같은 자리 까닭 '앱 업데이트가 필요해요'.
        let oldInvite = bslInvite(from: bslChallenger, 3, stake: 0, seconds: 42, engine: 999)
        #expect(BumpSoccerIncomingRow(store: store, row: oldInvite).lockReason == DuelLobbyText.updateRequired)
        // 알림 꼴: 막힘 글은 경고 · 연결 안내는 정보(기준선).
        #expect(BumpSoccerPanelText.isGameBlockedNotice("소마 그룹 사람끼리는 할 수 없는 게임이에요"))
        #expect(BumpSoccerPanelText.isGameBlockedNotice(GameBlockText.blockedFallback))
        #expect(!BumpSoccerPanelText.isGameBlockedNotice(BumpSoccerDuelText.checkConnection), "기준선: 연결 안내는 경고가 아니다")
        #expect(DuelLobbyText.blockedStatus == "이 게임 못 함")
    }

    @Test("대기창 글 — 시안 · 인계 §9 와 같은 글(값으로) · 연습 칸 세 세기")
    func lobbyTexts() {
        #expect(BumpSoccerPanelText.incomingLine(stake: 0, secondsLeft: 42) == "판돈 없이 · 42초")
        #expect(BumpSoccerPanelText.incomingLine(stake: 5, secondsLeft: 48) == "5 · 48초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(BumpSoccerPanelText.incomingLine(stake: 0, secondsLeft: nil) == "판돈 없이")
        #expect(BumpSoccerPanelText.outgoingLine(stake: 0, secondsLeft: 38) == "판돈 없이 · 답을 기다려요 · 38초")
        #expect(BumpSoccerPanelText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 58_300) == 42, "올림")
        #expect(BumpSoccerPanelText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 130_000) == 0)
        // 같은 글(§9): '업데이트 전' → '앱 업데이트가 필요해요' · '집중 중' → '집중 모드' · '신청할 사람' → '상대 고르기'.
        #expect(BumpSoccerOpponentRow.statusText(bslOld) == "앱 업데이트가 필요해요")
        #expect(BumpSoccerOpponentRow.statusText(bslUser("옛서버", 9, capable: nil)) == DuelLobbyText.updateRequired)
        #expect(BumpSoccerOpponentRow.statusText(bslSky) == "집중 모드")
        #expect(DuelLobbyText.opponents == "상대 고르기")
        // 그 밖의 상태 글은 지금 글 그대로(대결 중 · 근무 중 · 없으면 줄 없음).
        #expect(BumpSoccerOpponentRow.statusText(bslJelly) == "대결 중")
        #expect(BumpSoccerOpponentRow.rowLine(bslJunho) == .working("근무 중"))
        #expect(BumpSoccerOpponentRow.rowLine(bslUser("쉬는사람", 12)) == .plain("근무 안 함"), "근무 안 하는 사람 줄이 열 게임 같은 글('근무 안 함' — #d_aDb0JFlIefFq)이 아니다")
        #expect(BumpSoccerDuelText.challenge == "신청" && BumpSoccerNoticeText.gameName == "아잉 박치기 축구")
        // 연습 칸 — 지금 세기 세 칸 그대로(쉬움 '아침 하늘' │ 보통 '해질녘' │ 어려움 '밤 경기') · 처음 고른 칸은 마지막 세기.
        #expect(BumpSoccerPracticeCard.levels.map(\.title) == ["쉬움", "보통", "어려움"])
        #expect(BumpSoccerPracticeCard.levels.map(\.detail) == ["아침 하늘", "해질녘", "밤 경기"])
        #expect(BumpSoccerPracticeCard.index(of: .normal) == 1 && BumpSoccerPracticeCard.level(at: 2) == .hard
                && BumpSoccerPracticeCard.level(at: 9) == .hard && BumpSoccerPracticeCard.level(at: -1) == .easy)
        #expect(DuelLobbyText.practiceAI == "AI와 연습" && BumpSoccerPracticeText.lobbyLine == "살구 아잉과 한 경기 · 루비 · 기록 없이")
    }

    @Test("연습 카드 — 처음 고른 칸은 마지막 세기(없으면 보통) · [연습 시작] = 지금 세기 단추와 같은 시작(바로 한 경기 · 세기 남김)",
          .gomokuDefaultsCleanup)
    func practiceCardFollowsTheLastLevel() throws {
        let defaults = GomokuTestDefaults.make("bsl-practice")
        let model = BumpSoccerPracticeModel(defaults: defaults)
        #expect(model.level == .normal, "처음 세기는 보통")
        let normal = try withDoor(open: false, rooms: nil) { try LobbyKitRender.bitmap(bslPanel(nil, model: model)) }
        // [연습 시작]이 부르는 길 = 옛 세기 단추의 `model.start` — 판이 서고 세기가 남는다. 그만하면 대기창으로 돌아온다.
        model.start(BumpSoccerPracticeCard.level(at: 2))
        #expect(model.screen == .match && model.run?.level == .hard)
        #expect(defaults.string(forKey: BumpSoccerPracticeModel.levelKey) == BumpSoccerPracticeLevel.hard.rawValue)
        model.quit()
        #expect(model.screen == .lobby && model.level == .hard)
        let hard = try withDoor(open: false, rooms: nil) { try LobbyKitRender.bitmap(bslPanel(nil, model: model)) }
        // 고른 칸(강조 글 · 밝은 칸)이 '보통'에서 '어려움'으로 옮겼다 — 세기 칸 둘이 갈린다.
        let picker = (normal: CGRect(x: 150, y: 296, width: 118, height: 54), hard: CGRect(x: 268, y: 296, width: 118, height: 54))
        #expect(bslAccent(normal, rect: picker.normal) > bslAccent(normal, rect: picker.hard) + 30, "고른 세기(보통) 칸이 표시되지 않는다")
        #expect(bslAccent(hard, rect: picker.hard) > bslAccent(hard, rect: picker.normal) + 30, "마지막 세기(어려움) 칸이 골라져 있지 않다")
        try LobbyKitRender.save(hard, "soccer-lobby-practice-hard")
    }

    @Test("소스 — 대기창 얼굴은 모두 공용 DuelLobbyFace 로 그 사람 id · 착용값을 넘기고, 대기창은 축구 전용 단추 색을 쓰지 않는다")
    func facesPassIdAndCharacter() throws {
        // 없으면: 옛 V0335 `bumpSoccerDuel` 필터(CheckAvatarView 세 자리)가 되묻던 것 — 줄 얼굴이 사람 id · 착용값을 잃어도 초록이다.
        let duel = try bslStripped("Sources/check/BumpSoccerDuelPanel.swift")
        let panel = try bslStripped("Sources/check/BumpSoccerPanel.swift")
        #expect(!duel.contains("CheckAvatarView(") && !panel.contains("CheckAvatarView("), "대기창이 공용 얼굴 대신 옛 아바타를 직접 그린다")
        let calls = duel.components(separatedBy: "DuelLobbyFace(").dropFirst().map { String($0.prefix(220)) }
        #expect(calls.count == 3, "얼굴 \(calls.count)곳 — 상대 줄 · 받은 신청 · 보낸 신청 셋이어야 한다")
        for (id, character) in [("userID: person.id,", "characterHint: person.character"),
                                ("userID: row.from?.id,", "characterHint: row.from?.character"),
                                ("userID: row.to?.id,", "characterHint: row.to?.character")] {
            #expect(calls.contains { $0.contains(id) && $0.contains(character) }, "축구 대기창 자리가 그 사람 id · 착용값을 안 넘긴다: \(id)")
        }
        // 대기창 부분은 공용 토큰만 — 옛 로비 연보라(`BumpSoccerInk.me`) · 강조색 직접 쓰기가 없다(판 화면 색은 그대로라 판 부분은 빼고 잰다).
        let duelLobby = try #require(duel.components(separatedBy: "struct BumpSoccerDuelMatchView").first)
        let panelRoot = try #require(panel.components(separatedBy: "private var lobby: some View").last?
            .components(separatedBy: "private var board: some View").first)
        let panelViews = try #require(panel.components(separatedBy: "struct BumpSoccerLobbyMine").last?
            .components(separatedBy: "struct BumpSoccerMatchView").first)
        let panelLobby = panelRoot + panelViews
        #expect(panelLobby.contains("DuelLobbyFrame(") && panelLobby.contains("DuelLobbyPracticeCard("), "★ 기준선: 대기창 부분을 못 잘랐다")
        for (name, code) in [("BumpSoccerDuelPanel 대기창", duelLobby), ("BumpSoccerPanel 대기창", panelLobby)] {
            #expect(!code.contains("BumpSoccerInk.me"), "\(name) 부품이 축구 판 연보라를 쓴다")
            #expect(!code.contains("CheckTheme.accent"), "\(name) 부품이 강조색을 공용 토큰(DuelLobbyTheme) 대신 직접 쓴다")
            #expect(!code.contains("CheckTheme.onAccent"), "\(name) 에 라벤더 잉크(맥 화면 개선 가지에서 없앤 토큰)가 있다")
        }
        // 옛 로비 부품이 남지 않았다(죽은 코드).
        for gone in ["struct BumpSoccerLobby:", "struct BumpSoccerDuelLobbyColumn", "struct BumpSoccerDuelStakeRow",
                     "struct BumpSoccerDuelLockLine", "DuelRoomsLobbyColumn(", "lobbyLevelRowHeight", "lobbyCardWidth"] {
            #expect(!(duel + panel).contains(gone), "옛 로비 부품이 남았다: \(gone)")
        }
    }
}

// MARK: - 창 단계

/// 창은 대기창 820×600 으로 태어나고, 판(1:1 · 연습)이 서면 판 크기 888×470 으로, 판이 걷히면 다시 820×600 이다(인계 §2).
@MainActor
@Suite("맥 0.4.7 · 아잉 박치기 축구 창 단계", .serialized)
struct V0407BumpSoccerWindowStageTests {
    @Test("대기창 820×600 → 1:1 판 888×470 → 대기창 → 연습 판 888×470 → 대기창 · darkAqua", .gomokuDefaultsCleanup)
    func stageFollowsTheScreen() async throws {
        #expect(CheckBumpSoccerWindowController.lobbyContentSize == CGSize(width: 820, height: 600))
        #expect(CheckBumpSoccerWindowController.boardContentSize == CGSize(width: 888, height: 470))
        #expect(BumpSoccerWindowLayout.contentSize == CGSize(width: 888, height: 470), "판 크기는 지금 그대로")
        let saved = (DuelRoomsHub.store, BumpSoccerDuelSlot.isOpen)
        defer { DuelRoomsHub.store = saved.0; BumpSoccerDuelSlot.isOpen = saved.1 }
        DuelRoomsHub.store = nil
        BumpSoccerDuelSlot.isOpen = { false }
        let model = BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bsl-stage"))
        let store = bslStore(incoming: [])
        let controller = CheckBumpSoccerWindowController(model: model)
        controller.configure(duel: store)
        defer { controller.discardWindowForTesting(); store.windowDidHide(); store.reset() }
        controller.show()
        let window = try #require(controller.currentWindow)
        func contentSize() -> NSSize { window.contentRect(forFrameRect: window.frame).size }
        func settle(until condition: () -> Bool) async {
            for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        }
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(contentSize() == CheckBumpSoccerWindowController.lobbyContentSize, "창이 대기창 크기로 태어나지 않았다(\(contentSize()))")
        #expect(DuelWindowChrome.stage(of: window) == .lobby)
        #expect(window.appearance?.name == .darkAqua, "게임 창은 어둡게(인계 §1-3)")
        #expect(window.styleMask.contains(.fullSizeContentView) && window.titlebarAppearsTransparent,
                "대기창 머리 52 를 화면이 그리려면 제목 줄이 투명하고 콘텐츠가 그 밑까지 깔려야 한다")
        #expect(controller.windowWillResize(window, to: NSSize(width: 2000, height: 2000))
                == window.frameRect(forContentRect: NSRect(origin: .zero, size: DuelLobbyLayout.contentSize)).size,
                "대기창 단계에서 크기 바꾸기가 820×600 이 아니다")

        // 1:1 판이 서면 판 단계.
        var match = BumpSoccerDuelMatch(id: "5ccee000-0000-4000-8000-00000000b0c1")
        match.opponentName = "받는사람"
        store.match = match
        await settle { DuelWindowChrome.stage(of: window) != .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .board(BumpSoccerWindowLayout.contentSize), "1:1 판이 섰는데 창이 판 단계로 안 바뀌었다")
        #expect(contentSize() == CheckBumpSoccerWindowController.boardContentSize, "판 단계 창이 \(contentSize()) 다")
        #expect(!window.titlebarAppearsTransparent, "판 단계는 지금 그대로(시스템 제목 줄)")
        #expect(controller.windowWillResize(window, to: NSSize(width: 100, height: 100))
                == window.frameRect(forContentRect: NSRect(origin: .zero, size: BumpSoccerWindowLayout.contentSize)).size)

        store.match = nil
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .lobby, "판이 걷혔는데 창이 대기창으로 안 돌아왔다")
        #expect(contentSize() == CheckBumpSoccerWindowController.lobbyContentSize)

        // 연습 판도 판 단계 — 그만하면 대기창.
        model.start(.easy)
        await settle { DuelWindowChrome.stage(of: window) != .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .board(BumpSoccerWindowLayout.contentSize), "연습 판이 섰는데 창이 판 단계로 안 바뀌었다")
        model.quit()
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .lobby && contentSize() == CheckBumpSoccerWindowController.lobbyContentSize)
        // 다시 열면 마지막 단계를 다시 입힌다(대기창).
        controller.close()
        controller.show()
        #expect(DuelWindowChrome.stage(of: window) == .lobby && contentSize() == CheckBumpSoccerWindowController.lobbyContentSize)
    }
}
