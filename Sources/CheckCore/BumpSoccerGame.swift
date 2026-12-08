// MARK: - 아잉 박치기 축구 — 정수 엔진(CheckCore, 맥 · 아이폰 공용 · 안드로이드 Kotlin 의 원본)
//
// 설계서 `.claude/minigames-1206/soccer/v2/SPEC-v0.2.md` §5(위에 `SPEC-v0.1.md` §5 수치) 그대로다.
// 수치 원형은 `soccer/v2/net/proto_engine.py`(md5 d783381f…). 원형과 바뀐 것은 판 0.2 의 셋:
//   ① 시작 연출 `introTicks`(1:1 60 · 연습 150 — 원형은 0)
//   ② 골 뒤 자리 되돌림을 골 연출(90걸음) **끝나는 걸음**에 한다(원형은 골 걸음에 바로 — 그러면 '골!' 동안 공이 골대 안에 안 보인다)
//   ③ `goldenReset`: 60초 동점이면 '연장!' 90 + 다시 놓기 48 뒤 가운데 킥오프로 연장을 연다(원형은 공을 그대로 둔 채 넘어감)
// 과 12-07 결정(엔진 판 1 — 출시 전이라 번호는 그대로)의 넷이다:
//   E1 크로스바 위로 넘어간 공은 골이 아니다(공 중심 y < 크로스바 가운데 73pt 일 때만 골 — 설계서 v0.1 §11). 짝: 바 윗면 기울기
//      `barSlope`(윗면에 닿은 걸음마다 경기장 쪽으로 4u — 없으면 공이 바 위에 멈춰 판 끝까지 못 꺼낸다)
//   E2 같은 걸음 두 차기 · 몸싸움 · 공이 두 몸에 다 닿은 걸음은 **자리 순서와 무관하게** 같은 걸음 앞 상태에서 둘 다 판정하고 합친다
//      (원형은 왼쪽 먼저 — 사람 1:1 거울 판이 갈렸다). 두 자리가 함께 공에 닿으면 마지막 손 없음(−1) · 닿음 번호 +1.
//   E4 몸이 골라인 안으로 2pt(`goalMouthReach`) 들어간다 — 골라인 앞에 멈춘 공을 막는 쪽이 건드릴 수 있게
//   (+ E3 연습 컴퓨터 다듬기는 `BumpSoccerAI.swift`)
// 비트 대조 기준은 원형을 고치지 않고 import 해 위 규칙만 얹은 파이썬 참조 `scratch-core-fix-*/py/ref03.py` 다.
// 규칙 값을 `.prototypeParity`(0 · 끔 — 원형 시간)로 주면 골 연출 걸음 밖의 모든 걸음이 그 참조의 원형 시간 판과 비트까지 같다.
//   단 컴퓨터 판의 `hist`(늦게 보기 64칸)만 예외다: 골 연출 동안 적힌 칸이 원형(되돌린 자리)과 달라, 연출이 끝난 뒤 64걸음
//   안의 지문(hist 포함)은 원형과 다르다. 그 칸은 다시 살아난 뒤(늦음 ≤ 40 < 다시 놓기 48) 컴퓨터가 읽지 않아 판단 · 물리는 같다.
//
// ── 세 기기 같음의 뿌리 ─────────────────────────────────────────────────────────────────────
// · 1pt = 256u, y 위로 +, 바닥 y = 0. 걸음 = 1/120초. 모든 값은 `Int64`. 부동소수 · 초월함수 · 벽시계 없음.
// · 나눗셈은 `/`(0 쪽 자르기 — Swift · Kotlin 같음) 하나뿐이고 곱 · 나눗셈 순서를 원형 글자 그대로 둔다(`a * b / c`).
//   음수에 `>>` · `%` 를 쓰지 않는다(쓸 곳은 `floorMod` 로). 제곱근은 비트 방식 `isqrt` 만.
// · 물리 곱은 `*` 라 넘치면 시험 프로세스가 그 자리에서 죽는다(넘침 여유는 시험이 잰다). 지문만 감기 산술(`&*`).
// · 처리 순서(몸 → 몸끼리 → 공 → 차기 → 공-몸 → 골 → 시계)가 곧 결정성이다. 바꾸면 골든이 바로 갈린다.
//   차기 · 공-몸은 두 자리를 같은 앞 상태에서 판정해 합친다(E2) — 1:1 에는 '왼쪽 먼저'가 없다(거울 판 = 비트 거울).
//   왼쪽 먼저는 컴퓨터 판단(난수를 L 이 먼저 씀)에만 남는다.
// · 엔진은 '나'를 모른다 — 늘 자리(L/R) 기준. 화면 뒤집기 · 입력 뒤집기는 `BumpSoccerSeat` 한 겹에서만.
//
// ── Kotlin 으로 옮기는 사람에게 ────────────────────────────────────────────────────────────
// · 상태 칸 · 지문 순서는 `BumpSoccerGame.stateFields`(골든 `bump-soccer/state-fields`) 한 표가 정본이다. 손으로 다시 적지 않는다.
// · 이 파일과 짝 파일(`BumpSoccerAI.swift` · `BumpSoccerStateFields.swift`)에는 초월함수 이름을 쓰지 않는다
//   (안드로이드 `minigame` 자물쇠가 이름 자체를 막는다).

/// 정수 수 연산 · 상수. 이름은 원형(`proto_engine.py`)의 대문자 상수를 낙타 꼴로 옮겼다.
package enum BumpSoccerConst {
    /// 1pt = 256u.
    package static let unit: Int64 = 256
    @inline(__always) package static func pt(_ v: Int64) -> Int64 { v * unit }

    // MARK: 경기장(u)
    package static let fieldW: Int64 = 292 * 256
    package static let ceiling: Int64 = 236 * 256
    package static let goalDepth: Int64 = 24 * 256
    package static let barMid: Int64 = 73 * 256
    package static let barR: Int64 = 3 * 256
    /// 크로스바 윗면 기울기(u/걸음): 윗면에 닿은 걸음마다 공 vx 를 경기장 쪽으로 이만큼(E1 짝 — 바 위에 멈추지 않게).
    package static let barSlope: Int64 = 4
    /// 몸(아잉) 맞음 원 반지름.
    package static let bodyR: Int64 = 18 * 256
    /// 공 반지름.
    package static let ballR: Int64 = 8 * 256
    /// 몸이 골라인 안으로 들어갈 수 있는 깊이(2pt, 판 1 — 12-07 결정 E4). 원형은 0(몸 x 42pt)이라 땅에 선 공이
    /// x 16pt 초과 ~ 18pt(골라인 앞 0 ~ 2pt)에 멈추면 골도 아니고 막는 쪽 몸도 못 닿았다(닿는 공 x > 몸 x − 24pt).
    /// 몸 x 하한 40pt 면 닿는 공 x > 16pt = 골이 아닌 공 전부(1u 까지 — 시험 `defenderReachesEveryBallShortOfTheLine`).
    package static let goalMouthReach: Int64 = 2 * 256
    /// 몸이 갈 수 있는 x(40 ~ 252pt).
    package static let xMin: Int64 = goalDepth + bodyR - goalMouthReach
    package static let xMax: Int64 = fieldW - goalDepth - bodyR + goalMouthReach

    // MARK: 몸
    package static let move: Int64 = 360
    package static let accel: Int64 = 60
    package static let jumpV: Int64 = 936
    package static let bodyGravity: Int64 = 27
    /// 점프 누름을 기억하는 걸음(착지 직전 누름 살리기).
    package static let jumpBuffer: Int64 = 6

    // MARK: 공
    package static let ballGravity: Int64 = 16
    package static let drag: Int64 = 1023
    package static let maxBall: Int64 = 1152
    package static let eGround: Int64 = 700
    package static let groundFriction: Int64 = 980
    package static let roll: Int64 = 1016
    package static let restVY: Int64 = 64
    package static let eWall: Int64 = 600
    package static let eCeiling: Int64 = 700
    package static let eBar: Int64 = 640
    package static let eHead: Int64 = 780
    package static let headLift: Int64 = 400

    // MARK: 차기
    package static let kickActive: Int64 = 12
    package static let kickCool: Int64 = 36
    package static let kickOffX: Int64 = 18 * 256
    package static let kickOffY: Int64 = -4 * 256
    package static let kickR: Int64 = 14 * 256
    /// 공 높이 h = 공.y − 몸.y 가 이 값보다 낮으면 띄우기, `kickMidBelow` 보다 낮으면 라이너, 아니면 내려찍기.
    package static let kickLowBelow: Int64 = -2 * 256
    package static let kickMidBelow: Int64 = 14 * 256
    package static let kickLow: (vx: Int64, vy: Int64) = (555, 853)
    package static let kickMid: (vx: Int64, vy: Int64) = (853, 469)
    package static let kickHigh: (vx: Int64, vy: Int64) = (811, -171)
    package static let knockVX: Int64 = 256
    package static let knockVY: Int64 = 300

    // MARK: 경기
    package static let goalFreeze: Int64 = 90
    package static let kickoffWait: Int64 = 48
    /// '연장!' 연출(golden_reset). 끝나는 걸음에 시작 자리 · 가운데 공으로 되돌리고 `kickoffWait`.
    package static let goldenFreeze: Int64 = 90
    package static let startXL: Int64 = 70 * 256
    package static let startXR: Int64 = 222 * 256
    package static let ball0X: Int64 = 146 * 256
    package static let ball0Y: Int64 = 190 * 256
    /// 골 뒤 공: 가운데에서 먹은 쪽으로 56pt, 높이 150pt.
    package static let concedeDX: Int64 = 56 * 256
    package static let concedeY: Int64 = 150 * 256

    /// 걸음 빈도(Hz) · 1초 사슬 체크포인트 간격(걸음).
    package static let tickHz: Int64 = 120
    package static let checkpointEvery: Int64 = 120
    /// 엔진 판 번호(서버 `bump_soccer_engine_version`). 규칙 · 수치 · 처리 순서 · 지문 순서를 바꾸면 올리고 문도 같이 올린다.
    package static let engineVersion: Int64 = 1

    // MARK: 정수 도우미

    /// 비트 방식 정수 바닥 제곱근. 0 이하는 0. 설계서 v0.1 §5.1 그대로(Kotlin 도 줄 단위로 같게).
    package static func isqrt(_ value: Int64) -> Int64 {
        if value <= 0 { return 0 }
        var x = value
        var r: Int64 = 0
        var b: Int64 = 1 << 62
        while b > x { b >>= 2 }
        while b != 0 {
            if x >= r + b {
                x -= r + b
                r = (r >> 1) + b
            } else {
                r >>= 1
            }
            b >>= 2
        }
        return r
    }

    /// 바닥 나머지(m > 0) — 원형 파이썬 `%` 와 같다. 음수 걸음 번호(연출 없는 판 첫 1초의 '늦게 본 공')에 쓴다.
    @inline(__always) package static func floorMod(_ a: Int64, _ m: Int64) -> Int64 {
        let r = a % m
        return r < 0 ? r + m : r
    }

    @inline(__always) static func clamp(_ v: Int64, _ lo: Int64, _ hi: Int64) -> Int64 { min(max(v, lo), hi) }
}

/// 걸음 하나의 입력. 좌 · 우는 누르고 있기, 점프 · 차기는 **이번 걸음 새 누름**(edge).
package struct BumpSoccerInput: Equatable, Hashable, Sendable {
    package var left: Bool
    package var right: Bool
    package var jump: Bool
    package var kick: Bool

    package init(left: Bool = false, right: Bool = false, jump: Bool = false, kick: Bool = false) {
        self.left = left
        self.right = right
        self.jump = jump
        self.kick = kick
    }

    package static let none = BumpSoccerInput()

    /// 4비트(1 왼 · 2 오 · 4 점프 · 8 차기) — 모의 `netsim.enc` · 골든 대본 · 통신 장과 같은 비트.
    package init(bits: Int) {
        self.init(left: bits & 1 != 0, right: bits & 2 != 0, jump: bits & 4 != 0, kick: bits & 8 != 0)
    }

    package var bits: Int { (left ? 1 : 0) | (right ? 2 : 0) | (jump ? 4 : 0) | (kick ? 8 : 0) }
}

/// 판 행에 굳는 규칙 값(NET §3.2 `live_ticks` · `golden_ticks` · `win_goals` · `intro_ticks` · `golden_reset`). 엔진 판 번호와 묶인다.
package struct BumpSoccerRules: Equatable, Hashable, Sendable {
    package var liveTicks: Int64
    package var goldenTicks: Int64
    package var winGoals: Int64
    package var introTicks: Int64
    package var goldenReset: Bool

    package init(liveTicks: Int64, goldenTicks: Int64, winGoals: Int64, introTicks: Int64, goldenReset: Bool) {
        precondition(liveTicks > 0 && goldenTicks > 0 && winGoals > 0 && introTicks >= 0, "박치기 축구 규칙 값이 0 이하다")
        self.liveTicks = liveTicks
        self.goldenTicks = goldenTicks
        self.winGoals = winGoals
        self.introTicks = introTicks
        self.goldenReset = goldenReset
    }

    /// 1:1 본판 — 60초 · 연장 30초 · 먼저 5골 · 시작 연출 0.5초 · 연장은 가운데 킥오프.
    package static let duel = BumpSoccerRules(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 60, goldenReset: true)
    /// 연습(컴퓨터 상대) — 규칙은 1:1 과 같고 시작 연출만 1.25초.
    package static let practice = BumpSoccerRules(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 150, goldenReset: true)
    /// 원형(`proto_engine.py`) 대조 전용 — 시작 연출 없음 · 연장은 공을 그대로 둔 채. 앱 화면에서 쓰지 않는다.
    package static let prototypeParity = BumpSoccerRules(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 0, goldenReset: false)

    /// 판 행(서버 `bump_soccer_matches`)의 규칙 값 → 규칙. 값이 없거나 엔진이 받는 범위 밖이면 nil —
    /// 서버 값 하나로 앱이 `precondition` 에 죽지 않게 한다(세션은 nil 이면 준비를 거절한다). 범위는 넉넉히:
    /// 시계 1 … 72,000걸음(10분) · 골 1 … 99 · 시작 연출 0 … 1,200걸음(10초).
    package static func matchRow(liveTicks: Int64?, goldenTicks: Int64?, winGoals: Int64?, introTicks: Int64?,
                                 goldenReset: Bool?) -> BumpSoccerRules? {
        guard let liveTicks, let goldenTicks, let winGoals, let introTicks, let goldenReset,
              (1...72_000).contains(liveTicks), (1...72_000).contains(goldenTicks), (1...99).contains(winGoals),
              (0...1_200).contains(introTicks) else { return nil }
        return BumpSoccerRules(liveTicks: liveTicks, goldenTicks: goldenTicks, winGoals: winGoals, introTicks: introTicks,
                               goldenReset: goldenReset)
    }
}

/// 단계 문. 원시값이 지문 칸 값이다(모의 netsim 의 1 · 2 와 같게 맞춤).
package enum BumpSoccerPhase: Int64, Sendable, CaseIterable {
    case live = 0
    /// 골 연출(90). 그림은 골 순간 그대로 — 엔진 값이 서 있다. 끝나는 걸음에 자리 되돌림.
    case goalFreeze = 1
    /// 자리 되돌린 뒤 대기(48). 입력 무시.
    case kickoffWait = 2
    /// 시작 연출(규칙 `introTicks`).
    case intro = 3
    /// '연장!' 연출(90, golden_reset). 끝나는 걸음에 시작 자리 · 가운데 공.
    case goldenFreeze = 4
}

/// 판 끝. 원시값이 지문 마지막 칸(끝 코드)이다.
package enum BumpSoccerWinner: Int64, Sendable {
    case left = 1
    case right = 2
    case draw = 3
}

/// 엔진이 끝낸 까닭(서버 `end_reason` 의 엔진 몫 셋).
package enum BumpSoccerFinish: String, Sendable {
    /// 먼저 `winGoals` 골.
    case goals
    /// 60초 끝 — 골이 더 많은 쪽.
    case time
    /// 연장에서 먼저 넣음 · 연장 0골 비김.
    case golden
}

/// 아잉 몸 하나(원형 `Body`). 보는 쪽은 자리로 정해진다(L +1, R −1) — 상태 칸이 아니다.
package struct BumpSoccerBody: Equatable, Hashable, Sendable {
    package var x: Int64
    package var y: Int64
    package var vx: Int64 = 0
    package var vy: Int64 = 0
    package var grounded = true
    /// 차기 판정이 남은 걸음(켜짐 12).
    package var kickT: Int64 = 0
    /// 다시 찰 수 있을 때까지 남은 걸음(36).
    package var kickCD: Int64 = 0
    /// 이번 켜짐에 이미 맞혔나(한 번 켜짐에 한 번).
    package var kickHit = false
    /// 점프 누름 기억(6).
    package var jumpBuf: Int64 = 0

    package init(x: Int64) {
        self.x = x
        self.y = BumpSoccerConst.bodyR
    }
}

package struct BumpSoccerBall: Equatable, Hashable, Sendable {
    package var x: Int64 = BumpSoccerConst.ball0X
    package var y: Int64 = BumpSoccerConst.ball0Y
    package var vx: Int64 = 0
    package var vy: Int64 = 0

    package init() {}
    package init(x: Int64, y: Int64, vx: Int64, vy: Int64) {
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
    }
}

/// 걸음 하나에 일어난 일(그림 · 효과 · 햅틱용 — 엔진 판단에는 안 쓴다). 되감기 세션은 **확정된 걸음**의 것만 그린다.
package struct BumpSoccerEvents: OptionSet, Hashable, Sendable {
    package let rawValue: UInt32
    package init(rawValue: UInt32) { self.rawValue = rawValue }

    /// 땅에서 뛰어오름(L · R).
    package static let jumpL = BumpSoccerEvents(rawValue: 1 << 0)
    package static let jumpR = BumpSoccerEvents(rawValue: 1 << 1)
    /// 차기 켜짐 시작.
    package static let kickL = BumpSoccerEvents(rawValue: 1 << 2)
    package static let kickR = BumpSoccerEvents(rawValue: 1 << 3)
    /// 차기가 공에 맞음.
    package static let kickBallL = BumpSoccerEvents(rawValue: 1 << 4)
    package static let kickBallR = BumpSoccerEvents(rawValue: 1 << 5)
    /// 차기가 상대 몸을 밀침(L 이 R 을 · R 이 L 을).
    package static let knockL = BumpSoccerEvents(rawValue: 1 << 6)
    package static let knockR = BumpSoccerEvents(rawValue: 1 << 7)
    /// 공이 몸(머리)에 닿음 = 박치기.
    package static let touchL = BumpSoccerEvents(rawValue: 1 << 8)
    package static let touchR = BumpSoccerEvents(rawValue: 1 << 9)
    /// 공이 크로스바에 맞음.
    package static let crossbar = BumpSoccerEvents(rawValue: 1 << 10)
    /// 골(L 득점 = 오른쪽 골대에 들어감 · R 득점).
    package static let goalL = BumpSoccerEvents(rawValue: 1 << 11)
    package static let goalR = BumpSoccerEvents(rawValue: 1 << 12)
    /// 이번 골이 자책골(마지막 손 = 먹은 쪽).
    package static let ownGoal = BumpSoccerEvents(rawValue: 1 << 13)
    /// 자리 되돌림(골 뒤 · 연장 시작). '나 ▼' 1초를 여기서 켠다.
    package static let kickoff = BumpSoccerEvents(rawValue: 1 << 14)
    /// 60초 동점 → 연장 시작('연장!').
    package static let goldenStart = BumpSoccerEvents(rawValue: 1 << 15)
    /// 판 끝.
    package static let ended = BumpSoccerEvents(rawValue: 1 << 16)
    /// 단계 문이 열려 공이 움직이기 시작(시작 연출 · 다시 놓기 끝).
    package static let live = BumpSoccerEvents(rawValue: 1 << 17)
    /// 몸끼리 부딪힘(몸싸움). 두 몸을 같은 양 민다(E2 — 거울 판도 비트 거울).
    package static let bump = BumpSoccerEvents(rawValue: 1 << 18)
}

/// SplitMix64(원형 `SplitMix64` · `MiniGameRandom` 과 같은 식). 컴퓨터 상대만 쓴다 — 물리에는 난수가 없다.
package struct BumpSoccerRandom: Equatable, Hashable, Sendable {
    package var state: UInt64

    package init(seed: UInt64) { state = seed }

    package mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// [0, n) — `(next() >> 34) % n`(Kotlin `ushr 34`).
    package mutating func roll(_ n: Int64) -> Int64 {
        Int64((next() >> 34) % UInt64(n))
    }
}

/// FNV-1a 64(설계서 v0.1 §7.2 상수). Int64 를 작은 끝 8바이트로 넣는다.
package struct BumpSoccerFNV: Equatable, Hashable, Sendable {
    package static let offset: UInt64 = 0xcbf2_9ce4_8422_2325
    package static let prime: UInt64 = 0x0000_0100_0000_01b3
    package private(set) var value: UInt64 = offset

    package init() {}

    package mutating func add(_ v: Int64) { add(UInt64(bitPattern: v)) }

    package mutating func add(_ v: UInt64) {
        var x = v
        for _ in 0..<8 {
            value ^= x & 0xFF
            value = value &* Self.prime
            x >>= 8
        }
    }
}

/// 1초 사슬: 120걸음마다(걸음 > 0) 확정 상태 지문을 걸음 순서로 FNV-1a 에 이어 넣는다(SPEC-v0.2 §7.2).
/// 판 끝 지문만으로는 골 뒤 자리 되돌림의 어긋남을 놓친다 — 사슬은 필수.
package struct BumpSoccerChain: Equatable, Hashable, Sendable {
    package private(set) var value: UInt64 = BumpSoccerFNV.offset
    package private(set) var count = 0

    package init() {}

    package static func isCheckpoint(tick: Int64) -> Bool {
        tick > 0 && tick % BumpSoccerConst.checkpointEvery == 0
    }

    /// 체크포인트 지문 하나를 이어 넣는다(작은 끝 8바이트 — offset 에서 시작한 FNV-1a 에 차례로 넣는 것과 같다).
    package mutating func add(_ checkpoint: UInt64) {
        var x = checkpoint
        for _ in 0..<8 {
            value ^= x & 0xFF
            value = value &* BumpSoccerFNV.prime
            x >>= 8
        }
        count += 1
    }

    /// 체크포인트 지문 목록 → 사슬 값.
    package static func of(_ checkpoints: [UInt64]) -> UInt64 {
        var c = BumpSoccerChain()
        for v in checkpoints { c.add(v) }
        return c.value
    }
}

/// 아잉 박치기 축구 한 판. **값 타입** — 되감기의 상태 복사는 대입 한 번(`let s = game` · `game = s`).
/// 1:1 = 두 자리 모두 사람. 연습 = 한쪽(또는 둘 다 — 골든 · 거울 시험)을 컴퓨터(`BumpSoccerAI`)가 채운다.
package struct BumpSoccerGame: Equatable, Sendable {
    // MARK: 판 설정(판 동안 안 바뀜 — 상태 칸 아님)
    package let rules: BumpSoccerRules
    /// 컴퓨터 단계(1…10). 0 = 사람.
    package let cpuLeft: Int64
    package let cpuRight: Int64

    // MARK: 상태(칸 이름 · 순서 · 지문은 `stateFields` 표가 정본)
    package var tickNo: Int64 = 0
    package var phase: BumpSoccerPhase
    package var phaseLeft: Int64
    package var clock: Int64 = 0
    package var golden = false
    package var goalsL: Int64 = 0
    package var goalsR: Int64 = 0
    /// 마지막으로 공에 닿은 자리(−1 없음 · 0 L · 1 R). 자책골 판정.
    package var lastTouch: Int64 = -1
    /// 닿음 번호 — 차기는 늘 +1, 몸 닿음은 마지막 손이 바뀔 때만. 컴퓨터 조준 흔들림을 새로 굴리는 신호.
    package var touchSerial: Int64 = 0
    /// 0 진행 · 1 L 승 · 2 R 승 · 3 비김(`BumpSoccerWinner` 원시값).
    package var endCode: Int64 = 0
    package var bodyL: BumpSoccerBody
    package var bodyR: BumpSoccerBody
    package var ball = BumpSoccerBall()
    // 연습(컴퓨터가 있는 판)만 쓰는 칸 — 1:1 에서는 처음 값 그대로 서 있다.
    package var rng: BumpSoccerRandom
    package var aiL: BumpSoccerAI
    package var aiR: BumpSoccerAI
    /// 컴퓨터 눈(늦게 보기)용 공 고리 64칸 × (x, y, vx, vy). 걸음 번호 % 64 자리에 적는다. 컴퓨터가 없는 판은 적지 않는다.
    package var hist: [Int64]
    // 지문에 안 들어가는 칸(그림 · 결과용 — 되감기 복사에는 들어간다). **걸음은 이 칸들을 읽지 않는다**(쓰기만) —
    // 그래서 지문 칸이 같으면 미래도 같다(시험 `extraFieldsNeverDriveTheFuture`).
    package var ownGoalsL: Int64 = 0
    package var ownGoalsR: Int64 = 0
    /// 마지막 골을 넣은 자리(−1 없음 · 0 L · 1 R). '골!' · 자책골 연출용(다시 놓는 자리는 공 x 로 정한다).
    package var lastGoalSide: Int64 = -1
    package var lastGoalOwn = false
    /// 마지막 걸음의 사건.
    package var lastEvents: BumpSoccerEvents = []

    package static let histSlots = 64

    package init(rules: BumpSoccerRules, seed: UInt64 = 0, cpuLeft: Int? = nil, cpuRight: Int? = nil) {
        if let r = cpuLeft { precondition((1...10).contains(r), "컴퓨터 단계는 1…10") }
        if let r = cpuRight { precondition((1...10).contains(r), "컴퓨터 단계는 1…10") }
        self.rules = rules
        self.cpuLeft = Int64(cpuLeft ?? 0)
        self.cpuRight = Int64(cpuRight ?? 0)
        phase = rules.introTicks > 0 ? .intro : .live
        phaseLeft = rules.introTicks
        bodyL = BumpSoccerBody(x: BumpSoccerConst.startXL)
        bodyR = BumpSoccerBody(x: BumpSoccerConst.startXR)
        rng = BumpSoccerRandom(seed: seed)
        aiL = BumpSoccerAI(rung: self.cpuLeft)
        aiR = BumpSoccerAI(rung: self.cpuRight)
        let b = BumpSoccerBall()
        var h: [Int64] = []
        h.reserveCapacity(Self.histSlots * 4)
        for _ in 0..<Self.histSlots { h += [b.x, b.y, b.vx, b.vy] }
        hist = h
    }

    /// 1:1 본판(두 자리 사람). 물리에 난수가 없어 씨앗이 없다.
    package static func duel(rules: BumpSoccerRules = .duel) -> BumpSoccerGame {
        BumpSoccerGame(rules: rules)
    }

    /// 연습: 사람 = 왼쪽, 컴퓨터 = 오른쪽(세기 → 단계 2 · 5 · 9). 씨앗은 연습 시작 때 ms(설계서 v0.1 §6.1).
    package static func practice(_ level: BumpSoccerPracticeLevel, seed: UInt64) -> BumpSoccerGame {
        BumpSoccerGame(rules: .practice, seed: seed, cpuRight: level.rung)
    }

    // MARK: 읽기

    package var hasCPU: Bool { cpuLeft != 0 || cpuRight != 0 }
    package var isOver: Bool { endCode != 0 }
    package var winner: BumpSoccerWinner? { BumpSoccerWinner(rawValue: endCode) }
    /// 끝난 걸음(끝나면 걸음이 멈추므로 `tickNo`).
    package var endTick: Int64? { isOver ? tickNo : nil }

    /// 엔진이 끝낸 까닭. 연장 중 끝 → golden(골 · 0골 비김), 아니면 먼저 `winGoals` → goals, 그 밖 → time.
    package var finish: BumpSoccerFinish? {
        guard isOver else { return nil }
        if golden { return .golden }
        if max(goalsL, goalsR) >= rules.winGoals { return .goals }
        return .time
    }

    /// 지금 시계 단계에서 남은 살아 있는 걸음(60초 판 또는 연장 30초).
    package var clockTicksLeft: Int64 {
        max(0, (golden ? rules.goldenTicks : rules.liveTicks) - clock)
    }

    /// 화면 시계(초, 올림). 0:60 → 0:00.
    package var secondsLeft: Int64 {
        (clockTicksLeft + BumpSoccerConst.tickHz - 1) / BumpSoccerConst.tickHz
    }

    /// 골 뒤 지난 걸음(골 연출 동안만 — 납작 → 뽀잉 연출용). 그 밖 nil.
    package var ticksSinceGoal: Int64? {
        phase == .goalFreeze ? BumpSoccerConst.goalFreeze - phaseLeft : nil
    }

    package func body(_ side: Int) -> BumpSoccerBody { side == 0 ? bodyL : bodyR }

    // MARK: 걸음

    /// 한 걸음(1/120초). 컴퓨터 자리의 입력은 무시하고 `decide` 로 채운다. 끝난 판에서는 아무 일도 안 한다.
    @discardableResult
    package mutating func tick(inputL: BumpSoccerInput, inputR: BumpSoccerInput) -> BumpSoccerEvents {
        if endCode != 0 { return [] }   // 끝난 판은 정말 아무것도 안 바꾼다(마지막 걸음 사건도 그대로)
        lastEvents = []
        tickNo += 1
        if hasCPU { writeHist() }
        if phase != .live {
            stepGate()
            return lastEvents
        }
        // 입력(왼쪽 먼저 — 컴퓨터 둘이면 난수를 L 이 먼저 쓴다).
        let inL = cpuLeft != 0 ? decideAI(side: 0) : inputL
        let inR = cpuRight != 0 ? decideAI(side: 1) : inputR
        stepLive(inL, inR)
        return lastEvents
    }

    private mutating func writeHist() {
        let i = Int(tickNo % Int64(Self.histSlots)) * 4
        hist[i] = ball.x
        hist[i + 1] = ball.y
        hist[i + 2] = ball.vx
        hist[i + 3] = ball.vy
    }

    /// 단계 문: 세기만 하고, 끝나는 걸음에 다음 문으로.
    private mutating func stepGate() {
        phaseLeft -= 1
        guard phaseLeft == 0 else { return }
        switch phase {
        case .intro, .kickoffWait:
            phase = .live
            lastEvents.insert(.live)
        case .goalFreeze:
            // 먹은 쪽 앞에 공(R 득점 → 왼쪽 앞 · L 득점 → 오른쪽 앞). 방향은 **지문 칸(공 x)에서** 읽는다:
            // 골 연출 동안 공은 들어간 골대 안에 서 있다(왼쪽 골 x ≤ 16pt · 오른쪽 골 x ≥ 276pt) — `lastGoalSide` 와 늘 같은 답이지만,
            // extra 칸(지문 밖)이 미래를 바꾸면 지문 · 사슬이 그 어긋남을 못 본다. extra 칸은 그림용으로만 둔다
            // (시험 `extraFieldsNeverDriveTheFuture`).
            resetKickoff(toward: ball.x < BumpSoccerConst.fieldW / 2 ? -1 : 1)
            phase = .kickoffWait
            phaseLeft = BumpSoccerConst.kickoffWait
            lastEvents.insert(.kickoff)
        case .goldenFreeze:
            resetKickoff(toward: 0)
            lastTouch = -1
            phase = .kickoffWait
            phaseLeft = BumpSoccerConst.kickoffWait
            lastEvents.insert(.kickoff)
        case .live:
            break
        }
    }

    /// 시작 자리 · 공(toward 0 = 가운데 190pt, −1 · +1 = 그쪽 56pt 앞 150pt). 몸 칸은 모두 처음 값.
    private mutating func resetKickoff(toward: Int64) {
        bodyL = BumpSoccerBody(x: BumpSoccerConst.startXL)
        bodyR = BumpSoccerBody(x: BumpSoccerConst.startXR)
        ball = BumpSoccerBall()
        if toward != 0 {
            ball.x = BumpSoccerConst.ball0X + toward * BumpSoccerConst.concedeDX
            ball.y = BumpSoccerConst.concedeY
        }
    }

    private func speedPercent(side: Int) -> Int64 {
        let rung = side == 0 ? cpuLeft : cpuRight
        return rung == 0 ? 100 : BumpSoccerAI.table[Int(rung) - 1].speedPct
    }

    private mutating func stepLive(_ inL: BumpSoccerInput, _ inR: BumpSoccerInput) {
        typealias K = BumpSoccerConst
        var a = bodyL
        var d = bodyR
        var b = ball

        // 1) 몸(왼쪽 → 오른쪽)
        let jl = Self.moveBody(&a, inL, speed: K.move * speedPercent(side: 0) / 100)
        let jr = Self.moveBody(&d, inR, speed: K.move * speedPercent(side: 1) / 100)
        if jl.jumped { lastEvents.insert(.jumpL) }
        if jl.kicked { lastEvents.insert(.kickL) }
        if jr.jumped { lastEvents.insert(.jumpR) }
        if jr.kicked { lastEvents.insert(.kickR) }

        // 2) 몸끼리
        if Self.separateBodies(&a, &d) { lastEvents.insert(.bump) }

        // 3) 공 환경
        if Self.ballEnvironment(&b) { lastEvents.insert(.crossbar) }

        // 4) 차기(두 자리 함께 — E2)
        kicks(&a, &d, ball: &b)

        // 5) 공-몸(두 자리 함께 — E2)
        ballBodies(&b, a, d)
        if b.y < K.ballR { b.y = K.ballR }
        Self.clampSpeed(&b)

        bodyL = a
        bodyR = d
        ball = b

        // 6) 골 — 공 전체가 골라인을 넘고 **크로스바 아래**(공 중심 y < 크로스바 가운데)일 때만(E1). 크로스바 위로 넘어간 공은
        //    그물 위(크로스바 윗면)에 얹히거나 튀어 돌아온다. 골대 안(x ≤ 16pt)에서 공 중심이 62 ~ 84pt 에 있을 수는 없다
        //    (크로스바 캡슐 + 공 반지름 11pt) — 경계 73pt 는 그 틈 가운데다.
        var scored: Int64 = -1
        if b.y < K.barMid {
            if b.x + K.ballR <= K.goalDepth {
                scored = 1          // 왼쪽 골대 = 오른쪽 득점
            } else if b.x - K.ballR >= K.fieldW - K.goalDepth {
                scored = 0
            }
        }
        if scored >= 0 {
            if scored == 0 { goalsL += 1 } else { goalsR += 1 }
            let own = lastTouch == 1 - scored
            if own {
                if scored == 0 { ownGoalsR += 1 } else { ownGoalsL += 1 }
            }
            lastGoalSide = scored
            lastGoalOwn = own
            lastEvents.insert(scored == 0 ? .goalL : .goalR)
            if own { lastEvents.insert(.ownGoal) }
            let total = scored == 0 ? goalsL : goalsR
            if golden || total >= rules.winGoals {
                endCode = scored == 0 ? BumpSoccerWinner.left.rawValue : BumpSoccerWinner.right.rawValue
                lastEvents.insert(.ended)
                return
            }
            phase = .goalFreeze
            phaseLeft = K.goalFreeze
            lastTouch = -1
            return
        }

        // 7) 시계(살아 있는 걸음만)
        clock += 1
        if !golden && clock >= rules.liveTicks {
            if goalsL != goalsR {
                endCode = goalsL > goalsR ? BumpSoccerWinner.left.rawValue : BumpSoccerWinner.right.rawValue
                lastEvents.insert(.ended)
            } else {
                golden = true
                clock = 0
                lastEvents.insert(.goldenStart)
                if rules.goldenReset {
                    phase = .goldenFreeze
                    phaseLeft = K.goldenFreeze
                }
            }
        } else if golden && clock >= rules.goldenTicks {
            endCode = BumpSoccerWinner.draw.rawValue
            lastEvents.insert(.ended)
        }
    }

    /// 몸 하나: 목표 속도로 가속 → 점프 기억 → 차기 켜기 → 중력 · 이동 → 땅 → x 범위.
    private static func moveBody(_ c: inout BumpSoccerBody, _ input: BumpSoccerInput, speed: Int64) -> (jumped: Bool, kicked: Bool) {
        typealias K = BumpSoccerConst
        let target: Int64 = (input.right && !input.left) ? speed : (input.left && !input.right) ? -speed : 0
        if c.vx < target {
            c.vx = min(c.vx + K.accel, target)
        } else if c.vx > target {
            c.vx = max(c.vx - K.accel, target)
        }
        var jumped = false
        var kicked = false
        if input.jump { c.jumpBuf = K.jumpBuffer }
        if c.jumpBuf > 0 {
            if c.grounded {
                c.vy = K.jumpV
                c.grounded = false
                c.jumpBuf = 0
                jumped = true
            } else {
                c.jumpBuf -= 1
            }
        }
        if input.kick && c.kickCD == 0 {
            c.kickT = K.kickActive
            c.kickCD = K.kickCool
            c.kickHit = false
            kicked = true
        }
        c.vy -= K.bodyGravity
        c.x += c.vx
        c.y += c.vy
        if c.y <= K.bodyR {
            c.y = K.bodyR
            c.vy = 0
            c.grounded = true
        } else {
            c.grounded = false
        }
        if c.x < K.xMin {
            c.x = K.xMin
            c.vx = 0
        }
        if c.x > K.xMax {
            c.x = K.xMax
            c.vx = 0
        }
        return (jumped, kicked)
    }

    /// 몸끼리: 겹친 만큼 **두 몸이 같은 양**(⌈겹침/2⌉ — 홀수면 1u 더 벌어짐) 밀고, 다가오는 법선 속도를 같은 양(rel/2, 0 쪽 자르기)씩
    /// 없앤다(안 튕김). 원형은 홀수 나머지를 오른쪽 몸에 줬다 — 거울 판이 1u 씩 갈렸다(E2). 반환: 겹쳤나.
    private static func separateBodies(_ a: inout BumpSoccerBody, _ d: inout BumpSoccerBody) -> Bool {
        typealias K = BumpSoccerConst
        let dx = d.x - a.x
        let dy = d.y - a.y
        let d2 = dx * dx + dy * dy
        let reach = 2 * K.bodyR
        guard d2 < reach * reach else { return false }
        let dist = K.isqrt(d2)
        let nx: Int64
        let ny: Int64
        if dist == 0 {
            nx = 1024
            ny = 0
        } else {
            nx = dx * 1024 / dist
            ny = dy * 1024 / dist
        }
        let pen = reach - dist
        let h = (pen + 1) / 2
        a.x -= nx * h / 1024
        a.y -= ny * h / 1024
        d.x += nx * h / 1024
        d.y += ny * h / 1024
        let rel = ((d.vx - a.vx) * nx + (d.vy - a.vy) * ny) / 1024
        if rel < 0 {
            let hr = rel / 2
            a.vx += hr * nx / 1024
            a.vy += hr * ny / 1024
            d.vx -= hr * nx / 1024
            d.vy -= hr * ny / 1024
        }
        Self.settle(&a)
        Self.settle(&d)
        return true
    }

    private static func settle(_ c: inout BumpSoccerBody) {
        typealias K = BumpSoccerConst
        if c.y < K.bodyR {
            c.y = K.bodyR
            c.vy = max(c.vy, 0)
        }
        c.x = K.clamp(c.x, K.xMin, K.xMax)
    }

    /// 정지한 원과의 충돌(크로스바 캡슐). 원형 `collide_static`.
    @discardableResult
    private static func collideStatic(_ b: inout BumpSoccerBall, cx: Int64, cy: Int64, rsum: Int64, e: Int64) -> Bool {
        let dx = b.x - cx
        let dy = b.y - cy
        let d2 = dx * dx + dy * dy
        if d2 >= rsum * rsum { return false }
        var d = BumpSoccerConst.isqrt(d2)
        let nx: Int64
        let ny: Int64
        if d == 0 {
            nx = 0
            ny = 1024
            d = 0
        } else {
            nx = dx * 1024 / d
            ny = dy * 1024 / d
        }
        let pen = rsum - d
        b.x += nx * pen / 1024
        b.y += ny * pen / 1024
        let vn = (b.vx * nx + b.vy * ny) / 1024
        if vn < 0 {
            let j = vn * (1024 + e) / 1024
            b.vx -= j * nx / 1024
            b.vy -= j * ny / 1024
        }
        return true
    }

    /// 공 환경(중력 → 끌림 → 이동 → 바닥 → 천장 → 벽 → 왼쪽 · 오른쪽 크로스바). 원형 `ball_env` — 컴퓨터 예측도 **이 함수 그대로** 부른다.
    /// 반환: 크로스바에 닿았나.
    @discardableResult
    package static func ballEnvironment(_ b: inout BumpSoccerBall) -> Bool {
        typealias K = BumpSoccerConst
        b.vy -= K.ballGravity
        b.vx = b.vx * K.drag / 1024
        b.vy = b.vy * K.drag / 1024
        b.x += b.vx
        b.y += b.vy
        if b.y < K.ballR {
            b.y = K.ballR
            if b.vy < 0 {
                if -b.vy >= K.restVY {
                    b.vy = -b.vy * K.eGround / 1024
                    b.vx = b.vx * K.groundFriction / 1024
                } else {
                    b.vy = 0
                    b.vx = b.vx * K.roll / 1024
                }
            }
        }
        if b.y > K.ceiling - K.ballR {
            b.y = K.ceiling - K.ballR
            if b.vy > 0 { b.vy = -(b.vy * K.eCeiling / 1024) }
        }
        if b.x < K.ballR {
            b.x = K.ballR
            if b.vx < 0 { b.vx = -b.vx * K.eWall / 1024 }
        }
        if b.x > K.fieldW - K.ballR {
            b.x = K.fieldW - K.ballR
            if b.vx > 0 { b.vx = -(b.vx * K.eWall / 1024) }
        }
        // E1 짝: 크로스바 위 공은 골이 아니므로, 윗면(평평한 데 · 공 중심이 바 위)에 닿은 걸음마다 경기장 쪽으로
        // `barSlope` 민다(윗면이 경기장 쪽으로 기운 것처럼) — 안 그러면 공이 바 위에 멈춰 판 끝까지 아무도 못 꺼낸다.
        let topL = b.x <= K.goalDepth && b.y > K.barMid
        let leftBarX = K.clamp(b.x, 0, K.goalDepth)
        let hitL = collideStatic(&b, cx: leftBarX, cy: K.barMid, rsum: K.ballR + K.barR, e: K.eBar)
        if hitL && topL { b.vx += K.barSlope }
        let topR = b.x >= K.fieldW - K.goalDepth && b.y > K.barMid
        let rightBarX = K.clamp(b.x, K.fieldW - K.goalDepth, K.fieldW)
        let hitR = collideStatic(&b, cx: rightBarX, cy: K.barMid, rsum: K.ballR + K.barR, e: K.eBar)
        if hitR && topR { b.vx -= K.barSlope }
        return hitL || hitR
    }

    private static func clampSpeed(_ b: inout BumpSoccerBall) {
        let s2 = b.vx * b.vx + b.vy * b.vy
        let m = BumpSoccerConst.maxBall
        if s2 > m * m {
            let s = BumpSoccerConst.isqrt(s2)
            b.vx = b.vx * m / s
            b.vy = b.vy * m / s
        }
    }

    /// 공에 닿음(마지막 손 · 닿음 번호). 한 자리: 차기는 늘 +1, 몸 닿음은 마지막 손이 바뀔 때만 +1.
    /// 두 자리가 **같은 걸음 같은 단계**에서 함께 닿으면(차기 둘 · 몸 둘 — E2) 마지막 손 없음(−1) · 번호 +1(자리 순서 무관).
    private mutating func touch(left: Bool, right: Bool, kick: Bool) {
        if left && right {
            touchSerial += 1
            lastTouch = -1
            return
        }
        guard left || right else { return }
        let side: Int64 = left ? 0 : 1
        if lastTouch != side || kick { touchSerial += 1 }
        lastTouch = side
    }

    /// 차기 판정 하나(상태를 안 바꿈): 쿨다운 · 켜짐을 센 뒤의 몸 `c` 와 같은 걸음 앞 상태의 공 · 상대 몸으로
    /// (공에 맞은 속도 · 상대 몸에 맞음)을 낸다. 한 번 켜짐에 공 한 번 또는 상대 몸 한 번(공이 먼저).
    private static func kickProbe(_ c: BumpSoccerBody, active: Bool, other o: BumpSoccerBody, facing: Int64,
                                  ball b: BumpSoccerBall) -> (ball: (vx: Int64, vy: Int64)?, knock: Bool) {
        typealias K = BumpSoccerConst
        guard active else { return (nil, false) }
        let zx = c.x + facing * K.kickOffX
        let zy = c.y + K.kickOffY
        let ddx = b.x - zx
        let ddy = b.y - zy
        let ballReach = K.kickR + K.ballR
        if ddx * ddx + ddy * ddy <= ballReach * ballReach {
            let h = b.y - c.y
            let kv = h < K.kickLowBelow ? K.kickLow : h < K.kickMidBelow ? K.kickMid : K.kickHigh
            return ((facing * kv.vx + c.vx / 2, kv.vy), false)
        }
        let ox = o.x - zx
        let oy = o.y - zy
        let bodyReach = K.kickR + K.bodyR
        return (nil, ox * ox + oy * oy <= bodyReach * bodyReach)
    }

    /// 차기(두 자리 함께): 쿨다운 −1 · 켜짐 −1 → 같은 앞 상태(몸 · 공)에서 두 판정 → 합쳐 적용.
    /// 공: 한쪽만 맞으면 그 속도 그대로 대입(원형과 같음), 둘 다 맞으면 **두 속도의 합**(속도 상한은 5단계 끝에서).
    /// 밀치기: 상대 vx += 보는 쪽 × 256, vy = max(vy, 300) — 차는 쪽 공 속도는 밀치기 **전** 몸 vx 로 정한다(원형은 L 의 밀치기가
    /// R 의 차기 공 속도에 새어 들어갔다).
    private mutating func kicks(_ a: inout BumpSoccerBody, _ d: inout BumpSoccerBody, ball b: inout BumpSoccerBall) {
        typealias K = BumpSoccerConst
        func arm(_ c: inout BumpSoccerBody) -> Bool {
            if c.kickCD > 0 { c.kickCD -= 1 }
            guard c.kickT > 0 else { return false }
            c.kickT -= 1
            return !c.kickHit
        }
        let activeL = arm(&a)
        let activeR = arm(&d)
        let l = Self.kickProbe(a, active: activeL, other: d, facing: 1, ball: b)
        let r = Self.kickProbe(d, active: activeR, other: a, facing: -1, ball: b)
        if let kl = l.ball, let kr = r.ball {
            b.vx = kl.vx + kr.vx
            b.vy = kl.vy + kr.vy
        } else if let k = l.ball ?? r.ball {
            b.vx = k.vx
            b.vy = k.vy
        }
        if l.ball != nil || l.knock { a.kickHit = true }
        if r.ball != nil || r.knock { d.kickHit = true }
        if l.knock {
            d.vx += K.knockVX
            d.vy = max(d.vy, K.knockVY)
            d.grounded = false
            lastEvents.insert(.knockL)
        }
        if r.knock {
            a.vx -= K.knockVX
            a.vy = max(a.vy, K.knockVY)
            a.grounded = false
            lastEvents.insert(.knockR)
        }
        if l.ball != nil { lastEvents.insert(.kickBallL) }
        if r.ball != nil { lastEvents.insert(.kickBallR) }
        touch(left: l.ball != nil, right: r.ball != nil, kick: true)
    }

    /// 공-몸 판정 하나(상태를 안 바꿈): 원-원 반사(상대 속도, 탄성 780)의 (밀어내기 dx · dy, 속도 바꿈 dvx · dvy, 위쪽 법선?).
    private static func ballBodyProbe(_ b: BumpSoccerBall, _ c: BumpSoccerBody) -> (px: Int64, py: Int64, dvx: Int64, dvy: Int64, up: Bool)? {
        typealias K = BumpSoccerConst
        let dx = b.x - c.x
        let dy = b.y - c.y
        let d2 = dx * dx + dy * dy
        let rs = K.bodyR + K.ballR
        guard d2 < rs * rs else { return nil }
        let dist = K.isqrt(d2)
        let nx: Int64
        let ny: Int64
        if dist == 0 {
            nx = 0
            ny = 1024
        } else {
            nx = dx * 1024 / dist
            ny = dy * 1024 / dist
        }
        let pen = rs - dist
        let rvx = b.vx - c.vx
        let rvy = b.vy - c.vy
        let vn = (rvx * nx + rvy * ny) / 1024
        var dvx: Int64 = 0
        var dvy: Int64 = 0
        if vn < 0 {
            let j = vn * (1024 + K.eHead) / 1024
            dvx = -(j * nx / 1024)
            dvy = -(j * ny / 1024)
        }
        return (nx * pen / 1024, ny * pen / 1024, dvx, dvy, ny > 512)
    }

    /// 공-몸(두 자리 함께): 같은 앞 상태의 공으로 두 몸을 판정하고 밀어내기 · 속도 바꿈을 **더한다** → 어느 쪽이든 위쪽 법선이면
    /// 올림 보정 vy ≥ 400. 한 몸만 닿으면 원형과 비트까지 같다. 닿으면 마지막 손 = 그쪽(둘 다면 없음).
    private mutating func ballBodies(_ b: inout BumpSoccerBall, _ a: BumpSoccerBody, _ d: BumpSoccerBody) {
        typealias K = BumpSoccerConst
        let l = Self.ballBodyProbe(b, a)
        let r = Self.ballBodyProbe(b, d)
        guard l != nil || r != nil else { return }
        var up = false
        func apply(_ c: (px: Int64, py: Int64, dvx: Int64, dvy: Int64, up: Bool)) {
            b.x += c.px
            b.y += c.py
            b.vx += c.dvx
            b.vy += c.dvy
            up = up || c.up
        }
        if let l { apply(l) }
        if let r { apply(r) }
        if up && b.vy < K.headLift { b.vy = K.headLift }
        if l != nil { lastEvents.insert(.touchL) }
        if r != nil { lastEvents.insert(.touchR) }
        touch(left: l != nil, right: r != nil, kick: false)
    }

    // MARK: 지문

    /// 확정 상태 지문(FNV-1a 64). 칸 순서는 `stateFields` 표 — 1:1 은 `fp` 칸 32개, 컴퓨터가 있는 판은 + `fpCPU` 칸.
    package func fingerprint() -> UInt64 {
        var h = BumpSoccerFNV()
        for v in fingerprintFields() { h.add(v) }
        return h.value
    }

    /// 지문에 넣는 값(표 순서).
    package func fingerprintFields() -> [Int64] {
        let cpu = hasCPU
        var out: [Int64] = []
        out.reserveCapacity(cpu ? 295 : 32)
        for f in Self.stateFields where f.group == .fp || (cpu && f.group == .fpCPU) {
            out.append(f.read(self))
        }
        return out
    }

    /// 되감기 API 이름 맞춤(Swift 는 대입이 곧 복사다).
    package func snapshot() -> BumpSoccerGame { self }
    package mutating func restore(_ snapshot: BumpSoccerGame) { self = snapshot }
}
