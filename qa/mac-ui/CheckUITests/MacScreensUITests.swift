import AppKit
import CoreGraphics
import Foundation
import XCTest
import Vision
import Carbon

/// 맥 화면을 사용자처럼 처음부터 끝까지 써 보기(대표 #d_4HyEVbd7Dpg5 · 상시 규칙 r_rTUQ5nPEEnL4).
/// **GitHub 클라우드 맥에서만 돈다**(진짜 커서와 키보드를 잡는다). 앱은 출시와 같은 빌드이고 시험용 문이 없다 — 가짜 서버(fake_server.py)가 답한다.
/// 걸음마다 했음/안 됨 · 화면 한 장을 남기고, 안 돼도 다음 걸음으로 간다. 마지막에 안 된 걸음이 있으면 빨강이다.
final class MacScreensUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor func testEveryScreen() throws {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication(url: URL(fileURLWithPath: try XCTUnwrap(env["CHECK_APP_PATH"])))
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        let run = Run(app: app, test: self, server: env["CHECK_SERVER_LOG"])
        run.yutOnline()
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
        repeat { if spot(text) == nil { return isOpen || app.windows.count > 0 || app.secureTextFields.firstMatch.exists }; pause(0.2) } while Date() < end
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
    /// 서버 쪽 일을 일으킨다(가짜 서버 /qa/…).
    func server(_ command: String) {
        guard let url = URL(string: "https://xfnhfjvubetkdnfkfljg.supabase.co/qa/\(command)") else { return }
        var request = URLRequest(url: url); request.httpMethod = "POST"
        let done = DispatchSemaphore(value: 0)
        URLSession(configuration: .ephemeral).dataTask(with: request) { _, _, _ in done.signal() }.resume()
        _ = done.wait(timeout: .now() + 5)
        // 시험 도구가 못 보냈으면 run.sh 가 대신 보낸다(이 줄을 보고).
        if count("\"/qa/\(command)\"") == 0 { log("SERVER-FAIL \(command)"); pause(4) }
    }
    var hidCount: Int { get { Self.hidCounter } set { Self.hidCounter = newValue } }
    static var hidCounter = 0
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
            let labels = tree().filter { $0.type == .button }.prefix(60).map(\.text)   // 하나씩 다시 묻지 않는다 — 그사이 화면이 바뀌면 시험이 통째로 멈춘다(8차 어두운 쪽)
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

    // MARK: 여닫기

    var isOpen: Bool { find("미니게임", .button).exists }
    func open() {
        for _ in 0..<3 where !isOpen {
            let item = app.statusItems.firstMatch
            guard item.waitForExistence(timeout: 20) else { log("메뉴 막대 아이콘이 없다"); return }
            item.click()
            _ = find("미니게임", .button).waitForExistence(timeout: 6)
        }
    }
    /// 첫 화면으로: 열린 판의 [뒤로] 를 없어질 때까지.
    func home() {
        open()
        for _ in 0..<4 { let back = find("뒤로", .button); guard back.exists else { break }; back.click(); pause(0.4) }
    }

    // MARK: 순서

    func login() {
        step("메뉴 막대를 눌러 로그인 화면 열기") {
            let item = app.statusItems.firstMatch
            guard item.waitForExistence(timeout: 60) else { return false }
            if !app.secureTextFields.firstMatch.exists { item.click() }
            return app.secureTextFields.firstMatch.waitForExistence(timeout: 10)
        }
        step("틀린 비밀번호는 막힘") {
            let email = app.textFields.firstMatch
            guard email.exists else { return false }
            email.click(); pause(2)   // 칸을 누르면 맥이 입력 언어 표시(A · 한)를 잠깐 띄운다 — 그때 칸을 다시 찾으면 시험이 멈춘다(9차)
            app.typeText("qa@example.com")
            app.typeKey(.tab, modifierFlags: []); app.typeText("wrong-password"); pause(1.5)
            // 맥의 암호 자동 채우기 상자가 떠 있으면 첫 Enter 가 앱에 안 올 수 있다 — 몇 번째에 들어가는지와 상자가 어떻게 되는지를 적는다.
            let box = app.windows["SafariPlatformSupportAutoCompleteWindow"]
            log("   자동 채우기 상자: \(box.exists)"); snap("로그인 Enter 전")
            var entered = 0
            for press in 1...3 {
                app.typeKey(.return, modifierFlags: [])
                let sent = reached("/auth/v1/token", 4)
                log("   Enter \(press)번째 · 로그인 요청 \(sent) · 상자 \(box.exists)"); snap("로그인 Enter \(press)번째")
                if sent { entered = press; break }
            }
            return entered > 0 && app.secureTextFields.firstMatch.waitForExistence(timeout: 3)
        }
        step("비밀번호를 다시 쳐서 로그인") {
            let password = app.secureTextFields.firstMatch
            guard password.exists else { return false }
            password.click(); pause(2); hid("selectall"); app.typeText("aing-test-1234\r")
            return find("미니게임", .button).waitForExistence(timeout: 20)
        }
    }

    /// 진짜 휠 · 키보드 신호는 run.sh 의 도구가 대신 보낸다 — XCUITest 의 스크롤은 트랙패드로 잡히고, 키는 입력기를 안 지난다(7차).
    func hid(_ command: String) {
        hidCount += 1; let n = hidCount; log("HID \(n) \(command)")
        let end = Date().addingTimeInterval(15)
        while Date() < end {
            if let server, let done = try? String(contentsOfFile: (server as NSString).deletingLastPathComponent + "/hid.txt", encoding: .utf8),
               done.contains("done \(n)\n") { pause(0.5); return }
            pause(0.2)
        }
        log("HID \(n) 답 없음")
    }

    var aiReads: Int { count("\"/api/oauth/usage\"") }

    /// 미니게임 창 왼쪽의 같이 하기 문 — 칸 밖에 있으면 사람처럼 굴려서 보이게 한 뒤 누른다.
    func openGame(_ title: String) -> Bool {
        home(); guard click("미니게임"), find("1:1 오목", .button).waitForExistence(timeout: 10) else { return false }
        let door = app.windows["미니게임"].firstMatch.descendants(matching: .button).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title) —")).firstMatch
        guard door.waitForExistence(timeout: 5) else { log("   \(title) 문이 없다"); return false }
        let x = door.frame.midX
        guard let list = app.windows["미니게임"].firstMatch.scrollViews.allElementsBoundByIndex.map(\.frame)
            .filter({ $0.minX <= x && x <= $0.maxX && $0.height > 80 }).min(by: { $0.height < $1.height }) else { log("   문 목록을 못 찾았다"); return false }
        for _ in 0..<12 {
            let y = door.frame.midY
            if y > list.minY + 22, y < list.maxY - 34 { break }
            let bar = app.statusItems.firstMatch.coordinate(withNormalizedOffset: .zero), at = bar.screenPoint
            bar.withOffset(CGVector(dx: list.midX - at.x, dy: list.midY - at.y)).scroll(byDeltaX: 0, deltaY: y >= list.maxY - 34 ? -80 : 80); pause(0.5)
        }
        let f = door.frame; guard f.midY > list.minY, f.midY < list.maxY else { log("   \(title) 문까지 못 굴렸다 \(f) · 목록 \(list)"); return false }
        clickAt(f.midX, f.midY); return app.windows[title].firstMatch.waitForExistence(timeout: 10)
    }
    // MARK: 상대와 두는 윷놀이 한 판 — [돌아왔어요] 고침(연습판은 서버로 보내는 길을 안 지난다)

    /// 가짜 서버의 판에 시키고(`new` · `away` · `stale` …) 판의 지금을 받는다.
    @discardableResult func yut(_ command: String) -> [String: Any] {
        guard let url = URL(string: "https://xfnhfjvubetkdnfkfljg.supabase.co/qa/yut-\(command)") else { return [:] }
        var request = URLRequest(url: url); request.httpMethod = "POST"; request.timeoutInterval = 8
        let done = DispatchSemaphore(value: 0); nonisolated(unsafe) var got: Data?
        URLSession(configuration: .ephemeral).dataTask(with: request) { data, _, _ in got = data; done.signal() }.resume()
        _ = done.wait(timeout: .now() + 9)
        let out = got.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if out.isEmpty { log("   가짜 서버가 답하지 않음: yut-\(command)") }
        return out
    }
    func number(_ d: [String: Any], _ key: String) -> Int { (d[key] as? NSNumber)?.intValue ?? -99 }
    func yutButton(_ title: String) -> XCUIElement {
        app.windows["아잉 윷놀이"].firstMatch.descendants(matching: .button).matching(NSPredicate(format: "label == %@ OR title == %@", title, title)).firstMatch
    }
    /// 말판(한 변 600) 위의 자리. 말판은 창 왼쪽에서 20, 아래 끝은 [나가기] 줄(높이 32)의 아래 끝과 같다. 누르는 곳은 발이 아니라 말 그림의 가운데다.
    func yutSpot(_ pos: Int) -> CGPoint? {
        let window = app.windows["아잉 윷놀이"].firstMatch.frame, leave = yutButton("나가기").frame
        guard window.width > 0, leave.width > 0 else { return nil }
        let unit = 600 / 1.16, span = 0.8 * unit, inset = 300 - 0.4 * unit, third = 1.0 / 3
        let place: (Double, Double)? = switch pos {
        case -1: (0.5, 0.83)
        case 5: (1, 0)
        case 22: (0.5, 0.5)
        case 99: (1, (606 - inset) / span)
        case 20: (1 - third / 2, third / 2)
        default: nil
        }
        guard let place else { return nil }
        return CGPoint(x: Double(window.minX) + 20 + inset + place.0 * span, y: Double(leave.midY) + 16 - 600 + inset + place.1 * span - 0.15 * unit * 232 / 229 * 0.40)
    }
    /// 가짜 서버의 판이 그렇게 될 때까지.
    func yutUntil(_ seconds: TimeInterval, _ ok: ([String: Any]) -> Bool) -> [String: Any]? {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { let now = yut("look"); if ok(now) { return now }; pause(0.4) }
        return nil
    }
    /// 내 자리를 비움으로 만들고 [돌아왔어요]가 뜰 때까지. `more` 는 이어서 일으킬 일.
    func yutAway(_ more: [String]) -> Bool {
        yut("away"); guard yutButton("돌아왔어요").waitForExistence(timeout: 12) else { log("   [돌아왔어요]가 안 뜬다"); return false }
        more.forEach { yut($0) }; return true
    }
    func yutOnline() {
        login()
        step("윷놀이 · 상대와 두는 판이 열림") { yut("new"); return openGame("아잉 윷놀이") && yutButton("윷 던지기").waitForExistence(timeout: 15) }
        step("윷놀이 ① 동시에 누른 [돌아왔어요] — 서버가 '지금은 못 했음'이라 해도 한 번 더 보내 풀림") {
            guard yutAway(["stale"]) else { return false }
            let early = yut("look"); yutButton("돌아왔어요").click(); pause(4); let late = yut("look"); log("   \(late)")
            return number(late, "stale_backs") == number(early, "stale_backs") + 1 && number(late, "backs") == number(early, "backs") + 1 && number(late, "away") == 0 && !yutButton("돌아왔어요").exists
        }
        yut("clear"); yutRecover()
        step("윷놀이 ② 답이 늦는 [윷 던지기]와 겹친 [돌아왔어요] — 던진 것이 버려지지 않음") {
            guard yutAway(["stale", "throwslow"]) else { return false }
            let early = yut("look"); let back = yutButton("돌아왔어요").frame
            yutButton("윷 던지기").click(); clickAt(back.midX, back.midY); pause(6); let late = yut("look"); log("   \(late)")
            return number(late, "stale_backs") == number(early, "stale_backs") + 1 && number(late, "dropped") == 0 && number(late, "throws") == number(early, "throws") + 1 && number(late, "away") == 0
        }
        yut("clear"); yutRecover()
        step("윷놀이 ③ [돌아왔어요]의 답을 기다리는 사이 [나가기] — 나간 사람을 되돌리지 않음") {
            guard yutAway(["stale", "backslow", "leaveslow"]) else { return false }
            let leave = yutButton("나가기").frame
            yutButton("돌아왔어요").click(); clickAt(leave.midX, leave.midY); pause(8); let late = yut("look"); log("   \(late)")
            return number(late, "leaves") == 1 && number(late, "backs_after_leave") == 0 && number(late, "away") == 1
        }
        // 나온 판이 저절로 다시 열리나(고치기로 한 고장) — 이 걸음은 가리기만 한다. 고침이 들어오면 '로비에 머무름 + 돌아가는 단추'로 바꾼다.
        pause(6); log("   나온 판이 저절로 다시 열림: \(yutButton("윷 던지기").exists)"); snap("윷놀이 나간 뒤 6초")
        step("윷놀이 · 나간 판으로 돌아가 [돌아왔어요] — 비움이 풀림") {
            yut("clear"); if !yutButton("돌아왔어요").waitForExistence(timeout: 12) { _ = openGame("아잉 윷놀이") }
            guard yutButton("돌아왔어요").waitForExistence(timeout: 12) else { return false }
            yutButton("돌아왔어요").click(); return yutUntil(6) { number($0, "away") == 0 } != nil
        }
        step("윷놀이 · 말을 누르고 갈 자리를 눌러 끝까지 — 이김") {
            var clicks = 0, stuck = 0
            while clicks < 90, stuck < 8 {
                let now = yut("look"); if number(now, "winner") >= 0 { break }
                guard number(now, "turn") == 0 else { pause(1); continue }
                let seq = number(now, "seq")
                if now["phase"] as? String == "throw" {
                    guard until(12, { yutButton("윷 던지기").isEnabled }) else { stuck += 1; continue }
                    yutButton("윷 던지기").click(); clicks += 1
                } else {
                    pause(3.2)   // 던진 윷이 걷힌 뒤 · 말이 다 움직인 뒤에만 눌린다
                    guard let from = yutSpot(number(now, "from")), let to = yutSpot(number(now, "to")) else { log("   모르는 자리 \(now)"); return false }
                    if number(now, "sources") > 1 { clickAt(from.x, from.y); clicks += 1 }
                    clickAt(to.x, to.y); clicks += 1
                }
                if yutUntil(5, { number($0, "seq") != seq }) == nil { stuck += 1; log("   안 먹음 \(now)"); snap("윷놀이 안 먹은 누름") }
            }
            let end = yut("look"); log("   누름 \(clicks) · 안 먹은 것 \(stuck) · \(end)")
            return number(end, "winner") == 0 && number(end, "out") == 4 && stuck == 0 && sees("이겼어요", 15)
        }
        step("윷놀이 · 결과에서 처음으로") { yut("off"); yutButton("처음으로").click(); return yutButton("컴퓨터와 1:1, 루비·전적 없이 연습").waitForExistence(timeout: 10) }
    }
    /// 앞 걸음이 안 됐어도(고침을 뺀 앱) 다음 걸음은 비움이 풀린 판에서 시작한다.
    func yutRecover() {
        for _ in 0..<3 where number(yut("look"), "away") == 1 { let b = yutButton("돌아왔어요"); if b.exists { b.click() }; pause(2.5) }
        _ = until(8) { !yutButton("돌아왔어요").exists }
    }

    func until(_ seconds: TimeInterval, _ ok: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        repeat { if ok() { return true }; pause(0.4) } while Date() < end
        return false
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
