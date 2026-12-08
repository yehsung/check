import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL × 언덕〕 언덕 드라이브 입구를 그룹 게임 잠그기에 잇기(대표 #d_kYCWMB54nmSW — 언덕을 게임 잠그기와 같은 판).
// 계약 CONTRACT-GGL §1 스위치 · §3-3 blocked_games · §4 거절 두 이름 · §4-3 하던 판 · §6-1 로비 사람 줄.
//  A 세션 한 값(`WorkTimerStore.gameBlocks`) — 꺼짐 · 로그아웃 = 막힘 없음(지금과 같음) · 켜짐 = 언덕 까닭(그룹 이름).
//  B 혼자 칸 · 캔버스 — 언덕만 잠김 · 하던 판은 열어 둠. 언덕 1:1 문 — 하던 판 없으면 잠김 · 열지 않음.
//  C 언덕 1:1 고리 조립 · 로비 줄(맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐) · 받은 신청(까닭 + [거절]만).
//  D 그림(어두운 · 밝은) — 언덕 칸 잠김(창 전체) · 언덕 로비 막힌 사람 + 막힌 받은 신청. PNG 는 `CHECK_HILL_GGL_RENDER_DIR`.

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
    let rows = blocked ? [GroupBlockedGame(key: GameBlockKey.hill, teamIds: ["t-soma"], teamNames: ["소마"])] : []
    store.groupState.list = GroupList(status: .ok, mode: .group, teams: [], requestsOut: [], blockedGames: rows)
    return store
}

private let ggReason = "소마 그룹이 막아 둔 게임이에요"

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
    @Test("A 꺼짐 = 지금과 같음: 스위치 꺼짐이면 같은 막힘 줄이 와도 막힘 없음 · 칸 · 문 · 로비 모두 열림")
    func switchOffIsUnchanged() throws {
        let store = ggStore(switchOn: false, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(!store.gameBlocks.any)
        #expect(store.miniGameSoloLockReason(.hill) == nil)
        #expect(store.hillDuelDoorLockReason == nil)
        #expect(store.hillDuel.gameBlockHook?.localBlock(GameBlockKey.hill) == nil)
        let duel = ggDuelStore("off", blocks: .none)
        duel.lobby = try ggLobby()
        let view = HillDuelLobbyView(store: duel)
        #expect(view.myLockReason == nil)
        let peer = try #require(duel.visibleUsers.first { $0.id == hdwPeer })
        #expect(HillDuelLobbyView.canChallenge(peer, store: duel, myLock: view.myLockReason))
        #expect(HillDuelLobbyView.rowOpacity(peer) == 1 && HillDuelLobbyView.tag(for: peer) == HillDuelNoticeText.working)
        #expect(duel.inviteBlockReason("bbbbbbbb-0000-4000-8000-0000000000bb") == nil)
    }

    @Test("A 세션 한 값: 켜짐 + blocked_games(hill) = 그룹 이름 까닭 · 로그아웃 = 막힘 없음 · 줄 없음 = 막힘 없음")
    func sessionValue() {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.gameBlocks.isBlocked(GameBlockKey.hill))
        #expect(store.gameBlocks.reason(GameBlockKey.hill) == ggReason)
        // 일일 미션 줄(daily_hill)도 같은 키로 접힌다(공용 미션 처리 — 확인만).
        #expect(store.gameBlocks.isBlocked("daily_hill"))
        store.session = nil
        #expect(!store.gameBlocks.any, "로그아웃 뒤에도 막힘이 남았다")
        let open = ggStore(switchOn: true, blocked: false)
        defer { open.hillDuel.reset() }
        #expect(!open.gameBlocks.any && open.miniGameSoloLockReason(.hill) == nil)
    }

    @Test("B 혼자 칸: 언덕만 잠김(다른 넷은 지금과 같음) · 캔버스는 하던 판이 없을 때만 잠김")
    func soloEntry() {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.miniGameSoloLockReason(.hill) == ggReason)
        for kind in [MiniGameKind.timingBar, .flappy, .tetris, .crossy] {
            #expect(store.miniGameSoloLockReason(kind) == nil, "\(kind) 이 잠겼다 — 이 갈래는 언덕만")
        }
        #expect(WorkTimerStore.soloCanvasLock(reason: ggReason, roundOpen: false) == ggReason)
        #expect(WorkTimerStore.soloCanvasLock(reason: ggReason, roundOpen: true) == nil, "하던 판이 잠겼다(§4-3)")
        #expect(WorkTimerStore.soloCanvasLock(reason: nil, roundOpen: false) == nil)
    }

    @Test("B 언덕 1:1 문: 막혔고 하던 판이 없으면 잠김 · 눌러도 창을 열지 않음 · 하던 판이 있으면 열림")
    func duelDoor() throws {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.hillDuelDoorLockReason == ggReason)
        var opened = 0
        store.hillDuel.presentWindow = { opened += 1 }
        store.hillDuel.loopStepSeconds = 3_600
        store.hillDuel.pollStepSeconds = 3_600
        store.hillDuel.lobbyPollSeconds = 3_600
        store.hillDuel.outgoingPollSeconds = 3_600
        store.hillDuel.makeFrameChannel = { nil }
        store.openHillDuelFromMiniGame()
        #expect(opened == 0, "막힌 문이 창을 열었다")
        let nowMs = Date().timeIntervalSince1970 * 1_000
        store.hillDuel.applyState(try hdwDecode(HillDuelStatePayload.self,
                                                hdwStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, stake: 5, opSeq: 1)))
        #expect(store.hillDuel.match != nil)
        #expect(store.hillDuelDoorLockReason == nil, "하던 판이 있는데 문이 잠겼다(§4-3)")
    }

    @Test("C 고리 조립: 앱이 언덕 스토어에 고리를 단다 — 내 그룹 이름 까닭 · 상대 막힘은 이름 없는 글")
    func hookAssembly() {
        let store = ggStore(switchOn: true, blocked: true)
        defer { store.hillDuel.reset() }
        #expect(store.hillDuel.gameBlockHook != nil, "앱이 언덕 스토어에 고리를 안 달았다")
        #expect(store.hillDuel.gameBlockHook?.localBlock(GameBlockKey.hill) == ggReason)
        #expect(store.hillDuel.statusNotice(.targetGameBlocked) == GameBlockText.targetBlocked)
        #expect(HillDuelNoticeText.status(.gameBlocked) == GameBlockText.blockedFallback)
    }

    @Test("C 로비: 막힌 사람은 맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 / 내가 막히면 모든 [신청] 꺼짐 · 받은 신청 까닭")
    func lobbyRows() throws {
        let blocks = ggStore(switchOn: true, blocked: true).gameBlocks
        let duel = ggDuelStore("lobby", blocks: .none)
        duel.lobby = try ggLobby()
        let people = duel.visibleUsers
        #expect(people.map(\.id).last == "00000000-0000-4000-8000-0000000000b1", "막힌 사람이 맨 뒤가 아니다")
        let blockedPerson = try #require(people.last)
        #expect(HillDuelLobbyView.tag(for: blockedPerson) == GameBlockText.lobbyUserBlocked)
        #expect(HillDuelLobbyView.rowOpacity(blockedPerson) == 0.55)
        #expect(!HillDuelLobbyView.canChallenge(blockedPerson, store: duel, myLock: nil))
        let peer = try #require(people.first)
        #expect(HillDuelLobbyView.canChallenge(peer, store: duel, myLock: nil))
        #expect(!HillDuelLobbyView.canChallenge(peer, store: duel, myLock: ggReason), "내가 막혔는데 [신청]이 켜졌다")
        let mine = ggDuelStore("lobby-mine", blocks: blocks)
        mine.lobby = try ggLobby()
        #expect(HillDuelLobbyView(store: mine).myLockReason == ggReason)
    }

    @Test("D 그림: 언덕 칸 잠김(창 전체) — 사이드바 자물쇠 · 캔버스 자물쇠 + 까닭 / 기준선(막힘 없음)과 다르다 · 어두운 · 밝은")
    func renderSoloLocked() throws {
        defer { MiniGameSpaceKey.remove() }
        func window(_ blocked: Bool, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            let store = ggStore(switchOn: true, blocked: blocked)
            store.isMiniGamePanelVisible = true
            store.miniGameKind = .hill
            store.miniGameBoardLoaded = true
            let view = CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true).background(CheckTheme.background)
            let bitmap = try ggBitmap(view, scheme: scheme)
            store.hillDuel.reset()
            return bitmap
        }
        let darkLocked = try window(true, .dark)
        let lightLocked = try window(true, .light)
        let darkOpen = try window(false, .dark)
        ggSave(darkLocked, "01-window-hill-locked-dark")
        ggSave(lightLocked, "02-window-hill-locked-light")
        ggSave(darkOpen, "03-window-hill-open-dark")
        #expect(try ggDiff(darkLocked, darkOpen).looksDifferent, "막힌 창이 막힘 없는 창과 같다 — 자물쇠가 안 그려졌다")
        #expect(darkLocked.pixelsWide == Int(MiniGameWindowLayout.contentSize.width) * 2)
        // 캔버스 부품만 따로(글 · 자물쇠) — 까닭 한 줄이 실제로 선다.
        let canvas = MiniGameBlockedCanvas(kind: .hill, reason: ggReason).frame(width: 360, height: 300).background(CheckTheme.fieldFill)
        let canvasOther = MiniGameBlockedCanvas(kind: .hill, reason: "다른 그룹이 막아 둔 게임이에요").frame(width: 360, height: 300)
            .background(CheckTheme.fieldFill)
        let a = try ggBitmap(canvas, scheme: .dark), b = try ggBitmap(canvasOther, scheme: .dark)
        ggSave(a, "04-canvas-locked-dark")
        ggSave(try ggBitmap(canvas, scheme: .light), "05-canvas-locked-light")
        #expect(try ggDiff(a, b).looksDifferent, "까닭 글이 캔버스에 안 그려졌다")
        // 사이드바 언덕 1:1 문(서버 문이 열렸을 때만 서는 줄): 잠김 = 끝에 자물쇠 · 흐림 0.55 / 기준선 = '새 창' 표시.
        func door(_ reason: String?, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            try ggBitmap(MiniGameHillDuelEntryButton(hasInvite: true, lockReason: reason) {}
                .frame(width: MiniGameWindowLayout.sidebarWidth - 2 * MiniGameWindowLayout.sidebarPadding)
                .padding(MiniGameWindowLayout.sidebarPadding).background(CheckTheme.fieldFill).background(CheckTheme.background),
                scheme: scheme)
        }
        let doorLocked = try door(ggReason, .dark), doorOpen = try door(nil, .dark)
        ggSave(doorLocked, "13-door-locked-dark")
        ggSave(doorOpen, "15-door-open-dark")
        ggSave(try door(ggReason, .light), "14-door-locked-light")
        #expect(try ggDiff(doorLocked, doorOpen).looksDifferent, "막힌 문 줄이 그대로다")
    }

    @Test("D 그림: 언덕 로비 막힌 사람(맨 뒤 · 흐림 · '이 게임 못 함') + 내가 막힘(자물쇠 줄 · 받은 신청 [거절]만) · 어두운 · 밝은")
    func renderLobbyBlocked() throws {
        let blocks = ggStore(switchOn: true, blocked: true).gameBlocks
        let mine = ggDuelStore("render-mine", blocks: blocks)
        mine.lobby = try ggLobby()
        let open = ggDuelStore("render-open", blocks: .none)
        open.lobby = try ggLobby()
        let dark = try ggBitmap(HillDuelPanel(store: mine, clipsListInsteadOfScroll: true), scheme: .dark)
        let light = try ggBitmap(HillDuelPanel(store: mine, clipsListInsteadOfScroll: true), scheme: .light)
        let baseline = try ggBitmap(HillDuelPanel(store: open, clipsListInsteadOfScroll: true), scheme: .dark)
        ggSave(dark, "06-lobby-blocked-dark")
        ggSave(light, "07-lobby-blocked-light")
        ggSave(baseline, "08-lobby-others-blocked-only-dark")
        #expect(try ggDiff(dark, baseline).looksDifferent, "내가 막혔는데 로비가 그대로다(자물쇠 줄 · [수락] 숨김)")
        // 받은 신청 카드만: 막힘 = [거절]만 + 까닭 · 기준선 = [거절] [수락].
        let row = try #require(mine.visibleInvites.first)
        let card = HillDuelIncomingCard(store: mine, row: row, serverNowMs: 1_800_000_010_000, blockReason: ggReason)
            .padding(13).frame(width: 302).background(HillDuelPalette.window)
        let cardOpen = HillDuelIncomingCard(store: open, row: row, serverNowMs: 1_800_000_010_000)
            .padding(13).frame(width: 302).background(HillDuelPalette.window)
        let c1 = try ggBitmap(card, scheme: .dark), c2 = try ggBitmap(cardOpen, scheme: .dark)
        ggSave(c1, "09-incoming-blocked-dark")
        ggSave(c2, "10-incoming-open-dark")
        #expect(c1.pixelsHigh == c2.pixelsHigh, "막힌 받은 신청 카드 높이가 달라졌다 — 로비 오른쪽 열이 넘친다")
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
