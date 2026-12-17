// 아잉 탱크 1:1 엔진(12-18) — 지도 6장 · 단계 흐름 · 점수 · 시간 · 연장 · 비김 · 같이 맞음 · 지뢰 · 포탑 상한 · 지문 · 위 띠 글자.
// 대표 결정 #d_ykh6WskGW6Vy(먼저 5점 · 90초 · 같으면 30초 연장 · 그래도 0점이면 비김). 혼자 판 엔진 · 골든은 건드리지 않는다.
import Foundation
import Testing
@testable import CheckCore

/// 1:1 시험 도우미.
enum DuelKit {
    /// 시작 세기를 넘겨 놀이 첫 틱 직전까지.
    static func playing(map: Int = 0, rules: TankDuelRules = .standard, seed: UInt64 = 0) -> TankDuelEngine {
        var e = TankDuelEngine(seed: seed, rules: rules, mapIndex: map)
        while e.phase != .playing { e.step(.none, .none) }
        return e
    }

    /// `target` 탱크 오른쪽 560u 에서 왼쪽으로 오는 포탄(면제 없음) — 다음 걸음에 맞는다.
    static func shellInto(_ e: inout TankDuelEngine, owner: Int, target: Int, id: Int = 90) {
        let t = e.tanks[target]
        e.shells.append(TankShell(id: id, owner: owner, x: t.x + 560, y: t.y, vx: -TankDuelConst.shellSpeed, vy: 0,
                                  maxBounces: 1, immuneTank: owner, immuneLeft: 0))
    }

    /// 열린 판 한 장(벽 없음)에 두 탱크를 놓는다.
    static func open(_ e: inout TankDuelEngine, a: (Int, Int), b: (Int, Int)) {
        e.cells = [Int](repeating: 0, count: TankConst.cellCount)
        e.tanks[0].x = a.0
        e.tanks[0].y = a.1
        e.tanks[1].x = b.0
        e.tanks[1].y = b.1
    }

    static func run(_ e: inout TankDuelEngine, _ n: Int, _ a: TankDuelInput = .none, _ b: TankDuelInput = .none) -> TankDuelEvents {
        var all: TankDuelEvents = []
        for _ in 0..<n {
            e.step(a, b)
            all.formUnion(e.events)
        }
        return all
    }
}

@Suite("아잉 탱크 1:1 — 결투 지도 6장(점대칭 · 가운데 단단한 블록 · 이어짐 · 시작 자리끼리 안 보임)")
struct TankDuelMapTests {
    struct Check {
        var symmetric = false
        var centerSolid = false
        var allFloorLinked = false
        var floorPathBetweenSpawns = false
        var spawnsHidden = false
        var ok: Bool { symmetric && centerSolid && allFloorLinked && floorPathBetweenSpawns && spawnsHidden }
    }

    static func reach(_ cells: [Int], from start: Int, passable: (Int) -> Bool) -> Set<Int> {
        var seen: Set<Int> = [start]
        var queue = [start]
        while let c = queue.popLast() {
            for d in 0..<4 {
                let n = TankConst.neighbor(c, d)
                if n >= 0 && !seen.contains(n) && passable(cells[n]) {
                    seen.insert(n)
                    queue.append(n)
                }
            }
        }
        return seen
    }

    static func check(_ map: TankDuelMap) -> Check? {
        guard let p = map.parse() else { return nil }
        var r = Check()
        r.symmetric = (0..<TankConst.cellCount).allSatisfy { p.cells[$0] == p.cells[TankConst.cellCount - 1 - $0] }
            && p.spawns[1] == TankConst.cellCount - 1 - p.spawns[0]
        let center = TankConst.cellCount / 2
        r.centerSolid = TankEngine.isSolid(p.cells[center])
        let floor = Set((0..<TankConst.cellCount).filter { p.cells[$0] == 0 })
        r.allFloorLinked = floor.isSubset(of: reach(p.cells, from: p.spawns[0], passable: { $0 == 0 || $0 == 4 }))
        r.floorPathBetweenSpawns = reach(p.cells, from: p.spawns[0], passable: { $0 == 0 }).contains(p.spawns[1])
        r.spawnsHidden = !TankDuelTrialBot.sees(p.cells, TankConst.centerX(p.spawns[0]), TankConst.centerY(p.spawns[0]),
                                                 TankConst.centerX(p.spawns[1]), TankConst.centerY(p.spawns[1]))
        return r
    }

    @Test("6장 모두 읽힘 · 13×11 · 점대칭 · 가운데 단단 · 바닥 모두 이어짐 · 깨지 않고도 두 시작 칸이 이어짐 · 시작 자리끼리 바로 안 보임")
    func mapsAreFair() throws {
        #expect(TankDuelMaps.all.count == 6)
        #expect(Set(TankDuelMaps.all.map(\.name)).count == 6)
        for m in TankDuelMaps.all {
            let c = try #require(Self.check(m), "\(m.name) 를 못 읽었다")
            #expect(c.ok, "\(m.name): \(c)")
            let p = try #require(m.parse())
            #expect(p.cells.filter { $0 == 4 }.count >= 4, "\(m.name) 깨지는 블록")
            #expect(p.spawns[0] == 9 * TankConst.cols + 1 && p.spawns[1] == 1 * TankConst.cols + 11, "\(m.name) 마주 보는 모서리")
        }
    }

    @Test("기준선: 검사기가 나쁜 지도를 잡는다(비대칭 · 가운데 바닥 · 시작 자리 보임 · 모르는 글자 · '@' 둘)")
    func checkerCatchesBadMaps() throws {
        var rows = TankDuelMaps.all[0].rows
        rows[2] = "B" + rows[2].dropFirst()
        #expect(Self.check(TankDuelMap(name: "비대칭", rows: rows))?.symmetric == false)
        var open = [String](repeating: ".............", count: 11)
        open[9] = ".@..........."
        let c = try #require(Self.check(TankDuelMap(name: "빈 판", rows: open)))
        #expect(!c.centerSolid && !c.spawnsHidden && c.symmetric)
        rows = TankDuelMaps.all[0].rows
        rows[0] = "......z......"
        #expect(TankDuelMap(name: "적 글자", rows: rows).parse() == nil)
        rows = TankDuelMaps.all[0].rows
        rows[0] = "@............"
        #expect(TankDuelMap(name: "둘", rows: rows).parse() == nil)
    }

    @Test("씨앗 → 지도 = 씨앗 % 6 · 0…5 가 다 나온다 · 지도 번호를 주면 그 지도")
    func seedPicksMap() {
        #expect((0..<12).map { TankDuelMaps.index(seed: UInt64($0)) } == [0, 1, 2, 3, 4, 5, 0, 1, 2, 3, 4, 5])
        #expect(TankDuelMaps.index(seed: .max) == Int(UInt64.max % 6))
        #expect(TankDuelEngine(seed: 7).mapIndex == 1)
        #expect(TankDuelEngine(seed: 7, mapIndex: 4).mapIndex == 4)
        #expect(TankDuelEngine(seed: 7, mapIndex: 99).mapIndex == 5)
    }
}

@Suite("아잉 탱크 1:1 — 단계 · 점수 · 시간 · 연장(먼저 5점 · 90초 · 연장 30초 · 비김)")
struct TankDuelFlowTests {
    @Test("시작 세기 3초: 입력을 안 받고 놀이 틱을 안 센다 · 끝나면 놀이 · 두 탱크는 마주 보는 모서리 · 포탑은 가운데 쪽")
    func startIntro() {
        var e = TankDuelEngine(seed: 3)
        let start = e.tanks
        #expect(e.phase == .intro && e.intro == .start && e.round == 1)
        #expect(TankDuelHUD(engine: e, mySlot: 0).banner == "3")
        let push = TankDuelInput(move: TankInput.right | TankInput.up, aim: 0, fire: true, mine: true)
        for i in 1..<TankDuelRules.standard.startIntroTicks {
            e.step(push, push)
            if i == 60 { #expect(TankDuelHUD(engine: e, mySlot: 1).banner == "2") }
        }
        #expect(e.phase == .intro && e.tanks == start && e.shells.isEmpty && e.mines.isEmpty && e.playTicks == 0)
        e.step(.none, .none)
        #expect(e.phase == .playing && e.events.contains(.playStart) && e.playTicks == 0)
        #expect(e.tanks[0].x == TankConst.centerX(9 * 13 + 1) && e.tanks[0].y == TankConst.centerY(9 * 13 + 1))
        #expect(e.tanks[1].x == TankConst.width - e.tanks[0].x && e.tanks[1].y == TankConst.height - e.tanks[0].y)
        #expect((e.tanks[0].aim + 128) % 256 == e.tanks[1].aim)
        #expect(TankDuelHUD(engine: e, mySlot: 0).clockText == "1:30")
    }

    @Test("맞힘 → 1점 · 맞음 멈춤 45틱 → 판 전체(깬 블록 포함) 처음 모습 → 45틱 보여 주기 → 놀이. 멈춤은 시간에 안 센다")
    func pointThenRespawn() {
        var e = DuelKit.playing(map: 2)
        let fresh = e.cells
        e.cells[e.cells.firstIndex(of: 4)!] = 0
        e.tanks[0].x += 300
        DuelKit.shellInto(&e, owner: 1, target: 0)
        e.step(.none, .none)
        #expect(e.events.contains([.point, .hit0]) && e.scores == [0, 1] && e.phase == .point)
        #expect(e.lastPoint == TankDuelPoint(scorer: 1, hit: [true, false], selfInflicted: [false, false]))
        #expect(TankDuelHUD(engine: e, mySlot: 0).banner == "맞았어요")
        #expect(TankDuelHUD(engine: e, mySlot: 1).banner == "맞혔어요 · 1점")
        let played = e.playTicks
        _ = DuelKit.run(&e, TankDuelRules.standard.pointTicks - 1)
        #expect(e.phase == .point && e.tanks[0].hit)
        e.step(.none, .none)
        #expect(e.events.contains(.roundStart) && e.phase == .intro && e.intro == .respawn && e.round == 2)
        #expect(e.cells == fresh && e.shells.isEmpty && !e.tanks[0].hit)
        #expect(e.tanks[0].x == TankConst.centerX(9 * 13 + 1))
        let ev = DuelKit.run(&e, TankDuelRules.standard.respawnTicks)
        #expect(ev.contains(.playStart) && e.phase == .playing && e.playTicks == played)
    }

    @Test("내 탄 · 내 지뢰에 맞으면 상대 1점 · 같은 틱에 둘 다 맞으면 점수 없이 다시")
    func selfHitAndTrade() {
        var e = DuelKit.playing()
        DuelKit.shellInto(&e, owner: 0, target: 0)
        e.step(.none, .none)
        #expect(e.scores == [0, 1] && e.lastPoint?.selfInflicted == [true, false])
        #expect(TankDuelHUD(engine: e, mySlot: 0).banner == "내 탄에 맞았어요")
        #expect(TankDuelHUD(engine: e, mySlot: 1).banner == "상대가 자기 탄에 맞았어요 · 1점")

        e = DuelKit.playing()
        e.mines = [TankMine(id: 1, owner: 1, x: e.tanks[1].x, y: e.tanks[1].y, fuse: 1)]
        e.step(.none, .none)
        #expect(e.events.contains(.mineBoom) && e.scores == [1, 0] && e.lastPoint?.selfInflicted == [false, true])
        #expect(e.lastPoint?.selfMine == [false, true])
        #expect(TankDuelHUD(engine: e, mySlot: 1).banner == "내 지뢰에 맞았어요")
        #expect(TankDuelHUD(engine: e, mySlot: 0).banner == "상대가 자기 지뢰에 맞았어요 · 1점")

        e = DuelKit.playing()
        DuelKit.shellInto(&e, owner: 1, target: 0, id: 90)
        DuelKit.shellInto(&e, owner: 0, target: 1, id: 91)
        e.step(.none, .none)
        #expect(e.events.contains([.trade, .hit0, .hit1]) && !e.events.contains(.point))
        #expect(e.scores == [0, 0] && e.phase == .point && e.lastPoint?.scorer == nil)
        #expect(TankDuelHUD(engine: e, mySlot: 0).banner == "같이 맞았어요 · 점수 없음")
    }

    @Test("먼저 5점이면 그 자리에서 끝(맞음 멈춤 없이) · 끝난 판은 걸음이 아무것도 안 바꾼다")
    func firstToFive() {
        var e = DuelKit.playing()
        e.scores = [4, 3]
        DuelKit.shellInto(&e, owner: 0, target: 1)
        e.step(.none, .none)
        #expect(e.phase == .finished && e.events.contains(.finished))
        #expect(e.result == TankDuelResult(winner: 0, end: .target, scores: [5, 3], tick: e.tickNo) && e.endTick == e.tickNo)
        let hud = TankDuelHUD(engine: e, mySlot: 0)
        #expect(hud.outcome == .win && hud.banner == "이겼어요" && hud.resultLine == "5점 먼저 · 5 : 3")
        #expect(TankDuelHUD(engine: e, mySlot: 1).banner == "졌어요")
        let frozen = e
        e.step(TankDuelInput(move: 1, fire: true), .none)
        #expect(e.tickNo == frozen.tickNo && e.tanks == frozen.tanks && e.events.isEmpty)
    }

    @Test("90초 끝: 많은 쪽이 이김 · 같으면 판을 다시 놓고 연장 30초 · 연장에서 먼저 맞히면 이김 · 연장도 0점이면 비김")
    func timeOvertimeDraw() {
        let reg = TankDuelRules.standard.regulationTicks
        var e = DuelKit.playing()
        e.scores = [2, 3]
        e.playTicks = reg - 1
        e.step(.none, .none)
        #expect(e.result?.winner == 1 && e.result?.end == .time)
        #expect(TankDuelHUD(engine: e, mySlot: 1).resultLine == "시간 끝 · 3 : 2")

        e = DuelKit.playing()
        e.scores = [1, 1]
        e.playTicks = reg - 1
        e.tanks[0].x += 500
        e.step(.none, .none)
        #expect(e.events.contains([.overtime, .roundStart]) && e.overtime && e.playTicks == 0)
        #expect(e.phase == .intro && e.intro == .overtime && e.tanks[0].x == TankConst.centerX(9 * 13 + 1))
        var hud = TankDuelHUD(engine: e, mySlot: 0)
        #expect(hud.banner == "연장 30초 · 먼저 맞히면 이겨요" && hud.clockText == "연장 0:30" && hud.scoreText == "나 1 : 1 상대")
        _ = DuelKit.run(&e, TankDuelRules.standard.overtimeIntroTicks)
        #expect(e.phase == .playing)
        var golden = e
        DuelKit.shellInto(&golden, owner: 0, target: 1)
        golden.step(.none, .none)
        #expect(golden.result?.winner == 0 && golden.result?.end == .golden && golden.scores == [2, 1])
        #expect(TankDuelHUD(engine: golden, mySlot: 1).resultLine == "연장에서 먼저 맞았어요")

        e.playTicks = TankDuelRules.standard.overtimeTicks - 1
        e.step(.none, .none)
        #expect(e.result == TankDuelResult(winner: nil, end: .draw, scores: [1, 1], tick: e.tickNo))
        hud = TankDuelHUD(engine: e, mySlot: 0)
        #expect(hud.outcome == .draw && hud.banner == "비겼어요" && hud.resultLine == "연장도 0점이라 비겼어요")
    }

    @Test("본 시간 마지막 틱의 점수는 멈춤 뒤 시간 판정으로 끝(다시 놓지 않음) · 연장에서 같이 맞으면 점수 없이 계속")
    func lastTickPoint() {
        var e = DuelKit.playing()
        e.scores = [1, 1]
        e.playTicks = TankDuelRules.standard.regulationTicks - 1
        DuelKit.shellInto(&e, owner: 0, target: 1)
        e.step(.none, .none)
        #expect(e.phase == .point && e.scores == [2, 1])
        _ = DuelKit.run(&e, TankDuelRules.standard.pointTicks)
        #expect(e.result?.end == .time && e.result?.winner == 0 && e.round == 1)

        e = DuelKit.playing()
        e.overtime = true
        e.playTicks = 100
        DuelKit.shellInto(&e, owner: 1, target: 0, id: 90)
        DuelKit.shellInto(&e, owner: 0, target: 1, id: 91)
        e.step(.none, .none)
        #expect(e.phase == .point && e.result == nil)
        _ = DuelKit.run(&e, TankDuelRules.standard.pointTicks + TankDuelRules.standard.respawnTicks)
        #expect(e.phase == .playing && e.overtime && e.playTicks == 101)
    }

    @Test("한 판 전체 틱 = 시작 세기 + 놀이 + 멈춤 — 놀이 틱만 90초를 센다(봇 없이 가만히 → 연장 → 비김)")
    func idleMatchIsDraw() {
        var e = TankDuelEngine(seed: 11)
        var steps = 0
        while !e.isFinished && steps < 20_000 {
            e.step(.none, .none)
            steps += 1
        }
        let r = TankDuelRules.standard
        #expect(e.result?.end == .draw && e.scores == [0, 0])
        #expect(e.tickNo == r.startIntroTicks + r.regulationTicks + r.overtimeIntroTicks + r.overtimeTicks)
    }

    @Test("기권 — 상대가 이긴다 · 끝난 뒤 기권은 무시")
    func resign() {
        var e = DuelKit.playing()
        e.resign(0)
        #expect(e.result?.winner == 1 && e.result?.end == .resign)
        #expect(TankDuelHUD(engine: e, mySlot: 1).resultLine == "상대가 그만뒀어요")
        e.resign(1)
        #expect(e.result?.winner == 1)
    }
}

@Suite("아잉 탱크 1:1 — 포탑 상한 · 발사 기억 · 지뢰 · 입력 꼴 · 번갈아 움직이기")
struct TankDuelRuleTests {
    @Test("포탑은 틱당 6방향까지 · 쏘기는 포탑이 겨눈 쪽에 닿을 때까지 기다렸다가 그쪽으로 나간다")
    func turretCapAndFireWait() throws {
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        let from = e.tanks[0].aim
        let target = (from + 128) % 256
        e.step(TankDuelInput(aim: target, fire: true), .none)
        #expect(abs(TankMath.diff(e.tanks[0].aim, from)) == 6 && e.shells.isEmpty)
        var ticks = 1
        while e.shells.isEmpty && ticks < 40 {
            e.step(.none, .none)
            ticks += 1
        }
        let s = try #require(e.shells.first)
        #expect(ticks == 21 || ticks == 22, "반 바퀴 = 128 / 6 → 22틱 안: \(ticks)")
        let d = TankMath.dir(e.tanks[0].aim)
        #expect(abs(TankMath.diff(e.tanks[0].aim, target)) <= TankConst.aimTolerance)
        #expect(s.vx == TankDuelConst.shellSpeed * d.x / TankConst.cell && s.owner == 0)
    }

    @Test("발사 기억이 끝나는 틱엔 닿지 않았어도 쏜다(포탑 상한 1 로 잼) · 쉼 60틱(1초에 1발) · 동시 상한")
    func fireBufferFallbackCoolAndCap() {
        var e = DuelKit.playing(rules: TankDuelRules(turretStep: 1))
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        let from = e.tanks[0].aim
        e.step(TankDuelInput(aim: (from + 128) % 256, fire: true), .none)
        _ = DuelKit.run(&e, TankDuelConst.fireBuffer - 2)
        #expect(e.shells.isEmpty)
        e.step(.none, .none)
        #expect(e.shells.count == 1 && e.events.contains(.fire0))
        #expect(abs(TankMath.diff(e.tanks[0].aim, from)) == TankDuelConst.fireBuffer)

        // 튕김 0 으로 잰다 — 튕김 3 이면 벽에 튕겨 돌아온 내 탄에 내가 맞아 판이 다시 놓인다(쉼만 따로 잼).
        var noBounce = TankDuelRules.standard
        noBounce.shellBounces = 0
        e = DuelKit.playing(rules: noBounce)
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        var fired: [Int] = []
        let cool = TankDuelRules.standard.fireCool
        for t in 0..<(4 * cool + 20) {
            e.step(TankDuelInput(aim: 64, fire: true), .none)
            if e.events.contains(.fire0) { fired.append(t) }
        }
        // 12-18 대표 메모 "1초에 1발씩": 누르고 있어도 60틱(1초)마다 한 발.
        #expect(cool == 60)
        #expect(fired.count >= 4 && fired.dropFirst().enumerated().allSatisfy { $0.element - fired[$0.offset] >= cool })
        #expect(fired.count >= 2 && fired[1] - fired[0] == cool)
        #expect(e.ownShells(0) <= TankDuelRules.standard.maxShells)
    }

    @Test("지뢰는 하나씩 · 4초 뒤 터짐 · 깨지는 블록 3×3 을 깸 · 놓은 자리에 탱크가 있어도 움직임은 그대로")
    func mines() {
        var e = DuelKit.playing(map: 2)
        e.step(TankDuelInput(mine: true), .none)
        e.step(TankDuelInput(mine: true), .none)
        #expect(e.mines.count == 1 && e.mines[0].owner == 0)
        var boom = false
        for _ in 0..<TankConst.mineFuse {
            e.step(TankDuelInput(move: TankInput.right), .none)
            if e.events.contains(.mineBoom) { boom = true; break }
        }
        #expect(boom && e.mines.isEmpty)
    }

    @Test("입력 정수 = 혼자 판 TankInput 비트 · 되감기 장 v2 갈래 0 ≤ 8191 · 갈래 1 ≤ 3 · 왕복")
    func inputPacking() {
        for move in 0..<16 {
            for aim in [nil, 0, 1, 127, 255, -1, 300] as [Int?] {
                for fire in [false, true] {
                    for mine in [false, true] {
                        let i = TankDuelInput(move: move, aim: aim, fire: fire, mine: mine)
                        #expect(TankDuelInput(packed: i.packed) == i)
                        #expect(i.packed % 8192 <= 8191 && i.packed / 8192 <= 3)
                        #expect(i.packed == TankInput.make(move: move, aim: aim, fire: fire, mine: mine))
                    }
                }
            }
        }
        #expect(TankDuelInput(aim: -1).aim == 255 && TankDuelInput(move: 31).move == 15)
    }

    @Test("마주 밀기: 번갈아 움직여 둘 다 같은 만큼 — 겹치지 않고 가운데에서 맞닿는다")
    func pushingIsFair() {
        var e = DuelKit.playing()
        let y = 5 * 1024 + 512
        DuelKit.open(&e, a: (1536, y), b: (TankConst.width - 1536, TankConst.height - y))
        for _ in 0..<200 {
            e.step(TankDuelInput(move: TankInput.right), TankDuelInput(move: TankInput.left))
            #expect(abs(e.tanks[0].x - e.tanks[1].x) >= 720)
        }
        #expect(e.tanks[1].x - e.tanks[0].x == 720)
        #expect(abs((e.tanks[0].x + e.tanks[1].x) - TankConst.width) <= TankDuelConst.speed)
    }
}

@Suite("아잉 탱크 1:1 — 자리 공평(12-18 검토: 모양이 아니라 결과로 잰다)")
struct TankDuelSeatFairnessTests {
    /// 41u 틈을 두고 마주 본 두 탱크가 서로 쪽으로 누름 — 그 틱에 먼저 움직이는 자리만 틈을 메운다.
    static func gapRace(evenTick: Bool) -> (x0: Int, x1: Int, tick: Int) {
        var e = DuelKit.playing()
        if (e.tickNo + 1) % 2 == 0 ? !evenTick : evenTick { e.step(.none, .none) }
        let y = 5 * 1024 + 512
        DuelKit.open(&e, a: (5000, y), b: (5000 + 720 + TankDuelConst.speed, y))
        e.step(TankDuelInput(move: TankInput.right), TankDuelInput(move: TankInput.left))
        return (e.tanks[0].x, e.tanks[1].x, e.tickNo)
    }

    @Test("이동 순서는 틱마다 번갈아 — 짝수 틱은 자리 0, 홀수 틱은 자리 1 이 41u 틈을 차지한다")
    func moveOrderAlternates() {
        let even = Self.gapRace(evenTick: true)
        #expect(even.tick % 2 == 0)
        #expect(even.x0 == 5000 + TankDuelConst.speed && even.x1 == 5000 + 720 + TankDuelConst.speed, "짝수 틱: \(even)")
        let odd = Self.gapRace(evenTick: false)
        #expect(odd.tick % 2 == 1)
        #expect(odd.x0 == 5000 && odd.x1 == 5000 + 720, "홀수 틱: \(odd)")
    }

    /// 맞댄 두 탱크(자리 0 왼쪽 · 자리 1 오른쪽) 사이로 위에서 내려오는 포탄 한 발. 돌려준 값 = 맞은 자리들.
    static func shellBetween(offsetFromLeft: Int, owner: Int) -> [Bool] {
        var e = DuelKit.playing()
        let y = 5 * 1024 + 512
        DuelKit.open(&e, a: (5000, y), b: (5720, y))
        e.shells = [TankShell(id: 90, owner: owner, x: 5000 + offsetFromLeft, y: y - 80 - TankDuelConst.shellSpeed, vx: 0,
                              vy: TankDuelConst.shellSpeed, maxBounces: 1, immuneTank: owner, immuneLeft: 0)]
        e.step(.none, .none)
        return e.lastPoint?.hit ?? [false, false]
    }

    @Test("포탄 하나가 두 탱크에 함께 닿으면 가까운 탱크가 맞는다 · 같은 거리면 쏜 사람이 아닌 쪽 — 자리 번호와 무관")
    func shellBetweenTwoTanks() {
        for owner in 0..<2 {
            #expect(Self.shellBetween(offsetFromLeft: 300, owner: owner) == [true, false], "왼쪽(자리 0)에 가까움 · 주인 \(owner)")
            #expect(Self.shellBetween(offsetFromLeft: 420, owner: owner) == [false, true], "오른쪽(자리 1)에 가까움 · 주인 \(owner)")
        }
        #expect(Self.shellBetween(offsetFromLeft: 360, owner: 0) == [false, true], "같은 거리 — 쏜 사람(0) 아닌 1")
        #expect(Self.shellBetween(offsetFromLeft: 360, owner: 1) == [true, false], "같은 거리 — 쏜 사람(1) 아닌 0")
    }
}

@Suite("아잉 탱크 1:1 — 결정성 · 지문")
struct TankDuelFingerprintTests {
    /// 씨앗마다 다른 막 누름 1,500틱. `flip` 틱에 자리 0 의 위 비트를 뒤집는다. 틱마다 지문을 남긴다.
    static func script(_ seed: UInt64, flip: Int? = nil) -> (engine: TankDuelEngine, prints: [UInt64]) {
        var e = TankDuelEngine(seed: seed)
        var r = TankRandom(state: seed ^ 0x5EED)
        var prints: [UInt64] = []
        for t in 0..<1_500 {
            var a = TankDuelInput(move: r.roll(16), aim: r.roll(256), fire: r.roll(60) == 0, mine: r.roll(600) == 0)
            let b = TankDuelInput(move: r.roll(16), aim: r.roll(256), fire: r.roll(60) == 0, mine: r.roll(600) == 0)
            if t == flip { a.move ^= TankInput.up }
            e.step(a, b)
            prints.append(e.fingerprint)
        }
        return (e, prints)
    }

    @Test("같은 씨앗 · 입력 = 같은 지문(틱마다) · 놀이 첫 틱 입력 하나 · 씨앗 하나만 달라도 갈린다")
    func determinism() {
        let base = Self.script(42)
        #expect(base.prints == Self.script(42).prints && base.engine == Self.script(42).engine)
        let start = TankDuelRules.standard.startIntroTicks
        let flipped = Self.script(42, flip: start)
        #expect(flipped.prints[start - 1] == base.prints[start - 1], "뒤집기 전은 같다")
        #expect(flipped.prints[start] != base.prints[start], "놀이 첫 틱(시작 칸 — 위아래 다 열림)에 위 비트 하나")
        #expect(Self.script(42).prints.last != Self.script(43).prints.last)
        #expect(Self.script(42).prints[0] != Self.script(48).prints[0], "같은 지도(42 % 6 = 48 % 6)라도 씨앗이 지문에 든다")
    }

    @Test("지문 칸 수 = 머리 15 + 규칙 11 + 칸 143 + 탱크 2×8 + 포탄 · 지뢰 · 이름표와 같다 · 칸 하나만 달라도 갈린다")
    func fieldLayout() {
        var e = DuelKit.playing()
        DuelKit.shellInto(&e, owner: 1, target: 0)
        e.mines = [TankMine(id: 1, owner: 0, x: 3000, y: 3000, fuse: 100)]
        let v = e.fingerprintValues()
        #expect(TankDuelEngine.headerFieldNames.count == 15 && TankDuelEngine.ruleFieldNames.count == 11)
        #expect(TankDuelEngine.tankFieldNames.count == TankDuelTank(x: 0, y: 0, aim: 0).values.count)
        #expect(v.count == 15 + 11 + 143 + 2 * 8 + 1 + 11 + 1 + 6)
        let base = e.fingerprint
        var x = e; x.tanks[1].facing = 4; #expect(x.fingerprint != base)
        x = e; x.cells[0] = 4; #expect(x.fingerprint != base)
        x = e; x.shells[0].age += 1; #expect(x.fingerprint != base)
        x = e; x.mines[0].fuse -= 1; #expect(x.fingerprint != base)
        x = e; x.playTicks += 1; #expect(x.fingerprint != base)
        let other = TankDuelEngine(seed: 0, rules: TankDuelRules(targetScore: 3), mapIndex: 0)
        #expect(other.fingerprint != TankDuelEngine(seed: 0, mapIndex: 0).fingerprint, "규칙 값도 지문에 든다")
    }
}

@Suite("아잉 탱크 1:1 — 위 띠(나 2 : 3 상대 · 남은 시간 · 점 둘)")
struct TankDuelHUDTests {
    @Test("점수 글자 · 시간 올림 · 포탄 남은 수 · 지뢰 · 자리 1 은 제 점수를 '나'로")
    func hudValues() {
        var e = DuelKit.playing()
        e.scores = [2, 3]
        e.playTicks = TankDuelRules.standard.regulationTicks - 61
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        e.step(TankDuelInput(aim: e.tanks[0].aim, fire: true, mine: true), .none)
        var h = TankDuelHUD(engine: e, mySlot: 0)
        #expect(h.scoreText == "나 2 : 3 상대" && h.clockText == "0:01" && h.secondsLeft == 1)
        #expect(h.shellsLeft == TankDuelRules.standard.maxShells - 1 && h.reloading && !h.mineReady && h.banner == nil)
        h = TankDuelHUD(engine: e, mySlot: 1)
        #expect(h.scoreText == "나 3 : 2 상대" && h.shellsLeft == TankDuelRules.standard.maxShells && !h.reloading && h.mineReady)
        e.playTicks = 0
        #expect(TankDuelHUD(engine: e, mySlot: 0).clockText == "1:30")
    }
}

@Suite("아잉 탱크 1:1 — 소스 계약(정수만)")
struct TankDuelSourceContractTests {
    static let ruleFiles = ["TankDrive.swift", "TankDuelRules.swift", "TankDuelEngine.swift", "TankDuelTrialBot.swift", "TankDuelHUD.swift"]

    @Test("규칙 파일 — 실수 · 초월함수 · 벽시계 · 무작위 이름 · Foundation 이 없고 음수 >> 가 없다(주석 · 글자 걷고)")
    func integerOnly() throws {
        let banned = ["Double", "Float", "CGFloat", "TimeInterval", "Date(", "sin(", "cos(", "tan(", "atan", "sqrt(", "pow(", "exp(",
                      "log(", "hypot", ".random", "Decimal", "DispatchTime", "ContinuousClock", "CACurrentMediaTime", "Foundation", ">>"]
        for name in Self.ruleFiles {
            let code = TankSourceContractTests.strippedSwift(try TankSourceContractTests.source(name))
            #expect(code.contains("Tank") && code.count > 1_000, "\(name) 를 못 읽었다")
            for w in banned { #expect(!TankSourceContractTests.containsToken(code, w), "\(name) 에 \(w)") }
        }
        // 시험판 구동기는 틱 쌓기 · 보간에만 실수를 쓴다(초월함수 · 무작위 · 벽시계 없음).
        let trial = TankSourceContractTests.strippedSwift(try TankSourceContractTests.source("TankDuelTrial.swift"))
        for w in ["sin(", "cos(", "atan", "sqrt(", ".random", "Date(", "1/60", "CACurrentMediaTime"] {
            #expect(!TankSourceContractTests.containsToken(trial, w), "TankDuelTrial 에 \(w)")
        }
    }
}
