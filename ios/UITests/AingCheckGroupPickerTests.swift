import XCTest

/// 1.0.22 '지금' 탭 그룹 카드 이름(▾) 팝업이 그룹 수와 상관없이 열리는가.
///
/// 까닭: 앱 강제 종료 조사(12-01, `crash-1201/HANDOFF-ios-crash-1201.md` 'UI 결함')에서 1.0.21 의 옛 칩 줄 펼침 메뉴
/// (`GroupChipBar.menu` — List 행 안 가로 스크롤 속 Menu)가 그룹 다섯(데모 five)에서 눌러도 안 열렸다. 1.0.22 는 칩 줄을 없애고
/// 카드 이름을 Menu 로 바꿨다(`GroupNowCard.namePicker`) — 같은 덫이 새 팝업에 없는지 잰다.
///
/// 데모 모드만 쓴다(`-AingCheckDemo YES` — 스텁 서버, 자격 증명 · 실서버 호출 없음). 실행:
/// `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckGroupPickerTests`
final class AingCheckGroupPickerTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(groups: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "now", "-AingCheckDemoGroups", groups,
                               "-AingCheckDemoQuietBanner", "YES"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40), "탭 막대가 안 떴다")
        return app
    }

    private func buttons(_ app: XCUIApplication, label: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@", label))
    }

    /// 카드 이름 단추를 눌러 팝업을 열고, 고르지 않은 그룹 이름(팝업에만 있는 글)과 '+ 그룹'이 뜨는지 본다.
    private func assertPickerOpens(_ app: XCUIApplication, selected: String, others: [String], file: StaticString = #filePath, line: UInt = #line) {
        let name = buttons(app, label: selected).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 20), "카드 이름 단추(\(selected))가 없다", file: file, line: line)
        for other in others {
            XCTAssertFalse(buttons(app, label: other).firstMatch.exists, "팝업을 열기 전에 \(other) 단추가 이미 보인다", file: file, line: line)
        }
        name.tap()
        for other in others {
            XCTAssertTrue(buttons(app, label: other).firstMatch.waitForExistence(timeout: 5),
                          "그룹 \(others.count + 1)개에서 팝업이 안 열렸다 — \(other) 없음", file: file, line: line)
        }
        let add = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "+ 그룹")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "팝업에 '+ 그룹'이 없다", file: file, line: line)
    }

    func testPickerOpensWithFiveGroups() {
        let app = launch(groups: "five")
        let others = ["소마 15기", "새벽 커피단", "알고리즘 모각코", "독서실 메이트"]
        assertPickerOpens(app, selected: "주말 스터디", others: others)
        // 마지막 그룹을 고르면 카드가 그 그룹으로 바뀌고 팝업이 닫힌다.
        buttons(app, label: "독서실 메이트").firstMatch.tap()
        XCTAssertTrue(buttons(app, label: "독서실 메이트").firstMatch.waitForExistence(timeout: 5), "고른 그룹으로 카드가 안 바뀌었다")
        XCTAssertFalse(buttons(app, label: "새벽 커피단").firstMatch.exists, "고른 뒤에도 팝업이 남아 있다")
        // 바뀐 카드에서 다시 열려야 한다(두 번째 열기).
        assertPickerOpens(app, selected: "독서실 메이트", others: ["소마 15기", "주말 스터디", "새벽 커피단", "알고리즘 모각코"])
    }

    func testPickerOpensWithTwoGroups() {
        let app = launch(groups: "two")
        assertPickerOpens(app, selected: "주말 스터디", others: ["소마 15기"])
    }
}
