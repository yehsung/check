import XCTest

/// 아이폰에서 사진을 골라 **그룹이 실제로 만들어지고 그 사진이 그룹에 보이는지** 손가락으로 끝까지 — 12-23 고장(자르기 단추가 안 눌림)의 재발 방지.
/// 로그인 → 새 그룹 만들기 → 시스템 사진 고르개 → 자르기 [완료] → 이름 → [만들기] → 그룹 화면의 사진.
///
/// 이 컴퓨터 안의 가짜 서버(`ios/scripts/group-photo-test-server.py`)만 본다. 서버 · 시험 사진 세 장은 `run-game-touch-tests.sh` 가 준비한다:
/// 사진첩의 가장 최근 세 장 = 4,800만 화소 원본(초록) · 가로로 긴 것(파랑) · 세로로 긴 것(빨강). 색으로 어느 사진이 올라가고 보이는지 가린다.
@MainActor
final class AingCheckGroupPhotoServerTouchTests: XCTestCase {
    private var base = ""

    override func setUp() async throws {
        continueAfterFailure = false
        // 건너뛰면 '통과'로 적힌다 — 서버가 없으면 실패로 둔다.
        base = "http://127.0.0.1:" + (try XCTUnwrap(ProcessInfo.processInfo.environment["AING_PHOTO_PORT"], "가짜 서버가 없다 — run-game-touch-tests.sh 로 돌린다"))
        control("reset")
    }

    func testHugePhotoReachesTheGroup() { createGroup(photo: 0, isColor: { $0.g > $0.r + 40 && $0.g > $0.b + 40 }, "huge") }
    func testWidePhotoReachesTheGroup() { createGroup(photo: 1, isColor: { $0.b > $0.r + 60 && $0.b > $0.g + 60 }, "wide") }
    func testTallPhotoReachesTheGroup() { createGroup(photo: 2, isColor: { $0.r > $0.g + 60 && $0.r > $0.b + 60 }, "tall") }

    /// 올리다 실패(서버 오류 · 끊김 · 하루 한도) → 까닭이 보이고, 같은 사진을 다시 올릴 수 있다. 그룹은 하나만 생긴다.
    func testUploadErrorCanBeRetried() { failThenRetry("error") }
    func testUploadDropCanBeRetried() { failThenRetry("drop") }
    func testDailyLimitCanBeRetried() { failThenRetry("limit") }

    // MARK: - 길

    private func createGroup(photo index: Int, isColor: ((r: Int, g: Int, b: Int)) -> Bool, _ name: String) {
        let app = openCreateSheet()
        fill(app, photo: index, name: name)
        let badge = app.images["\(name) 그룹 사진"].firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 30), "만든 그룹에 사진이 안 보인다")
        sleep(2); keep("\(name) — 그룹에 보이는 사진")
        XCTAssertEqual(number("creates"), 1); XCTAssertEqual(number("with_photo"), 1, "서버에 사진이 안 적혔다")
        let stored = UIImage(data: get("photo"))
        XCTAssertEqual(stored?.size, CGSize(width: 384, height: 384))
        XCTAssertTrue(stored.map { isColor(center($0)) } ?? false, "다른 사진이 올라갔다: \(stored.map(center).debugDescription)")
        let seen = center(badge.screenshot().image)
        XCTAssertTrue(isColor(seen), "화면에 보이는 사진이 고른 사진이 아니다: \(seen)")
        print("CROP \(name) 올린 사진 \(stored?.size ?? .zero) \(stored.map(center).debugDescription) 화면 \(seen) \(badge.frame)")
    }

    private func failThenRetry(_ mode: String) {
        let app = openCreateSheet()
        control("set?upload=\(mode)")
        fill(app, photo: 1, name: mode)
        // 까닭과 [다시 올리기]는 그 그룹 화면 맨 위 띠에 선다 — 지금 탭의 그룹 카드를 눌러 들어간다.
        openGroup(app, mode)
        let retry = app.buttons["다시 올리기"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 30), "\(mode): [다시 올리기]가 없다")
        keep("\(mode) — 올리지 못함")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "그룹 사진을 올리지 못했어요")).firstMatch.exists, "\(mode): 까닭이 안 보인다")
        XCTAssertEqual(number("with_photo"), 0)
        // 아직 안 되는 채로 한 번 더 — 까닭 띠와 단추가 그대로 남는다.
        let before = number("begins")
        retry.tap(); sleep(3)
        XCTAssertEqual(number("begins"), before + 1, "\(mode): [다시 올리기]가 서버까지 안 갔다")
        XCTAssertTrue(retry.exists && retry.isHittable, "\(mode): 또 실패한 뒤 [다시 올리기]가 사라졌다")
        control("set?upload=ok")
        retry.tap()
        XCTAssertTrue(app.images["\(mode) 그룹 사진"].firstMatch.waitForExistence(timeout: 20), "\(mode): 다시 올린 사진이 안 보인다")
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5), "\(mode): 띠가 남았다")
        XCTAssertEqual(number("creates"), 1, "\(mode): 그룹이 둘 생겼다"); XCTAssertEqual(number("with_photo"), 1)
        sleep(1); keep("\(mode) — 다시 올린 뒤")
    }

    private func openGroup(_ app: XCUIApplication, _ name: String) {
        // 카드 이름은 '그룹 고르기' 메뉴라, 카드 오른쪽 끝(›)을 누른다.
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15), "지금 탭에 만든 그룹이 없다")
        let screen = app.windows.firstMatch
        screen.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: screen.frame.width - 36, dy: title.frame.midY + 8)).tap()
        XCTAssertTrue(app.buttons["그룹 설정"].firstMatch.waitForExistence(timeout: 15), "그룹 화면이 안 열렸다"); sleep(1)
    }

    private func openCreateSheet() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckLocalServer", base]
        // 앱 기본은 휴대폰과 상관없이 어둡다 — 모드를 앱에 직접 준다.
        if let mode = ProcessInfo.processInfo.environment["AING_TOUCH_APPEARANCE"], !mode.isEmpty {
            app.launchArguments += ["-aingcheck.appearance.mode", mode]
        }
        app.launch()
        let create = app.buttons["새 그룹 만들기"].firstMatch
        let email = app.textFields["이메일"].firstMatch
        for _ in 0..<40 where !(create.exists && create.isHittable) {
            if email.exists {
                email.tap(); email.typeText("local@aing-check.invalid")
                app.secureTextFields["비밀번호"].firstMatch.tap(); app.secureTextFields["비밀번호"].firstMatch.typeText("local-password\n")
                _ = email.waitForNonExistence(timeout: 15)
            }
            for title in ["이메일 계정으로 로그인", "지금 안 함", "나중에", "건너뛰기"] where app.buttons[title].firstMatch.exists {
                app.buttons[title].firstMatch.tap(); break
            }
            usleep(500_000)
        }
        if !create.exists { print("CROP 첫 화면 \(app.buttons.allElementsBoundByIndex.map(\.label)) \(app.staticTexts.allElementsBoundByIndex.map(\.label))"); keep("만들기 입구 없음") }
        XCTAssertTrue(create.exists && create.isHittable, "[새 그룹 만들기]가 없다")
        create.tap()
        return app
    }

    private func fill(_ app: XCUIApplication, photo index: Int, name: String) {
        let slot = app.buttons["그룹 사진 고르기"].firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: 20), "사진 칸이 없다")
        slot.tap()
        let photos = app.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(photos.element(boundBy: index).waitForExistence(timeout: 25), "고르개에 사진이 없다")
        sleep(1); keep("\(name) — 사진 고르개")
        photos.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let done = app.buttons["완료"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30), "자르기 화면이 안 떴다")
        sleep(1); keep("\(name) — 자르기")
        XCTAssertTrue(done.isHittable, "[완료]를 누를 수 없다")
        done.tap()
        XCTAssertTrue(app.buttons["그룹 사진, 눌러서 바꾸기"].firstMatch.waitForExistence(timeout: 15), "[완료] 뒤 사진이 칸에 없다")
        app.textFields.firstMatch.tap(); app.textFields.firstMatch.typeText(name + "\n")
        app.buttons["만들기"].firstMatch.tap()
        // 만들면 '초대' 창이 이어서 뜬다 — 닫으면 그룹 화면이다.
        let invite = app.staticTexts["\(name)에 초대"].firstMatch
        XCTAssertTrue(invite.waitForExistence(timeout: 30), "[만들기] 뒤 초대 창이 안 떴다 — 그룹이 안 만들어졌다")
        sleep(1); keep("\(name) — 만든 뒤 초대 창")
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(invite.waitForNonExistence(timeout: 10), "초대 창이 안 닫혔다"); sleep(1)
    }

    // MARK: - 도우미

    private func keep(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @discardableResult private func control(_ verb: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: get(verb))) as? [String: Any] ?? [:]
    }

    private func number(_ key: String) -> Int { control("state")[key] as? Int ?? -1 }

    private func get(_ verb: String) -> Data {
        let done = expectation(description: verb)
        nonisolated(unsafe) var answer = Data()
        URLSession.shared.dataTask(with: URL(string: "\(base)/control/\(verb)")!) { data, _, _ in answer = data ?? Data(); done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        return answer
    }

    /// 그림 가운데 한 점의 색.
    private func center(_ image: UIImage) -> (r: Int, g: Int, b: Int) {
        guard let cg = image.cgImage else { return (0, 0, 0) }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg, in: CGRect(x: -cg.width / 2, y: -cg.height / 2, width: cg.width, height: cg.height))
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }
}
