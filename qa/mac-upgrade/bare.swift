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
    Keys.sent += 1; Keys.busy = true; write(["path": "/auth/v1/token", "from": from]); DispatchQueue.main.asyncAfter(deadline: .now() + (Keys.lag.isEmpty ? 1.5 : 0.05)) { Keys.busy = false }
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
        let enter = e.keyCode == 36 || e.keyCode == 76
        if e.keyCode == 125 || e.keyCode == 126 { picking = true } else if !enter { picking = false }
        write(["key": Int(e.keyCode), "⌘": e.modifierFlags.contains(.command), "who": who, "active": NSApp.isActive, "first": NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)) } ?? "없음", "keyWindow": NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "없음"])
        guard enter, acts, !picking, done != e.timestamp else { return }
        done = e.timestamp; let before = sent
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { if sent == before { send(who) } }
    }
    static var windows = "", length = 0, busy = false
    /// 창에 딸린 창 가운데 켜진 것(공개된 값만 본다).
    static var drop: NSWindow? { panel?.childWindows?.first { $0.isVisible && $0.isKeyWindow } }
    /// own 갈래: 비밀번호 칸을 쓰는 동안에만 이 앱의 이 창에 온 ↩(숫자판 포함)를 보고, 0.3초 안에 보내기가 안 불렸으면 부른다. 사건은 그대로 흘려보낸다.
    static var ear: Any? { didSet { if (ear == nil) != (oldValue == nil) { write(["글쇠 듣기": ear != nil]) } } }
    /// 한 번 누름에 한 번만: 누름을 이미 썼으면 2초 안에 뒤따라온 같은 부름은 버린다. lag: late = 보통 길이 0.6초 늦게 옴 · stall = 누른 순간 화면이 0.8초 멈춤(둘 다 답은 바로 온 것으로 쳐서 '도는 중' 막음이 가리지 않게)
    static var lag: String { store.string(forKey: "lag") ?? "" }
    static var pressed = Date.distantPast, used = false
    static func take(once from: String) {
        if ["own", "poll"].contains(fix), used, Date().timeIntervalSince(pressed) < 2 { return write(["안 보냄": from + " · 이미 씀"]) }
        used = true; send(from)
    }
    static func submitted() { if lag == "late" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { take(once: "submit") } } else { take(once: "submit") } }
    static func listen(_ on: Bool) {
        focused = on
        if let ear { NSEvent.removeMonitor(ear) }; ear = nil
        guard on, fix == "own" else { return }
        ear = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in MainActor.assumeIsolated { own(e) }; return e }
    }
    static func own(_ e: NSEvent) {
        guard e.keyCode == 36 || e.keyCode == 76, !e.isARepeat, e.modifierFlags.isDisjoint(with: [.command, .control, .option]), let panel else { return }
        let ours = e.window == nil || e.window === panel || e.window?.parent === panel   // 이 창이나 이 창에 딸린 창
        write(["own": "옴", "온 창": e.window.map { String(describing: type(of: $0)) } ?? "없음", "우리 것": ours, "켜짐": panel.isKeyWindow, "도는 중": busy])
        guard ours, panel.isKeyWindow, length > 0, !busy else { return }
        enter("own")
    }
    static var focused = false, wasDown = false
    /// poll 갈래: 비밀번호 칸을 쓰는 동안에만 ↩ 두 글쇠가 눌렸는지만 본다.
    static func poll() {
        guard fix == "poll", focused, NSApp.isActive, panel?.isKeyWindow == true else { wasDown = true; return }
        let seen = [CGEventSourceStateID.hidSystemState, .combinedSessionState].map { from in [CGKeyCode(36), 76].contains { CGEventSource.keyState(from, key: $0) } }, down = seen.contains(true)
        defer { wasDown = down }
        guard down, !wasDown, CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate]) else { return }
        write(["own": "눌림", "길": seen, "도는 중": busy]); if length > 0, !busy { enter("poll") }
    }
    /// quiet 갈래: 칸이 비었을 때만 맥이 채워 주기를 권하게 한다(애플이 공개한 칸 설정).
    static func quiet() {
        guard ["quiet", "seal"].contains(fix), let field = (panel?.firstResponder as? NSTextView)?.delegate as? NSTextField else { return }
        let was = field.isAutomaticTextCompletionEnabled; suggest(field, length == 0)
        if fix == "seal", was, length > 0 { refocus(); write(["own": "다시 잡기", "글자": length]) }
    }
    static func suggest(_ field: NSTextField, _ want: Bool) {
        if field.isAutomaticTextCompletionEnabled != want { field.isAutomaticTextCompletionEnabled = want; write(["own": "권하기", "켬": want]) }
    }
    /// 비밀번호 칸을 놓았다 다시 잡는다. 커서는 글 끝에 둔다.
    static func refocus() {
        guard let panel, let field = (panel.firstResponder as? NSTextView)?.delegate as? NSTextField else { return }
        panel.makeFirstResponder(nil); panel.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(location: length, length: 0)
    }
    static func secret(_ v: NSView?) -> NSTextField? { (v as? NSSecureTextField) ?? v?.subviews.lazy.compactMap { secret($0) }.first }
    static var since: Date?
    /// off 갈래: 비밀번호 칸은 늘 권하지 않게. lazy 갈래: 잡은 뒤 1초 동안 비어 있을 때만 권하게 켜고 다시 잡는다.
    static func calm() {
        guard fix == "off" || fix == "lazy", let field = secret(panel?.contentView) else { return }
        guard fix == "lazy", (panel?.firstResponder as? NSTextView)?.delegate === field, length == 0 else { since = nil; return suggest(field, false) }
        let from = since ?? Date(); since = from
        if Date().timeIntervalSince(from) < 1 { suggest(field, false) } else if !field.isAutomaticTextCompletionEnabled { suggest(field, true); refocus() }
    }
    static var turn = 0
    /// sweep 갈래: 비밀번호 칸에 글자가 있는데 권하는 상자가 떠 있으면 치운다(글쇠는 읽지 않는다). 창 종류 이름은 안 쓴다 — 스스로 글쇠를 못 받는다면서 켜진 딸린 창만. 0.1초마다.
    static func sweep() {
        turn += 1; guard fix == "sweep", turn % 5 == 0, focused, length > 0, let panel, let up = drop, !up.canBecomeKey else { return }
        panel.removeChildWindow(up); up.orderOut(nil); panel.makeKey()
        let e = (panel.firstResponder as? NSTextView)?.selectedRange()
        write(["own": "상자 치움", "글자": length, "커서": e?.location ?? -1, "고른 글자": e?.length ?? -1, "창": panel.isKeyWindow])
    }
    static func enter(_ from: String) {
        guard let panel else { return }
        pressed = Date(); used = false; if lag == "stall" { Thread.sleep(forTimeInterval: 0.8) }
        let had = drop, before = length, mine = pressed
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard !used, pressed == mine, focused, panel.isKeyWindow, length == before, had == nil || drop === had else { return write(["안 보냄": from]) }
            take(once: from)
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
        case "offfocus": if let f = (panel.firstResponder as? NSTextView)?.delegate as? NSTextField { suggest(f, false); refocus() }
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
            SecureField("비밀번호", text: $password).focused($focus, equals: 2).onSubmit { Keys.submitted() }
                .textContentType(fix == "newpw" || (fix == "kind" && !password.isEmpty) ? .newPassword : fix == "named" ? .password : nil)
            if fix == "default" || fix == "all" { Button("로그인") { send("button") }.keyboardShortcut(.defaultAction) } else { Button("로그인") { send("button") } }
        }.textFieldStyle(.plain).padding(20).frame(width: 300)
            .onChange(of: focus) { _, new in Keys.listen(new == 2) }.onDisappear { Keys.listen(false) }
            .onChange(of: password) { _, new in Keys.length = new.count; Keys.quiet(); write(["글자 수": new.count]); Keys.relisten() }
    }
}
struct Root: View {
    @State private var fix = Keys.fix
    let tick = Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()
    var body: some View { Fields(fix: fix).id(fix).onReceive(tick) { _ in Keys.poll(); Keys.calm(); Keys.sweep(); Keys.watchWindows(); if fix != Keys.fix { fix = Keys.fix } } }
}
@main struct MenuApp: App {
    init() { Keys.start() }
    var body: some Scene { MenuBarExtra("빈 앱") { Root() }.menuBarExtraStyle(.window) }
}
