import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL v2 × 언덕〕 "막은 그룹 사람끼리만"(대표 #d_7cormrLxxfAD · #d_HrSigZXx2cNw · 12-11).
// 계약 v2 — CHANGE-1211-같은-그룹끼리만.md §6: 판정은 서버(쌍) · 로비 `game_blocked` 는 보는 사람 기준 · 거절은 `game_blocked` 하나.
//  A 세션 한 값(`WorkTimerStore.gameBlocks` — 내 그룹 줄) — 꺼짐 · 로그아웃 = 막힘 없음 · 켜짐 = 언덕 까닭(그룹 이름).
//  B 혼자 칸 · 언덕 1:1 문 — 그룹이 막아도 열린다(v1 잠금 없앰).
//  C 언덕 1:1 고리 조립 · 로비 줄(맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 · 다른 사람은 켜짐) · 받은 신청(서버가 거절한 것만 까닭 + [거절]만).
//  D 그림(어두운 · 밝은) — 언덕 창(잠김 없음) · 언덕 로비 못 하는 사람 + 거절된 받은 신청. PNG 는 `CHECK_HILL_GGL_RENDER_DIR`.
//  (맥 0.4.7 대기창 한 모양 — 로비 줄은 공용 `DuelLobbyRow` · 받은 신청은 `HillDuelIncomingRow`(줄 아래 까닭 한 줄)로 옮겼다. 같은 뜻을 잰다.)

private let ggMe = hdwMe

@MainActor
private func ggStore(switchOn: Bool, blocked: Bool, function: String = #function) -> WorkTimerStore {
    let home = CheckTestScratch.directory("hill-ggl-token", function: function)
    let tokens = TokenUsageStore(defaults: CheckTestScratch.defaults("hill-ggl-token", function: function),
                                 homeDirectory: home.appendingPathComponent("home", isDirectory: true),
                                 cacheURL: home.appendingPathComponent("cache.json", isDirectory: false))
    let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                               defaults: CheckTestScratch.defaults("hill-ggl-store", function: function),
                               tokenUsage: tokens)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: ggMe)
    store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off,
                                      features: .init(teamGameBlocks: switchOn))
    var team = GroupSummary(teamId: "t-soma", name: "소마", role: .owner)
    team.gameBlocks = GameBlockList(blocked ? [GameBlockKey.hill] : [])
    store.groupState.list = GroupList(status: .ok, mode: .group, teams: [team], requestsOut: [])
    return store
}

private let ggReason = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
private let ggInvite = "bbbbbbbb-0000-4000-8000-0000000000bb"

@MainActor
private func ggLobby() throws -> HillDuelLobbyResponse {
    let json = """
    {"status": "ok", "server_now_ms": 1800000000000, "stakes": [3, 5, 10], "goal_m": 1000, "limit_s": 180,
     "terrain_version": 1, "physics_version": 1,
     "me": {"ruby_balance": 50, "wins": 4, "losses": 2, "draws": 1, "active_match_id": null,
            "incoming": [{"match_id": "bbbbbbbb-0000-4000-8000-0000000000bb",
                          "from": {"id": "\(hdwPeer)", "display_name": "시험사용자2", "character": "fox"}, "stake": 3,
                          "expires_at_ms": 1800000060000, "terrain_version": 1, "physics_version": 1}],
            "outgoing": null},
     "users": [{"id": "00000000-0000-4000-8000-0000000000b1", "display_name": "막힌사람", "avatar_url": null, "character": "aing",
                "is_working": false, "in_match": false, "capable": true, "focus_mode": false, "game_blocked": true},
               {"id": "\(hdwPeer)", "display_name": "시험사용자2", "avatar_url": null, "character": "fox", "is_working": true,
                "in_match": false, "capable": true, "focus_mode": false, "game_blocked": false}]}
    """
    return try hdwDecode(HillDuelLobbyResponse.self, json)
}

/// 렌더용 언덕 1:1 스토어(스텁 host · 네트워크 없음 · 폴링 멈춤). 막힘은 고리로만 넣는다(앱 조립과 같은 길).
@MainActor
private enum GGRetention { static var hosts: [HDSHost] = [] }

@MainActor
private func ggDuelStore(_ label: String, blocks: GameBlocks) -> HillDuelStore {
    let host = "hill-ggl-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in nil }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = HDSHost(service: service, userID: hdwMe)
    GGRetention.hosts.append(owner)
    let store = HillDuelStore()
    store.attach(host: owner)
    let clock = HDSClock()
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.appBuild = { 500 }
    store.makeFrameChannel = { nil }
    store.doorOpen = true
    store.gameBlockHook = GameBlockHook(blocks: { blocks })
    return store
}

private func ggSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_HILL_GGL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("hill-ggl")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

@MainActor
private func ggBitmap(_ view: some View, scheme: ColorScheme) throws -> NSBitmapImageRep {
    try #require(CheckRenderSettle.bitmap(view.environment(\.colorScheme, scheme), scale: 2))
}

private func ggDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> CheckRenderDiff {
    let ca = try #require(a.cgImage), cb = try #require(b.cgImage)
    return try #require(CheckRenderDiff(ca, cb), "두 그림을 견줄 판을 못 만들었다")
}

@Suite("맥 0.4.6 · GGL × 언덕 — 입구 · 고리 · 로비 · 받은 신청", .serialized)
@MainActor
struct V0406HillGameBlocksMacTests {
    @Test("A 꺼짐 = 지금과 같음: 스위치 꺼짐이면 같은 그룹 줄이 와도 막힘 없음 · 로비 열림")
    func switchOffIsUnchanged() throws {
        let store = ggStore(switchOn: false, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(!store.gameBlocks.any)
        #expect(store.hillDuel.gameBlockHook?.pairReason(GameBlockKey.hill) == GameBlockText.blockedFallback, "꺼짐인데 그룹 이름을 붙였다")
        let duel = ggDuelStore("off", blocks: .none)
        duel.lobby = try ggLobby()
        let peer = try #require(duel.visibleUsers.first { $0.id == hdwPeer })
        #expect(HillDuelOpponentList.canChallenge(peer, store: duel))
        #expect(!HillDuelOpponentRow.isDimmed(peer) && HillDuelOpponentRow.statusText(peer) == HillDuelNoticeText.working)
        #expect(HillDuelOpponentRow.rowLine(peer) == .working(HillDuelNoticeText.working), "근무 중은 초록 점 + 글(뜻 색)")
        #expect(duel.inviteBlockReason(ggInvite) == nil)
    }

    @Test("A 세션 한 값: 켜짐 + 내 그룹 줄 game_blocks(hill) = 그룹 이름 까닭 · 로그아웃 = 막힘 없음 · 줄 없음 = 막힘 없음")
    func sessionValue() {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.gameBlocks.pairReason(GameBlockKey.hill) == ggReason)
        #expect(store.gameBlocks.blockingGroupNames("daily_hill") == ["소마"], "미션 줄 이름도 같은 키로 접힌다")
        store.session = nil
        #expect(!store.gameBlocks.any, "로그아웃 뒤에도 막힘이 남았다")
        let open = ggStore(switchOn: true, blocked: false)
        defer { open.hillDuel.reset() }
        #expect(!open.gameBlocks.any)
    }

    @Test("B 혼자 칸 · 언덕 1:1 문: 그룹이 언덕을 막아도 혼자 판 표를 묻고 · 1:1 창을 연다(v2)")
    func soloAndDoorOpen() throws {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        store.requestMiniGameRoundToken(kind: .hill)
        #expect(store.miniGameRoundTokenInFlightKind == .hill, "그룹이 언덕을 막았다고 혼자 판 표를 묻지 않았다")
        var opened = 0
        store.hillDuel.presentWindow = { opened += 1 }
        store.hillDuel.loopStepSeconds = 3_600
        store.hillDuel.pollStepSeconds = 3_600
        store.hillDuel.lobbyPollSeconds = 3_600
        store.hillDuel.outgoingPollSeconds = 3_600
        store.hillDuel.makeFrameChannel = { nil }
        store.openHillDuelFromMiniGame()
        // 0.4.6.1: 맥에서 언덕 1:1 을 내려 둔 동안은 그룹 막힘과 상관없이 문이 열리지 않는다(내림을 풀면 다시 1).
        #expect(opened == (MacGamesTakedown.hidesHillDuel ? 0 : 1), "그룹이 언덕을 막았다고 1:1 창(다른 사람과 1:1)을 안 열었다")
    }

    @Test("C 고리 조립: 앱이 언덕 스토어에 고리를 단다 — 거절 글에 그룹 이름 · 받은 신청은 서버가 거절한 것만")
    func hookAssembly() {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.hillDuel.gameBlockHook != nil, "앱이 언덕 스토어에 고리를 안 달았다")
        #expect(store.hillDuel.gameBlockHook?.pairReason(GameBlockKey.hill) == ggReason)
        #expect(store.hillDuel.inviteBlockReason(ggInvite) == nil, "서버가 거절하지 않은 받은 신청을 내 그룹 막힘으로 잠갔다(v1 잠금)")
        #expect(HillDuelNoticeText.status(.gameBlocked) == GameBlockText.blockedFallback)
    }

    @Test("C 로비: 못 하는 사람은 맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 / 내 그룹이 막아도 다른 사람 [신청]은 켜짐 · 거절된 받은 신청만 까닭")
    func lobbyRows() throws {
        let blocks = ggStore(switchOn: true, blocked: true).gameBlocks
        let duel = ggDuelStore("lobby", blocks: .none)
        duel.lobby = try ggLobby()
        let people = duel.visibleUsers
        #expect(people.map(\.id).last == "00000000-0000-4000-8000-0000000000b1", "못 하는 사람이 맨 뒤가 아니다")
        let blockedPerson = try #require(people.last)
        #expect(HillDuelOpponentRow.statusText(blockedPerson) == GameBlockText.lobbyUserBlocked)
        #expect(HillDuelOpponentRow.rowLine(blockedPerson) == .muted(GameBlockText.lobbyUserBlocked), "상태 글 자리에 흐린 '이 게임 못 함'")
        // 흐림 0.55 — 공용 줄(`DuelLobbyRow` 의 `dimmed`)이 `MiniGameLockBadge.lockedOpacity` 로 흐린다.
        #expect(HillDuelOpponentRow.isDimmed(blockedPerson) && MiniGameLockBadge.lockedOpacity == 0.55)
        #expect(!HillDuelOpponentList.canChallenge(blockedPerson, store: duel))
        let mine = ggDuelStore("lobby-mine", blocks: blocks)
        mine.lobby = try ggLobby()
        let peer = try #require(mine.visibleUsers.first)
        #expect(HillDuelOpponentList.canChallenge(peer, store: mine), "내 그룹이 막았다고 다른 사람 [신청]까지 껐다")
        #expect(mine.inviteBlockReason(ggInvite) == nil)
        mine.blockedInviteIDs.insert(ggInvite)
        #expect(mine.inviteBlockReason(ggInvite) == ggReason, "서버가 거절한 받은 신청에 그룹 이름 까닭이 없다")
    }

    @Test("D 그림: 언덕 로비 못 하는 사람(맨 뒤 · 흐림 · '이 게임 못 함') + 서버가 거절한 받은 신청([거절]만) · 어두운 · 밝은")
    func renderLobbyBlocked() throws {
        let blocks = ggStore(switchOn: true, blocked: true).gameBlocks
        let mine = ggDuelStore("render-mine", blocks: blocks)
        mine.lobby = try ggLobby()
        mine.blockedInviteIDs.insert(ggInvite)
        let open = ggDuelStore("render-open", blocks: blocks)
        open.lobby = try ggLobby()
        let dark = try ggBitmap(HillDuelPanel(store: mine, clipsListInsteadOfScroll: true), scheme: .dark)
        let light = try ggBitmap(HillDuelPanel(store: mine, clipsListInsteadOfScroll: true), scheme: .light)
        let baseline = try ggBitmap(HillDuelPanel(store: open, clipsListInsteadOfScroll: true), scheme: .dark)
        ggSave(dark, "06-lobby-blocked-dark")
        ggSave(light, "07-lobby-blocked-light")
        ggSave(baseline, "08-lobby-others-blocked-only-dark")
        #expect(try ggDiff(dark, baseline).looksDifferent, "서버가 거절했는데 받은 신청 카드가 그대로다(까닭 · [수락] 숨김)")
        // 받은 신청 줄만(대기창 왼쪽 칸 폭 383 · 카드 면): 막힘 = [거절]만 + 줄 아래 자물쇠 까닭 · 기준선 = [거절] [수락].
        let row = try #require(mine.visibleInvites.first)
        let card = HillDuelIncomingRow(store: mine, row: row, blockReason: ggReason, serverNowMs: 1_800_000_010_000)
            .frame(width: DuelLobbyLayout.columnWidth).background(DuelLobbyTheme.surface)
        let cardOpen = HillDuelIncomingRow(store: open, row: row, serverNowMs: 1_800_000_010_000)
            .frame(width: DuelLobbyLayout.columnWidth).background(DuelLobbyTheme.surface)
        let c1 = try ggBitmap(card, scheme: .dark), c2 = try ggBitmap(cardOpen, scheme: .dark)
        ggSave(c1, "09-incoming-blocked-dark")
        ggSave(c2, "10-incoming-open-dark")
        // v2 까닭('○○ 그룹 사람끼리는 할 수 없는 게임이에요')은 줄 아래(왼쪽 68 들여) 한 줄 — 줄이 까닭 한 줄(≤ 26pt)만큼만 커진다.
        let grew = c1.pixelsHigh - c2.pixelsHigh
        #expect(grew > 0 && grew <= 52, "거절된 받은 신청 줄이 까닭 한 줄만큼 크지 않다(\(grew)px) — 까닭이 안 섰거나 두 줄 넘게 접혔다")
        #expect(try ggDiff(c1, c2).looksDifferent, "막힌 받은 신청에 까닭 · [거절]만이 안 그려졌다")
        // 팝오버 배너: 둘째 줄이 자물쇠 + 까닭 · [수락] 없음 — 높이 예산(92pt)은 그대로.
        func banner(_ reason: String?) throws -> NSBitmapImageRep {
            try ggBitmap(HillDuelInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {}, blockReason: reason)
                .frame(width: CheckMenuView.contentColumnWidth).padding(8)
                .background(Color(red: 0.11, green: 0.12, blue: 0.15)), scheme: .dark)
        }
        let blockedBanner = try banner(ggReason), openBanner = try banner(nil)
        ggSave(blockedBanner, "11-banner-blocked-dark")
        ggSave(try ggBitmap(HillDuelInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {}, blockReason: ggReason)
            .frame(width: CheckMenuView.contentColumnWidth).padding(8).background(CheckTheme.background), scheme: .light),
               "12-banner-blocked-light")
        #expect(Double(blockedBanner.pixelsHigh) / 2 - 16 <= Double(CheckMenuView.hillDuelInviteBannerHeight) + 1)
        #expect(try ggDiff(blockedBanner, openBanner).looksDifferent, "막힌 배너가 그대로다([수락] · 둘째 줄)")
    }
}
