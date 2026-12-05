// 아잉 언덕 드라이브 — 엔진(CheckCore) 시험. 설계서 `.claude/minigames-1206/hill/SPEC-v0.1.md` §3.10 기준값 그대로.
//
// 기준값은 정수 시제품(`proto/hillsim.py`) 과, 게임 층(커피 · 끝 · 카메라 · 젤리 · 1:1) 을 따로 짠 파이썬 참조 구현이 낸 값이다.
// Swift 가 같은 숫자를 내면 두 구현이 비트까지 같다는 뜻이다. 넘침은 이 시험이 잡는다 — 엔진의 물리 곱은 `*` 라 넘치면 시험
// 프로세스가 그 자리에서 죽는다(파이썬은 무한 정수라 못 잡는다).
//
// 골든(안드로이드 Kotlin 이 비트로 맞춰 볼 재료): `CHECK_HILL_GOLDEN_DIR` 가 있으면 `goldenDocumentsFitTheBudget` 가 그 폴더에
// JSON 일곱 장을 쓴다. 없으면 만들어 크기 · 모양만 잰다(아무 데도 안 쓴다).
import CryptoKit
import Foundation
import Testing
import CheckCore

@Suite("아잉 언덕 드라이브 — 엔진(CheckCore)")
struct HillEngineTests {
    // MARK: 도우미

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func hash16(_ fields: [Int64]) -> String {
        String(sha256Hex(fields.map(String.init).joined(separator: ",")).prefix(16))
    }

    static func degrees(_ a: Int64) -> Double {
        var v = a
        if v >= HillFixed.turn / 2 { v -= HillFixed.turn }
        return Double(v) * 360 / Double(HillFixed.turn)
    }

    static func meters(_ raw: Int64) -> Double { Double(raw) / Double(HillFixed.one) }

    /// 결정성 대본(§3.10): 걸음 k(0부터) 에서 (k/90)%4==3 이면 브레이크 아니면 가속, 최대 4,800걸음, 넘어지면 멈춤.
    static func scriptedCar(seed: UInt64, every: ((HillCar) -> Void)? = nil) -> HillCar {
        let terrain = HillTerrain(seed: seed)
        var car = HillCar(terrain: terrain)
        for k in 0..<(120 * 40) {
            let brake = (k / 90) % 4 == 3
            car.step(gas: !brake, brake: brake, terrain: terrain)
            every?(car)
            if car.crashed { break }
        }
        return car
    }

    /// 골든용 정수 운전 규칙(Kotlin 도 표 없이 같은 입력을 만든다): 공중 ±10° 맞춤, 땅에서 25° 넘게 들리면 브레이크 · 15° 넘으면 뗌.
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

    struct Trace {
        var game: HillGame
        var every600: [(Int, String)] = []
        var events: [HillGame.Event] = []
    }

    /// 판 하나를 끝까지(결과 또는 걸음 한도) 돌린다. 달리는 동안만 규칙이 입력을 정한다. 사건은 매 걸음 `events(after:)` 로 꺼낸다.
    static func runGame(_ start: HillGame, limit: Int, policy: (HillCar) -> (gas: Bool, brake: Bool)) -> Trace {
        var trace = Trace(game: start)
        trace.game.action()
        var lastSeq = 0
        while trace.game.phase != .result && trace.game.tick < limit {
            if trace.game.phase == .running {
                let input = policy(trace.game.car)
                trace.game.setControls(gas: input.gas, brake: input.brake)
            }
            trace.game.step()
            let fresh = trace.game.events(after: lastSeq)
            trace.events += fresh
            lastSeq = fresh.last?.seq ?? lastSeq
            if trace.game.phase == .running && trace.game.tick % 600 == 0 {
                trace.every600.append((trace.game.tick, hash16(trace.game.fingerprintFields)))
            }
        }
        return trace
    }

    /// 시제품 로봇(`run1.bot`, 부동소수 각도 계산) 이 씨앗 20261206 에서 60초 동안 낸 입력(코드, 걸음 수). 1 가속 · 0 뗌.
    static let robotTape: [(code: Int, count: Int)] = [
        (1, 1), (0, 3), (1, 4759), (0, 11), (1, 233), (0, 53), (1, 1451), (0, 22), (1, 42), (0, 48), (1, 393), (0, 20), (1, 164),
    ]

    // MARK: 수 연산 · 각도 표

    @Test("사분면 표: 1,025칸 · [0…4] · [1024] · sha256 이 설계서와 같다")
    func quarterTableMatchesTheSpec() {
        let table = HillFixed.quarterTable
        #expect(table.count == 1_025)
        #expect(Array(table.prefix(5)) == [0, 25_736, 51_472, 77_208, 102_943])
        #expect(table[1_024] == 16_777_216)
        #expect(Self.sha256Hex(table.map(String.init).joined(separator: ","))
                == "f79b5b58af6d2bc851945e0d19ebf230aba07d15371f48f93314fe8dbff9c932")
        #expect(zip(table, table.dropFirst()).allSatisfy { $0 < $1 }, "표가 단조 증가가 아니다 — 글자가 깨졌다")
    }

    @Test("방향 표: 네 사분면 끝 · 음수 각 · 보간이 시제품 fsin/fcos 와 같다")
    func directionLookupMatchesThePrototype() {
        #expect(HillFixed.dirY(0) == 0)
        #expect(HillFixed.dirY(HillFixed.quarter) == HillFixed.one)
        #expect(HillFixed.dirY(HillFixed.turn / 2) == 0)
        #expect(HillFixed.dirY(3 * HillFixed.quarter) == -HillFixed.one)
        #expect(HillFixed.dirX(0) == HillFixed.one)
        #expect(HillFixed.dirX(HillFixed.turn / 2) == -HillFixed.one)
        // 시제품 실측값(골든 hill-qt.json 의 dirY 줄과 같다).
        #expect(HillFixed.dirY(1) == 6)
        #expect(HillFixed.dirY(12_345_678) == -16_711_042)
        #expect(HillFixed.dirY(-1) == HillFixed.dirY(HillFixed.turnMask))
        #expect(HillFixed.dirX(12_345_678) == -1_488_625)
        #expect(HillFixed.dirY(4_206_649) == 16_777_036)
        #expect(HillFixed.dirY(-1) == -7)
    }

    @Test("정수 연산: fmul 내림 · tdiv 0 쪽 · floorDiv 음수 · intRoot 내림")
    func integerOperationsRoundTheSpecifiedWay() {
        #expect(HillFixed.fmul(-1, 1) == -1, "산술 밀기는 내림이다(−1/2^24 → −1)")
        #expect(HillFixed.fmul(3 * HillFixed.one, HillFixed.one / 2) == 3 * HillFixed.one / 2)
        #expect(HillFixed.tdiv(-7, 2) == -3)
        #expect(HillFixed.floorDiv(-7, 2) == -4)
        #expect(HillFixed.floorDiv(-8, 2) == -4)
        #expect(HillFixed.floorDiv(7, 2) == 3)
        #expect(HillFixed.fdivq(HillFixed.one, 2 * HillFixed.one) == HillFixed.one / 2)
        #expect(HillFixed.intRoot(0) == 0)
        #expect(HillFixed.intRoot(15) == 3)
        #expect(HillFixed.intRoot(16) == 4)
        #expect(HillFixed.intRoot(Int64.max) == 3_037_000_499)
        #expect(HillFixed.rndSigned(seed: 20_261_206, octave: 0, index: -3) >= -HillFixed.one)
    }

    // MARK: 지형

    @Test("지형 확인값: H(200) · H(2000) · H(0…8000) sha 앞 16 · 평지 · 음수 마디")
    func terrainCheckValues() {
        let terrain = HillTerrain(seed: 20_261_206)
        #expect(HillTerrain.hillTerrainVersion == 1)
        #expect(terrain.nodeHeight(200) == -31_901_168)
        #expect(terrain.nodeHeight(2_000) == -190_361_974)
        let joined = (0...8_000).map { String(terrain.nodeHeight(Int64($0))) }.joined(separator: ",")
        #expect(Self.sha256Hex(joined).prefix(16) == "cae968d90b593efa")
        #expect((0...24).allSatisfy { terrain.nodeHeight(Int64($0)) == 0 }, "0 ~ 12 m 는 완전 평지다")
        #expect((-20 ... -1).allSatisfy { terrain.nodeHeight(Int64($0)) == 0 })
        #expect(terrain.nodeHeight(26) != 0, "12 m 뒤에는 솟아야 한다")
        // 땅 높이는 마디 사이 직선: 마디 위에서는 마디 높이 그대로.
        #expect(terrain.ground(at: 200 * HillTerrain.node) == terrain.nodeHeight(200))
        #expect(HillTerrain.difficulty(at: 50_331_648_000 * 2) == HillFixed.one)
        #expect(HillTerrain.difficulty(at: -5) == 0)
    }

    @Test("기준선: 다른 씨앗이면 지형 · 대본 해시가 달라진다(같은 값만 비교하면 영원히 초록)")
    func differentSeedsGiveDifferentWorlds() {
        let a = HillTerrain(seed: 20_261_206)
        let b = HillTerrain(seed: 20_261_207)
        let ja = (0...8_000).map { String(a.nodeHeight(Int64($0))) }.joined(separator: ",")
        let jb = (0...8_000).map { String(b.nodeHeight(Int64($0))) }.joined(separator: ",")
        #expect(Self.sha256Hex(ja) != Self.sha256Hex(jb))
        let h42 = Self.hash16(Self.scriptedCar(seed: 42).fingerprintFields)
        let h43 = Self.hash16(Self.scriptedCar(seed: 43).fingerprintFields)
        #expect(h42 == "5b0d4014e643edba")
        #expect(h43 != h42, "씨앗이 지형에 안 닿는다 — 해시 비교가 공허하다")
        // 같은 씨앗 두 번은 같다(결정성).
        #expect(Self.scriptedCar(seed: 42) == Self.scriptedCar(seed: 42))
    }

    @Test("가장 가까운 점: 땅 속 · 닿음 · 안 닿음 · 하늘 높이(넘침 없음)")
    func closestPointCases() throws {
        let terrain = HillTerrain(seed: 20_261_206)
        let x = HillFixed.one * 100
        let g = terrain.ground(at: x)
        let inside = try #require(terrain.closest(cx: x, cy: g - HillFixed.one / 10, radius: HillCar.wheelRadius))
        #expect(inside.depth > HillCar.wheelRadius, "중심이 땅 속이면 깊이 = r + 세로 차")
        let touching = try #require(terrain.closest(cx: x, cy: g + HillCar.wheelRadius / 2, radius: HillCar.wheelRadius))
        #expect(touching.depth > 0 && touching.ny > 0)
        #expect(terrain.closest(cx: x, cy: g + 2 * HillFixed.one, radius: HillCar.wheelRadius) == nil)
        // 땅 위 120 m(설계서 §3.2: 차가 닿을 수 있는 가장 높은 곳 약 113 m) — d2 = Q48 이 넘치지 않는다.
        #expect(terrain.closest(cx: x, cy: g + 120 * HillFixed.one, radius: HillCar.headRadius) == nil)
    }

    // MARK: 차

    @Test("내려앉기: 씨앗 1 · 입력 없이 360걸음 → 각 0.04° · 땅 위 1.057 m · 바퀴 둘 다 닿음")
    func carSettlesOnTheStartLine() {
        let terrain = HillTerrain(seed: 1)
        var car = HillCar(terrain: terrain)
        for _ in 0..<360 { car.step(gas: false, brake: false, terrain: terrain) }
        #expect(car.a == 1_755)
        #expect(abs(Self.degrees(car.a) - 0.04) < 0.005)
        #expect(car.cy - terrain.ground(at: car.cx) == 17_735_021)
        #expect(abs(Self.meters(car.cy - terrain.ground(at: car.cx)) - 1.057) < 0.001)
        #expect(car.contacts == 2)
        #expect(Self.hash16(car.fingerprintFields) == "cb5e523cc40e8aa5")
    }

    @Test("가만히 10초: 씨앗 7 · 1,200걸음 → 거리 0 m · 속도 0.0014 m/s")
    func carStandsStillForTenSeconds() {
        let terrain = HillTerrain(seed: 7)
        var car = HillCar(terrain: terrain)
        for _ in 0..<1_200 { car.step(gas: false, brake: false, terrain: terrain) }
        #expect(car.distanceMeters == 0)
        #expect(car.cvx == 202)
        #expect(abs(Self.meters(car.cvx) * 120 - 0.0014) < 0.0001)
        #expect(car.fuel == 2_400, "입력이 없어도 연료는 준다(서서 기다리는 꼼수 없음)")
    }

    @Test("평지 가속: 씨앗 1 · 가속만 → 1초 3.15 m/s · 5초 13.9 m/s")
    func carAcceleratesOnTheFlat() {
        let terrain = HillTerrain(seed: 1)
        var car = HillCar(terrain: terrain)
        var speeds: [Int: Int64] = [:]
        for k in 1...600 {
            car.step(gas: true, brake: false, terrain: terrain)
            if k % 120 == 0 { speeds[k] = car.cvx }
        }
        #expect(speeds[120] == 440_523)
        #expect(abs(Self.meters(speeds[120] ?? 0) * 120 - 3.15) < 0.01)
        #expect(speeds[600] == 1_946_231)
        #expect(abs(Self.meters(speeds[600] ?? 0) * 120 - 13.9) < 0.05)
        #expect(car.distanceMeters == 37)
    }

    @Test("결정성 대본: 씨앗 42 → 해시 5b0d4014e643edba · 334 m · 3,652걸음(넘침 없이)")
    func deterministicScriptMatchesThePrototype() {
        let car = Self.scriptedCar(seed: 42)
        #expect(Self.hash16(car.fingerprintFields) == "5b0d4014e643edba")
        #expect(car.distanceMeters == 334)
        #expect(car.tick == 3_652)
        #expect(car.crashed)
    }

    @Test("로봇 입력 테이프 60초: 시제품 로봇과 비트까지 같다(공중 · 커피 줍기 포함)")
    func robotTapeReplaysBitForBit() {
        let terrain = HillTerrain(seed: 20_261_206)
        var car = HillCar(terrain: terrain)
        var refills: [Int] = []
        var cup = 0
        for run in Self.robotTape {
            for _ in 0..<run.count {
                car.step(gas: run.code & 1 != 0, brake: run.code & 2 != 0, terrain: terrain)
                // 시제품 줍기 규칙(cx ≥ 4 m + 컵 거리) — 게임의 §2.4 창과 다르다(테이프는 차만 맞춰 본다).
                if cup < HillGame.coffeeMeters.count, car.cx >= Int64(HillGame.coffeeMeters[cup] + 4) * HillFixed.one {
                    car.fuel = HillCar.fuelFull
                    cup += 1
                    refills.append(car.tick)
                }
            }
        }
        #expect(car.tick == 7_200)
        #expect(refills == [1_563, 3_130, 4_862, 6_769])
        #expect(car.distanceMeters == 810)
        #expect(Self.hash16(car.fingerprintFields) == "815268aabea84fd2")
    }

    // MARK: 판(게임 층)

    @Test("가속만 12씨앗(커피 줍기 포함): 550 · 761 · … · 1,083 m, 전부 뒤집혀 끝(116~168°), 42~80초")
    func gasOnlyRunsFlipOverWithinAKilometre() {
        var distances: [Int] = []
        for seed in UInt64(20_261_201)...20_261_212 {
            var game = HillGame(seed: seed)
            game.setControls(gas: true, brake: false)
            while game.phase == .running { game.step() }
            distances.append(game.score)
            #expect(game.endReason == .crashed, "씨앗 \(seed)")
            let angle = abs(Self.degrees(game.car.a))
            // 설계서 116~168° 는 반올림한 값이다(실측 115.73° ~ 168.08°).
            #expect(angle >= 115.5 && angle < 168.5, "씨앗 \(seed) 넘어진 각 \(angle)")
            #expect(game.tick >= 41 * 120 && game.tick <= 81 * 120, "씨앗 \(seed) \(game.tick)걸음")
        }
        #expect(distances == [550, 761, 696, 848, 683, 560, 1_056, 597, 892, 1_020, 746, 1_083])
    }

    @Test("커피 위치 28개: 150 · 330 · 530 … 이후 420 m 간격 · 컵 높이 = 땅 + 0.55 m")
    func coffeeCupsSitWhereTheSpecSays() {
        let meters = HillGame.coffeeMeters
        #expect(meters.count == 28)
        #expect(Array(meters.prefix(16)) == [150, 330, 530, 750, 990, 1_250, 1_530, 1_830, 2_150, 2_490, 2_850, 3_230, 3_630,
                                              4_050, 4_470, 4_890])
        #expect(meters.last! <= HillGame.maxScore && meters.last! + 420 > HillGame.maxScore)
        #expect(zip(meters.dropFirst(13), meters.dropFirst(14)).allSatisfy { $1 - $0 == 420 })
        let game = HillGame(seed: 20_261_206)
        let cup = game.coffeeWorld(index: 3)
        #expect(cup.x == HillCar.startX + 750 * HillFixed.one)
        #expect(cup.y == game.terrain.ground(at: cup.x) + 9_227_469)
        #expect(game.metersToNextCoffee == 150)
    }

    @Test("끝 ① 머리 닿음: 180걸음 끝 연출 뒤 결과 · 점수는 그 걸음 값으로 굳는다")
    func crashEndsAfterTheTumble() {
        var game = HillGame(seed: 20_261_206)
        game.setControls(gas: true, brake: false)
        while game.phase == .running { game.step() }
        #expect(game.endReason == .crashed)
        #expect(game.phase == .over(ticksLeft: HillGame.crashHoldTicks))
        let frozen = game.score
        let tick = game.tick
        #expect(frozen == 560 && tick == 5_167)
        game.setControls(gas: true, brake: false)
        #expect(!game.gasHeld, "끝 연출 중에 누른 손가락이 남는다")
        var overSteps = 0
        while game.phase != .result {
            game.step()
            overSteps += 1
        }
        #expect(overSteps == HillGame.crashHoldTicks)
        #expect(game.score == frozen && game.distanceMeters == frozen, "끝 연출 동안 거리가 늘었다")
        #expect(game.tick == tick, "끝 연출 걸음이 판 걸음에 섞였다")
        game.step()
        #expect(game.phase == .result)
        let kinds = game.events(after: 0).map(\.kind)
        #expect(kinds.contains(.crash) && kinds.last == .ended(.crashed))
    }

    @Test("끝 ② 커피 떨어짐: 서 있으면 빈 뒤 90걸음 · 굴러가면 960걸음(8초)")
    func emptyCoffeeEndsTheRun() {
        // 서 있기: 시작만 누르고 손을 뗀다 → 3,600걸음에 연료 0 → 90걸음 연속 느림 = 3,689걸음.
        var idle = HillGame(seed: 20_261_206)
        idle.action()
        while idle.phase == .running { idle.step() }
        #expect(idle.endReason == .outOfCoffee)
        #expect(idle.tick == 3_689 && idle.stillTicks == 90 && idle.emptyTicks == 90)
        #expect(idle.phase == .over(ticksLeft: HillGame.outOfCoffeeHoldTicks))
        // 굴러가기: 정수 운전 규칙 판은 커피 여덟 잔을 마시고 1,890 m 에서 빈 지 960걸음에 끝난다.
        let trace = Self.runGame(HillGame(seed: 20_261_206), limit: 120 * 400, policy: Self.integerPolicy)
        #expect(trace.game.endReason == .outOfCoffee)
        #expect(trace.game.emptyTicks == HillGame.emptyTicksToEnd && trace.game.stillTicks < HillGame.stillTicksToEnd)
        #expect(trace.game.score == 1_890 && trace.game.tick == 21_243)
        let cups = trace.events.compactMap { e -> Int? in
            if case .coffee(let i) = e.kind { return i }
            return nil
        }
        #expect(cups == Array(0...7))
    }

    @Test("끝 ③ 코스 끝(10 km 근처 넘침 없음): 9,990 m 에 세워 가속 → 10,000 m · 120걸음 연출")
    func courseEndCapsTheScoreWithoutOverflow() {
        var game = HillGame(seed: 20_261_206)
        game.startForTesting(placingCarAt: HillCar.startX + 9_990 * HillFixed.one)
        #expect(game.distanceMeters == 9_990)
        game.setControls(gas: true, brake: false)
        while game.phase == .running { game.step() }
        #expect(game.endReason == .courseEnd)
        #expect(game.score == HillGame.maxScore)
        #expect(game.tick == 406)
        var overSteps = 0
        while game.phase != .result {
            game.step()
            overSteps += 1
        }
        #expect(overSteps == HillGame.courseEndHoldTicks)
        #expect(Self.hash16(game.fingerprintFields) == "83d3bcf816af6aa8", "파이썬 참조 구현과 다르다")
        // 10 km 너머 지형도 넘치지 않는다(마디 20,100 · 땅 · 가장 가까운 점).
        let far = HillTerrain(seed: 0x8000_0000_0000_0005)
        for i in Int64(19_900)...20_100 { _ = far.nodeHeight(i) }
        _ = far.closest(cx: 10_050 * HillFixed.one, cy: far.ground(at: 10_050 * HillFixed.one), radius: HillCar.wheelRadius)
    }

    @Test("게임 층 정수 운전 판: 파이썬 참조 구현과 600걸음마다 · 끝까지 같다(커피 · 끝 · 카메라 · 젤리 · 사건)")
    func integerPolicyGameMatchesTheReference() {
        let trace = Self.runGame(HillGame(seed: 20_261_206), limit: 120 * 400, policy: Self.integerPolicy)
        #expect(trace.every600.prefix(3).map { $0.1 } == ["5cd0e1bf123b0876", "e0e6a149003d5bf2", "632a3f551778b796"])
        #expect(Self.hash16(trace.game.fingerprintFields) == "19bddc7e512b65de")
        let landings = trace.events.filter { e in
            if case .landing = e.kind { return true }
            return false
        }
        #expect(landings.count == 26)
        let stages = trace.events.compactMap { e -> HillGame.Stage? in
            if case .stage(let s) = e.kind { return s }
            return nil
        }
        #expect(stages == [.hills, .steep])
        #expect(trace.game.eventCount == trace.events.count, "사건을 흘렸다 — events(after:) 가 빠뜨린다")
    }

    @Test("1:1 유령 경주: 넘어지면 360걸음 멈춤 → max(x0, x − 4 m) 에서 똑바로 · 연료 · 거리 그대로 · 1,000 m 결승")
    func duelRespawnsAndFinishes() {
        var game = HillGame(seed: 20_261_206, mode: .duelStandard)
        game.setControls(gas: true, brake: false)
        var lastSeq = 0
        var events: [HillGame.Event] = []
        var checkedRespawn = false
        while game.phase != .result {
            if game.phase == .running { game.setControls(gas: true, brake: false) }
            let wasFrozen = game.respawnTicksLeft > 0
            let before = game.car
            game.step()
            let fresh = game.events(after: lastSeq)
            events += fresh
            lastSeq = fresh.last?.seq ?? lastSeq
            if game.respawnTicksLeft == HillGame.duelRespawnTicks {
                #expect(game.duelStatus == .respawning)
                #expect(game.car.crashed)
            }
            if wasFrozen {
                #expect(game.car.fuel == before.fuel, "멈춘 동안 연료를 줬다")
                #expect(game.car.maxX == before.maxX, "멈춘 동안 거리가 늘었다")
            }
            if wasFrozen && game.respawnTicksLeft == 0 && !checkedRespawn {
                checkedRespawn = true
                #expect(game.car.cx == max(HillCar.startX, game.respawnX - 4 * HillFixed.one))
                #expect(game.car.a == 0 && game.car.cvx == 0 && game.car.w == 0 && !game.car.crashed)
                #expect(game.previousPose == game.pose, "순간이동을 보간한다 — 4 m 를 미끄러지듯 그린다")
            }
        }
        #expect(checkedRespawn)
        #expect(game.endReason == .goal && game.score == 1_000 && game.crashCount == 2)
        #expect(game.tick == 10_243)
        #expect(Self.hash16(game.fingerprintFields) == "449f6b73bc9ddf98", "파이썬 참조 구현과 다르다")
        let marks = events.compactMap { e -> String? in
            switch e.kind {
            case .crash: "crash@\(e.tick)"
            case .respawn: "respawn@\(e.tick)"
            case .ended(let r): "end\(r.rawValue)@\(e.tick)"
            default: nil
            }
        }
        #expect(marks == ["crash@5167", "respawn@5527", "crash@9001", "respawn@9361", "end3@10243"])
        // 1:1 은 결과에서 다시 안 연다.
        game.action()
        #expect(game.phase == .result)
    }

    @Test("1:1 끝: 3분 한도 · 연료 끝은 그 자리 끝")
    func duelEndsOnTimeAndFuel() {
        var timed = HillGame(seed: 20_261_206, mode: .duel(goalMeters: 1_000, limitTicks: 600))
        timed.setControls(gas: true, brake: false)
        while timed.phase == .running { timed.step() }
        #expect(timed.endReason == .timeUp && timed.tick == 600)
        #expect(timed.score == timed.distanceMeters && timed.score > 0)
        var empty = HillGame(seed: 20_261_206, mode: .duelStandard)
        empty.action()
        while empty.phase == .running { empty.step() }
        #expect(empty.endReason == .outOfCoffee && empty.tick == HillCar.fuelFull, "1:1 은 연료가 떨어지면 바로 끝이다")
        #expect(empty.duelStatus == .outOfCoffee)
    }

    // MARK: 입력 · 흐름 · 시간

    @Test("흐름: 누르면 출발(그 다음 걸음이 1) · 시작 전 코스 바꾸기 · 그만두기는 거리로 확정 · [다시]")
    func phaseFlow() {
        var game = HillGame(seed: 1)
        game.step()
        #expect(game.phase == .ready && game.tick == 0, "시작 전에 물리가 돈다")
        game.setCourseSeed(20_261_206)
        #expect(game.seed == 20_261_206 && game.terrain.seed == 20_261_206)
        game.setControls(gas: false, brake: true)
        #expect(game.phase == .running && game.tick == 0)
        game.step()
        #expect(game.tick == 1)
        game.setCourseSeed(42)
        #expect(game.seed == 20_261_206, "판 중에 코스가 바뀌었다")
        game.setControls(gas: true, brake: false)
        for _ in 0..<600 { game.step() }
        let distance = game.distanceMeters
        #expect(distance > 0)
        game.interrupt()
        #expect(game.phase == .result && game.endReason == .quit && game.score == distance)
        #expect(!game.gasHeld)
        game.action()
        #expect(game.phase == .ready && game.score == 0 && game.seed == 20_261_206)
        var ready = HillGame(seed: 1)
        ready.interrupt()
        #expect(ready.phase == .ready, "시작 전 끊기가 결과를 만든다")
    }

    @Test("걸음 누적기: 1/120,000초 단위 · 프레임 상한 4,000 · 남은 몫이 보간 비율")
    func stepAccumulatorFeedsFixedSteps() {
        #expect(HillGame.units(nanoseconds: 8_333_333) == 1_000)
        #expect(HillGame.units(nanoseconds: 16_666_667) == 2_000)
        #expect(HillGame.units(nanoseconds: 13_333_333) == 1_600)
        #expect(HillGame.units(nanoseconds: -5) == 0)
        #expect(HillGame.units(nanoseconds: Int64.max) == 120_000)
        var game = HillGame(seed: 1)
        game.advance(units: 5_000)
        #expect(game.tick == 0 && game.interpolationPermille == 0, "시작 전에 걸음이 쌓인다")
        game.action()
        game.advance(units: 1_600)
        #expect(game.tick == 1 && game.interpolationPermille == 600)
        game.advance(units: 1_600)
        #expect(game.tick == 3 && game.interpolationPermille == 200)
        game.advance(units: 120_000)
        #expect(game.tick == 7 && game.interpolationPermille == 200, "한 프레임 상한(4걸음)을 넘었다")
        #expect(game.previousPose != game.pose)
    }

    @Test("하루 한 코스: 서울 날짜 yyyymmdd — 서울 자정에 바뀐다")
    func dailyCourseSeedFollowsSeoulMidnight() {
        #expect(HillCourse.seed(year: 2026, month: 12, day: 6) == 20_261_206)
        let midnight = Date(timeIntervalSince1970: 1_796_482_800)   // 2026-12-05 15:00:00 UTC = 12-06 00:00 서울
        #expect(HillCourse.seed(for: midnight) == 20_261_206)
        #expect(HillCourse.seed(for: midnight.addingTimeInterval(-1)) == 20_261_205)
    }

    @Test("그리기 각 차: 짧은 쪽으로 돈다")
    func angleDeltaTakesTheShortWay() {
        #expect(HillGame.Pose.angleDelta(from: HillFixed.turnMask - 10, to: 10) == 21)
        #expect(HillGame.Pose.angleDelta(from: 10, to: HillFixed.turnMask - 10) == -21)
        #expect(HillGame.Pose.angleDelta(from: 0, to: HillFixed.quarter) == HillFixed.quarter)
    }

    // MARK: 소스 계약

    static let engineFiles = ["HillFixed.swift", "HillTerrain.swift", "HillCar.swift", "HillGame.swift"]

    static func engineSource(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("Sources/CheckCore/\(name)"), encoding: .utf8)
    }

    /// `//` · `/* */` 주석을 걷는다(문자열 안 `//` 는 남긴다). 설명 주석에 금지 글자가 있어도 빨개지지 않게.
    static func strippingComments(_ source: String) -> String {
        var out = ""
        let chars = Array(source)
        var i = 0
        var inString = false
        while i < chars.count {
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if inString {
                out.append(c)
                if c == "\\", let next { out.append(next); i += 2; continue }
                if c == "\"" { inString = false }
                i += 1
            } else if c == "\"" {
                inString = true
                out.append(c)
                i += 1
            } else if c == "/" && next == "/" {
                while i < chars.count && chars[i] != "\n" { i += 1 }
            } else if c == "/" && next == "*" {
                i += 2
                while i + 1 < chars.count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i += 2
            } else {
                out.append(c)
                i += 1
            }
        }
        return out
    }

    /// 안드로이드 `TetrisMinigameNoPowStructureTest` 와 같은 이름 줄(+ sqrt) — 맨 이름 호출만 본다(`.` 뒤 · 선언은 뺀다).
    static func transcendentalCall() -> NSRegularExpression {
        try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.])(?<!func )(pow|exp|expm1|ln|ln1p|log|log2|log10|sin|cos|tan|asin|acos|atan|atan2|sinh|cosh|tanh|cbrt|hypot|sqrt)\s*\("#)
    }

    static func transcendentalCalls(in code: String) -> Int {
        transcendentalCall().numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
    }

    @Test("엔진 소스 계약: 네 파일 모두 — 부동소수 · 벽시계 · 프레임 상수 · 흐림 · 초월함수 없음, 감기 산술은 해시에만")
    func engineSourcesStayIntegerAndClockFree() throws {
        // 기준선: 금지 이름 검사가 실제로 잡는다(못 잡는 검사는 늘 초록이다).
        #expect(Self.transcendentalCalls(in: "let r = sqrt(x) + sin (a)") == 2)
        #expect(Self.transcendentalCalls(in: "lane.log(under: x); func cos(_ a: Int)") == 0)
        var wrapLines: [String] = []
        for name in Self.engineFiles {
            let code = Self.strippingComments(try Self.engineSource(name))
            #expect(code.count > 1_000, "\(name) 을 못 읽었다 — 아래 부정 검사가 헛돈다")
            for forbidden in ["Double", "Float", "CGFloat", "TimeInterval", "Date()", "Timer", "DispatchQueue", "CACurrentMediaTime",
                              "1.0 / 60.0", "1.0/60.0", "1/60", "repeatForever", ".blur(", "addFilter", "drawLayer",
                              "import SwiftUI", "import AppKit", "import UIKit", "Math.", "Foundation.sqrt", ".squareRoot("] {
                #expect(!code.contains(forbidden),
                        "\(name) 에 `\(forbidden)` — 엔진은 정수 · 걸음 누적기뿐이다(세 기기 비트 일치 · 프레임 상한은 MiniGameFrameRate 한 곳)")
            }
            #expect(Self.transcendentalCalls(in: code) == 0, "\(name) 이 초월함수 이름을 부른다 — 안드로이드 minigame 자물쇠가 빨개진다")
            for line in code.split(separator: "\n") where line.contains("&*") || line.contains("&+") || line.contains("&-") {
                wrapLines.append("\(name): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        // 감기 산술은 해시 두 줄(섞기 · h3) 에만 — 물리 곱은 `*` 라 넘치면 시험에서 죽는다.
        #expect(wrapLines.count == 3, "감기 산술 자리: \(wrapLines)")
        #expect(wrapLines.allSatisfy { $0.hasPrefix("HillFixed.swift: z = (z ^") || $0.hasPrefix("HillFixed.swift: mix64(mix64(seed &+") },
                "\(wrapLines)")
        let fixed = Self.strippingComments(try Self.engineSource("HillFixed.swift"))
        #expect(fixed.contains("package enum HillFixed"))
        #expect(fixed.contains("package static let quarterTable: [Int64] = ["), "각도 표가 글자 상수가 아니다(실행 중 계산이면 기기마다 다를 수 있다)")
    }

    // MARK: 골든(안드로이드 재료)

    indirect enum JSONValue {
        case int(Int64)
        case string(String)
        case bool(Bool)
        case array([JSONValue])
        case object([String: JSONValue])

        /// 파이썬 `json.dumps(sort_keys=True, separators=(',', ':'))` 과 같은 글자(ASCII 만).
        var text: String {
            switch self {
            case .int(let v): return String(v)
            case .bool(let v): return v ? "true" : "false"
            case .string(let s):
                return "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
            case .array(let items): return "[" + items.map(\.text).joined(separator: ",") + "]"
            case .object(let fields):
                return "{" + fields.keys.sorted().map { JSONValue.string($0).text + ":" + fields[$0]!.text }.joined(separator: ",") + "}"
            }
        }
    }

    static func ints(_ values: [Int64]) -> JSONValue { .array(values.map { .int($0) }) }
    static func ints(_ values: [Int]) -> JSONValue { .array(values.map { .int(Int64($0)) }) }

    static func eventRows(_ events: [HillGame.Event]) -> (rows: JSONValue, landings: Int) {
        var rows: [JSONValue] = []
        var landings = 0
        for e in events {
            let row: (String, Int)
            switch e.kind {
            case .landing: landings += 1; continue
            case .coffee(let i): row = ("coffee", i)
            case .coffeeMissed(let i): row = ("missed", i)
            case .stage(let s): row = ("stage", s.rawValue)
            case .crash: row = ("crash", 0)
            case .respawn: row = ("respawn", 0)
            case .ended(let r): row = ("end", r.rawValue)
            }
            rows.append(.array([.int(Int64(e.tick)), .string(row.0), .int(Int64(row.1))]))
        }
        return (.array(rows), landings)
    }

    static let reasonNames: [HillGame.EndReason: String] = [
        .crashed: "crashed", .outOfCoffee: "outOfCoffee", .courseEnd: "courseEnd", .goal: "goal", .timeUp: "timeUp", .quit: "quit",
    ]

    /// 설계서 §3.10 골든 다섯 묶음 + 게임 층 둘(혼자 · 1:1). 파일 이름 → 글자.
    static func goldenDocuments() -> [String: String] {
        var docs: [String: JSONValue] = [:]

        // ① 각도 표.
        let table = HillFixed.quarterTable
        let yAngles: [Int64] = [0, 1, 4_095, 4_096, 1 << 21, 1 << 22, (1 << 22) + 12_345, 1 << 23, 12_345_678, 16_777_215, -1, -4_194_304]
        let xAngles: [Int64] = [0, 1 << 21, 1 << 22, 1 << 23, 12_345_678, -1]
        docs["hill-qt.json"] = .object([
            "golden": .string("hill/qt"), "count": .int(Int64(table.count)),
            "sha256": .string(sha256Hex(table.map(String.init).joined(separator: ","))), "table": ints(table),
            "dirY": .array(yAngles.map { ints([$0, HillFixed.dirY($0)]) }),
            "dirX": .array(xAngles.map { ints([$0, HillFixed.dirX($0)]) }),
        ])

        // ② 지형.
        let seeds: [UInt64] = [20_261_206, 1, 42, 0x8000_0000_0000_0005]
        let groundX: [Int64] = [0, 67_108_864, 1_006_632_960 + 1_234_567, 3_355_443_200 + 7_654_321, 16_777_216_000 + 333, 50_331_648_000 + 99_999]
        let terrains: [JSONValue] = seeds.map { seed in
            let t = HillTerrain(seed: seed)
            return .object([
                "seed": .string(String(seed)),
                "nodes": ints(stride(from: Int64(0), through: 2_000, by: 50).map { t.nodeHeight($0) }),
                "negative": ints((Int64(-20) ... -1).map { t.nodeHeight($0) }),
                "ground": .array(groundX.map { ints([$0, t.ground(at: $0)]) }),
            ])
        }
        let day = HillTerrain(seed: 20_261_206)
        let probes: [(Int64, Int64, Int64)] = [
            (1_682_754_765, 16_777_216, HillCar.wheelRadius),
            (3_451_073_331, day.ground(at: 3_451_073_331) + 3_355_443, HillCar.wheelRadius),
            (8_591_612_314, day.ground(at: 8_591_612_314) - 838_861, 3_019_899),
            (16_777_216_000, day.ground(at: 16_777_216_000) + 10_066_330, 5_368_709),
        ]
        let difficultyX: [Int64] = [-5, 0, 1_006_632_960, 2_000_000_000, 3_355_443_200, 5_000_000_000, 10_066_329_600, 20_000_000_000,
                                    25_165_824_000, 40_000_000_000, 50_331_648_000, 90_000_000_000]
        docs["hill-terrain.json"] = .object([
            "golden": .string("hill/terrain"), "version": .int(Int64(HillTerrain.hillTerrainVersion)), "node": .int(HillTerrain.node),
            "step": .int(50), "seeds": .array(terrains),
            "sha_0_8000": .object([
                "seed": .string("20261206"),
                "sha256_16": .string(String(sha256Hex((0...8_000).map { String(day.nodeHeight(Int64($0))) }.joined(separator: ",")).prefix(16))),
            ]),
            "difficulty": .array(difficultyX.map { ints([$0, HillTerrain.difficulty(at: $0)]) }),
            "closest": .array(probes.map { p in
                var row = [p.0, p.1, p.2]
                if let hit = day.closest(cx: p.0, cy: p.1, radius: p.2) { row += [hit.nx, hit.ny, hit.depth] }
                return ints(row)
            }),
        ])

        // ③ 결정성 대본(차만).
        var rows: [JSONValue] = []
        let scripted = scriptedCar(seed: 42) { car in
            if car.tick % 120 == 0 { rows.append(ints([Int64(car.tick)] + car.fingerprintFields)) }
        }
        docs["hill-scripted.json"] = .object([
            "golden": .string("hill/scripted"), "seed": .string("42"),
            "rule": .string("step k (0-based): brake if (k/90)%4==3 else gas; max 4800 steps; stop when crashed"),
            "fields": .string("tick,cx,cy,cvx,cvy,a,w,fuel,maxX,rear(x,y,vx,vy,psi),front(x,y,vx,vy,psi)"),
            "every120": .array(rows), "final": ints([Int64(scripted.tick)] + scripted.fingerprintFields),
            "hash16": .string(hash16(scripted.fingerprintFields)), "distM": .int(Int64(scripted.distanceMeters)),
            "crashed": .bool(scripted.crashed),
        ])

        // ④ 커피.
        let coffeeGame = HillGame(seed: 20_261_206)
        docs["hill-coffee.json"] = .object([
            "golden": .string("hill/coffee"), "meters": ints(HillGame.coffeeMeters), "seed": .string("20261206"),
            "world": .array(HillGame.coffeeMeters.indices.map { let w = coffeeGame.coffeeWorld(index: $0); return ints([w.x, w.y]) }),
        ])

        // ⑤ 로봇 입력 테이프(차만 + 시제품 줍기 규칙).
        let terrain = HillTerrain(seed: 20_261_206)
        var car = HillCar(terrain: terrain)
        var refills: [Int] = []
        var hashes: [JSONValue] = []
        var cup = 0
        for run in robotTape {
            for _ in 0..<run.count {
                car.step(gas: run.code & 1 != 0, brake: run.code & 2 != 0, terrain: terrain)
                if cup < HillGame.coffeeMeters.count, car.cx >= Int64(HillGame.coffeeMeters[cup] + 4) * HillFixed.one {
                    car.fuel = HillCar.fuelFull
                    cup += 1
                    refills.append(car.tick)
                }
                if car.tick % 600 == 0 { hashes.append(.array([.int(Int64(car.tick)), .string(hash16(car.fingerprintFields))])) }
            }
        }
        docs["hill-tape.json"] = .object([
            "golden": .string("hill/tape"), "seed": .string("20261206"), "codes": .string("1 gas, 2 brake, 0 none, 3 both"),
            "refillRule": .string("after each step: if cx >= (4 + meters[i]) m then fuel = 3600, i += 1"),
            "tape": .array(robotTape.map { ints([$0.code, $0.count]) }), "refills": ints(refills), "every600": .array(hashes),
            "final": ints([Int64(car.tick)] + car.fingerprintFields), "hash16": .string(hash16(car.fingerprintFields)),
            "distM": .int(Int64(car.distanceMeters)), "crashed": .bool(car.crashed),
        ])

        // ⑥ 게임 층 — 혼자(정수 운전 규칙) · 1:1(가속만).
        func gameDoc(_ trace: Trace, extra: [String: JSONValue]) -> JSONValue {
            let ev = eventRows(trace.events)
            var fields: [String: JSONValue] = [
                "seed": .string(String(trace.game.seed)),
                "every600": .array(trace.every600.map { .array([.int(Int64($0.0)), .string($0.1)]) }),
                "final": ints(trace.game.fingerprintFields), "hash16": .string(hash16(trace.game.fingerprintFields)),
                "endReason": .string(trace.game.endReason.flatMap { reasonNames[$0] } ?? "none"), "score": .int(Int64(trace.game.score)),
                "events": ev.rows, "landings": .int(Int64(ev.landings)),
            ]
            fields.merge(extra) { $1 }
            return .object(fields)
        }
        let solo = runGame(HillGame(seed: 20_261_206), limit: 120 * 400, policy: integerPolicy)
        docs["hill-game.json"] = gameDoc(solo, extra: [
            "golden": .string("hill/game"), "mode": .string("solo"),
            "policy": .string("a in [-TURN/2, TURN/2); air: a > 10 deg brake, a < -10 deg gas, else none; ground: a > 25 deg brake, a > 15 deg none, else gas; deg = TURN/360 = 46603"),
            "fields": .string("car18,phase(0 ready 1 running 2 over 3 result),overLeft,tick,score,nextCoffee,emptyTicks,stillTicks,wob,wobV,camX,camY,zoom,respawnLeft,rearSpin,frontSpin,eventCount"),
        ])
        let duel = runGame(HillGame(seed: 20_261_206, mode: .duelStandard), limit: 21_600 + 1_000) { _ in (true, false) }
        docs["duel-hill.json"] = gameDoc(duel, extra: [
            "golden": .string("hill/duel"), "mode": .string("duel goal 1000 m, limit 21600 steps"), "policy": .string("gas only"),
        ])

        return docs.mapValues { $0.text + "\n" }
    }

    @Test("골든 일곱 장: 합 50 KB 안 · JSON 으로 읽힌다 · CHECK_HILL_GOLDEN_DIR 이면 그 폴더에 쓴다")
    func goldenDocumentsFitTheBudget() throws {
        let docs = Self.goldenDocuments()
        #expect(docs.keys.sorted() == ["duel-hill.json", "hill-coffee.json", "hill-game.json", "hill-qt.json", "hill-scripted.json",
                                       "hill-tape.json", "hill-terrain.json"])
        let total = docs.values.reduce(0) { $0 + $1.utf8.count }
        #expect(total < 50 * 1_024, "골든 합 \(total) 바이트 — 예산 50 KB")
        for (name, text) in docs {
            let parsed = try JSONSerialization.jsonObject(with: Data(text.utf8))
            #expect(parsed is [String: Any], "\(name) 이 JSON 객체가 아니다")
        }
        #expect(docs["hill-scripted.json"]?.contains("\"hash16\":\"5b0d4014e643edba\"") == true)
        guard let dir = ProcessInfo.processInfo.environment["CHECK_HILL_GOLDEN_DIR"], !dir.isEmpty else { return }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in docs {
            try Data(text.utf8).write(to: folder.appendingPathComponent(name), options: .atomic)
        }
    }
}
