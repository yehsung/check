// 진짜 키보드 신호(시험 도구). 사용: keys <글쇠 번호,번호,…>   36 = ↩ · 48 = ⇥ · 53 = Esc. 사람이 치는 빠르기로 하나씩 보낸다
import CoreGraphics
import Foundation
let source = CGEventSource(stateID: .hidSystemState)
for code in CommandLine.arguments[1].split(separator: ",").compactMap({ CGKeyCode($0) }) {
    for down in [true, false] { CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap); usleep(35_000) }
    usleep(40_000)
}
print("보낼 수 있나", CGPreflightPostEventAccess(), CommandLine.arguments[1])
