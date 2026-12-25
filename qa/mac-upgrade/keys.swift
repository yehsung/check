// 진짜 키보드 신호(시험 도구). 사용: keys <글쇠 번호,번호,…>   36 = ↩ · 48 = ⇥ · 53 = Esc · c9 = ⌘V · h36 = 누른 채 1.8초(0.4초 뒤부터 되풀이 신호) · 숫자 앞 s = 0.25초 쉬고 · w = 1.2초 쉬기 · m700x315 = 그 자리를 마우스로 누르기. 사람이 치는 빠르기로 하나씩 보낸다
import CoreGraphics
import Foundation
let source = CGEventSource(stateID: .hidSystemState)
func hold(_ down: Bool) {
    let e = CGEvent(keyboardEventSource: source, virtualKey: 55, keyDown: down); e?.type = .flagsChanged; e?.flags = down ? .maskCommand : []
    e?.post(tap: .cghidEventTap); usleep(35_000)
}
for word in CommandLine.arguments[1].split(separator: ",") {
    if word.hasPrefix("m") {
        let at = word.dropFirst().split(separator: "x").compactMap { Double($0) }; guard at.count == 2 else { continue }
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: CGPoint(x: at[0], y: at[1]), mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80_000) }
        continue
    }
    if word == "w" { usleep(1_200_000); continue }   // 쉬기
    guard let code = CGKeyCode(word.drop { "chs".contains($0) }) else { continue }
    let command = word.hasPrefix("c")
    if word.hasPrefix("s") { usleep(250_000) }
    if command { hold(true) }   // ⌘ 는 사람처럼 따로 누르고 따로 뗀다
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
        if command { e?.flags.insert(.maskCommand) } else { e?.flags.remove(.maskCommand) }
        e?.post(tap: .cghidEventTap); usleep(down && word.hasPrefix("h") ? 400_000 : 35_000)
        if down, word.hasPrefix("h") {   // 진짜 키보드처럼 누르고 있는 동안 되풀이 신호를 보낸다
            for _ in 0..<14 { let r = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true); r?.flags.remove(.maskCommand); r?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); r?.post(tap: .cghidEventTap); usleep(100_000) }
        }
    }
    if command { hold(false) }
    usleep(40_000)
}
print("보낼 수 있나", CGPreflightPostEventAccess(), CommandLine.arguments[1], "남은 ⌘", CGEventSource.flagsState(.hidSystemState).contains(.maskCommand))
