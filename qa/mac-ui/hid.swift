// 진짜 휠 · 키보드 신호(시험 도구). 사용: hid wheel <x> <y> <눈금> | hid keys <글쇠들>(_ = 빈칸 · + = ↩) | hid toggle(⌃Space)
import CoreGraphics
import Foundation
let a = CommandLine.arguments, source = CGEventSource(stateID: .hidSystemState)
print("보낼 수 있나", CGPreflightPostEventAccess())
let codes: [Character: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, "_": 49, "+": 36]
func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.flags = flags; e.post(tap: .cghidEventTap); usleep(35_000)
    }
}
/// 수식 글쇠를 진짜처럼 누르고 뗀다. 떼는 신호가 없으면 맥이 계속 눌린 줄 알아, 뒤의 마우스 누르기가 ⌘-누르기가 된다
/// (메뉴 막대 아이콘에서는 여닫기 대신 자리 옮기기 — 10차에서 팝오버가 안 닫히고 아이콘이 흐려진 까닭).
func hold(_ modifier: CGKeyCode, _ flags: CGEventFlags, _ code: CGKeyCode) {
    func send(_ c: CGKeyCode, _ down: Bool, _ f: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: c, keyDown: down) else { return }
        e.flags = f; e.post(tap: .cghidEventTap); usleep(35_000)
    }
    send(modifier, true, flags); send(code, true, flags); send(code, false, flags); send(modifier, false, [])
}
switch a.count > 1 ? a[1] : "" {
case "wheel":
    guard a.count == 5, let x = Double(a[2]), let y = Double(a[3]), let n = Int(a[4]) else { exit(2) }
    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap); usleep(200_000)
    for _ in 0..<abs(n) {
        let e = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1, wheel1: n > 0 ? 1 : -1, wheel2: 0, wheel3: 0)
        e?.location = CGPoint(x: x, y: y); e?.post(tap: .cghidEventTap); usleep(80_000)
    }
case "keys": for c in a[2] { if let code = codes[c] { press(code) } else { print("모르는 글쇠", c) } }
case "toggle": hold(59, .maskControl, 49)
case "selectall": hold(55, .maskCommand, 0)
default: exit(2)
}
usleep(100_000)
print("남은 수식 글쇠", CGEventSource.flagsState(.combinedSessionState).rawValue & 0x1E0000)   // 0 이어야 한다
