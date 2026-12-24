// 진짜 키보드 신호 하나(시험 도구). 사용: keys <글쇠 번호>   36 = ↩ · 48 = ⇥
import CoreGraphics
import Foundation
let source = CGEventSource(stateID: .hidSystemState)
for down in [true, false] { CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(CommandLine.arguments[1])!, keyDown: down)?.post(tap: .cghidEventTap); usleep(35_000) }
print("보낼 수 있나", CGPreflightPostEventAccess())
