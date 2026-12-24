// 칸 두 개뿐인 빈 앱(견주기용). 메뉴 막대 창 하나. 켜 둔 채 설정값 fix 를 바꾸면 화면을 새로 만든다. 글쇠가 어디까지 왔고 무엇이 보냈는지 한 줄씩 적는다.
// fix: none · default(기본 단추) · late(칸에 글이 들어올 때마다 새로 거는 글쇠 듣기) · hook(앱이 사건을 나누기 전에 듣기) · all(셋 다) · newpw · named
import AppKit
import Combine
import SwiftUI
let store = UserDefaults.standard, path = store.string(forKey: "log") ?? "/tmp/bare.jsonl", born = Date()
func write(_ d: [String: Any]) {
    var d = d; d["at"] = (Date().timeIntervalSince(born) * 100).rounded() / 100
    guard let h = FileHandle(forWritingAtPath: path), let j = try? JSONSerialization.data(withJSONObject: d, options: [.withoutEscapingSlashes, .sortedKeys]) else { return }
    h.seekToEndOfFile(); h.write(j + Data("\n".utf8))
}
@MainActor func send(_ from: String) {   // 빈 칸이거나 도는 중이면 안 보낸다. 답은 1.5초 뒤에 온 것으로 친다
    guard Keys.length > 0, !Keys.busy else { return write(["안 보냄": from]) }
    Keys.sent += 1; Keys.busy = true; write(["path": "/auth/v1/token", "from": from]); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Keys.busy = false }
}
@MainActor enum Keys {
    static var sent = 0, picking = false, late: Any?, done: TimeInterval = -1
    static var fix: String { store.string(forKey: "fix") ?? "none" }
    static func start() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in MainActor.assumeIsolated { saw(e, "처음 듣기", acts: false) }; return e }
        let a = class_getInstanceMethod(NSApplication.self, #selector(NSApplication.sendEvent(_:)))!, b = class_getInstanceMethod(NSApplication.self, #selector(NSApplication.qa_sendEvent(_:)))!
        method_exchangeImplementations(a, b)
    }
    static func relisten() {
        if let late { NSEvent.removeMonitor(late) }
        late = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in MainActor.assumeIsolated { saw(e, "새 듣기", acts: ["late", "all"].contains(fix)) }; return e }
    }
    /// ↩ 가 왔다는 것을 적고, 고치는 갈래면 0.2초 안에 보내기가 안 불렸을 때 대신 보낸다. ↑↓ 로 고르는 중이면 그대로 둔다. 같은 사건은 한 번만.
    static func saw(_ e: NSEvent, _ who: String, acts: Bool) {
        let enter = e.keyCode == 36 || e.keyCode == 76; if enter { came = Date() }
        if e.keyCode == 125 || e.keyCode == 126 { picking = true } else if !enter { picking = false }
        write(["key": Int(e.keyCode), "who": who, "active": NSApp.isActive, "first": NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)) } ?? "없음", "keyWindow": NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "없음"])
        guard enter, acts, !picking, done != e.timestamp else { return }
        done = e.timestamp; let before = sent
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { if sent == before { send(who) } }
    }
    static var windows = "", held = false, came = Date.distantPast, typing = false, length = 0, busy = false
    /// 창에 딸린 창 가운데 켜진 것(공개된 값만 본다).
    static var drop: NSWindow? { panel?.childWindows?.first { $0.isVisible && $0.isKeyWindow } }
    /// ↩ 와 숫자판 ↩ 두 글쇠가 눌려 있는지만 기계에 묻는다(읽기만). 비밀번호 칸을 쓰고 이 창이 켜져 있을 때만 묻는다.
    static func watchReturn() {
        guard typing, let panel, panel.isKeyWindow else { held = false; return }
        let down = [36, 76].contains { CGEventSource.keyState(.hidSystemState, key: $0) }
        guard down != held else { return }
        held = down; write(["key": down ? "↩ 눌림" : "↩ 뗌", "상자": drop != nil, "허락": CGPreflightListenEventAccess()])
        guard down, fix == "poll", length > 0, !busy else { return }
        let at = Date(), had = drop, before = length
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard came < at.addingTimeInterval(-0.1), typing, panel.isKeyWindow, length == before, had == nil || drop === had else { return write(["poll": "안 보냄"]) }
            send("poll")
        }
    }
    static func watchWindows() {   // 창 · 글쇠를 받는 창이 바뀔 때마다 적는다
        let now = NSApp.windows.filter(\.isVisible).map { "\(type(of: $0))\($0.isKeyWindow ? "*" : "")[\($0.childWindows?.count ?? 0)]" }.joined(separator: " ")
        if now != windows {
            windows = now; write(["창": now, "앱의 글쇠 창": NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "없음", "앞에 있는 앱": NSWorkspace.shared.frontmostApplication?.localizedName ?? "없음"])
            if let box, !told { told = true; write(["상자": sequence(first: type(of: box) as AnyClass, next: { class_getSuperclass($0) }).map { NSStringFromClass($0) }.joined(separator: " < "), "누름만 받는 판": box.styleMask.contains(.nonactivatingPanel), "글쇠를 받을 수 있음": box.canBecomeKey, "켜진 창": box.isKeyWindow, "딸린 창": (panel?.childWindows ?? []).map { "\(type(of: $0))\($0.isKeyWindow)" }.joined(separator: " ")]) }
        }
        if box == nil { back = false } else if fix == "live", !back { back = true; take("makekey") }   // 상자가 뜰 때마다 한 번만 되찾는다
        let step = store.string(forKey: "step") ?? ""; if step != last { last = step; take(step) }
    }
    static var told = false, back = false, last = ""
    static var panel: NSWindow? { NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).hasPrefix("MenuBarExtraWindow") } }
    static var box: NSWindow? { panel?.childWindows?.first { $0.isVisible && String(describing: type(of: $0)) == "SPRoundedWindow" } }
    /// 글쇠를 앱 창으로 되찾는 길: makekey(글쇠 창만) · order(앱을 켜고 앞으로) · focus(칸을 놓았다 다시 잡기) · hide(상자를 내린다 — 마지막 수단)
    static func take(_ how: String) {
        guard let panel, !how.isEmpty else { return }
        switch how {
        case "listen": relisten()
        case "makekey": panel.makeKey()
        case "order": NSApp.activate(ignoringOtherApps: true); panel.makeKeyAndOrderFront(nil)
        case "focus": let r = (panel.firstResponder as? NSText)?.delegate as? NSView; panel.makeFirstResponder(nil); panel.makeFirstResponder(r)
        case "hide": if let box { panel.removeChildWindow(box); box.orderOut(nil); panel.makeKey() }
        default: return
        }
        write(["되찾기": how, "상자": box != nil, "창": panel.isKeyWindow])
    }
}
extension NSApplication {
    @objc func qa_sendEvent(_ e: NSEvent) {
        if e.type == .keyDown { MainActor.assumeIsolated { Keys.saw(e, "나누기 전", acts: ["hook", "all"].contains(Keys.fix)) } }
        qa_sendEvent(e)
    }
}
struct Fields: View {
    let fix: String
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Int?
    var body: some View {
        VStack {
            TextField("이메일", text: $email).focused($focus, equals: 1).onSubmit { focus = 2 }.textContentType(fix == "named" ? .username : nil)
            SecureField("비밀번호", text: $password).focused($focus, equals: 2).onSubmit { send("submit") }
                .textContentType(fix == "newpw" ? .newPassword : fix == "named" ? .password : nil)
            if fix == "default" || fix == "all" { Button("로그인") { send("button") }.keyboardShortcut(.defaultAction) } else { Button("로그인") { send("button") } }
        }.textFieldStyle(.plain).padding(20).frame(width: 300)
            .onChange(of: focus) { _, new in Keys.typing = new == 2 }
            .onChange(of: password) { _, new in Keys.length = new.count; write(["글자 수": new.count]); Keys.relisten() }
    }
}
struct Root: View {
    @State private var fix = Keys.fix
    let tick = Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()
    var body: some View { Fields(fix: fix).id(fix).onReceive(tick) { _ in Keys.watchReturn(); Keys.watchWindows(); if fix != Keys.fix { fix = Keys.fix } } }
}
@main struct MenuApp: App {
    init() { Keys.start() }
    var body: some Scene { MenuBarExtra("빈 앱") { Root() }.menuBarExtraStyle(.window) }
}
