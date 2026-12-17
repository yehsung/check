// 아잉 탱크 1:1 — 시험판 전용 연습 상대(봇)끼리 많은 판을 돌려 90초 · 먼저 5점 · 연장 30초가 알맞은지 가늠한다 + 시험판 구동기.
// 기본 실행은 24판(지도 6 × 4)만 돈다. 숫자를 뽑을 때: `CHECK_TANK_DUEL_SIM=300 swift test --filter TankDuelSim`
// (줄 머리 'TANKDUEL-SIM' 을 기록에서 grep). 봇은 제품 모드가 아니다(#d_ykh6WskGW6Vy).
import Foundation
import Testing
@testable import CheckCore

enum DuelSim {
    struct Match {
        var seed: UInt64
        var map: Int
        var result: TankDuelResult
        var ticks: Int
        var playTicks: Int
        var points: Int
        var trades: Int
        var selfPoints: Int
        var mineHits: Int
        var overtime: Bool
    }

    static let tickCap = 20_000

    static func simulate(seed: UInt64, a: TankDuelTrialBot.Level, b: TankDuelTrialBot.Level) -> Match? {
        var e = TankDuelEngine(seed: seed)
        var botA = TankDuelTrialBot(slot: 0, seed: seed &* 31 &+ 7, level: a)
        var botB = TankDuelTrialBot(slot: 1, seed: seed &* 31 &+ 11, level: b)
        var play = 0, points = 0, trades = 0, selfPoints = 0, mineHits = 0
        while !e.isFinished && e.tickNo < tickCap {
            if e.phase == .playing { play += 1 }
            let ia = botA.input(e)
            let ib = botB.input(e)
            e.step(ia, ib)
            if e.events.contains(.point) {
                points += 1
                if let p = e.lastPoint, let s = p.scorer, p.selfInflicted[1 - s] { selfPoints += 1 }
            }
            if e.events.contains(.trade) { trades += 1 }
            if e.events.contains(.mineBoom) && !e.events.isDisjoint(with: [.hit0, .hit1]) { mineHits += 1 }
        }
        guard let r = e.result else { return nil }
        return Match(seed: seed, map: e.mapIndex, result: r, ticks: e.tickNo, playTicks: play, points: points, trades: trades,
                     selfPoints: selfPoints, mineHits: mineHits, overtime: e.overtime)
    }

    static func pct(_ n: Int, _ d: Int) -> String { d == 0 ? "-" : String(format: "%.0f%%", Double(n) * 100 / Double(d)) }
    static func sec(_ ticks: Double) -> String { String(format: "%.1f초", ticks / Double(TankConst.ticksPerSecond)) }

    static func summary(_ label: String, _ ms: [Match]) -> [String] {
        let n = ms.count
        guard n > 0 else { return ["TANKDUEL-SIM \(label) | 판 없음"] }
        let lengths = ms.map(\.ticks).sorted()
        let avg = Double(lengths.reduce(0, +)) / Double(n)
        let play = Double(ms.map(\.playTicks).reduce(0, +)) / Double(n)
        let points = ms.map(\.points).reduce(0, +)
        let ends = Dictionary(grouping: ms, by: { $0.result.end }).mapValues(\.count)
        let wins0 = ms.filter { $0.result.winner == 0 }.count
        let wins1 = ms.filter { $0.result.winner == 1 }.count
        let draws = ms.filter { $0.result.winner == nil }.count
        let ot = ms.filter(\.overtime).count
        var scoreDist: [String: Int] = [:]
        for m in ms {
            let s = m.result.scores
            scoreDist["\(max(s[0], s[1])):\(min(s[0], s[1]))", default: 0] += 1
        }
        let dist = scoreDist.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(10).map { "\($0.key) \(pct($0.value, n))" }.joined(separator: " · ")
        var out: [String] = []
        out.append("TANKDUEL-SIM \(label) | 판 \(n) | 한 판 평균 \(sec(avg)) (가운데 \(sec(Double(lengths[n / 2]))) · 90% \(sec(Double(lengths[min(n - 1, n * 9 / 10)]))) · 가장 김 \(sec(Double(lengths[n - 1])))) | 놀이 시간 평균 \(sec(play))")
        out.append("TANKDUEL-SIM \(label) | 끝: 5점 먼저 \(pct(ends[.target] ?? 0, n)) · 시간 \(pct(ends[.time] ?? 0, n)) · 연장 맞힘 \(pct(ends[.golden] ?? 0, n)) · 비김 \(pct(ends[.draw] ?? 0, n)) | 연장 들어감 \(pct(ot, n))")
        out.append("TANKDUEL-SIM \(label) | 점수 평균 \(String(format: "%.2f", Double(points) / Double(n)))점/판 · 1점에 \(points == 0 ? "-" : sec(Double(ms.map(\.playTicks).reduce(0, +)) / Double(points))) · 제 탄/지뢰 점수 \(pct(ms.map(\.selfPoints).reduce(0, +), points)) · 같이 맞음 \(ms.map(\.trades).reduce(0, +))번 | 자리0 이김 \(pct(wins0, n)) · 자리1 \(pct(wins1, n)) · 비김 \(pct(draws, n))")
        out.append("TANKDUEL-SIM \(label) | 끝 점수(이긴:진) \(dist)")
        return out
    }

    static func perMap(_ label: String, _ ms: [Match]) -> [String] {
        (0..<TankDuelMaps.all.count).map { i in
            let g = ms.filter { $0.map == i }
            let pts = Double(g.map(\.points).reduce(0, +)) / Double(max(1, g.count))
            let avg = Double(g.map(\.ticks).reduce(0, +)) / Double(max(1, g.count))
            let draw = g.filter { $0.result.winner == nil }.count
            let w0 = g.filter { $0.result.winner == 0 }.count
            return "TANKDUEL-SIM \(label) | 지도 \(i) \(TankDuelMaps.all[i].name) | 판 \(g.count) · 평균 \(sec(avg)) · 점수 \(String(format: "%.2f", pts))/판 · 자리0 이김 \(pct(w0, g.count)) · 비김 \(pct(draw, g.count))"
        }
    }
}

@Suite("아잉 탱크 1:1 — 연습 상대끼리 많은 판(90초 · 5점 가늠)")
struct TankDuelSimTests {
    @Test("24판(지도 6 × 4, 보통 대 보통) — 모두 끝남 · 상한 틱 안 · 점수가 난다 · 같은 씨앗이면 같은 판")
    func smallSim() throws {
        var ms: [DuelSim.Match] = []
        for seed in 1...24 {
            let m = try #require(DuelSim.simulate(seed: UInt64(seed), a: .normal, b: .normal), "씨앗 \(seed) 가 안 끝남")
            ms.append(m)
        }
        for line in DuelSim.summary("기본 24판 보통:보통", ms) { print(line) }
        #expect(Set(ms.map(\.map)).count == 6)
        #expect(ms.map(\.points).reduce(0, +) >= 24, "봇끼리 점수가 거의 안 난다")
        let avg = ms.map(\.ticks).reduce(0, +) / ms.count
        #expect(avg > 20 * 60 && avg < 160 * 60)
        let again = DuelSim.simulate(seed: 5, a: .normal, b: .normal)
        #expect(again?.result == ms[4].result && again?.ticks == ms[4].ticks)
    }

    @Test("많은 판 숫자(CHECK_TANK_DUEL_SIM=판 수 일 때만) — 보통:보통 · 어려움:보통 · 쉬움:보통 · 지도별")
    func bigSim() throws {
        guard let raw = ProcessInfo.processInfo.environment["CHECK_TANK_DUEL_SIM"], let n = Int(raw), n > 0 else { return }
        let pairs: [(String, TankDuelTrialBot.Level, TankDuelTrialBot.Level)] = [
            ("보통:보통", .normal, .normal), ("어려움:보통", .hard, .normal), ("쉬움:보통", .easy, .normal), ("어려움:어려움", .hard, .hard),
        ]
        for (label, a, b) in pairs {
            var ms: [DuelSim.Match] = []
            for seed in 1...n {
                let m = try #require(DuelSim.simulate(seed: UInt64(1_000 + seed), a: a, b: b))   // 씨앗 % 6 = 지도 — 고르게
                ms.append(m)
            }
            for line in DuelSim.summary("\(label) \(n)판", ms) { print(line) }
            if label == "보통:보통" || label == "어려움:어려움" { for line in DuelSim.perMap(label, ms) { print(line) } }
        }
    }
}

@Suite("아잉 탱크 1:1 — 시험판 구동기(맥 실험 앱이 쓰는 길)")
struct TankDuelTrialTests {
    static func playing(_ opponent: TankDuelTrial.Opponent = .idle, map: Int = 0) -> TankDuelTrial {
        var t = TankDuelTrial(seed: 9, mapIndex: map, opponent: opponent)
        while t.engine.phase != .playing { t.step(dt: 0.05) }
        return t
    }

    @Test("프레임 dt 는 0.05초로 자른다(한 프레임 최대 3틱) · NaN 은 0 · 세기 3초 뒤 놀이")
    func frames() {
        var t = TankDuelTrial(seed: 9, mapIndex: 0, opponent: .idle)
        t.step(dt: 1)
        #expect(t.engine.tickNo == 3)
        t.step(dt: .nan)
        #expect(t.engine.tickNo == 3)
        t.step(dt: 0.01)
        t.step(dt: 0.01)
        #expect(t.engine.tickNo == 4 && t.acc > 0.1 && t.acc < 0.3)
        while t.engine.phase == .intro { t.step(dt: 0.05) }
        #expect(t.engine.phase == .playing && t.engine.playTicks == t.engine.tickNo - TankDuelRules.standard.startIntroTicks)
    }

    @Test("키 · 마우스 → 엔진: 누르면 가고 떼면 섬 · 가리킨 점을 포탑이 따라감 · 클릭 한 번 = 한 발 · 손 다 놓기")
    func inputs() {
        var t = Self.playing()
        let start = t.engine.tanks[0]
        t.key(TankInput.right, down: true)
        t.step(dt: 0.05)
        #expect(t.engine.tanks[0].x == start.x + 3 * TankDuelConst.speed)
        t.key(TankInput.right, down: false)
        t.step(dt: 0.05)
        #expect(t.engine.tanks[0].x == start.x + 3 * TankDuelConst.speed)
        let me = t.engine.tanks[0]
        t.aim(atX: me.x, y: me.y - 3_000)
        t.pressFire()
        for _ in 0..<12 { t.step(dt: 0.05) }
        #expect(t.engine.tanks[0].aim == 192 && t.engine.shells.count == 1)
        t.key(TankInput.up, down: true)
        t.pressFire()
        t.releaseAll()
        let y = t.engine.tanks[0].y
        t.step(dt: 0.05)
        #expect(t.engine.tanks[0].y == y && t.engine.shells.count == 1)
        t.aim(direction: -64)
        #expect(t.aimDirection == 192 && t.aimX == nil)
    }

    @Test("그리기 보간 — 앞 틱과 지금 사이 · 판을 다시 놓은 틱은 지금 자리")
    func interpolation() {
        var t = Self.playing()
        t.key(TankInput.right, down: true)
        t.step(dt: 0.025)
        let p = t.drawPosition(slot: 0)
        let a = Double(t.previous.tanks[0].x), b = Double(t.engine.tanks[0].x)
        #expect(p.x >= min(a, b) && p.x <= max(a, b))
    }

    @Test("연습 상대는 두 자리가 같은 봇 — 판 180° 돌리기는 두 번 하면 제자리 · 이동 비트 · 겨눔 되돌리기")
    func botIsSeatSymmetric() {
        var e = DuelKit.playing(map: 4)
        DuelKit.shellInto(&e, owner: 1, target: 0)
        e.mines = [TankMine(id: 1, owner: 0, x: 3000, y: 9000, fuse: 100)]
        e.tanks[0].facing = TankInput.up | TankInput.right
        let twice = TankDuelTrialBot.turned(TankDuelTrialBot.turned(e))
        #expect(twice == e)
        let once = TankDuelTrialBot.turned(e)
        #expect(once.tanks[0].x == TankConst.width - e.tanks[1].x && once.tanks[0].y == TankConst.height - e.tanks[1].y)
        #expect(once.shells[0].owner == 0 && once.shells[0].vx == -e.shells[0].vx && once.mines[0].owner == 1)
        #expect(once.tanks[1].facing == TankInput.down | TankInput.left && once.cells == e.cells.reversed())
        for v in 0..<16 { #expect(TankDuelTrialBot.turned(move: TankDuelTrialBot.turned(move: v)) == v) }
        let i = TankDuelTrialBot.turned(TankDuelInput(move: TankInput.up, aim: 200, fire: true))
        #expect(i == TankDuelInput(move: TankInput.down, aim: 72, fire: true))
    }

    @Test("연습 상대(보통)는 가만히 선 사람을 찾아 맞힌다 · 그만두기 = 짐")
    func botFindsIdleHuman() {
        var t = Self.playing(.bot(.normal))
        for _ in 0..<(60 * 20) where !t.engine.isFinished { t.step(dt: 0.05) }
        #expect(t.engine.scores[1] >= 1, "보통 상대가 60초 동안 한 점도 못 냄")
        var r = Self.playing(.bot(.easy))
        r.resign()
        #expect(r.hud.outcome == .lose && r.hud.resultLine == "그만뒀어요")
    }
}
