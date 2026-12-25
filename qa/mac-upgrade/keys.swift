// 진짜 키보드 신호(시험 도구). 사용: keys <글쇠 번호,번호,…>   36 = ↩ · 48 = ⇥ · 53 = Esc · c9 = ⌘V · h36 = 누른 채 1.8초(0.4초 뒤부터 되풀이 신호) · 숫자 앞 s = 0.25초 쉬고 · w = 1.2초 쉬기 · m700x315 = 그 자리를 마우스로 누르기 · b36 = 앱에 작은 창(암호 상자)이 새로 뜨는 순간 누르기(8초까지 기다리고, 안 뜨면 안 누른다) · b0 = 작은 창이 뜰 때까지 기다리기만(6초, 안 뜨면 뒤의 것도 안 누른다) · t36 = 사람처럼 글자를 이어 치다가 작은 창이 뜨는 순간 누르기(서른 자까지, 안 뜨면 안 누른다). 사람이 치는 빠르기로 하나씩 보낸다
import AppKit
import CoreGraphics
import Foundation
let source = CGEventSource(stateID: .hidSystemState)
/// 시험 앱이 화면에 띄운 창 가운데 암호 상자만 한 크기인 것
let owner = NSRunningApplication.runningApplications(withBundleIdentifier: ProcessInfo.processInfo.environment["REAL_BUNDLE"] ?? "").first?.processIdentifier
func smallWindows() -> Set<Int> {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return Set(list.compactMap { w in
        guard let pid = w[kCGWindowOwnerPID as String] as? Int32, pid == owner, let id = w[kCGWindowNumber as String] as? Int,
              let box = w[kCGWindowBounds as String] as? [String: Double], let width = box["Width"], let height = box["Height"] else { return nil }
        return (60...320).contains(width) && (18...90).contains(height) ? id : nil
    })
}
let before = smallWindows()
var waited = false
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
    if word == "t36" {
        func tap(_ code: CGKeyCode) { for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down); e?.flags.remove(.maskCommand); e?.post(tap: .cghidEventTap); usleep(25_000) } }
        let start = Date(); var typed = 0, seen = false
        while !seen, typed < 30 {
            tap(18); typed += 1; let last = Date()
            while !seen, Date().timeIntervalSince(last) < 0.05 { seen = !smallWindows().subtracting(before).isEmpty; if !seen { usleep(2_000) } }
        }
        print("상자", seen ? "뜸" : "안 뜸", String(format: "%.3f초", Date().timeIntervalSince(start)), "앱", owner ?? 0, "친 글자", typed)
        guard seen else { break }
        print("Enter 앞 상자", smallWindows().subtracting(before).isEmpty ? "없음" : "있음"); tap(36)
        let gone = Date(); while !smallWindows().subtracting(before).isEmpty, Date().timeIntervalSince(gone) < 2 { usleep(2_000) }
        print("Enter 뒤 상자가 사라지기까지", String(format: "%.3f초", Date().timeIntervalSince(gone))); continue
    }
    if word == "b0" {   // 상자가 떠 있게 한 뒤에 이어서 누른다
        let start = Date(); while smallWindows().subtracting(before).isEmpty, Date().timeIntervalSince(start) < 6 { usleep(2_000) }
        waited = !smallWindows().subtracting(before).isEmpty; print("상자", waited ? "뜸" : "안 뜸", String(format: "%.3f초", Date().timeIntervalSince(start)), "앱", owner ?? 0)
        if waited { continue } else { break }
    }
    guard let code = CGKeyCode(word.drop { "chsb".contains($0) }) else { continue }
    if word.hasPrefix("b") {
        let start = Date(); var seen = false
        while !seen, Date().timeIntervalSince(start) < 8 { seen = !smallWindows().subtracting(before).isEmpty; if !seen { usleep(2_000) } }
        print("상자", seen ? "뜸" : "안 뜸", String(format: "%.3f초", Date().timeIntervalSince(start)), "앱", owner ?? 0)
        guard seen else { continue }
    }
    let command = word.hasPrefix("c")
    if word.hasPrefix("s") { usleep(250_000) }
    if waited, code == 36 { print("Enter 앞 상자", smallWindows().subtracting(before).isEmpty ? "없음" : "있음") }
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
