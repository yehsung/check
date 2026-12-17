@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 언덕 드라이브 — 결재 #d_kYCWMB54nmSW · v2(12-11 · #d_7cormrLxxfAD · #d_HrSigZXx2cNw)〕
/// v2 는 같은 그룹 사람끼리 1:1 만 막는다 — 언덕 혼자 판 · 1:1 입구 · 링크 · 판 표 · 미션은 잠그지 않고, 서버 거절 글에 그룹 이름만 붙인다.
/// 계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6. 공용 코어 언덕 몫(어휘 · 고리 · 맨 뒤 · 받은 신청 까닭)은 `GroupGameBlocksHillCoreTests`.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 v2 × 언덕 드라이브: 입구 열림 · 고리 · 혼자 판 · 로비 줄 · 화면 소스", .serialized)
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

    @Test("입구 — 내 그룹이 언덕을 막아도 혼자 판 타일 · 1:1 칸 · 링크 games/hill 은 열림")
    func entrancesStayOpen() async {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let games = h.model.games
        #expect(h.model.session.gameBlocks.any, "전제: 막힘 값이 섰다")
        for id in ["hill", "hill.duel"] {
            if let tile = games.hubTiles.first(where: { $0.id == id }) {
                #expect(tile.state.opens && tile.refusal == nil, "\(id) 칸을 잠갔다")
            }
        }
        // 〔12-12 내림〕 내린 동안은 링크가 첫 화면에 선다(그룹 막힘과 무관 — `GamesTakedown`).
        #expect(games.routeStep(for: .miniGame(.hill)) == (GamesTakedown.hides(GameBlockKey.hill) ? .popToRoot : .push(.miniGame(.hill))),
                "언덕 링크를 막았다")
    }

    @Test("고리 조립 — 언덕 1:1 스토어도 같은 고리 · 신청 거절 game_blocked → 그룹 이름 붙은 까닭 + team_mine 다시 읽기")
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
        #expect(Self.count(h, "team_mine") == before + 1, "거절 뒤 그룹 목록을 다시 읽지 않았다")
        // v2 서버는 target_game_blocked 를 보내지 않는다 — 와도 같은 쌍 판정 글.
        h.rpc.mutate { $0["hill_duel_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        await m.hillDuel.challenge(userID: hdpPeer)
        #expect(m.hillDuel.notice == Self.reason)
    }

    @Test("혼자 판 — 내 그룹이 언덕을 막아도 언덕 판 표를 묻는다(혼자 판은 막지 않는다)")
    func soloRoundTokens() async {
        let h = await Self.launched(blocked: ["hill"])
        defer { h.tearDown() }
        let hub = h.model.games.miniGames
        hub.prefetchRoundToken(kind: .hill)
        #expect(await baseWaitUntil { Self.count(h, "minigame_start_round") == 1 }, "막힘 때문에 언덕 판 표를 묻지 않았다")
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

    @Test("화면 소스 — 언덕 칸 · 로비 줄 · 받은 신청 두 곳(서버가 수락을 거절한 카드만 까닭)(iOS 층은 맥 스위트가 못 그린다)")
    func screenSourceWiring() throws {
        func source(_ path: String) throws -> String {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n").map { line in
                line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line)
            }.joined(separator: "\n").filter { !$0.isWhitespace }
        }
        let tab = try source("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3): 칸은 입구 판정(다른 판 바쁨)만 본다 — v2 는 그룹 자물쇠가 없다.
        let hub = try source("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(tab.contains("case.hillDuel:") && hub.contains("returnduelTile(e,.hillDuel,.hillDuel,block:hillDuelEntryBlock,"))
        #expect(!hub.contains("duelGroupLock") && !hub.contains("miniGameGroupLock"), "v1 의 칸 자물쇠가 남았다")
        let screen = try source("Sources/CheckMobileKit/Games/GamesHillDuelScreen.swift")
        #expect(screen.components(separatedBy: "blockReason:duel.inviteBlockReason(row.matchId)").count == 3, "받은 신청 카드 두 곳")
        #expect(screen.contains("GamesHillDuelUserLine(user:user"), "로비 줄이 공용 한 줄을 안 쓴다")
        #expect(screen.contains(".disabled(!enabled)") && screen.contains("letenabled=user.canBeChallenged"))
    }
}
