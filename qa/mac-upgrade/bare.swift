// 칸 두 개뿐인 빈 앱(견주기용). 메뉴 막대 창 하나. 켜 둔 채 설정값 fix 를 바꾸면 화면을 새로 만든다. 무엇이 불렸는지 한 줄씩 적는다.
import AppKit
import Combine
import SwiftUI
let store = UserDefaults.standard, path = store.string(forKey: "log") ?? "/tmp/bare.jsonl"
func write(_ d: [String: Any]) {
    guard let h = FileHandle(forWritingAtPath: path), let j = try? JSONSerialization.data(withJSONObject: d, options: [.withoutEscapingSlashes, .sortedKeys]) else { return }
    h.seekToEndOfFile(); h.write(j + Data("\n".utf8))
}
@MainActor func send(_ from: String) { Keys.sent += 1; write(["path": "/auth/v1/token", "from": from]) }
/// 이 앱에 온 글쇠를 적는다. fix = watch · both 면 ↩ 뒤 0.2초 안에 보내기가 안 불렸을 때 대신 보낸다(↑↓ 로 고르는 중이면 그대로 둔다).
@MainActor enum Keys {
    static var sent = 0, picking = false
    static func start() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            MainActor.assumeIsolated {
                let before = sent, enter = e.keyCode == 36 || e.keyCode == 76
                if e.keyCode == 125 || e.keyCode == 126 { picking = true } else if !enter { picking = false }
                guard enter || picking else { return }
                let editor = NSApp.keyWindow?.firstResponder as? NSTextView
                write(["key": Int(e.keyCode), "first": NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)) } ?? "없음", "keyWindow": NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "없음", "windows": NSApp.windows.filter(\.isVisible).map { "\(type(of: $0))" }, "marked": editor?.hasMarkedText() ?? false])
                guard enter, !picking, ["watch", "both"].contains(store.string(forKey: "fix") ?? "") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { if sent == before { send("watch") } }
            }
            return e
        }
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
            if fix == "default" || fix == "both" { Button("로그인") { send("button") }.keyboardShortcut(.defaultAction) } else { Button("로그인") { send("button") } }
        }.textFieldStyle(.plain).padding(20).frame(width: 300)
    }
}
struct Root: View {
    @State private var fix = store.string(forKey: "fix") ?? "none"
    let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    var body: some View { Fields(fix: fix).id(fix).onReceive(tick) { _ in fix = store.string(forKey: "fix") ?? "none" } }
}
@main struct MenuApp: App {
    init() { Keys.start() }
    var body: some Scene { MenuBarExtra("빈 앱") { Root() }.menuBarExtraStyle(.window) }
}
