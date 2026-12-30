import AppKit
import XCTest

/// 초대 페이지의 맥 단추를 브라우저에서 클릭해 앱이 열리는지 본다. 상황은 run.sh 가 환경값으로 준다.
final class InviteButton: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private func say(_ s: String) { print("BTN \(env["TAG"] ?? "?") · \(s)") }
    private func snap(_ n: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "\(env["TAG"] ?? "x")-\(n)"; a.lifetime = .keepAlways; add(a)
    }
    private func running() -> [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "kingcheck" && !$0.isTerminated } }
    /// 화면에 보이는 앱 창(메뉴 막대 창 · 200×200 보다 큰 것). 접근성이 아니라 창 목록에서 읽는다.
    private func shown() -> [String] {
        let pids = Set(running().map { Int($0.processIdentifier) })
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard let pid = w[kCGWindowOwnerPID as String] as? Int, pids.contains(pid), let b = w[kCGWindowBounds as String] as? [String: Any],
                  let wide = (b["Width"] as? NSNumber)?.intValue, let high = (b["Height"] as? NSNumber)?.intValue, wide > 200, high > 200 else { return nil }
            return "\(wide)x\(high)"
        }
    }
    private func wait(_ s: Double, _ f: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(s)
        while Date() < end { if f() { return true }; Thread.sleep(forTimeInterval: 0.3) }
        return f()
    }

    func testClick() throws {
        continueAfterFailure = true
        let web = XCUIApplication(bundleIdentifier: env["WEB"] ?? "com.apple.Safari")
        web.activate()
        let win = web.windows.firstMatch
        XCTAssertTrue(win.waitForExistence(timeout: 30), "브라우저 창")
        Thread.sleep(forTimeInterval: 3)
        snap("1-before")
        let was = running().count, before = shown()
        say("누르기 전 앱 켜짐 \(was > 0) · 앱 창 \(before) · 브라우저 창 \(win.frame)")
        XCTAssertEqual(was > 0, env["START"] == "on", "누르기 전 앱 상태가 상황과 다름")
        XCTAssertTrue(before.isEmpty, "누르기 전에 앱 창이 이미 떠 있음")
        win.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).click()
        let ask = NSPredicate(format: "title IN %@ OR label IN %@ OR title BEGINSWITH 'Open aing' OR label BEGINSWITH 'Open aing'", ["Allow", "허용"], ["Allow", "허용"])
        let yes = web.buttons.matching(ask).firstMatch
        let asked = yes.waitForExistence(timeout: 8)
        snap("2-clicked")
        let words = web.staticTexts.allElementsBoundByIndex.prefix(40).map { $0.value as? String ?? $0.label }.filter { !$0.isEmpty }
        let names = web.buttons.allElementsBoundByIndex.prefix(60).map { $0.title.isEmpty ? $0.label : $0.title }.filter { !$0.isEmpty }
        say("글 \(words)"); say("단추 \(names)")
        say("브라우저가 물음 \(asked)")
        if asked, env["ANSWER"] == "deny" {
            let no = web.buttons.matching(NSPredicate(format: "title IN %@ OR label IN %@", ["Cancel", "취소"], ["Cancel", "취소"])).firstMatch
            say("거절 단추 보임 \(no.exists)")
            if no.exists { no.click() } else { web.typeKey(.escape, modifierFlags: []) }
        } else if asked { yes.click() }
        if env["ANSWER"] == "deny" { XCTAssertTrue(asked, "묻지 않아 거절해 볼 수 없었음") }
        let want = env["EXPECT"] == "open"
        let up = want ? wait(25) { !running().isEmpty && !shown().isEmpty } : { Thread.sleep(forTimeInterval: 15); return !running().isEmpty || !shown().isEmpty }()
        Thread.sleep(forTimeInterval: 3)
        snap("3-after")
        let still = !shown().isEmpty
        say("RESULT 앱 켜짐 \(!running().isEmpty) · 앱 창 \(shown()) · 3초 뒤에도 보임 \(still) · 켜진 앱 \(running().map { $0.bundleURL?.path ?? "?" })")
        XCTAssertEqual(up, want, "기대 \(want)")
        if want { XCTAssertTrue(still, "열렸다가 바로 닫힘") }
    }
}
