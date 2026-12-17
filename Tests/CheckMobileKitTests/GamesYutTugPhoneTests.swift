@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 — 아잉 윷놀이(1:1 · 판돈 없음 — 대표 #d_Z2rb2dQABrTX) · 아잉 줄다리기(1:1 — 대표 #d_xuZ8pQuBpRUh). 맥과 같은 서버 · 같은 코어 스토어.
// 어느 폰 판에 넣을지는 아직 정하지 않았다(대표 결재) — 이 시험은 배선 · 입구 막기 · 문구만 잰다. 화면은 `ios/scripts/build-sim.sh` 가 본다.
@Suite("폰 — 아잉 윷놀이 · 아잉 줄다리기")
struct GamesYutTugPhoneTests {
    private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("checkTests/Fixtures/yut-rpc")

    private static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(contentsOf: fixtures.appendingPathComponent("\(name).json")))
    }

    @Test("문구: 입구 막기 두 방향 · 윷놀이는 '할 수 있어요'(방에 앉는다) · 카드 그림 = 일일 미션 줄 · 미션 꼬리 비움")
    func texts() {
        #expect(ChessPhoneText.busyTitle(.yut) == "아잉 윷놀이를 하는 중이에요")
        #expect(ChessPhoneText.busyTitle(.tug) == "아잉 줄다리기 대결 중이에요")
        #expect(ChessPhoneText.busyHint(playing: .gomoku, blocked: .yut) == "오목 판이 끝나면 아잉 윷놀이를 할 수 있어요")
        #expect(ChessPhoneText.busyHint(playing: .yut, blocked: .gomoku) == "아잉 윷놀이 판이 끝나면 오목을 신청할 수 있어요")
        #expect(ChessPhoneText.busyHint(playing: .tug, blocked: .chess) == "아잉 줄다리기 대결이 끝나면 체스를 신청할 수 있어요")
        #expect(ChessPhoneText.busyHint(playing: .yut, blocked: .tug) == "아잉 윷놀이 판이 끝나면 아잉 줄다리기를 신청할 수 있어요")
        #expect(GamesBusyGame.yut.text == .yut && GamesBusyGame.tug.text == .tug)
        #expect(GamesYutPhoneText.entrySymbol == MeText.dailyMissionIcon(game: "yut"), "카드 그림이 일일 미션 줄과 갈렸다")
        #expect(GamesTugPhoneText.entrySymbol == MeText.dailyMissionIcon(game: "tug"), "카드 그림이 일일 미션 줄과 갈렸다")
        #expect(MeText.dailyMissionCaption(game: "yut", detail: "맥에서 할 수 있어요").isEmpty)
        #expect(MeText.dailyMissionCaption(game: "tug", detail: "맥에서 할 수 있어요").isEmpty)
        // 낱말 금지(대표 규칙): 줄다리기에 '생존'을 쓰지 않는다.
        for line in [GamesTugPhoneText.cardSubtitle, GamesTugPhoneText.howTo, GamesYutPhoneText.cardSubtitle, GamesYutPhoneText.leaveWarning] {
            #expect(!line.contains("생존"))
        }
    }

    @Test("배선: 앱 모델 · 문맥 · 러너 · 게임 탭이 같은 스토어를 쥐고, 판 시작 문 · 미션 고리가 달렸다")
    @MainActor
    func wiring() async {
        let harness = GamesHarness(label: "yut-tug-wiring")
        let model = harness.model
        #expect(model.context.yut === model.yut && model.games.yut === model.yut)
        #expect(model.context.tug === model.tug && model.games.tug === model.tug)
        // 〔12-11 내림〕 내린 동안은 초인종을 잇지 않는다(`GamesTakedown` — `V1025YutTugTakedownTests`). 목록에서 빼면 다시 이 스토어로 간다.
        #expect(model.realtime.yut === (GamesTakedown.hides(GameBlockKey.yut) ? nil : model.yut), "'yut' 초인종 자리가 내림 스위치와 갈렸다")
        #expect(model.realtime.tug === (GamesTakedown.hides(GameBlockKey.tug) ? nil : model.tug), "'tug' 초인종 자리가 내림 스위치와 갈렸다")
        #expect(model.yut.presentWindow != nil && model.tug.presentWindow != nil, "판이 서도 화면이 안 열린다")
        #expect(model.yut.onMatchFinished != nil && model.tug.onMatchFinished != nil, "판 끝 일일 미션 고리가 없다")
        #expect(model.tug.makeFrameChannel() == nil, "시험 조립이 진짜 방송 소켓을 연다")
        await harness.tearDown()
    }

    @Test("배선(코드): 초인종 두 가지가 스토어로 가고 조인 따라잡기 · 허브 조회 · 배지 · 화면 꺼짐 · 로그아웃 사슬에 둘이 있다 — 주석을 걷고 본다")
    @MainActor
    func wiringCode() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code(path).filter { !$0.isWhitespace } }
        let runner = try code("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift")
        #expect(runner.contains("case.yutSignal:yut?.handleSignal()") && runner.contains("case.tugSignal:tug?.handleSignal()"))
        #expect(runner.contains("yut?.realtimeDidJoin()") && runner.contains("tug?.realtimeDidJoin()"))
        let app = try code("Sources/CheckMobileKit/App/MobileAppModel.swift")
        for needle in ["yut.attach(host:host)", "tug.attach(host:host)", "realtime.yut=GamesTakedown.hides(GameBlockKey.yut)?nil:yut", "realtime.tug=GamesTakedown.hides(GameBlockKey.tug)?nil:tug", "yut.reset()", "tug.reset()",
                       "yut.onMatchFinished={[weakme]inme?.refreshAchievementsAfterGameResult(game:\"yut\")}",
                       "tug.onMatchFinished={[weakme]inme?.refreshAchievementsAfterGameResult(game:\"tug\")}"] {
            #expect(app.contains(needle), "앱 모델 배선이 없다: \(needle)")
        }
        let games = try code("Sources/CheckMobileKit/Games/GamesStore.swift")
        #expect(games.contains("+(GamesTakedown.hides(GameBlockKey.yut)?0:context.yut.visibleInvites.count)+(GamesTakedown.hides(GameBlockKey.tug)?0:context.tug.visibleInvites.count)"),
                "탭 배지가 (내리지 않은) 두 게임 초대를 안 센다")
        #expect(games.contains("syncYutHiddenPeers()context.yut.refreshLobbyIfStale()syncTugHiddenPeers()context.tug.refreshLobbyIfStale()"))
        #expect(games.contains("ifisYutScreenVisible,context.yut.screen==.playing{returntrue}"), "판 중 화면 꺼짐 방지가 윷놀이를 모른다")
        #expect(games.contains("ifcontext.tug.defersMegaphoneBanner{returntrue}"), "줄다리기 판 중 화면 꺼짐 방지 · 배너 미루기가 없다")
        let tab = try code("Sources/CheckMobileKit/Games/GamesTab.swift")
        #expect(tab.contains("case.yut:GamesYutScreen(store:store)") && tab.contains("case.tug:GamesTugScreen(store:store)"))
        // 〔새 디자인 1단계〕 카드가 게임 고르기 칸으로 바뀌었다 — 두 칸이 자기 입구 판정 · 받은 초대 수를 읽는다(GAMES-HUB §7-3).
        let hub = try code("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(hub.contains("case\"yut\":returnduelTile(e,.yut,.yut,block:yutEntryBlock,mine:hasLiveYutMatch,incoming:yut.visibleInvites.count)")
                && hub.contains("case\"tug\":returnduelTile(e,.tug,.tug,block:tugEntryBlock,mine:hasLiveTugMatch,incoming:tug.visibleInvites.count)"))
    }

    // 〔12-11 내림〕 내린 동안은 두 게임 판이 입구를 막지 않는다(`V1025YutTugTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("한 사람 한 판: 윷 방에 앉으면 다른 아홉 입구가 윷놀이로 막히고, 줄다리기 판이 서면 윷놀이 입구가 줄다리기로 막힌다 · 연습판은 막지 않는다",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.yut) && !GamesTakedown.hides(GameBlockKey.tug)))
    @MainActor
    func entryBlocks() async throws {
        let harness = GamesHarness(label: "yut-tug-entry")
        let games = harness.model.games
        let yut = harness.model.yut
        let tug = harness.model.tug
        #expect(games.yutEntryBlock == nil && games.tugEntryBlock == nil && !games.hasLiveYutMatch && !games.hasLiveTugMatch)

        // 윷 방(forming) — 서버 `game__busy_users` 가 joined 를 바쁨으로 본다.
        let forming = try Self.decode(YutActionResponse.self, "state_forming")
        #expect(yut.applyState(try #require(forming.state)) == .applied)
        #expect(games.hasLiveYutMatch, "방에 앉은 것을 자리로 안 본다")
        for block in [games.gomokuEntryBlock, games.chessEntryBlock, games.tetrisEntryBlock, games.rummyEntryBlock, games.reversiEntryBlock,
                      games.crossyDuelEntryBlock, games.alkkagiEntryBlock, games.mahjongEntryBlock, games.tugEntryBlock] {
            #expect(block == .yut, "윷 방을 모르는 입구가 있다")
        }
        #expect(games.yutEntryBlock == nil, "자기 방으로 자기 입구를 막는다")
        yut.reset()
        #expect(!games.hasLiveYutMatch)

        // 연습판은 서버 자리가 아니다.
        yut.startPractice()
        #expect(!games.hasLiveYutMatch && games.gomokuEntryBlock == nil, "연습판이 다른 입구를 막는다")
        yut.leavePractice()

        // 줄다리기 서버 판.
        tug.match = TugMatch(id: "00000000-0000-4000-8000-0000000000d1", opponentID: "b", opponentName: "비")
        #expect(games.hasLiveTugMatch && games.yutEntryBlock == .tug && games.gomokuEntryBlock == .tug && games.tugEntryBlock == nil)
        tug.match?.isFinished = true
        #expect(!games.hasLiveTugMatch && games.yutEntryBlock == nil, "끝난 판이 입구를 막는다")
        tug.match = TugMatch(id: "ai-1", isPractice: true, opponentID: "bot", opponentName: "컴퓨터")
        #expect(!games.hasLiveTugMatch, "연습판이 입구를 막는다")
        tug.match = nil
        await harness.tearDown()
    }

    @Test("얼굴 규칙(12-06 #d_ZyQZSTg31DEm): 줄다리기 받은 · 보낸 신청 줄은 사진 먼저 — 서버 신청 줄엔 사진 칸이 없어 같은 로비 사람 목록에서 id 로 찾는다")
    @MainActor
    func tugInvitePhotoFromLobbyUsers() async throws {
        let harness = GamesHarness(label: "tug-invite-photo")
        let tug = harness.model.tug
        let peer = TugPeerRow(id: "00000000-0000-4000-8000-00000000000A", displayName: "가", character: "aing")
        let stranger = TugPeerRow(id: "00000000-0000-4000-8000-00000000000B", displayName: "나", character: "aing")
        #expect(tug.photoURL(peer) == nil, "기준선: 로비가 없으면 사진도 없다")
        tug.lobby = TugLobbyResponse(status: .ok, users: [
            TugUserRow(id: "00000000-0000-4000-8000-00000000000a", displayName: "가", avatarUrl: "https://example.invalid/a.png", character: "aing"),
            TugUserRow(id: "00000000-0000-4000-8000-00000000000c", displayName: "다", avatarUrl: nil, character: "aing")])
        #expect(tug.photoURL(peer) == URL(string: "https://example.invalid/a.png"), "id 대소문자가 달라도 같은 사람의 사진을 찾는다")
        #expect(tug.photoURL(stranger) == nil, "목록에 없는 사람에게 사진을 지어낸다")
        #expect(tug.photoURL(TugPeerRow(id: "00000000-0000-4000-8000-00000000000C")) == nil, "사진 없는 사람에게 사진을 지어낸다")
        #expect(tug.photoURL(nil) == nil)
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesTugScreen.swift").filter { !$0.isWhitespace }
        #expect(!screen.contains("url:nil"), "줄다리기 화면에 사진을 버리는 얼굴이 남았다")
        #expect(screen.contains("url:tug.photoURL(invite.from)") && screen.contains("url:tug.photoURL(invite.to)"), "신청 줄 둘이 사진을 찾지 않는다")
        tug.lobby = nil
        await harness.tearDown()
    }

    // 〔12-11 내림〕 내린 동안은 배지에 세지 않는다(`V1025YutTugTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("배지: 받은 윷놀이 초대를 게임 탭 배지에 센다(차단한 방장의 초대는 빼고)", .enabled(if: !GamesTakedown.hides(GameBlockKey.yut)))
    @MainActor
    func badgeCountsInvites() async throws {
        let harness = GamesHarness(label: "yut-tug-badge")
        let games = harness.model.games
        let yut = harness.model.yut
        let before = games.badgeCount
        let lobby = try Self.decode(YutLobbyResponse.self, "lobby")
        yut.lobby = lobby
        let invites = yut.visibleInvites.count
        #expect(invites > 0, "기준선: 시험 원문에 받은 초대가 있어야 잰다")
        #expect(games.badgeCount == before + invites)
        if let host = lobby.invites?.first?.host?.userId {
            yut.hiddenPeerIDs = [host.lowercased()]
            #expect(games.badgeCount < before + invites, "차단한 사람의 초대가 배지에 남는다")
        }
        yut.lobby = nil
        await harness.tearDown()
    }
}
