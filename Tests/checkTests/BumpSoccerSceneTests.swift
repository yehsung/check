// 아잉 박치기 축구 — 골든 장면(scenes.json · 12-07 core-review).
//
// 판 1 규칙의 경계(E1 크로스바 위 공은 골 아님 · 바 윗면 기울기 · E2 같은 걸음 두 차기 · 차기+넘어뜨림 · 둘 다 넘어뜨림 · 몸싸움
// 거리 0 · 홀수 겹침 · 공이 두 몸에 함께 닿음 · E4 골라인 앞 공 · 끝 넷)를 짧은 장면으로 못 박는다. 무작위 대본 골든에는
// 같은 걸음 두 차기 · 거리 0 몸싸움이 한 번도 안 나왔다(계측 0) — 그래서 따로 둔다.
// 기대값은 core-review 가 엔진 코드를 보지 않고 설계서로 **따로 새로 쓴** 파이썬 참조
// (`soccer/scratch-core-review-kHwt/py/rv.py` · `gen_scenes.py`)에서 왔다 — 이 엔진만으로 만든 값이 아니다.
import Testing
import CheckCore

enum BumpSoccerScenes {
    typealias K = BumpSoccerConst

    struct Scene {
        let id: String
        /// 이 장면이 꼭 지나야 할 일(`mustHolds`).
        let must: String
        /// 덮어쓸 칸(state-fields 이름 · 정수 u). `live0` 뒤에 순서대로 쓴다.
        let set: [(String, Int64)]
        /// (걸음 수, L 비트, R 비트) 토막.
        let inputs: [(Int, Int, Int)]
    }

    /// 1:1 규칙 그대로, 시작 연출만 건너뛴다(걸음 1 부터 살아 있음).
    static let live0: [(String, Int64)] = [("phase", 0), ("phaseLeft", 0)]

    static let all: [Scene] = [
        Scene(id: "bar-top-left-rest", must: "slopeNoGoal", set: [("ball.x", 2560), ("ball.y", 21_504)],
              inputs: [(300, 0, 0)]),
        Scene(id: "bar-top-right-drop", must: "slopeNoGoal", set: [("ball.x", 71_680), ("ball.y", 30_720)],
              inputs: [(300, 0, 0)]),
        Scene(id: "over-bar-lob-left", must: "overBarNoGoal", set: [("ball.x", 15_360), ("ball.y", 28_160), ("ball.vx", -420), ("ball.vy", 60)],
              inputs: [(500, 0, 0)]),
        Scene(id: "under-bar-goal-left", must: "directGoalR", set: [("ball.x", 10_240), ("ball.y", 15_616), ("ball.vx", -500)],
              inputs: [(200, 0, 0)]),
        Scene(id: "bar-end-cap-left", must: "barEndCap", set: [("ball.x", 6444), ("ball.y", 23_040), ("ball.vy", -10)],
              inputs: [(300, 0, 0)]),
        Scene(id: "line-defender-left", must: "lineTouchL", set: [("bodyL.x", 15_360), ("ball.x", 4352), ("ball.y", 2048)],
              inputs: [(80, 1, 0)]),
        Scene(id: "line-defender-right-1u", must: "lineTouchR", set: [("bodyR.x", 59_392), ("ball.x", 70_655), ("ball.y", 2048)],
              inputs: [(80, 0, 2)]),
        Scene(id: "line-attacker-left", must: "lineGoal", set: [("bodyL.x", 51_200), ("bodyR.x", 15_360), ("ball.x", 4608), ("ball.y", 2048)],
              inputs: [(80, 0, 1)]),
        Scene(id: "kick-both-mid", must: "kickBoth", set: [("bodyL.x", 32_512), ("bodyR.x", 42_240), ("ball.x", 37_376), ("ball.y", 3584)],
              inputs: [(1, 8, 8), (200, 0, 0)]),
        Scene(id: "kick-both-asym", must: "kickBoth", set: [("bodyL.x", 32_256), ("bodyR.x", 42_240), ("ball.x", 37_632), ("ball.y", 7680)],
              inputs: [(1, 8, 8), (200, 0, 0)]),
        Scene(id: "kick-both-run", must: "kickBoth", set: [("bodyL.x", 28_160), ("bodyR.x", 46_592), ("ball.x", 37_376), ("ball.y", 2048)],
              inputs: [(10, 2, 1), (1, 10, 9), (120, 2, 1)]),
        Scene(id: "kick-and-knock", must: "kickAndKnock", set: [("bodyL.x", 30_720), ("bodyR.x", 39_936), ("bodyR.y", 10_240), ("bodyR.grounded", 0), ("ball.x", 38_400), ("ball.y", 2048)],
              inputs: [(1, 8, 8), (150, 0, 0)]),
        Scene(id: "knock-both", must: "knockBoth", set: [("bodyL.x", 32_512), ("bodyR.x", 41_728), ("ball.x", 15_360), ("ball.y", 2048)],
              inputs: [(1, 8, 8), (120, 0, 0)]),
        Scene(id: "bump-same-x", must: "bumpFirst", set: [("bodyL.x", 37_376), ("bodyR.x", 37_376)],
              inputs: [(60, 0, 0)]),
        Scene(id: "bump-odd", must: "bumpFirst", set: [("bodyL.x", 33_280), ("bodyR.x", 42_489), ("bodyL.vx", 50), ("bodyR.vx", -51)],
              inputs: [(40, 0, 0)]),
        Scene(id: "bump-head", must: "bump", set: [("bodyL.x", 37_376), ("bodyR.x", 37_632), ("bodyR.y", 15_360), ("bodyR.grounded", 0), ("bodyR.vy", -200)],
              inputs: [(120, 0, 0)]),
        Scene(id: "touch-both-heads", must: "touchBoth", set: [("bodyL.x", 32_768), ("bodyR.x", 41_984), ("ball.x", 37_376), ("ball.y", 15_360), ("ball.vy", -100)],
              inputs: [(200, 0, 0)]),
        Scene(id: "touch-both-asym", must: "touchBoth", set: [("bodyL.x", 32_768), ("bodyR.x", 42_240), ("ball.x", 37_453), ("ball.y", 15_360), ("ball.vy", -100)],
              inputs: [(200, 0, 0)]),
        Scene(id: "touch-both-squeeze", must: "touchBoth", set: [("bodyL.x", 33_024), ("bodyR.x", 41_728), ("ball.x", 37_376), ("ball.y", 2048)],
              inputs: [(60, 2, 1)]),
        Scene(id: "end-goal-last-tick", must: "goalThenTimeUp", set: [("clock", 7199), ("goalsL", 1), ("goalsR", 1), ("ball.x", 70_655), ("ball.y", 7680), ("ball.vx", 600)],
              inputs: [(160, 0, 0)]),
        Scene(id: "end-golden-start", must: "goldenKickoff", set: [("clock", 7190), ("goalsL", 1), ("goalsR", 1)],
              inputs: [(300, 0, 0)]),
        Scene(id: "end-golden-draw", must: "goldenDraw", set: [("golden", 1), ("clock", 3590)],
              inputs: [(50, 0, 0)]),
        Scene(id: "end-own-fifth", must: "ownFifth", set: [("goalsL", 4), ("lastTouch", 1), ("ball.x", 64_000), ("ball.y", 5120), ("ball.vx", 600)],
              inputs: [(200, 0, 0)]),
        Scene(id: "end-golden-goal-right", must: "goldenGoal", set: [("golden", 1), ("clock", 100), ("ball.x", 10_240), ("ball.y", 5120), ("ball.vx", -600)],
              inputs: [(100, 0, 0)]),
    ]

    static func expand(_ s: Scene) -> [(Int, Int)] { s.inputs.flatMap { Array(repeating: ($0.1, $0.2), count: $0.0) } }

    /// 장면 시작 상태. `mirrored` 면 자리 · x · vx · 골 · 마지막 손을 거울에 비춘 칸을 쓴다.
    static func start(_ s: Scene, mirrored: Bool = false) -> BumpSoccerGame {
        var g = BumpSoccerGame(rules: .duel, seed: 0, cpuLeft: nil, cpuRight: nil)
        for (name, v) in live0 + (mirrored ? mirror(s.set) : s.set) {
            guard let f = BumpSoccerGame.stateFields.first(where: { $0.name == name }) else {
                Issue.record("장면 \(s.id): 칸 \(name) 이 없다")
                continue
            }
            f.write(&g, v)
        }
        return g
    }

    static func mirror(_ set: [(String, Int64)]) -> [(String, Int64)] {
        set.map { name, v in
            var n = name
            if n.hasPrefix("bodyL.") {
                n = "bodyR." + n.dropFirst(6)
            } else if n.hasPrefix("bodyR.") {
                n = "bodyL." + n.dropFirst(6)
            } else if n == "goalsL" {
                n = "goalsR"
            } else if n == "goalsR" {
                n = "goalsL"
            }
            let leaf = n.split(separator: ".").last.map(String.init) ?? n
            if leaf == "x" { return (n, K.fieldW - v) }
            if leaf == "vx" { return (n, -v) }
            if n == "lastTouch" && v >= 0 { return (n, 1 - v) }
            return (n, v)
        }
    }

    struct Run {
        var game: BumpSoccerGame
        var steps = 0
        var every30: [UInt64] = []
        var stepFold = BumpSoccerFNV()
        var events = BumpSoccerFNV()
        var eventTicks = 0
    }

    static func run(_ s: Scene, each: ((BumpSoccerGame, BumpSoccerEvents) -> Void)? = nil) -> Run {
        var r = Run(game: start(s))
        for (l, rr) in expand(s) {
            if r.game.isOver { break }
            let ev = r.game.tick(inputL: BumpSoccerInput(bits: l), inputR: BumpSoccerInput(bits: rr))
            r.steps += 1
            let fp = r.game.fingerprint()
            r.stepFold.add(fp)
            if r.steps % 30 == 0 { r.every30.append(fp) }
            if !ev.isEmpty {
                r.events.add(r.game.tickNo)
                r.events.add(UInt64(ev.rawValue))
                r.eventTicks += 1
            }
            each?(r.game, ev)
        }
        return r
    }

    /// 걸음 뒤 본 것.
    struct Seen {
        let ev: BumpSoccerEvents
        let ballX: Int64
        let ballY: Int64
        let lastTouch: Int64
        let golden: Bool
        let end: Int64
        init(_ g: BumpSoccerGame, _ ev: BumpSoccerEvents) {
            self.ev = ev
            ballX = g.ball.x
            ballY = g.ball.y
            lastTouch = g.lastTouch
            golden = g.golden
            end = g.endCode
        }
    }

    /// 장면이 꼭 지나야 할 일(파이썬 `gen_scenes.must_ok` 와 같은 식).
    static func mustHolds(_ s: Scene, _ log: [Seen]) -> Bool {
        let gd = K.goalDepth
        let rb = K.ballR
        let w = K.fieldW
        let goal = log.firstIndex { !$0.ev.isDisjoint(with: [.goalL, .goalR]) }
        guard let last = log.last else { return false }
        func any(_ p: (Seen) -> Bool) -> Bool { log.contains(where: p) }
        switch s.must {
        case "slopeNoGoal":   // 바 윗면(골대 위)에 얹힌 공이 기울기로 경기장 쪽으로 굴러 나간다 — 그 앞에 골 없음
            guard let on = log.firstIndex(where: { $0.ev.contains(.crossbar) && $0.ballY > K.barMid && ($0.ballX < gd || $0.ballX > w - gd) }),
                  let off = log[on...].firstIndex(where: { gd <= $0.ballX - rb && $0.ballX + rb <= w - gd }) else { return false }
            return goal.map { off < $0 } ?? true
        case "overBarNoGoal":   // 공 전체가 골라인을 넘었는데 크로스바 위 — 골 아님(E1)
            return log[..<(goal ?? log.count)].contains { ($0.ballX + rb <= gd || $0.ballX - rb >= w - gd) && $0.ballY >= K.barMid }
        case "directGoalR":
            guard let g = goal, log[g].ev.contains(.goalR) else { return false }
            return !log[...g].contains { !$0.ev.isDisjoint(with: [.touchL, .touchR]) }
        case "barEndCap":
            return any { $0.ev.contains(.crossbar) && gd <= $0.ballX && $0.ballX <= w - gd }
        case "lineTouchL":   // 골라인 앞 2pt 안 공에 막는 쪽 몸이 닿는다(E4)
            return any { $0.ev.contains(.touchL) && $0.ballX <= gd - rb + 2 * K.unit }
        case "lineTouchR":
            return any { $0.ev.contains(.touchR) && $0.ballX >= w - gd + rb - 2 * K.unit }
        case "lineGoal":
            guard let g = goal, log[g].ev.contains(.goalR) else { return false }
            return log[...g].contains { $0.ev.contains(.touchR) }
        case "kickBoth": return any { $0.ev.isSuperset(of: [.kickBallL, .kickBallR]) }
        case "kickAndKnock": return any { $0.ev.isSuperset(of: [.kickBallL, .knockR]) || $0.ev.isSuperset(of: [.kickBallR, .knockL]) }
        case "knockBoth": return any { $0.ev.isSuperset(of: [.knockL, .knockR]) }
        case "bumpFirst": return log.first?.ev.contains(.bump) ?? false
        case "bump": return any { $0.ev.contains(.bump) }
        case "touchBoth": return any { $0.ev.isSuperset(of: [.touchL, .touchR]) && $0.lastTouch == -1 }
        case "goalThenTimeUp":   // 마지막 걸음 골 → 킥오프 뒤 남은 한 걸음에 끝(연장 아님)
            return goal != nil && last.end == 1 && last.ev.contains(.ended) && last.ev.isDisjoint(with: [.goalL, .goalR]) && !last.golden
        case "goldenKickoff": return any { $0.ev.contains(.goldenStart) }
        case "goldenDraw": return last.end == 3
        case "ownFifth": return last.end == 1 && last.ev.isSuperset(of: [.ownGoal, .goalL, .ended])
        case "goldenGoal": return last.end == 2 && last.ev.contains(.goalR) && last.golden
        default: return false
        }
    }
}

@Suite("아잉 박치기 축구 — 골든 장면(판 1 경계 · 독립 파이썬 참조)")
struct BumpSoccerSceneTests {
    /// 독립 파이썬 참조(core-review rv.py) 값: (걸음, 끝 코드, 골 L, 골 R, 끝 지문, 걸음마다 지문 접기).
    static let reference: [String: (Int, Int64, Int64, Int64, UInt64, UInt64)] = [
        "bar-top-left-rest": (300, 0, 0, 1, 0x63d3_6d77_7478_9841, 0x8013_2eee_2733_d868),
        "bar-top-right-drop": (300, 0, 1, 0, 0xf22d_87c9_6258_c25e, 0x21e1_e009_1fc6_c2f0),
        "over-bar-lob-left": (500, 0, 0, 1, 0xc2da_2a5f_63d2_480b, 0x25fe_f200_be65_9828),
        "under-bar-goal-left": (200, 0, 0, 1, 0x8378_da75_bfb9_8a5c, 0x3575_d766_9a9a_f83b),
        "bar-end-cap-left": (300, 0, 0, 1, 0xd2ac_9c96_581e_15d8, 0x61df_a755_d6c7_ef93),
        "line-defender-left": (80, 0, 0, 0, 0x1158_feb3_8bcd_936f, 0x3e7b_c21e_cee7_381f),
        "line-defender-right-1u": (80, 0, 0, 0, 0x5b08_adf8_df8e_79dc, 0xf3cd_429a_d25c_254c),
        "line-attacker-left": (80, 0, 0, 1, 0x3dae_b512_718a_0073, 0x48f3_2fa3_a6f1_31cc),
        "kick-both-mid": (201, 0, 0, 0, 0x8897_9d90_366d_8dca, 0x827e_0346_dc2c_3162),
        "kick-both-asym": (201, 0, 0, 0, 0x9126_2915_6809_3754, 0xe79b_957a_a614_1f48),
        "kick-both-run": (131, 0, 0, 0, 0x8b4b_6657_20ec_8bc6, 0xa11c_f594_545b_020c),
        "kick-and-knock": (151, 0, 1, 0, 0x4ec1_747c_16ca_f55b, 0x185a_76df_5ccc_edfd),
        "knock-both": (121, 0, 0, 0, 0x27c9_246c_e886_444e, 0x8652_1bee_17c3_8c5b),
        "bump-same-x": (60, 0, 0, 0, 0x56e4_496e_3612_afe5, 0x0a6b_ba21_41dd_4dbb),
        "bump-odd": (40, 0, 0, 0, 0x6194_7181_f1a8_2f6c, 0x26cd_a135_df75_28e2),
        "bump-head": (120, 0, 0, 0, 0x2c24_85d8_6213_1ea7, 0xb78e_c617_d39f_f707),
        "touch-both-heads": (200, 0, 0, 0, 0xf147_ac57_a411_71e4, 0x0ed1_3c8b_243b_5b86),
        "touch-both-asym": (200, 0, 0, 0, 0xd37b_5d57_70b8_0e3a, 0x3a55_60f8_3cda_d6b3),
        "touch-both-squeeze": (60, 0, 0, 0, 0x4dae_4e81_fa26_9eeb, 0x2d11_9033_d1fa_f32f),
        "end-goal-last-tick": (140, 1, 2, 1, 0x18b5_3508_ad4c_845d, 0x3ea5_2a3d_e712_d598),
        "end-golden-start": (300, 0, 1, 1, 0x70ef_d43b_b682_b571, 0x4fe3_9b2e_2e8f_c806),
        "end-golden-draw": (10, 3, 0, 0, 0x1145_7c2b_4fe0_4f7d, 0xf1eb_de8e_233e_d021),
        "end-own-fifth": (12, 1, 5, 0, 0xb923_cb9a_cfdd_2fad, 0xd7b7_a390_c930_c4a0),
        "end-golden-goal-right": (11, 2, 0, 1, 0x6faa_6778_4fc7_8092, 0xac0c_e8a2_eacd_c8c2),
    ]

    @Test("장면 24개 — 걸음마다 지문 접기 · 끝 지문 · 끝 코드 · 골이 독립 파이썬 참조와 같고, 장면마다 꼭 지날 일(E1 · 기울기 · E2 · E4 · 끝)을 지난다")
    func scenesMatchIndependentReference() {
        #expect(BumpSoccerScenes.all.count == 24 && Self.reference.count == 24 && Set(BumpSoccerScenes.all.map(\.id)).count == 24)
        for s in BumpSoccerScenes.all {
            var log: [BumpSoccerScenes.Seen] = []
            let r = BumpSoccerScenes.run(s) { g, ev in log.append(.init(g, ev)) }
            guard let want = Self.reference[s.id] else {
                Issue.record("\(s.id): 기대값 없음")
                continue
            }
            let got = (r.steps, r.game.endCode, r.game.goalsL, r.game.goalsR, r.game.fingerprint(), r.stepFold.value)
            #expect(got == want, "\(s.id): 엔진 \(got) · 파이썬 \(want)")
            #expect(BumpSoccerScenes.mustHolds(s, log), "\(s.id): '\(s.must)' 를 안 지났다")
        }
    }

    @Test("거울 — 장면마다 자리 · 좌우를 뒤집어 돌리면 걸음마다 지문이 거울상(두 차기 · 넘어뜨림 · 몸싸움 거리 0 · 두 몸 닿음 · 골라인 앞 공에서도)")
    func scenesAreMirrorImages() {
        var ticks = 0
        for s in BumpSoccerScenes.all {
            var a = BumpSoccerScenes.start(s)
            var b = BumpSoccerScenes.start(s, mirrored: true)
            #expect(BumpSoccerEngineTests.mirrorFields(a.fingerprintFields()) == b.fingerprintFields(), "\(s.id): 시작이 거울상이 아니다")
            for (l, r) in BumpSoccerScenes.expand(s) {
                if a.isOver { break }
                a.tick(inputL: BumpSoccerInput(bits: l), inputR: BumpSoccerInput(bits: r))
                b.tick(inputL: BumpSoccerInput(bits: BumpSoccerEngineTests.swapLR(r)), inputR: BumpSoccerInput(bits: BumpSoccerEngineTests.swapLR(l)))
                ticks += 1
                if BumpSoccerEngineTests.mirrorFields(a.fingerprintFields()) != b.fingerprintFields() {
                    Issue.record("\(s.id): 걸음 \(a.tickNo) 에서 거울이 갈라졌다")
                    break
                }
            }
            #expect(a.isOver == b.isOver)
        }
        #expect(ticks == 3_798, "장면 걸음 합 \(ticks)")
    }
}
