// 원본: 없음 — 아잉 탱크 골든 생성 시험(설계서 .claude/minigames-1206/tank/SPEC-v0.1.md §9.8 · 이름은 v2/SPEC-v0.2-DELTA.md).
// 원본 엔진: Sources/CheckCore/TankMath.swift · TankStages.swift · TankRules.swift · TankAI.swift.
//
// 쓰는 곳: `contract/golden/tank/*.json` 일곱 장(12-08 막대 조각 bars 더함 · K1 꼴 — 머리말 여덟 칸 · 정규 바이트). 안드로이드 Kotlin 이식이 이 다섯 장으로
// 비트 같음을 잰다. 64비트 값(지문 · 난수 상태)은 모두 '0x' + 16자리 글자 — JSON 숫자는 ±2^53 안만 쓴다(Kotlin `Long` 주의).
// · rules.json    — 수치 · 종류 표 · 각도 표 Q/T · dir 256 · index 표본 · diff · 포탄 속도 벡터 · 나가는 자리 표본(§9.8) · 난수 · FNV ·
//                   점수 · 입력 · 사건 비트 · 지문 칸 순서
// · stages.json   — 20판 지도 글자 · 푼 결과 · 판 시작 지문과 지문 값 전부(씨앗 0xC0FFEE)
// · scripted.json — 이름 붙은 대본 여덟(§9.8): 입력 · 60틱마다 지문 · 걸음 접기 · 끝 상태
// · scenes.json   — 경계 장면 29: 장면 판 · 끼워 넣기 · 30틱마다 지문 · 사건 틱 목록 · 걸음 접기
// · runs.json     — 봇 20(1~20번째 판 시작) · 막 누름 10: 입력 · 600틱마다 지문 · 걸음 접기
// · review.json   — 검토 갈래: 경계 장면 40(둘째 참조 ref2 로 확인 · 60틱마다 지문 · 사건 틱 목록) + 1→20 한 번에(씨앗 0xA11CE ·
//                   20판을 모두 깨고 결과까지 · 600틱마다 지문). 다섯 장은 20판 가운데 아홉 판만 깨는 길을 지났다.
// · 비교(기본): 엔진을 **돌려서** 만든 바이트가 저장소 파일과 같아야 초록.
// · 쓰기: `CHECK_TANK_GOLDEN_WRITE=1` 이면 다시 쓰고 **늘 빨강으로 끝난다**(비교 모드로 한 번 더 돌려 초록을 봐야 한다).
// 같은 다섯 장을 파이썬 참조(`tank/scratch-engine-5n3E/py/verify_golden.py`)가 엔진을 보지 않고 다시 돌려 맞춰 봤고, review.json 과
// rules.json 의 속도 · 나가는 자리 표본은 둘째 참조(`tank/scratch-engine-review-Cy5z/py/verify_review.py`)가 맞춰 봤다.
import Foundation
import Testing
@testable import CheckCore

/// 정규 바이트 JSON(파이썬 `json.dumps(v, indent=2, sort_keys=True, ensure_ascii=False) + "\n"` 과 같은 바이트).
enum TankGoldenJSON: Equatable {
    case object([String: TankGoldenJSON])
    case array([TankGoldenJSON])
    case string(String)
    case int(Int)
    case bool(Bool)

    static func hex(_ v: UInt64) -> TankGoldenJSON { .string("0x" + TankScript.hex(v)) }
    static func ints(_ values: [Int]) -> TankGoldenJSON { .string(values.map(String.init).joined(separator: " ")) }
    static func hexes(_ values: [UInt64]) -> TankGoldenJSON { .string(values.map { "0x" + TankScript.hex($0) }.joined(separator: " ")) }

    var canonical: String {
        var out = ""
        Self.write(self, level: 0, into: &out)
        return out + "\n"
    }

    private static func pad(_ level: Int, _ out: inout String) { out += String(repeating: " ", count: level * 2) }

    private static func write(_ v: TankGoldenJSON, level: Int, into out: inout String) {
        switch v {
        case .bool(let b): out += b ? "true" : "false"
        case .int(let n):
            if abs(n) >= (1 << 53) { Issue.record("JSON 숫자는 ±2^53 안 — 넘으면 0x 글자로: \(n)") }
            out += String(n)
        case .string(let s): writeString(s, &out)
        case .array(let items):
            if items.isEmpty {
                out += "[]"
                return
            }
            out += "[\n"
            for (i, item) in items.enumerated() {
                pad(level + 1, &out)
                write(item, level: level + 1, into: &out)
                out += i + 1 < items.count ? ",\n" : "\n"
            }
            pad(level, &out)
            out += "]"
        case .object(let members):
            if members.isEmpty {
                out += "{}"
                return
            }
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
            case 0x0A: out += "\\n"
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

@Suite("GoldenExport tank — 아잉 탱크(규칙 · 20판 · 이름 대본 8 · 경계 장면 29 · 봇 30 · 검토 41)")
struct GoldenExportTank {
    typealias J = TankGoldenJSON

    static let generator = "Tests/checkTests/GoldenExport/tank/GoldenExportTank.swift"
    static let engineSources = ["Sources/CheckCore/TankMath.swift", "Sources/CheckCore/TankStages.swift",
                                "Sources/CheckCore/TankRules.swift", "Sources/CheckCore/TankAI.swift"]
    static let folder = "contract/golden/tank"
    /// golden-digest(`multiplatform/tools/golden-digest.py`)는 생성 시험 코드(주석 밖)에 골든 이름이 **글자 리터럴 그대로** 있기를 본다
    /// (이 생성기는 이름을 `"tank/\(name)"` 로 짜서 리터럴이 없다). 이 파일이 내는 일곱 장의 이름 — 아래 시험이 `documents()` 와 같은지 잰다.
    /// (아직 `goldenEmit(GoldenFile(…))` 꼴이 아니라 `scripts/golden-export.sh` 영수증이 없다 — 맥에서 그 꼴로 옮기는 것이 남은 일.)
    static let goldenNames: [String] = [
        "tank/rules", "tank/stages", "tank/scripted", "tank/scenes", "tank/runs", "tank/review", "tank/bars",
    ]
    static let writeEnv = "CHECK_TANK_GOLDEN_WRITE"
    /// 일곱 장 합 예산 — 앱에 싣지 않는 시험 자료(안드로이드 골든 묶음 14MiB 안).
    static let budgetBytes = 240 * 1_024

    static func document(_ name: String, spec: [String: J], cases: [J], sources: [String] = engineSources) -> J {
        .object([
            "golden": .string("tank/\(name)"), "schema": .int(1), "equivalence": .string("bit"),
            "generator": .string(generator), "swiftSources": .array(sources.map { .string($0) }),
            "platformSensitive": .bool(false), "spec": .object(spec), "cases": .array(cases),
        ])
    }

    static func obj(_ id: String, _ fields: [String: J]) -> J {
        var f = fields
        f["id"] = .string(id)
        return .object(f)
    }

    // MARK: rules

    static func rulesDoc() -> J {
        typealias K = TankConst
        let constants: [String: Int] = [
            "cell": K.cell, "cols": K.cols, "rows": K.rows, "ticksPerSecond": K.ticksPerSecond,
            "introTicks": K.introTicks, "clearTicks": K.clearTicks, "hitTicks": K.hitTicks, "allClearTicks": K.allClearTicks,
            "overTicks": K.overTicks, "timeLimit": K.timeLimit, "timeWarnFrom": K.timeWarnFrom, "lives": K.lives, "lastStage": K.lastStage,
            "meRadius": K.meRadius, "meSpeed": K.meSpeed, "meDiagonal": K.meDiagonal, "meSlow": K.meSlow, "meSlowDiagonal": K.meSlowDiagonal,
            "meShellSpeed": K.meShellSpeed, "meMaxShells": K.meMaxShells, "meCool": K.meCool, "meBounces": K.meBounces,
            "fireBuffer": K.fireBuffer, "assistOffset": K.assistOffset, "assistStep": K.assistStep,
            "shellHalf": K.shellHalf, "muzzleGap": K.muzzleGap, "shooterImmune": K.shooterImmune, "reflectImmune": K.reflectImmune,
            "shellLife": K.shellLife, "shellPair": K.shellPair, "aimTolerance": K.aimTolerance, "tripleSpread": K.tripleSpread,
            "shieldFront": K.shieldFront, "mineFuse": K.mineFuse, "mineHalf": K.mineHalf, "mineReach": K.mineReach,
            "mineLastSecond": K.mineLastSecond, "stickyEvery": K.stickyEvery, "stickyLife": K.stickyLife, "stickyMax": K.stickyMax,
            "buildEvery": K.buildEvery, "buildTicks": K.buildTicks, "buildMax": K.buildMax, "buildNear": K.buildNear,
            "callEvery": K.callEvery, "callPrep": K.callPrep, "callTicks": K.callTicks, "callReach": K.callReach,
            "ramStraight": K.ramStraight, "ramToward": K.ramToward, "ramPause": K.ramPause, "bossInvuln": K.bossInvuln,
            "bossBonus": K.bossBonus, "bossNear": K.bossNear, "bossFar": K.bossFar, "bossShellSpeed2": K.bossShellSpeed2,
            "summonEvery": K.summonEvery, "summonMax": K.summonMax, "ghostTicks": K.ghostTicks, "ghostArm": K.ghostArm,
            "ghostNear": K.ghostNear, "stageScore": K.stageScore, "timeCap": K.timeCap, "maxScore": K.maxScore,
        ]
        var cases: [J] = [obj("constants", constants.mapValues { .int($0) })]
        for kind in TankKind.allCases {
            let s = kind.spec
            cases.append(obj("kind-\(kind.key)", [
                "raw": .int(kind.rawValue), "letter": .string(String(kind.letter)), "radius": .int(s.radius), "speed": .int(s.speed),
                "period": .int(s.period), "rotation": .int(s.rotation), "cool": .int(s.cool), "maxShells": .int(s.maxShells),
                "shellSpeed": .int(s.shellSpeed), "bounces": .int(s.bounces), "jitter": .int(s.jitter), "fireChance": .int(s.fireChance),
                "wanders": .bool(kind.wanders), "gathers": .bool(kind.gathers),
            ]))
        }
        cases.append(obj("tables", ["q": J.ints(TankMath.q), "t": J.ints(TankMath.t)]))
        cases.append(obj("dir", ["x": J.ints((0..<256).map { TankMath.dir($0).x }), "y": J.ints((0..<256).map { TankMath.dir($0).y }),
                                 "wrap": J.ints([-1, 256, -257, 511].map { TankMath.dir($0).x * 10_000 + TankMath.dir($0).y })]))
        // index 표본 512: SplitMix64(0x7A4C) 로 dx · dy ∈ [−3000, 3000], 앞 8개는 축 · 0 벡터
        var r = TankRandom(state: 0x7A4C)
        var dxs = [0, 5, 0, -5, 0, 1000, -1000, 3]
        var dys = [0, 0, 5, 0, -5, 1000, 1000, -7]
        while dxs.count < 512 {
            dxs.append(r.roll(6001) - 3000)
            dys.append(r.roll(6001) - 3000)
        }
        cases.append(obj("index", ["previous": .int(77), "dx": J.ints(dxs), "dy": J.ints(dys),
                                   "k": J.ints(zip(dxs, dys).map { TankMath.index($0, $1, previous: 77) })]))
        // 포탄 속도 벡터 · 나가는 자리(§9.8): 음수를 1024 로 나눌 때 0 쪽 버림(Kotlin `Long /` — `shr 10` 이 아니다).
        // k = j·4 + j%4 — 64 방향이 네 나머지를 모두 지난다.
        let ks = (0..<64).map { $0 * 4 + $0 % 4 }
        let speeds = Array(Set(TankKind.allCases.map(\.spec.shellSpeed).filter { $0 > 0 } + [K.bossShellSpeed2])).sorted()
        cases.append(obj("velocity", ["k": J.ints(ks), "speeds": J.ints(speeds),
                                      "vx": .array(speeds.map { s in J.ints(ks.map { s * TankMath.dir($0).x / K.cell }) }),
                                      "vy": .array(speeds.map { s in J.ints(ks.map { s * TankMath.dir($0).y / K.cell }) })]))
        let offsets = Array(Set(TankKind.allCases.map { $0.spec.radius + K.muzzleGap })).sorted()
        cases.append(obj("muzzle", ["k": J.ints(ks), "offsets": J.ints(offsets),
                                    "dx": .array(offsets.map { o in J.ints(ks.map { o * TankMath.dir($0).x / K.cell }) }),
                                    "dy": .array(offsets.map { o in J.ints(ks.map { o * TankMath.dir($0).y / K.cell }) })]))
        let wants = (0..<64).map { ($0 * 37) % 256 }
        let curs = (0..<64).map { ($0 * 91 + 13) % 256 }
        cases.append(obj("diff", ["want": J.ints(wants), "current": J.ints(curs), "d": J.ints(zip(wants, curs).map { TankMath.diff($0, $1) })]))
        for (seed, stage, attempt) in [(UInt64(0), 1, 0), (0x0123_4567_89AB_CDEF, 7, 2), (0xFFFF_FFFF_FFFF_FFFF, 20, 9)] {
            var g = TankRandom(runSeed: seed, stage: stage, attempt: attempt)
            let state = g.state
            let outs = (0..<4).map { _ in g.next() }
            var h = TankRandom(runSeed: seed, stage: stage, attempt: attempt)
            let rolls = [100, 7, 256, 1, 3, 1000].map { h.roll($0) }
            cases.append(obj("random-\(stage)-\(attempt)", ["runSeed": J.hex(seed), "stage": .int(stage), "attempt": .int(attempt),
                                                            "state": J.hex(state), "next4": J.hexes(outs),
                                                            "rollsOf": J.ints([100, 7, 256, 1, 3, 1000]), "rolls": J.ints(rolls)]))
        }
        for (i, vals) in [[], [0], [1, -1, 0x7FFF_FFFF, -(1 << 40)], [13_312, 11_264, -1, 255]].enumerated() {
            var h = TankFNV()
            for v in vals { h.add(v) }
            cases.append(obj("fnv-\(i)", ["values": J.ints(vals), "fnv": J.hex(h.value)]))
        }
        var scores: [J] = []
        for (s, t) in [(0, 0), (0, 999), (1, 0), (1, 5), (1, 6), (5, 600_000), (13, 5004), (20, 0), (20, 599_994), (20, 1 << 40)] {
            let v = K.score(clearedStage: s, groupTicks: t)
            let d = K.decode(score: v)
            scores.append(.string("\(s) \(t) \(v) \(d.stage) \(d.deciseconds) \(TankScoreText.score(v))"))
        }
        cases.append(obj("score", ["rows": .array(scores)]))
        cases.append(obj("input", ["up": .int(TankInput.up), "down": .int(TankInput.down), "left": .int(TankInput.left),
                                   "right": .int(TankInput.right), "aimShift": .int(4), "aimValid": .int(TankInput.aimValid),
                                   "fire": .int(TankInput.fire), "mine": .int(TankInput.mine)]))
        let eventNames = ["fire", "fizzle", "enemyFire", "bounce", "blockBroken", "shellsCollide", "mineArmed", "mineBoom", "enemyDown",
                          "bossHit", "bossShrug", "reflect", "meHit", "timeUp", "stageStart", "stageClear", "allClear", "gameOver",
                          "checkpoint", "stickyDrop", "blockPlacing", "blockPlaced", "callerRing", "meetingStart", "minionSummon",
                          "rammerTurn", "shellFizzled", "result", "placingFailed"]
        let eventValues: [TankEvents] = [.fire, .fizzle, .enemyFire, .bounce, .blockBroken, .shellsCollide, .mineArmed, .mineBoom,
                                         .enemyDown, .bossHit, .bossShrug, .reflect, .meHit, .timeUp, .stageStart, .stageClear,
                                         .allClear, .gameOver, .checkpoint, .stickyDrop, .blockPlacing, .blockPlaced, .callerRing,
                                         .meetingStart, .minionSummon, .rammerTurn, .shellFizzled, .result, .placingFailed]
        var ev: [String: J] = [:]
        for (n, e) in zip(eventNames, eventValues) { ev[n] = .int(Int(e.rawValue)) }
        cases.append(obj("events", ev))
        var ph: [String: J] = [:]
        for p in TankPhase.allCases { ph["\(p)"] = .int(p.rawValue) }
        cases.append(obj("phases", ph))
        cases.append(obj("fingerprint", [
            "header": .string(TankEngine.headerFieldNames.joined(separator: " ")),
            "unit": .string(TankEngine.unitFieldNames.joined(separator: " ")),
            "shell": .string(TankEngine.shellFieldNames.joined(separator: " ")),
            "mine": .string(TankEngine.mineFieldNames.joined(separator: " ")),
            "sticky": .string(TankEngine.stickyFieldNames.joined(separator: " ")),
        ]))
        return document("rules", spec: [
            "dir": "x · y = TankMath.dir(k), k = 0…255; wrap = x·10000 + y of dir(−1), dir(256), dir(−257), dir(511)",
            "index": "k = index(dx, dy, previous) — first 8 hand-picked (zero vector → previous), the rest from SplitMix64(state 0x7A4C).roll(6001) − 3000",
            "velocity": "vx[i][j] = speeds[i] · dir(k[j]).x / 1024, vy likewise (division truncates toward zero — not an arithmetic shift); speeds = every kind's shell speed + boss phase-2 speed; k[j] = j·4 + j%4",
            "muzzle": "dx[i][j] = offsets[i] · dir(k[j]).x / 1024 (truncate toward zero); offsets = tank radius + muzzleGap; shell starts at tank centre + (dx, dy)",
            "random": "state = runSeed + stage·0x9E3779B97F4A7C15 + attempt·0xD1B54A32D192ED03 (wrapping); next = SplitMix64; roll(n) = (next >>> 33) % n",
            "fnv": "FNV-1a 64 over each value as 8 little-endian bytes (two's complement)",
            "score": "rows: 'cleared groupTicks score decodeStage decodeDeciseconds text…'",
            "fingerprint": "values in order: header 14 · cells 143 · sticky count + 3 each · tank count + 27 each · shell count + 11 each · mine count + 6 each; rng = state as signed 64",
        ].mapValues { J.string($0) }, cases: cases)
    }

    // MARK: stages

    static func stagesDoc() -> J {
        var cases: [J] = []
        for def in TankStages.all {
            let layout = def.parse()!
            var g = TankEngine(seed: 0xC0FFEE, startStage: def.number)
            g.start()
            cases.append(obj("stage-\(def.number)", [
                "number": .int(def.number), "line": .string(def.line), "rows": .array(def.rows.map { .string($0) }),
                "bossHP": .int(def.bossHP), "bossPhase2": .bool(def.bossPhase2), "me": .int(layout.me),
                "enemies": .string(layout.enemies.map { "\($0.kind.letter)@\($0.cell)" }.joined(separator: " ")),
                "spawns": J.ints(layout.spawns), "checkpoint": .int(TankStages.checkpoint(containing: def.number)),
                "startFingerprint": J.hex(g.fingerprint), "startValues": J.ints(g.fingerprintValues()),
            ]))
        }
        return document("stages", spec: [
            "letters": "'.' floor 0 · B 1 · K 2 · M 3 · P breakable 4 · '@' me · s minion spawn (floor) · z c r w n u h f X enemies; cell = y·13 + x",
            "start": "new engine(seed 0xC0FFEE, startStage = number), start() — fingerprint and all fingerprint values at intro tick 0",
        ].mapValues { J.string($0) }, cases: cases)
    }

    // MARK: 막대 벽 조각(12-08)

    /// 20판 막대(K) 칸마다 그릴 조각 — 맥 · 아이폰 · 안드로이드 화면이 같은 규칙(TankBarRule). 파이썬 참조
    /// (.claude/minigames-1206/tank/bars-1208/gen_bars_golden.py)가 지도 글자만 보고 낸 값과 같다.
    static func barsDoc() -> J {
        var cases: [J] = []
        for def in TankStages.all {
            let cells = def.parse()!.cells
            let bars = cells.indices.compactMap { c in TankBarRule.piece(cells: cells, at: c).map { "\(c):\($0.code)" } }
            cases.append(obj("stage-\(def.number)", ["number": .int(def.number), "bars": .string(bars.joined(separator: " "))]))
        }
        return document("bars", spec: [
            "pieces": "cell:code, cell = y·13 + x. end-h = west end as drawn · end-h-flip = east end (mirror left-right) · mid-h = middle · end-v = top end (image turned 90° clockwise) · end-v-flip = bottom end (turned, then mirror top-bottom) · mid-v = middle turned · single = lone K drawn as block_solid",
            "rule": "K with a K left or right is horizontal (corner cells count as horizontal), else vertical if a K above or below, else single; both neighbours on its axis = mid, else end; end-*-flip when the joined neighbour is on the low side (left / above)",
        ].mapValues { J.string($0) }, cases: cases, sources: ["Sources/CheckCore/TankStages.swift", "Sources/CheckCore/TankBarPieces.swift"])
    }

    // MARK: 대본

    static func scriptCase(_ c: TankScript, every: Int, must: String? = nil, eventList: Bool = false) -> J {
        let run = c.run(every: every)
        let g = run.engine
        let ev = run.eventsFold
        var f: [String: J] = [
            "seed": J.hex(c.seed), "start": .int(c.start), "scene": .bool(c.scene),
            "sets": .array(c.sets.map { .string($0.joined(separator: " ")) }), "inputs": .string(TankScript.rle(c.inputs)),
            "ticks": .int(c.inputs.count), "every": .int(every), "samples": J.hexes(run.samples), "fold": J.hex(run.fold),
            "final": J.hex(g.fingerprint), "eventsFold": J.hex(ev.value), "eventTicks": .int(ev.count),
            "end": J.ints([g.score, g.phase.rawValue, g.stage, g.lives, g.cleared, g.clearGroupTicks, g.groupTicks, g.tickNo]),
        ]
        if !c.rows.isEmpty {
            f["rows"] = .array(c.rows.map { .string($0) })
            if let b = c.boss {
                f["bossHP"] = .int(b.hp)
                f["bossPhase2"] = .bool(b.phase2)
            }
        }
        if let must { f["must"] = .string(must) }
        if eventList {
            f["eventList"] = .string(run.events.indices.filter { $0 > 0 && !run.events[$0].isEmpty }
                .map { "\($0):\(String(run.events[$0].rawValue, radix: 16))" }.joined(separator: " "))
        }
        return obj(c.name, f)
    }

    static let runSpec: [String: J] = [
        "run": "engine = TankEngine(seed, startStage: start, custom: rows ? {start: StageDef(start, rows, bossHP, bossPhase2)} : {}); start(); if scene: phase = playing, phaseLeft = 0, stageTick = 0; apply sets in order; then tick(input) for each input",
        "sets": "shell owner x y vx vy maxBounces immuneTank immuneLeft (id = nextShellId++) · mine owner x y fuse (id = nextMineId++) · tank slot field value · game stageTick|lives|groupTicks value · cell index value · sticky cell left owner (then sort by cell)",
        "inputs": "space-separated 'value' or 'value*count'; value bits 0-3 move (1 up 2 down 4 left 8 right) · 4-11 aim · 12 aim valid · 13 fire · 14 mine",
        "outputs": "samples = fingerprint after ticks every, 2·every, …; fold = FNV-1a 64 over (fingerprint, eventBits) of tick 0 (after sets) and every tick; final = last fingerprint; eventsFold = FNV over (tick, bits) of ticks with events; end = score phase stage lives cleared clearGroupTicks groupTicks tickNo",
    ].mapValues { J.string($0) }

    static func scriptedDoc() -> J {
        let cases = TankScript.parse(TankScript.fixture("named.txt")).map { scriptCase($0, every: 60) }
        var spec = runSpec
        spec["scripts"] = .string("§9.8 eight: idle · move-only · bounce-kill · self-hit · block-break · mine-chain · shield-reflect · boss-10")
        return document("scripted", spec: spec, cases: cases)
    }

    static func scenesDoc() -> J {
        let all = TankScript.parse(TankScript.fixture("parity.txt"))
        var cases: [J] = []
        for line in TankScript.fixture("scenes-must.txt").split(separator: "\n") {
            let parts = line.split(separator: "\t").map(String.init)
            guard let c = all.first(where: { $0.name == parts[0] }) else { continue }
            cases.append(scriptCase(c, every: 30, must: parts.count > 1 ? parts[1] : "", eventList: true))
        }
        var spec = runSpec
        spec["eventList"] = .string("'tick:hexBits' for every tick with events")
        return document("scenes", spec: spec, cases: cases)
    }

    static func runsDoc() -> J {
        let all = TankScript.parse(TankScript.fixture("parity.txt"))
        let cases = all.filter { $0.name.hasPrefix("bot-") || $0.name.hasPrefix("rand-") }.map { scriptCase($0, every: 600) }
        var spec = runSpec
        spec["runs"] = .string("bot-1…20: a scripted bot from each stage (decides every 8 ticks); rand-0…9: random held inputs")
        return document("runs", spec: spec, cases: cases)
    }

    static func reviewDoc() -> J {
        let all = TankScript.parse(TankScript.fixture("review.txt"))
        var cases: [J] = []
        for line in TankScript.fixture("review-must.txt").split(separator: "\n") {
            let parts = line.split(separator: "\t").map(String.init)
            guard let c = all.first(where: { $0.name == parts[0] }) else { continue }
            cases.append(scriptCase(c, every: 60, must: parts.count > 1 ? parts[1] : "", eventList: true))
        }
        if let full = all.first(where: { $0.name == "rv-full-1-20" }) { cases.append(scriptCase(full, every: 600)) }
        var spec = runSpec
        spec["eventList"] = .string("'tick:hexBits' for every tick with events")
        spec["review"] = .string("rv-*: 40 boundary scenes checked by a second independent reference (corner bounces · bounce limits · simultaneous hits · mine chains · shield 90° edges · rammer reach · builder walls · caller BFS · boss 120-tick ghost · rules the older golden never reached) + rv-full-1-20: stage 1 → 20 in one run (seed 0xA11CE, bot inputs that lose no life) ending at result with score 2099218")
        return document("review", spec: spec, cases: cases)
    }

    static func documents() -> [(String, J)] {
        [("rules", rulesDoc()), ("stages", stagesDoc()), ("scripted", scriptedDoc()), ("scenes", scenesDoc()), ("runs", runsDoc()),
         ("review", reviewDoc()), ("bars", barsDoc())]
    }

    @Test("일곱 장이 엔진을 돌려 만든 바이트와 같다(쓰기 모드는 늘 빨강)")
    func goldenMatches() throws {
        let dir = CheckCoreSourceLayout.repoRoot.appendingPathComponent(Self.folder, isDirectory: true)
        #expect(Self.documents().map { "tank/" + $0.0 } == Self.goldenNames, "이름 리터럴 목록(golden-digest 판정용)이 documents() 와 다르다")
        let writing = ProcessInfo.processInfo.environment[Self.writeEnv] == "1"
        var total = 0
        for (name, doc) in Self.documents() {
            let bytes = doc.canonical
            total += bytes.utf8.count
            let url = dir.appendingPathComponent("\(name).json")
            if writing {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try bytes.write(to: url, atomically: true, encoding: .utf8)
            } else {
                let saved = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                #expect(!saved.isEmpty, "\(name).json 없음 — \(Self.writeEnv)=1 로 만든다")
                #expect(saved == bytes, "\(name).json 이 엔진과 다르다 — 엔진이 바뀌었으면 골든을 다시 내고 안드로이드에 알린다")
            }
        }
        #expect(total <= Self.budgetBytes, "골든 \(total) 바이트 > 예산")
        if writing { Issue.record("골든을 다시 썼다(\(total) 바이트) — 비교 모드로 한 번 더 돌린다") }
    }

    @Test("기준선: 대본 하나를 틀면 그 장의 바이트가 갈린다 · 정규 JSON 이 파이썬과 같은 꼴")
    func goldenDiscriminates() {
        var c = TankScript.parse(TankScript.fixture("named.txt")).first { $0.name == "self-hit" }!
        let a = Self.scriptCase(c, every: 60).canonical
        c.inputs[0] = TankInput.make(aim: 1, fire: true)
        #expect(Self.scriptCase(c, every: 60).canonical != a)
        // 속도 · 나가는 자리 표본이 0 쪽 버림과 내림(산술 >>)을 실제로 가른다(Kotlin 이 shr 로 옮기면 빨개진다)
        let ks = (0..<64).map { $0 * 4 + $0 % 4 }
        let split = ks.filter { k in
            let v = 68 * TankMath.dir(k).x, m = 550 * TankMath.dir(k).y
            return v / 1_024 != v >> 10 || m / 1_024 != m >> 10
        }
        #expect(split.count >= 16, "가르는 표본 \(split.count)")
        let j = J.object(["b": .int(-3), "a": .array([.string("가\"\n"), .bool(true)]), "c": .array([])])
        #expect(j.canonical == "{\n  \"a\": [\n    \"가\\\"\\n\",\n    true\n  ],\n  \"b\": -3,\n  \"c\": []\n}\n")
    }
}
