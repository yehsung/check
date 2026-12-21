@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 윷놀이 · 줄다리기 — 12-08 총괄 인계 · v2(12-11 · #d_7cormrLxxfAD · #d_HrSigZXx2cNw)〕
/// v2 는 같은 그룹 사람끼리 1:1 · 방만 막는다 — 두 카드 · 연습판(컴퓨터 상대) · 미션은 잠그지 않고, 서버 거절 글에 그룹 이름만 붙인다.
/// 로비 줄 '이 게임 못 함'은 서버가 보는 사람 기준으로 준 값 그대로(계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6).
/// 공용 코어 몫(맨 뒤 정렬 · `YutPerson.canBeInvited`)은 `YutTugGameBlocksCoreTests`(checkTests)가 잰다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 v2 × 윷놀이 · 줄다리기: 입구 열림 · 연습판 열림 · 고리 · 미션 · 로비 줄", .serialized)
struct V1025YutTugGameBlocksPhoneTests {
    private static let reason = V1025GameBlocksPhoneTests.reason

    private static func launched(switchOn: Bool = true, blocked: [String]) async -> PushHarness {
        let harness = PushHarness(label: "ggl-yut-tug-phone")
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(V1025GameBlocksPhoneTests.boot(switchOn: switchOn))
            $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(blocked))
        }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await harness.model.session.refreshBootstrap()?.value
        await harness.model.session.refreshProfile()
        await baseYield(turns: 20)
        return harness
    }

    private static func count(_ harness: PushHarness, _ rpc: String) -> Int { harness.calls(rpc).count }

    @Test("입구 · 연습판 — 내 그룹이 두 게임을 막아도 두 칸은 열림 · 컴퓨터 상대 연습판이 선다")
    func entrancesAndPracticeOpen() async {
        let h = await Self.launched(blocked: ["yut", "tug"])
        defer { h.tearDown() }
        #expect(h.model.session.gameBlocks.any, "전제: 막힘 값이 섰다")
        for id in ["yut", "tug"] {
            if let tile = h.model.games.hubTiles.first(where: { $0.id == id }) {
                #expect(tile.state.opens && tile.refusal == nil, "\(id) 칸을 잠갔다")
            }
        }
        let yut = h.model.yut, tug = h.model.tug
        yut.startPractice()
        #expect(yut.practice != nil, "윷놀이 연습판(컴퓨터 상대)을 막았다")
        yut.leavePractice()
        tug.startPractice()
        #expect(tug.match?.isPractice == true, "줄다리기 연습판(컴퓨터 상대)을 막았다")
        tug.clearMatch()
    }

    @Test("고리 조립 — 두 스토어가 다른 게임과 같은 고리 · 거절 game_blocked → 그룹 이름 붙은 까닭 + team_mine 다시 읽기")
    func hookAssembly() async {
        let h = await Self.launched(blocked: ["yut", "tug"])
        defer { h.tearDown() }
        let m = h.model
        #expect(m.yut.gameBlockHook != nil && m.yut.gameBlockHook === m.gomoku.gameBlockHook, "윷놀이 스토어에 고리가 없거나 다른 고리다")
        #expect(m.tug.gameBlockHook != nil && m.tug.gameBlockHook === m.gomoku.gameBlockHook, "줄다리기 스토어에 고리가 없거나 다른 고리다")
        h.rpc.mutate { $0["tug_challenge"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        var before = Self.count(h, "team_mine")
        await m.tug.challenge(userID: "peer-1")
        #expect(m.tug.notice == Self.reason)
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "줄다리기 거절 뒤 막힘을 다시 읽지 않았다")
        // v2 서버는 target_game_blocked 를 보내지 않는다 — 와도 같은 쌍 판정 글.
        h.rpc.mutate { $0["tug_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        before = Self.count(h, "team_mine")
        await m.tug.challenge(userID: "peer-1")
        #expect(m.tug.notice == Self.reason)
        // 이 거절도 team_mine 다시 읽기를 띄운다 — 끝까지 기다린 뒤 다음 셈을 시작한다. 기다리지 않으면 이 읽기가 아래 윷놀이 셈에
        // 끼거나(+2) 윷놀이 거절이 이 읽기에 합류해(+0) 셈이 때마다 갈린다(12-17 맥 전체 시험 간헐 빨강 · 5 ≠ 4).
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "줄다리기 target_game_blocked 거절 뒤 막힘을 다시 읽지 않았다")
        h.rpc.mutate { $0["yut_create"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        before = Self.count(h, "team_mine")
        await m.yut.createRoom(isPublic: false)
        #expect(m.yut.notice == Self.reason)
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "윷놀이 거절 뒤 막힘을 다시 읽지 않았다")
    }

    @Test("일일 미션 daily_yut · daily_tug — 막힘과 상관없이 채운 줄은 받을 수 있다(v2 는 미션을 잠그지 않는다)")
    func dailyMissionsNotLocked() async throws {
        let json = MeDailyMissionViewTests.dailyJSON(met: ["daily_chess"], claimed: [])
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        let met = try #require(section.rows.first { $0.key == "daily_chess" })
        for game in ["yut", "tug", "daily_yut", "daily_tug"] {
            let mission = DailyMissionStatus.Mission(game: game, row: met.row)
            #expect(mission.isClaimable, "\(game) 줄을 받을 수 없다")
            #expect(MeDailyMissionRowContent.make(mission: mission).claimAmount == met.row.reward)
        }
    }

    @Test("로비 줄 — 막힌 사람: '이 게임 못 함'(맨 앞) · 흐림 0.55 · 신청 · 부르기 꺼짐 · 막지 않은 사람은 지금과 같다")
    func lobbyLines() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let open = try decoder.decode(TugUserRow.self, from: Data(#"{"id":"a","display_name":"구름빵","capable":true,"in_match":false,"is_working":true}"#.utf8))
        var blocked = open
        blocked.gameBlocked = true
        blocked.inMatch = true
        #expect(GamesTugPhoneText.userStatus(blocked) == "이 게임 못 함", "까닭보다 앞서야 한다(다른 로비와 같은 자리)")
        #expect(GamesTugPhoneText.userOpacity(blocked) == 0.55 && !blocked.canBeChallenged)
        #expect(GamesTugPhoneText.userStatus(open) == TugNoticeText.working && GamesTugPhoneText.userOpacity(open) == 1 && open.canBeChallenged, "기준선")

        var person = YutPerson(userId: "b", displayName: "솜사탕", capable: true)
        #expect(GamesYutPhoneText.inviteLock(person) == nil && GamesYutPhoneText.userOpacity(person) == 1 && person.canBeInvited, "기준선: [부르기] 단추")
        person.inMatch = true
        #expect(GamesYutPhoneText.inviteLock(person) == TugNoticeText.inMatch, "기준선: 대결 중")
        person.gameBlocked = true
        #expect(GamesYutPhoneText.inviteLock(person) == GameBlockText.lobbyUserBlocked, "'이 게임 못 함'이 대결 중보다 앞서야 한다")
        #expect(GamesYutPhoneText.userOpacity(person) == 0.55 && !person.canBeInvited)
    }

    @Test("화면 소스 — 두 칸(자물쇠 없음) · 줄다리기 로비 줄 흐림 · 신청 판정 · 윷놀이 부르기 줄 글 · 흐림 · 부르기 판정(iOS 층은 맥 스위트가 못 그린다)")
    func screenSourceWiring() throws {
        func source(_ path: String) throws -> String {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n").map { line in
                line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line)
            }.joined(separator: "\n").filter { !$0.isWhitespace }
        }
        let tab = try source("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3): 두 칸이 각자 입구 판정(다른 판 바쁨)만 본다 — v2 는 그룹 자물쇠가 없다.
        let hub = try source("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(tab.contains("case.yut:") && hub.contains("returnduelTile(e,.yut,.yut,block:yutEntryBlock,"), "윷놀이 칸이 빠졌다")
        #expect(tab.contains("case.tug:") && hub.contains("returnduelTile(e,.tug,.tug,block:tugEntryBlock,"), "줄다리기 칸이 빠졌다")
        #expect(!hub.contains("duelGroupLock"), "v1 의 칸 자물쇠가 남았다")
        let tug = try source("Sources/CheckMobileKit/Games/GamesTugScreen.swift")
        #expect(tug.contains(".opacity(GamesTugPhoneText.userOpacity(user))"), "줄다리기 로비 줄 흐림이 빠졌다")
        // 새 로비(12-11 #d_SsvLtxgNl7Wz): 둘째 줄은 근무 점을 그리는 `GamesYutTugStatusLine` 이 같은 판정 글을 쓴다.
        #expect(tug.contains("letenabled=user.canBeChallenged") && tug.contains("GamesYutTugStatusLine(text:GamesTugPhoneText.userStatus(user)"))
        let yut = try source("Sources/CheckMobileKit/Games/GamesYutScreen.swift")
        // 새 로비(12-11): 단추 대신 서던 한 줄 → 둘째 줄 상태 글 + 꺼진 [부르기](다른 1:1 로비와 같은 꼴). 판정은 코어 한 곳.
        #expect(yut.contains("GamesYutTugStatusLine(text:YutTugLobbyText.yutUserStatus(user)"), "윷놀이 부르기 줄이 '이 게임 못 함'을 안 쓴다")
        var blockedPerson = YutPerson(userId: "b", displayName: "막힘", inMatch: true, capable: false)
        blockedPerson.gameBlocked = true
        #expect(YutTugLobbyText.yutUserStatus(blockedPerson) == GameBlockText.lobbyUserBlocked, "'이 게임 못 함'이 맨 앞이어야 한다")
        #expect(yut.contains(".opacity(GamesYutPhoneText.userOpacity(user))"), "윷놀이 부르기 줄 흐림이 빠졌다")
        #expect(yut.contains(".disabled(!user.canBeInvited||yut.isWorking)"), "윷놀이 [부르기]가 부르기 판정을 안 읽는다")
        let model = try source("Sources/CheckMobileKit/App/MobileAppModel.swift")
        #expect(model.contains("yut.gameBlockHook=blockHook") && model.contains("tug.gameBlockHook=blockHook"))
    }
}
