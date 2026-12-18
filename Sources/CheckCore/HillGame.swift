import Foundation

// MARK: - 아잉 언덕 드라이브 — 한 판(규칙 · 연료 · 끝 · 거리 · 카메라 · 젤리 · 1:1 유령 경주 몫)
//
// 미니게임 다섯째. 아잉이가 장난감 차로 언덕길을 간다 — 버튼 둘(가속 · 브레이크), 공중에서는 가속 = 뒤로 젖히기 · 브레이크 =
// 앞으로 숙이기. 머리가 땅에 닿거나 커피(연료) 가 떨어지면 끝. 점수 = 간 거리(정수 m). 설계서
// `.claude/minigames-1206/hill/SPEC-v0.1.md` §2 · §3 · §5.2 · §9.1 이 정본이고, 결정 D1~D8 은 대표가 추천대로 확정했다(12-06).
//
// 규칙은 이 값 타입(뷰 · 스토어 · 시계 의존 0)에, 그림은 화면 쪽(맥 잎 뷰 · 폰 캔버스)에 있다. **렌더러는 이 값만 읽는다** —
// `pose` · `previousPose`(보간) · `interpolationPermille` · `events(after:)` · 연료 · 거리 · 다음 커피.
//
// ── 시간 ─────────────────────────────────────────────────────────────────────────────────
// 물리는 1/120초 고정 걸음(`step()`)에서만 바뀐다. 화면은 프레임 시각 차를 1/120,000초 단위 정수로 바꿔 `advance(units:)` 에
// 넣는다(`units(nanoseconds:)`). 한 프레임 상한 `maxStepUnits`(4,000 = 1/30초 = 4걸음) — 창이 멈췄다 돌아와도 순간이동하지
// 않는다. 그리기는 직전 걸음과 지금 걸음 사이를 `interpolationPermille / 1000` 으로 보간한다(72 · 75 · 55 Hz 떨림 방지).
// 이 파일에는 벽시계 · 프레임 상수 · 부동소수가 없다(시험이 글자로 잡는다).
//
// ── 시간 하한(서버 계약) ─────────────────────────────────────────────────────────────────
// 거리는 한 걸음에 `HillCar.vmaxPerStep`(20 m/s) 만큼만 는다 → 정직한 판은 거리 s m 에 s × 0.05초 이상 걸린다. 서버
// `minigame_min_seconds('hill', s)` = s × 0.045 (0.9배 여유). 점수 상한 10,000 m = 서버 `minigame_score_cap('hill')`.

package struct HillGame: Equatable, Sendable {
    // MARK: 상수

    /// 한 판 최대 점수(m) = 코스 끝 = 서버 `minigame_score_cap('hill')` (= 다음 단계 `MiniGameKind.hill.maxScore`).
    package static let maxScore = 10_000
    /// 서버 시간 하한 배수(초/m) 의 근거: 1 / 20 m/s × 0.9 = 0.045. 엔진 상수 `HillCar.vmaxPerStep` 와 묶인다.
    package static let serverSecondsPerMeterNumerator = 45
    package static let serverSecondsPerMeterDenominator = 1_000
    /// 1초 = 120걸음. 걸음 하나 = 1,000 단위(1/120,000초).
    package static let stepsPerSecond = 120
    package static let unitsPerStep = 1_000
    /// 한 프레임에 넣을 수 있는 최대 단위(1/30초 = 4걸음).
    package static let maxStepUnits = 4_000

    /// 끝 연출 걸음 수 — 머리 닿음 1.5초 · 커피 떨어짐 0.5초 · 코스 끝 1초 · 1:1 결승 1초 · 1:1 3분 끝 0.5초.
    package static let crashHoldTicks = 180
    package static let outOfCoffeeHoldTicks = 60
    package static let courseEndHoldTicks = 120
    package static let goalHoldTicks = 120
    package static let timeUpHoldTicks = 60
    /// 연료 0 뒤 끝: |vx| < 0.3 m/s 가 90걸음 연속, 또는 빈 지 960걸음(8초).
    package static let stillSpeedPerStep: Int64 = 41_943
    package static let stillTicksToEnd = 90
    package static let emptyTicksToEnd = 960
    /// 연료 경고(20%) — 막대가 빨개지고 깜박인다.
    package static let fuelWarningTicks = 720

    /// 커피 줍기 창: 가로 ±1.4 m, 컵 높이(땅 + 0.55 m) 기준 아래 1.0 m ~ 위 4.0 m.
    package static let coffeeReach: Int64 = 23_488_102
    package static let coffeeBelow: Int64 = 16_777_216
    package static let coffeeAbove: Int64 = 67_108_864
    package static let coffeeLift: Int64 = 9_227_469

    /// 카메라(§5.2): 앞당김 0.3초 · −1.5 ~ 4.5 m, 줌 1 − 0.4·min(|v|/14 m/s, 1), 차 위 1.2 m · 앞 3 m 땅 위 1.5 m 의 가운데.
    package static let cameraLeadSeconds: Int64 = 5_033_165
    package static let cameraLeadMin: Int64 = -25_165_824
    package static let cameraLeadMax: Int64 = 75_497_472
    package static let cameraZoomDepth: Int64 = 6_710_886
    package static let cameraZoomSpeed: Int64 = 234_881_024
    package static let cameraCarLift: Int64 = 20_132_659
    package static let cameraAhead: Int64 = 50_331_648
    package static let cameraGroundLift: Int64 = 25_165_824
    /// 그리기 배율의 바탕(논리 px/m, zoom = 1 일 때) · 차 화면 자리(논리 292×302 판의 x 146 · y 157).
    package static let pixelsPerMeterAtZoomOne = 30
    package static let screenAnchorX = 146
    package static let screenAnchorY = 157

    /// 젤리 출렁(§3.9): 3.2 Hz · 감쇠비 0.25 · 착지 세기 0.5배 · 눌림 ±0.25 안.
    package static let wobbleSpring: Int64 = 470_996
    package static let wobbleDamping: Int64 = 1_405_525
    package static let wobbleKick: Int64 = 8_388_608
    package static let wobbleLimit: Int64 = 4_194_304
    /// 바퀴 그림 돌기: 테두리 1 m 당 각 단위 = 2^24 / (2π · 0.42 m).
    package static let wheelSpinPerMeter: Int64 = 6_357_564
    /// 착지 사건을 내는 최소 세기(cm/s). 그 아래 착지도 젤리는 출렁인다(사건만 안 낸다 — 작은 턱마다 쌓이지 않게).
    package static let landingEventMinCentimetersPerSecond = 100

    /// 1:1 넘어짐 멈춤 3초 · 다시 출발은 넘어진 x 에서 4 m 뒤.
    package static let duelRespawnTicks = 360
    package static let duelRespawnBack: Int64 = 67_108_864

    /// 코스 단계 경계(m): 0 평지 · 200 언덕 · 1,000 가파른 언덕.
    package static let stageStartMeters = [0, 200, 1_000]
    /// 하늘 다섯(`MiniGameStage.all` 차례) 이 바뀌는 거리(m) · 섞는 길이(m).
    package static let skyThresholdMeters = [0, 250, 800, 1_600, 2_800]
    package static let skyBlendMeters = 30

    /// 커피 컵 위치(출발 거리 기준 m): 첫 컵 150, 다음 간격 min(180 + 20·n, 420). 10,000 m 안에 28개 — 매일 같다.
    package static let coffeeMeters: [Int] = {
        var out: [Int] = []
        var c = 150
        var n = 0
        while c <= maxScore {
            out.append(c)
            c += min(180 + 20 * n, 420)
            n += 1
        }
        return out
    }()

    // MARK: 값 타입

    /// 판 종류. 1:1 은 길건너 1:1 꼴(설계서 §9.1) — 결승 거리 · 걸음 한도(`start_at` 부터).
    package enum Mode: Equatable, Sendable {
        case solo
        case duel(goalMeters: Int, limitTicks: Int)

        /// 결정 D6: 1,000 m 먼저 · 3분(21,600걸음). 걸음 수는 초 × 걸음/초로 적는다 — 글자 그대로의 21600 은 자리 비움 정책
        /// 상수(6시간)와 같은 숫자라 '임계는 서버만' 소스 계약(AwayCloseTests S11)이 거짓으로 잡는다.
        package static let duelStandard = Mode.duel(goalMeters: 1_000, limitTicks: 180 * HillGame.stepsPerSecond)

        package var isDuel: Bool {
            if case .duel = self { return true }
            return false
        }

        /// 이 판의 점수 상한(혼자 = 코스 끝, 1:1 = 결승).
        package var scoreCap: Int {
            switch self {
            case .solo: HillGame.maxScore
            case .duel(let goal, _): min(goal, HillGame.maxScore)
            }
        }
    }

    package enum Phase: Equatable, Sendable {
        /// 시작 전. 차가 출발선에 서 있다(루프는 멈춰 있다). 가속 · 브레이크를 처음 누르면 출발.
        case ready
        case running
        /// 끝 연출(물리는 입력 없이 계속 — 넘어지는 모습). 점수는 이미 굳었다. 0 이 되면 결과.
        case over(ticksLeft: Int)
        /// 결과 카드.
        case result

        /// 지문 · 골든용 번호(0 시작 전 · 1 달림 · 2 끝 연출 · 3 결과).
        package var code: Int {
            switch self {
            case .ready: 0
            case .running: 1
            case .over: 2
            case .result: 3
            }
        }
    }

    /// 끝난 까닭. 화면 문구는 화면 쪽이 고른다(엔진엔 글자가 없다).
    package enum EndReason: Int, Equatable, Sendable, CaseIterable {
        /// 머리가 땅에 닿음(혼자 판).
        case crashed = 0
        /// 커피가 떨어짐.
        case outOfCoffee = 1
        /// 코스 끝(10,000 m).
        case courseEnd = 2
        /// 1:1 결승(1,000 m).
        case goal = 3
        /// 1:1 3분 끝.
        case timeUp = 4
        /// 그만두기 · 창 닫기 · 정지 상한(`interrupt()`) — 그때까지 거리로 확정.
        case quit = 5
        /// 묘기 코스: 웅덩이 · 골짜기 · 다리 밑으로 빠짐 · 고리에서 떨어짐 · 웅덩이에 낌(혼자 판 끝).
        case pit = 6
    }

    /// 코스 종류. `.stunt` = 12-18 묘기 코스(조각 여덟 · 공중 한 바퀴). `.classic` = 맥 0.4.6 코스(골든 506 그대로).
    package enum Course: Int, Equatable, Sendable {
        case classic = 0
        case stunt = 1
    }

    /// 코스 단계(배너 1.5초 — 화면 몫).
    package enum Stage: Int, Equatable, Sendable, CaseIterable {
        case flat = 0
        case hills = 1
        case steep = 2

        package static func forDistance(_ meters: Int) -> Stage {
            if meters >= HillGame.stageStartMeters[2] { return .steep }
            if meters >= HillGame.stageStartMeters[1] { return .hills }
            return .flat
        }
    }

    /// 화면이 쓸 사건. `seq` 는 1부터 늘기만 하고 [다시] · 코스 바꾸기에도 이어진다(`restart`). 화면은 본 마지막 seq 다음 것만
    /// 꺼낸다(`events(after:)`) — 새 판이라고 들고 있던 seq 를 되돌릴 필요가 없다.
    package struct Event: Equatable, Sendable {
        package enum Kind: Equatable, Sendable {
            /// 커피 주움(컵 번호) — "커피 가득!" 팝 · 폰 `.light` 햅틱.
            case coffee(index: Int)
            /// 커피를 날아 넘어 놓침(컵 번호) — 컵을 지운다.
            case coffeeMissed(index: Int)
            /// 착지(착지 직전 세로 속도 cm/s) — 먼지 · 젤리 그림.
            case landing(centimetersPerSecond: Int)
            /// 머리 닿음("앗!").
            case crash
            /// 1:1 다시 출발(순간이동 — 보간하지 않는다).
            case respawn
            /// 코스 단계 바뀜(배너).
            case stage(Stage)
            /// 끝(까닭).
            case ended(EndReason)
            /// 묘기 코스: 고리에 들어감 · 느려서 튕김 · 한 바퀴 다 돎 · 공중 한 바퀴(바퀴 수)
            case loopIn
            case loopSlow
            case loop
            case flip(turns: Int)
        }

        package var seq: Int
        /// 달린 걸음 수(`tick`) — 그때.
        package var tick: Int
        package var kind: Kind

        package init(seq: Int, tick: Int, kind: Kind) {
            self.seq = seq
            self.tick = tick
            self.kind = kind
        }
    }

    /// 그리기 한 장(모두 정수 Q24 — 보간 · px 변환은 화면 몫). 차체 · 바퀴 · 젤리 · 카메라.
    package struct Pose: Equatable, Sendable {
        package var cx: Int64
        package var cy: Int64
        /// 차체 각(한 바퀴 2^24, 반시계 +).
        package var a: Int64
        package var rearX: Int64
        package var rearY: Int64
        package var frontX: Int64
        package var frontY: Int64
        /// 바퀴 그림 돌기(각 단위, 반시계 + — 앞으로 구르면 줄어든다).
        package var rearSpin: Int64
        package var frontSpin: Int64
        /// 젤리 눌림(Q24): 그림은 발밑 기준 scaleY = 1 − wob, scaleX = 1 + 0.6·wob.
        package var wob: Int64
        package var camX: Int64
        package var camY: Int64
        /// 줌(Q24, 1 → 0.6). px/m = 30 × zoom.
        package var zoom: Int64

        package init(cx: Int64, cy: Int64, a: Int64, rearX: Int64, rearY: Int64, frontX: Int64, frontY: Int64,
                     rearSpin: Int64, frontSpin: Int64, wob: Int64, camX: Int64, camY: Int64, zoom: Int64) {
            self.cx = cx
            self.cy = cy
            self.a = a
            self.rearX = rearX
            self.rearY = rearY
            self.frontX = frontX
            self.frontY = frontY
            self.rearSpin = rearSpin
            self.frontSpin = frontSpin
            self.wob = wob
            self.camX = camX
            self.camY = camY
            self.zoom = zoom
        }

        /// 각 `from` → `to` 의 짧은 쪽 차(각 단위, −2^23 … 2^23). 보간 · 1:1 유령 각도는 이 차로 섞는다.
        package static func angleDelta(from: Int64, to: Int64) -> Int64 {
            var d = (to - from) & HillFixed.turnMask
            if d >= HillFixed.turn / 2 { d -= HillFixed.turn }
            return d
        }
    }

    /// 1:1 진행 방송의 상태 칸(설계서 §9.3 `st`).
    package enum DuelStatus: Int, Equatable, Sendable {
        case running = 0
        case respawning = 1
        case outOfCoffee = 2
        case finished = 3
    }

    // MARK: 상태(전부 읽기 전용)

    package private(set) var mode: Mode
    package private(set) var course: Course
    /// 묘기 코스 몫 상태(맥 지문 밖). `.classic` 이면 nil.
    package private(set) var stunt: HillStuntState?
    /// 지형 씨앗(혼자 = `HillCourse.seed(for:)`, 1:1 = 서버가 판 행에 굳힌 값).
    package private(set) var seed: UInt64
    package private(set) var terrain: HillTerrain
    package private(set) var car: HillCar
    package private(set) var phase: Phase
    /// 지금 누르고 있는 입력(둘 다면 중립).
    package private(set) var gasHeld: Bool
    package private(set) var brakeHeld: Bool
    /// `running` 에 들어간 뒤 돈 걸음 수(1:1 은 넘어짐 멈춤도 센다 — 3분 한도가 벽시계다). 끝 연출 걸음은 안 센다.
    package private(set) var tick: Int
    /// 점수 = min(거리, 상한). 끝나면 굳는다. 뒤로 가도 줄지 않는다.
    package private(set) var score: Int
    package private(set) var endReason: EndReason?
    /// 다음에 볼 커피 컵 번호(`coffeeMeters` 의 첨자). 다 지나면 `coffeeMeters.count`.
    package private(set) var nextCoffee: Int
    /// 연료 0 이 된 뒤 걸음 · 느린 걸음 연속(끝 조건 2).
    package private(set) var emptyTicks: Int
    package private(set) var stillTicks: Int
    /// 젤리 눌림 · 눌림 속도(Q24).
    package private(set) var wob: Int64
    package private(set) var wobV: Int64
    /// 카메라(정수 상태, §5.2).
    package private(set) var camX: Int64
    package private(set) var camY: Int64
    package private(set) var zoom: Int64
    /// 바퀴 그림 돌기.
    package private(set) var rearSpin: Int64
    package private(set) var frontSpin: Int64
    package private(set) var stage: Stage
    /// 1:1 넘어짐 멈춤 남은 걸음(0 = 달리는 중) · 다시 설 x · 넘어진 횟수.
    package private(set) var respawnTicksLeft: Int
    package private(set) var respawnX: Int64
    package private(set) var crashCount: Int
    /// 최근 사건(최대 `eventKeep` 개). 지난 것은 `events(after:)` 로 꺼낸다.
    package private(set) var recentEvents: [Event]
    /// 지금까지 낸 사건 수(= 마지막 seq). [다시] · 코스 바꾸기에도 이어진다.
    package private(set) var eventCount: Int
    /// 직전 걸음의 그리기 한 장(보간 시작점). 순간이동(다시 출발) 걸음 뒤에는 지금 장과 같다.
    package private(set) var previousPose: Pose
    /// 걸음 누적기(1/120,000초 단위, 0…999 — 다음 걸음까지 모인 몫).
    package private(set) var accumulator: Int

    package static let eventKeep = 32

    // MARK: 만들기

    /// 씨앗 · 판 종류로 시작 전 판을 만든다. 시험은 씨앗을 고정하고, 화면은 오늘 날짜(혼자) · 서버 값(1:1) 을 준다.
    package init(seed: UInt64, mode: Mode = .solo, course: Course = .classic) {
        self.mode = mode
        self.course = course
        stunt = course == .stunt ? HillStuntState() : nil
        self.seed = seed
        let terrain = HillTerrain(seed: seed, stunt: course == .stunt ? HillStuntCourse.course(seed: seed) : nil)
        self.terrain = terrain
        car = HillCar(terrain: terrain)
        phase = .ready
        gasHeld = false
        brakeHeld = false
        tick = 0
        score = 0
        endReason = nil
        nextCoffee = 0
        emptyTicks = 0
        stillTicks = 0
        wob = 0
        wobV = 0
        camX = 0
        camY = 0
        zoom = HillFixed.one
        rearSpin = 0
        frontSpin = 0
        stage = .flat
        respawnTicksLeft = 0
        respawnX = 0
        crashCount = 0
        recentEvents = []
        eventCount = 0
        accumulator = 0
        previousPose = Pose(cx: 0, cy: 0, a: 0, rearX: 0, rearY: 0, frontX: 0, frontY: 0, rearSpin: 0, frontSpin: 0,
                            wob: 0, camX: 0, camY: 0, zoom: HillFixed.one)
        resetCamera()
        previousPose = pose
    }

    // MARK: 파생(순수)

    package var isPlaying: Bool {
        switch phase {
        case .running, .over: true
        case .ready, .result: false
        }
    }

    package var isGameOver: Bool {
        switch phase {
        case .over, .result: true
        case .ready, .running: false
        }
    }

    /// 간 거리(정수 m). 점수(`score`) 는 이 값을 상한에서 자른 것이다.
    package var distanceMeters: Int { car.distanceMeters }

    /// 남은 연료(걸음) · 가득 대비 천분율.
    package var fuel: Int { car.fuel }
    package var fuelPermille: Int { car.fuel * 1_000 / HillCar.fuelFull }
    /// 연료 < 20% — 막대 빨강 · 깜박임.
    package var isFuelLow: Bool { car.fuel < Self.fuelWarningTicks }

    /// 다음 커피까지 남은 거리(m, 0 아래로 안 감). 다 지났으면 nil. 위 화면 "☕ 217 m ›".
    package var metersToNextCoffee: Int? {
        let cups = cupMeters
        guard nextCoffee < cups.count else { return nil }
        return max(0, cups[nextCoffee] - distanceMeters)
    }

    /// 이 판의 커피 컵 자리(m). 묘기 코스는 조각 위를 피해 옮긴 자리.
    package var cupMeters: [Int] { terrain.stunt?.cups ?? Self.coffeeMeters }

    /// 묘기 코스: 넘어진 · 빠진 까닭(머리 닿음이면 nil). 1:1 은 다시 출발 때 지운다.
    package var crashCause: HillStuntCause? { stunt?.crashCause }

    /// 1:1 진행 방송 상태.
    package var duelStatus: DuelStatus {
        if respawnTicksLeft > 0 { return .respawning }
        switch endReason {
        case .goal: return .finished
        case .outOfCoffee: return .outOfCoffee
        default: return .running
        }
    }

    /// 1:1 남은 걸음(혼자 판이면 nil).
    package var duelTicksLeft: Int? {
        guard case .duel(_, let limit) = mode else { return nil }
        return max(0, limit - tick)
    }

    /// 지금 그리기 한 장.
    package var pose: Pose {
        Pose(cx: car.cx, cy: car.cy, a: car.a, rearX: car.rear.x, rearY: car.rear.y, frontX: car.front.x, frontY: car.front.y,
             rearSpin: rearSpin, frontSpin: frontSpin, wob: wob, camX: camX, camY: camY, zoom: zoom)
    }

    /// 보간 비율(천분율): 직전 장 + (지금 장 − 직전 장) × 이 값 / 1000.
    package var interpolationPermille: Int { accumulator }

    /// 커피 컵 `index` 의 세계 좌표(컵 바닥 중심: X = 출발 x + 거리, Y = 땅 + 0.55 m).
    package func coffeeWorld(index: Int) -> (x: Int64, y: Int64) {
        let x = car.originX + Int64(cupMeters[index]) * HillFixed.one
        return (x, terrain.ground(at: x) + Self.coffeeLift)
    }

    /// `seq` 다음 사건들(오래된 것부터). 화면은 본 마지막 seq 를 들고 있다가 매 프레임 꺼낸다.
    package func events(after seq: Int) -> [Event] {
        recentEvents.filter { $0.seq > seq }
    }

    /// 골든 · 시험용 상태 지문 재료: 차 18칸 + 판 16칸(설계서 §3.10 해시 순서 뒤에 이어 붙인다).
    package var fingerprintFields: [Int64] {
        var overLeft = 0
        if case .over(let left) = phase { overLeft = left }
        return car.fingerprintFields + [
            Int64(phase.code), Int64(overLeft), Int64(tick), Int64(score), Int64(nextCoffee), Int64(emptyTicks),
            Int64(stillTicks), wob, wobV, camX, camY, zoom, Int64(respawnTicksLeft), rearSpin, frontSpin, Int64(eventCount),
        ]
    }

    // MARK: 시간 변환

    /// 프레임 시각 차(나노초) → 1/120,000초 단위(반올림). 음수는 0, 1초 넘게는 1초로(어차피 `maxStepUnits` 에서 잘린다).
    package static func units(nanoseconds: Int64) -> Int {
        let clamped = min(max(nanoseconds, 0), 1_000_000_000)
        return Int((clamped * 12 + 50_000) / 100_000)
    }

    // MARK: 입력

    /// 오늘 코스로 바꾼다 — **시작 전에만** 듣는다(출발하는 순간의 날짜가 그 판의 코스다, §2.6). 판 중 · 결과에선 무시.
    package mutating func setCourseSeed(_ newSeed: UInt64) {
        guard phase == .ready, newSeed != seed else { return }
        restart(seed: newSeed)
    }

    /// 누르고 있는 입력(맥 →·D / ←·A, 폰 페달).
    /// - 혼자 판: 시작 전이면 어느 쪽이든 누르는 순간 출발한다(그 다음 걸음이 걸음 1, §2.1).
    /// - 1:1: 시작 전에는 **저장만** 한다 — 출발은 서버 `start_at` 에 화면이 부르는 `action()` 뿐이다(§9.1). 3-2-1 동안 누르고
    ///   있던 손은 첫 걸음부터 듣는다(먼저 누른 사람이 먼저 떠나 3분 시계 · 거리가 앞서지 않게).
    /// 끝 연출 · 결과에선 저장하지 않는다(죽는 순간 누르고 있던 손가락이 다음 판에 남지 않게).
    package mutating func setControls(gas: Bool, brake: Bool) {
        switch phase {
        case .ready:
            gasHeld = gas
            brakeHeld = brake
            if (gas || brake) && !mode.isDuel { phase = .running }
        case .running:
            gasHeld = gas
            brakeHeld = brake
        case .over, .result:
            gasHeld = false
            brakeHeld = false
        }
    }

    /// 모든 출구(정지 · 창 키 잃음 · 그만두기 · ESC · 장면 내림 · 결과) 에서 부른다 — 누르고 있던 둘을 놓는다.
    package mutating func releaseControls() {
        gasHeld = false
        brakeHeld = false
    }

    /// 클릭 · [시작] · [다시] · 1:1 `start_at`. 시작 전이면 출발, 결과면 같은 코스로 시작 전 화면(혼자 판만 — 1:1 은 다시 안 연다).
    package mutating func action() {
        switch phase {
        case .ready:
            phase = .running
        case .result:
            guard !mode.isDuel else { return }
            restart(seed: seed)
        case .running, .over:
            return
        }
    }

    /// 같은 판 종류로 시작 전 새 판. 사건 번호(`eventCount`)는 **이어 간다** — 화면이 들고 있는 마지막 seq 로 새 판 사건도
    /// 그대로 꺼낸다(새 판에 1로 돌아가면 [다시] 뒤 "커피 가득!" · "앗!" 이 옛 seq 에 가려 안 보인다). 시작 전 누름(1:1 3-2-1)도 둔다.
    /// 안드로이드도 같게: 다시 만들 때 eventCount · 누름 둘만 옮긴다.
    private mutating func restart(seed newSeed: UInt64) {
        let carriedEvents = eventCount
        let carriedGas = gasHeld
        let carriedBrake = brakeHeld
        self = HillGame(seed: newSeed, mode: mode, course: course)
        eventCount = carriedEvents
        gasHeld = carriedGas
        brakeHeld = carriedBrake
    }

    /// 허브가 판을 끊을 때(창 닫힘 · 게임 전환 · [그만두기] · 정지 상한). 진행 중이면 **그때까지 거리로 결과 확정**(끝 연출 없이).
    package mutating func interrupt() {
        switch phase {
        case .running, .over:
            if endReason == nil {
                endReason = .quit
                emit(.ended(.quit))
            }
            phase = .result
            releaseControls()
            accumulator = 0
        case .ready, .result:
            break
        }
    }

    // MARK: 시간

    /// 화면 루프 한 프레임: 단위를 쌓고(상한 `maxStepUnits`) 1,000 단위마다 한 걸음.
    package mutating func advance(units: Int) {
        guard isPlaying else {
            accumulator = 0
            return
        }
        accumulator += min(max(0, units), Self.maxStepUnits)
        while accumulator >= Self.unitsPerStep {
            accumulator -= Self.unitsPerStep
            step()
            if !isPlaying {
                accumulator = 0
                return
            }
        }
    }

    /// 1/120초 한 걸음. 시작 전 · 결과에선 아무것도 안 한다.
    package mutating func step() {
        switch phase {
        case .ready, .result:
            return
        case .over(let left):
            previousPose = pose
            physics(gas: false, brake: false, live: false)
            settle()
            phase = left <= 1 ? .result : .over(ticksLeft: left - 1)
            return
        case .running:
            break
        }

        previousPose = pose
        tick += 1

        if respawnTicksLeft > 0 {
            // 1:1 넘어짐 멈춤: 입력 없이 구르는 모습만(연료 · 거리 그대로), 끝나면 4 m 뒤에서 똑바로.
            physics(gas: false, brake: false, live: false)
            settle()
            respawnTicksLeft -= 1
            if respawnTicksLeft == 0 { respawn() }
            if case .duel(_, let limit) = mode, tick >= limit { end(.timeUp, hold: Self.timeUpHoldTicks) }
            return
        }

        physics(gas: gasHeld, brake: brakeHeld, live: true)
        pickCoffee()
        if let course = terrain.stunt, var s = stunt {
            var c = car
            var t = terrain
            var kinds: [Event.Kind] = []
            course.judge(&s, car: &c, terrain: &t, tick: tick, respawnTicksLeft: respawnTicksLeft, events: &kinds)
            car = c
            terrain = t
            stunt = s
            for kind in kinds { emit(kind) }
        }
        let distance = car.distanceMeters
        score = min(distance, mode.scoreCap)
        let fell = stunt?.pitFall ?? false
        switch mode {
        case .solo:
            if fell {
                emit(.crash)
                end(.pit, hold: Self.crashHoldTicks)
            } else if car.crashed {
                emit(.crash)
                end(.crashed, hold: Self.crashHoldTicks)
            } else if car.fuel == 0 {
                emptyTicks += 1
                if abs(car.cvx) < Self.stillSpeedPerStep { stillTicks += 1 } else { stillTicks = 0 }
                if stillTicks >= Self.stillTicksToEnd || emptyTicks >= Self.emptyTicksToEnd {
                    end(.outOfCoffee, hold: Self.outOfCoffeeHoldTicks)
                }
            }
            if phase == .running && distance >= Self.maxScore { end(.courseEnd, hold: Self.courseEndHoldTicks) }
        case .duel(let goal, let limit):
            if distance >= goal {
                end(.goal, hold: Self.goalHoldTicks)
            } else if car.crashed || fell {
                crashCount += 1
                if fell, let course = terrain.stunt, var s = stunt {
                    respawnX = course.respawnX(&s, car: car)
                    s.pitFall = false
                    stunt = s
                } else {
                    respawnX = car.cx
                }
                respawnTicksLeft = Self.duelRespawnTicks
                emit(.crash)
            } else if car.fuel == 0 {
                end(.outOfCoffee, hold: Self.outOfCoffeeHoldTicks)
            }
            if phase == .running && tick >= limit { end(.timeUp, hold: Self.timeUpHoldTicks) }
        }
        settle()
        let nextStage = Stage.forDistance(distance)
        if nextStage != stage {
            stage = nextStage
            emit(.stage(nextStage))
        }
    }

    // MARK: 내부 — 한 걸음 조각

    /// 차 한 걸음 + 바퀴 그림 돌기 + 착지(젤리 차기 · 사건). `live` 가 false 면 연료 · 거리를 안 건드린다.
    private mutating func physics(gas: Bool, brake: Bool, live: Bool) {
        if let course = terrain.stunt, var s = stunt {
            stuntPhysics(course, &s, gas: gas, brake: brake, live: live)
            stunt = s
            return
        }
        let preVy = car.cvy
        let wasAirborne = car.airborne
        car.step(gas: gas, brake: brake, terrain: terrain, burnsFuel: live, tracksDistance: live)
        rearSpin = (rearSpin - HillFixed.fmul(car.rear.psi, Self.wheelSpinPerMeter)) & HillFixed.turnMask
        frontSpin = (frontSpin - HillFixed.fmul(car.front.psi, Self.wheelSpinPerMeter)) & HillFixed.turnMask
        if wasAirborne && car.contacts > 0 {
            let impact = abs(preVy)
            wobV += HillFixed.fmul(Self.wobbleKick, impact)
            let centimeters = Int((impact * 12_000) >> 24)
            if centimeters >= Self.landingEventMinCentimetersPerSecond { emit(.landing(centimetersPerSecond: centimeters)) }
        }
    }

    /// 젤리 출렁 → 카메라(매 물리 걸음 끝).
    /// 묘기 코스 걸음(JS `physics` 그대로): 고리 안이면 원을 따라, 아니면 공중 돌기를 빠르게 한 물리 + 착지 기록.
    private mutating func stuntPhysics(_ course: HillStuntCourse, _ s: inout HillStuntState, gas: Bool, brake: Bool, live: Bool) {
        var c = car
        var rs = rearSpin
        var fs = frontSpin
        var kinds: [Event.Kind] = []
        if course.loopStep(&s, car: &c, rearSpin: &rs, frontSpin: &fs, gas: gas, brake: brake, live: live, tick: tick, events: &kinds) {
            car = c
            rearSpin = rs
            frontSpin = fs
            for kind in kinds { emit(kind) }
            return
        }
        let preVy = car.cvy
        let wasAirborne = car.airborne
        s.preA = car.a
        s.preVx = car.cvx
        s.preVy = car.cvy
        car.step(gas: gas, brake: brake, terrain: terrain, burnsFuel: live, tracksDistance: live, airTilt: HillStunt.airTilt)
        rearSpin = (rearSpin - HillFixed.fmul(car.rear.psi, Self.wheelSpinPerMeter)) & HillFixed.turnMask
        frontSpin = (frontSpin - HillFixed.fmul(car.front.psi, Self.wheelSpinPerMeter)) & HillFixed.turnMask
        s.landed = false
        if wasAirborne && car.contacts > 0 {
            let impact = abs(preVy)
            wobV += HillFixed.fmul(Self.wobbleKick, impact)
            let centimeters = Int((impact * 12_000) >> 24)
            s.landed = true
            s.landAirTicks = s.airTicks
            if centimeters >= Self.landingEventMinCentimetersPerSecond { emit(.landing(centimetersPerSecond: centimeters)) }
        }
        s.airTicks = car.airborne ? s.airTicks + 1 : 0
    }

    private mutating func settle() {
        wobV += -HillFixed.fmul(Self.wobbleSpring, wob) - HillFixed.fmul(Self.wobbleDamping, wobV)
        wob += wobV
        wob = max(-Self.wobbleLimit, min(Self.wobbleLimit, wob))

        let speed = car.cvx * Int64(Self.stepsPerSecond)
        let lead = cameraLead(speed: speed)
        let zoomTarget = HillFixed.one
            - HillFixed.fmul(Self.cameraZoomDepth, min(HillFixed.fdivq(abs(speed), Self.cameraZoomSpeed), HillFixed.one))
        camX += (car.cx + lead - camX) >> 3
        camY += (cameraTargetY(lead: lead) - camY) >> 4
        zoom += (zoomTarget - zoom) >> 6
    }

    private func cameraLead(speed: Int64) -> Int64 {
        max(Self.cameraLeadMin, min(Self.cameraLeadMax, HillFixed.fmul(speed, Self.cameraLeadSeconds)))
    }

    /// 차 위 1.2 m 와 앞 땅 위 1.5 m 의 가운데.
    private func cameraTargetY(lead: Int64) -> Int64 {
        HillFixed.tdiv((car.cy + Self.cameraCarLift)
                       + (terrain.cameraGround(at: car.cx + lead + Self.cameraAhead) + Self.cameraGroundLift), 2)
    }

    private mutating func resetCamera() {
        camX = car.cx
        camY = cameraTargetY(lead: 0)
        zoom = HillFixed.one
    }

    /// 커피 줍기(§2.4): 다음 컵 하나만 본다.
    private mutating func pickCoffee() {
        guard nextCoffee < cupMeters.count else { return }
        let cup = coffeeWorld(index: nextCoffee)
        if abs(car.cx - cup.x) <= Self.coffeeReach && cup.y - Self.coffeeBelow <= car.cy && car.cy <= cup.y + Self.coffeeAbove {
            car.fuel = HillCar.fuelFull
            emptyTicks = 0
            stillTicks = 0
            emit(.coffee(index: nextCoffee))
            nextCoffee += 1
        } else if car.cx > cup.x + Self.coffeeReach {
            emit(.coffeeMissed(index: nextCoffee))
            nextCoffee += 1
        }
    }

    private mutating func end(_ reason: EndReason, hold: Int) {
        endReason = reason
        phase = .over(ticksLeft: hold)
        releaseControls()
        emit(.ended(reason))
    }

    /// 1:1 다시 출발: max(출발 x, 넘어진 x − 4 m) 에서 똑바로 · 속도 0. 연료 · 거리 그대로. 순간이동이라 보간하지 않는다.
    private mutating func respawn() {
        car.placeUpright(at: max(car.originX, respawnX - Self.duelRespawnBack), terrain: terrain)
        wob = 0
        wobV = 0
        if var s = stunt {
            s.airTicks = 0
            s.crashCause = nil
            stunt = s
        }
        emit(.respawn)
        previousPose = pose
    }

    private mutating func emit(_ kind: Event.Kind) {
        eventCount += 1
        recentEvents.append(Event(seq: eventCount, tick: tick, kind: kind))
        if recentEvents.count > Self.eventKeep { recentEvents.removeFirst(recentEvents.count - Self.eventKeep) }
    }

    // MARK: 시험용

    /// 차를 x 에 똑바로 세운 채 달리기 시작한다(10 km 근처 넘침 시험 — 출발 x · 거리 0 은 그대로라 거리가 바로 그만큼 뛴다).
    package mutating func startForTesting(placingCarAt x: Int64) {
        car.placeUpright(at: x, terrain: terrain)
        car.maxX = x
        resetCamera()
        previousPose = pose
        phase = .running
    }
}

// MARK: - 하루 한 코스(설계서 §2.6, 결정 D3)

/// 오늘의 코스 씨앗 = 서울(Asia/Seoul) 날짜 정수 yyyymmdd. `running` 에 들어가는 순간의 기기 시계로 정한다 — 판 중에 자정이
/// 지나도 그 판은 처음 코스 그대로(`HillGame.setCourseSeed` 는 시작 전에만 듣는다).
package enum HillCourse {
    /// 새 앱이 쓰는 코스(12-18 묘기 코스 · #d_PZX2vbgQZGea). 옛 앱 · 골든은 `.classic`.
    package static let current: HillGame.Course = .stunt
    /// 1:1 판 번호(서버 `hill_duel_terrain_version()` · `hill_duel_physics_version()` 과 같아야 판이 선다).
    /// 고전 = 1 · 1, 묘기 코스 = 2 · 2(조각 · 공중 돌기 · 고리가 바뀌어 옛 앱과 한 판을 못 한다).
    package static var terrainVersion: Int { current == .stunt ? 2 : HillTerrain.hillTerrainVersion }
    package static var physicsVersion: Int { current == .stunt ? 2 : HillCar.hillPhysicsVersion }
    package static let timeZoneIdentifier = "Asia/Seoul"

    /// 2026-12-06 → 20261206.
    package static func seed(year: Int, month: Int, day: Int) -> UInt64 {
        UInt64(year * 10_000 + month * 100 + day)
    }

    /// 그 순간의 서울 날짜 씨앗.
    package static func seed(for date: Date) -> UInt64 {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 9 * 3_600)!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return seed(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }
}
