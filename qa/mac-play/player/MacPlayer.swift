// 클라우드 맥 '화면 보기 → 판단 → 입력' 고리 실험 도구(대표 #d_zOfZdIJc7LQD · 상시 규칙 r_aApYP6hSxReM ③).
//
// **GitHub 클라우드 맥에서만 쓴다** — 진짜 커서 · 키보드를 잡는다(대표 맥에서 돌리지 않는다).
//
//   macplayer perm
//       이 과정의 권한(손쉬운 사용 · 이벤트 보내기 · 이벤트 듣기 · 화면 기록)과 화면 크기를 찍는다.
//   macplayer santa --log <앱 기록 jsonl> --out <폴더> [--seconds 240]
//       산타 보스전 이기는 판(← → 누르고 있기 · 스페이스 던지기 · 잡은 화면 [나가기]) — 아래 santaLoop 주석.
//   macplayer fair --log <앱 기록 jsonl> --out <폴더> [--rounds 3] [--seconds 320]
//       산타 보스전 보통 판(하트가 줄어든다) — 아래 santaFair 주석.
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
    /// 앱이 이 줄을 적은 때(1970 초).
    let at: Double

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
    // 끝 64KB 만 읽는다 — 자주 적는 기록(--check-play-watch)은 몇 MB 까지 큰다.
    guard let file = FileHandle(forReadingAtPath: path), let size = try? file.seekToEnd() else { return nil }
    defer { try? file.close() }
    try? file.seek(toOffset: size > 65_536 ? size - 65_536 : 0)
    guard let data = try? file.readToEnd() else { return nil }
    let text = String(decoding: data, as: UTF8.self)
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
        return Reading(state: fields, board: board, at: object["t"] as? Double ?? 0)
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

// MARK: 산타 보스전 보통 판(하트가 줄어든다 — 앱은 `--check-play-probe santa --check-play-watch`, god 없음)
//
// 날아오는 것과 기둥 경고를 보고 피하면서 산타 밑으로 가 던진다(사람처럼 ← → 누르고 있기 · 스페이스). 지면 [다시 도전]을 눌러 `rounds` 판까지.
// 못 이기면 못 이긴 대로 적는다(끝 값 2) — 난이도 판정이 아니라 '보통 판도 이길 수 있고 하트가 줄어드나'를 본다.

struct Flying { let x, y, vx, vy, g, half: Double, cane: Bool }

/// 게임 칸(800×450) 위에서 1.2초 앞까지 덜 맞는 자리(.claude 의 play-mac.js plan 과 같은 셈).
func safeSpot(px: Double, boss: Double, shield: Bool, warn: [Int], flying: [Flying], lag: Double) -> Double {
    var best = px, least = Double.infinity
    for x in stride(from: 30.0, through: 770, by: 20) {
        var cost = abs(x - px) * 0.02 + (shield ? 0 : abs(x - boss) * 0.12)
        for lane in warn where abs(Double(lane) * 80 + 40 - x) < 64 { cost += 300 }
        for f in flying {
            for t in stride(from: 0.0, through: 1.2, by: 0.05) {
                let T = t + lag, y = f.y + f.vy * T + f.g * T * T / 2
                let me = px + (x > px ? 1 : x < px ? -1 : 0) * min(abs(x - px), 240 * t)
                let low = f.cane ? y + 30 : y, high = f.cane ? y - 30 : y
                if low > 328 && high < 404 {
                    if abs(f.x + f.vx * T - me) < f.half + 5 { cost += (f.cane ? 300 : 200) * (1.4 - t); break }
                } else if f.vy > 0 && high >= 404 { break }
            }
        }
        if cost < least { least = cost; best = x }
    }
    return best
}

func santaFair(log: String, out: String, rounds: Int, seconds: Double) -> Int32 {
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: out + "/fair.jsonl", contents: nil)
    guard let journal = FileHandle(forWritingAtPath: out + "/fair.jsonl") else { return 1 }
    func write(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        journal.write(data + Data([0x0A]))
        print(String(decoding: data, as: UTF8.self))
    }
    let left: CGKeyCode = 123, right: CGKeyCode = 124, space: CGKeyCode = 49
    let source = CGEventSource(stateID: .hidSystemState)
    func key(_ code: CGKeyCode, _ down: Bool) { post(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)) }
    func num(_ r: Reading, _ k: String) -> Double { Double(r.state[k] ?? "") ?? -1 }
    let start = Date(), deadline = start.addingTimeInterval(seconds)
    func now() -> Double { (Date().timeIntervalSince(start) * 100).rounded() / 100 }
    var holding: CGKeyCode?, lastThrow = Date.distantPast, lastClick = Date.distantPast
    var round = 1, hearts = -1, lows: [Int] = [], results: [[String: Any]] = [], ages: [Double] = [], ended = false
    func hold(_ code: CGKeyCode?) {
        guard code != holding else { return }
        if let h = holding { key(h, false) }
        if let code { key(code, true) }
        holding = code
    }
    loop: while Date() < deadline {
        guard let r = lastReading(log), let rect = r.board else { usleep(30_000); continue }
        switch r.phase {
        case "ready":
            if Date().timeIntervalSince(lastClick) > 2, let p = Reading.pair(r.state["start"]) {
                click(CGPoint(x: rect.minX + p.x, y: rect.minY + p.y)); lastClick = Date()
                write(["t": now(), "action": "[도전 시작] 클릭", "round": round])
            }
        case "play":
            ended = false
            if r.state["god"] != "0" { write(["event": "fail", "why": "하트가 안 줄어드는 설정이다"]); break loop }
            let h = r.int("hearts")
            if h != hearts { write(["t": now(), "round": round, "hearts": h, "hp": r.int("hp"), "ft": num(r, "ft")]); hearts = h }
            if r.state["paused"] == "1" { hold(nil); key(space, true); key(space, false); usleep(200_000); continue }
            let age = max(0, Date().timeIntervalSince1970 - r.at)
            ages.append(age)
            let flying = (r.state["ebs"] ?? "").split(separator: ";").compactMap { part -> Flying? in
                let f = part.split(separator: ":"); let v = f.prefix(6).compactMap { Double($0) }
                return f.count == 7 && v.count == 6 ? Flying(x: v[0], y: v[1], vx: v[2], vy: v[3], g: v[4], half: v[5], cane: f[6] == "cane") : nil
            }
            let px = num(r, "gx") + num(r, "v") * min(age, 0.2), boss = num(r, "gb"), shield = num(r, "shield") > 0
            let warn = (r.state["warn"] ?? "").split(separator: ",").compactMap { Int($0) }
            let spot = safeSpot(px: px, boss: boss, shield: shield, warn: warn, flying: flying, lag: age)
            hold(abs(spot - px) < 10 ? nil : spot > px ? right : left)
            if !shield, abs(boss - px) < 70, Date().timeIntervalSince(lastThrow) > 0.17 {
                key(space, true); key(space, false); lastThrow = Date()
            }
        case "capture":
            hold(nil)
        case "won", "lost":
            hold(nil)
            if !ended {
                ended = true
                lows.append(r.int("hearts"))
                results.append(["round": round, "result": r.phase, "hearts": r.int("hearts"), "hp": r.int("hp"), "ft": num(r, "ft"), "hits": r.int("hits"), "shots": r.int("shots")])
                write(["t": now(), "event": r.phase, "round": round, "state": r.state])
                sleep(2)
                _ = capture(rect, to: "\(out)/fair-\(round)-\(r.phase).png")
                if r.phase == "won" || round >= rounds { break loop }
                continue
            }
            if Date().timeIntervalSince(lastClick) > 2, let p = Reading.pair(r.state["again"]) {
                click(CGPoint(x: rect.minX + p.x, y: rect.minY + p.y)); lastClick = Date(); round += 1; hearts = -1
                write(["t": now(), "action": "[다시 도전] 클릭", "round": round])
                usleep(600_000)
            }
        default:
            hold(nil)
        }
        usleep(20_000)
    }
    hold(nil)
    let won = results.contains { $0["result"] as? String == "won" }, sorted = ages.sorted()
    write(["event": "end", "won": won, "rounds": results, "seenAgeMedian": sorted.isEmpty ? -1 : sorted[sorted.count / 2],
           "seenAge95": sorted.isEmpty ? -1 : sorted[sorted.count * 95 / 100]])
    return won ? 0 : results.isEmpty ? 1 : 2
}

// MARK: 산타 — 커서를 창에 넣고 멈추기만 되풀이(12-23)
//
// 커서를 창 밖(아래)에 두었다가 판 안 한 자리로 보내고 멈춘다. 게임의 갈 곳(ptr)이 그 자리가 됐는지 본다.
//   보내는 법 다섯: jump(이벤트 하나) · cross(시험 도구처럼 0.03초에 네 점) · hand(사람 손처럼 0.3초에 서른 점)
//     · inside(이미 판 안에 있던 커서를 네 점으로) · space(cross 뒤 바로 스페이스로 던짐)
//   멎음 셋: none · main(앱이 1.1초) · web(게임 화면이 1.1초) — 커서는 멎어 있는 동안 들어온다.
// 안 되면 1.5초 더 기다려 보고, 2pt 만 더 움직여 풀리는지 따로 적는다. 끝 줄에 갈래마다 몇 번 가운데 몇 번 안 됐는지 적는다.
func santaHover(log: String, out: String, trials: Int, seconds: Double) -> Int32 {
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: out + "/hover.jsonl", contents: nil)
    guard let journal = FileHandle(forWritingAtPath: out + "/hover.jsonl") else { return 1 }
    func write(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        journal.write(data + Data([0x0A]))
        print(String(decoding: data, as: UTF8.self))
    }
    func pause(_ s: Double) { usleep(UInt32(max(0, s) * 1_000_000)) }
    func num(_ r: Reading, _ k: String) -> Double { Double(r.state[k] ?? "") ?? -1 }
    /// 이 시각 뒤에 앱이 적은 줄이 조건에 맞을 때까지(멎은 동안의 옛 줄로 판정하지 않는다).
    func wait(after: Double, _ limit: Double, _ ok: (Reading) -> Bool) -> Reading? {
        let end = Date().addingTimeInterval(limit)
        while Date() < end {
            if let r = lastReading(log), r.at > after, ok(r) { return r }
            usleep(30_000)
        }
        return nil
    }
    let space: CGKeyCode = 49, source = CGEventSource(stateID: .hidSystemState)
    func tapSpace() {
        post(CGEvent(keyboardEventSource: source, virtualKey: space, keyDown: true))
        post(CGEvent(keyboardEventSource: source, virtualKey: space, keyDown: false))
    }
    let deadline = Date().addingTimeInterval(seconds)
    guard wait(after: 0, 40, { $0.phase == "ready" && $0.board != nil }) != nil else { write(["event": "fail", "why": "시작 화면이 안 뜸"]); return 1 }
    pause(1)
    tapSpace()
    guard let first = wait(after: 0, 10, { $0.phase == "play" }), let rect = first.board else { write(["event": "fail", "why": "판이 안 시작됨"]); return 1 }
    pause(1.5)
    var id = 0, made: [String: Int] = [:], bad: [String: Int] = [:], freed = 0, lateOK = 0, broke = ""
    let outside = CGPoint(x: rect.maxX - 40, y: rect.maxY + 60)
    outer: for _ in 0..<trials {
        for stall in ["none", "main", "web"] {
            for way in ["jump", "cross", "hand", "inside", "space"] {
                guard Date() < deadline else { broke = "시간이 다 됨"; break outer }
                moveMouse(outside)
                pause(0.35)
                guard var r = lastReading(log) else { continue }
                if r.phase != "play" { broke = "판이 끝남(\(r.phase))"; break outer }
                if r.state["paused"] == "1" { tapSpace(); pause(0.4); r = lastReading(log) ?? r }
                id += 1
                let x = id % 2 == 0 ? 192.0 : 700.0, y = 396.0
                let target = CGPoint(x: rect.minX + x, y: rect.minY + y)
                // inside: 커서가 이미 판 안(과녁 반대쪽)에 있다가 옮겨 간다. 나머지는 창 밖에서 들어온다.
                var from = outside
                if way == "inside" {
                    from = CGPoint(x: rect.minX + (id % 2 == 0 ? 700 : 192), y: rect.minY + y)
                    let t = Date().timeIntervalSince1970
                    moveMouse(from); pause(0.12); moveMouse(CGPoint(x: from.x + 2, y: from.y))
                    _ = wait(after: t, 1.5, { abs(num($0, "ptr") - Double(id % 2 == 0 ? 702 : 194)) <= 3 })
                    from.x += 2
                }
                let hold = stall == "none" ? 0 : 1.1
                if stall != "none" {
                    let before = Date().timeIntervalSince1970
                    try? "\(id) \(stall) \(hold)".write(toFile: log + ".cmd", atomically: true, encoding: .utf8)
                    // 앱이 멎기 시작하면 기록이 끊긴다 — 0.25초 새 줄이 없으면 들어간다.
                    let limit = Date().addingTimeInterval(1.5)
                    while Date() < limit, let l = lastReading(log), Date().timeIntervalSince1970 - max(l.at, before) < 0.25 { usleep(10_000) }
                }
                let n = way == "jump" ? 1 : way == "hand" ? 30 : 4, step = way == "hand" ? 0.01 : 0.0075
                for i in 1...n {
                    let k = Double(i) / Double(n)
                    moveMouse(CGPoint(x: from.x + (target.x - from.x) * k, y: from.y + (target.y - from.y) * k))
                    if n > 1 { pause(step) }
                }
                // space: 멎은 사이 옮기고 손을 멈춘 채 바로 던진다(스페이스).
                if way == "space" { pause(0.02); tapSpace() }
                let sent = Date().timeIntervalSince1970
                let good: (Reading) -> Bool = { abs(num($0, "ptr") - x) <= 3 }
                let key = "\(stall)/\(way)"
                made[key, default: 0] += 1
                var row: [String: Any] = ["id": id, "stall": stall, "way": way, "target": Int(x)]
                let hit = wait(after: sent, hold + 0.8, good)
                if let hit {
                    row["ok"] = true
                    row["took"] = ((hit.at - sent) * 100).rounded() / 100
                    row["dfix"] = hit.int("dfix")
                } else {
                    row["ok"] = false
                    bad[key, default: 0] += 1
                    if let l = lastReading(log) { for k in ["ptr", "dx", "dn", "ax", "an", "cx", "dfix", "key", "paused", "phase"] { row[k] = l.state[k] ?? "" } }
                    if id < 400 { _ = capture(rect, to: "\(out)/miss-\(id).png") }
                    let late = wait(after: sent, 1.5, good) != nil
                    row["late"] = late
                    if late { lateOK += 1 } else {
                        let t = Date().timeIntervalSince1970
                        moveMouse(CGPoint(x: target.x + 2, y: target.y))
                        let free = wait(after: t, 1, { abs(num($0, "ptr") - x - 2) <= 3 }) != nil
                        row["nudge2pt"] = free
                        if free { freed += 1 }
                    }
                }
                write(row)
            }
        }
    }
    let total = made.values.reduce(0, +), misses = bad.values.reduce(0, +)
    let table = Dictionary(uniqueKeysWithValues: made.map { ($0.key, "\(bad[$0.key] ?? 0)/\($0.value)") })
    write(["event": "end", "trials": total, "misses": misses, "lateOK": lateOK, "freedByNudge": freed, "missesByKind": table, "stopped": broke])
    return total == 0 ? 1 : misses == 0 ? 0 : 2
}

// MARK: 산타 — 앱을 새로 띄운 뒤 첫 화면과 처음 시작의 멎음 재기(12-24)
//
// 첫 화면이 뜨면 1.5초 뒤 [도전 시작]을 진짜로 누르고, 앱이 장면 시각(timing)을 적을 때까지 기다린다. 셈은 받은 기록으로 나중에 한다.
func santaStart(log: String) -> Int32 {
    let end = Date().addingTimeInterval(40)
    var clicked = false
    while Date() < end {
        if let r = lastReading(log), let rect = r.board {
            if !clicked, r.phase == "ready", let p = Reading.pair(r.state["start"]) {
                usleep(1_500_000)
                print("click \(Date().timeIntervalSince1970)")
                click(CGPoint(x: rect.minX + p.x, y: rect.minY + p.y))
                clicked = true
            }
            if clicked, let text = try? String(contentsOfFile: log, encoding: .utf8), text.contains("\"event\":\"timing\"") { return 0 }
        }
        usleep(50_000)
    }
    print(clicked ? "장면 시각이 안 옴" : "첫 화면이 안 뜸")
    return 1
}

/// 창을 연 뒤 정한 때에 스페이스를 한 번만 누른다 — 첫 화면이 보이기 전에 누른 것이 판을 시작시키는지 본다(화면에 보인 때는 녹화로 견준다).
func santaEarly(log: String, delay: Double) -> Int32 {
    let end = Date().addingTimeInterval(40)
    var pressed = false
    while Date() < end {
        let text = (try? String(contentsOfFile: log, encoding: .utf8)) ?? ""
        if !pressed, let line = text.split(separator: "\n").first(where: { $0.contains("\"event\":\"opening\"") }),
           let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let at = object["at"] as? Double {
            usleep(UInt32(max(0, at + delay - Date().timeIntervalSince1970) * 1_000_000))
            let source = CGEventSource(stateID: .hidSystemState)
            post(CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: true))
            post(CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: false))
            print("space \(Date().timeIntervalSince1970) delay \(delay)")
            pressed = true
        }
        if pressed, text.contains("\"event\":\"timing\"") { return 0 }
        usleep(5_000)
    }
    print(pressed ? "장면 시각이 안 옴" : "창이 안 열림")
    return 1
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
case "fair":
    guard let log = flag("--log", args), let out = flag("--out", args) else { exit(64) }
    exit(santaFair(log: log, out: out, rounds: Int(flag("--rounds", args) ?? "") ?? 3, seconds: Double(flag("--seconds", args) ?? "") ?? 320))
case "early":
    guard let log = flag("--log", args), let delay = Double(flag("--delay", args) ?? "") else { exit(64) }
    exit(santaEarly(log: log, delay: delay))
case "start":
    guard let log = flag("--log", args) else { exit(64) }
    exit(santaStart(log: log))
case "hover":
    guard let log = flag("--log", args), let out = flag("--out", args) else { exit(64) }
    exit(santaHover(log: log, out: out, trials: Int(flag("--trials", args) ?? "") ?? 15, seconds: Double(flag("--seconds", args) ?? "") ?? 600))
default:
    print("usage: macplayer perm | loop --log <jsonl> --out <dir> [--seconds N] | santa --log <jsonl> --out <dir> [--seconds N]")
    exit(64)
}
