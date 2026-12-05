import XCTest

/// 1.0.23 1:1 대화 — '이전 대화 더 보기' 단추 없이 위로 올리면 지난 글이 저절로 붙고, 붙을 때 보던 자리가 튀지 않는가.
///
/// 까닭: 대표 12-05 "지난 대화 더보기 버튼을 없애고 자동으로 … 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩". 총괄 기준
/// "더 불러올 때 지금 보던 자리가 튀지 않아야 합니다". 자리 지키기(부를 때 화면 맨 위 말로 붙은 뒤 돌아가기)는
/// 스토어 시험이 못 잰다 — 실제 화면에서 잰다.
///
/// 장면: 데모 `messages/<e9>`(`Demo/Fixtures/messages/_messages-d0000000-0000-4000-8000-0000000000e9`) — 24시간 머리에 말이 없고
/// 지난 쪽이 50 · 50 · 10(예전 이야기 110 → 1). 열면 첫 쪽(110…61)을 받고, 위로 올리면 둘째(60…11) · 셋째(10…1) 쪽.
///
/// 튐 판정: 둘째 쪽이 붙은 **바로 그때** 화면에 보이는 말이 여전히 첫 쪽 말(61 이상)이어야 한다. 자리를 못 지키면 붙은 50개 높이만큼
/// (화면 몇 장) 밀려 둘째 쪽 말(60 이하)만 보인다.
///
/// 데모 모드만 쓴다(스텁 서버 · 실서버 호출 없음). 실행:
/// `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckChatAutoLoadTests`
final class AingCheckChatAutoLoadTests: XCTestCase {
    private static let peer = "d0000000-0000-4000-8000-0000000000e9"

    override func setUp() {
        continueAfterFailure = false
    }

    private func bubble(_ app: XCUIApplication, _ n: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ": 예전 이야기 \(n),")).firstMatch
    }

    /// 지금 화면 안에 보이는 '예전 이야기' 번호들.
    private func visibleNumbers(_ app: XCUIApplication, in range: ClosedRange<Int>) -> [Int] {
        let window = app.windows.firstMatch.frame
        return range.filter { n in
            let element = bubble(app, n)
            return element.exists && window.intersects(element.frame) && element.frame.height > 0
        }
    }

    func testOlderPagesLoadWithoutButtonAndKeepPosition() {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "messages/\(Self.peer)", "-AingCheckDemoQuietBanner", "YES"]
        app.launch()
        // 열면 첫 쪽(110…61)이 저절로 — 맨 아래 최신 말이 보인다.
        XCTAssertTrue(bubble(app, 110).waitForExistence(timeout: 40), "열었는데 첫 쪽을 안 받았다")
        XCTAssertTrue(bubble(app, 61).exists)
        XCTAssertFalse(bubble(app, 60).exists, "열자마자 둘째 쪽까지 받았다(한 쪽만 먼저)")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "이전 대화 더 보기")).firstMatch.exists,
                       "'이전 대화 더 보기' 단추가 남았다")
        let scroll = app.scrollViews.firstMatch

        // 위로 조금씩 올린다 — 둘째 쪽이 붙는 순간을 잡는다.
        var swipes = 0
        while !bubble(app, 60).exists, swipes < 25 {
            scroll.swipeDown(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(bubble(app, 60).exists, "위로 올렸는데 둘째 쪽이 안 붙었다(\(swipes)번)")
        let shownAtLoad = visibleNumbers(app, in: 1...110)
        XCTAssertFalse(shownAtLoad.isEmpty, "붙은 직후 보이는 말이 없다")
        XCTAssertTrue(shownAtLoad.allSatisfy { $0 >= 61 },
                      "둘째 쪽이 붙을 때 자리가 튀었다 — 보던 첫 쪽 말 대신 \(shownAtLoad) 이 보인다")

        // 끝까지 — 셋째 쪽(10…1)이 붙고 '더 이전 대화가 없어요'.
        swipes = 0
        let end = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "더 이전 대화가 없어요")).firstMatch
        while !(bubble(app, 1).exists && end.exists), swipes < 40 {
            scroll.swipeDown(velocity: .fast)
            swipes += 1
        }
        XCTAssertTrue(bubble(app, 1).exists, "30일 끝(가장 옛 말)까지 안 이어졌다")
        XCTAssertTrue(end.exists, "끝에 '더 이전 대화가 없어요'가 없다")
        // 같은 말이 두 번 붙지 않았다.
        for n in [1, 10, 11, 60, 61, 110] {
            XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ": 예전 이야기 \(n),")).count, 1,
                           "예전 이야기 \(n) 이 두 번 붙었다")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "chat-autoload-top"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
