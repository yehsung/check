// 아잉 탱크 시험 도우미 — 대본 파일(파이썬 참조 `tankref.py` 와 같은 꼴) 읽기 · 엔진 세우기 · 다시 돌리기 · 접기.
//
// 대본 꼴(줄마다): `G 이름` / `R 씨앗16 시작판` / `M 지도 한 줄`(11번 — 있으면 그 판 번호의 장면 지도) /
// `B 큰탱크체력 둘째모습(0/1)` / `P`(장면: 소개를 건너뛰고 놀이 1틱부터) / `S 조작 …` / `I 값*수 …` / `E`.
// `S` 조작: `shell 주인 x y vx vy 최대튕김 면제탱크 면제틱` · `mine 주인 x y 째깍` · `tank 슬롯 칸이름 값` ·
// `game stageTick|lives|groupTicks 값` · `cell 칸번호 값` · `sticky 칸 남은틱 주인`.
import Foundation
@testable import CheckCore

struct TankScript: Equatable {
    var name = ""
    var seed: UInt64 = 0
    var start = 1
    var rows: [String] = []
    var boss: (hp: Int, phase2: Bool)?
    var scene = false
    var sets: [[String]] = []
    var inputs: [Int] = []

    static func == (a: TankScript, b: TankScript) -> Bool {
        a.name == b.name && a.seed == b.seed && a.start == b.start && a.rows == b.rows && a.boss?.hp == b.boss?.hp
            && a.boss?.phase2 == b.boss?.phase2 && a.scene == b.scene && a.sets == b.sets && a.inputs == b.inputs
    }

    static let fixtureDir = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Tests/checkTests/Fixtures/tank", isDirectory: true)

    static func fixture(_ name: String) -> String {
        (try? String(contentsOf: fixtureDir.appendingPathComponent(name), encoding: .utf8)) ?? ""
    }

    static func parse(_ text: String) -> [TankScript] {
        var out: [TankScript] = []
        var c = TankScript()
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(raw)
            let tag = String(line.prefix { $0 != " " })
            let rest = line.count > tag.count ? String(line.dropFirst(tag.count + 1)) : ""
            switch tag {
            case "G":
                c = TankScript()
                c.name = rest
            case "R":
                let p = rest.split(separator: " ")
                c.seed = UInt64(p[0], radix: 16) ?? 0
                c.start = Int(p[1]) ?? 1
            case "M": c.rows.append(rest)
            case "B":
                let p = rest.split(separator: " ").compactMap { Int($0) }
                c.boss = (p[0], p[1] != 0)
            case "P": c.scene = true
            case "S": c.sets.append(rest.split(separator: " ").map(String.init))
            case "I":
                for tok in rest.split(separator: " ") {
                    let parts = tok.split(separator: "*")
                    let v = Int(parts[0]) ?? 0
                    let n = parts.count > 1 ? Int(parts[1]) ?? 1 : 1
                    c.inputs += Array(repeating: v, count: n)
                }
            case "E": out.append(c)
            default: break
            }
        }
        return out
    }

    /// 입력을 '값*수' 토막으로 줄여 적기.
    static func rle(_ values: [Int]) -> String {
        var out: [String] = []
        var i = 0
        while i < values.count {
            var j = i
            while j < values.count && values[j] == values[i] { j += 1 }
            out.append(j - i > 1 ? "\(values[i])*\(j - i)" : "\(values[i])")
            i = j
        }
        return out.joined(separator: " ")
    }

    func build() -> TankEngine {
        var custom: [Int: TankStageDef] = [:]
        if !rows.isEmpty {
            custom[start] = TankStageDef(number: start, line: "장면", rows: rows, bossHP: boss?.hp, bossPhase2: boss?.phase2)
        }
        var g = TankEngine(seed: seed, startStage: start, custom: custom)
        g.start()
        if scene {
            g.phase = .playing
            g.phaseLeft = 0
            g.stageTick = 0
        }
        for op in sets { Self.apply(&g, op) }
        return g
    }

    static func apply(_ g: inout TankEngine, _ op: [String]) {
        let a = op.dropFirst().compactMap { Int($0) }
        switch op[0] {
        case "shell":
            g.shells.append(TankShell(id: g.nextShellId, owner: a[0], x: a[1], y: a[2], vx: a[3], vy: a[4], maxBounces: a[5],
                                      immuneTank: a[6], immuneLeft: a[7]))
            g.nextShellId += 1
        case "mine":
            g.mines.append(TankMine(id: g.nextMineId, owner: a[0], x: a[1], y: a[2], fuse: a[3]))
            g.nextMineId += 1
        case "tank":
            let slot = Int(op[1]) ?? 0, v = Int(op[3]) ?? 0
            switch op[2] {
            case "x": g.tanks[slot].x = v
            case "y": g.tanks[slot].y = v
            case "aim": g.tanks[slot].aim = v
            case "cool": g.tanks[slot].cool = v
            case "hp": g.tanks[slot].hp = v
            case "timer": g.tanks[slot].timer = v
            case "shieldDir": g.tanks[slot].shieldDir = v
            case "invuln": g.tanks[slot].invuln = v
            case "dir": g.tanks[slot].dir = v
            case "alive": g.tanks[slot].alive = v != 0
            default: preconditionFailure("모르는 탱크 칸 \(op[2])")
            }
        case "game":
            let v = Int(op[2]) ?? 0
            switch op[1] {
            case "stageTick": g.stageTick = v
            case "lives": g.lives = v
            case "groupTicks": g.groupTicks = v
            default: preconditionFailure("모르는 판 칸 \(op[1])")
            }
        case "cell": g.cells[a[0]] = a[1]
        case "sticky":
            g.sticky.append(TankSticky(cell: a[0], left: a[1], owner: a[2]))
            g.sticky.sort { $0.cell < $1.cell }
        default: preconditionFailure("모르는 조작 \(op[0])")
        }
    }

    struct Run {
        var engine: TankEngine
        /// 걸음마다(0번 포함) 지문 · 사건을 FNV 로 접은 값 — 파이썬 `summarize.py` 와 같은 식.
        var fold: UInt64
        /// 틱 번호(1…) → 사건.
        var events: [TankEvents]
        /// 틱마다 상태(필요할 때만).
        var states: [TankEngine]
        /// `every` 틱마다(every, 2·every, …)의 지문.
        var samples: [UInt64]

        func ticks(_ e: TankEvents) -> [Int] { events.indices.filter { $0 > 0 && events[$0].contains(e) } }

        /// 사건이 있는 틱마다 (틱, 비트)를 FNV 로 접은 값 · 그런 틱 수.
        var eventsFold: (value: UInt64, count: Int) {
            var h = TankFNV()
            var n = 0
            for t in events.indices where t > 0 && !events[t].isEmpty {
                h.add(t)
                h.add(Int(events[t].rawValue))
                n += 1
            }
            return (h.value, n)
        }
    }

    func run(keepStates: Bool = false, every: Int = 60) -> Run {
        var g = build()
        var h = TankFNV()
        h.add(g.fingerprint)
        h.add(UInt64(g.events.rawValue))
        var evs = [g.events]
        var states: [TankEngine] = keepStates ? [g] : []
        var everyFP: [UInt64] = []
        for (n, v) in inputs.enumerated() {
            g.tick(v)
            let fp = g.fingerprint
            h.add(fp)
            h.add(UInt64(g.events.rawValue))
            evs.append(g.events)
            if keepStates { states.append(g) }
            if (n + 1) % every == 0 { everyFP.append(fp) }
        }
        return Run(engine: g, fold: h.value, events: evs, states: states, samples: everyFP)
    }

    static func hex(_ v: UInt64) -> String {
        let s = String(v, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }
}

/// 파이썬 요약 한 줄: 이름 틱수 접기 끝지문 점수 단계 판 목숨 깬판 틱번호.
struct TankPythonSummary {
    let name: String
    let ticks: Int
    let fold: String
    let last: String
    let score: Int
    let phase: Int
    let stage: Int
    let lives: Int
    let cleared: Int
    let tickNo: Int

    static func load(_ fixture: String) -> [String: TankPythonSummary] {
        var out: [String: TankPythonSummary] = [:]
        for line in TankScript.fixture(fixture).split(separator: "\n") {
            let p = line.split(separator: " ").map(String.init)
            guard p.count == 10 else { continue }
            out[p[0]] = TankPythonSummary(name: p[0], ticks: Int(p[1]) ?? -1, fold: p[2], last: p[3], score: Int(p[4]) ?? -1,
                                          phase: Int(p[5]) ?? -1, stage: Int(p[6]) ?? -1, lives: Int(p[7]) ?? -1,
                                          cleared: Int(p[8]) ?? -1, tickNo: Int(p[9]) ?? -1)
        }
        return out
    }
}
