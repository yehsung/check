import XCTest

/// 그룹 사진 자르기 화면을 손가락으로 끝까지 쓴다 — 12-23 고장: 대표님 아이폰에서 [취소] · [완료]가 상태 표시줄(시계 · 배터리)과 겹쳐
/// 안 눌렸다. 그룹을 만들 때 사진이 필수라 아이폰에서 그룹을 못 만들었다.
///
/// 앞 시험은 자르기 셈(`GroupPhotoCrop`)과 소스 글만 봤고, 실제 사진 고르기 → 자르기 덮개로 이어지는 길은 아무도 안 눌러 봤다.
/// 여기서는 데모 모드(스텁 서버)로 **시스템 사진 고르개를 진짜로 지나** 덮개까지 간다. 두 단추가
///  ① 상태 표시줄 아래에 있고 ② 누르는 자리가 44pt 이상이고 ③ 눌러서 실제로 일이 되는지 잰다.
/// 시뮬레이터 사진첩에 사진이 하나 이상 있어야 한다(기본으로 여섯 장 있다).
@MainActor
final class AingCheckGroupPhotoCropTouchTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoGroups", "two", "-AingCheckDemoQuietBanner", "YES",
                               "-AingCheckDemoPhotoBand", "prompt"] + arguments
        let env = ProcessInfo.processInfo.environment
        if let mode = env["CROP_APPEARANCE"] { app.launchArguments += ["-AingCheckDemoAppearance", mode] }
        if let size = env["CROP_TEXT_SIZE"] { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launch()
        return app
    }

    private func keep(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func labeled(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last ?? app.buttons[label]
    }

    /// 시스템 사진 고르개에서 첫 사진을 손가락으로 고른다.
    private func pickFirstPhoto(_ app: XCUIApplication) -> Bool {
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        // 글자가 아주 크면 애플의 안내 글이 화면을 다 차지해 사진이 아래로 밀린다 — 사람처럼 위로 밀어 찾는다.
        var tries = 0
        while !photo.waitForExistence(timeout: 6), tries < 5 {
            tries += 1
            let page = app.windows.firstMatch
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        }
        guard photo.exists else { print("CROP 고르개에 사진이 없다\n\(app.debugDescription.prefix(4000))"); return false }
        sleep(1); keep("사진 고르개")
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        return true
    }

    /// 자르기 화면의 두 단추 자리를 잰다.
    private func measure(_ app: XCUIApplication, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let done = labeled(app, "완료"), cancel = labeled(app, "취소")
        XCTAssertTrue(done.waitForExistence(timeout: 20), "\(place): 자르기 화면이 안 떴다", file: file, line: line)
        sleep(1); keep("자르기 — \(place)")
        let bar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch.frame
        print("CROP \(place) 상태 표시줄 \(bar) 취소 \(cancel.frame) 완료 \(done.frame) 화면 \(app.frame)")
        for (name, element) in [("취소", cancel), ("완료", done)] {
            XCTAssertGreaterThanOrEqual(element.frame.minY, max(bar.maxY, 20), "\(place): [\(name)]가 상태 표시줄과 겹친다", file: file, line: line)
            XCTAssertGreaterThanOrEqual(element.frame.height, 44, "\(place): [\(name)] 누르는 높이", file: file, line: line)
            XCTAssertGreaterThanOrEqual(element.frame.width, 44, "\(place): [\(name)] 누르는 폭", file: file, line: line)
            XCTAssertTrue(element.isHittable, "\(place): [\(name)]를 누를 수 없다", file: file, line: line)
        }
    }

    /// 그룹 만들기: 고르기 → [취소] → 다시 고르기 → 끌어 옮기기 → [완료] → 이름 → [만들기].
    func testCreateGroupWithPhoto() {
        let app = launch(["-AingCheckDemoRoute", "now", "-AingCheckDemoGroupSheet", "create"])
        let slot = app.buttons["그룹 사진 고르기"].firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: 40), "만들기 시트의 사진 칸이 없다"); sleep(1); keep("그룹 만들기")
        slot.tap()
        guard pickFirstPhoto(app) else { return XCTFail("사진을 못 골랐다") }
        measure(app, "그룹 만들기")

        labeled(app, "취소").tap()
        XCTAssertTrue(app.buttons["그룹 사진 고르기"].firstMatch.waitForExistence(timeout: 8), "[취소] 뒤 만들기 화면으로 안 돌아왔다")
        sleep(1); keep("취소 뒤")

        app.buttons["그룹 사진 고르기"].firstMatch.tap()
        guard pickFirstPhoto(app) else { return XCTFail("두 번째 사진을 못 골랐다") }
        measure(app, "그룹 만들기 두 번째")
        let area = app.windows.firstMatch
        area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.55)))
        keep("끌어 옮긴 뒤")
        labeled(app, "완료").tap()
        XCTAssertTrue(app.buttons["그룹 사진, 눌러서 바꾸기"].firstMatch.waitForExistence(timeout: 10), "[완료] 뒤 고른 사진이 칸에 없다")
        sleep(1); keep("완료 뒤")

        let name = app.textFields.firstMatch
        name.tap(); name.typeText("crop test\n")
        labeled(app, "만들기").tap()
        XCTAssertTrue(app.buttons["그룹 사진, 눌러서 바꾸기"].firstMatch.waitForNonExistence(timeout: 15), "[만들기] 뒤 시트가 안 닫혔다")
        sleep(2); keep("그룹이 만들어진 뒤")
    }

    /// 같은 자르기 화면을 여는 다른 두 길 — 그룹 설정의 [사진 바꾸기] · 그룹 화면의 큰 표지. 고장은 두 번째부터 잘 났으므로 세 번씩 고른다.
    func testChangePhotoFromSettings() { changePhoto("그룹 설정", ["-AingCheckDemoRoute", "team/g-weekend", "-AingCheckDemoGroupPush", "settings"], button: "사진 바꾸기") }
    func testChangePhotoFromCover() { changePhoto("큰 표지", ["-AingCheckDemoRoute", "team/g-weekend"], button: "그룹 사진 바꾸기") }

    private func changePhoto(_ place: String, _ arguments: [String], button title: String) {
        let app = launch(arguments)
        let change = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        guard change.waitForExistence(timeout: 40) else { keep("\(place) 단추 없음"); return XCTFail("\(place): [\(title)]가 없다") }
        for n in 1...3 {
            change.tap()
            guard pickFirstPhoto(app) else { return XCTFail("\(place): 사진을 못 골랐다") }
            measure(app, "\(place) \(n)")
            guard labeled(app, "취소").isHittable else { return }
            labeled(app, "취소").tap()
            XCTAssertTrue(change.waitForExistence(timeout: 8) && change.isHittable, "\(place): [취소] 뒤 안 돌아왔다"); sleep(1)
        }
    }
}
