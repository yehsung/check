import CoreGraphics
import Foundation
import XCTest

/// 맥 게임 '실제 조작 한 판' — 아잉 윷놀이 연습(대표 #d_jovCoonG6wTM · 상시 규칙 r_aApYP6hSxReM ①).
///
/// **GitHub 클라우드 맥에서만 돈다**(진짜 커서를 잡는다). 로비에서 [컴퓨터와 1:1]을 누르는 것부터 결과 화면 · 한 판 더 · 나가기까지 전부 마우스 클릭이다.
/// 상태는 숨은 칸(`yut-board`)에서 읽기만 한다. 누른 뒤에는 화면이 든 값(`pick`)과 엔진 판(`mine` · `pending`)이 바뀌었는지 잰다.
final class YutPlayUITests: XCTestCase {
    @MainActor
    func testYutPracticeFullGame() throws {
        let env = ProcessInfo.processInfo.environment
        guard let appPath = env["CHECK_APP_PATH"], !appPath.isEmpty else { XCTFail("CHECK_APP_PATH 가 없다"); return }
        let app = XCUIApplication(url: URL(fileURLWithPath: appPath))
        app.launchArguments = ["--check-play-probe", "yut", "--check-play-full-motion", "--check-play-seed", env["CHECK_PLAY_SEED"] ?? "1928"]
            + (env["CHECK_PLAY_LOG"].map { ["--check-play-log", $0] } ?? [])
        // 그림은 넣어 준 폴더에서 읽는다(앱이 그림을 받으러 나가지 않는다). 없으면 도형으로 그려져 옛 그림처럼 보인다.
        guard let art = env["CHECK_PLAY_ART"], !art.isEmpty else { XCTFail("그림 폴더가 없다"); return }
        app.launchEnvironment["CHECK_YUTTUG_ART_DIR"] = art
        app.launch()
        let run = YutPlayRun(app: app, test: self)
        defer { run.attachReport() }
        run.play()
    }
}

@MainActor
final class YutPlayRun {
    let app: XCUIApplication
    unowned let test: XCTestCase
    let started = Date()
    private var lines: [String] = []
    private var table: [(String, Bool, String)] = []
    private var shot = 0

    init(app: XCUIApplication, test: XCTestCase) { self.app = app; self.test = test }

    var board: XCUIElement { app.descendants(matching: .any)["yut-board"].firstMatch }
    func labelled(_ text: String, exact: Bool = true) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: exact ? "label == %@ OR title == %@" : "label CONTAINS %@ OR title CONTAINS %@", text, text)).firstMatch
    }

    func play() {
        // ① 로비 → 연습.
        let practice = labelled("컴퓨터와 1:1", exact: false)
        guard practice.waitForExistence(timeout: 60) else { fail("로비의 [컴퓨터와 1:1]을 60초 안에 못 찾음"); snap("no-lobby"); return }
        snap("lobby")
        practice.click()
        let opened = wait("판이 열림", 15) { $0.isProbe }
        record("연습 시작(로비 줄 클릭)", opened != nil, opened == nil ? "판이 안 열림" : "판이 열림")
        guard opened != nil else { note(app.debugDescription); return }
        note("말판 자리 \(board.frame)")
        // 움직임이 켜져 있어야 '윷이 다 구른 뒤 넘어가나 · 도는 중 누름을 안 받나'를 잴 수 있다 — 아니면 여기서 멈춘다.
        let moving = wait("움직임 켜짐", 5) { $0["reduce"].hasPrefix("0") }
        record("움직임을 켠 채 시험", moving != nil, "재생기/시스템 줄이기 = \(state()["reduce"])")
        guard moving != nil else { fail("움직임 줄이기가 켜진 채다"); return }
        snap("opened")

        var throwsDone = 0, moves = 0, newMoves = 0, switches = 0, cancelSame = 0, cancelEmpty = 0, autos = 0, later = 0
        var captures = 0, cells = 0, stacks = 0, exits = 0, doubled = 0, doubledBonus = 0, flying = 0, bad = 0, lastTurnShot = 0
        let deadline = Date().addingTimeInterval(9 * 60)
        while Date() < deadline, bad < 4 {
            let s = state()
            if s.over { break }
            if s["reduce"].hasPrefix("1") { fail("판 도중 움직임 줄이기가 켜졌다"); break }
            if s["ready"] == "0" { flying += 1 }
            if s.mayThrow {
                let button = labelled("윷 던지기")
                // 넷째 던지기부터는 두 번 잇달아 누른다 — 둘째 누름은 윷이 도는 중에 닿는다(판독이 0.5초 넘게 걸려 따로 누르면 늦다). 한 번만 던져져야 한다.
                let twice = throwsDone >= 3
                if twice { button.doubleClick() } else { button.click() }
                guard wait("윷이 던져짐", 3, { $0["ev"] != s["ev"] }) != nil else { bad += 1; fail("[윷 던지기]를 눌렀는데 안 던져졌다"); continue }
                throwsDone += 1
                if twice {
                    // 하나 더 던져졌으면 다 보여 준 뒤 쌓인 결과가 둘 늘어 있다. 못 쓰고 버린 결과 · 상대 차례로 넘어간 판은 재지 않는다.
                    if let after = wait("움직임이 멈춤", 8, { $0["ready"] == "1" && $0["ev"] != s["ev"] }), after["turn"] == "me" {
                        doubled += 1
                        if after.mayThrow { doubledBonus += 1 }
                        if after.pending.count != s.pending.count + 1 { bad += 1; fail("윷이 도는 중의 누름이 받아졌다: \(s["pending"]) → \(after["pending"])") }
                    }
                }
                if throwsDone <= 3 { snap("throw-\(throwsDone)") }
                continue
            }
            guard s.mayMove else {
                if s["turn"] == "bot", moves - lastTurnShot >= 3 { lastTurnShot = moves; snap("bot-turn") }
                settle(0.1)
                continue
            }
            let legal = YutPolicy.moves(s["legal"])
            let sources = Set(legal.map(\.source))
            // 새 말은 윷이 걷힌 뒤에 선다 — 다 설 때까지 기다린다.
            guard s.points("src").count == sources.count, let choice = YutPolicy.choose(legal, pending: s.pending, turn: moves) else { settle(0.1); continue }
            if sources.count > 1 {
                if s.pick != nil { bad += 1; fail("고르지 않았는데 말이 골라져 있다: \(s.raw)"); clickEmpty(s); continue }
                if let other = sources.sorted().first(where: { $0 != choice.source }), switches < 3, let p = s.points("src")[String(other)] {
                    point(p).click()
                    let on = wait("다른 말이 골라짐", 2) { $0.pick == other }
                    if on == nil { bad += 1; fail("말을 눌렀는데 안 골라졌다: \(state().raw)"); continue }
                    snap("pick-other-\(switches + 1)")
                    if cancelSame < 1 {
                        point(p).click()
                        let off = wait("같은 말 다시 누르기 = 취소", 2) { $0.pick == nil }
                        cancelSame += 1
                        record("같은 말을 다시 눌러 취소", off != nil, off == nil ? "그대로 골라져 있음" : "풀림")
                        if off == nil { fail("같은 말을 다시 눌렀는데 안 풀렸다") }
                        point(p).click()
                        _ = wait("다시 고름", 2) { $0.pick == other }
                    } else if cancelEmpty < 1 {
                        clickEmpty(state())
                        let off = wait("빈 곳 누르기 = 취소", 2) { $0.pick == nil }
                        cancelEmpty += 1
                        record("빈 곳을 눌러 취소", off != nil, off == nil ? "그대로 골라져 있음" : "풀림")
                        if off == nil { fail("빈 곳을 눌렀는데 안 풀렸다") }
                    }
                    switches += 1
                }
                guard let p = state().points("src")[String(choice.source)] else { bad += 1; fail("고를 말 자리가 없다: \(state().raw)"); continue }
                point(p).click()
            } else {
                autos += 1
            }
            guard let picked = wait("말이 골라지고 갈 곳이 보임", 2, { $0.pick == choice.source && !$0["ghost"].isEmpty }) else {
                bad += 1; fail("말을 눌렀는데 갈 곳이 안 보인다: \(state().raw)"); continue
            }
            let ghosts = picked.points("ghost")
            guard let g = ghosts["\(choice.result)>\(choice.to)"] else { bad += 1; fail("고른 갈 곳이 잔상에 없다: \(picked.raw)"); continue }
            let special = choice.captures > 0 || choice.stacks > 0 || choice.exits
            if moves < 4 || ghosts.count > 1 || special { snap("ghosts-\(moves + 1)-\(ghosts.count)\(choice.captures > 0 ? "-capture" : "")\(choice.stacks > 0 ? "-stack" : "")\(choice.exits ? "-exit" : "")") }
            // 말이 서 있는 칸(잡기 · 업기)이면 잔상이 아니라 **그 칸 동그라미 한가운데**를 누른다 — 겹친 칸을 눌러 그 칸으로 가는지(12-22 고침).
            // 말판 한 변 600pt: 말 폭 77.6 · 잔상은 칸에서 오른쪽으로 0.18폭(14) · 발은 그림 가운데에서 0.4키(31) 아래.
            let onCell = !choice.exits && (choice.captures > 0 || choice.stacks > 0)
            point(onCell ? CGPoint(x: g.x - 14, y: g.y + 31) : g).click()
            if onCell { cells += 1 }
            guard let after = wait("말이 감", 3, { $0["mine"] != picked["mine"] }) else {
                bad += 1; fail("갈 곳을 눌렀는데 말이 안 갔다: \(state().raw)"); continue
            }
            // 고른 결과가 정말 쓰였나 — 쌓인 결과에서 그것 하나만 빠진다(판이 끝났으면 재지 않는다).
            var left = picked.pending
            if let i = left.firstIndex(of: choice.result) { left.remove(at: i) }
            if !after.over, after["turn"] == "me", after.pending != left { bad += 1; fail("다른 결과가 쓰였다: 고른 것 \(choice.result), \(picked["pending"]) → \(after["pending"])") }
            moves += 1
            if choice.source == YutPolicy.home { newMoves += 1 }
            if let first = picked.pending.first, first != choice.result { later += 1 }
            captures += choice.captures > 0 ? 1 : 0; stacks += choice.stacks > 0 ? 1 : 0; exits += choice.exits ? 1 : 0
            if special { settle(0.6); snap("after-\(moves)") }
        }

        let end = wait("결과 화면", 15) { $0.over && $0["result"] == "1" }
        settle(0.5)
        snap("result")
        record("윷 던지기", throwsDone > 4, "\(throwsDone)번")
        record("도는 중에 또 누르기는 안 받음", doubledBonus > 0, "두 번 잇달아 누름 \(doubled)번(윷 · 모로 한 번 더 던질 수 있던 때 \(doubledBonus)번) · 모두 한 번만 던져짐")
        record("윷 · 말이 움직이는 모습", flying > 10, "움직이는 중을 \(flying)번 봄")
        record("새 말 내보내기", newMoves > 0, "\(newMoves)번")
        record("판 위 말 옮기기", moves > newMoves, "\(moves - newMoves)번")
        record("다른 말로 바꾸기", switches > 0, "\(switches)번")
        record("하나뿐인 말 저절로 골라짐", autos > 0, "\(autos)번")
        record("나중에 나온 결과 먼저 쓰기", later > 0, "\(later)번")
        record("말이 서 있는 칸의 동그라미를 눌러 그 칸으로", cells > 0, "\(cells)번")
        record("상대 말 잡기", captures > 0, "\(captures)번")
        record("내 말 업기", stacks > 0, "\(stacks)번")
        record("판 밖으로 나가기", exits > 0, "\(exits)번")
        record("판 끝까지", end != nil, end.map { "이긴 쪽 \($0["win"] == "0" ? "나" : "컴퓨터")" } ?? "안 끝남: \(state().raw)")
        guard end != nil else { fail("판이 끝까지 안 갔다"); return }
        for row in table where !row.1 { fail("안 된 조작: \(row.0) — \(row.2)") }

        // 결과 단추 — 한 판 더 → 새 판 → 나가기 → 로비.
        labelled("한 판 더").click()
        let again = wait("새 판", 5) { !$0.over && $0["result"] == "0" }
        record("한 판 더", again != nil, again == nil ? "새 판이 안 섬" : "새 판")
        if again == nil { fail("[한 판 더]를 눌러도 새 판이 안 선다") }
        settle(1)
        snap("again")
        labelled("나가기").click()
        let back = labelled("컴퓨터와 1:1", exact: false).waitForExistence(timeout: 5)
        record("나가기", back, back ? "로비로" : "로비가 안 보임")
        if !back { fail("[나가기]를 눌러도 로비로 안 간다") }
        snap("left")
    }

    /// 말도 잔상도 없는 말판 귀퉁이.
    private func clickEmpty(_ s: YutState) { point(CGPoint(x: 24, y: 24)).click() }

    func state() -> YutState {
        let e = board
        guard e.exists else { return YutState("") }
        if e.label.contains("phase=") { return YutState(e.label) }
        return YutState(e.value as? String ?? "")
    }
    func point(_ p: CGPoint) -> XCUICoordinate { board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)) }
    func settle(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    func wait(_ what: String, _ timeout: TimeInterval, _ ok: (YutState) -> Bool) -> YutState? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let s = state()
            if ok(s) { return s }
            settle(0.05)
        } while Date() < deadline
        note("기다림 실패: \(what) — \(state().raw)")
        return nil
    }

    func note(_ text: String) {
        let line = String(format: "%7.2fs ", Date().timeIntervalSince(started)) + text
        lines.append(line)
        print("PLAY " + line)
    }
    func record(_ control: String, _ ok: Bool, _ detail: String) {
        table.append((control, ok, detail))
        note("[\(ok ? "됨" : "안 됨")] \(control) — \(detail)")
    }
    func fail(_ message: String) { note("실패: " + message); XCTFail(message) }
    func snap(_ label: String) {
        shot += 1
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = String(format: "%03d-%@", shot, label)
        attachment.lifetime = .keepAlways
        test.add(attachment)
        note("화면 \(attachment.name ?? label): \(state().raw)")
    }
    func attachReport() {
        let text = "# 윷놀이 연습 — 실제 조작 한 판(클라우드 맥)\n\n" + table.map { "- [\($0.1 ? "됨" : "안 됨")] \($0.0) — \($0.2)\n" }.joined()
            + "\n## 순서 기록\n" + lines.joined(separator: "\n") + "\n"
        let attachment = XCTAttachment(string: text)
        attachment.name = "play-report"
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
