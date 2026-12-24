// 칸 두 개뿐인 빈 앱(견주기용). BARE=menu 면 메뉴 막대 창, window 면 보통 창. 로그인 칸에서 보내기가 불리면 기록 파일에 한 줄을 적는다.
import AppKit
import SwiftUI
let path = UserDefaults.standard.string(forKey: "log") ?? "/tmp/bare.jsonl"
func note() { if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write("{\"path\": \"/auth/v1/token\", \"from\": \"bare\"}\n".data(using: .utf8)!) } }
struct Fields: View {
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        VStack { TextField("이메일", text: $email).onSubmit {}; SecureField("비밀번호", text: $password).onSubmit { note() }; Button("로그인") { note() } }
            .padding(20).frame(width: 300)
    }
}
struct MenuApp: App { var body: some Scene { MenuBarExtra("빈 앱") { Fields() }.menuBarExtraStyle(.window) } }
struct WindowApp: App { var body: some Scene { WindowGroup { Fields() } } }
if UserDefaults.standard.string(forKey: "style") == "window" { WindowApp.main() } else { MenuApp.main() }
