import XCTest

/// 이 컴퓨터 안의 가짜 서버(`ios/scripts/local-test-server.py` · 127.0.0.1)만 보는 손가락 시험의 공통 바탕 — 로그인 · 화면 남기기 · 시스템 창.
/// 실행은 늘 `ios/scripts/run-cold-start-touch.sh`(서버 · 봉인 확인 · 영상까지 한 번에). 스스로는 시험이 없다.
class LocalServerUITestCase: XCTestCase {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    var base = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let port = ProcessInfo.processInfo.environment["AING_LOCAL_PORT"], !port.isEmpty else {
            throw XCTSkip("AING_LOCAL_PORT 가 없어 건너뛴다 — run-cold-start-touch.sh 로 돌린다")
        }
        base = "http://127.0.0.1:\(port)"
        control("reset")
    }

    override func tearDown() {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: - 도우미

    @discardableResult
    func control(_ verb: String) -> [String: Any] {
        let done = expectation(description: verb)
        var answer: [String: Any] = [:]
        URLSession.shared.dataTask(with: URL(string: "\(base)/control/\(verb)")!) { data, _, _ in
            answer = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 40)
        return answer
    }

    func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckLocalServer", base]
        app.launch()
        return app
    }

    func appears(_ element: XCUIElement, _ seconds: TimeInterval = 20, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), message, file: file, line: line)
    }

    /// 시스템 창(알림 권한 · '앱에서 열기' · 로그인 창 허락)의 단추를 누른다. 없으면 넘어간다.
    func tapSystem(_ labels: [String], wait seconds: TimeInterval = 6) {
        let wanted = NSPredicate(format: "label IN %@", labels)
        let button = springboard.buttons.matching(wanted).firstMatch
        if button.waitForExistence(timeout: seconds) { button.tap() }
    }

    /// 로그아웃 상태로: 서버가 옛 로그인을 끊는다(실제로 만료됐을 때와 같은 길).
    func signedOutApp() -> XCUIApplication {
        control("set?revoked=1")
        let app = launch()
        appears(app.buttons[Self.emailEntry], 30, "로그인 화면이 안 떴다")
        control("set?revoked=0")
        return app
    }

    /// 첫 화면(구글 · 애플 두 단추)에서 이메일 화면으로 가는 글 단추.
    static let emailEntry = "이메일 계정으로 로그인"

    func signInByEmail(_ app: XCUIApplication) {
        if !app.textFields["이메일"].exists { app.buttons[Self.emailEntry].tap() }
        let email = app.textFields["이메일"]
        appears(email, 20, "이메일 칸이 없다")
        email.tap()
        email.typeText("local@aing-check.invalid")
        let password = app.secureTextFields["비밀번호"]
        password.tap()
        password.typeText("local-password\n")
        // 시스템 암호 저장 창(앱 트리에 붙는다).
        let notNow = app.buttons["지금 안 함"]
        if notNow.waitForExistence(timeout: 8) { notNow.tap() }
    }

    /// 로그인해 둔 뒤 앱을 끈다(알림 권한 설명은 [알림 켜기] → 허용).
    func signedInThenKilled() -> XCUIApplication {
        let app = signedOutApp()
        signInByEmail(app)
        appears(app.tabBars.firstMatch, 30, "탭이 안 떴다")
        let primer = app.buttons["알림 켜기"]
        if primer.waitForExistence(timeout: 12) {
            primer.tap()
            tapSystem(["허용", "Allow"])
        }
        sleep(1)
        app.terminate()
        return app
    }

    /// 사파리에서 초대 안내 쪽을 열고 [앱에서 열기]를 누른다.
    func openInviteFromSafari(_ code: String = "K7Q2M9XA") {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        safari.open(URL(string: "\(base)/g/\(code)")!)
        let open = safari.webViews.links["앱에서 열기"]
        appears(open, 30, "초대 안내 쪽이 안 열렸다")
        // 사파리가 처음 켜지면 도움말 풍선이 첫 누름을 먹는다 — 앱이 앞으로 올 때까지 사람처럼 다시 누른다.
        let app = XCUIApplication()
        for _ in 0..<3 {
            open.tap()
            for owner in [safari, springboard] where owner.buttons["열기"].waitForExistence(timeout: 2) {
                owner.buttons["열기"].tap()
                break
            }
            if app.wait(for: .runningForeground, timeout: 4) { return }
        }
    }
}
