import XCTest

/// 산타 보스전 — 손가락으로 한 판 끝까지(대표 상시 규칙 r_xIFgOU2arRYq "사람이 하듯 실제 조작으로 한 판을 끝까지 해 보는 시험")
/// · 입력이 엔진까지(r_xstqW2MNqxbG) — 12-22 B 판(판타지 액션 · #d_qNxn5QMLumEW): [던지기] 단추 · 결과 화면 [나가기] 단추가 새로 생겼다.
///
/// 화면 좌표 터치(누르기 · 끌기)만으로 [도전] → [시작] → 움직이기 · 던지기 → 잡기(또는 지기)까지 간다. 판 상태 · 단추 자리는 데모 갈고리
/// `-AingCheckDemoSantaProbe YES` 가 웹 화면 왼쪽 위에 거의 투명하게 쓰는 한 줄('probe phase=… hp=… … scr=… exit=… sk=…')로 읽는다 —
/// 터치는 그 줄을 지나간다(pointer-events none). 판 조작은 모두 XCUICoordinate 누르기 · 끌기다(웹 갈고리로 이기지 않는다).
///
/// 시험용 쉬운 값: 이기는 판만 `-AingCheckDemoSantaGod`(산타 공격에 맞아도 하트가 안 준다 · `FIRST` 면 첫 판만) ·
/// 입력 길 짧은 시험만 `-AingCheckDemoSantaQuickHp 3`(판마다 산타 기운 3). 지는 판은 진짜 값 그대로다. 서버는 데모 스텁(실서버 호출 없음).
///
/// 실행: `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/SantaBossPlayUITests`

final class SantaBossPlayUITests: XCTestCase {
    struct Probe {
        var phase = ""
        var hp = 0, hearts = 0, bx = 0, plx = 0, shots = 0, hits = 0, tries = 0
        var paused = false
        var canvas = CGRect.zero, close = CGRect.zero
        var viewport = CGSize.zero
        /// 화면 종류(ready · panel · vic · wait · -) · 단추 자리(게임 좌표 800×450) · 서버 인정(clr — 없으면 "-").
        var screen = "", clr = ""
        var again = CGRect.null, exit = CGRect.null, start = CGRect.null
        var skill = CGPoint.zero, skillRadius = 0.0
        var raw = ""
    }

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 도우미

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "me/missions", "-AingCheckDemoQuietBanner", "YES",
                               "-AingCheckDemoSantaProbe", "YES"] + extra
        // 어두운 · 밝은 모드: xcodebuild 에 TEST_RUNNER_SANTA_APPEARANCE=dark|light (데모 앱은 시뮬레이터 모양이 아니라 이 인자를 따른다).
        if let mode = ProcessInfo.processInfo.environment["SANTA_APPEARANCE"], !mode.isEmpty {
            app.launchArguments += ["-AingCheckDemoAppearance", mode]
        }
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func probe(_ app: XCUIApplication) -> Probe? {
        let element = app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'probe '")).firstMatch
        guard element.exists else { return nil }
        let text = element.label
        var p = Probe(raw: text)
        for part in text.split(separator: " ") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2 else { continue }
            let nums = kv[1].split(separator: ",").compactMap { Double($0) }
            let rect = nums.count == 4 ? CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3]) : CGRect.null
            switch kv[0] {
            case "phase": p.phase = kv[1]
            case "hp": p.hp = Int(kv[1]) ?? 0
            case "hearts": p.hearts = Int(kv[1]) ?? 0
            case "bx": p.bx = Int(kv[1]) ?? 0
            case "plx": p.plx = Int(kv[1]) ?? 0
            case "shots": p.shots = Int(kv[1]) ?? 0
            case "hits": p.hits = Int(kv[1]) ?? 0
            case "tries": p.tries = Int(kv[1]) ?? 0
            case "paused": p.paused = kv[1] == "1"
            case "scr": p.screen = kv[1]
            case "clr": p.clr = kv[1]
            case "cv" where nums.count == 4: p.canvas = rect
            case "xb" where nums.count == 4: p.close = rect
            case "again": p.again = rect
            case "exit": p.exit = rect
            case "start": p.start = rect
            case "sk" where nums.count == 3: p.skill = CGPoint(x: nums[0], y: nums[1]); p.skillRadius = nums[2]
            case "vw" where nums.count == 2: p.viewport = CGSize(width: nums[0], height: nums[1])
            default: break
            }
        }
        return p
    }

    private func waitProbe(_ app: XCUIApplication, timeout: TimeInterval, _ what: String,
                           until condition: (Probe) -> Bool) -> Probe {
        let deadline = Date().addingTimeInterval(timeout)
        var last: Probe?
        while Date() < deadline {
            if let p = probe(app) {
                last = p
                if condition(p) { return p }
            }
            usleep(150_000)
        }
        XCTFail("\(what) — \(timeout)초 안에 안 됨. 마지막: \(last?.raw ?? "줄 없음")")
        return last ?? Probe()
    }

    /// 게임 논리 좌표(800×450) → 웹뷰 위 화면 좌표.
    private func point(_ app: XCUIApplication, _ p: Probe, gx: Double, gy: Double) -> XCUICoordinate {
        let web = app.webViews.firstMatch
        let x = (p.canvas.minX + gx / 800 * p.canvas.width) / p.viewport.width
        let y = (p.canvas.minY + gy / 450 * p.canvas.height) / p.viewport.height
        return web.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// 게임 좌표 단추(사각형) 가운데를 누른다.
    private func tapButton(_ app: XCUIApplication, _ p: Probe, _ rect: CGRect, _ name: String) {
        XCTAssertFalse(rect.isNull, "\(name) 단추가 화면에 없다: \(p.raw)")
        point(app, p, gx: rect.midX, gy: rect.midY).tap()
    }

    private func skillPoint(_ app: XCUIApplication, _ p: Probe) -> XCUICoordinate {
        XCTAssertGreaterThan(p.skillRadius, 0, "[던지기] 단추 자리를 못 읽었다: \(p.raw)")
        return point(app, p, gx: p.skill.x, gy: p.skill.y)
    }

    /// 판 화면의 ✕(웹 단추 · 화면 좌표).
    private func tapClose(_ app: XCUIApplication, _ p: Probe) {
        XCTAssertGreaterThan(p.close.width, 0, "닫기 ✕ 가 안 보인다")
        app.webViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: p.close.midX / p.viewport.width,
                                                                          dy: p.close.midY / p.viewport.height)).tap()
    }

    /// 판 화면이 내려가고 미션 화면(세로)이 돌아왔다.
    private func expectMissions(_ app: XCUIApplication, _ what: String) {
        XCTAssertTrue(app.buttons["산타 보스전 도전"].waitForExistence(timeout: 10), "\(what) 미션 화면으로 안 돌아왔다")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.height, window.width, "\(what) 세로로 안 돌아왔다")
    }

    private func note(_ line: String) { print("SANTA-PLAY: \(line)") }

    /// 미션 화면 산타 줄 [도전] → 가로 판 화면 · 첫 화면([시작] 단추).
    private func openGame(_ app: XCUIApplication, shots: Bool) -> Probe {
        let play = app.buttons["산타 보스전 도전"]
        XCTAssertTrue(play.waitForExistence(timeout: 60), "미션 화면에 산타 줄 [도전]이 없다")
        if shots { sleep(1); shot(app, "S1-missions") }
        play.tap()
        let ready = waitProbe(app, timeout: 20, "판 화면이 안 떴다") {
            $0.phase == "ready" && $0.viewport.width > 0 && $0.canvas.width > 0 && !$0.start.isNull
        }
        XCTAssertGreaterThan(ready.viewport.width, ready.viewport.height, "판 화면이 가로가 아니다: \(ready.raw)")
        sleep(1)
        if shots { shot(app, "S2-ready") }
        note("열림 \(ready.raw)")
        return ready
    }

    /// 첫 화면 [시작] 단추 → 서버 시작 ok → 판.
    private func startByButton(_ app: XCUIApplication, _ p: Probe) -> Probe {
        tapButton(app, p, p.start, "[시작]")
        let playing = waitProbe(app, timeout: 15, "[시작]을 눌러도 판이 시작되지 않았다") { $0.phase == "play" }
        note("시작 \(playing.raw)")
        return playing
    }

    /// 누름 · 끌기 · [던지기] 단추(제자리) · 단추 손가락 끌기(안 움직임) — 판 중 입력 넷이 엔진까지 가는가.
    private func checkPlayInputs(_ app: XCUIApplication, _ start: Probe) -> Probe {
        var p = start
        // ① 누른 자리로 움직이며 던진다(가로 돌림 뒤 좌표가 맞는가) — 왼쪽 150 · 오른쪽 650.
        for gx in [150.0, 650.0] {
            let before = p.shots
            point(app, p, gx: gx, gy: 380).tap()
            p = waitProbe(app, timeout: 4, "누른 자리(\(Int(gx)))로 안 움직였다") { abs(Double($0.plx) - gx) <= 20 && $0.shots > before }
            note("누름 \(Int(gx)) → plx \(p.plx) · 던짐 \(p.shots - before)")
        }
        // ② 끌면 따라온다(누른 채 200 → 600).
        point(app, p, gx: 200, gy: 380).press(forDuration: 0.15, thenDragTo: point(app, p, gx: 600, gy: 380))
        p = waitProbe(app, timeout: 4, "끌어도 안 따라왔다") { abs($0.plx - 600) <= 25 }
        sleep(1)
        p = probe(app) ?? p
        note("끌기 200→600 → plx \(p.plx)")
        // ③ [던지기] 단추 — 그 자리에서 던진다(아잉이는 안 움직인다).
        let x0 = p.plx, s0 = p.shots
        skillPoint(app, p).tap()
        p = waitProbe(app, timeout: 4, "[던지기] 단추를 눌러도 안 던졌다") { $0.shots > s0 }
        usleep(500_000)
        p = probe(app) ?? p
        XCTAssertLessThanOrEqual(abs(p.plx - x0), 3, "[던지기] 단추를 눌렀더니 아잉이가 움직였다: \(x0) → \(p.plx)")
        note("[던지기] 단추 → 던짐 \(p.shots - s0) · plx \(x0) → \(p.plx)")
        // ④ [던지기] 단추에서 시작한 손가락은 끌어도 안 움직인다(그 누름으로 한 번 던진다).
        let s1 = p.shots
        skillPoint(app, p).press(forDuration: 0.1, thenDragTo: point(app, p, gx: 120, gy: 380))
        usleep(700_000)
        p = probe(app) ?? p
        XCTAssertLessThanOrEqual(abs(p.plx - x0), 3, "[던지기] 단추에서 끌었더니 아잉이가 움직였다: \(x0) → \(p.plx)")
        XCTAssertGreaterThan(p.shots, s1, "[던지기] 단추를 누른 채 끌 때 던지지 않았다")
        note("[던지기] 단추 끌기 → plx \(p.plx) · 던짐 \(p.shots - s1)")
        return p
    }

    /// 산타 밑을 눌러 던지기를 되풀이해 잡는다(사람처럼 보이는 자리를 누른다 · 가끔 끌기 · 산타 밑에 서 있으면 [던지기] 단추).
    private func fightUntilWon(_ app: XCUIApplication, _ start: Probe, limit: TimeInterval, midShot: String?) -> Probe {
        var p = start
        let deadline = Date().addingTimeInterval(limit)
        var taps = 0, drags = 0, skills = 0
        while Date() < deadline {
            guard let now = probe(app) else { continue }
            p = now
            if p.phase != "play" { break }
            let target = Double(min(770, max(30, p.bx)))
            if taps % 12 == 11 {
                point(app, p, gx: Double(p.plx), gy: 320).press(forDuration: 0.05, thenDragTo: point(app, p, gx: target, gy: 320))
                drags += 1
            } else if abs(Double(p.plx) - target) < 18 && taps % 3 == 1 {
                skillPoint(app, p).tap()
                skills += 1
            } else {
                // 높이 320 — 오른쪽 끝(770)을 눌러도 [던지기] 단추(748,406 · 반지름 31+8)에 안 걸린다.
                point(app, p, gx: target, gy: 320).tap()
            }
            taps += 1
            if taps % 25 == 0 { note("진행 누름 \(taps) · \(p.raw)") }
            if taps == 40, let midShot { shot(app, midShot) }
        }
        note("잡기까지 누름 \(taps) · 끌기 \(drags) · [던지기] 단추 \(skills) · \(p.raw)")
        // 잡기(서버 인정) — 잡기 답이 와야 VICTORY 단추가 선다.
        let won = waitProbe(app, timeout: 25, "산타를 잡지 못했다(\(taps)번 누름)") { $0.phase == "won" && $0.clr != "-" && !$0.exit.isNull }
        XCTAssertEqual(won.hp, 0)
        XCTAssertEqual(won.clr, "ok", "서버가 잡기를 인정하지 않았다: \(won.raw)")
        XCTAssertEqual(won.screen, "vic", "VICTORY 화면이 아니다: \(won.raw)")
        return won
    }

    // MARK: 입력이 엔진까지(짧은 시험 · 쉬운 값 둘: 맞지 않는 몸 · 산타 기운 3)

    func testInputReachesEngine() {
        let app = launch(["-AingCheckDemoSantaGod", "YES", "-AingCheckDemoSantaQuickHp", "3"])
        var p = openGame(app, shots: false)
        p = startByButton(app, p)
        p = checkPlayInputs(app, p)
        p = fightUntilWon(app, p, limit: 60, midShot: nil)
        // VICTORY 에서 단추 밖을 누르면 다시 시작(예전처럼) — [나가기] 자리만 빼고.
        sleep(1)
        point(app, p, gx: 400, gy: 200).tap()
        p = waitProbe(app, timeout: 15, "VICTORY 에서 눌러도 다시 시작하지 않았다") { $0.phase == "play" }
        p = fightUntilWon(app, p, limit: 60, midShot: nil)
        // VICTORY [나가기] → close 메시지 → 판 화면이 내려간다(✕ 와 같은 길).
        tapButton(app, p, p.exit, "VICTORY [나가기]")
        expectMissions(app, "VICTORY [나가기]를 눌러도")
    }

    // MARK: 한 판 끝까지 — 이기는 판(쉬운 값: 첫 판만 맞지 않는 몸) → [다시 도전] → 지는 판(진짜 값) → 멈춤 → [나가기] → 다시 열기 → ✕

    func testFullGameByTouch() {
        let app = launch(["-AingCheckDemoSantaGod", "FIRST"])
        var p = openGame(app, shots: true)
        p = startByButton(app, p)
        XCTAssertEqual(p.tries, 3, "도전 수가 서버 값(데모 3)이 아니다")
        p = checkPlayInputs(app, p)
        p = fightUntilWon(app, p, limit: 360, midShot: "S3-play")
        sleep(2)
        shot(app, "S4-victory")
        note("잡음 \(p.raw)")

        // VICTORY [다시 도전] → 새 판(서버 시작을 새로 부른다) — 둘째 판부터는 진짜 값.
        tapButton(app, p, p.again, "VICTORY [다시 도전]")
        p = waitProbe(app, timeout: 15, "[다시 도전]을 눌러도 새 판이 아니다") { $0.phase == "play" && $0.hearts == 5 && $0.hp == 60 }
        note("다시 도전 \(p.raw)")

        // 잠깐 멈춤 — 앱을 내렸다 올리면 멈춰 있고, 누르면 이어 한다(그 누름은 던지지 않는다).
        point(app, p, gx: 400, gy: 380).tap()
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        p = waitProbe(app, timeout: 10, "앱을 내렸다 올렸는데 멈추지 않았다") { $0.paused }
        shot(app, "S5-paused")
        let shotsPaused = p.shots
        sleep(1)
        let still = probe(app) ?? p
        XCTAssertEqual(still.plx, p.plx, "멈춘 동안 움직였다")
        point(app, p, gx: Double(p.plx), gy: 380).tap()
        p = waitProbe(app, timeout: 4, "눌러도 이어 하지 않았다") { !$0.paused }
        XCTAssertEqual(p.shots, shotsPaused, "이어 하는 누름이 눈덩이를 던졌다")
        note("멈춤 → 이어 함 \(p.raw)")

        // 지는 판 — 가만히 서서 산타 공격을 맞아 하트 다섯이 다 닳을 때까지(진짜 값).
        p = waitProbe(app, timeout: 240, "하트가 다 닳지 않았다") { $0.phase == "lost" && !$0.exit.isNull }
        sleep(2)
        shot(app, "S6-lost")
        note("짐 \(p.raw)")
        XCTAssertFalse(p.again.isNull, "진 판에 [다시 도전] 단추가 없다")

        // 진 판 [나가기] → 판 화면이 내려가고 미션 화면(세로).
        tapButton(app, p, p.exit, "진 판 [나가기]")
        expectMissions(app, "진 판 [나가기]를 눌러도")
        sleep(1)

        // 다시 열기 → ✕ 로 닫기.
        p = openGame(app, shots: false)
        tapClose(app, p)
        expectMissions(app, "✕ 를 눌러도")
        sleep(1)
        shot(app, "S7-closed")
    }
}
