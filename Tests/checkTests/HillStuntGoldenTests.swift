import Foundation
import Testing
@testable import CheckCore

// 언덕 묘기 코스(12-18 · #d_PZX2vbgQZGea) — JS 시험판과 비트까지 같은지.
// 골든 `contract/hill-stunt/hill-stunt.json` ← `.claude/games-fb-1212/hill/golden-stunt-1218.js`
// (코스 다섯 · 마디 높이 지문 · 로봇 대본 65판: 혼자 · 1:1 · 조각 앞에 세워 놓고 몰기 — 까닭 여섯 · 사건 열하나 모두 나온다).
@Suite("언덕 묘기 코스 골든")
struct HillStuntGoldenTests {
    static func golden() throws -> [String: Any] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("contract/hill-stunt/hill-stunt.json"))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func fnv(_ fields: [Int64]) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for f in fields {
            var v = UInt64(bitPattern: f)
            for _ in 0..<8 {
                h ^= v & 0xff
                h = h &* 0x0000_0100_0000_01b3
                v >>= 8
            }
        }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    static func int(_ any: Any?) -> Int { (any as? NSNumber)?.intValue ?? -999_999 }
    static func i64(_ any: Any?) -> Int64 { (any as? NSNumber)?.int64Value ?? Int64.min }

    static func fingerprint(_ g: HillGame) -> [Int64] {
        g.fingerprintFields + (g.stunt?.fingerprintFields(fallenCount: g.terrain.fallenPlanks.count) ?? [])
    }

    /// 사건 → (골든 kinds 첨자, 값).
    static func row(_ kind: HillGame.Event.Kind) -> (Int, Int) {
        switch kind {
        case .coffee(let i): return (0, i)
        case .coffeeMissed(let i): return (1, i)
        case .landing(let cm): return (2, cm)
        case .crash: return (3, 0)
        case .respawn: return (4, 0)
        case .stage(let s): return (5, s.rawValue)
        case .ended(let r): return (6, r.rawValue)
        case .loopIn: return (7, 0)
        case .loopSlow: return (8, 0)
        case .loop: return (9, 1)
        case .flip(let n): return (10, n)
        }
    }

    static func zoneFields(_ z: HillStuntZone) -> [String: Int64] {
        var o: [String: Int64] = ["type": Int64(z.piece.rawValue), "k": Int64(z.index), "F": Int64(z.startN), "E": Int64(z.shapeEndN),
                                  "T": Int64(z.endN), "g": Int64(z.growth)]
        switch z.piece {
        case .drop: o["eN"] = Int64(z.edgeN); o["bN"] = Int64(z.bottomN); o["H"] = z.height
        case .pit: o["pN"] = Int64(z.lipN); o["wN"] = Int64(z.widthN); o["K"] = z.kick; o["LD"] = z.landDrop
        case .hump: o["sN"] = Int64(z.riseN); o["LN"] = Int64(z.lengthN); o["H"] = z.height
        case .kicker:
            o["rN"] = Int64(z.rampN); o["pN"] = Int64(z.lipN); o["lN"] = Int64(z.landN); o["GN"] = Int64(z.gapN)
            o["K"] = z.kick; o["LD"] = z.landDrop
        case .bridge: o["aN"] = Int64(z.anchorN); o["BN"] = Int64(z.spanN); o["planks"] = Int64(z.planks)
        case .rollers: o["sN"] = Int64(z.riseN); o["c"] = Int64(z.count); o["L"] = Int64(z.lengthN); o["H"] = z.height
        case .valley:
            o["vN"] = Int64(z.valleyN); o["Le"] = Int64(z.enterN); o["B"] = Int64(z.floorN); o["Lx"] = Int64(z.exitN)
            o["D"] = z.depth; o["KK"] = z.lipHeight
        case .loop: o["eN"] = Int64(z.entryN)
        }
        return o
    }

    @Test("코스 다섯: 조각 자리 · 크기 · 커피 자리 · 마디 높이(−4 … 20,012) 지문이 JS 와 같다")
    func coursesMatch() throws {
        let g = try Self.golden()
        let courses = try #require(g["courses"] as? [[String: Any]])
        #expect(courses.count == 5)
        for c in courses {
            let seedText = try #require(c["seed"] as? String)
            let seed = try #require(UInt64(seedText))
            let course = HillStuntCourse(seed: seed)
            let zones = try #require(c["zones"] as? [[String: Any]])
            #expect(course.zones.count == zones.count, "씨앗 \(seed) 조각 수")
            for (z, want) in zip(course.zones, zones) {
                for (key, value) in Self.zoneFields(z) {
                    #expect(value == Self.i64(want[key]), "씨앗 \(seed) 조각 \(z.index) \(key)")
                }
                let boost = want["boost"] as? [NSNumber]
                #expect(z.hasBoost == (boost != nil), "씨앗 \(seed) 조각 \(z.index) 가속 판")
                if let boost { #expect([z.boostFrom, z.boostTo] == boost.map(\.intValue)) }
            }
            #expect(course.cups == (c["cups"] as? [NSNumber])?.map(\.intValue), "씨앗 \(seed) 커피 자리")
            let t = HillTerrain(seed: seed, stunt: course)
            var hs: [Int64] = []
            for i in Self.int(c["heightsFrom"])...Self.int(c["heightsTo"]) { hs.append(t.nodeHeight(Int64(i))) }
            #expect(Self.fnv(hs) == c["heightsFnv"] as? String, "씨앗 \(seed) 마디 높이 지문")
            for s in (c["samples"] as? [[NSNumber]]) ?? [] {
                #expect(t.nodeHeight(s[0].int64Value) == s[1].int64Value, "씨앗 \(seed) 마디 \(s[0])")
            }
        }
    }

    @Test("로봇 대본 65판: 60걸음마다 · 끝 지문 · 사건 · 넘어진 까닭이 JS 와 같다")
    func runsReplayBitExact() throws {
        let g = try Self.golden()
        let runs = try #require(g["runs"] as? [[String: Any]])
        #expect(runs.count == 65)
        var failures = 0
        for run in runs where failures < 3 {
            let seedText = try #require(run["seed"] as? String)
            let seed = try #require(UInt64(seedText))
            let modeObj = try #require(run["mode"] as? [String: Any])
            let mode: HillGame.Mode = (modeObj["kind"] as? String) == "duel"
                ? .duel(goalMeters: Self.int(modeObj["goal"]), limitTicks: Self.int(modeObj["limit"])) : .solo
            var game = HillGame(seed: seed, mode: mode, course: .stunt)
            if let startN = run["startN"] as? NSNumber {
                game.startForTesting(placingCarAt: startN.int64Value * HillTerrain.node)
            } else {
                game.action()
            }
            let label = "\(seed) \(run["bot"] ?? "") \(run["startN"] ?? "")"
            let inputs = ((run["inputs"] as? [NSNumber]) ?? []).map(\.intValue)
            let checks = (run["checks"] as? [String]) ?? []
            var events: [[Int]] = []
            var causes: [[Int]] = []
            var seen = game.eventCount
            var steps = 0
            var checkIndex = 0
            var broken = false
            var i = 0
            while i + 1 < inputs.count && !broken {
                let key = inputs[i]
                for _ in 0..<inputs[i + 1] {
                    if game.phase == .running { game.setControls(gas: key & 1 != 0, brake: key & 2 != 0) }
                    game.step()
                    steps += 1
                    for e in game.events(after: seen) {
                        let (k, v) = Self.row(e.kind)
                        events.append([e.seq, e.tick, k, v])
                        if k == 3 { causes.append([e.tick, game.crashCause?.rawValue ?? -1]) }
                    }
                    seen = game.eventCount
                    if steps % 60 == 0 {
                        let want = checkIndex < checks.count ? checks[checkIndex] : "-"
                        checkIndex += 1
                        if Self.fnv(Self.fingerprint(game)) != want {
                            let raws = (run["raws"] as? [[Any]]) ?? []
                            let near = raws.first { Self.int($0[0]) >= steps }
                            Issue.record("\(label): \(steps) 걸음 지문이 다르다 · 가까운 원본 \(near.map { "\($0[0])" } ?? "-") · 지금 \(Self.fingerprint(game))")
                            failures += 1
                            broken = true
                            break
                        }
                    }
                }
                i += 2
            }
            if broken { continue }
            #expect(steps == Self.int(run["steps"]), "\(label) 걸음 수")
            #expect(checkIndex == checks.count, "\(label) 지문 수")
            let final = ((run["final"] as? [String]) ?? []).compactMap { Int64($0) }
            #expect(Self.fingerprint(game) == final, "\(label) 끝 지문")
            #expect(game.score == Self.int(run["score"]), "\(label) 점수")
            #expect((game.endReason?.rawValue ?? -1) == ((run["endReason"] as? NSNumber)?.intValue ?? -1), "\(label) 끝난 까닭")
            #expect(events == ((run["events"] as? [[NSNumber]]) ?? []).map { $0.map(\.intValue) }, "\(label) 사건")
            #expect(causes == ((run["causes"] as? [[NSNumber]]) ?? []).map { $0.map(\.intValue) }, "\(label) 넘어진 까닭")
        }
        #expect(failures == 0)
    }

    @Test("고전 코스는 그대로: 묘기 상태 없음 · 커피 자리 맥 표 · 지형 갈고리 없음")
    func classicUntouched() {
        let g = HillGame(seed: 20_261_218)
        #expect(g.course == .classic && g.stunt == nil && g.terrain.stunt == nil)
        #expect(g.cupMeters == HillGame.coffeeMeters)
        let s = HillGame(seed: 20_261_218, course: .stunt)
        #expect(s.course == .stunt && s.stunt != nil && s.cupMeters != HillGame.coffeeMeters)
    }

    /// 앱이 묘기 코스를 쓴다 — 혼자 판 · 1:1 판 번호 2 · 2(서버 hill_duel_*_version 과 같은 값으로 올린다).
    @Test @MainActor
    func appsUseTheStuntCourse() {
        #expect(HillCourse.current == .stunt)
        #expect(HillDuelWire.terrainVersion == 2 && HillDuelWire.physicsVersion == 2)
        #expect(HillCourse.terrainVersion == 2 && HillCourse.physicsVersion == 2, "고전 코스(옛 앱) 1 · 1 과는 한 판을 못 한다")
        #expect(HillDuelStore().course == .stunt)
        #expect(HillGame(seed: 20_261_218, course: HillCourse.current).terrain.stunt != nil)
        #expect(HillStuntText.startLine(.stunt) == "공중에서 한 바퀴 돌면 커피 +20%" && HillStuntText.startLine(.classic) == nil)
    }
}
