// 아잉 탱크 1:1 되감기 — 모의망 짝 돌리기 · 기준 재생 · 대본 입력(축구 `BumpSoccerLockstepTestSupport` 의 망 · 난수를 그대로 쓴다).
//
// 엔진 · 세션 · 장 부호화(v2)는 앱 코드 그대로다(CheckCore). 모든 장은 **글자로 만들었다 다시 풀어** 건넨다.
// 사람 대역은 두 가지: 시험판 연습 상대(`TankDuelTrialBot` — 그 기기 예측 상태를 보고 움직임) · 대본(걸음 · 자리로만 정해지는 입력 — 골든).
import Foundation
import CheckCore
import Testing

/// 대본 입력: 자리마다 mix64 줄기(상태와 무관 — 골든 · Kotlin 대조용). 12걸음 한 마디마다 이동 · 겨눔을 바꾸고, 마디 첫 걸음에 쏘기 · 지뢰.
enum TankDuelScript {
    static let moves = [0, TankInput.up, TankInput.down, TankInput.left, TankInput.right, TankInput.up | TankInput.left,
                        TankInput.down | TankInput.right, TankInput.right]

    static func brawl(key: UInt64) -> (Int64, Int) -> TankDuelInput {
        { t, seat in
            let seg = UInt64(max(t, 0) / 12)
            let r = BumpSoccerScript.mix64(key &+ BumpSoccerScript.gamma &* (2 * seg + UInt64(seat) + 1))
            let move = moves[Int(r & 7)]
            let aim: Int? = (r >> 8) & 3 != 0 ? Int((r >> 16) & 255) : nil
            let first = t % 12 == 0
            return TankDuelInput(move: move, aim: aim, fire: first && (r >> 24) & 1_023 < 520, mine: first && (r >> 34) & 1_023 < 30)
        }
    }

    /// 짧은 규칙(먼저 3점 · 30초 · 연장 10초) — 판을 여럿 돌리는 시험용. 엔진 갈래(점수 · 시간 · 연장 · 비김)는 다 지난다.
    static let shortRules = TankDuelRules(targetScore: 3, regulationTicks: 1_800, overtimeTicks: 600, startIntroTicks: 60)
}

/// 모의망 위 한 기기.
final class TankSimDevice {
    var session: TankDuelSession
    var bot: TankDuelTrialBot?
    let script: ((Int64, Int) -> TankDuelInput)?
    let clockOffMs: Double
    var nextFrame: Double
    let frameMs: Double
    var frozen: [(from: Double, until: Double)] = []
    private(set) var rejects = 0
    private(set) var bytes: [Int] = []
    var recordConfirmed = false
    private(set) var confirmedLog: [Int64: TankDuelEngine] = [:]
    private(set) var confirmedEvents: [(Int64, TankDuelEvents)] = []

    init(side: Int, seed: Int64, rules: TankDuelRules, config: LockstepConfig, botSeed: UInt64?, script: ((Int64, Int) -> TankDuelInput)?,
         clockOffMs: Double, framePhaseMs: Double, fps: Double = 60) {
        session = TankDuelSession(engine: TankDuelLockstep.newDuel(seed: seed, rules: rules), side: side, config: config)
        bot = botSeed.map { TankDuelTrialBot(slot: side, seed: $0, level: .normal) }
        self.script = script
        self.clockOffMs = clockOffMs
        nextFrame = framePhaseMs
        frameMs = 1_000 / fps
    }

    func isFrozen(_ now: Double) -> Bool { frozen.contains { $0.from <= now && now < $0.until } }

    var isDone: Bool { session.isPeerCaughtUp }

    func frame(now: Double, inbox: [String], out: SimLink) {
        var frames: [LockstepWireFrame] = []
        for text in inbox {
            switch LockstepWire.decode(text: text, wireVersion: LockstepWireFrame.wideVersion) {
            case .success(let f): frames.append(f)
            case .failure: rejects += 1
            }
        }
        var bot = self.bot
        let script = self.script
        let side = session.side
        let o = session.frame(now: (now - clockOffMs) / 1_000, inbox: frames) { k, g in
            if let script { return TankDuelLockstep.tickInput(script(k, side)) }
            return TankDuelLockstep.tickInput(bot?.input(g) ?? .none)
        }
        self.bot = bot
        confirmedEvents += o.confirmed.map { ($0.tick, $0.events) }
        if recordConfirmed { confirmedLog[session.confirmedTick] = session.confirmedState }
        if let f = o.outgoing {
            let text = LockstepWire.encode(f)
            bytes.append(text.utf8.count)
            out.send(now: now, text: text)
        }
    }

    /// 보낸 입력(엔진 입력) — 기준 재생용.
    func sentInput(_ k: Int64) -> TankDuelInput {
        TankDuelLockstep.engineInput(LockstepTickInput(held: session.localHeld.value(k), edge: session.localEdge.value(k)))
    }
}

struct TankSimReference {
    let game: TankDuelEngine
    let chain: UInt64
    let checkpoints: [UInt64]
    var states: [Int64: TankDuelEngine] = [:]
}

struct TankSimResult {
    let condition: String
    let seed: UInt64
    let wallSeconds: Double
    let d0: TankSimDevice
    let d1: TankSimDevice
    let reference: TankSimReference

    var final0: LockstepFinal<TankDuelEngine>? { d0.session.final }
    var final1: LockstepFinal<TankDuelEngine>? { d1.session.final }

    var fingerprintMatch: Bool {
        guard let a = final0, let b = final1 else { return false }
        let r = reference.game.fingerprint
        let end = Int64(reference.game.tickNo)
        return a.fingerprint == r && b.fingerprint == r && a.endTick == end && b.endTick == end
    }

    var chainMatch: Bool {
        guard let a = final0, let b = final1 else { return false }
        return a.chain == reference.chain && b.chain == reference.chain && a.checkpointCount == reference.checkpoints.count
            && b.checkpointCount == reference.checkpoints.count
    }

    var reportsAgree: Bool {
        guard let a = final0.flatMap(TankDuelReport.init), let b = final1.flatMap(TankDuelReport.init) else { return false }
        return a.agrees(with: b)
    }
}

enum TankSimNet {
    /// 한 판. 망 조건 이름은 축구 모의와 같은 표(`SimCondition.all`). D · De 는 준비 핑 20번의 p90 으로 고른다(탱크 정책).
    static func run(_ conditionName: String, seed: UInt64, rules: TankDuelRules = TankDuelScript.shortRules, bots: Bool = true,
                    scriptKey: UInt64 = 1, freeze: (device: Int, at: Double, length: Double, closed: Bool)? = nil,
                    fps: (Double, Double) = (60, 60), recordConfirmed: Bool = false, maxWallSeconds: Double = 200,
                    faults: (LockstepFaults, LockstepFaults) = (.none, .none)) -> TankSimResult {
        let c = SimCondition.all[conditionName]!
        var rng = SimRandom(seed &* 7_919 &+ 13)
        let l01 = SimLink(seed: seed &+ 1, base: c.base, jitter: c.jitter, loss: c.loss, mode: c.mode, spikeP: c.spikeP, spikeMs: c.spikeMs,
                          burst: c.burst)
        let rv = c.reverse ?? (c.base, c.jitter, c.loss, c.burst)
        let l10 = SimLink(seed: seed &+ 2, base: rv.base, jitter: rv.jitter, loss: rv.loss, mode: c.mode, spikeP: c.spikeP,
                          spikeMs: c.spikeMs, burst: rv.burst)
        var q = SimRandom(seed &+ 99)
        let samples = (0..<20).map { _ in
            Int64((c.base + abs(q.gauss() * c.jitter) + rv.base + abs(q.gauss() * rv.jitter)).rounded(.up))
        }
        let d = TankDuelLockstep.delays(rttP90Ms: LockstepDelays.p90(samples) ?? 0)
        var config = TankDuelLockstep.config(inputDelay: d.input, edgeDelay: d.edge, rollbackMax: TankDuelLockstep.rollbackMax,
                                             sendHz: TankDuelLockstep.sendHz)!
        config.faults = faults.0
        var cfg1 = config
        cfg1.faults = faults.1
        let matchSeed = Int64(bitPattern: seed &* 0x2545_F491_4F6C_DD1D)
        let script = bots ? nil : TankDuelScript.brawl(key: scriptKey)
        let d0 = TankSimDevice(side: 0, seed: matchSeed, rules: rules, config: config, botSeed: bots ? seed &* 2 &+ 1 : nil, script: script,
                               clockOffMs: rng.uniform(-40, 40), framePhaseMs: rng.uniform(0, 16.6), fps: fps.0)
        let d1 = TankSimDevice(side: 1, seed: matchSeed, rules: rules, config: cfg1, botSeed: bots ? seed &* 2 &+ 2 : nil, script: script,
                               clockOffMs: rng.uniform(-40, 40), framePhaseMs: rng.uniform(0, 16.6), fps: fps.1)
        d0.recordConfirmed = recordConfirmed
        d1.recordConfirmed = recordConfirmed
        if let fz = freeze {
            let dev = fz.device == 0 ? d0 : d1
            dev.frozen.append((fz.at * 1_000, (fz.at + fz.length) * 1_000))
            if fz.closed {
                let inbound = fz.device == 0 ? l10 : l01
                inbound.blackout = (fz.at * 1_000, (fz.at + fz.length) * 1_000)
            }
        }
        let devs = [d0, d1]
        let inbound = [l10, l01]
        let outbound = [l01, l10]
        var pending: [[String]] = [[], []]
        var now = 0.0
        let end = maxWallSeconds * 1_000
        while now < end {
            for dv in 0..<2 { pending[dv] += inbound[dv].due(now: now) }
            for dv in 0..<2 {
                let dev = devs[dv]
                if now >= dev.nextFrame {
                    dev.nextFrame += dev.frameMs
                    if dev.isFrozen(now) { continue }
                    let inbox = pending[dv]
                    pending[dv] = []
                    dev.frame(now: now, inbox: inbox, out: outbound[dv])
                }
            }
            if d0.isDone && d1.isDone { break }
            now += 1
        }
        let want = Set(d0.confirmedLog.keys).union(d1.confirmedLog.keys)
        let ref = reference(seed: matchSeed, rules: rules, left: d0, right: d1, wantTicks: want)
        return TankSimResult(condition: conditionName, seed: seed, wallSeconds: now / 1_000, d0: d0, d1: d1, reference: ref)
    }

    /// 오프라인 기준 재생: 두 기기가 **보낸** 입력으로 엔진만 돌린다.
    static func reference(seed: Int64, rules: TankDuelRules, left: TankSimDevice, right: TankSimDevice,
                          wantTicks: Set<Int64> = []) -> TankSimReference {
        var g = TankDuelLockstep.newDuel(seed: seed, rules: rules)
        var cps: [UInt64] = []
        var states: [Int64: TankDuelEngine] = [:]
        var k: Int64 = 0
        if wantTicks.contains(0) { states[0] = g }
        while !g.isFinished && k < 100_000 {
            k += 1
            g.step(left.sentInput(k), right.sentInput(k))
            if k % TankDuelLockstep.tickHz == 0 { cps.append(g.fingerprint) }
            if wantTicks.contains(k) { states[k] = g }
        }
        for t in wantTicks where t > k { states[t] = g }
        var r = TankSimReference(game: g, chain: BumpSoccerChain.of(cps), checkpoints: cps)
        r.states = states
        return r
    }
}

/// 두 세션을 고정 지연으로 붙인 짝(망 난수 없음 — 골든 · Kotlin 대조). 대본 입력.
struct TankLockstepPair {
    var a: TankDuelSession
    var b: TankDuelSession
    var toB: [(LockstepWireFrame, release: Double)] = []
    var toA: [(LockstepWireFrame, release: Double)] = []
    let script: (Int64, Int) -> TankDuelInput
    var now = 0.0
    let fps: Double
    var delayAB = 0.0
    var delayBA = 0.0
    var blockAB = false
    var blockBA = false
    var confirmedA: [(Int64, TankDuelEvents)] = []
    var confirmedB: [(Int64, TankDuelEvents)] = []
    var rollbacks = 0

    init(seed: Int64, rules: TankDuelRules = TankDuelScript.shortRules, config: LockstepConfig = TankDuelLockstep.standardConfig,
         fps: Double = 60, script: @escaping (Int64, Int) -> TankDuelInput) {
        a = TankDuelSession(engine: TankDuelLockstep.newDuel(seed: seed, rules: rules), side: 0, config: config)
        b = TankDuelSession(engine: TankDuelLockstep.newDuel(seed: seed, rules: rules), side: 1, config: config)
        self.script = script
        self.fps = fps
    }

    mutating func step() {
        now += 1 / fps
        let inA = toA.filter { $0.release <= now + 1e-9 }.map { $0.0 }
        toA.removeAll { $0.release <= now + 1e-9 }
        let inB = toB.filter { $0.release <= now + 1e-9 }.map { $0.0 }
        toB.removeAll { $0.release <= now + 1e-9 }
        let script = self.script
        let oa = a.frame(now: now, inbox: inA) { k, _ in TankDuelLockstep.tickInput(script(k, 0)) }
        let ob = b.frame(now: now, inbox: inB) { k, _ in TankDuelLockstep.tickInput(script(k, 1)) }
        confirmedA += oa.confirmed.map { ($0.tick, $0.events) }
        confirmedB += ob.confirmed.map { ($0.tick, $0.events) }
        rollbacks += (oa.rollbackDepth > 0 ? 1 : 0) + (ob.rollbackDepth > 0 ? 1 : 0)
        if let f = oa.outgoing, !blockAB { toB.append((roundTrip(f), now + delayAB)) }
        if let f = ob.outgoing, !blockBA { toA.append((roundTrip(f), now + delayBA)) }
    }

    private func roundTrip(_ f: LockstepWireFrame) -> LockstepWireFrame {
        guard case .success(let g) = LockstepWire.decode(text: LockstepWire.encode(f), wireVersion: LockstepWireFrame.wideVersion) else {
            Issue.record("장 왕복 실패 — v2 장이 글자를 거쳐 돌아오지 않는다")
            return f
        }
        return g
    }

    mutating func runUntilDone(maxSeconds: Double = 200) {
        while now < maxSeconds && !(a.isPeerCaughtUp && b.isPeerCaughtUp) { step() }
    }
}
