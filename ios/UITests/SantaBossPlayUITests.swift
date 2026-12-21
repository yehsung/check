import XCTest

/// 산타 보스전 — 손가락으로 한 판 끝까지(대표 상시 규칙 r_xIFgOU2arRYq "사람이 하듯 실제 조작으로 한 판을 끝까지 해 보는 시험").
///
/// 화면 좌표 터치(누르기 · 끌기)만으로 [도전] → 시작 → 움직이기 · 던지기 → 잡기(또는 지기)까지 간다. 판 상태는 데모 갈고리
/// `-AingCheckDemoSantaProbe YES` 가 웹 화면 왼쪽 위에 거의 투명하게 쓰는 한 줄('probe phase=… hp=… …')로 읽는다 — 터치는 그 줄을
/// 지나간다(pointer-events none). 판 조작은 모두 XCUICoordinate 누르기 · 끌기다(웹 갈고리로 이기지 않는다).
///
/// 이기는 판만 시험용 쉬운 값 하나를 쓴다: `-AingCheckDemoSantaGod YES`(산타 공격에 맞아도 하트가 안 준다). 산타 기운 60 · 패턴 · 방패는 그대로.
/// 지는 판은 진짜 값 그대로다. 서버는 데모 스텁(시작 ok · 잡기 ok — 실서버 호출 없음).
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
        var raw = ""
    }

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 도우미

    private func launch(god: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "me/missions", "-AingCheckDemoQuietBanner", "YES",
                               "-AingCheckDemoSantaProbe", "YES"] + (god ? ["-AingCheckDemoSantaGod", "YES"] : [])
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
            case "cv" where nums.count == 4: p.canvas = CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
            case "xb" where nums.count == 4: p.close = CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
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

    private func note(_ line: String) { print("SANTA-PLAY: \(line)") }

    /// 미션 화면 산타 줄 [도전] → 가로 판 화면 · 준비 글.
    private func openGame(_ app: XCUIApplication) -> Probe {
        let play = app.buttons["산타 보스전 도전"]
        XCTAssertTrue(play.waitForExistence(timeout: 60), "미션 화면에 산타 줄 [도전]이 없다")
        shot(app, "1-missions-row")
        play.tap()
        let ready = waitProbe(app, timeout: 20, "판 화면이 안 떴다") { $0.phase == "ready" && $0.viewport.width > 0 && $0.canvas.width > 0 }
        XCTAssertGreaterThan(ready.viewport.width, ready.viewport.height, "판 화면이 가로가 아니다: \(ready.raw)")
        sleep(1)
        shot(app, "2-ready-landscape")
        note("열림 \(ready.raw)")
        return ready
    }

    /// 화면을 눌러 시작 → 서버 시작 ok → 판.
    private func start(_ app: XCUIApplication, _ p: Probe) -> Probe {
        point(app, p, gx: 400, gy: 300).tap()
        let playing = waitProbe(app, timeout: 15, "눌러도 판이 시작되지 않았다") { $0.phase == "play" }
        note("시작 \(playing.raw)")
        return playing
    }

    // MARK: 이기는 판(시험용 쉬운 값: 맞지 않는 몸)

    func testWinByTouch() {
        let app = launch(god: true)
        var p = openGame(app)
        p = start(app, p)
        XCTAssertEqual(p.tries, 3, "도전 수가 서버 값(데모 3)이 아니다")

        // ① 누른 자리로 움직인다(가로 돌림 뒤 좌표가 맞는가) — 왼쪽 150 · 오른쪽 650.
        for gx in [150.0, 650.0] {
            point(app, p, gx: gx, gy: 380).tap()
            p = waitProbe(app, timeout: 4, "누른 자리(\(Int(gx)))로 안 움직였다") { abs(Double($0.plx) - gx) <= 20 }
            note("누름 \(Int(gx)) → plx \(p.plx)")
        }
        XCTAssertGreaterThanOrEqual(p.shots, 2, "누를 때 눈덩이가 안 나갔다")
        shot(app, "3-tap-move")

        // ② 끌면 따라온다(누른 채 200 → 600).
        let before = p.shots
        point(app, p, gx: 200, gy: 380).press(forDuration: 0.15, thenDragTo: point(app, p, gx: 600, gy: 380))
        p = waitProbe(app, timeout: 4, "끌어도 안 따라왔다") { abs($0.plx - 600) <= 25 }
        note("끌기 200→600 → plx \(p.plx) · 던짐 \(p.shots - before)")
        shot(app, "4-drag-move")

        // ③ 잠깐 멈춤 — 앱을 내렸다 올리면 멈춰 있고, 누르면 이어 한다(그 누름은 던지지 않는다).
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        p = waitProbe(app, timeout: 10, "앱을 내렸다 올렸는데 멈추지 않았다") { $0.paused }
        shot(app, "5-paused")
        let shotsPaused = p.shots
        sleep(1)
        let still = probe(app) ?? p
        XCTAssertEqual(still.plx, p.plx, "멈춘 동안 움직였다")
        point(app, p, gx: Double(p.plx), gy: 380).tap()
        p = waitProbe(app, timeout: 4, "눌러도 이어 하지 않았다") { !$0.paused }
        XCTAssertEqual(p.shots, shotsPaused, "이어 하는 누름이 눈덩이를 던졌다")
        note("멈춤 → 이어 함 \(p.raw)")

        // ④ 산타 밑으로 가서 눌러 던지기를 되풀이 — 잡을 때까지(사람처럼 보이는 자리를 누른다). 가끔은 끌어서 옮긴다.
        let deadline = Date().addingTimeInterval(360)
        var taps = 0, drags = 0
        while Date() < deadline {
            guard let now = probe(app) else { continue }
            p = now
            if p.phase != "play" { break }
            let target = Double(min(770, max(30, p.bx)))
            if taps % 12 == 11 {
                point(app, p, gx: Double(p.plx), gy: 380).press(forDuration: 0.05, thenDragTo: point(app, p, gx: target, gy: 380))
                drags += 1
            } else {
                point(app, p, gx: target, gy: 380).tap()
            }
            taps += 1
            if taps % 25 == 0 { note("진행 누름 \(taps) · \(p.raw)") }
            if taps == 40 { shot(app, "6-mid-fight") }
        }
        note("잡기까지 누름 \(taps) · 끌기 \(drags) · \(p.raw)")
        let won = waitProbe(app, timeout: 20, "산타를 잡지 못했다(\(taps)번 누름)") { $0.phase == "won" }
        XCTAssertEqual(won.hp, 0)
        sleep(1)
        shot(app, "7-won")
        note("잡음 \(won.raw)")

        // ⑤ 닫기 ✕ — 판 화면이 내려가고 미션 화면(세로)이 돌아온다.
        let web = app.webViews.firstMatch
        let cx = (won.close.midX) / won.viewport.width, cy = (won.close.midY) / won.viewport.height
        XCTAssertGreaterThan(won.close.width, 0, "닫기 ✕ 가 안 보인다")
        web.coordinate(withNormalizedOffset: CGVector(dx: cx, dy: cy)).tap()
        let back = app.buttons["산타 보스전 도전"]
        XCTAssertTrue(back.waitForExistence(timeout: 10), "✕ 를 눌러도 미션 화면으로 안 돌아왔다")
        // 줄 부제('이미 잡았어요')는 닫은 뒤 서버 상태를 다시 읽어 정한다 — 데모 스텁은 상태를 기억하지 않아 늘 '안 가짐'이다
        // (잡기 답 owned → 줄 바뀜은 스토어 시험 `V1029SantaBossPhoneTests.clearRetriesSameToken` 이 잰다).
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.height, window.width, "닫은 뒤 세로로 안 돌아왔다")
        sleep(1)
        shot(app, "8-closed-owned")
    }

    // MARK: 지는 판(진짜 값)

    func testLoseThenRetryByTouch() {
        let app = launch(god: false)
        var p = openGame(app)
        p = start(app, p)
        // 한 번 움직여 두고(누름) 가만히 선다 — 산타 공격을 맞아 하트 다섯이 다 닳을 때까지.
        point(app, p, gx: 400, gy: 380).tap()
        p = waitProbe(app, timeout: 240, "하트가 다 닳지 않았다") { $0.phase == "lost" }
        sleep(1)
        shot(app, "L1-lost")
        note("짐 \(p.raw)")
        // 다시 하기 — 눌러서 새 판(서버 시작을 새로 부른다 · 도전 수 +1 은 서버 값 — 데모는 늘 3).
        sleep(1)
        point(app, p, gx: 400, gy: 300).tap()
        p = waitProbe(app, timeout: 15, "진 뒤 눌러도 다시 시작하지 않았다") { $0.phase == "play" && $0.hearts == 5 }
        shot(app, "L2-retry")
        note("다시 함 \(p.raw)")
        let web = app.webViews.firstMatch
        web.coordinate(withNormalizedOffset: CGVector(dx: p.close.midX / p.viewport.width, dy: p.close.midY / p.viewport.height)).tap()
        XCTAssertTrue(app.buttons["산타 보스전 도전"].waitForExistence(timeout: 10), "판 중 ✕ 로 닫히지 않았다")
    }
}
