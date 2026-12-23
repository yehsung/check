// 클라우드 맥 '화면 보기 → 판단 → 입력' 고리 실험 도구(대표 #d_zOfZdIJc7LQD · 상시 규칙 r_aApYP6hSxReM ③).
//
// **GitHub 클라우드 맥에서만 쓴다** — 진짜 커서 · 키보드를 잡는다(대표 맥에서 돌리지 않는다).
//
//   macplayer perm
//       이 과정의 권한(손쉬운 사용 · 이벤트 보내기 · 이벤트 듣기 · 화면 기록)과 화면 크기를 찍는다.
//   macplayer santa --log <앱 기록 jsonl> --out <폴더> [--seconds 240]
//       산타 보스전 이기는 판(← → 누르고 있기 · 스페이스 던지기 · 잡은 화면 [나가기]) — 아래 santaLoop 주석.
//   macplayer loop --log <앱 기록 jsonl> --out <폴더> [--seconds 120]
//       앱(`--check-play-probe tank --check-play-log <같은 경로>`)이 남기는 판 자리 · 상태를 읽고,
//       한 걸음마다 ① 판 화면을 찍고(screencapture → frame-NNN.png) ② 상태로 다음 수를 정하고
//       ③ 진짜 마우스 · 키 이벤트(CGEvent)를 넣고 ④ 입력 뒤 상태가 바뀌었는지 잰다 → <폴더>/loop.jsonl.
//       지금 ② 는 정해진 규칙(가까운 적 쏘기 · 방향 돌려 가며 움직이기)이다. 이 자리에 AI 가 찍은 화면을 보고
//       고르는 수를 넣으면 '새 게임 탐색 플레이'가 된다 — 이 실험은 ①·③·④ 가 러너에서 되는지를 잰다.
//
// 빌드: swiftc -O qa/mac-play/player/MacPlayer.swift -o macplayer
import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

func flag(_ name: String, _ args: [String]) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

// MARK: 권한

func permissions() {
    let display = CGDisplayBounds(CGMainDisplayID())
    print("AXIsProcessTrusted=\(AXIsProcessTrusted())")
    print("CGPreflightPostEventAccess=\(CGPreflightPostEventAccess())")
    print("CGPreflightListenEventAccess=\(CGPreflightListenEventAccess())")
    print("CGPreflightScreenCaptureAccess=\(CGPreflightScreenCaptureAccess())")
    print("mainDisplay=\(Int(display.width))x\(Int(display.height))")
}

// MARK: 앱 기록 읽기

struct Reading {
    let state: [String: String]
    let board: CGRect?

    var phase: String { state["phase"] ?? "?" }
    func int(_ key: String) -> Int { Int(state[key] ?? "") ?? -1 }

    static func pair(_ text: String?) -> CGPoint? {
        let xy = (text ?? "").split(separator: ",").compactMap { Double($0) }
        return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
    }

    var me: CGPoint? { Self.pair(state["me"]) }
    var foes: [CGPoint] { (state["foes"] ?? "").split(separator: ";").compactMap { Self.pair(String($0)) } }
    var nearestFoe: CGPoint? {
        guard let me else { return foes.first }
        return foes.min { hypot($0.x - me.x, $0.y - me.y) < hypot($1.x - me.x, $1.y - me.y) }
    }
}

func lastReading(_ path: String) -> Reading? {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
    for line in text.split(separator: "\n").reversed() {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["state"] as? String else { continue }
        var fields: [String: String] = [:]
        for part in raw.split(separator: " ") {
            guard let eq = part.firstIndex(of: "=") else { continue }
            fields[String(part[..<eq])] = String(part[part.index(after: eq)...])
        }
        var board: CGRect?
        if let b = object["board"] as? [Double], b.count == 4 { board = CGRect(x: b[0], y: b[1], width: b[2], height: b[3]) }
        return Reading(state: fields, board: board)
    }
    return nil
}

// MARK: 진짜 입력(CGEvent — 하드웨어와 같은 길)

func post(_ event: CGEvent?) { event?.post(tap: .cghidEventTap) }

func moveMouse(_ p: CGPoint) {
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left))
}

func click(_ p: CGPoint) {
    moveMouse(p)
    usleep(40_000)
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left))
    usleep(60_000)
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left))
}

func holdKey(_ code: CGKeyCode, seconds: Double) {
    let source = CGEventSource(stateID: .hidSystemState)
    post(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true))
    usleep(useconds_t(seconds * 1_000_000))
    post(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false))
}

// MARK: 화면 찍기

func capture(_ rect: CGRect?, to path: String) -> Int {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    var args = ["-x"]
    if let r = rect { args += ["-R", "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"] }
    task.arguments = args + [path]
    do { try task.run() } catch { return -1 }
    task.waitUntilExit()
    let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? nil
    return size ?? 0
}

// MARK: 고리

func loop(log: String, out: String, seconds: Double) -> Int32 {
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    let journalPath = out + "/loop.jsonl"
    FileManager.default.createFile(atPath: journalPath, contents: nil)
    guard let journal = FileHandle(forWritingAtPath: journalPath) else { return 2 }
    func write(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        journal.write(data + Data([0x0A]))
        print(String(decoding: data, as: UTF8.self))
    }

    // 앱이 판 자리를 적을 때까지(최대 60초).
    var start: Reading?
    for _ in 0..<600 {
        if let r = lastReading(log), r.board != nil { start = r; break }
        usleep(100_000)
    }
    guard let first = start, let board = first.board else {
        write(["event": "no-board", "detail": "앱 기록에 판 자리가 60초 안에 안 나옴"])
        return 3
    }
    write(["event": "board", "rect": [board.minX, board.minY, board.width, board.height], "phase": first.phase])

    let moves: [(String, CGKeyCode)] = [("D", 2), ("S", 1), ("A", 0), ("W", 13)]
    let deadline = Date().addingTimeInterval(seconds)
    var step = 0, sawPlaying = false, inputWorked = 0, captured = 0
    while Date() < deadline {
        guard let before = lastReading(log), let rect = before.board else { usleep(100_000); continue }
        // ① 보기
        let framePath = String(format: "%@/frame-%03d.png", out, step)
        let bytes = capture(rect, to: framePath)
        if bytes > 0 { captured += 1 }
        // ② 판단(지금은 규칙 — 이 자리에 AI 의 판단이 들어간다)
        var action = "wait"
        var target: CGPoint?
        switch before.phase {
        case "ready",
             "result" where !sawPlaying:
            action = "click-start"
            target = CGPoint(x: rect.midX, y: rect.midY)
        case "result":
            break
        case "playing":
            sawPlaying = true
            if let foe = before.nearestFoe {
                action = "aim-fire"
                target = CGPoint(x: rect.minX + foe.x, y: rect.minY + foe.y)
            } else {
                action = "move"
            }
        default:
            break
        }
        if before.phase == "result" && sawPlaying {
            write(["event": "result", "step": step, "state": before.state])
            break
        }
        // ③ 입력
        if let target { click(target) }
        var moveKey = ""
        if before.phase == "playing" && step % 2 == 0 {
            let m = moves[(step / 2) % moves.count]
            moveKey = m.0
            holdKey(m.1, seconds: 0.3)
        }
        usleep(150_000)
        // ④ 입력 뒤 상태
        let after = lastReading(log)
        let movedOrFired = (after?.state["meU"] != before.state["meU"]) || ((after?.int("nextShell") ?? -1) > before.int("nextShell"))
            || (after?.phase != before.phase)
        if action != "wait" && movedOrFired { inputWorked += 1 }
        write([
            "step": step, "phase": before.phase, "action": action, "moveKey": moveKey,
            "target": target.map { [Int($0.x), Int($0.y)] } ?? [],
            "frameBytes": bytes, "meBefore": before.state["meU"] ?? "", "meAfter": after?.state["meU"] ?? "",
            "shellsBefore": before.int("nextShell"), "shellsAfter": after?.int("nextShell") ?? -1,
            "phaseAfter": after?.phase ?? "?", "changed": movedOrFired,
        ])
        step += 1
    }
    write(["event": "end", "steps": step, "captured": captured, "inputWorked": inputWorked, "sawPlaying": sawPlaying])
    return (captured > 0 && inputWorked > 0) ? 0 : 1
}

// MARK: 산타 보스전 고리(이기는 판 — 앱은 `--check-play-probe santa --check-play-god`)
//
// ← → 를 **누르고 있기**(CGEvent 키 누름 · 뗌)로 산타 밑에 서고 스페이스로 던진다 — XCUITest 에 없는 '누르고 있기'를 여기서 잰다.
// 잡은 화면(서버 인정 ok)에서 [나가기]를 눌러 창이 닫히면 끝. 1초마다 판 화면을 찍는다.

func santaLoop(log: String, out: String, seconds: Double) -> Int32 {
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    let journalPath = out + "/loop.jsonl"
    FileManager.default.createFile(atPath: journalPath, contents: nil)
    guard let journal = FileHandle(forWritingAtPath: journalPath) else { return 2 }
    func write(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        journal.write(data + Data([0x0A]))
        print(String(decoding: data, as: UTF8.self))
    }
    var first: Reading?
    for _ in 0..<600 {
        if let r = lastReading(log), r.board != nil { first = r; break }
        usleep(100_000)
    }
    guard let first, let board0 = first.board else {
        write(["event": "no-board", "detail": "앱 기록에 판 자리가 60초 안에 안 나옴"])
        return 3
    }
    write(["event": "board", "rect": [board0.minX, board0.minY, board0.width, board0.height], "phase": first.phase])

    let left: CGKeyCode = 123, right: CGKeyCode = 124, space: CGKeyCode = 49
    let source = CGEventSource(stateID: .hidSystemState)
    func key(_ code: CGKeyCode, _ down: Bool) { post(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)) }
    func num(_ r: Reading, _ k: String) -> Double { Double(r.state[k] ?? "") ?? -1 }
    func pt(_ r: Reading, _ k: String) -> CGPoint? { Reading.pair(r.state[k]) }

    let start = Date()
    let deadline = start.addingTimeInterval(seconds)
    var holding: CGKeyCode?
    var holdFrom = 0.0
    var moved: [CGKeyCode: Double] = [left: 0, right: 0]
    var clickedStart = false, sawPlay = false, spaces = 0, maxShots = 0, captured = 0
    var wonAt: Date?, exitClicks = 0, lastExit = Date.distantPast, closed = false, lost = false
    var lastThrow = Date.distantPast, lastShot = Date.distantPast, lastJournal = Date.distantPast
    var final: [String: String] = [:]
    // 단계가 바뀔 때(화난 1.2초)의 방패 · 그동안 산타 기운이 안 주는지 · 키보드 최고 빠르기(칸/초)
    var topSpeed = 0.0, shieldHP: [Int: Set<Int>] = [:], bareRage = 0
    func release() {
        if let h = holding { key(h, false); write(["t": Date().timeIntervalSince(start), "key": h == left ? "← 뗌" : "→ 뗌"]) }
        holding = nil
    }
    while Date() < deadline {
        guard let r = lastReading(log) else { usleep(50_000); continue }
        let now = Date()
        if let rect = r.board, now.timeIntervalSince(lastShot) >= 1.0 {
            lastShot = now
            if capture(rect, to: String(format: "%@/frame-%03d.png", out, captured)) > 0 { captured += 1 }
        }
        maxShots = max(maxShots, Int(num(r, "shots")))
        let plx = num(r, "plx"), bx = num(r, "bx")
        if let h = holding {
            let d = (plx - holdFrom) * (h == right ? 1 : -1)
            moved[h] = max(moved[h] ?? 0, d)
        }
        switch r.phase {
        case "ready":
            if !clickedStart, let rect = r.board {
                click(CGPoint(x: rect.midX, y: rect.midY))
                clickedStart = true
                write(["t": now.timeIntervalSince(start), "action": "판 클릭(시작)"])
            }
        case "play":
            sawPlay = true
            if holding != nil { topSpeed = max(topSpeed, abs(num(r, "v"))) }
            if num(r, "rage") > 0 {
                let stage = Int(num(r, "ph")), hp = Int(num(r, "hp"))
                if num(r, "shield") > 0 {
                    if shieldHP[stage] == nil {
                        write(["t": now.timeIntervalSince(start), "event": "stage-shield", "stage": stage, "hp": hp])
                        if let rect = r.board { _ = capture(rect, to: "\(out)/stage-\(stage)-shield.png") }
                    }
                    shieldHP[stage, default: []].insert(hp)
                } else { bareRage += 1 }
            }
            if r.state["paused"] == "1" {
                release()
                key(space, true); key(space, false)
                write(["t": now.timeIntervalSince(start), "action": "멈춤 풀기(스페이스)"])
                usleep(200_000)
                continue
            }
            let want: CGKeyCode? = abs(bx - plx) < 20 ? nil : (bx > plx ? right : left)
            if want != holding {
                release()
                if let want {
                    key(want, true)
                    holding = want
                    holdFrom = plx
                    write(["t": now.timeIntervalSince(start), "key": want == left ? "← 누름" : "→ 누름", "plx": plx, "bx": bx])
                }
            }
            if now.timeIntervalSince(lastThrow) > 0.18, abs(bx - plx) < 60 {
                key(space, true); key(space, false)
                spaces += 1
                lastThrow = now
            }
        case "capture":
            release()
        case "won":
            release()
            final = r.state
            if wonAt == nil { wonAt = now; write(["event": "won", "state": r.state]) }
            if r.state["clr"] == "ok", let at = wonAt, now.timeIntervalSince(at) > 1.5, now.timeIntervalSince(lastExit) > 2,
               exitClicks < 3, let exit = pt(r, "exit"), let rect = r.board {
                click(CGPoint(x: rect.minX + exit.x, y: rect.minY + exit.y))
                exitClicks += 1
                lastExit = now
                write(["t": now.timeIntervalSince(start), "action": "[나가기] 클릭", "at": [Int(exit.x), Int(exit.y)]])
            }
        case "lost":
            release()
            lost = true
            final = r.state
            write(["event": "lost", "state": r.state])
        case "closed":
            if exitClicks > 0 { closed = true }
        default:
            break
        }
        if lost || closed { break }
        if now.timeIntervalSince(lastJournal) >= 0.25 {
            lastJournal = now
            write(["t": now.timeIntervalSince(start), "phase": r.phase, "plx": plx, "bx": bx, "hp": num(r, "hp"),
                   "hearts": num(r, "hearts"), "shots": num(r, "shots"), "holding": holding == nil ? "" : (holding == left ? "←" : "→")])
        }
        usleep(40_000)
    }
    release()
    let won = final["phase"] == "won" && (wonAt != nil)
    let shieldOK = shieldHP[2]?.count == 1 && shieldHP[3]?.count == 1 && bareRage == 0
    let speedOK = topSpeed > 200 && topSpeed <= 240.5
    let ok = sawPlay && won && closed && (moved[left] ?? 0) > 20 && (moved[right] ?? 0) > 20 && maxShots > 0 && shieldOK && speedOK
    write(["event": "end", "ok": ok, "sawPlay": sawPlay, "won": won, "lost": lost, "exitClosed": closed,
           "movedLeftPt": Int(moved[left] ?? 0), "movedRightPt": Int(moved[right] ?? 0), "spaces": spaces, "shots": maxShots,
           "captured": captured, "seconds": Int(Date().timeIntervalSince(start)), "final": final,
           "shieldOK": shieldOK, "shieldStages": shieldHP.keys.sorted(), "topKeySpeed": topSpeed, "speedOK": speedOK])
    return ok ? 0 : 1
}

// MARK: 진입

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "perm":
    permissions()
case "loop":
    guard let log = flag("--log", args), let out = flag("--out", args) else {
        print("usage: macplayer loop --log <jsonl> --out <dir> [--seconds 120]")
        exit(64)
    }
    exit(loop(log: log, out: out, seconds: Double(flag("--seconds", args) ?? "") ?? 120))
case "santa":
    guard let log = flag("--log", args), let out = flag("--out", args) else {
        print("usage: macplayer santa --log <jsonl> --out <dir> [--seconds 240]")
        exit(64)
    }
    exit(santaLoop(log: log, out: out, seconds: Double(flag("--seconds", args) ?? "") ?? 240))
default:
    print("usage: macplayer perm | loop --log <jsonl> --out <dir> [--seconds N] | santa --log <jsonl> --out <dir> [--seconds N]")
    exit(64)
}
