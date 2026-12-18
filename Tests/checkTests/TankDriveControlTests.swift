// 아잉 탱크 조작 고침(12-18) — 대표 제보를 장면으로 옮긴 시험. 옛 몰기(0.4.6 혼자 판 `TankEngine.moveMe`)와 새 몰기(`TankDrive.step`)를
// 같은 장면에 돌려 **옛 것은 빨갛고 새 것은 초록**인지 함께 잰다(기준선이 갈라야 시험이 뜻이 있다).
//
// 대표 원문(12-12): "총을 발사하면 특정 조건에서 계속 양옆으로만 이동되고 위아래로 이동이 안되기도 하고 아무것도 안눌렀는데
// 막 위로 이동하기도 하고 너무 개판이야".
// 장면 묶음:
//  ① 블록 모서리 옆에서 한 쪽 누르기(위 · 아래 · 왼 · 오른 × 어긋남 513가지) — 중심이 든 줄이 열렸으면 끝내 지나가야 하고,
//     옆으로 미끄러짐은 360u 안 · 앞으로 가며 끝나야 하고, 중심 줄이 막혔으면 옆으로 가면 안 된다.
//  ② 한 칸 틈 앞에서 한 쪽 누르기(같은 잼).
//  ③ 상대 탱크가 앞을 막을 때 한 쪽 누르기 — 옆으로 미끄러지면 안 된다.
//  ④ 쏜 뒤 600틱 아무것도 안 누름 · ⑤ 누른 채 쏘기 = 안 쏘고 누르기 · ⑥ 맞은 뒤 아무것도 안 누름(1:1 엔진 전체).
//  ⑦ 키 뗌을 잃었을 때(위가 굳음): 아래를 누르면 아래로 가야 하고, 실제 눌림 맞추기 뒤엔 서 있어야 한다(입력 걸쇠).
import Foundation
import Testing
@testable import CheckCore

enum DriveImpl: String, CaseIterable, Sendable {
    case legacy = "옛 몰기(0.4.6 moveMe)"
    case fixed = "새 몰기(TankDrive)"
}

struct DriveScene {
    var family: String
    var cells: [Int]
    var start: (x: Int, y: Int)
    var other: (x: Int, y: Int)?
    var move: Int
    var ticks: Int
    /// 중심이 든 줄이 누른 쪽으로 열렸나(nil = 따지지 않음 — 탱크가 막는 장면).
    var laneOpen: Bool?
    /// 지나갔다고 칠 자리.
    var goal: ((x: Int, y: Int)) -> Bool
}

enum DriveLab {
    static let up = TankInput.up, down = TankInput.down, left = TankInput.left, right = TankInput.right

    /// 0.4.6 혼자 판 엔진을 장면 판으로 세운다(적 없음 — 막는 탱크는 따로 얹는다). `moveMe` 만 부른다(적 생각 · 쏘기 없음).
    static func legacyEngine(cells: [Int]) -> TankEngine {
        var rows = [String](repeating: ".............", count: TankConst.rows)
        rows[0] = "@............"
        var e = TankEngine(seed: 1, startStage: 1, custom: [1: TankStageDef(number: 1, line: "장면", rows: rows)])
        e.start()
        e.cells = cells
        return e
    }

    static func trajectory(_ s: DriveScene, _ impl: DriveImpl) -> [(x: Int, y: Int)] {
        var path = [s.start]
        switch impl {
        case .fixed:
            let f = TankDriveField(cells: s.cells, other: s.other)
            var p = s.start
            for _ in 0..<s.ticks {
                p = TankDrive.step(f, x: p.x, y: p.y, move: s.move)
                path.append(p)
            }
        case .legacy:
            var e = legacyEngine(cells: s.cells)
            e.tanks[0].x = s.start.x
            e.tanks[0].y = s.start.y
            if let o = s.other { e.tanks.append(TankUnit(kind: .stationary, x: o.x, y: o.y)) }
            let (mx, my) = TankDrive.axes(s.move)
            for _ in 0..<s.ticks {
                e.moveMe(mx, my)
                path.append((e.tanks[0].x, e.tanks[0].y))
            }
        }
        return path
    }

    /// 한 쪽만 누른 길의 잘못(빈 배열 = 초록).
    static func judge(_ s: DriveScene, _ path: [(x: Int, y: Int)]) -> [String] {
        let (mx, my) = TankDrive.axes(s.move)
        let vertical = my != 0
        let sign = vertical ? my : mx
        var bad: [String] = []
        var stallPerp = 0
        var totalPerp = 0
        var maxStallPerp = 0
        for t in 0..<(path.count - 1) {
            let along = sign * (vertical ? path[t + 1].y - path[t].y : path[t + 1].x - path[t].x)
            let perp = abs(vertical ? path[t + 1].x - path[t].x : path[t + 1].y - path[t].y)
            totalPerp += perp
            if along < 0 { bad.append("뒤로 감") }
            if along > 0 {
                stallPerp = 0
            } else {
                stallPerp += perp
                maxStallPerp = max(maxStallPerp, stallPerp)
            }
        }
        if stallPerp > 0 { bad.append("앞으로 못 가며 옆으로만 감(\(stallPerp)u)") }
        if maxStallPerp > TankDrive.assistReach { bad.append("옆으로 너무 멀리(\(maxStallPerp)u)") }
        if s.laneOpen == false && totalPerp > 0 { bad.append("막힌 줄인데 옆으로 감(\(totalPerp)u)") }
        if s.laneOpen == nil && totalPerp > 0 && stallPerp > 0 { bad.append("탱크에 막혔는데 옆으로 감") }
        if s.laneOpen == true && !path.contains(where: s.goal) { bad.append("열린 줄인데 못 지나감") }
        return bad
    }

    static func emptyCells() -> [Int] { [Int](repeating: 0, count: TankConst.cellCount) }

    /// 자리 비교(튜플은 #expect 안에서 바로 못 견준다).
    static func at(_ p: (x: Int, y: Int), _ x: Int, _ y: Int) -> Bool { p.x == x && p.y == y }

    /// 네 쪽 × 어긋남. `walls(vertical)` = 막는 칸들, `open(vertical, 옆 좌표)` = 중심 줄이 열렸나.
    static func family(_ name: String, walls: (Bool) -> [Int], open: @escaping (Bool, Int) -> Bool) -> [DriveScene] {
        var out: [DriveScene] = []
        for move in [up, down, left, right] {
            let vertical = move == up || move == down
            var cells = emptyCells()
            for c in walls(vertical) { cells[c] = 1 }
            let perpRange = vertical ? stride(from: 4 * 1024 + 512, through: 8 * 1024 + 512, by: 8)
                                     : stride(from: 3 * 1024 + 512, through: 7 * 1024 + 512, by: 8)
            for p in perpRange {
                let start: (x: Int, y: Int)
                let goal: ((x: Int, y: Int)) -> Bool
                switch move {
                case up: start = (p, 8 * 1024 + 512); goal = { $0.y <= 5 * 1024 - 360 }
                case down: start = (p, 2 * 1024 + 512); goal = { $0.y >= 6 * 1024 + 360 }
                case left: start = (9 * 1024 + 512, p); goal = { $0.x <= 6 * 1024 - 360 }
                default: start = (3 * 1024 + 512, p); goal = { $0.x >= 7 * 1024 + 360 }
                }
                out.append(DriveScene(family: name, cells: cells, start: start, other: nil, move: move, ticks: 180,
                                      laneOpen: open(vertical, p), goal: goal))
            }
        }
        return out
    }

    /// ① 블록 하나(가운데 칸) 모서리 옆.
    static func blockCorner() -> [DriveScene] {
        family("블록 모서리 옆", walls: { _ in [5 * 13 + 6] }, open: { v, p in v ? p / 1024 != 6 : p / 1024 != 5 })
    }

    /// ② 한 칸 틈(가운데 칸 양옆이 블록).
    static func gap() -> [DriveScene] {
        family("한 칸 틈", walls: { v in v ? [5 * 13 + 5, 5 * 13 + 7] : [4 * 13 + 6, 6 * 13 + 6] },
               open: { v, p in v ? ![5, 7].contains(p / 1024) : ![4, 6].contains(p / 1024) })
    }

    /// ③ 상대 탱크가 앞을 막음(벽 없음) — 어긋남 −300…300 × 상대 어긋남 −600…600.
    static func tankBlock() -> [DriveScene] {
        var out: [DriveScene] = []
        for move in [up, down, left, right] {
            for off in stride(from: -300, through: 300, by: 10) {
                for dxo in [-600, -300, 0, 300, 600] {
                    let (mx, my) = TankDrive.axes(move)
                    let me = my != 0 ? (6 * 1024 + 512 + off, 5 * 1024 + 512) : (6 * 1024 + 512, 5 * 1024 + 512 + off)
                    let other = my != 0 ? (me.0 + dxo, me.1 + my * 725) : (me.0 + mx * 725, me.1 + dxo)
                    out.append(DriveScene(family: "상대 탱크가 막음", cells: emptyCells(), start: me, other: other, move: move,
                                          ticks: 120, laneOpen: nil, goal: { _ in false }))
                }
            }
        }
        return out
    }

    struct Tally {
        var scenes = 0
        var failed = 0
        var kinds: [String: Int] = [:]
    }

    static func tally(_ scenes: [DriveScene], _ impl: DriveImpl) -> Tally {
        var t = Tally()
        for s in scenes {
            t.scenes += 1
            let bad = judge(s, trajectory(s, impl))
            if !bad.isEmpty { t.failed += 1 }
            for b in Set(bad.map { String($0.prefix { $0 != "(" }) }) { t.kinds[b, default: 0] += 1 }
        }
        return t
    }

    static func line(_ name: String, _ impl: DriveImpl, _ t: Tally) -> String {
        let kinds = t.kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " · ")
        return "TANKDRIVE-BASELINE \(name) | \(impl.rawValue) | 빨강 \(t.failed)/\(t.scenes)" + (kinds.isEmpty ? "" : " | \(kinds)")
    }
}

@Suite("아잉 탱크 조작 고침 — 대표 제보 장면(옛 몰기는 빨강 · 새 몰기는 초록)")
struct TankDriveControlTests {
    @Test("① 블록 모서리 옆에서 위 · 아래 · 왼 · 오른 누르기(어긋남 513 × 4) — 새 몰기 0 · 옛 몰기는 '열린 줄인데 못 지나감'")
    func blockCorner() {
        let scenes = DriveLab.blockCorner()
        let fixed = DriveLab.tally(scenes, .fixed)
        let legacy = DriveLab.tally(scenes, .legacy)
        print(DriveLab.line("① 블록 모서리 옆", .legacy, legacy))
        print(DriveLab.line("① 블록 모서리 옆", .fixed, fixed))
        #expect(fixed.failed == 0, "\(fixed.kinds)")
        #expect(legacy.failed > 0 && (legacy.kinds["열린 줄인데 못 지나감"] ?? 0) > 0, "기준선: 옛 몰기가 이 장면에서 빨개야 한다")
    }

    @Test("② 한 칸 틈 앞에서 누르기 — 새 몰기 0 · 옛 몰기 빨강")
    func gap() {
        let scenes = DriveLab.gap()
        let fixed = DriveLab.tally(scenes, .fixed)
        let legacy = DriveLab.tally(scenes, .legacy)
        print(DriveLab.line("② 한 칸 틈", .legacy, legacy))
        print(DriveLab.line("② 한 칸 틈", .fixed, fixed))
        #expect(fixed.failed == 0, "\(fixed.kinds)")
        #expect(legacy.failed > 0)
    }

    @Test("③ 상대 탱크가 앞을 막을 때 — 새 몰기는 옆으로 안 감 · 옛 몰기는 '앞으로 못 가며 옆으로만 감'")
    func tankBlock() {
        let scenes = DriveLab.tankBlock()
        let fixed = DriveLab.tally(scenes, .fixed)
        let legacy = DriveLab.tally(scenes, .legacy)
        print(DriveLab.line("③ 상대 탱크가 막음", .legacy, legacy))
        print(DriveLab.line("③ 상대 탱크가 막음", .fixed, fixed))
        #expect(fixed.failed == 0, "\(fixed.kinds)")
        #expect((legacy.kinds["앞으로 못 가며 옆으로만 감"] ?? 0) > 0, "기준선")
        // 규칙 (다) '탱크에 막히면 옆으로 안 민다'를 그대로 잰다 — 판정(judge)은 '끝내 못 가며 옆으로만'만 잡아서,
        // 옆으로 비켜 끝내 앞으로 가는 미끄러짐은 못 잡는다(12-18 검토: 탱크 막힘 가드를 지운 변이가 초록이었다).
        let slid = scenes.filter { s in
            let path = DriveLab.trajectory(s, .fixed)
            let vertical = s.move & (TankInput.up | TankInput.down) != 0
            return zip(path, path.dropFirst()).contains { pair in vertical ? pair.0.x != pair.1.x : pair.0.y != pair.1.y }
        }.count
        print("TANKDRIVE-BASELINE ③ 상대 탱크가 막음 | 새 몰기 옆으로 민 장면 \(slid)/\(scenes.count)")
        #expect(slid == 0, "탱크에 막혔는데 옆으로 민 장면 \(slid)")
    }

    @Test("새 몰기: 열린 길은 41u 그대로 · 벽엔 틈 없이 붙음 · 이동 비트 0 이면 0 · 반대끼리는 그 축 0 · 대각 29")
    func basics() {
        let f = TankDriveField(cells: DriveLab.emptyCells(), other: nil)
        #expect(DriveLab.at(TankDrive.step(f, x: 6656, y: 5632, move: 0), 6656, 5632))
        #expect(DriveLab.at(TankDrive.step(f, x: 6656, y: 5632, move: DriveLab.up), 6656, 5632 - 41))
        #expect(DriveLab.at(TankDrive.step(f, x: 6656, y: 5632, move: DriveLab.up | DriveLab.down), 6656, 5632))
        #expect(DriveLab.at(TankDrive.step(f, x: 6656, y: 5632, move: DriveLab.up | DriveLab.right), 6656 + 29, 5632 - 29))
        #expect(DriveLab.at(TankDrive.step(f, x: 6656, y: 380, move: DriveLab.up), 6656, 360), "판 끝에 틈 없이")
        var cells = DriveLab.emptyCells()
        cells[4 * 13 + 6] = 1
        let g = TankDriveField(cells: cells, other: nil)
        #expect(DriveLab.at(TankDrive.step(g, x: 6656, y: 5120 + 380, move: DriveLab.up), 6656, 5120 + 360), "블록에 틈 없이")
        #expect(DriveLab.at(TankDrive.step(g, x: 6656, y: 5120 + 360, move: DriveLab.up), 6656, 5120 + 360), "중심 줄이 막힘 — 그대로")
        // 중심은 5번째 줄(오른쪽 끝 가까이) — 왼쪽으로 30u 씩 밀어 들어맞으면 위로 간다.
        var p = (x: 6100, y: 5120 + 360)
        var slid = 0
        for _ in 0..<20 {
            let n = TankDrive.step(g, x: p.x, y: p.y, move: DriveLab.up)
            if n.y < p.y { break }
            #expect(n.x < p.x && p.x - n.x <= TankDrive.assistStep)
            slid += p.x - n.x
            p = n
        }
        #expect(slid == 6100 - (5 * 1024 + 512 + TankDrive.laneSlack) && slid <= TankDrive.assistReach)
    }

    @Test("④ 쏜 뒤 600틱 아무것도 안 누름 · ⑥ 맞은 뒤 아무것도 안 누름 — 1:1 엔진: 판을 다시 놓을 때 말고는 자리가 그대로(지도 6 × 겨눔 8)")
    func noInputNoMotion() {
        var moved = 0
        var checked = 0
        for map in 0..<TankDuelMaps.all.count {
            for k in stride(from: 0, to: 256, by: 32) {
                var e = DuelKit.playing(map: map)
                e.step(TankDuelInput(aim: k, fire: true), .none)
                var last = e.tanks
                for _ in 0..<600 {
                    e.step(.none, .none)
                    if !e.events.contains(.roundStart) {
                        checked += 1
                        if e.tanks.map({ [$0.x, $0.y] }) != last.map({ [$0.x, $0.y] }) { moved += 1 }
                    }
                    last = e.tanks
                }
            }
            // ⑥ 맞은 뒤: 맞음 멈춤 · 다시 놓기 · 600틱 무입력 내내 시작 칸.
            var e = DuelKit.playing(map: map)
            DuelKit.shellInto(&e, owner: 1, target: 0)
            e.step(.none, .none)
            #expect(e.events.contains(.point))
            for _ in 0..<(TankDuelRules.standard.pointTicks + TankDuelRules.standard.respawnTicks + 600) { e.step(.none, .none) }
            #expect(e.tanks[0].x == TankConst.centerX(9 * 13 + 1) && e.tanks[0].y == TankConst.centerY(9 * 13 + 1))
        }
        print("TANKDRIVE-BASELINE ④ 쏜 뒤 무입력(1:1) | 움직인 틱 \(moved)/\(checked)")
        #expect(moved == 0 && checked > 20_000)
    }

    @Test("④ 기준선: 0.4.6 혼자 판 엔진도 쏜 뒤 무입력이면 안 움직였다(20판 × 겨눔 4 × 600틱) — '저절로 위로 감'은 엔진 탓이 아니다")
    func legacyEngineWasInnocent() {
        var moved = 0
        var checked = 0
        for stage in 1...TankConst.lastStage {
            for k in [0, 64, 128, 192] {
                var e = TankEngine(seed: 0xC0FFEE, startStage: stage)
                e.start()
                while e.phase == .intro { e.tick(0) }
                e.tick(TankInput.make(aim: k, fire: true))
                var last = (e.tanks[0].x, e.tanks[0].y)
                for _ in 0..<600 {
                    e.tick(0)
                    if e.phase == .result || e.phase == .over { break }
                    if !e.events.contains(.stageStart) {
                        checked += 1
                        if (e.tanks[0].x, e.tanks[0].y) != last { moved += 1 }
                    }
                    last = (e.tanks[0].x, e.tanks[0].y)
                }
            }
        }
        print("TANKDRIVE-BASELINE ④ 쏜 뒤 무입력(옛 혼자 판) | 움직인 틱 \(moved)/\(checked)")
        #expect(moved == 0 && checked > 10_000)
    }

    @Test("⑤ 누른 채 쏘기 = 안 쏘고 누르기 — 맞음이 나기 전까지 내 자리가 틱마다 같다(지도 6 × 방향 4 × 겨눔 3)")
    func firingDoesNotSteer() {
        var compared = 0
        var differ = 0
        var cases = 0
        for map in 0..<TankDuelMaps.all.count {
            for move in [DriveLab.up, DriveLab.down, DriveLab.left, DriveLab.right] {
                for k in [0, 96, 200] {
                    cases += 1
                    var shoot = DuelKit.playing(map: map)
                    var calm = shoot
                    for t in 0..<150 {
                        shoot.step(TankDuelInput(move: move, aim: k, fire: t % 15 == 0), .none)
                        calm.step(TankDuelInput(move: move, aim: k), .none)
                        let stop: TankDuelEvents = [.point, .trade, .roundStart]
                        if !shoot.events.isDisjoint(with: stop) || !calm.events.isDisjoint(with: stop) { break }
                        // 포탄이 깨지는 블록을 깨면 길이 달라진다(쏘기 탓이 아니라 판이 바뀐 것) — 거기서 멈춘다.
                        if shoot.cells != calm.cells { break }
                        compared += 1
                        if shoot.tanks[0].x != calm.tanks[0].x || shoot.tanks[0].y != calm.tanks[0].y { differ += 1 }
                    }
                }
            }
        }
        print("TANKDRIVE-BASELINE ⑤ 누른 채 쏘기 | 다른 틱 \(differ)/\(compared) (\(cases) 장면)")
        #expect(differ == 0 && compared > cases * 40)
    }

    @Test("⑦ 위 키 뗌을 잃음(굳음): 옛 걸쇠(OR · 반대 지움)는 아래를 눌러도 안 가고 손 떼도 위로 감 · 새 걸쇠는 아래로 가고 맞추기 뒤엔 섬")
    func lostKeyUp() {
        let f = TankDriveField(cells: DriveLab.emptyCells(), other: nil)
        func drive(_ bits: Int, _ n: Int = 20) -> (x: Int, y: Int) {
            var p = (x: 6656, y: 5632)
            for _ in 0..<n { p = TankDrive.step(f, x: p.x, y: p.y, move: bits) }
            return p
        }
        // 옛 걸쇠: 누름 = OR, 뗌 = 그 비트 끔(뗌을 잃으면 남음).
        var legacyBits = 0
        legacyBits |= TankInput.up              // 위 누름 — 뗌을 잃는다
        legacyBits |= TankInput.down            // 아래 누름
        let legacyDown = drive(legacyBits)
        legacyBits &= ~TankInput.down           // 아래 뗌 — 손을 다 뗐다
        let legacyIdle = drive(legacyBits)
        var latch = TankMoveLatch()
        latch.press(TankInput.up)
        latch.press(TankInput.down)
        let fixedDown = drive(latch.bits)
        latch.release(TankInput.down)
        latch.sync(physicallyDown: 0)           // 안전망: OS 가 '아무것도 안 눌림'
        let fixedIdle = drive(latch.bits)
        print("TANKDRIVE-BASELINE ⑦ 뗌 잃음 | 옛 걸쇠: 아래 누름 → Δy \(legacyDown.y - 5632) · 손 뗌 → Δy \(legacyIdle.y - 5632)"
              + " | 새 걸쇠: 아래 누름 → Δy \(fixedDown.y - 5632) · 맞추기 뒤 → Δy \(fixedIdle.y - 5632)")
        #expect(legacyDown.y == 5632 && legacyIdle.y < 5632, "기준선: 옛 걸쇠는 제보 그대로")
        #expect(fixedDown.y > 5632 && DriveLab.at(fixedIdle, 6656, 5632))
    }

    @Test("새 걸쇠 — 반대끼리는 나중 누름 · 뗌 멱등 · 넷 다 놓기 · 맞추기는 새로 누르지 않음 · 쓸데없는 비트는 무시")
    func latchRules() {
        var l = TankMoveLatch()
        l.press(TankInput.left)
        l.press(TankInput.up)
        l.press(TankInput.right)
        #expect(l.bits == TankInput.up | TankInput.right)
        l.press(TankInput.left)
        #expect(l.bits == TankInput.up | TankInput.left)
        l.release(TankInput.left)
        #expect(l.bits == TankInput.up | TankInput.right)
        l.release(TankInput.left)
        #expect(l.bits == TankInput.up | TankInput.right)
        l.sync(physicallyDown: TankInput.right | TankInput.down)
        #expect(l.bits == TankInput.right)
        l.press(16)
        l.press(3)
        #expect(l.held == [TankInput.right])
        l.release(15)
        #expect(l.bits == 0 && l.held.isEmpty)
    }
}
