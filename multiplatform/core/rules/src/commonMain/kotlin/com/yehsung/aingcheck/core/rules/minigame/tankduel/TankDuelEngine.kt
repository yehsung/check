// 원본: Sources/CheckCore/TankDuelEngine.swift @ games/tank-duel-3dev-1218(12-18 튕김 3 · 1초에 1발 · 가까운 탱크가 맞음)
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankFNV
import com.yehsung.aingcheck.core.rules.minigame.tank.TankFx
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMine
import com.yehsung.aingcheck.core.rules.minigame.tank.TankShell

/*
 * 아잉 탱크 1:1 — 두 사람 엔진(한 걸음 = 1/60초 · 되감기 1:1 에 얹는 꼴). Swift 는 값 타입 — Kotlin 은 [copy] 로 그 순간을 남긴다
 * (포탄 · 지뢰 · 탱크 · 칸 모두 깊은 복사). 처리 순서가 곧 결정성이다 — Swift 와 한 줄씩 같은 순서로 둔다.
 * 규칙 요약(Swift 머리말): 이동은 [TankDrive], 먼저 움직이는 자리를 틱마다 번갈아(짝수 틱 0 먼저). 포탑은 틱당 최대 turretStep.
 * 맞음: 상대 탄 · 내 탄 · 어느 지뢰든 맞은 쪽의 상대가 1점, 같은 틱에 둘 다 맞으면 점수 없이 다시. 포탄 하나가 두 탱크에 함께 닿으면
 * 가까운 탱크(같으면 쏜 사람 아닌 쪽). 점수 뒤 멈춤 45 → 판을 처음 모습으로 → 보여 주기 45 → 놀이. 본 시간이 끝나면 많은 쪽,
 * 같으면 연장(먼저 맞히면 이김), 연장도 0점이면 비김.
 */

/** 1:1 탱크 한 대. 지문 순서 = 선언 순서([TankDuelEngine.tankFieldNames]). */
class TankDuelTank(var x: Int, var y: Int, var aim: Int) {
    /** 포탑이 갈 쪽(입력). */
    var aimTarget: Int = aim
    var cool: Int = 0
    var fireBuffer: Int = 0
    /** 마지막으로 누른 이동 비트(차체 그림이 이 쪽을 본다). 0 = 처음. */
    var facing: Int = 0
    /** 이번 판에 맞았나(맞음 멈춤 동안 그림). */
    var hit: Boolean = false

    val values: List<Int> get() = listOf(x, y, aim, aimTarget, cool, fireBuffer, facing, if (hit) 1 else 0)

    fun deepCopy(): TankDuelTank {
        val t = TankDuelTank(x, y, aim)
        t.aimTarget = aimTarget; t.cool = cool; t.fireBuffer = fireBuffer; t.facing = facing; t.hit = hit
        return t
    }

    override fun equals(other: Any?): Boolean = other is TankDuelTank && other.values == values
    override fun hashCode(): Int = values.hashCode()
}

class TankDuelEngine private constructor(val seed: ULong, val rules: TankDuelRules, val mapIndex: Int) {
    var tickNo: Int = 0
    var phase: TankDuelPhase = TankDuelPhase.intro
    var intro: TankDuelIntro = TankDuelIntro.start
    var phaseLeft: Int = rules.startIntroTicks
    /** 지금 시간 칸(본 시간 · 연장)에서 흐른 놀이 틱. */
    var playTicks: Int = 0
    var overtime: Boolean = false
    var scores: IntArray = intArrayOf(0, 0)
    /** 판을 처음 모습으로 놓은 횟수(첫 판 1). */
    var round: Int = 0
    var cells: IntArray = IntArray(0)
    var tanks: MutableList<TankDuelTank> = mutableListOf()
    var shells: MutableList<TankShell> = mutableListOf()
    var mines: MutableList<TankMine> = mutableListOf()
    var nextShellId: Int = 1
    var nextMineId: Int = 1
    var lastPoint: TankDuelPoint? = null
    var result: TankDuelResult? = null

    /** 이 걸음의 사건 비트([TankDuelEvents]). */
    var events: Int = 0
    var fx: MutableList<TankFx> = mutableListOf()

    /** [mapIndex] 를 주면 씨앗 대신 그 지도(시험 · 시험판 고르기). */
    constructor(seed: ULong, rules: TankDuelRules = TankDuelRules.standard, mapIndex: Int? = null) : this(
        seed, rules, mapIndex?.let { minOf(maxOf(it, 0), TankDuelMaps.all.size - 1) } ?: TankDuelMaps.index(seed), Unit,
    )

    @Suppress("UNUSED_PARAMETER")
    private constructor(seed: ULong, rules: TankDuelRules, mapIndex: Int, marker: Unit) : this(seed, rules, mapIndex) {
        resetRound()
        events = 0
    }

    val map: TankDuelMap get() = TankDuelMaps.all[mapIndex]
    val isFinished: Boolean get() = phase == TankDuelPhase.finished
    /** 끝난 걸음(진행 중이면 null). */
    val endTick: Int? get() = result?.tick
    /** 지금 시간 칸의 길이(틱). */
    val periodTicks: Int get() = if (overtime) rules.overtimeTicks else rules.regulationTicks
    /** 지금 시간 칸에서 남은 놀이 틱. */
    val ticksLeft: Int get() = maxOf(0, periodTicks - playTicks)

    /** 그 순간의 깊은 사본(되감기 고리 · 그림). */
    fun copy(): TankDuelEngine {
        val e = TankDuelEngine(seed, rules, mapIndex)
        e.tickNo = tickNo; e.phase = phase; e.intro = intro; e.phaseLeft = phaseLeft; e.playTicks = playTicks; e.overtime = overtime
        e.scores = scores.copyOf(); e.round = round; e.cells = cells.copyOf()
        e.tanks = tanks.mapTo(mutableListOf()) { it.deepCopy() }
        e.shells = shells.mapTo(mutableListOf()) { it.deepCopy() }
        e.mines = mines.mapTo(mutableListOf()) { it.deepCopy() }
        e.nextShellId = nextShellId; e.nextMineId = nextMineId; e.lastPoint = lastPoint; e.result = result
        e.events = events; e.fx = fx.toMutableList()
        return e
    }

    // 한 걸음

    /** 한 걸음(1/60초). 끝난 판에서는 아무것도 안 바꾼다(사건도 비운다). */
    fun step(a: TankDuelInput, b: TankDuelInput) {
        events = 0
        fx = mutableListOf()
        if (phase == TankDuelPhase.finished) return
        tickNo += 1
        if (phase == TankDuelPhase.playing) {
            play(a, b)
            return
        }
        phaseLeft -= 1
        if (phaseLeft > 0) return
        if (phase == TankDuelPhase.intro) {
            phase = TankDuelPhase.playing
            phaseLeft = 0
            events = events or TankDuelEvents.playStart
        } else {
            afterPoint()
        }
    }

    /** 기권 — 상대가 이긴다. */
    fun resign(slot: Int) {
        if (phase == TankDuelPhase.finished || (slot != 0 && slot != 1)) return
        finish(1 - slot, TankDuelEnd.resign)
    }

    private fun play(a: TankDuelInput, b: TankDuelInput) {
        playTicks += 1
        val inputs = listOf(a, b)
        val hit = booleanArrayOf(false, false)
        val selfHit = booleanArrayOf(false, false)
        val selfMine = booleanArrayOf(false, false)
        // 1. 입력
        for (s in 0 until 2) {
            inputs[s].aim?.let { tanks[s].aimTarget = it }
            if (inputs[s].fire) tanks[s].fireBuffer = TankDuelConst.fireBuffer
        }
        // 2. 이동 — 먼저 움직이는 자리를 틱마다 번갈아(짝수 틱 0 먼저).
        val first = if (tickNo % 2 == 0) 0 else 1
        moveTank(first, inputs[first].move)
        moveTank(1 - first, inputs[1 - first].move)
        // 3. 포탑
        for (s in 0 until 2) {
            val d = maxOf(-rules.turretStep, minOf(rules.turretStep, TankMath.diff(tanks[s].aimTarget, tanks[s].aim)))
            tanks[s].aim = (tanks[s].aim + d + 256) % 256
        }
        // 4. 발사(자리 0 먼저)
        for (s in 0 until 2) fire(s)
        // 5. 지뢰 놓기(하나씩)
        for (s in 0 until 2) {
            if (inputs[s].mine && mines.none { !it.dead && it.owner == s }) {
                mines += TankMine(nextMineId, s, tanks[s].x, tanks[s].y, TankConst.mineFuse)
                nextMineId += 1
                events = events or TankDuelEvents.mineArmed
            }
        }
        // 6. 포탄 이동(id 순)
        for (s in shells.indices) {
            if (shells[s].dead) continue
            shells[s].age += 1
            if (shells[s].age > TankConst.shellLife) {
                shells[s].dead = true
                events = events or TankDuelEvents.shellFizzled
                fx += TankFx(TankFx.Kind.FIZZLE, shells[s].x, shells[s].y)
                continue
            }
            if (moveShell(s, true)) moveShell(s, false)
        }
        // 7. 부딪힘
        collide(hit, selfHit)
        // 8. 지뢰
        tickMines(hit, selfHit, selfMine)
        // 9. 지움
        shells.removeAll { it.dead }
        mines.removeAll { it.dead }
        // 10. 판정
        if (hit[0] || hit[1]) {
            scoreHit(hit, selfHit, selfMine)
        } else if (playTicks >= periodTicks) {
            endOfPeriod()
        }
    }

    private fun moveTank(s: Int, move: Int) {
        val o = tanks[1 - s]
        val field = TankDriveField(cells, o.x to o.y)
        val (px, py) = TankDrive.step(field, tanks[s].x, tanks[s].y, move, TankDuelConst.speed, TankDuelConst.diagonal)
        tanks[s].x = px
        tanks[s].y = py
        if (move and 15 != 0) tanks[s].facing = move and 15
    }

    private fun fire(s: Int) {
        if (tanks[s].cool > 0) tanks[s].cool -= 1
        if (tanks[s].fireBuffer <= 0) return
        val aligned = kotlin.math.abs(TankMath.diff(tanks[s].aimTarget, tanks[s].aim)) <= TankConst.aimTolerance
        if (tanks[s].cool == 0 && ownShells(s) < rules.maxShells && (aligned || tanks[s].fireBuffer == 1)) {
            when (spawnShell(s)) {
                0 -> events = events or TankDuelEvents.fizzle
                else -> {
                    tanks[s].cool = rules.fireCool
                    events = events or TankDuelEvents.fire(s)
                }
            }
            tanks[s].fireBuffer = 0
        } else {
            tanks[s].fireBuffer -= 1
        }
    }

    fun ownShells(s: Int): Int = shells.count { !it.dead && it.owner == s }

    /** 0 = 안 나감 · 1 = 깨지는 블록을 깨고 사라짐 · 2 = 나감. */
    private fun spawnShell(s: Int): Int {
        val t = tanks[s]
        val dx = TankMath.dirX(t.aim)
        val dy = TankMath.dirY(t.aim)
        val off = TankDuelConst.radius + TankConst.muzzleGap
        val sx = t.x + off * dx / TankConst.cell
        val sy = t.y + off * dy / TankConst.cell
        if (breakBlocks(sx, sy)) return 1
        if (TankDrive.boxHitsWall(cells, sx, sy, TankConst.shellHalf)) return 0
        shells += TankShell(
            nextShellId, s, sx, sy,
            TankDuelConst.shellSpeed * dx / TankConst.cell, TankDuelConst.shellSpeed * dy / TankConst.cell,
            rules.shellBounces, s, TankConst.shooterImmune,
        )
        nextShellId += 1
        return 2
    }

    /** 포탄 상자(반쪽 150)가 겹친 깨지는 블록을 모두 깬다. 하나라도 깼으면 true. */
    private fun breakBlocks(x: Int, y: Int): Boolean {
        val h = TankConst.shellHalf
        val x0 = maxOf(x - h, 0) / TankConst.cell
        val x1 = (minOf(x + h, TankConst.width) - 1) / TankConst.cell
        val y0 = maxOf(y - h, 0) / TankConst.cell
        val y1 = (minOf(y + h, TankConst.height) - 1) / TankConst.cell
        if (x0 > x1 || y0 > y1) return false
        var broke = false
        for (cy in y0..y1) {
            for (cx in x0..x1) {
                val c = cy * TankConst.cols + cx
                if (cells[c] == 4) {
                    cells[c] = 0
                    broke = true
                    fx += TankFx(TankFx.Kind.BLOCK_BREAK, TankConst.centerX(c), TankConst.centerY(c))
                }
            }
        }
        if (broke) events = events or TankDuelEvents.blockBroken
        return broke
    }

    /** 한 축 이동. false 면 포탄이 사라졌다. */
    private fun moveShell(s: Int, xAxis: Boolean): Boolean {
        val sh = shells[s]
        val v = if (xAxis) sh.vx else sh.vy
        if (v == 0) return true
        val nx = if (xAxis) sh.x + v else sh.x
        val ny = if (xAxis) sh.y else sh.y + v
        if (breakBlocks(nx, ny)) {
            sh.dead = true
            return false
        }
        if (TankDrive.boxHitsWall(cells, nx, ny, TankConst.shellHalf)) {
            if (sh.bounces < sh.maxBounces) {
                if (xAxis) sh.vx = -sh.vx else sh.vy = -sh.vy
                sh.bounces += 1
                events = events or TankDuelEvents.bounce
                fx += TankFx(TankFx.Kind.BOUNCE, sh.x, sh.y)
                return true
            }
            sh.dead = true
            events = events or TankDuelEvents.shellFizzled
            fx += TankFx(TankFx.Kind.FIZZLE, sh.x, sh.y)
            return false
        }
        if (xAxis) sh.x = nx else sh.y = ny
        return true
    }

    private fun collide(hit: BooleanArray, selfHit: BooleanArray) {
        // ① 포탄끼리(id 작은 쌍부터, 주인이 다른 쌍만)
        val pairR2 = TankConst.shellPair * TankConst.shellPair
        for (a in shells.indices) {
            if (shells[a].dead) continue
            for (b in shells.indices) {
                if (b <= a || shells[b].dead || shells[b].owner == shells[a].owner) continue
                val dx = shells[a].x - shells[b].x
                val dy = shells[a].y - shells[b].y
                if (dx * dx + dy * dy <= pairR2) {
                    shells[a].dead = true
                    shells[b].dead = true
                    events = events or TankDuelEvents.shellsCollide
                    break
                }
            }
        }
        // ② 포탄–지뢰
        val reach = TankConst.mineHalf + TankConst.shellHalf
        for (s in shells.indices) {
            if (shells[s].dead) continue
            for (m in mines.indices) {
                if (mines[m].dead) continue
                if (kotlin.math.abs(shells[s].x - mines[m].x) < reach && kotlin.math.abs(shells[s].y - mines[m].y) < reach) {
                    mines[m].flagged = true
                    shells[s].dead = true
                    break
                }
            }
        }
        // ③ 포탄–탱크(포탄 하나는 한 탱크만). 두 탱크에 함께 닿으면 가까운 탱크 — 거리가 같으면 쏜 사람이 아닌 쪽.
        val r2 = TankDuelConst.hitReach * TankDuelConst.hitReach
        for (s in shells.indices) {
            val sh = shells[s]
            if (sh.dead) continue
            var target = -1
            var best = 0
            for (slot in 0 until 2) {
                if (sh.immuneTank == slot && sh.immuneLeft > 0) continue
                val dx = sh.x - tanks[slot].x
                val dy = sh.y - tanks[slot].y
                val d2 = dx * dx + dy * dy
                if (d2 > r2) continue
                if (target < 0 || d2 < best || (d2 == best && slot != sh.owner)) {
                    target = slot
                    best = d2
                }
            }
            if (target < 0) continue
            sh.dead = true
            hit[target] = true
            if (sh.owner == target) selfHit[target] = true
        }
        for (sh in shells) if (!sh.dead && sh.immuneLeft > 0) sh.immuneLeft -= 1
    }

    private fun tickMines(hit: BooleanArray, selfHit: BooleanArray, selfMine: BooleanArray) {
        for (m in mines) if (!m.dead) m.fuse -= 1
        val boom = mines.indices.filter { !mines[it].dead && (mines[it].fuse <= 0 || mines[it].flagged) }
        val r2 = TankConst.mineReach * TankConst.mineReach
        for (m in boom) {
            mines[m].dead = true
            val mx = mines[m].x
            val my = mines[m].y
            events = events or TankDuelEvents.mineBoom
            fx += TankFx(TankFx.Kind.BOOM, mx, my)
            for (slot in 0 until 2) {
                val dx = tanks[slot].x - mx
                val dy = tanks[slot].y - my
                if (dx * dx + dy * dy <= r2) {
                    hit[slot] = true
                    if (mines[m].owner == slot) {
                        selfHit[slot] = true
                        selfMine[slot] = true
                    }
                }
            }
            for (sh in shells) {
                if (sh.dead) continue
                val dx = sh.x - mx
                val dy = sh.y - my
                if (dx * dx + dy * dy <= r2) sh.dead = true
            }
            for (o in mines.indices) {
                if (mines[o].dead || o in boom) continue
                val dx = mines[o].x - mx
                val dy = mines[o].y - my
                if (dx * dx + dy * dy <= r2) mines[o].flagged = true
            }
            val cx = mx / TankConst.cell
            val cy = my / TankConst.cell
            for (yy in (cy - 1)..(cy + 1)) {
                if (yy < 0 || yy >= TankConst.rows) continue
                for (xx in (cx - 1)..(cx + 1)) {
                    if (xx < 0 || xx >= TankConst.cols) continue
                    val c = yy * TankConst.cols + xx
                    if (cells[c] == 4) {
                        cells[c] = 0
                        events = events or TankDuelEvents.blockBroken
                        fx += TankFx(TankFx.Kind.BLOCK_BREAK, TankConst.centerX(c), TankConst.centerY(c))
                    }
                }
            }
        }
    }

    // 점수 · 시간

    private fun scoreHit(hit: BooleanArray, selfHit: BooleanArray, selfMine: BooleanArray) {
        for (s in 0 until 2) {
            if (!hit[s]) continue
            tanks[s].hit = true
            events = events or TankDuelEvents.hit(s)
            fx += TankFx(TankFx.Kind.ME_HIT, tanks[s].x, tanks[s].y)
        }
        if (hit[0] && hit[1]) {
            lastPoint = TankDuelPoint(null, hit.toList(), selfHit.toList(), selfMine.toList())
            events = events or TankDuelEvents.trade
            enterPoint()
            return
        }
        val scorer = if (hit[0]) 1 else 0
        scores[scorer] += 1
        lastPoint = TankDuelPoint(scorer, hit.toList(), selfHit.toList(), selfMine.toList())
        events = events or TankDuelEvents.point
        if (overtime) {
            finish(scorer, TankDuelEnd.golden)
        } else if (scores[scorer] >= rules.targetScore) {
            finish(scorer, TankDuelEnd.target)
        } else {
            enterPoint()
        }
    }

    private fun enterPoint() {
        phase = TankDuelPhase.point
        phaseLeft = rules.pointTicks
    }

    /** 맞음 멈춤이 끝남 — 시간이 다 됐으면 시간 판정, 아니면 판을 다시 놓는다. */
    private fun afterPoint() {
        if (playTicks >= periodTicks) {
            endOfPeriod()
            return
        }
        resetRound()
        phase = TankDuelPhase.intro
        intro = TankDuelIntro.respawn
        phaseLeft = rules.respawnTicks
    }

    private fun endOfPeriod() {
        if (overtime) {
            finish(null, TankDuelEnd.draw)
        } else if (scores[0] != scores[1]) {
            finish(if (scores[0] > scores[1]) 0 else 1, TankDuelEnd.time)
        } else {
            overtime = true
            playTicks = 0
            resetRound()
            phase = TankDuelPhase.intro
            intro = TankDuelIntro.overtime
            phaseLeft = rules.overtimeIntroTicks
            events = events or TankDuelEvents.overtime
        }
    }

    private fun finish(winner: Int?, end: TankDuelEnd) {
        phase = TankDuelPhase.finished
        phaseLeft = 0
        result = TankDuelResult(winner, end, scores.toList(), tickNo)
        events = events or TankDuelEvents.finished
    }

    /** 판 전체(블록 포함)를 처음 모습으로. 포탄 · 지뢰 · 번호를 비우고 두 탱크를 시작 칸에 놓는다(포탑은 판 가운데 쪽). */
    private fun resetRound() {
        val layout = map.parse() ?: error("1:1 지도 $mapIndex 를 못 읽었다")
        cells = layout.first
        shells = mutableListOf()
        mines = mutableListOf()
        nextShellId = 1
        nextMineId = 1
        tanks = layout.second.mapTo(mutableListOf()) { c ->
            val x = TankConst.centerX(c)
            val y = TankConst.centerY(c)
            TankDuelTank(x, y, TankMath.index(TankConst.width / 2 - x, TankConst.height / 2 - y, 0))
        }
        round += 1
        events = events or TankDuelEvents.roundStart
    }

    // 지문

    /** 지문에 먹이는 값 전부(순서가 곧 계약 — Swift `fingerprintValues` 와 같은 순서). */
    fun fingerprintValues(): List<Long> {
        val v = ArrayList<Long>()
        val r = result
        v += listOf(
            seed.toLong(), mapIndex.toLong(), tickNo.toLong(), phase.rawValue.toLong(), intro.rawValue.toLong(), phaseLeft.toLong(),
            playTicks.toLong(), if (overtime) 1L else 0L, scores[0].toLong(), scores[1].toLong(), round.toLong(), nextShellId.toLong(),
            nextMineId.toLong(), (if (r == null) -1 else (r.winner ?: 2)).toLong(), (r?.end?.rawValue ?: 0).toLong(),
        )
        rules.values.forEach { v += it.toLong() }
        cells.forEach { v += it.toLong() }
        for (t in tanks) t.values.forEach { v += it.toLong() }
        v += shells.size.toLong()
        for (s in shells) s.values.forEach { v += it.toLong() }
        v += mines.size.toLong()
        for (m in mines) m.values.forEach { v += it.toLong() }
        return v
    }

    val fingerprint: ULong
        get() {
            val h = TankFNV()
            for (x in fingerprintValues()) h.add(x)
            return h.value
        }

    override fun equals(other: Any?): Boolean =
        other is TankDuelEngine && other.fingerprintValues() == fingerprintValues() && other.lastPoint == lastPoint

    override fun hashCode(): Int = fingerprintValues().hashCode()

    companion object {
        val headerFieldNames = listOf(
            "seed", "mapIndex", "tick", "phase", "intro", "phaseLeft", "playTicks", "overtime",
            "score0", "score1", "round", "nextShellId", "nextMineId", "winner", "end",
        )
        val ruleFieldNames = listOf(
            "targetScore", "regulationTicks", "overtimeTicks", "startIntroTicks", "pointTicks",
            "respawnTicks", "overtimeIntroTicks", "turretStep", "shellBounces", "fireCool", "maxShells",
        )
        val tankFieldNames = listOf("x", "y", "aim", "aimTarget", "cool", "fireBuffer", "facing", "hit")
    }
}
