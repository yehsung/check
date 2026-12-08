// 아잉 박치기 축구 — 엔진 검토 갈래가 더한 시험(SPEC-v0.2 §5 · §7.3).
//
// 장면은 검토가 **따로 새로 쓴** 파이썬 참조(`soccer/scratch-engine-review-*/py/edge.py` · `rv.py`)의 것이다. 판 1(12-07 E1 · E2 ·
// E3 · E4 · 바 기울기) 끝값은 그 장면 표를 `soccer/scratch-core-fix-*/py/scenes03.py`(ref03)로 다시 돌린 값이다 — over-bar 의
// 꼭 나올 일만 '크로스바 위 공은 골 아님'(E1)으로 바꿨다. 판 0.2 때는 rv.py 와 무작위 대본 30개 · 장면 16개 모든 걸음이 같았다.
// 12-07 K2(어려움 맞받기 19pt): 단계 9 가 나오는 practice-golden 한 장면만 `soccer/scratch-core-k2-*/py/scenes03.py`(ref04)로 다시 돌린 값.
import Testing
import CheckCore

@Suite("아잉 박치기 축구 — 엔진 검토(경계 장면 · extra 칸 · 단계 문 입력 · 시계 · 판 행 규칙)")
struct BumpSoccerEngineReviewTests {
    typealias K = BumpSoccerConst
    typealias P = BumpSoccerScript

    // MARK: 경계 장면

    /// 시작 상태를 일부러 놓고 `BumpSoccerScript` 줄기 입력으로 끝까지 돈다. `fix` 는 그 걸음 입력(L, R 비트)을 덮어쓴다.
    struct Scene {
        let id: String
        let rules: String
        let seed: UInt64
        let cpuRight: Int?
        let key: UInt64
        let phases: [P.Phase]
        let set: [(String, Int64)]
        let fix: [Int64: (Int, Int)]
        /// 이 장면이 꼭 지나가야 할 일(시험이 그 갈래를 실제로 재는지).
        let must: String
        let end: Int64
        let winner: Int64
        let gl: Int64
        let gr: Int64
        let fp: UInt64
        let chain: UInt64
    }

    static func pt(_ v: Int64) -> Int64 { v * 256 }

    static let scenes: [Scene] = [
        Scene(id: "over-bar", rules: "duel", seed: 0, cpuRight: nil, key: 101, phases: [P.p(200, "idle", "idle"), P.p(P.end, "brawl", "brawl")],
              set: [("bx", pt(34)), ("by", pt(150)), ("bvx", -700)], fix: [:], must: "overBarNoGoal",
              end: 4_304, winner: 1, gl: 5, gr: 3, fp: 0x0100_5c8f_a4fc_d709, chain: 0x8e72_6af8_5596_d76a),
        Scene(id: "bar-end-left", rules: "duel", seed: 0, cpuRight: nil, key: 102, phases: [P.p(P.end, "drift", "drift")],
              set: [("bx", pt(44)), ("by", pt(76)), ("bvx", -900), ("Lx", pt(120))], fix: [:], must: "barEnd",
              end: 4_463, winner: 2, gl: 3, gr: 5, fp: 0x31fd_30a3_1041_6eba, chain: 0xd7ef_b682_f1c0_b79d),
        Scene(id: "bar-top", rules: "duel", seed: 0, cpuRight: nil, key: 103, phases: [P.p(600, "idle", "idle"), P.p(P.end, "brawl", "brawl")],
              set: [("bx", pt(20)), ("by", pt(130))], fix: [:], must: "barTop",
              end: 5_868, winner: 2, gl: 2, gr: 5, fp: 0x8b69_04a2_d022_a043, chain: 0x25cd_2dee_4f7e_fc5d),
        Scene(id: "ceiling", rules: "duel", seed: 0, cpuRight: nil, key: 104, phases: [P.p(P.end, "jumpy", "jumpy")],
              set: [("bx", pt(146)), ("by", pt(200)), ("bvx", 200), ("bvy", 1_100)], fix: [:], must: "ceiling",
              end: 3_495, winner: 2, gl: 1, gr: 5, fp: 0xb169_0216_ce8e_735a, chain: 0x7e9a_5191_c4d1_40b8),
        Scene(id: "wall-left", rules: "duel", seed: 0, cpuRight: nil, key: 105, phases: [P.p(P.end, "brawl", "brawl")],
              set: [("bx", pt(12)), ("by", pt(40)), ("bvx", -1_100)], fix: [:], must: "wall",
              end: 4_012, winner: 2, gl: 3, gr: 5, fp: 0x8618_4eb5_ae71_b80a, chain: 0x9689_ba3f_5525_7ce1),
        Scene(id: "wall-right", rules: "duel", seed: 0, cpuRight: nil, key: 106, phases: [P.p(P.end, "brawl", "brawl")],
              set: [("bx", pt(281)), ("by", pt(150)), ("bvx", 1_100), ("bvy", 300)], fix: [:], must: "wall",
              end: 5_539, winner: 1, gl: 5, gr: 3, fp: 0x09de_d669_f76a_40d3, chain: 0x3c25_1cf4_d370_eb0d),
        Scene(id: "header", rules: "duel", seed: 0, cpuRight: nil, key: 107, phases: [P.p(300, "idle", "idle"), P.p(P.end, "jumpy", "jumpy")],
              set: [("bx", pt(70) + 37), ("by", pt(140))], fix: [:], must: "header",
              end: 3_988, winner: 2, gl: 2, gr: 5, fp: 0xbe60_3764_6666_6539, chain: 0x5861_d8f5_cd15_7b38),
        Scene(id: "same-tick-kicks", rules: "duel", seed: 0, cpuRight: nil, key: 108,
              phases: [P.p(300, "idle", "idle"), P.p(P.end, "brawl", "brawl")],
              set: [("Lx", pt(128)), ("Rx", pt(164)), ("bx", pt(146)), ("by", pt(14))],
              fix: [61: (8, 8), 101: (10, 9), 141: (10, 9), 181: (10, 9), 221: (10, 9)], must: "simulKickBall",
              end: 2_421, winner: 2, gl: 2, gr: 5, fp: 0x8171_1eb1_8e94_5cd1, chain: 0xd2d4_193b_b43a_8d63),
        Scene(id: "goal-on-last-tick", rules: "duel", seed: 0, cpuRight: nil, key: 109, phases: [P.p(P.end, "idle", "idle")],
              set: [("clock", 7_199), ("gl", 1), ("gr", 1), ("bx", pt(17) + 1), ("by", pt(30)), ("bvx", -1_000)], fix: [:],
              must: "timeAfterGoal", end: 200, winner: 2, gl: 1, gr: 2, fp: 0xbf93_8b08_a965_5d8a, chain: 0x2d16_7c48_aac8_97d3),
        Scene(id: "fifth-goal", rules: "duel", seed: 0, cpuRight: nil, key: 110, phases: [P.p(P.end, "idle", "idle")],
              set: [("gl", 4), ("gr", 2), ("bx", pt(250)), ("by", pt(30)), ("bvx", 1_100)], fix: [:], must: "goals",
              end: 67, winner: 1, gl: 5, gr: 2, fp: 0xefd3_87a0_48d2_bb38, chain: 0xcbf2_9ce4_8422_2325),
        Scene(id: "golden-nil-draw", rules: "duel", seed: 0, cpuRight: nil, key: 111, phases: [P.p(P.end, "idle", "idle")],
              set: [("clock", 7_150), ("gl", 2), ("gr", 2)], fix: [:], must: "goldenDraw",
              end: 3_848, winner: 3, gl: 2, gr: 2, fp: 0x1da0_ab96_60b0_65da, chain: 0x0f68_3c48_8cc4_9bbe),
        Scene(id: "golden-goal", rules: "duel", seed: 0, cpuRight: nil, key: 112, phases: [P.p(400, "idle", "idle"), P.p(P.end, "rushR", "drift")],
              set: [("clock", 7_100), ("gl", 3), ("gr", 3)], fix: [:], must: "goldenGoal",
              end: 1_445, winner: 2, gl: 3, gr: 4, fp: 0x6719_39ea_3451_d07e, chain: 0x4503_146f_1ee4_ef58),
        Scene(id: "practice-golden", rules: "practice", seed: 99, cpuRight: 9, key: 113, phases: [P.p(P.end, "drift", "idle")],
              set: [("clock", 7_100), ("gl", 1), ("gr", 1)], fix: [:], must: "goldenStart",
              end: 769, winner: 2, gl: 1, gr: 2, fp: 0x690e_9594_0773_a2de, chain: 0x86ba_3b4e_63f5_6d45),  // K2(ref04) — 전 562 · 0x66d7… · 0x6ebe…
        Scene(id: "ball-at-rest", rules: "duel", seed: 0, cpuRight: nil, key: 114, phases: [P.p(700, "idle", "idle"), P.p(P.end, "drift", "drift")],
              set: [("bx", pt(146)), ("by", pt(8)), ("bvx", 300)], fix: [:], must: "ballAtRest",
              end: 3_890, winner: 1, gl: 5, gr: 1, fp: 0x6778_1421_061d_e895, chain: 0x9ab3_1a7b_27bc_0112),
        Scene(id: "knock-and-bump", rules: "duel", seed: 0, cpuRight: nil, key: 115, phases: [P.p(P.end, "jumpy", "jumpy")],
              set: [("Lx", pt(130)), ("Rx", pt(150)), ("by", pt(200))], fix: [:], must: "knock",
              end: 6_562, winner: 2, gl: 1, gr: 5, fp: 0xb7eb_d8ac_e49a_7b2c, chain: 0xc162_b746_fb4f_5365),
        Scene(id: "prototype-golden-flows", rules: "proto", seed: 0, cpuRight: nil, key: 116, phases: [P.p(P.end, "drift", "drift")],
              set: [("clock", 7_150), ("gl", 1), ("gr", 1)], fix: [:], must: "goldenStart",
              end: 239, winner: 2, gl: 1, gr: 2, fp: 0xcc33_454d_ec68_cbcc, chain: 0x3cf5_c0b1_8ade_f4a6),
    ]

    static func newGame(_ s: Scene) -> BumpSoccerGame {
        let c = P.Case(id: s.id, rules: s.rules, seed: s.seed, cpuLeft: nil, cpuRight: s.cpuRight, key: s.key, phases: s.phases)
        var g = c.newGame()
        for (k, v) in s.set {
            switch k {
            case "bx": g.ball.x = v
            case "by": g.ball.y = v
            case "bvx": g.ball.vx = v
            case "bvy": g.ball.vy = v
            case "Lx": g.bodyL.x = v
            case "Rx": g.bodyR.x = v
            case "clock": g.clock = v
            case "gl": g.goalsL = v
            case "gr": g.goalsR = v
            default: Issue.record("모르는 칸 \(k)")
            }
        }
        return g
    }

    /// 걸음마다 `must` 갈래가 일어났나 본다.
    static func hit(_ must: String, _ g: BumpSoccerGame, _ ev: BumpSoccerEvents, goalClock: Int64?) -> Bool {
        let b = g.ball
        let goal = ev.contains(.goalL) || ev.contains(.goalR)
        let inGoalArea = b.x <= K.goalDepth || b.x >= K.fieldW - K.goalDepth
        switch must {
        // E1: 크로스바 위로 골라인 안까지 넘어간 공 — 골이 아니어야 한다(공 중심 y < 73pt 일 때만 골).
        case "overBarNoGoal":
            return !goal && (b.x + K.ballR <= K.goalDepth || b.x - K.ballR >= K.fieldW - K.goalDepth) && b.y - K.ballR > K.barMid + K.barR
        case "barEnd": return ev.contains(.crossbar) && !inGoalArea
        case "barTop": return ev.contains(.crossbar) && inGoalArea && b.y > K.barMid
        case "ceiling": return b.y == K.ceiling - K.ballR
        case "wall": return b.x == K.ballR || b.x == K.fieldW - K.ballR
        case "header":
            return (ev.contains(.touchL) && b.y - g.bodyL.y > 12 * 256) || (ev.contains(.touchR) && b.y - g.bodyR.y > 12 * 256)
        case "simulKickBall": return ev.contains(.kickBallL) && ev.contains(.kickBallR)
        case "timeAfterGoal": return g.finish == .time && goalClock == g.rules.liveTicks - 1
        case "goals": return g.finish == .goals
        case "goldenDraw": return g.finish == .golden && g.winner == .draw
        case "goldenGoal": return g.finish == .golden && (g.winner == .left || g.winner == .right)
        case "goldenStart": return ev.contains(.goldenStart)
        case "ballAtRest": return g.phase == .live && b.y == K.ballR && b.vx == 0 && b.vy == 0
        case "knock": return ev.contains(.knockL) || ev.contains(.knockR)
        default:
            Issue.record("모르는 갈래 \(must)")
            return false
        }
    }

    @Test("경계 장면 16개 — 넘어간 공 · 크로스바 끝 · 윗면 · 천장 · 벽 둘 · 머리 · 같은 걸음 두 차기 · 마지막 걸음 골 · 5골 · 연장 0골 비김 · 연장 골 · 연습 연장 · 멈춘 공 · 밀치기 · 원형 연장: 끝 · 지문 · 사슬이 검토 참조와 같고 그 갈래를 실제로 지난다")
    func edgeScenesMatchTheReviewReference() {
        #expect(Self.scenes.count == 16 && Set(Self.scenes.map(\.id)).count == 16)
        for s in Self.scenes {
            var g = Self.newGame(s)
            var sl = P.Stream(key: s.key, seat: 0, phases: s.phases)
            var sr = P.Stream(key: s.key, seat: 1, phases: s.phases)
            var chain = BumpSoccerChain()
            var t: Int64 = 0
            var seen = false
            var goalClock: Int64?
            while !g.isOver && t < 200_000 {
                t += 1
                var a = sl.bits(at: t)
                var b = sr.bits(at: t)
                if let f = s.fix[t] { (a, b) = f }
                let clockBefore = g.clock
                let ev = g.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
                if ev.contains(.goalL) || ev.contains(.goalR) {
                    goalClock = clockBefore
                    #expect(g.clock == clockBefore, "\(s.id): 골 걸음에 시계가 갔다")
                }
                if BumpSoccerChain.isCheckpoint(tick: g.tickNo) { chain.add(g.fingerprint()) }
                if Self.hit(s.must, g, ev, goalClock: goalClock) { seen = true }
            }
            #expect(g.tickNo == s.end && g.endCode == s.winner && g.goalsL == s.gl && g.goalsR == s.gr,
                    "\(s.id): \(g.tickNo) \(g.endCode) \(g.goalsL):\(g.goalsR)")
            #expect(g.fingerprint() == s.fp, "\(s.id): 끝 지문 \(P.hex(g.fingerprint()))")
            #expect(chain.value == s.chain, "\(s.id): 사슬 \(P.hex(chain.value))")
            #expect(seen, "\(s.id): '\(s.must)' 갈래를 한 번도 안 지났다 — 장면이 비었다")
        }
    }

    // MARK: extra 칸 · 되감기 묶음

    /// `s` 의 묶음에서 `keep` 이 아닌 칸을 틀 값으로 바꿔 푼다(Kotlin 묶기가 칸을 빠뜨린 꼴).
    static func unpack(_ s: BumpSoccerGame, into template: BumpSoccerGame, replacing: (BumpSoccerStateField) -> Bool) -> BumpSoccerGame {
        var packed = s.packedState()
        for (i, f) in BumpSoccerGame.stateFields.enumerated() where replacing(f) { packed[i] = f.read(template) }
        return BumpSoccerGame.unpack(packed, into: template)
    }

    /// 대본을 돌려 걸음마다 상태 · 입력. `from` 걸음 상태에서 `h` 를 `horizon` 걸음 같은 입력으로 걸려 지문을 맞춘다.
    static func mismatches(_ c: P.Case, replacing: (BumpSoccerStateField) -> Bool) -> (bad: Int, checked: Int, rFreeze: Int, lFreeze: Int, golden: Int) {
        let run = P.run(c, keepInputs: true)
        var snaps = [c.newGame()]
        var g = c.newGame()
        for (a, b) in run.inputs {
            g.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
            snaps.append(g)
        }
        // 씨앗이 다른 틀 — 난수 상태는 표 칸(rng.state)이므로 틀의 씨앗이 미래에 새면 안 된다.
        let template = BumpSoccerGame(rules: c.engineRules, seed: c.seed ^ 0x5EED_5EED, cpuLeft: c.cpuLeft, cpuRight: c.cpuRight)
        var out = (bad: 0, checked: 0, rFreeze: 0, lFreeze: 0, golden: 0)
        for k in 0..<(snaps.count - 1) {
            let s = snaps[k]
            guard s.phase != .live ? k % 3 == 0 : k % 97 == 0 else { continue }
            var h = Self.unpack(s, into: template, replacing: replacing)
            let horizon = min(150, snaps.count - 1 - k)
            for j in k..<(k + horizon) {
                let (a, b) = run.inputs[j]
                h.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
            }
            out.checked += 1
            if h.fingerprint() != snaps[k + horizon].fingerprint() || h.packedState().prefix(32) != snaps[k + horizon].packedState().prefix(32) {
                out.bad += 1
            }
            if s.phase == .goalFreeze { if s.ball.x < K.fieldW / 2 { out.rFreeze += 1 } else { out.lFreeze += 1 } }
            if s.phase == .goldenFreeze { out.golden += 1 }
        }
        return out
    }

    @Test("extra 칸은 그림용 — 지문 칸만 되살리고 extra 는 처음 값 · 씨앗도 다른 틀이어도 같은 입력 150걸음 뒤 지문이 같다(양쪽 골 연출 · 연장 연출 · 컴퓨터 판). 지문 칸 하나를 빼면 갈린다(기준선)")
    func extraFieldsNeverDriveTheFuture() {
        let cases = [P.duelCases[2], P.duelCases[5], P.practiceCases[6], P.cpuCases[3]]
        var golden = 0
        for c in cases {
            let r = Self.mismatches(c) { $0.group == .extra }
            #expect(r.bad == 0, "\(c.id): extra 를 처음 값으로 둔 되감기 \(r.checked)번 중 \(r.bad)번 갈라짐")
            #expect(r.rFreeze > 0 && r.lFreeze > 0, "\(c.id): 양쪽 골 연출에서 되돌려 보지 않았다(\(r.rFreeze) · \(r.lFreeze))")
            golden += r.golden
        }
        #expect(golden > 0, "연장 연출 안에서 되돌려 보지 않았다")
        // 기준선: 미래를 정하는 지문 칸 하나(단계 남은 걸음 · 공 vx · 난수 상태)를 틀 값으로 두면 갈린다 — 비교가 살아 있다.
        for name in ["phaseLeft", "ball.vx", "bodyL.x", "bodyR.kickCD"] {
            let r = Self.mismatches(P.duelCases[2]) { $0.group == .extra || $0.name == name }
            #expect(r.bad > 0, "\(name) 을 빼도 안 갈린다 — 비교가 비었다")
        }
        let rng = Self.mismatches(P.practiceCases[6]) { $0.name == "rng.state" }
        #expect(rng.bad > 0, "난수 상태를 빼도 안 갈린다")
    }

    // MARK: 단계 문 입력 · 시계

    @Test("단계 문 — 골 연출 90 · 다시 놓기 48 · 연장 연출 90 동안 누름은 버려진다(몸 · 공 · 시계 · 점프 기억 · 차기 · 컴퓨터 난수 · 생각 그대로), 첫 살아 있는 걸음에 바로 먹는다")
    func gatesDropEveryInput() {
        let press = BumpSoccerInput(left: true, right: false, jump: true, kick: true)
        // 연습(컴퓨터 R 9단계): 시작 연출 뒤 첫 걸음에 L 이 오른쪽 골에 넣는 공.
        var g = BumpSoccerGame(rules: .practice, seed: 5, cpuRight: 9)
        g.ball = BumpSoccerBall(x: K.fieldW - K.goalDepth + K.ballR - 1_023, y: 30 * 256, vx: 1_024, vy: 0)
        while g.phase == .intro { g.tick(inputL: press, inputR: press) }
        let ev = g.tick(inputL: .none, inputR: .none)
        #expect(ev.contains(.goalL) && g.phase == .goalFreeze, "첫 살아 있는 걸음에 골이어야 한다")
        func frozen(_ phase: BumpSoccerPhase, _ ticks: Int) {
            let before = g
            for i in 0..<ticks {
                let e = g.tick(inputL: press, inputR: press)
                if i < ticks - 1 {
                    #expect(g.bodyL == before.bodyL && g.bodyR == before.bodyR && g.ball == before.ball, "\(phase) \(i): 몸 · 공이 움직였다")
                    #expect(e.intersection([.jumpL, .kickL, .jumpR, .kickR]).isEmpty, "\(phase) \(i): 누름을 먹었다")
                }
                #expect(g.clock == before.clock && g.rng == before.rng && g.aiR == before.aiR, "\(phase) \(i): 시계 · 컴퓨터가 움직였다")
            }
        }
        frozen(.goalFreeze, 90)
        #expect(g.phase == .kickoffWait && g.lastEvents.contains(.kickoff))
        frozen(.kickoffWait, 48)
        #expect(g.phase == .live && g.bodyL.jumpBuf == 0 && g.bodyL.kickT == 0 && g.bodyL.kickCD == 0, "다시 놓기 동안 누름이 남았다")
        let first = g.tick(inputL: press, inputR: .none)
        #expect(first.contains(.jumpL) && first.contains(.kickL) && g.bodyL.vx == -K.accel && g.bodyL.kickCD == K.kickCool - 1,
                "첫 살아 있는 걸음에 누름을 바로 먹어야 한다")
        // 연장 연출: 60초 끝 동점(컴퓨터 판).
        var h = BumpSoccerGame(rules: .practice, seed: 8, cpuRight: 5)
        h.clock = h.rules.liveTicks - 1
        while h.phase == .intro { h.tick(inputL: press, inputR: press) }
        let gs = h.tick(inputL: .none, inputR: .none)
        #expect(gs.contains(.goldenStart) && h.phase == .goldenFreeze && h.golden && h.clock == 0)
        g = h
        frozen(.goldenFreeze, 90)
        #expect(g.phase == .kickoffWait && g.ball == BumpSoccerBall() && g.lastTouch == -1)
        frozen(.kickoffWait, 48)
        #expect(g.phase == .live && g.clock == 0)
    }

    @Test("시계 — 화면 초는 올림(60 · 1 · 0) · 연장 연출 동안 0:30 · 마지막 살아 있는 걸음(7,199)의 골은 시계를 안 움직여 다시 놓기 뒤 한 걸음 더 간 뒤 시간 끝")
    func clockSecondsAndTheLastTick() {
        var g = BumpSoccerGame.duel()
        #expect(g.secondsLeft == 60 && g.clockTicksLeft == 7_200)
        for (clock, sec) in [(Int64(1), Int64(60)), (7_080, 1), (7_079, 2), (7_199, 1), (7_200, 0)] {
            g.clock = clock
            #expect(g.secondsLeft == sec, "시계 \(clock) → \(g.secondsLeft)초")
        }
        // 마지막 살아 있는 걸음 골.
        var s = BumpSoccerGame.duel()
        s.clock = 7_199
        s.goalsL = 1
        s.goalsR = 1
        s.ball = BumpSoccerBall(x: 17 * 256 + 1, y: 30 * 256, vx: -1_000, vy: 0)
        while s.phase == .intro { s.tick(inputL: .none, inputR: .none) }
        let goal = s.tick(inputL: .none, inputR: .none)
        let goalTick = s.tickNo
        #expect(goal.contains(.goalR) && s.clock == 7_199 && !s.isOver && s.secondsLeft == 1)
        for _ in 0..<138 { s.tick(inputL: .none, inputR: .none) }
        #expect(s.phase == .live && s.clock == 7_199 && !s.isOver)
        let last = s.tick(inputL: .none, inputR: .none)
        #expect(last.contains(.ended) && s.finish == .time && s.winner == .right && s.clock == 7_200 && s.endTick == goalTick + 139)
        #expect(s.secondsLeft == 0 && BumpSoccerEndReason(s.finish!) == .time)
        // 연장 연출 동안 남은 초는 30(연장 시계 0).
        var gold = BumpSoccerGame.duel()
        gold.clock = 7_199
        while gold.phase == .intro { gold.tick(inputL: .none, inputR: .none) }
        gold.tick(inputL: .none, inputR: .none)
        #expect(gold.phase == .goldenFreeze && gold.secondsLeft == 30 && gold.finish == nil)
    }

    // MARK: 판 행 규칙 · 1:1 공정

    @Test("판 행 규칙 — 서버 값이 범위 안이면 규칙, 없거나 밖이면 nil(앱이 precondition 에 안 죽는다)")
    func rulesFromTheMatchRow() {
        #expect(BumpSoccerRules.matchRow(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 60, goldenReset: true) == .duel)
        #expect(BumpSoccerRules.matchRow(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 150, goldenReset: true) == .practice)
        #expect(BumpSoccerRules.matchRow(liveTicks: 10_800, goldenTicks: 3_600, winGoals: 5, introTicks: 0, goldenReset: false)?.liveTicks == 10_800)
        let bad: [(Int64?, Int64?, Int64?, Int64?, Bool?)] = [
            (nil, 3_600, 5, 60, true), (7_200, nil, 5, 60, true), (7_200, 3_600, nil, 60, true), (7_200, 3_600, 5, nil, true),
            (7_200, 3_600, 5, 60, nil), (0, 3_600, 5, 60, true), (7_200, 0, 5, 60, true), (7_200, 3_600, 0, 60, true),
            (7_200, 3_600, 5, -1, true), (72_001, 3_600, 5, 60, true), (7_200, 72_001, 5, 60, true), (7_200, 3_600, 100, 60, true),
            (7_200, 3_600, 5, 1_201, true), (Int64.max, 3_600, 5, 60, true),
        ]
        for b in bad {
            #expect(BumpSoccerRules.matchRow(liveTicks: b.0, goldenTicks: b.1, winGoals: b.2, introTicks: b.3, goldenReset: b.4) == nil, "\(b)")
        }
    }

    @Test("공정(1:1 규칙 — SPEC §7.3 1:1 출시 문) — 같은 단계 컴퓨터끼리 200판(2 · 9): 결판 난 판 중 왼쪽 승률 45~55%")
    func leftSeatFairnessUnderDuelRules() {
        for rung in [2, 9] {
            var l = 0
            var r = 0
            for s in 0..<200 {
                var g = BumpSoccerGame(rules: .duel, seed: UInt64(77 + s * 104_729), cpuLeft: rung, cpuRight: rung)
                while !g.isOver { g.tick(inputL: .none, inputR: .none) }
                if g.winner == .left { l += 1 } else if g.winner == .right { r += 1 }
            }
            let pm = l * 1_000 / max(1, l + r)
            #expect(pm >= 450 && pm <= 550, "단계 \(rung): 왼쪽 \(l) · 오른쪽 \(r) → \(pm)‰")
        }
    }
}
