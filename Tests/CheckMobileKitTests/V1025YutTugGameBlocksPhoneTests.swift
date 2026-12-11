@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 게임 잠그기 × 아잉 윷놀이 · 줄다리기 — 12-08 총괄 인계(대표 "그룹장 비그룹장이 해당 그룹내에서 플레이 가능게임 제한")〕
/// 정본: `.claude/group-game-limit-1207/android-ggl-done.md` 끝 절 '12-08 윷놀이 · 줄다리기' · '판단한 곳' 4번.
/// 계약 CONTRACT-GGL §2 키 `yut` · `tug` · §4 거절 · §4-3 하던 판 · §6-1 로비 · §7 미션. 다른 게임과 같은 자리에서 같은 판정을 읽는지 잰다.
/// 공용 코어 몫(맨 뒤 정렬 · `YutPerson.canBeInvited`)은 `YutTugGameBlocksCoreTests`(checkTests)가 잰다.
@MainActor
@Suite("1.0.25 — 그룹 게임 잠그기 × 윷놀이 · 줄다리기: 입구 · 하던 판 · 고리 · 연습판 · 미션 · 로비 줄", .serialized)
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

    @Test("입구 — 윷놀이만 막으면 윷놀이 카드에만 까닭 · 줄다리기는 그대로(두 키 따로) · 줄다리기만 막으면 반대")
    func entrances() async {
        #expect(GamesStore.blockKey(.yut) == GameBlockKey.yut && GamesStore.blockKey(.tug) == GameBlockKey.tug)
        let yutOnly = await Self.launched(blocked: ["yut"])
        #expect(yutOnly.model.games.duelGroupLock(.yut) == Self.reason)
        #expect(yutOnly.model.games.duelGroupLock(.tug) == nil, "윷놀이 막힘이 줄다리기까지 잠갔다")
        #expect(yutOnly.model.games.duelGroupLock(.gomoku) == nil)
        yutOnly.tearDown()
        let tugOnly = await Self.launched(blocked: ["tug"])
        defer { tugOnly.tearDown() }
        #expect(tugOnly.model.games.duelGroupLock(.tug) == Self.reason)
        #expect(tugOnly.model.games.duelGroupLock(.yut) == nil, "줄다리기 막힘이 윷놀이까지 잠갔다")
    }

    @Test("꺼짐 — 스위치가 없으면 칸이 와도 두 카드 · 두 연습판 고리가 지금과 같다")
    func switchOff() async {
        let h = await Self.launched(switchOn: false, blocked: ["yut", "tug"])
        defer { h.tearDown() }
        #expect(h.model.games.duelGroupLock(.yut) == nil && h.model.games.duelGroupLock(.tug) == nil)
        #expect(h.model.yut.gameBlockHook?.localBlock(GameBlockKey.yut) == nil)
        #expect(h.model.tug.gameBlockHook?.localBlock(GameBlockKey.tug) == nil)
    }

    @Test("연습판(컴퓨터 상대) — 막힌 게임은 판을 열지 않고 까닭 한 줄 · 막지 않으면 열린다(기준선)")
    func practiceBlocked() async {
        let h = await Self.launched(blocked: ["yut", "tug"])
        defer { h.tearDown() }
        let yut = h.model.yut, tug = h.model.tug
        yut.startPractice()
        #expect(yut.practice == nil && yut.notice == Self.reason, "막힌 윷놀이 연습판이 열렸다")
        tug.startPractice()
        #expect(tug.match == nil && tug.notice == Self.reason, "막힌 줄다리기 연습판이 열렸다")
        let open = await Self.launched(blocked: [])
        defer { open.tearDown() }
        open.model.yut.startPractice()
        #expect(open.model.yut.practice != nil, "기준선: 막지 않은 윷놀이 연습판이 안 열린다")
        open.model.yut.leavePractice()
        open.model.tug.startPractice()
        #expect(open.model.tug.match?.isPractice == true, "기준선: 막지 않은 줄다리기 연습판이 안 열린다")
        open.model.tug.clearMatch()
    }

    @Test("하던 판은 끝까지(§4-3) — 막히기 전에 연 연습판이 흐르면 카드를 열어 두고, 접으면 자물쇠")
    func ongoingPracticeStaysOpen() async {
        let h = await Self.launched(blocked: [])
        defer { h.tearDown() }
        let games = h.model.games
        h.model.yut.startPractice()
        h.model.tug.startPractice()
        #expect(h.model.yut.practice != nil && h.model.tug.match?.isPractice == true, "전제: 두 연습판이 열렸다")
        h.rpc.mutate { $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(["yut", "tug"])) }
        await h.model.session.refreshProfile()
        #expect(h.model.session.gameBlocks.isBlocked("yut") && h.model.session.gameBlocks.isBlocked("tug"), "전제: 막힘을 읽었다")
        #expect(games.duelGroupLock(.yut) == nil, "하던 윷놀이 연습판을 잠갔다")
        #expect(games.duelGroupLock(.tug) == nil, "하던 줄다리기 연습판을 잠갔다")
        h.model.yut.leavePractice()
        h.model.tug.clearMatch()
        #expect(games.duelGroupLock(.yut) == Self.reason && games.duelGroupLock(.tug) == Self.reason, "판을 접었는데 카드가 열려 있다")
    }

    @Test("고리 조립 — 두 스토어가 다른 게임과 같은 고리 · 거절 game_blocked → 이름 붙은 까닭 + team_mine 다시 읽기 · 상대 막힘 글")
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
        h.rpc.mutate { $0["tug_challenge"] = .json(#"{"status":"target_game_blocked","server_now_ms":1800000000000}"#) }
        await m.tug.challenge(userID: "peer-1")
        #expect(m.tug.notice == "상대가 이 게임을 할 수 없어요")
        h.rpc.mutate { $0["yut_create"] = .json(#"{"status":"game_blocked","server_now_ms":1800000000000}"#) }
        before = Self.count(h, "team_mine")
        await m.yut.createRoom(isPublic: false)
        #expect(m.yut.notice == Self.reason)
        await m.session.pendingProfileRefresh?.value
        #expect(Self.count(h, "team_mine") == before + 1, "윷놀이 거절 뒤 막힘을 다시 읽지 않았다")
    }

    @Test("일일 미션 daily_yut · daily_tug — 막힌 줄은 받을 수에서 빠지고 까닭은 내 그룹 이름(공용 미션 처리)")
    func dailyMissions() async throws {
        let json = MeDailyMissionViewTests.dailyJSON(met: ["daily_chess"], claimed: [])
        let section = try MeDailyMissionViewTests.section(MeDailyMissionViewTests.response(daily: json))
        let met = try #require(section.rows.first { $0.key == "daily_chess" })
        let h = await Self.launched(blocked: ["yut", "tug"])
        defer { h.tearDown() }
        for game in ["yut", "tug", "daily_yut", "daily_tug"] {
            let locked = DailyMissionStatus.Mission(game: game, row: met.row, blocked: true)
            #expect(!locked.isClaimable, "막힌 \(game) 줄에 [받기]가 선다")
            #expect(MeDailyMissionRowContent.make(mission: locked, blockReason: Self.reason).claimAmount == nil)
            #expect(h.model.me.dailyMissionBlockReason(locked) == Self.reason, "\(game) 줄 까닭이 내 그룹 이름이 아니다")
        }
        #expect(DailyMissionStatus.Mission(game: "yut", row: met.row, blocked: false).isClaimable, "기준선: 막지 않은 줄은 받을 수 있다")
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

    @Test("화면 소스 — 두 카드 자물쇠 · 줄다리기 로비 줄 흐림 · 신청 판정 · 윷놀이 부르기 줄 글 · 흐림 · 부르기 판정(iOS 층은 맥 스위트가 못 그린다)")
    func screenSourceWiring() throws {
        func source(_ path: String) throws -> String {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n").map { line in
                line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line)
            }.joined(separator: "\n").filter { !$0.isWhitespace }
        }
        let tab = try source("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3): 두 칸이 각자 입구 판정 + 그룹 잠그기(`duelGroupLock(game)`)를 본다.
        let hub = try source("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(tab.contains("case.yut:") && hub.contains("returnduelTile(e,.yut,.yut,block:yutEntryBlock,") && hub.contains("letlock=duelGroupLock(game)"),
                "윷놀이 칸 자물쇠가 빠졌다")
        #expect(tab.contains("case.tug:") && hub.contains("returnduelTile(e,.tug,.tug,block:tugEntryBlock,"), "줄다리기 칸 자물쇠가 빠졌다")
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
