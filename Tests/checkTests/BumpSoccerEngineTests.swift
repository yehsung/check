// 아잉 박치기 축구 — 엔진(CheckCore) 시험. 설계서 `.claude/minigames-1206/soccer/v2/SPEC-v0.2.md` §5 · §7.3 · §11.
//
// 기준값은 모두 **파이썬 쪽**이 낸 값이다(Swift 가 같은 숫자를 내면 두 구현이 비트까지 같다는 뜻):
//   · 원형 그대로: `soccer/v2/net/proto_engine.py` · `netsim.py`(고치지 않고 import) — 기록 입력 4판의 끝 지문, 거울 400판.
//   · 판 0.2 규칙: 원형 위에 시작 연출 · 골 연출 끝 되돌림 · 연장 킥오프만 얹은 참조 `scratch-engine-MZqH/py/ref02.py`.
// 엔진의 물리 곱은 `*` 라 넘치면 시험 프로세스가 그 자리에서 죽는다(파이썬은 무한 정수라 못 잡는다).
import Foundation
import Testing
import CheckCore

@Suite("아잉 박치기 축구 — 엔진(CheckCore)")
struct BumpSoccerEngineTests {
    typealias K = BumpSoccerConst

    // MARK: 도우미

    static func play(_ game: BumpSoccerGame, ticks: Int, l: BumpSoccerInput = .none, r: BumpSoccerInput = .none) -> BumpSoccerGame {
        var g = game
        for _ in 0..<ticks { g.tick(inputL: l, inputR: r) }
        return g
    }

    static func cpuGame(rules: BumpSoccerRules, seed: UInt64, rung: Int) -> BumpSoccerGame {
        var g = BumpSoccerGame(rules: rules, seed: seed, cpuLeft: rung, cpuRight: rung)
        while !g.isOver { g.tick(inputL: .none, inputR: .none) }
        return g
    }

    /// 1:1 지문 32칸을 거울에 비춘다(자리 바꿈 · x → 292pt − x · vx → −vx · 골 · 마지막 손 · 끝 코드 바꿈).
    static func mirrorFields(_ f: [Int64]) -> [Int64] {
        var m = f
        m[5] = f[6]
        m[6] = f[5]
        m[7] = f[7] < 0 ? f[7] : 1 - f[7]
        let body = { (src: Int, dst: Int) in
            m[dst] = K.fieldW - f[src]
            m[dst + 1] = f[src + 1]
            m[dst + 2] = -f[src + 2]
            for k in 3..<9 { m[dst + k] = f[src + k] }
        }
        body(9, 18)
        body(18, 9)
        m[27] = K.fieldW - f[27]
        m[29] = -f[29]
        m[31] = f[31] == 1 ? 2 : f[31] == 2 ? 1 : f[31]
        return m
    }

    static func swapLR(_ bits: Int) -> Int { (bits & 12) | ((bits & 1) << 1) | ((bits & 2) >> 1) }

    // MARK: 원형 비트 대조

    /// 모의 netsim 기록(`soccer/v2/net/results/inputs_*.txt`): (파일, 머리의 원형 끝 걸음 · 끝 지문 — 기록이 안 바뀌었나만 봄,
    /// 판 1 엔진(12-07 E1 · E2 · E4 · 바 기울기)으로 같은 입력(다 쓰면 빈 입력)을 끝까지 돌린 끝 걸음 · 끝 지문 · 골 연출 밖 모든 걸음
    /// 지문 접기 — 파이썬 참조 `scratch-core-fix-*/py/netsim03.py` 값).
    static let netsimRecordings: [(file: String, protoEnd: Int64, protoFp: UInt64, end: Int64, fp: UInt64, masked: UInt64)] = [
        ("netsim-L100_l10_s2.txt", 3_064, 0xdbb9_cdd5_b336_d79a, 8_034, 0xd2d6_8408_6841_e93a, 0xe064_316f_d66d_c3cc),
        ("netsim-L30_s4.txt", 2_328, 0x87d7_85fb_fb29_e568, 1_820, 0xcdb2_e877_ce02_13af, 0x9f89_b9fb_ec04_646c),
        ("netsim-L60_l5_s1.txt", 2_978, 0x5121_88b5_95e0_6a4d, 2_955, 0xcebb_a36f_2d00_0b09, 0x3831_f1fa_9581_43d4),
        ("netsim-T60_s3.txt", 2_624, 0x25fb_be0a_1707_8cda, 7_478, 0x41fa_7404_bf0e_24c5, 0x8420_4c16_640e_78b4),
    ]

    @Test("원형 시간 비트 대조 ① — 모의 netsim 기록 입력 4판: 끝 지문 · 골 연출 밖 모든 걸음 지문이 판 1 파이썬 참조(원형 + 12-07 규칙)와 같다")
    func prototypeParityOnNetsimRecordings() throws {
        let dir = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Tests/checkTests/Fixtures/bump-soccer", isDirectory: true)
        for rec in Self.netsimRecordings {
            let text = try String(contentsOf: dir.appendingPathComponent(rec.file), encoding: .utf8)
            let lines = text.split(separator: "\n")
            let head = lines[0].split(separator: " ")
            #expect(Int64(head[0]) == rec.protoEnd && UInt64(head[1], radix: 16) == rec.protoFp, "\(rec.file) 머리가 기록 때 값과 다르다")
            let nums = lines[1].split(separator: " ").map { Int($0)! }
            var g = BumpSoccerGame(rules: .prototypeParity)
            var masked = BumpSoccerFNV()
            var k = 0
            while !g.isOver && k < 40_000 {
                // 판 1 은 원형과 판이 달라 기록보다 길 수 있다 — 기록을 다 쓰면 빈 입력.
                let has = 2 * k + 1 < nums.count
                g.tick(inputL: BumpSoccerInput(bits: has ? nums[2 * k] : 0), inputR: BumpSoccerInput(bits: has ? nums[2 * k + 1] : 0))
                k += 1
                if g.phase != .goalFreeze { masked.add(g.fingerprint()) }
            }
            #expect(g.isOver && g.tickNo == rec.end, "\(rec.file): 끝 걸음 \(g.tickNo)")
            #expect(g.fingerprint() == rec.fp, "\(rec.file): 끝 지문 \(BumpSoccerScript.hex(g.fingerprint()))")
            #expect(masked.value == rec.masked, "\(rec.file): 걸음별 지문 접기 \(BumpSoccerScript.hex(masked.value))")
        }
    }

    @Test("원형 시간 비트 대조 ② — 컴퓨터끼리 거울 200판 × 단계 3 · 7: 승패 · 걸음 합 · 끝 지문(난수 · AI · hist 포함) 접기가 판 1 파이썬 참조와 같다")
    func prototypeParityOnMirrorSeeds() {
        // 원형 `scratch.u6CC/sym.py` 씨앗(77 + s·104729). 원형(부록 A-3)은 94/104/2 · 100/100/0 — 판 1(12-07 E1 · E2 · E4 · 바 기울기)
        // 값은 `scratch-core-fix-*/py/seeds03.py`(대조기 bias 와 승패 · 걸음 합이 같음).
        let expected: [(rules: BumpSoccerRules, rung: Int, w: [Int], ticks: Int64, fold: UInt64)] = [
            (.prototypeParity, 3, [91, 106, 3], 861_079, 0xd2e6_663a_477e_3b2a),
            (.prototypeParity, 7, [100, 100, 0], 969_796, 0xf1bc_5795_ef53_92ca),
            (.practice, 3, [97, 103, 0], 873_350, 0xc7dc_3520_e61a_e791),
            (.practice, 7, [85, 115, 0], 1_067_886, 0xd1ab_0e9b_586c_6b19),
        ]
        for e in expected {
            var w = [0, 0, 0]
            var ticks: Int64 = 0
            var fold = BumpSoccerFNV()
            for s in 0..<200 {
                let g = Self.cpuGame(rules: e.rules, seed: UInt64(77 + s * 104_729), rung: e.rung)
                w[Int(g.endCode) - 1] += 1
                ticks += g.tickNo
                fold.add(g.fingerprint())
            }
            #expect(w == e.w, "단계 \(e.rung) \(e.rules.introTicks): \(w)")
            #expect(ticks == e.ticks, "단계 \(e.rung): 걸음 합 \(ticks)")
            #expect(fold.value == e.fold, "단계 \(e.rung): 지문 접기 \(BumpSoccerScript.hex(fold.value))")
        }
    }

    /// 판 1 참조(파이썬 `scratch-core-fix-*/py/ref03.py` — 12-07 E1 · E2 · E3 · E4 · 바 기울기 — 에 K2 맞받기 자리 19pt 만 바꾼
    /// `scratch-core-k2-*/py/ref04.py`)가 낸 대본 29개의 끝: (걸음, 승자, 골 L, 골 R, 끝 지문, 사슬). K2 로 바뀐 줄은 어려움 연습 넷 · 10 대 10 셋.
    /// 1:1 8개는 원형 · ref03 을 쓰지 않고 새로 쓴 독립 참조 `scratch-core-review-*/py/rv.py` 도 같은 값을 낸다(다시 고른 셋은 rv.py 값).
    static let pythonScriptFinals: [String: (end: Int64, winner: Int64, gl: Int64, gr: Int64, fp: UInt64, chain: UInt64)] = [
        "duel-idle": (10_998, 3, 0, 0, 0x1021_5682_6f8f_81eb, 0x1212_6313_d826_01c3),
        "duel-brawl-left": (7_143, 1, 5, 4, 0xed4f_ef30_9eaa_3929, 0x5384_e10e_85ec_16d5),
        "duel-brawl-right": (4_200, 2, 3, 5, 0x4279_2afb_50dc_84bf, 0xafb7_e50e_502c_39d1),
        "duel-drift-time": (8_233, 1, 4, 3, 0xfdbd_0872_17d4_2125, 0x2eba_3010_6e3a_7955),
        "duel-golden-goal": (7_502, 1, 1, 0, 0xe975_e4d0_a1ba_921e, 0x61da_985a_7a5b_660e),
        "duel-four-all": (9_472, 2, 4, 5, 0x3e62_1f7a_bbc4_0dad, 0xf0a0_cec2_eaf4_d805),
        "duel-jumpy": (4_220, 1, 5, 2, 0xa4a6_43b7_38f3_be5c, 0x1dcb_e450_c55f_5283),
        "duel-own-goal": (7_399, 1, 1, 0, 0xb493_2508_4128_70df, 0xd7d5_9692_6204_037e),
        "practice-idle-easy": (7_628, 2, 0, 2, 0x5dde_63c1_b9e0_8b0d, 0x0f07_798a_a0fa_2272),
        "practice-idle-normal": (7_908, 2, 3, 5, 0x72b7_61ca_ba88_fc5f, 0xf1e0_ac27_049b_c922),
        "practice-idle-hard": (1_397, 2, 0, 5, 0xdcb3_117c_6d95_cc3d, 0xd6b3_ada2_b2f5_e811),
        "practice-rushR-easy": (7_489, 2, 0, 1, 0xd566_1f48_21c2_0998, 0x039e_cd1d_14af_dc11),
        "practice-rushR-normal": (7_906, 2, 0, 4, 0x8c53_4629_9216_1198, 0x0908_776b_a669_150f),
        "practice-rushR-hard": (7_489, 2, 0, 1, 0xd082_67d9_0670_c2fe, 0x34f2_bbc4_2ce1_5045),
        "practice-brawl-easy": (4_343, 1, 5, 3, 0x6406_9f0e_6758_4adb, 0x20ee_6ba4_e03f_1aff),
        "practice-brawl-normal": (3_873, 2, 2, 5, 0x7237_e5e3_242b_6a84, 0x899d_e58e_864c_7fcf),
        "practice-brawl-hard": (2_439, 2, 0, 5, 0x719c_e6ef_2bcd_1afe, 0x6ca5_8714_5a4a_36e5),
        "practice-drift-easy": (5_795, 2, 3, 5, 0x63cc_dd13_043a_3708, 0xaa36_cf37_7d0a_5460),
        "practice-drift-normal": (3_640, 2, 0, 5, 0xb428_5087_84d0_7db3, 0x45ab_91ed_cb71_c958),
        "practice-drift-hard": (2_651, 2, 1, 5, 0x2f02_2f05_b3f1_0e95, 0xc738_1ce7_a71c_cb69),
        "cpu-1-1-s0": (3_288, 1, 5, 1, 0x477c_431a_e794_0591, 0x5567_15ea_61f1_edde),
        "cpu-1-1-s1": (9_506, 1, 1, 0, 0x32c6_b6b0_b8d6_b2bf, 0xc7d1_e971_b8c9_cd29),
        "cpu-1-1-s2": (7_767, 1, 2, 1, 0x5b54_a7f0_8dee_b78a, 0x4634_8b7d_35a0_738d),
        "cpu-4-7-s0": (6_894, 2, 3, 5, 0x1368_ed17_d970_2146, 0x3970_4e3c_032c_b75f),
        "cpu-4-7-s1": (2_423, 2, 0, 5, 0x76e1_48a9_3166_5478, 0x785b_b666_2c49_836d),
        "cpu-4-7-s2": (5_645, 1, 5, 3, 0x1a9f_dce1_2f87_c260, 0x3a9c_425d_9899_1241),
        "cpu-10-10-s0": (8_045, 2, 1, 4, 0x2922_45a6_0b32_661e, 0x762c_4b63_3023_395c),
        "cpu-10-10-s1": (8_045, 1, 3, 2, 0xe406_b4ff_5272_727a, 0xe15d_12af_b1bc_94ad),
        "cpu-10-10-s2": (8_323, 2, 3, 4, 0x9b9d_2c93_c95a_583d, 0xe33e_e05b_fd32_540f),
    ]

    @Test("판 1(12-07) 비트 대조 — 대본 29개(1:1 8 · 연습 12 · 컴퓨터끼리 9)의 끝 걸음 · 승자 · 골 · 끝 지문 · 1초 사슬이 파이썬 참조 ref04(ref03 + K2)와 같다")
    func v02ScriptsMatchThePythonReference() {
        #expect(BumpSoccerScript.allCases.count == Self.pythonScriptFinals.count)
        for c in BumpSoccerScript.allCases {
            let run = BumpSoccerScript.run(c)
            let g = run.game
            guard let e = Self.pythonScriptFinals[c.id] else {
                Issue.record("\(c.id) 기준값 없음")
                continue
            }
            #expect(g.tickNo == e.end && g.endCode == e.winner && g.goalsL == e.gl && g.goalsR == e.gr,
                    "\(c.id): \(g.tickNo) \(g.endCode) \(g.goalsL):\(g.goalsR)")
            #expect(g.fingerprint() == e.fp, "\(c.id): 끝 지문 \(BumpSoccerScript.hex(g.fingerprint()))")
            #expect(run.chain.value == e.chain, "\(c.id): 사슬 \(BumpSoccerScript.hex(run.chain.value))")
        }
    }

    @Test("결정성 — 같은 씨앗 · 대본은 같은 지문, 씨앗 · 대본 · 규칙이 다르면 다른 지문(비교 기준선이 다르다)")
    func determinismAndDistinctBaselines() {
        let c = BumpSoccerScript.practiceCases[4]
        let a = BumpSoccerScript.run(c).game
        let b = BumpSoccerScript.run(c).game
        #expect(a == b && a.fingerprint() == b.fingerprint())
        // 다른 씨앗(컴퓨터 난수만 다름) → 다른 판.
        let other = BumpSoccerScript.Case(id: "x", rules: c.rules, seed: c.seed + 1, cpuLeft: c.cpuLeft, cpuRight: c.cpuRight, key: c.key,
                                          phases: c.phases)
        #expect(BumpSoccerScript.run(other).game.fingerprint() != a.fingerprint())
        // 다른 대본 열쇠 → 다른 판.
        let otherKey = BumpSoccerScript.Case(id: "y", rules: c.rules, seed: c.seed, cpuLeft: c.cpuLeft, cpuRight: c.cpuRight, key: c.key + 1,
                                             phases: c.phases)
        #expect(BumpSoccerScript.run(otherKey).game.fingerprint() != a.fingerprint())
        // 1:1 은 씨앗을 안 쓴다(물리에 난수 없음): 씨앗만 다른 1:1 두 판은 같다.
        let d = BumpSoccerScript.duelCases[1]
        let d2 = BumpSoccerScript.Case(id: "z", rules: d.rules, seed: 999, cpuLeft: nil, cpuRight: nil, key: d.key, phases: d.phases)
        #expect(BumpSoccerScript.run(d).game.fingerprint() == BumpSoccerScript.run(d2).game.fingerprint())
        // 규칙(시작 연출)만 달라도 다른 판.
        let d3 = BumpSoccerScript.Case(id: "w", rules: "practice", seed: 0, cpuLeft: nil, cpuRight: nil, key: d.key, phases: d.phases)
        #expect(BumpSoccerScript.run(d3).game.fingerprint() != BumpSoccerScript.run(d).game.fingerprint())
    }

    // MARK: 경기 규칙

    @Test("규칙 — 먼저 5골이면 그 걸음에 끝(시간이 남아도) · 끝난 판은 더 걷지 않는다")
    func fiveGoalsEndsAtOnce() {
        var last: (BumpSoccerGame, BumpSoccerEvents)?
        let run = BumpSoccerScript.run(BumpSoccerScript.duelCases[1]) { g, ev in last = (g, ev) }
        let g = run.game
        #expect(g.goalsL == 5 && g.winner == .left && g.finish == .goals && g.clock < 7_200)
        #expect(last?.1.contains(.goalL) == true && last?.1.contains(.ended) == true, "5번째 골 걸음에 끝나야 한다")
        var after = g
        let ev = after.tick(inputL: BumpSoccerInput(right: true), inputR: .none)
        #expect(after == g && ev.isEmpty, "끝난 판이 또 걸었다")
    }

    @Test("규칙 — 60초 끝 앞선 쪽 승 · 시계는 골 연출(90) · 다시 놓기(48) · 골 걸음 동안 멈춤")
    func timeWinAndFrozenClock() {
        var goalTicks: [Int64] = []
        var clockAtGoal: [Int64: Int64] = [:]
        var clockFrozenOK = true
        var lastClock: Int64 = 0
        var lastTick: Int64 = 0
        _ = BumpSoccerScript.run(BumpSoccerScript.duelCases[3]) { g, ev in
            if ev.contains(.goalL) || ev.contains(.goalR) {
                goalTicks.append(g.tickNo)
                clockAtGoal[g.tickNo] = g.clock
            }
            if g.phase != .live || ev.contains(.goalL) || ev.contains(.goalR) || ev.contains(.live) {
                if g.clock != lastClock && !ev.contains(.ended) { clockFrozenOK = false }
            }
            lastClock = g.clock
            lastTick = g.tickNo
        }
        let g = BumpSoccerScript.run(BumpSoccerScript.duelCases[3]).game
        #expect(g.finish == .time && g.winner == .left && g.goalsL == 4 && g.goalsR == 3)
        // 끝 걸음 = 시작 연출 60 + 살아 있는 7,200 + 골마다 (골 걸음 1 + 90 + 48).
        #expect(g.tickNo == 60 + 7_200 + Int64(goalTicks.count) * 139, "끝 걸음 \(g.tickNo) · 골 \(goalTicks.count)")
        #expect(lastTick == g.tickNo)
        #expect(clockFrozenOK, "골 연출 · 다시 놓기 동안 시계가 움직였다")
    }

    @Test("규칙 — 60초 동점이면 '연장!' 90 뒤 시작 자리 · 가운데 공(146, 190pt)으로 되돌리고 다시 놓기 48 뒤 연장 시계 0부터")
    func goldenStartsWithACenterKickoff() {
        // duel-idle: 0:0 로 60초 → 연장. 걸음 60 + 7,200 = 7,260 에 연장 시작.
        var g = BumpSoccerGame.duel()
        var startEv: BumpSoccerEvents = []
        while g.tickNo < 7_260 { startEv = g.tick(inputL: .none, inputR: .none) }
        #expect(startEv.contains(.goldenStart) && g.golden && g.clock == 0 && g.phase == .goldenFreeze && g.phaseLeft == 90)
        // 연장 연출 동안 몸 · 공은 그대로(60초 끝 자리), 입력은 무시.
        let frozen = g
        g = Self.play(g, ticks: 89, l: BumpSoccerInput(right: true, jump: true, kick: true), r: BumpSoccerInput(left: true))
        #expect(g.bodyL == frozen.bodyL && g.ball == frozen.ball && g.phase == .goldenFreeze && g.phaseLeft == 1)
        let ev = g.tick(inputL: .none, inputR: .none)
        #expect(ev.contains(.kickoff) && g.phase == .kickoffWait && g.phaseLeft == 48)
        #expect(g.bodyL == BumpSoccerBody(x: K.startXL) && g.bodyR == BumpSoccerBody(x: K.startXR))
        #expect(g.ball == BumpSoccerBall(x: K.ball0X, y: K.ball0Y, vx: 0, vy: 0) && g.lastTouch == -1)
        g = Self.play(g, ticks: 48)
        #expect(g.phase == .live && g.clock == 0 && g.tickNo == 7_260 + 138)
        g.tick(inputL: .none, inputR: .none)
        #expect(g.clock == 1 && g.ball.y < K.ball0Y, "연장 첫 살아 있는 걸음에 공이 떨어지기 시작한다")
    }

    @Test("규칙 — 연장에 먼저 넣으면 승(finish golden) · 연장 0골이면 비김(최장 판 10,998걸음 = 60 + 7,200 + 138 + 3,600)")
    func goldenGoalAndGoldenDraw() {
        let idle = BumpSoccerScript.run(BumpSoccerScript.duelCases[0]).game
        #expect(idle.winner == .draw && idle.finish == .golden && idle.tickNo == 60 + 7_200 + 138 + 3_600 && idle.clock == 3_600)
        let gg = BumpSoccerScript.run(BumpSoccerScript.duelCases[4]).game
        #expect(gg.winner == .left && gg.finish == .golden && gg.goalsL == 1 && gg.goalsR == 0 && gg.golden)
        let four = BumpSoccerScript.run(BumpSoccerScript.duelCases[5]).game
        #expect(four.winner == .right && four.finish == .golden && four.goalsL == 4 && four.goalsR == 5, "4:4 → 연장 골 갈래")
    }

    @Test("규칙 — golden_reset 끄면(원형) 60초 끝 자리 그대로 다음 걸음에 연장이 흐른다")
    func goldenWithoutResetKeepsPlaying() {
        var a = BumpSoccerGame(rules: .prototypeParity)
        while a.tickNo < 7_200 { a.tick(inputL: .none, inputR: .none) }
        #expect(a.golden && a.clock == 0 && a.phase == .live)
        let before = a.ball
        a.tick(inputL: .none, inputR: .none)
        #expect(a.clock == 1 && a.phase == .live && a.ball.x == before.x, "공을 되돌리지 않는다")
        var b = BumpSoccerGame(rules: .duel)
        while b.tickNo < 7_260 { b.tick(inputL: .none, inputR: .none) }
        #expect(b.phase == .goldenFreeze, "판 0.2 는 연장 연출로 들어간다 — 기준선이 다르다")
    }

    @Test("시작 연출 — 1:1 60 · 연습 150걸음 동안 몸 · 공 · 시계가 서 있고 입력을 무시, 끝 걸음에 '살아 있음'")
    func introGatesInput() {
        for (rules, n) in [(BumpSoccerRules.duel, Int64(60)), (.practice, 150)] {
            var g = BumpSoccerGame(rules: rules, seed: 7, cpuRight: rules == .practice ? 5 : nil)
            let start = g
            var lastEv: BumpSoccerEvents = []
            for _ in 0..<n { lastEv = g.tick(inputL: BumpSoccerInput(right: true, jump: true, kick: true), inputR: .none) }
            #expect(g.bodyL == start.bodyL && g.bodyR == start.bodyR && g.ball == start.ball && g.clock == 0)
            #expect(g.rng == start.rng && g.aiR == start.aiR, "시작 연출 동안 컴퓨터가 생각했다")
            #expect(g.phase == .live && lastEv.contains(.live) && g.tickNo == n)
            g.tick(inputL: BumpSoccerInput(right: true), inputR: .none)
            #expect(g.bodyL.vx == K.accel && g.clock == 1)
        }
    }

    // MARK: 골 경계 · 킥오프

    /// 몸을 멀리 둔 판에 공 하나를 놓는다(시작 연출 없음).
    static func ballOnly(x: Int64, y: Int64, vx: Int64, vy: Int64) -> BumpSoccerGame {
        var g = BumpSoccerGame(rules: .prototypeParity)
        g.bodyL.x = 140 * 256
        g.bodyR.x = 152 * 256
        g.ball = BumpSoccerBall(x: x, y: y, vx: vx, vy: vy)
        return g
    }

    @Test("골 경계 — 한 걸음 뒤 공 끝이 골라인에 딱 닿으면 골, 1u 모자라면 아님(양쪽 대칭)")
    func goalLineBoundary() {
        // 공 높이 30pt · vy 0 → 한 걸음 뒤 vx' = vx·1023/1024(0 쪽 자르기), x' = x + vx'.
        let vx: Int64 = -1_024
        let vx1 = vx * K.drag / 1_024
        let exact = K.goalDepth - K.ballR - vx1          // x' + R_B == goalDepth
        var g = Self.ballOnly(x: exact, y: 30 * 256, vx: vx, vy: 0)
        var ev = g.tick(inputL: .none, inputR: .none)
        #expect(ev.contains(.goalR) && g.goalsR == 1 && g.ball.x + K.ballR == K.goalDepth, "딱 닿음은 골")
        g = Self.ballOnly(x: exact + 1, y: 30 * 256, vx: vx, vy: 0)
        ev = g.tick(inputL: .none, inputR: .none)
        #expect(!ev.contains(.goalR) && g.goalsR == 0 && g.ball.x + K.ballR == K.goalDepth + 1, "1u 모자라면 골 아님")
        // 오른쪽 골대(거울).
        let exactR = K.fieldW - K.goalDepth + K.ballR + vx1   // x' − R_B == fieldW − goalDepth (vx = +1024)
        g = Self.ballOnly(x: exactR, y: 30 * 256, vx: -vx, vy: 0)
        ev = g.tick(inputL: .none, inputR: .none)
        #expect(ev.contains(.goalL) && g.goalsL == 1 && g.ball.x - K.ballR == K.fieldW - K.goalDepth)
        g = Self.ballOnly(x: exactR - 1, y: 30 * 256, vx: -vx, vy: 0)
        ev = g.tick(inputL: .none, inputR: .none)
        #expect(!ev.contains(.goalL) && g.goalsL == 0)
    }

    @Test("골 경계(E1) — 크로스바 위로 골라인을 넘은 공은 골이 아니다 · 같은 공이 바 아래로 넘으면 골(기준선)")
    func ballOverTheCrossbarIsNotAGoal() {
        // 크로스바 윗면(76pt)보다 높이(100pt) 골라인을 넘는 공과, 같은 x · 속도로 바 아래(30pt)를 지나는 공.
        var over = Self.ballOnly(x: K.goalDepth + K.ballR + 600, y: 100 * 256, vx: -1_000, vy: 0)
        var low = Self.ballOnly(x: K.goalDepth + K.ballR + 600, y: 30 * 256, vx: -1_000, vy: 0)
        var overScored = false
        var lowScored = false
        var crossedHigh = false
        for _ in 0..<30 {
            overScored = over.tick(inputL: .none, inputR: .none).contains(.goalR) || overScored
            if over.ball.x + K.ballR <= K.goalDepth && over.ball.y - K.ballR > K.barMid + K.barR { crossedHigh = true }
            lowScored = low.tick(inputL: .none, inputR: .none).contains(.goalR) || lowScored
        }
        #expect(crossedHigh, "공이 크로스바 위로 골라인 안까지 넘어가야 이 시험이 그 갈래를 잰다")
        #expect(!overScored && over.goalsR == 0, "크로스바 위로 넘은 공을 골로 셌다(E1)")
        #expect(lowScored && low.goalsR == 1, "기준선: 바 아래로 넘은 같은 공은 골이어야 한다")
    }

    @Test("크로스바 윗면 기울기(E1 짝) — 바 위에 멈춘 공은 경기장 쪽으로 굴러 2초 안에 바를 떠난다(양쪽 대칭)")
    func ballOnTheCrossbarRollsOffTowardTheField() {
        #expect(K.barSlope > 0)
        let top = K.barMid + K.barR + K.ballR
        for (x, field) in [(K.pt(10), Int64(1)), (K.fieldW - K.pt(10), -1)] {
            var g = Self.ballOnly(x: x, y: top, vx: 0, vy: 0)
            var left: Int64?
            var touchedTop = 0
            for t in Int64(1)...240 where left == nil {
                let ev = g.tick(inputL: .none, inputR: .none)
                if ev.contains(.crossbar) { touchedTop += 1 }
                let onBar = field > 0 ? g.ball.x - K.ballR < K.goalDepth : g.ball.x + K.ballR > K.fieldW - K.goalDepth
                if !onBar { left = t }
            }
            #expect(touchedTop > 0, "공이 바 윗면에 안 닿았다 — 시험이 그 갈래를 안 잰다")
            #expect(left != nil, "x \(x)u: 공이 2초 넘게 크로스바 위에 머문다")
            #expect(g.ball.vx * field > 0, "경기장 쪽이 아니라 \(g.ball.vx) 로 굴렀다")
            #expect(g.goalsL == 0 && g.goalsR == 0, "바 위 공이 골이 됐다")
        }
    }

    @Test("골 입(E4) — 땅에 멈춘 공이 골이 아니면(x > 16pt) 막는 쪽 몸이 닿는다 · 원형 하한 42pt 에 선 몸은 16~18pt 공에 못 닿는다")
    func defenderReachesEveryBallShortOfTheLine() {
        #expect(K.xMin == K.pt(40) && K.xMax == K.fieldW - K.pt(40))
        // 골 아닌 공(x + 8 > 24pt)의 가장 왼쪽 = 16pt + 1u. 원형(몸 42pt)이 못 닿던 16~18pt 를 1u · 반 pt · 1pt · 2pt 로 본다.
        for x in [K.pt(16) + 1, K.pt(16) + 128, K.pt(17), K.pt(18) - 1, K.pt(18)] {
            var g = BumpSoccerGame(rules: .prototypeParity)
            g.ball = BumpSoccerBall(x: x, y: K.ballR, vx: 0, vy: 0)
            g.bodyL.x = K.pt(60)
            var touched: Int64?
            for t in Int64(1)...240 where touched == nil {
                if g.tick(inputL: BumpSoccerInput(left: true), inputR: .none).contains(.touchL) { touched = t }
            }
            #expect(touched != nil, "공 x \(x)u 에 막는 쪽 몸이 못 닿았다(몸 x \(g.bodyL.x)u)")
            // 기준선: 원형 하한 42pt 에 선 몸과 이 공은 닿는 거리(몸 + 공 26pt) 밖이다 — 하한을 되돌리면 위가 빨개진다.
            let dx = K.pt(42) - x
            let dy = K.bodyR - K.ballR
            #expect(dx * dx + dy * dy >= (K.bodyR + K.ballR) * (K.bodyR + K.ballR))
        }
    }

    @Test("골 연출 — 90걸음 동안 그림은 골 순간 그대로, 끝나는 걸음에 먹은 쪽 앞(L 득점 → 202pt · R 득점 → 90pt, 150pt)으로 되돌림")
    func goalFreezeHoldsThenResetsInFrontOfTheConceder() {
        for (vx, scorer) in [(Int64(-1_024), Int64(1)), (1_024, 0)] {
            let x = vx < 0 ? K.goalDepth - K.ballR + 1_023 : K.fieldW - K.goalDepth + K.ballR - 1_023
            var g = Self.ballOnly(x: x, y: 30 * 256, vx: vx, vy: 0)
            g.tick(inputL: .none, inputR: .none)
            #expect(g.phase == .goalFreeze && g.lastGoalSide == scorer)
            let atGoal = g
            g = Self.play(g, ticks: 89, l: BumpSoccerInput(left: true, jump: true), r: BumpSoccerInput(right: true, kick: true))
            #expect(g.ball == atGoal.ball && g.bodyL == atGoal.bodyL && g.bodyR == atGoal.bodyR, "골 연출 동안 움직였다")
            let ev = g.tick(inputL: .none, inputR: .none)
            #expect(ev.contains(.kickoff) && g.phase == .kickoffWait)
            let expectX = scorer == 0 ? 202 * 256 : 90 * 256
            #expect(g.ball == BumpSoccerBall(x: Int64(expectX), y: 150 * 256, vx: 0, vy: 0), "공은 먹은 쪽 앞")
            #expect(g.bodyL == BumpSoccerBody(x: K.startXL) && g.bodyR == BumpSoccerBody(x: K.startXR))
        }
    }

    /// 사람 흉내 시험 봇(왼쪽 자리, core-review): 공을 18걸음(0.15초) 늦게 보고 · 4걸음마다 생각 · 가까우면 70% 차기 · 머리 위면 60% 점프.
    /// K2 변형(늦음 · 생각 간격 · 차기 · 점프 비율)은 init 인자로 — 기본값이 core-review 봇 그대로다.
    struct HumanLikeBot {
        private var s: UInt64
        private var past: [BumpSoccerBall] = []
        private var held = 0
        private let lag: Int
        private let think: Int64
        private let kickPct: UInt64
        private let jumpPct: UInt64
        init(seed: UInt64, lag: Int = 18, think: Int64 = 4, kickPct: UInt64 = 70, jumpPct: UInt64 = 60) {
            s = seed &* 0x2545_F491_4F6C_DD1D | 1
            self.lag = lag
            self.think = think
            self.kickPct = kickPct
            self.jumpPct = jumpPct
        }

        private mutating func below(_ n: UInt64) -> UInt64 {
            s ^= s << 13
            s ^= s >> 7
            s ^= s << 17
            return s % n
        }

        mutating func input(_ g: BumpSoccerGame) -> BumpSoccerInput {
            let u = K.unit
            let me = g.bodyL
            past.append(g.ball)
            if past.count > 40 { past.removeFirst() }
            let ball = past.count > lag ? past[past.count - 1 - lag] : past[0]
            var jump = false
            var kick = false
            if g.tickNo % think == 0 {
                let target = ball.x - 14 * u
                held = me.x > target + 4 * u ? 1 : me.x < target - 4 * u ? 2 : 0
                if abs(ball.x - me.x) < 34 * u && abs(ball.y - me.y) < 30 * u && below(100) < kickPct { kick = true }
                if me.grounded && ball.y > me.y + 26 * u && abs(ball.x - me.x) < 40 * u && below(100) < jumpPct { jump = true }
            }
            return BumpSoccerInput(left: held == 1, right: held == 2, jump: jump, kick: kick)
        }
    }

    /// 마구 누르기 시험 봇(왼쪽 자리, core-review): 1~12걸음 토막마다 왼 40% · 오 40% · 없음 20%, 토막 첫 걸음에 점프 25% · 차기 35%.
    struct MasherBot {
        private var s: UInt64
        private var held = 0
        private var segLeft = 0
        init(seed: UInt64) { s = seed &* 0x2545_F491_4F6C_DD1D | 1 }

        private mutating func below(_ n: UInt64) -> UInt64 {
            s ^= s << 13
            s ^= s >> 7
            s ^= s << 17
            return s % n
        }

        mutating func input(_ g: BumpSoccerGame) -> BumpSoccerInput {
            if segLeft == 0 {
                segLeft = Int(1 + below(12))
                let d = below(1000)
                held = d < 400 ? 1 : d < 800 ? 2 : 0
                let jump = below(1000) < 250
                let kick = below(1000) < 350
                segLeft -= 1
                return BumpSoccerInput(left: held == 1, right: held == 2, jump: jump, kick: kick)
            }
            segLeft -= 1
            return BumpSoccerInput(left: held == 1, right: held == 2, jump: false, kick: false)
        }
    }

    /// 맥 렌더 시험 `bsmBot` 과 같은 단순 봇: 지금 상태를 바로 보고 공 왼쪽 뒤 14pt 로 · 가까우면 차기 · 머리 위면 점프(왼쪽 자리).
    static func renderBot(_ g: BumpSoccerGame) -> BumpSoccerInput {
        let me = g.bodyL
        let ball = g.ball
        let u = K.unit
        let target = ball.x - 14 * u
        let kick = abs(ball.x - me.x) < 34 * u && abs(ball.y - me.y) < 30 * u
        let jump = me.grounded && ball.y > me.y + 26 * u && abs(ball.x - me.x) < 40 * u
        return BumpSoccerInput(left: me.x > target + 4 * u, right: me.x < target - 4 * u, jump: jump, kick: kick)
    }

    @Test("킥오프 회귀 — 사람 흉내 봇 대 어려움 150판: 다시 놓은 뒤 1초 안 '앞 골 넣은 쪽' 연속 득점이 드물다(넣은 쪽 앞에 놓으면 잦다)")
    func kickoffRegression() {
        // 판 1 컴퓨터(9 · 10 단계 앞날 계획)끼리는 덫 자리에서도 연속 득점이 0(core-review 잼 10 대 10: 실제 0/851 · 덫 0/848) —
        // 기준선이 안 갈라져 사람 흉내 봇 대 어려움으로 잰다(K2 19pt 대조기 값: 실제 0/936 · 덫 204/909 — K2 전 0/980 · 34/984).
        func rate(flip: Bool) -> (quick: Int, goals: Int) {
            var quick = 0
            var goals = 0
            for s in 0..<150 {
                var g = BumpSoccerGame.practice(.hard, seed: UInt64(5_000 + s * 7_919))
                var bot = HumanLikeBot(seed: UInt64(s + 1))
                var liveSince: Int64 = -1
                var prev: Int64 = -1
                var t = 0
                while !g.isOver && t < 40_000 {
                    t += 1
                    let ev = g.tick(inputL: bot.input(g), inputR: .none)
                    // 기준선: 원형의 옛 덫(넣은 쪽 앞에 공)을 시험 쪽에서 흉내 낸다.
                    if flip && ev.contains(.kickoff) && !ev.contains(.goldenStart) && g.lastGoalSide >= 0 && !g.golden {
                        g.ball.x = K.fieldW - g.ball.x
                    }
                    if ev.contains(.live) { liveSince = g.tickNo }
                    if ev.contains(.goalL) || ev.contains(.goalR) {
                        let side: Int64 = ev.contains(.goalL) ? 0 : 1
                        goals += 1
                        if side == prev && liveSince >= 0 && g.tickNo - liveSince <= 120 { quick += 1 }
                        prev = side
                    }
                }
            }
            return (quick, goals)
        }
        let real = rate(flip: false)
        let trap = rate(flip: true)
        #expect(real.goals > 500 && trap.goals > 500)
        #expect(real.quick * 100 < real.goals, "연속 득점 \(real.quick)/\(real.goals) — 1% 를 넘는다")
        #expect(trap.quick * 50 > trap.goals, "기준선(넣은 쪽 앞) \(trap.quick)/\(trap.goals) — 덫이 덫으로 안 잡힌다(2% 아래)")
    }

    // MARK: 물리

    @Test("물리 — 점프 꼭대기 몸 중심 20,367u(79.56pt) · 69걸음 뒤 착지 · 킥오프 공 71걸음에 머리 높이 · 공은 바닥 · 벽 · 천장 밖으로 안 감")
    func physicsMatchesThePrototypeNumbers() {
        var g = BumpSoccerGame(rules: .prototypeParity)
        var top: Int64 = 0
        var land: Int64 = 0
        for t in Int64(1)...200 {
            g.tick(inputL: BumpSoccerInput(jump: t == 1), inputR: .none)
            top = max(top, g.bodyL.y)
            if t > 1 && g.bodyL.grounded && land == 0 { land = t }
        }
        #expect(top == 20_367 && land == 69, "꼭대기 \(top) · 착지 \(land)")
        var k = BumpSoccerGame(rules: .prototypeParity)
        var head: Int64 = 0
        for t in Int64(1)...200 where head == 0 {
            k.tick(inputL: .none, inputR: .none)
            if k.ball.vy < 0 && k.ball.y <= 44 * 256 { head = t }
        }
        #expect(head == 71)
        // 불변식: 대본 전부에서 공 · 몸이 판 안 · 공 속도 ≤ 상한 · 몸 x 42~250pt.
        var ok = true
        for c in BumpSoccerScript.duelCases {
            _ = BumpSoccerScript.run(c) { g, _ in
                let b = g.ball
                if b.y < K.ballR || b.y > K.ceiling - K.ballR || b.x < K.ballR || b.x > K.fieldW - K.ballR { ok = false }
                // 속도 상한은 isqrt(바닥) 비율로 줄여 |v| < maxBall + 1 까지 남는다(원형과 같은 비트 — 1152.2 같은 값이 실제로 나온다).
                if b.vx * b.vx + b.vy * b.vy >= (K.maxBall + 1) * (K.maxBall + 1) { ok = false }
                for body in [g.bodyL, g.bodyR] where body.x < K.xMin || body.x > K.xMax || body.y < K.bodyR { ok = false }
            }
        }
        #expect(ok, "공 · 몸이 판 밖으로 나갔거나 공 속도가 상한을 넘었다")
    }

    @Test("넘침 여유 — 대본 29개 · 컴퓨터 판 · 극단 상태에서 좌표 < 2^17 · 속도 < 2^12 · 최대 곱 < 2^44 (64비트 여유 19비트)")
    func overflowHeadroom() {
        var maxPos: Int64 = 0
        var maxVel: Int64 = 0
        func note(_ g: BumpSoccerGame) {
            for v in [g.ball.x, g.ball.y, g.bodyL.x, g.bodyL.y, g.bodyR.x, g.bodyR.y] { maxPos = max(maxPos, abs(v)) }
            for v in [g.ball.vx, g.ball.vy, g.bodyL.vx, g.bodyL.vy, g.bodyR.vx, g.bodyR.vy] { maxVel = max(maxVel, abs(v)) }
        }
        for c in BumpSoccerScript.allCases { _ = BumpSoccerScript.run(c) { g, _ in note(g) } }
        // 극단: 공을 구석에 두고 속도를 상한의 수백 배로 — 한 걸음에 상한으로 접히고 프로세스가 안 죽어야 한다.
        for (x, y, v) in [(K.ballR, K.ballR, Int64(1) << 20), (K.fieldW - K.ballR, K.ceiling - K.ballR, -(Int64(1) << 20)),
                          (K.goalDepth / 2, K.barMid, Int64(1) << 18)] {
            var g = Self.ballOnly(x: x, y: y, vx: v, vy: -v)
            g.bodyL.vx = 1 << 16
            g.bodyR.vy = -(1 << 16)
            for _ in 0..<300 {
                g.tick(inputL: BumpSoccerInput(left: true, jump: true, kick: true), inputR: BumpSoccerInput(right: true, jump: true, kick: true))
            }
            #expect(g.ball.vx * g.ball.vx + g.ball.vy * g.ball.vy < (K.maxBall + 1) * (K.maxBall + 1))
        }
        #expect(maxPos < 1 << 17, "좌표 최대 \(maxPos)")
        #expect(maxVel < 1 << 12, "속도 최대 \(maxVel)")
        // 엔진의 가장 큰 곱 꼴: (좌표 차)² · 법선(≤1024) × 좌표 · 속도² — 모두 (2^17)² · 2^10 × 2^17 · (2^12)² 아래.
        let worst = max(maxPos * maxPos * 2, 1_024 * maxPos * 2, maxVel * maxVel * 2 * 1_024)
        #expect(worst < Int64(1) << 44, "최대 곱 어림 \(worst)")
    }

    @Test("isqrt — 바닥 제곱근 정의(r² ≤ n < (r+1)²)를 경계 · 무작위 값에서 지키고 0 이하는 0")
    func isqrtFloorDefinition() {
        var values: [Int64] = [0, 1, 2, 3, 4, 15, 16, 17, Int64.max, Int64.max - 1, 3_037_000_499 * 3_037_000_499]
        for k in 1..<63 { values += [(Int64(1) << Int64(k)) - 1, Int64(1) << Int64(k)] }
        for i in 0..<500 { values.append(Int64(BumpSoccerScript.mix64(UInt64(i) &* BumpSoccerScript.gamma) >> UInt64(1 + i % 50))) }
        for n in values {
            let r = K.isqrt(n)
            #expect(r * r <= n && (r + 1).multipliedReportingOverflow(by: r + 1).partialValue > n
                    || (r + 1).multipliedReportingOverflow(by: r + 1).overflow, "isqrt(\(n)) = \(r)")
        }
        #expect(K.isqrt(-1) == 0 && K.isqrt(Int64.min) == 0)
    }

    // MARK: 되감기 · 값 의미 · 상태 칸 표

    @Test("강제 되감기 — 걸음마다 d = 1 + (k mod 20) 걸음 되돌려: ② 표로 푼 값 == 떠 둔 깊은 복사 · ① 다시 계산 == 처음 계산")
    func forcedRollback() {
        let cases = [BumpSoccerScript.duelCases[1], BumpSoccerScript.duelCases[6], BumpSoccerScript.practiceCases[4]]
        for c in cases {
            let run = BumpSoccerScript.run(c, keepInputs: true)
            var snaps = [c.newGame()]
            var g = c.newGame()
            for (a, b) in run.inputs {
                g.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
                snaps.append(g)
            }
            #expect(g == run.game)
            let template = c.newGame()
            var bad2 = 0
            var bad1 = 0
            for k in 1..<snaps.count {
                let d = 1 + (k % 20)
                guard k - d >= 0 else { continue }
                // ② 표(=Kotlin LongArray 묶기)로 되돌린 값 == 깊은 복사(Swift 합성 ==).
                var back = BumpSoccerGame.unpack(snaps[k - d].packedState(), into: template)
                if back != snaps[k - d] { bad2 += 1 }
                // ① 같은 입력으로 다시 계산 == 처음 계산.
                for j in (k - d)..<k {
                    let (a, b) = run.inputs[j]
                    back.tick(inputL: BumpSoccerInput(bits: a), inputR: BumpSoccerInput(bits: b))
                }
                if back != snaps[k] { bad1 += 1 }
            }
            #expect(bad2 == 0 && bad1 == 0, "\(c.id): ② \(bad2) · ① \(bad1)")
        }
    }

    @Test("값 의미 — 떠 둔 복사는 원본이 계속 걸어도 안 바뀐다(hist 배열 · 난수 · AI 포함)")
    func snapshotsAreValues() {
        var g = BumpSoccerGame.practice(.hard, seed: 42)
        g = Self.play(g, ticks: 400, l: BumpSoccerInput(right: true))
        let snap = g.snapshot()
        let packed = snap.packedState()
        g = Self.play(g, ticks: 400, l: BumpSoccerInput(left: true, kick: true))
        #expect(snap.packedState() == packed && g != snap)
        var h = g
        h.restore(snap)
        #expect(h == snap && h.fingerprint() == snap.fingerprint())
    }

    @Test("상태 칸 표 — 저장 칸을 빠짐없이 덮고(Mirror), 칸마다 값을 바꾸면 == 가 갈리고 지문 칸이면 지문도 갈린다")
    func stateFieldTableCoversEveryStoredProperty() {
        // Mirror 로 저장 칸 잎을 모은다(판 설정 rules · cpuLeft · cpuRight · AI rung 은 칸이 아니다).
        var leaves: [String] = []
        let config: Set<String> = ["rules", "cpuLeft", "cpuRight", "aiL.rung", "aiR.rung"]
        func walk(_ value: Any, _ path: String) {
            if config.contains(path) { return }
            let m = Mirror(reflecting: value)
            if m.displayStyle == .collection {
                for (i, child) in m.children.enumerated() { walk(child.value, "\(path)[\(i)]") }
                return
            }
            if m.displayStyle == .struct, !(value is BumpSoccerEvents) {
                for child in m.children { walk(child.value, path.isEmpty ? child.label! : "\(path).\(child.label!)") }
                return
            }
            leaves.append(path)
        }
        let g = BumpSoccerGame.practice(.normal, seed: 3)
        walk(g, "")
        #expect(leaves.count == BumpSoccerGame.stateFields.count, "Mirror 잎 \(leaves.count) · 표 \(BumpSoccerGame.stateFields.count)")
        let tableNames = BumpSoccerGame.stateFields.map(\.name)
        // 표 이름 ↔ Mirror 잎: hist[i] 는 hist[slot].part 로, rng.state · 몸 · 공 · ai 는 그대로.
        func normalized(_ leaf: String) -> String {
            leaf.replacingOccurrences(of: "tickNo", with: "tick")
        }
        var expected: Set<String> = []
        for leaf in leaves where !config.contains(leaf) {
            if leaf.hasPrefix("hist[") {
                let i = Int(leaf.dropFirst(5).dropLast())!
                expected.insert("hist[\(i / 4)].\(["x", "y", "vx", "vy"][i % 4])")
            } else {
                expected.insert(normalized(leaf))
            }
        }
        #expect(Set(tableNames) == expected, "표에 없는 칸: \(expected.subtracting(tableNames).sorted()) · 없는 이름: \(Set(tableNames).subtracting(expected).sorted())")
        #expect(tableNames.count == Set(tableNames).count, "표에 같은 이름이 둘")
        // 칸마다 값 바꾸기.
        let base = Self.play(g, ticks: 500, l: BumpSoccerInput(right: true))
        let fp = base.fingerprint()
        for f in BumpSoccerGame.stateFields {
            var m = base
            let old = f.read(m)
            let new: Int64 = f.kind == .bool ? 1 - old : f.kind == .code ? (old == 0 ? 1 : 0) : old ^ 0x5A5
            f.write(&m, new)
            #expect(f.read(m) == new && m != base, "\(f.name): 쓰기가 칸에 안 닿는다")
            if f.group == .extra {
                #expect(m.fingerprint() == fp, "\(f.name): extra 칸인데 지문이 바뀐다")
            } else {
                #expect(m.fingerprint() != fp, "\(f.name): 지문 칸인데 지문이 안 바뀐다")
            }
        }
        // 1:1 판은 fp 32칸만 지문에.
        #expect(BumpSoccerGame.duel().fingerprintFields().count == 32)
        #expect(BumpSoccerGame.stateFields.filter { $0.group == .fp }.count == 32)
        #expect(g.fingerprintFields().count == 32 + 1 + 6 + 256)
    }

    @Test("지문 — 1:1 32칸 순서가 모의 netsim.fingerprint 순서와 같다(걸음 · 단계 · 남은 · 시계 · 연장 · 골 · 손 · 번호 · 몸 9 × 2 · 공 4 · 끝)")
    func duelFingerprintOrder() {
        let names = BumpSoccerGame.stateFields.filter { $0.group == .fp }.map(\.name)
        let body = ["x", "y", "vx", "vy", "grounded", "kickT", "kickCD", "kickHit", "jumpBuf"]
        let expected = ["tick", "phase", "phaseLeft", "clock", "golden", "goalsL", "goalsR", "lastTouch", "touchSerial"]
            + body.map { "bodyL.\($0)" } + body.map { "bodyR.\($0)" } + ["ball.x", "ball.y", "ball.vx", "ball.vy", "endCode"]
        #expect(names == expected)
        // 손으로 접은 FNV 와 같다.
        var g = BumpSoccerGame.duel()
        g = Self.play(g, ticks: 200, l: BumpSoccerInput(right: true), r: BumpSoccerInput(left: true))
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for v in g.fingerprintFields() {
            var x = UInt64(bitPattern: v)
            for _ in 0..<8 {
                h ^= x & 0xFF
                h = h &* 0x100_0000_01b3
                x >>= 8
            }
        }
        #expect(h == g.fingerprint())
    }

    @Test("사슬 — 체크포인트를 걸음 순서대로 접는다 · 순서를 바꾸면 값이 바뀐다 · 빈 사슬은 FNV offset")
    func chainFolding() {
        #expect(BumpSoccerChain.of([]) == BumpSoccerFNV.offset)
        #expect(BumpSoccerChain.of([1, 2, 3]) != BumpSoccerChain.of([2, 1, 3]))
        var f = BumpSoccerFNV()
        for v: UInt64 in [7, 8] { f.add(v) }
        #expect(BumpSoccerChain.of([7, 8]) == f.value)
        #expect(BumpSoccerChain.isCheckpoint(tick: 120) && !BumpSoccerChain.isCheckpoint(tick: 0) && !BumpSoccerChain.isCheckpoint(tick: 121))
    }

    // MARK: 거울 · 공정

    @Test("거울(E2) — 자리를 바꾸고 입력 좌우를 뒤집은 1:1 판은 끝까지 비트로 거울상이다(두 차기 · 몸싸움 · 공이 두 몸에 다 닿은 걸음 포함)")
    func mirrorRunsAreMirrorImages() {
        func check(_ c: BumpSoccerScript.Case) -> (agreeTicks: Int64, total: Int64, both: Int, bumps: Int) {
            var a = c.newGame()
            var b = c.newGame()
            var sl = BumpSoccerScript.Stream(key: c.key, seat: 0, phases: c.phases)
            var sr = BumpSoccerScript.Stream(key: c.key, seat: 1, phases: c.phases)
            var t: Int64 = 0
            var both = 0
            var bumps = 0
            while !a.isOver && t < 200_000 {
                t += 1
                let l = sl.bits(at: t)
                let r = sr.bits(at: t)
                let evA = a.tick(inputL: BumpSoccerInput(bits: l), inputR: BumpSoccerInput(bits: r))
                b.tick(inputL: BumpSoccerInput(bits: Self.swapLR(r)), inputR: BumpSoccerInput(bits: Self.swapLR(l)))
                if !evA.intersection([.touchL, .kickBallL]).isEmpty && !evA.intersection([.touchR, .kickBallR]).isEmpty { both += 1 }
                if evA.contains(.bump) { bumps += 1 }
                if Self.mirrorFields(a.fingerprintFields()) != b.fingerprintFields() { return (t - 1, t, both, bumps) }
            }
            return (b.isOver && b.tickNo == a.tickNo ? t : t - 1, t, both, bumps)
        }
        let idle = check(BumpSoccerScript.duelCases[0])
        #expect(idle.agreeTicks == idle.total && idle.total == 10_998, "닿음 없는 판은 끝까지 거울")
        var both = 0
        var bumps = 0
        var ticks: Int64 = 0
        for key in UInt64(1)...24 {
            for style in ["brawl", "jumpy", "drift", "rushR"] {
                let c = BumpSoccerScript.Case(id: "m", rules: "duel", seed: 0, cpuLeft: nil, cpuRight: nil, key: key,
                                              phases: [BumpSoccerScript.p(BumpSoccerScript.end, style, style)])
                let r = check(c)
                #expect(r.agreeTicks == r.total, "key \(key) \(style): 걸음 \(r.total) 에서 거울이 갈라졌다(자리 순서 탓 — E2)")
                both += r.both
                bumps += r.bumps
                ticks += r.total
            }
        }
        // 시험이 그 갈래를 실제로 밟았나: 대조기 기준 96판 54.5만 걸음 · 두 자리 함께 닿음 3,515걸음 · 몸싸움 12.6만 걸음.
        #expect(both > 1_000 && bumps > 10_000 && ticks > 300_000, "두 자리 함께 닿음 \(both) · 몸싸움 \(bumps) · 걸음 \(ticks)")
    }

    @Test("연습 어려움(E3 · K2) — 맥 렌더 시험의 단순 봇에게 120판 중 81 대 35 로 이긴다 · 쉬움은 32 대 87 로 진다(기준선) · 렌더 장면(씨앗 20_261_208)도 이긴다")
    func hardBeatsTheRenderBot() {
        func play(_ level: BumpSoccerPracticeLevel, seed: UInt64) -> BumpSoccerGame {
            var g = BumpSoccerGame.practice(level, seed: seed)
            var t = 0
            while !g.isOver && t < 40_000 {
                t += 1
                g.tick(inputL: Self.renderBot(g), inputR: .none)
            }
            return g
        }
        func table(_ level: BumpSoccerPracticeLevel) -> (bot: Int, cpu: Int) {
            var bot = 0
            var cpu = 0
            for s in 0..<120 {
                let g = play(level, seed: 20_261_206 &+ UInt64(s) &* 7_919)
                if g.winner == .left { bot += 1 } else if g.winner == .right { cpu += 1 }
            }
            return (bot, cpu)
        }
        let hard = table(.hard)
        let easy = table(.easy)
        // 대조기(scratch-core-k2-*/sw h render120) 값: 어려움 봇 35 · 컴 81(K2 전 41 · 79), 쉬움 봇 87 · 컴 32.
        // 렌더 장면(씨앗 20_261_208) 어려움은 1:2 컴퓨터 승 64초(K2 전 1:4).
        #expect(hard.cpu > hard.bot + 20, "어려움이 단순 봇에게 진다: 봇 \(hard.bot) · 컴 \(hard.cpu)")
        #expect(easy.bot > easy.cpu, "기준선: 쉬움이 단순 봇을 이긴다 — 봇 \(easy.bot) · 컴 \(easy.cpu)")
        #expect(hard.bot > 0, "어려움이 한 판도 안 진다 — 사람이 이길 여지가 없다")
        let scene = play(.hard, seed: 20_261_208)
        #expect(scene.winner == .right, "렌더 장면(어려움)에서 단순 봇이 이겼다 \(scene.goalsL):\(scene.goalsR)")
    }

    @Test("연습 어려움(K2) — 어떤 시험 봇에게도 '보통'보다 쉽지 않다: 봇이 어려움을 이긴 판 ≤ 보통을 이긴 판(사람 흉내 300판 · 변형 넷 · 단순 · 마구 100판씩)")
    func hardIsNeverEasierThanNormal() {
        // 12-07 제품 결정 K2. 같은 씨앗(판 31_000 + s·7_919 · 봇 s + 1)으로 보통 · 어려움을 돌려 봇이 이긴 판을 센다.
        // 대조기(scratch-core-k2-*/sw h k2plan) 값 — K2(맞받기 19pt): 사람 흉내 21 · 12 / 늦음 6걸음 20 · 8 / 걸음마다 생각 18 · 3 /
        //   차기 100% 8 · 3 / 점프 100% 14 · 7 / 단순 65 · 37 / 마구 7 · 0.
        //   K2 전(10pt): 사람 흉내 21 · **29** / 늦음 6걸음 20 · **28** / 걸음마다 생각 18 · **32** / 차기 100% 8 · **14** — 이 시험이 빨갛다.
        //   2,000판 × 씨앗 셋 열세 꼴 표는 SPEC-v0.2 §7.1.
        func wins(_ level: BumpSoccerPracticeLevel, games n: Int, bot: (UInt64) -> (BumpSoccerGame) -> BumpSoccerInput) -> Int {
            var w = 0
            for s in 0..<n {
                var g = BumpSoccerGame.practice(level, seed: UInt64(31_000 + s * 7_919))
                let next = bot(UInt64(s + 1))
                var t = 0
                while !g.isOver && t < 40_000 {
                    t += 1
                    g.tick(inputL: next(g), inputR: .none)
                }
                if g.winner == .left { w += 1 }
            }
            return w
        }
        func human(lag: Int = 18, think: Int64 = 4, kick: UInt64 = 70, jump: UInt64 = 60) -> (UInt64) -> (BumpSoccerGame) -> BumpSoccerInput {
            { seed in
                var b = HumanLikeBot(seed: seed, lag: lag, think: think, kickPct: kick, jumpPct: jump)
                return { g in b.input(g) }
            }
        }
        let bots: [(name: String, games: Int, make: (UInt64) -> (BumpSoccerGame) -> BumpSoccerInput)] = [
            ("사람 흉내", 300, human()),
            ("사람 흉내 · 늦음 6걸음", 100, human(lag: 6)),
            ("사람 흉내 · 걸음마다 생각", 100, human(think: 1)),
            ("사람 흉내 · 차기 100%", 100, human(kick: 100)),
            ("사람 흉내 · 점프 100%", 100, human(jump: 100)),
            ("단순(렌더)", 100, { _ in { g in Self.renderBot(g) } }),
            ("마구 누르기", 100, { seed in
                var b = MasherBot(seed: seed)
                return { g in b.input(g) }
            }),
        ]
        var humanNormal = 0
        var humanHard = 0
        for bot in bots {
            let normal = wins(.normal, games: bot.games, bot: bot.make)
            let hard = wins(.hard, games: bot.games, bot: bot.make)
            #expect(hard <= normal, "\(bot.name) \(bot.games)판: 어려움을 \(hard)판 · 보통을 \(normal)판 이겼다 — 어려움이 더 쉽다")
            if bot.name == "사람 흉내" {
                humanNormal = normal
                humanHard = hard
            }
        }
        // 기준선: 같은 표가 세기를 실제로 가른다(쉬움 100판 승률 > 보통 300판 승률) · 어려움에도 이길 여지가 있다.
        let humanEasy = wins(.easy, games: 100, bot: human())
        #expect(humanEasy * 300 > humanNormal * 100 * 2, "기준선: 사람 흉내가 쉬움 \(humanEasy)/100 · 보통 \(humanNormal)/300 — 세기가 안 갈린다")
        #expect(humanHard > 0, "사람 흉내가 어려움을 한 판도 못 이긴다 — 이길 여지가 없다")
    }

    @Test("공정 — 연습 규칙 · 같은 단계 컴퓨터끼리 600판씩(2 · 5 · 9): 결판 난 판 중 왼쪽 승률 45~55%")
    func leftSeatFairness() {
        for rung in [2, 5, 9] {
            var l = 0
            var r = 0
            for s in 0..<600 {
                let g = Self.cpuGame(rules: .practice, seed: UInt64(77 + s * 104_729), rung: rung)
                if g.winner == .left { l += 1 } else if g.winner == .right { r += 1 }
            }
            let pct = l * 1_000 / max(1, l + r)
            #expect(pct >= 450 && pct <= 550, "단계 \(rung): 왼쪽 \(l) · 오른쪽 \(r) → \(pct)‰")
        }
    }

    @Test("컴퓨터 — 단계표 10줄 · 속도 ≤ 사람 · 위 단계가 아래 단계를 더 자주 이긴다(1 대 10, 5 대 10)")
    func computerLadder() {
        #expect(BumpSoccerAI.table.count == 10 && BumpSoccerAI.table.allSatisfy { $0.speedPct <= 100 })
        #expect(BumpSoccerPracticeLevel.allCases.map(\.rung) == [2, 5, 9])
        for (lo, hi) in [(1, 10), (5, 10), (2, 9)] {
            var hiWins = 0
            for s in 0..<40 {
                // 자리 치우침을 지우려고 반은 바꿔 앉힌다.
                let swap = s % 2 == 1
                var g = BumpSoccerGame(rules: .practice, seed: UInt64(900 + s), cpuLeft: swap ? hi : lo, cpuRight: swap ? lo : hi)
                while !g.isOver { g.tick(inputL: .none, inputR: .none) }
                if g.winner == (swap ? .left : .right) { hiWins += 1 }
            }
            #expect(hiWins >= 28, "단계 \(hi) 가 \(lo) 를 40판 중 \(hiWins) 번만 이김")
        }
    }

    // MARK: 화면 쪽 한 겹

    @Test("자리 뒤집기 — R 화면을 뒤집으면 L 화면과 같다 · R 에서 화면 → 는 엔진 vx < 0 · 점수 왼쪽은 늘 내 골")
    func seatViewMirrors() {
        let g = BumpSoccerScript.run(BumpSoccerScript.duelCases[2]).game
        for seat in BumpSoccerSeat.allCases {
            let me = g.body(seat.side)
            let them = g.body(seat.other.side)
            let back = seat.other
            // 내 화면의 나 · 상대 · 공 x 를 다시 뒤집으면 상대 자리 화면의 그 사람 · 공 x 가 된다.
            #expect(K.fieldW - seat.screenX(units: me.x) == back.screenX(units: me.x))
            #expect(K.fieldW - seat.screenX(units: g.ball.x) == back.screenX(units: g.ball.x))
            #expect(seat.screenX(points: 100.5) + back.screenX(points: 100.5) == 292)
            _ = them
        }
        // R 자리: 화면 → 를 누르면 엔진 vx < 0, 내 화면에서 나는 오른쪽으로 간다.
        var d = BumpSoccerGame.duel()
        d = Self.play(d, ticks: 60)
        let seat = BumpSoccerSeat.right
        let startScreen = seat.screenX(units: d.bodyR.x)
        for _ in 0..<30 {
            d.tick(inputL: .none, inputR: seat.engineInput(screenLeft: false, screenRight: true, jump: false, kick: false))
        }
        #expect(d.bodyR.vx < 0 && seat.screenX(units: d.bodyR.x) > startScreen && seat.screenVX(units: d.bodyR.vx) > 0)
        // 점수: 왼쪽 숫자 = 내 골.
        #expect(BumpSoccerSeat.right.myGoals(g) == g.goalsR && BumpSoccerSeat.left.myGoals(g) == g.goalsL)
        #expect(BumpSoccerSeat.right.outcome(g.winner) == .win && BumpSoccerSeat.left.outcome(g.winner) == .loss)
        #expect(BumpSoccerSeat(leftUser: "AbC", me: "abc") == .left && BumpSoccerSeat(leftUser: "x", me: "y") == .right)
    }

    @Test("하늘 — 연습 쉬움 · 보통 · 어려움 → 아침 · 해질녘 · 밤, 1:1 은 씨앗으로 해질녘 · 밤 둘만(둘 다 나오고 같은 씨앗은 같은 그림)")
    func backdrops() {
        #expect(BumpSoccerPracticeLevel.allCases.map(BumpSoccerBackdrop.practice) == [.morning, .dusk, .night])
        var dusk = 0
        var night = 0
        for s in Int64(0)..<1_000 {
            let pick = BumpSoccerBackdrop.duel(seed: s &* 0x2545_F491_4F6C_DD1D)
            #expect(pick != .morning)
            #expect(pick == BumpSoccerBackdrop.duel(seed: s &* 0x2545_F491_4F6C_DD1D))
            if pick == .dusk { dusk += 1 } else { night += 1 }
        }
        #expect(dusk > 400 && night > 400, "해질녘 \(dusk) · 밤 \(night)")
        // 자리 동전(시드 아래 비트)과 엮이지 않는다: 아래 비트로 나눠도 둘 다 반쯤.
        var oddNight = 0
        for s in stride(from: Int64(1), to: 2_000, by: 2) where BumpSoccerBackdrop.duel(seed: s) == .night { oddNight += 1 }
        #expect(oddNight > 400 && oddNight < 600)
    }

    @Test("걸음 구동 — 1/60초 120장 = 1/120초 120장 = 120걸음 · 프레임 최대 4걸음 · 새 누름은 첫 걸음에만 · 0걸음 프레임의 누름은 남는다")
    func pacerAndLatch() {
        var p = BumpSoccerPacer()
        var n = 0
        for _ in 0..<60 { n += p.advance(seconds: 1.0 / 60.0) }
        #expect(n == 120)
        var q = BumpSoccerPacer()
        var m = 0
        for _ in 0..<120 { m += q.advance(seconds: 1.0 / 120.0) }
        #expect(m == 120)
        var r = BumpSoccerPacer()
        #expect(r.advance(seconds: 3.0) == 4 && r.accumulator < 1_000)
        #expect(r.advance(seconds: -1) == 0 && r.advance(seconds: .nan) == 0)
        var latch = BumpSoccerInputLatch()
        latch.heldRight = true
        latch.pressJump()
        let first = latch.next()
        let second = latch.next()
        #expect(first.jump && first.right && !second.jump && second.right)
        latch.pressKick()
        latch.releaseAll()
        #expect(!latch.next().kick && !latch.heldRight)
    }

    @Test("끝 사유 문구 — RULES §2.13 표 그대로(판돈 0 갈래 · 앱 다시 켜짐 · 모르는 사유는 빈 줄)")
    func endReasonTexts() {
        typealias T = BumpSoccerNoticeText
        #expect(T.endReason(.goals, outcome: .win) == "먼저 5골을 넣었어요")
        #expect(T.endReason(.goals, outcome: .loss) == "상대가 먼저 5골을 넣었어요")
        #expect(T.endReason(.time, outcome: .win) == "60초 끝 — 골이 더 많아요")
        #expect(T.endReason(.time, outcome: .loss) == "60초 끝 — 상대 골이 더 많아요")
        #expect(T.endReason(.golden, outcome: .win) == "연장에서 먼저 넣었어요")
        #expect(T.endReason(.golden, outcome: .loss) == "연장에서 상대가 먼저 넣었어요")
        #expect(T.endReason(.golden, outcome: .draw) == "연장에서도 골이 안 나 비겼어요")
        #expect(T.endReason(.resign, outcome: .loss, resignReason: "lost_state") == "앱이 다시 켜져 이번 판은 졌어요")
        #expect(T.endReason(.resign, outcome: .win) == "상대가 기권했어요")
        #expect(T.endReason(.disconnect, outcome: .win) == "상대 연결이 끊겼어요")
        #expect(T.endReason(.disconnect, outcome: .loss) == "연결이 끊겨 이번 판은 졌어요")
        #expect(T.endReason(.voidDesync, outcome: .draw, stake: 5) == "판이 무효가 되어 판돈을 돌려받았어요")
        #expect(T.endReason(.voidCap, outcome: nil, stake: 0) == "판이 무효가 됐어요 · 전적에 남지 않아요")
        #expect(T.endReason(.voidInfra, outcome: nil, stake: 3) == "서버 문제로 판이 무효가 됐어요 · 판돈을 돌려받았어요")
        #expect(T.endReason(.slowLink, outcome: nil, stake: 10) == "연결이 느려 판을 시작하지 않았어요 · 판돈을 돌려받았어요")
        #expect(T.endReason(.noShow, outcome: .draw, meReady: true, opponentReady: false, stake: 0) == "상대가 준비하지 않아 판돈 없는 판이에요")
        #expect(T.endReason(BumpSoccerEndReason(server: "새_사유"), outcome: .win) == "")
        #expect(BumpSoccerEndReason(server: "void_no_final") == .voidNoFinal && BumpSoccerEndReason(server: nil) == .unknown)
        // 엔진 끝 → 서버 어휘.
        #expect(BumpSoccerScript.run(BumpSoccerScript.duelCases[3]).game.finish.map(BumpSoccerEndReason.init) == .time)
        #expect(T.scoreLine(mine: 3, theirs: 2) == "나 3 : 2 상대" && T.practiceResult(mine: 3, theirs: 1) == "이겼어요 · 3 : 1")
        #expect(T.practiceChip(.normal) == "연습 · 보통" && T.gameName.utf8.count > 15)
    }

    // MARK: 상표 · 소스 계약

    /// 금지어(설계서 v0.1 §1). 이 파일에 글자 그대로 두지 않으려고 조각을 이어 만든다.
    static let bannedWords: [String] = [
        ["HEAD", " ", "SOCCER"], ["헤드", " ", "사커"], ["헤드", "볼"], ["HEAD", " ", "BALL"], ["HEAD", " ", "BASKETBALL"],
        ["head", "_", "soccer"], ["Head", "Soccer"], ["head", "soccer"], ["헤드", "사커"],
    ].map { $0.joined() }

    static func containsBanned(_ text: String) -> String? {
        let folded = text.lowercased()
        for w in bannedWords where folded.contains(w.lowercased()) { return w }
        let squeezed = folded.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        for w in ["head" + "soccer", "headball", "헤드" + "사커", "헤드볼"] where squeezed.contains(w) { return w }
        return nil
    }

    @Test("상표 — 금지어가 박치기 축구 소스 · 시험 · 골든 · 파일 이름에 없다(훑기가 금지어를 실제로 잡는지도 잰다)")
    func noTrademarkWords() throws {
        // 훑기가 살아 있다는 증거(기준선): 이어 만든 금지어가 든 글은 잡혀야 한다.
        #expect(Self.containsBanned("let x = \"" + Self.bannedWords[0] + "\"") != nil)
        #expect(Self.containsBanned("let y = \"" + "Head" + "-" + "Soccer\"") != nil)
        #expect(Self.containsBanned("아잉 박치기 축구 · bump_soccer · BumpSoccerGame") == nil)
        let root = CheckCoreSourceLayout.repoRoot
        var files: [URL] = []
        for dir in ["Sources/CheckCore", "Tests/checkTests", "Tests/checkTests/GoldenExport/games-tetris-minigame",
                    "Tests/checkTests/Fixtures/bump-soccer", "contract/golden/bump-soccer"] {
            let url = root.appendingPathComponent(dir, isDirectory: true)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
            for n in names where n.lowercased().contains("bumpsoccer") || dir.hasSuffix("bump-soccer") {
                files.append(url.appendingPathComponent(n))
            }
        }
        #expect(files.count >= 15, "훑은 파일이 \(files.count) 개뿐 — 자리가 바뀌었나")
        for f in files {
            #expect(Self.containsBanned(f.lastPathComponent) == nil, "파일 이름에 금지어: \(f.lastPathComponent)")
            if f.lastPathComponent == "BumpSoccerEngineTests.swift" { continue }   // 이 파일은 조각만 든다
            let text = try String(contentsOf: f, encoding: .utf8)
            #expect(Self.containsBanned(text) == nil, "\(f.lastPathComponent) 에 금지어")
        }
    }

    /// `w` 가 낱말로 나오나 — 글자로 시작하는 `w` 는 앞 글자가 이름 글자(글자 · 숫자 · _)면 다른 이름의 꼬리로 보고 건너뛴다.
    static func containsToken(_ code: String, _ w: String) -> Bool {
        var rest = code[...]
        while let r = rest.range(of: w) {
            guard let first = w.first, first.isLetter, r.lowerBound > code.startIndex else { return true }
            let before = code[code.index(before: r.lowerBound)]
            if !(before.isLetter || before.isNumber || before == "_") { return true }
            rest = code[r.upperBound...]
        }
        return false
    }

    /// 주석 · 글자 리터럴을 걷는다(소스 계약은 주석에 쓴 설명을 세지 않는다).
    static func strippedSwift(_ text: String) -> String {
        var out = ""
        var i = text.startIndex
        var inLine = false
        var block = 0
        var inString = false
        while i < text.endIndex {
            let c = text[i]
            let next = text.index(after: i) < text.endIndex ? text[text.index(after: i)] : "\0"
            if inLine {
                if c == "\n" { inLine = false; out.append(c) }
            } else if block > 0 {
                if c == "*" && next == "/" { block -= 1; i = text.index(after: i) } else if c == "/" && next == "*" { block += 1; i = text.index(after: i) }
            } else if inString {
                if c == "\\" { i = text.index(after: i) } else if c == "\"" { inString = false }
            } else if c == "/" && next == "/" {
                inLine = true
            } else if c == "/" && next == "*" {
                block = 1
                i = text.index(after: i)
            } else if c == "\"" {
                inString = true
                out.append("\"\"")
            } else {
                out.append(c)
            }
            i = text.index(after: i)
        }
        return out
    }

    @Test("엔진 소스 — 실수 · 초월함수 · 벽시계 · 무작위 이름이 없다(주석 · 글자 걷고 — 걷기가 실제 코드를 남기는지도)")
    func engineSourcesStayInteger() throws {
        let banned = ["Double", "Float", "CGFloat", "TimeInterval", "Date(", "sin(", "cos(", "tan(", "atan", "sqrt(", "pow(", "exp(",
                      "log(", "hypot", ".random", "Decimal", "DispatchTime", "ContinuousClock", "CACurrentMediaTime", "Foundation"]
        // 기준선: 걷기가 주석 속 금지어는 지우고 코드 속 금지어는 남긴다.
        #expect(!Self.strippedSwift("let a = 1 // Double").contains("Double"))
        #expect(Self.strippedSwift("let a: Double = 1 /* sin( */").contains("Double"))
        #expect(!Self.strippedSwift("let s = \"sqrt(\"").contains("sqrt("))
        // 기준선: 낱말 경계 — 엔진 자체 `isqrt(` 는 걸리지 않고 맨 `sqrt(` · `.random` 은 걸린다.
        #expect(!Self.containsToken("let d = K.isqrt(d2)", "sqrt(") && Self.containsToken("let d = sqrt(d2)", "sqrt("))
        #expect(Self.containsToken("x = Int.random(in: 0..<3)", ".random") && !Self.containsToken("BumpSoccerRandom(seed: 1)", ".random"))
        for name in ["BumpSoccerGame.swift", "BumpSoccerAI.swift", "BumpSoccerStateFields.swift"] {
            let text = try String(contentsOf: CheckCoreSourceLayout.coreDirectory.appendingPathComponent(name), encoding: .utf8)
            let code = Self.strippedSwift(text)
            #expect(code.contains("struct") || code.contains("extension"), "\(name) 를 못 읽었다")
            for w in banned { #expect(!Self.containsToken(code, w), "\(name) 에 \(w)") }
        }
    }
}
