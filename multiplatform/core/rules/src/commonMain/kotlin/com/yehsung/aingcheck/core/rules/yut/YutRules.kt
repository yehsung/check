// 원본: Sources/CheckCore/YutRules.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 규칙(내부 이름 yut) — 말판 · 윷 · 말 움직이기 · 업기 · 잡기 · 지름길 · 빽도 · 참먹이.
// 정본은 설계서 YUT/SPEC.md §2(Y-01 ~ Y-16). 서버 판 파일(yut__dest · yut__legal · yut__apply)과 **같은 표**를 옮겼다 — 기기마다 갈리면
// YutRulesTableTest 의 전수 표(맥 V03xxYutRulesTests · 서버 하네스 t_dest.sql 과 같은 값)가 빨갛게 된다.
//
// 말판 자리 번호(29칸, Y-01). 출발 · 도착점 참먹이는 오른쪽 아래 모서리 = 0.
//   바깥 둘레(시계 반대 방향): 0 → 1 2 3 4 → 5(오른쪽 위 모서리) → 6 7 8 9 → 10(왼쪽 위) → 11 12 13 14 → 15(왼쪽 아래) → 16 17 18 19 → 0
//   첫 대각(5 → 15): 20 21 → 22(방, 한가운데) → 23 24 → 15
//   둘째 대각(10 → 0): 25 26 → 22 → 27 28 → 0
// 말판 밖: 대기(-1) · 남(99).
// 방 · 연습판은 1:1 만(대표 #d_Z2rb2dQABrTX "1대1만") — 규칙 엔진(YutSetup)은 맥과 같은 일반형 그대로다.
package com.yehsung.aingcheck.core.rules.yut

/** 윷 한 번 던진 결과(Y-02). [rawValue] = 움직이는 칸 수(빽도 −1). */
enum class YutThrow(val rawValue: Int) {
    backDo(-1), do_(1), gae(2), geol(3), yut(4), mo(5);

    /** 윷 · 모는 한 번 더 던진다(Y-03). */
    val throwsAgain: Boolean get() = this == yut || this == mo

    /** 열여섯 가지 같은 확률 가운데 이 결과가 나오는 가짓수(Y-02). 빽도 1 · 도 3 · 개 6 · 걸 4 · 윷 1 · 모 1 = 16. 서버 yut__roll() 과 같은 표. */
    val ways: Int
        get() = when (this) {
            backDo -> 1
            do_ -> 3
            gae -> 6
            geol -> 4
            yut -> 1
            mo -> 1
        }

    val probability: Double get() = ways / 16.0

    /** 네 가락이 어떻게 떨어졌나(화면 그림용) — 배(평평한 쪽, true) 넷. 빽도는 표시 가락(0번)만 배. */
    val sticksFlat: List<Boolean>
        get() = when (this) {
            backDo -> listOf(true, false, false, false)
            do_ -> listOf(false, true, false, false)
            gae -> listOf(true, true, false, false)
            geol -> listOf(true, true, true, false)
            yut -> listOf(true, true, true, true)
            mo -> listOf(false, false, false, false)
        }

    /** 화면 이름(코어 문구 한 곳). */
    val label: String
        get() = when (this) {
            backDo -> "빽도"
            do_ -> "도"
            gae -> "개"
            geol -> "걸"
            yut -> "윷"
            mo -> "모"
        }

    companion object {
        fun of(rawValue: Int): YutThrow? = entries.firstOrNull { it.rawValue == rawValue }

        /** 0..<16 의 수 하나를 결과로 옮긴다(서버 yut__roll 과 같은 순서: 0 빽도 · 1–3 도 · 4–9 개 · 10–13 걸 · 14 윷 · 15 모). */
        fun fromRoll(r: Int): YutThrow = when (((r % 16) + 16) % 16) {
            0 -> backDo
            in 1..3 -> do_
            in 4..9 -> gae
            in 10..13 -> geol
            14 -> yut
            else -> mo
        }
    }
}

/** 자리와 그 자리의 prev(갈림 · 합침 자리만 뜻이 있다). */
data class YutStep(val pos: Int, val prev: Int)

/** 말판 자리 상수 · 길(Y-01 · Y-06 · Y-07 · Y-08). */
object YutBoard {
    const val home = -1
    const val out = 99
    /** 참먹이(출발 · 도착점). */
    const val start = 0
    const val cornerRight = 5
    const val cornerTop = 10
    const val cornerLeft = 15
    const val center = 22
    const val stationCount = 29

    /** 갈림 · 합침 자리 — 직전 자리(prev)를 기억해야 빽도 길이 정해진다(0 · 15 · 22). */
    val mergePoints: Set<Int> = setOf(0, 15, 22)

    fun isOnBoard(pos: Int): Boolean = pos in 0 until stationCount

    /** 움직임을 **시작한 자리**에서 첫 걸음(Y-06 지름길 · Y-08 참먹이). 대기 말은 1 로 들어온다. */
    internal fun firstStep(from: Int): Int = when (from) {
        home -> 1
        start -> out
        cornerRight -> 20
        cornerTop -> 25
        center -> 27
        else -> nextStep(from, cameFrom = null)
    }

    /** 지나가는 걸음 — 모서리 · 방에서 꺾지 않고 곧게 간다. 방(22)을 지날 때만 어느 대각에서 왔는지 본다. */
    internal fun nextStep(from: Int, cameFrom: Int?): Int = when (from) {
        in 1..18 -> from + 1
        19 -> start
        start -> out
        20 -> 21
        21 -> center
        center -> if (cameFrom == 26) 27 else 23
        23 -> 24
        24 -> cornerLeft
        25 -> 26
        26 -> center
        27 -> 28
        28 -> start
        else -> out
    }

    /** 빽도 한 칸(Y-07). 1 에서 물러나면 참먹이(0)에 선다(다음 앞 걸음이면 난다). */
    fun backStep(from: Int, prev: Int): YutStep = when {
        from == 1 -> YutStep(start, 19)
        from in 2..14 && from != cornerRight && from != cornerTop -> YutStep(from - 1, -1)
        from == cornerRight -> YutStep(4, -1)
        from == cornerTop -> YutStep(9, -1)
        from == cornerLeft -> if (prev == 24) YutStep(24, -1) else YutStep(14, -1)
        from == 16 -> YutStep(cornerLeft, 14)
        from in 17..19 -> YutStep(from - 1, -1)
        from == start -> if (prev == 28) YutStep(28, -1) else YutStep(19, -1)
        from == 20 -> YutStep(cornerRight, -1)
        from == 21 -> YutStep(20, -1)
        from == center -> if (prev == 26) YutStep(26, -1) else YutStep(21, -1)
        from == 23 -> YutStep(center, 21)
        from == 24 -> YutStep(23, -1)
        from == 25 -> YutStep(cornerTop, -1)
        from == 26 -> YutStep(25, -1)
        from == 27 -> YutStep(center, 26)
        from == 28 -> YutStep(27, -1)
        else -> YutStep(from, prev)
    }

    /** 한 결과로 갈 자리(Y-05 ~ Y-08). 대기 말 빽도 · 남은 말은 null(못 움직임). prev 는 도착 자리가 갈림 · 합침 자리일 때만 뜻이 있다(그 밖은 −1). */
    fun destination(from: Int, prev: Int, t: YutThrow): YutStep? {
        if (from == out) return null
        if (t == YutThrow.backDo) {
            if (!isOnBoard(from)) return null
            return backStep(from, prev)
        }
        var cur = from
        var came: Int? = null
        for (i in 0 until t.rawValue) {
            val next = if (i == 0) firstStep(cur) else nextStep(cur, came)
            if (next == out) return YutStep(out, -1)
            came = cur
            cur = next
        }
        return YutStep(cur, if (cur in mergePoints) (came ?: -1) else -1)
    }

    /** 한 결과로 **지나는 자리들**(도착 포함 · 나가면 마지막이 [out]) — 화면의 점선 길 · 칸마다 폴짝(새 디자인 #d_GyLV4nDDYMBE ④).
     *  [destination] 과 같은 걸음이다(마지막 값이 늘 그 도착 자리). 못 움직이면 빈 줄. 아이폰 · 맥 `YutBoard.path` 와 같다. */
    fun path(from: Int, prev: Int, t: YutThrow): List<Int> {
        if (from == out) return emptyList()
        if (t == YutThrow.backDo) {
            if (!isOnBoard(from)) return emptyList()
            return listOf(backStep(from, prev).pos)
        }
        val steps = ArrayList<Int>()
        var cur = from
        var came: Int? = null
        for (i in 0 until t.rawValue) {
            val next = if (i == 0) firstStep(cur) else nextStep(cur, came)
            steps.add(next)
            if (next == out) break
            came = cur
            cur = next
        }
        return steps
    }

    /** 한 걸음씩 멈춰 가며(모든 모서리에서 꺾는) 남는 데까지 걸음 수 — 봇 평가 · 진행 표시용. 대기 12 · 남 0. */
    fun stepsToOut(pos: Int): Int = when (pos) {
        out -> 0
        home -> 12
        start -> 1
        in 1..4 -> 12 - pos
        cornerRight -> 7
        in 6..9 -> 17 - pos
        cornerTop -> 7
        in 11..14 -> 21 - pos
        cornerLeft -> 6
        in 16..19 -> 21 - pos
        20 -> 6
        21 -> 5
        center -> 4
        23 -> 8
        24 -> 7
        25 -> 6
        26 -> 5
        27 -> 3
        28 -> 2
        else -> 12
    }

    /** 화면 자리(0…1 정사각 안). 오른쪽 아래가 참먹이, 위가 y 0. */
    fun point(pos: Int): Pair<Double, Double> {
        val lo = 0.0
        val hi = 1.0
        fun lerp(a: Double, b: Double, t: Double) = a + (b - a) * t
        return when (pos) {
            start -> hi to hi
            in 1..4 -> hi to lerp(hi, lo, pos / 5.0)
            cornerRight -> hi to lo
            in 6..9 -> lerp(hi, lo, (pos - 5) / 5.0) to lo
            cornerTop -> lo to lo
            in 11..14 -> lo to lerp(lo, hi, (pos - 10) / 5.0)
            cornerLeft -> lo to hi
            in 16..19 -> lerp(lo, hi, (pos - 15) / 5.0) to hi
            20 -> lerp(hi, 0.5, 1.0 / 3) to lerp(lo, 0.5, 1.0 / 3)
            21 -> lerp(hi, 0.5, 2.0 / 3) to lerp(lo, 0.5, 2.0 / 3)
            center -> 0.5 to 0.5
            23 -> lerp(0.5, lo, 1.0 / 3) to lerp(0.5, hi, 1.0 / 3)
            24 -> lerp(0.5, lo, 2.0 / 3) to lerp(0.5, hi, 2.0 / 3)
            25 -> lerp(lo, 0.5, 1.0 / 3) to lerp(lo, 0.5, 1.0 / 3)
            26 -> lerp(lo, 0.5, 2.0 / 3) to lerp(lo, 0.5, 2.0 / 3)
            27 -> lerp(0.5, hi, 1.0 / 3) to lerp(0.5, hi, 1.0 / 3)
            28 -> lerp(0.5, hi, 2.0 / 3) to lerp(0.5, hi, 2.0 / 3)
            else -> hi to hi
        }
    }

    /** 큰 자리(모서리 · 방) — 화면에서 크게 그린다. */
    fun isBigStation(pos: Int): Boolean = pos == start || pos == cornerRight || pos == cornerTop || pos == cornerLeft || pos == center
}

/** 말 하나(Y-09). pos: 대기 −1 · 말판 0…28 · 남 99. prev: 갈림 · 합침 자리(0 · 15 · 22)에서만 뜻이 있다. */
data class YutPiece(val pos: Int = YutBoard.home, val prev: Int = -1) {
    val isHome: Boolean get() = pos == YutBoard.home
    val isOut: Boolean get() = pos == YutBoard.out
    val isOnBoard: Boolean get() = YutBoard.isOnBoard(pos)
}

/** 한 판의 꾸밈(Y-12). 사람 수 2…4 · 4명이면 두 편(0·2 대 1·3)이 기본. 말 수는 편마다 4(Y-11). */
class YutSetup(players: Int, teams: Boolean? = null, piecesPerSide: Int = YutRules.piecesPerSide) {
    val players: Int = players.coerceIn(2, 4)
    val teams: Boolean = if (this.players == 4) (teams ?: true) else false
    val piecesPerSide: Int = piecesPerSide.coerceIn(1, 4)

    val sides: Int get() = if (teams) 2 else players
    fun side(ofSeat: Int): Int = if (teams) ofSeat % 2 else ofSeat
    fun seats(ofSide: Int): List<Int> = (0 until players).filter { side(it) == ofSide }

    override fun equals(other: Any?): Boolean =
        other is YutSetup && other.players == players && other.teams == teams && other.piecesPerSide == piecesPerSide

    override fun hashCode(): Int = (players * 31 + teams.hashCode()) * 31 + piecesPerSide
    override fun toString(): String = "YutSetup(players=$players, teams=$teams, piecesPerSide=$piecesPerSide)"
}

/** 차례 안의 단계(Y-04). 던질 것이 남으면 throwing, 다 던졌고 쓸 결과가 있으면 moving, 판이 끝나면 finished. */
enum class YutPhase(val rawValue: String) { throwing("throw"), moving("move"), finished("finished") }

data class YutCapturedPiece(val side: Int, val piece: Int)

/** 고를 수 있는 움직임 하나 — 결과 하나를 말 하나(업힌 말이면 그 묶음)에 쓴다. */
data class YutMove(
    /** 쓸 결과. */
    val result: YutThrow,
    /** 움직일 말(편 안 번호). 업힌 묶음이면 그 묶음의 가장 작은 번호, 대기 말이면 대기 말 가운데 가장 작은 번호. */
    val piece: Int,
    /** 갈 자리(남이면 99). */
    val to: Int,
    /** 도착 자리의 prev(갈림 · 합침 자리만). */
    val toPrev: Int,
    /** 같이 움직이는 말(업힌 묶음 — 편 안 번호, 오름차순). */
    val group: List<Int>,
    /** 이 움직임으로 잡히는 말들. */
    val captures: List<YutCapturedPiece>,
    /** 이 움직임으로 새로 업히는 우리 편 말(편 안 번호). */
    val stacksWith: List<Int>,
) {
    val exits: Boolean get() = to == YutBoard.out
}

/** 움직임 한 번의 결과(화면 움직임 · 알림용). */
data class YutMoveOutcome(val move: YutMove, val side: Int, val from: Int, val bonusThrow: Boolean, val won: Boolean)

/** 한 판 상태(Y-04 ~ Y-13). 혼자 연습판은 이 값을 그대로 굴리고, 온라인 판은 서버 state 를 이 모양으로 옮겨 그린다. 값 타입 — 바꾸면 새 값을 돌려준다. */
data class YutGameState(
    val setup: YutSetup,
    /** [편][말]. */
    val pieces: List<List<YutPiece>>,
    val turnSeat: Int,
    val phase: YutPhase,
    /** 아직 안 쓴 결과(던진 순서). */
    val pending: List<YutThrow>,
    /** 지금 차례에 남은 던지기 수. */
    val throwsLeft: Int,
    val winnerSide: Int?,
    /** 차례가 넘어간 횟수(0 부터). */
    val turnIndex: Int,
    /** 마지막에 던진 결과(화면용). */
    val lastThrow: YutThrow?,
) {
    companion object {
        fun initial(setup: YutSetup, firstSeat: Int = 0): YutGameState = YutGameState(
            setup = setup,
            pieces = List(setup.sides) { List(setup.piecesPerSide) { YutPiece() } },
            turnSeat = firstSeat.coerceIn(0, setup.players - 1),
            phase = YutPhase.throwing,
            pending = emptyList(),
            throwsLeft = 1,
            winnerSide = null,
            turnIndex = 0,
            lastThrow = null,
        )

        /** 결과 하나로 편이 할 수 있는 움직임. 대기 말은 하나만(가장 작은 번호), 업힌 묶음은 하나로 센다. */
        fun moves(t: YutThrow, side: Int, pieces: List<List<YutPiece>>): List<YutMove> {
            val moves = ArrayList<YutMove>()
            val doneGroups = HashSet<Int>()
            val mine = pieces[side]
            for (idx in mine.indices) {
                val p = mine[idx]
                if (p.isOut) continue
                if (p.isHome) {
                    if (t == YutThrow.backDo || YutBoard.home in doneGroups) continue
                    doneGroups += YutBoard.home
                } else {
                    if (p.pos in doneGroups) continue
                    doneGroups += p.pos
                }
                val dest = YutBoard.destination(p.pos, p.prev, t) ?: continue
                val group = if (p.isHome) listOf(idx) else mine.indices.filter { mine[it].pos == p.pos }
                val captures = ArrayList<YutCapturedPiece>()
                val stacks = ArrayList<Int>()
                if (YutBoard.isOnBoard(dest.pos)) {
                    for (other in pieces.indices) {
                        for (j in pieces[other].indices) {
                            if (pieces[other][j].pos != dest.pos) continue
                            if (other == side) {
                                if (j !in group) stacks += j
                            } else {
                                captures += YutCapturedPiece(other, j)
                            }
                        }
                    }
                }
                moves += YutMove(
                    result = t, piece = group.minOrNull() ?: idx, to = dest.pos, toPrev = dest.prev,
                    group = group.sorted(), captures = captures, stacksWith = stacks.sorted(),
                )
            }
            return moves
        }
    }

    val turnSide: Int get() = setup.side(turnSeat)

    fun outCount(side: Int): Int = pieces[side].count { it.isOut }

    fun homeCount(side: Int): Int = pieces[side].count { it.isHome }

    /** 편의 진행(0…1) — 결과 화면 · 봇용. 남은 걸음의 합으로 잰다. */
    fun progress(side: Int): Double {
        val total = (pieces[side].size * YutBoard.stepsToOut(YutBoard.home)).toDouble()
        val left = pieces[side].sumOf { YutBoard.stepsToOut(it.pos) }.toDouble()
        return if (total == 0.0) 1.0 else 1 - left / total
    }

    /** 자리 위의 말 묶음(편, 말 번호들). */
    fun occupants(pos: Int): List<Pair<Int, List<Int>>> {
        if (!YutBoard.isOnBoard(pos)) return emptyList()
        val result = ArrayList<Pair<Int, List<Int>>>()
        for (side in pieces.indices) {
            val here = pieces[side].indices.filter { pieces[side][it].pos == pos }
            if (here.isNotEmpty()) result += side to here
        }
        return result
    }

    /** 지금 차례 편이 고를 수 있는 움직임(Y-04). 같은 결과 값은 한 번만 본다(어느 칸의 같은 값이든 같다). */
    fun legalMoves(): List<YutMove> {
        if (phase != YutPhase.moving || winnerSide != null) return emptyList()
        val seen = HashSet<YutThrow>()
        val moves = ArrayList<YutMove>()
        for (t in pending) if (seen.add(t)) moves += moves(t, turnSide, pieces)
        return moves
    }

    /** 던진 결과를 넣는다(Y-03 · Y-04). 던질 수 없는 단계면 null. */
    fun applyThrow(t: YutThrow): YutGameState? {
        if (phase != YutPhase.throwing || throwsLeft <= 0 || winnerSide != null) return null
        val left = throwsLeft - 1 + if (t.throwsAgain) 1 else 0
        return copy(throwsLeft = left, lastThrow = t, pending = pending + t).settledAfterAction()
    }

    /** 움직임 하나를 쓴다(Y-05 ~ Y-11). 규칙에 없는 움직임이면 null. */
    fun applyMove(result: YutThrow, piece: Int): Pair<YutGameState, YutMoveOutcome>? {
        if (phase != YutPhase.moving || winnerSide != null) return null
        val k = pending.indexOf(result)
        if (k < 0) return null
        val side = turnSide
        if (piece !in pieces[side].indices) return null
        val candidates = moves(result, side, pieces)
        val move = candidates.firstOrNull { piece in it.group || it.piece == piece }
            ?: candidates.firstOrNull { pieces[side][piece].isHome && pieces[side][it.piece].isHome }
            ?: return null
        val from = pieces[side][move.piece].pos
        val nextPending = pending.toMutableList().also { it.removeAt(k) }
        val grid = pieces.map { it.toMutableList() }
        for (j in move.group) grid[side][j] = YutPiece(move.to, move.toPrev)
        for (c in move.captures) grid[c.side][c.piece] = YutPiece()
        val bonus = move.captures.isNotEmpty()
        var next = copy(pieces = grid.map { it.toList() }, pending = nextPending, throwsLeft = throwsLeft + if (bonus) 1 else 0)
        var won = false
        if (next.pieces[side].all { it.isOut }) {
            next = next.copy(winnerSide = side, phase = YutPhase.finished, pending = emptyList(), throwsLeft = 0)
            won = true
        } else {
            next = next.settledAfterAction()
        }
        return next to YutMoveOutcome(move, side, from, bonus, won)
    }

    /**
     * 던지기 · 움직이기 뒤 단계를 맞춘다: 던질 것이 남으면 throwing, 쓸 결과가 있으면 moving, 쓸 수 없는 결과는 버리고
     * 아무것도 안 남으면 다음 차례(Y-04).
     */
    fun settledAfterAction(): YutGameState {
        if (winnerSide != null) return copy(phase = YutPhase.finished)
        if (throwsLeft > 0) return copy(phase = YutPhase.throwing)
        val side = turnSide
        val usable = pending.filter { moves(it, side, pieces).isNotEmpty() }
        return if (usable.isEmpty()) copy(pending = usable).passedTurn() else copy(pending = usable, phase = YutPhase.moving)
    }

    /** 다음 자리로 차례를 넘긴다. */
    fun passedTurn(): YutGameState = copy(
        turnSeat = (turnSeat + 1) % setup.players, turnIndex = turnIndex + 1, pending = emptyList(), throwsLeft = 1, phase = YutPhase.throwing,
    )
}

/** 규칙 상수(서버 yut_* 상수와 같다). */
object YutRules {
    /** 편마다 말 수(Y-11). */
    const val piecesPerSide = 4
    const val minPlayers = 2
    const val maxPlayers = 4
    /** 한 결정(던지기 · 고르기) 시간(서버 yut_decision_ms 와 같다). */
    const val decisionSeconds: Double = 15.0
    /** 연달아 이만큼 시간이 지나면 자리 비움(서버 yut_away_after_timeouts). */
    const val awayAfterTimeouts = 3
}
