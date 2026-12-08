// 원본: Sources/CheckCore/TankRules.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 정수 엔진(맥 · 아이폰 Swift CheckCore 와 비트까지 같은 판). 정본: `.claude/minigames-1206/tank/v2/SPEC-v0.2-DELTA.md`(이름) >
 * `tank/SPEC-v0.1.md` §3 규칙 · §4 적 · §5 판 · §8 점수 · §9 엔진 산수. 이 파일은 한 틱(§9.5)과 단계 흐름(§3.1) · 점수(§8.1) · 지문(§9.7)이다.
 * 적 생각 · 길찾기 · 시선 · 튕김 계산은 TankAI.kt, 각도 표 · 난수 · FNV 는 TankMath.kt, 지도는 TankStages.kt, 화면 쪽은 TankGame.kt.
 *
 * 세 기기 같음의 뿌리(Swift 머리말 그대로):
 * · 1칸 = 1024u, 판 13 × 11칸, 1틱 = 1/60초. 실수 · 각도 함수 · 제곱근 · 벽시계 없음.
 * · 나눗셈은 `/`(0 쪽 버림)만. 거리는 제곱끼리 비교. 처리 순서(§9.5 의 1~14)가 곧 결정성이다 — 바꾸면 골든이 바로 갈린다.
 * · 엔진은 '나'를 슬롯 0 으로만 안다.
 * Swift 는 값 타입이라 `let t = tanks[i]` 가 그 순간의 사본이다. Kotlin 은 참조라 읽은 뒤 같은 칸을 고치는 곳(돌진 · 걷기 · 회전 · 발사)은
 * Swift 와 같은 순서로 읽고 쓴다(사본이 필요한 자리는 없다 — 한 번 읽은 값을 고친 뒤 다시 읽지 않는다). 엔진 사본은 [TankEngine.copy].
 */

/** 수치(설계서 §3 · §4 표). 바꾸면 골든 `tank/rules.json` 이 갈린다. */
object TankConst {
    const val cell: Int = 1024
    const val cols: Int = 13
    const val rows: Int = 11
    const val cellCount: Int = cols * rows
    const val width: Int = cols * cell
    const val height: Int = rows * cell
    const val ticksPerSecond: Int = 60

    // 단계(틱)
    const val introTicks: Int = 90
    const val clearTicks: Int = 60
    const val hitTicks: Int = 75
    const val allClearTicks: Int = 90
    const val overTicks: Int = 60

    // 판 시간 상한 3분 · 경고 2분 30초(초 × 틱 — 리터럴로 쓰지 않는다).
    const val timeLimit: Int = 180 * ticksPerSecond
    const val timeWarnFrom: Int = 150 * ticksPerSecond
    const val lives: Int = 3
    const val lastStage: Int = 20

    // 나
    const val meRadius: Int = 360
    const val meSpeed: Int = 41
    const val meDiagonal: Int = 29
    const val meSlow: Int = 20
    const val meSlowDiagonal: Int = 14
    const val meShellSpeed: Int = 85
    const val meMaxShells: Int = 4
    const val meCool: Int = 12
    const val meBounces: Int = 1
    const val fireBuffer: Int = 6
    const val assistOffset: Int = 300
    const val assistStep: Int = 20

    // 포탄
    const val shellHalf: Int = 150

    /** 나가는 자리 = 탱크 가운데 + 방향 × (탱크 반지름 + 이 값) — 150(포탄) + 40(틈). */
    const val muzzleGap: Int = 190
    const val shooterImmune: Int = 6
    const val reflectImmune: Int = 10
    const val shellLife: Int = 600
    const val shellPair: Int = 300
    const val aimTolerance: Int = 2
    const val tripleSpread: Int = 10
    const val shieldFront: Int = 32

    // 지뢰
    const val mineFuse: Int = 240
    const val mineHalf: Int = 300
    const val mineReach: Int = 1_434

    /** 마지막 1초(그림 — 빨리 깜빡). */
    const val mineLastSecond: Int = 60

    // 적 특수
    const val stickyEvery: Int = 240
    const val stickyLife: Int = 600
    const val stickyMax: Int = 4
    const val buildEvery: Int = 300
    const val buildTicks: Int = 20
    const val buildMax: Int = 6
    const val buildNear: Int = 5
    const val callEvery: Int = 420
    const val callPrep: Int = 60
    const val callTicks: Int = 300
    const val callReach: Int = 7
    const val ramStraight: Int = 25
    const val ramToward: Int = 60
    const val ramPause: Int = 18
    const val bossInvuln: Int = 90
    const val bossBonus: Int = 3
    const val bossNear: Int = 3
    const val bossFar: Int = 6
    const val bossShellSpeed2: Int = 94
    const val summonEvery: Int = 480
    const val summonMax: Int = 2
    const val ghostTicks: Int = 120
    const val ghostArm: Int = 10
    const val ghostNear: Int = 600

    // 점수(§8.1 · §8.2)
    const val stageScore: Int = 100_000
    const val timeCap: Int = 99_999

    /** 서버 `minigame_score_cap('tank')` 와 글자까지 같게. */
    const val maxScore: Int = 2_099_999

    fun centerX(c: Int): Int = (c % cols) * cell + 512
    fun centerY(c: Int): Int = (c / cols) * cell + 512

    /** 판 안 좌표(0 이상)의 칸 번호. */
    fun cellOf(x: Int, y: Int): Int = (y / cell) * cols + x / cell

    fun chebyshev(a: Int, b: Int): Int = maxOf(iabs(a % cols - b % cols), iabs(a / cols - b / cols))

    /** 이웃 순서 오른 · 아래 · 왼 · 위. */
    val stepDX: IntArray = intArrayOf(1, 0, -1, 0)
    val stepDY: IntArray = intArrayOf(0, 1, 0, -1)

    /** 칸 c 의 d 쪽 이웃(판 밖이면 −1). */
    fun neighbor(c: Int, d: Int): Int {
        val x = c % cols + stepDX[d]
        val y = c / cols + stepDY[d]
        return if (x >= 0 && x < cols && y >= 0 && y < rows) y * cols + x else -1
    }

    /** 점수 한 정수(§8.1): `깬 판 × 100000 + (99999 − min(묶음 0.1초, 99999))`, 깬 판 0 이면 0. 묶음 틱은 Long(Swift 64비트 Int). */
    fun score(clearedStage: Int, groupTicks: Long): Int {
        if (clearedStage <= 0) return 0
        return clearedStage * stageScore + (timeCap - minOf(groupTicks / 6, timeCap.toLong()).toInt())
    }

    fun score(clearedStage: Int, groupTicks: Int): Int = score(clearedStage, groupTicks.toLong())

    /** 점수 → (깬 판, 묶음 시간 0.1초). 화면 글자 '13번째 판 · 1:23.4' 의 재료. */
    fun decode(score: Int): TankDecodedScore {
        if (score <= 0) return TankDecodedScore(0, 0)
        return TankDecodedScore(score / stageScore, timeCap - score % stageScore)
    }
}

/** 점수를 푼 값. */
data class TankDecodedScore(val stage: Int, val deciseconds: Int)

/** 종류별 수치. 생각 주기 0 = 생각 시점 없음(돌진은 칸마다), 회전 0 = 포탑 없음. */
data class TankKindSpec(
    val radius: Int,
    val speed: Int,
    val period: Int,
    val rotation: Int,
    val cool: Int,
    val maxShells: Int,
    val shellSpeed: Int,
    val bounces: Int,
    val jitter: Int,
    /** 쏠 확률(%). */
    val fireChance: Int,
)

/** 탱크 종류. 원시값은 지문 · 골든에 들어간다. 내부 키는 v0.2 §1 의 영어 이름. */
enum class TankKind(val rawValue: Int, val letter: Char, val key: String, val spec: TankKindSpec) {
    ME(0, '@', "me", TankKindSpec(360, 0, 0, 0, 12, 4, 85, 1, 0, 100)),
    STATIONARY(1, 'z', "stationary", TankKindSpec(360, 0, 30, 2, 150, 1, 68, 1, 6, 70)),
    STICKY(2, 'c', "sticky", TankKindSpec(360, 17, 30, 3, 150, 1, 68, 1, 6, 60)),
    RAMMER(3, 'r', "rammer", TankKindSpec(360, 51, 0, 0, 0, 0, 0, 0, 0, 0)),
    PATROL(4, 'w', "patrol", TankKindSpec(360, 20, 30, 3, 120, 1, 77, 1, 5, 80)),
    BUILDER(5, 'n', "builder", TankKindSpec(360, 14, 30, 2, 240, 1, 68, 1, 8, 50)),
    SHIELD(6, 'u', "shield", TankKindSpec(360, 15, 30, 2, 180, 1, 68, 1, 6, 60)),
    CALLER(7, 'h', "caller", TankKindSpec(360, 12, 30, 2, 240, 1, 68, 1, 8, 50)),
    TRIPLE(8, 'f', "triple", TankKindSpec(360, 0, 30, 2, 200, 3, 60, 0, 0, 100)),
    BOSS(9, 'X', "boss", TankKindSpec(480, 17, 15, 4, 150, 2, 85, 2, 0, 100)),
    ;

    /** 목표 칸을 난수로 고르며 걷는 적(BFS 2~5칸). */
    val wanders: Boolean get() = this == STICKY || this == PATROL || this == BUILDER || this == SHIELD || this == CALLER

    /** 호출 탱크가 불러 모으는 적. */
    val gathers: Boolean get() = this == STICKY || this == PATROL || this == BUILDER || this == SHIELD

    companion object {
        /** 지도 글자 → 적 종류('@' 는 적이 아니다). */
        fun fromLetter(ch: Char): TankKind? = entries.firstOrNull { it != ME && it.letter == ch }
    }
}

/** 엔진 단계. 원시값은 지문에 들어간다. */
enum class TankPhase(val rawValue: Int) {
    /** 시작 카드(화면이 고름) — 틱이 흐르지 않는다. */
    READY(0),

    /** 판 시작 1.5초: 판이 보이되 멈춤. */
    INTRO(1),
    PLAYING(2),

    /** 판 깸 1초. */
    CLEARED(3),

    /** 맞음 1.25초 — 끝나면 같은 판 처음부터 또는 끝. */
    HIT(4),

    /** 20번째를 깸 1.5초. */
    ALL_CLEAR(5),

    /** 목숨을 다 씀 1초. */
    OVER(6),
    RESULT(7),
    ;

    /** Swift 사례 이름(골든 `phases` 칸의 키). */
    val swiftName: String
        get() = when (this) {
            READY -> "ready"
            INTRO -> "intro"
            PLAYING -> "playing"
            CLEARED -> "cleared"
            HIT -> "hit"
            ALL_CLEAR -> "allClear"
            OVER -> "over"
            RESULT -> "result"
        }
}

/** 한 틱 사건 비트(그림 · 손떨림 · 읽어 주기용). 지문에는 안 들어가지만 골든이 틱마다 대조한다. */
object TankEvents {
    const val fire: Int = 1 shl 0

    /** 내 포탄이 단단한 칸 · 판 밖에서 안 나감('콕'). */
    const val fizzle: Int = 1 shl 1
    const val enemyFire: Int = 1 shl 2
    const val bounce: Int = 1 shl 3
    const val blockBroken: Int = 1 shl 4
    const val shellsCollide: Int = 1 shl 5
    const val mineArmed: Int = 1 shl 6
    const val mineBoom: Int = 1 shl 7
    const val enemyDown: Int = 1 shl 8
    const val bossHit: Int = 1 shl 9

    /** 무적 중인 큰 탱크에 닿아 포탄만 사라짐. */
    const val bossShrug: Int = 1 shl 10
    const val reflect: Int = 1 shl 11
    const val meHit: Int = 1 shl 12
    const val timeUp: Int = 1 shl 13
    const val stageStart: Int = 1 shl 14
    const val stageClear: Int = 1 shl 15
    const val allClear: Int = 1 shl 16
    const val gameOver: Int = 1 shl 17

    /** 6 · 11 · 16번째 판에 새로 들어섬 — 화면이 이어하기 자리를 저장한다. */
    const val checkpoint: Int = 1 shl 18
    const val stickyDrop: Int = 1 shl 19
    const val blockPlacing: Int = 1 shl 20
    const val blockPlaced: Int = 1 shl 21

    /** 호출 탱크 머리 위 '!'(준비 시작). */
    const val callerRing: Int = 1 shl 22
    const val meetingStart: Int = 1 shl 23
    const val minionSummon: Int = 1 shl 24
    const val rammerTurn: Int = 1 shl 25

    /** 포탄이 튕김을 다 쓰고 벽에 닿음 · 수명 끝('퐁'). */
    const val shellFizzled: Int = 1 shl 26
    const val result: Int = 1 shl 27
    const val placingFailed: Int = 1 shl 28

    fun has(bits: Int, e: Int): Boolean = bits and e != 0
}

/** 그림 효과 한 점(지문 밖). 틱마다 비우고 그 틱의 것만 담는다. */
data class TankFx(val kind: Kind, val x: Int, val y: Int) {
    enum class Kind { BOOM, BLOCK_BREAK, ENEMY_DOWN, ME_HIT, REFLECT, BOUNCE, FIZZLE, BOSS_HIT }
}

/** 탱크 한 대(나 · 적 · 부하 모두 같은 칸 모음 — 지문 순서 = 선언 순서, [TankEngine.unitFieldNames]). */
class TankUnit(
    var kind: TankKind,
    var x: Int,
    var y: Int,
) {
    var alive: Boolean = true

    /** 포탑 방향 번호. */
    var aim: Int = 0

    /** 쏘기 쉼(틱). */
    var cool: Int = 0

    /** 나만: 발사 기억 남은 틱. */
    var fireBuffer: Int = 0
    var hp: Int = 1

    /** 큰 탱크 무적 남은 틱. */
    var invuln: Int = 0

    /** 큰 탱크가 맞을 때마다 +3 되는 이동 덤. */
    var bonus: Int = 0

    /** 0 보통 · 1 도망 · 2 모이기. */
    var mode: Int = 0
    var gatherBy: Int = -1

    /** 떠난 칸 · 가는 칸 · 목표 칸(나는 늘 −1). */
    var cell: Int = -1
    var next: Int = -1
    var target: Int = -1

    /** 돌진 탱크 진행 방향(0 오른 · 1 아래 · 2 왼 · 3 위) · 방향 바꿈 멈춤. */
    var dir: Int = 0
    var pause: Int = 0
    var shieldDir: Int = 0
    var want: Int = 0
    var aiming: Boolean = false

    /** 특수 타이머(끈끈이 240 · 블록 300 · 호출 420 · 큰 탱크 부하 480). */
    var timer: Int = 0
    var callPrep: Int = 0
    var callLeft: Int = 0
    var buildCell: Int = -1
    var buildLeft: Int = 0
    var placed: Int = 0
    var minion: Boolean = false

    val radius: Int get() = kind.spec.radius

    /** 지문 순서 그대로의 값 27개. */
    val values: List<Int>
        get() = listOf(
            kind.rawValue, if (alive) 1 else 0, x, y, aim, cool, fireBuffer, hp, invuln, bonus, mode, gatherBy,
            cell, next, target, dir, pause, shieldDir, want, if (aiming) 1 else 0, timer, callPrep,
            callLeft, buildCell, buildLeft, placed, if (minion) 1 else 0,
        )

    /** 깊은 사본(칸 전부 — Swift 값 복사와 같은 뜻). */
    fun deepCopy(): TankUnit {
        val u = TankUnit(kind, x, y)
        u.alive = alive; u.aim = aim; u.cool = cool; u.fireBuffer = fireBuffer; u.hp = hp; u.invuln = invuln; u.bonus = bonus
        u.mode = mode; u.gatherBy = gatherBy; u.cell = cell; u.next = next; u.target = target; u.dir = dir; u.pause = pause
        u.shieldDir = shieldDir; u.want = want; u.aiming = aiming; u.timer = timer; u.callPrep = callPrep; u.callLeft = callLeft
        u.buildCell = buildCell; u.buildLeft = buildLeft; u.placed = placed; u.minion = minion
        return u
    }

    override fun equals(other: Any?): Boolean = other is TankUnit && other.values == values
    override fun hashCode(): Int = values.hashCode()
}

class TankShell(
    var id: Int,
    var owner: Int,
    var x: Int,
    var y: Int,
    var vx: Int,
    var vy: Int,
    var maxBounces: Int,
    var immuneTank: Int,
    var immuneLeft: Int,
) {
    var bounces: Int = 0
    var age: Int = 0
    var dead: Boolean = false

    val values: List<Int> get() = listOf(id, owner, x, y, vx, vy, bounces, maxBounces, age, immuneTank, immuneLeft)

    fun deepCopy(): TankShell {
        val s = TankShell(id, owner, x, y, vx, vy, maxBounces, immuneTank, immuneLeft)
        s.bounces = bounces; s.age = age; s.dead = dead
        return s
    }

    override fun equals(other: Any?): Boolean = other is TankShell && other.values == values && other.dead == dead
    override fun hashCode(): Int = values.hashCode()
}

class TankMine(
    var id: Int,
    var owner: Int,
    var x: Int,
    var y: Int,
    var fuse: Int,
) {
    /** 포탄에 닿았거나 이웃 터짐 범위 — 다음 지뢰 단계에서 터진다. */
    var flagged: Boolean = false
    var dead: Boolean = false

    val values: List<Int> get() = listOf(id, owner, x, y, fuse, if (flagged) 1 else 0)

    fun deepCopy(): TankMine {
        val m = TankMine(id, owner, x, y, fuse)
        m.flagged = flagged; m.dead = dead
        return m
    }

    override fun equals(other: Any?): Boolean = other is TankMine && other.values == values && other.dead == dead
    override fun hashCode(): Int = values.hashCode()
}

/** 끈끈이 바닥 한 칸(칸 번호 순으로 둔다). */
data class TankSticky(var cell: Int, var left: Int, var owner: Int)

/** 틱 입력 한 정수(§9.8): 비트 0~3 이동 · 4~11 겨눔 · 12 겨눔 유효 · 13 발사 · 14 지뢰. */
object TankInput {
    const val up: Int = 1
    const val down: Int = 2
    const val left: Int = 4
    const val right: Int = 8
    const val aimValid: Int = 1 shl 12
    const val fire: Int = 1 shl 13
    const val mine: Int = 1 shl 14

    fun make(move: Int = 0, aim: Int? = null, fire: Boolean = false, mine: Boolean = false): Int {
        var v = move and 15
        if (aim != null) v = v or ((((aim % 256) + 256) % 256) shl 4) or aimValid
        if (fire) v = v or this.fire
        if (mine) v = v or this.mine
        return v
    }
}

/** 엔진 상태 전부. Swift 는 값 타입 — Kotlin 은 [copy] 로 그 순간을 남긴다. */
class TankEngine(
    val runSeed: ULong,
    val startStage: Int = 1,
    /** 시험 장면용 판 정의(번호 → 정의). 비면 20판 표. */
    val custom: Map<Int, TankStageDef> = emptyMap(),
) {
    var tickNo: Int = 0
    var phase: TankPhase = TankPhase.READY
    var phaseLeft: Int = 0
    var stage: Int = startStage
    var attempt: Int = 0
    var lives: Int = TankConst.lives

    /** 이번 놀이에서 마지막으로 깬 판 · 그때의 묶음 틱(점수 재료). */
    var cleared: Int = 0
    var clearGroupTicks: Int = 0
    var groupTicks: Int = 0
    var stageTick: Int = 0
    var rng: TankRandom = TankRandom(0uL)
    var nextShellId: Int = 1
    var nextMineId: Int = 1
    var cells: IntArray = IntArray(TankConst.cellCount)
    var sticky: MutableList<TankSticky> = mutableListOf()

    /** 슬롯 0 = 나, 1… = 지도 순서(위 → 아래, 왼 → 오른)의 적, 그 뒤 불려 온 부하. */
    var tanks: MutableList<TankUnit> = mutableListOf()
    var shells: MutableList<TankShell> = mutableListOf()
    var mines: MutableList<TankMine> = mutableListOf()

    /** 지금 판의 부하 자리 · 둘째 모습 여부. */
    var spawns: List<Int> = emptyList()
    var bossPhase2: Boolean = false

    /** 이번 틱 사건 비트([TankEvents]). */
    var events: Int = 0
    var fx: MutableList<TankFx> = mutableListOf()

    /** 이번 틱에 내가 맞았나(틱 안에서만 쓰는 값 — 지문 밖). */
    internal var meHitThisTick: Boolean = false

    init {
        require(startStage >= 1 && (startStage <= TankConst.lastStage || custom[startStage] != null)) { "시작 판" }
    }

    /** 깊은 사본(Swift 값 복사와 같은 뜻 — 구동기의 앞 틱 상태 · 시험). */
    fun copy(): TankEngine {
        val e = TankEngine(runSeed, startStage, custom)
        e.tickNo = tickNo; e.phase = phase; e.phaseLeft = phaseLeft; e.stage = stage; e.attempt = attempt; e.lives = lives
        e.cleared = cleared; e.clearGroupTicks = clearGroupTicks; e.groupTicks = groupTicks; e.stageTick = stageTick
        e.rng = rng.copy(); e.nextShellId = nextShellId; e.nextMineId = nextMineId; e.cells = cells.copyOf()
        e.sticky = sticky.mapTo(mutableListOf()) { it.copy() }
        e.tanks = tanks.mapTo(mutableListOf()) { it.deepCopy() }
        e.shells = shells.mapTo(mutableListOf()) { it.deepCopy() }
        e.mines = mines.mapTo(mutableListOf()) { it.deepCopy() }
        e.spawns = spawns; e.bossPhase2 = bossPhase2; e.events = events; e.fx = fx.toMutableList()
        e.meHitThisTick = meHitThisTick
        return e
    }

    fun stageDef(n: Int): TankStageDef = custom[n] ?: TankStages.stage(n)

    // 단계

    /** 시작 카드 → 첫 판 소개. */
    fun start() {
        check(phase == TankPhase.READY) { "이미 시작했다" }
        events = 0
        fx = mutableListOf()
        enterStage(startStage, 0)
    }

    val isPlaying: Boolean get() = phase == TankPhase.PLAYING
    val isFinished: Boolean get() = phase == TankPhase.RESULT

    /** 지금 점수(§8.1). */
    val score: Int get() = TankConst.score(cleared, clearGroupTicks)

    /** 그만두기 · 뒤로 · 5분 정지 상한 — 그때까지 깬 판으로 끝. */
    fun interrupt() {
        if (phase == TankPhase.RESULT) return
        phase = TankPhase.RESULT
        phaseLeft = 0
    }

    internal fun enterStage(s: Int, a: Int) {
        stage = s
        attempt = a
        if (a == 0 && (s - 1) % 5 == 0) groupTicks = 0
        load(stageDef(s))
        rng = TankRandom(runSeed, s, a)
        phase = TankPhase.INTRO
        phaseLeft = TankConst.introTicks
        stageTick = 0
        events = events or TankEvents.stageStart
        if (a == 0 && (s == 6 || s == 11 || s == 16)) events = events or TankEvents.checkpoint
    }

    internal fun load(def: TankStageDef) {
        val layout = def.parse() ?: error("판 ${def.number} 지도를 못 읽었다")
        cells = layout.cells.toIntArray()
        sticky = mutableListOf()
        shells = mutableListOf()
        mines = mutableListOf()
        nextShellId = 1
        nextMineId = 1
        spawns = layout.spawns
        bossPhase2 = def.bossPhase2
        val mx = TankConst.centerX(layout.me)
        val my = TankConst.centerY(layout.me)
        val me = TankUnit(TankKind.ME, mx, my)
        me.aim = 192
        tanks = mutableListOf(me)
        for ((kind, c) in layout.enemies) {
            val ex = TankConst.centerX(c)
            val ey = TankConst.centerY(c)
            val t = TankUnit(kind, ex, ey)
            t.cell = c
            t.aim = TankMath.index(mx - ex, my - ey, 0)
            t.shieldDir = t.aim
            t.want = t.aim
            t.hp = if (kind == TankKind.BOSS) def.bossHP else 1
            t.timer = when (kind) {
                TankKind.STICKY -> TankConst.stickyEvery
                TankKind.BUILDER -> TankConst.buildEvery
                TankKind.CALLER -> TankConst.callEvery
                TankKind.BOSS -> TankConst.summonEvery
                else -> 0
            }
            tanks += t
        }
    }

    /** 한 틱(1/60초). 준비 · 결과 단계에서는 아무것도 안 한다. */
    fun tick(input: Int) {
        events = 0
        fx = mutableListOf()
        if (phase == TankPhase.READY || phase == TankPhase.RESULT) return
        tickNo += 1
        if (phase == TankPhase.INTRO || phase == TankPhase.PLAYING || phase == TankPhase.CLEARED || phase == TankPhase.HIT) groupTicks += 1
        if (phase == TankPhase.PLAYING) {
            play(input)
            return
        }
        phaseLeft -= 1
        if (phaseLeft > 0) return
        when (phase) {
            TankPhase.INTRO -> {
                phase = TankPhase.PLAYING
                phaseLeft = 0
                stageTick = 0
            }
            TankPhase.CLEARED -> enterStage(stage + 1, 0)
            TankPhase.HIT -> if (lives > 0) {
                enterStage(stage, attempt + 1)
            } else {
                phase = TankPhase.OVER
                phaseLeft = TankConst.overTicks
                events = events or TankEvents.gameOver
            }
            else -> {
                phase = TankPhase.RESULT
                phaseLeft = 0
                events = events or TankEvents.result
            }
        }
    }

    // 한 놀이 틱(§9.5)

    internal fun play(input: Int) {
        stageTick += 1
        meHitThisTick = false
        // 2. 입력
        val mv = input and 15
        val mx = (if (mv and TankInput.right != 0) 1 else 0) - (if (mv and TankInput.left != 0) 1 else 0)
        val my = (if (mv and TankInput.down != 0) 1 else 0) - (if (mv and TankInput.up != 0) 1 else 0)
        if (input and TankInput.aimValid != 0) tanks[0].aim = (input and 0xFF0) / 16
        if (input and TankInput.fire != 0) tanks[0].fireBuffer = TankConst.fireBuffer
        val wantsMine = input and TankInput.mine != 0
        // 3. 적 생각(그 틱 처음의 적 수만 — 이 틱에 불려 온 부하는 다음 틱부터)
        val thinkers = tanks.size
        for (i in 1 until maxOf(thinkers, 1)) think(i)
        // 4. 나 이동
        moveMe(mx, my)
        // 5. 적 이동
        for (i in 1 until maxOf(tanks.size, 1)) moveEnemy(i)
        // 6. 포탑 · 방패 회전
        for (i in 1 until maxOf(tanks.size, 1)) rotate(i)
        // 7. 발사(나 먼저)
        fireMe()
        for (i in 1 until maxOf(tanks.size, 1)) fireEnemy(i)
        // 8. 지뢰 놓기
        if (wantsMine && mines.none { !it.dead && it.owner == 0 }) {
            mines += TankMine(nextMineId, 0, tanks[0].x, tanks[0].y, TankConst.mineFuse)
            nextMineId += 1
            events = events or TankEvents.mineArmed
        }
        // 9. 포탄 이동(id 순)
        for (s in shells.indices) {
            if (shells[s].dead) continue
            shells[s].age += 1
            if (shells[s].age > TankConst.shellLife) {
                shells[s].dead = true
                events = events or TankEvents.shellFizzled
                fx += TankFx(TankFx.Kind.FIZZLE, shells[s].x, shells[s].y)
                continue
            }
            if (moveShell(s, true)) moveShell(s, false)
        }
        // 10. 부딪힘
        collide()
        // 11. 지뢰
        tickMines()
        // 12. 끈끈이 · 놓는 중 블록
        for (f in sticky) f.left -= 1
        sticky.removeAll { it.left <= 0 }
        for (i in tanks.indices) {
            if (tanks[i].buildLeft <= 0) continue
            tanks[i].buildLeft -= 1
            if (tanks[i].buildLeft != 0) continue
            val c = tanks[i].buildCell
            if (cells[c] != 5) continue
            if (cellFreeForBlock(c)) {
                cells[c] = 4
                events = events or TankEvents.blockPlaced
            } else {
                cells[c] = 0
                events = events or TankEvents.placingFailed
            }
        }
        // 13. 지움
        shells.removeAll { it.dead }
        mines.removeAll { it.dead }
        // 14. 판정 — 같은 틱에 마지막 적이 쓰러지고 나도 맞으면 깬 것으로 친다.
        if (tanks.drop(1).all { !it.alive || it.minion }) {
            for (i in 1 until tanks.size) if (tanks[i].minion) tanks[i].alive = false
            cleared = stage
            clearGroupTicks = groupTicks
            events = events or TankEvents.stageClear
            if (stage >= TankConst.lastStage) {
                phase = TankPhase.ALL_CLEAR
                phaseLeft = TankConst.allClearTicks
                events = events or TankEvents.allClear
            } else {
                phase = TankPhase.CLEARED
                phaseLeft = TankConst.clearTicks
            }
        } else if (meHitThisTick) {
            lives -= 1
            phase = TankPhase.HIT
            phaseLeft = TankConst.hitTicks
        } else if (stageTick >= TankConst.timeLimit) {
            lives -= 1
            phase = TankPhase.HIT
            phaseLeft = TankConst.hitTicks
            events = events or TankEvents.timeUp
        }
    }

    // 칸 · 상자

    /** 반쪽 `half` 상자가 판 밖으로 나갔나. */
    internal fun boxOut(x: Int, y: Int, half: Int): Boolean =
        x - half < 0 || x + half > TankConst.width || y - half < 0 || y + half > TankConst.height

    /** 반쪽 `half` 상자와 겹친 판 안 칸들(위 → 아래, 왼 → 오른). */
    internal fun boxCells(x: Int, y: Int, half: Int): List<Int> {
        val lx = x - half
        val hx = x + half
        val ly = y - half
        val hy = y + half
        val x0 = maxOf(lx, 0) / TankConst.cell
        val x1 = (minOf(hx, TankConst.width) - 1) / TankConst.cell
        val y0 = maxOf(ly, 0) / TankConst.cell
        val y1 = (minOf(hy, TankConst.height) - 1) / TankConst.cell
        val list = ArrayList<Int>(4)
        if (x0 <= x1 && y0 <= y1) {
            for (cy in y0..y1) for (cx in x0..x1) list += cy * TankConst.cols + cx
        }
        return list
    }

    /** 내 탱크 상자가 판 밖 · 블록(깨지는 것 포함) · 살아 있는 적 상자와 겹치나. */
    internal fun meBlocked(x: Int, y: Int): Boolean {
        if (boxOut(x, y, TankConst.meRadius)) return true
        if (boxCells(x, y, TankConst.meRadius).any { isWall(cells[it]) }) return true
        for (i in 1 until tanks.size) {
            val t = tanks[i]
            if (!t.alive) continue
            val r = t.radius + TankConst.meRadius
            if (iabs(x - t.x) < r && iabs(y - t.y) < r) return true
        }
        return false
    }

    internal fun onSticky(x: Int, y: Int): Boolean {
        val c = TankConst.cellOf(x, y)
        return sticky.any { it.cell == c }
    }

    internal fun ownShells(slot: Int): Int = shells.count { !it.dead && it.owner == slot }

    /** 블록이 될 수 있는 칸: 살아 있는 탱크 상자 · 살아 있는 포탄 상자와 안 겹치고, 적이 잡지 않았고, 지뢰 가운데가 없다. */
    internal fun cellFreeForBlock(c: Int): Boolean {
        val x0 = (c % TankConst.cols) * TankConst.cell
        val y0 = (c / TankConst.cols) * TankConst.cell
        val x1 = x0 + TankConst.cell
        val y1 = y0 + TankConst.cell
        for (t in tanks) {
            if (!t.alive) continue
            val r = t.radius
            if (t.x - r < x1 && t.x + r > x0 && t.y - r < y1 && t.y + r > y0) return false
        }
        for (s in shells) {
            if (s.dead) continue
            val h = TankConst.shellHalf
            if (s.x - h < x1 && s.x + h > x0 && s.y - h < y1 && s.y + h > y0) return false
        }
        for (i in 1 until tanks.size) {
            val t = tanks[i]
            if (t.alive && (t.cell == c || t.next == c)) return false
        }
        for (m in mines) if (!m.dead && TankConst.cellOf(m.x, m.y) == c) return false
        return true
    }

    // 나

    internal fun moveMe(mx: Int, my: Int) {
        if (mx == 0 && my == 0) return
        val diagonal = mx != 0 && my != 0
        val slow = onSticky(tanks[0].x, tanks[0].y)
        val sp = if (slow) {
            if (diagonal) TankConst.meSlowDiagonal else TankConst.meSlow
        } else {
            if (diagonal) TankConst.meDiagonal else TankConst.meSpeed
        }
        var blockedX = false
        var blockedY = false
        if (mx != 0) {
            val nx = tanks[0].x + mx * sp
            if (meBlocked(nx, tanks[0].y)) blockedX = true else tanks[0].x = nx
        }
        if (my != 0) {
            val ny = tanks[0].y + my * sp
            if (meBlocked(tanks[0].x, ny)) blockedY = true else tanks[0].y = ny
        }
        if (diagonal) return
        // 모서리 도움: 한 축으로 막혔는데 지금 줄(칸) 가운데와 어긋남이 300u 이하이고 그 줄 앞 칸이 비었으면 가운데 쪽으로 최대 20u.
        val x = tanks[0].x
        val y = tanks[0].y
        if (mx != 0 && blockedX) {
            val row = y / TankConst.cell
            val off = y - (row * TankConst.cell + 512)
            if (off != 0 && iabs(off) <= TankConst.assistOffset) {
                val edge = if (mx > 0) x + TankConst.meRadius + sp - 1 else x - TankConst.meRadius - sp
                if (edge >= 0 && edge < TankConst.width) {
                    val code = cells[row * TankConst.cols + edge / TankConst.cell]
                    if (code == 0 || code == 5) {
                        val st = minOf(TankConst.assistStep, iabs(off))
                        val ny = if (off > 0) y - st else y + st
                        if (!meBlocked(x, ny)) tanks[0].y = ny
                    }
                }
            }
        }
        if (my != 0 && blockedY) {
            val col = x / TankConst.cell
            val off = x - (col * TankConst.cell + 512)
            if (off != 0 && iabs(off) <= TankConst.assistOffset) {
                val edge = if (my > 0) y + TankConst.meRadius + sp - 1 else y - TankConst.meRadius - sp
                if (edge >= 0 && edge < TankConst.height) {
                    val code = cells[(edge / TankConst.cell) * TankConst.cols + col]
                    if (code == 0 || code == 5) {
                        val st = minOf(TankConst.assistStep, iabs(off))
                        val nx = if (off > 0) x - st else x + st
                        if (!meBlocked(nx, y)) tanks[0].x = nx
                    }
                }
            }
        }
    }

    internal fun fireMe() {
        if (tanks[0].cool > 0) tanks[0].cool -= 1
        if (tanks[0].fireBuffer <= 0) return
        if (tanks[0].cool == 0 && ownShells(0) < TankConst.meMaxShells) {
            if (spawnShell(0, tanks[0].aim, TankConst.meShellSpeed, TankConst.meBounces) == 0) {
                events = events or TankEvents.fizzle
            } else {
                tanks[0].cool = TankConst.meCool
                events = events or TankEvents.fire
            }
            tanks[0].fireBuffer = 0
        } else {
            tanks[0].fireBuffer -= 1
        }
    }

    /** 0 = 안 나감(단단한 칸 · 판 밖) · 1 = 깨지는 블록을 깨고 사라짐 · 2 = 나감. */
    internal fun spawnShell(owner: Int, k: Int, speed: Int, maxBounces: Int): Int {
        val t = tanks[owner]
        val dx = TankMath.dirX(k)
        val dy = TankMath.dirY(k)
        val off = t.radius + TankConst.muzzleGap
        val sx = t.x + off * dx / TankConst.cell
        val sy = t.y + off * dy / TankConst.cell
        val box = boxCells(sx, sy, TankConst.shellHalf)
        val breakable = box.filter { cells[it] == 4 }
        if (breakable.isNotEmpty()) {
            for (c in breakable) {
                cells[c] = 0
                fx += TankFx(TankFx.Kind.BLOCK_BREAK, TankConst.centerX(c), TankConst.centerY(c))
            }
            events = events or TankEvents.blockBroken
            return 1
        }
        if (boxOut(sx, sy, TankConst.shellHalf) || box.any { isSolid(cells[it]) }) return 0
        shells += TankShell(
            nextShellId, owner, sx, sy, speed * dx / TankConst.cell, speed * dy / TankConst.cell, maxBounces,
            owner, TankConst.shooterImmune,
        )
        nextShellId += 1
        return 2
    }

    /** 한 축 이동. false 면 포탄이 사라졌다. */
    internal fun moveShell(s: Int, xAxis: Boolean): Boolean {
        val sh = shells[s]
        val v = if (xAxis) sh.vx else sh.vy
        if (v == 0) return true
        val nx = if (xAxis) sh.x + v else sh.x
        val ny = if (xAxis) sh.y else sh.y + v
        val box = boxCells(nx, ny, TankConst.shellHalf)
        val breakable = box.filter { cells[it] == 4 }
        if (breakable.isNotEmpty()) {
            for (c in breakable) {
                cells[c] = 0
                fx += TankFx(TankFx.Kind.BLOCK_BREAK, TankConst.centerX(c), TankConst.centerY(c))
            }
            sh.dead = true
            events = events or TankEvents.blockBroken
            return false
        }
        if (boxOut(nx, ny, TankConst.shellHalf) || box.any { isSolid(cells[it]) }) {
            if (sh.bounces < sh.maxBounces) {
                if (xAxis) sh.vx = -sh.vx else sh.vy = -sh.vy
                sh.bounces += 1
                events = events or TankEvents.bounce
                fx += TankFx(TankFx.Kind.BOUNCE, sh.x, sh.y)
                return true
            }
            sh.dead = true
            events = events or TankEvents.shellFizzled
            fx += TankFx(TankFx.Kind.FIZZLE, sh.x, sh.y)
            return false
        }
        if (xAxis) sh.x = nx else sh.y = ny
        return true
    }

    /** 적이 포탄 · 터짐에 맞음(큰 탱크는 체력 · 무적). */
    internal fun damage(slot: Int) {
        val t = tanks[slot]
        if (t.kind == TankKind.BOSS) {
            if (t.invuln > 0) {
                events = events or TankEvents.bossShrug
                return
            }
            t.hp -= 1
            t.invuln = TankConst.bossInvuln
            t.bonus += TankConst.bossBonus
            events = events or TankEvents.bossHit
            fx += TankFx(TankFx.Kind.BOSS_HIT, t.x, t.y)
            if (t.hp <= 0) {
                t.alive = false
                events = events or TankEvents.enemyDown
                fx += TankFx(TankFx.Kind.ENEMY_DOWN, t.x, t.y)
            }
            return
        }
        t.alive = false
        events = events or TankEvents.enemyDown
        fx += TankFx(TankFx.Kind.ENEMY_DOWN, t.x, t.y)
    }

    internal fun markMeHit() {
        if (!meHitThisTick) {
            events = events or TankEvents.meHit
            fx += TankFx(TankFx.Kind.ME_HIT, tanks[0].x, tanks[0].y)
        }
        meHitThisTick = true
    }

    internal fun collide() {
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
                    events = events or TankEvents.shellsCollide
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
                if (iabs(shells[s].x - mines[m].x) < reach && iabs(shells[s].y - mines[m].y) < reach) {
                    mines[m].flagged = true
                    shells[s].dead = true
                    break
                }
            }
        }
        // ③ 포탄–탱크(나 먼저, 슬롯 순 — 첫 맞음 하나만)
        for (s in shells.indices) {
            val sh = shells[s]
            if (sh.dead) continue
            for (slot in tanks.indices) {
                val t = tanks[slot]
                if (!t.alive) continue
                if (sh.immuneTank == slot && sh.immuneLeft > 0) continue
                val r = TankConst.shellHalf + t.radius
                val dx = sh.x - t.x
                val dy = sh.y - t.y
                if (dx * dx + dy * dy > r * r) continue
                if (slot == 0) {
                    sh.dead = true
                    markMeHit()
                } else if (t.kind == TankKind.SHIELD &&
                    iabs(TankMath.diff(TankMath.index(dx, dy, t.shieldDir), t.shieldDir)) <= TankConst.shieldFront
                ) {
                    sh.vx = -sh.vx
                    sh.vy = -sh.vy
                    sh.owner = slot
                    sh.immuneTank = slot
                    sh.immuneLeft = TankConst.reflectImmune
                    events = events or TankEvents.reflect
                    fx += TankFx(TankFx.Kind.REFLECT, sh.x, sh.y)
                } else {
                    damage(slot)
                    sh.dead = true
                }
                break
            }
        }
        // ④ 돌진–나
        val ram2 = (2 * TankConst.meRadius) * (2 * TankConst.meRadius)
        for (slot in 1 until tanks.size) {
            val t = tanks[slot]
            if (!t.alive || t.kind != TankKind.RAMMER) continue
            val dx = t.x - tanks[0].x
            val dy = t.y - tanks[0].y
            if (dx * dx + dy * dy <= ram2) markMeHit()
        }
        for (sh in shells) if (!sh.dead && sh.immuneLeft > 0) sh.immuneLeft -= 1
    }

    internal fun tickMines() {
        for (m in mines) if (!m.dead) m.fuse -= 1
        val boom = mines.indices.filter { !mines[it].dead && (mines[it].fuse <= 0 || mines[it].flagged) }
        val r2 = TankConst.mineReach * TankConst.mineReach
        for (m in boom) {
            mines[m].dead = true
            val mx = mines[m].x
            val my = mines[m].y
            events = events or TankEvents.mineBoom
            fx += TankFx(TankFx.Kind.BOOM, mx, my)
            val ex = tanks[0].x - mx
            val ey = tanks[0].y - my
            if (ex * ex + ey * ey <= r2) markMeHit()
            for (slot in 1 until tanks.size) {
                if (!tanks[slot].alive) continue
                val dx = tanks[slot].x - mx
                val dy = tanks[slot].y - my
                if (dx * dx + dy * dy <= r2) damage(slot)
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
                        events = events or TankEvents.blockBroken
                        fx += TankFx(TankFx.Kind.BLOCK_BREAK, TankConst.centerX(c), TankConst.centerY(c))
                    }
                }
            }
        }
    }

    // 지문(§9.7)

    /** 지문에 먹이는 값 전부(순서가 곧 계약 — 골든 `tank/rules.json` 의 `fingerprint`). Long — rng 상태가 부호 있는 64비트로 들어간다. */
    fun fingerprintValues(): List<Long> {
        val v = ArrayList<Long>(400)
        for (x in intArrayOf(tickNo, phase.rawValue, phaseLeft, stage, attempt, lives, cleared, clearGroupTicks, groupTicks, stageTick)) {
            v += x.toLong()
        }
        v += rng.state.toLong()
        v += nextShellId.toLong()
        v += nextMineId.toLong()
        v += startStage.toLong()
        for (c in cells) v += c.toLong()
        v += sticky.size.toLong()
        for (f in sticky) {
            v += f.cell.toLong(); v += f.left.toLong(); v += f.owner.toLong()
        }
        v += tanks.size.toLong()
        for (t in tanks) for (x in t.values) v += x.toLong()
        v += shells.size.toLong()
        for (s in shells) for (x in s.values) v += x.toLong()
        v += mines.size.toLong()
        for (m in mines) for (x in m.values) v += x.toLong()
        return v
    }

    val fingerprint: ULong
        get() {
            val h = TankFNV()
            for (x in fingerprintValues()) h.add(x)
            return h.value
        }

    companion object {
        internal fun isSolid(code: Int): Boolean = code in 1..3
        internal fun isWall(code: Int): Boolean = code in 1..4

        val headerFieldNames: List<String> = listOf(
            "tick", "phase", "phaseLeft", "stage", "attempt", "lives", "cleared", "clearGroupTicks",
            "groupTicks", "stageTick", "rng", "nextShellId", "nextMineId", "startStage",
        )
        val unitFieldNames: List<String> = listOf(
            "kind", "alive", "x", "y", "aim", "cool", "fireBuffer", "hp", "invuln", "bonus", "mode",
            "gatherBy", "cell", "next", "target", "dir", "pause", "shieldDir", "want", "aiming", "timer",
            "callPrep", "callLeft", "buildCell", "buildLeft", "placed", "minion",
        )
        val shellFieldNames: List<String> = listOf("id", "owner", "x", "y", "vx", "vy", "bounces", "maxBounces", "age", "immuneTank", "immuneLeft")
        val mineFieldNames: List<String> = listOf("id", "owner", "x", "y", "fuse", "flagged")
        val stickyFieldNames: List<String> = listOf("cell", "left", "owner")
    }
}
