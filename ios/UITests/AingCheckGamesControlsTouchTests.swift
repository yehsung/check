import XCTest

/// 〔12-21 · 손가락 시험 훑기〕 오늘 두 폰에 열린 게임의 조작을 **실제 손가락 터치**(누르기 · 쥐고 있기 · 끌기 · 톡)로 다 써 본다.
///
/// 까닭: 폰 탱크 1:1 이 안 움직인 고장(12-21 — 이동 막대 누름이 코어에 닿지 않음)은 화면 캡처 · 스토어 시험만으로는 안 잡혔다. 대표 "사람이 직접 플레이해보면
/// 바로 겪는 버그인데 왜 못잡은거야?" · 상시 규칙 #r_xIFgOU2arRYq. 탱크와 같은 종류의 고장(누름이 엔진에 안 닿음 · 3-2-1 에 버린 누름을 다시 안 넣음 ·
/// 한 번 선 깃발이 입력을 영영 막음 · 겹친 그림이 누름을 가로챔)이 다른 게임에도 있는지 사람이 하듯 눌러 본다.
///
/// 장면은 모두 데모(가짜 서버) — 언덕 혼자(`games/hill` · 진짜 미니게임 화면) · 윷 연습(`games/yut/practice` · 컴퓨터와 1:1) ·
/// 윷 잡기 장면(`games/yut/match/pick` — 내 말이 개로 상대 말을 잡는 자리) · 줄다리기 연습(`games/tug/practice`) · 탱크 1:1 손가락 판(`games/tank-duel/touch`).
/// 화면 위 엿보기 한 줄(`games-touch-probe` · 탱크는 `tank-touch-probe`)이 엔진 안 값(차 자리 · 페달 · 말 자리 · 누름 수 · 포탑)을 글로 준다 —
/// 실행 인자 `-AingCheckTouchProbe YES` 일 때만 서는 DEBUG 전용 줄이다(`Demo/MobileDemoGamesTouchProbe.swift`).
///
/// 실행(헤드리스): `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckGamesControlsTouchTests`
final class AingCheckGamesControlsTouchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 엿보기

    private struct Probe: CustomStringConvertible {
        var fields: [String: String]
        subscript(_ key: String) -> String? { fields[key] }
        func int(_ key: String) -> Int? { fields[key].flatMap { Int($0) } }
        /// "3,-1,-1,-1" → [3, -1, -1, -1]
        func ints(_ key: String) -> [Int] { (fields[key] ?? "").split(separator: ",").compactMap { Int($0) } }
        var description: String { fields.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ") }
    }

    private func probe(_ app: XCUIApplication, id: String = "games-touch-probe") -> Probe? {
        let element = app.descendants(matching: .any)[id]
        guard element.exists else { return nil }
        var fields: [String: String] = [:]
        for part in element.label.split(whereSeparator: { $0 == " " || $0 == "|" }) {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { fields[kv[0]] = kv[1] }
        }
        return Probe(fields: fields)
    }

    @discardableResult
    private func waitProbe(_ app: XCUIApplication, id: String = "games-touch-probe", timeout: TimeInterval, _ what: String,
                           _ ok: (Probe) -> Bool) -> Probe {
        let deadline = Date().addingTimeInterval(timeout)
        var last: Probe?
        while Date() < deadline {
            if let p = probe(app, id: id) {
                last = p
                if ok(p) { return p }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("기다림 끝: \(what) — 마지막 엿보기: \(last.map { "\($0)" } ?? "없음")")
        return last ?? Probe(fields: [:])
    }

    /// 조건이 서면 그 엿보기, 아니면 nil(실패로 치지 않는다 — 다음 수를 고르는 데 쓴다).
    private func pollProbe(_ app: XCUIApplication, id: String = "games-touch-probe", timeout: TimeInterval,
                           _ ok: (Probe) -> Bool) -> Probe? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let p = probe(app, id: id), ok(p) { return p }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return nil
    }

    /// 결과 기록 한 줄(시험 로그에 남는다 — 출시 결재에 싣는 숫자).
    private func note(_ game: String, _ step: String, _ p: Probe?) {
        print("[손가락 훑기 · \(game)] \(step): \(p.map { "\($0)" } ?? "엿보기 없음")")
    }

    private func launch(_ route: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", route, "-AingCheckDemoQuietBanner", "YES",
                               "-AingCheckTouchProbe", "YES"]
        // 화면 모드(영상 찍기 · 선택): 셸이 TEST_RUNNER_AING_TOUCH_APPEARANCE=light|dark 로 넘기면 그 모드로 띄운다. 없으면 앱 기본(다크).
        if let mode = ProcessInfo.processInfo.environment["AING_TOUCH_APPEARANCE"], !mode.isEmpty {
            app.launchArguments += ["-AingCheckDemoAppearance", mode]
        }
        app.launch()
        return app
    }

    private func point(_ app: XCUIApplication, _ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    // MARK: 언덕 묘기 코스(혼자) — 가속 · 브레이크 · 정지/이어하기 · 판 끝 · 다시

    func testHillSoloPedalsWithRealTouches() {
        let app = launch("games/hill")
        let gas = app.buttons["가속"]
        let brake = app.buttons["브레이크"]
        XCTAssertTrue(gas.waitForExistence(timeout: 60), "가속 페달이 안 섰다")
        XCTAssertTrue(brake.exists, "브레이크 페달이 안 섰다")
        let ready = waitProbe(app, timeout: 30, "시작 전") { $0["mg"] == "hill" && $0["phase"] == "ready" }
        note("언덕", "시작 전", ready)

        // ① 시작 카드에서 가속을 3초 밟는다 — 밟는 순간 출발하고 앞으로 간다.
        gas.press(forDuration: 3.0)
        let afterGas = waitProbe(app, timeout: 3, "가속 뗌") { $0["gas"] == "0" }
        note("언덕", "① 가속 3초 뒤", afterGas)
        XCTAssertEqual(afterGas["gasEver"], "1", "가속 누름이 엔진에 안 닿았다: \(afterGas)")
        XCTAssertNotEqual(afterGas["phase"], "ready", "가속을 밟았는데 판이 안 켜졌다: \(afterGas)")
        XCTAssertGreaterThanOrEqual((afterGas.int("max") ?? 0), 300, "가속 3초에 3 m 도 못 갔다: \(afterGas)")

        // ② 브레이크를 4초 — 엔진이 브레이크를 쥐고, 같은 코스에서 손 놓고 4초(⑥)보다 덜 간다.
        //    (엔진 실측: 가속 3초 뒤 브레이크 4초 = 손 놓고 4초의 약 60% — 이 코스는 내리막이라 4초 안에 다 서지 않는다 · `V1028HillControlsSweepTests`)
        var brakeTravel: Int?
        if afterGas["phase"] == "running" {
            brake.press(forDuration: 4.0)
            let afterBrake = waitProbe(app, timeout: 3, "브레이크 뗌") { $0["brake"] == "0" }
            note("언덕", "② 브레이크 4초 뒤", afterBrake)
            XCTAssertEqual(afterBrake["brakeEver"], "1", "브레이크 누름이 엔진에 안 닿았다: \(afterBrake)")
            if afterBrake["phase"] == "running" { brakeTravel = (afterBrake.int("x") ?? 0) - (afterGas.int("x") ?? 0) }
        }

        // ③ 일시정지 → 이어하기(3-2-1) → 다시 가속 2초 — 앞으로 간다.
        if probe(app)?["phase"] == "running" {
            let pause = app.buttons["일시정지"]
            XCTAssertTrue(pause.waitForExistence(timeout: 3), "일시정지 단추가 없다")
            pause.tap()
            _ = waitProbe(app, timeout: 3, "얼음") { $0["frozen"] == "1" }
            let resume = app.buttons["이어하기"]
            XCTAssertTrue(resume.waitForExistence(timeout: 3), "이어하기 단추가 없다")
            resume.tap()
            let thawed = waitProbe(app, timeout: 8, "3-2-1 끝") { $0["frozen"] == "0" }
            note("언덕", "③ 이어하기 뒤", thawed)
            if thawed["phase"] == "running" {
                let before = thawed.int("max") ?? 0
                gas.press(forDuration: 2.0)
                let again = waitProbe(app, timeout: 3, "가속 뗌") { $0["gas"] == "0" }
                note("언덕", "③ 이어하기 뒤 가속 2초", again)
                XCTAssertGreaterThan(again.int("max") ?? 0, before + 100,
                                     "정지 → 이어하기 뒤 가속을 밟았는데 앞으로 안 갔다: \(thawed) → \(again)")
            }
        }

        // ④ 판 끝까지 — 커피가 떨어지거나 넘어질 때까지 가속을 몇 번 더 밟는다. 결과 카드가 선다.
        var presses = 0
        while probe(app)?["phase"] == "running", presses < 12 {
            gas.press(forDuration: 2.5)
            presses += 1
        }
        let done = waitProbe(app, timeout: 90, "판 끝(결과)") { $0["phase"] == "result" }
        note("언덕", "④ 판 끝(가속 \(presses)번 더)", done)

        // ⑤ 결과 카드에서 판을 톡 → 같은 코스 시작 전 → 가속을 밟으면 새 판.
        let canvas = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "조작은 아래 페달")).firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 3), "언덕 판(캔버스)을 못 찾았다")
        canvas.tap()
        let reset = waitProbe(app, timeout: 5, "다시 시작 전") { $0["phase"] == "ready" }
        note("언덕", "⑤ 결과에서 톡 뒤", reset)
        // ⑥ 새 판(같은 코스 · 같은 출발): 가속 3초 → 손 놓고 4초 — ② 브레이크 4초와 견준다.
        gas.press(forDuration: 3.0)
        let second = waitProbe(app, timeout: 3, "새 판") { $0["gas"] == "0" }
        note("언덕", "⑥ 새 판 가속 3초 뒤", second)
        XCTAssertNotEqual(second["phase"], "ready", "결과 뒤 새 판을 가속으로 못 켰다: \(second)")
        XCTAssertGreaterThan(second.int("max") ?? 0, 300, "새 판에서 가속이 안 먹는다: \(second)")
        Thread.sleep(forTimeInterval: 4.2)
        let coasted = waitProbe(app, timeout: 3, "손 놓고 4초") { _ in true }
        note("언덕", "⑥ 손 놓고 4초 뒤", coasted)
        if let brakeTravel, coasted["phase"] == "running" {
            let coastTravel = (coasted.int("x") ?? 0) - (second.int("x") ?? 0)
            print("[손가락 훑기 · 언덕] 같은 코스 가속 3초 뒤 4초: 브레이크 \(brakeTravel) cm · 손 놓음 \(coastTravel) cm")
            XCTAssertLessThan(brakeTravel, coastTravel - 300, "브레이크 4초가 손 놓고 4초보다 3 m 넘게 덜 가야 한다: 브레이크 \(brakeTravel) · 손 놓음 \(coastTravel)")
        }
    }

    // MARK: 윷놀이 — 잡기 자리의 도착 고리 누르기

    /// 상대 말이 선 자리로 가는 수(잡기)는 도착 고리가 상대 말 그림 밑에 깔린다. 사람은 "잡을 수 있어요" 가 붙은 그 자리(고리 · 상대 말)를 누른다.
    func testYutCaptureByTappingTheDestinationRing() {
        let app = launch("games/yut/match/pick")
        let start = waitProbe(app, timeout: 60, "윷 판(말 고름)") { $0["yut"] != nil && $0["phase"] == "moving" }
        note("윷 잡기", "처음", start)
        XCTAssertEqual(start.ints("mine").first, 3, "장면 전제: 내 말 하나가 3 에 있다: \(start)")
        XCTAssertEqual(start.ints("op").first, 5, "장면 전제: 상대 말 하나가 5 에 있다(개로 잡을 자리): \(start)")
        let ring = app.buttons["도착 고리나 말을 한 번 더 누르면 가요"]
        let target = app.descendants(matching: .any)["상대 말 1개"]
        XCTAssertTrue(target.waitForExistence(timeout: 5), "상대 말(5) 그림을 못 찾았다")
        // 고른 수가 잡기가 아니면(첫 수가 대기 말이면) 3 의 내 말을 한 번 눌러 잡는 길을 보인다.
        if !ring.waitForExistence(timeout: 3) || !target.frame.contains(CGPoint(x: ring.frame.midX, y: ring.frame.midY)) {
            app.buttons["나 말 1개"].tap()
        }
        XCTAssertTrue(ring.waitForExistence(timeout: 3), "도착 고리가 안 섰다")
        print("[손가락 훑기 · 윷 잡기] 고리 \(ring.frame) · 상대 말 \(target.frame)")
        // 사람처럼 도착 고리 한가운데를 누른다(상대 말이 선 그 자리).
        ring.tap()
        let after = pollProbe(app, timeout: 3) { $0.ints("mine").first == 5 }
        note("윷 잡기", "고리 한가운데 누른 뒤", after ?? probe(app))
        XCTAssertNotNil(after, "잡을 수 있는 도착 고리를 눌렀는데 말이 안 간다(상대 말 그림이 누름을 가로챔): \(probe(app).map { "\($0)" } ?? "-")")
        if let after {
            XCTAssertEqual(after.ints("op").first, -1, "잡았는데 상대 말이 대기로 안 갔다: \(after)")
        }
    }

    // MARK: 윷놀이 — 업기 자리 · '나는' 수(참먹이) 도착 고리 누르기(12-22 입력 연결 검토 ② · ⑤)

    /// 같은 이름 말(예: "나 말 1개")이 여럿이면 그 가운데 이 점을 품은 것.
    private func piece(_ app: XCUIApplication, _ label: String, containing p: CGPoint) -> XCUIElement? {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            .first { $0.frame.contains(p) }
    }

    /// 말 그림 머리(그림 위쪽 15% — 도착 고리 밖).
    private func head(_ app: XCUIApplication, of element: XCUIElement) -> XCUICoordinate {
        point(app, CGPoint(x: element.frame.midX, y: element.frame.minY + element.frame.height * 0.15))
    }

    /// 업기 자리: 고른 수(3 → 5 · 개)의 도착 고리가 5 에 선 **내 말** 그림 밑에 깔린다.
    /// 그 내 말 머리(고리 밖) = 그 말 고르기(고리가 그 말의 도착으로 옮겨 간다 — 안드로이드 · 맥과 같은 뜻) → 3 의 말을 다시 고르고 →
    /// 고리 한가운데(5 의 내 말 발 자리) = 업고 옮김.
    func testYutStackByTappingTheDestinationRing() {
        let app = launch("games/yut/match/pick-stack")
        let start = waitProbe(app, timeout: 60, "윷 판(말 고름)") { $0["yut"] != nil && $0["phase"] == "moving" }
        note("윷 업기", "처음", start)
        XCTAssertEqual(Array(start.ints("mine").prefix(2)), [3, 5], "장면 전제: 내 말이 3 · 5 에 있다: \(start)")
        let ring = app.buttons["도착 고리나 말을 한 번 더 누르면 가요"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5), "도착 고리가 안 섰다(첫 수를 골라 둔 장면)")
        let ringAt5 = CGPoint(x: ring.frame.midX, y: ring.frame.midY)
        guard let onRing = piece(app, "나 말 1개", containing: ringAt5) else {
            XCTFail("도착 고리(5) 위 내 말 그림을 못 찾았다 — 고리 \(ring.frame)")
            return
        }
        print("[손가락 훑기 · 윷 업기] 고리 \(ring.frame) · 고리 위 내 말 \(onRing.frame)")

        // ① 고리 위 내 말의 머리를 누른다 — 그 말이 골라진다(옮기지 않는다 · 고리가 그 말의 도착으로 옮겨 간다).
        head(app, of: onRing).tap()
        Thread.sleep(forTimeInterval: 0.6)
        let afterHead = probe(app)
        note("윷 업기", "고리 위 내 말 머리 누른 뒤", afterHead)
        XCTAssertEqual(Array((afterHead?.ints("mine") ?? []).prefix(2)), [3, 5], "머리를 눌렀는데 말이 갔다(고르기가 아니라 옮김): \(afterHead.map { "\($0)" } ?? "-")")
        XCTAssertTrue(ring.exists && !ring.frame.contains(ringAt5), "머리를 눌렀는데 고른 말이 안 바뀌었다(고리가 그대로 5): \(ring.frame)")

        // ② 3 의 말을 다시 고른다(고리가 5 로).
        guard let from3 = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "나 말 1개")).allElementsBoundByIndex
            .first(where: { !$0.frame.contains(ringAt5) }) else {
            XCTFail("3 의 내 말을 못 찾았다")
            return
        }
        from3.tap()
        let back = pollProbe(app, timeout: 2) { _ in ring.exists && ring.frame.contains(ringAt5) }
        XCTAssertNotNil(back, "3 의 말을 다시 골랐는데 고리가 5 로 안 왔다: \(ring.frame)")

        // ③ 고리 한가운데(5 의 내 말 발 자리) — 업고 옮긴다.
        ring.tap()
        let after = pollProbe(app, timeout: 3) { Array($0.ints("mine").prefix(2)) == [5, 5] }
        note("윷 업기", "고리 한가운데 누른 뒤", after ?? probe(app))
        XCTAssertNotNil(after, "업기 자리 도착 고리를 눌렀는데 말이 안 갔다(그 자리 내 말 그림이 누름을 가로챔): \(probe(app).map { "\($0)" } ?? "-")")
    }

    /// '나는' 수: 18 의 말이 걸로 나간다(18 → 19 → 참먹이 → 남). 도착 고리는 참먹이(0)에 서는데 거기 내 다른 말이 서 있다 —
    /// 고리 한가운데를 누르면 나가야 한다(12-21 고침 뒤에도 참먹이 말이 누름을 가로채 '고리 가로챔 1' 로 빨갛던 자리).
    func testYutGoalRingOverPieceOnStart() {
        let app = launch("games/yut/match/pick-goal")
        let start = waitProbe(app, timeout: 60, "윷 판(말 고름)") { $0["yut"] != nil && $0["phase"] == "moving" }
        note("윷 나는", "처음", start)
        XCTAssertEqual(Array(start.ints("mine").prefix(2)), [18, 0], "장면 전제: 내 말이 18 · 참먹이(0)에 있다: \(start)")
        let ring = app.buttons["도착 고리나 말을 한 번 더 누르면 가요"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5), "도착 고리가 안 섰다(첫 수를 골라 둔 장면)")
        let onStart = piece(app, "나 말 1개", containing: CGPoint(x: ring.frame.midX, y: ring.frame.midY))
        XCTAssertNotNil(onStart, "고리(참먹이) 위 내 말 그림을 못 찾았다 — 장면 전제")
        print("[손가락 훑기 · 윷 나는] 고리 \(ring.frame) · 참먹이 내 말 \(onStart?.frame ?? .zero)")
        ring.tap()
        let after = pollProbe(app, timeout: 3) { $0.ints("mine").first == 99 }
        note("윷 나는", "고리 한가운데 누른 뒤", after ?? probe(app))
        XCTAssertNotNil(after, "'나는' 도착 고리(참먹이)를 눌렀는데 말이 안 나갔다(참먹이 말 그림이 누름을 가로챔): \(probe(app).map { "\($0)" } ?? "-")")
        if let after { XCTAssertEqual(after.ints("mine").dropFirst().first, 0, "참먹이 말이 대신 갔다: \(after)") }
    }

    // MARK: 윷놀이 연습 — 컴퓨터와 한 판 끝까지(던지기 · 결과 고르기 · 말 누르기 · 도착 고리)

    func testYutPracticeFullGameWithRealTouches() {
        let app = launch("games/yut/practice")
        let throwButton = app.buttons["윷 던지기"]
        let ring = app.buttons["도착 고리나 말을 한 번 더 누르면 가요"]
        XCTAssertTrue(throwButton.waitForExistence(timeout: 60), "윷 던지기 단추가 안 섰다")
        _ = waitProbe(app, timeout: 30, "윷 연습판") { $0["yut"] == "practice" }

        var throwsDone = 0
        var movesDone = 0
        var chipPicks = 0
        var ringBlocked = 0
        var ringMoves = 0
        var enterTaps = 0
        var enterMoves = 0
        var lastThrowAt = Date.distantPast
        let deadline = Date().addingTimeInterval(14 * 60)
        while Date() < deadline {
            guard let p = probe(app) else { Thread.sleep(forTimeInterval: 0.2); continue }
            if p["win"] != "-" { break }
            guard p["turn"] == "me", p["busy"] == "0" else { Thread.sleep(forTimeInterval: 0.3); continue }
            if p["phase"] == "throwing" {
                guard throwButton.isEnabled else { Thread.sleep(forTimeInterval: 0.2); continue }
                throwButton.tap()
                throwsDone += 1
                lastThrowAt = Date()
                _ = pollProbe(app, timeout: 4) { $0["phase"] != "throwing" || $0["pending"] != p["pending"] || $0["turn"] != "me" }
                continue
            }
            guard p["phase"] == "moving", (p.int("legal") ?? 0) > 0 else { Thread.sleep(forTimeInterval: 0.3); continue }
            // 윷가락이 날아가는 동안(약 1.75초)은 말이 안 빛나고 눌러도 안 고른다(화면 설계) — 사람처럼 떨어진 뒤에 누른다.
            let sinceThrow = Date().timeIntervalSince(lastThrowAt)
            if sinceThrow < 2.0 { Thread.sleep(forTimeInterval: 2.0 - sinceThrow) }
            // 던진 결과가 둘 이상이면 가끔 다른 결과 알약을 눌러 고른다(결과 고르기 조작).
            let pending = (p["pending"] ?? "").split(separator: ",").map(String.init)
            if Set(pending).count > 1, movesDone % 2 == 0, let last = pending.last {
                // 같은 결과가 둘이면(예: 윷 · 모 · 윷) 같은 이름 알약도 둘이다 — 하나만 집는다(맨 뒤 알약 = 마지막 결과).
                let chip = app.buttons.matching(NSPredicate(format: "label == %@", last)).allElementsBoundByIndex.last
                if let chip, chip.exists, chip.isEnabled { chip.tap(); chipPicks += 1 }
            }
            let before = p
            // 판 위 빛나는 내 말(단추)이 있으면 그것, 없으면 말 자리 카드의 기다리는 말.
            let glowing = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "나 말")).allElementsBoundByIndex
            var tapped: XCUICoordinate?
            if let first = glowing.first(where: { $0.isHittable }) {
                first.tap()
                tapped = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            } else {
                let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "나", "기다림"))
                    .allElementsBoundByIndex.min { $0.frame.minX < $1.frame.minX }
                if let card {
                    // 기다리는 말 첫 개: 카드 안쪽 여백 10 + 말 반폭 13, 이름 줄(약 20) + 사이 7 + 말 반높이 13.6.
                    let c = point(app, CGPoint(x: card.frame.minX + 10 + 13, y: card.frame.minY + 10 + 20 + 7 + 13.6))
                    c.tap()
                    tapped = c
                    enterTaps += 1
                }
            }
            guard ring.waitForExistence(timeout: 2) else {
                note("윷 연습", "말을 눌렀는데 도착 고리가 안 섰다", probe(app))
                Thread.sleep(forTimeInterval: 0.3)
                continue
            }
            ring.tap()
            var moved = pollProbe(app, timeout: 2.5) { $0["mine"] != before["mine"] || $0["phase"] != "moving" || $0["turn"] != "me" || $0["pending"] != before["pending"] }
            if moved == nil {
                // 고리 한가운데에 다른 말(업기 · 잡기 자리)이 서 있으면 그 말이 누름을 가로챈다 — 같은 말을 한 번 더 눌러 옮긴다(두 번 누르기 규칙).
                ringBlocked += 1
                note("윷 연습", "도착 고리를 눌렀는데 안 감(\(ringBlocked)번째) — 같은 말을 다시 누른다", probe(app))
                tapped?.tap()
                moved = pollProbe(app, timeout: 2.5) { $0["mine"] != before["mine"] || $0["phase"] != "moving" || $0["turn"] != "me" || $0["pending"] != before["pending"] }
            } else {
                ringMoves += 1
            }
            if moved != nil {
                movesDone += 1
                if glowing.isEmpty { enterMoves += 1 }
            }
        }
        let end = waitProbe(app, timeout: 30, "판 끝") { $0["win"] != "-" }
        note("윷 연습", "판 끝 — 던지기 \(throwsDone) · 옮기기 \(movesDone)(고리로 \(ringMoves) · 대기 말 올리기 \(enterMoves)/\(enterTaps)) · 결과 고르기 \(chipPicks) · 고리 가로챔 \(ringBlocked)", end)
        XCTAssertGreaterThan(throwsDone, 4, "던지기를 몇 번 못 했다")
        XCTAssertGreaterThan(movesDone, 3, "말을 몇 번 못 옮겼다")
        XCTAssertGreaterThan(enterMoves, 0, "기다리는 말을 한 번도 판에 못 올렸다(\(enterTaps)번 누름)")
        // 〔12-21 고침 뒤〕 도착 고리를 눌러 안 간 적이 없어야 한다(고치기 전 한 판에 3번 — 잡기 · 업기 자리에서 말 그림이 고리 누름을 가로챔).
        XCTAssertEqual(ringBlocked, 0, "도착 고리를 눌렀는데 안 간 적이 \(ringBlocked)번 있다(말 그림이 고리 누름을 가로챔)")
        XCTAssertTrue(app.buttons["한 판 더"].waitForExistence(timeout: 10) || app.buttons["처음으로"].exists, "결과 단추가 안 섰다")
    }

    // MARK: 줄다리기 연습 — 톡 · 누르고 있기(한 번) · 세 판 끝까지

    func testTugPracticeFullMatchWithRealTouches() {
        let app = launch("games/tug/practice")
        let pad = app.buttons["당기기"]
        XCTAssertTrue(pad.waitForExistence(timeout: 60), "당기기 판이 안 섰다")
        let playing = waitProbe(app, timeout: 30, "첫 판 시작") { $0["tug"] == "practice" && $0["screen"] == "playing" }
        note("줄다리기", "첫 판 시작", playing)
        let frame = pad.frame
        let padPoint = point(app, CGPoint(x: frame.midX, y: frame.midY))

        // ① 톡 10번 — 누를 때마다 엔진(누름 기록)에 들어간다.
        let before = probe(app)?.int("pressesEver") ?? 0
        for _ in 0..<10 { padPoint.tap() }
        let afterTaps = waitProbe(app, timeout: 2, "톡 10번") { _ in true }
        note("줄다리기", "① 톡 10번 뒤", afterTaps)
        XCTAssertGreaterThanOrEqual((afterTaps.int("pressesEver") ?? 0) - before, 6, "톡 10번 중 들어간 누름이 너무 적다: \(afterTaps)")

        // ② 누르고 있기 1.5초 = 한 번(손을 떼야 다시 센다).
        if afterTaps["screen"] == "playing", afterTaps["break"] == "0" {
            let b = afterTaps.int("pressesEver") ?? 0
            padPoint.press(forDuration: 1.5)
            let held = waitProbe(app, timeout: 2, "쥐고 있기") { _ in true }
            note("줄다리기", "② 1.5초 쥔 뒤", held)
            XCTAssertLessThanOrEqual((held.int("pressesEver") ?? 0) - b, 1, "쥐고 있는 동안 여러 번 셌다: \(held)")
        }

        // ③ 세 판 끝까지 — 판마다 박자에 맞춰 누르기(사람처럼 계속 톡). 판 사이 쉼에는 기다린다.
        var taps = 0
        let deadline = Date().addingTimeInterval(150)
        var lastPos: Set<String> = []
        while Date() < deadline {
            guard let p = probe(app) else { Thread.sleep(forTimeInterval: 0.2); continue }
            if p["finished"] != "-" { break }
            if let pos = p["pos"] { lastPos.insert(pos) }
            if p["screen"] == "playing", p["break"] == "0" {
                padPoint.tap()
                taps += 1
            } else {
                Thread.sleep(forTimeInterval: 0.2)
            }
        }
        let end = waitProbe(app, timeout: 30, "판 끝") { $0["finished"] != "-" }
        note("줄다리기", "③ 판 끝(톡 \(taps)번 · 본 줄 자리 \(lastPos.sorted()))", end)
        XCTAssertGreaterThan(end.int("pressesEver") ?? 0, 20, "판 내내 누름이 거의 안 들어갔다: \(end)")
        XCTAssertGreaterThan(lastPos.count, 1, "판 내내 줄 자리가 한 번도 안 움직였다")
        XCTAssertTrue(app.buttons["다시 연습"].waitForExistence(timeout: 10) || app.buttons["로비로"].exists, "결과 단추가 안 섰다")
    }

    /// [당기기]는 닿는 순간 한 번 세고 `isDown` 깃발(@State)을 세운 뒤, 손을 뗄 때(`onEnded`)만 깃발을 내린다. 제스처가 **끝나지 않고 취소되면**
    /// (`onEnded` 가 안 온다) 깃발이 선 채로 남아 그 판 동안 [당기기]가 다시는 안 센다. 언덕 페달 · 탱크 막대는 `@GestureState` 라 취소에도 풀린다.
    /// 사람이 두 엄지로 번갈아 두드리는 것(두 손가락이 겹쳐 닿음)과 두 손가락 톡을 해 본 뒤, 한 손가락 톡이 여전히 세는지 본다.
    func testTugPullPadAfterTwoFingerTouches() {
        let app = launch("games/tug/practice")
        let pad = app.buttons["당기기"]
        XCTAssertTrue(pad.waitForExistence(timeout: 60), "당기기 판이 안 섰다")
        _ = waitProbe(app, timeout: 30, "첫 판 시작") { $0["tug"] == "practice" && $0["screen"] == "playing" }
        // 첫 박자(0.5초)의 앞 경계(0.25초) 전 누름은 규칙상 어느 박자에도 안 든다 — 첫 박자 창이 열린 뒤 누른다.
        Thread.sleep(forTimeInterval: 0.6)
        let frame = pad.frame
        let padPoint = point(app, CGPoint(x: frame.midX, y: frame.midY))
        let b0 = probe(app)?.int("pressesEver") ?? 0
        padPoint.tap()
        let one = waitProbe(app, timeout: 2, "톡 한 번") { ($0.int("pressesEver") ?? 0) > b0 }
        note("줄다리기 두 손가락", "한 손가락 톡", one)
        // 두 손가락 톡 · 두 손가락 오므리기(두 엄지가 겹쳐 닿은 것) → 한 손가락 톡 5번. 톡 도중 판이 끝나면(컴퓨터가 이김) 쉬는 동안의 톡은
        // 규칙상 안 세므로 다음 판에서 다시 잰다.
        var measured = false
        for _ in 0..<3 where !measured {
            let ready = waitProbe(app, timeout: 20, "판 시작") { $0["screen"] == "playing" && $0["break"] == "0" }
            guard ready["screen"] == "playing", ready["break"] == "0" else { break }
            Thread.sleep(forTimeInterval: 0.6)
            pad.twoFingerTap()
            pad.pinch(withScale: 1.4, velocity: 2)
            let afterTwo = waitProbe(app, timeout: 2, "두 손가락 뒤") { _ in true }
            note("줄다리기 두 손가락", "두 손가락 톡 · 오므리기 뒤", afterTwo)
            guard afterTwo["screen"] == "playing", afterTwo["break"] == "0" else { continue }
            let b1 = afterTwo.int("pressesEver") ?? 0
            for _ in 0..<5 { padPoint.tap() }
            let after = waitProbe(app, timeout: 2, "한 손가락 톡 5번") { _ in true }
            note("줄다리기 두 손가락", "다시 한 손가락 톡 5번 뒤", after)
            guard after["screen"] == "playing", after["break"] == "0", after["round"] == afterTwo["round"] else { continue }
            measured = true
            XCTAssertGreaterThanOrEqual((after.int("pressesEver") ?? 0) - b1, 3,
                                        "두 손가락으로 누른 뒤 [당기기]가 한 손가락 톡을 안 센다(눌림 깃발이 선 채로 굳음): \(afterTwo) → \(after)")
        }
        XCTAssertTrue(measured, "세 번 다 판이 톡 도중에 끝나 재지 못했다")
    }

    // MARK: 탱크 1:1 — 겨눔 막대(끌면 포탑이 돈다 · 떼면 쏜다) · 지뢰

    func testTankDuelAimStickWithRealTouches() {
        let app = launch("games/tank-duel/touch")
        let tid = "tank-touch-probe"
        let started = waitProbe(app, id: tid, timeout: 60, "판 시작") { $0["screen"] == "playing" && ($0.int("tick") ?? 0) > 200 }
        note("탱크 겨눔", "판 시작", started)
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "이 게임은 화면을 보며 해요")).allElementsBoundByIndex
        guard let band = all.first(where: { abs($0.frame.height - 132) < 10 && $0.frame.width > 200 })?.frame else {
            XCTFail("조작 띠를 못 찾았다")
            return
        }
        let r: CGFloat = 52
        let aimCenter = CGPoint(x: band.maxX - 6 - r, y: band.midY)
        let mineCenter = CGPoint(x: band.midX, y: band.midY)

        func aimDrag(_ dx: CGFloat, _ dy: CGFloat, _ step: String) -> Probe {
            let shots0 = probe(app, id: tid)?.int("shots") ?? 0
            point(app, aimCenter).press(forDuration: 0.05, thenDragTo: point(app, CGPoint(x: aimCenter.x + dx, y: aimCenter.y + dy)),
                                        withVelocity: .fast, thenHoldForDuration: 1.0)
            let after = waitProbe(app, id: tid, timeout: 3, step) { ($0.int("shots") ?? 0) > shots0 }
            note("탱크 겨눔", step, after)
            Thread.sleep(forTimeInterval: 1.1)   // 다시 쏘기까지(1초에 한 발)
            return after
        }
        func gap(_ a: Int, _ b: Int) -> Int { let d = abs(a - b) % 256; return min(d, 256 - d) }

        let right = aimDrag(r * 0.9, 0, "① 오른쪽으로 끌어 1초 쥐고 뗌")
        let left = aimDrag(-r * 0.9, 0, "② 왼쪽으로 끌어 1초 쥐고 뗌")
        let up = aimDrag(0, -r * 0.9, "③ 위로 끌어 1초 쥐고 뗌")
        let rT = right.int("aimT") ?? -1
        let lT = left.int("aimT") ?? -1
        let uT = up.int("aimT") ?? -1
        XCTAssertGreaterThanOrEqual(gap(rT, lT), 120, "오른쪽 · 왼쪽으로 겨눴는데 포탑 겨눈 곳이 반대가 아니다: \(rT) · \(lT)")
        XCTAssertTrue((50...78).contains(gap(rT, uT)), "위로 겨눈 곳이 오른쪽과 직각이 아니다: \(rT) · \(uT)")
        // 포탑은 겨눈 곳으로 돈다(1초 쥔 뒤면 다 돌았다).
        XCTAssertLessThanOrEqual(gap(up.int("aim") ?? -100, uT), 8, "위로 1초 쥐었는데 포탑이 그쪽으로 안 돌았다: \(up)")

        // ④ 지뢰 단추.
        let mines0 = probe(app, id: tid)?.int("mines") ?? 0
        point(app, mineCenter).tap()
        note("탱크 겨눔", "④ 지뢰 단추 뒤", waitProbe(app, id: tid, timeout: 3, "지뢰") { ($0.int("mines") ?? 0) > mines0 })
    }
}
