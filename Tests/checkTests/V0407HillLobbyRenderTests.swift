import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 1:1 언덕 드라이브 대기창(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-hill.png` · `st-stake.png` · `st-rules.png`(언덕이 바로 이 그림) · `st-ggl-sent.png` ·
// `st-ggl-recv.png`(언덕) 과 같은 꼴의 값으로 실제 `HillDuelPanel` 을 그린다(창은 띄우지 않는다 — `clipsListInsteadOfScroll` 갈래는
// 칸 · 시트를 잘라 그린다). 스토어는 진짜(`HillDuelStore`) — 스텁 서버 host(네트워크 없음) · 시험이 쥔 시계.
// 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다: hill-lobby · hill-stake · hill-rules · hill-ggl.
// 단언은 크기(1640×1200 @2x) · 칸이 실제로 내용을 그리는가(기준선이 갈리는 짝) · 핵심 글(값으로) · 창 단계(대기창 ↔ 판).
// 얼굴: 언덕 창 루트에는 사람 캐릭터 표가 걸려 있지 않다(지금 그대로 — 앱도 사진 또는 머리글자) — 그림도 표 없이 그린다.

// MARK: - 픽스처

private let hlNowMs = 1_800_000_000_000.0   // HDSClock 기본 벽시계(1_800_000_000 초)

private func hlID(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }

private func hlUser(_ name: String, _ n: Int, _ character: String? = nil, working: Bool = false, capable: Bool = true,
                    inMatch: Bool = false, focused: Bool = false, blocked: Bool = false) -> HillDuelUserRow {
    HillDuelUserRow(id: hlID(n), displayName: name, character: character, isWorking: working, inMatch: inMatch,
                    capable: capable, focusMode: focused, gameBlocked: blocked)
}

private func hlPeer(_ user: HillDuelUserRow) -> HillDuelPeerRow {
    HillDuelPeerRow(id: user.id, displayName: user.displayName, character: user.character)
}

private let hlJunho = hlUser("준호", 6, "squirrel", working: true)
private let hlSky = hlUser("하늘", 8)
private let hlOld = hlUser("옛폰", 4, capable: false)
private let hlBread = hlUser("구름빵", 2)
private let hlCotton = hlUser("솜사탕", 1, "fox", working: true)
private let hlSeoyeon = hlUser("서연", 7, "ghost")
private let hlJelly = hlUser("해파리", 3, "jellyfish", working: true, inMatch: true)

private func hlInvite(from user: HillDuelUserRow, _ n: Int, stake: Int, seconds: Double) -> HillDuelInviteRow {
    HillDuelInviteRow(matchId: hlID(800 + n), from: hlPeer(user), stake: stake, expiresAtMs: hlNowMs + seconds * 1000,
                      terrainVersion: HillDuelWire.terrainVersion, physicsVersion: HillDuelWire.physicsVersion)
}

private let hlSentRow = HillDuelInviteRow(matchId: hlID(810), to: hlPeer(hlCotton), stake: 5, expiresAtMs: hlNowMs + 38_000,
                                          terrainVersion: HillDuelWire.terrainVersion, physicsVersion: HillDuelWire.physicsVersion)

@MainActor
private enum HLRetention { static var hosts: [HDSHost] = [] }

/// 시안 m-hill 과 같은 꼴의 가게(그림 띠 '4승 2패 1무 · 3등' · 💎42 · 받은 신청 구름빵 · 보낸 신청 솜사탕 · 상대 셋).
@MainActor
private func hlStore(_ label: String, incoming: [HillDuelInviteRow]? = nil, sent: Bool = true,
                     users: [HillDuelUserRow]? = nil, stakes: [Int] = [3, 5, 10]) -> HillDuelStore {
    let host = "hill-lobby-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in nil }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = HDSHost(service: service, userID: hdwMe)
    owner.rubyBalance = 42
    HLRetention.hosts.append(owner)
    let clock = HDSClock()
    let store = HillDuelStore()
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.appBuild = { 500 }
    store.makeFrameChannel = { nil }
    store.doorOpen = true
    store.lobby = HillDuelLobbyResponse(
        status: .ok, serverNowMs: hlNowMs, stakes: stakes, goalM: 1_000, limitS: 180,
        terrainVersion: HillDuelWire.terrainVersion, physicsVersion: HillDuelWire.physicsVersion,
        me: HillDuelLobbyMe(rubyBalance: 42, wins: 4, losses: 2, draws: 1,
                            incoming: incoming ?? [hlInvite(from: hlBread, 0, stake: 3, seconds: 50)],
                            outgoing: sent ? hlSentRow : nil),
        users: users ?? [hlJunho, hlSky, hlOld])
    store.ranking = HillDuelRankingResponse(status: .ok, me: HillDuelRankingMe(rank: 3, wins: 4, losses: 2, draws: 1, points: 2))
    return store
}

/// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 💎3 · 방금').
@MainActor
private func hlRooms(door: Bool = true) -> DuelRoomStore {
    let nowSeconds = 1_794_293_600.0
    let store = DuelRoomStore(clock: { Date(timeIntervalSince1970: nowSeconds) })
    store.doorOpen = door
    let now = nowSeconds * 1000
    store.rooms[.hillDuel] = [
        DuelRoom(id: "00000000-0000-4000-8000-000000000071", game: .hillDuel, stake: 0, createdMs: now - 2 * 60_000 - 5_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000171", displayName: "달토끼", character: "ghost")),
        DuelRoom(id: "00000000-0000-4000-8000-000000000072", game: .hillDuel, stake: 3, createdMs: now - 10_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000172", displayName: "민수")),
    ]
    store.loadedGames.insert(.hillDuel)
    store.rubyBalanceSource = { 42 }
    return store
}

@MainActor
private func hlPanel(_ store: HillDuelStore, stakeTarget: HillDuelUserRow? = nil, rules: Bool = false) -> some View {
    HillDuelPanel(store: store, clipsListInsteadOfScroll: true, previewStakeTarget: stakeTarget, previewRules: rules)
}

/// 칸 자리(pt) — 머리 52 아래 · 좌우 여백 18 · 칸 383.
private let hlLeftColumn = CGRect(x: 18, y: 52, width: 383, height: 548)
private let hlRightColumn = CGRect(x: 419, y: 52, width: 383, height: 548)
private let hlSheetBox = CGRect(x: 200, y: 52, width: 420, height: 260)

/// 사각형(pt) 안에서 두 그림의 채널 최대 차.
private func hlDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, rect: CGRect) -> Int {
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

/// 강조색(공용 토큰 `DuelLobbyTheme.accent` — 지금 값이 무엇이든) 근처 픽셀 수. 채운 [수락] · 틴트 [참가] · [신청] 글 · '+ 방 만들기'.
@MainActor
private func hlAccent(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let data = bitmap.bitmapData,
          let accent = NSColor(DuelLobbyTheme.accent).usingColorSpace(.sRGB) else { return 0 }
    let target = (Int(accent.redComponent * 255), Int(accent.greenComponent * 255), Int(accent.blueComponent * 255))
    let spp = bitmap.samplesPerPixel, bpr = bitmap.bytesPerRow
    var hits = 0
    for y in Int(rect.minY * 2)..<min(Int(rect.maxY * 2), bitmap.pixelsHigh) {
        for x in Int(rect.minX * 2)..<min(Int(rect.maxX * 2), bitmap.pixelsWide) {
            let o = y * bpr + x * spp
            let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
            if abs(r - target.0) <= 18 && abs(g - target.1) <= 18 && abs(b - target.2) <= 18 { hits += 1 }
        }
    }
    return hits
}

/// 주석을 걷은 소스(소스 계약 — 주석 속 낱말에 속지 않게).
private func hlStripped(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
        guard let range = line.range(of: "//") else { return String(line) }
        // 글 안의 '//'(URL 등)은 이 파일에 없다 — 줄 주석만 걷는다.
        return String(line[..<range.lowerBound])
    }.joined(separator: "\n")
}

// MARK: - 그림

@Suite("맥 0.4.7 · 1:1 언덕 드라이브 대기창", .serialized)
@MainActor
struct V0407HillLobbyRenderTests {
    @Test("대기창 = 820×600 두 칸 — 시안 m-hill 과 같은 칸(그림 띠 · 받은 신청 · 보낸 신청 | 기다리는 방 · 상대 고르기 — 연습 · 관전 · 순위 없음)")
    func lobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = hlRooms()
        let store = hlStore("lobby")
        defer { store.reset() }
        let lobby = try LobbyKitRender.bitmap(hlPanel(store))
        try LobbyKitRender.save(lobby, "hill-lobby")
        #expect(lobby.pixelsWide == 1640 && lobby.pixelsHigh == 1200, "대기창이 \(lobby.pixelsWide)×\(lobby.pixelsHigh)px 다")

        // ★ 기준선이 갈린다: 받은 · 보낸 신청이 없으면 왼쪽 칸이, 방 문이 닫히면 오른쪽 칸 위가 달라진다(칸이 실제로 그 내용을 그린다).
        let bare = hlStore("lobby-bare", incoming: [], sent: false)
        defer { bare.reset() }
        let noInvites = try LobbyKitRender.bitmap(hlPanel(bare))
        #expect(hlDiff(lobby, noInvites, rect: CGRect(x: 18, y: 190, width: 383, height: 260)) > 60,
                "받은 · 보낸 신청이 왼쪽 칸에 안 그려졌다")
        // 그림 띠는 둘 다 같다(전적 · 루비 그대로).
        #expect(hlDiff(lobby, noInvites, rect: CGRect(x: 18, y: 56, width: 383, height: 128)) < 8, "받은 신청을 뺐는데 그림 띠가 바뀌었다")
        DuelRoomsHub.store = hlRooms(door: false)
        let doorClosed = try LobbyKitRender.bitmap(hlPanel(store))
        #expect(hlDiff(lobby, doorClosed, rect: CGRect(x: 419, y: 52, width: 383, height: 160)) > 60,
                "방 문이 열렸는데 오른쪽 칸 맨 위에 '기다리는 방' 이 안 섰다")
        // 강조색(공용 토큰)이 실제로 그려진다 — [수락] 채운 단추 · [참가] · [신청] 틴트 · '+ 방 만들기'.
        let accent = (left: hlAccent(lobby, rect: hlLeftColumn), right: hlAccent(lobby, rect: hlRightColumn))
        print("[언덕 대기창] 강조색 왼쪽 \(accent.left)px · 오른쪽 \(accent.right)px")
        #expect(accent.left > 400, "왼쪽 칸에 강조색이 없다([수락])")
        #expect(accent.right > 100, "오른쪽 칸에 강조색이 없다(+ 방 만들기 · [참가] · [신청])")
        // 옛 로비의 게임 전용 단추 파랑(#54ABFF — `HillDuelPalette.myBar`)은 대기창에서 걷었다. 강조색이 같은 파랑(맥 파랑 rgb 0.33 · 0.67 · 1.0)
        // 으로 돌아가면 그 파랑은 공용 토큰 값이라 재지 않는다. 그림 띠(아래 188pt 까지) 밑만 센다.
        let accentIsOldBlue = NSColor(DuelLobbyTheme.accent).usingColorSpace(.sRGB)
            .map { abs($0.redComponent - 0.33) < 0.02 && abs($0.greenComponent - 0.67) < 0.02 && abs($0.blueComponent - 1) < 0.02 } ?? false
        if !accentIsOldBlue {
            var blue = 0
            if let data = lobby.bitmapData {
                for y in 380..<1200 { for x in 0..<1640 {
                    let o = y * lobby.bytesPerRow + x * lobby.samplesPerPixel
                    if abs(Int(data[o]) - 0x54) <= 10 && abs(Int(data[o + 1]) - 0xAB) <= 10 && abs(Int(data[o + 2]) - 0xFF) <= 10 { blue += 1 }
                } }
            }
            #expect(blue < 40, "대기창에 옛 언덕 단추 파랑(#54ABFF)이 \(blue)px 남았다")
        }
        // 칸 차례 · 글(값으로) — 탭 · 판돈 칩 · '이기는 법' 칸 · '내 전적' 카드는 로비에 없다.
        #expect(store.visibleInvites.count == 1 && store.outgoing != nil && store.visibleUsers.count == 3)
        #expect(HillDuelPanelText.bandRecord(me: store.lobby?.me, rank: store.ranking?.me?.rank) == "4승 2패 1무 · 3등")
        #expect(HillDuelLobbyMine.rubyBalance(store) == 42)
    }

    @Test("받은 신청 여럿(N건) · 상대 칸 빈 글 · 띠 딱지(전적 없으면 없음) · 방 문이 닫힌 대기창")
    func lobbyVariants() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let two = hlStore("two", incoming: [hlInvite(from: hlBread, 0, stake: 3, seconds: 50),
                                            hlInvite(from: hlSeoyeon, 1, stake: 0, seconds: 65)], sent: false)
        defer { two.reset() }
        let more = try LobbyKitRender.bitmap(hlPanel(two))
        try LobbyKitRender.save(more, "hill-lobby-more")
        let one = hlStore("one", sent: false)
        defer { one.reset() }
        #expect(hlDiff(more, try LobbyKitRender.bitmap(hlPanel(one)), rect: hlLeftColumn) > 60, "둘째 받은 신청이 왼쪽 칸에 안 그려졌다")
        #expect(two.visibleInvites.count == 2)
        // 받은 로비에 사람이 없으면 카드 안에 지금 빈 글 — 칸은 그대로 선다(머리 '상대 고르기').
        let empty = hlStore("empty", incoming: [], sent: false, users: [])
        defer { empty.reset() }
        #expect(HillDuelOpponentList.emptyText(empty) == HillDuelNoticeText.noPeople)
        let emptyImage = try LobbyKitRender.bitmap(hlPanel(empty))
        let full = hlStore("full", incoming: [], sent: false)
        defer { full.reset() }
        #expect(hlDiff(emptyImage, try LobbyKitRender.bitmap(hlPanel(full)), rect: hlRightColumn) > 60,
                "★ 기준선: 사람이 있는 로비와 빈 로비의 오른쪽 칸이 같다")
        // 전적이 아직 없으면 띠 딱지를 세우지 않는다(옛 '내 전적' 카드도 없었다).
        #expect(HillDuelPanelText.bandRecord(me: HillDuelLobbyMe(rubyBalance: 3), rank: 1) == nil)
        #expect(HillDuelPanelText.bandRecord(me: HillDuelLobbyMe(wins: 1, losses: nil, draws: nil), rank: nil) == "1승 0패 0무")
    }

    @Test("판돈 시트 — [신청] 뒤 머리 아래로 내려오는 '준호님에게 신청' · 서버 판돈 그대로 · 지난 값 미리 고름 · '5 걸고 신청하기'")
    func stakeSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = hlRooms()
        // 보낸 신청이 있으면 [신청]이 꺼져 시트를 열 수 없다(지금 조건) — 시트가 서는 가게는 보낸 신청이 없다.
        let store = hlStore("stake", sent: false, stakes: [0, 3, 5, 10])
        defer { store.reset() }
        store.selectedStake = 5
        let sheet = try LobbyKitRender.bitmap(hlPanel(store, stakeTarget: hlJunho))
        try LobbyKitRender.save(sheet, "hill-stake")
        #expect(sheet.pixelsWide == 1640 && sheet.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(hlPanel(store))
        #expect(hlDiff(sheet, plain, rect: hlSheetBox) > 60, "판돈 시트가 안 그려졌다")
        #expect(hlAccent(sheet, rect: hlSheetBox) > 300, "확인 단추 '5 걸고 신청하기'(강조색 채움)가 안 보인다")
        // 지난 값 미리 고름 — 기억한 판돈이 바뀌면 시트가 갈린다(기준선: 3).
        store.selectedStake = 3
        let three = try LobbyKitRender.bitmap(hlPanel(store, stakeTarget: hlJunho))
        #expect(hlDiff(sheet, three, rect: hlSheetBox) > 60, "기억한 판돈이 시트에 미리 골라져 있지 않다")
        #expect(HillDuelStakeSheet.initialStake(store) == 3)
        // 고르기 칸 = 서버 판돈 그대로(0 이 오면 '판돈 없이') · 지난 값이 목록에 없으면 고르지 않은 채 연다(확인 단추 꺼짐).
        #expect(store.stakes == [0, 3, 5, 10])
        let group = hlStore("stake-group", stakes: [0])
        defer { group.reset() }
        #expect(HillDuelStakeSheet.initialStake(group) == nil, "목록에 없는 지난 값(3)을 골라 둔 채 열었다")
        // 글 — 지금 글(도움 줄 · 요약) + [신청] 게임의 확인 단추 꼴.
        #expect(HillDuelPanelText.challengeWithStake(5) == "5 걸고 신청하기" && HillDuelPanelText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(HillDuelPanelText.stakeHelp == "이기면 건 만큼 더 받고, 비기면 돌려받아요")
        #expect(HillDuelNoticeText.stakeChip(5) == "판돈 5 · 이기면 +5" && HillDuelNoticeText.stakeChip(0) == "판돈 없이")
        #expect(DuelLobbyText.challengeTitle(hlJunho.name) == "준호님에게 신청")
        // 시트 확인 단추가 켜지는 조건 = 옛 [신청] 조건 그대로(대결 중 · 앱 업데이트 · 보낸 신청이 있으면 꺼짐).
        #expect(HillDuelOpponentList.canChallenge(hlJunho, store: store), "★ 기준선: 보낸 신청이 없으면 [신청]이 켜진다")
        let pending = hlStore("stake-pending")
        defer { pending.reset() }
        #expect(!HillDuelOpponentList.canChallenge(hlJunho, store: pending), "보낸 신청이 있는데 [신청]이 켜졌다")
        let pendingSheet = try LobbyKitRender.bitmap(hlPanel(pending, stakeTarget: hlJunho))
        #expect(hlAccent(pendingSheet, rect: hlSheetBox) < hlAccent(sheet, rect: hlSheetBox) / 2,
                "보낸 신청이 있는데 확인 단추가 켜진 꼴이다")
        #expect(!HillDuelOpponentList.canChallenge(hlOld, store: store) && !HillDuelOpponentList.canChallenge(hlJelly, store: store))
    }

    @Test("규칙 시트 — 머리 책 단추 · '이기는 법' · 머리 한 줄 규칙 · 옛 '이기는 법' 글 · 키 줄 둘")
    func rulesSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = hlRooms()
        let store = hlStore("rules")
        defer { store.reset() }
        let rules = try LobbyKitRender.bitmap(hlPanel(store, rules: true))
        try LobbyKitRender.save(rules, "hill-rules")
        #expect(rules.pixelsWide == 1640 && rules.pixelsHigh == 1200)
        let plain = try LobbyKitRender.bitmap(hlPanel(store))
        #expect(hlDiff(rules, plain, rect: CGRect(x: 200, y: 52, width: 420, height: 240)) > 60, "규칙 시트가 안 그려졌다")
        #expect(HillDuelNoticeText.howToHeading == "이기는 법")
        #expect(HillDuelNoticeText.tagline == "같은 길 동시 출발 · 1,000 m에 먼저 닿으면 이겨요", "대기창에서 뺀 머리 한 줄 규칙")
        // 키 줄 둘은 옛 조작 한 줄을 키 · 뜻으로 가른 것 — 다시 이으면 옛 글과 같다.
        let joined = HillDuelPanelText.controlKeys.map { "\($0.keys) \($0.meaning)" }.joined(separator: " · ")
        #expect(joined == HillDuelNoticeText.controlsLine, "키 줄이 옛 조작 글과 다르다: \(joined)")
    }

    @Test("게임 잠그기(GGL v2) — 같이 못 하는 사람 줄은 맨 뒤 · 흐리게 · '이 게임 못 함' · [신청] 꺼짐 + 풀이 줄 · 거절된 받은 신청은 [거절]만 + 까닭 · 경고 알림")
    func gameBlockedRows() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let blockedSky = hlUser("하늘", 8, blocked: true)
        let blockedSeoyeon = hlUser("서연", 7, "ghost", blocked: true)
        let blockedInvite = hlInvite(from: hlSeoyeon, 1, stake: 5, seconds: 41)
        let store = hlStore("ggl", incoming: [hlInvite(from: hlBread, 0, stake: 3, seconds: 50), blockedInvite], sent: false,
                            users: [blockedSky, hlJunho, blockedSeoyeon, hlOld])
        defer { store.reset() }
        let blocks = GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.hill])])
        store.gameBlockHook = GameBlockHook(blocks: { blocks })
        store.blockedInviteIDs.insert(blockedInvite.matchId.lowercased())
        store.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let ggl = try LobbyKitRender.bitmap(hlPanel(store))
        try LobbyKitRender.save(ggl, "hill-ggl")
        #expect(ggl.pixelsWide == 1640 && ggl.pixelsHigh == 1200)
        // ★ 기준선: 같은 사람 · 같은 신청이 막히지 않은 가게.
        let open = hlStore("ggl-open", incoming: [hlInvite(from: hlBread, 0, stake: 3, seconds: 50), blockedInvite], sent: false,
                           users: [hlUser("하늘", 8), hlJunho, hlSeoyeon, hlOld])
        defer { open.reset() }
        let openImage = try LobbyKitRender.bitmap(hlPanel(open))
        #expect(hlDiff(ggl, openImage, rect: hlRightColumn) > 60, "같이 못 하는 사람 줄 · 풀이 줄이 안 그려졌다")
        #expect(hlDiff(ggl, openImage, rect: CGRect(x: 18, y: 190, width: 383, height: 200)) > 60, "거절된 받은 신청이 [거절]만 + 까닭으로 안 바뀌었다")
        #expect(hlDiff(ggl, openImage, rect: CGRect(x: 130, y: 530, width: 560, height: 60)) > 60, "막힘 알림이 안 떴다")
        // 줄 차례 · 꼴: 못 하는 사람은 맨 뒤 · 단추 글은 '신청' 그대로 꺼짐 · 상태 글은 흐린 '이 게임 못 함'.
        let lastTwoBlocked = store.visibleUsers.suffix(2).allSatisfy { $0.isGameBlocked }
        #expect(lastTwoBlocked, "같이 못 하는 사람이 맨 뒤가 아니다")
        #expect(!HillDuelOpponentList.canChallenge(blockedSky, store: store))
        #expect(HillDuelOpponentRow.rowLine(blockedSky) == .muted(DuelLobbyText.blockedStatus))
        #expect(HillDuelOpponentRow.isDimmed(blockedSky) && !HillDuelOpponentRow.isDimmed(hlOld), "바쁜 · 옛 앱 줄은 흐리지 않는다(지금 그대로)")
        // 거절된 받은 신청의 까닭 = 지금 스토어 값(그룹 이름 붙은 글) · 막히지 않은 신청은 까닭 없음.
        #expect(store.inviteBlockReason(blockedInvite.matchId) == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(HillDuelIncomingRow(store: store, row: blockedInvite, blockReason: store.inviteBlockReason(blockedInvite.matchId))
            .lockReason == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(store.inviteBlockReason(hlID(800)) == nil)
        // 알림 꼴: 막힘 글은 경고 · 연결 안내는 정보(기준선).
        #expect(HillDuelPanelText.isGameBlockedNotice("소마 그룹 사람끼리는 할 수 없는 게임이에요"))
        #expect(HillDuelPanelText.isGameBlockedNotice(GameBlockText.blockedFallback))
        #expect(!HillDuelPanelText.isGameBlockedNotice(HillDuelNoticeText.checkConnection), "기준선: 연결 안내는 경고가 아니다")
        #expect(DuelLobbyText.blockedStatus == "이 게임 못 함")
    }

    @Test("대기창 글 — 시안 · 인계 §9 와 같은 글(값으로)")
    func lobbyTexts() {
        #expect(HillDuelPanelText.incomingLine(stake: 3, secondsLeft: 50) == "3 · 50초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(HillDuelPanelText.incomingLine(stake: 0, secondsLeft: 42) == "판돈 없이 · 42초")
        #expect(HillDuelPanelText.outgoingLine(stake: 5, secondsLeft: 38) == "5 · 답을 기다려요 · 38초")
        #expect(HillDuelPanelText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 58_300) == 42, "올림 — 옛 '42초 남음'과 같은 셈")
        #expect(HillDuelPanelText.secondsLeft(expiresAtMs: 100_000, serverNowMs: 130_000) == 0)
        // 같은 글(§9): '앱 업데이트 필요' → '앱 업데이트가 필요해요' · '신청할 사람' → '상대 고르기' · '42초 남음' → '42초'.
        #expect(HillDuelOpponentRow.statusText(hlOld) == "앱 업데이트가 필요해요")
        #expect(HillDuelOpponentRow.statusText(hlUser("옛서버", 9, capable: false)) == DuelLobbyText.updateRequired)
        #expect(DuelLobbyText.opponents == "상대 고르기")
        // 그 밖의 상태 글은 지금 글 그대로(대결 중 · 집중 모드 · 근무 중 · 없으면 줄 없음).
        #expect(HillDuelOpponentRow.statusText(hlJelly) == "대결 중")
        #expect(HillDuelOpponentRow.statusText(hlUser("집중", 11, focused: true)) == "집중 모드")
        #expect(HillDuelOpponentRow.rowLine(hlJunho) == .working("근무 중"))
        #expect(HillDuelOpponentRow.rowLine(hlSky) == .plain("근무 안 함"), "근무 안 하는 사람 줄이 열 게임 같은 글('근무 안 함' — #d_aDb0JFlIefFq)이 아니다")
        #expect(HillDuelNoticeText.challenge == "신청" && HillDuelNoticeText.title == "1:1 언덕 드라이브")
    }

    @Test("소스 — 대기창 얼굴은 모두 공용 DuelLobbyFace 로 그 사람 id · 착용값을 넘기고, 대기창은 언덕 전용 단추 색을 쓰지 않는다")
    func facesPassIdAndCharacter() throws {
        // 없으면: 옛 V0335 `hillDuel` 필터(CheckAvatarView 세 자리)가 되묻던 것 — 줄 얼굴이 사람 id · 착용값을 잃어도 초록이다.
        let code = try hlStripped("Sources/check/HillDuelPanel.swift")
        #expect(!code.contains("CheckAvatarView("), "대기창이 공용 얼굴 대신 옛 아바타를 직접 그린다")
        let calls = code.components(separatedBy: "DuelLobbyFace(").dropFirst().map { String($0.prefix(220)) }
        #expect(calls.count == 3, "얼굴 \(calls.count)곳 — 상대 줄 · 받은 신청 · 보낸 신청 셋이어야 한다")
        for (id, character) in [("userID: person.id,", "characterHint: person.character"),
                                ("userID: row.from?.id,", "characterHint: row.from?.character"),
                                ("userID: row.to?.id,", "characterHint: row.to?.character")] {
            #expect(calls.contains { $0.contains(id) && $0.contains(character) }, "언덕 대기창 자리가 그 사람 id · 착용값을 안 넘긴다: \(id)")
        }
        // 대기창 부분(판 화면 앞)은 공용 토큰만 — 옛 로비 단추 파랑(`HillDuelPalette.myBar`) · 강조색 직접 쓰기가 없다.
        let lobbyPart = try #require(code.components(separatedBy: "struct HillDuelMatchView").first)
        let lobbyViews = try #require(lobbyPart.components(separatedBy: "struct HillDuelLobbyMine").last)
        #expect(!lobbyViews.contains("HillDuelPalette"), "대기창 부품이 판 팔레트 색을 쓴다")
        #expect(!lobbyViews.contains("CheckTheme.accent"), "대기창 부품이 강조색을 공용 토큰(DuelLobbyTheme) 대신 직접 쓴다")
        // 옛 로비 부품이 남지 않았다(죽은 코드).
        for gone in ["struct HillDuelLobbyView", "struct HillDuelIncomingCard", "struct HillDuelChoiceRow", "struct HillDuelLockLine",
                     "DuelRoomsLobbyColumn("] {
            #expect(!code.contains(gone), "옛 로비 부품이 남았다: \(gone)")
        }
    }
}

// MARK: - 창 단계

/// 창은 대기창 820×600 으로 태어나고, 판이 서면 판 크기 660×504 로, 판이 걷히면 다시 820×600 이다(인계 §2).
@MainActor
@Suite("맥 0.4.7 · 1:1 언덕 드라이브 창 단계", .serialized)
struct V0407HillWindowStageTests {
    @Test("대기창 820×600 → 판 660×504 → 대기창 820×600 · darkAqua")
    func stageFollowsTheScreen() async throws {
        #expect(CheckHillDuelWindowController.lobbyContentSize == CGSize(width: 820, height: 600))
        #expect(CheckHillDuelWindowController.boardContentSize == CGSize(width: 660, height: 504))
        #expect(HillDuelWindowLayout.contentSize == CGSize(width: 660, height: 504), "판 크기는 지금 그대로")
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = nil
        let store = hlStore("stage", incoming: [], sent: false)
        let controller = CheckHillDuelWindowController()
        controller.configure(store: store)
        defer { controller.discardWindowForTesting(); store.windowDidHide(); store.reset() }
        controller.show()
        let window = try #require(controller.currentWindow)
        func contentSize() -> NSSize { window.contentRect(forFrameRect: window.frame).size }
        func settle(until condition: () -> Bool) async {
            for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(contentSize() == CheckHillDuelWindowController.lobbyContentSize, "창이 대기창 크기로 태어나지 않았다(\(contentSize()))")
        #expect(DuelWindowChrome.stage(of: window) == .lobby)
        #expect(window.appearance?.name == .darkAqua, "게임 창은 어둡게(인계 §1-3)")
        #expect(window.styleMask.contains(.fullSizeContentView) && window.titlebarAppearsTransparent,
                "대기창 머리 52 를 화면이 그리려면 제목 줄이 투명하고 콘텐츠가 그 밑까지 깔려야 한다")

        let clock = HDSClock()
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, stake: 5, meSeq: 9, meDist: 200, opDist: 180, frames: false)))
        #expect(store.match != nil)
        await settle { DuelWindowChrome.stage(of: window) != .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .board(HillDuelWindowLayout.contentSize), "판이 섰는데 창이 판 단계로 안 바뀌었다")
        #expect(contentSize() == CheckHillDuelWindowController.boardContentSize, "판 단계 창이 \(contentSize()) 다")
        #expect(!window.titlebarAppearsTransparent, "판 단계는 지금 그대로(시스템 제목 줄)")

        store.backToLobby()
        await settle { DuelWindowChrome.stage(of: window) == .lobby }
        #expect(DuelWindowChrome.stage(of: window) == .lobby, "판이 걷혔는데 창이 대기창으로 안 돌아왔다")
        #expect(contentSize() == CheckHillDuelWindowController.lobbyContentSize)
        // 다시 열면 마지막 단계를 다시 입힌다(대기창).
        controller.close()
        controller.show()
        #expect(DuelWindowChrome.stage(of: window) == .lobby && contentSize() == CheckHillDuelWindowController.lobbyContentSize)
    }
}
