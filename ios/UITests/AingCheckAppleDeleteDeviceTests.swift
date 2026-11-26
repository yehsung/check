import XCTest

// 〔1.0.20 · 실기기 전용〕 애플로 가입 → 계정 삭제(애플 연결 끊기) 한 바퀴를 화면 대신 눌러 준다. 사람 몫은 애플 창의 Face ID 두 번뿐이다.
// 환경변수 TEST_RUNNER_AING_APPLE_DELETE=1 이 없으면 skip(다른 실행에서 돌지 않는다). 운영 서버에 숨김 시험 계정 하나를 만들고 지운다.
// 지키는 것:
//  - 앱이 이미 로그인돼 있으면 **아무것도 누르지 않고 멈춘다**(진짜 계정을 건드리지 않는다).
//  - 계정 삭제 시트에 비밀번호 칸이 보이면 멈춘다(애플이 기존 메일 계정에 붙었다는 뜻 — 지우면 진짜 계정이 지워진다).
//  - 애플 창에서는 '이메일 가리기'를 찾으면 누른다(못 찾으면 사람이 고른다).
// 단계마다 "STEP …" 한 줄을 남긴다(호스트가 로그를 보고 진행을 안다).
final class AingCheckAppleDeleteDeviceTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func step(_ text: String) {
        NSLog("STEP %@", text)
        print("STEP \(text)")
    }

    private func waitAny(_ elements: [XCUIElement], timeout: TimeInterval) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let hit = elements.first(where: { $0.exists }) { return hit }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return nil
    }

    /// 글자로 시작하는 누를 것(버튼 · 스위치 · 셀) — 행은 제목과 설명이 한 라벨로 합쳐질 수 있다.
    private func control(_ app: XCUIApplication, startingWith text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", text)
        for query in [app.buttons, app.switches, app.cells] {
            let hit = query.matching(predicate).firstMatch
            if hit.exists { return hit }
        }
        return app.buttons.matching(predicate).firstMatch
    }

    /// 애플 창(시스템)이 떠 있으면 '이메일 가리기'를 눌러 둔다. 못 찾으면 그냥 둔다(사람이 고른다).
    private func tryHideMyEmail() {
        let labels = ["이메일 가리기", "나의 이메일 가리기", "Hide My Email"]
        for owner in [springboard, XCUIApplication()] {
            for label in labels {
                let candidates = [owner.buttons[label], owner.cells[label], owner.staticTexts[label]]
                if let hit = candidates.first(where: { $0.exists }) {
                    hit.tap()
                    step("hide-my-email tapped (\(label))")
                    return
                }
            }
        }
        step("hide-my-email not found — person chooses")
    }

    @MainActor
    func testAppleSignInThenDeleteAccount() throws {
        guard ProcessInfo.processInfo.environment["AING_APPLE_DELETE"] == "1" else {
            throw XCTSkip("TEST_RUNNER_AING_APPLE_DELETE=1 일 때만(실기기 애플 삭제 시험)")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckForceSocialLogin", "YES"]
        app.launch()
        step("launched")

        let appleButton = app.buttons["애플로 계속하기"]
        let tabBar = app.tabBars.firstMatch
        guard let first = waitAny([appleButton, tabBar], timeout: 30) else {
            XCTFail("로그인 화면도 탭도 안 보인다"); return
        }
        if first == tabBar {
            step("ABORT already-signed-in")
            XCTFail("이미 로그인된 계정이 있다 — 진짜 계정을 건드리지 않으려고 멈춘다"); return
        }

        // ① 애플로 가입(사람: Face ID)
        appleButton.tap()
        step("apple-sheet-1 shown — waiting for Face ID")
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        tryHideMyEmail()

        let nicknameTitle = app.staticTexts["별명을 정해 주세요"]
        guard let afterSignIn = waitAny([nicknameTitle, tabBar], timeout: 60 * 30) else {
            step("TIMEOUT sign-in"); XCTFail("30분 안에 애플 로그인이 끝나지 않았다"); return
        }
        step("signed-in")

        // ② 별명 · 만 14세 · 약관(처음 소셜 로그인일 때만)
        if afterSignIn == nicknameTitle {
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            field.typeText("시험애플\(Int.random(in: 100...999))")
            control(app, startingWith: "만 14세 이상이에요").tap()
            control(app, startingWith: "이용약관과 개인정보 처리방침에 동의해요").tap()
            control(app, startingWith: "시작하기").tap()
            step("profile completed")
            XCTAssertTrue(tabBar.waitForExistence(timeout: 30), "별명 뒤 탭으로 가지 않았다")
        }
        // 알림 설명 시트가 뜨면 '나중에'.
        if app.buttons["나중에"].waitForExistence(timeout: 6) { app.buttons["나중에"].tap() }

        // ③ 나 → 설정 → 계정 삭제
        let meTab = app.tabBars.buttons["나"]
        XCTAssertTrue(meTab.waitForExistence(timeout: 15))
        meTab.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        let settings = control(app, startingWith: "설정")
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "설정 입구가 없다")
        settings.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        var deleteRow = control(app, startingWith: "계정 삭제")
        for _ in 0..<10 where !(deleteRow.exists && deleteRow.isHittable) {
            app.swipeUp()
            deleteRow = control(app, startingWith: "계정 삭제")
        }
        XCTAssertTrue(deleteRow.exists, "계정 삭제 행이 없다")
        deleteRow.tap()
        step("delete-sheet opened")

        // 비밀번호 칸이면 멈춘다(기존 메일 계정에 애플이 붙었다).
        let socialLine = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "애플 로그인 창이 열려요")).firstMatch
        let passwordField = app.secureTextFields.firstMatch
        guard let sheetKind = waitAny([socialLine, passwordField], timeout: 20) else {
            step("ABORT unknown-sheet"); XCTFail("삭제 시트의 본인 확인 줄을 못 찾았다"); return
        }
        if sheetKind == passwordField {
            step("ABORT password-field — linked to an email account")
            XCTFail("비밀번호 칸이 보인다 — 애플이 기존 메일 계정에 붙었다. 지우지 않고 멈춘다"); return
        }
        step("social-only confirmed")

        // ④ 영구 삭제(사람: Face ID)
        let confirm = control(app, startingWith: "영구 삭제")
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        step("apple-sheet-2 shown — waiting for Face ID")

        let loginAgain = app.buttons["애플로 계속하기"]
        let failureNotice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "지우지 않았어요", "지우지 못했어요")).firstMatch
        guard let end = waitAny([loginAgain, failureNotice], timeout: 60 * 30) else {
            step("TIMEOUT delete"); XCTFail("30분 안에 삭제가 끝나지 않았다"); return
        }
        if end == failureNotice {
            step("DELETE FAILED: \(failureNotice.label)")
            XCTFail("삭제 실패: \(failureNotice.label)"); return
        }
        step("DELETED — back at login")
    }
}
