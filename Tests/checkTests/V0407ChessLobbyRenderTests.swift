import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 1:1 체스 대기창(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-chess.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` 와 같은 꼴의 값으로
// 실제 `ChessPanel` 을 그린다(창은 띄우지 않는다 — `clipsOverflowInsteadOfScroll` 갈래는 칸 · 시트를 잘라 그린다).
// 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다: chess-lobby · chess-lobby-more · chess-stake · chess-rules · chess-ggl.
// 단언은 크기(1640×1200 @2x) · 칸이 실제로 내용을 그리는가(기준선이 갈리는 짝) · 핵심 글(값으로) · 창 단계(대기창 ↔ 판).

// MARK: - 픽스처

private let clMeID = "00000000-0000-4000-8000-000000000009"

private func clUser(_ name: String, _ n: Int, _ character: String? = nil, working: Bool = false, capable: Bool = true,
                    inMatch: Bool = false, center: String? = nil, blocked: Bool = false) -> ChessUser {
    ChessUser(id: String(format: "00000000-0000-4000-8000-%012d", n), displayName: name, avatarURL: nil, characterID: character,
              isWorking: working, isCapable: capable, inMatch: inMatch, center: center, gameBlocked: blocked)
}

private let clCotton = clUser("솜사탕", 1, "fox", working: true, center: "서울")
private let clBread = clUser("구름빵", 2)
private let clJelly = clUser("해파리", 3, "jellyfish", working: true, inMatch: true)
private let clOld = clUser("옛폰", 4, capable: false)
private let clSea = clUser("바다", 5, "shiba", working: true)
private let clJunho = clUser("준호", 6, "squirrel")
private let clSeoyeon = clUser("서연", 7, "ghost")
private let clSky = clUser("하늘", 8)
private let clMinsu = clUser("민수", 10)
private let clMe = clUser("지우", 9, "aing")

/// 내 줄('나')을 가르는 데만 쓰는 주인 — 요청은 한 건도 안 낸다(폴링을 늘려 두고 뷰에 작업이 없다).
private final class CLHost: GomokuStoreHost {
    var session: SupabaseSession? = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: clMeID)
    var sessionGeneration = 0
    let service = SupabaseWorkService(projectURL: URL(string: "http://v0407-chess-lobby.invalid")!, anonKey: "anon-test-key")
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int? = 42

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        throw URLError(.notConnectedToInternet)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 스토어는 주인을 약하게 쥔다 — 시험 동안 붙들어 둔다.
@MainActor private enum CLRetention { static var hosts: [CLHost] = [] }

/// 시안 m-chess 와 같은 꼴의 가게. `sent` 면 보낸 신청을 더하고, `users` 로 상대 목록을 바꾼다.
@MainActor
private func clStore(incoming: Bool = true, sent: Bool = false, users: [ChessUser]? = nil) -> ChessStore {
    let store = ChessStore()
    let host = CLHost()
    CLRetention.hosts.append(host)
    store.attach(host: host)
    store.pollStepSeconds = 3_600
    store.hasLoadedLobby = true
    store.hasLoadedRanking = true
    store.spectatorFeaturesEnabled = true
    store.rubyBalance = 42
    store.duelGroup.serverStakes = [0, 3, 5, 10]
    store.record = ChessRecord(wins: 3, losses: 4, draws: 0)
    store.users = users ?? [clCotton, clBread, clJelly, clOld, clSea, clJunho, clSeoyeon, clSky, clMinsu]
    if incoming {
        store.incoming = ChessInvite(id: "in-1", peer: clBread, stake: 5, expiresAt: Date().addingTimeInterval(48))
    }
    if sent {
        store.outgoing = ChessInvite(id: "out-1", peer: clMinsu, stake: 10, expiresAt: Date().addingTimeInterval(31))
    }
    store.liveMatches = [
        ChessLiveMatch(id: "live-1", a: clSea, b: clJunho, stake: .five, startedAt: Date().addingTimeInterval(-12 * 60 - 20), watchers: 1),
        ChessLiveMatch(id: "live-2", a: clCotton, b: clSeoyeon, stake: .three, startedAt: Date().addingTimeInterval(-95)),
    ]
    store.ranking = ChessRankingBoard(
        entries: [
            ChessRankEntry(id: clSea.id, rank: 1, user: clSea, wins: 6, losses: 1, draws: 0, points: 5),
            ChessRankEntry(id: clCotton.id, rank: 2, user: clCotton, wins: 5, losses: 2, draws: 1, points: 3),
            ChessRankEntry(id: clMe.id, rank: 9, user: clMe, wins: 3, losses: 4, draws: 0, points: -1),
        ],
        me: ChessMyRank(rank: 9, wins: 3, losses: 4, draws: 0, points: -1),
        recordSince: nil)
    return store
}

/// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 💎3 · 방금').
@MainActor
private func clRooms(door: Bool = true) -> DuelRoomStore {
    let nowSeconds = 1_794_293_600.0
    let store = DuelRoomStore(clock: { Date(timeIntervalSince1970: nowSeconds) })
    store.doorOpen = door
    let now = nowSeconds * 1000
    store.rooms[.chess] = [
        DuelRoom(id: "00000000-0000-4000-8000-000000000071", game: .chess, stake: 0, createdMs: now - 2 * 60_000 - 5_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000171", displayName: "달토끼", character: "ghost")),
        DuelRoom(id: "00000000-0000-4000-8000-000000000072", game: .chess, stake: 3, createdMs: now - 10_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000172", displayName: "민수")),
    ]
    store.loadedGames.insert(.chess)
    store.rubyBalanceSource = { 42 }
    return store
}

@MainActor
private func clPanel(_ store: ChessStore, stakeTarget: ChessUser? = nil, stake: ChessStake? = nil) -> some View {
    ChessPanel(store: store, me: { ChessPlayerFace(name: "지우", avatarURL: nil, characterID: "aing") },
               clipsOverflowInsteadOfScroll: true, previewStakeTarget: stakeTarget, previewStakeSelection: stake)
}

/// 칸 자리(pt) — 머리 52 아래 · 좌우 여백 18 · 칸 383.
private let clLeftColumn = CGRect(x: 18, y: 52, width: 383, height: 548)
private let clRightColumn = CGRect(x: 419, y: 52, width: 383, height: 548)

/// 사각형(pt) 안에서 두 그림의 채널 최대 차.
private func clDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, rect: CGRect) -> Int {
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

/// 사각형(pt) 안 라벤더(강조색 #C9B8FF 근처 — 틴트 단추 글 · 주 단추 바탕 · 고른 칸 이름) 픽셀 수.
private func clLavender(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let data = bitmap.bitmapData else { return 0 }
    let spp = bitmap.samplesPerPixel, bpr = bitmap.bytesPerRow
    var hits = 0
    for y in Int(rect.minY * 2)..<min(Int(rect.maxY * 2), bitmap.pixelsHigh) {
        for x in Int(rect.minX * 2)..<min(Int(rect.maxX * 2), bitmap.pixelsWide) {
            let o = y * bpr + x * spp
            let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
            if abs(r - lobbyAccentRGB.0) <= 18 && abs(g - lobbyAccentRGB.1) <= 18 && abs(b - lobbyAccentRGB.2) <= 14 { hits += 1 }
        }
    }
    return hits
}

// MARK: - 그림

@Suite("맥 0.4.7 · 1:1 체스 대기창", .serialized)
@MainActor
struct V0407ChessLobbyRenderTests {
    @Test("대기창 = 820×600 두 칸 — 시안 m-chess 와 같은 칸(그림 띠 · 받은 신청 · 연습 | 방 · 상대 고르기 · 지금 대결 중 · 순위)")
    func lobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = clRooms()
        let lobby = try LobbyKitRender.bitmap(clPanel(clStore()))
        try LobbyKitRender.save(lobby, "chess-lobby")
        #expect(lobby.pixelsWide == 1640 && lobby.pixelsHigh == 1200, "대기창이 \(lobby.pixelsWide)×\(lobby.pixelsHigh)px 다")

        // ★ 기준선이 갈린다: 받은 신청이 없으면 왼쪽 칸이, 방 문이 닫히면 오른쪽 칸이 달라진다(칸이 실제로 그 내용을 그린다).
        let noInvite = try LobbyKitRender.bitmap(clPanel(clStore(incoming: false)))
        #expect(clDiff(lobby, noInvite, rect: clLeftColumn) > 60, "받은 신청이 왼쪽 칸에 안 그려졌다")
        DuelRoomsHub.store = clRooms(door: false)
        let doorClosed = try LobbyKitRender.bitmap(clPanel(clStore()))
        #expect(clDiff(lobby, doorClosed, rect: CGRect(x: 419, y: 52, width: 383, height: 160)) > 60,
                "방 문이 열렸는데 오른쪽 칸 맨 위에 '기다리는 방' 이 안 섰다")
        // 라벤더(강조색)가 실제로 그려진다 — [수락] 주 단추 · [도전] 틴트 · 고른 '백'.
        let lavender = (left: clLavender(lobby, rect: clLeftColumn), right: clLavender(lobby, rect: clRightColumn))
        print("[체스 대기창] 라벤더 왼쪽 \(lavender.left)px · 오른쪽 \(lavender.right)px")
        #expect(lavender.left > 400, "왼쪽 칸에 라벤더가 없다([수락] · 고른 칸)")
        #expect(lavender.right > 100, "오른쪽 칸에 라벤더가 없다(+ 방 만들기 · [참가] · [도전])")
    }

    @Test("보낸 신청 · 지금 대결 중 · 순위(나) — 방 문이 닫힌 대기창")
    func lobbyShowsSentLiveAndRank() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let more = try LobbyKitRender.bitmap(clPanel(clStore(sent: true, users: [clCotton, clBread])))
        try LobbyKitRender.save(more, "chess-lobby-more")
        #expect(more.pixelsWide == 1640 && more.pixelsHigh == 1200)
        let noSent = try LobbyKitRender.bitmap(clPanel(clStore(sent: false, users: [clCotton, clBread])))
        #expect(clDiff(more, noSent, rect: clLeftColumn) > 60, "보낸 신청이 왼쪽 칸에 안 그려졌다")
        // 지금 대결 중이 없으면 그 칸째 빠진다(빈 카드 '지금 진행 중인 대결이 없어요' 는 없앴다 — 인계 §3) → 순위가 올라온다.
        let store = clStore(sent: true, users: [clCotton, clBread])
        store.liveMatches = []
        let noLive = try LobbyKitRender.bitmap(clPanel(store))
        #expect(clDiff(more, noLive, rect: clRightColumn) > 60, "지금 대결 중 칸이 안 그려졌다")
    }

    @Test("판돈 시트 — [도전] 뒤 머리 아래로 내려오는 '솜사탕님에게 신청' · 판돈 없이 · 3 · 5 · 10")
    func stakeSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = clRooms()
        let sheet = try LobbyKitRender.bitmap(clPanel(clStore(), stakeTarget: clCotton, stake: .five))
        try LobbyKitRender.save(sheet, "chess-stake")
        #expect(sheet.pixelsWide == 1640 && sheet.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(clPanel(clStore()))
        let sheetBox = CGRect(x: 200, y: 52, width: 420, height: 240)
        #expect(clDiff(sheet, plain, rect: sheetBox) > 60, "판돈 시트가 안 그려졌다")
        #expect(clLavender(sheet, rect: sheetBox) > 300, "확인 단추 '5 걸고 신청하기'(라벤더 채움)가 안 보인다")
        // 고르기 칸 = 서버 판돈 그대로(0 이 있으면 맨 앞에 '판돈 없이') · 글은 지금 글.
        #expect(clStore().offeredStakes == [.free, .three, .five, .ten])
        #expect(ChessText.challengeWithStake(5) == "5 걸고 신청하기" && ChessText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(ChessText.stakePromptChosen(5) == "판돈 5 · 이기면 +5")
        #expect(ChessText.stakePromptTitle(name: "솜사탕") == DuelLobbyText.challengeTitle("솜사탕"))
    }

    @Test("규칙 시트 — 머리 책 단추 · 옛 덮개 일곱 문단 + 대기창에서 뺀 부제 · 안내 글")
    func rulesSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = clRooms()
        let store = clStore()
        store.isRulesVisible = true
        let rules = try LobbyKitRender.bitmap(clPanel(store))
        try LobbyKitRender.save(rules, "chess-rules")
        #expect(rules.pixelsWide == 1640 && rules.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(clPanel(clStore()))
        #expect(clDiff(rules, plain, rect: CGRect(x: 200, y: 52, width: 420, height: 300)) > 60, "규칙 시트가 안 그려졌다")
        #expect(ChessRulesOverlayLines.all.count == 7, "옛 덮개 일곱 문단이 그대로 시트에 든다")
        #expect(ChessText.subtitle(initialMs: 600_000, incrementMs: 3_000) == "FIDE 규칙 · 백 선공 · 10분 + 한 수 3초")
    }

    @Test("게임 잠그기(GGL v2) — 같이 못 하는 사람 줄은 맨 뒤 · 흐리게 · '이 게임 못 함' · [도전] 꺼짐 + 풀이 줄 + 경고 알림")
    func gameBlockedRows() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let blockedSky = clUser("하늘", 8, blocked: true)
        let blockedSeoyeon = clUser("서연", 7, "ghost", blocked: true)
        let store = clStore(incoming: false, users: [blockedSky, clCotton, blockedSeoyeon, clBread, clOld])
        store.setNotice("소마 그룹 사람끼리는 할 수 없는 게임이에요")
        let ggl = try LobbyKitRender.bitmap(clPanel(store))
        try LobbyKitRender.save(ggl, "chess-ggl")
        #expect(ggl.pixelsWide == 1640 && ggl.pixelsHigh == 1200)
        let open = try LobbyKitRender.bitmap(clPanel(clStore(incoming: false, users: [clCotton, clBread, clOld])))
        #expect(clDiff(ggl, open, rect: clRightColumn) > 60, "같이 못 하는 사람 줄 · 풀이 줄이 안 그려졌다")
        // 알림 알약(창 아래 가운데)이 섰다.
        #expect(clDiff(ggl, open, rect: CGRect(x: 130, y: 530, width: 560, height: 60)) > 60, "막힘 알림이 안 떴다")
        // 줄 차례: 못 하는 사람은 맨 뒤.
        #expect(store.visibleUsers.filter(\.gameBlocked).count == 2)
        #expect(ChessText.isGameBlockedNotice("소마 그룹 사람끼리는 할 수 없는 게임이에요"))
        #expect(ChessText.isGameBlockedNotice(GameBlockText.blockedFallback))
        #expect(!ChessText.isGameBlockedNotice(ChessNoticeText.checkConnection), "기준선: 연결 안내는 경고가 아니다")
        #expect(DuelLobbyText.blockedStatus == "이 게임 못 함")
    }

    @Test("대기창 글 — 시안 · 인계 §9 와 같은 글(값으로)")
    func lobbyTexts() {
        #expect(ChessText.recordChip(record: ChessRecord(wins: 3, losses: 4, draws: 0),
                                     mine: ChessMyRank(rank: 9, wins: 3, losses: 4, draws: 0, points: -1)) == "3승 4패 0무 · 9위")
        #expect(ChessText.recordChip(record: nil, mine: nil) == "0승 0패 0무")
        #expect(ChessText.recordChip(record: ChessRecord(wins: 1, losses: 0, draws: 0),
                                     mine: ChessMyRank(rank: nil, wins: 1, losses: 0, draws: 0, points: 1)) == "1승 0패 0무")
        #expect(ChessText.incomingLine(stake: 5, secondsLeft: 48) == "5 · 48초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(ChessText.incomingLine(stake: 0, secondsLeft: 65) == "판돈 없이 · 1분 05초")
        #expect(ChessText.outgoingLine(stake: 10, secondsLeft: 31) == "10 · 답을 기다려요 · 31초")
        #expect(ChessText.liveLine(stake: 5, elapsedSeconds: 12 * 60 + 20, watchers: 1) == "5 · 관전 1")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(ChessText.liveLine(stake: 3, elapsedSeconds: 95, watchers: 0) == "3", "관전자 0 은 마디째 뺀다")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(ChessText.pointsValue(5) == "+5" && ChessText.pointsValue(-1) == "-1")
        #expect(ChessText.rankCaption(since: nil) == "승점 = 승 − 패")
        #expect(ChessText.needsUpdate == "앱 업데이트가 필요해요", "인계 §9 — 옛 '앱 업데이트 필요'")
        #expect(ChessText.secondsLeft(until: Date(timeIntervalSince1970: 100), now: Date(timeIntervalSince1970: 52.3)) == 48)
        #expect(ChessText.secondsLeft(until: Date(timeIntervalSince1970: 100), now: Date(timeIntervalSince1970: 130)) == 0)
        #expect(ChessColor.allCases.map { "\(ChessText.stoneName($0)) \(ChessText.moveOrder($0))" } == ["백 선공", "흑 후공"])
    }

    @Test("대기창 채운 단추 위 글은 흰색 — 맥은 파랑 그대로(#d_JTV8OcqTqBOn · 0.4.6 판 화면과 같은 글 색)")
    func filledButtonInk() {
        #expect(DuelLobbyTheme.onAccent == Color.white)
        #expect(DuelLobbyTheme.accent == CheckTheme.accent)
    }
}

// MARK: - 창 단계

/// 창은 대기창 820×600 으로 태어나고, 판이 서면 판 크기 1240×700 으로, 판이 걷히면 다시 820×600 이다(인계 §2).
@MainActor
@Suite("맥 0.4.7 · 1:1 체스 창 단계", .serialized)
struct V0407ChessWindowStageTests {
    @Test("대기창 820×600 → 판 1240×700 → 대기창 820×600")
    func stageFollowsTheScreen() async throws {
        #expect(CheckChessWindowController.lobbyContentSize == NSSize(width: 820, height: 600))
        #expect(CheckChessWindowController.boardContentSize == NSSize(width: 1240, height: 700))
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let store = ChessStore()
        store.pollStepSeconds = 3_600
        let controller = CheckChessWindowController()
        controller.configure(store: store)
        defer { controller.discardWindowForTesting(); store.stopPolling() }
        controller.show()
        let window = try #require(controller.currentWindow)
        func contentSize() -> NSSize { window.contentRect(forFrameRect: window.frame).size }
        func settle(until condition: () -> Bool) async {
            for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(contentSize() == CheckChessWindowController.lobbyContentSize, "창이 대기창 크기로 태어나지 않았다(\(contentSize()))")
        #expect(DuelWindowChrome.stage(of: window) == .lobby)
        #expect(window.styleMask.contains(.fullSizeContentView) && window.titlebarAppearsTransparent,
                "대기창 머리 52 를 화면이 그리려면 제목 줄이 투명하고 콘텐츠가 그 밑까지 깔려야 한다")

        store.phase = .playing
        store.match = ChessMatchState(
            id: "match-stage", stake: 5, myColor: .white, opponent: clCotton,
            fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", position: .standard, plyCount: 0,
            turn: .white, lastMove: nil, moves: [], clock: .initial, isInCheck: false,
            legalMoves: ChessRules.legalMoves(in: .standard), isFinished: false, outcome: nil, endReason: nil,
            rubyDelta: nil, drawOfferBy: nil, drawOfferedByMe: false)
        await settle { DuelWindowChrome.stage(of: window) != .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .board(ChessWindowLayout.contentSize), "판이 섰는데 창이 판 단계로 안 바뀌었다")
        #expect(contentSize().width == 1240, "판 단계 창 폭이 \(contentSize().width) 다")
        #expect(!window.titlebarAppearsTransparent, "판 단계는 지금 그대로(시스템 제목 줄)")
        // ★ 크기 고정의 마지막 문도 단계를 따른다(판 단계에서 대기창 크기로 되돌리면 판이 잘린다).
        let proposed = controller.windowWillResize(window, to: NSSize(width: 400, height: 300))
        #expect(proposed == window.frameRect(forContentRect: NSRect(origin: .zero, size: CheckChessWindowController.boardContentSize)).size)

        store.match = nil
        store.phase = .lobby
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .lobby, "판이 걷혔는데 창이 대기창으로 안 돌아왔다")
        #expect(contentSize() == CheckChessWindowController.lobbyContentSize)
    }
}
