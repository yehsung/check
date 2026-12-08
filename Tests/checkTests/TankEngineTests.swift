// 아잉 탱크 — 엔진 시험(설계서 .claude/minigames-1206/tank/SPEC-v0.1.md §3 · §4 · §5 · §8 · §9, 이름은 v2/SPEC-v0.2-DELTA.md).
//
// 기준값은 엔진을 보지 않고 설계서에서 따로 쓴 파이썬 참조(`tank/scratch-engine-5n3E/py/tankref.py`)가 냈다:
//   · Fixtures/tank/parity.txt          — 장면 29 + 봇 20(1~20번째 판에서 시작) + 막 누름 10 = 59 대본
//   · Fixtures/tank/parity-python.txt   — 파이썬이 대본마다 낸 '걸음마다 지문 · 사건 접기' · 끝 지문 · 끝 상태
//   · Fixtures/tank/named.txt · named-python.txt — 설계서 §9.8 의 이름 붙은 대본 여덟(골든 scripted.json 의 재료)
// 같은 파이썬 출력은 개발 중 걸음마다(틱마다) 지문 · 사건 비트를 대조했고(대본 196개 · 22만 2,418걸음 같음), 여기서는 접은 값으로 잠근다.
import Foundation
import Testing
@testable import CheckCore

private func cc(_ x: Int, _ y: Int) -> (x: Int, y: Int) { (x * 1024 + 512, y * 1024 + 512) }

// MARK: - 산수

@Suite("아잉 탱크 — 산수(각도 표 · 방향 번호 · 난수 · 지문)")
struct TankMathTests {
    @Test("Q · T 표 = sin · tan 반올림(시험만 실수로 다시 셈 — 앱은 표만)")
    func tablesMatchTrig() {
        #expect(TankMath.q.count == 65 && TankMath.t.count == 32)
        for r in 0...64 {
            #expect(TankMath.q[r] == Int((1024 * sin(Double(r) * .pi / 128)).rounded()), "Q[\(r)]")
        }
        for j in 0..<32 {
            #expect(TankMath.t[j] == Int((65_536 * tan((Double(j) + 0.5) * .pi / 128)).rounded()), "T[\(j)]")
        }
    }

    @Test("방향 벡터 dir(k) — 네 사분면 · 감기(−1 = 255, 256 = 0) · 길이 1024 ± 1")
    func directionVectors() {
        #expect(TankMath.dir(0) == (1024, 0) && TankMath.dir(64) == (0, 1024))
        #expect(TankMath.dir(128) == (-1024, 0) && TankMath.dir(192) == (0, -1024))
        #expect(TankMath.dir(-1) == TankMath.dir(255) && TankMath.dir(256) == TankMath.dir(0) && TankMath.dir(-257) == TankMath.dir(255))
        for k in 0..<256 {
            let v = TankMath.dir(k)
            let a = Double(k) * 2 * .pi / 256
            #expect(abs(Double(v.x) - 1024 * cos(a)) <= 0.5 + 1e-9 && abs(Double(v.y) - 1024 * sin(a)) <= 0.5 + 1e-9, "dir(\(k))")
        }
    }

    @Test("방향 번호 index — atan2 에서 반 걸음 안 · 0 벡터는 이전 값 · 파이썬과 같은 점")
    func indexNearest() {
        #expect(TankMath.index(0, 0, previous: 9) == 9)
        // 파이썬 참조 값(0 · 64 · 128 · 192 · 대각 32 · 짧은 벡터).
        #expect(TankMath.index(1024, 0, previous: 9) == 0 && TankMath.index(0, 1024, previous: 9) == 64)
        #expect(TankMath.index(-1024, 0, previous: 9) == 128 && TankMath.index(0, -1024, previous: 9) == 192)
        #expect(TankMath.index(1000, 1000, previous: 0) == 32 && TankMath.index(-3, 7, previous: 0) == 80)
        #expect(TankMath.index(5, -2, previous: 0) == 240)
        var worst = 0.0
        var n = 0
        for dx in stride(from: -2600, through: 2600, by: 53) {
            for dy in stride(from: -2600, through: 2600, by: 61) where dx != 0 || dy != 0 {
                let k = TankMath.index(dx, dy, previous: 0)
                #expect((0..<256).contains(k))
                let exact = atan2(Double(dy), Double(dx)) * 128 / .pi
                var d = abs(exact - Double(k)).truncatingRemainder(dividingBy: 256)
                d = min(d, 256 - d)
                worst = max(worst, d)
                n += 1
            }
        }
        #expect(n > 8_000)
        // T 표를 65536 배에서 반올림한 어긋남: tan 오차 ≤ 0.5/65536 → 각 오차 ≤ 7.6e-6 rad ≈ 0.0003 걸음. 그래서 반 걸음 + 0.0004.
        #expect(worst <= 0.5004, "가장 먼 어긋남 \(worst) 걸음")
        #expect(worst > 0.4, "기준선: 격자가 반 걸음 경계 근처를 실제로 지난다(\(worst))")
    }

    @Test("짧은 쪽 차이 diff — −128…127, 지금 + 차이 = 원함")
    func shortDiff() {
        #expect(TankMath.diff(10, 250) == 16 && TankMath.diff(250, 10) == -16 && TankMath.diff(0, 128) == -128)
        for w in stride(from: 0, to: 256, by: 7) {
            for c in stride(from: 0, to: 256, by: 5) {
                let d = TankMath.diff(w, c)
                #expect(d >= -128 && d <= 127 && ((c + d) % 256 + 256) % 256 == w)
            }
        }
    }

    @Test("난수 — 판 시도 씨앗 유도 · SplitMix64 출력 · roll 이 파이썬 값과 같다")
    func randomMatchesReference() {
        var r = TankRandom(runSeed: 0x0123_4567_89AB_CDEF, stage: 7, attempt: 2)
        #expect(r.state == 0xf812_2ddf_a7db_0c88)
        let outs: [UInt64] = [r.next(), r.next(), r.next()]
        #expect(outs == [0x678c_0214_86f8_94c3, 0xfbb7_4116_4774_4c1f, 0xe792_986a_d7ef_2749])
        var q = TankRandom(runSeed: 0x0123_4567_89AB_CDEF, stage: 7, attempt: 2)
        let rolls: [Int] = [q.roll(100), q.roll(7), q.roll(256), q.roll(1)]
        #expect(rolls == [10, 5, 53, 0])
        // MiniGameRandom 과 같은 식
        var a = TankRandom(state: 0xDEAD_BEEF)
        var b = MiniGameRandom(seed: 0xDEAD_BEEF)
        for _ in 0..<5 { #expect(a.next() == b.next()) }
        // 기준선: 판 · 시도가 다르면 상태가 다르다
        #expect(TankRandom(runSeed: 1, stage: 1, attempt: 0).state != TankRandom(runSeed: 1, stage: 1, attempt: 1).state)
        #expect(TankRandom(runSeed: 1, stage: 2, attempt: 0).state != TankRandom(runSeed: 1, stage: 1, attempt: 0).state)
    }

    @Test("FNV-1a 64 — 빈 것 = 시작값, 음수는 2의 보수 8바이트(파이썬 값)")
    func fnvMatchesReference() {
        #expect(TankFNV().value == 0xcbf2_9ce4_8422_2325)
        var h = TankFNV()
        for v in [1, -1, 0x7FFF_FFFF, -(1 << 40)] { h.add(v) }
        #expect(h.value == 0x0fc0_d7a2_e090_2813)
        var h2 = TankFNV()
        for v in [1, -1, 0x7FFF_FFFF, -(1 << 40) + 1] { h2.add(v) }
        #expect(h2.value != h.value)
    }
}

// MARK: - 지도

@Suite("아잉 탱크 — 20판 지도(규칙 · 구성 · 판 묶음)")
struct TankStageTests {
    /// 설계서 §5.2 판마다 적 구성(글자 정렬 전).
    static let composition = ["zz", "cz", "rrz", "wwn", "uzw", "hww", "fzc", "crn", "ufww", "Xzz", "hcww", "rrrf", "uunz", "huwzz",
                              "ffrr", "ccnn", "hwwwu", "rrufc", "hnufr", "X"]

    /// 지도 규칙(§5.1)을 어긴 까닭들(비면 통과).
    static func violations(_ def: TankStageDef) -> [String] {
        guard let layout = def.parse() else { return ["못 읽음"] }
        var bad: [String] = []
        let solid = { (c: Int) in layout.cells[c] == 1 || layout.cells[c] == 2 || layout.cells[c] == 3 }
        var seen = Set([layout.me])
        var queue = [layout.me]
        while let c = queue.popLast() {
            for d in 0..<4 {
                let n = TankConst.neighbor(c, d)
                if n >= 0 && !solid(n) && !seen.contains(n) {
                    seen.insert(n)
                    queue.append(n)
                }
            }
        }
        if (0..<TankConst.cellCount).contains(where: { !solid($0) && !seen.contains($0) }) { bad.append("길 끊김") }
        if layout.enemies.isEmpty { bad.append("적 없음") }
        if let near = layout.enemies.map({ TankConst.chebyshev($0.cell, layout.me) }).min(), near < 5 { bad.append("가까운 적 \(near)") }
        var g = TankEngine(seed: 0, startStage: def.number, custom: [def.number: def])
        g.start()
        let me = g.tanks[0]
        let hidden = g.tanks.dropFirst().filter { !g.sees(me.x, me.y, $0.x, $0.y) }.count
        if def.number >= 3 && hidden == 0 { bad.append("숨은 적 없음") }
        if layout.enemies.contains(where: { $0.kind == .boss }) && def.bossPhase2 && layout.spawns.count < 2 { bad.append("부하 자리 부족") }
        return bad
    }

    @Test("20판 모두 읽힘 · 번호 1…20 · 규칙 ①~④ · 구성표 · 20번째 부하 자리 둘 이상")
    func allStagesFollowRules() {
        #expect(TankStages.all.count == 20 && TankStages.count == 20)
        for (i, def) in TankStages.all.enumerated() {
            #expect(def.number == i + 1)
            #expect(!def.line.isEmpty)
            #expect(Self.violations(def).isEmpty, "\(def.number)번째: \(Self.violations(def))")
            let letters = String(def.parse()?.enemies.map { $0.kind.letter } ?? [])
            #expect(letters.sorted() == Self.composition[i].sorted(), "\(def.number)번째 구성 \(letters)")
        }
        #expect(TankStages.stage(10).bossHP == 3 && !TankStages.stage(10).bossPhase2)
        #expect(TankStages.stage(20).bossHP == 5 && TankStages.stage(20).bossPhase2 && (TankStages.stage(20).parse()?.spawns.count ?? 0) >= 2)
    }

    @Test("기준선: 규칙 검사기가 나쁜 지도를 실제로 잡는다(가까운 적 · 끊긴 길 · 숨은 적 없음 · 모르는 글자)")
    func checkerRejectsBadMaps() {
        var rows = Array(repeating: ".............", count: 11)
        rows[5] = "..@.z........"   // 체비셰프 2
        #expect(Self.violations(TankStageDef(number: 3, line: "x", rows: rows)).contains { $0.hasPrefix("가까운 적") })
        rows = Array(repeating: ".............", count: 11)
        rows[5] = "..@.........z"
        #expect(Self.violations(TankStageDef(number: 3, line: "x", rows: rows)).contains("숨은 적 없음"))
        var cut = Array(repeating: ".............", count: 11)
        cut[5] = "..@.....z...."
        cut[1] = "BBB.........."
        cut[0] = "..B.........."
        #expect(Self.violations(TankStageDef(number: 1, line: "x", rows: cut)).contains("길 끊김"))
        var odd = Array(repeating: ".............", count: 11)
        odd[3] = "......Q......"
        #expect(TankStageDef(number: 1, line: "x", rows: odd).parse() == nil)
        #expect(TankStageDef(number: 1, line: "x", rows: Array(odd.prefix(10))).parse() == nil)
    }

    @Test("이어하기 자리 1 · 6 · 11 · 16 — 판 번호 → 묶음 첫 판")
    func checkpoints() {
        #expect(TankStages.checkpoints == [1, 6, 11, 16])
        let got = (1...20).map { TankStages.checkpoint(containing: $0) }
        #expect(got == [1, 1, 1, 1, 1, 6, 6, 6, 6, 6, 11, 11, 11, 11, 11, 16, 16, 16, 16, 16])
    }

    @Test("판 할 일 한 줄 · 지도에 옛 사무실 낱말이 없다(v0.2 §1)")
    func noOfficeWords() {
        let old = ["책상", "고무콩", "알람", "따르릉", "커피", "포스트잇", "데스크", "머그", "키보드", "졸음", "지각", "산책", "우산", "회의", "프린터", "야근", "사무실"]
        for def in TankStages.all {
            for w in old { #expect(!def.line.contains(w), "\(def.number)번째 줄에 \(w)") }
        }
    }

    @Test("판 시작 지문 = 파이썬 참조(1번째 판 · 씨앗 0xC0FFEE · 소개 0틱)")
    func startFingerprint() {
        var g = TankEngine(seed: 0xC0FFEE, startStage: 1)
        g.start()
        #expect(g.fingerprint == 0xd5a4_57e7_227c_1cae)
        #expect(g.phase == .intro && g.phaseLeft == 90 && g.tanks.count == 3 && g.tanks[0].aim == 192)
    }
}

// MARK: - 점수

@Suite("아잉 탱크 — 점수 한 정수 · 상한 · 글자(§8)")
struct TankScoreTests {
    @Test("깬 판 × 100000 + (99999 − 묶음 0.1초) · 0 판은 0 · 상한 2,099,999")
    func formula() {
        #expect(TankConst.score(clearedStage: 0, groupTicks: 5) == 0)
        #expect(TankConst.score(clearedStage: 1, groupTicks: 0) == 199_999)
        #expect(TankConst.score(clearedStage: 13, groupTicks: 834 * 6 + 5) == 1_300_000 + 99_999 - 834)
        #expect(TankConst.score(clearedStage: 5, groupTicks: 10_000_000) == 500_000)
        #expect(TankConst.score(clearedStage: 20, groupTicks: 0) == TankConst.maxScore && TankConst.maxScore == 2_099_999)
        // 같은 판이면 빠를수록 높다 · 한 판 더 깨면 언제나 높다
        #expect(TankConst.score(clearedStage: 7, groupTicks: 600) > TankConst.score(clearedStage: 7, groupTicks: 606))
        #expect(TankConst.score(clearedStage: 8, groupTicks: 10_000_000) > TankConst.score(clearedStage: 7, groupTicks: 0))
        for (s, t) in [(1, 0), (6, 5999), (13, 5004), (20, 599_994)] {
            let v = TankConst.score(clearedStage: s, groupTicks: t)
            let d = TankConst.decode(score: v)
            #expect(d.stage == s && d.deciseconds == min(t / 6, 99_999))
        }
    }

    @Test("글자 — 'N번째 판 · m:ss.d', 0 점은 '깬 판 없음'")
    func text() {
        #expect(TankScoreText.score(1_300_000 + 99_999 - 834) == "13번째 판 · 1:23.4")
        #expect(TankScoreText.score(0) == "깬 판 없음")
        #expect(TankScoreText.score(TankConst.maxScore) == "20번째 판 · 0:00.0")
        #expect(TankScoreText.clock(ticks: 10_800) == "3:00.0" && TankScoreText.clock(ticks: 65) == "0:01.0")
        #expect(TankScoreText.stageName(6) == "6번째 판")
    }
}

// MARK: - 파이썬 참조 대조

@Suite("아잉 탱크 — 파이썬 참조와 걸음마다 같음(59 대본 + 이름 붙은 8)")
struct TankParityTests {
    static func compare(_ scripts: String, _ summary: String, expectCount: Int) {
        let cases = TankScript.parse(TankScript.fixture(scripts))
        let want = TankPythonSummary.load(summary)
        #expect(cases.count == expectCount && want.count == expectCount, "고정물을 못 읽었다(\(cases.count) · \(want.count))")
        var ticks = 0
        for c in cases {
            guard let w = want[c.name] else {
                Issue.record("파이썬 요약에 \(c.name) 없음")
                continue
            }
            let run = c.run()
            let g = run.engine
            ticks += c.inputs.count
            #expect(c.inputs.count == w.ticks, "\(c.name) 틱 수")
            #expect(TankScript.hex(run.fold) == w.fold, "\(c.name) 걸음 접기")
            #expect(TankScript.hex(g.fingerprint) == w.last, "\(c.name) 끝 지문")
            let got: [Int] = [g.score, g.phase.rawValue, g.stage, g.lives, g.cleared, g.tickNo]
            let expected: [Int] = [w.score, w.phase, w.stage, w.lives, w.cleared, w.tickNo]
            #expect(got == expected, "\(c.name) 끝 상태")
        }
        #expect(ticks > 0)
    }

    @Test("장면 29 · 봇 20 · 막 누름 10")
    func parity() { Self.compare("parity.txt", "parity-python.txt", expectCount: 59) }

    @Test("이름 붙은 대본 8(가만히 · 이동만 · 튕겨 맞히기 · 내 탄 · 블록 깨기 · 지뢰 이어 터짐 · 방패 되받아침 · 큰 탱크 10번째)")
    func named() { Self.compare("named.txt", "named-python.txt", expectCount: 8) }

    @Test("기준선: 입력 한 틱 · 씨앗 하나만 달라도 접기가 갈린다 · 봇이 여러 판을 실제로 깬다")
    func baselineDiffers() {
        let cases = TankScript.parse(TankScript.fixture("parity.txt"))
        guard var c = cases.first(where: { $0.name == "bot-1" }) else {
            Issue.record("bot-1 없음")
            return
        }
        let base = c.run().fold
        c.inputs[200] ^= TankInput.fire
        #expect(c.run().fold != base)
        var d = cases.first { $0.name == "bot-1" }!
        d.seed ^= 1
        #expect(d.run().fold != base)
        let want = TankPythonSummary.load("parity-python.txt")
        #expect((want.values.map(\.cleared).max() ?? 0) >= 3, "봇 대본이 판을 깨는 길도 지난다")
        #expect(want.values.contains { $0.phase == TankPhase.result.rawValue && $0.score > 0 })
    }
}

// MARK: - 경계 장면

@Suite("아잉 탱크 — 경계 장면 29(꼭 지날 일을 Swift 엔진으로 다시 잰다)")
struct TankSceneTests {
    typealias Check = @Sendable (TankScript.Run) -> Bool

    static let checks: [String: Check] = [
        "corner-double": { r in r.ticks(.bounce).contains(1) && r.ticks(.shellFizzled).contains(1) },
        "bounce-then-pop": { r in r.ticks(.bounce).count == 1 && r.ticks(.shellFizzled).count == 1 },
        "muzzle-solid-and-block": { r in
            r.ticks(.fizzle).contains(1) && r.ticks(.blockBroken).contains(5) && r.ticks(.fire).contains(5) && r.states[5].tanks[0].cool == 12
        },
        "self-hit": { r in !r.ticks(.bounce).isEmpty && !r.ticks(.meHit).isEmpty && r.engine.lives == 2 },
        "shell-pair-300": { r in r.ticks(.shellsCollide) == [7] && r.engine.shells.count == 4 },
        "mine-chain": { r in
            let b = r.ticks(.mineBoom)
            return b.count == 2 && b[1] == b[0] + 1 && !r.ticks(.blockBroken).isEmpty
        },
        "mine-reach-edge": { r in r.ticks(.enemyDown).count == 1 && !r.states[1].tanks[1].alive && r.states[1].tanks[2].alive },
        "shield-edge": { r in r.ticks(.reflect).count == 1 && r.ticks(.enemyDown).count == 1 },
        "boss-invuln": { r in r.ticks(.bossHit).count == 1 && r.ticks(.bossShrug).count == 1 },
        "clear-beats-hit": { r in
            !r.ticks(.stageClear).isEmpty && r.ticks(.stageClear) == r.ticks(.meHit) && r.engine.lives == 3 && r.engine.phase == .cleared
        },
        "time-up": { r in r.ticks(.timeUp) == [10] && r.engine.lives == 2 },
        "rammer-corridor": { r in !r.ticks(.meHit).isEmpty && !r.ticks(.rammerTurn).isEmpty },
        "builder-cancel": { r in !r.ticks(.blockPlacing).isEmpty && !r.ticks(.placingFailed).isEmpty && r.ticks(.blockPlaced).isEmpty },
        "builder-place": { r in r.ticks(.blockPlacing) == [1] && r.ticks(.blockPlaced) == [20] && r.engine.cells[3 * 13 + 6] == 4 },
        "caller-gather": { r in
            !r.ticks(.callerRing).isEmpty && !r.ticks(.meetingStart).isEmpty && r.states.contains { $0.tanks[1].mode == 2 }
                && r.states.contains { max(abs($0.tanks[1].x - $0.tanks[3].x), abs($0.tanks[1].y - $0.tanks[3].y)) <= 1024 }
        },
        "boss-bounce-shot": { r in
            guard let t = r.ticks(.enemyFire).first else { return false }
            let s = r.states[t - 1]
            return !s.sees(s.tanks[1].x, s.tanks[1].y, s.tanks[0].x, s.tanks[0].y)
        },
        "boss-summon-clear": { r in
            !r.ticks(.minionSummon).isEmpty && !r.ticks(.allClear).isEmpty && r.engine.tanks.dropFirst().allSatisfy { !$0.alive }
                && r.states.contains { $0.tanks.contains { $0.minion && $0.alive } }
        },
        "sticky-slow": { r in r.states[1].tanks[0].x == cc(3, 5).x + 20 && r.states[4].tanks[0].x == cc(3, 5).x + 80 },
        "corner-assist": { r in r.engine.tanks[0].x > cc(5, 5).x && r.engine.tanks[0].y == cc(2, 5).y + 150 },
        "shell-life": { r in r.ticks(.shellFizzled) == [601] },
        "diagonal-slide": { r in r.engine.tanks[0].y == cc(3, 5).y - 5 * 29 && r.engine.tanks[0].x == cc(3, 5).x + 40 * 29 },
        "enemy-flee": { r in r.states.contains { $0.tanks[1].mode == 1 } && !r.ticks(.mineBoom).isEmpty },
        "last-life": { r in
            !r.ticks(.gameOver).isEmpty && !r.ticks(.result).isEmpty && r.engine.phase == .result && r.engine.score == 0
        },
        "advance-to-6": { r in
            !r.ticks(.stageClear).isEmpty && !r.ticks(.checkpoint).isEmpty && r.engine.stage == 6
                && r.engine.score == 5 * 100_000 + 99_999 - 91 / 6 && r.engine.groupTicks < 200
        },
        "fire-buffer": { r in r.ticks(.fire) == [1, 13, 25, 50] },
        "max-four": { r in
            r.ticks(.fire).count >= 4 && r.states.map { s in s.shells.filter { $0.owner == 0 }.count }.max() == 4
        },
        "triple-fan": { r in !r.ticks(.enemyFire).isEmpty && r.states.map(\.shells.count).max() == 3 },
        "friendly-fire": { r in r.ticks(.enemyDown).count == 1 && r.ticks(.meHit).isEmpty },
        "sticky-drop": { r in r.ticks(.stickyDrop).first == 5 },
    ]

    @Test("장면마다 꼭 지날 일(29) — 설명표와 같은 이름")
    func scenes() {
        let all = TankScript.parse(TankScript.fixture("parity.txt"))
        let names = TankScript.fixture("scenes-must.txt").split(separator: "\n").map { String($0.split(separator: "\t")[0]) }
        #expect(names.count == 29 && Set(names) == Set(Self.checks.keys), "장면 목록과 검사표가 같다")
        for name in names {
            guard let c = all.first(where: { $0.name == name }), let check = Self.checks[name] else {
                Issue.record("\(name) 대본 없음")
                continue
            }
            #expect(check(c.run(keepStates: true)), "\(name)")
        }
    }

    @Test("기준선: 장면을 한 군데 틀면 검사가 빨개진다(쉼 · 지뢰 거리 · 시간 · 목숨)")
    func checksDiscriminate() {
        let all = TankScript.parse(TankScript.fixture("parity.txt"))
        func broken(_ name: String, _ edit: (inout TankScript) -> Void) -> Bool {
            guard var c = all.first(where: { $0.name == name }), let check = Self.checks[name] else { return false }
            edit(&c)
            return !check(c.run(keepStates: true))
        }
        // 발사 기억: 13틱 쏨이 8틱 누름의 기억이다 — 누름을 6틱 일찍 빼면 그 발사는 없다.
        #expect(broken("fire-buffer") { c in c.inputs[7] = TankInput.make(aim: 0) })
        // 지뢰 범위 1434: 둘째 멈춤 탱크를 1434 안으로 당기면 둘 다 쓰러진다.
        #expect(broken("mine-reach-edge") { c in
            c.sets = c.sets.map { $0[0] == "tank" && $0[2] == "x" ? ["tank", "2", "x", String(Int($0[3])! - 2)] : $0 }
        })
        // 시간: 10,790 → 10,780 이면 10틱째가 아니다.
        #expect(broken("time-up") { c in c.sets = [["game", "stageTick", "10780"]] })
        // 판 깸이 맞음을 이긴다: 적 탄을 빼면 판 깸이 없다.
        #expect(broken("clear-beats-hit") { c in c.sets.removeFirst() })
    }
}

// MARK: - 흐름 · 지문

@Suite("아잉 탱크 — 단계 흐름 · 지문 칸")
struct TankFlowTests {
    @Test("같은 씨앗 = 같은 지문 · 다른 씨앗 = 다른 지문(봇 없이 가만히 600틱)")
    func determinism() {
        func run(_ seed: UInt64) -> UInt64 {
            var g = TankEngine(seed: seed, startStage: 4)
            g.start()
            var h = TankFNV()
            for _ in 0..<600 {
                g.tick(0)
                h.add(g.fingerprint)
            }
            return h.value
        }
        #expect(run(42) == run(42))
        #expect(run(42) != run(43))
    }

    @Test("소개 90틱 → 놀이 · 준비 · 결과 단계는 틱이 흐르지 않는다 · 그만두기는 지금 점수로 끝")
    func phases() {
        var g = TankEngine(seed: 1, startStage: 1)
        let ready = g.fingerprint
        g.tick(TankInput.make(move: 8, fire: true))
        #expect(g.fingerprint == ready && g.tickNo == 0)
        g.start()
        #expect(g.events.contains(.stageStart) && g.phase == .intro)
        for _ in 0..<89 { g.tick(0) }
        #expect(g.phase == .intro)
        g.tick(0)
        #expect(g.phase == .playing && g.stageTick == 0)
        g.cleared = 4
        g.clearGroupTicks = 600
        g.interrupt()
        #expect(g.phase == .result && g.score == 499_899)
        let done = g.fingerprint
        g.tick(TankInput.make(move: 1))
        #expect(g.fingerprint == done)
    }

    @Test("반대 방향을 같이 누르면 그 축은 0 · 대각은 29 · 곧은 길은 41")
    func movementBits() {
        var rows = Array(repeating: ".............", count: 11)
        rows[5] = "......@......"
        rows[0] = "z............"
        let def = TankStageDef(number: 1, line: "x", rows: rows)
        func step(_ move: Int) -> (Int, Int) {
            var g = TankEngine(seed: 1, startStage: 1, custom: [1: def])
            g.start()
            g.phase = .playing
            g.phaseLeft = 0
            g.tanks[1].cool = 9_000
            let x0 = g.tanks[0].x, y0 = g.tanks[0].y
            g.tick(TankInput.make(move: move))
            return (g.tanks[0].x - x0, g.tanks[0].y - y0)
        }
        #expect(step(TankInput.up | TankInput.down) == (0, 0))
        #expect(step(TankInput.up | TankInput.down | TankInput.right) == (41, 0))
        #expect(step(TankInput.left | TankInput.right | TankInput.up) == (0, -41))
        #expect(step(TankInput.right | TankInput.down) == (29, 29))
        #expect(step(TankInput.left) == (-41, 0))
    }

    @Test("지문 칸 수 = 머리 14 + 칸 143 + 끈끈이 · 탱크 27 · 포탄 11 · 지뢰 6, 칸 이름표와 같다")
    func fingerprintLayout() {
        var g = TankEngine(seed: 5, startStage: 9)
        g.start()
        g.shells.append(TankShell(id: 1, owner: 0, x: 3000, y: 3000, vx: 1, vy: 2, maxBounces: 1, immuneTank: 0, immuneLeft: 6))
        g.mines.append(TankMine(id: 1, owner: 0, x: 4000, y: 4000, fuse: 100))
        g.sticky.append(TankSticky(cell: 20, left: 10, owner: 2))
        let n = TankEngine.headerFieldNames.count + TankConst.cellCount + 1 + 3 * g.sticky.count + 1
            + TankEngine.unitFieldNames.count * g.tanks.count + 1 + TankEngine.shellFieldNames.count * g.shells.count
            + 1 + TankEngine.mineFieldNames.count * g.mines.count
        #expect(g.fingerprintValues().count == n)
        #expect(TankEngine.headerFieldNames.count == 14 && TankEngine.unitFieldNames.count == 27)
        #expect(TankEngine.shellFieldNames.count == 11 && TankEngine.mineFieldNames.count == 6 && TankEngine.stickyFieldNames.count == 3)
        #expect(g.tanks[0].values.count == 27 && g.shells[0].values.count == 11 && g.mines[0].values.count == 6)
    }

    @Test("지문은 칸 하나만 달라도 갈린다(머리 · 칸 · 탱크 27 · 포탄 · 지뢰 · 끈끈이)")
    func fingerprintSensitivity() {
        var base = TankEngine(seed: 5, startStage: 9)
        base.start()
        base.shells.append(TankShell(id: 1, owner: 0, x: 3000, y: 3000, vx: 1, vy: 2, maxBounces: 1, immuneTank: 0, immuneLeft: 6))
        base.mines.append(TankMine(id: 1, owner: 0, x: 4000, y: 4000, fuse: 100))
        base.sticky.append(TankSticky(cell: 20, left: 10, owner: 2))
        let fp = base.fingerprint
        var edits: [(String, (inout TankEngine) -> Void)] = [
            ("tick", { $0.tickNo += 1 }), ("phase", { $0.phase = .playing }), ("phaseLeft", { $0.phaseLeft += 1 }),
            ("stage", { $0.stage += 1 }), ("attempt", { $0.attempt += 1 }), ("lives", { $0.lives -= 1 }),
            ("cleared", { $0.cleared += 1 }), ("clearGroupTicks", { $0.clearGroupTicks += 1 }), ("groupTicks", { $0.groupTicks += 1 }),
            ("stageTick", { $0.stageTick += 1 }), ("rng", { _ = $0.rng.next() }), ("nextShellId", { $0.nextShellId += 1 }),
            ("nextMineId", { $0.nextMineId += 1 }), ("cell", { $0.cells[77] = 4 }),
            ("sticky.cell", { $0.sticky[0].cell += 1 }), ("sticky.left", { $0.sticky[0].left += 1 }), ("sticky.owner", { $0.sticky[0].owner += 1 }),
            ("sticky.count", { $0.sticky.removeAll() }), ("tanks.count", { $0.tanks.removeLast() }),
            ("shells.count", { $0.shells.removeAll() }), ("mines.count", { $0.mines.removeAll() }),
            ("mine.flagged", { $0.mines[0].flagged = true }), ("mine.fuse", { $0.mines[0].fuse -= 1 }), ("mine.owner", { $0.mines[0].owner = 1 }),
            ("mine.x", { $0.mines[0].x += 1 }), ("mine.y", { $0.mines[0].y += 1 }), ("mine.id", { $0.mines[0].id += 1 }),
            ("shell.bounces", { $0.shells[0].bounces += 1 }), ("shell.age", { $0.shells[0].age += 1 }), ("shell.id", { $0.shells[0].id += 1 }),
            ("shell.owner", { $0.shells[0].owner += 1 }), ("shell.x", { $0.shells[0].x += 1 }), ("shell.y", { $0.shells[0].y += 1 }),
            ("shell.vx", { $0.shells[0].vx += 1 }), ("shell.vy", { $0.shells[0].vy += 1 }), ("shell.maxBounces", { $0.shells[0].maxBounces += 1 }),
            ("shell.immuneTank", { $0.shells[0].immuneTank += 1 }), ("shell.immuneLeft", { $0.shells[0].immuneLeft += 1 }),
        ]
        let unitInts: [(String, WritableKeyPath<TankUnit, Int>)] = [
            ("x", \.x), ("y", \.y), ("aim", \.aim), ("cool", \.cool), ("fireBuffer", \.fireBuffer), ("hp", \.hp), ("invuln", \.invuln),
            ("bonus", \.bonus), ("mode", \.mode), ("gatherBy", \.gatherBy), ("cell", \.cell), ("next", \.next), ("target", \.target),
            ("dir", \.dir), ("pause", \.pause), ("shieldDir", \.shieldDir), ("want", \.want), ("timer", \.timer), ("callPrep", \.callPrep),
            ("callLeft", \.callLeft), ("buildCell", \.buildCell), ("buildLeft", \.buildLeft), ("placed", \.placed),
        ]
        for (name, kp) in unitInts { edits.append(("unit.\(name)", { $0.tanks[2][keyPath: kp] += 1 })) }
        edits += [("unit.kind", { $0.tanks[2].kind = .boss }), ("unit.alive", { $0.tanks[2].alive.toggle() }),
                  ("unit.aiming", { $0.tanks[2].aiming.toggle() }), ("unit.minion", { $0.tanks[2].minion.toggle() })]
        #expect(unitInts.count + 4 == TankEngine.unitFieldNames.count)
        for (name, edit) in edits {
            var g = base
            edit(&g)
            #expect(g.fingerprint != fp, "\(name) 가 지문에 안 들어간다")
        }
        // 기준선: 지문 밖 값(사건 · 그림 효과)은 지문을 바꾸지 않는다.
        var h = base
        h.events = [.fire, .bounce]
        h.fx = [TankFx(kind: .boom, x: 1, y: 2)]
        #expect(h.fingerprint == fp)
    }

    @Test("목숨 3 — 맞음 단계에 들어설 때마다 1(같은 틱 판 깸이면 그대로) · 끝나면 결과 · 점수는 마지막으로 깬 판")
    func livesAndResult() {
        let bots = TankScript.parse(TankScript.fixture("parity.txt")).filter { $0.name.hasPrefix("bot-") }
        #expect(bots.count == 20)
        var sawResult = 0
        var sawLoss = 0
        for c in bots {
            let r = c.run()
            let lost = r.events.indices.filter { t in
                t > 0 && (r.events[t].contains(.meHit) || r.events[t].contains(.timeUp)) && !r.events[t].contains(.stageClear)
            }.count
            sawLoss += lost
            #expect(r.engine.lives == max(TankConst.lives - lost, 0), "\(c.name) 목숨 \(r.engine.lives) · 잃음 \(lost)")
            if r.engine.phase == .result {
                sawResult += 1
                #expect(r.ticks(.result).count == 1 && r.ticks(.gameOver).count + r.ticks(.allClear).count == 1, "\(c.name)")
            }
            #expect(r.engine.score == TankConst.score(clearedStage: r.engine.cleared, groupTicks: r.engine.clearGroupTicks))
        }
        #expect(sawResult >= 10 && sawLoss >= 30, "봇이 실제로 맞고 끝까지 간다(결과 \(sawResult) · 잃음 \(sawLoss))")
    }
}

// MARK: - 구동기

@Suite("아잉 탱크 — 화면 구동기(TankGame · 판 좌표 · 막대)")
struct TankDriverTests {
    @Test("프레임 dt 는 0.05초로 자른다 → 한 프레임 최대 3틱 · 남은 몫은 다음 프레임")
    func stepClamp() {
        var g = TankGame(seed: 3, startStage: 1)
        g.step(dt: 1)
        #expect(g.engine.tickNo == 0, "준비 단계는 흐르지 않는다")
        g.start()
        g.step(dt: 1)
        #expect(g.engine.tickNo == 3)
        g.step(dt: 0.02)
        #expect(g.engine.tickNo == 4 && abs(g.acc - 0.2) < 1e-9)
        g.step(dt: 0.02)
        #expect(g.engine.tickNo == 5)
        g.step(dt: -1)
        #expect(g.engine.tickNo == 5)
    }

    @Test("누름은 한 틱에 하나씩 · 그만 누르면 남은 누름을 버린다 · 겨눔 번호는 0…255 로")
    func inputLatch() {
        var g = TankGame(seed: 3, startStage: 1)
        g.moveBits = TankInput.left | 16
        g.aim = -1
        g.pressFire()
        g.pressFire()
        g.pressMine()
        #expect(g.nextInput() == TankInput.make(move: TankInput.left, aim: 255, fire: true, mine: true))
        #expect(g.nextInput() == TankInput.make(move: TankInput.left, aim: 255, fire: true))
        #expect(g.nextInput() == TankInput.make(move: TankInput.left, aim: 255))
        g.pressFire()
        g.releaseAll()
        g.aim = nil
        #expect(g.nextInput() == 0)
    }

    @Test("그리기 보간 — 앞 틱과 지금 사이 · 판이 바뀐 틱은 지금 자리")
    func interpolation() {
        var g = TankGame(seed: 3, startStage: 1)
        g.start()
        for _ in 0..<31 { g.step(dt: 0.05) }   // 소개 90틱 넘김
        #expect(g.engine.phase == .playing)
        g.moveBits = TankInput.right
        g.step(dt: 0.025)
        let before = g.previous.tanks[0].x
        let now = g.engine.tanks[0].x
        #expect(now - before == 41)
        let p = g.drawPosition(slot: 0)
        #expect(abs(p.x - (Double(before) + 41 * g.acc)) < 1e-9 && g.acc > 0.4 && g.acc < 0.6)
    }

    @Test("판 좌표 — 원점 (3, 30) · 1칸 22pt · 왕복 · 마우스 겨눔")
    func geometry() {
        let l = TankBoardGeometry.logical(x: 1024, y: 2048)
        #expect(l.x == 25 && l.y == 74)
        let u = TankBoardGeometry.units(x: 25, y: 74)
        #expect(u.x == 1024 && u.y == 2048)
        #expect(TankBoardGeometry.boardWidth == 286 && TankBoardGeometry.boardHeight == 242)
        let me = TankUnit(kind: .me, x: 6656, y: 5632)
        let c = TankBoardGeometry.logical(x: 6656, y: 5632)
        #expect(TankBoardGeometry.aimIndex(fromTank: me, toLogical: c.x + 50, c.y, previous: 7) == 0)
        #expect(TankBoardGeometry.aimIndex(fromTank: me, toLogical: c.x, c.y - 50, previous: 7) == 192)
        #expect(TankBoardGeometry.aimIndex(fromTank: me, toLogical: c.x, c.y, previous: 7) == 7)
    }

    @Test("이동 막대 — 30% 안은 멈춤 · 8방향 · 겨눔 막대 25% 안은 지금 포탑")
    func sticks() {
        #expect(TankBoardGeometry.stickMoveBits(dx: 10, dy: 0, radius: 40) == 0)
        #expect(TankBoardGeometry.stickMoveBits(dx: 30, dy: 0, radius: 40) == TankInput.right)
        #expect(TankBoardGeometry.stickMoveBits(dx: 0, dy: 30, radius: 40) == TankInput.down)
        #expect(TankBoardGeometry.stickMoveBits(dx: -30, dy: -30, radius: 40) == TankInput.left | TankInput.up)
        #expect(TankBoardGeometry.stickMoveBits(dx: 30, dy: -12, radius: 40) == TankInput.right)
        #expect(TankBoardGeometry.stickMoveBits(dx: 30, dy: -13, radius: 40) == TankInput.right | TankInput.up)
        #expect(TankBoardGeometry.stickAim(dx: 5, dy: 5, radius: 40) == nil)
        #expect(TankBoardGeometry.stickAim(dx: 0, dy: -30, radius: 40) == 192)
    }
}

// MARK: - 소스 계약

@Suite("아잉 탱크 — 소스 계약(정수만 · 금지 글자)")
struct TankSourceContractTests {
    static let engineFiles = ["TankMath.swift", "TankStages.swift", "TankRules.swift", "TankAI.swift"]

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
                if c == "\n" {
                    inLine = false
                    out.append(c)
                }
            } else if block > 0 {
                if c == "*" && next == "/" {
                    block -= 1
                    i = text.index(after: i)
                } else if c == "/" && next == "*" {
                    block += 1
                    i = text.index(after: i)
                }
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

    /// `w` 가 낱말로 나오나 — 글자로 시작하는 `w` 는 앞 글자가 이름 글자면 다른 이름의 꼬리로 본다.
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

    static func source(_ name: String) throws -> String {
        try String(contentsOf: CheckCoreSourceLayout.coreDirectory.appendingPathComponent(name), encoding: .utf8)
    }

    @Test("규칙 파일 넷 — 실수 · 초월함수 · 벽시계 · 무작위 이름 · Foundation 이 없다(주석 · 글자 걷고)")
    func engineIsInteger() throws {
        let banned = ["Double", "Float", "CGFloat", "TimeInterval", "Date(", "sin(", "cos(", "tan(", "atan", "sqrt(", "pow(", "exp(",
                      "log(", "hypot", ".random", "Decimal", "DispatchTime", "ContinuousClock", "CACurrentMediaTime", "Foundation"]
        #expect(!Self.strippedSwift("let a = 1 // Double").contains("Double"))
        #expect(Self.strippedSwift("let a: Double = 1 /* sin( */").contains("Double"))
        #expect(!Self.strippedSwift("let s = \"sqrt(\"").contains("sqrt("))
        #expect(Self.containsToken("x = Int.random(in: 0..<3)", ".random") && !Self.containsToken("TankRandom(state: 1)", ".random"))
        #expect(!Self.containsToken("let v = isqrt(d)", "sqrt(") && Self.containsToken("let v = sqrt(d)", "sqrt("))
        for name in Self.engineFiles {
            let code = Self.strippedSwift(try Self.source(name))
            #expect(code.contains("Tank") && code.count > 2_000, "\(name) 를 못 읽었다")
            for w in banned { #expect(!Self.containsToken(code, w), "\(name) 에 \(w)") }
        }
    }

    @Test("음수에 >> 를 쓰지 않는다 — 규칙 파일의 >> 는 난수 · FNV(UInt64) 자리에만")
    func noSignedShift() throws {
        for name in ["TankStages.swift", "TankRules.swift", "TankAI.swift"] {
            let code = Self.strippedSwift(try Self.source(name))
            #expect(!code.contains(">>"), "\(name) 에 >>")
        }
        let math = Self.strippedSwift(try Self.source("TankMath.swift"))
        #expect(math.components(separatedBy: ">>").count - 1 == 5, "난수 넷(30 · 27 · 31 · 33) + FNV 하나")
    }

    @Test("구동기 — 실수는 틱 쌓기 · 좌표 변환에만(초월함수 · 무작위 · 벽시계 없음) · '1/60' 글자 없음")
    func driverHasNoTrig() throws {
        let code = Self.strippedSwift(try Self.source("TankGame.swift"))
        #expect(code.contains("struct TankGame"))
        for w in ["sin(", "cos(", "tan(", "atan", "sqrt(", "pow(", "hypot", ".random", "Date(", "1/60", "1.0 / 60", "CACurrentMediaTime"] {
            #expect(!Self.containsToken(code, w), "TankGame 에 \(w)")
        }
    }

    @Test("금지 글자(v0.2 §0 표) — 엔진 · 시험 · 고정물 · 골든 어디에도 없다")
    func bannedWords() throws {
        let words = ["W" + "ii", "탱크" + "!"]
        let mission = try NSRegularExpression(pattern: "Missi" + "on [0-9]")
        func bad(_ text: String) -> String? {
            if let w = words.first(where: { text.contains($0) }) { return w }
            if mission.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { return "Missi" + "on N" }
            return nil
        }
        // 기준선: 검사기가 세 금지 글자를 실제로 잡고, 평범한 글은 놓아준다.
        #expect(bad("아잉 " + "탱크" + "!") != nil && bad("W" + "ii Play") != nil && bad("Missi" + "on 3") != nil)
        #expect(bad("아잉 탱크 한 판 · Mission") == nil)
        let root = CheckCoreSourceLayout.repoRoot
        var files = try FileManager.default.contentsOfDirectory(at: CheckCoreSourceLayout.coreDirectory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Tank") }
        files += try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Tests/checkTests"), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Tank") }
        files += (try? FileManager.default.contentsOfDirectory(at: TankScript.fixtureDir, includingPropertiesForKeys: nil)) ?? []
        files += (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("contract/golden/tank"), includingPropertiesForKeys: nil)) ?? []
        #expect(files.count >= 10, "훑은 파일 \(files.count)")
        for f in files {
            #expect(bad(f.lastPathComponent) == nil, "파일 이름: \(f.lastPathComponent)")
            let text = try String(contentsOf: f, encoding: .utf8)
            #expect(bad(text) == nil, "\(f.lastPathComponent) 에 금지 글자")
        }
    }
}
