@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 윷놀이 · 줄다리기 내림〕 대표 12-09 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." →
/// 12-11 #d_C5un7dW45ppb "세 판은 두 게임을 숨긴 채 먼저 내고, 다음 판에서 새 모습으로 다시 열기".
/// 스위치 한 곳(`GamesTakedown.hidden`) · 숨김 자리는 안드로이드 판 14(d74696c9 · `android-yut-tug-hidden-1211.md`)와 같다.
/// 이 묶음은 **내려 둔 동안만** 돈다(목록을 비우면 저절로 꺼지고, 그때는 옛 윷 · 줄다리기 시험이 다시 돈다).
@MainActor
@Suite("1.0.25 — 윷놀이 · 줄다리기 내림: 칸 · 배지 · 초인종 · 미션 · 막은 게임 글 · 그림", .serialized,
       .enabled(if: GamesTakedown.hides(GameBlockKey.yut) && GamesTakedown.hides(GameBlockKey.tug)))
struct V1025YutTugTakedownTests {
    private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("checkTests/Fixtures/yut-rpc")

    private static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(contentsOf: fixtures.appendingPathComponent("\(name).json")))
    }

    @Test("목록 — 윷놀이 · 줄다리기 둘만 · 판 이름 · 미션 이름도 같은 키로 본다 · 다른 게임은 그대로")
    func rules() {
        // 〔12-12〕 새 게임 셋(언덕 · 박치기 축구 · 탱크)이 같은 목록에 더해졌다(`V1025NewThreeTakedownTests`) — 여기서는 윷 · 줄다리기 몫만 잰다.
        #expect(GamesTakedown.hidden.isSuperset(of: ["yut", "tug"]))
        for name in ["yut", "tug", "daily_yut", "daily_tug"] { #expect(GamesTakedown.hides(name), "\(name) 을 못 거른다") }
        for name in ["gomoku", "daily_gomoku", "tetris_duel", "daily_tetris_duel", "all"] {
            #expect(!GamesTakedown.hides(name), "\(name) 까지 숨긴다")
        }
        // 칸 그림 받기도 같은 한 곳을 따른다(따로 적은 목록이 갈리지 않게).
        #expect(GamesHubArtRules.takenDownBlockKeys == GamesTakedown.hidden)
    }

    @Test("막은 게임 글 — 체크 줄 · 읽기만 요약 · 가입 전 한 줄이 두 이름을 말하지 않는다 · 저장 값은 그대로 둔다")
    func blockTexts() {
        let shown = GamesTakedown.shownBlockKeys.map(\.key)
        #expect(shown == GameBlockKey.ordered.map(\.key).filter { !GamesTakedown.hides($0) }, "§2 차례가 흐트러졌다: \(shown)")
        #expect(!shown.contains("yut") && !shown.contains("tug"))
        // 가입 전 한 줄
        #expect(GamesTakedown.preJoinLine(["yut"]) == nil, "윷놀이만 막은 그룹에 줄이 선다")
        #expect(GamesTakedown.preJoinLine(["yut", "tug"]) == nil)
        // 〔GGL v2 · 12-11〕 글은 "○○는 이 그룹 사람끼리 할 수 없어요"(코어 `GameBlockText.preJoinLine` — 세 기기 같은 글).
        #expect(GamesTakedown.preJoinLine(["gomoku", "yut", "chess"]) == "오목·체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(GamesTakedown.preJoinLine(["all"]) == "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", "'모두 막기'까지 지웠다")
        #expect(GamesTakedown.preJoinLine(nil) == nil && GamesTakedown.preJoinLine([]) == nil)
        // 기준선: 코어 글자 함수는 그대로(맥이 같이 쓴다) — 아이폰이 부르는 자리에서만 거른다.
        #expect(GameBlockText.preJoinLine(["yut"]) == "아잉 윷놀이는 이 그룹 사람끼리 할 수 없어요")
        // 읽기만 요약
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["tug"])) == GameBlockText.settingsNone)
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["tug", "gomoku"])) == "오목")
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["all"])) == GameBlockText.settingsAllOn)
        // 보이는 글에만 거른다 — 키 목록 자체는 저장 값으로 쓰지 않는다(이미 막아 둔 값은 서버에 남는다).
        #expect(GamesTakedown.namedBlockKeys(nil) == nil)
    }

    @Test("자리 — 칸 · 진행 판 · 배지 · 초인종: 스토어에 초대 · 방이 들어 있어도 아무 데도 안 선다")
    func hubBadgeAndRealtime() async throws {
        let harness = GamesHarness(label: "yut-tug-takedown")
        let model = harness.model
        let games = model.games
        // 초인종을 잇지 않는다(신호 · 다시 붙기가 로비를 읽지 않는다). 스토어 자체 · 게임 코드는 그대로다.
        #expect(model.realtime.yut == nil && model.realtime.tug == nil, "내린 게임의 초인종이 이어져 있다")
        #expect(model.context.yut === model.yut && model.context.tug === model.tug)

        let before = games.badgeCount
        // 낡은 로비가 들어와도(받은 초대 · 방) 칸 · 배지 · 진행 판이 서지 않는다.
        let lobby = try Self.decode(YutLobbyResponse.self, "lobby")
        model.yut.lobby = lobby
        #expect(!model.yut.visibleInvites.isEmpty, "기준선: 시험 원문에 받은 초대가 있어야 잰다")
        // 배지는 방에 앉기 **전에** 잰다(앉은 방의 초대는 스토어가 이미 뺀다 — 그 뒤에 재면 거르개가 없어도 같다).
        #expect(games.badgeCount == before, "내린 게임 초대가 탭 배지에 섞였다")
        #expect(model.tug.visibleInvites.isEmpty || games.badgeCount == before)
        let forming = try Self.decode(YutActionResponse.self, "state_forming")
        #expect(model.yut.applyState(try #require(forming.state)) == .applied)
        model.tug.match = TugMatch(id: "00000000-0000-4000-8000-0000000000d1", opponentID: "b", opponentName: "비")

        let ids = games.hubTiles.map(\.id)
        #expect(!ids.contains("yut") && !ids.contains("tug"), "내린 게임 칸이 섰다: \(ids)")
        let shownIDs: [String] = GamesHubCatalog.entries.filter { !GamesTakedown.hidesEntry($0) }.map(\.id)
            .filter { (id: String) -> Bool in id != "hill.duel" || games.showsHillDuelCard }
            .filter { (id: String) -> Bool in id != "tank.duel" || games.showsTankDuelCard }
        #expect(ids == shownIDs)
        #expect(games.badgeCount == before, "내린 게임 초대가 탭 배지에 섞였다")
        #expect(!games.hasLiveYutMatch && !games.hasLiveTugMatch, "내린 게임 판이 진행 중 띠 · 입구 막기에 선다")
        #expect(games.gomokuEntryBlock == nil && games.chessEntryBlock == nil, "내린 게임 판이 다른 입구를 막는다")
        #expect(games.hubLiveTile(games.hubTiles)?.id != "yut")

        model.tug.match = nil
        model.yut.reset()
        await harness.tearDown()
    }

    @Test("일일 미션 — daily_yut · daily_tug 줄은 그리지 않고 받을 수 · 루비에서도 뺀다 · 그 둘뿐이면 절째 없다")
    func dailyMissions() async throws {
        typealias M = MeDailyMissionStoreTests
        let harness = await RankMeHarness(label: "me-daily-takedown") { M.quietResponder($0) }
        defer { harness.tearDown() }
        let store = harness.me
        let yut = M.DailyDef(key: "daily_yut", game: "yut", title: "아잉 윷놀이 한 판 하기", sort: 120)
        let tug = M.DailyDef(key: "daily_tug", game: "tug", title: "아잉 줄다리기 한 판 하기", sort: 130)
        func daily(_ defs: [M.DailyDef]) -> String {
            let rows = defs.map { M.dailyRow($0, done: true, claimed: false) }
            return #"{"kst_day":"2026-09-17","reset_at_ms":\#(M.resetMs),"missions":[\#(rows.joined(separator: ","))],"claimable_count":\#(defs.count),"claimable_ruby":\#(defs.count * 5)}"#
        }

        harness.enqueue("achievements_status", .json(M.status(dailyJSON: daily([M.dailyDefs[1], yut, tug]))))
        await store.loadAchievements()
        let rows = try #require(store.dailyMissionRows)
        #expect(rows.map(\.key) == ["daily_flappy"], "내린 게임 줄을 그린다: \(rows.map(\.key))")
        #expect(store.dailyMissionClaimableCount == 1 && store.dailyMissionClaimableRuby == 5, "내린 게임 줄을 받을 수에 센다")

        harness.enqueue("achievements_status", .json(M.status(dailyJSON: daily([yut, tug]))))
        await store.loadAchievements()
        #expect(store.dailyMissionRows == nil, "내린 게임 줄만 남았는데 절이 선다")
        #expect(store.dailyMissionSection == .hidden && store.dailyMissionClaimableCount == 0)
    }

    @Test("소스 — 게임 탭 당기기 · 화면 쌓기 · 막은 게임 체크 줄 · 가입 전 네 자리가 한 곳을 지난다(iOS 층은 맥 스위트가 못 그린다)")
    func sources() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        let tab = try code("Games/GamesTab.swift")
        #expect(tab.contains("if!GamesTakedown.hides(GameBlockKey.yut){awaitstore.yut.refreshAll()}"), "당기면 내린 윷놀이 로비를 묻는다")
        #expect(tab.contains("if!GamesTakedown.hides(GameBlockKey.tug){awaitstore.tug.refreshLobby()}"), "당기면 내린 줄다리기 로비를 묻는다")
        let games = try code("Games/GamesStore.swift")
        #expect(games.contains("privatefuncpresentYutScreen(){guard!GamesTakedown.hides(GameBlockKey.yut),"), "알림 · 링크로 윷놀이 화면이 쌓인다")
        #expect(games.contains("privatefuncpresentTugScreen(){guard!GamesTakedown.hides(GameBlockKey.tug),"), "알림 · 링크로 줄다리기 화면이 쌓인다")
        let group = try code("Groups/GroupHomeViews.swift")
        #expect(group.contains("letrows=GamesTakedown.shownBlockKeysForEach(Array(rows.enumerated())"), "막은 게임 체크 줄이 내린 게임을 그린다")
        #expect(!group.contains("ForEach(Array(GameBlockKey.ordered.enumerated())"))
        #expect(group.contains("GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(keys))"), "읽기만 요약이 내린 게임 이름을 말한다")
        // 가입 전 한 줄은 네 자리(가입 요청 · 공개 목록 · 미리보기 · 로그인 전 코드) 모두 아이폰 거르개를 지난다.
        let mapping = try code("Groups/GroupsServerMapping.swift")
        let signedOut = try code("Session/MobileSignedOutInvite.swift")
        #expect(!mapping.contains("GameBlockText.preJoinLine(") && !signedOut.contains("GameBlockText.preJoinLine("))
        #expect(mapping.components(separatedBy: "GamesTakedown.preJoinLine(").count - 1 == 3)
        #expect(signedOut.components(separatedBy: "GamesTakedown.preJoinLine(").count - 1 == 1)
    }
}
