import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기(GGL v2 · 12-11) — 대표 #d_7cormrLxxfAD "막은 그룹 사람끼리만 못 하게" · #d_HrSigZXx2cNw〕 아이폰 입구 · 조립.
/// 계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6. 막힘은 상대와의 쌍 판정이라 서버만 안다 —
/// 앱은 입구(게임 탭 카드 · 미니게임 · 링크 · 혼자 판 · 컴퓨터 상대 · 연습 · 미션)를 **잠그지 않고**, 서버 거절 글에 그룹 이름만 붙인다.
/// 공용 코어(한 값 · 글자 · 거절 어휘)는 `GroupGameBlocksCoreTests` 가 잰다 — 여기는 아이폰이 **무엇을 더는 막지 않는지**와 고리 조립이다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 v2: 세션 한 값 · 입구는 열림 · 링크 · 혼자 판 · 컴퓨터 상대 · 미션 · 거절 고리", .serialized)
struct V1025GameBlocksPhoneTests {
    static func boot(switchOn: Bool) -> String {
        let field = switchOn ? #","team_game_blocks":true"# : ""
        return """
        {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """
    }

    static func decodeBoot(switchOn: Bool) -> AppBootstrap {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(AppBootstrap.self, from: Data(boot(switchOn: switchOn).utf8))
    }

    /// 내 그룹 하나(주말 스터디)가 `keys` 를 막았다(v2 — `teams[].game_blocks` 만 · v1 의 막힘 합계 칸은 없다).
    static func teamMine(_ keys: [String]) -> String {
        let list = keys.map { "\"\($0)\"" }.joined(separator: ",")
        return """
        {"status":"ok","mode":"group","teams":[{"team_id":"g-w","name":"주말 스터디","role":"owner","member_count":6,"game_blocks":[\(list)]}],
         "requests_out":[]}
        """
    }

    /// 서버가 `game_blocked` 로 거절했을 때 고리가 붙이는 글(그 키를 막은 내 그룹이 하나 — 이름이 '그룹'으로 끝나지 않으면 " 그룹"을 붙인다).
    static let reason = "주말 스터디 그룹 사람끼리는 할 수 없는 게임이에요"

    /// 로그인 → 부트 · 내 그룹을 한 번씩 읽어 둔 하네스(그룹 연결은 멈춘다 — 이 시험은 세션 값만 쓴다).
    private static func launched(switchOn: Bool = true, blocked: [String]) async -> PushHarness {
        let harness = PushHarness(label: "ggl-phone")
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(Self.boot(switchOn: switchOn))
            $0["team_mine"] = .json(Self.teamMine(blocked))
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

    // MARK: 세션 한 값

    @Test("세션 한 값 — 켜짐 = 내 그룹 줄의 game_blocks(그룹 이름 · 키) · 꺼짐(스위치 없음)이면 칸이 와도 없음 · 로그아웃이면 없음")
    func sessionValue() async {
        let on = await Self.launched(blocked: ["chess", "gomoku"])
        defer { on.tearDown() }
        #expect(on.model.session.gameBlocks.groups == [GameBlocks.Group(name: "주말 스터디", keys: ["chess", "gomoku"])])
        #expect(on.model.session.gameBlocks.pairReason("chess") == Self.reason)
        #expect(on.model.session.gameBlocks.blockingGroupNames("tetris").isEmpty, "막지 않은 게임에 그룹 이름이 붙었다")
        await on.model.session.signOut()
        #expect(on.model.session.gameBlocks == .none, "앞 계정의 막힘이 남았다")

        let off = await Self.launched(switchOn: false, blocked: ["chess"])
        defer { off.tearDown() }
        #expect(off.model.session.groupList?.groups.first?.gameBlocks?.keys == ["chess"], "기준선: 칸은 읽었다")
        #expect(off.model.session.gameBlocks == .none, "스위치가 꺼졌는데 막힘 값이 섰다")
    }

    // MARK: 게임 탭 입구 — v2 는 잠그지 않는다

    @Test("게임 탭 칸 — 내 그룹이 모든 게임을 막아도 대결 · 미니게임 칸은 열림(자물쇠 · 잠김 딱지 · 까닭 없음)")
    func hubTilesStayOpen() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        #expect(h.model.session.gameBlocks.any, "전제: 막힘 값이 섰다")
        let tiles = h.model.games.hubTiles
        #expect(!tiles.isEmpty, "전제: 칸이 섰다")
        for tile in tiles {
            #expect(tile.state.opens, "\(tile.id) 칸이 닫혔다")
            #expect(!tile.state.dimmed, "\(tile.id) 칸이 흐려졌다")
            #expect(tile.refusal == nil, "\(tile.id) 칸에 까닭이 섰다: \(tile.refusal ?? "")")
        }
    }

    @Test("링크 · 알림 — 모든 게임을 막아도 오목 · 대결 초대 · 미니게임 링크는 그 화면을 연다(수락은 서버가 거절한다)")
    func routes() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.routeStep(for: .gomokuLobby) == .push(.gomoku))
        #expect(games.routeStep(for: .duelInvite(game: .chess, matchID: "m1")) == .push(.chess))
        #expect(games.routeStep(for: .miniGame(.flappy)) == .push(.miniGame(.flappy)))
        #expect(games.routeStep(for: .miniGame(.timing)) == .push(.miniGame(.timingBar)))
        #expect(GamesStore.duelInviteStep(.reversi, blockedBy: nil) == .push(.reversi))
        #expect(GamesStore.duelInviteStep(.reversi, blockedBy: .chess) == .popToRoot, "기준선: 다른 판 바쁨은 그대로 막는다")
    }

    @Test("게임 탭 열기 — v2 는 막힘을 미리 읽지 않는다(team_mine 다시 읽기는 서버 거절 때만)")
    func hubDoesNotRereadTeamMine() async {
        let h = await Self.launched(blocked: ["chess"])
        defer { h.tearDown() }
        let before = Self.count(h, "team_mine")
        h.model.games.hubDidAppear()
        await h.model.session.pendingProfileRefresh?.value
        await baseYield(turns: 20)
        #expect(Self.count(h, "team_mine") == before, "게임 탭을 열 때 막힘을 다시 읽었다")
    }

    // MARK: 거절 고리(조립)

    @Test("거절 고리 — 대결 스토어 아홉에 같은 고리 · game_blocked 글 → 그룹 이름 붙은 까닭 + team_mine 다시 읽기")
    func refusalHookAssembly() async {
        let h = await Self.launched(blocked: ["chess"])
        defer { h.tearDown() }
        let m = h.model
        let hooks: [GameBlockHook?] = [m.gomoku.gameBlockHook, m.chess.gameBlockHook, m.tetris.gameBlockHook, m.rummy.gameBlockHook,
                                       m.reversi.gameBlockHook, m.crossyDuel.gameBlockHook, m.alkkagi.gameBlockHook,
                                       m.mahjong.gameBlockHook, m.context.duelRooms.gameBlockHook]
        #expect(hooks.allSatisfy { $0 != nil }, "고리가 빠진 스토어가 있다")
        #expect(Set(hooks.compactMap { $0.map(ObjectIdentifier.init) }).count == 1, "고리가 하나가 아니다")
        let before = Self.count(h, "team_mine")
        m.chess.setNotice(GameBlockText.blockedFallback)
        #expect(m.chess.notice == Self.reason)
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "거절 뒤 그룹 목록을 다시 읽지 않았다")
        m.chess.setNotice("상대가 다른 대국 중이에요")
        #expect(m.chess.notice == "상대가 다른 대국 중이에요", "다른 글을 바꿨다")
        // 그 키를 막은 내 그룹을 아직 모르면(그사이 막음 — 다시 읽기 전) 이름 없는 글.
        m.gomoku.setNotice(GameBlockText.blockedFallback)
        #expect(m.gomoku.notice == GameBlockText.blockedFallback)
    }

    // MARK: 혼자 판(판 표) — 막지 않는다

    @Test("혼자 판 — 내 그룹이 모든 게임을 막아도 판 표를 묻고 · 판 표 없이 끝난 판은 인편으로 적는다(그룹 까닭 없음)")
    func miniGameTokens() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .flappy)
        #expect(await baseWaitUntil { Self.count(h, "minigame_start_round") == 1 }, "막힘 때문에 판 표를 묻지 않았다")
        h.rpc.mutate { $0["minigame_start_round"] = .json(#"{"status":"error"}"#) }
        hub.recordScore(kind: .tetris, score: 300)
        #expect(hub.pendingSubmits.contains { $0.kind == .tetris }, "판 표 없이 끝난 판을 인편에 적지 않았다")
        #expect(hub.submitNotice != Self.reason && hub.submitNotice != GameBlockText.blockedFallback, "혼자 판에 그룹 까닭을 말했다")
    }

    // MARK: 일일 미션 — 잠그지 않는다(#d_LzkrZT0yEu8U 는 v2 에서 쓸 데가 없어졌다)

    @Test("일일 미션 — 서버가 옛 blocked 칸을 실어도 줄은 잠기지 않는다 · 채운 줄은 [받기] · 받을 수에 센다")
    func dailyMissionRowsNotLocked() async throws {
        var json = MeDailyMissionViewTests.dailyJSON(met: ["daily_gomoku", "daily_chess"], claimed: ["daily_flappy"])
        json = json.replacingOccurrences(of: #""key":"daily_gomoku""#, with: #""key":"daily_gomoku","blocked":true"#)
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        #expect(section.claimableCount == 2 && section.claimableRuby == 10, "옛 blocked 칸 때문에 받을 수에서 뺐다")
        let gomoku = try #require(section.rows.first { $0.key == "daily_gomoku" })
        let row = MeDailyMissionRowContent.make(mission: gomoku)
        #expect(row.claimAmount == 5 && row.icon != "lock.fill", "옛 blocked 칸으로 줄을 잠갔다")
    }

    // MARK: 컴퓨터 상대 · 연습 — 막지 않는다

    @Test("컴퓨터 상대 · 연습 — 내 그룹이 모든 게임을 막아도 오목 · 체스 · 뒤집기 컴퓨터 상대와 마작 연습이 선다")
    func localGamesOpen() async {
        let h = await Self.launched(blocked: [GameBlockKey.all])
        defer { h.tearDown() }
        let m = h.model
        m.gomoku.startAIMatch(humanColor: .black)
        #expect(m.gomoku.isAIMatch, "오목 컴퓨터 상대를 막았다")
        m.chess.startAIMatch(humanColor: .white)
        #expect(m.chess.isAIMatch, "체스 컴퓨터 상대를 막았다")
        m.reversi.startAIMatch(humanColor: .black)
        #expect(m.reversi.isAIMatch, "뒤집기 컴퓨터 상대를 막았다")
        m.mahjong.startPractice(format: .tonpuu, timed: false)
        #expect(m.mahjong.practice != nil, "마작 연습을 막았다")
    }
}
