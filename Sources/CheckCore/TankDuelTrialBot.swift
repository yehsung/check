// MARK: - 아잉 탱크 1:1 — **시험판 전용** 연습 상대(제품 모드 아님)
//
// 대표 결정 #d_ykh6WskGW6Vy: 제품에는 컴퓨터 연습 모드를 두지 않는다. 이 상대는 ① 대표가 맥 시험판에서 혼자 1:1 손맛을 볼 때
// ② 시험이 봇끼리 많은 판을 돌려 90초 · 5점이 알맞은지 재 볼 때만 쓴다. 제품 화면(대기창 · 판 화면)은 이 타입을 부르지 않는다.
// 결정적이다(자기 난수 `TankRandom` 하나 · 엔진 상태만 읽음) — 같은 씨앗이면 같은 판.
// 자리 1 은 판을 180° 돌려(점대칭 지도) 자리 0 인 것처럼 생각하고 이동 · 겨눔을 되돌린다 — 두 자리가 같은 봇이라 봇끼리 많은 판의
// 자리별 이김 비율이 곧 엔진 공평함의 잼이 된다(길찾기 이웃 순서 같은 치우침이 자리에 붙지 않게).
//
// 생각(주기마다 한 번): ① 다가오는 포탄(벽에 튕겨 오는 길까지 미리 굴려 봄 — 12-18 튕김 3) · 곧 터질 지뢰를 비켜 선다(확률 = 수준) ② 아니면 칸 너비 우선 탐색으로 상대가 보이는
// 2~5칸 거리 칸으로 간다(닿으면 가끔 옆으로 비켜 섬) ③ 보이면 겨눠 쏜다(흔들림 · 앞질러 겨눔은 수준) — 유령 포탄을 굴려 내 탄에
// 내가 맞을 길이면 안 쏜다 ④ 안 보이면 가끔 한 번 튕겨 맞히는 길을 찾는다 ⑤ 가까우면 가끔 지뢰.

package struct TankDuelTrialBot: Equatable, Sendable {
    package struct Level: Equatable, Hashable, Sendable {
        /// 생각 주기(틱 — 반응 느림).
        package var thinkEvery: Int
        /// 겨눔 흔들림(방향 번호 ±).
        package var aimJitter: Int
        /// 포탄 · 지뢰를 비켜 설 확률(%).
        package var dodgeChance: Int
        /// 안 보일 때 한 번 튕겨 맞히기를 찾나.
        package var bounceShots: Bool
        /// 움직이는 상대를 앞질러 겨누나.
        package var lead: Bool
        /// 가까울 때 생각마다 지뢰를 놓을 확률(%).
        package var mineChance: Int

        package init(thinkEvery: Int, aimJitter: Int, dodgeChance: Int, bounceShots: Bool, lead: Bool, mineChance: Int) {
            self.thinkEvery = max(1, thinkEvery)
            self.aimJitter = max(0, aimJitter)
            self.dodgeChance = dodgeChance
            self.bounceShots = bounceShots
            self.lead = lead
            self.mineChance = mineChance
        }

        package static let easy = Level(thinkEvery: 14, aimJitter: 8, dodgeChance: 35, bounceShots: false, lead: false, mineChance: 0)
        package static let normal = Level(thinkEvery: 8, aimJitter: 4, dodgeChance: 70, bounceShots: true, lead: true, mineChance: 5)
        package static let hard = Level(thinkEvery: 5, aimJitter: 2, dodgeChance: 90, bounceShots: true, lead: true, mineChance: 8)
    }

    package let slot: Int
    package let level: Level
    package private(set) var rng: TankRandom
    private var wait = 0
    private var move = 0
    private var aim: Int?
    private var round = -1
    private var oppX = 0
    private var oppY = 0
    private var oppTick = -1
    private var oppVX = 0
    private var oppVY = 0

    package init(slot: Int, seed: UInt64, level: Level = .normal) {
        self.slot = slot == 1 ? 1 : 0
        self.level = level
        rng = TankRandom(state: seed &+ UInt64(slot + 1) &* 0xD1B5_4A32_D192_ED03)
    }

    /// 이번 틱 입력. 놀이 단계가 아니면 아무것도 안 누른다.
    package mutating func input(_ e: TankDuelEngine) -> TankDuelInput {
        guard e.phase == .playing, e.tanks.count == 2 else { return .none }
        if e.round != round {
            round = e.round
            oppTick = -1
            move = 0
            aim = nil
            wait = 4 + rng.roll(level.thinkEvery + 1)
        }
        let out: TankDuelInput
        if wait > 0 {
            wait -= 1
            out = TankDuelInput(move: move, aim: aim)
        } else {
            wait = level.thinkEvery - 1 + rng.roll(3)
            out = think(slot == 0 ? e : Self.turned(e))
        }
        return slot == 0 ? out : Self.turned(out)
    }

    /// 판을 180° 돌리고 두 자리를 바꾼 상태(자리 1 이 자리 0 으로 보인다). 생각에 쓰는 칸만 돌린다.
    static func turned(_ e: TankDuelEngine) -> TankDuelEngine {
        var m = e
        m.cells = e.cells.reversed()
        func tank(_ t: TankDuelTank) -> TankDuelTank {
            var u = t
            u.x = TankConst.width - t.x
            u.y = TankConst.height - t.y
            u.aim = (t.aim + 128) % 256
            u.aimTarget = (t.aimTarget + 128) % 256
            u.facing = turned(move: t.facing)
            return u
        }
        m.tanks = [tank(e.tanks[1]), tank(e.tanks[0])]
        m.shells = e.shells.map { s in
            var r = s
            r.x = TankConst.width - s.x
            r.y = TankConst.height - s.y
            r.vx = -s.vx
            r.vy = -s.vy
            r.owner = 1 - s.owner
            r.immuneTank = 1 - s.immuneTank
            return r
        }
        m.mines = e.mines.map { n in
            var r = n
            r.x = TankConst.width - n.x
            r.y = TankConst.height - n.y
            r.owner = 1 - n.owner
            return r
        }
        m.scores = [e.scores[1], e.scores[0]]
        return m
    }

    /// 이동 비트 180° — 위 ↔ 아래 · 왼 ↔ 오른.
    static func turned(move v: Int) -> Int {
        (v & TankInput.up != 0 ? TankInput.down : 0) | (v & TankInput.down != 0 ? TankInput.up : 0)
            | (v & TankInput.left != 0 ? TankInput.right : 0) | (v & TankInput.right != 0 ? TankInput.left : 0)
    }

    /// 돌린 판에서 낸 입력을 제 판으로.
    static func turned(_ i: TankDuelInput) -> TankDuelInput {
        TankDuelInput(move: turned(move: i.move), aim: i.aim.map { ($0 + 128) % 256 }, fire: i.fire, mine: i.mine)
    }

    /// 생각 한 번 — 늘 자리 0 의 눈으로(자리 1 은 `turned` 판을 받는다).
    mutating func think(_ e: TankDuelEngine) -> TankDuelInput {
        let me = e.tanks[0], op = e.tanks[1]
        if oppTick >= 0 {
            let dt = max(1, e.tickNo - oppTick)
            oppVX = (op.x - oppX) / dt
            oppVY = (op.y - oppY) / dt
        }
        oppX = op.x
        oppY = op.y
        oppTick = e.tickNo
        var fire = false
        var mine = false
        // ① 비켜 서기 ② 다가가기
        if let d = Self.dodge(e, slot: 0), rng.roll(100) < level.dodgeChance {
            move = d
        } else {
            move = chase(e, me: me, op: op)
        }
        // ③ 보이면 겨눠 쏘기 ④ 안 보이면 튕겨 맞히기
        // 쏠 수 있나: 동시 상한 아래 · 다음 발 채움(1초)이 발사 기억 안에 끝남.
        let room = e.ownShells(0) < e.rules.maxShells && me.cool <= TankDuelConst.fireBuffer
        if Self.sees(e.cells, me.x, me.y, op.x, op.y) {
            var tx = op.x, ty = op.y
            if level.lead {
                let t = Self.approxDistance(op.x - me.x, op.y - me.y) / TankDuelConst.shellSpeed
                tx += oppVX * t
                ty += oppVY * t
            }
            var k = TankMath.index(tx - me.x, ty - me.y, previous: me.aim)
            if level.aimJitter > 0 { k += rng.roll(2 * level.aimJitter + 1) - level.aimJitter }
            k = ((k % 256) + 256) % 256
            aim = k
            fire = room && me.fireBuffer == 0 && Self.ghost(e, slot: 0, dir: k, ticks: Self.selfCheckTicks) != .me
        } else if level.bounceShots && room && me.fireBuffer == 0 && rng.roll(2) == 0, let k = Self.bounceShot(e, slot: 0) {
            aim = k
            fire = true
        } else {
            aim = TankMath.index(op.x - me.x, op.y - me.y, previous: me.aim)
        }
        // ⑤ 지뢰
        if level.mineChance > 0 && !e.mines.contains(where: { !$0.dead && $0.owner == 0 }) {
            let dx = op.x - me.x, dy = op.y - me.y
            if dx * dx + dy * dy < 1_700 * 1_700 && rng.roll(100) < level.mineChance { mine = true }
        }
        return TankDuelInput(move: move, aim: aim, fire: fire, mine: mine)
    }

    // MARK: 다가가기

    mutating func chase(_ e: TankDuelEngine, me: TankDuelTank, op: TankDuelTank) -> Int {
        let start = TankConst.cellOf(me.x, me.y)
        let goalCell = TankConst.cellOf(op.x, op.y)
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
                if n < 0 || dist[n] >= 0 || e.cells[n] != 0 { continue }
                dist[n] = dist[c] + 1
                parent[n] = c
                order.append(n)
            }
        }
        var target = -1
        for c in order {
            let ch = TankConst.chebyshev(c, goalCell)
            guard ch >= 2 && ch <= 5 else { continue }
            if Self.sees(e.cells, TankConst.centerX(c), TankConst.centerY(c), op.x, op.y) {
                target = c
                break
            }
        }
        if target < 0 { target = dist[goalCell] >= 0 ? goalCell : start }
        if target == start {
            // 닿았다 — 가끔 상대 쪽과 직각으로 비켜 선다.
            guard rng.roll(3) == 0 else { return 0 }
            let dx = op.x - me.x, dy = op.y - me.y
            if abs(dx) >= abs(dy) { return rng.roll(2) == 0 ? TankInput.up : TankInput.down }
            return rng.roll(2) == 0 ? TankInput.left : TankInput.right
        }
        var c = target
        while parent[c] != start && parent[c] >= 0 { c = parent[c] }
        let dx = TankConst.centerX(c) - me.x, dy = TankConst.centerY(c) - me.y
        if abs(dx) >= abs(dy) { return dx > 0 ? TankInput.right : TankInput.left }
        return dy > 0 ? TankInput.down : TankInput.up
    }

    // MARK: 비켜 서기

    /// 비켜 서기 내다보기(틱 ≈ 0.8초).
    static let dodgeHorizon = 48
    /// 이 거리 안으로 포탄이 오면 위험(맞음 거리 510 + 여유 170).
    static let dangerReach = TankDuelConst.hitReach + 170
    /// 쏘기 전 '내 탄이 튕겨 와 나를 맞히나'를 굴려 보는 틱(튕김 3 — 3초).
    static let selfCheckTicks = 180

    /// 포탄 한 발의 앞날 자리(엔진과 같은 한 축씩 이동 · 튕김 수 · 깨지는 블록에 사라짐 · 수명). 틱 1…ticks, 사라지면 거기서 끝.
    static func shellPath(_ e: TankDuelEngine, _ s: TankShell, ticks: Int) -> [(x: Int, y: Int)] {
        var gx = s.x, gy = s.y, vx = s.vx, vy = s.vy
        var bounces = s.bounces
        var age = s.age
        var out: [(x: Int, y: Int)] = []
        out.reserveCapacity(ticks)
        for _ in 0..<ticks {
            age += 1
            if age > TankConst.shellLife { return out }
            for axis in 0..<2 {
                let xAxis = axis == 0
                let v = xAxis ? vx : vy
                if v == 0 { continue }
                let nx = xAxis ? gx + v : gx, ny = xAxis ? gy : gy + v
                switch boxCode(e.cells, nx, ny) {
                case 1: return out
                case 2:
                    guard bounces < s.maxBounces else { return out }
                    bounces += 1
                    if xAxis { vx = -vx } else { vy = -vy }
                default:
                    gx = nx
                    gy = ny
                }
            }
            out.append((gx, gy))
        }
        return out
    }

    /// 위험한 포탄 길(내가 막 쏜 면제 탄은 면제 동안 빼고) · 2.5초 안에 터질 가까운 지뢰를 보고 비켜 설 이동 비트. 위험 없으면 nil.
    /// 포탄: 가만히 있으면 `dodgeHorizon` 안에 `dangerReach` 안으로 오는 탄이 있을 때, 멈춤 · 네 방향 · 네 대각을 같은 틱 수만큼
    /// 굴려 보아 가장 늦게(없으면 가장 멀리) 스치는 쪽을 고른다 — 튕겨 오는 탄 · 여러 방향에서 오는 탄을 함께 본다.
    static func dodge(_ e: TankDuelEngine, slot: Int) -> Int? {
        let me = e.tanks[slot], op = e.tanks[1 - slot]
        let h = dodgeHorizon
        var paths: [(skip: Int, pts: [(x: Int, y: Int)])] = []
        for s in e.shells where !s.dead {
            let skip = s.owner == slot ? s.immuneLeft : 0
            let pts = shellPath(e, s, ticks: h)
            if !pts.isEmpty { paths.append((skip, pts)) }
        }
        let r2 = dangerReach * dangerReach
        /// 이 길로 가면 처음 위험해지는 틱(없으면 h + 1)과 가장 가까이 온 거리².
        func score(_ moves: Int) -> (first: Int, closest: Int) {
            var x = me.x, y = me.y
            var first = h + 1
            var closest = Int.max
            let field = TankDriveField(cells: e.cells, other: (op.x, op.y))
            for t in 0..<h {
                if moves != 0 {
                    let p = TankDrive.step(field, x: x, y: y, move: moves, speed: TankDuelConst.speed, diagonalSpeed: TankDuelConst.diagonal)
                    x = p.x
                    y = p.y
                }
                for path in paths where t < path.pts.count && t >= path.skip {
                    let dx = path.pts[t].x - x, dy = path.pts[t].y - y
                    let d2 = dx * dx + dy * dy
                    if d2 < closest { closest = d2 }
                    if d2 <= r2 && t + 1 < first { first = t + 1 }
                }
            }
            return (first, closest)
        }
        if !paths.isEmpty {
            let still = score(0)
            if still.first <= h {
                var best = 0
                var bestScore = still
                let candidates = [TankInput.up, TankInput.down, TankInput.left, TankInput.right,
                                  TankInput.up | TankInput.left, TankInput.up | TankInput.right,
                                  TankInput.down | TankInput.left, TankInput.down | TankInput.right]
                for m in candidates {
                    let sc = score(m)
                    if sc.first > bestScore.first || (sc.first == bestScore.first && sc.closest > bestScore.closest) {
                        best = m
                        bestScore = sc
                    }
                }
                return best == 0 ? nil : best
            }
        }
        let near = (TankConst.mineReach + 500) * (TankConst.mineReach + 500)
        for m in e.mines where !m.dead && m.fuse < 150 {
            let dx = me.x - m.x, dy = me.y - m.y
            guard dx * dx + dy * dy <= near else { continue }
            if abs(dx) >= abs(dy) { return pick(e, me, first: dx >= 0 ? TankInput.right : TankInput.left) }
            return pick(e, me, first: dy >= 0 ? TankInput.down : TankInput.up)
        }
        return nil
    }

    /// `first` 쪽 200u 앞이 벽이면 반대쪽.
    static func pick(_ e: TankDuelEngine, _ me: TankDuelTank, first: Int) -> Int {
        let (mx, my) = TankDrive.axes(first)
        if !TankDrive.boxHitsWall(e.cells, me.x + mx * 200, me.y + my * 200, TankDrive.half) { return first }
        switch first {
        case TankInput.up: return TankInput.down
        case TankInput.down: return TankInput.up
        case TankInput.left: return TankInput.right
        default: return TankInput.left
        }
    }

    // MARK: 겨눔

    /// 두 점 사이 칸을 128u 마다 보아 벽(깨지는 블록 포함)이 없으면 보인다(혼자 판 `sees` 와 같은 꼴).
    package static func sees(_ cells: [Int], _ ax: Int, _ ay: Int, _ bx: Int, _ by: Int) -> Bool {
        let dx = bx - ax, dy = by - ay
        let steps = max(abs(dx), abs(dy)) / 128 + 1
        var i = 1
        while i < steps {
            let px = ax + dx * i / steps
            let py = ay + dy * i / steps
            if px < 0 || py < 0 || px >= TankConst.width || py >= TankConst.height { return false }
            if TankEngine.isWall(cells[TankConst.cellOf(px, py)]) { return false }
            i += 1
        }
        return true
    }

    /// 정수 거리 어림(팔각형 — 최대 오차 약 8%).
    static func approxDistance(_ dx: Int, _ dy: Int) -> Int {
        let a = abs(dx), b = abs(dy)
        return max(a, b) + min(a, b) * 3 / 8
    }

    enum Ghost: Equatable { case opponent, me, miss }

    /// 유령 포탄 한 발(엔진과 같은 빠르기 · 판 규칙 튕김 수 · 깨지는 블록에 사라짐). 상대가 먼저면 `.opponent`, 내 면제가 풀린 뒤 내가 먼저면 `.me`.
    static func ghost(_ e: TankDuelEngine, slot: Int, dir k: Int, ticks: Int) -> Ghost {
        let me = e.tanks[slot], op = e.tanks[1 - slot]
        let d = TankMath.dir(k)
        let off = TankDuelConst.radius + TankConst.muzzleGap
        var gx = me.x + off * d.x / TankConst.cell
        var gy = me.y + off * d.y / TankConst.cell
        if boxCode(e.cells, gx, gy) != 0 { return .miss }
        var vx = TankDuelConst.shellSpeed * d.x / TankConst.cell
        var vy = TankDuelConst.shellSpeed * d.y / TankConst.cell
        var bounces = 0
        let reach = TankDuelConst.hitReach * TankDuelConst.hitReach
        let selfReach = (TankDuelConst.hitReach + 120) * (TankDuelConst.hitReach + 120)
        for t in 1...max(1, ticks) {
            for axis in 0..<2 {
                let xAxis = axis == 0
                let v = xAxis ? vx : vy
                if v == 0 { continue }
                let nx = xAxis ? gx + v : gx, ny = xAxis ? gy : gy + v
                switch boxCode(e.cells, nx, ny) {
                case 1: return .miss
                case 2:
                    guard bounces < e.rules.shellBounces else { return .miss }
                    bounces += 1
                    if xAxis { vx = -vx } else { vy = -vy }
                default:
                    gx = nx
                    gy = ny
                }
            }
            let ox = gx - op.x, oy = gy - op.y
            if ox * ox + oy * oy <= reach { return .opponent }
            if t > TankConst.shooterImmune {
                let mx = gx - me.x, my = gy - me.y
                if mx * mx + my * my <= selfReach { return .me }
            }
        }
        return .miss
    }

    /// 포탄 상자가 겹친 칸: 0 빈 곳 · 1 깨지는 블록(포탄이 사라짐) · 2 단단한 칸 · 판 밖(튕김).
    static func boxCode(_ cells: [Int], _ x: Int, _ y: Int) -> Int {
        let h = TankConst.shellHalf
        let x0 = max(x - h, 0) / TankConst.cell, x1 = (min(x + h, TankConst.width) - 1) / TankConst.cell
        let y0 = max(y - h, 0) / TankConst.cell, y1 = (min(y + h, TankConst.height) - 1) / TankConst.cell
        var solid = x - h < 0 || x + h > TankConst.width || y - h < 0 || y + h > TankConst.height
        if x0 <= x1 && y0 <= y1 {
            for cy in y0...y1 {
                for cx in x0...x1 {
                    let v = cells[cy * TankConst.cols + cx]
                    if v == 4 { return 1 }
                    if v >= 1 && v <= 3 { solid = true }
                }
            }
        }
        return solid ? 2 : 0
    }

    /// 안 보일 때 튕겨 맞히는 방향(32방향 — 바로 겨눔과 가까운 순 · 튕김은 판 규칙 수까지). 없으면 nil.
    /// 그 길로 내 탄이 먼저 나를 맞히면(`.me`) 고르지 않는다.
    static func bounceShot(_ e: TankDuelEngine, slot: Int) -> Int? {
        let me = e.tanks[slot], op = e.tanks[1 - slot]
        let direct = TankMath.index(op.x - me.x, op.y - me.y, previous: me.aim)
        let order = stride(from: 0, to: 256, by: 8).sorted {
            let a = abs(TankMath.diff($0, direct)), b = abs(TankMath.diff($1, direct))
            return a != b ? a < b : $0 < $1
        }
        for k in order where ghost(e, slot: slot, dir: k, ticks: 160) == .opponent { return k }
        return nil
    }
}
