// 플래피 · 타이밍 바를 진짜 키보드 · 마우스 사건으로 두는 도구(GitHub 클라우드 맥에서만 쓴다).
//   player <state.txt> <flappy|timing_bar> <measure|idle|full> <초> <일지>
// 앱의 재는 문(SmoothProbe)이 적는 판을 읽고 누를 때를 정한다. measure = 판을 이어 가며 재기 · idle = 시작만 하고 안 누름 · full = 모든 조작으로 한 판 · close = 두다가 빨간 단추로 창을 닫는다 · switch = 멈추고 옆 메뉴의 테트리스로 옮긴다.
import CoreGraphics
import Foundation
import QuartzCore

setvbuf(stdout, nil, _IOLBF, 0)
let a = CommandLine.arguments
guard a.count == 6, let limit = Double(a[4]) else { print("쓰는 법: player state game mode seconds journal"); exit(64) }
let game = a[2], mode = a[3]
var file: Int32 = -1
for _ in 0..<300 where file < 0 { file = open(a[1], O_RDONLY); if file < 0 { usleep(100_000) } }
FileManager.default.createFile(atPath: a[5], contents: nil)
let journal = FileHandle(forWritingAtPath: a[5])
func note(_ text: String) {
    let line = String(format: "%.4f ", CACurrentMediaTime()) + text
    print(line); journal?.write(Data((line + "\n").utf8))
}

struct Now {
    var seq = 0, at = 0.0, phase = -1, score = 0, presses = 0, board = CGRect.zero, more: [Double] = []
}
func read() -> Now? {
    var bytes = [UInt8](repeating: 0, count: 256)
    guard pread(file, &bytes, 256, 0) == 256 else { return nil }
    let v = String(decoding: bytes, as: UTF8.self).split(whereSeparator: { $0 == " " || $0 == "\n" }).compactMap { Double($0) }
    guard v.count >= 11 else { return nil }
    return Now(seq: Int(v[0]), at: v[1], phase: Int(v[2]), score: Int(v[3]), presses: Int(v[4]),
               board: CGRect(x: v[5], y: v[6], width: v[7], height: v[8]), more: Array(v[9...]))
}

let source = CGEventSource(stateID: .hidSystemState)
var sent = 0
func key(_ code: CGKeyCode, down: Bool, again: Bool = false) {
    let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
    if again { e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    e?.post(tap: .cghidEventTap)
}
func mouse(_ type: CGEventType, _ p: CGPoint) {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
}
/// 누르고 35ms 뒤에 뗀다(떼는 것은 뒤 줄에서 — 다음 판단이 안 늦게).
func space() { sent += 1; key(49, down: true); DispatchQueue.global().asyncAfter(deadline: .now() + 0.035) { key(49, down: false) } }
func click(_ n: Now, edge: Bool = false) {   // edge: 멈춤 카드의 단추를 피해 판 왼쪽 끝을 누른다
    sent += 1; let p = CGPoint(x: edge ? n.board.minX + 16 : n.board.midX, y: n.board.midY + 40)
    mouse(.leftMouseDown, p); DispatchQueue.global().asyncAfter(deadline: .now() + 0.035) { mouse(.leftMouseUp, p) }
}
func escape() { key(53, down: true); usleep(35_000); key(53, down: false) }

var first: Now?
for _ in 0..<600 { if let n = read(), n.board.width > 50 { first = n; break }; usleep(50_000) }
guard let opened = first else { note("판 자리를 못 읽음"); exit(3) }
note("판 \(opened.board) 단계 \(opened.phase)")
mouse(.mouseMoved, CGPoint(x: opened.board.midX, y: opened.board.midY + 40)); usleep(500_000)

let start = CACurrentMediaTime()
var rounds = 0, lastScore = -1, resultAt = 0.0, pressedAt = 0.0, pressedCount = -1, paused = false, held = false, over = false
var firedRound = -1, aimRound = -1, aim = 0.0, bad = 0
/// 멈춤 단추(ESC) → 멈춘 동안 스페이스 · 클릭 → ESC 로 이어하기(3-2-1).
func pauseCheck(_ n: Now) {
    escape(); usleep(400_000)
    let before = read()!
    for _ in 0..<3 { space(); usleep(150_000) }
    click(n, edge: true); usleep(300_000)
    let after = read()!
    let leaked = after.presses - before.presses, moved = after.seq - before.seq
    note("멈춤: 멈춘 동안 네 번 눌러 게임이 들은 것 \(leaked) · 움직인 장 \(moved)"); if leaked != 0 { bad += 1 }
    sent -= 4
    escape(); note("이어하기")
}
while CACurrentMediaTime() - start < limit, !over {
    guard let n = read() else { usleep(1000); continue }
    let t = CACurrentMediaTime()
    if n.phase != 1 {
        // 시작 카드 · 결과: 0.9초 보고 새 판(타이밍 바의 단계 2 는 라운드 결과라 기다린다).
        let waiting = n.phase == 0 || n.phase == 3
        if waiting, resultAt == 0 {
            resultAt = t
            if n.phase == 3 { note("끝 점수 \(n.score) · 보낸 누름 \(sent) · 게임이 들은 누름 \(n.presses)"); if mode == "full" { usleep(1_500_000); over = true; continue } }
        }
        if waiting, t - resultAt > 0.9 {
            rounds += 1; resultAt = 0; pressedAt = t; pressedCount = n.presses; firedRound = -1; aimRound = -1
            if rounds % 2 == 1 { click(n) } else { space() }
            usleep(60_000)
        }
        usleep(1000); continue
    }
    resultAt = 0
    if t - n.at > 5 { note("판이 5초 멈춰 있음 — 이어하기"); bad += 1; escape(); usleep(3_500_000); continue }
    if mode == "idle" { usleep(5000); continue }
    if mode == "switch", t - start > 6 {
        note("닫기 누름 \(CACurrentMediaTime()) 단계 \(n.phase)"); escape(); usleep(600_000)
        let p = CGPoint(x: n.board.minX - 152, y: n.board.minY + 48), before = read()!.presses   // 1024 x 768 화면의 창 배치에서 읽은 자리
        mouse(.mouseMoved, p); usleep(200_000); mouse(.leftMouseDown, p); usleep(40_000); mouse(.leftMouseUp, p)
        usleep(3_000_000); note("옮긴 동안 게임이 들은 누름 \(read()!.presses - before)"); over = true; continue
    }
    if mode == "close", t - start > 6 {
        let at = ((try? String(contentsOfFile: (a[1] as NSString).deletingLastPathComponent + "/close.txt", encoding: .utf8)) ?? "").split(separator: " ").compactMap { Double($0) }
        guard at.count == 2 else { note("빨간 단추 자리를 못 읽음"); exit(1) }
        let p = CGPoint(x: at[0], y: at[1])
        mouse(.mouseMoved, p); usleep(200_000)
        note("닫기 누름 \(CACurrentMediaTime()) 단계 \(read()?.phase ?? -1)"); mouse(.leftMouseDown, p); usleep(40_000); mouse(.leftMouseUp, p)
        usleep(4_000_000); over = true; continue
    }
    if game == "flappy" {
        if mode == "full", !paused, n.score >= 3 { paused = true; pauseCheck(n); usleep(2_800_000); continue }
        if mode == "full", n.score >= 14 { usleep(2000); continue }   // 여기서부터 안 눌러 부딪혀 끝낸다
        guard n.more.count >= 5, t - n.at < 0.1 else { usleep(500); continue }
        let ahead = t - n.at + 0.022
        let y = n.more[0] + n.more[1] * ahead + 680 * ahead * ahead
        let line = min(n.more[2] + n.more[3] / 2 - 24, 302 - 26)
        if y > line, n.presses > pressedCount || t - pressedAt > 0.15 {
            pressedCount = n.presses; pressedAt = t
            if sent % 4 == 3 { click(n) } else { space() }
        }
        usleep(500)
    } else {
        let round = Int(n.more[0]), next = n.more[1]
        guard round != firedRound, t - n.at < 0.1 else { usleep(500); continue }
        if mode == "full", round == 5, !paused { paused = true; usleep(300_000); pauseCheck(n); usleep(3_400_000); aimRound = -1; continue }
        // 앱은 늘 0.08초 뒤보다 먼 번만 적는다 — 0.1초 앞까지는 새 값을 따라가고, 그 뒤로는 잡은 때를 그대로 쓴다.
        if next - t > 0.1, aimRound != round || aim - t > 0.1 { aim = next; aimRound = round }
        if aimRound != round { usleep(500); continue }
        if aim - t < -0.02 { aimRound = -1; continue }
        if aim - t > 0.012 { usleep(1000); continue }
        while CACurrentMediaTime() < aim { }
        firedRound = round
        if mode == "full", round == 3, !held {   // 누르고 있기: 되풀이 신호가 와도 한 번만 들어야 한다
            held = true; sent += 1; let before = n.presses
            key(49, down: true); usleep(300_000); for _ in 0..<20 { key(49, down: true, again: true); usleep(50_000) }; key(49, down: false); usleep(60_000)
            let heard = read()!.presses - before; note("누르고 있기 1.3초: 들은 누름 \(heard)"); if heard != 1 { bad += 1 }
        } else if round % 3 == 0 { click(n) } else { space() }
    }
}
let end = read()
usleep(200_000)
note("마침 · 판 \(rounds) · 보낸 누름 \(sent) · 게임이 들은 누름 \((read() ?? end)?.presses ?? -1) · 이상한 것 \(bad)")
let missed = mode == "full" && (!over || !paused || (game == "timing_bar" && !held))
if missed { note("다 못 해 봄: 끝까지 \(over) · 멈춤 \(paused) · 누르고 있기 \(held)") }
exit(missed || (mode == "full" && bad > 0) ? 1 : 0)
