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

@MainActor
private enum SBInput {
    static func js(_ web: WKWebView, _ script: String) async -> Any? { try? await web.evaluateJavaScript(script) }

    static func look(_ web: WKWebView) async -> [String: Any] {
        guard let text = await js(web, "JSON.stringify(Object.assign(__xg.st(), {stats: __xg.stats(), ptr: __xg.ptr(), right: !!__xg.keys.ArrowRight, ui: __xg.ui()}))") as? String,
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
}
