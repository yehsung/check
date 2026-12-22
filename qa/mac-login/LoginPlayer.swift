// 맥 구글 로그인 창 열기 → 닫기 / 마치기 — **GitHub 클라우드 맥에서만** 쓴다(진짜 커서를 잡는다. 대표 맥에서 돌리지 않는다).
//   loginplayer --app <aing-check.app> --mode close|finish --rounds 5 --server-log <기록> --out <폴더>
// 한 회: 앱을 새로 켬 → 첫 실행 팝오버의 [구글로 계속하기]를 진짜 마우스로 누름 → 시스템 로그인 창이 뜸
//   → close: 창의 닫기 단추를 누름 / finish: 가짜 서버가 앱으로 돌려보냄 → 6초 뒤 앱이 살아 있는지 · 어떻게 죽었는지 적음.
// 결과는 <폴더>/rounds.jsonl. 창이 안 떴거나 단추를 못 찾은 회는 valid=false — '안 꺼짐'으로 세지 않는다.
import AppKit
import ApplicationServices
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func option(_ name: String) -> String {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { fatalError("\(name) 없음") }
    return args[i + 1]
}
let appPath = option("--app"), mode = option("--mode"), out = option("--out"), serverLog = option("--server-log")
let rounds = Int(option("--rounds"))!

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}
func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] { attribute(element, name) as? [AXUIElement] ?? [] }
func find(_ element: AXUIElement, depth: Int = 0, _ matches: (AXUIElement) -> Bool) -> AXUIElement? {
    if matches(element) { return element }
    guard depth < 30 else { return nil }
    for child in elements(element, kAXChildrenAttribute) {
        if let hit = find(child, depth: depth + 1, matches) { return hit }
    }
    return nil
}
func center(_ element: AXUIElement) -> CGPoint? {
    guard let p = attribute(element, kAXPositionAttribute), let s = attribute(element, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return CGPoint(x: point.x + size.width / 2, y: point.y + size.height / 2)
}
func click(_ p: CGPoint) {
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(60_000)
    }
}
func wait<T>(_ seconds: Double, _ body: () -> T?) -> T? {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if let value = body() { return value }; usleep(250_000) }
    return nil
}
func shot(_ name: String) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "\(out)/\(name).png"]
    try? task.run(); task.waitUntilExit()
}
let buttonTitle = "구글로 계속하기"
func names(_ element: AXUIElement) -> [String] {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attribute(element, $0) as? String }
}
/// 앱의 창 · 메뉴 막대 창에서 단추를 찾는다. 글자 칸이 잡히면 그 자리를 누르면 된다(단추 안의 글자).
func googleButton(_ pid: pid_t) -> AXUIElement? {
    let app = AXUIElementCreateApplication(pid)
    for root in elements(app, kAXWindowsAttribute) + elements(app, kAXChildrenAttribute) {
        if let hit = find(root, { names($0).contains { $0.contains(buttonTitle) } }) { return hit }
    }
    return nil
}
func dump(_ element: AXUIElement, depth: Int = 0) -> String {
    guard depth < 14 else { return "" }
    let role = attribute(element, kAXRoleAttribute) as? String ?? "?"
    return String(repeating: "  ", count: depth) + role + " " + names(element).joined(separator: " | ").prefix(120) + "\n"
        + elements(element, kAXChildrenAttribute).map { dump($0, depth: depth + 1) }.joined()
}
struct ScreenWindow { let id: Int, pid: pid_t, owner: String, bounds: CGRect }
/// 지금 화면의 보통 창들(메뉴 막대 · 독 같은 층은 뺀다).
func screenWindows() -> [ScreenWindow] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard (w[kCGWindowLayer as String] as? Int) == 0, let id = w[kCGWindowNumber as String] as? Int,
              let pid = w[kCGWindowOwnerPID as String] as? Int, let b = w[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: b), bounds.width > 200, bounds.height > 200 else { return nil }
        return ScreenWindow(id: id, pid: pid_t(pid), owner: w[kCGWindowOwnerName as String] as? String ?? "?", bounds: bounds)
    }
}
func isOnScreen(_ id: Int) -> Bool { screenWindows().contains { $0.id == id } }
/// 그 창의 닫기 단추(왼쪽 위 빨간 단추) 자리.
func closeButton(of target: ScreenWindow) -> CGPoint? {
    for window in elements(AXUIElementCreateApplication(target.pid), kAXWindowsAttribute) {
        guard let c = center(window), abs(c.x - target.bounds.midX) < 4, abs(c.y - target.bounds.midY) < 4,
              let close = attribute(window, kAXCloseButtonAttribute) else { continue }
        return center(close as! AXUIElement)
    }
    return nil
}
func commandW() {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: 13, keyDown: down)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
        usleep(60_000)
    }
}
func serverCount(_ path: String) -> Int {
    ((try? String(contentsOfFile: serverLog, encoding: .utf8)) ?? "").components(separatedBy: "\"\(path)\"").count - 1
}

try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
FileManager.default.createFile(atPath: out + "/rounds.jsonl", contents: nil)
let journal = FileHandle(forWritingAtPath: out + "/rounds.jsonl")!
var crashed = 0, survived = 0, invalid = 0

for round in 1...rounds {
    let reset = Process()
    reset.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    reset.arguments = ["delete", "kingcheck", "check.firstRun.popoverShown"]
    reset.standardError = FileHandle.nullDevice
    try? reset.run(); reset.waitUntilExit()

    let app = Process()
    app.executableURL = URL(fileURLWithPath: appPath + "/Contents/MacOS/check")
    app.standardOutput = FileHandle.nullDevice
    app.standardError = FileHandle(forWritingAtPath: "/dev/null")
    try! app.run()
    var line: [String: Any] = ["round": round, "mode": mode]
    let authorizeBefore = serverCount("/auth/v1/authorize"), tokenBefore = serverCount("/auth/v1/token")

    let button = wait(30) { googleButton(app.processIdentifier) }
    line["button"] = button != nil
    if button == nil { try? dump(AXUIElementCreateApplication(app.processIdentifier)).write(toFile: "\(out)/\(round)-ax.txt", atomically: true, encoding: .utf8) }
    sleep(1)
    shot("\(round)-1-login-card")
    let known = Set(screenWindows().map(\.id))
    func loginWindow() -> ScreenWindow? { screenWindows().first { !known.contains($0.id) && $0.pid != app.processIdentifier } }
    func opened() -> Bool { mode == "close" ? loginWindow() != nil : serverCount("/auth/v1/authorize") > authorizeBefore }
    if let p = button.flatMap(center) { click(p) }
    let didOpen = button != nil && wait(20, { opened() || !app.isRunning ? true : nil }) != nil && opened()
    line["windowOpened"] = didOpen
    if mode == "close", let window = loginWindow() {
        line["windowOwner"] = window.owner
        sleep(3)
        shot("\(round)-2-login-window")
        line["aliveBeforeClose"] = app.isRunning
        if let p = closeButton(of: window) { click(p); line["closedBy"] = "빨간 단추" } else { commandW(); line["closedBy"] = "Cmd+W" }
        line["windowGone"] = wait(6) { isOnScreen(window.id) ? nil : true } ?? false
    }
    sleep(6)
    shot("\(round)-3-after")
    line["tokenAsked"] = serverCount("/auth/v1/token") > tokenBefore   // finish 에서 앱이 콜백을 받아 다음 단계로 갔다는 증거
    let alive = app.isRunning
    line["alive"] = alive
    if !alive { line["signal"] = app.terminationReason == .uncaughtSignal ? Int(app.terminationStatus) : -1 }
    // 닫기: 창이 실제로 닫혔어야 센다. 마치기: 살아 있으면 다음 단계로 간 것까지 봐야 센다(콜백이 안 온 것과 가른다).
    let ended = mode == "close" ? (line["windowGone"] as? Bool == true && line["aliveBeforeClose"] as? Bool == true) : (line["tokenAsked"] as? Bool == true)
    let valid = didOpen && (ended || (mode == "finish" && !alive))
    line["valid"] = valid
    if !valid { invalid += 1 } else if alive { survived += 1 } else { crashed += 1 }
    let data = try! JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])
    journal.write(data + Data([0x0A])); print(String(decoding: data, as: UTF8.self))
    if alive { app.terminate(); app.waitUntilExit() }
    for browser in NSWorkspace.shared.runningApplications where browser.bundleIdentifier == "com.apple.Safari" { browser.terminate() }
    sleep(2)
}
print("RESULT mode=\(mode) crashed=\(crashed) survived=\(survived) invalid=\(invalid)")
