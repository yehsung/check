// 원본: 없음 — 아잉 탱크 1:1 골든 세 장(안드로이드 Kotlin 이식 · 세 기기 대조).
// 원본 코드: Sources/CheckCore/TankDuelEngine.swift · TankDuelRules.swift · TankDrive.swift(엔진) · LockstepWire.swift(장 v2) ·
// LockstepSession.swift · TankDuelLockstep.swift(되감기 · 자리 돌리기 · 판 행).
//
// 쓰는 곳: `contract/golden/tank-duel/*.json`(K1 형식 — 머리말 여덟 칸 · 정규 바이트).
// · duel-scripts: 대본 입력(걸음 · 자리로만 정해짐) 판 — 1초마다 지문 · 점수 걸음 · 끝 결과 · 끝 상태 값 전부. 엔진 대조의 정본.
// · wire: 장 v2 값 → 글자 · 버리는 장의 까닭.
// · lockstep: 탱크 통신 값 · 왕복 → D 표 · 판 행 검사 · 자리 돌리기 · 두 세션 짝 돌리기 판의 끝(지문 · 사슬 · 되감기 · 보낸 장 수).
// · 비교(기본): 돌려서 만든 바이트가 저장소 파일과 같아야 초록. 쓰기: `CHECK_TANK_DUEL_GOLDEN_WRITE=1` 이면 다시 쓰고 늘 빨강.
import Foundation
import Testing
import CheckCore

@Suite("GoldenExport games-tetris-minigame — 아잉 탱크 1:1(대본 판 · 장 v2 · 되감기 짝)")
struct GoldenExportTankDuel {
    typealias J = BumpSoccerGoldenJSON

    static let generator = "Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportTankDuel.swift"
    static let folder = "contract/golden/tank-duel"
    /// xplat 가지: `multiplatform/tools/golden-digest.py --check` 는 생성 시험 코드에 골든 이름이 **글자 리터럴 그대로** 있기를 본다
    /// (이 생성기는 이름을 `"tank-duel/\(name)"` 로 짜서 리터럴이 없다 — 축구 `GoldenExportBumpSoccer.goldenNames` 와 같은 처방).
    /// 아래 시험이 `documents()` 와 같은지 잰다.
    static let goldenNames: [String] = ["tank-duel/duel-scripts", "tank-duel/wire", "tank-duel/lockstep"]
    static let writeEnv = "CHECK_TANK_DUEL_GOLDEN_WRITE"
    static let budgetBytes = 200 * 1_024
    static let engineSources = ["Sources/CheckCore/TankDuelEngine.swift", "Sources/CheckCore/TankDuelRules.swift",
                                "Sources/CheckCore/TankDrive.swift", "Sources/CheckCore/TankRules.swift", "Sources/CheckCore/TankMath.swift"]

    static func document(_ name: String, sources: [String], spec: [String: J], cases: [J]) -> J {
        .object([
            "golden": .string("tank-duel/\(name)"), "schema": .int(1), "equivalence": .string("bit"),
            "generator": .string(generator), "swiftSources": .array(sources.map { .string($0) }),
            "platformSensitive": .bool(false), "spec": .object(spec), "cases": .array(cases),
        ])
    }

    static func obj(_ id: String, _ fields: [String: J]) -> J {
        var f = fields
        f["id"] = .string(id)
        return .object(f)
    }

    static func ints(_ v: [Int]) -> J { J.ints(v.map { Int64($0) }) }

    // MARK: duel-scripts.json

    struct ScriptCase {
        let id: String
        let seed: UInt64
        let mapIndex: Int?
        let key: UInt64
        let rules: TankDuelRules
        /// true = 두 자리 모두 아무것도 안 누름(0:0 → 연장 → 비김 갈래).
        var still = false
    }

    static let scriptCases: [ScriptCase] = {
        var out: [ScriptCase] = []
        for m in 0..<TankDuelMaps.all.count {
            out.append(ScriptCase(id: "map\(m)-short", seed: UInt64(100 + m), mapIndex: m, key: UInt64(7 + m), rules: TankDuelScript.shortRules))
        }
        out.append(ScriptCase(id: "standard-seed-map", seed: 0xC0FF_EE00_1234_5678, mapIndex: nil, key: 41, rules: .standard))
        out.append(ScriptCase(id: "standard-map2", seed: 9, mapIndex: 2, key: 43, rules: .standard))
        out.append(ScriptCase(id: "overtime-rules", seed: 77, mapIndex: 3, key: 47,
                              rules: TankDuelRules(targetScore: 9, regulationTicks: 900, overtimeTicks: 600, startIntroTicks: 30)))
        out.append(ScriptCase(id: "one-bounce-fast-fire", seed: 78, mapIndex: 1, key: 53,
                              rules: TankDuelRules(targetScore: 4, regulationTicks: 2_400, overtimeTicks: 600, startIntroTicks: 30,
                                                   shellBounces: 1, fireCool: 12, maxShells: 4)))
        out.append(ScriptCase(id: "still-overtime-draw", seed: 79, mapIndex: 5, key: 0,
                              rules: TankDuelRules(targetScore: 5, regulationTicks: 600, overtimeTicks: 300, startIntroTicks: 30), still: true))
        return out
    }()

    static func runScript(_ c: ScriptCase) -> (TankDuelEngine, [UInt64], [Int]) {
        var g = TankDuelEngine(seed: c.seed, rules: c.rules, mapIndex: c.mapIndex)
        let script: (Int64, Int) -> TankDuelInput = c.still ? { _, _ in .none } : TankDuelScript.brawl(key: c.key)
        var fps: [UInt64] = []
        var points: [Int] = []
        while !g.isFinished && g.tickNo < 60_000 {
            let t = Int64(g.tickNo + 1)
            g.step(script(t, 0), script(t, 1))
            if g.events.contains(.point) || g.events.contains(.trade) { points.append(g.tickNo) }
            if g.tickNo % 60 == 0 { fps.append(g.fingerprint) }
        }
        return (g, fps, points)
    }

    static func scriptsDoc() -> J {
        let cases: [J] = scriptCases.map { c in
            let (g, fps, points) = runScript(c)
            let r = g.result
            return obj(c.id, [
                "seed": .hex(c.seed), "mapIndex": .int(Int64(c.mapIndex ?? -1)), "resolvedMap": .int(Int64(g.mapIndex)),
                "scriptKey": .int(Int64(c.key)), "still": .bool(c.still), "rules": ints(c.rules.values),
                "fpEverySecond": J.hexes(fps), "pointTicks": ints(points),
                "endTick": .int(Int64(r?.tick ?? -1)), "scores": ints(r?.scores ?? []), "winner": .int(Int64(r.map { $0.winner ?? 2 } ?? -1)),
                "end": .int(Int64(r?.end.rawValue ?? 0)), "fingerprint": .hex(g.fingerprint), "finalValues": ints(g.fingerprintValues()),
            ])
        }
        return document("duel-scripts", sources: engineSources, spec: [
            "engine": .string("TankDuelEngine(seed, rules, mapIndex?) — mapIndex nil = seed % 6. step(a, b) one tick (1/60 s) for seat 0 and 1, integers only"),
            "script": .string("still = both seats send no input every tick. Otherwise brawl(key)(t, seat): seg = t / 12; r = mix64(key + 0x9E3779B97F4A7C15 * (2*seg + seat + 1)) (wrapping, SplitMix64 finalizer); move = [0, up 1, down 2, left 4, right 8, up|left 5, down|right 10, right 8][r & 7]; aim = (r >> 16) & 255 when (r >> 8) & 3 != 0 else none (keep); on t % 12 == 0: fire when ((r >> 24) & 1023) < 520, mine when ((r >> 34) & 1023) < 30. t is the tick being computed (1 for the first step)"),
            "rules": .string("rules values in fingerprint order: targetScore regulationTicks overtimeTicks startIntroTicks pointTicks respawnTicks overtimeIntroTicks turretStep shellBounces fireCool maxShells"),
            "outputs": .string("fpEverySecond = fingerprint (FNV-1a 64 over fingerprintValues) after every tick that is a multiple of 60, until the game ends; pointTicks = ticks whose events contain point or trade; end = TankDuelEnd raw (1 target 2 time 3 golden 4 draw 5 resign), winner 0/1, 2 = draw; finalValues = fingerprintValues() of the end state"),
        ], cases: cases)
    }

    // MARK: wire.json

    static func digits(_ v: [UInt16]) -> J { .string(v.map(String.init).joined(separator: " ")) }

    static func wireFrames() -> [(String, LockstepWireFrame)] {
        func f(_ side: Int64, _ seq: Int64, _ cur: Int64, _ g0: (Int64, [UInt16]), _ g1: (Int64, [UInt16]),
               _ k: LockstepCheckpoint? = nil) -> LockstepWireFrame {
            LockstepWireFrame(side: side, seq: seq, cur: cur, lead10: 5 - side * 9, echo: seq - 1, holdMs: 7 * seq % 50,
                              acks: [g0.0 - 1, g1.0 - 1], held: LockstepWireRun(start: g0.0, values: g0.1),
                              edge: LockstepWireRun(start: g1.0, values: g1.1), checkpoint: k, wireVersion: LockstepWireFrame.wideVersion)
        }
        func rep(_ v: UInt16, _ n: Int) -> [UInt16] { Array(repeating: v, count: n) }
        let aim = { (move: Int, a: Int) -> UInt16 in UInt16(TankDuelLockstep.tickInput(TankDuelInput(move: move, aim: a)).held) }
        var out: [(String, LockstepWireFrame)] = [
            ("empty", f(0, 1, 0, (1, []), (1, []))),
            ("countdown", f(1, 1, 0, (1, rep(0, 2)), (1, rep(0, 4)))),
            ("aim-sweep", f(0, 20, 300, (290, (0..<12).map { aim(TankInput.right, $0 * 6) }), (292, [0, 0, 1, 0, 0, 0, 0, 0, 0, 0]))),
            ("hold-and-fire", f(1, 33, 640, (630, rep(aim(TankInput.up | TankInput.left, 200), 10) + [0, 0]), (632, rep(0, 8) + [3, 0]))),
            ("max-value", f(0, 9, 90, (85, [8_191, 8_191, 0, 4_096]), (87, [2]), LockstepCheckpoint(tick: 60, fingerprint: 0xffff_0000_aaaa_5555))),
            ("clip-oldest", f(1, 400, 4_000, (3_800, rep(aim(8, 64), 100) + rep(aim(4, 192), 70)), (3_802, rep(0, 129) + [1]))),
        ]
        var r = SimRandom(20_261_218)
        for i in 0..<6 {
            var v0: [UInt16] = []
            let n0 = Int(r.next() % 141)
            while v0.count < n0 {
                let packed = TankDuelInput(move: Int(r.next() % 16), aim: r.next() % 3 == 0 ? nil : Int(r.next() % 256)).packed
                v0 += Array(repeating: UInt16(packed & 8_191), count: Int(1 + r.next() % 20))
            }
            v0 = Array(v0.prefix(n0))
            let v1: [UInt16] = (0..<Int(r.next() % 60)).map { _ in [0, 0, 0, 0, 0, 1, 2, 3][Int(r.next() % 8)] }
            let s0 = Int64(r.next() % 6_000) + 1, s1 = Int64(r.next() % 6_000) + 1
            let k = r.next() % 2 == 0 ? LockstepCheckpoint(tick: 60 * Int64(1 + r.next() % 90), fingerprint: r.next()) : nil
            out.append((String(format: "random-%02d", i), f(Int64(r.next() % 2), Int64(r.next() % 3_000) + 1, Int64(r.next() % 6_000),
                                                             (s0, v0), (s1, v1), k)))
        }
        return out
    }

    static let rejectEdits: [(String, String, String)] = [
        ("v1-frame-on-tank-channel", "{\"v\":2,", "{\"v\":1,"), ("v3", "{\"v\":2,", "{\"v\":3,"), ("held-8192", "\"7x3\"", "\"8192x3\""),
        ("held-leading-zero", "\"7x3\"", "\"07x3\""), ("held-five-digits", "\"7x3\"", "\"10000x3\""), ("edge-4", "\"2:2\"", "\"2:4\""),
        ("held-short", "\"7x3\"", "\"7x2\""), ("held-negative", "\"7x3\"", "\"-7x3\""),
    ]

    static var rejectBase: String {
        LockstepWire.encode(LockstepWireFrame(side: 1, seq: 4, cur: 40, lead10: 0, echo: 3, holdMs: 1, acks: [30, 31],
                                              held: LockstepWireRun(start: 31, values: [7, 7, 7]),
                                              edge: LockstepWireRun(start: 32, values: [0, 0, 2]), wireVersion: 2))
    }

    static func wireDoc() -> J {
        var cases: [J] = wireFrames().map { id, f in
            let c0 = LockstepWire.clipped(f.held), c1 = LockstepWire.clipped(f.edge)
            var fields: [String: J] = [
                "side": .int(f.side), "seq": .int(f.seq), "cur": .int(f.cur), "lead10": .int(f.lead10), "echo": .int(f.echo),
                "holdMs": .int(f.holdMs), "acks": J.ints(f.acks),
                "held": .object(["start": .int(f.held.start), "values": digits(f.held.values)]),
                "edge": .object(["start": .int(f.edge.start), "values": digits(f.edge.values)]),
                "clipped": .bool(c0 != f.held || c1 != f.edge), "text": .string(LockstepWire.encode(f)),
            ]
            if let k = f.checkpoint { fields["checkpoint"] = .object(["tick": .int(k.tick), "fp": .hex(k.fingerprint)]) }
            return obj(id, fields)
        }
        let base = rejectBase
        cases.append(obj("reject-base", ["text": .string(base), "reject": .string("accepted")]))
        for (id, from, to) in rejectEdits {
            let text = base.replacingOccurrences(of: from, with: to)
            let why: String
            switch LockstepWire.decode(text: text, wireVersion: 2) {
            case .success: why = "accepted"
            case .failure(let w): why = w.rawValue
            }
            cases.append(obj("reject-" + id, ["text": .string(text), "reject": .string(why)]))
        }
        return document("wire", sources: ["Sources/CheckCore/LockstepWire.swift"], spec: [
            "frame": .string("same text as bump-soccer wire v1 (key order, no spaces, RLE / sparse, oldest 128 per stream) except v = 2 and stream 0 values 0..8191; topic ls:tank_duel:<match uuid lowercase>, event 'in'"),
            "streams": .string("stream 0 = held: packed % 8192 = move bits 0..3 (1 up 2 down 4 left 8 right) | aim << 4 (bits 4..11) | aim valid (bit 12); RLE tokens 'v' or 'vxn' with v 0..8191 (no leading zero, at most 4 digits). stream 1 = new presses packed / 8192 (1 fire, 2 mine, 3 both), sparse 'i:v' with v 1..3"),
            "decode": .string("strict like v1; the tank channel accepts only v == 2 (a v1 frame is 'version'); a v1 channel rejects v == 2 the same way"),
            "cases": .string("frame cases: fields -> text (encode); values listed space separated. reject cases: text -> reason ('accepted' = decodes)"),
        ], cases: cases)
    }

    // MARK: lockstep.json

    struct PairRun {
        let id: String
        let seed: Int64
        let key: UInt64
        let delayABms: Int64
        let delayBAms: Int64
        var blockBA: (Int64, Int64)?
        var fps: Double = 60
        var net: (Int64, Int64) = (2, 4)
    }

    static let pairRuns: [PairRun] = [
        PairRun(id: "pair-0ms", seed: 5, key: 3, delayABms: 0, delayBAms: 0),
        PairRun(id: "pair-50-70ms", seed: 5, key: 3, delayABms: 50, delayBAms: 70),
        PairRun(id: "pair-110-130ms-d4", seed: 6, key: 5, delayABms: 110, delayBAms: 130, net: (4, 6)),
        PairRun(id: "pair-block-1s", seed: 7, key: 9, delayABms: 30, delayBAms: 30, blockBA: (3_000, 4_000)),
        PairRun(id: "pair-120hz-block-2s", seed: 8, key: 11, delayABms: 40, delayBAms: 40, blockBA: (5_000, 7_000), fps: 120),
    ]

    static func runPair(_ p: PairRun) -> TankLockstepPair {
        let config = TankDuelLockstep.config(inputDelay: p.net.0, edgeDelay: p.net.1, rollbackMax: TankDuelLockstep.rollbackMax,
                                             sendHz: TankDuelLockstep.sendHz)!
        var pair = TankLockstepPair(seed: p.seed, config: config, fps: p.fps, script: TankDuelScript.brawl(key: p.key))
        pair.delayAB = Double(p.delayABms) / 1_000
        pair.delayBA = Double(p.delayBAms) / 1_000
        while pair.now < 200 && !(pair.a.isPeerCaughtUp && pair.b.isPeerCaughtUp) {
            if let b = p.blockBA { pair.blockBA = pair.now * 1_000 >= Double(b.0) && pair.now * 1_000 < Double(b.1) }
            pair.step()
        }
        return pair
    }

    static func lockstepDoc() -> J {
        let s = TankDuelLockstep.standardConfig
        var cases: [J] = [
            obj("config-tank", [
                "inputDelay": .int(s.inputDelay), "edgeDelay": .int(s.edgeDelay), "rollbackMax": .int(s.rollbackMax), "sendHz": .int(s.sendHz),
                "tickHz": .int(s.tickHz), "checkpointEvery": .int(s.checkpointEvery), "wireVersion": .int(s.wireVersion),
                "resyncGapTicks": .int(s.resyncGapTicks), "syncMaxSlowPerStep": .int(s.syncMaxSlowPerStep),
                "smoothSnapPoints": .int(Int64(s.smoothSnapPoints)), "maxTicksPerFrame": .int(s.maxTicksPerFrame),
                "heldMax": .int(Int64(s.heldMax)), "edgeMax": .int(Int64(s.edgeMax)), "pointsPerCell": .int(Int64(TankDuelLockstep.pointsPerCell)),
            ]),
        ]
        let rtts: [Int64] = [0, 50, 100, 200, 233, 234, 250, 266, 267, 280, 300, 1_000, 60_000]
        let chosen = rtts.map { TankDuelLockstep.delays(rttP90Ms: $0) }
        cases.append(obj("delays", ["rttP90Ms": J.ints(rtts), "inputDelay": J.ints(chosen.map { $0.input }),
                                    "edgeDelay": J.ints(chosen.map { $0.edge })]))
        let id = "6F1C0A7E-1111-4222-8333-944455556666"
        cases.append(obj("topic", ["matchID": .string(id), "topic": .string(TankDuelLockstep.topic(matchID: id) ?? "")]))
        let std = TankDuelRules.standard.values.map { Int64($0) }
        let rows: [(String, [Int64?])] = [
            ("rules-standard", std), ("rules-missing-cool", Array(std[0..<9]) + [nil, std[10]]),
            ("rules-target-0", [0] + Array(std[1...])), ("rules-shells-9", Array(std[0..<10]) + [9]),
        ]
        for (rid, v) in rows {
            let ok = TankDuelLockstep.rules(targetScore: v[0], regulationTicks: v[1], overtimeTicks: v[2], startIntroTicks: v[3],
                                            pointTicks: v[4], respawnTicks: v[5], overtimeIntroTicks: v[6], turretStep: v[7],
                                            shellBounces: v[8], fireCool: v[9], maxShells: v[10]) != nil
            cases.append(obj(rid, ["row": .string(v.map { $0.map(String.init) ?? "null" }.joined(separator: " ")), "accepted": .bool(ok)]))
        }
        let seat = TankDuelSeat(side: 1)
        let screenMoves = [1, 2, 4, 8, 5, 10, 15]
        cases.append(obj("seat-1", [
            "screenMove": ints(screenMoves), "engineMove": ints(screenMoves.map { seat.engineMove(screen: $0) }),
            "screenAim": ints([0, 1, 64, 127, 128, 255]), "engineAim": ints([0, 1, 64, 127, 128, 255].map { seat.engineAim(screen: $0) }),
            "screenCell": ints([0, 1, 13, 71, 142]), "engineCell": ints([0, 1, 13, 71, 142].map { seat.engineCell(screen: $0) }),
            "engineX": ints([0, 1_024, 6_656, 13_312]), "screenX": ints([0, 1_024, 6_656, 13_312].map { seat.screenX(engine: $0) }),
        ]))
        for p in pairRuns {
            let r = runPair(p)
            guard let fa = r.a.final, let fb = r.b.final, let ra = TankDuelReport(fa) else {
                cases.append(obj(p.id, ["error": .string("not finished")]))
                continue
            }
            var input: [String: J] = ["seed": .int(p.seed), "scriptKey": .int(Int64(p.key)), "fps": .int(Int64(p.fps)),
                                      "delayMs": J.ints([p.delayABms, p.delayBAms]), "net": J.ints([p.net.0, p.net.1])]
            if let b = p.blockBA { input["blockBAms"] = J.ints([b.0, b.1]) }
            let pointTicks = r.confirmedA.filter { $0.1.contains(.point) || $0.1.contains(.trade) }.map { $0.0 }
            cases.append(obj(p.id, [
                "input": .object(input), "endTick": .int(fa.endTick), "fingerprint": .hex(fa.fingerprint), "chain": .hex(fa.chain),
                "checkpoints": .int(Int64(fa.checkpointCount)), "scores": J.ints([ra.scoreL, ra.scoreR]), "winner": .string(ra.winnerSide),
                "reason": .string(ra.reason), "pointTicksA": J.ints(pointTicks),
                "sameOnB": .bool(fb.fingerprint == fa.fingerprint && fb.chain == fa.chain && fb.endTick == fa.endTick),
                "rollbacks": J.ints([Int64(r.a.stats.rollbacks), Int64(r.b.stats.rollbacks)]),
                "maxRollbackDepth": J.ints([r.a.stats.maxRollbackDepth, r.b.stats.maxRollbackDepth]),
                "framesSent": J.ints([Int64(r.a.stats.framesSent), Int64(r.b.stats.framesSent)]),
                "stallFrames": J.ints([Int64(r.a.stats.stallFrames), Int64(r.b.stats.stallFrames)]),
            ]))
        }
        return document("lockstep", sources: ["Sources/CheckCore/LockstepSession.swift", "Sources/CheckCore/TankDuelLockstep.swift"]
            + engineSources, spec: [
            "session": .string("the shared lockstep session of bump-soccer/lockstep.json with the tank config: tickHz 60 (target = floor(now*60) - slow), checkpoint every 60 ticks, wire v2, resyncGap 30, syncMaxSlowPerStep 2, smoothing snap 66 pt (3 cells of 22 pt)"),
            "streams": .string("TankDuelInput.packed split: stream 0 = packed & 8191 at k + D (predict last), stream 1 = (packed >> 13) & 3 at k + De (predict 0)"),
            "delays": .string("need = ceil((rttP90 * 20 + 1000) * 60 / (2000 * 20)); D = clamp(need - 6, 2, 5); De = D + 2"),
            "rules-row": .string("rules accepted when target 1..20, regulation 600..36000, overtime 0..7200, startIntro/point/respawn/overtimeIntro 1..600, turretStep 1..128, bounces 0..8, fireCool 1..600, maxShells 1..8"),
            "seat": .string("seat 1 sees the board turned 180 degrees: up<->down, left<->right, aim + 128 (mod 256), cell i -> 142 - i, x -> 13312 - x, y -> 11264 - y"),
            "pair": .string("TankLockstepPair: two sessions (seed, rules short = target 3, regulation 1800, overtime 600, startIntro 60), now += 1/fps from 0, each step hand over frames with release <= now + 1e-9, a.frame then b.frame with local input = brawl(key)(k, seat), outgoing frames go through text (v2) and are queued with release = now + delay; blockBAms drops b->a frames in [from, until) of now ms; stop when both final and peer caught up"),
        ], cases: cases)
    }

    static func documents() -> [String: String] {
        ["duel-scripts.json": scriptsDoc().canonical, "wire.json": wireDoc().canonical, "lockstep.json": lockstepDoc().canonical]
    }

    @Test("골든 세 장: K1 머리말 · id 겹침 없음 · 합 200KB 안 · 대본 판이 모두 끝나고 점수가 난다 · 저장소 파일과 바이트가 같다")
    func goldenFilesMatch() throws {
        let docs = Self.documents()
        #expect(Set(docs.keys.map { "tank-duel/" + $0.replacingOccurrences(of: ".json", with: "") }) == Set(Self.goldenNames),
                "이름 리터럴 목록(golden-digest 판정용)이 documents() 와 다르다")
        let total = docs.values.reduce(0) { $0 + $1.utf8.count }
        #expect(total < Self.budgetBytes, "골든 합 \(total) 바이트")
        for (name, text) in docs {
            let parsed = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            let cases = try #require(parsed["cases"] as? [[String: Any]])
            let ids = cases.compactMap { $0["id"] as? String }
            #expect(Set(ids).count == cases.count && !ids.isEmpty, "\(name) id")
            #expect(!text.contains("\"error\""), "\(name) 에 끝나지 않은 판")
        }
        var ends = Set<Int>()
        for c in Self.scriptCases {
            let (g, _, points) = Self.runScript(c)
            #expect(g.isFinished, "\(c.id) 가 안 끝났다")
            #expect(c.still || !points.isEmpty, "\(c.id) 에서 점수가 한 번도 안 났다")
            if let e = g.result?.end { ends.insert(e.rawValue) }
        }
        #expect(ends.contains(TankDuelEnd.target.rawValue) && ends.contains(TankDuelEnd.time.rawValue)
                    && ends.contains(TankDuelEnd.draw.rawValue), "끝 갈래 \(ends.sorted())")
        let dir = CheckCoreSourceLayout.repoRoot.appendingPathComponent(Self.folder, isDirectory: true)
        if ProcessInfo.processInfo.environment[Self.writeEnv] == "1" {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for (name, text) in docs { try Data(text.utf8).write(to: dir.appendingPathComponent(name), options: .atomic) }
            Issue.record("탱크 1:1 골든을 다시 썼다 — \(Self.writeEnv) 없이 한 번 더 돌려 비교 모드 초록을 확인하라")
            return
        }
        for (name, text) in docs {
            let saved = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            #expect(saved == text, "\(name) 이 지금 값과 다르다 — \(Self.writeEnv)=1 로 다시 써라(엔진을 바꿨으면 세 기기 함께)")
        }
    }
}
