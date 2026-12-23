import AppKit
import Foundation
import Testing
import WebKit
@testable import check
@testable import CheckCore

// 산타 보스전 맥 — '화면 입력이 게임 엔진까지 가는가'(대표 상시 규칙 r_xstqW2MNqxbG · 12-22). 전체 시험에서 늘 돈다(실시간 판 없이 몇 초).
//
// 실제 게임 창(SantaBossWindowController) · 번들 santa-boss.html 에 키는 창(`sendEvent`) → 첫 응답자 웹뷰 → DOM keydown 으로,
// 마우스는 웹뷰 이벤트 처리기 → DOM pointerdown 으로 넣고, 엔진 상태(`__xg`)가 바뀌었는지만 본다. 판 시간은 엔진 한 걸음(`__xg.step`)으로
// 민다(던지기 쉼 · 진 뒤 0.9초) — 입력 길은 그대로다. 알파 0 시험 창은 WebKit 이 '안 보임'으로 알려 판이 멈출 수 있어(실측) 밀 때 멈춤을 푼다. 실시간 한 판(영상)은 SantaBossMacPlaythroughTests(CHECK_SANTA_BOSS_PLAY_DIR).
//
// 없으면 초록으로 지나가는 결함: 창을 열었는데 키가 웹으로 안 간다(첫 응답자) · 스페이스로 시작이 안 된다 · 화살표가 엔진 키 상태에 안 닿는다 ·
// 클릭이 던지기 · 움직일 곳에 안 닿는다 · 던지기 단추 · [다시 도전] · [나가기] 단추 자리와 누르는 자리가 어긋난다.
// 둘째 시험(창 고리 · 입력 연결 검토 F1 · F2 · F3 · C3 · B-N1 · B-X4 · 12-22): 미니게임 창을 띄워 둔 채 누른 스페이스를 미니게임이 삼킨다 ·
// 키가 깃발만 서고 아잉이는 안 움직인다 · 마우스로 [던지기] 단추에 가는 동안 아잉이가 끌려간다 · 창이 키를 잃어도 판이 안 멈춘다 ·
// Esc · 빨간 닫기가 안 닫는다 · 다시 연 창이 옛 판 · 옛 도전 수를 보인다 · VICTORY [나가기] 가 안 닫는다 · 출시 판 창이 마우스를 통과시킨다.

@MainActor
enum SBInput {
    static func js(_ web: WKWebView, _ script: String) async -> Any? { try? await web.evaluateJavaScript(script) }

    static func look(_ web: WKWebView) async -> [String: Any] {
        guard let text = await js(web, "JSON.stringify(Object.assign(__xg.st(), {stats: __xg.stats(), ptr: __xg.ptr(), right: !!__xg.keys.ArrowRight, ui: __xg.ui(), paused: __xg.paused(), tries: __xg.tries(), old: !!window.__oldPage}))") as? String,
              let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return [:] }
        return object
    }

    static func until(_ web: WKWebView, seconds: Double = 30, _ ok: ([String: Any]) -> Bool) async -> [String: Any] {
        let deadline = Date().addingTimeInterval(seconds)
        var state = await look(web)
        while Date() < deadline, !ok(state) {
            try? await Task.sleep(for: .milliseconds(40))
            state = await look(web)
        }
        return state
    }

    static func phase(_ s: [String: Any]) -> String { s["phase"] as? String ?? "?" }
    static func shots(_ s: [String: Any]) -> Int { (s["stats"] as? [String: Any])?["shots"] as? Int ?? -1 }
    static func center(_ s: [String: Any], _ key: String) -> (x: Double, y: Double)? {
        guard let r = ((s["ui"] as? [String: Any])?["geo"] as? [String: Any])?[key] as? [NSNumber], r.count == 4 else { return nil }
        return (r[0].doubleValue + r[2].doubleValue / 2, r[1].doubleValue + r[3].doubleValue / 2)
    }

    static func key(_ window: NSWindow, code: UInt16, chars: String, down: Bool) {
        guard let event = NSEvent.keyEvent(with: down ? .keyDown : .keyUp, location: .zero, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                           context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)
        else { return }
        window.sendEvent(event)
    }

    /// 게임 좌표(800×450)를 마우스로 지나간다(버튼 안 누름). 맥은 호버가 아잉이를 움직인다.
    /// ★ 웹뷰 처리기(`mouseMoved`)로 넣은 호버는 시험 창에서 DOM 까지 안 간다 — 시험 실행은 앱이 활성이 아니라 WebKit 이 창을 '비활성'으로 보고(추정)
    /// 마우스 이동을 페이지에 안 넘긴다(실측 12-22: 움직일 곳 null 그대로 · 누름은 간다). 그래서 실제 WebKit 안에서 DOM 포인터 이벤트(마우스 · 버튼 없음)로 넣는다.
    /// AppKit → WebKit 호버 길은 클라우드 맥 실조작 몫(#d_zOfZdIJc7LQD).
    static func hover(_ web: WKWebView, gameX: Double, gameY: Double) async {
        _ = await js(web, """
            (()=>{const r=document.getElementById('c').getBoundingClientRect();
            document.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerType:'mouse',pointerId:1,buttons:0,
              clientX:r.left+\(gameX)/800*r.width,clientY:r.top+\(gameY)/450*r.height}));return 0;})()
            """)
    }

    static func ptr(_ s: [String: Any]) -> Double { (s["ptr"] as? NSNumber)?.doubleValue ?? -1 }

    static func waitClosed(_ controller: SantaBossWindowController) async {
        let deadline = Date().addingTimeInterval(5)
        while controller.isOpen, Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// 게임 좌표(800×450)를 눌렀다 뗀다 — 웹뷰 처리기로(시험 창은 앞에 못 나와 창에 넣은 첫 클릭은 AppKit 이 먹는다 · 플레이 시험과 같은 길).
    static func click(_ web: WKWebView, _ window: NSWindow, gameX: Double, gameY: Double) {
        let b = web.bounds, s = min(b.width / 800, b.height / 450)
        let x = (b.width - 800 * s) / 2 + gameX * s, top = (b.height - 450 * s) / 2 + gameY * s
        let p = web.convert(NSPoint(x: x, y: web.isFlipped ? top : b.height - top), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                                 pressure: type == .leftMouseDown ? 1 : 0) else { continue }
            if type == .leftMouseDown { web.mouseDown(with: event) } else { web.mouseUp(with: event) }
        }
    }
}

/// 산타 게임 창은 하나(SantaBossWindowController.shared)다. 스위트끼리는 병렬로 돌아 창 · 웹 판을 함께 쓰면 서로 판을 바꾼다
/// (실측 12-22: 화면 시험의 god · 다시 도전이 이 시험 판에 섞임 · 이 시험의 닫기가 화면 시험 판을 새로 읽힘). 창을 쓰는 시험은 차례로.
@MainActor
enum SantaBossWindowTurn {
    private static var busy = false
    static func take() async {
        while busy { try? await Task.sleep(for: .milliseconds(50)) }
        busy = true
    }
    static func release() { busy = false }
}

@MainActor
@Suite(.serialized) struct SantaBossMacInputTests {
    @Test("입력이 엔진까지 — 스페이스 시작 · → 키 · 클릭(움직일 곳 · 던지기) · 던지기 단추 · [다시 도전] · [나가기]")
    func inputReachesEngine() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let host = V0355WeeklyStoreTests.host("santa-boss-input")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            switch rpc {
            case "event_boss_state": return .init(body: SBFixture.stateOK)
            case "event_boss_start":
                return .init(body: SBFixture.state(tries: index + 1,
                                                   extra: #","status":"ok","token":"tok-in-\#(index + 1)","expires_at":"2026-12-22T12:30:00+09:00""#))
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "santa-boss-input",
                                                clock: V0355Clock(Date(timeIntervalSince1970: 1_798_340_400)))
        await store.refreshSantaBossState()?.value
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        store.openSantaBoss()
        let window = try #require(controller.window, "게임 창이 안 열렸다")
        let web = try #require(controller.webView)
        #expect(window.ignoresMouseEvents, "시험 창이 처음부터 마우스를 받는다 — 대표님 화면 클릭을 가로챌 수 있다")
        #expect(window.firstResponder === web, "창을 열었는데 웹뷰가 키를 받는 자리가 아니다")
        let ready = await SBInput.until(web) { SBInput.phase($0) == "ready" }
        try #require(SBInput.phase(ready) == "ready", "게임 첫 화면이 안 떴다 — \(ready)")

        // 키: 스페이스 → 서버 시작 → 판
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        let play = await SBInput.until(web, seconds: 15) { SBInput.phase($0) == "play" }
        #expect(SBInput.phase(play) == "play", "스페이스가 엔진에 안 닿았다(판이 안 시작) — \(SBInput.phase(play))")
        // 키: → 누름 · 뗌이 엔진 키 상태에 닿는다
        let arrow = String(UnicodeScalar(0xF703)!)
        SBInput.key(window, code: 124, chars: arrow, down: true)
        #expect((await SBInput.look(web))["right"] as? Bool == true, "→ 누름이 엔진에 안 닿았다")
        SBInput.key(window, code: 124, chars: arrow, down: false)
        #expect((await SBInput.look(web))["right"] as? Bool == false, "→ 뗌이 엔진에 안 닿았다")
        // 마우스: 빈 곳 클릭 → 움직일 곳 + 던지기
        let s0 = SBInput.shots(await SBInput.look(web))
        SBInput.click(web, window, gameX: 200, gameY: 300)
        let clicked = await SBInput.look(web)
        #expect(abs(((clicked["ptr"] as? NSNumber)?.doubleValue ?? -1) - 200) < 3, "클릭 자리가 엔진의 움직일 곳에 안 닿았다 — \(String(describing: clicked["ptr"]))")
        #expect(SBInput.shots(clicked) == s0 + 1, "클릭이 던지기에 안 닿았다")
        // 던지기 단추: 던지고 움직일 곳은 그대로
        _ = await SBInput.js(web, "__xg.step(0.2); 0")
        let skill = try #require((clicked["ui"] as? [String: Any])?["skill"] as? [NSNumber])
        SBInput.click(web, window, gameX: skill[0].doubleValue, gameY: skill[1].doubleValue)
        let skilled = await SBInput.look(web)
        #expect(SBInput.shots(skilled) == s0 + 2, "던지기 단추가 던지기에 안 닿았다")
        #expect(abs(((skilled["ptr"] as? NSNumber)?.doubleValue ?? -1) - 200) < 3, "던지기 단추를 눌렀는데 움직일 곳이 바뀌었다")
        // 진 판 → [다시 도전] 단추 → 새 판
        _ = await SBInput.js(web, "__xg.setHearts(1);for(let i=0;i<3600&&__xg.st().phase==='play';i++){if(__xg.paused())__xg.act();__xg.step(1/60);}__xg.step(1);0")
        let lost = await SBInput.look(web)
        let why = "\(lost["hearts"] ?? "?") · 멈춤 \(await SBInput.js(web, "__xg.paused()") ?? "?") · 보임 \(await SBInput.js(web, "document.visibilityState") ?? "?")"
        try #require(SBInput.phase(lost) == "lost", "엔진을 밀어도 안 졌다 — \(SBInput.phase(lost)) · 하트 \(why)")
        let again = try #require(SBInput.center(lost, "again"), "진 판에 [다시 도전] 단추가 없다")
        SBInput.click(web, window, gameX: again.x, gameY: again.y)
        let replay = await SBInput.until(web, seconds: 15) { SBInput.phase($0) == "play" }
        #expect(SBInput.phase(replay) == "play", "[다시 도전] 단추가 엔진에 안 닿았다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 2)
        // 진 판 → [나가기] 단추 → 창 닫힘
        _ = await SBInput.js(web, "__xg.setHearts(1);for(let i=0;i<3600&&__xg.st().phase==='play';i++){if(__xg.paused())__xg.act();__xg.step(1/60);}__xg.step(1);0")
        let lost2 = await SBInput.look(web)
        let exit = try #require(SBInput.center(lost2, "exit"), "진 판에 [나가기] 단추가 없다 — \(SBInput.phase(lost2))")
        SBInput.click(web, window, gameX: exit.x, gameY: exit.y)
        let deadline = Date().addingTimeInterval(5)
        while controller.isOpen, Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(!controller.isOpen, "[나가기] 단추가 창 닫기에 안 닿았다")
        #expect(!window.isVisible, "닫은 시험 창이 화면에 남았다")
    }

    @Test("창 고리 — 미니게임 창 양보 · 키로 움직임 · [던지기] 위 마우스 · 키 잃음 멈춤 → 이어 하기 · Esc 닫기 · 다시 열기 · 빨간 닫기 · VICTORY [나가기]")
    func windowLoopsReachEngine() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        // 출시 판 창은 마우스를 받는다 — 창 값은 시험에서 늘 참이라 함수 답으로 잰다(B-N1).
        #expect(!SantaBossWindowController.passesMouseThrough(runningTests: false), "출시 판 산타 창이 마우스를 통과시킨다 — 클릭이 안 먹는다")
        #expect(SantaBossWindowController.passesMouseThrough(runningTests: true), "시험 창이 마우스를 받는다 — 대표님 화면 클릭을 가로챌 수 있다")
        let host = V0355WeeklyStoreTests.host("santa-boss-loops")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            switch rpc {
            // 닫은 뒤 상태 다시 읽기(index ≥ 1)는 1.5초 늦게 온다 — 닫을 때 새로 읽힌 페이지가 그 전 값(10)으로 boot 를 받게 해서,
            // 다시 열 때 boot 를 새 값(11)으로 다시 보내는지(C3)를 가른다. 늦추지 않으면 고리를 지워도 초록이다(실측 12-22).
            case "event_boss_state": return .init(body: SBFixture.state(tries: 10 + index, extra: #","status":"ok""#), delay: index >= 1 ? 1.5 : 0)
            case "event_boss_start":
                return .init(body: SBFixture.state(tries: index + 1,
                                                   extra: #","status":"ok","token":"tok-lp-\#(index + 1)","expires_at":"2026-12-22T12:30:00+09:00""#))
            case "event_boss_clear": return .init(body: SBFixture.clearOK)
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "santa-boss-loops",
                                                clock: V0355Clock(Date(timeIntervalSince1970: 1_798_340_400)))
        await store.refreshSantaBossState()?.value
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        store.openSantaBoss()
        let window = try #require(controller.window, "게임 창이 안 열렸다")
        let web = try #require(controller.webView)
        let ready = await SBInput.until(web) { SBInput.phase($0) == "ready" }
        try #require(SBInput.phase(ready) == "ready", "게임 첫 화면이 안 떴다 — \(ready)")

        // 1) 미니게임 창 양보(F1): 산타 창으로 간 스페이스 · Esc 는 미니게임 키 모니터 몫이 아니다. 기준선 — 식별자 없는 창엔 양보하지 않는다.
        let unknown = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 20, height: 20), styleMask: [.borderless], backing: .buffered, defer: false)
        unknown.isReleasedWhenClosed = false
        unknown.alphaValue = 0
        unknown.ignoresMouseEvents = true
        unknown.orderFront(nil)
        defer { unknown.orderOut(nil) }
        #expect(window.identifier?.rawValue == SantaBossWindowController.windowIdentifier, "산타 창에 식별자가 없다")
        #expect(window.isVisible, "전제: 산타 창이 떠 있다")
        #expect(MiniGameSpaceKey.yieldsToOtherWindow(window, gameWindow: nil),
                "미니게임 창을 띄워 둔 채 산타 창에서 누른 스페이스를 미니게임이 삼킨다 — standaloneWindowIDs 에 산타 창이 빠졌다")
        #expect(!MiniGameSpaceKey.yieldsToOtherWindow(unknown, gameWindow: nil), "전제: 모르는 창에는 양보하지 않는다 — 참이면 위 단언이 아무것도 안 잰다")

        // 2) 키가 깃발만이 아니라 아잉이를 실제로 움직인다(F2)
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        let play = await SBInput.until(web, seconds: 15) { SBInput.phase($0) == "play" }
        try #require(SBInput.phase(play) == "play", "스페이스가 엔진에 안 닿았다 — \(SBInput.phase(play))")
        _ = await SBInput.js(web, "__xg.god(true);if(__xg.paused())__xg.act();0")
        let x0 = (await SBInput.look(web))["plx"] as? Double ?? -1
        let arrow = String(UnicodeScalar(0xF703)!)
        SBInput.key(window, code: 124, chars: arrow, down: true)
        _ = await SBInput.js(web, "for(let i=0;i<15;i++){if(__xg.paused())__xg.act();__xg.step(1/60);}0")
        SBInput.key(window, code: 124, chars: arrow, down: false)
        let x1 = (await SBInput.look(web))["plx"] as? Double ?? -1
        #expect(x1 > x0 + 20, "→ 키를 눌렀는데 아잉이가 안 움직였다 — \(x0) → \(x1)")

        // 3) 마우스: 빈 곳 호버는 따라가고, [던지기] 단추 위 호버는 아잉이를 끌지 않는다(F3)
        let skill = try #require(((await SBInput.look(web))["ui"] as? [String: Any])?["skill"] as? [NSNumber])
        await SBInput.hover(web, gameX: 300, gameY: 300)
        let hovered = await SBInput.until(web, seconds: 3) { abs(SBInput.ptr($0) - 300) < 3 }
        #expect(abs(SBInput.ptr(hovered) - 300) < 3, "마우스 호버가 엔진의 움직일 곳에 안 닿았다 — \(SBInput.ptr(hovered))")
        await SBInput.hover(web, gameX: skill[0].doubleValue, gameY: skill[1].doubleValue)
        await SBInput.hover(web, gameX: skill[0].doubleValue + 12, gameY: skill[1].doubleValue - 15)
        let onSkill = await SBInput.look(web)
        #expect(abs(SBInput.ptr(onSkill) - 300) < 3, "마우스가 [던지기] 단추 위에 있는데 아잉이가 끌려갔다 — \(SBInput.ptr(onSkill))")
        await SBInput.hover(web, gameX: 500, gameY: 300)
        #expect(abs(SBInput.ptr(await SBInput.look(web)) - 500) < 3, "단추를 벗어난 호버가 다시 안 따라간다")

        // 3-2) 웹뷰가 마지막 이동을 안 넘겨도 커서가 멎은 자리로 간다(12-23 클라우드 실조작: 들어온 자리만 오고 멎은 자리가 안 왔다)
        func screen(_ gameX: Double, _ gameY: Double) -> NSPoint {
            let s = web.bounds.width / 800
            let p = NSPoint(x: gameX * s, y: web.isFlipped ? gameY * s : web.bounds.height - gameY * s)
            return window.convertPoint(toScreen: web.convert(p, to: nil))
        }
        controller.cursorSeen(at: screen(640, 440))
        controller.cursorSeen(at: screen(160, 330))
        #expect(abs(SBInput.ptr(await SBInput.look(web)) - 500) < 3, "아직 움직이는 커서를 미리 넣었다")
        controller.cursorSeen(at: screen(160, 330))
        let settled = await SBInput.until(web, seconds: 3) { abs(SBInput.ptr($0) - 160) < 3 }
        #expect(abs(SBInput.ptr(settled) - 160) < 3, "커서가 멎었는데 아잉이의 갈 곳이 안 바뀌었다 — \(SBInput.ptr(settled))")
        // 멎은 [던지기] 단추 위 · 판 밖에서는 끌지 않는다
        for (x, y) in [(skill[0].doubleValue, skill[1].doubleValue), (400.0, 460.0)] {
            controller.cursorSeen(at: screen(x, y))
            controller.cursorSeen(at: screen(x, y))
        }
        #expect(abs(SBInput.ptr(await SBInput.look(web)) - 160) < 3, "단추 위 · 판 밖의 커서가 아잉이를 끌었다")
        // 스페이스(던지기)를 누른 뒤에도 멎은 자리로 간다(입력 연결 검토 12-23)
        controller.cursorSeen(at: screen(600, 300))
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        controller.cursorSeen(at: screen(600, 300))
        let thrown = await SBInput.until(web, seconds: 3) { abs(SBInput.ptr($0) - 600) < 3 }
        #expect(abs(SBInput.ptr(thrown) - 600) < 3, "스페이스로 던지자 멎은 자리를 안 넣었다 — \(SBInput.ptr(thrown))")
        // 창이 앞이 아닐 때 멎은 자리는 남겨 두었다가 앞에 오면 넣는다
        controller.cursorSeen(at: screen(240, 300), onGame: false)
        controller.cursorSeen(at: screen(240, 300), onGame: false)
        #expect(abs(SBInput.ptr(await SBInput.look(web)) - 600) < 3, "앞이 아닌 창에 커서 자리를 넣었다")
        controller.cursorSeen(at: screen(240, 300))
        let front = await SBInput.until(web, seconds: 3) { abs(SBInput.ptr($0) - 240) < 3 }
        #expect(abs(SBInput.ptr(front) - 240) < 3, "창이 다시 앞에 왔는데 멎은 자리를 안 넣었다 — \(SBInput.ptr(front))")
        // 옮기는 키(→)를 쓴 뒤에는 끌지 않는다 — 게임이 갈 곳을 비운다
        SBInput.key(window, code: 124, chars: arrow, down: true)
        _ = await SBInput.js(web, "for(let i=0;i<3;i++){if(__xg.paused())__xg.act();__xg.step(1/60);}0")
        SBInput.key(window, code: 124, chars: arrow, down: false)
        controller.cursorSeen(at: screen(700, 300))
        controller.cursorSeen(at: screen(700, 300))
        #expect(await SBInput.js(web, "__xg.ptr()===null") as? Bool == true, "옮기는 키를 쓴 뒤의 커서가 아잉이를 끌었다")

        // 4) 창이 키를 잃으면 판이 멈추고(앱 → 웹 pause), 스페이스로 이어 한다(던지지 않음)
        _ = await SBInput.js(web, "__xg.step(0.3);0")
        let shots0 = SBInput.shots(await SBInput.look(web))
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        let held = await SBInput.until(web, seconds: 3) { $0["paused"] as? Bool == true }
        #expect(held["paused"] as? Bool == true, "창이 키를 잃었는데 판이 안 멈췄다(앱 → 웹 pause)")
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        let resumed = await SBInput.look(web)
        #expect(await SBInput.js(web, "__xg.paused()") as? Bool == false, "멈춘 판이 스페이스로 안 이어진다")
        #expect(SBInput.shots(resumed) == shots0, "이어 하기 스페이스가 던지기까지 했다")

        // 5) Esc → 닫기 (옛 페이지에 표지를 남겨, 다시 열었을 때 새로 읽힌 페이지인지 가린다)
        _ = await SBInput.js(web, "window.__oldPage=1;0")
        SBInput.key(window, code: 53, chars: "\u{1b}", down: true)
        SBInput.key(window, code: 53, chars: "\u{1b}", down: false)
        await SBInput.waitClosed(controller)
        #expect(!controller.isOpen && !window.isVisible, "Esc 가 창을 안 닫았다")

        // 6) 다시 열기 → 새 판 첫 화면 · 키는 웹뷰 · 도전 수는 지금 서버 값(C3 — 닫을 때 미리 읽힌 페이지가 그때 값을 들고 있지 않게)
        let refreshed = Date().addingTimeInterval(5)
        while store.santaBossState?.tries != 11, Date() < refreshed { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(store.santaBossState?.tries == 11, "전제: 닫은 뒤 상태 다시 읽기")
        store.openSantaBoss()
        #expect(controller.isOpen && window.isVisible, "다시 열기가 창을 안 띄웠다")
        #expect(window.firstResponder === web, "다시 연 창의 키가 웹뷰로 안 간다")
        let reopened = await SBInput.until(web) { SBInput.phase($0) == "ready" && $0["old"] as? Bool == false }
        #expect(reopened["old"] as? Bool == false, "다시 연 창이 닫기 전 페이지 그대로다(새 판으로 안 읽힘)")
        #expect(SBInput.phase(reopened) == "ready", "다시 연 창이 새 판 첫 화면이 아니다 — \(SBInput.phase(reopened))")
        let tries = await SBInput.until(web, seconds: 3) { ($0["tries"] as? Int) == 11 }
        #expect(tries["tries"] as? Int == 11, "다시 연 창이 옛 도전 수를 보인다 — \(String(describing: tries["tries"]))")

        // 7) 빨간 닫기 단추 → 닫기 · 다시 열기
        try #require(window.standardWindowButton(.closeButton) != nil, "창에 닫기 단추가 없다")
        _ = await SBInput.js(web, "window.__oldPage=1;0")
        window.standardWindowButton(.closeButton)?.performClick(nil)
        await SBInput.waitClosed(controller)
        #expect(!controller.isOpen && !window.isVisible, "빨간 닫기 단추가 창을 안 닫았다")
        store.openSantaBoss()
        let reopened2 = await SBInput.until(web) { SBInput.phase($0) == "ready" && $0["old"] as? Bool == false }
        try #require(SBInput.phase(reopened2) == "ready" && reopened2["old"] as? Bool == false, "빨간 닫기 뒤 다시 연 창이 새 판 첫 화면이 아니다")
        #expect(window.firstResponder === web, "빨간 닫기 뒤 다시 연 창의 키가 웹뷰로 안 간다")

        // 8) 잡은 판 → VICTORY [나가기] 단추 → 창 닫힘(B-X4)
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        let play2 = await SBInput.until(web, seconds: 15) { SBInput.phase($0) == "play" }
        try #require(SBInput.phase(play2) == "play", "다시 연 창에서 스페이스로 판이 안 열렸다 — \(SBInput.phase(play2)) · 시작 \(GomokuStubProtocol.count(host: host, rpc: "event_boss_start")) · 첫 응답자 \(String(describing: window.firstResponder))")
        _ = await SBInput.js(web, """
            __xg.god(true);__xg.setHp(1);
            for(let i=0;i<3600&&__xg.st().phase==='play';i++){if(__xg.paused())__xg.act();__xg.setPtr(__xg.st().bx);if(i%9===0)__xg.act();__xg.step(1/60);}
            for(let i=0;i<200;i++)__xg.step(1/60);0
            """)
        let won = await SBInput.until(web, seconds: 15) { SBInput.center($0, "exit") != nil }
        let exit = try #require(SBInput.center(won, "exit"), "잡은 판에 [나가기] 단추가 없다 — \(SBInput.phase(won)) · \(String(describing: won["ui"]))")
        #expect((won["ui"] as? [String: Any])?["scr"] as? String == "vic", "잡은 판 결과가 VICTORY 화면이 아니다")
        _ = await SBInput.js(web, "__xg.step(1);0")
        SBInput.click(web, window, gameX: exit.x, gameY: exit.y)
        await SBInput.waitClosed(controller)
        #expect(!controller.isOpen && !window.isVisible, "VICTORY [나가기] 단추가 창을 안 닫았다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_clear") == 1, "잡기 호출이 한 번이 아니다")
    }
}

@Suite struct SantaBossCursorSettleTests {
    @Test("커서가 멎으면 한 번만 — 처음 본 자리 · 움직이는 중 · 이미 알린 자리는 안 알린다")
    func settlesOnce() {
        let a = CGPoint(x: 10, y: 10), b = CGPoint(x: 90, y: 10)
        let seen: [(point: CGPoint, onGame: Bool, tell: Bool, why: String)] = [
            (a, true, false, "처음 본 자리"), (a, true, false, "가만히 있던 커서"),
            (b, true, false, "움직이는 중"), (b, true, true, "멎은 자리"), (b, true, false, "이미 알린 자리"),
            (a, false, false, "창 밖에서 움직이는 중"), (a, false, false, "창 밖에서 멎음"), (a, true, true, "창이 다시 앞에 옴"), (a, true, false, "다시 알린 뒤"),
        ]
        var settle = SantaBossCursorSettle()
        for step in seen {
            let told = settle.sample(step.point, onGame: step.onGame)
            #expect(told == step.tell, "\(step.why): \(told ? "알렸다" : "안 알렸다")")
        }
    }
}
