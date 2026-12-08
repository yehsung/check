// 아잉 탱크 — 검토 갈래 시험(engine-review). 엔진 · 앞 파이썬 참조를 보지 않고 설계서(SPEC-v0.1 · v0.2-DELTA)에서
// **다시 따로** 쓴 둘째 파이썬 참조(`tank/scratch-engine-review-Cy5z/py/ref2.py`)로 낸 기준값이다.
//   · Fixtures/tank/review.txt        — 대본 70: 판마다 깸 20(씨앗 A11CE) · 1→20 한 번에 · 이어하기 짝 2 · 큰 탱크 판 다른 씨앗 2 ·
//                                       막 누름 5 · 경계 장면 40
//   · Fixtures/tank/review-python.txt — ref2 가 대본마다 낸 '걸음마다 지문 · 사건 접기' · 끝 지문 · 끝 상태
//   · Fixtures/tank/review-must.txt   — 경계 장면 40 의 이름 · 꼭 지날 일(ref2 로 먼저 확인)
// 판 깸 대본은 ref2 엔진을 앞질러 돌려 보는 찾기 봇(`bot2.py`)이 찾았다 — 목숨을 하나도 잃지 않고 그 판을 깨는 입력이 있다는 증명이다
// (사람이 쉽게 깬다는 뜻은 아니다). 씨앗 여섯(A11CE · 5EED01 · C0FFEE · 1 · DEADBEEF · 7A4C) × 20판 = 120 모두 깼고, 여기엔 둘을 싣는다.
// 경계 장면 40 가운데 11 은 앞 골든(parity · named)이 한 번도 안 지나던 규칙 줄을 ref2 줄 덮임으로 찾아 짰다.
import Foundation
import Testing
@testable import CheckCore

private func rc(_ x: Int, _ y: Int) -> (x: Int, y: Int) { (x * 1024 + 512, y * 1024 + 512) }

private extension TankEngine {
    /// 큰 탱크(슬롯 1)와 나 사이 시선.
    var bossSeesMe: Bool { sees(tanks[1].x, tanks[1].y, tanks[0].x, tanks[0].y) }

    /// 판 안 상태만(틱 번호 · 깬 판 · 그때 묶음 틱 · 시작 판 뺌) — 이어하기 대조용.
    var stageLocalValues: [Int] {
        let v = fingerprintValues()
        return [1, 2, 3, 4, 5, 8, 9, 10, 11, 12].map { v[$0] } + v.dropFirst(14)
    }
}

// MARK: - ref2 대조

@Suite("아잉 탱크 검토 — 둘째 파이썬 참조(ref2)와 걸음마다 같음(대본 70 · 6만 3,056걸음)")
struct TankReviewParityTests {
    @Test("판마다 깸 20 · 1→20 · 이어하기 짝 · 큰 탱크 판 · 막 누름 5 · 경계 장면 40")
    func parity() { TankParityTests.compare("review.txt", "review-python.txt", expectCount: 70) }

    @Test("기준선: 장면 지도 한 칸 · 끼워 넣기 하나만 달라도 접기가 갈린다")
    func baselineDiffers() {
        let all = TankScript.parse(TankScript.fixture("review.txt"))
        guard var c = all.first(where: { $0.name == "rv-corner-convex" }) else {
            Issue.record("rv-corner-convex 없음")
            return
        }
        let base = c.run().fold
        c.rows[0] = "B" + c.rows[0].dropFirst()
        #expect(c.run().fold != base)
        var d = all.first { $0.name == "rv-corner-convex" }!
        d.sets[0][2] = String(Int(d.sets[0][2])! + 1)
        #expect(d.run().fold != base)
    }
}

// MARK: - 경계 장면 40

@Suite("아잉 탱크 검토 — 경계 장면 40(벽 모서리 · 튕김 수 · 동시 맞음 · 지뢰 연쇄 · 방패 90° · 돌진 · 블록 · 호출 · 큰 탱크 120틱 …)")
struct TankReviewSceneTests {
    typealias Check = @Sendable (TankScript.Run) -> Bool

    static func shield(_ reflects: Bool) -> Check {
        { r in (r.ticks(.reflect) == [1]) == reflects && (r.ticks(.enemyDown) == [1]) == !reflects }
    }

    static func ram(_ hitTick: Int) -> Check { { r in Array(r.ticks(.meHit).prefix(1)) == [hitTick] } }

    static func ghost(found: Bool) -> Check {
        { r in
            let s = r.states[8]
            return !s.bossSeesMe && !r.states[7].tanks[1].aiming && s.tanks[1].aiming == found && (!found || s.tanks[1].want == 216)
        }
    }

    static let checks: [String: Check] = [
        // 1. 벽 모서리
        "rv-corner-convex": { r in
            let s = r.states[2].shells[0]
            return r.ticks(.bounce) == [2] && s.vx == 60 && s.vy == -60 && s.x == 6054 && r.ticks(.shellFizzled).isEmpty
        },
        "rv-corner-graze": { r in r.ticks(.bounce).isEmpty && r.states[3].shells[0].y == 4910 + 180 },
        "rv-corner-concave-2": { r in
            let b = r.ticks(.bounce)
            guard b.count == 1 else { return false }
            let s = r.states[b[0]].shells[0]
            return s.bounces == 2 && s.vx == -50 && s.vy == 50
        },
        "rv-corner-concave-1": { r in r.ticks(.bounce) == r.ticks(.shellFizzled) && r.ticks(.bounce).count == 1 },
        // 2. 튕김 수 끝
        "rv-bounce-zero": { r in r.ticks(.shellFizzled) == [1] && r.ticks(.bounce).isEmpty },
        "rv-bounce-two": { r in
            let b = r.ticks(.bounce), f = r.ticks(.shellFizzled)
            return b.count == 2 && f.count == 1 && f[0] > b[1]
        },
        "rv-reflect-mb0": { r in
            let rf = r.ticks(.reflect)
            guard rf.count == 1 else { return false }
            let s = r.states[rf[0]].shells[0]
            return r.ticks(.bounce).isEmpty && r.ticks(.shellFizzled).count == 1 && s.owner == 1 && s.immuneLeft == 9
        },
        "rv-reflect-after-bounce": { r in
            let b = r.ticks(.bounce), rf = r.ticks(.reflect), f = r.ticks(.shellFizzled)
            return b.count == 1 && rf.count == 1 && f.count == 1 && b[0] < rf[0] && rf[0] < f[0] && r.engine.tanks[1].alive
        },
        // 3. 동시 맞음
        "rv-two-shells-me": { r in
            let s = r.states[1]
            return r.ticks(.meHit) == [1] && s.lives == 2 && s.phase == .hit && s.shells.isEmpty
        },
        "rv-one-shell-two-tanks": { r in
            let s = r.states[4]
            let dx = s.tanks[3].x - 6094, dy = 3384 - s.tanks[3].y
            return r.ticks(.enemyDown) == [4] && !s.tanks[2].alive && s.tanks[3].alive && s.shells.isEmpty && dx * dx + dy * dy <= 510 * 510
        },
        "rv-mine-me-and-last": { r in
            r.ticks(.mineBoom) == [1] && r.ticks(.meHit) == [1] && r.ticks(.stageClear) == [1] && r.states[1].lives == 3
                && r.states[1].phase == .cleared
        },
        "rv-boss-two-shells": { r in r.ticks(.bossHit) == [1] && r.ticks(.bossShrug) == [1] && r.states[1].tanks[1].hp == 2 },
        "rv-shell-triple-pair": { r in r.ticks(.shellsCollide) == [1] && r.states[1].shells.map(\.id) == [3] },
        // 4. 지뢰 연쇄
        "rv-mine-chain-three": { r in
            r.ticks(.mineBoom) == [1, 2, 3] && r.states[5].mines.count == 1 && r.states[5].mines[0].fuse == 994
        },
        "rv-mine-reach-tank": { r in !r.states[1].tanks[1].alive && r.states[1].tanks[2].alive },
        "rv-shell-mine-box": { r in r.ticks(.mineBoom) == [1] && r.states[1].mines.count == 1 && r.states[1].mines[0].x == 9000 },
        // 5. 방패 앞 90° 경계(방패 방향 0, 탄 방향 k)
        "rv-shield-32": shield(true), "rv-shield-33": shield(false), "rv-shield-224": shield(true),
        "rv-shield-223": shield(false), "rv-shield-0": shield(true), "rv-shield-128": shield(false),
        // 6. 돌진 탱크 충돌 거리(720 은 맞음)
        "rv-ram-975": ram(5), "rv-ram-976": ram(6),
        // 7. 블록 탱크가 길 막기
        "rv-builder-wall": { r in
            let stopped = r.states[20...90].map { $0.tanks[0].x }.max() ?? 0
            return r.ticks(.blockPlacing) == [1] && r.ticks(.blockPlaced) == [20] && r.states[20].cells[4 * 13 + 6] == 4
                && stopped > 6144 - 360 - 41 && stopped <= 6144 - 360 && r.ticks(.blockBroken) == [91] && r.ticks(.fire) == [91]
                && r.engine.tanks[0].x > 6144
        },
        // 8. 호출 모임(BFS 7 은 모이고 8 은 아님 · 호출 탱크가 쓰러진 다음 틱에 풀림)
        "rv-caller-reach": { r in
            guard let d = r.ticks(.enemyDown).first, d + 1 < r.states.count else { return false }
            return r.ticks(.callerRing) == [1] && r.ticks(.meetingStart) == [61] && r.states[61].tanks[3].mode == 2
                && r.states[61].tanks[2].mode == 0 && r.states[d].tanks[3].mode == 2 && r.states[d + 1].tanks[3].mode == 0
        },
        // 9. 큰 탱크 튕김 계산 120틱 끝
        "rv-boss-ghost-7076": ghost(found: true), "rv-boss-ghost-7077": ghost(found: false),
        // 11. 앞 골든이 안 지나던 규칙
        "rv-me-blocked-by-tank": { r in
            let zx = rc(8, 5).x
            return r.states[1...6].map { $0.tanks[0].x } == [zx - 807, zx - 766, zx - 725, zx - 725, zx - 725, zx - 725]
        },
        "rv-enemy-waits-for-me": { r in
            r.states.allSatisfy { abs($0.tanks[1].x - $0.tanks[0].x) >= 720 }
                && (1..<119).contains { r.states[$0].tanks[1].x == r.states[$0 + 1].tanks[1].x && r.states[$0].tanks[1].next >= 0 }
        },
        "rv-aim-cancel": { r in
            r.states[23].tanks[1].aiming && r.states[52].tanks[1].aiming && !r.states[53].tanks[1].aiming
                && r.ticks(.enemyFire).isEmpty && !r.states[53].bossSeesMe
        },
        "rv-sticky-cap": { r in r.ticks(.stickyDrop).isEmpty && r.states[1].sticky.count == 4 && r.states[1].tanks[1].timer == 240 },
        "rv-sticky-dup": { r in r.ticks(.stickyDrop).isEmpty && r.states[1].sticky.count == 1 },
        "rv-builder-skip-reserved": { r in
            let s = r.states[2]
            return r.ticks(.blockPlacing) == [2] && s.tanks[2].next == 6 * 13 + 6 && s.tanks[2].y == rc(6, 7).y
                && s.tanks[1].buildCell == 5 * 13 + 7
        },
        "rv-builder-skip-mine": { r in
            r.ticks(.blockPlacing) == [1] && r.states[1].tanks[1].buildCell == 5 * 13 + 7 && r.states[1].tanks[1].mode == 1
        },
        "rv-rammer-boxed": { r in
            r.states.allSatisfy { $0.tanks[1].next == -1 && $0.tanks[1].x == rc(6, 5).x } && r.ticks(.rammerTurn).isEmpty
        },
        "rv-minion-spawns": { r in
            r.ticks(.minionSummon) == [1, 481] && r.states[1].tanks[2].cell == 2 * 13 + 10 && r.states[481].tanks[3].cell == 3 * 13 + 6
                && r.states[961].tanks.filter { $0.minion && $0.alive }.count == 2 && r.states[961].tanks[1].timer == 480
        },
        "rv-minion-spawn-boxed": { r in r.ticks(.minionSummon) == [1] && r.states[1].tanks[2].cell == 2 * 13 + 10 },
        "rv-builder-six": { r in
            r.ticks(.blockPlacing).count == 6 && r.states[1801].tanks[1].placed == 6 && r.states[1801].tanks[1].timer == 300
                && !r.ticks(.blockPlacing).contains(1801)
        },
        // 10. 판 시간 끝 · 마지막 목숨
        "rv-timeup-last-life": { r in
            r.ticks(.timeUp) == [10] && r.ticks(.gameOver) == [85] && r.ticks(.result) == [145] && r.engine.phase == .result
                && r.engine.score == 0
        },
    ]

    static func scenes() -> [TankScript] { TankScript.parse(TankScript.fixture("review.txt")).filter(\.scene) }

    @Test("장면마다 꼭 지날 일(40) — 설명표와 같은 이름 · 같은 순서")
    func scenesPass() {
        let all = Self.scenes()
        let names = TankScript.fixture("review-must.txt").split(separator: "\n").map { String($0.split(separator: "\t")[0]) }
        #expect(names.count == 40 && Set(names) == Set(Self.checks.keys) && names == all.map(\.name), "장면 목록 · 검사표 · 대본이 같다")
        for c in all {
            guard let check = Self.checks[c.name] else {
                Issue.record("\(c.name) 검사 없음")
                continue
            }
            #expect(check(c.run(keepStates: true)), "\(c.name)")
        }
    }

    @Test("기준선: 장면을 한 군데 틀면 검사가 빨개진다(돌진 거리 · 120걸음 · 지뢰 간격 · 막힘 · 마지막 목숨 · 방패 경계)")
    func checksDiscriminate() {
        let all = Self.scenes()
        func broken(_ name: String, _ edit: (inout TankScript) -> Void) -> Bool {
            guard var c = all.first(where: { $0.name == name }), let check = Self.checks[name] else { return false }
            #expect(check(c.run(keepStates: true)), "고치기 전 \(name) 초록")
            edit(&c)
            return !check(c.run(keepStates: true))
        }
        func setValue(_ c: inout TankScript, _ prefix: [String], _ delta: Int) {
            guard let i = c.sets.firstIndex(where: { Array($0.prefix(prefix.count)) == prefix }) else { return }
            let last = c.sets[i].count - 1
            c.sets[i][last] = String(Int(c.sets[i][last])! + delta)
        }
        // 돌진: 975 → 976 이면 5틱째가 아니다.
        #expect(broken("rv-ram-975") { setValue(&$0, ["tank", "0", "x"], 1) })
        // 큰 탱크 유령: 7076 → 7077 이면 121걸음이라 못 찾는다.
        #expect(broken("rv-boss-ghost-7076") { setValue(&$0, ["tank", "0", "x"], 1) })
        // 지뢰 연쇄: 셋째 지뢰를 1u 밀면(1435) 셋째가 안 터진다.
        #expect(broken("rv-mine-chain-three") { c in
            if let i = c.sets.firstIndex(where: { $0 == ["mine", "0", "4868", "3000", "999"] }) { c.sets[i][2] = "4869" }
        })
        // 나 ↔ 적 상자: 적을 1u 당기면 멈추는 자리가 달라진다.
        #expect(broken("rv-me-blocked-by-tank") { setValue(&$0, ["tank", "0", "x"], 1) })
        // 마지막 목숨: 목숨 2 면 끝 · 결과가 없다.
        #expect(broken("rv-timeup-last-life") { setValue(&$0, ["game", "lives"], 1) })
        // 방패 앞 경계: 32 장면의 탄을 방향 33 자리로 옮기면 되받아침이 아니다.
        #expect(broken("rv-shield-32") { c in
            let u = rc(4, 5), d = TankMath.dir(33)
            c.sets[0][2] = String(u.x + 500 * d.x / 1024)
            c.sets[0][3] = String(u.y + 500 * d.y / 1024)
        })
    }
}

// MARK: - 20판 깰 수 있나 · 점수 · 이어하기

@Suite("아잉 탱크 검토 — 20판 모두 깰 수 있다 · 1→20 점수 한 정수 · 상한 · 이어하기 씨앗")
struct TankReviewRunTests {
    static func script(_ name: String) -> TankScript? {
        TankScript.parse(TankScript.fixture("review.txt")).first { $0.name == name }
    }

    @Test("판마다 깸 20(씨앗 A11CE) + 큰 탱크 판 다른 씨앗 — 진짜 20판 지도에서 목숨 하나도 안 잃고 그 판을 깬다")
    func everyStageClears() {
        var cleared: Set<Int> = []
        for n in 1...TankConst.lastStage {
            let name = "rv-clear-" + (n < 10 ? "0" : "") + "\(n)"
            guard let c = Self.script(name) else {
                Issue.record("\(name) 없음")
                continue
            }
            #expect(c.rows.isEmpty && !c.scene && c.start == n && c.seed == 0xA11CE, "\(name) 은 진짜 판 · 소개부터")
            let g = c.run().engine
            #expect(g.cleared == n && g.lives == 3 && g.attempt == 0 && g.phase == (n == TankConst.lastStage ? .allClear : .cleared),
                    "\(name): 깬 판 \(g.cleared) · 목숨 \(g.lives) · 단계 \(g.phase)")
            if g.cleared == n { cleared.insert(n) }
        }
        #expect(cleared == Set(1...TankConst.lastStage))
        for (name, stage) in [("rv-clear-10-5eed01", 10), ("rv-clear-20-5eed01", 20)] {
            guard let c = Self.script(name) else {
                Issue.record("\(name) 없음")
                continue
            }
            let g = c.run().engine
            #expect(c.seed == 0x5EED01 && g.cleared == stage && g.lives == 3, "\(name)")
        }
    }

    @Test("기준선: 깬 대본의 씨앗을 바꾸거나 입력을 줄이면 깨지 못한다")
    func clearsDiscriminate() {
        guard var c = Self.script("rv-clear-10") else {
            Issue.record("rv-clear-10 없음")
            return
        }
        let ok = c.run().engine
        #expect(ok.cleared == 10)
        c.inputs.removeLast(60)
        #expect(c.run().engine.cleared != 10, "끝 60틱을 빼면 아직 못 깸")
        // 씨앗을 바꾸면(^0x5A5A) 같은 입력으로 깨끗이 깨는 판은 1 · 7 뿐(ref2 도 같은 답) — 판 깸이 그 씨앗의 적 움직임에 맞춘 입력이다.
        var clean: [Int] = []
        for n in 1...TankConst.lastStage {
            guard var d = Self.script("rv-clear-" + (n < 10 ? "0" : "") + "\(n)") else { continue }
            d.seed ^= 0x5A5A
            let g = d.run().engine
            if g.cleared == n && g.lives == 3 && g.attempt == 0 { clean.append(n) }
        }
        #expect(clean == [1, 7], "씨앗을 바꿔도 깨는 판 \(clean)")
    }

    @Test("1→20 한 번에 — 묶음 첫 판(6 · 11 · 16)에서만 묶음 틱 0 · 결과 점수 = 20 × 100000 + (99999 − 묶음 0.1초) · 상한 안")
    func fullRunScore() {
        guard let c = Self.script("rv-full-1-20") else {
            Issue.record("rv-full-1-20 없음")
            return
        }
        var g = c.build()
        var starts: [(stage: Int, attempt: Int, group: Int, tick: Int)] = [(g.stage, g.attempt, g.groupTicks, g.tickNo)]
        var clearedAt: [(stage: Int, tick: Int)] = []
        for v in c.inputs {
            g.tick(v)
            if g.events.contains(.stageStart) { starts.append((g.stage, g.attempt, g.groupTicks, g.tickNo)) }
            if g.events.contains(.stageClear) || g.events.contains(.allClear) { clearedAt.append((g.cleared, g.tickNo)) }
        }
        #expect(starts.map(\.stage) == Array(1...20) && starts.allSatisfy { $0.attempt == 0 }, "판마다 한 번에(다시 하기 없음)")
        #expect(starts.filter { [1, 6, 11, 16].contains($0.stage) }.allSatisfy { $0.group == 0 }, "묶음 첫 판은 0 에서")
        #expect(starts.filter { ![1, 6, 11, 16].contains($0.stage) }.allSatisfy { $0.group > 0 }, "묶음 안 판은 이어서")
        #expect(clearedAt.map(\.stage) == Array(1...20))
        #expect(g.phase == .result && g.cleared == 20 && g.lives == 3)
        // 점수 재료는 16번째 소개부터 20번째를 깬 틱까지(묶음 16~20)만 — 1~15 의 시간은 안 들어간다
        if let s16 = starts.first(where: { $0.stage == 16 }), let c20 = clearedAt.last {
            let span = c20.tick - s16.tick
            #expect(g.clearGroupTicks >= span - 1 && g.clearGroupTicks <= span + 1, "묶음 틱 \(g.clearGroupTicks) · 16→20 틱 \(span)")
            #expect(g.tickNo > 3 * span, "전체 놀이가 묶음보다 훨씬 길다(기준선)")
        }
        let score = g.score
        #expect(score == 2_099_218, "ref2 와 같은 한 정수")
        #expect(score == 20 * 100_000 + 99_999 - g.clearGroupTicks / 6 && score <= TankConst.maxScore)
        let d = TankConst.decode(score: score)
        #expect(d.stage == 20 && d.deciseconds == 781 && TankScoreText.score(score) == "20번째 판 · 1:18.1")
        // 결과 뒤 틱은 아무것도 바꾸지 않는다
        var after = g
        for _ in 0..<30 { after.tick(TankInput.make(move: TankInput.right, aim: 3, fire: true)) }
        #expect(after.tanks == g.tanks && after.cells == g.cells && after.score == score && after.phase == .result, "결과 뒤")
    }

    @Test("이어하기 씨앗 — 5번째부터 와서 하는 6번째 = 6번째에서 바로 하는 6번째(판 안 상태가 틱마다 같고 점수도 같다)")
    func checkpointSeed() {
        guard let via = Self.script("rv-cp-via-5"), let at = Self.script("rv-cp-at-6") else {
            Issue.record("이어하기 짝 없음")
            return
        }
        func stage6(_ c: TankScript) -> (local: [[Int]], engine: TankEngine) {
            var g = c.build()
            var out: [[Int]] = g.stage == 6 ? [g.stageLocalValues] : []
            for v in c.inputs {
                g.tick(v)
                if g.stage == 6 { out.append(g.stageLocalValues) }
            }
            return (out, g)
        }
        let a = stage6(via), b = stage6(at)
        #expect(a.local.count == b.local.count && a.local.count > 300, "6번째 판 틱 수 \(a.local.count) · \(b.local.count)")
        let firstDiff = zip(a.local, b.local).enumerated().first { $0.element.0 != $0.element.1 }?.offset
        #expect(firstDiff == nil, "판 안 상태가 갈린 걸음: \(String(describing: firstDiff))")
        #expect(a.engine.cleared == 6 && b.engine.cleared == 6 && a.engine.score == b.engine.score && a.engine.score == 699_904)
        // 기준선: 시도 번호가 다르면(맞고 다시 하기) 난수가 달라 판 안 상태가 갈린다
        var r0 = TankRandom(runSeed: 0xA11CE, stage: 6, attempt: 0)
        var r1 = TankRandom(runSeed: 0xA11CE, stage: 6, attempt: 1)
        #expect(r0.next() != r1.next())
    }
}

// MARK: - 화면 쪽 실수 입력

@Suite("아잉 탱크 검토 — 구동기가 이상한 실수(NaN · 무한)에 멈추거나 죽지 않는다")
struct TankReviewDriverTests {
    @Test("dt 가 NaN · 무한이어도 다음 프레임부터 다시 돈다")
    func nanFrame() {
        var g = TankGame(seed: 9, startStage: 1)
        g.start()
        g.step(dt: .nan)
        #expect(!g.acc.isNaN)
        g.step(dt: .infinity)
        g.step(dt: -.infinity)
        let t = g.engine.tickNo
        g.step(dt: 0.05)
        #expect(g.engine.tickNo == t + 3, "NaN 뒤에도 0.05초 = 3틱")
    }

    @Test("좌표 · 막대 변환 — NaN 은 0, 무한 · 아주 큰 값은 ±2²⁴ 로 자른다(정수 변환에서 앱이 죽지 않게)")
    func hugeCoordinates() {
        let n = TankBoardGeometry.units(x: .nan, y: .nan)
        #expect(n.x == 0 && n.y == 0)
        let big = TankBoardGeometry.units(x: .infinity, y: -1e300)
        #expect(big.x == 1 << 24 && big.y == -(1 << 24))
        let me = TankUnit(kind: .me, x: 6656, y: 5632)
        #expect(TankBoardGeometry.aimIndex(fromTank: me, toLogical: 1e300, 30 + 5632.0 * 22 / 1024, previous: 9) == 0)
        #expect(TankBoardGeometry.stickMoveBits(dx: .infinity, dy: 0, radius: 40) == TankInput.right)
        #expect(TankBoardGeometry.stickMoveBits(dx: .nan, dy: 0, radius: 40) == 0)
        #expect(TankBoardGeometry.stickAim(dx: 0, dy: -.infinity, radius: 40) == 192)
        // 평범한 값은 예전과 같다(0 쪽 버림)
        let u = TankBoardGeometry.units(x: 25, y: 74)
        let v = TankBoardGeometry.units(x: 3 - 22.0 / 1024 * 1.5, y: 30)
        #expect(u.x == 1024 && u.y == 2048 && v.x == -1 && v.y == 0)
    }
}
