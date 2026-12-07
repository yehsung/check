import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기(GGL) — 결재 #d_DwF5mRmQiwMt · #d_kB9uzStygEhX〕 아이폰 입구 · 조립.
/// 계약 `.claude/group-game-limit-1207/CONTRACT-GGL.md` · 글자와 동작은 안드로이드 판 14(`android-ggl-done.md`)와 같다.
/// 공용 코어(막힘 한 값 · 글자 · 거절 어휘)는 `GroupGameBlocksCoreTests` 가 잰다 — 여기는 그 값을 아이폰이 **어디서 읽고 무엇을 막는지**다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기: 세션 한 값 · 게임 탭 입구 · 링크 · 혼자 판 · 컴퓨터 상대 · 거절 고리", .serialized)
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

    /// 내 그룹 하나(주말 스터디)가 `keys` 를 막았다. 서버는 `all` 을 키마다 펼쳐 싣는다(§3-3).
    static func teamMine(_ keys: [String]) -> String {
        let list = keys.map { "\"\($0)\"" }.joined(separator: ",")
        let rows = keys.map { #"{"key":"\#($0)","team_ids":["g-w"],"team_names":["주말 스터디"]}"# }.joined(separator: ",")
        return """
        {"status":"ok","mode":"group","teams":[{"team_id":"g-w","name":"주말 스터디","role":"owner","member_count":6,"game_blocks":[\(list)]}],
         "requests_out":[],"blocked_games":[\(rows)]}
        """
    }

    static let reason = "주말 스터디 그룹이 막아 둔 게임이에요"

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

    @Test("세션 한 값 — 켜짐 = blocked_games · 꺼짐(스위치 없음)이면 칸이 와도 없음 · 로그아웃이면 없음")
    func sessionValue() async {
        let on = await Self.launched(blocked: ["chess", "flappy"])
        defer { on.tearDown() }
        #expect(on.model.session.gameBlocks.keys == ["chess", "flappy"])
        #expect(on.model.session.gameBlocks.reason("chess") == Self.reason)
        #expect(on.model.games.gameBlocks == on.model.session.gameBlocks, "게임 탭은 세션 값 하나를 읽는다")
        await on.model.session.signOut()
        #expect(on.model.session.gameBlocks == .none, "앞 계정의 막힘이 남았다")

        let off = await Self.launched(switchOn: false, blocked: ["chess"])
        defer { off.tearDown() }
        #expect(off.model.session.groupList?.blockedGameRows?.isEmpty == false, "기준선: 칸은 읽었다")
        #expect(off.model.session.gameBlocks == .none, "스위치가 꺼졌는데 막았다")
    }

    // MARK: 게임 탭 입구

    @Test("대결 입구 — 막힌 게임만 까닭 · 하던 판(컴퓨터 상대 오목)은 열어 둠 · 끝나면 자물쇠")
    func duelEntrances() async {
        let h = await Self.launched(blocked: ["chess", "gomoku", "mahjong"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.duelGroupLock(.chess) == Self.reason)
        #expect(games.duelGroupLock(.mahjong) == Self.reason)
        #expect(games.duelGroupLock(.tetris) == nil && games.duelGroupLock(.reversi) == nil && games.duelGroupLock(.crossyDuel) == nil)
        #expect(games.duelGroupLock(.gomoku) == Self.reason)
        // 막히기 전부터 두던 판은 끝까지(§4-3): 막힘을 잠깐 모르는 채로 컴퓨터 상대 판을 열고, 다시 막힘을 알게 한다.
        h.rpc.mutate { $0["team_mine"] = .json(Self.teamMine(["chess"])) }
        await h.model.session.refreshProfile()
        h.model.gomoku.startAIMatch(humanColor: .black)
        #expect(h.model.gomoku.isAIMatch, "기준선: 컴퓨터 상대 판이 섰다")
        h.rpc.mutate { $0["team_mine"] = .json(Self.teamMine(["chess", "gomoku"])) }
        await h.model.session.refreshProfile()
        #expect(h.model.session.gameBlocks.isBlocked("gomoku"))
        #expect(games.duelGroupLock(.gomoku) == nil, "하던 판이 있는데 입구를 잠갔다")
        #expect(games.duelGroupLock(.chess) == Self.reason, "다른 게임 자물쇠는 그대로")
    }

    @Test("미니게임 입구 — 막힌 게임 까닭 · 그 화면이 열려 있으면(하던 판) 열어 둠 · 열쇠 이름은 서버 game 값 그대로")
    func miniGameEntrances() async {
        let h = await Self.launched(blocked: ["flappy", "tetris"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.miniGameGroupLock(.flappy) == Self.reason)
        #expect(games.miniGameGroupLock(.tetris) == Self.reason, "솔로 테트리스도 tetris 키")
        #expect(games.miniGameGroupLock(.timingBar) == nil && games.miniGameGroupLock(.crossy) == nil)
        #expect(games.duelGroupLock(.tetris) == Self.reason, "1:1 테트리스도 같은 키")
        games.miniGames.openScreen(.flappy)
        #expect(games.miniGameGroupLock(.flappy) == nil, "열린 판을 잠갔다")
        games.miniGames.closeScreen(.flappy)
        #expect(games.miniGameGroupLock(.flappy) == Self.reason)
    }

    @Test("링크 · 알림 — 막힌 오목 · 대결 초대 · 미니게임은 열지 않고 첫 화면(카드가 까닭을 말한다) · 막지 않은 게임은 연다")
    func routes() async {
        let h = await Self.launched(blocked: ["gomoku", "chess", "flappy"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(games.routeStep(for: .gomokuLobby) == .popToRoot)
        #expect(games.routeStep(for: .duelInvite(game: .chess, matchID: "m1")) == .popToRoot)
        #expect(games.routeStep(for: .miniGame(.flappy)) == .popToRoot)
        #expect(games.routeStep(for: .duelInvite(game: .tetris, matchID: "m2")) == .push(.tetrisDuel))
        #expect(games.routeStep(for: .miniGame(.timing)) == .push(.miniGame(.timingBar)))
        #expect(GamesStore.duelInviteStep(.reversi, blockedBy: nil, groupLocked: true) == .popToRoot)
        #expect(GamesStore.duelInviteStep(.reversi, blockedBy: nil) == .push(.reversi))
    }

    @Test("게임 탭 열기 — 켜짐이면 team_mine 을 다시 읽는다(30초 한 번) · 꺼짐이면 안 읽는다")
    func hubRereadsTeamMine() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        let before = Self.count(h, "team_mine")
        h.model.games.refreshGameBlocksIfStale()
        await h.model.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1)
        h.model.games.refreshGameBlocksIfStale()
        await h.model.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "30초 안에 또 읽었다")
        h.clock.advance(GamesStore.gameBlocksReadSeconds)
        h.model.games.refreshGameBlocksIfStale()
        await h.model.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 2)

        let off = await Self.launched(switchOn: false, blocked: [])
        defer { off.tearDown() }
        let offBefore = Self.count(off, "team_mine")
        off.model.games.refreshGameBlocksIfStale()
        await off.model.session.pendingProfileRefresh?.value
        #expect(Self.count(off, "team_mine") == offBefore, "꺼짐인데 읽었다")
    }

    // MARK: 거절 고리(조립)

    @Test("거절 고리 — 대결 스토어 아홉에 같은 고리 · game_blocked 글 → 이름 붙은 까닭 + team_mine 다시 읽기")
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
        #expect(Self.count(h, "team_mine") == before + 1, "거절 뒤 막힘을 다시 읽지 않았다")
        m.chess.setNotice("상대가 다른 대국 중이에요")
        #expect(m.chess.notice == "상대가 다른 대국 중이에요", "다른 글을 바꿨다")
    }

    // MARK: 혼자 판(판 표)

    @Test("혼자 판 — 막힌 게임은 판 표를 묻지 않는다 · 판 표 없이 끝난 판은 인편에 안 적고 까닭 · 막지 않은 게임은 묻는다")
    func miniGameTokens() async {
        let h = await Self.launched(blocked: ["flappy"])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .flappy)
        await baseYield(turns: 20)
        #expect(Self.count(h, "minigame_start_round") == 0, "막힌 게임의 판 표를 물었다")
        hub.recordScore(kind: .flappy, score: 12)
        #expect(hub.pendingSubmits.isEmpty, "판 표 없이 끝난 막힌 판을 인편에 적었다")
        #expect(hub.submitNotice == Self.reason)
        hub.prefetchRoundToken(kind: .timingBar)
        #expect(await baseWaitUntil { Self.count(h, "minigame_start_round") == 1 }, "기준선: 막지 않은 게임은 묻는다")
    }

    @Test("혼자 판 — 앱이 막힘을 모른 채 서버가 game_blocked 로 거절 → team_mine 다시 읽기 · 판 표를 기다리던 인편 버림")
    func miniGameServerRefusal() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        h.rpc.mutate {
            $0["minigame_start_round"] = .json(#"{"status":"game_blocked"}"#)
            $0["team_mine"] = .json(Self.teamMine(["tetris"]))
        }
        let hub = h.model.games.miniGames
        let before = Self.count(h, "team_mine")
        hub.recordScore(kind: .tetris, score: 300)
        #expect(await baseWaitUntil { hub.pendingSubmits.isEmpty && Self.count(h, "team_mine") > before },
                "거절을 받고도 인편이 남았거나 막힘을 다시 읽지 않았다")
        await h.model.session.pendingProfileRefresh?.value
        #expect(h.model.session.gameBlocks.isBlocked("tetris"))
        let calls = Self.count(h, "minigame_start_round")
        hub.retryPendingSubmitIfAny()
        await baseYield(turns: 20)
        #expect(Self.count(h, "minigame_start_round") == calls, "막힘을 안 뒤에도 판 표를 두드렸다")
    }

    // MARK: 일일 미션(결재 #d_LzkrZT0yEu8U — 잠긴 채로 두고 그 루비는 못 받게)

    @Test("일일 미션 — 막힌 줄: 자물쇠 · 까닭 · 진행 그대로 · [받기] 없음 · 받을 수 · 루비 · 배지에서 뺌 · 막히기 전에 받은 줄은 '받음'")
    func dailyMissionRows() async throws {
        var json = MeDailyMissionViewTests.dailyJSON(met: ["daily_gomoku", "daily_chess"], claimed: ["daily_flappy"])
        for key in ["daily_gomoku", "daily_flappy"] {
            json = json.replacingOccurrences(of: #""key":"\#(key)""#, with: #""key":"\#(key)","blocked":true"#)
        }
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        #expect(section.claimableCount == 1 && section.claimableRuby == 5, "막힌 줄을 받을 수에 셌다")
        #expect(!section.showsClaimAll, "받을 것이 하나뿐인데 [모두 받기]")
        let gomoku = try #require(section.rows.first { $0.key == "daily_gomoku" })
        let locked = MeDailyMissionRowContent.make(mission: gomoku, blockReason: Self.reason)
        #expect(locked.icon == "lock.fill" && locked.isLocked && locked.claimAmount == nil && locked.caption == Self.reason)
        #expect(locked.progress == "1/1" && locked.rewardChip != nil && locked.claimedMark == nil && !locked.showsFailure)
        #expect(locked.accessibilityLabel.contains(Self.reason))
        #expect(MeDailyMissionRowContent.make(mission: gomoku).caption == GameBlockText.blockedFallback, "까닭을 모르면 이름 없는 글")
        let chess = try #require(section.rows.first { $0.key == "daily_chess" })
        #expect(MeDailyMissionRowContent.make(mission: chess).claimAmount == 5, "기준선: 막지 않은 줄은 [받기]")
        let flappy = try #require(section.rows.first { $0.key == "daily_flappy" })
        let claimed = MeDailyMissionRowContent.make(mission: flappy, blockReason: Self.reason)
        #expect(claimed.isClaimed && claimed.claimedMark != nil && claimed.icon != "lock.fill", "막히기 전에 받은 줄을 잠갔다")

        let h = await Self.launched(blocked: ["gomoku"])
        defer { h.tearDown() }
        #expect(h.model.me.dailyMissionBlockReason(gomoku) == Self.reason, "내 그룹 이름이 붙은 까닭")
        #expect(h.model.me.dailyMissionBlockReason(chess) == nil)
        let tetrisDuel = DailyMissionStatus.Mission(game: "tetris_duel",
                                                    row: flappy.row, blocked: true)
        #expect(h.model.me.dailyMissionBlockReason(tetrisDuel) == GameBlockText.blockedFallback, "앱이 아직 모르는 막힘은 이름 없는 글")
    }

    // MARK: 컴퓨터 상대 · 연습(서버를 안 거침 — 앱만 막는다)

    @Test("컴퓨터 상대 · 연습 — 오목 · 체스 · 뒤집기 시작과 마작 연습은 까닭 한 줄만 · 판을 열지 않는다 · 막지 않은 게임은 연다")
    func localGamesBlocked() async {
        let h = await Self.launched(blocked: ["gomoku", "chess", "reversi", "mahjong"])
        defer { h.tearDown() }
        let m = h.model
        m.gomoku.startAIMatch(humanColor: .black)
        #expect(!m.gomoku.isAIMatch && m.gomoku.notice == Self.reason)
        m.chess.startAIMatch(humanColor: .white)
        #expect(!m.chess.isAIMatch && m.chess.notice == Self.reason)
        m.reversi.startAIMatch(humanColor: .black)
        #expect(!m.reversi.isAIMatch && m.reversi.notice == Self.reason)
        m.mahjong.startPractice(format: .tonpuu, timed: false)
        #expect(m.mahjong.practice == nil && m.mahjong.notice == Self.reason)
        #expect(m.games.gameBlocks.reason(GameBlockKey.alkkagi) == nil, "기준선: 알까기는 안 막음")

        let open = await Self.launched(blocked: [])
        defer { open.tearDown() }
        open.model.gomoku.startAIMatch(humanColor: .black)
        #expect(open.model.gomoku.isAIMatch, "기준선: 막지 않으면 컴퓨터 상대가 선다")
    }
}
