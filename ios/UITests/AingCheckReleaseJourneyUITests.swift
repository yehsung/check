import XCTest

/// 출시할 판을 새로 깐 사람처럼 **손가락으로** 처음부터: 가입 → 사진을 골라 그룹 만들기 → 근무 시작 → 그룹 대화 · 1:1 대화 → 산타 보스전 · 탱크 1:1 들어가기.
/// 앱은 이 컴퓨터 안의 가짜 서버만 본다. 첫 화면이 바뀌기 전 판(1.0.30 이하)에서도 돈다 — 판마다 다른 글은 쓰지 않는다.
/// 실행: `UITEST_CLASS=AingCheckReleaseJourneyUITests ios/scripts/run-cold-start-touch.sh <UDID> <결과 폴더>`
final class AingCheckReleaseJourneyUITests: LocalServerUITestCase {
    private func labeled(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    func testNewPersonUsesTheApp() {
        let mode = ProcessInfo.processInfo.environment["AING_APPEARANCE"] ?? "dark"
        control("ui?appearance=\(mode)")
        control("set?new_user=1&extras=1")
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckLocalServer", base, "-aingcheck.appearance.mode", mode]
        app.launch()

        // 1 가입
        let google = app.buttons["Google로 계속하기"]
        appears(google, 40, "첫 화면에 구글 단추가 없다")
        capture("1 첫 화면")
        google.tap()
        tapSystem(["계속", "Continue"])
        let name = app.textFields["별명"]
        appears(name, 30, "별명 화면이 안 떴다")
        name.tap()
        name.typeText("dana")
        app.switches["만 14세 이상이에요"].tap()
        app.switches["이용약관과 개인정보 처리방침에 동의해요"].tap()
        app.buttons["시작하기"].tap()
        let create = app.buttons["새 그룹 만들기"].firstMatch
        for _ in 0..<40 where !(app.tabBars.firstMatch.exists && app.tabBars.firstMatch.isHittable) {
            for label in ["다음", "알림 켜기", "시작하기", "완료"] where app.buttons[label].firstMatch.exists && app.buttons[label].firstMatch.isHittable {
                app.buttons[label].firstMatch.tap()
                if label == "알림 켜기" { tapSystem(["허용", "Allow"], wait: 4) }
                break
            }
            usleep(500_000)
        }
        appears(app.tabBars.firstMatch, 10, "가입 뒤 탭이 안 떴다")
        let primer = app.buttons["알림 켜기"]
        if primer.waitForExistence(timeout: 5) { primer.tap(); tapSystem(["허용", "Allow"], wait: 4) }
        capture("2 가입 뒤 지금")

        // 2 사진을 골라 그룹 만들기
        scrollTo(create, app)
        create.tap()
        let slot = app.buttons["그룹 사진 고르기"].firstMatch
        appears(slot, 20, "사진 칸이 없다")
        slot.tap()
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        appears(photo, 30, "고르개에 사진이 없다")
        sleep(1)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let done = app.buttons["완료"].firstMatch
        appears(done, 30, "자르기 화면이 안 떴다")
        sleep(1)
        capture("3 사진 자르기")
        XCTAssertTrue(done.isHittable && app.buttons["취소"].firstMatch.isHittable, "[취소]나 [완료]를 누를 수 없다")
        done.tap()
        appears(app.buttons["그룹 사진, 눌러서 바꾸기"].firstMatch, 15, "[완료] 뒤 사진이 칸에 없다")
        app.textFields.firstMatch.tap()
        app.textFields.firstMatch.typeText("crew\n")
        app.buttons["만들기"].firstMatch.tap()
        let invite = app.staticTexts["crew에 초대"].firstMatch
        appears(invite, 30, "그룹이 안 만들어졌다")
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(invite.waitForNonExistence(timeout: 10), "초대 창이 안 닫혔다")
        appears(app.images["crew 그룹 사진"].firstMatch, 30, "만든 그룹에 사진이 안 보인다")
        sleep(2)
        capture("4 만든 그룹")
        XCTAssertEqual(control("stored")["photos"] as? Int, 1, "서버에 사진이 안 적혔다")

        // 3 근무 시작
        while app.navigationBars.buttons.firstMatch.exists && !app.buttons["근무 시작"].exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
        app.tabBars.buttons["지금"].tap()
        for _ in 0..<4 where !(app.buttons["근무 시작"].exists && app.buttons["근무 시작"].isHittable) { app.swipeDown() }
        app.buttons["근무 시작"].tap()
        appears(labeled(app, "근무를 시작했어요"), 15, "근무가 시작되지 않았다")
        capture("5 근무 시작")

        // 4 대화 — 그룹 · 1:1
        app.tabBars.buttons["메시지"].tap()
        for (row, key, words) in [("crew", "room", "hello crew"), ("민준", "direct", "hello there")] {
            let cell = labeled(app, row)
            appears(cell, 20, "목록에 \(row)가 없다")
            cell.tap()
            let send = app.buttons["보내기"].firstMatch
            appears(send, 15, "\(row) 대화방이 안 열렸다")
            let named = app.textViews["메시지 입력"]
            let field = named.exists ? named : app.textFields.firstMatch
            field.tap()
            field.typeText(words)
            send.tap()
            let until = Date().addingTimeInterval(15)
            while (control("stored")[key] as? [String] ?? []) != [words], Date() < until { usleep(400_000) }
            XCTAssertEqual(control("stored")[key] as? [String], [words], "\(row): 글이 안 나갔다")
            capture("6 대화 \(row)")
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }

        // 5 탱크 1:1 들어가기
        app.tabBars.buttons["게임"].tap()
        let tank = labeled(app, "탱크")
        scrollTo(tank, app)
        capture("7 게임 탭")
        tank.tap()
        appears(labeled(app, "별사탕"), 20, "탱크 1:1 대기창이 안 열렸다")
        sleep(1)
        capture("8 탱크 1:1 대기창")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        // 6 산타 보스전 들어가기
        app.tabBars.buttons["나"].tap()
        let missions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "미션")).firstMatch
        scrollTo(missions, app)
        missions.tap()
        let play = app.buttons["산타 보스전 도전"]
        appears(play, 20, "미션에 산타 보스전이 없다")
        scrollTo(play, app)
        capture("9 미션의 산타")
        play.tap()
        appears(app.webViews.firstMatch, 20, "산타 판 화면이 안 떴다")
        sleep(4)
        capture("10 산타 보스전")
    }
}
