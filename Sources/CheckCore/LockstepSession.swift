import Foundation

// MARK: - 되감기(rollback) 세션 — 실시간 1:1 공용(CheckCore, 맥 · 아이폰. 안드로이드 Kotlin 의 원본)
//
// 정본: `.claude/minigames-1206/soccer/v2/NET.md` §2.9(클라 규칙) · §3.6(장). 원형은 모의 `soccer/v2/net/netsim.py`의 `Device`
// (+ `wire/wire_run.py` 의 '오래된 것부터 128칸')를 옮긴 것이다. 숫자(되감기 · 멈춤 · 시간 맞추기)는 모의와 같은 규칙이고
// 프레임 수 대신 **시간 기준**이다(NET §2.9-5 · 7 · 8 — 120Hz 화면에서도 같은 빈도).
//
// ── 이 세션이 지키는 것 ────────────────────────────────────────────────────────────────────
// · 두 기기가 같은 정수 엔진(`LockstepEngine`)을 각자 돌리고 **입력만** 주고받는다. 판정은 확정 상태(두 입력을 다 아는 걸음)로만.
// · 입력 두 갈래: 0 = 누르고 있기(지연 D, 예측 '마지막 값'), 1 = 새 누름(지연 De, 예측 '없음'). 1…D · 1…De 걸음은 둘 다 0 으로 확정.
// · 늦게 온 입력도 **버리지 않는다**(대조: 버리면 갈라진다). 쓴 예측과 다르면 그 걸음으로 되돌려 지금까지 다시 계산한다.
// · 지금 걸음 − 확정 걸음 > W 면 앞으로 가지 않는다(멈춤). 0.25초 넘게 막히면 시계도 멈춘다(따라잡기 폭주 없음).
// · 1초(120걸음)마다 확정 상태 지문 → 사슬. 상대 체크포인트와 다르면 `desyncTick`.
// · '골!' 같은 사건은 **확정된 걸음의 것**만 `confirmed` 로 내보낸다. 되감기 중 다시 계산한 걸음의 사건은 내보내지 않는다.
// · 그리기 어긋남(공 · 상대 몸)은 16.7ms 마다 ×0.7 로 줄여 보인다(64pt 넘으면 바로 옮김). 엔진 값은 안 건드린다.
//
// 이 파일은 소켓을 모른다(`LockstepChannel` 몫). 시계도 받기만 한다: `now` = 판 시작(서버 `start_at`)부터 지난 초.

// MARK: - 엔진 프로토콜

/// 한 자리 한 걸음 입력(두 갈래).
package struct LockstepTickInput: Equatable, Hashable, Sendable {
    /// 갈래 0(누르고 있기) 값 — 장 v1 0…3 · 장 v2 0…8191(탱크: 이동 4비트 + 겨눔 9비트).
    package var held: UInt16
    /// 갈래 1(새 누름) 값 0…3.
    package var edge: UInt16

    package init(held: UInt16 = 0, edge: UInt16 = 0) {
        self.held = held
        self.edge = edge
    }

    package static let none = LockstepTickInput()
}

/// 그리기 매끄럽게 할 점 하나(pt, 엔진 자리 기준 — 화면 뒤집기 전).
package struct LockstepPoint: Equatable, Sendable {
    package var x: Double
    package var y: Double

    package init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    package static let zero = LockstepPoint(x: 0, y: 0)
}

/// 되감기 세션이 모는 엔진. **값 타입**이어야 한다 — 상태 복사 = 대입, 되돌리기 = 대입(NET §2.8).
/// `==` 는 저장 칸 전부를 견줘야 한다(강제 되감기 시험 ② — 합성 `==`).
package protocol LockstepEngine: Equatable, Sendable {
    associatedtype Events: SetAlgebra & Equatable & Sendable

    /// 한 걸음. 자리 0(L) · 1(R) 입력. 끝난 판에서는 아무것도 안 바꾼다.
    mutating func lockstepStep(left: LockstepTickInput, right: LockstepTickInput) -> Events
    /// 끝난 걸음(진행 중이면 nil). 끝난 뒤 상태는 더 안 바뀐다.
    var lockstepEndTick: Int64? { get }
    /// 확정 상태 지문(FNV-1a 64 등 — 세 기기 같은 값).
    func lockstepFingerprint() -> UInt64
    /// 되감기로 튄 만큼 매끄럽게 그릴 점들(pt). 순서는 엔진이 정하고 늘 같아야 한다(축구: 공 · 상대 몸).
    func lockstepSmoothedPoints(mySide: Int) -> [LockstepPoint]
}

// MARK: - 설정

/// 음성 대조 전용 결함(모의 netsim 의 `rollback` · `late_drop` · `flip_tick`). **앱은 늘 `.none`** — 시험이 이 칸이 켜진 세션에서
/// 지문 · 사슬이 반드시 갈라지는지 잰다(검사가 실제로 갈라짐을 잡는다는 증거).
package struct LockstepFaults: Equatable, Sendable {
    /// 예측을 그대로 굳힌다(되감기 안 함).
    package var disableRollback = false
    /// > 0 이면 지금 걸음보다 이만큼 넘게 늦은 상대 입력을 버리고 쓴 예측을 참으로 친다.
    package var dropLateBeyond: Int64 = 0
    /// > 0 이면 자리 0 기기가 이 걸음 배수마다 보낸 것과 다른 갈래 0 값(^1)으로 자기 판을 굴린다.
    package var flipLocalEvery: Int64 = 0

    package init(disableRollback: Bool = false, dropLateBeyond: Int64 = 0, flipLocalEvery: Int64 = 0) {
        self.disableRollback = disableRollback
        self.dropLateBeyond = dropLateBeyond
        self.flipLocalEvery = flipLocalEvery
    }

    package static let none = LockstepFaults()
}

/// 세션 값. D · De · W · 보내기 빈도는 **판 행(서버 `state.net`)이 정본**이다 — 두 기기가 같은 값을 쓰는 단 하나의 출처.
package struct LockstepConfig: Equatable, Sendable {
    /// 갈래 0 입력 지연 D(걸음).
    package var inputDelay: Int64
    /// 갈래 1 입력 지연 De(걸음, ≥ D).
    package var edgeDelay: Int64
    /// 되감기 최대 W(걸음) — 넘으면 멈춰 기다린다.
    package var rollbackMax: Int64
    /// 보내기 빈도(Hz, 시간 기준).
    package var sendHz: Int64
    package var tickHz: Int64 = 120
    /// 한 프레임 최대 앞으로 걸음.
    package var maxTicksPerFrame: Int64 = 4
    /// 한 장 한 갈래 최대 칸.
    package var maxValuesPerRun: Int = LockstepWireFrame.maxValues
    package var checkpointEvery: Int64 = 120
    /// 새 체크포인트를 거듭 싣는 장 수.
    package var checkpointRepeats: Int = 3
    /// 이만큼(초) 넘게 막히면 시계도 멈춘다.
    package var stallDilateSeconds: Double = 0.25
    /// 시간 맞추기 간격(초) · 한 번에 늦추는 최대 걸음.
    package var syncIntervalSeconds: Double = 0.5
    package var syncMaxSlowPerStep: Int64 = 3
    /// 시간 기준이 이만큼(걸음) 넘게 앞서면(얼음 뒤) 기준을 다시 잡는다.
    package var resyncGapTicks: Int64 = 60
    /// 그리기 어긋남을 1/60초마다 남기는 비율.
    package var smoothKeepPer60Hz: Double = 0.7
    /// 어긋남이 이 거리(pt)를 넘으면 빠르게 따라붙는다(L2 — 바로 옮기지 않고 1/60초마다 `smoothFastKeepPer60Hz` 만 남겨
    /// 3~4프레임에 닿음). 빠른 따라붙기는 어긋남이 `smoothFastUntilPoints` 아래로 줄면 끝난다. 보이는 것만 — 상태는 그대로.
    package var smoothSnapPoints: Double = 64
    package var smoothFastKeepPer60Hz: Double = 0.3
    package var smoothFastUntilPoints: Double = 1
    /// 받아 두는 상대 입력의 앞 한도(지금 걸음 + 이만큼). 넘는 것은 무시한다(다시 온다).
    package var remoteHorizonTicks: Int64 = 1_024
    /// 입력 장 판(`v`). 1 = 축구(갈래 0 값 0…3), 2 = 탱크(갈래 0 값 0…8191). 다른 판 장은 받지 않는다.
    package var wireVersion: Int64 = LockstepWireFrame.version
    package var faults: LockstepFaults = .none

    /// 갈래 0 · 1 값 상한(장 판에 따라).
    package var heldMax: UInt16 { LockstepWire.heldMax(version: wireVersion) }
    package var edgeMax: UInt16 { LockstepWire.maxValue }

    package init(inputDelay: Int64, edgeDelay: Int64, rollbackMax: Int64, sendHz: Int64) {
        precondition(inputDelay >= 1 && edgeDelay >= inputDelay && rollbackMax >= 1 && sendHz >= 1, "되감기 값이 범위 밖")
        self.inputDelay = inputDelay
        self.edgeDelay = edgeDelay
        self.rollbackMax = rollbackMax
        self.sendHz = sendHz
    }

    /// NET 추천 값(D4 · De8 · W20 · 30Hz).
    package static let standard = LockstepConfig(inputDelay: 4, edgeDelay: 8, rollbackMax: 20, sendHz: 30)

    /// 판 행 `state.net` → 설정. 값이 없거나 범위 밖이면 nil(세션은 준비를 거절한다 — 앱이 precondition 에 죽지 않게).
    /// 범위: D 1…30 · De D…40 · W 1…64 · 보내기 1…120Hz.
    package static func matchRow(inputDelay: Int64?, edgeDelay: Int64?, rollbackMax: Int64?, sendHz: Int64?) -> LockstepConfig? {
        guard let inputDelay, let edgeDelay, let rollbackMax, let sendHz,
              (1...30).contains(inputDelay), (inputDelay...40).contains(edgeDelay), (1...64).contains(rollbackMax),
              (1...120).contains(sendHz) else { return nil }
        return LockstepConfig(inputDelay: inputDelay, edgeDelay: edgeDelay, rollbackMax: rollbackMax, sendHz: sendHz)
    }

    /// 걸음 상태를 들고 있는 고리 칸 수(되감기 깊이 W + 한 프레임 앞으로 + 여유).
    var ringSize: Int { Int(rollbackMax + maxTicksPerFrame + 8) }
}

// MARK: - 왕복 → 입력 지연(서버와 같은 식)

/// 준비 때 잰 왕복으로 D · De 고르기(NET §2.4 — 모의 RA: 노림 깊이 12). 서버가 두 준비 보고 중 큰 왕복으로 같은 식을 쓴다.
///   need = ⌈(rttP90/2 + 500/sendHz) / (1000/tickHz)⌉ = ⌈(rttP90·sendHz + 1000)·tickHz / (2000·sendHz)⌉  (정수 — 실수 없음)
///   D = clamp(need − 12, 4, 10) · De = D + 4
/// 왕복 → 입력 지연 D · De 를 고르는 값(게임마다). 축구 120Hz = D 4…10 · De D+4 · 깊이 12, 탱크 60Hz = D 2…5 · De D+2 · 깊이 6.
package struct LockstepDelayPolicy: Equatable, Sendable {
    package let minInputDelay: Int64
    package let maxInputDelay: Int64
    package let edgeExtra: Int64
    package let targetDepth: Int64

    package init(minInputDelay: Int64, maxInputDelay: Int64, edgeExtra: Int64, targetDepth: Int64) {
        self.minInputDelay = minInputDelay
        self.maxInputDelay = maxInputDelay
        self.edgeExtra = edgeExtra
        self.targetDepth = targetDepth
    }

    package static let soccer = LockstepDelayPolicy(minInputDelay: 4, maxInputDelay: 10, edgeExtra: 4, targetDepth: 12)
    package static let tank = LockstepDelayPolicy(minInputDelay: 2, maxInputDelay: 5, edgeExtra: 2, targetDepth: 6)
}

package enum LockstepDelays {
    package static let minInputDelay: Int64 = LockstepDelayPolicy.soccer.minInputDelay
    package static let maxInputDelay: Int64 = LockstepDelayPolicy.soccer.maxInputDelay
    package static let edgeExtra: Int64 = LockstepDelayPolicy.soccer.edgeExtra
    package static let targetDepth: Int64 = LockstepDelayPolicy.soccer.targetDepth
    /// 이 왕복(ms, p90) 넘으면 느린 연결 경고(둘 다 [계속]이어야 시작).
    package static let slowLinkRTTMs: Int64 = 300

    package static func choose(rttP90Ms: Int64, sendHz: Int64 = 30, tickHz: Int64 = 120,
                               policy: LockstepDelayPolicy = .soccer) -> (input: Int64, edge: Int64) {
        // 왕복은 0…60초로 자른다(D 는 400ms 넘으면 이미 상한 10 — 큰 값의 곱셈이 넘쳐 앱이 죽지 않게).
        let rtt = min(max(0, rttP90Ms), 60_000)
        let num = (rtt * sendHz + 1_000) * tickHz
        let den = 2_000 * sendHz
        let need = (num + den - 1) / den
        let d = min(max(need - policy.targetDepth, policy.minInputDelay), policy.maxInputDelay)
        return (d, d + policy.edgeExtra)
    }

    /// 핑 왕복 표본 → p90(모의 netsim 식: 오름차순 `samples[int(0.9·n) − 1]`, 한 개면 그것). 표본이 없으면 nil.
    package static func p90(_ samplesMs: [Int64]) -> Int64? {
        guard !samplesMs.isEmpty else { return nil }
        let sorted = samplesMs.sorted()
        let i = max(0, sorted.count * 9 / 10 - 1)
        return sorted[i]
    }

    package static func isSlowLink(rttP90Ms: Int64) -> Bool { rttP90Ms > slowLinkRTTMs }
}

/// 서버 `start_at_ms` → 이 기기 시계로 본 '판 시작부터 지난 초'(걸음 0 = start_at). state 응답의 `server_now_ms` 와
/// 그 요청 왕복으로 시계 차를 어림한다(서버 시각 ≈ 받은 때 − 왕복/2 에 server_now).
package struct LockstepStartClock: Equatable, Sendable {
    /// 이 기기 시계로 본 시작 시각(초).
    package let localStart: Double

    /// - Parameters:
    ///   - receivedAt: state 응답을 받은 이 기기 시각(초, 단조 시계).
    ///   - roundTrip: 그 요청의 왕복(초).
    package init(startAtMs: Int64, serverNowMs: Int64, receivedAt: Double, roundTrip: Double) {
        let serverAtReceive = Double(serverNowMs) / 1_000 + max(0, roundTrip) / 2
        let offset = serverAtReceive - receivedAt
        localStart = Double(startAtMs) / 1_000 - offset
    }

    /// 판 시작부터 지난 초(카운트다운 중에는 음수).
    package func seconds(localNow: Double) -> Double { localNow - localStart }
}

// MARK: - 세션 출력

/// 기다림 표시 단계(NET §2.7 — 0.3초 작은 표시 · 1.5초 가림막).
package enum LockstepWaitLevel: Int, Comparable, Sendable {
    case none = 0
    case hint = 1
    case curtain = 2

    package static func < (a: LockstepWaitLevel, b: LockstepWaitLevel) -> Bool { a.rawValue < b.rawValue }

    package static let hintSeconds = 0.3
    package static let curtainSeconds = 1.5
    /// 서버 자리 비움 식(계약 §2.7 · L3): 하트비트 간격이 `awayGapSeconds` 를 넘으면 (간격 − `awayGraceSeconds`)를 더한다.
    package static let awayGapSeconds = 4.0
    package static let awayGraceSeconds = 3.0

    /// 틈 하나(초)가 서버 식으로 몇 초 자리 비움인가.
    package static func serverAway(gap: Double) -> Double { gap > awayGapSeconds ? gap - awayGraceSeconds : 0 }
}

/// 프레임 한 번의 결과.
package struct LockstepFrameOutput<Events: Sendable>: Sendable {
    /// 이번에 **확정된** 걸음의 사건(걸음 순서, 사건 있는 걸음만). '골!' · 햅틱 · 점수판은 여기서만 띄운다.
    package var confirmed: [(tick: Int64, events: Events)] = []
    /// 이번에 앞으로 새로 계산한 걸음들의 사건 합(예측 — 되감기로 다시 계산한 걸음은 빠짐). 가벼운 소리용.
    package var predicted: Events
    /// 보낼 장(보낼 때가 아니면 nil). 소켓에 그대로 싣는다.
    package var outgoing: LockstepWireFrame?
    /// 이번 프레임 되감기 깊이(없으면 0).
    package var rollbackDepth: Int64 = 0
    /// 앞으로 간 걸음 수.
    package var advanced: Int64 = 0
    /// W 에 막혀 멈췄나.
    package var stalled = false
}

/// 판 끝 확정 보고(서버 `final` 의 재료). 두 기기 · 오프라인 재생이 모두 같아야 정산된다.
package struct LockstepFinal<Engine: LockstepEngine>: Sendable {
    package let endTick: Int64
    /// 끝 상태 지문.
    package let fingerprint: UInt64
    /// 1초 사슬(체크포인트 걸음 ≤ endTick).
    package let chain: UInt64
    package let checkpointCount: Int
    /// 끝 상태(점수 · 승자 읽기용).
    package let state: Engine
    /// 상대 입력 늦음 p50 · p95(걸음, 갈래 0 — 처음 받은 때의 내 걸음 − 그 입력 걸음). 표본이 없으면 nil.
    package let lateP50: Int64?
    package let lateP95: Int64?
    /// 내 왕복 어림(ms).
    package let rttMs: Int64?
}

/// 세션이 잰 값(로그 · 운영 숫자 · 모의 시험).
package struct LockstepStats: Equatable, Sendable {
    package var frames = 0
    package var rollbacks = 0
    package var rollbackTicks: Int64 = 0
    package var maxRollbackDepth: Int64 = 0
    package var forwardTicks: Int64 = 0
    package var stallFrames = 0
    package var longestStallSeconds: Double = 0
    package var framesSent = 0
    package var framesReceived = 0
    /// 다른 자리(내 자리 · 모르는 자리) 장.
    package var foreignFrames = 0
    /// 한 갈래가 128칸을 넘어 잘라 보낸 장.
    package var overflowFrames = 0
    /// 앞 한도 밖이라 무시한 입력 칸.
    package var beyondHorizon = 0
    /// 음성 대조: 늦어서 버린 입력 칸.
    package var droppedLate = 0
    /// 되감기 직후 공(첫 점)이 옮겨 간 거리(pt) — 최대 · 8pt 넘은 횟수.
    package var maxPop: Double = 0
    package var popsOver8 = 0
    /// 내 체크포인트가 상대 것과 달랐던 횟수(0 또는 1 — 처음 한 번만 센다).
    package var desyncs = 0
    /// 되감기 깊이별 횟수(칸 번호 = 깊이 걸음) — 모의 대조 · 운영 숫자.
    package var rollbackDepthCounts: [Int] = []

    package init() {}

    /// 되감기 깊이 백분위(가까운 순위 — 모의 run_grid `pct` 와 같은 식: 오름차순 ⌈p·n/100⌉ 번째). 되감기가 없으면 nil.
    package func rollbackDepthPercentile(_ p: Int) -> Int64? {
        let n = rollbackDepthCounts.reduce(0, +)
        guard n > 0 else { return nil }
        let need = max(1, (p * n + 99) / 100)
        var acc = 0
        for (depth, c) in rollbackDepthCounts.enumerated() {
            acc += c
            if acc >= need { return Int64(depth) }
        }
        return Int64(rollbackDepthCounts.count - 1)
    }
}

// MARK: - 입력 갈래

/// 내 입력 한 갈래(보낸 값 그대로 — 기준 재생 · 다시 보내기).
package struct LockstepLocalStream: Equatable, Sendable {
    package let delay: Int64
    /// 칸 = 걸음(0 칸은 안 씀).
    package private(set) var values: [UInt16]
    /// 마지막으로 정한 걸음.
    package private(set) var hi: Int64
    /// 상대가 받았다고 한 이어진 끝.
    package var peerAck: Int64 = 0

    init(delay: Int64) {
        self.delay = delay
        values = Array(repeating: 0, count: Int(delay) + 1)
        hi = delay
    }

    mutating func append(_ tick: Int64, _ v: UInt16) {
        precondition(tick == hi + 1, "내 입력은 걸음 순서대로만 정한다")
        values.append(v)
        hi = tick
    }

    package func value(_ tick: Int64) -> UInt16 { tick >= 1 && tick <= hi ? values[Int(tick)] : 0 }
}

/// 상대 입력 한 갈래.
package struct LockstepRemoteStream: Equatable, Sendable {
    package let delay: Int64
    /// true = 누르고 있기(예측 '마지막 값'), false = 새 누름(예측 0).
    package let holdsLast: Bool
    /// −1 = 아직 모름(값은 0…8191 — Int16 안).
    private var values: [Int16]
    /// 1 부터 빈틈없이 아는 끝.
    package private(set) var contig: Int64
    /// 아는 가장 큰 걸음.
    package private(set) var maxKnown: Int64

    init(delay: Int64, holdsLast: Bool) {
        self.delay = delay
        self.holdsLast = holdsLast
        values = [-1] + Array(repeating: 0, count: Int(delay))
        contig = delay
        maxKnown = delay
    }

    package func known(_ t: Int64) -> UInt16? {
        guard t >= 1 && t < Int64(values.count) else { return nil }
        let v = values[Int(t)]
        return v < 0 ? nil : UInt16(v)
    }

    /// 예측: 누르고 있기는 k 앞에서 아는 가장 늦은 값, 새 누름은 0(모의 `Stream.predict`).
    package func predict(_ k: Int64) -> UInt16 {
        guard holdsLast else { return 0 }
        var t = min(maxKnown, k - 1)
        while t > 0 && values[Int(t)] < 0 { t -= 1 }
        return t > 0 ? UInt16(values[Int(t)]) : 0
    }

    package func value(_ k: Int64) -> UInt16 { known(k) ?? predict(k) }

    /// 들고 있는 칸 수(메모리 시험용).
    package var slotCount: Int { values.count }

    /// 처음 아는 값이면 적고 true.
    mutating func store(_ t: Int64, _ v: UInt16) -> Bool {
        guard t >= 1 else { return false }
        if t >= Int64(values.count) {
            values += Array(repeating: -1, count: Int(t) - values.count + 1)
        }
        guard values[Int(t)] < 0 else { return false }
        values[Int(t)] = Int16(min(v, LockstepWire.wideHeldMax))
        if t > maxKnown { maxKnown = t }
        while contig + 1 < Int64(values.count) && values[Int(contig + 1)] >= 0 { contig += 1 }
        return true
    }
}

// MARK: - 세션

/// 한 기기의 되감기 세션(순수 값). 소켓 · 타이머 · 화면은 바깥이 쥐고, 이 값에 `frame(now:inbox:local:)` 을 부른다.
package struct LockstepSession<Engine: LockstepEngine>: Sendable {
    package let config: LockstepConfig
    /// 내 엔진 자리(0 L · 1 R).
    package let side: Int
    package var peerSide: Int { 1 - side }

    /// 예측 상태(걸음 `tick` 까지 계산 — 그리기는 이것).
    package private(set) var engine: Engine
    /// 지금 걸음.
    package private(set) var tick: Int64 = 0
    /// 확정 걸음 = min(상대 입력 이어진 끝, 지금 걸음).
    package private(set) var confirmedTick: Int64 = 0

    package private(set) var localHeld: LockstepLocalStream
    package private(set) var localEdge: LockstepLocalStream
    package private(set) var remoteHeld: LockstepRemoteStream
    package private(set) var remoteEdge: LockstepRemoteStream

    /// 걸음 k 뒤 상태(고리) · 그 걸음 사건 · 그 걸음 번호(검사용).
    private var ring: [Engine]
    private var ringEvents: [Engine.Events]
    private var ringTick: [Int64]
    /// 걸음 k 를 계산할 때 쓴 상대 입력(갈래 0 · 1).
    private var usedHeld: [UInt16] = [0]
    private var usedEdge: [UInt16] = [0]
    private var rollbackFrom: Int64?

    // 시간 맞추기
    private var slow: Int64 = 0
    private var lastSyncAt = -Double.infinity
    private var stallSince: Double?
    private var lastFrameAt: Double?

    // 보내기 · 받기
    private var seq: Int64 = 0
    private var sentAt: [(seq: Int64, at: Double)]
    private var nextSendAt: Double?
    package private(set) var lastPeerSeq: Int64 = -1
    private var lastPeerRecvAt: Double?
    private var peerCur: Int64 = 0
    private var peerCurAt: Double = 0
    private var peerLead: Double = 0
    /// 왕복 어림(초, 지수 평균 7/8).
    package private(set) var rtt: Double?

    // 체크포인트 · 사슬
    package private(set) var chain = BumpSoccerChain()
    package private(set) var lastCheckpoint: LockstepCheckpoint?
    private var myCheckpoints: [Int64: UInt64] = [:]
    private var peerCheckpoints: [Int64: UInt64] = [:]
    private var checkpointRepeatsLeft = 0
    /// 상대 체크포인트와 다른 첫 걸음(곧바로 `desync` 보고 → 판 멈춤 · 무효 안내).
    package private(set) var desyncTick: Int64?

    // 끝
    package private(set) var final: LockstepFinal<Engine>?

    // 그리기 매끄럽게
    package private(set) var smoothOffsets: [LockstepPoint] = []
    /// 점마다 빠른 따라붙기 중인가(L2).
    package private(set) var smoothFast: [Bool] = []

    // 자리 비움 어림(판정은 서버 — 화면 N 어림용)
    private var linkUp = true
    private var linkDownSince: Double?
    /// 상대 침묵을 재기 시작한 때(상대 새 장 · 내 얼음이 풀린 때 · 내 연결이 돌아온 때) — 내 탓인 틈은 상대 자리 비움으로 안 센다.
    /// nil 이면 판 시작(0)부터 잰다(서버 `greatest(last_seen_at, start_at)` 꼴 — 처음부터 안 온 상대도 줄어드는 N 을 본다).
    private var peerQuietSince: Double?
    /// 닫힌 내 틈들을 서버 식으로 접은 합.
    private var awayMe: Double = 0
    /// 아직 접지 않은 내 마지막 틈 [시작, 끝] — 연결 끊김과 앱 얼음이 겹친 틈은 하나로 합쳐 한 번만 센다(부르는 순서와 무관).
    private var meGap: (from: Double, to: Double)?
    private var awayPeer: Double = 0
    private var lastResume: Double?

    // 늦음(갈래 0, 걸음): 칸 = 늦음 + lateOffset
    private static var lateOffset: Int { 256 }
    private var lateCounts = Array(repeating: 0, count: 1_280)
    private var lateTotal = 0

    package private(set) var stats = LockstepStats()

    /// - Parameters:
    ///   - engine: 시작 상태(걸음 0). 두 기기가 같은 값으로 만든다(판 행 규칙 · seed).
    ///   - side: 내 엔진 자리(서버 `left_user` → 0 L · 1 R).
    package init(engine: Engine, side: Int, config: LockstepConfig = .standard) {
        precondition(side == 0 || side == 1, "자리는 0 · 1")
        self.config = config
        self.side = side
        self.engine = engine
        localHeld = LockstepLocalStream(delay: config.inputDelay)
        localEdge = LockstepLocalStream(delay: config.edgeDelay)
        remoteHeld = LockstepRemoteStream(delay: config.inputDelay, holdsLast: true)
        remoteEdge = LockstepRemoteStream(delay: config.edgeDelay, holdsLast: false)
        let n = config.ringSize
        ring = Array(repeating: engine, count: n)
        ringEvents = Array(repeating: Engine.Events(), count: n)
        ringTick = Array(repeating: -1, count: n)
        ringTick[0] = 0
        sentAt = Array(repeating: (-1, 0), count: 256)
    }

    // MARK: 읽기

    /// 확정 상태(걸음 `confirmedTick` 뒤).
    package var confirmedState: Engine { state(after: confirmedTick) }

    /// 판 끝이 확정됐고 상대도 내 입력을 끝 걸음까지 받았다 — 장 보내기를 멈춰도 된다.
    package var isPeerCaughtUp: Bool {
        guard let final else { return false }
        return min(localHeld.peerAck, localEdge.peerAck) >= final.endTick
    }

    /// 상대 입력의 이어진 끝(두 갈래 중 작은 쪽).
    package var remoteContig: Int64 { min(remoteHeld.contig, remoteEdge.contig) }

    /// 들고 있는 칸 수 합(입력 네 갈래 · 쓴 입력 · 상태 고리 · 체크포인트). 판 길이에 비례하고, 멈춰 있는 동안(오래 끊김)은 늘지 않는다.
    package var retainedSlots: Int {
        localHeld.values.count + localEdge.values.count + remoteHeld.slotCount + remoteEdge.slotCount + usedHeld.count + usedEdge.count
            + ring.count + myCheckpoints.count + peerCheckpoints.count
    }

    /// 다가오는 새 누름(준비 동작 그림): 내 것은 정해 둔 미래 걸음, 상대 것은 받아 둔 미래 걸음. (걸음, 값) 오름차순.
    package func upcomingEdges(seat: Int) -> [(tick: Int64, value: UInt16)] {
        var out: [(Int64, UInt16)] = []
        if seat == side {
            guard localEdge.hi > tick else { return [] }
            for t in (tick + 1)...localEdge.hi where localEdge.value(t) != 0 { out.append((t, localEdge.value(t))) }
        } else {
            guard remoteEdge.maxKnown > tick else { return [] }
            for t in (tick + 1)...remoteEdge.maxKnown { if let v = remoteEdge.known(t), v != 0 { out.append((t, v)) } }
        }
        return out
    }

    /// 기다림 표시 단계.
    package func waitLevel(now: Double) -> LockstepWaitLevel {
        guard final == nil, let since = stallSince else { return .none }
        let d = now - since
        if d >= LockstepWaitLevel.curtainSeconds { return .curtain }
        if d >= LockstepWaitLevel.hintSeconds { return .hint }
        return .none
    }

    /// 가림막(1.5초 넘는 기다림)이 풀린 시각 — 1초 동안 '다시 시작' 표시.
    package var lastResumeAt: Double? { lastResume }

    /// 자리 비움 어림(초). 판정은 서버가 하트비트 도착 간격으로 한다 — 이 값은 화면 N 어림이고, **틈마다 서버 식**
    /// (`LockstepWaitLevel.serverAway` — 4초 넘는 틈만 (틈 − 3초))으로 센다(L3). 판 시작(0) 앞은 세지 않는다.
    /// 나의 틈: 내 연결이 끊긴 동안 ∪ 1.5초 넘게 프레임이 안 돈 틈(앱 얼음) — 겹친 틈은 하나로. 상대의 틈: 내 연결이 살아 있는데
    /// 상대 장이 안 온 동안(내가 얼었거나 내 연결이 끊겼던 틈은 빼고 — 그 뒤부터 다시 잰다. 한 장도 안 왔으면 판 시작부터).
    package func awaySeconds(seat: Int, now: Double) -> Double {
        if seat == side {
            var t = awayMe
            var open = meGap
            if let s = linkDownSince {
                let a = max(s, 0)
                if var g = open, a <= g.to {
                    g.from = min(g.from, a)
                    g.to = max(g.to, now)
                    open = g
                } else {
                    if let g = open { t += LockstepWaitLevel.serverAway(gap: g.to - g.from) }
                    open = now > a ? (a, now) : nil
                }
            }
            if let g = open { t += LockstepWaitLevel.serverAway(gap: g.to - g.from) }
            return t
        }
        var t = awayPeer
        if linkUp, final == nil { t += LockstepWaitLevel.serverAway(gap: now - peerQuietBase) }
        return t
    }

    /// 상대 침묵을 재는 기준 시각(판 시작 앞이면 0).
    private var peerQuietBase: Double { max(peerQuietSince ?? 0, 0) }

    /// `until` 까지의 상대 침묵을 서버 식으로 상대 몫에 접어 넣고 거기서 다시 잰다 — 상대 새 장 · 내 연결 끊김 · 내 얼음 직전에 부른다.
    private mutating func foldPeerQuiet(until t: Double) {
        if linkUp, final == nil { awayPeer += LockstepWaitLevel.serverAway(gap: t - peerQuietBase) }
        peerQuietSince = max(peerQuietSince ?? t, t)
    }

    /// 내 틈 [a, b] 를 더한다(판 시작 앞은 빼고). 아직 접지 않은 틈과 겹치면 합치고, 아니면 그 틈을 서버 식으로 접은 뒤 새로 연다.
    private mutating func addAwayMe(from a: Double, to b: Double) {
        let s = max(a, 0)
        guard b > s else { return }
        if var g = meGap, s <= g.to {
            g.from = min(g.from, s)
            g.to = max(g.to, b)
            meGap = g
            return
        }
        if let g = meGap { awayMe += LockstepWaitLevel.serverAway(gap: g.to - g.from) }
        meGap = (s, b)
    }

    /// 상대 입력이 마지막으로 온 뒤 지난 초(아직 한 번도 안 왔으면 nil).
    package func peerSilence(now: Double) -> Double? { lastPeerRecvAt.map { now - $0 } }

    /// 내 연결(판 채널) 상태를 알린다 — 끊긴 동안은 내 자리 비움으로 어림한다.
    package mutating func setLink(up: Bool, at now: Double) {
        if up == linkUp { return }
        if up {
            linkUp = true
            if let s = linkDownSince { addAwayMe(from: s, to: now) }
            linkDownSince = nil
            peerQuietSince = now   // 내 연결이 끊겼던 동안은 상대 침묵이 아니다
        } else {
            foldPeerQuiet(until: now)   // 끊기기 전까지의 상대 침묵은 상대 몫으로 남긴다(아직 linkUp 일 때)
            linkUp = false
            linkDownSince = now
        }
    }

    /// 지금까지의 사슬(하트비트 `p_chk_tick` · `p_chain`).
    package var chainSoFar: (tick: Int64, chain: UInt64)? {
        lastCheckpoint.map { ($0.tick, chain.value) }
    }

    /// 상대 입력 늦음 백분위(걸음). 표본이 없으면 nil.
    package func latePercentile(_ p: Int) -> Int64? {
        guard lateTotal > 0 else { return nil }
        let need = (lateTotal * p + 99) / 100
        var acc = 0
        for (i, c) in lateCounts.enumerated() {
            acc += c
            if acc >= max(1, need) { return Int64(i - Self.lateOffset) }
        }
        return Int64(lateCounts.count - 1 - Self.lateOffset)
    }

    // MARK: 받기

    /// 상대 장 하나를 받는다(되감기는 다음 `frame` 에서). 내 자리에서 온 장 · 판이 다른 장은 무시.
    package mutating func receive(_ f: LockstepWireFrame, now: Double) {
        guard f.side == Int64(peerSide), f.acks.count == 2 else {
            stats.foreignFrames += 1
            return
        }
        guard f.wireVersion == config.wireVersion else {   // 다른 게임 · 다른 판 장(토픽이 갈라 두지만 한 번 더)
            stats.foreignFrames += 1
            return
        }
        stats.framesReceived += 1
        if f.seq > lastPeerSeq {
            foldPeerQuiet(until: now)   // 지금까지의 상대 침묵을 접고 여기서 다시 잰다
            lastPeerSeq = f.seq
            lastPeerRecvAt = now
            peerCur = f.cur
            peerCurAt = now
            let w = Double(config.rollbackMax)
            peerLead = min(max(Double(f.lead10) / 10, -w), w)   // 거짓 '뒤처짐' 보고로 내 판을 늦추지 못하게 ±W
        }
        if f.echo >= 0 {
            let slot = sentAt[Int(f.echo % Int64(sentAt.count))]
            if slot.seq == f.echo {
                let sample = max(0, now - slot.at - Double(f.holdMs) / 1_000)
                rtt = rtt.map { $0 * 0.875 + sample * 0.125 } ?? sample
            }
        }
        localHeld.peerAck = max(localHeld.peerAck, min(f.acks[0], localHeld.hi))
        localEdge.peerAck = max(localEdge.peerAck, min(f.acks[1], localEdge.hi))
        apply(f.held, stream: 0)
        apply(f.edge, stream: 1)
        if let k = f.checkpoint {
            if peerCheckpoints[k.tick] == nil {
                peerCheckpoints[k.tick] = k.fingerprint
                if let mine = myCheckpoints[k.tick], mine != k.fingerprint, desyncTick == nil {
                    desyncTick = k.tick
                    stats.desyncs += 1
                }
            }
        }
    }

    private mutating func apply(_ run: LockstepWireRun, stream: Int) {
        for (j, raw) in run.values.enumerated() {
            let t = run.start + Int64(j)
            let v = min(raw, stream == 0 ? config.heldMax : config.edgeMax)
            let isKnown = stream == 0 ? remoteHeld.known(t) != nil : remoteEdge.known(t) != nil
            if t < 1 || isKnown { continue }
            if t > tick + config.remoteHorizonTicks {
                stats.beyondHorizon += 1
                continue
            }
            if config.faults.dropLateBeyond > 0 && t < tick - config.faults.dropLateBeyond {
                // 음성 대조: 늦은 입력을 버리고 쓴 예측을 참으로 친다(모의 late_drop).
                stats.droppedLate += 1
                let used = t <= tick ? (stream == 0 ? usedHeld[Int(t)] : usedEdge[Int(t)]) : nil
                let fake = used ?? (stream == 0 ? remoteHeld.predict(t) : remoteEdge.predict(t))
                if stream == 0 { _ = remoteHeld.store(t, fake) } else { _ = remoteEdge.store(t, fake) }
                continue
            }
            if stream == 0 {
                _ = remoteHeld.store(t, v)
                let late = Int(max(min(tick - t, Int64(lateCounts.count - 1 - Self.lateOffset)), Int64(-Self.lateOffset)))
                lateCounts[late + Self.lateOffset] += 1
                lateTotal += 1
            } else {
                _ = remoteEdge.store(t, v)
            }
            if t <= tick && !config.faults.disableRollback {
                let used = stream == 0 ? usedHeld[Int(t)] : usedEdge[Int(t)]
                if used != v { rollbackFrom = min(rollbackFrom ?? t, t) }
            }
        }
    }

    // MARK: 한 프레임

    /// 화면 프레임마다 한 번. 받은 장 → 되감기 → 시간 맞추기 · 앞으로 → 확정(사건 · 체크포인트 · 끝) → 보내기.
    /// - Parameters:
    ///   - now: 판 시작부터 지난 초(이 기기 시계).
    ///   - inbox: 지난 프레임 뒤 받은 상대 장.
    ///   - local: 앞으로 가는 걸음마다 불린다(걸음 k, k 직전 예측 상태) → 그 순간 내 입력. 결과는 갈래 0 → k + D, 갈래 1 → k + De 에
    ///     실린다. 새 누름은 **한 번만** 돌려주고 지운다(`BumpSoccerInputLatch.next()` 꼴) — 걸음이 0개인 프레임에는 불리지 않는다.
    @discardableResult
    package mutating func frame(now: Double, inbox: [LockstepWireFrame] = [],
                                local: (Int64, Engine) -> LockstepTickInput) -> LockstepFrameOutput<Engine.Events> {
        var out = LockstepFrameOutput<Engine.Events>(predicted: Engine.Events())
        stats.frames += 1
        if let last = lastFrameAt {
            let dt = now - last
            if dt > LockstepWaitLevel.curtainSeconds {
                addAwayMe(from: last, to: now)   // 앱이 얼었던 틈(연결 끊김과 겹친 몫은 한 번만 — setLink 를 먼저 불러도 같다)
                foldPeerQuiet(until: last)       // 얼기 전까지의 상대 침묵은 상대 몫
                peerQuietSince = now             // 내가 얼었던 동안은 상대 침묵이 아니다
            }
            if dt > 0 { decaySmoothing(dt: dt) }
        }
        lastFrameAt = now
        for f in inbox { receive(f, now: now) }

        // 1) 되감기 — 끝이 확정된 뒤에는 상태가 더 안 바뀐다.
        if let k0 = rollbackFrom {
            rollbackFrom = nil
            if final == nil && k0 <= tick {
                out.rollbackDepth = rollback(from: k0)
            }
        }

        // 2) 시간 맞추기 · 앞으로
        if final == nil {
            advance(now: now, local: local, out: &out)
        }

        // 3) 확정
        confirm(into: &out)

        // 4) 그리기 어긋남이 너무 크면 빠르게 따라붙기(L2 — 바로 옮기지 않음. 다음 프레임부터 `smoothFastKeepPer60Hz`)
        let snap = config.smoothSnapPoints
        for i in smoothOffsets.indices where (smoothOffsets[i].x * smoothOffsets[i].x + smoothOffsets[i].y * smoothOffsets[i].y) > snap * snap {
            smoothFast[i] = true
        }

        // 5) 보내기(시간 기준)
        if shouldSend(now: now) {
            out.outgoing = makeFrame(now: now)
        }
        return out
    }

    private func state(after k: Int64) -> Engine {
        let i = Int(k % Int64(ring.count))
        precondition(ringTick[i] == k, "되감기 고리에 걸음 \(k) 상태가 없다(W 밖)")
        return ring[i]
    }

    private mutating func rollback(from k0: Int64) -> Int64 {
        let pre = engine.lockstepSmoothedPoints(mySide: side)
        engine = state(after: k0 - 1)
        for k in k0...tick { _ = stepTick(k) }
        let depth = tick - k0 + 1
        stats.rollbacks += 1
        stats.rollbackTicks += depth
        stats.maxRollbackDepth = max(stats.maxRollbackDepth, depth)
        let di = Int(depth)
        if di >= stats.rollbackDepthCounts.count {
            stats.rollbackDepthCounts += Array(repeating: 0, count: di - stats.rollbackDepthCounts.count + 1)
        }
        stats.rollbackDepthCounts[di] += 1
        let post = engine.lockstepSmoothedPoints(mySide: side)
        if smoothOffsets.count != post.count {
            smoothOffsets = Array(repeating: .zero, count: post.count)
            smoothFast = Array(repeating: false, count: post.count)
        }
        for i in 0..<min(pre.count, post.count) {
            smoothOffsets[i].x += pre[i].x - post[i].x
            smoothOffsets[i].y += pre[i].y - post[i].y
        }
        if let a = pre.first, let b = post.first {
            let d = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
            stats.maxPop = max(stats.maxPop, d)
            if d > 8 { stats.popsOver8 += 1 }
        }
        return depth
    }

    private mutating func decaySmoothing(dt: Double) {
        guard !smoothOffsets.isEmpty else { return }
        let keep = pow(config.smoothKeepPer60Hz, dt * 60)
        let fastKeep = pow(config.smoothFastKeepPer60Hz, dt * 60)
        let until = config.smoothFastUntilPoints
        for i in smoothOffsets.indices {
            let k = smoothFast[i] ? fastKeep : keep
            smoothOffsets[i].x *= k
            smoothOffsets[i].y *= k
            if smoothFast[i] && smoothOffsets[i].x * smoothOffsets[i].x + smoothOffsets[i].y * smoothOffsets[i].y < until * until {
                smoothFast[i] = false
            }
        }
    }

    /// 걸음 k 하나(쓴 상대 입력을 적고, 상태 · 사건을 고리에).
    private mutating func stepTick(_ k: Int64) -> Engine.Events {
        let rh = remoteHeld.value(k)
        let re = remoteEdge.value(k)
        let ki = Int(k)
        if ki < usedHeld.count {
            usedHeld[ki] = rh
            usedEdge[ki] = re
        } else {
            precondition(ki == usedHeld.count, "걸음은 하나씩")
            usedHeld.append(rh)
            usedEdge.append(re)
        }
        var mine = LockstepTickInput(held: localHeld.value(k), edge: localEdge.value(k))
        if config.faults.flipLocalEvery > 0 && side == 0 && k % config.faults.flipLocalEvery == 0 {
            mine.held ^= 1   // 음성 대조: 보낸 것과 다른 값으로 내 판을 굴림
        }
        let theirs = LockstepTickInput(held: rh, edge: re)
        let ev = side == 0 ? engine.lockstepStep(left: mine, right: theirs) : engine.lockstepStep(left: theirs, right: mine)
        let i = Int(k % Int64(ring.count))
        ring[i] = engine
        ringEvents[i] = ev
        ringTick[i] = k
        return ev
    }

    private mutating func advance(now: Double, local: (Int64, Engine) -> LockstepTickInput, out: inout LockstepFrameOutput<Engine.Events>) {
        let hz = Double(config.tickHz)
        var target = Int64((now * hz).rounded(.down)) - slow
        if let rtt, now - lastSyncAt > config.syncIntervalSeconds {
            let estPeer = Double(peerCur) + (now - peerCurAt + rtt / 2) * hz
            let myLead = Double(tick) - estPeer
            let diff = (myLead - peerLead) / 2
            if diff >= 1 {
                let n = min(Int64(diff), config.syncMaxSlowPerStep)
                slow += n
                target -= n
                lastSyncAt = now
            }
        }
        if target - tick > config.resyncGapTicks {   // 얼음 · 오래 기다림 뒤: 시간 기준을 다시 잡음(따라잡기 폭주 금지)
            slow += target - tick - 2
            target = tick + 2
        }
        var stalled = false
        while tick < target && out.advanced < config.maxTicksPerFrame {
            let k = tick + 1
            if k - remoteContig > config.rollbackMax {
                stalled = true
                break
            }
            let inp = local(k, engine)
            localHeld.append(k + config.inputDelay, min(inp.held, config.heldMax))
            localEdge.append(k + config.edgeDelay, min(inp.edge, config.edgeMax))
            out.predicted.formUnion(stepTick(k))
            tick = k
            out.advanced += 1
        }
        stats.forwardTicks += out.advanced
        out.stalled = stalled
        if stalled {
            stats.stallFrames += 1
            if stallSince == nil { stallSince = now }
            if let s = stallSince, now - s >= config.stallDilateSeconds {
                slow += max(0, target - tick)   // 오래 막히면 시계도 멈춘다(풀린 뒤 혼자 앞서 달려 다시 막히는 것을 막음)
            }
        } else if out.advanced > 0, let s = stallSince {
            // 멈춤은 **한 걸음이라도 실제로 나아간 프레임**에서만 풀린다. 이번 프레임에 할 걸음이 없었으면(120Hz 타이머 · 144Hz 화면 ·
            // 프레임 시각 흔들림, 또는 시간 맞추기가 걸음을 늦춘 프레임) 멈춤을 그대로 둔다 — 풀어 버리면 0.25초 시계 멈춤 ·
            // 0.3초 표시 · 1.5초 가림막이 몇 프레임마다 처음부터 다시 잰다(모의 netsim 은 60Hz 라 이 틈을 못 봤다).
            let d = now - s
            stats.longestStallSeconds = max(stats.longestStallSeconds, d)
            if d >= LockstepWaitLevel.curtainSeconds { lastResume = now }
            stallSince = nil
        }
    }

    private mutating func confirm(into out: inout LockstepFrameOutput<Engine.Events>) {
        guard final == nil else { return }   // 끝이 확정되면 확정 걸음은 끝 걸음에 선다
        let newConf = min(remoteContig, tick)
        guard newConf > confirmedTick else { return }
        var k = confirmedTick + 1
        while k <= newConf {
            let st = state(after: k)
            let ev = ringEvents[Int(k % Int64(ring.count))]
            if !ev.isEmpty { out.confirmed.append((k, ev)) }
            if k % config.checkpointEvery == 0 && (st.lockstepEndTick.map { k <= $0 } ?? true) {
                let fp = st.lockstepFingerprint()
                chain.add(fp)
                lastCheckpoint = LockstepCheckpoint(tick: k, fingerprint: fp)
                myCheckpoints[k] = fp
                checkpointRepeatsLeft = config.checkpointRepeats
                if let theirs = peerCheckpoints[k], theirs != fp, desyncTick == nil {
                    desyncTick = k
                    stats.desyncs += 1
                }
            }
            if final == nil, let end = st.lockstepEndTick, end <= k {
                final = LockstepFinal(endTick: end, fingerprint: st.lockstepFingerprint(), chain: chain.value,
                                      checkpointCount: chain.count, state: st, lateP50: latePercentile(50), lateP95: latePercentile(95),
                                      rttMs: rtt.map { Int64(($0 * 1_000).rounded()) })
                confirmedTick = k
                return
            }
            k += 1
        }
        confirmedTick = newConf
    }

    // MARK: 보내기

    private mutating func shouldSend(now: Double) -> Bool {
        let period = 1 / Double(config.sendHz)
        guard let next = nextSendAt else {
            nextSendAt = now + period
            return true
        }
        guard now >= next - 0.0005 else { return false }   // 프레임 시각 흔들림 여유 0.5ms(30Hz 가 20Hz 로 떨어지지 않게)
        var n = next + period
        if n <= now { n = now + period }   // 얼음 뒤: 밀린 몫을 몰아 보내지 않는다
        nextSendAt = n
        return true
    }

    private func run(_ s: LockstepLocalStream, ack: Int64) -> (LockstepWireRun, Bool) {
        let start = max(ack + 1, 1)
        var hi = s.hi
        var overflow = false
        if hi - start + 1 > Int64(config.maxValuesPerRun) {
            hi = start + Int64(config.maxValuesPerRun) - 1   // 오래된 것부터
            overflow = true
        }
        let values: [UInt16] = start <= hi ? (start...hi).map { s.value($0) } : []
        return (LockstepWireRun(start: start, values: values), overflow)
    }

    /// 내 앞섬(걸음): 지금 걸음 − 어림한 상대 걸음. 왕복을 모르면 0.
    package func myLead(now: Double) -> Double {
        guard let rtt else { return 0 }
        return Double(tick) - (Double(peerCur) + (now - peerCurAt + rtt / 2) * Double(config.tickHz))
    }

    private mutating func makeFrame(now: Double) -> LockstepWireFrame {
        let (held, o0) = run(localHeld, ack: localHeld.peerAck)
        let (edge, o1) = run(localEdge, ack: localEdge.peerAck)
        if o0 || o1 { stats.overflowFrames += 1 }
        seq += 1
        sentAt[Int(seq % Int64(sentAt.count))] = (seq, now)
        let lead10 = Int64(min(max((myLead(now: now) * 10).rounded(), -10_000), 10_000))
        let hold = lastPeerRecvAt.map { Int64(min(max((now - $0) * 1_000, 0), 600_000).rounded()) } ?? 0
        var cp: LockstepCheckpoint?
        if checkpointRepeatsLeft > 0, let last = lastCheckpoint {
            cp = last
            checkpointRepeatsLeft -= 1
        }
        stats.framesSent += 1
        return LockstepWireFrame(side: Int64(side), seq: seq, cur: tick, lead10: lead10, echo: lastPeerSeq,
                                 holdMs: lastPeerSeq >= 0 ? hold : 0, acks: [remoteHeld.contig, remoteEdge.contig],
                                 held: held, edge: edge, checkpoint: cp, wireVersion: config.wireVersion)
    }
}
