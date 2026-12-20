// 아잉 언덕 드라이브 — 엔진(CheckCore) 시험. 설계서 `.claude/minigames-1206/hill/SPEC-v0.1.md` §3.10 기준값 그대로.
//
// 기준값은 정수 시제품(`proto/hillsim.py`) 과, 게임 층(커피 · 끝 · 카메라 · 젤리 · 1:1) 을 따로 짠 파이썬 참조 구현이 낸 값이다.
// Swift 가 같은 숫자를 내면 두 구현이 비트까지 같다는 뜻이다. 넘침은 이 시험이 잡는다 — 엔진의 물리 곱은 `*` 라 넘치면 시험
// 프로세스가 그 자리에서 죽는다(파이썬은 무한 정수라 못 잡는다).
//
// 골든(안드로이드 Kotlin 이 비트로 맞춰 볼 재료): `CHECK_HILL_GOLDEN_DIR` 가 있으면 `goldenDocumentsFitTheBudget` 가 그 폴더에
// JSON 여덟 장을 쓴다. 없으면 만들어 크기 · 모양만 잰다(아무 데도 안 쓴다).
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
        game.action()   // 1:1 은 서버 start_at 에 action() 으로만 출발한다(누름은 저장만).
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
        timed.action()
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

    @Test("1:1 출발은 action() 뿐: 3-2-1 동안 누른 가속은 저장만 · 첫 걸음부터 듣는다(혼자 판은 누르면 출발)")
    func duelStartsOnlyAtStartAt() {
        var duel = HillGame(seed: 20_261_206, mode: .duelStandard)
        duel.setControls(gas: true, brake: false)
        #expect(duel.phase == .ready, "1:1 이 누름으로 출발했다 — start_at 전에 먼저 떠난다")
        #expect(duel.gasHeld, "3-2-1 동안 누른 손이 사라졌다")
        duel.step()
        #expect(duel.tick == 0 && duel.car.tick == 0, "시작 전에 물리가 돈다")
        duel.setCourseSeed(20_261_207)
        #expect(duel.seed == 20_261_207 && duel.gasHeld, "코스를 받아도 누른 손은 남는다")
        duel.action()
        #expect(duel.phase == .running)
        duel.step()
        #expect(duel.tick == 1 && duel.car.rear.psi > 0 && duel.car.front.psi > 0, "첫 걸음에 가속이 안 들었다")
        // 기준선: 혼자 판은 같은 누름으로 바로 출발한다.
        var solo = HillGame(seed: 20_261_206)
        solo.setControls(gas: true, brake: false)
        #expect(solo.phase == .running)
    }

    @Test("사건 번호는 [다시] · 코스 바꾸기에도 이어진다: 든 seq 그대로 새 판 사건이 보인다")
    func eventSequenceSurvivesRestart() {
        var game = HillGame(seed: 20_261_206)
        game.setControls(gas: true, brake: false)
        while game.phase != .result { game.step() }
        let lastSeq = game.events(after: 0).last?.seq ?? 0
        #expect(lastSeq > 0 && lastSeq == game.eventCount)
        game.action()
        #expect(game.phase == .ready && game.eventCount == lastSeq, "[다시] 에서 사건 번호가 0 으로 돌아갔다")
        game.setCourseSeed(20_261_201)
        #expect(game.eventCount == lastSeq, "코스 바꾸기에서 사건 번호가 0 으로 돌아갔다")
        game.setControls(gas: true, brake: false)
        while game.phase == .running { game.step() }
        let secondRound = game.events(after: lastSeq)
        #expect(secondRound.contains { $0.kind == .crash } && secondRound.last?.kind == .ended(.crashed),
                "둘째 판 사건이 옛 seq 에 가려 안 보인다")
        #expect(zip(secondRound, secondRound.dropFirst()).allSatisfy { $0.seq + 1 == $1.seq })
        #expect(secondRound.first?.seq == lastSeq + 1)
    }

    // MARK: 무작위 입력 대본(검토 갈래) — 시제품 · 게임 층 참조 구현과 비트 대조

    // 기대값은 `python3 -I -B scratch-review-LWKI/randdiff.py proto` 가 시제품 `hillsim.Car`(차) · `gameref.Game`(판) 으로 낸 값이다.
    // 입력은 SplitMix64 섞기 한 줄로 만든다: r_k = mix64(열쇠 + 0x9E3779B97F4A7C15 · (k + 1)), 길이 = 1 + r % 최대 길이,
    // 고르기 = (r >> 32) % 100 을 꼴마다 경계 셋과 견준다(0 뗌 · 1 가속 · 2 브레이크 · 3 둘 다). 안드로이드도 같은 줄로 만든다.

    struct RandomScript {
        let seed: UInt64
        let startX: Int64
        let style: Int
        let steps: Int
        let refill: Int
        let distM: Int
        let firstCrash: Int
        let every1000: [String]
        let final: String
    }

    struct RandomGame {
        let seed: UInt64
        let goal: Int
        let limit: Int
        let style: Int
        let key: UInt64
        let maxSteps: Int
        let steps: Int
        let score: Int
        let endReason: String
        let events: Int
        let every1000: [String]
        let final: String
    }

    /// 꼴: (한 덩이 최대 길이, 고르기 경계 셋) — 섞음 · 가속 위주 · 뒤로 위주 · 1~6걸음마다 바꿈.
    static let randomStyles: [(maxLen: UInt64, b0: UInt64, b1: UInt64, b2: UInt64)] = [
        (120, 20, 65, 90), (200, 10, 90, 100), (200, 10, 25, 95), (6, 25, 50, 75),
    ]
    static let randomScriptKey: UInt64 = 0xC0FFEE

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

    /// 차 18칸 + 걸음 · 닿은 바퀴 수 · 공중 · 넘어짐(시제품 `fields` 와 같은 차례).
    static func randomFields(_ car: HillCar) -> [Int64] {
        car.fingerprintFields + [Int64(car.tick), Int64(car.contacts), car.airborne ? 1 : 0, car.crashed ? 1 : 0]
    }

    struct RandomRun {
        var every1000: [String] = []
        var final = ""
        var distM = 0
        var firstCrash = 0
        var minX: Int64 = .max
        var maxX: Int64 = .min
        var codes = [0, 0, 0, 0]
    }

    /// 넘어져도 멈추지 않고 끝까지 돈다(뒤집혀 구르는 물리 · 차체 탐침까지 대조). 연료는 `refill` 걸음마다 가득(0 이면 안 채움).
    static func runRandomScript(index: Int, _ script: RandomScript) -> RandomRun {
        let terrain = HillTerrain(seed: script.seed)
        var car = HillCar(terrain: terrain, startX: script.startX)
        var run = RandomRun()
        for code in randomTape(key: randomScriptKey + UInt64(index), style: script.style, steps: script.steps) {
            run.codes[code] += 1
            car.step(gas: code & 1 != 0, brake: code & 2 != 0, terrain: terrain)
            if script.refill > 0 && car.tick % script.refill == 0 { car.fuel = HillCar.fuelFull }
            if car.crashed && run.firstCrash == 0 { run.firstCrash = car.tick }
            run.minX = min(run.minX, car.cx)
            run.maxX = max(run.maxX, car.cx)
            if car.tick % 1_000 == 0 { run.every1000.append(hash16(randomFields(car))) }
        }
        run.final = hash16(randomFields(car))
        run.distM = car.distanceMeters
        return run
    }

    static func runRandomGame(_ spec: RandomGame) -> (game: HillGame, every1000: [String], steps: Int) {
        let mode: HillGame.Mode = spec.goal == 0 ? .solo : .duel(goalMeters: spec.goal, limitTicks: spec.limit)
        var game = HillGame(seed: spec.seed, mode: mode)
        game.action()
        var marks: [String] = []
        var steps = 0
        for code in randomTape(key: spec.key, style: spec.style, steps: spec.maxSteps) {
            if game.phase == .result { break }
            game.setControls(gas: code & 1 != 0, brake: code & 2 != 0)
            game.step()
            steps += 1
            if steps % 1_000 == 0 { marks.append(hash16(game.fingerprintFields)) }
        }
        return (game, marks, steps)
    }

    static let randomScripts: [RandomScript] = [
        RandomScript(seed: 0, startX: 67108864, style: 0, steps: 4000, refill: 0, distM: 146, firstCrash: 0,
                     every1000: ["1ea8c1be001f321a", "9c1e0d9b848be671", "8126fa3904b41ee7", "c03e9f5eb733292b"], final: "c03e9f5eb733292b"),
        RandomScript(seed: 1, startX: 67108864, style: 1, steps: 4000, refill: 0, distM: 415, firstCrash: 0,
                     every1000: ["82788849dc0abe09", "30cd2151b658874b", "e612e7e0d2901f43", "8eb4234f718bfe67"], final: "8eb4234f718bfe67"),
        RandomScript(seed: 42, startX: 67108864, style: 3, steps: 4000, refill: 0, distM: 25, firstCrash: 0,
                     every1000: ["55ddb44654b5b2ab", "6927ece024086957", "65bc0dd778580f77", "2ec1d3bad601109b"], final: "2ec1d3bad601109b"),
        RandomScript(seed: 20261206, startX: 67108864, style: 0, steps: 4000, refill: 2000, distM: 342, firstCrash: 0,
                     every1000: ["b5e9ea08df7e20a7", "1d017a4bf8f2c7d8", "873add851528ac35", "3fd0ebae34b1934f"], final: "3fd0ebae34b1934f"),
        RandomScript(seed: 20261231, startX: 67108864, style: 1, steps: 6000, refill: 2000, distM: 607, firstCrash: 0,
                     every1000: ["25d46d7e0106a140", "add9e75d286ee53b", "3fd1feae35060583", "3381debebc541b9a", "8f305f32f7a4ab30", "baf741749fab4000"], final: "baf741749fab4000"),
        RandomScript(seed: 0xFFFFFFFFFFFFFFFF, startX: 67108864, style: 0, steps: 4000, refill: 0, distM: 106, firstCrash: 1391,
                     every1000: ["d303f91c69945e2b", "3daa1c2b753c4db8", "8f27521956f0f147", "5026ceff572efd58"], final: "5026ceff572efd58"),
        RandomScript(seed: 0x8000000000000005, startX: 67108864, style: 1, steps: 4000, refill: 2000, distM: 398, firstCrash: 0,
                     every1000: ["7bef4ee9589cacc6", "e3af705277ee955e", "e3df85b3d99c0377", "3c5f287448d0ccb1"], final: "3c5f287448d0ccb1"),
        RandomScript(seed: 0x123456789ABCDEF, startX: 67108864, style: 2, steps: 4000, refill: 0, distM: 0, firstCrash: 0,
                     every1000: ["793d1b35140fa632", "a1400103229a443a", "7371969eec2866a7", "8091e34baf079984"], final: "8091e34baf079984"),
        RandomScript(seed: 7, startX: -503316480, style: 2, steps: 3000, refill: 0, distM: 23, firstCrash: 0,
                     every1000: ["4aa09f19cdc5f3bb", "41930555aac480c4", "fb4b10348f17ee4d"], final: "fb4b10348f17ee4d"),
        RandomScript(seed: 20261206, startX: -5033165, style: 3, steps: 3000, refill: 0, distM: 24, firstCrash: 0,
                     every1000: ["7c4adbbb08635999", "1318d84398d8f0f0", "9a8ed3f2b5f4839b"], final: "9a8ed3f2b5f4839b"),
        RandomScript(seed: 20261206, startX: 166933299200, style: 1, steps: 3000, refill: 0, distM: 38, firstCrash: 1037,
                     every1000: ["8c23c0693ffede88", "4041e220c5b13867", "8928c1cfbe6a1d85"], final: "8928c1cfbe6a1d85"),
        RandomScript(seed: 0x8000000000000005, startX: 167763783737, style: 0, steps: 3000, refill: 0, distM: 90, firstCrash: 1785,
                     every1000: ["062f01ea5a73ce03", "497d3910347e8985", "fe03f8827b046e06"], final: "fe03f8827b046e06"),
        RandomScript(seed: 20261212, startX: 33554432000, style: 0, steps: 4000, refill: 2000, distM: 0, firstCrash: 1214,
                     every1000: ["d25dab58cf130f44", "2accce1258c9a16c", "b00d858182d93213", "8fbb100cf91e858c"], final: "8fbb100cf91e858c"),
        RandomScript(seed: 20261201, startX: 58720256000, style: 1, steps: 4000, refill: 2000, distM: 44, firstCrash: 874,
                     every1000: ["a26a6b39759096ba", "83b2853647b2a74c", "ee31ceab61347550", "0ce21ff0b1e80fd8"], final: "0ce21ff0b1e80fd8"),
        RandomScript(seed: 99, startX: 224311378, style: 3, steps: 3000, refill: 0, distM: 9, firstCrash: 0,
                     every1000: ["eb951c77135fb7ac", "ca8bf825132c48a6", "c89651ef61ac8e64"], final: "c89651ef61ac8e64"),
        RandomScript(seed: 20261206, startX: 83888143597, style: 2, steps: 3000, refill: 0, distM: 23, firstCrash: 1724,
                     every1000: ["a727201e566bcb9d", "03533621c2ef6858", "741f9a2a62740297"], final: "741f9a2a62740297"),
    ]
    static let randomGames: [RandomGame] = [
        RandomGame(seed: 20261206, goal: 0, limit: 0, style: 1, key: 0xBEEF, maxSteps: 40000, steps: 4429, score: 433, endReason: "crashed", events: 5,
                   every1000: ["bc53ba5b80351829", "a3c497fe383e48ea", "5c6b7ad2f3a690e4", "8574a423aa2e7404"],
                   final: "574ad8292f2ffde0"),
        RandomGame(seed: 0x8000000000000005, goal: 0, limit: 0, style: 1, key: 0xBEF0, maxSteps: 40000, steps: 5410, score: 527, endReason: "crashed", events: 7,
                   every1000: ["4581c199c5c5acf2", "723f47187f249cd5", "5cfcc51b722132fb", "33ed32f71a7a075b", "6a0c3575b55f7599"],
                   final: "07d49b614560ed20"),
        RandomGame(seed: 1, goal: 0, limit: 0, style: 2, key: 0xBEF1, maxSteps: 40000, steps: 4619, score: 0, endReason: "outOfCoffee", events: 3,
                   every1000: ["8072463d67568c86", "5fdb2f4ce9cd6e0d", "0adcd48da7338b74", "ce8fed9d73bdfbd5"],
                   final: "062f63bacb3f3f32"),
        RandomGame(seed: 20261231, goal: 1000, limit: 21600, style: 1, key: 0xBEF2, maxSteps: 23000, steps: 9555, score: 1000, endReason: "goal", events: 25,
                   every1000: ["bd2ee302c9e98227", "538697bb3ca1de39", "ebd78951f593f9d0", "c46df0101db6984e", "4bee6eb4e1696eb9", "3c50a5b14e7299b2", "b4bd732ad9323b26", "5a7571537320428d", "300ece5fe4ae9024"],
                   final: "fa1d62446c3b217f"),
        RandomGame(seed: 42, goal: 1000, limit: 6000, style: 0, key: 0xBEF3, maxSteps: 8000, steps: 3660, score: 82, endReason: "outOfCoffee", events: 1,
                   every1000: ["38536a30b0a48824", "d1303b271d30fa14", "e4106d1375d56754"],
                   final: "c8c9f6b3f4eac178"),
        RandomGame(seed: 20261210, goal: 1000, limit: 21600, style: 1, key: 0xBF5E, maxSteps: 23000, steps: 13962, score: 1000, endReason: "goal", events: 34,
                   every1000: ["034b1a39c98fb5f4", "a85151c844529b60", "cc426051ab64be1f", "45a31aaa4da7916a", "313e6abf32fe807f", "1b532f88a65e93b2", "0bf5d54a7a47a595", "3ba745c9ba1601d0", "79a4f8360bb8024c", "565766a5ec6d045f", "a993c7057d465d4a", "f1f8a4a711eb16d4", "70d2a0a939002f2c"],
                   final: "c745f29aee22ac9c"),
        RandomGame(seed: 20261201, goal: 1000, limit: 21600, style: 1, key: 0xBF55, maxSteps: 23000, steps: 10807, score: 666, endReason: "outOfCoffee", events: 23,
                   every1000: ["6d39938e26d334a7", "2528a880f610e6f4", "9ff175b3239c937f", "784754cc08e61251", "23e4f12737b84ce2", "214845d48d72b5c7", "1448341c43b51965", "636c8484822f5595", "262fe14a81eeeed8", "c189f60515cc56e0"],
                   final: "654764b63202b1ff"),
    ]

    @Test("무작위 입력 대본 16개(씨앗 열둘 · 누름 꼴 넷 · 음수 x · 10 km 너머 · 가파른 3.5 km): 시제품과 1,000걸음마다 비트까지 같다")
    func randomScriptsMatchThePrototype() {
        var finals: Set<String> = []
        var runs: [RandomRun] = []
        for (i, script) in Self.randomScripts.enumerated() {
            let run = Self.runRandomScript(index: i, script)
            runs.append(run)
            #expect(run.every1000 == script.every1000, "대본 \(i)(씨앗 \(script.seed)) 이 시제품과 갈렸다")
            #expect(run.final == script.final, "대본 \(i) 끝 해시")
            #expect(run.distM == script.distM && run.firstCrash == script.firstCrash, "대본 \(i) 거리 \(run.distM) · 첫 넘어짐 \(run.firstCrash)")
            finals.insert(run.final)
        }
        // 기준선: 대본마다 끝이 달라야 비교가 공허하지 않다 · 입력 꼴이 실제로 섞인다.
        #expect(finals.count == Self.randomScripts.count, "대본 끝 해시가 겹친다 — 입력이 지형 · 차에 안 닿는다")
        // 입력 열 자체도 파이썬과 같다(뗌 · 가속 · 브레이크 · 둘 다 걸음 수) — 섞음 꼴엔 넷이 다 나오고, 뒤로 위주 꼴은 브레이크가 많다.
        #expect(runs[0].codes == [644, 1_488, 1_277, 591], "섞음 꼴 입력 열이 파이썬과 다르다: \(runs[0].codes)")
        #expect(runs[7].codes == [731, 662, 2_445, 162], "뒤로 위주 꼴 입력 열이 파이썬과 다르다: \(runs[7].codes)")
        // 덮은 자리(결과로 잰다): 음수 x 깊이 · 0 m 를 넘나듦 · 10 km 너머 · 넘어진 뒤 1,000걸음 넘게 구름.
        #expect(runs[7].minX < -80 * HillFixed.one && runs[8].minX < -40 * HillFixed.one, "음수 x 를 못 덮었다")
        #expect(runs[9].minX < 0 && runs[9].maxX > 20 * HillFixed.one, "0 m 를 넘나들지 않았다")
        #expect(runs[11].maxX > (10_000 + 80) * HillFixed.one, "10 km 를 넘지 않았다")
        #expect(Self.randomScripts.filter { $0.firstCrash > 0 && $0.steps - $0.firstCrash > 1_000 }.count >= 5)
    }

    @Test("무작위 입력 판 7개(혼자 셋 · 1:1 넷 — 넘어짐 · 다시 출발 · 결승 · 연료 끝): 게임 층 참조 구현과 1,000걸음마다 같다")
    func randomGamesMatchTheReference() {
        var respawns = 0
        for spec in Self.randomGames {
            let run = Self.runRandomGame(spec)
            #expect(run.every1000 == spec.every1000, "판(씨앗 \(spec.seed)) 이 참조 구현과 갈렸다")
            #expect(Self.hash16(run.game.fingerprintFields) == spec.final && run.steps == spec.steps, "씨앗 \(spec.seed) 끝")
            #expect(run.game.score == spec.score && run.game.eventCount == spec.events, "씨앗 \(spec.seed) 점수 \(run.game.score)")
            #expect(run.game.endReason.flatMap { Self.reasonNames[$0] } == spec.endReason, "씨앗 \(spec.seed) 끝 까닭")
            #expect(run.game.phase == .result)
            respawns += run.game.crashCount
        }
        #expect(respawns == 11, "1:1 다시 출발을 덮지 못했다")
    }

    // MARK: 소스 계약

    static let engineFiles = ["HillFixed.swift", "HillTerrain.swift", "HillCar.swift", "HillGame.swift", "HillStunt.swift"]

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

    /// `[Int64: Int]` · `[String: [Int]]` 꼴 사전 타입 글자 수(배열 첨자 · 삼항 · 인자 이름은 소문자라 안 걸린다).
    static func collectionTypeLiterals(in code: String) -> Int {
        let pattern = try! NSRegularExpression(pattern: #"\[\s*[A-Z][A-Za-z0-9_.]*\??\s*:\s*[\[A-Z]"#)
        return pattern.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
    }

    @Test("엔진 소스 계약: 네 파일 모두 — 부동소수 · 벽시계 · 프레임 상수 · 흐림 · 초월함수 · 사전 순회 · 무작위 없음, 감기 산술은 해시에만")
    func engineSourcesStayIntegerAndClockFree() throws {
        // 기준선: 금지 이름 검사가 실제로 잡는다(못 잡는 검사는 늘 초록이다).
        #expect(Self.collectionTypeLiterals(in: "var seen: [Int64: Int] = [:]; let m: [String: [Int]]") == 2)
        #expect(Self.collectionTypeLiterals(in: "quarterTable[j + 1]; x[a ? b : c]; rndSigned(seed: seed)") == 0)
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
            // 순서 · 값이 실행마다 바뀌는 것(해시 씨앗을 섞는 사전 · 집합 순회, 무작위, 식별자, 기기 시계 · 시간대)도 엔진엔 없다.
            for unstable in ["Dictionary", "Set<", "Set(", ".random", "SystemRandomNumberGenerator", "hashValue", "Hasher", "UUID",
                             "ProcessInfo", "Calendar.current", "TimeZone.current", "Locale"] {
                #expect(!code.contains(unstable), "\(name) 에 `\(unstable)` — 기기 · 실행마다 순서나 값이 달라질 수 있다")
            }
            #expect(Self.collectionTypeLiterals(in: code) == 0, "\(name) 에 사전 · 집합 꼴 `[키: 값]` 이 있다 — 순회 차례가 실행마다 다르다")
            for line in code.split(separator: "\n") where line.contains("&*") || line.contains("&+") || line.contains("&-") {
                wrapLines.append("\(name): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        // 감기 산술은 해시 두 줄(섞기 · h3) 에만 — 물리 곱은 `*` 라 넘치면 시험에서 죽는다.
        // 넷째: 묘기 코스(12-18) 자리 고르기 섞기 `stuntMix` — 해시다.
        #expect(wrapLines.count == 4, "감기 산술 자리: \(wrapLines)")
        #expect(wrapLines.allSatisfy { $0.hasPrefix("HillFixed.swift: z = (z ^") || $0.hasPrefix("HillFixed.swift: mix64(mix64(seed &+")
            || $0.hasPrefix("HillFixed.swift: mix64((seed ^ salt) &+") },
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
            case .loopIn: row = ("loopIn", 0)
            case .loopSlow: row = ("loopSlow", 0)
            case .loop: row = ("loop", 1)
            case .flip(let n): row = ("flip", n)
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

        // ⑧ 무작위 입력(검토 갈래): 차 16 대본은 시제품 `hillsim.Car`, 판 7개는 게임 층 참조 구현과 같은 값이다(시험이 고정값으로 잰다).
        // 안드로이드는 `draw` 줄로 같은 입력 열을 만들어 1,000걸음마다 해시를 맞춘다 — 음수 x · 10 km 너머 · 뒤집혀 구르기까지.
        let scriptRows: [JSONValue] = randomScripts.enumerated().map { i, script in
            let run = runRandomScript(index: i, script)
            return .object([
                "seed": .string(String(script.seed)), "startX": .int(script.startX), "style": .int(Int64(script.style)),
                "steps": .int(Int64(script.steps)), "refill": .int(Int64(script.refill)),
                "every1000": .array(run.every1000.map { .string($0) }), "final": .string(run.final),
                "distM": .int(Int64(run.distM)), "firstCrash": .int(Int64(run.firstCrash)),
            ])
        }
        let gameRows: [JSONValue] = randomGames.map { spec in
            let run = runRandomGame(spec)
            return .object([
                "seed": .string(String(spec.seed)), "key": .int(Int64(spec.key)), "goal": .int(Int64(spec.goal)),
                "limit": .int(Int64(spec.limit)), "style": .int(Int64(spec.style)), "maxSteps": .int(Int64(spec.maxSteps)),
                "steps": .int(Int64(run.steps)), "every1000": .array(run.every1000.map { .string($0) }),
                "final": .string(hash16(run.game.fingerprintFields)), "score": .int(Int64(run.game.score)),
                "endReason": .string(run.game.endReason.flatMap { reasonNames[$0] } ?? "none"), "events": .int(Int64(run.game.eventCount)),
            ])
        }
        var styleRows: [String: JSONValue] = [:]
        for (i, st) in randomStyles.enumerated() {
            styleRows[String(i)] = .array([.int(Int64(st.maxLen)), ints([Int64(st.b0), Int64(st.b1), Int64(st.b2)])])
        }
        docs["hill-random.json"] = .object([
            "golden": .string("hill/random"), "scriptKey": .int(Int64(randomScriptKey)),
            "draw": .string("r_k = mix64(scriptKey + index + 0x9E3779B97F4A7C15 * (k + 1)) mod 2^64; length = 1 + r % maxLen; pick = (r >> 32) % 100"),
            "styles": .object(styleRows),
            "codes": .string("0 none, 1 gas, 2 brake, 3 both (pick < b0 -> 0, < b1 -> 1, < b2 -> 2, else 3)"),
            "refillRule": .string("after each step: if refill > 0 and tick % refill == 0 then fuel = 3600"),
            "fields": .string("car18,tick,contacts,airborne,crashed"), "scripts": .array(scriptRows),
            "games": .array(gameRows),
            "gameFields": .string("car18,phase,overLeft,tick,score,nextCoffee,emptyTicks,stillTicks,wob,wobV,camX,camY,zoom,respawnLeft,rearSpin,frontSpin,eventCount"),
            "gameRule": .string("start, then each loop i: step with tape[i] (input ignored outside running); stop at result or maxSteps"),
        ])

        return docs.mapValues { $0.text + "\n" }
    }

    @Test("골든 여덟 장: 합 50 KB 안 · JSON 으로 읽힌다 · CHECK_HILL_GOLDEN_DIR 이면 그 폴더에 쓴다")
    func goldenDocumentsFitTheBudget() throws {
        let docs = Self.goldenDocuments()
        #expect(docs.keys.sorted() == ["duel-hill.json", "hill-coffee.json", "hill-game.json", "hill-qt.json", "hill-random.json",
                                       "hill-scripted.json", "hill-tape.json", "hill-terrain.json"])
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
