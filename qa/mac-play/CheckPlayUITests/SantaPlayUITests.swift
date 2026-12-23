import CoreGraphics
import Foundation
import XCTest

/// 맥 산타 보스전 '실제 조작 한 판'(대표 #d_h7ztTnuhci5N · 상시 규칙 r_aApYP6hSxReM ①).
///
/// **GitHub 클라우드 맥에서만 돈다**(`.github/workflows/mac-play-qa.yml`). 진짜 커서 · 키보드를 잡으므로 대표 맥에서 돌리지 않는다.
/// 앱은 `--check-play-probe santa` 로 띄워 로그인 없이 게임 창을 열고(시작 · 잡기는 앱 안 시험 문이 서버 대신 답한다),
/// 숨은 칸 `santa-state` 의 손쉬운 사용 이름 · 값(없으면 기록 파일)으로 판 상태를 읽는다(`Sources/check/CheckPlaySanta.swift`).
/// 입력은 모두 OS 이벤트다 — XCUITest 의 키 누름(`typeKey` · 눌렀다 바로 뗌) · 마우스 이동(`hover`) · 클릭(`click`).
/// ← → 를 **누르고 있기**는 XCUITest 에 없어 고리 도구(`player/MacPlayer.swift santa`)가 이기는 판에서 잰다.
///
/// 순서(출시마다 같다): 스페이스로 시작 → ← → 짧게 누름 → 마우스 따라오기 → 클릭 던지기 → [던지기] 단추 → 멈춤(다른 앱) · 스페이스로 이어 하기
///   → 판 끝까지(맞아도 피하지 않음) → 결과 화면 [다시 도전] → 닫기 단추 → 다시 열림 → [시작] 단추 → Esc 로 닫기.
final class SantaPlayUITests: XCTestCase {
    @MainActor
    func testSantaBossFullRound() throws {
        let env = ProcessInfo.processInfo.environment
        guard let appPath = env["CHECK_APP_PATH"], !appPath.isEmpty else {
            XCTFail("CHECK_APP_PATH 가 없다(워크플로가 TEST_RUNNER_CHECK_APP_PATH 로 준다)")
            return
        }
        let app = XCUIApplication(url: URL(fileURLWithPath: appPath))
        var arguments = ["--check-play-probe", "santa"]
        if let log = env["CHECK_PLAY_LOG"], !log.isEmpty { arguments += ["--check-play-log", log] }
        app.launchArguments = arguments
        app.launch()

        let run = SantaPlayRun(app: app, test: self, roundSeconds: Double(env["CHECK_PLAY_ROUND_SECONDS"] ?? "") ?? 240,
                               logPath: env["CHECK_PLAY_LOG"])
        defer { run.attachReport() }
        run.play()
        if run.table.isEmpty { XCTFail("조작을 하나도 못 해 봤다 — 순서 기록을 보라") }
    }
}

/// 커서를 창 밖에서 판 안으로 넣고 멈추는 동작만 되풀이(12-23) — 한 번 안 됐던 그 도구(XCUITest hover)로 몇 번 가운데 몇 번 안 되는지 잰다.
final class SantaHoverUITests: XCTestCase {
    @MainActor
    func testHoverIntoBoardRepeats() throws {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication(url: URL(fileURLWithPath: try XCTUnwrap(env["CHECK_APP_PATH"])))
        app.launchArguments = ["--check-play-probe", "santa", "--check-play-hover", "--check-play-god", "--check-play-log", env["CHECK_PLAY_LOG"] ?? ""]
            + (env["CHECK_PLAY_FIX"] == "1" ? ["--check-play-cursor-fix"] : [])
        app.launch()
        let run = SantaPlayRun(app: app, test: self, roundSeconds: 0, logPath: env["CHECK_PLAY_LOG"])
        defer { run.attachReport() }
        run.hoverRepeats(Int(env["CHECK_PLAY_TRIALS"] ?? "") ?? 40)
    }
}

@MainActor
final class SantaPlayRun {
    let app: XCUIApplication
    unowned let test: XCTestCase
    let roundSeconds: Double
    let logPath: String?
    let started = Date()
    private(set) var channel = ""
    private var dumped = false
    private(set) var lines: [String] = []
    private(set) var table: [(control: String, ok: Bool, detail: String)] = []
    private var shot = 0
    /// 판 상자 왼쪽 위의 화면 자리(창이 열릴 때마다 다시 잰다).
    private var originCache: XCUICoordinate?

    init(app: XCUIApplication, test: XCTestCase, roundSeconds: Double, logPath: String?) {
        self.app = app
        self.test = test
        self.roundSeconds = roundSeconds
        self.logPath = logPath
    }

    var window: XCUIElement {
        let byID = app.windows.matching(identifier: "check.santa-boss.window").firstMatch
        return byID.exists ? byID : app.windows.firstMatch
    }

    var stateElement: XCUIElement { app.descendants(matching: .any).matching(identifier: "santa-state").firstMatch }

    // MARK: 순서

    func play() {
        guard window.waitForExistence(timeout: 60) else {
            fail("게임 창을 60초 안에 못 찾음")
            snap("no-window")
            return
        }
        note("게임 창 찾음 — 화면 자리 \(window.frame)")
        guard let ready = waitFor("시작 화면", timeout: 30, { $0.phase == "ready" }) else {
            fail("판 상태를 못 읽음(또는 시작 화면이 안 뜸) — 손쉬운 사용 값 · 이름 · 앱 기록 파일")
            snap("no-state")
            return
        }
        note("시작: \(ready.summary)")
        snap("ready")

        // 1) 스페이스로 시작(앱 안 시험 문이 서버 대신 '시작 됨'을 답한다).
        app.typeKey(" ", modifierFlags: [])
        let begun = waitFor("판 시작", timeout: 10, { $0.phase == "play" })
        record("시작(스페이스)", ok: begun != nil, detail: begun.map { "→ 판 \($0.round)" } ?? "안 켜짐: \(state().summary)")
        guard begun != nil else {
            fail("스페이스로 판이 안 시작됐다")
            snap("not-started")
            return
        }
        snap("started")

        checkArrowTaps()
        checkMouseFollow()
        checkClickThrow()
        checkSkillButton()
        checkPause()
        playToEnd()
        checkAgain()
        checkCloseButton()
        checkStartButton()
        checkEscape()
    }

    /// 창 밖(아래) → 판 안 한 자리로 hover. 안 되면 2pt 더 움직여 풀리는지 따로 적는다.
    func hoverRepeats(_ count: Int) {
        guard window.waitForExistence(timeout: 60), waitFor("시작 화면", timeout: 30, { $0.phase == "ready" }) != nil else { return fail("게임이 안 떴다") }
        app.typeKey(" ", modifierFlags: [])
        guard waitFor("판 시작", timeout: 10, { $0.phase == "play" }) != nil else { return fail("판이 안 시작됐다") }
        var made = 0, missed = 0, freed = 0
        for i in 1...count {
            let s = state()
            guard s.phase == "play" else { note("판이 끝남: \(s.raw)"); break }
            if s.paused { app.typeKey(" ", modifierFlags: []); settle(0.3) }
            let x = i % 2 == 0 ? 192.0 : 700.0
            point(CGPoint(x: s.boardWidth - 40, y: s.boardHeight + 60), s)?.hover()
            settle(0.2)
            point(CGPoint(x: x, y: s.py), s)?.hover()
            made += 1
            if waitFor("갈 곳", timeout: 2.5, { abs($0.num("ptr") - x) <= 3 }) != nil { continue }
            missed += 1
            let was = state().raw
            point(CGPoint(x: x + 2, y: s.py), s)?.hover()
            let free = waitFor("2pt 더 움직임", timeout: 1.5, { abs($0.num("ptr") - x - 2) <= 3 }) != nil
            if free { freed += 1 }
            note("안 됨 \(i)번째 · 과녁 \(Int(x)) · 2pt 더 움직여 풀림 \(free) — \(was)")
        }
        record("커서 넣고 멈추기 되풀이", ok: made > 0 && missed == 0, detail: "\(made)번 가운데 \(missed)번 안 됨 · 2pt 로 풀림 \(freed)")
        if made == 0 || missed > 0 { fail("커서를 넣고 멈췄는데 안 따라온 적이 있다(\(missed)/\(made))") }
    }

    /// ← → 짧게 누름(12번씩). 게임은 누르고 있는 동안만 가속하므로 짧은 누름은 조금만 간다 — 참고로 적고 실패로 치지 않는다
    /// (누르고 있기는 고리 도구가 이기는 판에서 잰다).
    private func checkArrowTaps() {
        for (name, key, dir) in [("→ 키", XCUIKeyboardKey.rightArrow, 1.0), ("← 키", XCUIKeyboardKey.leftArrow, -1.0)] {
            guard let b = waitFor("판 중", timeout: 5, { $0.phase == "play" && !$0.paused }) else { break }
            for _ in 0..<12 { app.typeKey(key, modifierFlags: []) }
            settle(0.2)
            let a = state()
            let moved = (a.plx - b.plx) * dir
            note("\(name) 짧게 12번: 아잉이 \(Int(b.plx)) → \(Int(a.plx)) (\(Int(moved))pt)")
            record("\(name) 짧게 누름(참고 · 누르고 있기는 고리에서)", ok: moved > 0,
                   detail: "\(Int(b.plx)) → \(Int(a.plx)) · \(Int(moved))pt")
        }
        snap("arrows")
    }

    /// 마우스를 옮기면(누르지 않고) 아잉이가 따라온다.
    private func checkMouseFollow() {
        guard let s = waitFor("판 중", timeout: 5, { $0.phase == "play" && !$0.paused }) else {
            record("마우스 따라오기", ok: false, detail: "판이 안 도는 중: \(state().summary)")
            fail("마우스 따라오기를 못 해 봤다")
            return
        }
        let targetX = s.plx > s.boardWidth / 2 ? s.boardWidth * 0.2 : s.boardWidth * 0.8
        point(CGPoint(x: targetX, y: s.py), s)?.hover()
        var top = 0.0
        let followed = waitFor("마우스를 따라옴", timeout: 6, { top = max(top, abs($0.num("v"))); return abs($0.plx - targetX) < 30 })
        snap("follow")
        record("마우스 따라오기(이동)", ok: followed != nil,
               detail: "과녁 \(Int(targetX)) · 아잉이 \(Int(s.plx)) → \(Int((followed ?? state()).plx))")
        if followed == nil { fail("마우스를 옮겨도 아잉이가 안 따라왔다") }
        record("마우스 최고 빠르기 240", ok: top > 200 && top <= 240.5, detail: "잰 값 \(top)")
        if !(top > 200 && top <= 240.5) { fail("마우스 최고 빠르기가 240이 아니다(\(top))") }
    }

    /// 판을 클릭하면 던진다.
    private func checkClickThrow() {
        var ok = false, detail = ""
        for attempt in 1...3 {
            guard let s = waitFor("판 중", timeout: 5, { $0.phase == "play" && !$0.paused }) else { break }
            point(CGPoint(x: s.plx, y: s.py), s)?.click()
            let thrown = waitFor("던짐", timeout: 1.5, { $0.shots > s.shots })
            detail = "던짐 \(s.shots) → \((thrown ?? state()).shots) · \(attempt)번째"
            if thrown != nil { ok = true; break }
        }
        snap("click-throw")
        record("던지기(판 클릭)", ok: ok, detail: detail)
        if !ok { fail("판을 클릭해도 안 던졌다") }
    }

    /// 오른쪽 아래 [던지기] 단추를 마우스로 누른다.
    private func checkSkillButton() {
        var ok = false, detail = "단추 자리 없음"
        for attempt in 1...3 {
            guard let s = waitFor("판 중", timeout: 5, { $0.phase == "play" && !$0.paused }), let skill = s.point("skill") else { break }
            point(skill, s)?.click()
            let thrown = waitFor("단추로 던짐", timeout: 1.5, { $0.shots > s.shots })
            detail = "단추 \(Int(skill.x)),\(Int(skill.y)) · 던짐 \(s.shots) → \((thrown ?? state()).shots) · \(attempt)번째"
            if thrown != nil { ok = true; break }
        }
        snap("skill-button")
        record("[던지기] 단추 클릭", ok: ok, detail: detail)
        if !ok { fail("[던지기] 단추를 눌러도 안 던졌다") }
    }

    /// 다른 앱으로 가면 판이 멈추고, 돌아와 스페이스를 누르면 이어 간다.
    private func checkPause() {
        guard waitFor("판 중", timeout: 5, { $0.phase == "play" && !$0.paused }) != nil else {
            record("멈춤(다른 앱으로 감)", ok: false, detail: "판이 안 도는 중: \(state().summary)")
            fail("멈춤을 못 해 봤다")
            return
        }
        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        let paused = waitFor("멈춤", timeout: 5, { $0.paused })
        snap("paused")
        record("멈춤(다른 앱으로 감)", ok: paused != nil, detail: paused != nil ? "잠깐 멈췄어요 화면" : "안 멈춤: \(state().summary)")
        app.activate()
        settle(0.6)
        app.typeKey(" ", modifierFlags: [])
        let resumed = waitFor("이어 하기", timeout: 5, { $0.phase == "play" && !$0.paused })
        snap("resumed")
        record("이어 하기(돌아와 스페이스)", ok: resumed != nil, detail: resumed != nil ? "판이 다시 돎" : "안 풀림: \(state().summary)")
        if paused == nil { fail("다른 앱으로 가도 판이 안 멈췄다") }
        if resumed == nil { fail("돌아와 스페이스를 눌러도 판이 안 이어졌다") }
    }

    /// 판 끝까지 — 산타 밑으로 마우스를 옮겨 클릭(따라가며 던짐)만 하고 피하지 않는다(같은 순서 · 매번 같음).
    private func playToEnd() {
        let deadline = Date().addingTimeInterval(roundSeconds)
        var step = 0, clicks = 0
        var last = state()
        while Date() < deadline {
            last = state()
            if ["lost", "won", "capture"].contains(last.phase) { break }
            if last.phase == "play" {
                if last.paused { app.typeKey(" ", modifierFlags: []) } else {
                    point(CGPoint(x: last.bx, y: last.py), last)?.click()
                    clicks += 1
                }
            }
            if step % 15 == 0 {
                snap("round-\(step)")
                note("판 중: \(last.summary)")
            }
            step += 1
            settle(0.1)
        }
        if last.phase == "capture" || last.phase == "won" {
            last = waitFor("잡은 화면 · 서버 인정", timeout: 20, { $0.phase == "won" && $0.clr == "ok" }) ?? state()
        }
        snap("end")
        note("끝: \(last.summary) · 클릭 \(clicks)번 · 걸음 \(step)")
        let ended = last.phase == "lost" || (last.phase == "won" && last.clr == "ok")
        let how = last.phase == "won" ? "산타를 잡음(서버 인정 \(last.clr))" : "하트를 다 잃음"
        record("판 끝까지", ok: ended, detail: ended ? "\(how) · 산타 기운 \(last.hp) · 던짐 \(last.shots) · 맞힘 \(last.hits)"
                                                : "\(Int(roundSeconds))초 안에 안 끝남: \(last.summary)")
        if !ended { fail("\(Int(roundSeconds))초 안에 판이 안 끝났다") }
    }

    /// 결과 화면의 [다시 도전] — 새 판이 시작된다.
    private func checkAgain() {
        guard let end = waitFor("결과 단추", timeout: 10, { $0.point("again") != nil }), let again = end.point("again") else {
            record("[다시 도전] 단추", ok: false, detail: "결과 화면에 단추가 없다: \(state().summary)")
            fail("결과 화면에 [다시 도전]이 없다")
            return
        }
        snap("result")
        settle(1.2) // 게임은 끝난 뒤 0.9초 동안 누름을 받지 않는다(잘못 누름 막기).
        point(again, end)?.click()
        let next = waitFor("새 판", timeout: 10, { $0.phase == "play" && $0.round > end.round })
        snap("again")
        record("[다시 도전] 단추", ok: next != nil, detail: next.map { "→ 판 \($0.round)" } ?? "새 판이 안 시작됨: \(state().summary)")
        if next == nil { fail("[다시 도전]을 눌러도 새 판이 안 시작됐다") }
    }

    /// 창 닫기 단추(빨간 단추) — 창이 닫히고, 시험 문이 1.5초 뒤 다시 연다.
    private func checkCloseButton() {
        let before = state()
        let button = window.buttons[XCUIIdentifierCloseWindow]
        guard button.exists else {
            record("창 닫기 단추", ok: false, detail: "닫기 단추를 못 찾음")
            fail("창 닫기 단추를 못 찾았다")
            return
        }
        button.click()
        let closed = waitFor("창 닫힘", timeout: 5, fromLog: true, { $0.phase == "closed" })
        record("창 닫기 단추", ok: closed != nil, detail: closed != nil ? "창이 닫힘(판을 버림)" : "안 닫힘: \(state().summary)")
        if closed == nil { fail("닫기 단추를 눌러도 창이 안 닫혔다") }
        reopened(after: before.opens)
    }

    /// 처음 화면의 [시작] 단추를 마우스로 누른다.
    private func checkStartButton() {
        guard let s = waitFor("시작 화면", timeout: 10, { $0.phase == "ready" && $0.point("start") != nil }), let start = s.point("start") else {
            record("[시작] 단추", ok: false, detail: "시작 화면이 아니다: \(state().summary)")
            fail("[시작] 단추를 못 눌러 봤다")
            return
        }
        point(start, s)?.click()
        let begun = waitFor("판 시작", timeout: 10, { $0.phase == "play" })
        snap("start-button")
        record("[시작] 단추 클릭", ok: begun != nil, detail: begun.map { "→ 판 \($0.round)" } ?? "안 켜짐: \(state().summary)")
        if begun == nil { fail("[시작] 단추를 눌러도 판이 안 시작됐다") }
    }

    /// Esc — 판 중에도 창이 닫힌다.
    private func checkEscape() {
        let before = state()
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        let closed = waitFor("Esc 로 닫힘", timeout: 5, fromLog: true, { $0.phase == "closed" })
        snap("escape")
        record("Esc 로 닫기", ok: closed != nil, detail: closed != nil ? "창이 닫힘" : "안 닫힘: \(state().summary)")
        if closed == nil { fail("Esc 를 눌러도 창이 안 닫혔다") }
        reopened(after: before.opens)
    }

    private func reopened(after opens: Int) {
        originCache = nil
        let again = waitFor("다시 열림", timeout: 10, fromLog: true, { $0.isOpen && $0.opens > opens && $0.phase == "ready" })
        note(again != nil ? "창이 다시 열림(시험 문)" : "창이 다시 안 열림: \(state().raw)")
        if again != nil { snap("reopened") }
    }

    // MARK: 입력 · 읽기

    /// 판 상태 — 숨은 칸의 손쉬운 사용 값 → 이름 → 앱 기록 파일 마지막 줄(0.2초 늦을 수 있다) 차례로 본다.
    func state(fromLog: Bool = false) -> SantaState {
        if !fromLog {
            let el = stateElement
            if el.exists {
                if let v = el.value as? String, v.contains("phase=") { mark("손쉬운 사용 값"); return SantaState(v) }
                let label = el.label
                if label.contains("phase=") { mark("손쉬운 사용 이름"); return SantaState(label) }
            }
        }
        if let line = lastLogState() {
            if !fromLog { mark("앱 기록 파일") }
            return SantaState(line)
        }
        if !dumped {
            dumped = true
            note("상태 못 읽음 — 기록=\(logPath ?? "없음") · 창: \(String(window.debugDescription.prefix(1200)))")
        }
        return SantaState("")
    }

    private func mark(_ c: String) {
        guard channel != c else { return }
        channel = c
        note("상태 읽는 길: \(c)")
    }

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

    /// 판 상자 왼쪽 위. 웹뷰 칸이 손쉬운 사용 트리에 있으면 그 자리, 없으면 창 틀 아래쪽(제목 막대 밑)에서 판 높이만큼.
    private func origin(_ s: SantaState) -> XCUICoordinate? {
        if let originCache { return originCache }
        let w = window
        guard w.exists else { return nil }
        let web = w.webViews.firstMatch
        let made: XCUICoordinate
        if web.exists, s.boardWidth > 0, abs(web.frame.width - s.boardWidth) < 3 {
            made = web.coordinate(withNormalizedOffset: .zero)
            note("판 자리: 웹뷰 칸 \(web.frame)")
        } else {
            let bh = s.boardHeight > 0 ? s.boardHeight : 540
            made = w.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 0, dy: w.frame.height - bh))
            note("판 자리: 창 틀 \(w.frame) 아래 \(Int(bh))pt")
        }
        originCache = made
        return made
    }

    func point(_ p: CGPoint, _ s: SantaState) -> XCUICoordinate? {
        origin(s)?.withOffset(CGVector(dx: p.x, dy: p.y))
    }

    func settle(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    @discardableResult
    func waitFor(_ what: String, timeout: TimeInterval, fromLog: Bool = false, _ ok: (SantaState) -> Bool) -> SantaState? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let s = state(fromLog: fromLog)
            if ok(s) { return s }
            settle(0.05)
        } while Date() < deadline
        note("기다림 실패: \(what) — \(state(fromLog: fromLog).raw)")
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
        note("화면 \(attachment.name ?? label): \(state(fromLog: true).raw)")
    }

    func attachReport() {
        var text = "# 산타 보스전 — 실제 조작 한 판(클라우드 맥)\n\n상태 읽는 길: \(channel.isEmpty ? "못 읽음" : channel)\n\n## 조작별 확인표\n"
        for row in table { text += "- [\(row.ok ? "됨" : "안 됨")] \(row.control) — \(row.detail)\n" }
        text += "\n## 순서 기록\n" + lines.joined(separator: "\n") + "\n"
        let attachment = XCTAttachment(string: text)
        attachment.name = "play-report"
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
