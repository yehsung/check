import AppKit
import Foundation
import SwiftUI
import Testing
import WebKit
@testable import check
@testable import CheckCore

// 산타 보스전 맥 — 사람이 하듯 실제 조작으로 한 판 끝까지(대표 상시 규칙 r_xIFgOU2arRYq · 12-21).
//
// 길: 미션 줄 [도전] 단추를 마우스로 누름 → 실제 게임 창(SantaBossWindowController) → 창에 키(← → 스페이스 · Esc) ·
//     마우스(움직임 · 누름) 이벤트를 넣는다. 이벤트는 AppKit 창(`sendEvent`) → WKWebView → 웹 DOM(keydown · pointermove ·
//     pointerdown)으로 가는 실제 입력 길이다 — 웹 갈고리로 조작하지 않는다. 웹 상태(`__xg.st`)는 '화면을 보는 눈'으로만 읽는다
//     (산타 · 내 위치). 판 시간도 실제 시간이다(웹의 requestAnimationFrame 이 돈다).
// 창: 시험 알파 0 · 마우스 통과 — 대표 화면에 안 보이고 화면의 마우스 · 키보드를 쓰지 않는다(입력은 창에 바로 넣는다).
// 이기는 판만 맞아도 하트가 안 줄게(god) 해 둔다 — 산타 세 단계 · 방패 · 잡기 · 서버 인정까지 입력 길을 끝까지 보려고.
// 지는 판은 그대로(맞으면 하트가 준다).
//
// 실시간이라 1~3분 걸린다 → CHECK_SANTA_BOSS_PLAY_DIR 이 있을 때만 돈다. 그 폴더에 판마다 화면 프레임 · 입력 기록 · 결과를 남긴다
// (영상은 make-play-video.py 가 만든다 · 결과는 출시 결재에 싣는다).
//
// 없으면 어떤 결함이 초록으로 지나가는가(스텁 · 갈고리 시험이 못 보는 것):
//  · 창이 키를 못 받는다(첫 응답자 · 포커스) → 스페이스로 시작이 안 된다.
//  · 화살표를 눌러도 아잉이가 안 움직인다 · 마우스를 움직여도 안 따라온다 · 클릭해도 안 던진다.
//  · 판 시계가 시험 창에서 안 간다(멈춤 · 가림 처리가 판을 얼린다).
//  · 멈춤 뒤 키 하나로 안 풀린다 · Esc · 닫기 단추로 안 닫힌다 · 다시 열면 앞 판이 남는다.

private let sbPlayDir: URL? = ProcessInfo.processInfo.environment["CHECK_SANTA_BOSS_PLAY_DIR"]
    .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

/// 창에 넣는 입력(사람 손 대신). 모든 입력은 기록에 남는다(영상 자막).
@MainActor
private final class SBHand {
    enum Key: UInt16 {
        case space = 49, left = 123, right = 124, escape = 53
        var chars: String {
            switch self {
            case .space: return " "
            case .left: return String(UnicodeScalar(0xF702)!)
            case .right: return String(UnicodeScalar(0xF703)!)
            case .escape: return "\u{1B}"
            }
        }
        var label: String {
            switch self {
            case .space: return "스페이스"
            case .left: return "←"
            case .right: return "→"
            case .escape: return "Esc"
            }
        }
    }

    let window: NSWindow
    let web: WKWebView
    let started = Date()
    private(set) var log: [(t: Double, what: String)] = []
    private(set) var counts: [String: Int] = [:]

    init(window: NSWindow, web: WKWebView) {
        self.window = window
        self.web = web
    }

    var now: Double { Date().timeIntervalSince(started) }

    func note(_ what: String) {
        log.append((now, what))
        counts[what, default: 0] += 1
    }

    func key(_ key: Key, down: Bool) {
        guard let event = NSEvent.keyEvent(with: down ? .keyDown : .keyUp, location: .zero, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                           context: nil, characters: key.chars, charactersIgnoringModifiers: key.chars,
                                           isARepeat: false, keyCode: key.rawValue) else { return }
        window.sendEvent(event)
        if down { note(key.label + (key == .left || key == .right ? " 누름" : "")) } else if key == .left || key == .right { note(key.label + " 뗌") }
    }

    func tap(_ key: Key) {
        self.key(key, down: true)
        self.key(key, down: false)
    }

    /// 게임 좌표(800×450) → 창 좌표.
    func point(gameX: Double, gameY: Double) -> NSPoint {
        let b = web.bounds
        let s = min(b.width / 800, b.height / 450)
        let ox = (b.width - 800 * s) / 2, oy = (b.height - 450 * s) / 2
        let x = ox + gameX * s, top = oy + gameY * s
        return web.convert(NSPoint(x: x, y: web.isFlipped ? top : b.height - top), to: nil)
    }

    /// 마우스는 웹뷰의 이벤트 처리기로 바로 넣는다. 시험 창은 활성 앱의 창이 아니라(시험 프로세스는 앞에 못 나온다) 창에 넣은 누름은
    /// AppKit 이 '창 활성화용 첫 클릭'으로 먹고(실측: 웹에 0건), 누르지 않은 움직임(호버)은 뒤쪽 창이라 WebKit 이 안 보낸다(실측: 0건 ·
    /// 키 창 흉내로도 0건). 실제 앱은 [도전]이 창을 앞으로 가져와 키 창이 되니 창 길 그대로 간다. 그래서 움직임은 누른 채 끌기로 잰다.
    func mouse(_ type: NSEvent.EventType, gameX: Double, gameY: Double = 330) {
        guard let event = NSEvent.mouseEvent(with: type, location: point(gameX: gameX, gameY: gameY), modifierFlags: [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: 1,
                                             pressure: type == .leftMouseUp ? 0 : 1) else { return }
        switch type {
        case .leftMouseDown: web.mouseDown(with: event); note("마우스 누름")
        case .leftMouseDragged: web.mouseDragged(with: event); note("마우스 끌기")
        case .leftMouseUp: web.mouseUp(with: event)
        default: break
        }
    }

    func click(gameX: Double, gameY: Double = 330) {
        mouse(.leftMouseDown, gameX: gameX, gameY: gameY)
        mouse(.leftMouseUp, gameX: gameX, gameY: gameY)
        note("클릭")
    }
}

/// 판 화면 프레임(0.1초마다) — 영상 재료.
@MainActor
private final class SBRecorder {
    let dir: URL?
    private var index = 0
    private var last = Date.distantPast
    private(set) var times: [Double] = []

    init(_ name: String) {
        dir = sbPlayDir?.appendingPathComponent(name, isDirectory: true)
        if let dir { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    }

    func frame(_ web: WKWebView, at t: Double, force: Bool = false) async {
        guard let dir, force || Date().timeIntervalSince(last) >= 0.1 else { return }
        last = Date()
        let config = WKSnapshotConfiguration()
        config.afterScreenUpdates = false
        guard let image = try? await web.takeSnapshot(configuration: config),
              let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { return }
        index += 1
        try? jpeg.write(to: dir.appendingPathComponent(String(format: "%05d.jpg", index)))
        times.append(t)
    }

    func save(log: [(t: Double, what: String)]) {
        guard let dir else { return }
        let rows: [[String: Any]] = log.map { ["t": $0.t, "what": $0.what] }
        let body: [String: Any] = ["frames": times, "inputs": rows]
        if let data = try? JSONSerialization.data(withJSONObject: body, options: [.prettyPrinted]) {
            try? data.write(to: dir.appendingPathComponent("log.json"))
        }
    }
}

@MainActor
private func sbJS(_ web: WKWebView, _ script: String) async -> Any? { try? await web.evaluateJavaScript(script) }

/// 화면을 보는 눈 — 판 상태.
@MainActor
private func sbLook(_ web: WKWebView) async -> [String: Any] {
    guard let text = await sbJS(web, "JSON.stringify(Object.assign(__xg.st(), {paused: __xg.paused(), stats: __xg.stats(), clr: __xg.clr(), tries: __xg.tries()}))") as? String,
          let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return [:] }
    return object
}

@MainActor
private func sbUntil(_ web: WKWebView, seconds: Double = 30, recorder: SBRecorder? = nil, hand: SBHand? = nil, quiet: Bool = false,
                     _ ok: ([String: Any]) -> Bool) async -> [String: Any] {
    let deadline = Date().addingTimeInterval(seconds)
    var look = await sbLook(web)
    while Date() < deadline {
        if ok(look) { return look }
        if let recorder, let hand { await recorder.frame(web, at: hand.now) }
        try? await Task.sleep(for: .milliseconds(40))
        look = await sbLook(web)
    }
    if !quiet { print("[santa-play] 기다림 실패 · 상태 \(look)") }
    return look
}

private func sbNum(_ look: [String: Any], _ key: String) -> Double { (look[key] as? NSNumber)?.doubleValue ?? .nan }
private func sbPhase(_ look: [String: Any]) -> String { look["phase"] as? String ?? "?" }

/// 지금 화면에서 누를 수 있는 곳(게임이 그리기와 누르기에 같이 쓰는 자리 · 12-22 B 판): skill [x,y,r] · geo.again/exit/start [x,y,w,h].
@MainActor
private func sbUI(_ web: WKWebView) async -> [String: Any] {
    guard let text = await sbJS(web, "JSON.stringify(__xg.ui())") as? String,
          let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return [:] }
    return object
}

private func sbCenter(_ ui: [String: Any], _ key: String) -> (x: Double, y: Double)? {
    guard let r = (ui["geo"] as? [String: Any])?[key] as? [NSNumber], r.count == 4 else { return nil }
    return (r[0].doubleValue + r[2].doubleValue / 2, r[1].doubleValue + r[3].doubleValue / 2)
}

@MainActor
@Suite(.serialized) struct SantaBossMacPlaythroughTests {
    @Test("실제 조작 한 판 — [도전] 마우스 · 스페이스 시작 · ← → 움직임 · 마우스 따라오기 · 클릭 · 던지기 단추 · 스페이스 던지기 · 잡기(서버 인정) · 지는 판 · 멈춤 · [다시 도전] · Esc · [나가기] · 닫기 단추",
          .enabled(if: sbPlayDir != nil, "CHECK_SANTA_BOSS_PLAY_DIR 이 있을 때만(실시간 1~3분)"))
    func playthrough() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let host = V0355WeeklyStoreTests.host("santa-boss-play")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            switch rpc {
            case "event_boss_state": return .init(body: SBFixture.stateOK)
            case "event_boss_start":
                return .init(body: SBFixture.state(tries: index + 1,
                                                   extra: #","status":"ok","token":"tok-play-\#(index + 1)","expires_at":"2026-12-22T12:30:00+09:00""#))
            case "event_boss_clear": return .init(body: SBFixture.clearOK)
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "santa-boss-play",
                                                clock: V0355Clock(Date(timeIntervalSince1970: 1_798_340_400)))
        await store.refreshSantaBossState()?.value
        let row = try #require(store.santaBossRow, "미션 줄이 없다")
        var summary: [String: Any] = [:]

        // ── 0) 미션 줄 [도전] — 마우스로 단추를 누른다(SwiftUI 단추 · 키가 될 수 없는 창).
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        try await Self.pressPlayButton(row: row, store: store)
        #expect(controller.isOpen, "[도전]을 눌러도 게임 창이 안 열렸다")
        let window = try #require(controller.window)
        let web = try #require(controller.webView)
        window.ignoresMouseEvents = true
        window.acceptsMouseMovedEvents = true
        // 시험 창은 알파 0 이라 WebKit 이 '가려진 창'으로 보고 판 시계(requestAnimationFrame)를 세운다(실측: 1초에 0초 · hidden).
        // 실제 앱 창은 화면에 보이니 시계가 간다 — 시험에서만 가림 감지를 꺼 '보이는 창'과 같게 한다(WebKit 시험용 설정 · 앱 코드는 그대로).
        let occlusion = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        try #require(web.responds(to: occlusion), "WebKit 가림 감지 설정이 없다")
        web.perform(occlusion, with: nil)
        window.orderFront(nil)
        // 컨트롤러가 웹뷰를 첫 응답자로 세웠다 — 열자마자 스페이스 · 화살표가 판에 간다(클릭 없이).
        #expect(window.firstResponder === web, "게임 창을 열었는데 웹뷰가 키를 받는 자리가 아니다 — 클릭 전엔 키가 안 먹는다")
        // 가림 감지를 끈 뒤 웹뷰 보임 상태를 한 번 다시 알린다(숨김 토글 — 실측: 이것만으로 hidden → visible · 판 시계 1초에 1초).
        // 숨기면 첫 응답자가 창으로 넘어가니 컨트롤러가 세운 대로 되돌린다.
        web.isHidden = true
        web.isHidden = false
        window.makeFirstResponder(web)
        let hand = SBHand(window: window, web: web)
        hand.note("[도전] 클릭")

        // ── 1) 첫 화면 · 판 시계가 실제로 가는가(시험 창에서 얼지 않는가).
        let ready = await sbUntil(web) { sbPhase($0) == "ready" && ($0["clk"] as? NSNumber) != nil }
        #expect(sbPhase(ready) == "ready")
        let clk0 = sbNum(await sbLook(web), "clk")
        try? await Task.sleep(for: .milliseconds(1000))
        let clk1 = sbNum(await sbLook(web), "clk")
        let visibility = await sbJS(web, "document.visibilityState") as? String ?? "?"
        print("[santa-play] 판 시계 1초에 \(clk1 - clk0) · 보임 \(visibility) · 창 보임 \(window.isVisible) · 가림 \(window.occlusionState.rawValue) · 앱 정책 \(NSApp.activationPolicy().rawValue) · 알파 \(window.alphaValue) · 화면 \(String(describing: window.screen?.frame))")
        try #require(clk1 - clk0 > 0.5, "판 시계가 실제 시간으로 안 간다(\(clk1 - clk0)초) — 보임 \(visibility)")
        summary["clockPerSecond"] = clk1 - clk0

        // ── 2) 이기는 판: 스페이스로 시작 → 마우스로 움직이고 클릭으로 던지기 → ← → 키로 움직이고 스페이스로 던지기 → 잡기.
        let win = SBRecorder("1-win")
        await win.frame(web, at: hand.now, force: true)
        hand.tap(.space)
        let playing = await sbUntil(web, recorder: win, hand: hand) { sbPhase($0) == "play" }
        #expect(sbPhase(playing) == "play", "스페이스로 판이 안 시작됐다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 1)
        _ = await sbJS(web, "__xg.god(true); 0")

        // 2-1 키 움직임 확인: → 0.6초 · ← 0.6초.
        let x0 = sbNum(await sbLook(web), "plx")
        hand.key(.right, down: true)
        _ = await sbUntil(web, seconds: 0.6, recorder: win, hand: hand, quiet: true) { _ in false }
        hand.key(.right, down: false)
        let x1 = sbNum(await sbLook(web), "plx")
        hand.key(.left, down: true)
        _ = await sbUntil(web, seconds: 0.6, recorder: win, hand: hand, quiet: true) { _ in false }
        hand.key(.left, down: false)
        let x2 = sbNum(await sbLook(web), "plx")
        print("[santa-play] 키 움직임 \(x0) → → \(x1) → ← \(x2)")
        #expect(x1 - x0 > 60, "→ 키로 안 움직였다(\(x0) → \(x1))")
        #expect(x1 - x2 > 60, "← 키로 안 움직였다(\(x1) → \(x2))")

        // 2-2 마우스: 누른 채 왼쪽으로 끌면 따라온다(누를 때 한 번 던짐) · 떼고 클릭하면 또 던진다.
        let px0 = sbNum(await sbLook(web), "plx")
        hand.mouse(.leftMouseDown, gameX: px0)
        for i in 1...10 {
            hand.mouse(.leftMouseDragged, gameX: px0 + (120 - px0) * Double(i) / 10)
            try? await Task.sleep(for: .milliseconds(30))
        }
        let followed = await sbUntil(web, seconds: 3, recorder: win, hand: hand) { abs(sbNum($0, "plx") - 120) < 20 }
        hand.mouse(.leftMouseUp, gameX: 120)
        #expect(abs(sbNum(followed, "plx") - 120) < 20, "마우스를 끌어도 안 따라온다(\(sbNum(followed, "plx")))")
        _ = await sbUntil(web, seconds: 0.3, recorder: win, hand: hand, quiet: true) { _ in false }
        let shotsBefore = ((await sbLook(web))["stats"] as? [String: Any])?["shots"] as? Int ?? 0
        hand.click(gameX: 120)
        let clicked = await sbUntil(web, seconds: 2, recorder: win, hand: hand) {
            (($0["stats"] as? [String: Any])?["shots"] as? Int ?? 0) > shotsBefore
        }
        #expect((((clicked["stats"] as? [String: Any])?["shots"] as? Int) ?? 0) > shotsBefore, "클릭해도 안 던졌다")

        // 2-2b 던지기 단추(오른쪽 아래 · 12-22 B 판): 마우스로 누르면 던진다. (맥은 마우스 자리 = 움직일 곳이라 자리는 따지지 않는다.)
        _ = await sbUntil(web, seconds: 0.3, recorder: win, hand: hand, quiet: true) { _ in false }
        let shotsBeforeSkill = ((await sbLook(web))["stats"] as? [String: Any])?["shots"] as? Int ?? 0
        let skill = try #require((await sbUI(web))["skill"] as? [NSNumber], "판 화면에 던지기 단추 자리가 없다")
        hand.click(gameX: skill[0].doubleValue, gameY: skill[1].doubleValue)
        hand.note("던지기 단추 클릭")
        let skilled = await sbUntil(web, seconds: 2, recorder: win, hand: hand) {
            (($0["stats"] as? [String: Any])?["shots"] as? Int ?? 0) > shotsBeforeSkill
        }
        #expect((((skilled["stats"] as? [String: Any])?["shots"] as? Int) ?? 0) > shotsBeforeSkill, "던지기 단추를 눌러도 안 던졌다")

        // 2-3 앞 8초는 마우스(따라가며 클릭), 그 뒤는 키(← → 로 산타 밑 · 스페이스 던지기)로 잡을 때까지.
        let winStarted = hand.now
        var holding: SBHand.Key?
        var lastThrow = 0.0
        var lastMove = 0.0
        var look = await sbLook(web)
        while sbPhase(look) == "play", hand.now - winStarted < 150 {
            let bx = sbNum(look, "bx"), px = sbNum(look, "plx")
            if hand.now - winStarted < 8 {
                // 누른 채 산타 밑으로 끌고, 0.25초마다 뗐다 눌러(클릭) 던진다.
                if hand.now - lastThrow > 0.25 { hand.mouse(.leftMouseUp, gameX: bx); hand.mouse(.leftMouseDown, gameX: bx); lastThrow = hand.now }
                else if hand.now - lastMove > 0.08 { hand.mouse(.leftMouseDragged, gameX: bx); lastMove = hand.now }
                if hand.now - winStarted >= 7.9 { hand.mouse(.leftMouseUp, gameX: bx) }
            } else {
                let want: SBHand.Key? = abs(bx - px) < 16 ? nil : (bx > px ? .right : .left)
                if want != holding {
                    if let holding { hand.key(holding, down: false) }
                    if let want { hand.key(want, down: true) }
                    holding = want
                }
                if hand.now - lastThrow > 0.18, abs(bx - px) < 50 { hand.tap(.space); lastThrow = hand.now }
            }
            await win.frame(web, at: hand.now)
            try? await Task.sleep(for: .milliseconds(25))
            look = await sbLook(web)
        }
        if let holding { hand.key(holding, down: false) }
        #expect(sbPhase(look) == "capture" || sbPhase(look) == "won", "150초 안에 못 잡았다 — \(sbPhase(look)) · 기운 \(sbNum(look, "hp"))")
        let won = await sbUntil(web, seconds: 30, recorder: win, hand: hand) {
            sbPhase($0) == "won" && (($0["clr"] as? [String: Any])?["status"] as? String) == "ok"
        }
        #expect(sbPhase(won) == "won" && ((won["clr"] as? [String: Any])?["status"] as? String) == "ok", "잡은 뒤 서버 인정이 안 왔다")
        for _ in 0..<15 { await win.frame(web, at: hand.now); try? await Task.sleep(for: .milliseconds(100)) }
        let wonUI = await sbUI(web)
        #expect(wonUI["scr"] as? String == "vic" && sbCenter(wonUI, "again") != nil && sbCenter(wonUI, "exit") != nil,
                "잡은 뒤 VICTORY 화면 · [다시 도전] · [나가기] 단추가 없다 — \(wonUI)")
        let clear = try #require(GomokuStubProtocol.calls(host: host, rpc: "event_boss_clear").first?.json)
        #expect(clear["p_token"] as? String == "tok-play-1", "시작 표가 아닌 표로 잡았다")
        #expect(store.santaBossRow?.owned == true, "잡은 뒤 미션 줄이 '이미 잡았어요'로 안 바뀌었다")
        let winStats = won["stats"] as? [String: Any] ?? [:]
        summary["win"] = ["seconds": sbNum(won, "ft"), "shots": winStats["shots"] ?? 0, "hits": winStats["hits"] ?? 0,
                          "realSeconds": hand.now - winStarted]
        win.save(log: hand.log)

        // ── 3) 지는 판: 스페이스로 다시 → 산타 밑을 따라가며 던지되 피하지 않는다 → 하트 다 잃음. 도중에 멈춤 · 키로 풀기.
        let lose = SBRecorder("2-lose")
        let loseStartLog = hand.log.count
        _ = await sbJS(web, "__xg.god(false); 0")
        hand.tap(.space)
        let playing2 = await sbUntil(web, recorder: lose, hand: hand) { sbPhase($0) == "play" }
        #expect(sbPhase(playing2) == "play", "다시 하기(스페이스)가 판으로 안 이어졌다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 2)
        _ = await sbUntil(web, seconds: 2, recorder: lose, hand: hand, quiet: true) { _ in false }

        // 3-1 멈춤: 창이 키를 잃음(다른 앱을 누름) → '잠깐 멈췄어요' · 판 시계 멈춤 → 스페이스 한 번으로 풀림(던지지 않음).
        controller.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
        hand.note("다른 창 누름(멈춤)")
        let paused = await sbUntil(web, seconds: 3, recorder: lose, hand: hand) { ($0["paused"] as? Bool) == true }
        #expect((paused["paused"] as? Bool) == true, "창이 키를 잃어도 안 멈췄다")
        let frozen0 = sbNum(paused, "clk")
        _ = await sbUntil(web, seconds: 1.2, recorder: lose, hand: hand, quiet: true) { _ in false }
        let frozen1 = await sbLook(web)
        #expect(sbNum(frozen1, "clk") == frozen0, "멈춤인데 판 시계가 갔다")
        let shotsAtPause = (frozen1["stats"] as? [String: Any])?["shots"] as? Int ?? 0
        hand.tap(.space)
        let resumed = await sbUntil(web, seconds: 3, recorder: lose, hand: hand) { ($0["paused"] as? Bool) == false }
        #expect((resumed["paused"] as? Bool) == false, "스페이스로 멈춤이 안 풀렸다")
        #expect(((resumed["stats"] as? [String: Any])?["shots"] as? Int ?? 0) == shotsAtPause, "멈춤을 푸는 스페이스가 눈덩이를 던졌다")
        summary["pause"] = ["frozen": sbNum(frozen1, "clk") == frozen0, "resumedBySpace": (resumed["paused"] as? Bool) == false]

        let loseStarted = hand.now
        look = await sbLook(web)
        holding = nil
        while sbPhase(look) == "play", hand.now - loseStarted < 150 {
            let bx = sbNum(look, "bx"), px = sbNum(look, "plx")
            let want: SBHand.Key? = abs(bx - px) < 16 ? nil : (bx > px ? .right : .left)
            if want != holding {
                if let holding { hand.key(holding, down: false) }
                if let want { hand.key(want, down: true) }
                holding = want
            }
            if hand.now - lastThrow > 0.3 { hand.tap(.space); lastThrow = hand.now }
            await lose.frame(web, at: hand.now)
            try? await Task.sleep(for: .milliseconds(25))
            look = await sbLook(web)
        }
        if let holding { hand.key(holding, down: false) }
        #expect(sbPhase(look) == "lost", "150초 안에 안 졌다 — \(sbPhase(look)) · 하트 \(sbNum(look, "hearts"))")
        for _ in 0..<15 { await lose.frame(web, at: hand.now); try? await Task.sleep(for: .milliseconds(100)) }
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_clear") == 1, "진 판이 잡기를 보냈다")
        summary["lose"] = ["seconds": sbNum(look, "ft"), "hpLeft": sbNum(look, "hp"), "max": sbNum(look, "max"), "realSeconds": hand.now - loseStarted]
        lose.save(log: Array(hand.log[loseStartLog...]))

        // ── 4) 진 판 [다시 도전] 단추(마우스) → 판 → Esc 로 닫기 → [도전] 다시 → 새 첫 화면 → 스페이스 → 진 판 [나가기] 단추로 닫기 → [도전] 다시 → 창 닫기 단추.
        let close = SBRecorder("3-close")
        let closeStartLog = hand.log.count
        _ = await sbUntil(web, seconds: 1.2, recorder: close, hand: hand, quiet: true) { _ in false }
        let lostUI = await sbUI(web)
        let againAt = try #require(sbCenter(lostUI, "again"), "진 판 화면에 [다시 도전] 단추가 없다 — \(lostUI)")
        #expect(sbCenter(lostUI, "exit") != nil, "진 판 화면에 [나가기] 단추가 없다")
        hand.click(gameX: againAt.x, gameY: againAt.y)
        hand.note("[다시 도전] 단추 클릭")
        let playing3 = await sbUntil(web, recorder: close, hand: hand) { sbPhase($0) == "play" }
        #expect(sbPhase(playing3) == "play", "[다시 도전] 단추로 판이 안 시작됐다")
        _ = await sbUntil(web, seconds: 1.5, recorder: close, hand: hand, quiet: true) { _ in false }
        hand.tap(.escape)
        let deadline = Date().addingTimeInterval(5)
        while controller.isOpen, Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(!controller.isOpen, "Esc 로 안 닫혔다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 3)
        try await Self.pressPlayButton(row: try #require(store.santaBossRow), store: store)
        hand.note("[도전] 클릭(다시 열기)")
        #expect(controller.isOpen, "다시 [도전]으로 안 열렸다")
        let fresh = await sbUntil(web, recorder: close, hand: hand) { sbPhase($0) == "ready" && sbNum($0, "clk") < 3 }
        #expect(sbPhase(fresh) == "ready", "다시 열었는데 앞 판이 남았다 — \(sbPhase(fresh))")
        // 다시 연 창도 시험 창이라 보임 상태를 한 번 더 알린다(위 0) 과 같은 까닭).
        web.isHidden = true
        web.isHidden = false
        window.makeFirstResponder(web)
        hand.tap(.space)
        let playing4 = await sbUntil(web, recorder: close, hand: hand) { sbPhase($0) == "play" }
        #expect(sbPhase(playing4) == "play", "다시 연 창에서 스페이스로 판이 안 시작됐다")
        _ = await sbJS(web, "__xg.setHearts(1); 0")
        let lost2 = await sbUntil(web, seconds: 60, recorder: close, hand: hand) { sbPhase($0) == "lost" }
        #expect(sbPhase(lost2) == "lost", "하트 하나로 60초 안에 안 졌다")
        _ = await sbUntil(web, seconds: 1.2, recorder: close, hand: hand, quiet: true) { _ in false }
        let exitAt = try #require(sbCenter(await sbUI(web), "exit"), "진 판 화면에 [나가기] 단추가 없다")
        hand.click(gameX: exitAt.x, gameY: exitAt.y)
        hand.note("[나가기] 단추 클릭")
        let exitDeadline = Date().addingTimeInterval(5)
        while controller.isOpen, Date() < exitDeadline { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(!controller.isOpen, "[나가기] 단추로 안 닫혔다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 4)
        try await Self.pressPlayButton(row: try #require(store.santaBossRow), store: store)
        hand.note("[도전] 클릭(또 열기)")
        #expect(controller.isOpen, "또 [도전]으로 안 열렸다")
        _ = await sbUntil(web, recorder: close, hand: hand) { sbPhase($0) == "ready" && sbNum($0, "clk") < 3 }
        for _ in 0..<10 { await close.frame(web, at: hand.now); try? await Task.sleep(for: .milliseconds(100)) }
        let closeButton = try #require(window.standardWindowButton(.closeButton))
        closeButton.performClick(nil)
        hand.note("창 닫기 단추")
        #expect(!controller.isOpen, "닫기 단추로 안 닫혔다")
        close.save(log: Array(hand.log[closeStartLog...]))

        summary["inputs"] = hand.counts
        if let dir = sbPlayDir, let data = try? JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: dir.appendingPathComponent("summary.json"))
        }
        print("[santa-play] 요약 \(summary)")
    }

    /// 미션 줄을 키가 될 수 없는 창(실제 메뉴 팝오버와 같은 처지)에 얹고 [도전] 단추를 마우스로 누른다.
    static func pressPlayButton(row: SantaBossRowModel, store: WorkTimerStore) async throws {
        var context = MissionClaimContext()
        context.santaBoss = row
        context.playSantaBoss = { store.openSantaBoss() }
        let size = NSSize(width: 292, height: 56)
        let hosting = NSHostingView(rootView: SantaBossRowView(row: row).frame(width: size.width, height: size.height)
            .environment(\.missionClaim, context).environment(\.colorScheme, .dark))
        hosting.frame = NSRect(origin: .zero, size: size)
        let probe = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        probe.isReleasedWhenClosed = false
        probe.alphaValue = 0
        probe.ignoresMouseEvents = true
        probe.contentView = hosting
        probe.orderFront(nil)
        defer { probe.orderOut(nil) }
        hosting.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(150))
        for x in [257.0, 262, 252, 247, 267] where !SantaBossWindowController.shared.isOpen {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: size.height / 2), modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: probe.windowNumber,
                                                            context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                probe.sendEvent(event)
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
    }
}
