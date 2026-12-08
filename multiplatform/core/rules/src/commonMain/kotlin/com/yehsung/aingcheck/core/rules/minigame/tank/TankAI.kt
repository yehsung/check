// 원본: Sources/CheckCore/TankAI.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 적 생각 · 길찾기 · 시선 · 튕김 계산(결정적). 설계서 SPEC-v0.1 §4.2 ~ §4.4(이름은 v0.2 §1).
 * 처리 순서와 난수 꺼내는 자리는 TankRules.kt 머리말(= Swift TankRules.swift 머리말 목록) 그대로다.
 * 한 틱 안에서 적 하나의 3단계(생각) 순서: (a) 무적 −1 (b) 모이기 풀림 (c) 특수 타이머 (d) 생각 시점이면 쏘기 · 걷기 목표
 * (e) 칸 가운데면 다음 칸 계획(도망 · 돌진 길 고르기 · 모이기 · 목표 따라가기).
 * Swift 의 `let t = tanks[i]`(사본)는 여기서 참조다 — 모든 자리에서 Swift 와 같은 순서로 읽고(읽은 칸을 고친 뒤 t 로 다시 읽지 않는다) 쓴다.
 */

/** 너비 우선 탐색 결과. */
internal class TankBFS(val dist: IntArray, val parent: IntArray, val order: List<Int>) {
    fun firstStep(start: Int, target: Int): Int {
        var c = target
        while (parent[c] != start) c = parent[c]
        return c
    }
}

// 시선 · 위험 · 길찾기

/** 두 가운데를 잇는 선분을 `max(|dx|,|dy|)/128 + 1` 등분한 사이 점마다 그 칸이 블록(깨지는 것 포함)이면 막힘. */
internal fun TankEngine.sees(ax: Int, ay: Int, bx: Int, by: Int): Boolean {
    val dx = bx - ax
    val dy = by - ay
    val steps = maxOf(iabs(dx), iabs(dy)) / 128 + 1
    var i = 1
    while (i < steps) {
        val px = ax + dx * i / steps
        val py = ay + dy * i / steps
        if (TankEngine.isWall(cells[TankConst.cellOf(px, py)])) return false
        i += 1
    }
    return true
}

/** 놓인 지뢰 칸에서 체비셰프 2칸 안. */
internal fun TankEngine.dangerCells(): BooleanArray {
    val d = BooleanArray(TankConst.cellCount)
    for (m in mines) {
        if (m.dead) continue
        val mc = TankConst.cellOf(m.x, m.y)
        val mx = mc % TankConst.cols
        val my = mc / TankConst.cols
        for (y in maxOf(0, my - 2)..minOf(TankConst.rows - 1, my + 2)) {
            for (x in maxOf(0, mx - 2)..minOf(TankConst.cols - 1, mx + 2)) d[y * TankConst.cols + x] = true
        }
    }
    return d
}

/** 슬롯 i 를 뺀 살아 있는 적이 잡은 칸(떠난 칸 · 가는 칸). */
internal fun TankEngine.reservedByOthers(i: Int): BooleanArray {
    val r = BooleanArray(TankConst.cellCount)
    for (j in 1 until tanks.size) {
        val t = tanks[j]
        if (j == i || !t.alive) continue
        if (t.cell >= 0) r[t.cell] = true
        if (t.next >= 0) r[t.next] = true
    }
    return r
}

/** 이웃 순서 오른 · 아래 · 왼 · 위의 너비 우선 탐색. 시작 칸은 막힘을 보지 않는다. */
internal fun tankBfs(start: Int, blocked: (Int) -> Boolean): TankBFS {
    val dist = IntArray(TankConst.cellCount) { -1 }
    val parent = IntArray(TankConst.cellCount) { -1 }
    val order = ArrayList<Int>(TankConst.cellCount)
    order += start
    dist[start] = 0
    var head = 0
    while (head < order.size) {
        val c = order[head]
        head += 1
        for (d in 0 until 4) {
            val n = TankConst.neighbor(c, d)
            if (n < 0 || dist[n] >= 0 || blocked(n)) continue
            dist[n] = dist[c] + 1
            parent[n] = c
            order += n
        }
    }
    return TankBFS(dist, parent, order)
}

/** 보통 길찾기 막힘: 바닥이 아닌 칸(놓는 중 포함) · 다른 적이 잡은 칸 · 위험 칸. */
internal fun TankEngine.normalBlocked(i: Int, danger: BooleanArray): (Int) -> Boolean {
    val res = reservedByOthers(i)
    val cells = this.cells.copyOf()
    return { n -> cells[n] != 0 || res[n] || danger[n] }
}

// 3단계 — 생각

internal fun TankEngine.think(i: Int) {
    if (!tanks[i].alive) return
    val kind = tanks[i].kind
    // (a)
    if (tanks[i].invuln > 0) tanks[i].invuln -= 1
    // (b)
    if (tanks[i].mode == 2) {
        val c = tanks[tanks[i].gatherBy]
        if (!c.alive || (c.callLeft == 0 && c.callPrep == 0)) {
            tanks[i].mode = 0
            tanks[i].gatherBy = -1
            tanks[i].target = -1
        }
    }
    // (c)
    when (kind) {
        TankKind.STICKY -> stickyTimer(i)
        TankKind.BUILDER -> builderTimer(i)
        TankKind.CALLER -> callerTimer(i)
        TankKind.BOSS -> summonTimer(i)
        else -> {}
    }
    // (d)
    val period = kind.spec.period
    if (period > 0 && (stageTick + i * 7) % period == 0) {
        thinkShoot(i)
        val t = tanks[i]
        if (t.next < 0 && t.mode == 0 && (t.target < 0 || t.target == t.cell)) {
            if (kind.wanders && !(kind == TankKind.CALLER && (t.callPrep > 0 || t.callLeft > 0))) {
                val b = tankBfs(t.cell, normalBlocked(i, dangerCells()))
                val list = b.order.filter { b.dist[it] in 2..5 }
                if (list.isNotEmpty()) tanks[i].target = list[rng.roll(list.size)]
            } else if (kind == TankKind.BOSS) {
                bossWalk(i)
            }
        }
    }
    // (e)
    if (kind.spec.speed > 0 && tanks[i].next < 0) plan(i)
}

internal fun TankEngine.stickyTimer(i: Int) {
    tanks[i].timer -= 1
    if (tanks[i].timer != 0) return
    tanks[i].timer = TankConst.stickyEvery
    val c = TankConst.cellOf(tanks[i].x, tanks[i].y)
    val mine = sticky.count { it.owner == i }
    if (mine >= TankConst.stickyMax || sticky.any { it.cell == c }) return
    sticky += TankSticky(c, TankConst.stickyLife, i)
    sticky.sortBy { it.cell }
    events = events or TankEvents.stickyDrop
}

private class BuildCand(val dot: Int, val d: Int, val n: Int)

internal fun TankEngine.builderTimer(i: Int) {
    tanks[i].timer -= 1
    if (tanks[i].timer != 0) return
    tanks[i].timer = TankConst.buildEvery
    val t = tanks[i]
    val me = tanks[0]
    val mc = TankConst.cellOf(me.x, me.y)
    if (!(t.placed < TankConst.buildMax && t.buildLeft == 0 &&
            (sees(t.x, t.y, me.x, me.y) || TankConst.chebyshev(t.cell, mc) <= TankConst.buildNear))
    ) return
    val cands = ArrayList<BuildCand>(4)
    for (d in 0 until 4) {
        val n = TankConst.neighbor(t.cell, d)
        if (n < 0) continue
        cands += BuildCand(TankConst.stepDX[d] * (me.x - t.x) + TankConst.stepDY[d] * (me.y - t.y), d, n)
    }
    val sorted = cands.sortedWith(compareByDescending<BuildCand> { it.dot }.thenBy { it.d })
    for (c in sorted) {
        if (!(cells[c.n] == 0 && TankConst.chebyshev(c.n, mc) >= 2 && cellFreeForBlock(c.n))) continue
        cells[c.n] = 5
        tanks[i].buildCell = c.n
        tanks[i].buildLeft = TankConst.buildTicks
        tanks[i].placed += 1
        events = events or TankEvents.blockPlacing
        return
    }
}

internal fun TankEngine.callerTimer(i: Int) {
    if (tanks[i].callPrep > 0) {
        tanks[i].callPrep -= 1
        if (tanks[i].callPrep == 0) {
            tanks[i].callLeft = TankConst.callTicks
            events = events or TankEvents.meetingStart
            val cells = this.cells.copyOf()
            val b = tankBfs(tanks[i].cell) { cells[it] != 0 }
            for (j in 1 until tanks.size) {
                if (j == i) continue
                val o = tanks[j]
                if (!o.alive || !o.kind.gathers || o.mode != 0 || o.cell < 0) continue
                if (b.dist[o.cell] >= 0 && b.dist[o.cell] <= TankConst.callReach) {
                    o.mode = 2
                    o.gatherBy = i
                    o.target = -1
                }
            }
        }
    } else if (tanks[i].callLeft > 0) {
        tanks[i].callLeft -= 1
    }
    tanks[i].timer -= 1
    if (tanks[i].timer != 0) return
    tanks[i].timer = TankConst.callEvery
    val t = tanks[i]
    val me = tanks[0]
    if (t.callPrep == 0 && t.callLeft == 0 && sees(t.x, t.y, me.x, me.y)) {
        tanks[i].callPrep = TankConst.callPrep
        events = events or TankEvents.callerRing
    }
}

internal fun TankEngine.summonTimer(i: Int) {
    if (!(bossPhase2 && tanks[i].hp <= 2)) return
    tanks[i].timer -= 1
    if (tanks[i].timer != 0) return
    tanks[i].timer = TankConst.summonEvery
    val alive = tanks.count { it.alive && it.minion }
    if (alive >= TankConst.summonMax) return
    for (c in spawns) {
        if (!spawnFree(c)) continue
        val ex = TankConst.centerX(c)
        val ey = TankConst.centerY(c)
        val m = TankUnit(TankKind.STATIONARY, ex, ey)
        m.cell = c
        m.aim = TankMath.index(tanks[0].x - ex, tanks[0].y - ey, 0)
        m.shieldDir = m.aim
        m.want = m.aim
        m.minion = true
        tanks += m
        events = events or TankEvents.minionSummon
        return
    }
}

/** 부하 자리: 바닥 · 적이 안 잡음 · 살아 있는 탱크 상자가 그 자리 가운데(반쪽 360) 상자와 안 겹침. */
internal fun TankEngine.spawnFree(c: Int): Boolean {
    if (cells[c] != 0) return false
    for (j in 1 until tanks.size) {
        val t = tanks[j]
        if (t.alive && (t.cell == c || t.next == c)) return false
    }
    val ex = TankConst.centerX(c)
    val ey = TankConst.centerY(c)
    for (t in tanks) {
        if (!t.alive) continue
        val r = t.radius + 360
        if (iabs(t.x - ex) < r && iabs(t.y - ey) < r) return false
    }
    return true
}

/** 쏘기 생각: 보이면(큰 탱크는 안 보여도 튕김 계산) 원하는 겨눔을 정하고 '쏠 준비'. */
internal fun TankEngine.thinkShoot(i: Int) {
    val t = tanks[i]
    val kind = t.kind
    val spec = kind.spec
    if (spec.maxShells <= 0) return
    val me = tanks[0]
    val seen = sees(t.x, t.y, me.x, me.y)
    if (t.aiming && !seen) t.aiming = false
    if (t.aiming || t.cool != 0) return
    val own = ownShells(i)
    if (if (kind == TankKind.TRIPLE) own != 0 else own >= spec.maxShells) return
    val direct = TankMath.index(me.x - t.x, me.y - t.y, t.aim)
    if (kind == TankKind.BOSS) {
        if (seen) {
            t.want = direct
            t.aiming = true
        } else {
            val d = bounceSearch(i, direct)
            if (d >= 0) {
                t.want = d
                t.aiming = true
            }
        }
        return
    }
    if (!seen) return
    if (spec.fireChance < 100 && rng.roll(100) >= spec.fireChance) return
    var w = direct
    if (spec.jitter > 0) w = direct + rng.roll(2 * spec.jitter + 1) - spec.jitter
    t.want = (w + 256) % 256
    t.aiming = true
}

/**
 * 큰 탱크 튕김 계산(§4.4): 후보 64방향을 '바로 겨눔과의 차이'가 작은 순으로, 유령 포탄을 최대 120틱 굴려
 * 10틱 뒤부터 큰 탱크 600u 안에 들기 전에 내 600u 안에 들면 그 방향. 없으면 −1.
 */
internal fun TankEngine.bounceSearch(i: Int, direct: Int): Int {
    val boss = tanks[i]
    val me = tanks[0]
    val speed = shellSpeed(i)
    val off = boss.radius + TankConst.muzzleGap
    val near2 = TankConst.ghostNear * TankConst.ghostNear
    val order = (0 until 256 step 4).sortedWith(compareBy<Int> { iabs(TankMath.diff(it, direct)) }.thenBy { it })
    val maxBounces = TankKind.BOSS.spec.bounces
    for (k in order) {
        val dx = TankMath.dirX(k)
        val dy = TankMath.dirY(k)
        var gx = boss.x + off * dx / TankConst.cell
        var gy = boss.y + off * dy / TankConst.cell
        if (boxOut(gx, gy, TankConst.shellHalf) || boxCells(gx, gy, TankConst.shellHalf).any { TankEngine.isWall(cells[it]) }) continue
        var vx = speed * dx / TankConst.cell
        var vy = speed * dy / TankConst.cell
        var bounces = 0
        var hit = false
        ghost@ for (step in 1..TankConst.ghostTicks) {
            for (xAxis in booleanArrayOf(true, false)) {
                val v = if (xAxis) vx else vy
                if (v == 0) continue
                val nx = if (xAxis) gx + v else gx
                val ny = if (xAxis) gy else gy + v
                if (boxOut(nx, ny, TankConst.shellHalf) || boxCells(nx, ny, TankConst.shellHalf).any { TankEngine.isWall(cells[it]) }) {
                    if (bounces >= maxBounces) break@ghost
                    bounces += 1
                    if (xAxis) vx = -vx else vy = -vy
                } else {
                    gx = nx
                    gy = ny
                }
            }
            if (step >= TankConst.ghostArm) {
                val ex = gx - boss.x
                val ey = gy - boss.y
                if (ex * ex + ey * ey <= near2) break
            }
            val mx = gx - me.x
            val my = gy - me.y
            if (mx * mx + my * my <= near2) {
                hit = true
                break
            }
        }
        if (hit) return k
    }
    return -1
}

internal fun TankEngine.shellSpeed(i: Int): Int {
    if (tanks[i].kind == TankKind.BOSS && bossPhase2 && tanks[i].hp <= 2) return TankConst.bossShellSpeed2
    return tanks[i].kind.spec.shellSpeed
}

/** 큰 탱크 걷기 목표(이웃 칸 하나). */
internal fun TankEngine.bossWalk(i: Int) {
    val t = tanks[i]
    val me = tanks[0]
    val mc = TankConst.cellOf(me.x, me.y)
    val blocked = normalBlocked(i, dangerCells())
    val opens = ArrayList<Int>(4)
    for (d in 0 until 4) {
        val n = TankConst.neighbor(t.cell, d)
        if (n >= 0 && !blocked(n)) opens += n
    }
    val now = TankConst.chebyshev(t.cell, mc)
    if (now < TankConst.bossNear) {
        var best = -1
        var bestD = now
        for (n in opens) {
            if (TankConst.chebyshev(n, mc) <= bestD) continue
            best = n
            bestD = TankConst.chebyshev(n, mc)
        }
        if (best >= 0) t.target = best
        return
    }
    if (now > TankConst.bossFar) {
        val b = tankBfs(t.cell, blocked)
        if (b.dist[mc] > 0) {
            t.target = b.firstStep(t.cell, mc)
            return
        }
    }
    if (opens.isNotEmpty()) t.target = opens[rng.roll(opens.size)]
}

/** 칸 가운데에 선 적의 다음 칸. */
internal fun TankEngine.plan(i: Int) {
    val t = tanks[i]
    val kind = t.kind
    if (kind == TankKind.RAMMER && t.pause > 0) return
    val danger = dangerCells()
    val cell = t.cell
    if (danger[cell]) {
        val res = reservedByOthers(i)
        val cells = this.cells.copyOf()
        val b = tankBfs(cell) { cells[it] != 0 || res[it] }
        t.mode = 1
        val safe = b.order.firstOrNull { b.dist[it] > 0 && !danger[it] }
        if (safe != null) {
            t.target = safe
            val n = b.firstStep(cell, safe)
            t.next = n
            if (kind == TankKind.RAMMER) t.dir = tankDirection(cell, n)
        }
        return
    }
    if (t.mode == 1) {
        t.mode = 0
        t.target = -1
    }
    if (kind == TankKind.RAMMER) {
        planRammer(i, danger)
        return
    }
    if (kind == TankKind.CALLER && (t.callPrep > 0 || t.callLeft > 0)) {
        t.target = cell
        return
    }
    val blocked = normalBlocked(i, danger)
    if (t.mode == 2) {
        val cc = tanks[t.gatherBy].cell
        if (TankConst.chebyshev(cell, cc) <= 1) {
            t.target = cell
            return
        }
        val b = tankBfs(cell, blocked)
        val goal = b.order.firstOrNull { TankConst.chebyshev(it, cc) == 1 }
        if (goal != null) {
            t.target = goal
            t.next = b.firstStep(cell, goal)
        }
        return
    }
    val target = t.target
    if (target >= 0 && target != cell) {
        val b = tankBfs(cell, blocked)
        if (b.dist[target] > 0) {
            t.next = b.firstStep(cell, target)
        } else {
            t.target = -1
        }
    }
}

/**
 * 돌진 탱크(§4.2): 열린 앞이면 75% 직진, 아니면 열린 방향(뒤로는 막다른 곳일 때만) 가운데 60% 나 쪽 · 40% 무작위.
 * 방향을 바꾸면 18틱 멈춤.
 */
internal fun TankEngine.planRammer(i: Int, danger: BooleanArray) {
    val t = tanks[i]
    val me = tanks[0]
    val res = reservedByOthers(i)
    val tCell = t.cell
    val tDir = t.dir
    fun open(d: Int): Boolean {
        val n = TankConst.neighbor(tCell, d)
        return n >= 0 && cells[n] == 0 && !res[n] && !danger[n]
    }
    var nd = -1
    if (open(tDir) && rng.roll(100) >= TankConst.ramStraight) {
        nd = tDir
    } else {
        val back = (tDir + 2) % 4
        var cands = (0 until 4).filter { it != back && open(it) }
        if (cands.isEmpty() && open(back)) cands = listOf(back)
        if (cands.isNotEmpty()) {
            if (rng.roll(100) < TankConst.ramToward) {
                var best = cands[0]
                var bestV = Int.MIN_VALUE
                for (d in cands) {
                    val v = TankConst.stepDX[d] * (me.x - t.x) + TankConst.stepDY[d] * (me.y - t.y)
                    if (v > bestV) {
                        best = d
                        bestV = v
                    }
                }
                nd = best
            } else {
                nd = cands[rng.roll(cands.size)]
            }
        }
    }
    if (nd < 0) return
    if (nd != tDir) {
        t.dir = nd
        t.pause = TankConst.ramPause
        events = events or TankEvents.rammerTurn
    }
    t.next = TankConst.neighbor(tCell, nd)
}

internal fun tankDirection(a: Int, b: Int): Int {
    val dx = b % TankConst.cols - a % TankConst.cols
    val dy = b / TankConst.cols - a / TankConst.cols
    for (d in 0 until 4) if (TankConst.stepDX[d] == dx && TankConst.stepDY[d] == dy) return d
    return 0
}

// 5 · 6 · 7단계

/** 칸 단위 걷기: 가는 칸 가운데로 한 축씩, 남은 거리보다 많이 가지 않음. 돌진이 아니면 내 상자와 겹칠 걸음은 그 틱 멈춤. */
internal fun TankEngine.moveEnemy(i: Int) {
    val t = tanks[i]
    if (!t.alive || t.kind.spec.speed <= 0) return
    if (t.kind == TankKind.RAMMER && t.pause > 0) {
        t.pause -= 1
        return
    }
    if (t.next < 0) return
    var sp = t.kind.spec.speed + t.bonus
    if (t.kind != TankKind.STICKY && onSticky(t.x, t.y)) sp /= 2
    val tx = TankConst.centerX(t.next)
    val ty = TankConst.centerY(t.next)
    var nx = t.x
    var ny = t.y
    if (t.x != tx) {
        val st = minOf(sp, iabs(tx - t.x))
        nx = t.x + (if (tx > t.x) st else -st)
    } else {
        val st = minOf(sp, iabs(ty - t.y))
        ny = t.y + (if (ty > t.y) st else -st)
    }
    if (t.kind != TankKind.RAMMER) {
        val me = tanks[0]
        val r = t.radius + TankConst.meRadius
        if (iabs(nx - me.x) < r && iabs(ny - me.y) < r) return
    }
    t.x = nx
    t.y = ny
    if (nx == tx && ny == ty) {
        t.cell = t.next
        t.next = -1
    }
}

/** 포탑은 '쏠 준비' 동안 원하는 쪽으로 최대 회전값, 방패는 매 틱 나 쪽으로 1번호. */
internal fun TankEngine.rotate(i: Int) {
    val t = tanks[i]
    if (!t.alive) return
    val rot = t.kind.spec.rotation
    if (t.aiming && rot > 0) {
        val d = maxOf(-rot, minOf(rot, TankMath.diff(t.want, t.aim)))
        t.aim = (t.aim + d + 256) % 256
    }
    if (t.kind == TankKind.SHIELD) {
        val me = tanks[0]
        val want = TankMath.index(me.x - t.x, me.y - t.y, t.shieldDir)
        val d = TankMath.diff(want, t.shieldDir)
        if (d > 0) t.shieldDir = (t.shieldDir + 1) % 256 else if (d < 0) t.shieldDir = (t.shieldDir + 255) % 256
    }
}

/** 겨눔 차이 ≤ 2 · 쉼 0 · 탄 자리가 있으면 발사(세 갈래는 살아 있는 자기 탄 0 일 때 −10 · 0 · +10 셋). */
internal fun TankEngine.fireEnemy(i: Int) {
    val t = tanks[i]
    val spec = t.kind.spec
    if (!t.alive || spec.maxShells <= 0) return
    if (t.cool > 0) t.cool -= 1
    if (!t.aiming) return
    val own = ownShells(i)
    val room = if (t.kind == TankKind.TRIPLE) own == 0 else own < spec.maxShells
    if (!(iabs(TankMath.diff(t.want, t.aim)) <= TankConst.aimTolerance && t.cool == 0 && room)) return
    val speed = shellSpeed(i)
    val aim = t.aim
    var any = false
    if (t.kind == TankKind.TRIPLE) {
        for (k in intArrayOf((aim + 256 - TankConst.tripleSpread) % 256, aim, (aim + TankConst.tripleSpread) % 256)) {
            if (spawnShell(i, k, speed, spec.bounces) != 0) any = true
        }
    } else {
        if (spawnShell(i, aim, speed, spec.bounces) != 0) any = true
    }
    t.aiming = false
    if (any) {
        t.cool = spec.cool
        events = events or TankEvents.enemyFire
    }
}
