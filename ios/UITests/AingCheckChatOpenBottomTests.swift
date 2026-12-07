import XCTest

/// 1.0.23 1:1 대화 — 열 때 저절로 받는 첫 지난 쪽(`loadOlderOnOpenIfShort`)이 위에 붙은 뒤에도 **맨 아래 최신 말이 보이는가**.
///
/// 까닭: 대표 12-06 "다른창에 있다가 돌아와보면 … 이전 내역들만 보이고 새롭게 온 대화들이 바로 로딩이 안돼". 1.0.23 은 대화를 열 때마다
/// (24시간 머리가 50개보다 적으면) 지난 쪽을 받아 **위에** 붙인다. 화면이 맨 아래(최신)를 보고 있었는데 위에 수십 줄이 붙으면, 스크롤 자리를
/// 따로 맞추지 않는 한 보이는 곳이 위로 밀려 예전 이야기만 보인다. 12-05 UI 시험(`AingCheckChatAutoLoadTests`)은 머리가 빈 대화라 첫 쪽이
/// 마지막 줄을 바꿔 바닥을 따라갔다 — 머리가 있는 대화(대부분)는 재지 않았다.
///
/// 장면: 데모 `messages/<ea>`(`Demo/Fixtures/messages/_messages-d0000000-0000-4000-8000-0000000000ea`) — 24시간 머리에 '최근 이야기 1~12'
/// (12 가 가장 새 말), 지난 쪽은 머리와 겹친 12 + '예전 이야기 28~1'(30일 끝). 실행 라우트가 대화를 연 뒤 목록으로 나갔다가(대화를 닫으면 지난 쪽을
/// 비운다) 줄을 눌러 다시 연다 — 머리를 이미 받아 둔 채 여는, 사람이 가장 흔히 겪는 길이다.
///
/// 데모 모드만 쓴다(스텁 서버 · 실서버 호출 없음). 실행:
/// `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckChatOpenBottomTests`
final class AingCheckChatOpenBottomTests: XCTestCase {
    private static let peer = "d0000000-0000-4000-8000-0000000000ea"

    override func setUp() {
        continueAfterFailure = false
    }

    private func bubble(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ": \(text),")).firstMatch
    }

    private func isOnScreen(_ app: XCUIApplication, _ element: XCUIElement) -> Bool {
        let window = app.windows.firstMatch.frame
        return element.exists && element.frame.height > 0 && window.intersects(element.frame)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testNewestMessageStaysVisibleAfterOpenTimePageLands() {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "messages/\(Self.peer)", "-AingCheckDemoQuietBanner", "YES"]
        app.launch()

        // ① 실행 라우트가 연 대화(머리 · 첫 쪽이 나란히 도착 — 순서는 정하지 않는다). 둘 다 서면 목록으로 나간다.
        XCTAssertTrue(bubble(app, "최근 이야기 12").waitForExistence(timeout: 40), "머리(최근 이야기)가 안 섰다")
        XCTAssertTrue(bubble(app, "예전 이야기 1").waitForExistence(timeout: 20), "열 때 첫 지난 쪽을 안 받았다")
        shot(app, "open-1-launch-route")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "가람")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "목록에 대화 줄이 없다")

        // ② 머리를 받아 둔 채 다시 연다 — 지난 쪽은 닫을 때 비웠으니 다시 받아 위에 붙는다.
        row.tap()
        XCTAssertTrue(bubble(app, "최근 이야기 12").waitForExistence(timeout: 10))
        XCTAssertTrue(bubble(app, "예전 이야기 1").waitForExistence(timeout: 20), "다시 열었는데 첫 지난 쪽을 안 받았다")
        sleep(2)   // 붙은 뒤 자리 맞추기(있다면)까지
        shot(app, "open-2-reopened")
        let newest = bubble(app, "최근 이야기 12")
        XCTAssertTrue(isOnScreen(app, newest),
                      "지난 쪽이 위에 붙자 맨 아래 최신 말이 화면 밖으로 밀렸다 — 보이는 말: \(visibleBodies(app))")
    }

    /// 지금 화면 안에 보이는 말 글(진단용).
    private func visibleBodies(_ app: XCUIApplication) -> [String] {
        var shown: [String] = []
        for n in 1...12 where isOnScreen(app, bubble(app, "최근 이야기 \(n)")) { shown.append("최근 \(n)") }
        for n in 1...28 where isOnScreen(app, bubble(app, "예전 이야기 \(n)")) { shown.append("예전 \(n)") }
        return shown
    }
}
