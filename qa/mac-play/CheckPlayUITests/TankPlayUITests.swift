import CoreGraphics
import Foundation
import XCTest

/// 맥 게임 '실제 조작 한 판' — 혼자 탱크(대표 #d_zOfZdIJc7LQD · 상시 규칙 r_aApYP6hSxReM ①).
///
/// **GitHub 클라우드 맥에서만 돈다**(`.github/workflows/mac-play-qa.yml`). 진짜 커서 · 키보드를 잡으므로 대표 맥에서 돌리지 않는다.
/// 앱은 `--check-play-probe tank` 로 띄워 로그인 없이 탱크 창을 열고, 판 칸의 손쉬운 사용 값으로 엔진 상태를 읽는다
/// (`Sources/check/CheckPlayProbe.swift`). 입력은 둘 다 OS 이벤트다:
///  · XCUITest 의 키 누름(`typeKey` — 눌렀다 바로 뗌) · 마우스 이동(`hover`) · 클릭(`click`)
///  · 키를 **누르고 있기**는 XCUITest 에 없어서 CGEvent(키 내림 → 기다림 → 키 올림)로 넣는다 — 사람이 W 를 꾹 누르는 길.
/// 매 걸음 화면을 찍어 첨부하고(판정 자료), 마지막에 조작별 확인표를 글로 붙인다.
final class TankPlayUITests: XCTestCase {
    @MainActor
    func testTankSoloFullRound() throws {
        let env = ProcessInfo.processInfo.environment
        guard let appPath = env["CHECK_APP_PATH"], !appPath.isEmpty else {
            XCTFail("CHECK_APP_PATH 가 없다(워크플로가 TEST_RUNNER_CHECK_APP_PATH 로 준다)")
            return
        }
        let app = XCUIApplication(url: URL(fileURLWithPath: appPath))
        var arguments = ["--check-play-probe", "tank"]
        if let log = env["CHECK_PLAY_LOG"], !log.isEmpty { arguments += ["--check-play-log", log] }
        app.launchArguments = arguments
        app.launch()

        let run = TankPlayRun(app: app, test: self, roundSeconds: Double(env["CHECK_PLAY_ROUND_SECONDS"] ?? "") ?? 480,
                              logPath: env["CHECK_PLAY_LOG"])
        defer { run.attachReport() }
        run.play()
        // 조작을 하나도 못 해 봤으면 통과가 아니다(12-22 둘째 실행: 시작 카드를 못 읽고 조용히 '통과'로 끝났다).
        if run.table.isEmpty { XCTFail("조작을 하나도 못 해 봤다 — 순서 기록을 보라") }
    }
}

/// 한 판을 두는 순서(출시마다 같다). 결과 · 근거는 `lines` 와 첨부 화면으로 남는다.
@MainActor
final class TankPlayRun {
    let app: XCUIApplication
    unowned let test: XCTestCase
    let roundSeconds: Double
    /// 앱이 0.2초마다 상태를 적는 기록 파일(`--check-play-log`). 손쉬운 사용으로 못 읽을 때 셋째 길.
    let logPath: String?
    let started = Date()
    /// 상태를 실제로 읽은 길(보고에 싣는다).
    private(set) var channel = ""
    private var dumped = false
    private(set) var lines: [String] = []
    /// 조작별 확인표(조작 → 결과 한 줄).
    private(set) var table: [(control: String, ok: Bool, detail: String)] = []
    private var shot = 0

    init(app: XCUIApplication, test: XCTestCase, roundSeconds: Double, logPath: String?) {
        self.app = app
        self.test = test
        self.roundSeconds = roundSeconds
        self.logPath = logPath
    }

    var board: XCUIElement { app.descendants(matching: .any)["tank-board"] }

    // MARK: 순서

    func play() {
        guard board.waitForExistence(timeout: 60) else {
            fail("판 칸(tank-board)을 60초 안에 못 찾음 — 창이 안 열렸거나 손쉬운 사용 트리에 없다")
            snap("no-board")
            return
        }
        note("판 칸 찾음 — 화면 자리 \(board.frame)")
        guard let ready = waitFor("시작 카드", timeout: 15, { $0.isProbe }) else {
            fail("판 상태를 못 읽음 — 손쉬운 사용 값 · 이름 · 앱 기록 파일 셋 다 비었다")
            snap("no-state")
            return
        }
        note("시작: \(ready.summary)")
        snap("ready")

        // 판 켜기 — 시작 카드 클릭(단추 밖 클릭 = 이어하기/처음부터, 설계서 §6).
        board.click()
        let begun = waitFor("판이 켜짐(intro/playing)", timeout: 5, { ["intro", "playing"].contains($0.phase) })
        record("판 켜기(판 클릭)", ok: begun != nil, detail: begun.map { "→ \($0.phase)" } ?? "안 켜짐: \(state().summary)")
        guard begun != nil else { snap("not-started"); return }
        snap("started")

        checkMoves()
        checkAimAndFire()
        checkMine()
        playToEnd()
    }

    /// 네 방향 — 누름 15번(XCUITest) · 0.6초 누르고 있기(CGEvent) 둘 다 재고, 같은 축에서 한쪽이라도 그 방향으로 가면 통과.
    private func checkMoves() {
        let keys: [(name: String, char: String, code: CGKeyCode, dx: Int, dy: Int)] = [
            ("D 오른쪽", "d", 2, 1, 0), ("A 왼쪽", "a", 0, -1, 0), ("S 아래", "s", 1, 0, 1), ("W 위", "w", 13, 0, -1),
        ]
        var bestX = 0, bestY = 0
        for k in keys {
            guard let b1 = waitFor("판이 도는 중", timeout: 10, { $0.phase == "playing" }) else {
                record("이동 \(k.name)", ok: false, detail: "판이 안 도는 중이라 못 눌러 봄: \(state().summary)")
                continue
            }
            for _ in 0..<15 { app.typeKey(k.char, modifierFlags: []) }
            settle(0.15)
            let tap = state().progress(from: b1, dx: k.dx, dy: k.dy)
            guard let b2 = waitFor("판이 도는 중", timeout: 10, { $0.phase == "playing" }) else { continue }
            holdKey(k.code, seconds: 0.6)
            settle(0.15)
            let after = state()
            let hold = after.progress(from: b2, dx: k.dx, dy: k.dy)
            let best = max(tap ?? 0, hold ?? 0)
            if k.dx != 0 { bestX = max(bestX, best) } else { bestY = max(bestY, best) }
            record("이동 \(k.name)", ok: best > 0,
                   detail: "누름 15번 \(tap.map(String.init) ?? "판 바뀜")u · 0.6초 누르고 있기 \(hold.map(String.init) ?? "판 바뀜")u (\(b1.fields["meU"] ?? "?") → \(after.fields["meU"] ?? "?"))")
            snap("move-\(k.char)")
        }
        if bestX <= 0 { fail("좌우 키를 눌러도 탱크가 옆으로 안 움직였다") }
        if bestY <= 0 { fail("위아래 키를 눌러도 탱크가 위아래로 안 움직였다") }
    }

    /// 마우스로 적을 겨누고(hover) 클릭해 쏜다 — 포탑 방향이 바뀌고 내 포탄이 나가야 한다.
    private func checkAimAndFire() {
        var aimed = false, fired = false
        for attempt in 1...3 {
            guard let s = waitFor("판이 도는 중", timeout: 10, { $0.phase == "playing" }) else { break }
            let target = s.nearestFoe ?? CGPoint(x: 60 + 120 * attempt, y: 60)
            point(target).hover()
            settle(0.25)
            let hovered = state()
            if hovered.aim != s.aim { aimed = true }
            point(target).click()
            let shotState = waitFor("내 포탄이 나감", timeout: 1.5, { $0.myShells > hovered.myShells || ($0.nextShell > hovered.nextShell && $0.myShells > 0) })
            snap("fire-\(attempt)")
            note("겨눔 \(attempt): 과녁 \(Int(target.x)),\(Int(target.y)) · 포탑 \(s.aim) → \(hovered.aim) · 내 포탄 \(shotState?.myShells ?? 0)")
            if shotState != nil { fired = true }
            if aimed && fired { break }
        }
        record("겨누기(마우스 이동)", ok: aimed, detail: aimed ? "포탑 방향이 바뀜" : "포탑 방향이 안 바뀜")
        record("쏘기(클릭)", ok: fired, detail: fired ? "내 포탄이 판에 나옴" : "클릭해도 내 포탄이 안 나옴")
        if !aimed { fail("마우스를 옮겨도 포탑이 안 돌았다") }
        if !fired { fail("클릭해도 포탄이 안 나갔다") }
    }

    /// 스페이스 = 지뢰.
    private func checkMine() {
        guard let s = waitFor("판이 도는 중", timeout: 10, { $0.phase == "playing" }) else {
            record("지뢰(스페이스)", ok: false, detail: "판이 안 도는 중이라 못 눌러 봄: \(state().summary)")
            fail("지뢰를 못 눌러 봤다(판이 안 돎)")
            return
        }
        app.typeKey(" ", modifierFlags: [])
        let placed = waitFor("지뢰가 놓임", timeout: 1.5, { $0.myMines > s.myMines })
        snap("mine")
        record("지뢰(스페이스)", ok: placed != nil, detail: placed != nil ? "지뢰 \(s.myMines) → \(placed!.myMines)" : "지뢰가 안 놓임")
        if placed == nil { fail("스페이스를 눌러도 지뢰가 안 놓였다") }
    }

    /// 판이 끝날 때까지 — 가까운 적을 겨눠 쏘고, 세 걸음마다 한 방향을 0.35초 누르고 있는다(같은 순서 · 매번 같음).
    private func playToEnd() {
        let deadline = Date().addingTimeInterval(roundSeconds)
        let moves: [CGKeyCode] = [2, 1, 0, 13]
        var step = 0, clicks = 0
        var last = state()
        while Date() < deadline {
            last = state()
            if last.phase == "result" { break }
            if last.phase == "playing" {
                if let foe = last.nearestFoe {
                    point(foe).click()
                    clicks += 1
                }
                if step % 3 == 0 { holdKey(moves[(step / 3) % moves.count], seconds: 0.35) }
            }
            if step % 12 == 0 {
                snap("round-\(step)")
                note("판 중: \(last.summary)")
            }
            step += 1
            settle(0.1)
        }
        last = state()
        snap(last.phase == "result" ? "result" : "timeout")
        note("끝: \(last.summary) · 클릭 \(clicks)번 · 걸음 \(step)")
        let ended = last.phase == "result"
        record("판 끝까지", ok: ended, detail: ended ? "결과 화면 · 점수 \(last.score) · \(last.stage)판까지" : "\(Int(roundSeconds))초 안에 안 끝남: \(last.summary)")
        if !ended { fail("\(Int(roundSeconds))초 안에 판이 안 끝났다") }
    }

    // MARK: 입력 · 읽기

    /// 판 상태 — 손쉬운 사용 값 → 손쉬운 사용 이름 → 앱 기록 파일 마지막 줄(0.2초 늦을 수 있다) 차례로 본다.
    /// 12-22 둘째 실행에서 값이 비어 왔다(맥 SwiftUI 묶음 칸의 값이 XCUITest 에 안 닿는 듯) — 그래서 길을 셋 두고, 된 길을 적는다.
    func state() -> TankState {
        if let v = board.value as? String, v.contains("phase=") { mark("손쉬운 사용 값"); return TankState(v) }
        let label = board.label
        if label.contains("phase=") { mark("손쉬운 사용 이름"); return TankState(label) }
        if let line = lastLogState() { mark("앱 기록 파일"); return TankState(line) }
        if !dumped {
            dumped = true
            note("상태 못 읽음 — 값=\(String(describing: board.value)) · 이름=\(label) · 기록=\(logPath ?? "없음") · 판 칸: \(String(board.debugDescription.prefix(1200)))")
        }
        return TankState("")
    }

    private func mark(_ c: String) {
        guard channel != c else { return }
        channel = c
        note("상태 읽는 길: \(c)")
    }

    /// 기록 파일 끝 8KB 에서 마지막 `state` 줄.
    private func lastLogState() -> String? {
        guard let logPath, let h = FileHandle(forReadingAtPath: logPath) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 8192 ? size - 8192 : 0)
        guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let st = obj["state"] as? String else { continue }
            return st
        }
        return nil
    }

    /// 판 상자 안 pt → 화면 좌표.
    func point(_ p: CGPoint) -> XCUICoordinate {
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    /// 키를 누르고 있기(CGEvent — 하드웨어 키보드와 같은 길). 이 과정에 이벤트 보내기 권한이 없으면 조용히 사라진다 — 결과는 상태로 잰다.
    func holdKey(_ code: CGKeyCode, seconds: Double) {
        let source = CGEventSource(stateID: .hidSystemState)
        CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: seconds)
        CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }

    func settle(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    @discardableResult
    func waitFor(_ what: String, timeout: TimeInterval, _ ok: (TankState) -> Bool) -> TankState? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let s = state()
            if ok(s) { return s }
            settle(0.05)
        } while Date() < deadline
        note("기다림 실패: \(what) — \(state().raw)")
        return nil
    }

    // MARK: 기록

    func note(_ text: String) {
        let line = String(format: "%7.2fs ", Date().timeIntervalSince(started)) + text
        lines.append(line)
        print("PLAY " + line)
    }

    func record(_ control: String, ok: Bool, detail: String) {
        table.append((control, ok, detail))
        note("[\(ok ? "됨" : "안 됨")] \(control) — \(detail)")
    }

    func fail(_ message: String) {
        note("실패: " + message)
        XCTFail(message)
    }

    func snap(_ label: String) {
        shot += 1
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = String(format: "%03d-%@", shot, label)
        attachment.lifetime = .keepAlways
        test.add(attachment)
        note("화면 \(attachment.name ?? label): \(state().raw)")
    }

    func attachReport() {
        var text = "# 혼자 탱크 — 실제 조작 한 판(클라우드 맥)\n\n상태 읽는 길: \(channel.isEmpty ? "못 읽음" : channel)\n\n## 조작별 확인표\n"
        for row in table { text += "- [\(row.ok ? "됨" : "안 됨")] \(row.control) — \(row.detail)\n" }
        text += "\n## 순서 기록\n" + lines.joined(separator: "\n") + "\n"
        let attachment = XCTAttachment(string: text)
        attachment.name = "play-report"
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
