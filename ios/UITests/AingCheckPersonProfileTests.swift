import XCTest

/// 〔1.0.23〕 사람 프로필 — 대표 "모바일에서 특히 그룹 목록에서 사람 클릭하면 아무것도 안뜨는게 이상해" · 결재 #d_8dQ72Rrka7eq
/// "대결 신청은 빼고 시안대로". 인계 `.claude/profile-1205/handoff-ios.md` 7-3.
///
/// 그룹 화면 순위 줄 · 멤버 줄 · 그룹 대화방 보낸 사람 사진 · 지금 탭 우리 팀 줄을 눌러 프로필이 실제로 뜨는지, 상태마다 모양이 맞는지 본다.
/// 상태별 캡처는 `XCTAttachment`(항상 남김)로 남긴다 — 창을 띄우지 않고 결과 묶음에서 꺼낸다.
///
/// 데모 모드만 쓴다(`-AingCheckDemo YES` — 스텁 서버, 자격 증명 · 실서버 호출 없음). 실행:
/// `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckPersonProfileTests`
final class AingCheckPersonProfileTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// `route` 는 데모 라우트(`team/<그룹>` 이면 그 그룹 화면이 지금 탭 위에 선다). `extra` 는 덧붙일 실행 인자.
    private func launch(route: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", route, "-AingCheckDemoGroups", "two",
                               "-AingCheckDemoQuietBanner", "YES"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40), "탭 막대가 안 떴다")
        return app
    }

    private func element(_ app: XCUIApplication, _ format: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format, value)).firstMatch
    }

    /// 목록을 올려 가며 그 줄이 눌릴 자리에 올 때까지(최대 여섯 번).
    private func reveal(_ app: XCUIApplication, _ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(target.waitForExistence(timeout: 20), "줄이 없다: \(target)", file: file, line: line)
        var tries = 0
        while !target.isHittable, tries < 6 {
            app.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(target.isHittable, "줄이 화면에 안 들어온다", file: file, line: line)
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        // 시트가 다 올라온 뒤에 찍는다(반쯤 높이 애니메이션).
        Thread.sleep(forTimeInterval: 1.0)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func sharedGroups(_ app: XCUIApplication) -> XCUIElement {
        element(app, "label BEGINSWITH %@", "같이 있는 그룹")
    }

    // MARK: 그룹 화면 순위 줄

    func testDanaFromGroupRankingShowsTilesAndBothGroups() {
        let app = launch(route: "team/g-weekend")
        let row = element(app, "label BEGINSWITH %@", "1위 다나")
        reveal(app, row)
        row.tap()

        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 10), "프로필에 [메시지 보내기]가 없다")
        XCTAssertTrue(element(app, "label BEGINSWITH %@", "오늘 근무").exists, "오늘 타일이 없다")
        XCTAssertTrue(element(app, "label BEGINSWITH %@", "이번 주 근무").exists, "이번 주 타일이 없다")
        XCTAssertTrue(element(app, "label CONTAINS %@", "이번 주 순위 1위").exists, "순위 타일이 그룹 화면과 다르다")
        XCTAssertEqual(sharedGroups(app).label, "같이 있는 그룹 주말 스터디, 소마 15기", "같이 있는 그룹 — 연 그룹이 맨 앞이 아니다")
        XCTAssertTrue(app.buttons["더 보기"].exists, "⋯(신고 · 차단)이 없다")
        XCTAssertFalse(element(app, "label CONTAINS %@", "대결").exists, "대결 신청이 들어왔다")
        snap(app, "01-다나-주말스터디-순위에서")

        app.buttons["더 보기"].tap()
        XCTAssertTrue(app.buttons["신고"].waitForExistence(timeout: 5), "⋯ 메뉴에 [신고]가 없다")
        XCTAssertTrue(app.buttons["차단"].exists, "⋯ 메뉴에 [차단]이 없다")
        snap(app, "02-다나-더보기-메뉴")
    }

    func testMinjunHasOneSharedGroup() {
        let app = launch(route: "team/g-weekend")
        let row = element(app, "label BEGINSWITH %@", "2위 민준")
        reveal(app, row)
        row.tap()
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 10))
        XCTAssertEqual(sharedGroups(app).label, "같이 있는 그룹 주말 스터디")
        XCTAssertTrue(app.staticTexts["부그룹장"].exists, "부그룹장 꼬리표가 없다")
        snap(app, "03-민준-부그룹장-칩하나")
    }

    func testMyRowOpensEditMineAndGoesToMeProfile() {
        let app = launch(route: "team/g-weekend")
        let row = element(app, "label BEGINSWITH %@", "3위 지우 나")
        reveal(app, row)
        row.tap()
        let edit = app.buttons["내 프로필 고치기"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "내 줄 프로필에 [내 프로필 고치기]가 없다")
        XCTAssertFalse(sharedGroups(app).exists, "내 프로필에 같이 있는 그룹 줄이 있다")
        XCTAssertFalse(app.buttons["더 보기"].exists, "내 프로필에 ⋯ 이 있다")
        XCTAssertFalse(app.buttons["메시지 보내기"].exists)
        snap(app, "04-나-내프로필고치기")

        edit.tap()
        XCTAssertTrue(app.navigationBars["프로필"].waitForExistence(timeout: 10), "나 탭 프로필 화면으로 안 갔다")
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).isSelected, "나 탭이 골라지지 않았다")
        snap(app, "05-나-프로필화면으로")
    }

    // MARK: 멤버 줄

    func testMembersRowOpensProfileAndMenuStaysSeparate() {
        let app = launch(route: "team/g-weekend", ["-AingCheckDemoGroupPush", "members"])
        // 줄 단추("다나 …")와 ⋯ 단추("다나 메뉴")는 따로다 — 줄 단추만 고른다.
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (label ENDSWITH %@)", "다나", "메뉴")).firstMatch
        reveal(app, row)
        row.tap()
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 10), "멤버 줄을 눌러 프로필이 안 떴다")
        XCTAssertTrue(sharedGroups(app).exists)
        snap(app, "06-멤버줄에서-다나")

        // 시트를 내리고 ⋯(관리 메뉴)는 따로 열린다.
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForNonExistence(timeout: 10), "프로필이 안 닫혔다")
        let menu = app.buttons["다나 메뉴"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "멤버 ⋯ 메뉴 단추가 없다")
        menu.tap()
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 5), "⋯ 관리 메뉴가 안 열렸다")
        XCTAssertFalse(sharedGroups(app).exists, "⋯ 를 눌렀는데 프로필이 떴다")
        snap(app, "07-멤버-관리메뉴")
    }

    // MARK: 상태

    func testSuspendedMemberHasNoMessageButton() {
        let app = launch(route: "team/g-soma", ["-AingCheckDemoGroupPerson", "d-suspended"])
        XCTAssertTrue(app.staticTexts["이용 정지"].waitForExistence(timeout: 20), "정지된 사람 프로필에 '이용 정지'가 없다")
        XCTAssertFalse(app.buttons["메시지 보내기"].exists, "정지된 사람에게 [메시지 보내기]가 있다")
        XCTAssertFalse(sharedGroups(app).exists)
        XCTAssertFalse(element(app, "label BEGINSWITH %@", "오늘 근무").exists)
        snap(app, "08-정지된-사람")
    }

    /// 상태마다 한 장씩(다나 센터 · 하린 쉬는 중 · 서연 집중 · 도윤 끊김 · 자두 근무 숨김).
    func testStateGallery() {
        let cases: [(route: String, id: String, name: String, expect: String)] = [
            ("team/g-soma", "d-dana", "09-다나-소마-센터-근무중", "근무 중 · "),
            ("team/g-weekend", "d-harin", "10-하린-쉬는중", "쉬는 중"),
            ("team/g-weekend", "d-seoyeon", "11-서연-집중", "집중 중"),
            ("team/g-weekend", "d-doyun", "12-도윤-연결끊김", "연결 끊김"),
            ("team/g-weekend", "d0000000-0000-4000-8000-000000000105", "13-자두-근무숨김", "같이 있는 그룹"),
        ]
        for item in cases {
            let app = launch(route: item.route, ["-AingCheckDemoGroupPerson", item.id])
            XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 20), "\(item.name): 프로필이 안 떴다")
            XCTAssertTrue(element(app, "label CONTAINS %@", item.expect).waitForExistence(timeout: 5), "\(item.name): '\(item.expect)'가 없다")
            if item.id.hasSuffix("105") {
                XCTAssertFalse(element(app, "label BEGINSWITH %@", "오늘 근무").exists, "근무 숨김인데 타일이 있다")
            }
            snap(app, item.name)
            app.terminate()
        }
    }

    // MARK: 신고 · 차단 단계(작은 화면 — 덧붙임 2절: 안드로이드는 반 높이에서 [신고하고 차단]이 화면 밖으로 밀렸다)

    /// 단추가 창 안(아래 끝까지)에 다 들어와 있다 — 끌어 올리지 않고 누를 수 있다.
    private func assertOnScreen(_ app: XCUIApplication, _ button: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(what) 단추가 없다", file: file, line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(button.isHittable, "\(what) 단추를 누를 수 없다(화면 밖)", file: file, line: line)
        XCTAssertLessThanOrEqual(button.frame.maxY, window.maxY, "\(what) 단추가 화면 아래로 밀렸다: \(button.frame) / \(window)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(button.frame.minY, window.minY, file: file, line: line)
    }

    /// 작은 화면(SE · 높이 667pt) 시험만 — 큰 폰에서는 건너뛴다(큰 폰 초록이 SE 를 잰 것처럼 보이지 않게 · 프로필 검토 R-5).
    private func requireSmallScreen(_ app: XCUIApplication) throws {
        let height = app.windows.firstMatch.frame.height
        try XCTSkipIf(height > 667, "작은 화면(높이 667pt) 시험인데 이 기기 창 높이는 \(height)")
    }

    func testReportAndBlockStepsFitOnScreen() throws {
        let app = launch(route: "team/g-weekend", ["-AingCheckDemoGroupPerson", "d-dana"])
        XCTAssertTrue(app.buttons["더 보기"].waitForExistence(timeout: 20), "프로필이 안 떴다")
        try requireSmallScreen(app)
        snap(app, "16-작은화면-프로필-반쯤")

        app.buttons["더 보기"].tap()
        app.buttons["신고하고 차단"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["다나님을 신고할까요?"].waitForExistence(timeout: 10), "신고 시트가 안 떴다")
        let send = app.buttons.matching(NSPredicate(format: "label == %@", "신고하고 차단")).element(boundBy: 0)
        assertOnScreen(app, send, "[신고하고 차단]")
        snap(app, "17-작은화면-신고하고차단")

        app.buttons["기타"].firstMatch.tap()
        XCTAssertTrue(app.textFields["직접 적기"].waitForExistence(timeout: 5) || app.textViews["직접 적기"].exists, "기타 입력칸이 안 생겼다")
        assertOnScreen(app, send, "[신고하고 차단](기타 입력칸 뒤)")
        XCTAssertTrue(send.isEnabled, "사유를 골랐는데 단추가 잠겨 있다")
        snap(app, "18-작은화면-기타-입력칸")

        // 신고 시트를 머리 ✕(닫기)로 닫고 [차단] 확인 — 시트가 꽉 높이로 시작하므로 끌어 내리기 한 번은 반쯤에서 멈출 수 있다(프로필 재검토 12-06).
        // 프로필 시트에는 ✕ 가 없다 — 보이는 '닫기' 가운데 맨 아래(위에 쌓인 신고 시트) 것을 누른다.
        let close = app.buttons.matching(NSPredicate(format: "label == %@", "닫기")).allElementsBoundByIndex
            .filter { $0.exists && $0.isHittable }
            .max { $0.frame.minY < $1.frame.minY }
        XCTAssertNotNil(close, "신고 시트 ✕(닫기)가 없다")
        close?.tap()
        XCTAssertTrue(app.staticTexts["다나님을 신고할까요?"].waitForNonExistence(timeout: 10), "신고 시트가 안 닫혔다")
        XCTAssertTrue(app.buttons["더 보기"].waitForExistence(timeout: 10), "신고 시트를 닫았는데 프로필도 닫혔다")
        app.buttons["더 보기"].tap()
        app.buttons["차단"].firstMatch.tap()
        assertOnScreen(app, app.buttons["차단하기"], "[차단하기]")
        snap(app, "19-작은화면-차단확인")
    }

    /// 작은 화면에서 글자를 한두 단계(중간 크기까지) 키워도 세 칸 값의 '분'이 잘리지 않는다 — 캡처로 본다(잘림은 접근성 라벨로 안 보인다).
    func testTilesFitAtLargerTextOnSmallScreen() throws {
        for (size, name) in [("UICTContentSizeCategoryXL", "20-큰글자-XL"), ("UICTContentSizeCategoryXXL", "21-큰글자-XXL"),
                             ("UICTContentSizeCategoryXXXL", "22-큰글자-XXXL")] {
            let app = launch(route: "team/g-soma", ["-AingCheckDemoGroupPerson", "d-dana", "-UIPreferredContentSizeCategoryName", size])
            XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 20), "\(name): 프로필이 안 떴다")
            try requireSmallScreen(app)
            XCTAssertTrue(element(app, "label BEGINSWITH %@", "이번 주 근무").exists, "\(name): 이번 주 칸이 없다")
            snap(app, name)
            app.terminate()
        }
    }

    // MARK: 다른 입구

    func testGroupChatSenderPhotoOpensProfile() {
        let app = launch(route: "team/g-soma/chat")
        let face = app.buttons["다나 프로필"].firstMatch
        XCTAssertTrue(face.waitForExistence(timeout: 20), "대화방 보낸 사람 사진 단추가 없다")
        face.tap()
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 10), "보낸 사람 사진을 눌러 프로필이 안 떴다")
        XCTAssertEqual(sharedGroups(app).label, "같이 있는 그룹 소마 15기, 주말 스터디", "대화방 그룹이 맨 앞이 아니다")
        snap(app, "14-대화방-보낸사람-다나")
    }

    func testNowTabTeammateOpensProfile() {
        let app = launch(route: "now")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "민트")).firstMatch
        reveal(app, row)
        row.tap()
        XCTAssertTrue(app.buttons["메시지 보내기"].waitForExistence(timeout: 10), "우리 팀 줄을 눌러 프로필이 안 떴다(바로 대화로 가면 안 된다)")
        XCTAssertTrue(sharedGroups(app).exists)
        snap(app, "15-지금탭-우리팀-민트")
    }
}
