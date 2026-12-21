@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔12-21 · 산타 보스전〕 대표 #d_xIXSZZGqxebN(3D 영화 화풍) → #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기".
/// 맥 `WorkTimerStoreSantaBoss.swift` 와 같은 규약(약속 `.claude/xmas-game-1221/santa-web/BRIDGE.md`):
/// 번호 15 · 입구 판정(open ∧ off 아님 ∧ 업데이트 아님 ∧ 스위치 santa_boss 없음) · 시작 낱말 접기 · 잡기 망 오류는 같은 표로 두 번 더 ·
/// 처음 가지면 상점 다시 읽기 · [도전] → 가로 판 화면.
@MainActor
@Suite("산타 보스전 — 폰: 번호 15 · 입구 · 시작 · 잡기 · 가로 판 화면", .serialized)
struct V1029SantaBossPhoneTests {
    static func state(_ phase: String = "open", off: Bool = false, owned: Bool = false, tries: Int = 2,
                      needsUpdate: Bool = false, status: String = "ok", token: String? = nil) -> String {
        let tokenPart = token.map { #","token":"\#($0)""# } ?? ""
        return #"{"status":"\#(status)","state":"\#(phase)","off":\#(off),"character_id":"aing_santa","starts_at":"2026-12-22T18:00:00+09:00","ends_at":"2027-01-05T00:00:00+09:00","owned":\#(owned),"tries":\#(tries),"needs_update":\#(needsUpdate),"server_now":"2026-12-23T12:00:00.123+09:00"\#(tokenPart)}"#
    }

    private func signedIn(_ label: String) async -> GamesHarness {
        let harness = GamesHarness(label: label)
        await harness.signIn()
        harness.model.me.santaBossRetrySleep = { _ in }
        return harness
    }

    private func serveSwitches(_ harness: GamesHarness, off: [String]) async {
        let list = off.map { "\"\($0)\"" }.joined(separator: ",")
        harness.server.setDefault("game_switches", json: #"{"v":1,"off":[\#(list)],"keys":[]}"#)
        let switches = harness.model.context.gameSwitches
        await switches.refresh(force: true)
        let want = Set(off.compactMap(GameSwitchKey.init(rawValue:)))
        #expect(await baseWaitUntil { switches.off == want }, "스위치 값이 안 들어왔다: \(switches.off)")
    }

    @Test("번호: 폰은 보스전 화면이 있어 15 · 상태 읽기 본문은 p_key · p_protocol 15 · 열린 행사면 줄이 서고 'M월 D일까지'(00:00 끝은 앞날)")
    func protocolAndRow() async throws {
        let harness = await signedIn("santa-row")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        #expect(me.shopProtocolVersion == ShopWire.santaBossProtocol && ShopWire.santaBossProtocol == 15)
        harness.server.setDefault("event_boss_state", json: Self.state())
        await me.loadSantaBossState()
        let body = try #require(harness.server.requests("event_boss_state").last?.jsonBody)
        #expect(body["p_key"] as? String == SantaBoss.eventKey && body["p_protocol"] as? Int == 15, "\(body)")
        let row = try #require(me.santaBossRow, "열린 행사인데 산타 줄이 없다")
        #expect(row == SantaBossRowModel(owned: false, until: "1월 4일까지"))
        #expect(me.showsMissionsRow && !me.missionsPageIsEmpty, "산타 줄만 있어도 [미션] 줄 · 화면이 서야 한다")
        #expect(me.santaBossBootMessage.contains(#""platform":"ios""#) && me.santaBossBootMessage.contains(#""touch":true"#))
        #expect(me.santaBossBootMessage.contains(#""tries":2"#) && me.santaBossBootMessage.contains("1월 4일까지"))
    }

    @Test("입구 닫힘: 기간 전 · 끝 · off · 업데이트 필요 · 스위치 santa_boss 꺼짐 · 함수 없는 서버면 줄이 없다")
    func entryClosed() async throws {
        let harness = await signedIn("santa-closed")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        for json in [Self.state("soon"), Self.state("ended"), Self.state("none"), Self.state(off: true), Self.state(needsUpdate: true)] {
            harness.server.setDefault("event_boss_state", json: json)
            await me.loadSantaBossState()
            #expect(me.santaBossRow == nil, "닫힌 상태인데 줄이 섰다: \(json)")
        }
        harness.server.setDefault("event_boss_state", json: Self.state())
        await me.loadSantaBossState()
        #expect(me.santaBossRow != nil)
        await serveSwitches(harness, off: ["santa_boss"])
        #expect(me.santaBossRow == nil, "스위치 santa_boss 가 꺼졌는데 줄이 남았다")
        await serveSwitches(harness, off: [])
        #expect(me.santaBossRow != nil)
        harness.server.setDefault("event_boss_state") { _ in .missingFunction("event_boss_state") }
        await me.loadSantaBossState()
        #expect(me.santaBossState == nil && me.santaBossRow == nil, "함수 없는 서버인데 줄을 안 접었다")
    }

    @Test("망 오류는 마지막 값을 그대로 둔다(줄이 깜빡이지 않는다)")
    func networkKeepsLastState() async throws {
        let harness = await signedIn("santa-net")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        harness.server.setDefault("event_boss_state", json: Self.state())
        await me.loadSantaBossState()
        harness.server.setDefault("event_boss_state") { _ in .networkFailure() }
        await me.loadSantaBossState()
        #expect(me.santaBossRow != nil)
    }

    @Test("시작: ok 면 표 · tries · owned · 실패 낱말은 웹이 아는 넷 + net 으로 접힘 · game_off 면 스위치를 다시 읽음")
    func start() async throws {
        let harness = await signedIn("santa-start")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        harness.server.setDefault("event_boss_start", json: Self.state(tries: 3, token: "t-1"))
        let ok = await me.santaBossStart()
        #expect(ok == SantaBossStartResult(ok: true, status: "ok", token: "t-1", tries: 3, owned: false))
        let body = try #require(harness.server.requests("event_boss_start").last?.jsonBody)
        #expect(body["p_key"] as? String == SantaBoss.eventKey && body["p_protocol"] as? Int == 15)
        for (word, want) in [("closed", "closed"), ("not_open", "not_open"), ("needs_update", "needs_update"), ("weird", "net")] {
            harness.server.setDefault("event_boss_start", json: Self.state(status: word))
            #expect(await me.santaBossStart() == .failed(want), "\(word)")
        }
        harness.server.setDefault("event_boss_start") { _ in .networkFailure() }
        #expect(await me.santaBossStart() == .failed("net"))
        let switchReads = harness.server.requests("game_switches").count
        harness.server.setDefault("event_boss_start", json: Self.state(status: "game_off"))
        #expect(await me.santaBossStart() == .failed("game_off"))
        #expect(await baseWaitUntil { harness.server.requests("game_switches").count > switchReads }, "game_off 뒤 스위치를 다시 안 읽었다")
    }

    @Test("잡기: 망 오류면 같은 표로 두 번 더 · 셋째에 ok 면 owned · 처음 가졌으니 상점을 다시 읽음 · 끝내 못 받으면 net")
    func clearRetriesSameToken() async throws {
        let harness = await signedIn("santa-clear")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        harness.server.setDefault("event_boss_state", json: Self.state())
        await me.loadSantaBossState()
        harness.server.setDefault("shop_state", json: #"{"ruby_balance":10,"characters":[]}"#)
        let shopBefore = harness.server.requests("shop_state").count
        harness.server.enqueue("event_boss_clear") { _ in .networkFailure() }
        harness.server.enqueue("event_boss_clear") { _ in .networkFailure() }
        harness.server.setDefault("event_boss_clear", json: Self.state(owned: true, tries: 3))
        let stats = ["hits": 60, "shots": 80, "hearts": 4, "client_ms": 21_000]
        let result = await me.santaBossClear(token: "t-1", stats: stats)
        #expect(result.status == "ok" && result.owned)
        let sent = harness.server.requests("event_boss_clear")
        #expect(sent.count == 3, "다시 보내기가 두 번이 아니다: \(sent.count)")
        for request in sent {
            #expect(request.jsonBody["p_token"] as? String == "t-1", "다시 보낼 때 표가 바뀌었다")
            #expect(request.jsonBody["p_protocol"] as? Int == 15)
            #expect(request.jsonBody["p_stats"] as? [String: Int] == stats)
        }
        #expect(me.santaBossRow?.owned == true, "잡은 뒤 줄이 '잡았어요'로 안 바뀌었다")
        #expect(await baseWaitUntil { harness.server.requests("shop_state").count > shopBefore }, "처음 가졌는데 상점을 다시 안 읽었다")

        harness.server.setDefault("event_boss_clear") { _ in .networkFailure() }
        let failed = await me.santaBossClear(token: "t-2", stats: stats)
        #expect(failed.status == "net" && !failed.owned)
        #expect(harness.server.requests("event_boss_clear").filter { $0.jsonBody["p_token"] as? String == "t-2" }.count == 3)
    }

    @Test("잡기: 답 유실 뒤 같은 표 재시도가 bad_token 이어도 owned 가 참이면 그대로 넘긴다 · 모르는 낱말은 net")
    func clearBadTokenOwned() async throws {
        let harness = await signedIn("santa-bad-token")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        harness.server.setDefault("event_boss_clear", json: Self.state(owned: true, status: "bad_token"))
        let result = await me.santaBossClear(token: "t-1", stats: [:])
        #expect(result.status == "bad_token" && result.owned)
        harness.server.setDefault("event_boss_clear", json: Self.state(status: "mystery"))
        #expect(await me.santaBossClear(token: "t-1", stats: [:]).status == "net")
    }

    @Test("[도전] → 판 화면 · 떠 있는 동안 가로 · 게임 화면으로 침(시트 · 배너 미룸) · 내리면 세로 · 입구가 닫히면 안 열림")
    func openScreen() async throws {
        let harness = await signedIn("santa-open")
        defer { Task { await harness.tearDown() } }
        let me = harness.model.me
        let games = harness.games
        me.openSantaBoss()
        #expect(!games.isSantaBossScreenVisible, "입구가 닫혔는데 판 화면이 섰다")
        harness.server.setDefault("event_boss_state", json: Self.state())
        await me.loadSantaBossState()
        me.openSantaBoss()
        #expect(games.isSantaBossScreenVisible && games.rummyInterfaceOrientation == .landscape)
        #expect(games.isAnyMatchScreenVisible)
        games.dismissSantaBoss()
        #expect(!games.isSantaBossScreenVisible && games.rummyInterfaceOrientation == .portrait)
    }

    @Test("소스 — 산타 줄은 '크리스마스 이벤트' 묶음 맨 위 · 판 덮개는 앱 루트 · 웹 파일은 번들에 · 외부 주소 0 · 게임 판에 유리 없음")
    func sourceContracts() throws {
        let section = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeEventMissionViews.swift")
        let santaAt = try #require(section.range(of: "MeSantaBossRow(row: santa)")).lowerBound
        let rowsAt = try #require(section.range(of: "ForEach(rows)")).lowerBound
        #expect(santaAt < rowsAt, "산타 줄이 이벤트 줄 아래에 섰다")
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift")
        #expect(root.contains("fullScreenCover(isPresented: santaBossCover)") && root.contains("SantaBossScreen(me: model.me, games: model.games)"))
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/SantaBossScreen.swift")
        #expect(screen.contains("isScrollEnabled = false") && screen.contains("pinchGestureRecognizer?.isEnabled = false"))
        #expect(screen.contains("platform: \"ios\", touch: true") || screen.contains("santaBossBootMessage"))
        let url = try #require(SantaBossResource.url, "번들에 santa-boss.html 이 없다")
        let html = try String(contentsOf: url, encoding: .utf8)
        #expect(html.contains("SantaBoss") && html.contains("webkit.messageHandlers"))
        #expect(!html.contains("http://") && !html.contains("https://"), "게임 파일에 외부 주소가 있다")
        #expect(!screen.contains("liquidGlass") && !screen.contains("glassEffect"))
    }
}
