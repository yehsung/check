import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 1:1 알까기 대기창(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-alkkagi.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` 와 같은 꼴의 값으로
// 실제 `AlkkagiOnlinePanel` 을 그린다(창은 띄우지 않는다 — `clipsOverflowInsteadOfScroll` 갈래는 칸 · 시트를 잘라 그린다).
// 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다: alkkagi-lobby · alkkagi-lobby-more · alkkagi-stake · alkkagi-rules · alkkagi-ggl.
// 단언은 크기(1640×1200 @2x) · 칸이 실제로 내용을 그리는가(기준선이 갈리는 짝) · 핵심 글(값으로) · 창 단계(대기창 ↔ 판).

// MARK: - 픽스처

private let alWall0 = Date(timeIntervalSince1970: 1_800_000_000)
private let alNowMs = alWall0.timeIntervalSince1970 * 1000

private func alID(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }

private func alUser(_ name: String, _ n: Int, _ character: String? = nil, working: Bool = false, capable: Bool = true,
                    inMatch: Bool = false, focused: Bool = false, blocked: Bool = false) -> AlkkagiLobbyUser {
    AlkkagiLobbyUser(id: alID(n), displayName: name, characterID: character, isWorking: working, inMatch: inMatch,
                     isCapable: capable, isFocused: focused, isGameBlocked: blocked)
}

private func alPeer(_ user: AlkkagiLobbyUser) -> AlkkagiPeer {
    AlkkagiPeer(id: user.id, displayName: user.displayName, characterID: user.characterID)
}

private let alCotton = alUser("솜사탕", 1, "fox", working: true)
private let alBread = alUser("구름빵", 2)
private let alJelly = alUser("해파리", 3, "jellyfish", working: true, inMatch: true)
private let alOld = alUser("옛폰", 4, capable: false)
private let alSea = alUser("바다", 5, "shiba", working: true)
private let alJunho = alUser("준호", 6, "squirrel")
private let alSeoyeon = alUser("서연", 7, "ghost")
private let alSky = alUser("하늘", 8, focused: true)
private let alMinsu = alUser("민수", 10)
private let alMe = AlkkagiPeer(id: alID(9), displayName: "지우", characterID: "aing")

/// 시안 m-alkkagi 와 같은 꼴의 가게(받은 신청 · 상대 여덟 · 지금 대결 중 · 순위). `sent` 면 보낸 신청을 더하고, `users` 로 상대 목록을 바꾼다.
@MainActor
private func alStore(incoming: Bool = true, sent: Bool = false, users: [AlkkagiLobbyUser]? = nil) -> AlkkagiOnlineStore {
    let store = AlkkagiOnlineStore(clock: { alWall0 })
    store.me = alMe
    store.hasLoadedLobby = true
    store.spectatorFeaturesEnabled = true
    store.rankingEnabled = true
    store.rubyBalance = 42
    store.record = AlkkagiRecord(wins: 4, losses: 4, draws: 0)
    store.users = users ?? [alCotton, alBread, alJelly, alOld, alSea, alJunho, alSeoyeon, alSky]
    if incoming {
        store.incoming = [AlkkagiInvite(id: alID(800), opponent: alPeer(alBread), expiresAtMs: alNowMs + 52_000, stake: 3)]
    }
    if sent {
        store.outgoing = AlkkagiInvite(id: alID(810), opponent: alPeer(alMinsu), expiresAtMs: alNowMs + 31_000, stake: 10)
    }
    store.liveMatches = [AlkkagiLiveMatch(id: alID(950), black: alPeer(alJunho), white: alPeer(alSea), stake: 5, shotCount: 6,
                                          watchers: 2, acceptedAt: alWall0.addingTimeInterval(-3 * 60))]
    store.ranking = AlkkagiRankingBoard(
        entries: [
            AlkkagiRankEntry(rank: 1, id: alSea.id, displayName: "바다", characterID: "shiba", wins: 7, losses: 2),
            AlkkagiRankEntry(rank: 6, id: alMe.id, displayName: "지우", characterID: "aing", wins: 4, losses: 4),
        ],
        me: AlkkagiMyRank(rank: 6, wins: 4, losses: 4, draws: 0))
    return store
}

/// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 💎3 · 방금').
@MainActor
private func alRooms(door: Bool = true) -> DuelRoomStore {
    let nowSeconds = 1_794_293_600.0
    let store = DuelRoomStore(clock: { Date(timeIntervalSince1970: nowSeconds) })
    store.doorOpen = door
    let now = nowSeconds * 1000
    store.rooms[.alkkagi] = [
        DuelRoom(id: "00000000-0000-4000-8000-000000000071", game: .alkkagi, stake: 0, createdMs: now - 2 * 60_000 - 5_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000171", displayName: "달토끼", character: "ghost")),
        DuelRoom(id: "00000000-0000-4000-8000-000000000072", game: .alkkagi, stake: 3, createdMs: now - 10_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000172", displayName: "민수")),
    ]
    store.loadedGames.insert(.alkkagi)
    store.rubyBalanceSource = { 42 }
    return store
}

@MainActor
private let alCharacters = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)

@MainActor
private func alPanel(_ store: AlkkagiOnlineStore, stakeTarget: AlkkagiLobbyUser? = nil, rules: Bool = false) -> some View {
    AlkkagiOnlinePanel(store: store, clipsOverflowInsteadOfScroll: true, previewStakeTarget: stakeTarget, previewRules: rules,
                       previewCharacters: alCharacters, guideDefaults: nil)
}

/// 칸 자리(pt) — 머리 52 아래 · 좌우 여백 18 · 칸 383.
private let alLeftColumn = CGRect(x: 18, y: 52, width: 383, height: 548)
private let alRightColumn = CGRect(x: 419, y: 52, width: 383, height: 548)
private let alSheetBox = CGRect(x: 200, y: 52, width: 420, height: 240)

/// 사각형(pt) 안에서 두 그림의 채널 최대 차.
private func alDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, rect: CGRect) -> Int {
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

/// 사각형(pt) 안 라벤더(강조색 #C9B8FF 근처 — 틴트 단추 글 · 주 단추 바탕) 픽셀 수.
private func alLavender(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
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

@Suite("맥 0.4.7 · 1:1 알까기 대기창", .serialized)
@MainActor
struct V0407AlkkagiLobbyRenderTests {
    @Test("대기창 = 820×600 두 칸 — 시안 m-alkkagi 와 같은 칸(그림 띠 · 받은 신청 · 연습하기 | 방 · 상대 고르기 · 지금 대결 중 · 순위)")
    func lobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = alRooms()
        let lobby = try LobbyKitRender.bitmap(alPanel(alStore()))
        try LobbyKitRender.save(lobby, "alkkagi-lobby")
        #expect(lobby.pixelsWide == 1640 && lobby.pixelsHigh == 1200, "대기창이 \(lobby.pixelsWide)×\(lobby.pixelsHigh)px 다")

        // ★ 기준선이 갈린다: 받은 신청이 없으면 왼쪽 칸이, 방 문이 닫히면 오른쪽 칸이 달라진다(칸이 실제로 그 내용을 그린다).
        let noInvite = try LobbyKitRender.bitmap(alPanel(alStore(incoming: false)))
        #expect(alDiff(lobby, noInvite, rect: alLeftColumn) > 60, "받은 신청이 왼쪽 칸에 안 그려졌다")
        DuelRoomsHub.store = alRooms(door: false)
        let doorClosed = try LobbyKitRender.bitmap(alPanel(alStore()))
        #expect(alDiff(lobby, doorClosed, rect: CGRect(x: 419, y: 52, width: 383, height: 160)) > 60,
                "방 문이 열렸는데 오른쪽 칸 맨 위에 '기다리는 방' 이 안 섰다")
        // 라벤더(강조색)가 실제로 그려진다 — [수락] 주 단추 · [참가] · [도전] 틴트.
        let lavender = (left: alLavender(lobby, rect: alLeftColumn), right: alLavender(lobby, rect: alRightColumn))
        print("[알까기 대기창] 라벤더 왼쪽 \(lavender.left)px · 오른쪽 \(lavender.right)px")
        #expect(lavender.left > 400, "왼쪽 칸에 라벤더가 없다([수락])")
        #expect(lavender.right > 100, "오른쪽 칸에 라벤더가 없다(+ 방 만들기 · [참가] · [도전])")
    }

    @Test("보낸 신청 · 받은 신청 여럿(N건) · 지금 대결 중 · 순위(나) — 방 문이 닫힌 대기창")
    func lobbyShowsSentLiveAndRank() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let store = alStore(sent: true, users: [alCotton, alBread, alJelly])
        store.incoming.append(AlkkagiInvite(id: alID(801), opponent: alPeer(alSeoyeon), expiresAtMs: alNowMs + 65_000, stake: 0))
        let more = try LobbyKitRender.bitmap(alPanel(store))
        try LobbyKitRender.save(more, "alkkagi-lobby-more")
        #expect(more.pixelsWide == 1640 && more.pixelsHigh == 1200)
        let noSent = try LobbyKitRender.bitmap(alPanel(alStore(sent: false, users: [alCotton, alBread, alJelly])))
        #expect(alDiff(more, noSent, rect: alLeftColumn) > 60, "보낸 신청 · 둘째 받은 신청이 왼쪽 칸에 안 그려졌다")
        // 지금 대결 중이 없으면 그 칸째 빠진다(빈 카드 '지금 진행 중인 대결이 없어요' 는 없앴다 — 인계 §3) → 순위가 올라온다.
        let noLiveStore = alStore(sent: true, users: [alCotton, alBread, alJelly])
        noLiveStore.liveMatches = []
        let noLive = try LobbyKitRender.bitmap(alPanel(noLiveStore))
        #expect(alDiff(more, noLive, rect: alRightColumn) > 60, "지금 대결 중 칸이 안 그려졌다")
        #expect(store.visibleIncomingInvites.count == 2)
    }

    @Test("판돈 시트 — [도전] 뒤 머리 아래로 내려오는 '솜사탕님에게 신청' · 판돈 없이 · 3 · 5 · 10 · 지난 값 미리 고름")
    func stakeSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = alRooms()
        let store = alStore()
        store.duelGroup.serverStakes = [0, 3, 5, 10]
        store.selectedStake = .five
        let sheet = try LobbyKitRender.bitmap(alPanel(store, stakeTarget: alCotton))
        try LobbyKitRender.save(sheet, "alkkagi-stake")
        #expect(sheet.pixelsWide == 1640 && sheet.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(alPanel(store))
        #expect(alDiff(sheet, plain, rect: alSheetBox) > 60, "판돈 시트가 안 그려졌다")
        #expect(alLavender(sheet, rect: alSheetBox) > 300, "확인 단추 '5 걸고 신청하기'(라벤더 채움)가 안 보인다")
        // 지난 값 미리 고름 — 기억한 판돈이 바뀌면 시트가 갈린다(기준선: 3).
        store.selectedStake = .three
        let three = try LobbyKitRender.bitmap(alPanel(store, stakeTarget: alCotton))
        #expect(alDiff(sheet, three, rect: alSheetBox) > 60, "기억한 판돈이 시트에 미리 골라져 있지 않다")
        // 고르기 칸 = 서버 판돈 그대로(0 이 있으면 맨 앞에 '판돈 없이') · 글은 지금 글.
        #expect(store.offeredStakes.map(\.rawValue) == [0, 3, 5, 10])
        #expect(AlkkagiText.challengeWithStake(5) == "5 걸고 신청하기" && AlkkagiText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(AlkkagiText.stakePromptChosen(5) == "판돈 5 · 이기면 +5")
        #expect(AlkkagiText.stakePromptTitle(name: "솜사탕") == DuelLobbyText.challengeTitle("솜사탕"))
    }

    @Test("규칙 시트 — 머리 책 단추 · 옛 덮개 다섯 줄 + 대기창에서 뺀 부제 · 안내 글 + '처음 하는 알까기'")
    func rulesSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = alRooms()
        let rules = try LobbyKitRender.bitmap(alPanel(alStore(), rules: true))
        try LobbyKitRender.save(rules, "alkkagi-rules")
        #expect(rules.pixelsWide == 1640 && rules.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(alPanel(alStore()))
        #expect(alDiff(rules, plain, rect: CGRect(x: 200, y: 52, width: 420, height: 300)) > 60, "규칙 시트가 안 그려졌다")
        #expect(AlkkagiText.rulesLines.count == 5, "옛 덮개 다섯 줄이 그대로 시트에 든다")
        #expect(AlkkagiText.subtitle == "숨겨 놓기 30초 · 흑 선공 · 한 수 30초")
        #expect(AlkkagiFirstTimeCoach.title == "처음 하는 알까기")
    }

    @Test("게임 잠그기(GGL v2) — 같이 못 하는 사람 줄은 맨 뒤 · 흐리게 · '이 게임 못 함' · [도전] 꺼짐 + 풀이 줄 + 경고 알림")
    func gameBlockedRows() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let blockedSky = alUser("하늘", 8, blocked: true)
        let blockedSeoyeon = alUser("서연", 7, "ghost", blocked: true)
        let store = alStore(incoming: false, users: [blockedSky, alCotton, blockedSeoyeon, alBread, alOld])
        store.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let ggl = try LobbyKitRender.bitmap(alPanel(store))
        try LobbyKitRender.save(ggl, "alkkagi-ggl")
        #expect(ggl.pixelsWide == 1640 && ggl.pixelsHigh == 1200)
        let open = try LobbyKitRender.bitmap(alPanel(alStore(incoming: false, users: [alCotton, alBread, alOld])))
        #expect(alDiff(ggl, open, rect: alRightColumn) > 60, "같이 못 하는 사람 줄 · 풀이 줄이 안 그려졌다")
        // 알림 알약(창 아래 가운데)이 섰다.
        #expect(alDiff(ggl, open, rect: CGRect(x: 130, y: 530, width: 560, height: 60)) > 60, "막힘 알림이 안 떴다")
        // 줄 차례: 못 하는 사람은 맨 뒤 · 단추 글은 '도전' 그대로 꺼짐 · 상태 글은 흐린 '이 게임 못 함'.
        let lastTwoBlocked = store.visibleUsers.suffix(2).allSatisfy { $0.isGameBlocked }
        #expect(lastTwoBlocked, "같이 못 하는 사람이 맨 뒤가 아니다")
        #expect(!AlkkagiOpponentList.canChallenge(blockedSky, store: store))
        #expect(AlkkagiOpponentRow.rowLine(blockedSky) == .muted(DuelLobbyText.blockedStatus))
        #expect(AlkkagiText.isGameBlockedNotice("소마 그룹 사람끼리는 할 수 없는 게임이에요"))
        #expect(AlkkagiText.isGameBlockedNotice(GameBlockText.blockedFallback))
        #expect(!AlkkagiText.isGameBlockedNotice(AlkkagiNoticeText.checkConnection), "기준선: 연결 안내는 경고가 아니다")
        #expect(DuelLobbyText.blockedStatus == "이 게임 못 함")
    }

    @Test("대기창 글 — 시안 · 인계 §9 와 같은 글(값으로)")
    func lobbyTexts() {
        #expect(AlkkagiText.recordChip(record: AlkkagiRecord(wins: 4, losses: 4, draws: 0),
                                       mine: AlkkagiMyRank(rank: 6, wins: 4, losses: 4, draws: 0)) == "4승 4패 0무 · 6위")
        #expect(AlkkagiText.recordChip(record: nil, mine: nil) == "0승 0패 0무")
        #expect(AlkkagiText.recordChip(record: AlkkagiRecord(wins: 1, losses: 0, draws: 0),
                                       mine: AlkkagiMyRank(rank: nil, wins: 1, losses: 0, draws: 0)) == "1승 0패 0무")
        #expect(AlkkagiText.incomingRowLine(stake: 3, secondsLeft: 52) == "3 · 52초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(AlkkagiText.incomingRowLine(stake: 0, secondsLeft: 65) == "판돈 없이 · 1분 05초")
        #expect(AlkkagiText.incomingRowLine(stake: nil, secondsLeft: 9) == "— · 9초", "옛 신청(판돈 모름)은 '—'")
        #expect(AlkkagiText.outgoingRowLine(stake: 10, secondsLeft: 31) == "10 · 답을 기다려요 · 31초")
        #expect(AlkkagiText.outgoingRowLine(stake: nil, secondsLeft: 31) == "답을 기다려요 · 31초")
        #expect(AlkkagiText.liveLine(stake: 5, elapsedSeconds: 180, watchers: 2) == "5 · 관전 2", "지난 시간은 뺐다")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(AlkkagiText.liveLine(stake: 5, elapsedSeconds: 12 * 60 + 20, watchers: 0) == "5")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(AlkkagiText.liveLine(stake: 3, elapsedSeconds: nil, watchers: 0) == "3", "모르는 마디는 뺀다")
        #expect(AlkkagiText.pointsValue(5) == "+5" && AlkkagiText.pointsValue(-1) == "-1")
        #expect(AlkkagiText.needsUpdate == "앱 업데이트가 필요해요", "인계 §9 — 옛 '앱 업데이트 필요'")
        #expect(AlkkagiText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 52_300) == 48)
        #expect(AlkkagiText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 130_000) == 0)
        #expect(AlkkagiText.practiceButton == "둘이 연습")   // AI 없이 한 맥에서 둘이 번갈아 — 'AI와 연습'이 아니다(#d_aDb0JFlIefFq)
        #expect(AlkkagiText.practiceHelp == "루비·전적 없이 한 맥에서 둘이 번갈아 연습해요", "연습 줄 설명은 지금 글 그대로")
    }

    @Test("대기창 채운 단추 위 글은 흰색 — 맥은 파랑 그대로(#d_JTV8OcqTqBOn · 0.4.6 판 화면과 같은 글 색)")
    func filledInkIsWhite() {
        #expect(DuelLobbyTheme.onAccent == Color.white)
        #expect(DuelLobbyTheme.accent == CheckTheme.accent)
    }
}

// MARK: - 창 단계

/// 창은 대기창 820×600 으로 태어나고, 판이 서면 판 크기 1240×700 으로, 판이 걷히면 다시 820×600 이다(인계 §2).
@MainActor
@Suite("맥 0.4.7 · 1:1 알까기 창 단계", .serialized)
struct V0407AlkkagiWindowStageTests {
    @Test("대기창 820×600 → 판 1240×700 → 대기창 820×600 · 스토어 없는 연습 창은 늘 판")
    func stageFollowsTheScreen() async throws {
        #expect(CheckAlkkagiWindowController.lobbyContentSize == CGSize(width: 820, height: 600))
        #expect(CheckAlkkagiWindowController.boardContentSize == CGSize(width: 1240, height: 700))
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let store = AlkkagiOnlineStore(clock: { alWall0 })
        store.outsidePollStepSeconds = 3_600
        let controller = CheckAlkkagiWindowController(stuckWindowCheckSeconds: 60)
        controller.configure(store: store)
        defer { controller.discardWindowForTesting(); store.windowDidHide(); store.reset() }
        controller.show()
        let window = try #require(controller.currentWindow)
        func contentSize() -> NSSize { window.contentRect(forFrameRect: window.frame).size }
        func settle(until condition: () -> Bool) async {
            for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(contentSize() == CheckAlkkagiWindowController.lobbyContentSize, "창이 대기창 크기로 태어나지 않았다(\(contentSize()))")
        #expect(DuelWindowChrome.stage(of: window) == .lobby)
        #expect(window.styleMask.contains(.fullSizeContentView) && window.titlebarAppearsTransparent,
                "대기창 머리 52 를 화면이 그리려면 제목 줄이 투명하고 콘텐츠가 그 밑까지 깔려야 한다")

        store.state = AlkkagiMatch(id: alID(900), revision: 1, phase: .placing, currentPlayer: .black, myColor: .black,
                                   black: alMe, white: alPeer(alCotton), stones: [], deadlineMs: alNowMs + 30_000,
                                   placementRevision: 0, myReady: false, opponentReady: false, stake: 5)
        await settle { DuelWindowChrome.stage(of: window) != .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .board(BoardGameLayout.contentSize), "판이 섰는데 창이 판 단계로 안 바뀌었다")
        #expect(contentSize() == CheckAlkkagiWindowController.boardContentSize, "판 단계 창이 \(contentSize()) 다")
        #expect(!window.titlebarAppearsTransparent, "판 단계는 지금 그대로(시스템 제목 줄)")

        store.state = nil
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .lobby, "판이 걷혔는데 창이 대기창으로 안 돌아왔다")
        #expect(contentSize() == CheckAlkkagiWindowController.lobbyContentSize)

        // 스토어 없는 창(시험 · 독립 연습)은 판 화면 하나 — 판 단계로 선다(기준선: 온라인 창은 대기창으로 태어났다).
        let practice = CheckAlkkagiWindowController(stuckWindowCheckSeconds: 60)
        defer { practice.discardWindowForTesting() }
        practice.show(me: AlkkagiPlayerProfile(name: "플레이어 1"))
        let practiceWindow = try #require(practice.currentWindow)
        #expect(DuelWindowChrome.stage(of: practiceWindow) == .board(BoardGameLayout.contentSize))
        #expect(practiceWindow.contentRect(forFrameRect: practiceWindow.frame).size == CheckAlkkagiWindowController.boardContentSize)
    }
}
