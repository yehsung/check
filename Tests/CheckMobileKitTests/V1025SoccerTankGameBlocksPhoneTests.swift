@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 박치기 축구 · 아잉 탱크 — 결재 #d_ln8ChyZNC6hy "언덕처럼 세 판에 같이 싣기"〕
/// 계약 CONTRACT-GGL §2 키 `bump_soccer` · `tank` · §4 거절 · §4-3 하던 판 · §6 로비 · 순위 · §7 미션. 임시 자리(GroupGameBlock ·
/// miniGameBlockedGames)를 걷고 다른 게임과 같은 자리에서 **세션 한 값**(`MobileSessionStore.gameBlocks`)을 읽는지 잰다.
/// 공용 코어 두 게임 몫(어휘 · 고리 · 맨 뒤 · 받은 신청 까닭 · 기권 단추)은 `GroupGameBlocksSoccerTankCoreTests` 가 잰다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 × 박치기 축구 · 탱크: 입구 · 링크 · 하던 판 · 고리 · 혼자 판 · 미션 · 순위 · 로비 줄 · 대기방 · 기권", .serialized)
struct V1025SoccerTankGameBlocksPhoneTests {
    private static let reason = V1025GameBlocksPhoneTests.reason

    private static func launched(switchOn: Bool = true, blocked: [String]) async -> PushHarness {
        let harness = PushHarness(label: "ggl-soccer-tank-phone")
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

    @Test("입구 — 두 게임을 막으면 탱크 타일 · 1:1 축구 카드 · 축구 연습에 까닭 · 링크 games/tank 는 첫 화면 · 다른 게임은 그대로")
    func entrances() async {
        let h = await Self.launched(blocked: ["bump_soccer", "tank"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.tank) == Self.reason)
        #expect(games.miniGames.tankBlockReason == Self.reason, "탱크 시작 카드가 세션 값을 안 읽는다")
        #expect(games.duelGroupLock(.bumpSoccer) == Self.reason)
        #expect(h.model.bumpSoccer.practiceLockReason == Self.reason, "축구 연습 입구가 세션 값을 안 읽는다")
        games.soccerPractice.start(.normal)
        #expect(games.soccerPractice.run == nil, "막힌 축구 연습이 섰다")
        #expect(games.miniGameGroupLock(.hill) == nil && games.duelGroupLock(.hillDuel) == nil && games.miniGameGroupLock(.flappy) == nil)
        #expect(games.routeStep(for: .miniGame(.tank)) == .popToRoot, "막힌 탱크 링크를 열었다")
        #expect(games.routeStep(for: .miniGame(.hill)) == .push(.miniGame(.hill)))
        #expect(GamesStore.blockKey(.bumpSoccer) == GameBlockKey.bumpSoccer)
    }

    @Test("한 게임만 — 탱크만 막으면 축구 카드 · 연습은 열림 · 축구만 막으면 탱크는 열림")
    func oneGameOnly() async {
        let h = await Self.launched(blocked: ["tank"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.tank) == Self.reason)
        #expect(games.duelGroupLock(.bumpSoccer) == nil && h.model.bumpSoccer.practiceLockReason == nil)
        h.rpc.mutate { $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["bump_soccer"])) }
        await h.model.session.refreshProfile()
        #expect(games.miniGameGroupLock(.tank) == nil && games.miniGames.tankBlockReason == nil)
        #expect(games.duelGroupLock(.bumpSoccer) == Self.reason)
    }

    @Test("꺼짐 — 스위치가 없으면 칸이 와도 탱크 · 축구 입구 · 링크 · 연습 · 고리가 지금과 같다")
    func switchOff() async {
        let h = await Self.launched(switchOn: false, blocked: ["bump_soccer", "tank"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.tank) == nil && games.miniGames.tankBlockReason == nil)
        #expect(games.duelGroupLock(.bumpSoccer) == nil && h.model.bumpSoccer.practiceLockReason == nil)
        #expect(games.routeStep(for: .miniGame(.tank)) == .push(.miniGame(.tank)))
        #expect(h.model.bumpSoccer.gameBlockHook?.localBlock(GameBlockKey.bumpSoccer) == nil)
        games.soccerPractice.start(.normal)
        #expect(games.soccerPractice.run != nil, "꺼짐인데 연습이 안 선다")
        games.soccerPractice.quit()
    }

    @Test("하던 판은 끝까지(§4-3) — 하던 축구 연습 · 열린 탱크 화면이면 열어 둔다 · 끝나면 자물쇠")
    func ongoingPlayStaysOpen() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        let games = h.model.games
        games.soccerPractice.start(.normal)
        #expect(games.soccerPractice.isActive)
        games.miniGames.openScreen(.tank)
        h.rpc.mutate { $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["bump_soccer", "tank"])) }
        await h.model.session.refreshProfile()
        #expect(games.duelGroupLock(.bumpSoccer) == nil, "하던 연습판이 있는데 축구 카드를 잠갔다")
        #expect(games.soccerPractice.isActive, "막힘이 하던 연습판을 끊었다")
        #expect(games.miniGameGroupLock(.tank) == nil, "열린 탱크 판을 잠갔다")
        games.soccerPractice.quit()
        games.miniGames.closeScreen(.tank)
        #expect(games.duelGroupLock(.bumpSoccer) == Self.reason)
        #expect(games.miniGameGroupLock(.tank) == Self.reason)
    }

    @Test("고리 조립 — 축구 스토어도 다른 스토어와 같은 고리 · 신청 거절 game_blocked → 이름 붙은 까닭 + team_mine 다시 읽기")
    func hookAssembly() async {
        let h = await Self.launched(blocked: ["bump_soccer"])
        defer { h.tearDown() }
        let m = h.model
        let hook = m.bumpSoccer.gameBlockHook
        #expect(hook != nil && hook === m.gomoku.gameBlockHook, "축구 스토어에 고리가 없거나 다른 고리다")
        #expect(hook === m.games.context.duelRooms.gameBlockHook, "대기방과 다른 고리다")
        h.rpc.mutate { $0["bump_soccer_challenge"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        let before = Self.count(h, "team_mine")
        await m.bumpSoccer.challenge(userID: "0000000b-0000-4000-8000-00000000000b")
        #expect(m.bumpSoccer.notice == Self.reason, "\(m.bumpSoccer.notice ?? "nil")")
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "거절 뒤 막힘을 다시 읽지 않았다")
        h.rpc.mutate { $0["bump_soccer_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        await m.bumpSoccer.challenge(userID: "0000000b-0000-4000-8000-00000000000b")
        #expect(m.bumpSoccer.notice == "상대가 이 게임을 할 수 없어요")
    }

    @Test("대기방 축구 — 참가가 room_gone + game_blocked 면 내 그룹 이름 까닭(방 줄 그대로) · 공용 game_blocked 도 같은 고리")
    func duelRoomsSoccer() async {
        let h = await Self.launched(blocked: ["bump_soccer"])
        defer { h.tearDown() }
        let rooms = h.model.games.context.duelRooms
        let room = DuelRoom(id: "r-soccer-1", game: .bumpSoccer, stake: 0, createdMs: 0)
        // 참가 뒤 스토어가 목록을 다시 읽는다 — 목록이 실패하면 그 실패 글이 까닭을 덮으니 목록은 ok 로 둔다.
        h.rpc.mutate {
            $0["duel_rooms_list"] = .json(#"{"status":"ok","rooms":[],"server_now_ms":1800000000000}"#)
            $0["duel_room_join"] = .json(#"{"status":"room_gone","reason":"game_blocked","server_now_ms":1800000000000}"#)
        }
        rooms.rooms[.bumpSoccer] = [room]
        await rooms.join(room)
        #expect(rooms.notice == Self.reason, "\(rooms.notice ?? "nil")")
        h.rpc.mutate { $0["duel_room_join"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        await rooms.join(room)
        #expect(rooms.notice == Self.reason, "\(rooms.notice ?? "nil")")
    }

    @Test("혼자 판 탱크 — 막히면 판 표를 묻지 않고 판 표 없이 끝난 판은 까닭(공용 처리) · 서버 거절 game_blocked → team_mine 다시 읽기")
    func tankRoundTokens() async {
        let h = await Self.launched(blocked: ["tank"])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .tank)
        await baseYield(turns: 20)
        #expect(Self.count(h, "minigame_start_round") == 0, "막힌 탱크의 판 표를 물었다")
        hub.recordScore(kind: .tank, score: 420)
        #expect(hub.pendingSubmits.isEmpty && hub.submitNotice == Self.reason)

        let k = await Self.launched(blocked: [])
        defer { k.tearDown() }
        k.rpc.mutate {
            $0["minigame_start_round"] = .json(#"{"status":"game_blocked"}"#)
            $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["tank"]))
        }
        let other = k.model.games.miniGames
        let before = Self.count(k, "team_mine")
        other.recordScore(kind: .tank, score: 420)
        #expect(await baseWaitUntil { other.pendingSubmits.isEmpty && Self.count(k, "team_mine") > before })
        await k.model.session.pendingProfileRefresh?.value
        #expect(k.model.games.miniGameGroupLock(.tank) == Self.reason)
    }

    @Test("일일 미션 daily_tank · daily_bump_soccer — 막힌 줄 까닭은 내 그룹 이름(공용 미션 처리)")
    func dailyMissions() async throws {
        let json = MeDailyMissionViewTests.dailyJSON(met: ["daily_chess"], claimed: [])
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        let met = try #require(section.rows.first { $0.key == "daily_chess" })
        let h = await Self.launched(blocked: ["tank", "bump_soccer"])
        defer { h.tearDown() }
        for game in ["daily_tank", "tank", "daily_bump_soccer", "bump_soccer"] {
            let locked = DailyMissionStatus.Mission(game: game, row: met.row, blocked: true)
            #expect(!locked.isClaimable)
            #expect(h.model.me.dailyMissionBlockReason(locked) == Self.reason, "\(game)")
        }
    }

    @Test("순위 — 고른 그룹이 탱크를 막으면 미니게임 메뉴에서 탱크만 뺀다 · 전체 칩은 그대로")
    func rankingMenuHidesTank() async throws {
        let (h, groups) = try await V1025GroupGameBlocksSettingsTests.launched()
        defer { h.tearDown() }
        h.rpc.mutate { $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["tank"])) }
        await h.model.session.refreshProfile()
        let rankings = h.model.rankings
        groups.selectRankingGroup("g-w")
        #expect(rankings.miniGameHiddenKinds == [.tank])
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases.filter { $0 != .tank })
        groups.selectRankingAll()
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases, "전체 칩은 숨기지 않는다")
    }

    @Test("로비 줄 — 막힌 사람: '이 게임 못 함'(맨 앞) · 흐림 0.55 · 신청 꺼짐 · 막지 않은 사람은 지금과 같다")
    func lobbyLine() {
        let open = BumpSoccerDuelUserRow(id: "a", displayName: "구름빵", isWorking: true, inMatch: false, capable: true, focusMode: false)
        var blocked = open
        blocked.gameBlocked = true
        blocked.inMatch = true
        #expect(GamesSoccerText.userStatus(blocked) == GameBlockText.lobbyUserBlocked, "까닭보다 앞서야 한다(언덕 · 1:1 길건너와 같은 자리)")
        #expect(GamesSoccerText.userOpacity(blocked) == 0.55 && !blocked.canBeChallenged)
        blocked.platform = "android"
        #expect(GamesSoccerText.userStatus(blocked) == "안드로이드 · 이 게임 못 함" || GamesSoccerText.userStatus(blocked).hasSuffix(" · 이 게임 못 함"))
        #expect(GamesSoccerText.userStatus(open) == BumpSoccerDuelText.working, "기준선")
        #expect(GamesSoccerText.userOpacity(open) == 1 && open.canBeChallenged)
    }

    @Test("기권 단추 — 다시 켠 폰이 lost_state 기권 답을 기다리는 동안 꺼짐(판 화면이 읽는 같은 스토어 값) · 기준선: 진행 판은 켜짐")
    func resignButtonFollowsCore() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        let duel = h.model.games.bumpSoccer
        duel.match = BumpSoccerDuelMatch(id: "5ccee000-0000-4000-8000-00000000b0b0")
        #expect(duel.canResign, "★ 기준선")
        duel.match?.lostStateResignSent = true
        #expect(!duel.canResign && BumpSoccerDuelText.waitingLine(duel.match) == BumpSoccerDuelText.resultChecking)
        duel.match = nil
    }

    @Test("화면 소스 — 축구 카드 · 로비 줄 · 받은 신청 · 연습 잠금 · 기권 단추가 GGL · 코어 값을 읽는다(iOS 층은 맥 스위트가 못 그린다)")
    func screenSourceWiring() throws {
        func source(_ path: String) throws -> String {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n").map { line in
                line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line)
            }.joined(separator: "\n").filter { !$0.isWhitespace }
        }
        let tab = try source("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3).
        let hub = try source("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(tab.contains("case.bumpSoccer:") && hub.contains("duelTile(e,.bumpSoccer,.bumpSoccer,block:nil,")
                && hub.contains("letlock=duelGroupLock(game)"), "축구 1:1 칸 자물쇠가 빠졌다")
        let screen = try source("Sources/CheckMobileKit/Games/GamesSoccerScreen.swift")
        #expect(screen.contains("blockReason:duel.inviteBlockReason(row.matchId)"), "받은 신청 카드가 막힘 까닭을 안 읽는다")
        #expect(screen.contains("GamesSoccerUserLine(user:user"), "로비 줄이 공용 한 줄을 안 쓴다")
        #expect(screen.contains("letenabled=user.canBeChallenged") && screen.contains(".disabled(!enabled)"))
        #expect(screen.contains("letlock=store.bumpSoccer.practiceLockReason") && screen.contains(".disabled(lock!=nil)"), "연습 시작 잠금이 빠졌다")
        #expect(screen.contains("ifduel.canResign{"), "기권 단추가 코어 canResign 으로 서지 않는다")
        let app = try source("Sources/CheckMobileKit/App/MobileAppModel.swift")
        #expect(app.contains("bumpSoccer.gameBlockHook=blockHook"), "축구 스토어 고리 조립이 빠졌다")
        let tank = try source("Sources/CheckMobileKit/Games/GamesTankHub.swift")
        #expect(tank.contains("groupBlockReason(.tank)") && !tank.contains("miniGameBlockedGames"), "탱크가 임시 칸을 읽는다")
    }
}
