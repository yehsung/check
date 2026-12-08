import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL × 박치기 축구 · 탱크〕 두 게임 입구를 그룹 게임 잠그기에 잇기(대표 #d_ln8ChyZNC6hy — 언덕처럼 세 판에 같이).
// 임시 자리(GroupGameBlock · GroupGameBlockTank · miniGameBlockReason · lockedKinds · gameBlockedLine)를 걷고 세션 한 값
// (`WorkTimerStore.gameBlocks`)과 공용 고리(`makeGameBlockHook`)로. 계약 CONTRACT-GGL §1 · §3-3 · §4 · §4-3 · §6-1.
//  A 꺼짐 = 지금과 같음 · 세션 한 값(켜짐 = 그룹 이름 까닭 · 로그아웃 = 막힘 없음 · 미션 줄 키도 접힘).
//  B 혼자 입구 — 탱크 칸 · 시작 카드 / 축구 연습(고리 localBlock). 축구 문 — 하던 1:1 판 없으면 잠김 · 창을 열지 않음.
//  C 고리 조립(축구 스토어 · 대기방) · 로비(맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐) · 받은 신청(까닭 + [거절]만) · 기권 단추.
//  D 그림(어두운 · 밝은) — 탱크 칸 + 축구 문 잠김(창 전체) · 축구 로비 · 띠. PNG 는 `CHECK_SOCCER_TANK_GGL_RENDER_DIR`.

private let stMe = "00000000-0000-4000-8000-0000000000a1"
private let stPeer = "00000000-0000-4000-8000-0000000000b2"
private let stBlocked = "00000000-0000-4000-8000-0000000000b1"
private let stInvite = "bbbbbbbb-0000-4000-8000-0000000000cc"
private let stReason = "소마 그룹이 막아 둔 게임이에요"

@MainActor
private func stStore(switchOn: Bool, keys: [String], function: String = #function) -> WorkTimerStore {
    let home = CheckTestScratch.directory("soccer-tank-ggl-token", function: function)
    let tokens = TokenUsageStore(defaults: CheckTestScratch.defaults("soccer-tank-ggl-token", function: function),
                                 homeDirectory: home.appendingPathComponent("home", isDirectory: true),
                                 cacheURL: home.appendingPathComponent("cache.json", isDirectory: false))
    let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                               defaults: CheckTestScratch.defaults("soccer-tank-ggl-store", function: function),
                               tokenUsage: tokens)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: stMe)
    store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off,
                                      features: .init(teamGameBlocks: switchOn))
    let rows = keys.map { GroupBlockedGame(key: $0, teamIds: ["t-soma"], teamNames: ["소마"]) }
    store.groupState.list = GroupList(status: .ok, mode: .group, teams: [], requestsOut: [], blockedGames: rows)
    return store
}

private func stDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 로비 견본 — 막힌 사람이 서버 차례로는 앞에 온다(스토어가 맨 뒤로 보내는지 잰다) · 받은 신청 하나.
/// `oldInvite` = 그 신청이 다른 판 번호(이 앱으로 못 받는 신청 — [수락] 대신 '업데이트 필요' · 띠 [수락] 꺼짐). [수락] 숨김을 결과로 잰다.
private func stLobby(oldInvite: Bool = false) throws -> BumpSoccerDuelLobbyResponse {
    let engine = oldInvite ? #", "engine_version": 999"# : ""
    return try stDecode(BumpSoccerDuelLobbyResponse.self, """
    {"status": "ok", "server_now_ms": 1800000000000, "stakes": [0], "engine_version": 1, "net_protocol": 1,
     "me": {"ruby_balance": 50, "wins": 4, "losses": 2, "draws": 1, "dispute_hold": false, "outgoing": null,
            "incoming": [{"match_id": "\(stInvite)", "from": {"id": "\(stPeer)", "display_name": "시험사용자2", "character": "fox"},
                          "stake": 0, "expires_at_ms": 1800000060000\(engine)}]},
     "users": [{"id": "\(stBlocked)", "display_name": "막힌사람", "character": "aing", "capable": true, "in_match": false,
                "is_working": false, "focus_mode": false, "game_blocked": true},
               {"id": "\(stPeer)", "display_name": "시험사용자2", "character": "fox", "capable": true, "in_match": false,
                "is_working": true, "focus_mode": false, "game_blocked": false}]}
    """)
}

/// 렌더 · 로비용 축구 스토어(서비스 없음 · 네트워크 없음). 막힘은 고리로만 넣는다(앱 조립과 같은 길).
@MainActor
private func stDuel(blocks: GameBlocks, oldInvite: Bool = false) throws -> BumpSoccerDuelStore {
    let store = BumpSoccerDuelStore()
    store.doorOpen = true
    store.lobby = try stLobby(oldInvite: oldInvite)
    store.gameBlockHook = GameBlockHook(blocks: { blocks })
    return store
}

private func stSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_SOCCER_TANK_GGL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("soccer-tank-ggl")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

@MainActor
private func stBitmap(_ view: some View, scheme: ColorScheme) throws -> NSBitmapImageRep {
    try #require(CheckRenderSettle.bitmap(view.environment(\.colorScheme, scheme), scale: 2))
}

private func stDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> CheckRenderDiff {
    let ca = try #require(a.cgImage), cb = try #require(b.cgImage)
    return try #require(CheckRenderDiff(ca, cb), "두 그림을 견줄 판을 못 만들었다")
}

private let stBoth = [GameBlockKey.bumpSoccer, GameBlockKey.tank]

@Suite("맥 0.4.6 · GGL × 박치기 축구 · 탱크 — 입구 · 고리 · 로비 · 받은 신청 · 기권", .serialized)
@MainActor
struct V0406SoccerTankGameBlocksMacTests {
    @Test("A 꺼짐 = 지금과 같음: 스위치 꺼짐이면 같은 막힘 줄이 와도 탱크 칸 · 축구 문 · 연습 · 로비 · 받은 신청 모두 열림")
    func switchOffIsUnchanged() throws {
        let store = stStore(switchOn: false, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        #expect(!store.gameBlocks.any)
        #expect(store.miniGameSoloLockReason(.tank) == nil)
        #expect(store.bumpSoccerDoorLockReason == nil)
        #expect(store.bumpSoccerDuel.practiceLockReason == nil)
        #expect(store.bumpSoccerInviteBlockReason(stInvite) == nil)
        let duel = try stDuel(blocks: .none)
        let column = BumpSoccerDuelLobbyColumn(store: duel)
        #expect(column.myLockReason == nil)
        let peer = try #require(duel.visibleUsers.first { $0.id == stPeer })
        #expect(BumpSoccerDuelLobbyColumn.canChallenge(peer, store: duel, myLock: column.myLockReason))
        #expect(BumpSoccerDuelLobbyColumn.rowOpacity(peer) == 1 && BumpSoccerDuelLobbyColumn.tag(for: peer) == BumpSoccerDuelText.working)
        let invite = try #require(duel.visibleInvites.first)
        #expect(BumpSoccerDuelLobbyColumn.inviteBlockReason(invite, store: duel, myLock: column.myLockReason) == nil)
    }

    @Test("A 세션 한 값: 켜짐 + blocked_games(bump_soccer · tank) = 그룹 이름 까닭 · 미션 줄 키도 접힘 · 로그아웃 = 막힘 없음")
    func sessionValue() {
        let store = stStore(switchOn: true, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        #expect(store.gameBlocks.reason(GameBlockKey.bumpSoccer) == stReason)
        #expect(store.gameBlocks.reason(GameBlockKey.tank) == stReason)
        // 일일 미션 줄(daily_bump_soccer · daily_tank)도 같은 키로 접힌다(공용 미션 처리 — 확인만).
        #expect(store.gameBlocks.isBlocked("daily_bump_soccer") && store.gameBlocks.isBlocked("daily_tank"))
        store.session = nil
        #expect(!store.gameBlocks.any && store.miniGameSoloLockReason(.tank) == nil, "로그아웃 뒤에도 막힘이 남았다")
        let open = stStore(switchOn: true, keys: [])
        defer { open.bumpSoccerDuel.reset() }
        #expect(!open.gameBlocks.any && open.bumpSoccerDoorLockReason == nil)
    }

    @Test("B 혼자 입구: 탱크 칸 · 축구 연습만 잠김(막지 않은 게임은 그대로) · 탱크 키 하나로 축구가 잠기지 않음")
    func soloEntry() {
        let store = stStore(switchOn: true, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        #expect(store.miniGameSoloLockReason(.tank) == stReason)
        #expect(store.bumpSoccerDuel.practiceLockReason == stReason, "축구 연습 입구가 세션 값을 안 읽는다(고리 조립)")
        for kind in [MiniGameKind.timingBar, .flappy, .tetris, .crossy, .hill] {
            #expect(store.miniGameSoloLockReason(kind) == nil, "\(kind) 이 잠겼다 — 막은 키는 축구 · 탱크뿐")
        }
        let tankOnly = stStore(switchOn: true, keys: [GameBlockKey.tank])
        defer { tankOnly.bumpSoccerDuel.reset() }
        #expect(tankOnly.miniGameSoloLockReason(.tank) == stReason)
        #expect(tankOnly.bumpSoccerDuel.practiceLockReason == nil && tankOnly.bumpSoccerDoorLockReason == nil)
    }

    @Test("B 축구 문: 막혔고 하던 1:1 판이 없으면 잠김 · 눌러도 창을 열지 않음 · 하던 판이 있으면 열림(§4-3)")
    func soccerDoor() {
        let store = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer])
        defer { store.bumpSoccerDuel.reset() }
        let saved = BumpSoccerWindowDoor.present
        defer { BumpSoccerWindowDoor.present = saved }
        var opened = 0
        BumpSoccerWindowDoor.present = { opened += 1 }
        #expect(store.bumpSoccerDoorLockReason == stReason)
        store.openBumpSoccerFromMiniGame()
        #expect(opened == 0, "막힌 문이 창을 열었다")
        var m = BumpSoccerDuelMatch(id: "5ccee000-0000-4000-8000-00000000b0b1")
        m.opponentName = "받는사람"
        store.bumpSoccerDuel.match = m
        #expect(store.bumpSoccerDoorLockReason == nil, "하던 판이 있는데 문이 잠겼다(§4-3)")
        store.bumpSoccerDuel.match = nil
        let open = stStore(switchOn: true, keys: [])
        defer { open.bumpSoccerDuel.reset() }
        open.openBumpSoccerFromMiniGame()
        #expect(opened == 1, "★ 기준선: 막힘 없는 문이 창을 안 열었다")
    }

    @Test("C 고리 조립: 앱이 축구 스토어 · 대기방에 고리를 단다 — 내 그룹 이름 까닭 · 상대 막힘은 이름 없는 글 · 받은 신청 까닭")
    func hookAssembly() throws {
        let store = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer])
        defer { store.bumpSoccerDuel.reset() }
        // 앱 고리의 `resolve` 는 그룹 목록 다시 읽기(서버)를 부른다 — 앱 고리는 막힘 값(localBlock)만 묻고, 글 바꿈은 네트워크 없는 고리로 잰다.
        #expect(store.bumpSoccerDuel.gameBlockHook?.localBlock(GameBlockKey.bumpSoccer) == stReason, "앱이 축구 스토어에 고리를 안 달았다")
        #expect(store.duelRooms.gameBlockHook?.localBlock(DuelRoomGame.bumpSoccer.rawValue) == stReason, "앱이 대기방에 고리를 안 달았다")
        #expect(store.bumpSoccerDuel.statusNotice(.targetGameBlocked) == GameBlockText.targetBlocked)
        #expect(store.bumpSoccerInviteBlockReason(stInvite) == stReason, "내가 막혔는데 받은 신청 띠에 까닭이 없다")
        let local = try stDuel(blocks: store.gameBlocks)
        #expect(local.statusNotice(.gameBlocked) == stReason, "game_blocked 가 내 그룹 이름 까닭으로 안 바뀐다")
        #expect(try stDuel(blocks: .none).statusNotice(.gameBlocked) == GameBlockText.blockedFallback)
    }

    @Test("C 로비: 막힌 사람은 맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 / 내가 막히면 모든 [신청] 꺼짐 · 받은 신청 까닭")
    func lobbyRows() throws {
        let duel = try stDuel(blocks: .none)
        let people = duel.visibleUsers
        #expect(people.map(\.id) == [stPeer, stBlocked], "막힌 사람이 맨 뒤가 아니다")
        let blockedPerson = try #require(people.last)
        #expect(BumpSoccerDuelLobbyColumn.tag(for: blockedPerson) == GameBlockText.lobbyUserBlocked)
        #expect(BumpSoccerDuelLobbyColumn.rowOpacity(blockedPerson) == 0.55)
        // 부제 차례: 막힌 사람이 옛 판 · 대국 중 · 집중 · 근무 중을 함께 가져도 '이 게임 못 함'이 맨 앞(아이폰 · 안드로이드와 같은 차례).
        let busyBlocked = try stDecode(BumpSoccerDuelUserRow.self, """
        {"id": "x1", "capable": false, "in_match": true, "focus_mode": true, "is_working": true, "game_blocked": true}
        """)
        #expect(BumpSoccerDuelLobbyColumn.tag(for: busyBlocked) == GameBlockText.lobbyUserBlocked, "막힌 사람 부제가 다른 까닭에 밀렸다")
        var unblocked = busyBlocked
        unblocked.gameBlocked = nil
        #expect(BumpSoccerDuelLobbyColumn.tag(for: unblocked) == BumpSoccerDuelText.outdated, "★ 기준선: 막힘이 없으면 다음 까닭")
        #expect(!BumpSoccerDuelLobbyColumn.canChallenge(blockedPerson, store: duel, myLock: nil))
        let peer = try #require(people.first)
        #expect(BumpSoccerDuelLobbyColumn.canChallenge(peer, store: duel, myLock: nil))
        #expect(!BumpSoccerDuelLobbyColumn.canChallenge(peer, store: duel, myLock: stReason), "내가 막혔는데 [신청]이 켜졌다")
        let mine = try stDuel(blocks: stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks)
        let column = BumpSoccerDuelLobbyColumn(store: mine)
        #expect(column.myLockReason == stReason)
        let invite = try #require(mine.visibleInvites.first)
        #expect(BumpSoccerDuelLobbyColumn.inviteBlockReason(invite, store: mine, myLock: column.myLockReason) == stReason)
        // 서버가 수락을 game_blocked 로 거절한 신청(내 막힘을 아직 모를 때) — 그 카드만 이름 없는 까닭.
        #expect(BumpSoccerDuelLobbyColumn.inviteBlockReason(invite, store: duel, myLock: nil) == nil)
        duel.blockedInviteIDs.insert(stInvite)
        #expect(BumpSoccerDuelLobbyColumn.inviteBlockReason(invite, store: duel, myLock: nil) == GameBlockText.blockedFallback)
    }

    @Test("C [수락] 숨김(결과): 막힌 받은 신청은 이 앱 판 · 옛 판 신청이 같은 그림(수락 칸 자체가 없음) — 기준선(막힘 없음)은 [수락] ↔ '업데이트 필요'로 다르다 · 로비 카드 · 띠")
    func acceptHiddenWhenBlocked() throws {
        let savedHub = DuelRoomsHub.store
        defer { DuelRoomsHub.store = savedHub }
        DuelRoomsHub.store = nil
        let blocks = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks
        func column(_ blocks: GameBlocks, old: Bool) throws -> NSBitmapImageRep {
            try stBitmap(BumpSoccerDuelLobbyColumn(store: try stDuel(blocks: blocks, oldInvite: old), initialTab: .people, loadsRooms: false)
                .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
                .padding(12).background(CheckTheme.background), scheme: .dark)
        }
        let openNow = try column(.none, old: false), openOld = try column(.none, old: true)
        #expect(try stDiff(openNow, openOld).looksDifferent, "★ 기준선: 막힘 없는 로비 카드가 [수락] ↔ '업데이트 필요'를 못 가른다")
        let lockedNow = try column(blocks, old: false), lockedOld = try column(blocks, old: true)
        #expect(try stDiff(lockedNow, lockedOld).looksSame, "막힌 받은 신청 카드에 [수락](또는 '업데이트 필요')이 남았다")
        func banner(_ reason: String?, old: Bool) throws -> NSBitmapImageRep {
            let row = try #require(try stDuel(blocks: .none, oldInvite: old).visibleInvites.first)
            return try stBitmap(BumpSoccerInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {}, blockReason: reason)
                .frame(width: CheckMenuView.contentColumnWidth).padding(8).background(CheckTheme.background), scheme: .dark)
        }
        #expect(try stDiff(banner(nil, old: false), banner(nil, old: true)).looksDifferent, "★ 기준선: 띠 [수락] 켜짐 ↔ 꺼짐을 못 가른다")
        #expect(try stDiff(banner(stReason, old: false), banner(stReason, old: true)).looksSame, "막힌 띠에 [수락]이 남았다")
    }

    @Test("C 기권 단추: 판 화면 [기권]은 코어 canResign 을 따른다 — lost_state 기권 답을 기다리는 동안 꺼짐(세 기기 같은 규칙)")
    func resignFollowsCore() throws {
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "5ccee000-0000-4000-8000-00000000b0b2")
        m.opponentName = "받는사람"
        store.match = m
        #expect(store.canResign, "★ 기준선: 진행 판에 [기권]이 꺼져 있다")
        store.match?.lostStateResignSent = true
        #expect(!store.canResign, "'결과 확인 중…' 동안 [기권]이 켜져 있다")
        let panel = V0317ShopTests.stripped(try V0317ShopTests.source("BumpSoccerDuelPanel.swift"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(panel.contains("tint: CheckTheme.offWork, prominent: false, enabled: store.canResign) {"), "판 화면 [기권]이 코어 값을 안 읽는다")
    }

    @Test("D 그림: 탱크 칸 + 축구 문 잠김(창 전체 · 탱크 시작 카드 까닭) / 기준선(막힘 없음)과 다르다 · 어두운 · 밝은")
    func renderWindowLocked() throws {
        defer { MiniGameSpaceKey.remove() }
        func window(_ keys: [String], _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            let store = stStore(switchOn: true, keys: keys)
            store.isMiniGamePanelVisible = true
            store.miniGameKind = .tank
            store.miniGameBoardLoaded = true
            let view = CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true).background(CheckTheme.background)
            let bitmap = try stBitmap(view, scheme: scheme)
            store.bumpSoccerDuel.reset()
            return bitmap
        }
        let darkLocked = try window(stBoth, .dark)
        let lightLocked = try window(stBoth, .light)
        let darkOpen = try window([], .dark)
        stSave(darkLocked, "01-window-tank-soccer-locked-dark")
        stSave(lightLocked, "02-window-tank-soccer-locked-light")
        stSave(darkOpen, "03-window-open-dark")
        #expect(try stDiff(darkLocked, darkOpen).looksDifferent, "막힌 창이 막힘 없는 창과 같다 — 자물쇠가 안 그려졌다")
        #expect(darkLocked.pixelsWide == lightLocked.pixelsWide && darkLocked.pixelsHigh == lightLocked.pixelsHigh,
                "어두운 · 밝은 창 크기가 다르다(구성은 같아야 한다)")
        // 사이드바 축구 문 줄만: 잠김 = 끝에 자물쇠 · 흐림 0.55 / 기준선 = '새 창' 표시.
        func door(_ reason: String?, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            try stBitmap(MiniGameBumpSoccerEntryButton(hasInvite: false, lockReason: reason) {}
                .frame(width: MiniGameWindowLayout.sidebarWidth - 2 * MiniGameWindowLayout.sidebarPadding)
                .padding(MiniGameWindowLayout.sidebarPadding).background(CheckTheme.fieldFill).background(CheckTheme.background),
                scheme: scheme)
        }
        let doorLocked = try door(stReason, .dark), doorOpen = try door(nil, .dark)
        stSave(doorLocked, "04-door-soccer-locked-dark")
        stSave(try door(stReason, .light), "05-door-soccer-locked-light")
        stSave(doorOpen, "06-door-soccer-open-dark")
        #expect(try stDiff(doorLocked, doorOpen).looksDifferent, "막힌 축구 문 줄이 그대로다")
    }

    @Test("D 그림: 축구 로비 막힌 사람(맨 뒤 · 흐림 · '이 게임 못 함') + 내가 막힘(자물쇠 줄 · 받은 신청 [거절]만) · 띠 · 어두운 · 밝은")
    func renderLobbyBlocked() throws {
        let savedHub = DuelRoomsHub.store
        defer { DuelRoomsHub.store = savedHub }
        DuelRoomsHub.store = nil
        let blocks = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks
        let mine = try stDuel(blocks: blocks)
        let open = try stDuel(blocks: .none)
        func column(_ store: BumpSoccerDuelStore, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            try stBitmap(BumpSoccerDuelLobbyColumn(store: store, initialTab: .people, loadsRooms: false)
                .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
                .padding(12).background(CheckTheme.background), scheme: scheme)
        }
        let dark = try column(mine, .dark), light = try column(mine, .light), baseline = try column(open, .dark)
        stSave(dark, "07-lobby-blocked-dark")
        stSave(light, "08-lobby-blocked-light")
        stSave(baseline, "09-lobby-others-blocked-only-dark")
        #expect(dark.pixelsHigh == baseline.pixelsHigh, "내가 막히면 로비 칸 높이가 바뀐다 — 창이 넘친다")
        #expect(try stDiff(dark, baseline).looksDifferent, "내가 막혔는데 로비가 그대로다(자물쇠 줄 · [수락] 숨김)")
        // 팝오버 띠: 둘째 줄이 자물쇠 + 까닭 · [수락] 없음 — 높이 예산(92pt)은 그대로.
        let row = try #require(mine.visibleInvites.first)
        func banner(_ reason: String?, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            try stBitmap(BumpSoccerInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {}, blockReason: reason)
                .frame(width: CheckMenuView.contentColumnWidth).padding(8).background(CheckTheme.background), scheme: scheme)
        }
        let blockedBanner = try banner(stReason, .dark), openBanner = try banner(nil, .dark)
        stSave(blockedBanner, "10-banner-blocked-dark")
        stSave(try banner(stReason, .light), "11-banner-blocked-light")
        #expect(Double(blockedBanner.pixelsHigh) / 2 - 16 <= Double(CheckMenuView.bumpSoccerInviteBannerHeight) + 1)
        #expect(try stDiff(blockedBanner, openBanner).looksDifferent, "막힌 띠가 그대로다([수락] · 둘째 줄)")
    }
}
