import XCTest

/// 〔종합 검토 12-23〕 그룹 없이 근무를 켜 둔 채 그룹에 들어간 뒤에도 [근무 종료]가 되는지 **손가락으로**.
/// 가짜 서버는 운영 `work_phone_stop` 처럼 근무 번호가 다르면 닫지 않는다. 1.0.30 앱에서도 돈다(첫 화면이 달라 로그인 길을 둘 다 받는다).
/// 실행: `UITEST_CLASS=AingCheckWorkEndUITests ios/scripts/run-cold-start-touch.sh <UDID> <결과 폴더>`
final class AingCheckWorkEndUITests: LocalServerUITestCase {
    private func signedIn() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckLocalServer", base, "-aingcheck.appearance.mode", ProcessInfo.processInfo.environment["AING_APPEARANCE"] ?? "dark"]
        control("set?revoked=1")   // 앞 시험의 로그인이 남았으면 끊는다
        app.launch()
        let entry = app.buttons[Self.emailEntry]
        for _ in 0..<60 where !(entry.exists || app.textFields["이메일"].exists) { usleep(500_000) }
        control("set?revoked=0")
        signInByEmail(app)
        appears(app.tabBars.firstMatch, 30, "탭이 안 떴다")
        let primer = app.buttons["알림 켜기"]
        if primer.waitForExistence(timeout: 12) { primer.tap(); tapSystem(["허용", "Allow"]) }
        return app
    }

    private func start(_ app: XCUIApplication) {
        let start = app.buttons["근무 시작"].firstMatch
        appears(start, 20, "[근무 시작]이 없다")
        // 앞 확인 시트가 내려가는 동안에는 가려져 있다.
        for _ in 0..<20 where !start.isHittable { usleep(250_000) }
        start.tap()
        appears(app.buttons["근무 종료"].firstMatch, 15, "근무가 안 켜졌다")
    }

    private func end(_ app: XCUIApplication) {
        let end = app.buttons["근무 종료"].firstMatch
        appears(end, 15, "[근무 종료]가 없다")
        end.tap()
        let title = app.staticTexts["근무를 끝낼까요?"].firstMatch
        _ = title.waitForExistence(timeout: 5)
        sleep(1)
        let buttons = app.buttons.matching(NSPredicate(format: "label == %@", "근무 종료")).allElementsBoundByIndex.filter(\.isHittable)
        buttons.last?.tap()
    }

    private func joinByLink(_ app: XCUIApplication) {
        openInviteFromSafari()
        let join = app.buttons["들어가기"].firstMatch
        appears(join, 30, "초대 창이 안 떴다")
        join.tap()
        XCTAssertTrue(join.waitForNonExistence(timeout: 15), "초대 창이 안 닫혔다")
        app.tabBars.buttons.element(boundBy: 0).tap()
        for _ in 0..<3 where !app.buttons["근무 종료"].firstMatch.exists {
            if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap() }
            sleep(1)
        }
    }

    private var stops: String { control("set")["work_stops"] as? String ?? "" }

    func testEndsTheNextWorkAfterJoining() {
        let app = signedIn()
        start(app)
        joinByLink(app)
        end(app)
        appears(app.buttons["근무 시작"].firstMatch, 15, "그룹에 들어간 뒤 첫 근무가 안 끝났다")
        start(app)
        end(app)
        let ended = app.buttons["근무 시작"].firstMatch.waitForExistence(timeout: 10)
        capture("그룹에 든 뒤 둘째 근무 종료")
        XCTAssertTrue(ended, "둘째 근무가 안 끝났다 — 보낸 번호 \(stops)")
        XCTAssertEqual(stops, "s1,s2")
    }

    func testEndsWorkChangedOnTheMac() {
        control("set?joined=1")
        let app = signedIn()
        start(app)
        control("mac_work")
        end(app)
        appears(app.staticTexts["근무 상태가 바뀌었어요. 다시 확인해 주세요"].firstMatch, 10, "바뀌었다는 말이 없다")
        capture("맥에서 바뀐 근무 - 첫 번째")
        XCTAssertTrue(app.buttons["근무 종료"].firstMatch.exists, "묻지 않고 끝냈다")
        end(app)
        let ended = app.buttons["근무 시작"].firstMatch.waitForExistence(timeout: 10)
        capture("맥에서 바뀐 근무 - 두 번째")
        XCTAssertTrue(ended, "다시 눌러도 안 끝났다 — 보낸 번호 \(stops)")
        XCTAssertEqual(stops, "s1,s2")
    }

    /// [근무도 끝내고 로그아웃]도 같은 길이다 — 바뀐 근무를 묻지 않고 끊지 않되, 다시 누르면 끝내고 나간다.
    func testSignsOutEndingWorkChangedOnTheMac() {
        control("set?joined=1")
        let app = signedIn()
        start(app)
        control("mac_work")
        app.tabBars.buttons["나"].firstMatch.tap()
        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "설정")).firstMatch
        appears(settings, 15, "[설정]이 없다")
        settings.tap()
        signOutEndingWork(app)
        appears(app.staticTexts["근무를 끝내지 못해 로그아웃하지 않았어요. 연결되면 다시 눌러 주세요"].firstMatch, 10, "못 끝냈다는 말이 없다")
        capture("근무도 끝내고 로그아웃 - 첫 번째")
        signOutEndingWork(app)
        let entry = app.buttons[Self.emailEntry]
        for _ in 0..<30 where !(entry.exists || app.textFields["이메일"].exists) { usleep(500_000) }
        capture("근무도 끝내고 로그아웃 - 두 번째")
        XCTAssertTrue(entry.exists || app.textFields["이메일"].exists, "다시 눌러도 로그아웃이 안 됐다 — 보낸 번호 \(stops)")
        XCTAssertEqual(stops, "s1,s2")
    }

    private func signOutEndingWork(_ app: XCUIApplication) {
        let signOut = app.buttons.matching(NSPredicate(format: "label == %@", "로그아웃")).firstMatch
        for _ in 0..<8 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        signOut.tap()
        let both = app.buttons["근무도 끝내고 로그아웃"].firstMatch
        appears(both, 10, "근무도 끝낼지 묻지 않는다")
        sleep(1)
        both.tap()
    }
}
