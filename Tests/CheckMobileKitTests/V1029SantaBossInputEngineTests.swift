import CheckCore
import Foundation
import Testing
import WebKit
@testable import CheckMobileKit

/// 산타 보스전 — **입력이 엔진까지**(상시 규칙 r_xstqW2MNqxbG · 12-22 입력 연결 검토 IOS-1 · IOS-2 · IOS-3).
///
/// 늘 도는 `swift test` 안에서 아이폰과 **같은 웹뷰 설정**(`SantaBossWebKit.makeWebView`) · **번들 html** · **진짜 다리**(`SantaBossWebBridge`
/// · `SantaBossScriptProxy`) · 진짜 스토어(`MeStore.santaBossStart/Clear`) + 스텁 서버를 묶는다(맥 WKWebView — 창 없음).
/// 손가락은 웹 쪽 포인터 사건(PointerEvent · pointerId 1 · 2 = 두 손가락)으로 캔버스 위 게임 좌표에 넣는다 — 앱이 받는 손가락이 웹에 닿는
/// 길(UIKit → WKWebView)은 시뮬레이터 UI 시험(`SantaBossPlayUITests`)이 잰다. 판은 `__xg.step` 으로 돌린다(실시간 아님 · 몇 초).
@Suite("1.0.29 산타 — 입력이 엔진까지: 맥 WKWebView · 번들 html · 진짜 다리 · 스텁 서버", .serialized)
@MainActor
struct V1029SantaBossInputEngineTests {
    private static func state(_ phase: String = "open", owned: Bool = false, tries: Int = 2, token: String? = nil) -> String {
        let tokenPart = token.map { #","token":"\#($0)""# } ?? ""
        return #"{"status":"ok","state":"\#(phase)","off":false,"character_id":"aing_santa","starts_at":"2026-12-22T18:00:00+09:00","ends_at":"2027-01-05T00:00:00+09:00","owned":\#(owned),"tries":\#(tries),"needs_update":false,"server_now":"2026-12-23T12:00:00.123+09:00"\#(tokenPart)}"#
    }

    /// 판 하나: 하네스(스텁 서버 · 진짜 스토어) + 다리 + 통로 + 웹뷰(아이폰 가로 852×393).
    @MainActor
    final class Rig {
        let harness: GamesHarness
        let bridge = SantaBossWebBridge()
        let proxy: SantaBossScriptProxy
        var web: WKWebView!
        var closes = 0

        init(harness: GamesHarness) {
            self.harness = harness
            proxy = SantaBossScriptProxy(bridge: bridge)
        }

        /// 값을 돌려주는 식.
        func value(_ expression: String) async throws -> Any? {
            try await web.evaluateJavaScript(expression)
        }

        /// 값이 없는 문장(끝에 0 을 붙여 돌려받는다).
        func run(_ statements: String) async throws {
            _ = try await web.evaluateJavaScript("(function(){\(statements)})();0")
        }

        func number(_ expression: String) async throws -> Double {
            (try await value(expression) as? NSNumber)?.doubleValue ?? .nan
        }

        func text(_ expression: String) async throws -> String {
            (try await value("String(\(expression))") as? String) ?? ""
        }

        /// 손가락(포인터) 사건 하나 — 게임 좌표(800×450)를 캔버스 글자상자로 바꿔 그 자리 요소에 보낸다(문서까지 거품).
        func touch(_ type: String, id: Int, _ gx: Double, _ gy: Double, held: Bool) async throws {
            try await run("__pt('\(type)',\(id),\(gx),\(gy),\(held ? 1 : 0))")
        }

        func tap(id: Int = 1, _ gx: Double, _ gy: Double) async throws {
            try await touch("pointerdown", id: id, gx, gy, held: true)
            try await touch("pointerup", id: id, gx, gy, held: false)
        }

        func step(_ frames: Int) async throws {
            try await run("for(var i=0;i<\(frames);i++)__xg.step(1/60);")
        }

        func waitUntil(_ what: String, seconds: Double = 30, _ condition: () async throws -> Bool) async throws {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                if (try? await condition()) == true { return }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            Issue.record("\(what) — \(seconds)초 안에 안 됨")
            throw CancellationError()
        }
    }

    private func rig(_ label: String) async throws -> Rig {
        let harness = GamesHarness(label: label)
        await harness.signIn()
        harness.model.me.santaBossRetrySleep = { _ in }
        harness.server.setDefault("event_boss_state", json: Self.state())
        harness.server.setDefault("event_boss_start", json: Self.state(tries: 3, token: "t-1"))
        harness.server.setDefault("event_boss_clear", json: Self.state(owned: true, tries: 3))
        await harness.model.me.loadSantaBossState()
        let rig = Rig(harness: harness)
        rig.bridge.me = harness.model.me
        rig.bridge.onClose = { [weak rig] in rig?.closes += 1 }
        rig.web = SantaBossWebKit.makeWebView(bridge: rig.bridge, proxy: rig.proxy, frame: CGRect(x: 0, y: 0, width: 852, height: 393))
        // ready → 다리 → boot(아이폰 · 터치) 가 웹에 닿을 때까지.
        // 전체 시험(3천여 개가 함께 돎)에서는 웹 내용 프로세스가 뜨는 데만 10초를 넘긴 적이 있다(12-22) — 기다림만 60초로.
        try await rig.waitUntil("웹이 ready 를 보내고 boot(ios · touch)를 받지 못했다", seconds: 60) {
            (try await rig.value("!!(window.__xg && __xg.cfg().platform==='ios' && __xg.cfg().touch===true)") as? Bool) == true
        }
        #expect(rig.bridge.webReady && !rig.bridge.showsFallbackClose)
        try await rig.run("""
        window.__pt=function(type,id,gx,gy,b){var c=document.getElementById('c').getBoundingClientRect();\
        var x=c.left+gx/800*c.width,y=c.top+gy/450*c.height;var t=document.elementFromPoint(x,y)||document.body;\
        t.dispatchEvent(new PointerEvent(type,{pointerId:id,pointerType:'touch',isPrimary:id===1,clientX:x,clientY:y,buttons:b,bubbles:true,cancelable:true,composed:true}));};
        """)
        return rig
    }

    @Test("손가락 길 한 판: [시작] → 서버 시작 → 누름 이동 · 던짐 → 두 손가락([던지기] 누른 채 다른 손가락 끌기) → 멈춤 → 잡기 → 서버 인정 → VICTORY [나가기] · ✕ 닫기")
    func fingerPathFullRound() async throws {
        let rig = try await rig("santa-input")
        defer { Task { await rig.harness.tearDown() } }
        let server = rig.harness.server
        try await rig.run("__xg.god(true)")  // 산타 공격에 맞지 않는 몸(판정 · 패턴은 그대로) — 이기는 길을 재려고

        // ① 첫 화면 [시작] 단추(게임 좌표 320,336,160,40) → 웹 start → 다리 → 스토어 → 서버 → started → 판.
        #expect(try await rig.text("__xg.st().phase") == "ready")
        try await rig.tap(400, 356)
        try await rig.waitUntil("[시작]을 눌러도 판이 시작되지 않았다") { try await rig.text("__xg.st().phase") == "play" }
        #expect(server.requests("event_boss_start").count == 1, "[시작] 누름이 서버 시작을 한 번 부르지 않았다")
        #expect(try await rig.number("__xg.tries()") == 3, "도전 수가 서버 값이 아니다")

        // ② 한 손가락 누름 → 그 자리로 움직이며 던진다.
        let shots0 = try await rig.number("__xg.stats().shots")
        try await rig.tap(150, 300)
        #expect(try await rig.number("__xg.ptr()") == 150)
        #expect(try await rig.number("__xg.stats().shots") == shots0 + 1, "누름이 던지지 않았다")
        try await rig.step(90)
        #expect(abs(try await rig.number("__xg.st().plx") - 150) <= 3, "누른 자리로 안 갔다")

        // ③ 두 손가락(B 판 폰의 주 조작): 둘째 손가락으로 끌며 첫째 손가락으로 [던지기](748,406) — 제자리 던짐 · 끄는 손가락은 움직임.
        try await rig.step(12)
        try await rig.touch("pointerdown", id: 2, 200, 300, held: true)
        try await rig.touch("pointermove", id: 2, 400, 300, held: true)
        #expect(try await rig.number("__xg.ptr()") == 400, "둘째 손가락 끌기가 안 먹었다")
        try await rig.step(12)
        let shots1 = try await rig.number("__xg.stats().shots")
        try await rig.touch("pointerdown", id: 1, 748, 406, held: true)
        #expect(try await rig.number("__xg.stats().shots") == shots1 + 1, "[던지기] 단추가 안 던졌다")
        #expect(try await rig.number("__xg.ptr()") == 400, "[던지기] 단추가 아잉이 목표를 옮겼다")
        try await rig.touch("pointermove", id: 2, 600, 300, held: true)
        #expect(try await rig.number("__xg.ptr()") == 600, "[던지기]를 누른 채 다른 손가락으로 끌었는데 안 따라온다")
        try await rig.touch("pointermove", id: 1, 100, 406, held: true)
        #expect(try await rig.number("__xg.ptr()") == 600, "[던지기] 손가락을 끌었더니 아잉이가 움직였다")
        try await rig.touch("pointerup", id: 1, 100, 406, held: false)
        try await rig.step(12)
        let shots2 = try await rig.number("__xg.stats().shots")
        try await rig.touch("pointerdown", id: 1, 748, 406, held: true)
        try await rig.touch("pointerup", id: 1, 748, 406, held: false)
        #expect(try await rig.number("__xg.stats().shots") == shots2 + 1, "끄는 중 [던지기]를 다시 눌렀는데 안 던졌다")
        try await rig.touch("pointerup", id: 2, 600, 300, held: false)
        try await rig.step(120)
        #expect(abs(try await rig.number("__xg.st().plx") - 600) <= 3, "두 손가락 뒤 아잉이가 끈 자리(600)에 없다")

        // ④ 앱이 뒤로 가면(화면 배선 scenePhaseChanged) 다리가 pause → 웹이 멈춘다 · 누르면 이어 하고 그 누름은 던지지 않는다.
        rig.bridge.scenePhaseChanged(isActive: true)
        try await rig.step(2)
        #expect((try await rig.value("__xg.paused()") as? Bool) == false, "앱이 앞에 있는데 판이 멈췄다")
        rig.bridge.scenePhaseChanged(isActive: false)
        try await rig.waitUntil("앱이 뒤로 갔는데(scenePhaseChanged) 판이 멈추지 않았다") { (try await rig.value("__xg.paused()") as? Bool) == true }
        let shots3 = try await rig.number("__xg.stats().shots")
        try await rig.tap(600, 300)
        #expect((try await rig.value("__xg.paused()") as? Bool) == false, "누르면 이어 해야 한다")
        #expect(try await rig.number("__xg.stats().shots") == shots3, "이어 하는 누름이 던졌다")

        // ⑤ 잡기: 산타 기운을 1 로 줄이고(시험 값) 산타 밑을 누르며 던진다 → clear → 다리 → 서버(같은 표) → cleared → VICTORY.
        try await rig.run("__xg.setHp(1)")
        var frames = 0
        while try await rig.text("__xg.st().phase") == "play", frames < 3600 {
            let bx = try await rig.number("__xg.st().bx")
            try await rig.tap(min(770, max(30, bx)), 300)
            try await rig.step(12)
            frames += 12
        }
        try await rig.waitUntil("잡기 답(서버 인정)이 웹에 오지 않았다") {
            try await rig.text("(__xg.clr()||{}).status") == "ok"
        }
        let clear = try #require(server.requests("event_boss_clear").last?.jsonBody)
        #expect(clear["p_token"] as? String == "t-1", "잡기가 시작의 표를 안 썼다: \(clear)")
        for _ in 0..<20 where try await rig.text("__xg.st().phase") != "won" { try await rig.step(30) }
        #expect(try await rig.text("__xg.st().phase") == "won")
        #expect(try await rig.text("__xg.ui().scr") == "vic", "VICTORY 화면이 아니다")

        // ⑥ VICTORY [나가기](406,372,104,36) → close → 다리 → 닫기. 웹 ✕ 도 같은 길.
        try await rig.step(60)
        try await rig.touch("pointerdown", id: 1, 458, 390, held: true)
        #expect(rig.closes == 1, "VICTORY [나가기]가 닫지 않았다")
        try await rig.run("document.getElementById('x').click()")
        #expect(rig.closes == 2, "웹 ✕ 가 닫지 않았다")
    }

    @Test("예비 ✕(IOS-3): ready 가 안 오면 정한 시간 뒤 서고 · ready 가 오면 걷히고 · 불러오기 실패면 바로 · 누르면 닫는다")
    func fallbackCloseWithoutWeb() async throws {
        let bridge = SantaBossWebBridge()
        var closes = 0
        bridge.onClose = { closes += 1 }
        bridge.fallbackDelay = .milliseconds(50)
        bridge.armFallback()
        #expect(!bridge.showsFallbackClose)
        #expect(await baseWaitUntil { bridge.showsFallbackClose }, "ready 가 안 왔는데 예비 ✕ 가 안 섰다")
        bridge.receive(#"{"t":"ready"}"#)
        #expect(bridge.webReady && !bridge.showsFallbackClose, "ready 뒤에도 예비 ✕ 가 남았다")
        bridge.loadDidFail()
        #expect(bridge.showsFallbackClose && !bridge.webReady)
        bridge.close()
        #expect(closes == 1)
    }

    @Test("웹 프로세스가 죽으면(IOS-3) 처음부터 다시 불러와 ready 가 다시 오고 예비 ✕ 는 걷힌 채")
    func reloadAfterWebProcessTermination() async throws {
        let rig = try await rig("santa-reload")
        defer { Task { await rig.harness.tearDown() } }
        rig.bridge.fallbackDelay = .seconds(5)
        rig.proxy.webViewWebContentProcessDidTerminate(rig.web)
        #expect(rig.bridge.reloads == 1 && !rig.bridge.webReady)
        try await rig.waitUntil("다시 불러온 뒤 ready 가 안 왔다") { rig.bridge.webReady }
        #expect(!rig.bridge.showsFallbackClose)
        #expect(try await rig.text("__xg.st().phase") == "ready")
    }

    @Test("화면 배선(검토 ②): 판 화면이 뜨면 닫기 길 셋(웹 ✕ · [나가기] close · 예비 ✕)이 판 화면을 내리고 · 예비 ✕ 시계가 걸리고 · 내려가면 줄을 서버로 맞춘다")
    func screenWiringClosesTheScreen() async throws {
        let harness = GamesHarness(label: "santa-wiring")
        defer { Task { await harness.tearDown() } }
        await harness.signIn()
        harness.server.setDefault("event_boss_state", json: Self.state())
        let me = harness.model.me, games = harness.model.games
        let bridge = SantaBossWebBridge()
        bridge.fallbackDelay = .milliseconds(50)

        games.presentSantaBoss()
        bridge.screenAppeared(me: me, games: games)
        #expect(bridge.me === me, "판 화면이 떴는데 다리에 스토어가 안 이어졌다")
        #expect(await Self.within(5) { bridge.showsFallbackClose }, "판 화면이 떴는데 예비 ✕ 시계가 안 걸렸다(ready 가 안 와도 ✕ 가 안 선다)")
        bridge.receive(#"{"t":"close"}"#)
        #expect(!games.isSantaBossScreenVisible, "웹 ✕ · [나가기](close)가 판 화면을 내리지 않았다 — 판에 갇힌다")

        games.presentSantaBoss()
        bridge.fallbackCloseTapped()
        #expect(!games.isSantaBossScreenVisible, "예비 ✕ 가 판 화면을 내리지 않았다 — 빈 화면에 갇힌다")

        games.presentSantaBoss()
        let stateCalls = harness.server.requests("event_boss_state").count
        bridge.screenDisappeared(me: me, games: games)
        #expect(!games.isSantaBossScreenVisible, "판 화면이 내려갔는데 깃발이 남았다")
        #expect(await Self.within(5) { harness.server.requests("event_boss_state").count > stateCalls }, "판 화면이 내려갔는데 미션 줄을 서버로 맞추지 않았다")
        games.presentSantaBoss()
        bridge.receive(#"{"t":"close"}"#)
        #expect(games.isSantaBossScreenVisible, "내려간 뒤의 다리가 아직 화면을 쥐고 있다")
    }

    @Test("겹친 시작(검토 ② · IOS-4): 먼저 보낸 시작의 답이 늦게 와도 잡기는 마지막 시작의 표를 쓴다")
    func overlappingStartsKeepLatestToken() async throws {
        let harness = GamesHarness(label: "santa-overlap")
        defer { Task { await harness.tearDown() } }
        await harness.signIn()
        harness.model.me.santaBossRetrySleep = { _ in }
        harness.server.setDefault("event_boss_state", json: Self.state())
        let oldStart = Self.state(tries: 1, token: "t-old"), newStart = Self.state(tries: 2, token: "t-new")
        harness.server.enqueue("event_boss_start") { _ in .json(oldStart, delay: 0.6) }
        harness.server.enqueue("event_boss_start") { _ in .json(newStart) }
        harness.server.setDefault("event_boss_clear", json: Self.state(owned: true, tries: 1))
        await harness.model.me.loadSantaBossState()
        let bridge = SantaBossWebBridge()
        bridge.screenAppeared(me: harness.model.me, games: harness.model.games)

        bridge.receive(#"{"t":"start","req":1}"#)
        #expect(await Self.within(10) { harness.server.requests("event_boss_start").count == 1 })
        bridge.receive(#"{"t":"start","req":2}"#)
        #expect(await Self.within(10) { harness.server.requests("event_boss_start").count == 2 })
        // 늦은 첫 답(tries 1)까지 스토어에 닿을 때까지 — 닿기 전에 잡기를 보내면 이 시험이 아무것도 못 잰다.
        #expect(await Self.within(10) { harness.model.me.santaBossState?.tries == 1 }, "늦은 첫 시작 답이 스토어에 안 닿았다")
        try await Task.sleep(for: .milliseconds(100))
        bridge.receive(#"{"t":"clear","stats":{"hits":3,"shots":9}}"#)
        #expect(await Self.within(10) { harness.server.requests("event_boss_clear").count == 1 }, "잡기가 서버로 안 갔다")
        let clear = try #require(harness.server.requests("event_boss_clear").last?.jsonBody)
        #expect(clear["p_token"] as? String == "t-new", "늦게 온 앞 시작의 표가 마지막 시작의 표를 덮었다: \(clear)")
    }

    /// 시간으로 기다린다(스텁 답이 다른 줄에서 늦게 온다 — 차례 수로 기다리는 `baseWaitUntil` 은 짧다).
    private static func within(_ seconds: Double, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test("소스(검토 ②): 아이폰 화면은 같은 웹뷰 만들기 · 홈 막대 몸짓 미룸을 쓰고, 화면 배선은 다리 함수 넷만 부른다(주석 걷고 · 띄어쓰기 접고)")
    func screenUsesSharedWebKit() throws {
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/SantaBossScreen.swift")
        let flat = screen.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(flat.contains("SantaBossWebKit.makeWebView(bridge: bridge, proxy: context.coordinator"))
        #expect(flat.contains(".defersSystemGestures(on: .all)"))
        #expect(flat.contains("web.navigationDelegate = proxy"))
        // 화면 배선 넷 — 한 줄이라도 끊기면(지우거나 다른 것을 부르면) 빨강.
        #expect(flat.contains("if bridge.showsFallbackClose { SantaBossFallbackClose { bridge.fallbackCloseTapped() } }"), "예비 ✕ 가 닫기 길을 안 부른다")
        #expect(flat.contains("Button(action: action) {"), "예비 ✕ 단추가 받은 동작을 안 쓴다")
        #expect(flat.contains(".onAppear { bridge.screenAppeared(me: me, games: games) }"), "판 화면이 뜰 때 다리 배선(닫기 길 · 예비 ✕ 시계)을 안 부른다")
        #expect(flat.contains(".onDisappear { bridge.screenDisappeared(me: me, games: games) }"), "판 화면이 내려갈 때 정리를 안 부른다")
        #expect(flat.contains("@Environment(\\.scenePhase) private var scenePhase"))
        #expect(flat.contains(".onChange(of: scenePhase) { _, phase in bridge.scenePhaseChanged(isActive: phase == .active) }"), "앱이 뒤로 갈 때 판을 멈추지 않는다")
        // 화면이 다리 속을 직접 만지지 않는다(배선이 함수 밖으로 새면 맥 시험이 못 잰다).
        for leak in ["bridge.onClose", "bridge.me =", "bridge.armFallback()", "bridge.send(", "bridge.close()"] {
            #expect(!flat.contains(leak), "화면이 다리 속을 직접 만진다: \(leak)")
        }
    }
}
