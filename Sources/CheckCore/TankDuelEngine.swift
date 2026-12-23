// MARK: - 아잉 탱크 1:1 — 두 사람 엔진(값 타입 · 한 걸음 = 1/60초 · 되감기 1:1 에 얹는 꼴)
//
// 대표 결정 #d_ykh6WskGW6Vy(먼저 5점 · 90초 · 같으면 30초 연장 · 그래도 0점이면 비김). 수치 · 지도는 `TankDuelRules.swift`.
// · 상태는 전부 이 값 하나다(벽시계 · 바깥 난수 없음 — 씨앗은 지도 고르기에만). 같은 씨앗 · 규칙 · 입력 열이면 세 기기 같은 지문.
// · 한 걸음 `step(a, b)` 가 두 사람 입력을 한 번에 받는다(자리 0 = a, 자리 1 = b) — 되감기 어댑터는 이것만 부르면 된다.
// · 혼자 판 규칙을 그대로 옮긴 것: 포탄(빠르기 85 · 동시 4 · 쉼 12 · 튕김 1 · 쏜 탱크 6틱 면제 · 깨지는 블록을 깨고 사라짐),
//   지뢰(하나씩 · 4초 · 터짐 1434 · 깨지는 블록 3×3), 포탄끼리(주인이 다르면 둘 다 사라짐), 포탄–지뢰(다음 지뢰 단계에 터짐).
// · 1:1 에서 새로 정한 것:
//   - 이동은 `TankDrive`(12-18 조작 고침). 두 탱크가 같은 틱에 움직일 때 먼저 움직이는 자리를 틱마다 번갈아 준다(짝수 틱 0 먼저).
//   - 포탑은 겨눈 쪽으로 틱당 최대 `turretStep`(6). 쏘기는 발사 기억 30틱 동안 포탑이 닿기를 기다린다(끝 틱엔 그대로 쏜다).
//   - 맞음: 상대 탄 · 내 탄 · 어느 지뢰든 맞은 쪽의 상대가 1점. 같은 틱에 둘 다 맞으면 점수 없이 다시.
//     포탄 하나가 두 탱크에 함께 닿으면 가까운 탱크(같으면 쏜 사람 아닌 쪽)가 맞는다 — 자리 번호로 안 고른다.
//   - 점수 뒤: 맞음 멈춤 45틱 → 판 전체(블록 포함)를 처음 모습으로 → 보여 주기 45틱 → 놀이. 멈춤은 시간에 안 센다.
//   - 본 시간 90초가 끝나면 많은 쪽이 이긴다. 같으면 판을 다시 놓고 연장 30초(먼저 맞히면 이김). 연장도 0점이면 비김.

/// 1:1 탱크 한 대. 지문 순서 = 선언 순서(`TankDuelEngine.tankFieldNames`).
package struct TankDuelTank: Equatable, Hashable, Sendable {
    package var x: Int
    package var y: Int
    /// 포탑 방향 번호(지금).
    package var aim: Int
    /// 포탑이 갈 쪽(입력).
    package var aimTarget: Int
    package var cool = 0
    package var fireBuffer = 0
    /// 마지막으로 누른 이동 비트(차체 그림이 이 쪽을 본다). 0 = 처음.
    package var facing = 0
    /// 이번 판에 맞았나(맞음 멈춤 동안 그림).
    package var hit = false

    package init(x: Int, y: Int, aim: Int) {
        self.x = x
        self.y = y
        self.aim = aim
        aimTarget = aim
    }

    package var values: [Int] { [x, y, aim, aimTarget, cool, fireBuffer, facing, hit ? 1 : 0] }
}

package struct TankDuelEngine: Equatable, Sendable {
    package let seed: UInt64
    package let rules: TankDuelRules
    package let mapIndex: Int

    package var tickNo = 0
    package var phase: TankDuelPhase = .intro
    package var intro: TankDuelIntro = .start
    package var phaseLeft: Int
    /// 지금 시간 칸(본 시간 · 연장)에서 흐른 놀이 틱.
    package var playTicks = 0
    package var overtime = false
    package var scores = [0, 0]
    /// 판을 처음 모습으로 놓은 횟수(첫 판 1).
    package var round = 0
    package var cells: [Int] = []
    package var tanks: [TankDuelTank] = []
    package var shells: [TankShell] = []
    package var mines: [TankMine] = []
    package var nextShellId = 1
    package var nextMineId = 1
    package var lastPoint: TankDuelPoint?
    package var result: TankDuelResult?

    package var events: TankDuelEvents = []
    package var fx: [TankFx] = []

    /// `mapIndex` 를 주면 씨앗 대신 그 지도(시험 · 시험판 고르기).
    package init(seed: UInt64, rules: TankDuelRules = .standard, mapIndex: Int? = nil) {
        self.seed = seed
        self.rules = rules
        self.mapIndex = mapIndex.map { min(max($0, 0), TankDuelMaps.all.count - 1) } ?? TankDuelMaps.index(seed: seed)
        phaseLeft = rules.startIntroTicks
        resetRound()
        events = []
    }

    package var map: TankDuelMap { TankDuelMaps.all[mapIndex] }
    package var isFinished: Bool { phase == .finished }
    /// 끝난 걸음(진행 중이면 nil) — 되감기 세션의 끝 걸음.
    package var endTick: Int? { result?.tick }
    /// 지금 시간 칸의 길이(틱).
    package var periodTicks: Int { overtime ? rules.overtimeTicks : rules.regulationTicks }
    /// 지금 시간 칸에서 남은 놀이 틱.
    package var ticksLeft: Int { max(0, periodTicks - playTicks) }

    // MARK: 한 걸음

    /// 한 걸음(1/60초). 끝난 판에서는 아무것도 안 바꾼다(사건도 비운다).
    package mutating func step(_ a: TankDuelInput, _ b: TankDuelInput) {
        events = []
        fx = []
        guard phase != .finished else { return }
        tickNo += 1
        if phase == .playing {
            play(a, b)
            return
        }
        phaseLeft -= 1
        guard phaseLeft <= 0 else { return }
        if phase == .intro {
            phase = .playing
            phaseLeft = 0
            events.insert(.playStart)
        } else {
            afterPoint()
        }
    }

    /// 기권 — 상대가 이긴다(시험판 ESC · 서버 기권 확정).
    package mutating func resign(_ slot: Int) {
        guard phase != .finished, slot == 0 || slot == 1 else { return }
        finish(winner: 1 - slot, end: .resign)
    }

    mutating func play(_ a: TankDuelInput, _ b: TankDuelInput) {
        playTicks += 1
        let inputs = [a, b]
        var hit = [false, false]
        var selfHit = [false, false]
        var selfMine = [false, false]
        // 1. 입력
        for s in 0..<2 {
            if let k = inputs[s].aim { tanks[s].aimTarget = k }
            if inputs[s].fire { tanks[s].fireBuffer = TankDuelConst.fireBuffer }
        }
        // 2. 이동 — 먼저 움직이는 자리를 틱마다 번갈아(짝수 틱 0 먼저). 뒤 자리는 앞 자리의 새 자리를 본다.
        let first = tickNo % 2 == 0 ? 0 : 1
        moveTank(first, inputs[first].move)
        moveTank(1 - first, inputs[1 - first].move)
        // 3. 포탑
        for s in 0..<2 {
            let d = max(-rules.turretStep, min(rules.turretStep, TankMath.diff(tanks[s].aimTarget, tanks[s].aim)))
            tanks[s].aim = (tanks[s].aim + d + 256) % 256
        }
        // 4. 발사(자리 0 먼저 — 포탄 번호만 정한다)
        for s in 0..<2 { fire(s) }
        // 5. 지뢰 놓기(하나씩)
        for s in 0..<2 where inputs[s].mine && !mines.contains(where: { !$0.dead && $0.owner == s }) {
            mines.append(TankMine(id: nextMineId, owner: s, x: tanks[s].x, y: tanks[s].y, fuse: TankConst.mineFuse))
            nextMineId += 1
            events.insert(.mineArmed)
        }
        // 6. 포탄 이동(id 순)
        for s in shells.indices where !shells[s].dead {
            shells[s].age += 1
            if shells[s].age > TankConst.shellLife {
                shells[s].dead = true
                events.insert(.shellFizzled)
                fx.append(TankFx(kind: .fizzle, x: shells[s].x, y: shells[s].y))
                continue
            }
            if moveShell(s, xAxis: true) { _ = moveShell(s, xAxis: false) }
        }
        // 7. 부딪힘
        collide(&hit, &selfHit)
        // 8. 지뢰
        tickMines(&hit, &selfHit, &selfMine)
        // 9. 지움
        shells.removeAll { $0.dead }
        mines.removeAll { $0.dead }
        // 10. 판정
        if hit[0] || hit[1] {
            scoreHit(hit, selfHit, selfMine)
        } else if playTicks >= periodTicks {
            endOfPeriod()
        }
    }

    mutating func moveTank(_ s: Int, _ move: Int) {
        let o = tanks[1 - s]
        let field = TankDriveField(cells: cells, other: (o.x, o.y))
        let p = TankDrive.step(field, x: tanks[s].x, y: tanks[s].y, move: move,
                               speed: TankDuelConst.speed, diagonalSpeed: TankDuelConst.diagonal)
        tanks[s].x = p.x
        tanks[s].y = p.y
        if move & 15 != 0 { tanks[s].facing = move & 15 }
    }

    mutating func fire(_ s: Int) {
        if tanks[s].cool > 0 { tanks[s].cool -= 1 }
        guard tanks[s].fireBuffer > 0 else { return }
        let aligned = abs(TankMath.diff(tanks[s].aimTarget, tanks[s].aim)) <= TankConst.aimTolerance
        if tanks[s].cool == 0 && ownShells(s) < rules.maxShells && (aligned || tanks[s].fireBuffer == 1) {
            switch spawnShell(s) {
            case 0: events.insert(.fizzle)
            default:
                tanks[s].cool = rules.fireCool
                events.insert(.fire(s))
            }
            tanks[s].fireBuffer = 0
        } else {
            tanks[s].fireBuffer -= 1
        }
    }

    func ownShells(_ s: Int) -> Int { shells.reduce(0) { $0 + (!$1.dead && $1.owner == s ? 1 : 0) } }

    /// 0 = 안 나감(단단한 칸 · 판 밖) · 1 = 깨지는 블록을 깨고 사라짐 · 2 = 나감(혼자 판 `spawnShell` 과 같은 규칙).
    mutating func spawnShell(_ s: Int) -> Int {
        let t = tanks[s]
        let d = TankMath.dir(t.aim)
        let off = TankDuelConst.radius + TankConst.muzzleGap
        let sx = t.x + off * d.x / TankConst.cell
        let sy = t.y + off * d.y / TankConst.cell
        if breakBlocks(sx, sy) { return 1 }
        if TankDrive.boxHitsWall(cells, sx, sy, TankConst.shellHalf) { return 0 }
        shells.append(TankShell(id: nextShellId, owner: s, x: sx, y: sy,
                                vx: TankDuelConst.shellSpeed * d.x / TankConst.cell, vy: TankDuelConst.shellSpeed * d.y / TankConst.cell,
                                maxBounces: rules.shellBounces, immuneTank: s, immuneLeft: TankConst.shooterImmune))
        nextShellId += 1
        return 2
    }

    /// 포탄 상자(반쪽 150)가 겹친 깨지는 블록을 모두 깬다. 하나라도 깼으면 true. 판 밖 부분은 안 본다.
    mutating func breakBlocks(_ x: Int, _ y: Int) -> Bool {
        let h = TankConst.shellHalf
        let x0 = max(x - h, 0) / TankConst.cell, x1 = (min(x + h, TankConst.width) - 1) / TankConst.cell
        let y0 = max(y - h, 0) / TankConst.cell, y1 = (min(y + h, TankConst.height) - 1) / TankConst.cell
        guard x0 <= x1 && y0 <= y1 else { return false }
        var broke = false
        for cy in y0...y1 {
            for cx in x0...x1 {
                let c = cy * TankConst.cols + cx
                if cells[c] == 4 {
                    cells[c] = 0
                    broke = true
                    fx.append(TankFx(kind: .blockBreak, x: TankConst.centerX(c), y: TankConst.centerY(c)))
                }
            }
        }
        if broke { events.insert(.blockBroken) }
        return broke
    }

    /// 한 축 이동. false 면 포탄이 사라졌다(혼자 판 `moveShell` 과 같은 규칙).
    mutating func moveShell(_ s: Int, xAxis: Bool) -> Bool {
        let v = xAxis ? shells[s].vx : shells[s].vy
        if v == 0 { return true }
        let nx = xAxis ? shells[s].x + v : shells[s].x
        let ny = xAxis ? shells[s].y : shells[s].y + v
        if breakBlocks(nx, ny) {
            shells[s].dead = true
            return false
        }
        if TankDrive.boxHitsWall(cells, nx, ny, TankConst.shellHalf) {
            if shells[s].bounces < shells[s].maxBounces {
                if xAxis { shells[s].vx = -shells[s].vx } else { shells[s].vy = -shells[s].vy }
                shells[s].bounces += 1
                events.insert(.bounce)
                fx.append(TankFx(kind: .bounce, x: shells[s].x, y: shells[s].y))
                return true
            }
            shells[s].dead = true
            events.insert(.shellFizzled)
            fx.append(TankFx(kind: .fizzle, x: shells[s].x, y: shells[s].y))
            return false
        }
        if xAxis { shells[s].x = nx } else { shells[s].y = ny }
        return true
    }

    mutating func collide(_ hit: inout [Bool], _ selfHit: inout [Bool]) {
        // ① 포탄끼리(id 작은 쌍부터, 주인이 다른 쌍만)
        let pairR2 = TankConst.shellPair * TankConst.shellPair
        for a in shells.indices where !shells[a].dead {
            for b in shells.indices where b > a && !shells[b].dead && shells[b].owner != shells[a].owner {
                let dx = shells[a].x - shells[b].x, dy = shells[a].y - shells[b].y
                if dx * dx + dy * dy <= pairR2 {
                    shells[a].dead = true
                    shells[b].dead = true
                    events.insert(.shellsCollide)
                    break
                }
            }
        }
        // ② 포탄–지뢰
        let reach = TankConst.mineHalf + TankConst.shellHalf
        for s in shells.indices where !shells[s].dead {
            for m in mines.indices where !mines[m].dead {
                if abs(shells[s].x - mines[m].x) < reach && abs(shells[s].y - mines[m].y) < reach {
                    mines[m].flagged = true
                    shells[s].dead = true
                    break
                }
            }
        }
        // ③ 포탄–탱크(포탄 하나는 한 탱크만). 두 탱크에 함께 닿으면 **가까운 탱크**가 맞는다 — 거리가 같으면 쏜 사람이 아닌 쪽.
        //    자리 번호로 고르지 않는다(12-18 검토: 맞댄 두 탱크 사이로 온 포탄이 늘 자리 0 을 맞히던 자리 치우침).
        let r2 = TankDuelConst.hitReach * TankDuelConst.hitReach
        for s in shells.indices where !shells[s].dead {
            var target = -1
            var best = 0
            for slot in 0..<2 {
                if shells[s].immuneTank == slot && shells[s].immuneLeft > 0 { continue }
                let dx = shells[s].x - tanks[slot].x, dy = shells[s].y - tanks[slot].y
                let d2 = dx * dx + dy * dy
                if d2 > r2 { continue }
                if target < 0 || d2 < best || (d2 == best && slot != shells[s].owner) {
                    target = slot
                    best = d2
                }
            }
            guard target >= 0 else { continue }
            shells[s].dead = true
            hit[target] = true
            if shells[s].owner == target { selfHit[target] = true }
        }
        for s in shells.indices where !shells[s].dead && shells[s].immuneLeft > 0 { shells[s].immuneLeft -= 1 }
    }

    mutating func tickMines(_ hit: inout [Bool], _ selfHit: inout [Bool], _ selfMine: inout [Bool]) {
        for m in mines.indices where !mines[m].dead { mines[m].fuse -= 1 }
        let boom = mines.indices.filter { !mines[$0].dead && (mines[$0].fuse <= 0 || mines[$0].flagged) }
        let r2 = TankConst.mineReach * TankConst.mineReach
        for m in boom {
            mines[m].dead = true
            let mx = mines[m].x, my = mines[m].y
            events.insert(.mineBoom)
            fx.append(TankFx(kind: .boom, x: mx, y: my))
            for slot in 0..<2 {
                let dx = tanks[slot].x - mx, dy = tanks[slot].y - my
                if dx * dx + dy * dy <= r2 {
                    hit[slot] = true
                    if mines[m].owner == slot {
                        selfHit[slot] = true
                        selfMine[slot] = true
                    }
                }
            }
            for s in shells.indices where !shells[s].dead {
                let dx = shells[s].x - mx, dy = shells[s].y - my
                if dx * dx + dy * dy <= r2 { shells[s].dead = true }
            }
            for o in mines.indices where !mines[o].dead && !boom.contains(o) {
                let dx = mines[o].x - mx, dy = mines[o].y - my
                if dx * dx + dy * dy <= r2 { mines[o].flagged = true }
            }
            let cx = mx / TankConst.cell, cy = my / TankConst.cell
            for yy in (cy - 1)...(cy + 1) where yy >= 0 && yy < TankConst.rows {
                for xx in (cx - 1)...(cx + 1) where xx >= 0 && xx < TankConst.cols {
                    let c = yy * TankConst.cols + xx
                    if cells[c] == 4 {
                        cells[c] = 0
                        events.insert(.blockBroken)
                        fx.append(TankFx(kind: .blockBreak, x: TankConst.centerX(c), y: TankConst.centerY(c)))
                    }
                }
            }
        }
    }

    // MARK: 점수 · 시간

    mutating func scoreHit(_ hit: [Bool], _ selfHit: [Bool], _ selfMine: [Bool]) {
        for s in 0..<2 where hit[s] {
            tanks[s].hit = true
            events.insert(.hit(s))
            fx.append(TankFx(kind: .meHit, x: tanks[s].x, y: tanks[s].y))
        }
        if hit[0] && hit[1] {
            lastPoint = TankDuelPoint(scorer: nil, hit: hit, selfInflicted: selfHit, selfMine: selfMine)
            events.insert(.trade)
            enterPoint()
            return
        }
        let scorer = hit[0] ? 1 : 0
        scores[scorer] += 1
        lastPoint = TankDuelPoint(scorer: scorer, hit: hit, selfInflicted: selfHit, selfMine: selfMine)
        events.insert(.point)
        if overtime {
            finish(winner: scorer, end: .golden)
        } else if scores[scorer] >= rules.targetScore {
            finish(winner: scorer, end: .target)
        } else {
            enterPoint()
        }
    }

    mutating func enterPoint() {
        phase = .point
        phaseLeft = rules.pointTicks
    }

    /// 맞음 멈춤이 끝남 — 시간이 다 됐으면 시간 판정, 아니면 판을 다시 놓는다.
    mutating func afterPoint() {
        if playTicks >= periodTicks {
            endOfPeriod()
            return
        }
        resetRound()
        phase = .intro
        intro = .respawn
        phaseLeft = rules.respawnTicks
    }

    mutating func endOfPeriod() {
        if overtime {
            finish(winner: nil, end: .draw)
        } else if scores[0] != scores[1] {
            finish(winner: scores[0] > scores[1] ? 0 : 1, end: .time)
        } else {
            overtime = true
            playTicks = 0
            resetRound()
            phase = .intro
            intro = .overtime
            phaseLeft = rules.overtimeIntroTicks
            events.insert(.overtime)
        }
    }

    mutating func finish(winner: Int?, end: TankDuelEnd) {
        phase = .finished
        phaseLeft = 0
        result = TankDuelResult(winner: winner, end: end, scores: scores, tick: tickNo)
        events.insert(.finished)
    }

    /// 판 전체(블록 포함)를 처음 모습으로. 포탄 · 지뢰 · 번호를 비우고 두 탱크를 시작 칸에 놓는다(포탑은 판 가운데 쪽).
    mutating func resetRound() {
        guard let layout = map.parse() else { preconditionFailure("1:1 지도 \(mapIndex) 를 못 읽었다") }
        cells = layout.cells
        shells = []
        mines = []
        nextShellId = 1
        nextMineId = 1
        tanks = layout.spawns.map { c in
            let x = TankConst.centerX(c), y = TankConst.centerY(c)
            return TankDuelTank(x: x, y: y, aim: TankMath.index(TankConst.width / 2 - x, TankConst.height / 2 - y, previous: 0))
        }
        round += 1
        events.insert(.roundStart)
    }

    // MARK: 지문

    /// 지문에 먹이는 값 전부(순서가 곧 계약 — Kotlin 이식 · 되감기 대조가 이 순서를 쓴다).
    package func fingerprintValues() -> [Int] {
        var v: [Int] = [Int(Int64(bitPattern: seed)), mapIndex, tickNo, phase.rawValue, intro.rawValue, phaseLeft, playTicks,
                        overtime ? 1 : 0, scores[0], scores[1], round, nextShellId, nextMineId,
                        result.map { $0.winner ?? 2 } ?? -1, result?.end.rawValue ?? 0]
        v += rules.values
        v += cells
        for t in tanks { v += t.values }
        v.append(shells.count)
        for s in shells { v += s.values }
        v.append(mines.count)
        for m in mines { v += m.values }
        return v
    }

    package var fingerprint: UInt64 {
        var h = TankFNV()
        for x in fingerprintValues() { h.add(x) }
        return h.value
    }

    package static let headerFieldNames = ["seed", "mapIndex", "tick", "phase", "intro", "phaseLeft", "playTicks", "overtime",
                                           "score0", "score1", "round", "nextShellId", "nextMineId", "winner", "end"]
    package static let ruleFieldNames = ["targetScore", "regulationTicks", "overtimeTicks", "startIntroTicks", "pointTicks",
                                         "respawnTicks", "overtimeIntroTicks", "turretStep", "shellBounces", "fireCool", "maxShells"]
    package static let tankFieldNames = ["x", "y", "aim", "aimTarget", "cool", "fireBuffer", "facing", "hit"]
}
