import AppKit
import CoreGraphics
import Foundation
import Vision
import XCTest

/// 옛 맥 판에서 새 판으로 갈아타기. **GitHub 클라우드 맥에서만 돈다**(진짜 커서와 키보드를 잡는다).
/// 앱은 run.sh 가 켜고 바꾼다 — 여기서는 켜져 있는 앱을 사람처럼 누르기만 한다. 할 일은 UP_ACTIONS 에 `;` 로 적혀 온다.
final class UpgradeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor func testActions() throws {
        let env = ProcessInfo.processInfo.environment
        let boot = env["UP_BOOT"] ?? "", app = boot.isEmpty ? XCUIApplication(bundleIdentifier: try XCTUnwrap(env["UP_BUNDLE"])) : XCUIApplication(url: URL(fileURLWithPath: try XCTUnwrap(env["UP_APP"])))
        if boot == "toolko" { app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"] }
        if !boot.isEmpty { app.launch() }   // 시험 도구가 켜기. 비어 있으면 run.sh 가 켜 둔 앱
        let run = Run(app: app, test: self, server: env["UP_SERVER_LOG"])
        for action in try XCTUnwrap(env["UP_ACTIONS"]).split(separator: ";").map(String.init) { run.act(action) }
        run.report()
        XCTAssertTrue(run.failed.isEmpty, "안 된 걸음: \(run.failed.joined(separator: " · "))")
    }
}

@MainActor
final class Run {
    let app: XCUIApplication
    unowned let test: XCTestCase
    let server: String?
    private(set) var failed: [String] = []
    private var lines: [String] = []
    private var shot = 0
    private let start = Date()

    init(app: XCUIApplication, test: XCTestCase, server: String?) { self.app = app; self.test = test; self.server = server }

    // MARK: 찾기 · 누르기

    /// 글자가 그대로이거나 'X — 설명' · 'X, 숫자' 꼴인 칸. 종류를 안 적으면 글자를 지닐 만한 종류를 차례로 본다 —
    /// `.any` 로 한 번에 물으면 없는 글자에서 시험 도구가 90초 뒤 통째로 멈춘다(첫 실행, 앱은 멀쩡했다).
    func find(_ text: String, _ type: XCUIElement.ElementType? = nil, contains: Bool = false) -> XCUIElement {
        let format = contains ? "label CONTAINS %@ OR title CONTAINS %@" : "label == %@ OR title == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@"
        let args: [Any] = contains ? [text, text] : [text, text, "\(text) —", "\(text),"]
        func query(_ t: XCUIElement.ElementType) -> XCUIElement {
            let worded = t == .staticText || t == .textField || t == .textView
            let p = worded ? NSPredicate(format: format + (contains ? " OR value CONTAINS %@" : " OR value == %@"), argumentArray: args + [text])
                : NSPredicate(format: format, argumentArray: args)
            return app.descendants(matching: t).matching(p).firstMatch
        }
        if let type { return query(type) }
        for t in [XCUIElement.ElementType.button, .staticText, .checkBox, .switch, .radioButton, .popUpButton, .menuButton, .menuItem, .textField, .textView, .group, .image] {
            let e = query(t); if e.exists { return e }
        }
        return query(.staticText)
    }

    /// 화면에 있는 칸 하나(한 번 뜬 화면에서 읽은 글과 자리).
    struct Seen { let text: String; let frame: CGRect; let type: XCUIElement.ElementType }
    func tree() -> [Seen] {
        guard let root = try? app.snapshot() else { return [] }
        var out: [Seen] = [], stack: [XCUIElementSnapshot] = [root]
        while let e = stack.popLast() {
            let text = [e.label, e.title, (e.value as? String) ?? "", e.placeholderValue ?? ""].filter { !$0.isEmpty }.joined(separator: " | ")
            if !text.isEmpty { out.append(Seen(text: text, frame: e.frame, type: e.elementType)) }
            stack.append(contentsOf: e.children)
        }
        return out
    }
    /// 그 글이 든 칸 가운데 가장 작은 것.
    /// 접근성 정보에 없으면 화면 사진에서 읽는다(대화 글 · 단추 안 숫자는 접근성 정보에 따로 없다 — 4차 실행).
    func spot(_ text: String) -> CGRect? {
        tree().filter { $0.text.contains(text) && $0.frame.width > 1 }.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }?.frame
            ?? ScreenText.find(text, in: ScreenText.read())
    }
    func sees(_ text: String, _ seconds: TimeInterval = 8) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        repeat { if spot(text) != nil { return true }; pause(0.3) } while Date() < end
        return false
    }
    func gone(_ text: String, _ seconds: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        // 팝오버가 통째로 닫혀 안 보이는 것은 '없어졌다'가 아니다(4차 실행의 '공지 닫기'가 그렇게 잘못 통과했다).
        repeat { if spot(text) == nil { return true }; pause(0.2) } while Date() < end
        return false
    }
    /// 화면의 한 점을 진짜 마우스로 누른다.
    func clickAt(_ x: CGFloat, _ y: CGFloat, right: Bool = false) {
        // 앱 자체의 자리는 (-inf, -inf) 로 나와 바깥을 누른다(4차 실행) — 메뉴 막대 아이콘에서 잰다.
        let origin = app.statusItems.firstMatch.coordinate(withNormalizedOffset: .zero), at = origin.screenPoint
        guard at.x.isFinite, at.y.isFinite else { log("누를 자리를 못 쟀다"); return }
        let point = origin.withOffset(CGVector(dx: x - at.x, dy: y - at.y))
        if right { point.rightClick() } else { point.click() }
        pause(0.5)
    }
    @discardableResult func clickSpot(_ text: String) -> Bool {
        guard let f = spot(text) else { return false }
        clickAt(f.midX, f.midY); return true
    }
    func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    /// 진짜 마우스로 가운데를 누른다. 단추를 먼저 찾고, 없으면 같은 글자의 아무 칸.
    @discardableResult func click(_ text: String, contains: Bool = false, wait: TimeInterval = 6) -> Bool {
        let button = find(text, .button, contains: contains)
        let target = button.waitForExistence(timeout: wait) ? button : find(text, contains: contains)
        guard target.exists else { return clickSpot(text) }
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        pause(0.5)
        return true
    }

    func key(_ key: String, _ flags: XCUIElement.KeyModifierFlags = []) { app.typeKey(key, modifierFlags: flags); pause(0.4) }

    // MARK: 기록

    func log(_ s: String) { let l = "PLAY \(String(format: "%.1f", Date().timeIntervalSince(start))) \(s)"; lines.append(l); print(l); fflush(stdout) }
    func snap(_ name: String) {
        shot += 1
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = String(format: "%02d-%@", shot, name); a.lifetime = .keepAlways; test.add(a)
    }
    func step(_ name: String, _ body: () -> Bool) {
        let good = body()
        snap(name)
        log("\(good ? "됨" : "안 됨") · \(name)")
        if !good {
            failed.append(name)
            let labels = tree().filter { $0.type == .button }.prefix(60).map(\.text)   // 하나씩 다시 물으면 그사이 화면이 바뀌어 멈춘다
            log("   보이는 단추: \(labels.joined(separator: " | "))")
        }
    }
    func report() {
        let a = XCTAttachment(string: lines.joined(separator: "\n")); a.name = "steps.txt"; a.lifetime = .keepAlways; test.add(a)
        log("RESULT 안 된 걸음 \(failed.count)개")
    }
    /// 가짜 서버가 이 요청을 받았는가(누른 것이 서버까지 갔는지).
    func reached(_ path: String, after: Int = 0, _ seconds: TimeInterval = 6) -> Bool {
        guard server != nil else { return true }
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if count(path) > after { return true }; pause(0.3) }
        return false
    }
    func count(_ path: String) -> Int {
        guard let server, let text = try? String(contentsOfFile: server, encoding: .utf8) else { return 0 }
        return text.components(separatedBy: "\n").filter { $0.contains(path) }.count
    }

    // MARK: 할 일

    /// 끄기 단추의 이름은 판마다 다르다(옛 판은 그림 이름 그대로 '전원').
    var power: XCUIElement { let new = find("앱 종료", .button); if new.exists { return new }; let old = find("전원", .button); return old.exists ? old : find("Power", .button) }
    var isOpen: Bool { power.exists || app.secureTextFields.firstMatch.exists }
    func open() {
        for _ in 0..<3 where !isOpen {
            let item = app.statusItems.firstMatch
            guard item.waitForExistence(timeout: 30) else { log("메뉴 막대 아이콘이 없다"); return }
            item.click(); pause(2.5)
        }
    }
    /// 지금 화면의 글을 모두 적는다(막힌 화면이 무엇을 말하는지 나중에 견주려고).
    func words() { log("   화면 글: " + tree().filter { $0.frame.width > 1 }.map(\.text).prefix(90).joined(separator: " / ")) }

    /// 로그인 칸 채우고 보내기를 정한 방법으로. go = tab|tabkey|mouse · gap = 쉬는 초 · into = app|field · join = 1 이면 글 끝에 ↩ · esc = 1 · by = enter|key|button
    func signin(_ o: [String: String]) {
        let name = ["go", "gap", "into", "join", "esc", "down", "by"].map { "\($0)=\(o[$0] ?? "-")" }.joined(separator: " ")
        for _ in 0..<3 where !app.secureTextFields.firstMatch.waitForExistence(timeout: 4) { app.statusItems.firstMatch.click(); pause(1.5) }
        let email = app.textFields.firstMatch, secret = app.secureTextFields.firstMatch, box = app.windows["SafariPlatformSupportAutoCompleteWindow"]
        guard email.exists, secret.exists else { log("SIGNIN|\(name)|칸 없음"); snap("칸 없음"); return }
        email.click(); pause(Double(o["gap"] ?? "2") ?? 2)
        if o["into"] == "field" { email.typeText("qa@example.com") } else { app.typeText("qa@example.com") }
        let boxAtEmail = box.exists
        switch o["go"] { case "mouse": secret.click(); pause(Double(o["gap"] ?? "2") ?? 2); case "tabkey": real(48); default: app.typeKey(.tab, modifierFlags: []) }
        let before = count("/auth/v1/token")
        app.typeText(o["join"] == "1" ? "wrong-password\r" : "wrong-password")
        if o["join"] != "1" { pause(1.5) }
        let boxAtSecret = box.exists; snap("보내기 전 \(name)")
        if o["esc"] == "1" { app.typeKey(.escape, modifierFlags: []); pause(1) }
        if o["down"] == "1" { app.typeKey(.downArrow, modifierFlags: []); pause(1); snap("고른 뒤 \(name)") }
        let boxAfterEsc = box.exists, still = secret.exists
        var how = "안 감"
        func sent(_ what: String) -> Bool { if reached("/auth/v1/token", after: before, 4) { how = what; return true }; return false }
        if o["join"] == "1" { _ = sent("붙인 Enter") }
        if o["by"] != "button", how == "안 감" { for n in 1...2 { if o["by"] == "key" { real(36) } else { app.typeKey(.return, modifierFlags: []) }; if sent("Enter \(n)번째") { break } } }
        snap("보낸 뒤 \(name)")
        if how == "안 감" { let b = app.buttons.matching(NSPredicate(format: "label == '로그인' OR title == '로그인'")).firstMatch   // 단추로는 되는가
            if b.exists { b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click(); _ = sent("단추") } else { how = "단추 없음" }; snap("단추 뒤 \(name)") }
        log("SIGNIN|\(name)|\(how)|상자 이메일 \(boxAtEmail) 비밀번호 \(boxAtSecret) Esc 뒤 \(boxAfterEsc) 칸 \(still)|글자 수 \(((secret.value as? String) ?? "").count)")
    }
    /// 진짜 키보드 신호는 run.sh 의 도구가 보낸다.
    func real(_ code: Int) { log("KEY \(UUID().uuidString.prefix(8)) \(code)"); pause(1.2) }

    func act(_ action: String) {
        let part = action.split(separator: " ", maxSplits: 1).map(String.init), rest = part.count > 1 ? part[1] : ""
        switch part[0] {
        case "login", "ensure":
            step("로그인된 첫 화면") {
                open(); if find("근무 시작", .button).waitForExistence(timeout: 8) { return true }
                let email = app.textFields.firstMatch
                guard email.waitForExistence(timeout: 10) else { return false }
                email.click(); email.typeText("qa@example.com"); app.typeKey(.tab, modifierFlags: []); app.typeText("aing-test-1234\r")
                return find("근무 시작", .button).waitForExistence(timeout: 25)
            }
        case "oldlogin":   // 오래된 판에 로그인(이미 되어 있으면 그대로). 보내기는 단추로
            step("오래된 판 로그인") {
                open(); let secret = app.secureTextFields.firstMatch
                if secret.waitForExistence(timeout: 6) {
                    app.textFields.firstMatch.click(); pause(1); app.typeText("qa@example.com"); secret.click(); pause(1); app.typeText("aing-test-1234"); pause(1)
                    app.buttons.matching(NSPredicate(format: "label == '로그인' OR title == '로그인'")).firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click(); pause(6)
                }
                return !app.secureTextFields.firstMatch.exists
            }
        case "fix":   // 켜 둔 빈 앱의 화면을 바꾼다
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults"); p.arguments = ["write", "com.aingcheck.qa.bare", "fix", rest]; try? p.run(); p.waitUntilExit(); pause(1.5); log("FIX \(rest)")
        case "signup":   // 가입 화면: 비밀번호 칸에서 ↩ 를 눌러 글이 나오는가, 안 나오면 단추로는 나오는가
            find("가입하기", .button).click(); pause(1.5)
            let email = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS '이메일' OR label CONTAINS '이메일'")).firstMatch, box = app.windows["SafariPlatformSupportAutoCompleteWindow"]
            guard email.exists else { log("SIGNUP|칸 없음"); snap("가입 칸 없음"); return }
            func told() -> Bool { app.staticTexts.matching(NSPredicate(format: "value CONTAINS '필요' OR value CONTAINS '주세요' OR label CONTAINS '필요' OR label CONTAINS '주세요'")).count > notes }
            email.click(); pause(2); app.typeText("qa@example.com"); app.typeKey(.tab, modifierFlags: []); app.typeText("wrong-password"); pause(1.5); snap("가입 보내기 전")
            let notes = app.staticTexts.matching(NSPredicate(format: "value CONTAINS '필요' OR value CONTAINS '주세요' OR label CONTAINS '필요' OR label CONTAINS '주세요'")).count, up = box.exists
            app.typeKey(.return, modifierFlags: []); pause(2); let one = told(); snap("가입 Enter 뒤")
            log("SIGNUP|상자 \(up)|Enter 로 글 나옴 \(one)")
        case "signin": signin(Dictionary(uniqueKeysWithValues: rest.split(separator: ",").map { let p = $0.split(separator: "="); return (String(p[0]), String(p[1])) }))
        case "start": step("근무 시작 \(rest)") { open(); return find("근무 시작", .button).waitForExistence(timeout: 5) && click("근무 시작") && find("근무 종료", .button).waitForExistence(timeout: 10) }
        case "stop": step("근무 종료 \(rest)") { open(); return click("근무 종료") && find("근무 시작", .button).waitForExistence(timeout: 10) }
        case "wait": pause(Double(rest) ?? 5)
        case "see": step("보임: \(rest)") { open(); return sees(rest, 25) }
        case "look": open(); pause(1); snap(rest); log("본 화면 · \(rest)"); words()
        case "tap": step("누름: \(rest)") { open(); return click(rest) }
        case "menubar": step("메뉴 막대 아이콘") { app.statusItems.firstMatch.waitForExistence(timeout: 25) }
        case "read": snap(rest); log("화면에서 읽음 · \(rest): " + ScreenText.read().filter { $0.frame.minY > 24 }.map(\.text).prefix(40).joined(separator: " / "))
        case "moveprompt":   // 디스크 이미지에서 켜면 앱이 묻는 창. 화면에서 글을 읽어 누른다(이때는 앱 자리를 시험 도구가 못 잡는다).
            let menu = XCUIApplication(bundleIdentifier: "com.apple.finder").menuBars.firstMatch.coordinate(withNormalizedOffset: .zero), end = Date().addingTimeInterval(12)
            repeat {
                let lines = ScreenText.read()
                if let (word, f) = ["옮기기", "설치된 앱 열기"].lazy.compactMap({ w in ScreenText.find(w, in: lines).map { (w, $0) } }).first {
                    snap("앱이 묻는 창"); log("앱이 묻는 창 → [\(word)]")
                    let at = menu.screenPoint; menu.withOffset(CGVector(dx: f.midX - at.x, dy: f.midY - at.y)).click(); pause(3); snap("[\(word)] 뒤"); return
                }
                pause(1)
            } while Date() < end
            log("앱이 묻는 창 없음")
        case "dragapp":   // Finder 창에서 앱 아이콘을 응용 프로그램 폴더로 진짜로 끌어다 놓는다. 자리는 이름표 글로 찾는다(아이콘 128pt 는 이름표 위)
            let menu = XCUIApplication(bundleIdentifier: "com.apple.finder").menuBars.firstMatch.coordinate(withNormalizedOffset: .zero), end = Date().addingTimeInterval(20)
            func spot(_ f: CGRect) -> XCUICoordinate { let at = menu.screenPoint; return menu.withOffset(CGVector(dx: f.midX - at.x, dy: f.minY - 70 - at.y)) }
            var cleared = false
            repeat {
                let lines = ScreenText.read()
                // 앱 메뉴 창이 놓을 자리를 가렸다 — 사람처럼 Finder 창의 빈 곳을 한 번 눌러 닫는다
                if !cleared, ScreenText.find("Applications", in: lines) == nil, let icon = lines.first(where: { ScreenText.find("aing-check", in: [$0]) != nil && $0.frame.midY > 200 && $0.frame.maxX < 450 })?.frame {
                    let at = menu.screenPoint; cleared = true; snap("메뉴 창이 가림"); menu.withOffset(CGVector(dx: icon.minX - 60 - at.x, dy: icon.midY - at.y)).click(); log("Finder 창의 빈 곳을 눌러 메뉴 창을 닫음"); pause(2); continue
                }
                if let to = lines.filter({ l in ["Applications", "응용 프로그램"].contains { ScreenText.find($0, in: [l]) != nil } }).max(by: { $0.frame.midY < $1.frame.midY })?.frame,
                   let from = lines.first(where: { ScreenText.find("aing-check", in: [$0]) != nil && abs($0.frame.midY - to.midY) < 14 && $0.frame.maxX < to.minX })?.frame {
                    snap("끌기 전"); spot(from).click(forDuration: 0.8, thenDragTo: spot(to), withVelocity: .slow, thenHoldForDuration: 1); pause(2); snap("끈 뒤"); log("Finder 로 끌어다 놓음"); pause(5); return
                }
                pause(1)
            } while Date() < end
            snap("끌 창 없음"); log("끌어다 놓을 창을 못 찾음: " + ScreenText.read().map(\.text).prefix(30).joined(separator: " / "))
        case "dialog":   // 끌어다 놓은 뒤 Finder 가 묻거나 막는 창. 글을 그대로 적고, 묻는 창이면 [Replace](대치)를 누른다
            let menu = XCUIApplication(bundleIdentifier: "com.apple.finder").menuBars.firstMatch.coordinate(withNormalizedOffset: .zero)
            var asked = false
            for n in 1...8 {
                let lines = ScreenText.read(), all = lines.filter { $0.frame.minY > 24 }.map(\.text).joined(separator: " / ")
                let blocked = ["in use", "be completed", "be replaced", "사용 중", "완료할 수", "대치할 수 없"].contains { all.contains($0) }
                let swap = ["Replace", "대치"].first { w in lines.contains { $0.text.contains(w) && $0.text.count < 30 } }, ok = lines.contains { $0.text.contains("OK") && $0.text.count < 30 } ? "OK" : "확인"
                if blocked || swap != nil { snap("Finder 창 \(n)"); log("FINDER|\(blocked ? "막는 창" : "묻는 창")|\(all.prefix(420))") }
                guard let word = blocked ? ok : swap,
                      let line = lines.last(where: { $0.text.contains(word) && $0.text.count < 30 }), let range = line.text.range(of: word) else { if asked { break }; pause(2); continue }
                let unit = line.frame.width / CGFloat(line.text.count), x = line.frame.minX + unit * (CGFloat(line.text.distance(from: line.text.startIndex, to: range.lowerBound)) + CGFloat(word.count) / 2), at = menu.screenPoint
                menu.withOffset(CGVector(dx: x - at.x, dy: line.frame.midY - at.y)).click(); log("FINDER|누름 [\(word)]"); asked = true; pause(5); if blocked { break }
            }
            if !asked { log("FINDER|아무 창도 안 뜸") }; pause(4); snap("Finder 끝")
        case "press":   // press 나중에|확인|OK — 화면에서 읽은 글자 하나를 누른다(앱을 앞으로 데려오지 않는다)
            let words = rest.split(separator: "|").map(String.init), end = Date().addingTimeInterval(8)
            let menu = XCUIApplication(bundleIdentifier: "com.apple.finder").menuBars.firstMatch.coordinate(withNormalizedOffset: .zero)
            repeat {
                let lines = ScreenText.read().filter { $0.frame.minY > 24 }
                // 짧은 단추 글(OK)이 문장 속 글자와 섞이지 않게, 그 글자만 있는 줄을 먼저 본다
                let whole = lines.first { l in words.contains(l.text.trimmingCharacters(in: .whitespaces)) }?.frame
                if let f = whole ?? words.lazy.filter({ $0.count > 2 }).compactMap({ ScreenText.find($0, in: lines) }).first {
                    let at = menu.screenPoint; menu.withOffset(CGVector(dx: f.midX - at.x, dy: f.midY - at.y)).click(); pause(2)
                    snap("[\(words[0])] 누름"); log("누름 [\(words.joined(separator: "|"))]"); return
                }
                pause(1)
            } while Date() < end
            snap("[\(words[0])] 없음"); log("창에 없음 [\(words.joined(separator: "|"))]")
        case "gatekeeper":   // '인터넷에서 받은 앱' 확인 창이 뜨면 사람처럼 연다. 안 떠도 정상이다.
            let agent = XCUIApplication(bundleIdentifier: "com.apple.coreservices.uiagent"), begin = Date(), end = begin.addingTimeInterval(14)
            repeat {
                if agent.state != .notRunning, let b = ["Open", "열기"].map({ agent.buttons.matching(NSPredicate(format: "label == %@ OR title == %@", $0, $0)).firstMatch }).first(where: \.exists) {
                    snap("맥이 묻는 창"); log("맥이 묻는 창: " + agent.staticTexts.allElementsBoundByIndex.prefix(4).map { ($0.value as? String) ?? $0.label }.joined(separator: " / "))
                    b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click(); pause(4); snap("창을 누른 뒤"); return
                }
                pause(0.5)
            } while Date() < end && (Date().timeIntervalSince(begin) < 8 || !app.statusItems.firstMatch.exists)   // 창이 떠 있는 동안 앱에 물으면 답이 없어 멈춘다
            log("맥이 묻는 창 없음")
        case "close": app.typeKey(.escape, modifierFlags: []); pause(0.5)
        case "quit": step("앱 종료 단추 \(rest)") { open(); guard power.exists else { return false }; power.click(); return app.wait(for: .notRunning, timeout: 15) }
        default: step("모르는 할 일 \(action)") { false }
        }
    }
}

/// 화면 사진에서 글을 읽는다. 작은 글자라 세 배로 키운다(장당 0.2초쯤, 첫 장만 느리다).
enum ScreenText {
    static func read() -> [(text: String, frame: CGRect)] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let screen = NSScreen.main?.frame.size else { return [] }
        return read(image, points: screen)
    }

    static func read(_ image: CGImage, points: CGSize) -> [(text: String, frame: CGRect)] {
        let k = max(1, 3 * Int(points.width) / image.width), w = image.width * k, h = image.height * k
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let big = ctx.makeImage() else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate; request.recognitionLanguages = ["ko-KR", "en-US"]; request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: big).perform([request])
        return (request.results ?? []).compactMap { seen in
            guard let best = seen.topCandidates(1).first else { return nil }
            let b = seen.boundingBox
            return (best.string, CGRect(x: b.minX * points.width, y: (1 - b.maxY) * points.height, width: b.width * points.width, height: b.height * points.height))
        }
    }

    /// 띄어쓰기는 안 본다. 두 자까지는 그대로, 그보다 길면 네 자에 한 자까지 틀려도 같은 글로 본다. 숫자가 들었으면 한 자도 틀리면 안 된다.
    /// 여러 글이 한 줄로 읽혔으면 그 글이 있는 만큼의 자리를 돌려준다.
    static func find(_ text: String, in lines: [(text: String, frame: CGRect)]) -> CGRect? {
        let want = Array(text.filter { !$0.isWhitespace })
        guard !want.isEmpty else { return nil }
        let allowed = want.contains(where: \.isNumber) || want.count < 3 ? 0 : max(1, want.count / 4)
        var best: (wrong: Int, frame: CGRect)?
        for line in lines {
            let got = Array(line.text.filter { !$0.isWhitespace })
            guard got.count >= want.count else { continue }
            for i in 0...(got.count - want.count) {
                let wrong = zip(got[i...], want).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
                guard wrong <= allowed, wrong < (best?.wrong ?? .max) else { continue }
                let unit = line.frame.width / CGFloat(got.count)
                best = (wrong, CGRect(x: line.frame.minX + unit * CGFloat(i), y: line.frame.minY, width: unit * CGFloat(want.count), height: line.frame.height))
            }
        }
        return best?.frame
    }
}
