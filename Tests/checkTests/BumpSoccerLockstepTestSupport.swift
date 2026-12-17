// 아잉 박치기 축구 1:1 되감기 — 모의망(파이썬 `soccer/v2/net/netsim.py` · `wire/wire_run.py` 를 Swift 로 옮김) · 기준 재생 · 짝 돌리기.
//
// 모의와 같은 것: 방향마다 링크(편도 + |정규| 흔들림 · 잃음 · 몰림 잃음 · 순서 뒤바뀜 / TCP 식 재전송 지연 · 머리 막힘), 1ms 걸음,
// 기기마다 시계 어긋남 ±40ms · 화면 프레임 위상, 얼음(소켓 열림 · 닫힘), 모든 장을 **글자로 만들었다 다시 풀어** 건넴.
// 다른 것: 사람 대역은 원형 컴퓨터가 아니라 아래 `SimProxy`(그 기기 화면 = 예측 상태를 보고 공 뒤로 가 차고 뛰는 단순 규칙 +
// 기기 밖 난수)다 — 입력 바뀜은 시험이 따로 잰다. 난수는 SplitMix64 라 파이썬과 판은 다르다(같아야 하는 것은 '두 기기 = 기준 재생'뿐).
// 엔진 · 세션 · 장 부호화는 앱 코드 그대로다(CheckCore).
import Foundation
import CheckCore
import Testing

/// 모의 난수(SplitMix64). 엔진 밖 — 망 · 사람 대역 · 시계 어긋남에만 쓴다.
struct SimRandom {
    var state: UInt64

    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 ^ 0xD1B5_4A32_D192_ED03 }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// [0, 1).
    mutating func uniform() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }

    mutating func uniform(_ a: Double, _ b: Double) -> Double { a + (b - a) * uniform() }

    /// 표준 정규(Box–Muller).
    mutating func gauss() -> Double {
        let u1 = max(uniform(), 1e-12)
        let u2 = uniform()
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }
}

/// 한 방향 링크(모의 `Link`). udp = 잃음 · 순서 뒤바뀜 / tcp = 잃음 없음, 잃음은 재전송 지연(머리 막힘).
final class SimLink {
    enum Mode { case udp, tcp }

    var rng: SimRandom
    let base: Double
    let jitter: Double
    let loss: Double
    let mode: Mode
    let spikeP: Double
    let spikeMs: Double
    let burst: Double
    private var queue: [(at: Double, n: Int, text: String)] = []
    private var n = 0
    private var lastDeliver = 0.0
    private var inBurst = false
    var blackout: (from: Double, until: Double)?
    private(set) var sent = 0
    private(set) var dropped = 0

    init(seed: UInt64, base: Double, jitter: Double, loss: Double, mode: Mode = .udp, spikeP: Double = 0, spikeMs: Double = 0,
         burst: Double = 0) {
        rng = SimRandom(seed)
        self.base = base
        self.jitter = jitter
        self.loss = loss
        self.mode = mode
        self.spikeP = spikeP
        self.spikeMs = spikeMs
        self.burst = burst
    }

    func send(now: Double, text: String) {
        sent += 1
        var lost = rng.uniform() < loss
        if burst > 0 {
            if inBurst && rng.uniform() < burst { lost = true }
            inBurst = lost
        }
        if let b = blackout, b.from <= now && now < b.until { lost = true }
        var d = base + abs(rng.gauss() * jitter)
        if spikeP > 0 && rng.uniform() < spikeP { d += spikeMs * (0.5 + rng.uniform()) }
        let t: Double
        switch mode {
        case .tcp:
            if lost { d += 2 * base + 100 }   // 재전송 — 잃지 않고 늦는다
            t = max(now + d, lastDeliver)     // 순서 보장 → 머리 막힘
            lastDeliver = t
        case .udp:
            if lost {
                dropped += 1
                return
            }
            t = now + d
        }
        n += 1
        queue.append((t, n, text))
    }

    func due(now: Double) -> [String] {
        guard queue.contains(where: { $0.at <= now }) else { return [] }
        let out = queue.filter { $0.at <= now }.sorted { ($0.at, $0.n) < ($1.at, $1.n) }
        queue.removeAll { $0.at <= now }
        return out.map { $0.text }
    }
}

/// 조건(모의 `COND` 와 같은 이름 · 값).
struct SimCondition {
    let name: String
    let base: Double
    let jitter: Double
    let loss: Double
    let mode: SimLink.Mode
    let spikeP: Double
    let spikeMs: Double
    let burst: Double
    /// ASYM: 기기1 → 기기0 방향 값(없으면 같음).
    var reverse: (base: Double, jitter: Double, loss: Double, burst: Double)?

    static let all: [String: SimCondition] = [
        "L30": .init(name: "L30", base: 30, jitter: 8, loss: 0, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0),
        "L30_l5": .init(name: "L30_l5", base: 30, jitter: 8, loss: 0.05, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0),
        "L60_l5": .init(name: "L60_l5", base: 60, jitter: 15, loss: 0.05, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0),
        "L60_l10b": .init(name: "L60_l10b", base: 60, jitter: 15, loss: 0.10, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0.3),
        "L100_l10": .init(name: "L100_l10", base: 100, jitter: 25, loss: 0.10, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0.3),
        "L150_l10": .init(name: "L150_l10", base: 150, jitter: 35, loss: 0.10, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0.3),
        "L250_l10": .init(name: "L250_l10", base: 250, jitter: 50, loss: 0.10, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0.3),
        "T30": .init(name: "T30", base: 30, jitter: 8, loss: 0.01, mode: .tcp, spikeP: 0.005, spikeMs: 200, burst: 0),
        "T60": .init(name: "T60", base: 60, jitter: 15, loss: 0.02, mode: .tcp, spikeP: 0.005, spikeMs: 200, burst: 0),
        "T100": .init(name: "T100", base: 100, jitter: 25, loss: 0.03, mode: .tcp, spikeP: 0.01, spikeMs: 250, burst: 0),
        "ASYM": .init(name: "ASYM", base: 30, jitter: 8, loss: 0.05, mode: .udp, spikeP: 0, spikeMs: 0, burst: 0,
                      reverse: (150, 35, 0.10, 0.3)),
    ]
}

/// 사람 대역: 그 기기 화면(예측 상태)을 보고 공 뒤로 가 상대 골 쪽으로 몰고, 머리 위 공엔 뛰고, 차기 자리 공은 찬다. 5~10걸음마다 생각.
struct SimProxy {
    let side: Int
    var rng: SimRandom
    var held: UInt16 = 0
    var nextThink: Int64 = 0
    private(set) var changes = 0
    private var last = LockstepTickInput.none

    init(side: Int, seed: UInt64) {
        self.side = side
        rng = SimRandom(seed)
    }

    mutating func decide(tick k: Int64, game g: BumpSoccerGame) -> LockstepTickInput {
        typealias K = BumpSoccerConst
        if g.isOver { return note(.none) }
        guard k >= nextThink else { return note(LockstepTickInput(held: held, edge: 0)) }
        nextThink = k + 5 + Int64(rng.next() % 6)
        let me = g.body(side)
        let flip = side == 1
        let myX = flip ? K.fieldW - me.x : me.x
        let bx = flip ? K.fieldW - g.ball.x : g.ball.x
        let bvx = flip ? -g.ball.vx : g.ball.vx
        var target = bx + bvx * 8 - K.pt(14)                 // 공 뒤(우리 골 쪽)로 — 늘 +x 로 공격한다고 보고
        if bvx < -200 && bx < K.pt(150) { target = min(target, bx - K.pt(24)) }
        var dir: UInt16 = 0                                   // 1 = −x · 2 = +x
        if target < myX - K.pt(5) { dir = 1 } else if target > myX + K.pt(5) { dir = 2 }
        if rng.uniform() < 0.1 { dir = UInt16(rng.next() % 3) }
        var edge: UInt16 = 0
        let dx = bx - myX
        let dy = g.ball.y - me.y
        if me.grounded && abs(dx) < K.pt(40) && dy > K.pt(20) && dy < K.pt(90) && rng.uniform() < 0.4 { edge |= 1 }
        let kx = bx - (myX + K.kickOffX)
        let ky = g.ball.y - (me.y + K.kickOffY)
        if me.kickCD == 0 && kx * kx + ky * ky < K.pt(30) * K.pt(30) && rng.uniform() < 0.5 { edge |= 2 }
        if flip && dir != 0 { dir = 3 - dir }
        held = dir
        return note(LockstepTickInput(held: dir, edge: edge))
    }

    private mutating func note(_ i: LockstepTickInput) -> LockstepTickInput {
        if i != last { changes += 1 }
        last = i
        return i
    }
}

/// 기기 하나(모의 `Device` 껍데기 — 되감기는 앱 세션).
final class SimDevice {
    var session: BumpSoccerDuelSession
    var proxy: SimProxy
    let clockOffMs: Double
    var nextFrame: Double
    let frameMs: Double
    var frozen: [(from: Double, until: Double)] = []
    private(set) var rejects = 0
    private(set) var bytes: [Int] = []
    /// 확정 상태 기록(걸음 → 상태) — 강제 대조 시험이 켠다.
    var recordConfirmed = false
    private(set) var confirmedLog: [Int64: BumpSoccerGame] = [:]
    /// 확정 사건(걸음, 사건) 모두.
    private(set) var confirmedEvents: [(Int64, BumpSoccerEvents)] = []

    init(side: Int, rules: BumpSoccerRules, config: LockstepConfig, proxySeed: UInt64, clockOffMs: Double, framePhaseMs: Double,
         fps: Double = 60) {
        session = BumpSoccerDuelSession(engine: .duel(rules: rules), side: side, config: config)
        proxy = SimProxy(side: side, seed: proxySeed)
        self.clockOffMs = clockOffMs
        nextFrame = framePhaseMs
        frameMs = 1_000 / fps
    }

    func isFrozen(_ now: Double) -> Bool { frozen.contains { $0.from <= now && now < $0.until } }

    var isDone: Bool { session.isPeerCaughtUp }

    func frame(now: Double, inbox: [String], out: SimLink) {
        var frames: [LockstepWireFrame] = []
        for text in inbox {
            switch LockstepWire.decode(text: text) {
            case .success(let f): frames.append(f)
            case .failure: rejects += 1
            }
        }
        var proxy = self.proxy
        let o = session.frame(now: (now - clockOffMs) / 1_000, inbox: frames) { k, g in proxy.decide(tick: k, game: g) }
        self.proxy = proxy
        confirmedEvents += o.confirmed.map { ($0.tick, $0.events) }
        if recordConfirmed { confirmedLog[session.confirmedTick] = session.confirmedState }
        if let f = o.outgoing {
            let text = LockstepWire.encode(f)
            bytes.append(text.utf8.count)
            out.send(now: now, text: text)
        }
    }

    /// 보낸 입력(엔진 입력 비트) — 기준 재생용.
    func sentBits(_ k: Int64) -> Int {
        Int(session.localHeld.value(k)) | Int(session.localEdge.value(k)) << 2
    }
}

/// 기준 재생 결과.
struct SimReference {
    let game: BumpSoccerGame
    let chain: UInt64
    let checkpoints: [UInt64]
    /// 걸음 → 상태(요청한 걸음만).
    var states: [Int64: BumpSoccerGame] = [:]
    var goalTicks: [Int64] = []
}

struct SimResult {
    let condition: String
    let seed: UInt64
    let wallSeconds: Double
    let d0: SimDevice
    let d1: SimDevice
    let reference: SimReference

    var final0: LockstepFinal<BumpSoccerGame>? { d0.session.final }
    var final1: LockstepFinal<BumpSoccerGame>? { d1.session.final }

    /// 끝 지문이 두 기기 · 기준 재생 모두 같다.
    var fingerprintMatch: Bool {
        guard let a = final0, let b = final1 else { return false }
        let r = reference.game.fingerprint()
        return a.fingerprint == r && b.fingerprint == r && a.endTick == reference.game.tickNo && b.endTick == reference.game.tickNo
    }

    /// 사슬이 두 기기 · 기준 재생 모두 같다(체크포인트 수까지).
    var chainMatch: Bool {
        guard let a = final0, let b = final1 else { return false }
        return a.chain == reference.chain && b.chain == reference.chain && a.checkpointCount == reference.checkpoints.count
            && b.checkpointCount == reference.checkpoints.count
    }

    var bothFinished: Bool { final0 != nil && final1 != nil }
}

enum SimNet {
    /// 모의 짧은 규칙(30초 · 연장 10초 · 먼저 3골) — 판을 여럿 돌리는 시험용. 엔진 규칙 갈래(골 · 시계 · 연장 · 비김)는 다 지난다.
    static let shortRules = BumpSoccerRules(liveTicks: 3_600, goldenTicks: 1_200, winGoals: 3, introTicks: 60, goldenReset: true)

    /// 한 판(모의 `run_match`) — 규칙은 1:1 본판(60초 · 먼저 5골 · 연장 30초). freeze = (기기, 시작초, 길이초, 소켓 닫힘?).
    /// autoDelay: 준비 단계 핑 20번(두 방향 편도 합)의 p90 으로 D · De 를 고른다(`LockstepDelays.choose` — 서버와 같은 식, 모의 `auto_D`).
    static func run(_ conditionName: String, seed: UInt64, config: LockstepConfig = .standard, rules: BumpSoccerRules = .duel,
                    autoDelay: Bool = false,
                    freeze: (device: Int, at: Double, length: Double, closed: Bool)? = nil, clockErrMs: Double = 40,
                    fps: (Double, Double) = (60, 60), recordConfirmed: Bool = false, referenceTicks: Set<Int64>? = nil,
                    maxWallSeconds: Double = 240, faults: (LockstepFaults, LockstepFaults) = (.none, .none)) -> SimResult {
        let c = SimCondition.all[conditionName]!
        var rng = SimRandom(seed &* 7_919 &+ 13)
        let l01 = SimLink(seed: seed &+ 1, base: c.base, jitter: c.jitter, loss: c.loss, mode: c.mode, spikeP: c.spikeP, spikeMs: c.spikeMs,
                          burst: c.burst)
        let rv = c.reverse ?? (c.base, c.jitter, c.loss, c.burst)
        let l10 = SimLink(seed: seed &+ 2, base: rv.base, jitter: rv.jitter, loss: rv.loss, mode: c.mode, spikeP: c.spikeP,
                          spikeMs: c.spikeMs, burst: rv.burst)
        var config = config
        if autoDelay {
            var q = SimRandom(seed &+ 99)
            let samples = (0..<20).map { _ in
                Int64((c.base + abs(q.gauss() * c.jitter) + rv.base + abs(q.gauss() * rv.jitter)).rounded(.up))
            }
            let d = LockstepDelays.choose(rttP90Ms: LockstepDelays.p90(samples) ?? 0, sendHz: config.sendHz, tickHz: config.tickHz)
            config.inputDelay = d.input
            config.edgeDelay = d.edge
        }
        var cfg0 = config
        cfg0.faults = faults.0
        var cfg1 = config
        cfg1.faults = faults.1
        let d0 = SimDevice(side: 0, rules: rules, config: cfg0, proxySeed: seed &* 2 &+ 1, clockOffMs: rng.uniform(-clockErrMs, clockErrMs),
                           framePhaseMs: rng.uniform(0, 16.6), fps: fps.0)
        let d1 = SimDevice(side: 1, rules: rules, config: cfg1, proxySeed: seed &* 2 &+ 2, clockOffMs: rng.uniform(-clockErrMs, clockErrMs),
                           framePhaseMs: rng.uniform(0, 16.6), fps: fps.1)
        d0.recordConfirmed = recordConfirmed
        d1.recordConfirmed = recordConfirmed
        if let fz = freeze {
            let dev = fz.device == 0 ? d0 : d1
            dev.frozen.append((fz.at * 1_000, (fz.at + fz.length) * 1_000))
            if fz.closed {   // 그동안 그 기기로 오는 장은 사라진다(소켓 끊김)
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
        let ref = reference(rules: rules, left: d0, right: d1, wantTicks: referenceTicks ?? Set(d0.confirmedLog.keys).union(d1.confirmedLog.keys))
        return SimResult(condition: conditionName, seed: seed, wallSeconds: now / 1_000, d0: d0, d1: d1, reference: ref)
    }

    /// 오프라인 기준 재생: 두 기기가 **보낸** 입력으로 엔진만 돌린다.
    static func reference(rules: BumpSoccerRules, left: SimDevice, right: SimDevice, wantTicks: Set<Int64> = []) -> SimReference {
        var g = BumpSoccerGame.duel(rules: rules)
        var cps: [UInt64] = []
        var states: [Int64: BumpSoccerGame] = [:]
        var goals: [Int64] = []
        var k: Int64 = 0
        if wantTicks.contains(0) { states[0] = g }
        while !g.isOver && k < 200_000 {
            k += 1
            let ev = g.tick(inputL: BumpSoccerInput(bits: left.sentBits(k)), inputR: BumpSoccerInput(bits: right.sentBits(k)))
            if ev.contains(.goalL) || ev.contains(.goalR) { goals.append(k) }
            if BumpSoccerChain.isCheckpoint(tick: k) { cps.append(g.fingerprint()) }   // 끝 걸음이 120 배수면 그것도(≤ 끝 걸음)
            if wantTicks.contains(k) { states[k] = g }
        }
        // 끝 뒤 걸음의 확정 상태(끝 상태 그대로)도 견줄 수 있게.
        for t in wantTicks where t > k { states[t] = g }
        var r = SimReference(game: g, chain: BumpSoccerChain.of(cps), checkpoints: cps)
        r.states = states
        r.goalTicks = goals
        return r
    }

    static func percentile(_ xs: [Double], _ p: Double) -> Double {
        guard !xs.isEmpty else { return 0 }
        let s = xs.sorted()
        return s[min(s.count - 1, Int((Double(s.count - 1) * p / 100).rounded()))]
    }
}

/// 손으로 모는 짝(결정적 단위 시험): 두 세션 · 같은 시계 · 장은 시험이 고른 때 건넨다.
struct LockstepPair {
    var a: BumpSoccerDuelSession
    var b: BumpSoccerDuelSession
    var toB: [(LockstepWireFrame, release: Double)] = []
    var toA: [(LockstepWireFrame, release: Double)] = []
    /// 걸음별 입력(엔진 비트) 대본 — 자리 L · R.
    let script: (Int64, Int) -> Int
    var now = 0.0
    let fps: Double
    /// a → b · b → a 편도(초). 시험이 바꿔 가며 쓴다.
    var delayAB = 0.0
    var delayBA = 0.0
    /// true 면 그 방향 장을 버린다.
    var blockAB = false
    var blockBA = false
    var confirmedA: [(Int64, BumpSoccerEvents)] = []
    var confirmedB: [(Int64, BumpSoccerEvents)] = []
    var rollbacks = 0
    /// b → a 장을 싣기 전에 고친다(시험 — 체크포인트 걷기 등).
    var editBA: ((inout LockstepWireFrame) -> Void)?

    init(rules: BumpSoccerRules = SimNet.shortRules, config: LockstepConfig = .standard, fps: Double = 60,
         script: @escaping (Int64, Int) -> Int) {
        a = BumpSoccerDuelSession(engine: .duel(rules: rules), side: 0, config: config)
        b = BumpSoccerDuelSession(engine: .duel(rules: rules), side: 1, config: config)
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
        let oa = a.frame(now: now, inbox: inA) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 0))) }
        let ob = b.frame(now: now, inbox: inB) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 1))) }
        confirmedA += oa.confirmed.map { ($0.tick, $0.events) }
        confirmedB += ob.confirmed.map { ($0.tick, $0.events) }
        rollbacks += (oa.rollbackDepth > 0 ? 1 : 0) + (ob.rollbackDepth > 0 ? 1 : 0)
        if let f = oa.outgoing, !blockAB { toB.append((roundTrip(f), now + delayAB)) }
        if var f = ob.outgoing, !blockBA {
            editBA?(&f)
            toA.append((roundTrip(f), now + delayBA))
        }
    }

    /// 장은 늘 글자를 거쳐 건넨다.
    private func roundTrip(_ f: LockstepWireFrame) -> LockstepWireFrame {
        guard case .success(let g) = LockstepWire.decode(text: LockstepWire.encode(f)) else {
            Issue.record("장 왕복 실패 — 글자를 거치지 않은 장을 그대로 건넨다")
            return f
        }
        return g
    }

    mutating func run(seconds: Double) {
        let n = Int((seconds * fps).rounded())
        for _ in 0..<n { step() }
    }

    mutating func runUntilDone(maxSeconds: Double = 200) {
        while now < maxSeconds && !(a.isPeerCaughtUp && b.isPeerCaughtUp) { step() }
    }
}

/// 대본 입력: 자리마다 mix64 줄기(엔진 시험 대본과 같은 꼴 — 상태와 무관).
enum LockstepScript {
    static func brawl(key: UInt64) -> (Int64, Int) -> Int {
        { t, seat in
            let seg = UInt64(t / 9)
            let r = BumpSoccerScript.mix64(key &+ BumpSoccerScript.gamma &* (2 * seg + UInt64(seat) + 1))
            let dirRoll = (r >> 16) & 1023
            var b = dirRoll < 400 ? 1 : dirRoll < 800 ? 2 : 0
            if t % 9 == 0 {
                if (r >> 26) & 1023 < 250 { b |= 4 }
                if (r >> 36) & 1023 < 350 { b |= 8 }
            }
            return b
        }
    }
}
