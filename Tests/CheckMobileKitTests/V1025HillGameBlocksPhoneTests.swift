@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 언덕 드라이브 — 결재 #d_kYCWMB54nmSW〕 언덕을 GGL 판에 같이 싣는다.
/// 계약 CONTRACT-GGL §2 키 `hill`(혼자 판 · 1:1 같은 키) · §4 거절 · §4-3 하던 판 · §6 로비 · 순위 · §7 미션. 다른 게임과 같은 자리에서 같은 판정을 읽는지 잰다.
/// 공용 코어 언덕 몫(어휘 · 고리 · 맨 뒤 · 받은 신청 까닭)은 `GroupGameBlocksHillCoreTests` 가 잰다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 × 언덕 드라이브: 입구 · 링크 · 하던 판 · 고리 · 혼자 판 · 미션 · 순위 · 로비 줄", .serialized)
struct V1025HillGameBlocksPhoneTests {
    private static let reason = V1025GameBlocksPhoneTests.reason

    private static func launched(switchOn: Bool = true, blocked: [String]) async -> PushHarness {
        let harness = PushHarness(label: "ggl-hill-phone")
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(V1025GameBlocksPhoneTests.boot(switchOn: switchOn))
            $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(blocked))
            $0["minigame_start_round"] = .json(#"{"status":"ok","token":"tok-1"}"#)
        }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await harness.model.session.refreshBootstrap()?.value
        await harness.model.session.refreshProfile()
        await baseYield(turns: 20)
        return harness
    }

    private static func count(_ harness: PushHarness, _ rpc: String) -> Int { harness.calls(rpc).count }

    @Test("입구 — 언덕을 막으면 혼자 판 타일 · 1:1 카드에 까닭 · 링크 games/hill 은 첫 화면 · 다른 게임은 그대로")
    func entrances() async {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.hill) == Self.reason)
        #expect(games.duelGroupLock(.hillDuel) == Self.reason, "1:1 언덕도 hill 키")
        #expect(games.miniGameGroupLock(.flappy) == nil && games.duelGroupLock(.crossyDuel) == nil)
        #expect(games.routeStep(for: .miniGame(.hill)) == .popToRoot, "막힌 언덕 링크를 열었다")
        #expect(games.routeStep(for: .miniGame(.flappy)) == .push(.miniGame(.flappy)))
        #expect(GamesStore.blockKey(.hillDuel) == GameBlockKey.hill)
    }

    @Test("꺼짐 — 스위치가 없으면 칸이 와도 언덕 입구 · 링크 · 1:1 카드가 지금과 같다")
    func switchOff() async {
        let h = await Self.launched(switchOn: false, blocked: ["hill"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.hill) == nil && games.duelGroupLock(.hillDuel) == nil)
        #expect(games.routeStep(for: .miniGame(.hill)) == .push(.miniGame(.hill)))
        #expect(h.model.hillDuel.gameBlockHook?.localBlock(GameBlockKey.hill) == nil)
    }

    @Test("하던 판은 끝까지(§4-3) — 1:1 진행 판 · 열린 혼자 판 화면이면 열어 둔다 · 끝나면 자물쇠")
    func ongoingPlayStaysOpen() async throws {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let games = h.model.games
        let duel = h.model.hillDuel
        await duel.applyLobby(try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(users: false, active: hdpMatch)), users: false)
        #expect(games.hasLiveHillDuelMatch)
        #expect(games.duelGroupLock(.hillDuel) == nil, "하던 1:1 판을 잠갔다")
        await duel.applyLobby(try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(users: false)), users: false)
        #expect(games.duelGroupLock(.hillDuel) == Self.reason)
        games.miniGames.openScreen(.hill)
        #expect(games.miniGameGroupLock(.hill) == nil, "열린 혼자 판을 잠갔다")
        games.miniGames.closeScreen(.hill)
        #expect(games.miniGameGroupLock(.hill) == Self.reason)
    }

    @Test("고리 조립 — 언덕 1:1 스토어도 다른 스토어와 같은 고리 · 신청 거절 game_blocked → 이름 붙은 까닭 + team_mine 다시 읽기")
    func hookAssembly() async {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let m = h.model
        let hook = m.hillDuel.gameBlockHook
        #expect(hook != nil && hook === m.gomoku.gameBlockHook, "언덕 스토어에 고리가 없거나 다른 고리다")
        h.rpc.mutate { $0["hill_duel_challenge"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        let before = Self.count(h, "team_mine")
        await m.hillDuel.challenge(userID: hdpPeer)
        #expect(m.hillDuel.notice == Self.reason)
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "거절 뒤 막힘을 다시 읽지 않았다")
        h.rpc.mutate { $0["hill_duel_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        await m.hillDuel.challenge(userID: hdpPeer)
        #expect(m.hillDuel.notice == "상대가 이 게임을 할 수 없어요")
    }

    @Test("혼자 판 — 막힌 언덕은 판 표를 묻지 않고 판 표 없이 끝난 판은 까닭(공용 처리) · 서버 거절도 같은 길")
    func soloRoundTokens() async {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .hill)
        await baseYield(turns: 20)
        #expect(Self.count(h, "minigame_start_round") == 0, "막힌 언덕의 판 표를 물었다")
        hub.recordScore(kind: .hill, score: 420)
        #expect(hub.pendingSubmits.isEmpty, "판 표 없이 끝난 막힌 언덕 판을 인편에 적었다")
        #expect(hub.submitNotice == Self.reason)
        hub.prefetchRoundToken(kind: .flappy)
        #expect(await baseWaitUntil { Self.count(h, "minigame_start_round") == 1 }, "기준선: 막지 않은 게임은 묻는다")
    }

    @Test("혼자 판 — 앱이 모른 채 서버가 언덕 판 표를 game_blocked 로 거절 → team_mine 다시 읽기 · 인편 버림")
    func soloServerRefusal() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        h.rpc.mutate {
            $0["minigame_start_round"] = .json(#"{"status":"game_blocked"}"#)
            $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["hill"]))
        }
        let hub = h.model.games.miniGames
        let before = Self.count(h, "team_mine")
        hub.recordScore(kind: .hill, score: 420)
        #expect(await baseWaitUntil { hub.pendingSubmits.isEmpty && Self.count(h, "team_mine") > before })
        await h.model.session.pendingProfileRefresh?.value
        #expect(h.model.session.gameBlocks.isBlocked("hill"))
        #expect(h.model.games.miniGameGroupLock(.hill) == Self.reason)
    }

    @Test("일일 미션 daily_hill — 막힌 줄은 받을 수에서 빠지고 까닭은 내 그룹 이름(공용 미션 처리)")
    func dailyHillMission() async throws {
        let json = MeDailyMissionViewTests.dailyJSON(met: ["daily_chess"], claimed: [])
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        let met = try #require(section.rows.first { $0.key == "daily_chess" })
        let open = DailyMissionStatus.Mission(game: "hill", row: met.row, blocked: false)
        let locked = DailyMissionStatus.Mission(game: "hill", row: met.row, blocked: true)
        #expect(open.isClaimable, "기준선: 막지 않은 언덕 줄은 받을 수 있다")
        #expect(!locked.isClaimable, "막힌 언덕 줄에 [받기]가 선다")
        #expect(MeDailyMissionRowContent.make(mission: locked, blockReason: Self.reason).claimAmount == nil)
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        #expect(h.model.me.dailyMissionBlockReason(locked) == Self.reason)
        #expect(h.model.me.dailyMissionBlockReason(DailyMissionStatus.Mission(game: "daily_hill", row: met.row, blocked: true)) == Self.reason,
                "daily_ 앞이 붙은 이름도 hill 키")
    }

    @Test("순위 — 고른 그룹이 언덕을 막으면 미니게임 메뉴에서 언덕만 뺀다 · 전체 칩은 그대로")
    func rankingMenuHidesHill() async throws {
        let (h, groups) = try await V1025GroupGameBlocksSettingsTests.launched()
        defer { h.tearDown() }
        h.rpc.mutate { $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["hill"])) }
        await h.model.session.refreshProfile()
        let rankings = h.model.rankings
        groups.selectRankingGroup("g-w")
        #expect(rankings.miniGameHiddenKinds == [.hill])
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases.filter { $0 != .hill })
        groups.selectRankingAll()
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases, "전체 칩은 숨기지 않는다")
    }

    @Test("로비 줄 — 막힌 사람: '이 게임 못 함'(맨 앞) · 흐림 0.55 · 신청 꺼짐 · 막지 않은 사람은 지금과 같다")
    func lobbyLine() {
        let open = HillDuelUserRow(id: "a", displayName: "구름빵", isWorking: true, inMatch: false, capable: true, focusMode: false)
        var blocked = open
        blocked.gameBlocked = true
        blocked.inMatch = true
        #expect(GamesHillDuelText.userStatus(blocked) == GameBlockText.lobbyUserBlocked, "까닭보다 앞서야 한다(1:1 길건너와 같은 자리)")
        #expect(GamesHillDuelText.userStatus(blocked) == "이 게임 못 함")
        #expect(GamesHillDuelText.userOpacity(blocked) == 0.55 && !blocked.canBeChallenged)
        #expect(GamesHillDuelText.userStatus(open) == HillDuelNoticeText.working, "기준선")
        #expect(GamesHillDuelText.userOpacity(open) == 1 && open.canBeChallenged)
    }

    @Test("화면 소스 — 언덕 카드 · 로비 줄 · 받은 신청 두 곳이 GGL 값을 읽는다(iOS 층은 맥 스위트가 못 그린다)")
    func screenSourceWiring() throws {
        func source(_ path: String) throws -> String {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n").map { line in
                line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line)
            }.joined(separator: "\n").filter { !$0.isWhitespace }
        }
        let tab = try source("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3): 칸이 입구 판정과 그룹 잠그기(`duelGroupLock(game)`)를 함께 본다.
        let hub = try source("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(tab.contains("case.hillDuel:") && hub.contains("returnduelTile(e,.hillDuel,.hillDuel,block:hillDuelEntryBlock,")
                && hub.contains("letlock=duelGroupLock(game)"), "언덕 1:1 칸 자물쇠가 빠졌다")
        let screen = try source("Sources/CheckMobileKit/Games/GamesHillDuelScreen.swift")
        #expect(screen.components(separatedBy: "blockReason:duel.inviteBlockReason(row.matchId)").count == 3, "받은 신청 카드 두 곳")
        #expect(screen.contains("GamesHillDuelUserLine(user:user"), "로비 줄이 공용 한 줄을 안 쓴다")
        #expect(screen.contains(".disabled(!enabled)") && screen.contains("letenabled=user.canBeChallenged"))
    }
}
