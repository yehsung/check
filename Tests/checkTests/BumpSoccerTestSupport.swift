// 아잉 박치기 축구 — 시험 · 골든이 같이 쓰는 대본(입력 줄기) 정의.
//
// 대본의 입력은 판 상태와 **무관한 순수 함수**다(mix64 줄기) — 안드로이드는 골든의 `phases` · `styles` 와 아래 식만으로
// 같은 입력을 다시 만든다. 파이썬 참조(`scratch-engine-*/py/scripts.py`)도 같은 식이다.
//
//   자리 s(0 L · 1 R)의 n번째 토막(0부터, 자리마다 따로 센다):
//     r   = mix64(key &+ 0x9E3779B97F4A7C15 &* (2n + s + 1))          // mix64 = SplitMix64 섞기(더하기 없음)
//     길이 = 1 + (r & 0xFFFF) % maxLen   — 토막이 시작한 걸음의 국면 꼴을 쓰고, 국면 끝(until)에서 잘린다
//     방향 = (r >> 16) & 1023 : < pLeft → 왼(1) · < pLeft + pRight → 오(2) · 아니면 없음
//     점프 = ((r >> 26) & 1023) < pJump · 차기 = ((r >> 36) & 1023) < pKick   — 토막 첫 걸음에만(새 누름)
//   걸음 t 는 1부터. 국면은 (until, L 꼴, R 꼴) — t ≤ until 인 첫 국면.
import CheckCore
import Testing

enum BumpSoccerScript {
    struct Style: Equatable {
        let maxLen: UInt64
        let pLeft: UInt64
        let pRight: UInt64
        let pJump: UInt64
        let pKick: UInt64
    }

    /// 꼴 이름 → 값(1/1024). 이름은 엔진 방향 기준: rushR = 오른쪽(+x)으로 몰기(L 의 공격).
    static let styles: [(name: String, style: Style)] = [
        ("idle", Style(maxLen: 240, pLeft: 0, pRight: 0, pJump: 0, pKick: 0)),
        ("rushR", Style(maxLen: 24, pLeft: 100, pRight: 820, pJump: 120, pKick: 500)),
        ("rushL", Style(maxLen: 24, pLeft: 820, pRight: 100, pJump: 120, pKick: 500)),
        ("brawl", Style(maxLen: 12, pLeft: 400, pRight: 400, pJump: 250, pKick: 350)),
        ("jumpy", Style(maxLen: 8, pLeft: 300, pRight: 300, pJump: 700, pKick: 700)),
        ("drift", Style(maxLen: 60, pLeft: 300, pRight: 300, pJump: 50, pKick: 100)),
    ]

    static func style(_ name: String) -> Style {
        guard let s = styles.first(where: { $0.name == name })?.style else {
            Issue.record("모르는 꼴 \(name) — idle 로 돈다")
            return styles[0].style
        }
        return s
    }

    static let end: Int64 = 1_000_000
    static let gamma: UInt64 = 0x9E37_79B9_7F4A_7C15

    struct Phase: Equatable {
        let until: Int64
        let left: String
        let right: String
    }

    static func mix64(_ value: UInt64) -> UInt64 {
        var z = value
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 자리 하나의 입력 줄기.
    struct Stream {
        let key: UInt64
        let seat: UInt64
        let phases: [Phase]
        var n: UInt64 = 0
        var segEnd: Int64 = 0
        var dir = 0
        var t0: Int64 = 0
        var jump = false
        var kick = false

        init(key: UInt64, seat: UInt64, phases: [Phase]) {
            self.key = key
            self.seat = seat
            self.phases = phases
        }

        mutating func bits(at t: Int64) -> Int {
            if t > segEnd {
                var name = "idle"
                var until = BumpSoccerScript.end
                if let p = phases.first(where: { t <= $0.until }) {
                    name = seat == 0 ? p.left : p.right
                    until = p.until
                }
                let s = BumpSoccerScript.style(name)
                let r = BumpSoccerScript.mix64(key &+ BumpSoccerScript.gamma &* (2 * n + seat + 1))
                n += 1
                let len = Int64(1 + (r & 0xFFFF) % s.maxLen)
                t0 = t
                segEnd = min(t + len - 1, until)
                let d = (r >> 16) & 1023
                dir = d < s.pLeft ? 1 : d < s.pLeft + s.pRight ? 2 : 0
                jump = ((r >> 26) & 1023) < s.pJump
                kick = ((r >> 36) & 1023) < s.pKick
            }
            var b = dir
            if t == t0 { b |= (jump ? 4 : 0) | (kick ? 8 : 0) }
            return b
        }
    }

    struct Case {
        let id: String
        /// "duel" · "practice" · "proto".
        let rules: String
        let seed: UInt64
        let cpuLeft: Int?
        let cpuRight: Int?
        let key: UInt64
        let phases: [Phase]

        var engineRules: BumpSoccerRules {
            switch rules {
            case "duel": return .duel
            case "practice": return .practice
            default: return .prototypeParity
            }
        }

        func newGame() -> BumpSoccerGame {
            BumpSoccerGame(rules: engineRules, seed: seed, cpuLeft: cpuLeft, cpuRight: cpuRight)
        }
    }

    static func p(_ until: Int64, _ l: String, _ r: String) -> Phase { Phase(until: until, left: l, right: r) }

    /// 1:1 대본 8개 — 끝 갈래가 모두 나오게 골랐다(먼저 5골 L · R / 60초 / 연장 골 / 4:4 → 연장 / 연장 0골 비김 / 자책골).
    /// 판 1(12-07 E1 · E2 · E4)로 판이 바뀌어 셋을 다시 골랐다(core-review — 독립 참조 `scratch-core-review-*/py/search.py`):
    /// brawl-right key 1 → 2(5:4 L 승이 되어 R 승 갈래가 비었음) · drift-time 155 → 146(5골 끝이 되어 60초 갈래가 비었음) ·
    /// four-all key 2 · 2,600 → key 96 · 8,009(2:5 먼저 5골이 되어 4:4 → 연장 갈래가 비었음 — 8,009 = 4:4 골 다음 걸음).
    static let duelCases: [Case] = [
        Case(id: "duel-idle", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 1, phases: [p(end, "idle", "idle")]),
        Case(id: "duel-brawl-left", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 7, phases: [p(end, "brawl", "brawl")]),
        Case(id: "duel-brawl-right", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 2, phases: [p(end, "brawl", "brawl")]),
        Case(id: "duel-drift-time", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 146, phases: [p(end, "drift", "drift")]),
        Case(id: "duel-golden-goal", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 2,
             phases: [p(7_398, "idle", "idle"), p(end, "rushR", "idle")]),
        Case(id: "duel-four-all", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 96,
             phases: [p(8_009, "brawl", "brawl"), p(8_510, "idle", "idle"), p(end, "jumpy", "jumpy")]),
        Case(id: "duel-jumpy", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 2, phases: [p(end, "jumpy", "jumpy")]),
        Case(id: "duel-own-goal", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: 2, phases: [p(end, "idle", "rushL")]),
    ]

    /// 연습 대본: 사람(L) 꼴 넷 × 세기 셋. 씨앗 = 20261206 + key.
    static let practiceCases: [Case] = {
        var out: [Case] = []
        for (human, key) in [("idle", UInt64(11)), ("rushR", 12), ("brawl", 13), ("drift", 14)] {
            for level in BumpSoccerPracticeLevel.allCases {
                out.append(Case(id: "practice-\(human)-\(level.rawValue)", rules: "practice", seed: 20_261_206 + key, cpuLeft: nil,
                                cpuRight: level.rung, key: key, phases: [p(end, human, "idle")]))
            }
        }
        return out
    }()

    /// 컴퓨터끼리(연습 규칙): 단계 (1,1) (4,7) (10,10) × 씨앗 77 + s·104729.
    static let cpuCases: [Case] = {
        var out: [Case] = []
        for (a, b) in [(1, 1), (4, 7), (10, 10)] {
            for s in 0..<3 {
                out.append(Case(id: "cpu-\(a)-\(b)-s\(s)", rules: "practice", seed: UInt64(77 + s * 104_729), cpuLeft: a, cpuRight: b,
                                key: 0, phases: [p(end, "idle", "idle")]))
            }
        }
        return out
    }()

    static var allCases: [Case] { duelCases + practiceCases + cpuCases }

    struct Run {
        var game: BumpSoccerGame
        /// 120걸음마다 확정 상태 지문.
        var every120: [UInt64] = []
        var chain = BumpSoccerChain()
        /// 사건이 있던 걸음의 (걸음, 사건 비트)를 FNV 로 접은 값 · 그 걸음 수.
        var events = BumpSoccerFNV()
        var eventTicks = 0
        /// 걸음별 입력(L, R) — 강제 되감기 시험이 쓴다.
        var inputs: [(Int, Int)] = []
    }

    /// 대본을 끝까지 돌린다. `each` 는 걸음마다(걸은 뒤) 불린다.
    static func run(_ c: Case, keepInputs: Bool = false, each: ((BumpSoccerGame, BumpSoccerEvents) -> Void)? = nil) -> Run {
        var run = Run(game: c.newGame())
        var sl = Stream(key: c.key, seat: 0, phases: c.phases)
        var sr = Stream(key: c.key, seat: 1, phases: c.phases)
        var t: Int64 = 0
        while !run.game.isOver {
            t += 1
            if t >= 200_000 {
                Issue.record("대본 \(c.id) 이 끝나지 않는다")
                break
            }
            let a = sl.bits(at: t)
            let b = sr.bits(at: t)
            if keepInputs { run.inputs.append((a, b)) }
            let ev = run.game.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
            if BumpSoccerChain.isCheckpoint(tick: run.game.tickNo) {
                let fp = run.game.fingerprint()
                run.every120.append(fp)
                run.chain.add(fp)
            }
            if !ev.isEmpty {
                run.events.add(run.game.tickNo)
                run.events.add(UInt64(ev.rawValue))
                run.eventTicks += 1
            }
            each?(run.game, ev)
        }
        return run
    }

    static func hex(_ v: UInt64) -> String {
        let s = String(v, radix: 16)
        return "0x" + String(repeating: "0", count: 16 - s.count) + s
    }
}
