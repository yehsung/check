// 메뉴 막대부터 산타 보스전까지 — **GitHub 클라우드 맥에서만** 쓴다(진짜 커서를 잡는다. 대표 맥에서 돌리지 않는다).
//   work: 메뉴 막대 아이콘 → [근무 시작] → 팝오버 닫기 → 마우스를 멀리 둔 채 캐릭터의 근무 시간이 늘 보이나(화면을 찍는다 — 판정은 그림을 보고)
//   entryplayer --pid <앱 pid> --entry rail|shop|work --log <앱 기록 jsonl> --out <폴더>
// 앱은 `--check-play-probe santa --check-play-entry` 로 떠 있다(창을 스스로 열지 않는다).
//   rail: 메뉴 막대 아이콘 → 팝오버 오른쪽 줄 [산타]
//   shop: 메뉴 막대 아이콘 → [상점] → 산타 아잉이 칸 → [도전]
// 끝: 게임 창이 화면에 있고 · 앱 기록이 시작 화면(phase=ready)이고 · 팝오버는 닫혔다 → 0. 그다음 판은 macplayer santa 가 둔다.
// 단추는 손쉬운 사용으로 **자리만** 찾고, 누르기는 언제나 하드웨어와 같은 길의 마우스 이벤트(CGEvent)다(AXPress 를 쓰지 않는다).
import AppKit
import ApplicationServices
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func option(_ name: String) -> String {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { print("\(name) 없음"); exit(64) }
    return args[i + 1]
}
let pid = pid_t(option("--pid"))!, entry = option("--entry"), log = option("--log"), out = option("--out")
let app = AXUIElementCreateApplication(pid)
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
FileManager.default.createFile(atPath: out + "/entry.jsonl", contents: nil)
let journal = FileHandle(forWritingAtPath: out + "/entry.jsonl")!
let begun = Date()
var shots = 0

func write(_ object: [String: Any]) {
    var line = object
    line["t"] = (Date().timeIntervalSince(begun) * 100).rounded() / 100
    let data = try! JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])
    journal.write(data + Data([0x0A]))
    print(String(decoding: data, as: UTF8.self))
}
func shot(_ name: String) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", String(format: "%@/%02d-%@.png", out, shots, name)]
    shots += 1
    try? task.run()
    task.waitUntilExit()
}
func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}
func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] { attribute(element, name) as? [AXUIElement] ?? [] }
func names(_ element: AXUIElement) -> [String] {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attribute(element, $0) as? String }
}
func frame(_ element: AXUIElement) -> CGRect? {
    guard let p = attribute(element, kAXPositionAttribute), let s = attribute(element, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return size.width > 0 && size.height > 0 ? CGRect(origin: point, size: size) : nil
}
func find(_ element: AXUIElement, depth: Int = 0, _ matches: (AXUIElement) -> Bool) -> AXUIElement? {
    if matches(element) { return element }
    guard depth < 40 else { return nil }
    for child in elements(element, kAXChildrenAttribute) {
        if let hit = find(child, depth: depth + 1, matches) { return hit }
    }
    return nil
}
func dump(_ element: AXUIElement, depth: Int = 0) -> String {
    guard depth < 16 else { return "" }
    let role = attribute(element, kAXRoleAttribute) as? String ?? "?"
    return String(repeating: "  ", count: depth) + role + " " + names(element).joined(separator: " | ").prefix(120)
        + " " + (frame(element).map { "\($0)" } ?? "") + "\n"
        + elements(element, kAXChildrenAttribute).map { dump($0, depth: depth + 1) }.joined()
}
func wait<T>(_ seconds: Double, _ body: () -> T?) -> T? {
    let end = Date().addingTimeInterval(seconds)
    repeat { if let value = body() { return value }; usleep(150_000) } while Date() < end
    return nil
}
func click(_ p: CGPoint) {
    for (type, rest) in [(CGEventType.mouseMoved, 250_000), (.leftMouseDown, 70_000), (.leftMouseUp, 50_000)] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(useconds_t(rest))
    }
}
struct ScreenWindow { let layer: Int, bounds: CGRect }
func windows() -> [ScreenWindow] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard (w[kCGWindowOwnerPID as String] as? Int).map(pid_t.init) == pid, let layer = w[kCGWindowLayer as String] as? Int,
              let b = w[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: b),
              (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.01 else { return nil }
        return ScreenWindow(layer: layer, bounds: bounds)
    }
}
/// 팝오버(폭 414 · 메뉴 막대 층). 게임 창은 폭 960.
func popover() -> ScreenWindow? { windows().first { (400...450).contains($0.bounds.width) && $0.bounds.height > 300 } }
func gameWindow() -> ScreenWindow? { windows().first { abs($0.bounds.width - 960) < 4 && $0.bounds.height >= 540 } }
func lastState() -> String {
    guard let text = try? String(contentsOfFile: log, encoding: .utf8) else { return "" }
    for line in text.split(separator: "\n").suffix(30).reversed() {
        if let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let s = o["state"] as? String { return s }
    }
    return ""
}
func giveUp(_ why: String) -> Never {
    write(["event": "fail", "why": why, "state": lastState()])
    shot("fail")
    try? dump(app).write(toFile: out + "/ax.txt", atomically: true, encoding: .utf8)
    exit(1)
}
/// 이름에 `text` 가 든 칸을 팝오버 안에서 찾아 그 가운데를 진짜로 누른다.
func press(_ step: String, _ text: String, in area: CGRect) {
    guard let target = wait(10, { () -> CGRect? in
        for root in elements(app, kAXWindowsAttribute) + elements(app, kAXChildrenAttribute) {
            if let hit = find(root, { e in names(e).contains { $0.contains(text) } && (frame(e).map { area.contains(CGPoint(x: $0.midX, y: $0.midY)) } ?? false) }),
               let f = frame(hit) { return f }
        }
        return nil
    }) else { giveUp("\(step): '\(text)' 칸을 못 찾음") }
    let p = CGPoint(x: target.midX, y: target.midY)
    write(["event": "click", "step": step, "name": text, "at": [Int(p.x), Int(p.y)], "size": [Int(target.width), Int(target.height)]])
    click(p)
}

guard wait(30, { lastState().contains("phase=waiting") ? true : nil }) != nil else { giveUp("앱이 준비 안 됨") }
guard gameWindow() == nil else { giveUp("누르기 전에 게임 창이 이미 떠 있다") }

// 1) 메뉴 막대 아이콘
// 앱이 막 떴을 때는 다른 아이콘이 들고 나며 자리가 밀린다(12-23: 728 에서 재고 눌렀는데 아이콘은 768 로 가 있었다) — 1초 넘게 그대로일 때 누른다.
var spot = CGRect.null, still = Date()
guard let icon = wait(20, { () -> CGRect? in
    guard let bar = attribute(app, "AXExtrasMenuBar"),
          let now = elements(bar as! AXUIElement, kAXChildrenAttribute).compactMap(frame).first else { return nil }
    if now != spot { spot = now; still = Date(); return nil }
    return Date().timeIntervalSince(still) >= 1.2 ? now : nil
}) else { giveUp("메뉴 막대 아이콘을 못 찾았거나 자리가 안 멈춘다") }
write(["event": "click", "step": "메뉴 막대 아이콘", "at": [Int(icon.midX), Int(icon.midY)]])
click(CGPoint(x: icon.midX, y: icon.midY))
guard let open = wait(10, popover) else { giveUp("아이콘을 눌러도 팝오버가 안 떴다") }
sleep(1)
shot("popover")

// 2) 들어가는 길
let area = popover()?.bounds ?? open.bounds
switch entry {
case "rail":
    press("오른쪽 줄 [산타]", "산타 보스전 —", in: area)
case "shop":
    press("오른쪽 줄 [상점]", "상점 —", in: area)
    sleep(2)
    shot("shop")
    let shopArea = popover()?.bounds ?? area
    press("산타 아잉이 칸", "산타 아잉이 잠김", in: shopArea)
    sleep(1)
    shot("shop-picked")
    press("상점 [도전]", "산타 보스전 도전", in: popover()?.bounds ?? shopArea)
case "work":
    press("[근무 시작]", "근무 시작", in: area)
    sleep(2)
    shot("started")
    // 메뉴 막대 아이콘을 다시 눌러 팝오버를 닫고(바탕을 누르면 맥이 창을 다 치운다) 마우스를 왼쪽 빈 곳에 둔다 — 캐릭터 위가 아니다.
    click(CGPoint(x: icon.midX, y: icon.midY))
    guard wait(5, { popover() == nil ? true : nil }) != nil else { giveUp("아이콘을 다시 눌러도 팝오버가 안 닫혔다") }
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 60, y: 400), mouseButton: .left)?.post(tap: .cghidEventTap)
    for i in 1...3 {
        sleep(4)
        shot("working-\(i)")
        write(["event": "working", "n": i, "mouse": [60, 400], "windows": windows().map { [$0.layer, Int($0.bounds.minX), Int($0.bounds.minY), Int($0.bounds.width), Int($0.bounds.height)] }])
    }
    // 마우스를 캐릭터 창 위로 올렸다가 다시 뗀다 — 그대로 보여야 한다.
    if let body = windows().filter({ $0.bounds.width < 700 && $0.bounds.height > 60 }).max(by: { $0.bounds.maxY < $1.bounds.maxY }) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: body.bounds.midX, y: body.bounds.midY), mouseButton: .left)?.post(tap: .cghidEventTap)
        sleep(2)
        shot("over")
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 60, y: 400), mouseButton: .left)?.post(tap: .cghidEventTap)
        sleep(2)
        shot("away")
    } else { giveUp("캐릭터 창이 화면에 없다") }
    // 근무 종료까지 누른다.
    click(CGPoint(x: icon.midX, y: icon.midY))
    guard let again = wait(10, popover) else { giveUp("근무 중 팝오버가 안 떴다") }
    sleep(1)
    shot("popover-working")
    press("[근무 종료]", "근무 종료", in: again.bounds)
    sleep(3)
    shot("ended")
    write(["event": "end", "ok": true, "entry": entry])
    exit(0)
default:
    giveUp("모르는 길 \(entry)")
}

// 3) 게임 창이 떴나 · 시작 화면인가 · 팝오버는 닫혔나
guard let game = wait(10, gameWindow) else { giveUp("눌러도 게임 창이 안 떴다") }
// 첫 화면이 서기 전의 누름은 버려져야 한다 — 창이 뜨자마자 판 한가운데 클릭 · 스페이스.
let early = lastState()
if !early.contains("phase=ready") {
    click(CGPoint(x: game.bounds.midX, y: game.bounds.midY + 14))
    for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: down)?.post(tap: .cghidEventTap) }
    write(["event": "early-press", "before": early, "after": lastState()])
}
guard wait(20, { let s = lastState(); return s.contains("phase=ready") || s.contains("phase=play") ? true : nil }) != nil else { giveUp("게임 시작 화면이 안 떴다") }
let closed = wait(5) { popover() == nil ? true : nil } ?? false
sleep(1)
guard lastState().contains("phase=ready") else { giveUp("첫 화면이 서기 전의 누름이 판을 시작했다") }
shot("game")
write(["event": "end", "ok": closed, "entry": entry, "popoverClosed": closed,
       "game": [Int(game.bounds.minX), Int(game.bounds.minY), Int(game.bounds.width), Int(game.bounds.height)], "state": lastState()])
exit(closed ? 0 : 1)
