// MARK: - 아잉 탱크 — 적 생각 · 길찾기 · 시선 · 튕김 계산(결정적)
//
// 설계서 SPEC-v0.1 §4.2 ~ §4.4(이름은 v0.2 §1). 처리 순서와 난수 꺼내는 자리는 `TankRules.swift` 머리말 목록 그대로다.
// 한 틱 안에서 적 하나의 3단계(생각) 순서: (a) 무적 −1 (b) 모이기 풀림 (c) 특수 타이머 (d) 생각 시점이면 쏘기 · 걷기 목표
// (e) 칸 가운데면 다음 칸 계획(도망 · 돌진 길 고르기 · 모이기 · 목표 따라가기).

extension TankEngine {
    // MARK: 시선 · 위험 · 길찾기

    /// 두 가운데를 잇는 선분을 `max(|dx|,|dy|)/128 + 1` 등분한 사이 점마다 그 칸이 블록(깨지는 것 포함)이면 막힘.
    func sees(_ ax: Int, _ ay: Int, _ bx: Int, _ by: Int) -> Bool {
        let dx = bx - ax, dy = by - ay
        let steps = max(abs(dx), abs(dy)) / 128 + 1
        var i = 1
        while i < steps {
            let px = ax + dx * i / steps
            let py = ay + dy * i / steps
            if Self.isWall(cells[TankConst.cellOf(px, py)]) { return false }
            i += 1
        }
        return true
    }

    /// 놓인 지뢰 칸에서 체비셰프 2칸 안.
    func dangerCells() -> [Bool] {
        var d = [Bool](repeating: false, count: TankConst.cellCount)
        for m in mines where !m.dead {
            let mc = TankConst.cellOf(m.x, m.y)
            let mx = mc % TankConst.cols, my = mc / TankConst.cols
            for y in max(0, my - 2)...min(TankConst.rows - 1, my + 2) {
                for x in max(0, mx - 2)...min(TankConst.cols - 1, mx + 2) { d[y * TankConst.cols + x] = true }
            }
        }
        return d
    }

    /// 슬롯 i 를 뺀 살아 있는 적이 잡은 칸(떠난 칸 · 가는 칸).
    func reservedByOthers(_ i: Int) -> [Bool] {
        var r = [Bool](repeating: false, count: TankConst.cellCount)
        for j in tanks.indices.dropFirst() where j != i && tanks[j].alive {
            if tanks[j].cell >= 0 { r[tanks[j].cell] = true }
            if tanks[j].next >= 0 { r[tanks[j].next] = true }
        }
        return r
    }

    struct BFS {
        var dist: [Int]
        var parent: [Int]
        var order: [Int]

        func firstStep(from start: Int, to target: Int) -> Int {
            var c = target
            while parent[c] != start { c = parent[c] }
            return c
        }
    }

    /// 이웃 순서 오른 · 아래 · 왼 · 위의 너비 우선 탐색. 시작 칸은 막힘을 보지 않는다.
    func bfs(from start: Int, blocked: (Int) -> Bool) -> BFS {
        var dist = [Int](repeating: -1, count: TankConst.cellCount)
        var parent = [Int](repeating: -1, count: TankConst.cellCount)
        var order = [start]
        dist[start] = 0
        var head = 0
        while head < order.count {
            let c = order[head]
            head += 1
            for d in 0..<4 {
                let n = TankConst.neighbor(c, d)
                if n < 0 || dist[n] >= 0 || blocked(n) { continue }
                dist[n] = dist[c] + 1
                parent[n] = c
                order.append(n)
            }
        }
        return BFS(dist: dist, parent: parent, order: order)
    }

    /// 보통 길찾기 막힘: 바닥이 아닌 칸(놓는 중 포함) · 다른 적이 잡은 칸 · 위험 칸.
    func normalBlocked(_ i: Int, danger: [Bool]) -> (Int) -> Bool {
        let res = reservedByOthers(i)
        let cells = self.cells
        return { n in cells[n] != 0 || res[n] || danger[n] }
    }

    // MARK: 3단계 — 생각

    mutating func think(_ i: Int) {
        guard tanks[i].alive else { return }
        let kind = tanks[i].kind
        // (a)
        if tanks[i].invuln > 0 { tanks[i].invuln -= 1 }
        // (b)
        if tanks[i].mode == 2 {
            let c = tanks[tanks[i].gatherBy]
            if !c.alive || (c.callLeft == 0 && c.callPrep == 0) {
                tanks[i].mode = 0
                tanks[i].gatherBy = -1
                tanks[i].target = -1
            }
        }
        // (c)
        switch kind {
        case .sticky: stickyTimer(i)
        case .builder: builderTimer(i)
        case .caller: callerTimer(i)
        case .boss: summonTimer(i)
        default: break
        }
        // (d)
        let period = kind.spec.period
        if period > 0 && (stageTick + i * 7) % period == 0 {
            thinkShoot(i)
            let t = tanks[i]
            if t.next < 0 && t.mode == 0 && (t.target < 0 || t.target == t.cell) {
                if kind.wanders && !(kind == .caller && (t.callPrep > 0 || t.callLeft > 0)) {
                    let b = bfs(from: t.cell, blocked: normalBlocked(i, danger: dangerCells()))
                    let list = b.order.filter { b.dist[$0] >= 2 && b.dist[$0] <= 5 }
                    if !list.isEmpty { tanks[i].target = list[rng.roll(list.count)] }
                } else if kind == .boss {
                    bossWalk(i)
                }
            }
        }
        // (e)
        if kind.spec.speed > 0 && tanks[i].next < 0 { plan(i) }
    }

    mutating func stickyTimer(_ i: Int) {
        tanks[i].timer -= 1
        guard tanks[i].timer == 0 else { return }
        tanks[i].timer = TankConst.stickyEvery
        let c = TankConst.cellOf(tanks[i].x, tanks[i].y)
        let mine = sticky.reduce(0) { $0 + ($1.owner == i ? 1 : 0) }
        guard mine < TankConst.stickyMax, !sticky.contains(where: { $0.cell == c }) else { return }
        sticky.append(TankSticky(cell: c, left: TankConst.stickyLife, owner: i))
        sticky.sort { $0.cell < $1.cell }
        events.insert(.stickyDrop)
    }

    mutating func builderTimer(_ i: Int) {
        tanks[i].timer -= 1
        guard tanks[i].timer == 0 else { return }
        tanks[i].timer = TankConst.buildEvery
        let t = tanks[i], me = tanks[0]
        let mc = TankConst.cellOf(me.x, me.y)
        guard t.placed < TankConst.buildMax, t.buildLeft == 0,
              sees(t.x, t.y, me.x, me.y) || TankConst.chebyshev(t.cell, mc) <= TankConst.buildNear else { return }
        var cands: [(dot: Int, d: Int, n: Int)] = []
        for d in 0..<4 {
            let n = TankConst.neighbor(t.cell, d)
            if n < 0 { continue }
            cands.append((TankConst.steps[d].dx * (me.x - t.x) + TankConst.steps[d].dy * (me.y - t.y), d, n))
        }
        cands.sort { $0.dot != $1.dot ? $0.dot > $1.dot : $0.d < $1.d }
        for c in cands where cells[c.n] == 0 && TankConst.chebyshev(c.n, mc) >= 2 && cellFreeForBlock(c.n) {
            cells[c.n] = 5
            tanks[i].buildCell = c.n
            tanks[i].buildLeft = TankConst.buildTicks
            tanks[i].placed += 1
            events.insert(.blockPlacing)
            return
        }
    }

    mutating func callerTimer(_ i: Int) {
        if tanks[i].callPrep > 0 {
            tanks[i].callPrep -= 1
            if tanks[i].callPrep == 0 {
                tanks[i].callLeft = TankConst.callTicks
                events.insert(.meetingStart)
                let cells = self.cells
                let b = bfs(from: tanks[i].cell, blocked: { cells[$0] != 0 })
                for j in tanks.indices.dropFirst() where j != i {
                    let o = tanks[j]
                    guard o.alive, o.kind.gathers, o.mode == 0, o.cell >= 0 else { continue }
                    if b.dist[o.cell] >= 0 && b.dist[o.cell] <= TankConst.callReach {
                        tanks[j].mode = 2
                        tanks[j].gatherBy = i
                        tanks[j].target = -1
                    }
                }
            }
        } else if tanks[i].callLeft > 0 {
            tanks[i].callLeft -= 1
        }
        tanks[i].timer -= 1
        guard tanks[i].timer == 0 else { return }
        tanks[i].timer = TankConst.callEvery
        let t = tanks[i], me = tanks[0]
        if t.callPrep == 0 && t.callLeft == 0 && sees(t.x, t.y, me.x, me.y) {
            tanks[i].callPrep = TankConst.callPrep
            events.insert(.callerRing)
        }
    }

    mutating func summonTimer(_ i: Int) {
        guard bossPhase2 && tanks[i].hp <= 2 else { return }
        tanks[i].timer -= 1
        guard tanks[i].timer == 0 else { return }
        tanks[i].timer = TankConst.summonEvery
        let alive = tanks.reduce(0) { $0 + ($1.alive && $1.minion ? 1 : 0) }
        guard alive < TankConst.summonMax else { return }
        for c in spawns where spawnFree(c) {
            let ex = TankConst.centerX(c), ey = TankConst.centerY(c)
            var m = TankUnit(kind: .stationary, x: ex, y: ey)
            m.cell = c
            m.aim = TankMath.index(tanks[0].x - ex, tanks[0].y - ey, previous: 0)
            m.shieldDir = m.aim
            m.want = m.aim
            m.minion = true
            tanks.append(m)
            events.insert(.minionSummon)
            return
        }
    }

    /// 부하 자리: 바닥 · 적이 안 잡음 · 살아 있는 탱크 상자가 그 자리 가운데(반쪽 360) 상자와 안 겹침.
    func spawnFree(_ c: Int) -> Bool {
        guard cells[c] == 0 else { return false }
        for t in tanks.dropFirst() where t.alive && (t.cell == c || t.next == c) { return false }
        let ex = TankConst.centerX(c), ey = TankConst.centerY(c)
        for t in tanks where t.alive {
            let r = t.radius + 360
            if abs(t.x - ex) < r && abs(t.y - ey) < r { return false }
        }
        return true
    }

    /// 쏘기 생각: 보이면(큰 탱크는 안 보여도 튕김 계산) 원하는 겨눔을 정하고 '쏠 준비'.
    mutating func thinkShoot(_ i: Int) {
        let kind = tanks[i].kind
        let spec = kind.spec
        guard spec.maxShells > 0 else { return }
        let me = tanks[0]
        let seen = sees(tanks[i].x, tanks[i].y, me.x, me.y)
        if tanks[i].aiming && !seen { tanks[i].aiming = false }
        if tanks[i].aiming || tanks[i].cool != 0 { return }
        let own = ownShells(i)
        if kind == .triple ? own != 0 : own >= spec.maxShells { return }
        let direct = TankMath.index(me.x - tanks[i].x, me.y - tanks[i].y, previous: tanks[i].aim)
        if kind == .boss {
            if seen {
                tanks[i].want = direct
                tanks[i].aiming = true
            } else {
                let d = bounceSearch(i, direct: direct)
                if d >= 0 {
                    tanks[i].want = d
                    tanks[i].aiming = true
                }
            }
            return
        }
        guard seen else { return }
        if spec.fireChance < 100 && rng.roll(100) >= spec.fireChance { return }
        var w = direct
        if spec.jitter > 0 { w = direct + rng.roll(2 * spec.jitter + 1) - spec.jitter }
        tanks[i].want = (w + 256) % 256
        tanks[i].aiming = true
    }

    /// 큰 탱크 튕김 계산(§4.4): 후보 64방향을 '바로 겨눔과의 차이'가 작은 순으로, 유령 포탄을 최대 120틱 굴려
    /// 10틱 뒤부터 큰 탱크 600u 안에 들기 전에 내 600u 안에 들면 그 방향. 없으면 −1.
    func bounceSearch(_ i: Int, direct: Int) -> Int {
        let boss = tanks[i], me = tanks[0]
        let speed = shellSpeed(of: i)
        let off = boss.radius + TankConst.muzzleGap
        let near2 = TankConst.ghostNear * TankConst.ghostNear
        let order = stride(from: 0, to: 256, by: 4).sorted {
            let a = abs(TankMath.diff($0, direct)), b = abs(TankMath.diff($1, direct))
            return a != b ? a < b : $0 < $1
        }
        for k in order {
            let d = TankMath.dir(k)
            var gx = boss.x + off * d.x / TankConst.cell
            var gy = boss.y + off * d.y / TankConst.cell
            let start = boxCells(gx, gy, TankConst.shellHalf)
            if start.out || start.cells.contains(where: { Self.isWall(cells[$0]) }) { continue }
            var vx = speed * d.x / TankConst.cell, vy = speed * d.y / TankConst.cell
            var bounces = 0
            var hit = false
            ghost: for step in 1...TankConst.ghostTicks {
                for xAxis in [true, false] {
                    let v = xAxis ? vx : vy
                    if v == 0 { continue }
                    let nx = xAxis ? gx + v : gx, ny = xAxis ? gy : gy + v
                    let b = boxCells(nx, ny, TankConst.shellHalf)
                    if b.out || b.cells.contains(where: { Self.isWall(cells[$0]) }) {
                        guard bounces < TankKind.boss.spec.bounces else { break ghost }
                        bounces += 1
                        if xAxis { vx = -vx } else { vy = -vy }
                    } else {
                        gx = nx
                        gy = ny
                    }
                }
                if step >= TankConst.ghostArm {
                    let ex = gx - boss.x, ey = gy - boss.y
                    if ex * ex + ey * ey <= near2 { break }
                }
                let mx = gx - me.x, my = gy - me.y
                if mx * mx + my * my <= near2 {
                    hit = true
                    break
                }
            }
            if hit { return k }
        }
        return -1
    }

    func shellSpeed(of i: Int) -> Int {
        if tanks[i].kind == .boss && bossPhase2 && tanks[i].hp <= 2 { return TankConst.bossShellSpeed2 }
        return tanks[i].kind.spec.shellSpeed
    }

    /// 큰 탱크 걷기 목표(이웃 칸 하나).
    mutating func bossWalk(_ i: Int) {
        let t = tanks[i], me = tanks[0]
        let mc = TankConst.cellOf(me.x, me.y)
        let blocked = normalBlocked(i, danger: dangerCells())
        var opens: [Int] = []
        for d in 0..<4 {
            let n = TankConst.neighbor(t.cell, d)
            if n >= 0 && !blocked(n) { opens.append(n) }
        }
        let now = TankConst.chebyshev(t.cell, mc)
        if now < TankConst.bossNear {
            var best = -1, bestD = now
            for n in opens where TankConst.chebyshev(n, mc) > bestD {
                best = n
                bestD = TankConst.chebyshev(n, mc)
            }
            if best >= 0 { tanks[i].target = best }
            return
        }
        if now > TankConst.bossFar {
            let b = bfs(from: t.cell, blocked: blocked)
            if b.dist[mc] > 0 {
                tanks[i].target = b.firstStep(from: t.cell, to: mc)
                return
            }
        }
        if !opens.isEmpty { tanks[i].target = opens[rng.roll(opens.count)] }
    }

    /// 칸 가운데에 선 적의 다음 칸.
    mutating func plan(_ i: Int) {
        let kind = tanks[i].kind
        if kind == .rammer && tanks[i].pause > 0 { return }
        let danger = dangerCells()
        let cell = tanks[i].cell
        if danger[cell] {
            let res = reservedByOthers(i)
            let cells = self.cells
            let b = bfs(from: cell, blocked: { cells[$0] != 0 || res[$0] })
            tanks[i].mode = 1
            if let safe = b.order.first(where: { b.dist[$0] > 0 && !danger[$0] }) {
                tanks[i].target = safe
                let n = b.firstStep(from: cell, to: safe)
                tanks[i].next = n
                if kind == .rammer { tanks[i].dir = Self.direction(from: cell, to: n) }
            }
            return
        }
        if tanks[i].mode == 1 {
            tanks[i].mode = 0
            tanks[i].target = -1
        }
        if kind == .rammer {
            planRammer(i, danger: danger)
            return
        }
        if kind == .caller && (tanks[i].callPrep > 0 || tanks[i].callLeft > 0) {
            tanks[i].target = cell
            return
        }
        let blocked = normalBlocked(i, danger: danger)
        if tanks[i].mode == 2 {
            let cc = tanks[tanks[i].gatherBy].cell
            if TankConst.chebyshev(cell, cc) <= 1 {
                tanks[i].target = cell
                return
            }
            let b = bfs(from: cell, blocked: blocked)
            if let goal = b.order.first(where: { TankConst.chebyshev($0, cc) == 1 }) {
                tanks[i].target = goal
                tanks[i].next = b.firstStep(from: cell, to: goal)
            }
            return
        }
        let target = tanks[i].target
        if target >= 0 && target != cell {
            let b = bfs(from: cell, blocked: blocked)
            if b.dist[target] > 0 {
                tanks[i].next = b.firstStep(from: cell, to: target)
            } else {
                tanks[i].target = -1
            }
        }
    }

    /// 돌진 탱크(§4.2): 열린 앞이면 75% 직진, 아니면 열린 방향(뒤로는 막다른 곳일 때만) 가운데 60% 나 쪽 · 40% 무작위.
    /// 방향을 바꾸면 18틱 멈춤.
    mutating func planRammer(_ i: Int, danger: [Bool]) {
        let t = tanks[i], me = tanks[0]
        let res = reservedByOthers(i)
        func open(_ d: Int) -> Bool {
            let n = TankConst.neighbor(t.cell, d)
            return n >= 0 && cells[n] == 0 && !res[n] && !danger[n]
        }
        var nd = -1
        if open(t.dir) && rng.roll(100) >= TankConst.ramStraight {
            nd = t.dir
        } else {
            let back = (t.dir + 2) % 4
            var cands = (0..<4).filter { $0 != back && open($0) }
            if cands.isEmpty && open(back) { cands = [back] }
            if !cands.isEmpty {
                if rng.roll(100) < TankConst.ramToward {
                    var best = cands[0]
                    var bestV = Int.min
                    for d in cands {
                        let v = TankConst.steps[d].dx * (me.x - t.x) + TankConst.steps[d].dy * (me.y - t.y)
                        if v > bestV {
                            best = d
                            bestV = v
                        }
                    }
                    nd = best
                } else {
                    nd = cands[rng.roll(cands.count)]
                }
            }
        }
        guard nd >= 0 else { return }
        if nd != t.dir {
            tanks[i].dir = nd
            tanks[i].pause = TankConst.ramPause
            events.insert(.rammerTurn)
        }
        tanks[i].next = TankConst.neighbor(t.cell, nd)
    }

    static func direction(from a: Int, to b: Int) -> Int {
        let dx = b % TankConst.cols - a % TankConst.cols, dy = b / TankConst.cols - a / TankConst.cols
        return TankConst.steps.firstIndex { $0.dx == dx && $0.dy == dy } ?? 0
    }

    // MARK: 5 · 6 · 7단계

    /// 칸 단위 걷기: 가는 칸 가운데로 한 축씩, 남은 거리보다 많이 가지 않음. 돌진이 아니면 내 상자와 겹칠 걸음은 그 틱 멈춤.
    mutating func moveEnemy(_ i: Int) {
        let t = tanks[i]
        guard t.alive, t.kind.spec.speed > 0 else { return }
        if t.kind == .rammer && t.pause > 0 {
            tanks[i].pause -= 1
            return
        }
        guard t.next >= 0 else { return }
        var sp = t.kind.spec.speed + t.bonus
        if t.kind != .sticky && onSticky(t.x, t.y) { sp /= 2 }
        let tx = TankConst.centerX(t.next), ty = TankConst.centerY(t.next)
        var nx = t.x, ny = t.y
        if t.x != tx {
            let st = min(sp, abs(tx - t.x))
            nx = t.x + (tx > t.x ? st : -st)
        } else {
            let st = min(sp, abs(ty - t.y))
            ny = t.y + (ty > t.y ? st : -st)
        }
        if t.kind != .rammer {
            let me = tanks[0]
            let r = t.radius + TankConst.meRadius
            if abs(nx - me.x) < r && abs(ny - me.y) < r { return }
        }
        tanks[i].x = nx
        tanks[i].y = ny
        if nx == tx && ny == ty {
            tanks[i].cell = t.next
            tanks[i].next = -1
        }
    }

    /// 포탑은 '쏠 준비' 동안 원하는 쪽으로 최대 회전값, 방패는 매 틱 나 쪽으로 1번호.
    mutating func rotate(_ i: Int) {
        let t = tanks[i]
        guard t.alive else { return }
        let rot = t.kind.spec.rotation
        if t.aiming && rot > 0 {
            let d = max(-rot, min(rot, TankMath.diff(t.want, t.aim)))
            tanks[i].aim = (t.aim + d + 256) % 256
        }
        if t.kind == .shield {
            let me = tanks[0]
            let want = TankMath.index(me.x - t.x, me.y - t.y, previous: t.shieldDir)
            let d = TankMath.diff(want, t.shieldDir)
            if d > 0 { tanks[i].shieldDir = (t.shieldDir + 1) % 256 } else if d < 0 { tanks[i].shieldDir = (t.shieldDir + 255) % 256 }
        }
    }

    /// 겨눔 차이 ≤ 2 · 쉼 0 · 탄 자리가 있으면 발사(세 갈래는 살아 있는 자기 탄 0 일 때 −10 · 0 · +10 셋).
    mutating func fireEnemy(_ i: Int) {
        let t = tanks[i]
        let spec = t.kind.spec
        guard t.alive, spec.maxShells > 0 else { return }
        if t.cool > 0 { tanks[i].cool -= 1 }
        guard t.aiming else { return }
        let own = ownShells(i)
        let room = t.kind == .triple ? own == 0 : own < spec.maxShells
        guard abs(TankMath.diff(t.want, t.aim)) <= TankConst.aimTolerance, tanks[i].cool == 0, room else { return }
        let speed = shellSpeed(of: i)
        var results: [Int] = []
        if t.kind == .triple {
            for k in [(t.aim + 256 - TankConst.tripleSpread) % 256, t.aim, (t.aim + TankConst.tripleSpread) % 256] {
                results.append(spawnShell(owner: i, dir: k, speed: speed, maxBounces: spec.bounces))
            }
        } else {
            results.append(spawnShell(owner: i, dir: t.aim, speed: speed, maxBounces: spec.bounces))
        }
        tanks[i].aiming = false
        if results.contains(where: { $0 != 0 }) {
            tanks[i].cool = spec.cool
            events.insert(.enemyFire)
        }
    }
}
