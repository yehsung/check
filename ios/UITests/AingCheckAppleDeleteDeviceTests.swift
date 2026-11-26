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

    /// 애플 창의 [로그인]/[계속]을 눌러 Face ID 단계로 넘긴다(이미 이어진 애플 ID 면 '이메일 가리기' 없이 이름 + [로그인]만 보인다 — 11-26 23:21 녹화).
    /// 시스템 쪽(springboard)에서 먼저 찾고, 앱 트리에 붙은 경우엔 'Apple로 로그인' 제목 아래의 **눌리는** [로그인]만 누른다(앱의 이메일 [로그인]은 시트에 가려 안 눌린다).
    private func tapSheetContinue(_ app: XCUIApplication) {
        // 11-27 01:17 기기 로그: 자동 누름 뒤에도 애플은 인증을 내줬다(원인은 시험판에 서버 설정 파일이 빠진 것 — 빌드 전에
        // ios/scripts/sync-local-config.sh 필수). 기본은 시험이 누르고, AING_APPLE_AUTOTAP=0 이면 사람이 누른다.
        guard ProcessInfo.processInfo.environment["AING_APPLE_AUTOTAP"] != "0" else {
            step("sheet-continue left to person")
            return
        }
        let labels = ["로그인", "계속", "Continue", "Sign In", "Sign in"]
        for label in labels {
            let button = springboard.buttons[label]
            if button.exists && button.isHittable {
                button.tap()
                step("sheet-continue tapped (springboard \(label))")
                return
            }
        }
        let title = app.staticTexts["Apple로 로그인"]
        if title.exists {
            for label in labels {
                let hits = app.buttons.matching(identifier: label).allElementsBoundByIndex
                    .filter { $0.exists && $0.isHittable && $0.frame.minY > title.frame.maxY }
                if let hit = hits.last {
                    hit.tap()
                    step("sheet-continue tapped (app \(label))")
                    return
                }
            }
        }
        step("sheet-continue not found — person taps")
        print("STEP-DUMP springboard\n\(springboard.debugDescription)")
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
        let nicknameTitle = app.staticTexts["별명을 정해 주세요"]
        guard let first = waitAny([nicknameTitle, appleButton, tabBar], timeout: 30) else {
            XCTFail("로그인 화면도 탭도 별명 화면도 안 보인다"); return
        }
        // 별명 화면 = 방금 소셜로 만들고 가입 단계를 안 끝낸 계정(지난 시험이 만든 것 — 키체인 세션은 재설치에도 남는다). 거기서 이어 간다.
        // 탭이 먼저 잡혀도 별명 화면이 늦게 뜰 수 있어 잠깐 더 본다. 가입을 마친 계정(탭만 보임)이면 진짜 계정일 수 있어 멈춘다.
        let resumesPending = first == nicknameTitle || (first == tabBar && nicknameTitle.waitForExistence(timeout: 8))
        if first == tabBar && !resumesPending {
            step("ABORT already-signed-in")
            XCTFail("이미 로그인된 계정이 있다 — 진짜 계정을 건드리지 않으려고 멈춘다"); return
        }

        var afterSignIn: XCUIElement = nicknameTitle
        if resumesPending {
            step("resume pending social account (nickname screen)")
        } else {
            // ① 애플로 가입(사람: 암호 또는 Face ID)
            appleButton.tap()
            step("apple-sheet-1 shown — waiting for Face ID")
            RunLoop.current.run(until: Date().addingTimeInterval(3))
            tryHideMyEmail()
            RunLoop.current.run(until: Date().addingTimeInterval(1))
            tapSheetContinue(app)

            // 앱의 실패 한 줄(애플이 오류를 주었거나 교환 실패) — 30분을 기다리지 않고 바로 멈춘다(원인은 앱 로그 'social failed').
            let signInFailed = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "로그인하지 못했어요")).firstMatch
            guard let landed = waitAny([nicknameTitle, tabBar, signInFailed], timeout: 60 * 30) else {
                step("TIMEOUT sign-in"); XCTFail("30분 안에 애플 로그인이 끝나지 않았다"); return
            }
            if landed == signInFailed {
                step("SIGNIN FAILED notice shown")
                XCTFail("앱이 애플 로그인을 마치지 못했다(앱 로그 social failed 참고)"); return
            }
            afterSignIn = landed
        }
        step("signed-in")

        // 알림 설명 시트('알림을 켜 둘까요?')가 별명 화면 위에 겹쳐 뜰 수 있다 — 보이면 '나중에'.
        func dismissPushPrimer() {
            let later = app.buttons["나중에"]
            if later.waitForExistence(timeout: 3) && later.isHittable { later.tap(); step("push-primer later") }
        }
        // 탭 막대는 별명 화면 뒤에도 먼저 잡힌다(11-27 02:01) — 별명 화면이 늦게 떠도 놓치지 않게 잠깐 더 본다.
        var needsProfile = afterSignIn == nicknameTitle
        if !needsProfile { needsProfile = nicknameTitle.waitForExistence(timeout: 10) }
        dismissPushPrimer()

        // ② 별명 · 만 14세 · 약관(처음 소셜 로그인일 때만)
        if needsProfile {
            XCTAssertTrue(nicknameTitle.waitForExistence(timeout: 10))
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            field.typeText("시험애플\(Int.random(in: 100...999))")
            // 키보드가 올라오는 동안 누른 체크가 빗나간다(11-27 02:04 — 14세 줄만 안 켜짐). 자리 잡을 때까지 기다리고, 켜졌는지(선택 특성) 보며 누른다.
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            func ensureChecked(_ label: String) {
                for _ in 0..<3 {
                    let box = control(app, startingWith: label)
                    if box.isSelected { step("checked: \(label)"); return }
                    box.tap()
                    RunLoop.current.run(until: Date().addingTimeInterval(0.8))
                }
                step("NOT checked: \(label)")
            }
            ensureChecked("만 14세 이상이에요")
            ensureChecked("이용약관과 개인정보 처리방침에 동의해요")
            let start = control(app, startingWith: "시작하기")
            let enabledBy = Date().addingTimeInterval(10)
            while !start.isEnabled && Date() < enabledBy { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
            XCTAssertTrue(start.isEnabled, "[시작하기]가 켜지지 않는다(별명 확인 · 체크 둘)")
            start.tap()
            step("profile completed")
            XCTAssertTrue(tabBar.waitForExistence(timeout: 30), "별명 뒤 탭으로 가지 않았다")
        }
        // 알림 설명 시트가 뜨면 '나중에'.
        dismissPushPrimer()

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
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        tapSheetContinue(app)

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
