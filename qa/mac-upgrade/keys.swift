// 진짜 키보드 신호(시험 도구). 사용: keys <글쇠 번호,번호,…>   36 = ↩ · 48 = ⇥ · 53 = Esc · c9 = ⌘V · h36 = 누른 채 1.8초 · w = 1.2초 쉬기 · m700x315 = 그 자리를 마우스로 누르기. 사람이 치는 빠르기로 하나씩 보낸다
import CoreGraphics
import Foundation
let source = CGEventSource(stateID: .hidSystemState)
for word in CommandLine.arguments[1].split(separator: ",") {
    if word.hasPrefix("m") {
        let at = word.dropFirst().split(separator: "x").compactMap { Double($0) }; guard at.count == 2 else { continue }
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: CGPoint(x: at[0], y: at[1]), mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80_000) }
        continue
    }
    if word == "w" { usleep(1_200_000); continue }   // 쉬기
    guard let code = CGKeyCode(word.drop { "ch".contains($0) }) else { continue }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down); if word.hasPrefix("c") { e?.flags = .maskCommand }; e?.post(tap: .cghidEventTap); usleep(down && word.hasPrefix("h") ? 1_800_000 : 35_000) }
    usleep(40_000)
}
print("보낼 수 있나", CGPreflightPostEventAccess(), CommandLine.arguments[1])
