import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL v2 × 박치기 축구 · 탱크〕 "막은 그룹 사람끼리만"(대표 #d_7cormrLxxfAD · #d_HrSigZXx2cNw · 12-11).
// 세션 한 값(`WorkTimerStore.gameBlocks` — 내 그룹 줄 `teams[].game_blocks`)과 공용 고리(`makeGameBlockHook`)는 거절 글에 그룹 이름만 붙인다.
//  A 꺼짐 = 지금과 같음 · 세션 한 값(켜짐 = 그룹 이름 까닭 · 로그아웃 = 막힘 없음 · 탱크 키는 고를 수 없음).
//  B 혼자 입구 — 탱크 · 축구 연습 · 축구 문은 그룹이 막아도 열린다(v1 잠금 없앰).
//  C 고리 조립(축구 스토어 · 대기방) · 로비(맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 · 다른 사람은 신청 켜짐) ·
//    받은 신청(서버가 수락을 거절한 줄만 까닭 + [거절]만) · 기권 단추.
//  D 그림 — 축구 대기창(맥 0.4.7 공용 틀 · 늘 어둡게) · 띠(어두운 · 밝은). PNG 는 `CHECK_SOCCER_TANK_GGL_RENDER_DIR`.

private let stMe = "00000000-0000-4000-8000-0000000000a1"
private let stPeer = "00000000-0000-4000-8000-0000000000b2"
private let stBlocked = "00000000-0000-4000-8000-0000000000b1"
private let stInvite = "bbbbbbbb-0000-4000-8000-0000000000cc"
private let stReason = "소마 그룹 사람끼리는 할 수 없는 게임이에요"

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
    var team = GroupSummary(teamId: "t-soma", name: "소마", role: .owner)
    team.gameBlocks = GameBlockList(keys)
    store.groupState.list = GroupList(status: .ok, mode: .group, teams: [team], requestsOut: [])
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
/// `refused` = 서버가 그 받은 신청의 수락을 `game_blocked` 로 거절했다(v2 에서 받은 신청 카드를 잠그는 유일한 길).
@MainActor
private func stDuel(blocks: GameBlocks, oldInvite: Bool = false, refused: Bool = false) throws -> BumpSoccerDuelStore {
    let store = BumpSoccerDuelStore()
    // 시계를 견본의 server_now_ms 에 박는다 — 받은 신청 줄의 남은 초가 실제 시계를 따라 흐르면, 같아야 할 두 그림
    // (거절된 신청 이 앱 판 · 옛 판)을 그리는 사이에 초가 넘어가 다른 그림이 된다(12-12 전체 시험에서 한 번 빨강).
    store.clock = { Date(timeIntervalSince1970: 1_800_000_000) }
    store.doorOpen = true
    store.lobby = try stLobby(oldInvite: oldInvite)
    store.gameBlockHook = GameBlockHook(blocks: { blocks })
    if refused { store.blockedInviteIDs.insert(stInvite) }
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

private let stBoth = [GameBlockKey.bumpSoccer, "tank"]

/// 축구 대기창 한 장(맥 0.4.7 공용 틀 820×600 · 칸 · 시트를 잘라 그린다 · 창 단계 알림 없음). 1:1 문은 시험이 연다(`BumpSoccerDuelSlot`).
@MainActor
private func stLobbyPanel(_ store: BumpSoccerDuelStore) -> some View {
    let me = ChessPlayerFace(name: "시험사용자1", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
    let art = BumpSoccerArt(cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("st-no-art-\(UUID().uuidString)"),
                            readsCache: false, usesNetwork: false)
    return BumpSoccerPanel(model: BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("st-soccer-lobby")), me: { me }, art: art,
                           players: BumpSoccerFaces.players(), duel: store)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
}

@Suite("맥 0.4.6 · GGL × 박치기 축구 · 탱크 — 입구 · 고리 · 로비 · 받은 신청 · 기권", .serialized)
@MainActor
struct V0406SoccerTankGameBlocksMacTests {
    @Test("A 꺼짐 = 지금과 같음: 스위치 꺼짐이면 같은 그룹 줄이 와도 막힘 값 없음 · 로비 · 받은 신청 모두 열림")
    func switchOffIsUnchanged() throws {
        let store = stStore(switchOn: false, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        #expect(!store.gameBlocks.any)
        #expect(store.bumpSoccerInviteBlockReason(stInvite) == nil)
        let duel = try stDuel(blocks: .none)
        let peer = try #require(duel.visibleUsers.first { $0.id == stPeer })
        #expect(BumpSoccerOpponentList.canChallenge(peer, store: duel))
        #expect(!BumpSoccerOpponentRow.isDimmed(peer) && BumpSoccerOpponentRow.statusText(peer) == BumpSoccerDuelText.working)
        let invite = try #require(duel.visibleInvites.first)
        #expect(BumpSoccerIncomingRow(store: duel, row: invite, blockReason: duel.inviteBlockReason(invite.matchId)).lockReason == nil)
    }

    @Test("A 세션 한 값: 켜짐 + 내 그룹 줄 game_blocks(bump_soccer) = 그룹 이름 까닭 · 탱크 키는 고를 수 없음 · 로그아웃 = 막힘 없음")
    func sessionValue() {
        let store = stStore(switchOn: true, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        #expect(store.gameBlocks.pairReason(GameBlockKey.bumpSoccer) == stReason)
        #expect(store.gameBlocks.blockingGroupNames("tank").isEmpty, "v2 에서 탱크(혼자뿐)를 막았다")
        #expect(store.gameBlocks.blockingGroupNames("daily_bump_soccer") == ["소마"], "미션 줄 이름도 같은 키로 접힌다")
        store.session = nil
        #expect(!store.gameBlocks.any, "로그아웃 뒤에도 막힘이 남았다")
        let open = stStore(switchOn: true, keys: [])
        defer { open.bumpSoccerDuel.reset() }
        #expect(!open.gameBlocks.any)
    }

    @Test("B 혼자 입구 · 축구 문: 그룹이 축구 · 탱크를 막아도 탱크 · 축구 연습 · 축구 창은 열린다(v2 — 같은 그룹 사람끼리만 막음)")
    func soloAndDoorOpen() {
        let store = stStore(switchOn: true, keys: stBoth)
        defer { store.bumpSoccerDuel.reset() }
        let saved = BumpSoccerWindowDoor.present
        defer { BumpSoccerWindowDoor.present = saved }
        var opened = 0
        BumpSoccerWindowDoor.present = { opened += 1 }
        store.openBumpSoccerFromMiniGame()
        // 0.4.6.1: 맥에서 박치기 축구를 내려 둔 동안은 그룹 막힘과 상관없이 문이 열리지 않는다(내림을 풀면 다시 1).
        #expect(opened == (MacGamesTakedown.hidesBumpSoccer ? 0 : 1), "그룹이 축구를 막았다고 축구 창(연습 · 다른 사람과 1:1)을 안 열었다")
        // 연습 모델에 잠금 고리가 없다(소스) — 혼자 · 컴퓨터 상대는 막지 않는다.
        let app = V0317ShopTests.stripped((try? V0317ShopTests.source("CheckApp.swift")) ?? "")
        #expect(!app.contains("practiceLockReason") && !app.contains("controller.model.lockReason"), "축구 연습에 v1 잠금이 남았다")
    }

    @Test("C 고리 조립: 앱이 축구 스토어 · 대기방에 고리를 단다 — 거절 글에 그룹 이름 · 받은 신청은 서버가 거절한 것만 까닭")
    func hookAssembly() throws {
        let store = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer])
        defer { store.bumpSoccerDuel.reset() }
        // 앱 고리의 `resolve` 는 그룹 목록 다시 읽기(서버)를 부른다 — 앱 고리는 `pairReason`(다시 읽기 없음)만 묻고, 글 바꿈은 네트워크 없는 고리로 잰다.
        #expect(store.bumpSoccerDuel.gameBlockHook?.pairReason(GameBlockKey.bumpSoccer) == stReason, "앱이 축구 스토어에 고리를 안 달았다")
        #expect(store.duelRooms.gameBlockHook?.pairReason(DuelRoomGame.bumpSoccer.rawValue) == stReason, "앱이 대기방에 고리를 안 달았다")
        #expect(store.bumpSoccerInviteBlockReason(stInvite) == nil, "서버가 거절하지 않은 받은 신청을 내 그룹 막힘으로 잠갔다(v1 잠금)")
        let local = try stDuel(blocks: store.gameBlocks)
        #expect(local.statusNotice(.gameBlocked) == stReason, "game_blocked 가 그룹 이름 까닭으로 안 바뀐다")
        #expect(try stDuel(blocks: .none).statusNotice(.gameBlocked) == GameBlockText.blockedFallback)
    }

    @Test("C 로비: 못 하는 사람은 맨 뒤 · '이 게임 못 함' · 흐림 0.55 · 신청 꺼짐 / 내 그룹이 막아도 다른 사람 [신청]은 켜짐 · 거절된 받은 신청만 까닭")
    func lobbyRows() throws {
        let duel = try stDuel(blocks: .none)
        let people = duel.visibleUsers
        #expect(people.map(\.id) == [stPeer, stBlocked], "못 하는 사람이 맨 뒤가 아니다")
        let blockedPerson = try #require(people.last)
        #expect(BumpSoccerOpponentRow.statusText(blockedPerson) == GameBlockText.lobbyUserBlocked)
        #expect(BumpSoccerOpponentRow.rowLine(blockedPerson) == .muted(GameBlockText.lobbyUserBlocked))
        // 흐림 0.55 = 공용 줄(`DuelLobbyRow` 의 `dimmed`)이 `MiniGameLockBadge.lockedOpacity` 로 그린다.
        #expect(BumpSoccerOpponentRow.isDimmed(blockedPerson) && MiniGameLockBadge.lockedOpacity == 0.55)
        // 부제 차례: 못 하는 사람이 옛 판 · 대국 중 · 집중 · 근무 중을 함께 가져도 '이 게임 못 함'이 맨 앞(아이폰 · 안드로이드와 같은 차례).
        let busyBlocked = try stDecode(BumpSoccerDuelUserRow.self, """
        {"id": "x1", "capable": false, "in_match": true, "focus_mode": true, "is_working": true, "game_blocked": true}
        """)
        #expect(BumpSoccerOpponentRow.statusText(busyBlocked) == GameBlockText.lobbyUserBlocked, "못 하는 사람 부제가 다른 까닭에 밀렸다")
        var unblocked = busyBlocked
        unblocked.gameBlocked = nil
        // 옛 '업데이트 전'은 0.4.7 대기창에서 같은 글 '앱 업데이트가 필요해요'(인계 §9).
        #expect(BumpSoccerOpponentRow.statusText(unblocked) == DuelLobbyText.updateRequired, "★ 기준선: 막힘이 없으면 다음 까닭")
        #expect(!BumpSoccerOpponentList.canChallenge(blockedPerson, store: duel))
        let mine = try stDuel(blocks: stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks)
        let peer = try #require(mine.visibleUsers.first)
        #expect(BumpSoccerOpponentList.canChallenge(peer, store: mine), "내 그룹이 막았다고 다른 사람 [신청]까지 껐다")
        let invite = try #require(mine.visibleInvites.first)
        func reason(_ store: BumpSoccerDuelStore) -> String? {
            BumpSoccerIncomingRow(store: store, row: invite, blockReason: store.inviteBlockReason(invite.matchId)).lockReason
        }
        #expect(reason(mine) == nil, "서버가 거절하지 않은 신청을 잠갔다")
        // 서버가 수락을 game_blocked 로 거절한 신청 — 그 줄만 까닭(고리가 있으면 그룹 이름).
        mine.blockedInviteIDs.insert(stInvite)
        #expect(reason(mine) == stReason)
        duel.blockedInviteIDs.insert(stInvite)
        #expect(reason(duel) == GameBlockText.blockedFallback)
    }

    @Test("C [수락] 숨김(결과): 서버가 거절한 받은 신청은 이 앱 판 · 옛 판 신청이 같은 그림(수락 칸 자체가 없음) — 기준선(거절 없음)은 [수락] ↔ '앱 업데이트가 필요해요'로 다르다 · 대기창 받은 신청 줄 · 띠")
    func acceptHiddenWhenBlocked() throws {
        let savedHub = DuelRoomsHub.store
        let savedSlot = BumpSoccerDuelSlot.isOpen
        defer { DuelRoomsHub.store = savedHub; BumpSoccerDuelSlot.isOpen = savedSlot }
        DuelRoomsHub.store = nil
        BumpSoccerDuelSlot.isOpen = { true }
        let blocks = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks
        func column(_ refused: Bool, old: Bool) throws -> NSBitmapImageRep {
            try stBitmap(stLobbyPanel(try stDuel(blocks: blocks, oldInvite: old, refused: refused)), scheme: .dark)
        }
        let openNow = try column(false, old: false), openOld = try column(false, old: true)
        #expect(try stDiff(openNow, openOld).looksDifferent, "★ 기준선: 거절 안 된 받은 신청 줄이 [수락] ↔ '앱 업데이트가 필요해요'를 못 가른다(내 그룹 막힘만으로는 잠그지 않는다)")
        let lockedNow = try column(true, old: false), lockedOld = try column(true, old: true)
        #expect(try stDiff(lockedNow, lockedOld).looksSame, "막힌 받은 신청 줄에 [수락](또는 '앱 업데이트가 필요해요')이 남았다")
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

    @Test("D 그림: 축구 대기창 못 하는 사람(맨 뒤 · 흐림 · '이 게임 못 함') + 서버가 거절한 받은 신청([거절]만) · 대기창은 늘 어둡게 · 띠 어두운 · 밝은")
    func renderLobbyBlocked() throws {
        let savedHub = DuelRoomsHub.store
        let savedSlot = BumpSoccerDuelSlot.isOpen
        defer { DuelRoomsHub.store = savedHub; BumpSoccerDuelSlot.isOpen = savedSlot }
        DuelRoomsHub.store = nil
        BumpSoccerDuelSlot.isOpen = { true }
        let blocks = stStore(switchOn: true, keys: [GameBlockKey.bumpSoccer]).gameBlocks
        let mine = try stDuel(blocks: blocks, refused: true)
        let open = try stDuel(blocks: blocks)
        func column(_ store: BumpSoccerDuelStore, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            try stBitmap(stLobbyPanel(store), scheme: scheme)
        }
        let dark = try column(mine, .dark), light = try column(mine, .light), baseline = try column(open, .dark)
        stSave(dark, "07-lobby-blocked-dark")
        stSave(light, "08-lobby-blocked-light")
        stSave(baseline, "09-lobby-others-blocked-only-dark")
        #expect(dark.pixelsHigh == baseline.pixelsHigh, "거절된 받은 신청이 있으면 대기창 높이가 바뀐다 — 창이 넘친다")
        #expect(try stDiff(dark, baseline).looksDifferent, "서버가 거절했는데 받은 신청 줄이 그대로다(까닭 · [수락] 숨김)")
        // 0.4.7 게임 창은 늘 어둡게(인계 §1-3) — 밝은 모드 환경이 와도 대기창은 같은 그림이다(옛 1:1 칸은 `CheckTheme` 동적 색이라 갈렸다).
        #expect(try stDiff(dark, light).looksSame, "밝은 모드에서 대기창 색이 바뀌었다")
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
