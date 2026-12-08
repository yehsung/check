// 원본: 없음 — 아잉 언덕 드라이브 골든 생성 시험(설계서 .claude/minigames-1206/hill/SPEC-v0.1.md §3.10 다섯 묶음:
// ① 사분면 표 ② 지형 ③ 결정성 대본 ④ 커피 ⑤ 입력 테이프 — 그리고 게임 층 혼자 · 1:1). 원본 엔진:
// Sources/CheckCore/HillFixed.swift · HillTerrain.swift · HillCar.swift · HillGame.swift.
// Kotlin 짝: multiplatform/core/rules/src/commonTest/kotlin/com/yehsung/aingcheck/core/rules/minigame/hill/HillGoldenTest.kt
//
// 이 파일은 엔진을 **돌려서** 값을 낸다(기준값을 베끼지 않는다). 입력을 만드는 규칙(대본 · 로봇 테이프 · 무작위 입력 열 ·
// 정수 운전 규칙 · 흐름 연산)은 여기에만 있고, Kotlin 은 골든의 spec 글자를 보고 같은 입력을 다시 만든다.
// 1:1 골든 이름은 `duel*` 로 시작한다 — 혼자 판 노출 증거(MiniGameExposure)에 섞이지 않게(지도 android-minigame §4-2).
import CheckGoldenSupport
import CryptoKit
import Foundation
import Testing
@testable import CheckCore

@Suite("GoldenExport games-tetris-minigame — 아잉 언덕 드라이브(규칙표 · 지형 · 차 대본 · 한 판 · 1:1)")
struct GoldenExportHill {
    static let fixedSource = "Sources/CheckCore/HillFixed.swift"
    static let terrainSource = "Sources/CheckCore/HillTerrain.swift"
    static let carSource = "Sources/CheckCore/HillCar.swift"
    static let gameSource = "Sources/CheckCore/HillGame.swift"
    static let allSources = [fixedSource, terrainSource, carSource, gameSource]

    // MARK: - 도우미(Kotlin HillGoldenTest 와 같은 정의)

    /// 정수 열 → 공백으로 이은 10진 글자.
    static func line(_ values: [Int64]) -> GoldenJSON { .string(values.map(String.init).joined(separator: " ")) }
    static func line(_ values: [Int]) -> GoldenJSON { Self.line(values.map(Int64.init)) }
    /// 64비트 열 → 공백으로 이은 "0x…" 글자.
    static func hexLine(_ values: [UInt64]) -> GoldenJSON { .string(values.map(GoldenBits.hex64).joined(separator: " ")) }

    /// FNV-1a 64 로 Int64 열을 접는다(값마다 작은 끝부터 8바이트).
    static func fnv(_ fields: [Int64]) -> UInt64 {
        var h = GoldenFNV1a64()
        for f in fields { h.add(UInt64(bitPattern: f)) }
        return h.value
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func eventText(_ e: HillGame.Event) -> String {
        let body: String
        switch e.kind {
        case .coffee(let i): body = "coffee:\(i)"
        case .coffeeMissed(let i): body = "missed:\(i)"
        case .landing(let cm): body = "landing:\(cm)"
        case .crash: body = "crash:0"
        case .respawn: body = "respawn:0"
        case .stage(let s): body = "stage:\(s.rawValue)"
        case .ended(let r): body = "end:\(r.rawValue)"
        }
        return "\(e.seq)@\(e.tick):\(body)"
    }

    static let eventSpec: GoldenJSON =
        "사건 하나 = seq@tick:종류:값 (공백으로 잇는다). 종류: coffee(컵 번호) · missed(컵 번호) · landing(cm/s) · crash(0) · respawn(0) · stage(0 평지 1 언덕 2 가파른) · end(0 넘어짐 1 커피 2 코스 끝 3 결승 4 3분 5 그만두기)"

    /// 차 18칸 + 걸음 · 닿은 바퀴 수 · 공중 · 넘어짐.
    static func carRow(_ car: HillCar) -> [Int64] {
        car.fingerprintFields + [Int64(car.tick), Int64(car.contacts), car.airborne ? 1 : 0, car.crashed ? 1 : 0]
    }

    static let carFieldsSpec: GoldenJSON =
        "차 행 = cx cy cvx cvy a w fuel maxX 뒤(x y vx vy psi) 앞(x y vx vy psi) tick contacts airborne(1/0) crashed(1/0) — 22칸"
    static let gameFieldsSpec: GoldenJSON =
        "판 지문 = 차 18칸(cx … 앞 psi) + phase(0 시작 전 1 달림 2 끝 연출 3 결과) overLeft tick score nextCoffee emptyTicks stillTicks wob wobV camX camY zoom respawnTicksLeft rearSpin frontSpin eventCount — 34칸(HillGame.fingerprintFields)"

    // MARK: - 입력 규칙

    /// §3.10 결정성 대본: 걸음 k(0부터) 에서 (k/90)%4==3 이면 브레이크 아니면 가속.
    static func scriptedBrake(_ k: Int) -> Bool { (k / 90) % 4 == 3 }

    /// 시제품 로봇(`run1.bot`)이 씨앗 20261206 에서 60초 동안 낸 입력(코드, 걸음 수). 1 가속 · 0 뗌.
    static let robotTape: [(code: Int, count: Int)] = [
        (1, 1), (0, 3), (1, 4759), (0, 11), (1, 233), (0, 53), (1, 1451), (0, 22), (1, 42), (0, 48), (1, 393), (0, 20), (1, 164),
    ]

    /// 무작위 입력 꼴: (한 덩이 최대 길이, 고르기 경계 셋) — 섞음 · 가속 위주 · 뒤로 위주 · 1~6걸음마다 바꿈.
    static let randomStyles: [(maxLen: UInt64, b0: UInt64, b1: UInt64, b2: UInt64)] = [
        (120, 20, 65, 90), (200, 10, 90, 100), (200, 10, 25, 95), (6, 25, 50, 75),
    ]
    static let randomScriptKey: UInt64 = 0xC0FFEE

    /// 입력 코드 열: 0 뗌 · 1 가속 · 2 브레이크 · 3 둘 다.
    static func randomTape(key: UInt64, style: Int, steps: Int) -> [Int] {
        let s = randomStyles[style]
        var out: [Int] = []
        out.reserveCapacity(steps + 200)
        var k: UInt64 = 0
        while out.count < steps {
            let r = HillFixed.mix64(key &+ 0x9E37_79B9_7F4A_7C15 &* (k + 1))
            k += 1
            let pick = (r >> 32) % 100
            let code = pick < s.b0 ? 0 : (pick < s.b1 ? 1 : (pick < s.b2 ? 2 : 3))
            out += Array(repeating: code, count: Int(1 + r % s.maxLen))
        }
        return Array(out.prefix(steps))
    }

    static let randomTapeSpec: GoldenJSON =
        "입력 열: k = 0,1,2,… 마다 r = mix64(key + 0x9E3779B97F4A7C15 · (k + 1)) (64비트 감기), pick = (r >>> 32) % 100, 길이 = 1 + r % maxLen, 코드 = pick < b0 ? 0 : pick < b1 ? 1 : pick < b2 ? 2 : 3 — 걸음 수만큼 채우고 넘친 꼬리는 자른다. 꼴(maxLen b0 b1 b2): 0 = 120 20 65 90 · 1 = 200 10 90 100 · 2 = 200 10 25 95 · 3 = 6 25 50 75. 코드 비트: 1 가속 · 2 브레이크"

    /// 골든용 정수 운전 규칙: 공중 ±10° 맞춤, 땅에서 25° 넘게 들리면 브레이크 · 15° 넘으면 뗌.
    static func integerPolicy(_ car: HillCar) -> (gas: Bool, brake: Bool) {
        var a = car.a
        if a >= HillFixed.turn / 2 { a -= HillFixed.turn }
        let deg = HillFixed.turn / 360
        if car.airborne {
            if a > 10 * deg { return (false, true) }
            if a < -10 * deg { return (true, false) }
            return (false, false)
        }
        if a > 25 * deg { return (false, true) }
        if a > 15 * deg { return (false, false) }
        return (true, false)
    }

    // MARK: - hill/rules (① 사분면 표 · ④ 커피 · 상수 · 연산 · 해시 · 하루 코스 · 걸음 단위)

    @Test("hill/rules — 상수 · 사분면 표(①) · 방향 · 정수 연산 · 해시 · 커피(④) · 하루 코스 · 걸음 단위 · 단계 · 각 차")
    func rules() {
        var cases: [GoldenJSON] = []
        cases.append([
            "id": "constants",
            "hillTerrainVersion": .int(HillTerrain.hillTerrainVersion), "hillPhysicsVersion": .int(HillCar.hillPhysicsVersion),
            "one": .int(Int(HillFixed.one)), "turn": .int(Int(HillFixed.turn)), "quarter": .int(Int(HillFixed.quarter)),
            "radiansToTurnUnits": .int(Int(HillFixed.radiansToTurnUnits)),
            "node": .int(Int(HillTerrain.node)), "flatEnd": .int(Int(HillTerrain.flatEnd)), "rampEnd": .int(Int(HillTerrain.rampEnd)),
            "octaveSpan": Self.line(HillTerrain.octaveSpan), "octaveMinAmp": Self.line(HillTerrain.octaveMinAmp),
            "octaveMaxAmp": Self.line(HillTerrain.octaveMaxAmp), "difficultyX": Self.line(HillTerrain.difficultyX),
            "difficultyD": Self.line(HillTerrain.difficultyD),
            "car": Self.line([
                HillCar.gravityPerStep, HillCar.invBodyMass, HillCar.invBodyInertia, HillCar.invWheelMass, HillCar.wheelRadius,
                HillCar.rearAnchorX, HillCar.frontAnchorX, HillCar.anchorY, HillCar.restLength, HillCar.travelMin, HillCar.travelMax,
                HillCar.springY, HillCar.damperY, HillCar.springX, HillCar.damperX, HillCar.bumpStop, HillCar.tireFriction,
                HillCar.rimSpeedMax, HillCar.motorAccel, HillCar.brakeDecel, HillCar.reverseAccel, HillCar.reverseSpeedMax,
                HillCar.motorReaction, HillCar.airTiltAccel, HillCar.airTiltMax, HillCar.rollResistance, HillCar.airDrag,
                HillCar.angularDamping, HillCar.vmaxPerStep, HillCar.vyMaxPerStep, HillCar.slop, HillCar.correction,
                HillCar.bodyFriction, HillCar.third, HillCar.headX, HillCar.headY, HillCar.headRadius, Int64(HillCar.fuelFull),
                HillCar.startX, HillCar.startBodyLift, HillCar.startWheelGap,
            ]),
            "probeX": Self.line(HillCar.probeX), "probeY": Self.line(HillCar.probeY), "probeRadius": Self.line(HillCar.probeRadius),
            "game": Self.line([
                HillGame.maxScore, HillGame.serverSecondsPerMeterNumerator, HillGame.serverSecondsPerMeterDenominator,
                HillGame.stepsPerSecond, HillGame.unitsPerStep, HillGame.maxStepUnits, HillGame.crashHoldTicks,
                HillGame.outOfCoffeeHoldTicks, HillGame.courseEndHoldTicks, HillGame.goalHoldTicks, HillGame.timeUpHoldTicks,
                HillGame.stillTicksToEnd, HillGame.emptyTicksToEnd, HillGame.fuelWarningTicks, HillGame.pixelsPerMeterAtZoomOne,
                HillGame.screenAnchorX, HillGame.screenAnchorY, HillGame.landingEventMinCentimetersPerSecond,
                HillGame.duelRespawnTicks, HillGame.skyBlendMeters, HillGame.eventKeep,
            ]),
            "game64": Self.line([
                HillGame.stillSpeedPerStep, HillGame.coffeeReach, HillGame.coffeeBelow, HillGame.coffeeAbove, HillGame.coffeeLift,
                HillGame.cameraLeadSeconds, HillGame.cameraLeadMin, HillGame.cameraLeadMax, HillGame.cameraZoomDepth,
                HillGame.cameraZoomSpeed, HillGame.cameraCarLift, HillGame.cameraAhead, HillGame.cameraGroundLift,
                HillGame.wobbleSpring, HillGame.wobbleDamping, HillGame.wobbleKick, HillGame.wobbleLimit, HillGame.wheelSpinPerMeter,
                HillGame.duelRespawnBack,
            ]),
            "stageStartMeters": Self.line(HillGame.stageStartMeters), "skyThresholdMeters": Self.line(HillGame.skyThresholdMeters),
            "duelStandard": Self.line([1_000, 21_600] as [Int]),
        ])

        // ① 사분면 표.
        let table = HillFixed.quarterTable
        let sha = Self.sha256Hex(table.map(String.init).joined(separator: ","))
        #expect(sha == "f79b5b58af6d2bc851945e0d19ebf230aba07d15371f48f93314fe8dbff9c932", "사분면 표가 설계서 §3.3 과 다르다")
        cases.append([
            "id": "quarter-table", "count": .int(table.count), "fnv": .hex64(Self.fnv(table)),
            "samples": Self.line(stride(from: 0, to: table.count, by: 64).map { table[$0] }), "sha256": .string(sha),
        ])

        // 방향: 특별한 각 + 한 바퀴를 고르게(음수 · 한 바퀴 넘는 각 포함 — 마스크는 함수 안).
        let angles: [Int64] = [0, 1, 4_095, 4_096, 4_097, 1 << 21, HillFixed.quarter - 1, HillFixed.quarter, HillFixed.quarter + 1,
                               HillFixed.quarter + 12_345, HillFixed.turn / 2, 12_345_678, HillFixed.turnMask, HillFixed.turn,
                               HillFixed.turn + 5, -1, -4_096, -HillFixed.quarter, -12_345_678, (1 << 40) + 3, -(1 << 40) - 7]
        let sweep = (0..<160).map { Int64($0) * 104_859 + Int64(($0 * 7_919) % 4_096) }
        cases.append([
            "id": "directions", "angles": Self.line(angles),
            "dirY": Self.line(angles.map(HillFixed.dirY)), "dirX": Self.line(angles.map(HillFixed.dirX)),
            "sweepCount": .int(sweep.count), "sweepFnv": .hex64(Self.fnv(sweep.flatMap { [HillFixed.dirY($0), HillFixed.dirX($0)] })),
        ])

        // 정수 연산 — 곱 · 나눗셈은 a 행 우선 × b.
        let aValues: [Int64] = [0, 1, -1, 7, -7, 8_388_607, -8_388_609, 16_777_216, -25_165_825, 7_046_431, -15_938_355, 123_456_789,
                                -987_654_321, 50_331_648_000, -50_331_648_001]
        let bValues: [Int64] = [1, -1, 3, -3, 16_777_216, -16_777_216, 2_670_177, 8_388_608, 83_886_080, -167_772_160]
        var mul: [Int64] = []
        var tdiv: [Int64] = []
        var fdivq: [Int64] = []
        var floorDiv: [Int64] = []
        for a in aValues {
            for b in bValues {
                mul.append(HillFixed.fmul(a, b))
                tdiv.append(HillFixed.tdiv(a, b))
                fdivq.append(HillFixed.fdivq(a, b))
                if b > 0 { floorDiv.append(HillFixed.floorDiv(a, b)) }
            }
        }
        let roots: [Int64] = [-5, 0, 1, 2, 3, 4, 15, 16, 17, 99, 1 << 20, (1 << 40) + 12_345, 70_368_744_177_663, 281_474_976_710_656,
                              4_611_686_018_427_387_903, Int64.max]
        cases.append([
            "id": "ops", "a": Self.line(aValues), "b": Self.line(bValues),
            "fmul": Self.line(mul), "tdiv": Self.line(tdiv), "fdivq": Self.line(fdivq), "floorDiv": Self.line(floorDiv),
            "roots": Self.line(roots), "intRoot": Self.line(roots.map(HillFixed.intRoot)),
        ])

        // 해시: mix64 · rndSigned(씨앗 × 옥타브 × 마디 — 음수 마디 포함).
        let mixIn: [UInt64] = [0, 1, 42, 0x9E37_79B9_7F4A_7C15, .max, 0x8000_0000_0000_0000, 20_261_206]
        let seeds: [UInt64] = [20_261_206, 0, .max, 0x8000_0000_0000_0005]
        let indexes: [Int64] = [-3, -1, 0, 1, 2, 1_000, 1 << 40]
        var signed: [Int64] = []
        for seed in seeds { for o in 0..<4 { for i in indexes { signed.append(HillFixed.rndSigned(seed: seed, octave: o, index: i)) } } }
        cases.append([
            "id": "hash", "mixIn": Self.hexLine(mixIn), "mix64": Self.hexLine(mixIn.map(HillFixed.mix64)),
            "seeds": Self.hexLine(seeds), "indexes": Self.line(indexes), "rndSigned": Self.line(signed),
        ])

        // ④ 커피: 컵 거리 28개 · 씨앗 20261206 의 세계 좌표(x y 짝).
        let coffeeGame = HillGame(seed: 20_261_206)
        #expect(HillGame.coffeeMeters.count == 28)
        cases.append([
            "id": "coffee", "seed": .hex64(20_261_206), "meters": Self.line(HillGame.coffeeMeters),
            "world": Self.line(HillGame.coffeeMeters.indices.flatMap { i -> [Int64] in
                let w = coffeeGame.coffeeWorld(index: i)
                return [w.x, w.y]
            }),
        ])

        // 하루 코스: 서울 날짜 yyyymmdd(1990 년 뒤는 서울이 언제나 UTC+9 — 기기 tz 표에 기대지 않는다).
        let seoulMidnight: Int64 = 1_796_482_800   // 2026-12-06 00:00 서울 = 2026-12-05 15:00 UTC
        let epochs: [Int64] = [946_684_800, 946_652_399, 946_652_400, 1_709_218_799, 1_709_218_800, 1_709_305_199,
                               seoulMidnight - 1, seoulMidnight, seoulMidnight + 86_399, seoulMidnight + 86_400,
                               1_798_642_799, 1_798_642_800, 4_102_412_400, 4_107_509_999, 4_107_510_000, 2_147_483_647, 4_133_948_399]
        cases.append([
            "id": "course", "epochSeconds": Self.line(epochs),
            "seeds": Self.line(epochs.map { Int64(HillCourse.seed(for: Date(timeIntervalSince1970: TimeInterval($0)))) }),
            "ymd": Self.line([Int64(HillCourse.seed(year: 2026, month: 12, day: 6)), Int64(HillCourse.seed(year: 1999, month: 1, day: 31))]),
        ])

        // 걸음 단위 · 단계 · 각 차.
        let nanos: [Int64] = [-5, 0, 1, 4_166, 4_167, 8_333_333, 8_333_334, 13_888_889, 16_666_667, 33_333_333, 41_666_667,
                              999_999_999, 1_000_000_000, 5_000_000_000]
        let meters = [-1, 0, 199, 200, 999, 1_000, 9_999, 10_000]
        let deltaPairs: [Int64] = [0, 0, 0, 100, 100, 0, 16_000_000, 500_000, 500_000, 16_000_000, 0, 8_388_608, 8_388_608, 0,
                                   -5, 16_777_300, 12_345_678, -12_345_678]
        cases.append([
            "id": "time", "nanoseconds": Self.line(nanos), "units": Self.line(nanos.map { HillGame.units(nanoseconds: $0) }),
            "meters": Self.line(meters), "stage": Self.line(meters.map { HillGame.Stage.forDistance($0).rawValue }),
            "deltaPairs": Self.line(deltaPairs),
            "angleDelta": Self.line(stride(from: 0, to: deltaPairs.count, by: 2).map {
                HillGame.Pose.angleDelta(from: deltaPairs[$0], to: deltaPairs[$0 + 1])
            }),
        ])

        goldenEmit(GoldenFile(
            golden: "hill/rules",
            equivalence: .bit,
            swiftSources: Self.allSources,
            spec: [
                "numbers": "모든 값은 Int64 Q24(1.0 = 2^24). 줄 칸은 공백으로 이은 10진, 64비트 무부호 값은 0x 16자리",
                "car": "HillCar 상수 차례: gravityPerStep invBodyMass invBodyInertia invWheelMass wheelRadius rearAnchorX frontAnchorX anchorY restLength travelMin travelMax springY damperY springX damperX bumpStop tireFriction rimSpeedMax motorAccel brakeDecel reverseAccel reverseSpeedMax motorReaction airTiltAccel airTiltMax rollResistance airDrag angularDamping vmaxPerStep vyMaxPerStep slop correction bodyFriction third headX headY headRadius fuelFull startX startBodyLift startWheelGap",
                "game": "HillGame 정수 상수 차례: maxScore serverSecondsPerMeterNumerator serverSecondsPerMeterDenominator stepsPerSecond unitsPerStep maxStepUnits crashHoldTicks outOfCoffeeHoldTicks courseEndHoldTicks goalHoldTicks timeUpHoldTicks stillTicksToEnd emptyTicksToEnd fuelWarningTicks pixelsPerMeterAtZoomOne screenAnchorX screenAnchorY landingEventMinCentimetersPerSecond duelRespawnTicks skyBlendMeters eventKeep",
                "game64": "HillGame Q24 상수 차례: stillSpeedPerStep coffeeReach coffeeBelow coffeeAbove coffeeLift cameraLeadSeconds cameraLeadMin cameraLeadMax cameraZoomDepth cameraZoomSpeed cameraCarLift cameraAhead cameraGroundLift wobbleSpring wobbleDamping wobbleKick wobbleLimit wheelSpinPerMeter duelRespawnBack",
                "quarter-table": "QT[i] = round(sin(i/1024 · π/2) · 2^24), i = 0…1024 — 글자로 박은 상수. fnv = 1,025칸 FNV · samples = QT[0], QT[64], … QT[1024] · sha256 = 쉼표로 이은 10진 문자열",
                "directions": "dirY(a): a &= 2^24−1; idx = a >> 12; frac = a & 4095; quad = idx >> 10; j = idx & 1023; 사분면별 (s0, s1) = (QT[j], QT[j+1]) · (QT[1024−j], QT[1023−j]) · (−QT[j], −QT[j+1]) · (−QT[1024−j], −QT[1023−j]); s0 + (((s1 − s0) · frac) >> 12). dirX(a) = dirY(a + 2^22). 각은 마스크 전 값 그대로 넘긴다. angles 는 특별한 각(값 그대로), sweep = i·104859 + (i·7919)%4096 (i = 0…sweepCount−1) 의 (dirY, dirX) 짝을 차례로 FNV",
                "ops": "fmul = (a·b) >> 24(산술, 내림) · tdiv = 0 쪽 자르기 · fdivq = (a·2^24)/b · floorDiv(b > 0) = 내림 나눗셈(b > 0 인 b 만) · intRoot = 비트 단위 정수 제곱근(0 이하 0). 표는 a 행 우선 × b",
                "hash": "mix64 = SplitMix64 섞기(감기, 논리 밀기) · h3 = mix64(mix64(seed + 0x9E3779B97F4A7C15·(o+1) + 0xD1B54A32D192ED03·index)) · rndSigned = ((h3 >>> 39) & 0x1FFFFFF) − 2^24. 표는 씨앗 × 옥타브 0…3 × indexes",
                "coffee": "컵 거리 m(150, 간격 min(180 + 20n, 420), 10,000 m 안) · world = 컵마다 (출발 x + 거리·2^24, G(x) + 0.55 m)",
                "course": "서울 날짜 yyyymmdd 정수 = 씨앗. epochSeconds 는 UTC 초 — 서울은 UTC+9 고정(1990 년 뒤)",
                "time": "units(ns) = (clamp(ns, 0, 10^9) · 12 + 50,000) / 100,000 · Stage.forDistance(m) · Pose.angleDelta(from, to) — deltaPairs 는 (from, to) 짝",
            ],
            cases: cases
        ))
    }

    // MARK: - hill/terrain (② 지형)

    static let terrainSeeds: [(String, UInt64)] = [
        ("day-20261206", 20_261_206), ("one", 1), ("answer", 42), ("high-bit-5", 0x8000_0000_0000_0005),
    ]

    @Test("hill/terrain — 씨앗 넷 × 마디 0…2,000(50칸마다) · 음수 마디 · H(0…8000) 접기 · 땅 높이 · 어려움 · 부드러움 · 가장 가까운 점")
    func terrain() {
        var cases: [GoldenJSON] = []
        let groundX: [Int64] = [-67_108_864, -1, 0, 67_108_864, 201_326_592, 201_326_593, 400_000_000, 671_088_640,
                                1_006_632_960 + 1_234_567, 3_355_443_200 + 7_654_321, 16_777_216_000 + 333, 50_331_648_000 + 99_999,
                                167_772_160_000 + 4_242]
        for (id, seed) in Self.terrainSeeds {
            let t = HillTerrain(seed: seed)
            let span = (0...8_000).map { t.nodeHeight(Int64($0)) }
            cases.append([
                "id": .string(id), "seed": .hex64(seed),
                "nodes": Self.line(stride(from: Int64(0), through: 2_000, by: 50).map { t.nodeHeight($0) }),
                "negative": Self.line((Int64(-20) ... -1).map { t.nodeHeight($0) }),
                "spanFnv": .hex64(Self.fnv(span)),
                "groundX": Self.line(groundX), "ground": Self.line(groundX.map { t.ground(at: $0) }),
                "heightRaw": Self.line(groundX.map { t.height(atRaw: $0) }),
            ])
        }
        let day = HillTerrain(seed: 20_261_206)
        let daySpan = (0...8_000).map { day.nodeHeight(Int64($0)) }
        let spanSha = String(Self.sha256Hex(daySpan.map(String.init).joined(separator: ",")).prefix(16))
        #expect(spanSha == "cae968d90b593efa" && day.nodeHeight(200) == -31_901_168 && day.nodeHeight(2_000) == -190_361_974,
                "지형이 설계서 §3.5 확인값과 다르다")
        cases.append(["id": "spec", "seed": .hex64(20_261_206), "sha256Prefix16": .string(spanSha),
                      "h200": .int(Int(day.nodeHeight(200))), "h2000": .int(Int(day.nodeHeight(2_000)))])

        let dx: [Int64] = [-5, 0, 1, 1_006_632_960, 2_000_000_000, 3_355_443_200, 5_000_000_000, 10_066_329_600, 20_000_000_000,
                           25_165_824_000, 40_000_000_000, 50_331_648_000, 90_000_000_000]
        let ts: [Int64] = [-1, 0, 1, 4_194_304, 8_388_608, 12_582_912, 16_777_215, 16_777_216]
        cases.append(["id": "difficulty", "x": Self.line(dx), "d": Self.line(dx.map(HillTerrain.difficulty(at:))),
                      "t": Self.line(ts), "smooth": Self.line(ts.map(HillTerrain.smooth))])

        // 가장 가까운 점: (씨앗 번호, cx, cy, r) — 땅 속 · 닿음 · 안 닿음 · 하늘 · 음수 x · 마디 바로 위.
        var probes: [(Int, Int64, Int64, Int64)] = []
        let terrains = Self.terrainSeeds.map { HillTerrain(seed: $0.1) }
        let xs: [Int64] = [1_682_754_765, 3_451_073_331, 8_591_612_314, 16_777_216_000, -40_000_000, 8_388_608 * 300, 25_165_824_123]
        let lifts: [Int64] = [-838_861, 0, 3_355_443, 7_000_000, 7_046_431, 10_066_330, 400_000_000]
        let radii: [Int64] = [HillCar.wheelRadius, 3_019_899, 5_368_709]
        for (n, x) in xs.enumerated() {
            for (m, lift) in lifts.enumerated() {
                let s = (n + m) % terrains.count
                probes.append((s, x, terrains[s].ground(at: x) + lift, radii[(n * 3 + m) % radii.count]))
            }
        }
        var rows: [Int64] = []
        var hits = 0
        for p in probes {
            let hit = terrains[p.0].closest(cx: p.1, cy: p.2, radius: p.3)
            if hit != nil { hits += 1 }
            rows += [Int64(p.0), p.1, p.2, p.3, hit == nil ? 0 : 1, hit?.nx ?? 0, hit?.ny ?? 0, hit?.depth ?? 0]
        }
        #expect(hits > 10 && hits < probes.count, "가장 가까운 점 탐침이 한쪽으로만 났다(\(hits)/\(probes.count))")
        cases.append(["id": "closest", "rows": Self.line(rows)])

        goldenEmit(GoldenFile(
            golden: "hill/terrain",
            equivalence: .bit,
            swiftSources: [Self.fixedSource, Self.terrainSource],
            spec: [
                "nodes": "H(i) = nodeHeight(i), i = 0, 50, …, 2000 · negative = H(−20 … −1) · spanFnv = FNV-1a 64(H(0) … H(8000), Int64 마다 작은 끝 8바이트)",
                "ground": "G(x) = ground(at: x) · heightRaw = height(atRaw: x)(마디 식 그대로, 12 m 이하 0 · 12~40 m 비례)",
                "spec": "설계서 §3.5 확인값(씨앗 20261206): H(0…8000) 를 쉼표로 이은 10진 sha256 앞 16자 · H(200) · H(2000)",
                "difficulty": "D(x) 꺾은선 · smooth(t) = fmul(fmul(t,t), 3·2^24 − 2t)",
                "closest": "행마다 8칸: 씨앗 번호(이 골든의 case 차례 0…3) cx cy r 닿음(1/0) nx ny depth — 안 닿으면 뒤 셋 0",
            ],
            cases: cases
        ))
    }

    // MARK: - hill/scripted (③ 결정성 대본 · ⑤ 로봇 테이프 · 무작위 대본 16)

    /// (씨앗, 출발 x, 꼴, 걸음, 채우기 간격). 음수 x · 0 m 넘나듦 · 10 km 너머 · 넘어진 뒤 오래 구르기를 덮는다.
    static let randomScripts: [(seed: UInt64, startX: Int64, style: Int, steps: Int, refill: Int)] = [
        (0, 67_108_864, 0, 4_000, 0), (1, 67_108_864, 1, 4_000, 0), (42, 67_108_864, 3, 4_000, 0),
        (20_261_206, 67_108_864, 0, 4_000, 2_000), (20_261_231, 67_108_864, 1, 6_000, 2_000),
        (0xFFFF_FFFF_FFFF_FFFF, 67_108_864, 0, 4_000, 0), (0x8000_0000_0000_0005, 67_108_864, 1, 4_000, 2_000),
        (0x0123_4567_89AB_CDEF, 67_108_864, 2, 4_000, 0), (7, -503_316_480, 2, 3_000, 0), (20_261_206, -5_033_165, 3, 3_000, 0),
        (20_261_206, 166_933_299_200, 1, 3_000, 0), (0x8000_0000_0000_0005, 167_763_783_737, 0, 3_000, 0),
        (20_261_212, 33_554_432_000, 0, 4_000, 2_000), (20_261_201, 58_720_256_000, 1, 4_000, 2_000),
        (99, 224_311_378, 3, 3_000, 0), (20_261_206, 83_888_143_597, 2, 3_000, 0),
    ]

    @Test("hill/scripted — 결정성 대본(③ 씨앗 42, 120걸음마다) · 로봇 테이프(⑤ 60초) · 무작위 입력 대본 16개(넘어져도 끝까지)")
    func scripted() {
        var cases: [GoldenJSON] = []

        // ③ 결정성 대본.
        let terrain42 = HillTerrain(seed: 42)
        var car = HillCar(terrain: terrain42)
        var rows: [UInt64] = []
        for k in 0..<(120 * 40) {
            let brake = Self.scriptedBrake(k)
            car.step(gas: !brake, brake: brake, terrain: terrain42)
            if car.tick % 120 == 0 { rows.append(Self.fnv([Int64(car.tick)] + car.fingerprintFields)) }
            if car.crashed { break }
        }
        let hash16 = String(Self.sha256Hex(car.fingerprintFields.map(String.init).joined(separator: ",")).prefix(16))
        #expect(hash16 == "5b0d4014e643edba" && car.distanceMeters == 334 && car.tick == 3_652, "결정성 대본이 설계서 §3.10 과 다르다")
        cases.append([
            "id": "scripted", "seed": .hex64(42), "maxSteps": 4_800, "every": 120, "rows": Self.hexLine(rows),
            "final": Self.line(Self.carRow(car)), "distM": .int(car.distanceMeters), "sha256Prefix16": .string(hash16),
        ])

        // ⑤ 로봇 테이프(차만 + 시제품 줍기 규칙).
        let day = HillTerrain(seed: 20_261_206)
        car = HillCar(terrain: day)
        var refills: [Int] = []
        var marks: [UInt64] = []
        var cup = 0
        for run in Self.robotTape {
            for _ in 0..<run.count {
                car.step(gas: run.code & 1 != 0, brake: run.code & 2 != 0, terrain: day)
                if cup < HillGame.coffeeMeters.count, car.cx >= Int64(HillGame.coffeeMeters[cup] + 4) * HillFixed.one {
                    car.fuel = HillCar.fuelFull
                    cup += 1
                    refills.append(car.tick)
                }
                if car.tick % 600 == 0 { marks.append(Self.fnv(Self.carRow(car))) }
            }
        }
        #expect(car.tick == 7_200 && !car.crashed && refills.count >= 3, "로봇 테이프가 60초를 다 못 갔다")
        cases.append([
            "id": "tape", "seed": .hex64(20_261_206),
            "tape": .string(Self.robotTape.map { "\($0.code)x\($0.count)" }.joined(separator: " ")),
            "refills": Self.line(refills), "every600": Self.hexLine(marks), "final": Self.line(Self.carRow(car)), "distM": .int(car.distanceMeters),
        ])

        // 무작위 입력 대본 16개.
        var finals = Set<UInt64>()
        var longRolls = 0
        for (i, s) in Self.randomScripts.enumerated() {
            let terrain = HillTerrain(seed: s.seed)
            var c = HillCar(terrain: terrain, startX: s.startX)
            var firstCrash = 0
            var every: [UInt64] = []
            var codes = [0, 0, 0, 0]
            for code in Self.randomTape(key: Self.randomScriptKey &+ UInt64(i), style: s.style, steps: s.steps) {
                codes[code] += 1
                c.step(gas: code & 1 != 0, brake: code & 2 != 0, terrain: terrain)
                if s.refill > 0 && c.tick % s.refill == 0 { c.fuel = HillCar.fuelFull }
                if c.crashed && firstCrash == 0 { firstCrash = c.tick }
                if c.tick % 1_000 == 0 { every.append(Self.fnv(Self.carRow(c))) }
            }
            finals.insert(Self.fnv(Self.carRow(c)))
            if firstCrash > 0 && s.steps - firstCrash > 1_000 { longRolls += 1 }
            cases.append([
                "id": .string("random-\(i)"), "seed": .hex64(s.seed), "key": .hex64(Self.randomScriptKey &+ UInt64(i)),
                "startX": .int(Int(s.startX)), "style": .int(s.style), "steps": .int(s.steps), "refill": .int(s.refill),
                "codes": Self.line(codes), "every1000": Self.hexLine(every), "final": Self.line(Self.carRow(c)),
                "distM": .int(c.distanceMeters), "firstCrash": .int(firstCrash),
            ])
        }
        #expect(finals.count == Self.randomScripts.count, "무작위 대본 끝이 겹친다 — 입력이 차에 안 닿는다")
        #expect(longRolls >= 5, "넘어진 뒤 오래 구르는 대본이 모자라다(\(longRolls))")

        goldenEmit(GoldenFile(
            golden: "hill/scripted",
            equivalence: .bit,
            swiftSources: [Self.fixedSource, Self.terrainSource, Self.carSource, Self.gameSource],
            spec: [
                "car": Self.carFieldsSpec,
                "scripted": "설계서 §3.10 결정성 대본: HillCar(지형 씨앗 42) 에서 걸음 k(0부터) 마다 (k/90)%4==3 이면 브레이크 아니면 가속, 최대 4,800걸음, 걸음 뒤 crashed 면 멈춤. rows = tick%120==0 인 걸음 뒤 FNV(tick + 차 18칸) · final = 끝 차 행(22칸) · sha256Prefix16 = 끝 18칸을 쉼표로 이은 10진 sha256 앞 16자",
                "tape": "씨앗 20261206 HillCar 에 '코드x개수' 입력(1 가속 · 0 뗌). 걸음마다 뒤: 다음 컵 cup < 28 이고 cx ≥ (coffeeMeters[cup] + 4)·2^24 면 fuel = 3600, cup += 1(refills 에 tick). tick%600==0 이면 every600 에 FNV(차 행 22칸)",
                "random": Self.randomTapeSpec,
                "random-n": "HillCar(씨앗, startX) 에 입력 열(key, style, steps) — 넘어져도 끝까지 돈다. 걸음 뒤 refill > 0 이고 tick%refill==0 이면 fuel = 3600. firstCrash = 처음 crashed 인 tick(없으면 0). every1000 = tick%1000==0 마다 FNV(차 행 22칸) · codes = 코드 0…3 의 걸음 수",
                "fnv": "FNV-1a 64 — Int64 값마다 작은 끝부터 8바이트(GoldenFNV1a64)",
            ],
            cases: cases
        ))
    }

    // MARK: - 판 돌리기(게임 층)

    struct GameRun {
        var game: HillGame
        var marks: [UInt64] = []
        var events: [String] = []
        var steps = 0
        /// 걸음마다 화면 · 1:1 방송이 읽는 파생 값(`hudFields`)을 접은 FNV.
        var hud = GoldenFNV1a64()
    }

    /// 화면(연료 막대 · 다음 커피 · 남은 시간) 과 1:1 방송(`st`) 이 읽는 파생 값 — 판 지문에 없는 것만. 걸음마다 접는다.
    static func hudFields(_ g: HillGame) -> [Int64] {
        [Int64(g.distanceMeters), Int64(g.fuel), Int64(g.fuelPermille), g.isFuelLow ? 1 : 0, Int64(g.metersToNextCoffee ?? -1),
         Int64(g.duelStatus.rawValue), Int64(g.duelTicksLeft ?? -1), g.isPlaying ? 1 : 0, g.isGameOver ? 1 : 0, g.respawnX,
         Int64(g.crashCount), Int64(g.stage.rawValue)]
    }

    static let hudSpec: GoldenJSON =
        "hud 칸 = distanceMeters fuel fuelPermille isFuelLow(1/0) metersToNextCoffee(없으면 −1) duelStatus(0 달림 1 다시 출발 기다림 2 커피 끝 3 결승) duelTicksLeft(혼자 판 −1) isPlaying(1/0) isGameOver(1/0) respawnX crashCount stage — 12칸. 판 돌리기는 걸음마다(사건 꺼낸 뒤), 흐름은 연산마다 이 칸을 FNV 하나에 접어 hud 에 · 끝 판의 칸은 hudFinal 에"

    /// 판 하나를 결과(또는 걸음 한도)까지: action() 뒤, 달리는 동안만 규칙이 입력을 정한다 · 매 걸음 사건을 꺼낸다.
    static func runPolicy(_ start: HillGame, limit: Int, every: Int, policy: (HillCar) -> (gas: Bool, brake: Bool)) -> GameRun {
        var run = GameRun(game: start)
        run.game.action()
        var lastSeq = run.game.eventCount
        while run.game.phase != .result && run.game.tick < limit {
            if run.game.phase == .running {
                let input = policy(run.game.car)
                run.game.setControls(gas: input.gas, brake: input.brake)
            }
            run.game.step()
            run.steps += 1
            for e in run.game.events(after: lastSeq) { run.events.append(Self.eventText(e)); lastSeq = e.seq }
            for f in Self.hudFields(run.game) { run.hud.add(UInt64(bitPattern: f)) }
            if run.game.phase == .running && run.game.tick % every == 0 { run.marks.append(Self.fnv(run.game.fingerprintFields)) }
        }
        return run
    }

    /// 무작위 입력 판: action() 뒤 입력 열의 코드마다(결과면 멈춤) setControls → step. 1,000걸음마다 FNV(판 지문).
    static func runTape(_ start: HillGame, key: UInt64, style: Int, maxSteps: Int) -> GameRun {
        var run = GameRun(game: start)
        run.game.action()
        var lastSeq = run.game.eventCount
        for code in Self.randomTape(key: key, style: style, steps: maxSteps) {
            if run.game.phase == .result { break }
            run.game.setControls(gas: code & 1 != 0, brake: code & 2 != 0)
            run.game.step()
            run.steps += 1
            for e in run.game.events(after: lastSeq) { run.events.append(Self.eventText(e)); lastSeq = e.seq }
            for f in Self.hudFields(run.game) { run.hud.add(UInt64(bitPattern: f)) }
            if run.steps % 1_000 == 0 { run.marks.append(Self.fnv(run.game.fingerprintFields)) }
        }
        return run
    }

    static func gameCase(_ id: String, _ run: GameRun, extra: [String: GoldenJSON]) -> GoldenJSON {
        var fields: [String: GoldenJSON] = [
            "id": .string(id), "seed": .hex64(run.game.seed), "steps": .int(run.steps), "marks": Self.hexLine(run.marks),
            "events": .string(run.events.joined(separator: " ")), "final": Self.line(run.game.fingerprintFields),
            "score": .int(run.game.score), "endReason": .int(run.game.endReason?.rawValue ?? -1),
            "crashCount": .int(run.game.crashCount), "stage": .int(run.game.stage.rawValue),
            "hud": .hex64(run.hud.value), "hudFinal": Self.line(Self.hudFields(run.game)),
        ]
        fields.merge(extra) { $1 }
        return .object(fields)
    }

    // MARK: 흐름 연산(입력 API · 걸음 누적기 · 보간 장 · [다시] · 코스 바꾸기 · 그만두기)

    /// 연산 하나: fN = advance(units(nanoseconds: N)) · gAB = setControls(A, B) · r = releaseControls · x = action · q = interrupt ·
    /// sN = setCourseSeed(N) · t = step · z = 결과가 될 때까지 step(최대 50,000).
    static func apply(_ op: String, to game: inout HillGame) {
        let head = op.first!
        let rest = String(op.dropFirst())
        switch head {
        case "f": game.advance(units: HillGame.units(nanoseconds: Int64(rest)!))
        case "g": game.setControls(gas: rest.first == "1", brake: rest.last == "1")
        case "r": game.releaseControls()
        case "x": game.action()
        case "q": game.interrupt()
        case "s": game.setCourseSeed(UInt64(rest)!)
        case "t": game.step()
        case "z":
            var n = 0
            while game.phase != .result && n < 50_000 { game.step(); n += 1 }
        default: Issue.record("모르는 흐름 연산 \(op)")
        }
    }

    /// 흐름 한 연산 뒤 접는 칸: 판 지문 34칸 + 씨앗 · 누적기 · 누름 둘 · 끝 까닭(없으면 −1) · 단계 · 넘어진 수 · 직전 장 13칸 · 지금 장 13칸.
    static func flowFields(_ g: HillGame) -> [Int64] {
        func poseFields(_ p: HillGame.Pose) -> [Int64] {
            [p.cx, p.cy, p.a, p.rearX, p.rearY, p.frontX, p.frontY, p.rearSpin, p.frontSpin, p.wob, p.camX, p.camY, p.zoom]
        }
        return g.fingerprintFields + [
            Int64(bitPattern: g.seed), Int64(g.interpolationPermille), g.gasHeld ? 1 : 0, g.brakeHeld ? 1 : 0,
            Int64(g.endReason?.rawValue ?? -1), Int64(g.stage.rawValue), Int64(g.crashCount),
        ] + poseFields(g.previousPose) + poseFields(g.pose)
    }

    static let flowSpec: GoldenJSON =
        "ops 를 차례로: fN = advance(units: units(nanoseconds: N)) · gAB = setControls(gas: A==1, brake: B==1) · r = releaseControls() · x = action() · q = interrupt() · sN = setCourseSeed(N) · t = step() · z = phase 가 result 가 될 때까지 step()(최대 50,000). 연산마다 뒤: phases 에 phase 번호 한 글자, 누적 FNV 에 흐름 칸(판 지문 34칸 + 씨앗(Int64 비트) · interpolationPermille · gasHeld · brakeHeld · endReason(없으면 −1) · stage · crashCount · previousPose 13칸 · pose 13칸 — Pose 차례 cx cy a rearX rearY frontX frontY rearSpin frontSpin wob camX camY zoom) 을 접고, 10연산마다 marks 에 누적 FNV 값. events = 흐름 동안 낸 사건 전부(연산마다 events(after: 본 마지막 seq))"

    static func runFlow(_ start: HillGame, ops: [String]) -> GoldenJSON {
        var game = start
        var total = GoldenFNV1a64()
        var hud = GoldenFNV1a64()
        var phases = ""
        var marks: [UInt64] = []
        var events: [String] = []
        var lastSeq = game.eventCount
        for (n, op) in ops.enumerated() {
            Self.apply(op, to: &game)
            for e in game.events(after: lastSeq) { events.append(Self.eventText(e)); lastSeq = e.seq }
            phases += String(game.phase.code)
            for f in Self.flowFields(game) { total.add(UInt64(bitPattern: f)) }
            for f in Self.hudFields(game) { hud.add(UInt64(bitPattern: f)) }
            if (n + 1) % 10 == 0 { marks.append(total.value) }
        }
        return [
            "ops": .string(ops.joined(separator: " ")), "phases": .string(phases), "marks": Self.hexLine(marks),
            "total": .hex64(total.value), "events": .string(events.joined(separator: " ")), "final": Self.line(Self.flowFields(game)),
            "hud": .hex64(hud.value), "hudFinal": Self.line(Self.hudFields(game)),
        ]
    }

    static let frameNanos: [Int] = [16_666_667, 13_888_889, 8_333_333, 6_944_444, 33_333_333, 18_181_818, 4_000_000, 41_666_667, 0, -5,
                                    100_000_000]

    // MARK: - hill/game (혼자 판)

    static let soloGames: [(seed: UInt64, key: UInt64, style: Int, maxSteps: Int)] = [
        (20_261_206, 0xBEEF, 1, 40_000), (0x8000_0000_0000_0005, 0xBEF0, 1, 40_000), (1, 0xBEF1, 2, 40_000),
    ]

    @Test("hill/game — 혼자 판: 정수 운전 규칙 한 판(커피 · 끝 · 카메라 · 젤리 · 사건) · 무작위 입력 판 셋 · 흐름(누적기 · [다시] · 코스 바꾸기 · 그만두기)")
    func game() {
        var cases: [GoldenJSON] = []
        let policy = Self.runPolicy(HillGame(seed: 20_261_206), limit: 120 * 400, every: 600, policy: Self.integerPolicy)
        #expect(policy.game.phase == .result && policy.game.score > 1_000, "정수 운전 판이 1 km 를 못 갔다(\(policy.game.score))")
        cases.append(Self.gameCase("policy", policy, extra: ["limit": 48_000, "every": 600]))

        var reasons = Set<Int>()
        for (i, g) in Self.soloGames.enumerated() {
            let run = Self.runTape(HillGame(seed: g.seed), key: g.key, style: g.style, maxSteps: g.maxSteps)
            reasons.insert(run.game.endReason?.rawValue ?? -1)
            cases.append(Self.gameCase("random-\(i)", run, extra: [
                "key": .hex64(g.key), "style": .int(g.style), "maxSteps": .int(g.maxSteps),
            ]))
        }
        #expect(reasons.isSuperset(of: [HillGame.EndReason.crashed.rawValue, HillGame.EndReason.outOfCoffee.rawValue]))

        // 코스 끝: 9,990 m 에 세워(시험용 startForTesting — 출발 x 그대로라 거리가 바로 9,990) 가속만. 지나친 컵 28개는 걸음마다
        // 하나씩 '놓침'(missed) 사건 · 다음 커피 없음(−1) · 10,000 m 에서 코스 끝(end:2) 120걸음 연출 · 점수 상한.
        var far = HillGame(seed: 20_261_206)
        far.startForTesting(placingCarAt: HillCar.startX + 9_990 * HillFixed.one)
        let courseEnd = Self.runPolicy(far, limit: 2_000, every: 60) { _ in (true, false) }
        let missed = courseEnd.events.filter { $0.contains(":missed:") }.count
        #expect(courseEnd.game.endReason == .courseEnd && courseEnd.game.score == HillGame.maxScore
                    && missed == HillGame.coffeeMeters.count && courseEnd.game.metersToNextCoffee == nil,
                "코스 끝 판이 놓침 28 · 코스 끝을 덮지 못했다(\(courseEnd.game.endReason.map { "\($0)" } ?? "nil") · 놓침 \(missed))")
        cases.append(Self.gameCase("course-end", courseEnd, extra: ["placeMeters": 9_990, "limit": 2_000, "every": 60]))

        // 흐름: 시작 전 누적기 0 · 같은 씨앗 바꾸기 무시 · 뗀 채 누름 무시 · 누르면 출발 · 프레임 상한 · 판 중 코스 바꾸기 무시 ·
        // 그만두기 확정 · [다시](사건 번호 이어 감) · 다시 달려 넘어짐 끝 · 결과에서 누름 무시.
        var ops = ["f16666667", "s20261207", "s20261207", "g00", "f8333333", "t", "g10"]
        for i in 0..<150 {
            if i % 25 == 0 { ops.append(["g10", "g11", "g01", "g00", "g10", "g10"][(i / 25) % 6]) }
            ops.append("f\(Self.frameNanos[i % Self.frameNanos.count])")
        }
        ops += ["s20261208", "r", "t", "t", "q", "f16666667", "q", "g10", "x", "f16666667", "g01", "t", "t", "g10"]
        for i in 0..<40 { ops.append("f\(Self.frameNanos[(i * 3) % Self.frameNanos.count])") }
        ops += ["z", "g10", "f16666667", "x", "s20261206", "g10", "t", "t", "q"]
        var flow = Self.runFlow(HillGame(seed: 20_261_206), ops: ops)
        if case .object(var fields) = flow {
            fields["id"] = "flow"
            fields["seed"] = .hex64(20_261_206)
            flow = .object(fields)
        }
        cases.append(flow)

        goldenEmit(GoldenFile(
            golden: "hill/game",
            equivalence: .bit,
            swiftSources: Self.allSources,
            spec: [
                "fields": Self.gameFieldsSpec,
                "events": Self.eventSpec,
                "policy": "HillGame(씨앗 20261206, 혼자). action() 뒤 phase != result 이고 tick < limit 인 동안: running 이면 정수 운전 규칙으로 setControls → step() → 사건 꺼내기 → running 이고 tick % every == 0 이면 marks 에 FNV(판 지문). 규칙: a 를 [−2^23, 2^23) 로, deg = 2^24/360; 공중이면 a > 10deg 브레이크 · a < −10deg 가속 · 아니면 뗌; 땅이면 a > 25deg 브레이크 · a > 15deg 뗌 · 아니면 가속",
                "random-n": "HillGame(씨앗, 혼자). action() 뒤 입력 열(key, style, maxSteps)의 코드마다: phase == result 면 멈춤, setControls(code&1, code&2) → step() → 사건 꺼내기, 1,000걸음마다 marks 에 FNV(판 지문). steps = 돈 걸음 수",
                "course-end": "HillGame(씨앗 20261206, 혼자) 를 startForTesting(placingCarAt: startX + placeMeters·2^24)(출발 x · 거리 0 은 그대로라 거리가 바로 placeMeters) 한 뒤 policy 와 같은 돌리기(limit · every)에 규칙 = 언제나 가속",
                "random": Self.randomTapeSpec,
                "flow": Self.flowSpec,
                "hud": Self.hudSpec,
                "final": "끝 판 지문 34칸 · score · endReason(없으면 −1) · crashCount · stage",
            ],
            cases: cases
        ))
    }

    // MARK: - hill/duel-game (1:1 유령 경주 — 이름이 duel* 이라 혼자 판 노출 증거에서 빠진다)

    static let duelGames: [(seed: UInt64, goal: Int, limit: Int, key: UInt64, style: Int, maxSteps: Int)] = [
        (20_261_231, 1_000, 21_600, 0xBEF2, 1, 23_000), (42, 1_000, 6_000, 0xBEF3, 0, 8_000),
        (20_261_210, 1_000, 21_600, 0xBF5E, 1, 23_000), (20_261_201, 1_000, 21_600, 0xBF55, 1, 23_000),
        (7, 1_000, 1_500, 0xBF60, 1, 3_000),
    ]

    @Test("hill/duel-game — 1:1: 가속만 표준 판(넘어짐 → 3초 → 4 m 뒤 · 결승) · 무작위 입력 판 다섯(결승 · 연료 끝 · 3분) · 흐름(start_at 의 action 만 출발)")
    func duelGame() {
        var cases: [GoldenJSON] = []
        let gas = Self.runPolicy(HillGame(seed: 20_261_206, mode: .duelStandard), limit: 21_600 + 1_000, every: 600) { _ in (true, false) }
        #expect(gas.game.endReason == .goal && gas.game.crashCount > 0, "가속만 1:1 이 넘어져 다시 서고 결승해야 한다")
        cases.append(Self.gameCase("gas-only", gas, extra: ["goal": 1_000, "limit": 21_600, "every": 600]))

        // 넘어짐 멈춤 중 3분 끝: 가속만 판의 첫 넘어짐 걸음 + 100 을 한도로 — 다시 서기 전에 시간이 다 된다(end:4 · 다시 출발 없음 ·
        // 끝난 뒤에도 duelStatus = 다시 출발 기다림).
        let firstCrash = gas.events.first { $0.hasSuffix(":crash:0") }.flatMap { Int($0.split(separator: "@")[1].split(separator: ":")[0]) } ?? 0
        let cutLimit = firstCrash + 100
        let cut = Self.runPolicy(HillGame(seed: 20_261_206, mode: .duel(goalMeters: 1_000, limitTicks: cutLimit)),
                                 limit: cutLimit + 1_000, every: 600) { _ in (true, false) }
        #expect(firstCrash > 0 && cut.game.endReason == .timeUp && cut.game.crashCount == 1 && cut.game.respawnTicksLeft > 0
                    && cut.game.duelStatus == .respawning && !cut.events.contains { $0.hasSuffix(":respawn:0") },
                "넘어짐 멈춤 중 3분 끝을 덮지 못했다(첫 넘어짐 \(firstCrash))")
        cases.append(Self.gameCase("gas-only-timeup", cut, extra: ["goal": 1_000, "limit": .int(cutLimit), "every": 600]))

        var reasons = Set<Int>()
        var respawns = 0
        for (i, g) in Self.duelGames.enumerated() {
            let run = Self.runTape(HillGame(seed: g.seed, mode: .duel(goalMeters: g.goal, limitTicks: g.limit)),
                                   key: g.key, style: g.style, maxSteps: g.maxSteps)
            reasons.insert(run.game.endReason?.rawValue ?? -1)
            respawns += run.game.crashCount
            cases.append(Self.gameCase("random-\(i)", run, extra: [
                "goal": .int(g.goal), "limit": .int(g.limit), "key": .hex64(g.key), "style": .int(g.style), "maxSteps": .int(g.maxSteps),
            ]))
        }
        #expect(reasons.isSuperset(of: [HillGame.EndReason.goal.rawValue, HillGame.EndReason.outOfCoffee.rawValue,
                                         HillGame.EndReason.timeUp.rawValue]), "1:1 끝 까닭을 다 덮지 못했다: \(reasons)")
        #expect(respawns >= 5, "1:1 다시 출발을 덮지 못했다(\(respawns))")

        // 흐름: 3-2-1 동안 누름은 저장만(출발 안 함) · start_at 의 action() 으로 출발(누르던 손은 첫 걸음부터) · 결과에서 action 무시.
        var ops = ["g10", "f16666667", "t", "s20261207", "g10", "x"]
        for i in 0..<120 {
            if i % 30 == 0 { ops.append(["g10", "g11", "g10", "g00"][(i / 30) % 4]) }
            ops.append("f\(Self.frameNanos[(i * 5) % Self.frameNanos.count])")
        }
        ops += ["g10", "z", "x", "g10", "t", "q", "x"]
        var flow = Self.runFlow(HillGame(seed: 777, mode: .duelStandard), ops: ops)
        if case .object(var fields) = flow {
            fields["id"] = "flow"
            fields["seed"] = .hex64(777)
            flow = .object(fields)
        }
        cases.append(flow)

        goldenEmit(GoldenFile(
            golden: "hill/duel-game",
            equivalence: .bit,
            swiftSources: Self.allSources,
            spec: [
                "fields": Self.gameFieldsSpec,
                "events": Self.eventSpec,
                "mode": "HillGame(씨앗, .duel(goalMeters: goal, limitTicks: limit)) — 표준은 1,000 m · 21,600걸음",
                "gas-only": "씨앗 20261206 표준 1:1. 'hill/game' policy 와 같은 돌리기(limit 22,600, every 600)에 규칙 = 언제나 가속",
                "gas-only-timeup": "씨앗 20261206 .duel(goalMeters: 1,000, limitTicks: limit) — limit = gas-only 첫 넘어짐 걸음 + 100. 돌리기는 gas-only 와 같고(돌리기 한도 limit + 1,000) 넘어짐 멈춤 중에 3분 끝이 난다",
                "hud": Self.hudSpec,
                "random-n": "'hill/game' random-n 과 같은 돌리기를 1:1 판으로",
                "random": Self.randomTapeSpec,
                "flow": Self.flowSpec,
                "final": "끝 판 지문 34칸 · score · endReason(없으면 −1) · crashCount · stage",
            ],
            cases: cases
        ))
    }
}
