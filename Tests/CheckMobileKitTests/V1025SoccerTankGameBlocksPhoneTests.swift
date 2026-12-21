@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 박치기 축구 · 아잉 탱크 — 결재 #d_ln8ChyZNC6hy · v2(12-11 · #d_7cormrLxxfAD · #d_HrSigZXx2cNw)〕
/// v2 는 같은 그룹 사람끼리 1:1 · 대기방만 막는다 — 탱크(혼자뿐)는 고를 수 없는 키, 축구 연습(컴퓨터 상대) · 입구 · 링크 · 판 표는 잠그지 않는다.
/// 서버 거절 글에 그룹 이름만 붙인다(계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6).
/// 공용 코어 두 게임 몫(어휘 · 고리 · 맨 뒤 · 받은 신청 까닭 · 기권 단추)은 `GroupGameBlocksSoccerTankCoreTests` 가 잰다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 v2 × 박치기 축구 · 탱크: 입구 열림 · 연습 열림 · 고리 · 대기방 · 혼자 판 · 로비 줄 · 기권", .serialized)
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

    @Test("입구 — 내 그룹이 모든 게임을 막아도 탱크 타일 · 1:1 축구 칸 · 축구 연습 · 링크 games/tank 는 열림 · 탱크는 고를 수 없는 키")
    func entrancesStayOpen() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(h.model.session.gameBlocks.any, "전제: 막힘 값이 섰다")
        for id in ["tank", "bump_soccer"] {
            if let tile = games.hubTiles.first(where: { $0.id == id }) {
                #expect(tile.state.opens && tile.refusal == nil, "\(id) 칸을 잠갔다")
            }
        }
        // 〔12-12 내림〕 내린 동안은 링크가 첫 화면에 선다(그룹 막힘과 무관 — `GamesTakedown`).
        #expect(games.routeStep(for: .miniGame(.tank)) == (GamesTakedown.hidesSolo(.tank) ? .popToRoot : .push(.miniGame(.tank))),
                "탱크 링크를 막았다")
        games.soccerPractice.start(.easy)
        #expect(games.soccerPractice.isActive, "축구 연습(컴퓨터 상대)을 막았다")
        // 〔12-18〕 아잉 탱크는 1:1 이 되어 그룹이 막는 게임이다(키 `tank` — 맥 · 서버와 같은 글자).
        #expect(GameBlockKey.name(MiniGameKind.tank.rawValue) == "아잉 탱크", "탱크 1:1 이 설정 칸에 없다")
        #expect(GameBlockKey.name(GameBlockKey.bumpSoccer) == "박치기 축구")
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
        // v2 서버는 target_game_blocked 를 보내지 않는다 — 와도 같은 쌍 판정 글.
        h.rpc.mutate { $0["bump_soccer_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        await m.bumpSoccer.challenge(userID: "0000000b-0000-4000-8000-00000000000b")
        #expect(m.bumpSoccer.notice == Self.reason)
    }

    @Test("대기방 축구 — 참가가 game_blocked(같은 그룹 사람끼리)면 그룹 이름 까닭 · 옛 room_gone + game_blocked 도 같은 고리")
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

    @Test("혼자 판 탱크 — 내 그룹이 모든 게임을 막아도 탱크 판 표를 묻고 · 시작 카드에 막힘이 없다")
    func tankRoundTokens() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .tank)
        #expect(await baseWaitUntil { Self.count(h, "minigame_start_round") == 1 }, "막힘 때문에 탱크 판 표를 묻지 않았다")
        let start = GamesTankStart(checkpoint: hub.tankCheckpoint, best: hub.best(for: .tank))
        #expect(start.checkpoint == hub.tankCheckpoint, "기준선: 시작 카드 값")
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

    @Test("화면 소스 — 축구 칸 · 로비 줄 · 받은 신청 · 연습(잠금 없음) · 기권 단추 · 탱크 시작 카드(막힘 없음)(iOS 층은 맥 스위트가 못 그린다)")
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
        #expect(tab.contains("case.bumpSoccer:") && hub.contains("duelTile(e,.bumpSoccer,.bumpSoccer,block:nil,"))
        #expect(!hub.contains("duelGroupLock") && !hub.contains("miniGameGroupLock"), "v1 의 칸 자물쇠가 남았다")
        let screen = try source("Sources/CheckMobileKit/Games/GamesSoccerScreen.swift")
        #expect(screen.contains("blockReason:duel.inviteBlockReason(row.matchId)"), "받은 신청 카드가 막힘 까닭을 안 읽는다")
        #expect(screen.contains("GamesSoccerUserLine(user:user"), "로비 줄이 공용 한 줄을 안 쓴다")
        #expect(screen.contains("letenabled=user.canBeChallenged") && screen.contains(".disabled(!enabled)"))
        #expect(!screen.contains("practiceLockReason") && !screen.contains(".disabled(lock!=nil)"), "v1 의 연습 잠금이 남았다")
        #expect(screen.contains("ifduel.canResign{"), "기권 단추가 코어 canResign 으로 서지 않는다")
        let app = try source("Sources/CheckMobileKit/App/MobileAppModel.swift")
        #expect(app.contains("bumpSoccer.gameBlockHook=blockHook"), "축구 스토어 고리 조립이 빠졌다")
        let tank = try source("Sources/CheckMobileKit/Games/GamesTankHub.swift")
        #expect(!tank.contains("groupBlockReason") && !tank.contains("miniGameBlockedGames") && !tank.contains("blocked:"), "탱크에 v1 그룹 잠금이 남았다")
        let canvas = try source("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(canvas.contains("checkpoint:hub.tankCheckpoint,blockReason:nil,"), "탱크 시작 카드에 막힘 까닭이 섰다")
    }
}
