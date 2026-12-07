// 원본: 없음 — 아잉 박치기 축구 골든 생성 시험(설계서 .claude/minigames-1206/soccer/v2/SPEC-v0.2.md §7.1).
// 원본 엔진: Sources/CheckCore/BumpSoccerGame.swift · BumpSoccerAI.swift · BumpSoccerStateFields.swift ·
// BumpSoccerSeat.swift(하늘 고르기) · BumpSoccerNoticeText.swift(끝 사유 문구).
//
// 쓰는 곳: `contract/golden/bump-soccer/*.json` 열한 장(판 1 경계 장면 scenes.json 포함 · 계약 폴더 K1 형식 — 머리말 여덟 칸 · 정규 바이트). 되감기 두 장(wire · lockstep)은
// `GoldenExportBumpSoccerLockstep.swift` 가 만든다.
// 영역 이름은 `bump-soccer` 다 — 계약 폴더 이름 규칙(`^[a-z0-9][a-z0-9-]*/…`)이 영역에 밑줄을 받지 않는다(설계서의 `bump_soccer/` 대신).
// · 비교(기본): 엔진을 **돌려서** 만든 바이트가 저장소 파일과 같아야 초록. 다르면 엔진이 바뀐 것이다 — 엔진 판 번호를 올릴지 먼저 본다.
// · 쓰기: `CHECK_BUMP_SOCCER_GOLDEN_WRITE=1` 이면 다시 쓰고 **늘 빨강으로 끝난다**(xplat golden-export.sh 의 쓰기 모드와 같은 약속 —
//   비교 모드로 한 번 더 돌려 초록을 봐야 한다).
// xplat 가지에 합칠 때: 이 스위트를 `goldenEmit(GoldenFile(…))` 꼴로 옮기고 `_manifest.json` · `_digests.json` 을 다시 뽑는다.
import Foundation
import Testing
import CheckCore

/// 정규 바이트 JSON(파이썬 `json.dumps(v, indent=2, sort_keys=True, ensure_ascii=False) + "\n"` 과 같은 바이트).
enum BumpSoccerGoldenJSON: Equatable {
    case object([String: BumpSoccerGoldenJSON])
    case array([BumpSoccerGoldenJSON])
    case string(String)
    case int(Int64)
    case bool(Bool)

    static func hex(_ v: UInt64) -> BumpSoccerGoldenJSON { .string(BumpSoccerScript.hex(v)) }
    static func ints(_ values: [Int64]) -> BumpSoccerGoldenJSON { .string(values.map(String.init).joined(separator: " ")) }
    static func hexes(_ values: [UInt64]) -> BumpSoccerGoldenJSON { .string(values.map(BumpSoccerScript.hex).joined(separator: " ")) }

    var canonical: String {
        var out = ""
        Self.write(self, level: 0, into: &out)
        return out + "\n"
    }

    private static func pad(_ level: Int, _ out: inout String) { out += String(repeating: " ", count: level * 2) }

    private static func write(_ v: BumpSoccerGoldenJSON, level: Int, into out: inout String) {
        switch v {
        case .bool(let b): out += b ? "true" : "false"
        case .int(let n):
            if abs(n) >= (Int64(1) << 53) { Issue.record("JSON 숫자는 ±2^53 안 — 넘으면 0x 글자로: \(n)") }
            out += String(n)
        case .string(let s): writeString(s, &out)
        case .array(let items):
            if items.isEmpty { out += "[]"; return }
            out += "[\n"
            for (i, item) in items.enumerated() {
                pad(level + 1, &out)
                write(item, level: level + 1, into: &out)
                out += i + 1 < items.count ? ",\n" : "\n"
            }
            pad(level, &out)
            out += "]"
        case .object(let members):
            if members.isEmpty { out += "{}"; return }
            out += "{\n"
            let keys = members.keys.sorted { Array($0.unicodeScalars.map(\.value)).lexicographicallyPrecedes($1.unicodeScalars.map(\.value)) }
            for (i, key) in keys.enumerated() {
                pad(level + 1, &out)
                writeString(key, &out)
                out += ": "
                write(members[key]!, level: level + 1, into: &out)
                out += i + 1 < keys.count ? ",\n" : "\n"
            }
            pad(level, &out)
            out += "}"
        }
    }

    private static func writeString(_ text: String, _ out: inout String) {
        out += "\""
        for u in text.unicodeScalars {
            switch u.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00..<0x20:
                let h = String(u.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - h.count) + h
            default: out.unicodeScalars.append(u)
            }
        }
        out += "\""
    }
}

@Suite("GoldenExport games-tetris-minigame — 아잉 박치기 축구(상수 · 상태 칸 · isqrt · 1:1 · 연습 · 컴퓨터끼리 · 사슬 · 문구)")
struct GoldenExportBumpSoccer {
    typealias J = BumpSoccerGoldenJSON

    static let generator = "Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccer.swift"
    static let engineSources = [
        "Sources/CheckCore/BumpSoccerGame.swift", "Sources/CheckCore/BumpSoccerAI.swift", "Sources/CheckCore/BumpSoccerStateFields.swift",
    ]
    static let folder = "contract/golden/bump-soccer"
    /// xplat 가지(xplat/c-bumpsoccer): `multiplatform/tools/golden-digest.py --check` 는 생성 시험 코드에 골든 이름이 **글자 리터럴 그대로**
    /// 있기를 본다(이 생성기는 이름을 `"bump-soccer/\(name)"` 로 짜서 리터럴이 없다). 이 파일이 내는 아홉 장의 이름 — 되감기 두 장은
    /// `GoldenExportBumpSoccerLockstep.swift` 의 `lockstepGoldenNames`. 아래 시험이 `documents()` 와 같은지 잰다.
    /// (아직 `goldenEmit(GoldenFile(…))` 꼴이 아니라 `scripts/golden-export.sh` 영수증이 없다 — 맥에서 그 꼴로 옮기는 것이 남은 일.)
    static let goldenNames: [String] = [
        "bump-soccer/constants", "bump-soccer/state-fields", "bump-soccer/isqrt", "bump-soccer/duel-scripts",
        "bump-soccer/practice-scripts", "bump-soccer/cpu-vs-cpu", "bump-soccer/chain", "bump-soccer/results", "bump-soccer/scenes",
    ]
    static let writeEnv = "CHECK_BUMP_SOCCER_GOLDEN_WRITE"
    /// 열한 장 합 예산(설계서 §7.1 어림 80KB + 되감기 두 장 + 판 1 장면 한 장 — 12-07 core-review 가 120 → 160KB).
    /// 판 1 칸(barSlope · goalMouthReach · ai-plan)이 늘어 열 장만으로 120KB 를 넘었다. 앱에 싣지 않는 시험 자료다.
    static let budgetBytes = 160 * 1_024

    /// K1 머리말 여덟 칸.
    static func document(_ name: String, sources: [String], spec: [String: J], cases: [J]) -> J {
        .object([
            "golden": .string("bump-soccer/\(name)"), "schema": .int(1), "equivalence": .string("bit"),
            "generator": .string(generator), "swiftSources": .array(sources.map { .string($0) }),
            "platformSensitive": .bool(false), "spec": .object(spec), "cases": .array(cases),
        ])
    }

    static func obj(_ id: String, _ fields: [String: J]) -> J {
        var f = fields
        f["id"] = .string(id)
        return .object(f)
    }

    // MARK: 장마다

    static func constantsDoc() -> J {
        typealias K = BumpSoccerConst
        var cases: [J] = [
            obj("field", ["unit": .int(K.unit), "fieldW": .int(K.fieldW), "ceiling": .int(K.ceiling), "goalDepth": .int(K.goalDepth),
                          "barMid": .int(K.barMid), "barR": .int(K.barR), "bodyR": .int(K.bodyR), "ballR": .int(K.ballR),
                          "xMin": .int(K.xMin), "xMax": .int(K.xMax), "goalMouthReach": .int(K.goalMouthReach),
                          "barSlope": .int(K.barSlope)]),
            obj("body", ["move": .int(K.move), "accel": .int(K.accel), "jumpV": .int(K.jumpV), "bodyGravity": .int(K.bodyGravity),
                         "jumpBuffer": .int(K.jumpBuffer)]),
            obj("ball", ["ballGravity": .int(K.ballGravity), "drag": .int(K.drag), "maxBall": .int(K.maxBall), "eGround": .int(K.eGround),
                         "groundFriction": .int(K.groundFriction), "roll": .int(K.roll), "restVY": .int(K.restVY), "eWall": .int(K.eWall),
                         "eCeiling": .int(K.eCeiling), "eBar": .int(K.eBar), "eHead": .int(K.eHead), "headLift": .int(K.headLift)]),
            obj("kick", ["kickActive": .int(K.kickActive), "kickCool": .int(K.kickCool), "kickOffX": .int(K.kickOffX),
                         "kickOffY": .int(K.kickOffY), "kickR": .int(K.kickR), "kickLowBelow": .int(K.kickLowBelow),
                         "kickMidBelow": .int(K.kickMidBelow), "kickLow": J.ints([K.kickLow.vx, K.kickLow.vy]),
                         "kickMid": J.ints([K.kickMid.vx, K.kickMid.vy]), "kickHigh": J.ints([K.kickHigh.vx, K.kickHigh.vy]),
                         "knockVX": .int(K.knockVX), "knockVY": .int(K.knockVY)]),
            obj("match", ["goalFreeze": .int(K.goalFreeze), "kickoffWait": .int(K.kickoffWait), "goldenFreeze": .int(K.goldenFreeze),
                          "startXL": .int(K.startXL), "startXR": .int(K.startXR), "ball0X": .int(K.ball0X), "ball0Y": .int(K.ball0Y),
                          "concedeDX": .int(K.concedeDX), "concedeY": .int(K.concedeY), "tickHz": .int(K.tickHz),
                          "checkpointEvery": .int(K.checkpointEvery), "engineVersion": .int(K.engineVersion),
                          "histSlots": .int(Int64(BumpSoccerGame.histSlots))]),
        ]
        for (name, r) in [("duel", BumpSoccerRules.duel), ("practice", .practice), ("prototype-parity", .prototypeParity)] {
            cases.append(obj("rules-\(name)", ["liveTicks": .int(r.liveTicks), "goldenTicks": .int(r.goldenTicks), "winGoals": .int(r.winGoals),
                                               "introTicks": .int(r.introTicks), "goldenReset": .bool(r.goldenReset)]))
        }
        for (i, r) in BumpSoccerAI.table.enumerated() {
            cases.append(obj("rung-\(i + 1)", ["react": .int(r.react), "think": .int(r.think), "speedPct": .int(r.speedPct),
                                              "jumpPm": .int(r.jumpPm), "kickPm": .int(r.kickPm), "aimPt": .int(r.aimPt),
                                              "pressPm": .int(r.pressPm)]))
        }
        cases.append(obj("ai", ["home": .int(BumpSoccerAI.home), "keepVX": .int(BumpSoccerAI.keepVX), "keepLow": .int(BumpSoccerAI.keepLow),
                                "keepHigh": .int(BumpSoccerAI.keepHigh), "keepTicks": .int(BumpSoccerAI.keepTicks),
                                "landHorizon": .int(BumpSoccerAI.landHorizon), "headY": .int(BumpSoccerAI.headY),
                                "crossHorizon": .int(BumpSoccerAI.crossHorizon)]))
        cases.append(obj("ai-plan", ["planFrom": .int(BumpSoccerAI.planFrom), "planThink": .int(BumpSoccerAI.planThink),
                                     "planGuard": .int(BumpSoccerAI.planGuard), "planHeadTicks": .int(BumpSoccerAI.planHeadTicks),
                                     "planHeadDY": .int(BumpSoccerAI.planHeadDY), "planKickTicks": .int(BumpSoccerAI.planKickTicks),
                                     "hopBehindLow": .int(BumpSoccerAI.hopBehindLow), "hopBehindHigh": .int(BumpSoccerAI.hopBehindHigh),
                                     "hopBallY": .int(BumpSoccerAI.hopBallY)]))
        var phases: [String: J] = [:]
        for p in BumpSoccerPhase.allCases { phases["\(p)"] = .int(p.rawValue) }
        cases.append(obj("phase-codes", phases))
        cases.append(obj("end-codes", ["running": .int(0), "left": .int(BumpSoccerWinner.left.rawValue),
                                       "right": .int(BumpSoccerWinner.right.rawValue), "draw": .int(BumpSoccerWinner.draw.rawValue)]))
        cases.append(obj("event-bits", eventBitNames().reduce(into: [String: J]()) { $0[$1.name] = .int(Int64($1.bit.rawValue)) }))
        var levels: [String: J] = [:]
        for l in BumpSoccerPracticeLevel.allCases { levels[l.rawValue] = .int(Int64(l.rung)) }
        cases.append(obj("practice-levels", levels))
        // 하늘: 연습 세기 → 그림, 1:1 씨앗 → 해질녘 · 밤(식은 spec). 보기 씨앗 열여섯.
        let seeds: [Int64] = [0, 1, 2, 3, 42, 77, -1, -2, 20_261_206, 1_234_567_890_123, Int64.max, Int64.min,
                              0x0123_4567_89AB_CDEF, -0x0123_4567_89AB_CDEF, 9_007_199_254_740_993, 31_337]
        cases.append(obj("backdrop", [
            "duelSalt": .hex(BumpSoccerBackdrop.duelSalt),
            "practice": .string(BumpSoccerPracticeLevel.allCases.map { "\($0.rawValue):\(BumpSoccerBackdrop.practice($0).rawValue)" }
                .joined(separator: " ")),
            "duelSeeds": .string(seeds.map { String($0) }.joined(separator: " ")),
            "duelPicks": .string(seeds.map { BumpSoccerBackdrop.duel(seed: $0).rawValue }.joined(separator: " ")),
        ]))
        return document("constants", sources: engineSources + ["Sources/CheckCore/BumpSoccerSeat.swift"], spec: [
            "units": .string("1pt = 256u, y up, floor y = 0, tick = 1/120 s. All values Int64; division truncates toward zero."),
            "kick": .string("h = ball.y - body.y; h < kickLowBelow -> kickLow, h < kickMidBelow -> kickMid, else kickHigh; ball.vx = facing*vx + body.vx/2, ball.vy = vy"),
            "backdrop": .string("duel: z = seed as UInt64 xor duelSalt; z = mix64(z) (SplitMix64 finalizer); top bit 0 -> bg_prac_normal (dusk), 1 -> bg_prac_hard (night)"),
            "rules": .string("rules-duel is the 1:1 match row default (live_ticks, golden_ticks, win_goals, intro_ticks, golden_reset); rules-practice for practice; rules-prototype-parity is only for the Python prototype comparison"),
        ], cases: cases)
    }

    static func eventBitNames() -> [(name: String, bit: BumpSoccerEvents)] {
        [("jumpL", .jumpL), ("jumpR", .jumpR), ("kickL", .kickL), ("kickR", .kickR), ("kickBallL", .kickBallL), ("kickBallR", .kickBallR),
         ("knockL", .knockL), ("knockR", .knockR), ("touchL", .touchL), ("touchR", .touchR), ("crossbar", .crossbar), ("goalL", .goalL),
         ("goalR", .goalR), ("ownGoal", .ownGoal), ("kickoff", .kickoff), ("goldenStart", .goldenStart), ("ended", .ended),
         ("live", .live), ("bump", .bump)]
    }

    static func stateFieldsDoc() -> J {
        let fields = BumpSoccerGame.stateFields
        // 묶기 보기: 연습(보통) 대본 1,000걸음 뒤 상태를 묶은 값과 그 지문 — Kotlin 은 같은 순서로 풀어 지문을 맞춘다.
        let sampleCase = BumpSoccerScript.practiceCases.first { $0.id == "practice-brawl-normal" }!
        var g = sampleCase.newGame()
        var sl = BumpSoccerScript.Stream(key: sampleCase.key, seat: 0, phases: sampleCase.phases)
        var sr = BumpSoccerScript.Stream(key: sampleCase.key, seat: 1, phases: sampleCase.phases)
        for t in Int64(1)...1_000 {
            g.tick(inputL: BumpSoccerInput(bits: sl.bits(at: t)), inputR: BumpSoccerInput(bits: sr.bits(at: t)))
        }
        func count(_ grp: BumpSoccerStateField.Group) -> Int64 { Int64(fields.filter { $0.group == grp }.count) }
        return document("state-fields", sources: engineSources, spec: [
            "order": .string("names/groups/kinds are parallel lists in table order. Fingerprint = FNV-1a 64 over fp fields (all games), then fpCPU fields when any side is a computer; each value as Int64 little-endian 8 bytes. Packing order (Kotlin LongArray) = full table order."),
            "groups": .string("fp: always fingerprinted (32, same order as netsim.fingerprint) · fpCPU: rng state, AI L/R (err, seenSerial, target), hist 64 x (x, y, vx, vy) · extra: carried in snapshots, not fingerprinted, never read by a tick (display only — equal fp/fpCPU fields mean an equal future)"),
            "kinds": .string("i64 signed · bool 0/1 · code enum raw value · u64 unsigned stored as the same bits in Int64"),
        ], cases: [
            obj("table", ["count": .int(Int64(fields.count)), "fp": .int(count(.fp)), "fpCPU": .int(count(.fpCPU)), "extra": .int(count(.extra)),
                          "names": .string(fields.map(\.name).joined(separator: " ")),
                          "groups": .string(fields.map(\.group.rawValue).joined(separator: " ")),
                          "kinds": .string(fields.map(\.kind.rawValue).joined(separator: " "))]),
            obj("packed-sample", ["case": .string(sampleCase.id), "afterTicks": .int(1_000), "packed": J.ints(g.packedState()),
                                  "fingerprint": .hex(g.fingerprint())]),
        ])
    }

    static func isqrtDoc() -> J {
        var edges: [Int64] = [-5, -1, 0, 1, 2, 3, 4, 5, 8, 9, 15, 16, 17, 24, 25, 26, 99, 100, 101]
        for k in [20, 31, 32, 40, 52, 53, 61, 62] {
            let p = Int64(1) << Int64(k)
            edges += [p - 1, p, p + 1]
        }
        let r = Int64(3_037_000_499)   // isqrt(Int64.max)
        edges += [r * r - 1, r * r, r * r + 1, Int64.max - 1, Int64.max]
        var random: [Int64] = []
        for i in 0..<200 {
            let z = BumpSoccerScript.mix64(BumpSoccerScript.gamma &* UInt64(i + 1))
            let shift = [1, 13, 27, 41][i % 4]
            random.append(Int64(z >> UInt64(shift)))
        }
        func row(_ id: String, _ xs: [Int64]) -> J {
            obj(id, ["in": .string(xs.map { BumpSoccerScript.hex(UInt64(bitPattern: $0)) }.joined(separator: " ")),
                     "out": J.ints(xs.map(BumpSoccerConst.isqrt))])
        }
        return document("isqrt", sources: engineSources, spec: [
            "algorithm": .string("bit method: if n <= 0 return 0; x = n, r = 0, b = 1 << 62; while b > x: b >>= 2; while b != 0: if x >= r + b: x -= r + b, r = (r >> 1) + b else r >>= 1; b >>= 2"),
            "random": .string("in[i] = mix64(0x9E3779B97F4A7C15 * (i + 1)) >> [1, 13, 27, 41][i % 4], i = 0..199 (inputs as 64-bit hex)"),
        ], cases: [row("edges", edges), row("random", random)])
    }

    static func scriptCase(_ c: BumpSoccerScript.Case) -> J {
        let run = BumpSoccerScript.run(c)
        let g = run.game
        let winner = ["running", "left", "right", "draw"][Int(g.endCode)]
        return obj(c.id, [
            "rules": .string(c.rules), "seed": .hex(c.seed), "cpuLeft": .int(Int64(c.cpuLeft ?? 0)), "cpuRight": .int(Int64(c.cpuRight ?? 0)),
            "key": .hex(c.key),
            "phases": .string(c.phases.map { "\($0.until):\($0.left):\($0.right)" }.joined(separator: " ")),
            "every120": J.hexes(run.every120), "chain": .hex(run.chain.value),
            "endTick": .int(g.tickNo), "finish": .string(g.finish?.rawValue ?? "none"), "winner": .string(winner),
            "goalsL": .int(g.goalsL), "goalsR": .int(g.goalsR), "ownGoalsL": .int(g.ownGoalsL), "ownGoalsR": .int(g.ownGoalsR),
            "final": .hex(g.fingerprint()), "finalFields": J.ints(g.fingerprintFields().prefix(32).map { $0 }),
            "events": .hex(run.events.value), "eventTicks": .int(Int64(run.eventTicks)),
        ])
    }

    static func stylesCase() -> J {
        obj("styles", BumpSoccerScript.styles.reduce(into: [String: J]()) { d, s in
            d[s.name] = J.ints([s.style.maxLen, s.style.pLeft, s.style.pRight, s.style.pJump, s.style.pKick].map { Int64($0) })
        })
    }

    static let scriptSpec: [String: J] = [
        "stream": .string("per seat s (0 L, 1 R), segment n (0-based, counted per seat): r = mix64(key + 0x9E3779B97F4A7C15 * (2n + s + 1)) (wrapping; mix64 = SplitMix64 finalizer); len = 1 + (r & 0xFFFF) % maxLen, cut at the phase end; dir = (r >> 16) & 1023: < pLeft -> left(1), < pLeft + pRight -> right(2), else none; jump = ((r >> 26) & 1023) < pJump, kick = ((r >> 36) & 1023) < pKick, both only on the segment's first tick"),
        "phases": .string("'until:styleL:styleR' list; tick t (1-based) uses the first phase with t <= until; the segment's style is taken at its first tick. styles case: maxLen pLeft pRight pJump pKick (per 1024)"),
        "run": .string("new game (rules by name from constants rules-*, seed, cpuLeft/cpuRight rung or 0 = human); each tick t: tick(inputL: bits_L(t), inputR: bits_R(t)) until the game ends. Computer seats ignore their script bits."),
        "outputs": .string("every120: fingerprint after ticks 120, 240, ... (<= endTick); chain = FNV-1a 64 over every120 in order; final = fingerprint at the end; finalFields = the 32 fp fields; events = FNV-1a 64 over (tick, eventBits) of every tick with events; eventTicks = how many"),
    ]

    static func scriptsDoc(_ name: String, _ cases: [BumpSoccerScript.Case], extraSpec: [String: J] = [:]) -> J {
        document(name, sources: engineSources, spec: scriptSpec.merging(extraSpec) { $1 }, cases: [stylesCase()] + cases.map(scriptCase))
    }

    static func chainDoc() -> J {
        let real = BumpSoccerScript.run(BumpSoccerScript.duelCases[1]).every120
        let lists: [(String, [UInt64])] = [
            ("empty", []), ("one-zero", [0]), ("one-max", [UInt64.max]), ("three", [1, 2, 3]), ("three-swapped", [2, 1, 3]),
            ("duel-brawl-left", real),
        ]
        return document("chain", sources: engineSources, spec: [
            "chain": .string("start at FNV offset 0xcbf29ce484222325; for each checkpoint fingerprint (ticks 120, 240, ... in order) fold its 8 little-endian bytes: h ^= byte; h *= 0x100000001b3 (wrapping)"),
        ], cases: lists.map { obj($0.0, ["checkpoints": J.hexes($0.1), "chain": .hex(BumpSoccerChain.of($0.1))]) })
    }

    static func resultsDoc() -> J {
        var cases: [J] = []
        // 사유마다 실제로 나오는 갈래만(판돈은 무효 · 준비 안 함만 문구를 가른다).
        typealias Row = (reason: BumpSoccerEndReason, outcome: BumpSoccerOutcome?, stake: Int, me: Bool, op: Bool, resign: String?)
        var rows: [Row] = []
        for reason in [BumpSoccerEndReason.goals, .time, .golden, .disconnect] {
            for outcome in BumpSoccerOutcome.allCases { rows.append((reason, outcome, 5, true, true, nil)) }
        }
        rows += [(.resign, .win, 5, true, true, nil), (.resign, .loss, 5, true, true, nil), (.resign, .loss, 5, true, true, "lost_state"),
                 (.abandoned, .win, 5, true, true, nil), (.abandoned, .loss, 5, true, true, nil), (.unknown, .win, 5, true, true, nil)]
        for stake in [5, 0] {
            for (me, op) in [(true, false), (false, true), (false, false)] { rows.append((.noShow, .draw, stake, me, op, nil)) }
            for reason in BumpSoccerEndReason.allCases where reason.isVoid { rows.append((reason, nil, stake, true, true, nil)) }
        }
        for r in rows {
            let text = BumpSoccerNoticeText.endReason(r.reason, outcome: r.outcome, meReady: r.me, opponentReady: r.op, stake: r.stake,
                                                      resignReason: r.resign)
            var id = "\(r.reason.rawValue)-\(r.outcome?.rawValue ?? "none")-stake\(r.stake)"
            if r.reason == .noShow { id += "-ready\(r.me ? 1 : 0)\(r.op ? 1 : 0)" }
            if let rr = r.resign { id += "-\(rr)" }
            cases.append(obj(id, ["reason": .string(r.reason.rawValue), "outcome": .string(r.outcome?.rawValue ?? "none"),
                                  "stake": .int(Int64(r.stake)), "meReady": .bool(r.me), "opponentReady": .bool(r.op),
                                  "resignReason": .string(r.resign ?? ""), "text": .string(text)]))
        }
        for finish in [BumpSoccerFinish.goals, .time, .golden] {
            cases.append(obj("finish-\(finish.rawValue)", ["finish": .string(finish.rawValue),
                                                           "endReason": .string(BumpSoccerEndReason(finish).rawValue)]))
        }
        for (m, t) in [(Int64(3), Int64(1)), (1, 3), (2, 2), (0, 0), (5, 4)] {
            cases.append(obj("practice-\(m)-\(t)", ["mine": .int(m), "theirs": .int(t),
                                                    "result": .string(BumpSoccerNoticeText.practiceResult(mine: m, theirs: t)),
                                                    "score": .string(BumpSoccerNoticeText.scoreLine(mine: m, theirs: t))]))
        }
        for level in BumpSoccerPracticeLevel.allCases {
            cases.append(obj("level-\(level.rawValue)", ["name": .string(BumpSoccerNoticeText.levelName(level)),
                                                         "chip": .string(BumpSoccerNoticeText.practiceChip(level))]))
        }
        cases.append(obj("labels", ["gameName": .string(BumpSoccerNoticeText.gameName), "duelChip": .string(BumpSoccerNoticeText.duelChip),
                                    "noRecord": .string(BumpSoccerNoticeText.noRecord)]))
        return document("results", sources: ["Sources/CheckCore/BumpSoccerNoticeText.swift", "Sources/CheckCore/BumpSoccerGame.swift"],
                        spec: [
                            "text": .string("result card second line, always from my side (RULES §2.13). stake 0 = no-stake match wording. Unknown server reasons -> empty"),
                            "engine": .string("engine finish (goals/time/golden) maps 1:1 to the server end_reason"),
                        ], cases: cases)
    }

    /// 파일 이름 → 정규 글자.
    /// 판 1 경계 장면(BumpSoccerSceneTests — 기대값은 독립 파이썬 참조와 대조).
    static func scenesDoc() -> J {
        let cases = BumpSoccerScenes.all.map { s -> J in
            let r = BumpSoccerScenes.run(s)
            let g = r.game
            return obj(s.id, [
                "must": .string(s.must),
                "set": .string((BumpSoccerScenes.live0 + s.set).map { "\($0.0)=\($0.1)" }.joined(separator: " ")),
                "inputs": .string(s.inputs.map { "\($0.0):\($0.1):\($0.2)" }.joined(separator: " ")),
                "steps": .int(Int64(r.steps)), "endTick": .int(g.tickNo), "every30": J.hexes(r.every30), "stepFold": .hex(r.stepFold.value),
                "final": .hex(g.fingerprint()), "finalFields": J.ints(g.fingerprintFields().prefix(32).map { $0 }),
                "events": .hex(r.events.value), "eventTicks": .int(Int64(r.eventTicks)),
            ])
        }
        return document("scenes", sources: engineSources, spec: [
            "start": .string("new game: rules rules-duel (constants), seed 0, both seats human; then write each 'name=value' of set in order by state-fields.json name (raw integers, 1pt = 256u). phase=0 phaseLeft=0 skips the intro, so tick 1 is live"),
            "inputs": .string("'n:L:R' runs: n ticks of engine input bits L and R (1 left, 2 right, 4 jump, 8 kick); stop early when the game ends"),
            "outputs": .string("steps = ticks run; every30 = fingerprint after steps 30, 60, ...; stepFold = FNV-1a 64 over every tick's fingerprint in order; final, finalFields, events, eventTicks as in duel-scripts"),
            "must": .string("what the scene covers (E1 ball over the crossbar is no goal, bar-top slope, E2 same-tick double kick / kick+knock / both knocked / bump at distance 0 / odd overlap / ball on both bodies, E4 ball short of the line, endings); checked in BumpSoccerSceneTests, mirrored too"),
            "reference": .string("expected values were cross-checked against an independent Python reference (core-review rv.py), not only this engine"),
        ], cases: cases)
    }

    static func documents() -> [String: String] {
        [
            "constants.json": constantsDoc().canonical,
            "state-fields.json": stateFieldsDoc().canonical,
            "isqrt.json": isqrtDoc().canonical,
            "duel-scripts.json": scriptsDoc("duel-scripts", BumpSoccerScript.duelCases,
                                            extraSpec: ["match": .string("1:1: both seats human, rules-duel (intro 60, golden_reset). Endings covered: goals L/R, time, golden goal, 4:4 -> golden, golden 0-goal draw, own goal")]).canonical,
            "practice-scripts.json": scriptsDoc("practice-scripts", BumpSoccerScript.practiceCases,
                                                extraSpec: ["match": .string("practice: human L (script), computer R rung 2/5/9 (easy/normal/hard), rules-practice, seed = 20261206 + key")]).canonical,
            "cpu-vs-cpu.json": scriptsDoc("cpu-vs-cpu", BumpSoccerScript.cpuCases,
                                          extraSpec: ["match": .string("both seats computer, rules-practice, seed = 77 + s * 104729. Random draw order: left decides before right each live tick")]).canonical,
            "chain.json": chainDoc().canonical,
            "results.json": resultsDoc().canonical,
            "wire.json": wireDoc().canonical,
            "lockstep.json": lockstepDoc().canonical,
            "scenes.json": scenesDoc().canonical,
        ]
    }

    @Test("골든 열한 장: K1 머리말 여덟 칸 · id 겹침 없음 · 합 160KB 안 · 저장소 파일과 바이트가 같다(쓰기 모드면 다시 쓰고 빨강)")
    func goldenFilesMatchTheEngine() throws {
        let docs = Self.documents()
        #expect(docs.count == 11)
        #expect(Set(docs.keys.map { "bump-soccer/" + $0.replacingOccurrences(of: ".json", with: "") })
                == Set(Self.goldenNames + Self.lockstepGoldenNames), "이름 리터럴 목록(golden-digest 판정용)이 documents() 와 다르다")
        let total = docs.values.reduce(0) { $0 + $1.utf8.count }
        #expect(total < Self.budgetBytes, "골든 합 \(total) 바이트 — 예산 \(Self.budgetBytes)")
        for (name, text) in docs {
            let parsed = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], "\(name) 이 객체가 아니다")
            #expect(Set(parsed.keys) == ["golden", "schema", "equivalence", "generator", "swiftSources", "platformSensitive", "spec", "cases"],
                    "\(name) 머리말이 K1 여덟 칸이 아니다")
            #expect(parsed["golden"] as? String == "bump-soccer/" + name.replacingOccurrences(of: ".json", with: ""))
            let cases = try #require(parsed["cases"] as? [[String: Any]])
            let ids = cases.compactMap { $0["id"] as? String }
            #expect(ids.count == cases.count && Set(ids).count == ids.count && !ids.isEmpty, "\(name) case id 가 비었거나 겹친다")
            let gen = try #require(parsed["generator"] as? String)
            #expect(FileManager.default.fileExists(atPath: CheckCoreSourceLayout.repoRoot.appendingPathComponent(gen).path), "\(name) generator \(gen) 없음")
            for src in parsed["swiftSources"] as? [String] ?? [] {
                #expect(FileManager.default.fileExists(atPath: CheckCoreSourceLayout.repoRoot.appendingPathComponent(src).path), "\(src) 없음")
            }
        }
        #expect(FileManager.default.fileExists(atPath: CheckCoreSourceLayout.repoRoot.appendingPathComponent(Self.generator).path),
                "generator 경로가 이 파일이 아니다")
        let dir = CheckCoreSourceLayout.repoRoot.appendingPathComponent(Self.folder, isDirectory: true)
        if ProcessInfo.processInfo.environment[Self.writeEnv] == "1" {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for (name, text) in docs { try Data(text.utf8).write(to: dir.appendingPathComponent(name), options: .atomic) }
            Issue.record("골든 열한 장을 다시 썼다 — \(Self.writeEnv) 없이 한 번 더 돌려 비교 모드 초록을 확인하라")
            return
        }
        let onDisk = (try? FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }) ?? []
        #expect(Set(onDisk) == Set(docs.keys), "골든 폴더 파일 목록이 다르다: \(onDisk.sorted())")
        for (name, text) in docs {
            let saved = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            #expect(saved == text, "\(name) 이 엔진이 지금 내는 값과 다르다 — 엔진 판 번호를 올릴 일인지 보고, \(Self.writeEnv)=1 로 다시 써라")
        }
    }

    @Test("정규 JSON 쓰기 — 키 정렬 · 들여쓰기 2 · 빈 배열/객체 · 제어 문자 이스케이프 · 한글 그대로(파이썬 json.dumps 와 같은 바이트)")
    func canonicalWriterMatchesPythonBytes() {
        let v = J.object(["b": .array([.int(1), .string("가\"\\\n\u{01}")]), "a": .object([:]), "c": .array([]), "B": .bool(true)])
        // 파이썬: json.dumps({"b":[1,"가\"\\\n\x01"],"a":{},"c":[],"B":True}, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
        let expected = "{\n  \"B\": true,\n  \"a\": {},\n  \"b\": [\n    1,\n    \"가\\\"\\\\\\n\\u0001\"\n  ],\n  \"c\": []\n}\n"
        #expect(v.canonical == expected)
    }
}
