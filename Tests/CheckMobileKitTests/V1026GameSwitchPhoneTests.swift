@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.26 · 게임 끄고 켜기 스위치 — 아이폰 몫〕 대표 글 #1750DF1B "그리고 앞으로 게임 출시할때 언제든 게임 막을 수 있게 해놓자." ·
/// 상시 규칙 #r_YBPkONiO6CrC. 계약 `.claude/game-switch-1212/CONTRACT-game-switch.md` · 할 일 `devices/TODO-iphone.md` §6 의 1~6.
/// 판정은 `#if os(iOS)` 밖(`GamesSwitch.swift` · `GamesHubTiles.swift` · `GamesStore.routeStep` · `GamesMiniGameHub` · `PushCoordinator`)이라
/// 맥 스위트가 잰다. 뷰 파일(다시 단추 · 축구 연습 칸 · 당겨서 새로고침)은 소스 계약으로만 본다(주석 걷기).
@MainActor
@Suite("1.0.26 — 게임 스위치(아이폰): 칸 키 · 허브 숨김 · 배지 · 링크 · 알림 · 혼자 판 시작 · 저장값", .serialized)
struct V1026GameSwitchPhoneTests {
    private static func body(_ off: [String]) -> String {
        let list = off.map { "\"\($0)\"" }.joined(separator: ",")
        return #"{"v":1,"off":[\#(list)],"keys":[]}"#
    }

    /// 서버가 `off` 를 끈 것처럼 답하게 하고, 스위치를 곧바로 읽어 값이 들어올 때까지 기다린다(앱 조립의 onChange → 스토어 깃발까지).
    private func serve(_ harness: GamesHarness, off: [String]) async {
        harness.server.setDefault("game_switches", json: Self.body(off))
        let want = Set(off.compactMap(GameSwitchKey.init(rawValue:)))
        let switches = harness.model.context.gameSwitches
        await switches.refresh(force: true)
        #expect(await baseWaitUntil { switches.off == want }, "스위치 값이 안 들어왔다: \(switches.off)")
    }

    private func ids(_ games: GamesStore) -> [String] { games.hubTiles.map(\.id) }

    // MARK: - 1. 칸 키

    @Test("칸 키 — 19칸이 서로 다른 키 · 모으면 계약 21키에서 옛 앱용 hill · 산타 보스전(미션 줄 입구)을 뺀 19 · `.duel` → `_duel` · 그룹 잠그기 키(blockKey)와 갈린다")
    func tileKeys() {
        let keys = GamesHubCatalog.entries.compactMap(\.switchKey)
        // 〔12-18〕 아잉 탱크 1:1 칸(`tank.duel` → `tank_duel`)이 붙어 19.
        #expect(GamesHubCatalog.entries.count == 19 && keys.count == 19, "키 없는 칸이 있다")
        #expect(Set(keys).count == 19, "두 칸이 같은 키다")
        // 〔12-19〕 혼자 언덕 칸은 hill_stunt(묘기 코스) — hill 은 옛 맥 고전 코스 숨김용이라 칸이 없다.
        // 〔12-21〕 santa_boss 는 게임 칸이 아니라 미션 화면 '크리스마스 이벤트' 줄의 입구 스위치다.
        #expect(Set(keys) == Set(GameSwitchKey.allCases).subtracting([.hill, .santaBoss]), "칸 키 ≠ 계약 21키 − hill − santa_boss")
        #expect(GamesHubCatalog.entry("hill")?.switchKey == .hillStunt)
        #expect(GamesSwitchRules.key(AingRoute.MiniGame.hill) == .hillStunt)
        #expect(GamesHubCatalog.entry("tank.duel")?.switchKey == .tankDuel)
        #expect(GamesHubCatalog.entry("tetris.duel")?.switchKey == .tetrisDuel)
        #expect(GamesHubCatalog.entry("crossy.duel")?.switchKey == .crossyDuel)
        #expect(GamesHubCatalog.entry("hill.duel")?.switchKey == .hillDuel)
        #expect(GamesHubCatalog.entry("timing_bar")?.switchKey == .timingBar)
        #expect(GamesHubCatalog.entry("bump_soccer")?.switchKey == .bumpSoccer)
        // 기준선: 같은 세 칸의 그룹 잠그기 키는 혼자 하기와 같은 글자다 — 그 키로 만들면 1:1 만 껐는데 혼자 하기까지 숨는다.
        for id in ["tetris.duel", "crossy.duel", "hill.duel"] {
            let entry = GamesHubCatalog.entry(id)
            #expect(entry.flatMap { GameSwitchKey(rawValue: $0.blockKey) } != entry?.switchKey, "\(id) 가 blockKey 와 같은 키다")
        }
        // 링크 · 알림 이름 → 키(테트리스 링크는 1:1 · 혼자 링크는 혼자).
        #expect(GamesSwitchRules.key(AingRoute.DuelGame.tetris) == .tetrisDuel)
        #expect(GamesSwitchRules.key(AingRoute.DuelGame.crossy) == .crossyDuel)
        #expect(GamesSwitchRules.key(AingRoute.MiniGame.tetris) == .tetris)
        #expect(GamesSwitchRules.key(AingRoute.MiniGame.timing) == .timingBar)
        for game in AingRoute.DuelGame.allCases {
            #expect(GamesHubCatalog.entry(GamesStore.hubTileID(game))?.switchKey == GamesSwitchRules.key(game), "\(game) 링크 칸 ≠ 키")
        }
    }

    // MARK: - 2. 허브

    // 〔1.0.26 합침〕 대상 넷(언덕 혼자 · 1:1 · 탱크 · 축구)은 이 판에서 코드로 내렸다(`GamesTakedown` — 1.0.25 3ea11e182) — 켜짐 기준선이 서지 않으므로
    // 내린 동안 쉰다(다시 열면 저절로 돈다). 내림 ∧ 스위치 합친 판정은 아래 `takedownWinsOverSwitch` 가 잰다.
    @Test("허브 — 새 게임 넷 꺼짐: 칸째 빠지고 · 켜면 돌아온다 · 내림(윷 · 줄)과 따로 · 스토어 깃발이 같이 선다",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill) && !GamesTakedown.hides(GameBlockKey.bumpSoccer) && !GamesTakedown.hides("tank")))
    func hubHidesSwitchedOffTiles() async {
        let harness = GamesHarness(label: "switch-hub")
        await harness.signIn()
        let games = harness.games
        let before = ids(games)
        #expect(before.contains("hill") && before.contains("tank") && before.contains("bump_soccer"), "기준선: 켜짐이면 칸이 선다: \(before)")

        await serve(harness, off: ["hill", "hill_duel", "bump_soccer", "tank"])
        let after = ids(games)
        for id in ["hill", "hill.duel", "tank", "bump_soccer"] { #expect(!after.contains(id), "\(id) 칸이 남았다: \(after)") }
        #expect(after == before.filter { !["hill", "hill.duel", "tank", "bump_soccer"].contains($0) }, "다른 칸까지 건드렸다: \(after)")
        #expect(harness.model.bumpSoccer.isSwitchedOff && harness.model.hillDuel.isSwitchedOff, "스토어 깃발이 안 섰다")
        #expect(!harness.model.gomoku.isSwitchedOff && !harness.model.tetris.isSwitchedOff)
        #expect(harness.model.context.duelRooms.switchedOffGames == [.hillDuel, .bumpSoccer], "대기방 줄 거르개가 안 섰다")
        // 내림은 따로다 — 스위치가 모두 켜져도 윷 · 줄은 그대로 숨는다.
        #expect(!after.contains("yut") && !after.contains("tug"))

        await serve(harness, off: [])
        #expect(ids(games) == before, "다시 켰는데 칸이 안 돌아왔다")
        #expect(!harness.model.bumpSoccer.isSwitchedOff && harness.model.context.duelRooms.switchedOffGames.isEmpty)
        await harness.tearDown()
    }

    @Test("허브 — 1:1 테트리스만 꺼도 혼자 테트리스는 남는다(길건너도)")
    func duelOnlyKeepsSolo() async {
        let harness = GamesHarness(label: "switch-tetris-duel")
        await harness.signIn()
        await serve(harness, off: ["tetris_duel", "crossy_duel"])
        let now = ids(harness.games)
        #expect(now.contains("tetris") && now.contains("crossy"), "혼자 칸까지 숨었다: \(now)")
        #expect(!now.contains("tetris.duel") && !now.contains("crossy.duel"), "1:1 칸이 남았다: \(now)")
        #expect(harness.model.tetris.isSwitchedOff && harness.model.crossyDuel.isSwitchedOff)
        await harness.tearDown()
    }

    @Test("허브 — 내 판이 흐르는 칸은 남고(진행 중 띠도) · 판이 끝나면 사라진다")
    func liveMatchKeepsTile() async {
        let harness = GamesHarness(label: "switch-live")
        await harness.signIn()
        await serve(harness, off: ["reversi"])
        let games = harness.games
        #expect(!ids(games).contains("reversi"), "기준선: 판이 없으면 숨는다")
        harness.model.reversi.activeMatchID = "00000000-0000-4000-8000-00000000aa01"
        #expect(ids(games).contains("reversi"), "판이 흐르는데 칸을 숨겼다")
        #expect(games.hubLiveTile(games.hubTiles)?.id == "reversi", "진행 중 띠가 안 섰다")
        harness.model.reversi.activeMatchID = nil
        #expect(!ids(games).contains("reversi"), "판이 끝났는데 칸이 남았다")
        await harness.tearDown()
    }

    @Test("허브 — 박치기 축구가 꺼지면 연습까지 칸째 숨는다(연습 중엔 남는다)", .enabled(if: !GamesTakedown.hides(GameBlockKey.bumpSoccer)))
    func soccerPracticeFollowsTheSwitch() async {
        let harness = GamesHarness(label: "switch-soccer")
        await harness.signIn()
        let games = harness.games
        #expect(games.showsBumpSoccerCard && ids(games).contains("bump_soccer"), "기준선: 켜짐이면 '연습은 늘 보임'")
        await serve(harness, off: ["bump_soccer"])
        #expect(!ids(games).contains("bump_soccer"), "꺼졌는데 연습 칸이 남았다")
        games.soccerPractice.start()
        #expect(games.soccerPractice.isActive)
        #expect(ids(games).contains("bump_soccer"), "연습 중인데 칸을 숨겼다")
        games.soccerPractice.quit()
        #expect(!ids(games).contains("bump_soccer"))
        await harness.tearDown()
    }

    @Test("허브 · 링크 — 내림 ∧ 스위치(1.0.26 합침): 내린 새 게임 셋은 스위치가 켜도 칸 · 링크에 안 선다(안내 없이 첫 화면) · 스위치가 끈 남은 게임만 숨고 안내 · 다시 켜면 남은 게임만 돌아온다",
          .enabled(if: GamesTakedown.hides(GameBlockKey.hill) && GamesTakedown.hides(GameBlockKey.bumpSoccer) && GamesTakedown.hides("tank")))
    func takedownWinsOverSwitch() async {
        let harness = GamesHarness(label: "switch-takedown")
        await harness.signIn()
        let games = harness.games
        let takenDown = ["hill", "hill.duel", "tank", "bump_soccer"]  // 〔12-18〕 윷 · 줄다리기는 다시 엶(#d_uplcKyndgOiX)
        // 서버가 새 게임 셋을 다시 켠 날(모두 켜짐) — 이 빌드엔 그 게임들의 고친 판이 없으므로 그대로 숨는다.
        await serve(harness, off: [])
        let on = ids(games)
        for id in takenDown { #expect(!on.contains(id), "스위치가 켰다고 내린 게임 칸이 섰다: \(id) · \(on)") }
        #expect(on.contains("chess") && on.contains("crossy"), "기준선: 남은 게임 칸이 서야 잰다: \(on)")
        games.duelInviteNotice = nil
        #expect(games.routeStep(for: .miniGame(.hill)) == .popToRoot)
        #expect(games.routeStep(for: .miniGame(.tank)) == .popToRoot)
        #expect(games.duelInviteNotice == nil, "내린 게임 링크에 '쉬는 중' 안내가 섰다")

        // 스위치가 남은 게임(체스 · 혼자 길건너)과 내린 게임을 함께 끔 — 남은 둘만 칸에서 빠진다 · 내린 게임 링크는 여전히 안내 없이.
        await serve(harness, off: ["chess", "crossy", "hill", "hill_duel", "bump_soccer", "tank"])
        #expect(ids(games) == on.filter { !["chess", "crossy"].contains($0) }, "스위치가 다른 칸까지 건드렸다: \(ids(games))")
        #expect(harness.model.context.duelRooms.switchedOffGames == [.chess, .hillDuel, .bumpSoccer], "대기방 줄 거르개가 안 섰다")
        #expect(harness.model.hillDuel.isSwitchedOff && harness.model.bumpSoccer.isSwitchedOff, "스토어 깃발이 안 섰다")
        #expect(games.routeStep(for: .miniGame(.hill)) == .popToRoot)
        #expect(games.duelInviteNotice == nil, "내린 게임 링크에 '쉬는 중' 안내가 섰다")
        #expect(games.routeStep(for: .miniGame(.crossy)) == .popToRoot)
        #expect(games.duelInviteNotice == GameSwitchText.off, "꺼진 남은 게임 링크에 안내 한 줄이 없다")

        // 다시 켜면 남은 게임만 돌아온다(내린 게임은 그대로 없다).
        await serve(harness, off: [])
        #expect(ids(games) == on, "다시 켠 뒤 칸이 켜짐 때와 다르다: \(ids(games))")
        await harness.tearDown()
    }

    // MARK: - 3. 배지

    @Test("배지 — 꺼진 게임 받은 신청은 탭 배지 · 오목 카드 줄에 안 든다")
    func badgeSkipsSwitchedOffInvites() async {
        let harness = GamesHarness(label: "switch-badge")
        let nowMs = harness.serverNowMs
        harness.server.setDefault("gomoku_inbox", json: GamesGomokuJSON.inbox(nowMs: nowMs, incoming: [("i-1", "구름빵", 5), ("i-2", "초코칩", 3)]))
        await harness.signIn()
        let games = harness.games
        #expect(await baseWaitUntil { games.badgeCount == 2 }, "기준선: 켜짐이면 받은 신청 둘이 배지에 든다")
        await serve(harness, off: ["gomoku"])
        #expect(games.badgeCount == 0 && games.gomokuIncomingCount == 0, "꺼진 오목 신청을 셌다")
        #expect(harness.model.badges.games == 0)
        await serve(harness, off: [])
        #expect(games.badgeCount == 2, "다시 켰는데 신청이 안 돌아왔다")
        await harness.tearDown()
    }

    // MARK: - 4. 링크 · 알림

    @Test("링크 — 꺼진 혼자 게임 · 1:1 신청 · 오목 링크는 첫 화면 + 안내 한 줄 · 신청 확인은 묻지 않는다 · 켜진 게임은 그대로")
    func routesToSwitchedOffGames() async {
        let harness = GamesHarness(label: "switch-route")
        await harness.signIn()
        let games = harness.games
        // 기준선: 켜짐이면 연다 · 알림으로 연 신청은 살아 있는지 확인하러 간다.
        // (〔1.0.26 합침〕 혼자 게임 대상은 길건너 — 언덕은 코드로 내려 스위치와 상관없이 안내 없이 첫 화면이다 · `takedownWinsOverSwitch`.)
        #expect(games.routeStep(for: .miniGame(.crossy)) == .push(.miniGame(.crossy)))
        #expect(games.routeStep(for: .duelInvite(game: .chess, matchID: "00000000-0000-4000-8000-00000000c000")) == .push(.chess))
        #expect(games.duelInviteProbe != nil, "기준선: 켜진 게임 신청은 확인을 건다")
        games.duelInviteProbe?.cancel()
        games.duelInviteProbe = nil
        await serve(harness, off: ["crossy", "chess", "gomoku", "tetris_duel"])
        games.duelInviteNotice = nil
        #expect(games.routeStep(for: .miniGame(.crossy)) == .popToRoot)
        #expect(games.duelInviteNotice == GameSwitchText.off, "안내 한 줄이 없다")
        games.duelInviteNotice = nil
        #expect(games.routeStep(for: .duelInvite(game: .chess, matchID: "00000000-0000-4000-8000-00000000c001")) == .popToRoot)
        #expect(games.duelInviteNotice == GameSwitchText.off)
        // (로비 조회 수로 재지 않는다 — 로그인 직후 체스 로비 새로고침이 부하에 따라 늦게 섞인다. 확인 작업이 서지 않은 것으로 잰다.)
        #expect(games.duelInviteProbe == nil, "꺼진 게임 신청을 확인하러 갔다")
        games.duelInviteNotice = nil
        #expect(games.routeStep(for: .gomokuInvite(matchID: "00000000-0000-4000-8000-00000000c002")) == .popToRoot)
        #expect(games.routeStep(for: .gomokuLobby) == .popToRoot)
        #expect(games.pendingGomokuFocusID == nil)
        #expect(games.routeStep(for: .duelInvite(game: .tetris, matchID: "00000000-0000-4000-8000-00000000c003")) == .popToRoot)
        // 켜진 게임 · 같은 이름의 다른 칸은 그대로 연다(혼자 테트리스 ≠ 1:1 테트리스).
        #expect(games.routeStep(for: .miniGame(.tetris)) == .push(.miniGame(.tetris)))
        #expect(games.routeStep(for: .miniGame(.flappy)) == .push(.miniGame(.flappy)))
        await harness.tearDown()
    }

    @Test("알림 — 꺼진 게임 신청은 앞에서 안 보이고 · 오목 [수락]은 respond 없이 게임 탭 + 안내 한 줄 · 켜진 게임은 그대로")
    func pushForSwitchedOffGames() async {
        let harness = GamesHarness(label: "switch-push")
        await harness.signIn()
        let push = harness.model.push
        let gomokuInvite = PushPayload(userInfo: ["type": "gomoku_invite", "match_id": "00000000-0000-4000-8000-00000000d001"])
        let chessInvite = PushPayload(userInfo: ["type": "chess_invite", "match_id": "00000000-0000-4000-8000-00000000d002"])
        #expect(gomokuInvite != nil && chessInvite != nil)
        #expect(push.presentation(for: chessInvite) == .banner, "기준선: 켜짐이면 보인다")
        await serve(harness, off: ["gomoku", "chess"])
        #expect(push.presentation(for: chessInvite) == .hidden, "꺼진 체스 신청이 떴다")
        #expect(push.presentation(for: gomokuInvite) == .hidden, "꺼진 오목 신청이 떴다")
        let tetrisInvite = PushPayload(userInfo: ["type": "tetris_invite", "match_id": "00000000-0000-4000-8000-00000000d003"])
        #expect(push.presentation(for: tetrisInvite) == .banner, "켜진 게임 신청까지 숨겼다")

        harness.games.duelInviteNotice = nil
        await push.handleResponse(gomokuInvite, action: .acceptInvite)
        await harness.barrier()
        #expect(harness.server.requests("gomoku_respond").isEmpty, "꺼진 오목 신청을 수락했다")
        #expect(harness.games.duelInviteNotice == GameSwitchText.off)
        #expect(harness.model.router.selectedTab == .games)
        await harness.tearDown()
    }

    @Test("고리 — 1:1 · 대기방 스토어가 game_off 글을 받으면 스위치를 곧바로(스로틀 없이) 다시 읽는다")
    func gameOffRefusalRereadsSwitches() async throws {
        let harness = GamesHarness(label: "switch-hook")
        await harness.signIn()
        await serve(harness, off: [])
        let before = harness.server.requests("game_switches").count
        harness.server.setDefault("game_switches", json: Self.body(["chess"]))
        let hook = try #require(harness.model.chess.gameBlockHook)
        #expect(hook.resolve(GameSwitchText.off, game: "chess") == GameSwitchText.off, "글을 바꿨다")
        #expect(await baseWaitUntil { harness.model.chess.isSwitchedOff }, "다시 읽지 않았다(또는 깃발이 안 섰다)")
        #expect(harness.server.requests("game_switches").count > before, "스로틀(60초) 안인데 다시 읽지 않았다")
        #expect(harness.model.context.duelRooms.gameBlockHook === hook, "대기방이 다른 고리를 쥐었다")
        await harness.tearDown()
    }

    // MARK: - 5. 혼자 판 시작 game_off

    private func seedTokenWait(_ harness: GamesHarness, kind: MiniGameKind) throws {
        let at = harness.clock.now
        let entry = MiniGamePendingSubmit(id: UUID(), kind: kind, score: 9, token: nil, tokenIssuedAt: nil, recordedAt: at,
                                          attempts: 0, recoveredFromDeadTokenOnce: false)
        harness.storage.defaults.set(try JSONEncoder().encode([entry]), forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID))
    }

    private func configureMiniGame(_ harness: GamesHarness, startRound: String) {
        harness.server.setDefault("minigame_board", json: "[]")
        harness.server.setDefault("minigame_yesterday_winner", json: "[]")
        harness.server.setDefault("/rest/v1/profiles", json: #"[{"minigame_public":true}]"#)
        harness.server.setDefault("minigame_start_round", json: startRound)
    }

    @Test("혼자 판 시작 game_off — 판 시작은 한 번 · 토큰 기다리는 인편은 지워지고 타이머를 안 건다 · 스위치 다시 읽기 · 머리 빨간 줄 없음(옛 갈래와 비교)")
    func soloStartGameOffStopsTheLoop() async throws {
        // 기준선(옛 갈래): 모르는 거절이면 인편을 남기고 백오프 타이머를 건다(30분 되풀이의 첫 걸음).
        let base = GamesHarness(label: "switch-solo-base")
        configureMiniGame(base, startRound: #"{"status":"something_else"}"#)
        let baseDelays = BaseLockedBox<[TimeInterval]>([])
        let baseGate = BaseGate()
        base.hub.sleep = { seconds in baseDelays.mutate { $0.append(seconds) }; await baseGate.wait() }
        try seedTokenWait(base, kind: .flappy)
        await base.signIn()
        #expect(await baseWaitUntil { base.server.requests("minigame_start_round").count == 1 })
        #expect(await baseWaitUntil { !baseDelays.get().isEmpty }, "기준선: 백오프 타이머를 안 걸었다")
        #expect(base.hub.pendingSubmits.count == 1, "기준선: 인편을 버렸다")
        // 세대가 바뀐 뒤에 문을 연다 — 먼저 열면 멈춰 둔 타이머가 돌아와 옛 갈래를 되풀이한다.
        await base.tearDown()
        baseGate.open()

        // 꺼짐: 같은 인편 · 같은 순서에서 판 시작은 한 번, 인편은 지워지고, 타이머는 없다.
        let harness = GamesHarness(label: "switch-solo-off")
        configureMiniGame(harness, startRound: #"{"status":"game_off"}"#)
        harness.server.setDefault("game_switches", json: Self.body(["flappy"]))
        let delays = BaseLockedBox<[TimeInterval]>([])
        let gate = BaseGate()
        harness.hub.sleep = { seconds in delays.mutate { $0.append(seconds) }; await gate.wait() }
        try seedTokenWait(harness, kind: .flappy)
        await harness.signIn()
        #expect(await baseWaitUntil { harness.server.requests("minigame_start_round").count == 1 })
        #expect(await baseWaitUntil { harness.hub.pendingSubmits.isEmpty }, "꺼진 게임 인편이 남았다: \(harness.hub.pendingSubmits)")
        #expect(await baseWaitUntil { harness.model.context.gameSwitches.isOff(.flappy) }, "game_off 뒤 스위치를 다시 안 읽었다")
        await harness.barrier()
        #expect(delays.get().isEmpty, "꺼진 게임인데 백오프 타이머를 걸었다: \(delays.get())")
        #expect(harness.server.requests("minigame_start_round").count == 1, "판 시작을 되풀이했다")
        #expect(harness.storage.defaults.data(forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID)) == nil, "디스크 인편이 남았다")
        // 화면을 열면 칸은 숨었고 · 그 게임 새 판은 켜지지 않는다(돌던 판만 끝까지).
        #expect(!ids(harness.games).contains("flappy"))
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.server.requests("minigame_start_round").count == 2 })
        // v2: 안내는 카드 줄(꺼짐 깃발)이 말한다 — 머리 줄 빨간 안내(`submitNotice`)는 세우지 않는다(같은 말 두 번 금지).
        await harness.barrier()
        #expect(harness.games.isSwitchedOff(.flappy))
        #expect(harness.hub.submitNotice == nil, "game_off 인데 머리 줄에 빨간 안내를 세웠다: \(harness.hub.submitNotice ?? "")")
        let controller = try #require(harness.hub.controller)
        #expect(!controller.newRoundsAllowed())
        controller.tap()
        #expect(!controller.isPlaying, "꺼진 게임 새 판이 켜졌다")
        await harness.tearDown()
        gate.open()
    }

    @Test("카드 줄 v2 — 거절이 아닌 길(앞으로 오기 · 당겨서)로 꺼짐을 알아도 '톡 해서 …' 자리에 안내 한 줄 · 머리 빨간 줄 없음 · 다시 켜면 원래 글")
    func cardLineFollowsSwitchWhicheverWayLearned() async throws {
        // 줄 판정(혼자 게임 카드 하나가 다섯 게임 모두의 시작 · 결과 카드다).
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.startAction, newRoundsOff: false) == (GamesMiniGameText.startAction, true))
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.againAction, newRoundsOff: false) == (GamesMiniGameText.againAction, true))
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.startAction, newRoundsOff: true) == (GameSwitchText.off, false))
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.againAction, newRoundsOff: true) == (GameSwitchText.off, false))

        // 판 시작은 늘 받아 준다(거절 길이 아니다) — 꺼짐은 스위치 읽기로만 들어온다.
        let harness = GamesHarness(label: "switch-card-line")
        configureMiniGame(harness, startRound: #"{"status":"ok","token":"t-1"}"#)
        await harness.signIn()
        harness.hub.openScreen(.timingBar)
        #expect(await baseWaitUntil { harness.server.requests("minigame_start_round").count == 1 })
        #expect(!harness.games.isSwitchedOff(.timingBar))
        // 앞으로 오기(60초 스로틀 지남) — 서버가 타이밍 바를 껐다.
        harness.server.setDefault("game_switches", json: Self.body(["timing_bar"]))
        harness.clock.advance(61)
        harness.games.appDidBecomeActive()
        #expect(await baseWaitUntil { harness.games.isSwitchedOff(.timingBar) }, "앞으로 와서 읽은 꺼짐이 화면 깃발에 안 들어왔다")
        let controller = try #require(harness.hub.controller)
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.startAction, newRoundsOff: harness.games.isSwitchedOff(.timingBar)).text == GameSwitchText.off)
        #expect(!controller.newRoundsAllowed())
        #expect(harness.hub.submitNotice == nil, "거절이 아닌데 머리 줄에 빨간 안내가 섰다")
        #expect(harness.server.requests("minigame_start_round").count == 1, "꺼짐을 알리려고 판 시작을 또 불렀다")
        // 당겨서 새로고침(force) — 다시 켜졌다 → 원래 '화면을 탭해서 시작'.
        await serve(harness, off: [])
        #expect(!harness.games.isSwitchedOff(.timingBar))
        #expect(GamesSwitchRules.cardActionLine(GamesMiniGameText.startAction, newRoundsOff: harness.games.isSwitchedOff(.timingBar)) == (GamesMiniGameText.startAction, true))
        #expect(controller.newRoundsAllowed())
        // 당겨서 다시 끔 — 같은 줄로.
        await serve(harness, off: ["timing_bar"])
        #expect(harness.games.isSwitchedOff(.timingBar) && harness.hub.submitNotice == nil)
        await harness.tearDown()
    }

    @Test("게임 탭 아래 한 줄 v2 — 검은 알약 대신 공용 토스트(C21 과 같은 AingToast · 모드별 유리 바탕 · label 글) · 자리 · 3초 그대로")
    func hubNoticeUsesSharedToast() throws {
        let overlay = try GamesChessSpectateTests.block(of: "struct GamesDuelInviteNoticeOverlay: ViewModifier",
                                                        in: try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesDuelInviteProbe.swift"))
            .filter { !$0.isWhitespace }
        #expect(overlay.contains("AingToast(text).padding(.horizontal,MobileTheme.sideMargin).padding(.bottom,24)"), "자리 · 그릇이 바뀌었다")
        #expect(!overlay.contains("Capsule(") && !overlay.contains("Color.black") && !overlay.contains(".foregroundStyle(.white)"), "검은 알약이 남았다")
        #expect(overlay.contains("Task.sleep(for:.seconds(GamesDuelInviteRules.noticeSeconds))"))
        #expect(GamesDuelInviteRules.noticeSeconds == 3)
        // 모드별 색은 공용 토스트가 쥔다(C21 확성기 결과 한 줄과 같은 뷰) — 유리 바탕(모드 따라) · 글 label.
        let toast = try GamesChessSpectateTests.block(of: "package struct AingToast: View",
                                                      in: try IntegrationContractTests.code("Sources/CheckMobileKit/Components/MobileComponents.swift"))
            .filter { !$0.isWhitespace }
        #expect(toast.contains(".foregroundStyle(MobileTheme.label)") && toast.contains(".background(FloatingGlassBackground(shape:shape))"))
    }

    // MARK: - 6. 저장값

    @Test("저장값 — 읽은 값을 저장 → 새 앱 모델이 그 값으로 시작(조립 때 깃발까지) · 404 면 값 유지 · 처음이면 모두 켜짐")
    func storedValueSurvivesRelaunch() async throws {
        let harness = GamesHarness(label: "switch-store")
        // 처음: 저장값 없음 → 모두 켜짐 · 깃발 없음.
        #expect(harness.model.context.gameSwitches.off.isEmpty)
        #expect(!harness.model.chess.isSwitchedOff)
        await harness.signIn()
        await serve(harness, off: ["chess", "tank"])
        #expect(harness.storage.defaults.stringArray(forKey: GameSwitchStore.defaultsKey) == ["chess", "tank"], "저장을 안 했다")

        // 같은 저장소로 새 앱(다시 켬) — 읽기 전에 이미 꺼짐 · 스토어 깃발도 조립 때 섰다 · 칸도 숨는다.
        harness.server.setDefault("game_switches") { request in .missingFunction(GamesStubServer.key(request)) }
        let environment = MobileEnvironment(
            service: BaseStub.makeService(host: harness.server.host), vault: InMemoryTokenVault(), storage: harness.storage,
            appInfo: BaseStub.appInfo, clock: harness.clock.clock, installationID: "11111111-2222-4333-8444-66666666bbbb",
            realtimeTransport: nil, runsTimers: false, reloadWidgetTimelines: {})
        let relaunched = MobileAppModel(environment: environment)
        #expect(relaunched.context.gameSwitches.off == [.chess, .tank])
        #expect(relaunched.chess.isSwitchedOff, "조립 때 깃발을 안 넣었다")
        #expect(!relaunched.gomoku.isSwitchedOff)
        let tiles = relaunched.games.hubTiles.map(\.id)
        #expect(!tiles.contains("chess") && !tiles.contains("tank"), "저장값으로 그리지 않았다: \(tiles)")
        // 404(옛 서버) → 값 유지.
        await relaunched.context.gameSwitches.refresh(force: true)
        #expect(relaunched.context.gameSwitches.off == [.chess, .tank], "404 에 값을 버렸다")
        #expect(relaunched.chess.isSwitchedOff)
        await harness.tearDown()
    }

    // MARK: - 뷰(소스 계약 — `#if os(iOS)` 안이라 맥 스위트가 못 굽는다)

    @Test("뷰 — 당겨서 새로고침 force · 결과 다시 단추 숨김 · 혼자 카드 · 탱크 · 축구 연습 칸 · 회색/자물쇠 없음")
    func viewContracts() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        #expect(try code("Games/GamesTab.swift").contains("awaitstore.gameSwitches.refresh(force:true)"))
        #expect(try code("Games/GamesGomokuMatch.swift").contains("againTitle:gomoku.isSwitchedOff?nil:chrome.rematchTitle"))
        #expect(try code("Games/GamesChessMatch.swift").contains("showsPlayAgain&&!store.isSwitchedOff"))
        #expect(try code("Games/GamesChessAIViews.swift").contains("if!store.isSwitchedOff{AingButton(ChessPhoneText.robotRematch"))
        #expect(try code("Games/GamesReversiMatch.swift").contains("showsPlayAgain&&!reversi.isSwitchedOff"))
        #expect(try code("Games/GamesRummyResult.swift").contains("againTitle:rummy.isSwitchedOff?nil:GamesRummyText.playAgain"))
        let mahjong = try code("Games/GamesMahjongResult.swift")
        #expect(mahjong.contains("mahjong.isSwitchedOff?nil:GamesMahjongText.practiceAgain")
                && mahjong.contains("mahjong.isSwitchedOff?nil:GamesMahjongText.rematch"))
        let soccer = try code("Games/GamesSoccerScreen.swift")
        #expect(soccer.contains("if!duel.isSwitchedOff{practiceSection}"), "축구가 꺼져도 연습 칸이 선다")
        #expect(soccer.contains(".environment(\\.gamesNewRoundsOff,duel.isSwitchedOff)"))
        #expect(try code("Games/GamesSoccerStage.swift").contains("if!newRoundsOff{button(primary"))
        #expect(try code("Games/GamesMiniGameScreen.swift").contains(".environment(\\.gamesNewRoundsOff,store.isSwitchedOff(kind.switchKey))"))
        // v2: 혼자 카드는 '톡 해서 …' 자리에 안내 한 줄(손가락 없음 · 카드 보조 글자색 — 빨강 아님) · 탱크 카드도 단추 자리에 같은 글.
        let card = try code("Games/GamesCanvasKit.swift")
        #expect(card.contains("letline=GamesSwitchRules.cardActionLine(action,newRoundsOff:newRoundsOff)"))
        #expect(card.contains("ifline.showsTapHint{Image(systemName:\"hand.tap.fill\")"))
        #expect(card.contains(".foregroundStyle(line.showsTapHint?tint:CheckTheme.primaryText.opacity(0.78))"))
        #expect(!card.contains("if!newRoundsOff{HStack"), "꺼진 게임 카드 줄을 지우기만 한다(옛 v1)")
        #expect(!card.contains("MobileTheme.danger") && !card.contains(".red"), "카드 안내가 빨강이다")
        #expect(try code("Games/GamesTankStage.swift").contains("ifnewRoundsOff{Text(GameSwitchText.off).font(.system(size:12,weight:.semibold)).foregroundStyle(palette.subtext)"))
        #expect(!(try code("Games/GamesMiniGameHub.swift")).contains("submitNotice=GameSwitchText.off"), "game_off 에 머리 빨간 줄이 남았다")
        #expect(try code("Games/GamesTankStage.swift").contains("(newRoundsOff?[]:rects)"))
        // 꺼진 칸은 통째로 숨긴다 — 스위치 판정 파일에 자물쇠 · 회색 · '쉬는 중' 칸 글이 없다.
        let rules = try code("Games/GamesSwitch.swift") + (try code("Games/GamesHubTiles.swift"))
        #expect(!rules.contains("lock.fill") && !rules.contains("opacity("), "꺼진 칸을 잠금 · 회색으로 그린다")
    }

    // MARK: - 데모 캡처 고리(DEBUG · 데모만 — 결재용 화면 찍기)

    @Test("데모 — 서버가 N초 뒤 끈 흉내(그 전엔 모두 켜짐) · 꺼진 혼자 게임 판 시작은 game_off · 링크 인자는 바깥 링크와 같은 문으로")
    func demoSwitchFlipAndLink() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let args = ["-AingCheckDemo", "YES", "-AingCheckDemoGameSwitchesOff", "gomoku,tetris_duel,timing_bar", "-AingCheckDemoGameSwitchesOffAfter", "4"]
        let switches = try #require(MobileDemoGameSwitches(arguments: args, launchedAt: start))
        func request(_ rpc: String, _ body: String = "{}") -> MobileStubRequest {
            MobileStubRequest(method: "POST", host: MobileDemo.host, path: "/rest/v1/rpc/\(rpc)", query: "", headers: [:], bodyText: body)
        }
        func text(_ response: MobileStubResponse?) -> String? { response.map { String(decoding: $0.body, as: UTF8.self) } }
        let before = start.addingTimeInterval(3.9), after = start.addingTimeInterval(4)
        // 끄기 전: 모두 켜짐 · 판 시작은 픽스처 길.
        #expect(text(switches.reply(to: request("game_switches"), now: before))?.contains(#""off":[]"#) == true)
        #expect(switches.reply(to: request("minigame_start_round", #"{"p_game":"timing_bar"}"#), now: before) == nil)
        // 끈 뒤: 세 키 꺼짐 · 타이밍 바 판 시작은 game_off · 켜진 플래피 · 다른 요청은 픽스처 길.
        #expect(text(switches.reply(to: request("game_switches"), now: after))?.contains(#""off":["gomoku","tetris_duel","timing_bar"]"#) == true)
        #expect(text(switches.reply(to: request("minigame_start_round", #"{"p_game":"timing_bar"}"#), now: after)) == #"{"status":"game_off"}"#)
        #expect(switches.reply(to: request("minigame_start_round", #"{"p_game":"flappy"}"#), now: after) == nil)
        #expect(switches.reply(to: request("tetris_lobby"), now: after) == nil)
        // 초가 없으면 처음부터 꺼짐(옛 인자 뜻 그대로) · 끈 키 인자가 없으면 흉내 없음(404 = 모두 켜짐).
        let fromStart = try #require(MobileDemoGameSwitches(arguments: Array(args.dropLast(2)), launchedAt: start))
        #expect(text(fromStart.reply(to: request("game_switches"), now: start))?.contains(#""off":["gomoku","#) == true)
        #expect(MobileDemoGameSwitches(arguments: ["-AingCheckDemo", "YES", "-AingCheckDemoGameSwitchesOffAfter", "4"], launchedAt: start) == nil)
        // 링크 인자(초가 없으면 4초 · 틀린 링크는 버림).
        let link = try #require(MobileDemo.openLink(arguments: ["-AingCheckDemoOpenLink", "aingcheck://gomoku/lobby", "-AingCheckDemoOpenLinkAfter", "12.5"]))
        #expect(link.url.absoluteString == "aingcheck://gomoku/lobby" && link.after == 12.5)
        #expect(MobileDemo.openLink(arguments: ["-AingCheckDemoOpenLink", "aingcheck://games/timing"])?.after == 4)
        #expect(MobileDemo.openLink(arguments: ["-AingCheckDemoOpenLink", "gomoku"]) == nil)
        // 다시 읽기 인자(당겨서 새로고침과 같은 문 — 거절이 아닌 길 캡처용).
        #expect(MobileDemo.gameSwitchesReadAfter(arguments: ["-AingCheckDemoGameSwitchesReadAfter", "12"]) == 12)
        #expect(MobileDemo.gameSwitchesReadAfter(arguments: ["-AingCheckDemo", "YES"]) == nil)
        // 고리는 `#if DEBUG` 안 · 데모만 · `onOpenURL` 과 같은 문(`handleOpenURL`)으로 넘긴다(화면 글을 흉내 내지 않는다).
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift").filter { !$0.isWhitespace }
        let hook = try #require(model.range(of: "ifcontext.isDemo,letlink=MobileDemo.openLink(arguments:ProcessInfo.processInfo.arguments)"))
        // 고리 앞까지 조건부 컴파일 줄을 쌓아(겹친 `#if DEBUG` 도 있다) 고리 자리에 `#if DEBUG` 가 열려 있는지 본다.
        var open: [Bool] = []
        var rest = model[..<hook.lowerBound]
        while let mark = rest.range(of: "#") {
            let tail = rest[mark.lowerBound...]
            if tail.hasPrefix("#endif") { _ = open.popLast() }
            else if tail.hasPrefix("#else") { if !open.isEmpty { open[open.count - 1] = false } }
            else if tail.hasPrefix("#if") { open.append(tail.hasPrefix("#ifDEBUG")) }
            rest = rest[mark.upperBound...]
        }
        #expect(open.contains(true), "링크 고리가 DEBUG 밖이다")
        let read = try #require(model.range(of: "ifcontext.isDemo,letafter=MobileDemo.gameSwitchesReadAfter(arguments:ProcessInfo.processInfo.arguments)"))
        #expect(read.lowerBound > hook.lowerBound && model[read.upperBound...].contains("awaitswitches.refresh(force:true)"))
        #expect(model[read.upperBound...].range(of: "#endif").map { $0.lowerBound < (model[read.upperBound...].range(of: "#ifDEBUG")?.lowerBound ?? model.endIndex) } == true,
                "다시 읽기 고리가 DEBUG 밖이다")
        #expect(model[hook.upperBound...].hasPrefix("{Task{@MainActor[weakself]intry?awaitTask.sleep(for:.seconds(link.after))self?.handleOpenURL(link.url)}}"))
    }
}
