// 원본: Sources/CheckCore/TankScreen.swift @ c486406c(feat/tank-1206)
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 화면 한 장의 놀이 상태(입력 → 구동기 → 허브 알림). 화면(Compose)은 얇은 껍데기로 쓴다.
 * 설계서 v0.1 §6(시작 · 판 깸 · 결과) · §7.1 · v0.2 §0. 규칙은 전부 여기 — 시험이 '입력 → 엔진 → 허브가 받는 알림'을 그대로 잰다.
 *
 * 지키는 것(Swift 그대로):
 *  · 판을 켜는 길은 [start] 하나(누름 · 지뢰 단추가 시작 카드 · 결과 카드에서만 여기로 온다).
 *  · 얼어 있으면(허브 일시정지) 시간도 입력도 흐르지 않는다 — 이동 비트는 0 으로 놓고, 누름 · 지뢰는 버린다.
 *  · 결과는 판마다 한 번([TankScreenNote.Finished]), 진행 여부는 바뀔 때만([TankScreenNote.Playing]), 점수는 깬 판이 늘 때만.
 *  · 이어하기 자리는 6 · 11 · 16번째 판에 **새로** 들어서는 그 틱에만 알린다(엔진 [TankEvents.checkpoint]).
 * 차체 각은 그림용 실수다. Swift 는 `atan2(sy, sx)` 를 부르지만 sx · sy 가 −1 · 0 · 1 뿐이라 여기서는 그 아홉 값을 표로 둔다
 * (minigame 패키지 초월함수 금지 — TetrisMinigameNoPowStructureTest).
 */

/** 화면이 허브(스토어)에 알릴 일. */
sealed interface TankScreenNote {
    /** 판이 돌기 시작함(true) · 멈춤(false). 허브는 true 에서 서버 토큰을 받는다. */
    data class Playing(val on: Boolean) : TankScreenNote

    /** 진행 중 점수(깬 판이 늘 때) — 허브의 진행 중 판 장부. */
    data class Score(val score: Int) : TankScreenNote

    /** 판이 끝났다(결과 확정 — 판마다 한 번). */
    data class Finished(val score: Int) : TankScreenNote

    /** 이어하기 자리가 열렸다(6 · 11 · 16). */
    data class Checkpoint(val stage: Int) : TankScreenNote
}

class TankScreen private constructor(game: TankGame) {
    var game: TankGame = game
        private set

    /** 이 놀이를 시작할 때의 최고(결과 부제 '신기록!' 판정). */
    var bestAtStart: Int = 0
        private set

    /** 마지막으로 가리킨 판 위 점(u). 탱크가 움직여도 포탑이 이 점을 계속 겨눈다. */
    var aimX: Int? = null
        private set
    var aimY: Int? = null
        private set

    /** 탱크마다 마지막으로 움직인 쪽(라디안, 0 = 오른쪽, 시계 방향 — 화면 y 아래). 차체 그림이 이 쪽을 본다. */
    val hullAngles: MutableMap<Int, Double> = mutableMapOf()

    /** 결과를 이미 알렸나(판마다 한 번). */
    var reportedFinish: Boolean = false
        private set

    /** 마지막으로 알린 점수. */
    var reportedScore: Int = 0
        private set

    /** 이번 프레임에 그릴 효과를 화면 시간과 함께 쌓아 둔 것(그림이 0.4초 동안 사라지며 그린다). */
    var effects: List<Effect> = emptyList()
        private set

    /** 화면 시각(초 — 놀이 중 흐른 시간만). 효과 나이 계산용. */
    var clock: Double = 0.0
        private set

    data class Effect(val kind: TankFx.Kind, val x: Int, val y: Int, val born: Double)

    companion object {
        private const val PI_VALUE: Double = 3.141592653589793

        /** 효과가 사는 시간(초). 펑은 조금 더 길다. */
        fun effectLife(kind: TankFx.Kind): Double = if (kind == TankFx.Kind.BOOM) 0.55 else 0.4

        /** 시작 카드 한 장([stage] = 카드가 보여 줄 시작 판 — 이어하기 자리). */
        fun ready(stage: Int = 1): TankScreen = TankScreen(TankGame(0uL, TankStartChoice.checkpoint(stage)))

        /** 시험 · 렌더 — 이미 돌고 있는 엔진 한 장으로 연다. */
        fun of(engine: TankEngine, bestAtStart: Int = 0): TankScreen {
            val s = TankScreen(TankGame.of(engine))
            s.bestAtStart = bestAtStart
            s.reportedScore = engine.score
            s.reportedFinish = engine.phase == TankPhase.RESULT
            s.seedHullAngles()
            return s
        }

        /** 방향 번호(0~255, 0 = 오른쪽 · 64 = 아래) → 라디안. */
        fun angleOfAim(k: Int): Double = (((k % 256) + 256) % 256).toDouble() * PI_VALUE / 128

        /** 방향 번호 → 가장 가까운 축(0 · π/2 · π · 3π/2). 45° 경계(32 · 96 …)는 시계 방향 쪽 축으로 간다. */
        fun axisAngle(k: Int): Double {
            val quarter = ((((k + 32) % 256) + 256) % 256) / 64
            return quarter.toDouble() * PI_VALUE / 2
        }

        /** 이동 → 라디안(8방향으로 자른다 — 벽에 비벼 미끄러질 때 차체가 떨지 않게). */
        fun angle(dx: Int, dy: Int): Double {
            val ax = iabs(dx)
            val ay = iabs(dy)
            // 한 축이 다른 축의 절반도 안 되면 그 축은 0 — 벽 모서리 비켜 가기(한 틱 20u)가 대각선으로 읽히지 않게.
            val sx = if (ax * 2 >= ay && dx != 0) (if (dx > 0) 1 else -1) else 0
            val sy = if (ay * 2 >= ax && dy != 0) (if (dy > 0) 1 else -1) else 0
            return unitAtan2(sy, sx)
        }

        /** `atan2(sy, sx)`(sx · sy ∈ {−1, 0, 1}) — libm 이 내는 값 그대로의 아홉 칸 표. */
        private fun unitAtan2(sy: Int, sx: Int): Double = when (sy) {
            0 -> if (sx < 0) 3.141592653589793 else 0.0
            1 -> when (sx) {
                1 -> 0.7853981633974483
                0 -> 1.5707963267948966
                else -> 2.356194490192345
            }
            else -> when (sx) {
                1 -> -0.7853981633974483
                0 -> -1.5707963267948966
                else -> -2.356194490192345
            }
        }
    }

    val engine: TankEngine get() = game.engine
    val phase: TankPhase get() = game.engine.phase

    /** 판이 도는 중(소개 · 놀이 · 판 깸 · 맞음 · 끝 연출 포함). 허브의 isPlaying 이 이 값이다. */
    val isRunning: Boolean get() = phase != TankPhase.READY && phase != TankPhase.RESULT
    val hud: TankHUD get() = TankHUD.of(game.engine)

    // 시작

    /** 새 놀이. 시작 카드 · 결과 카드에서만 뜻이 있다(돌고 있으면 아무것도 안 한다). */
    fun start(stage: Int, seed: ULong, best: Int): List<TankScreenNote> {
        if (isRunning) return emptyList()
        game = TankGame(seed, stage)
        game.start()
        bestAtStart = best
        reportedFinish = false
        reportedScore = 0
        effects = emptyList()
        hullAngles.clear()
        seedHullAngles()
        return listOf(TankScreenNote.Playing(true))
    }

    /** 시작 카드를 다른 시작 판으로 다시 깐다(이어하기 자리가 바뀌었을 때 — 결과 카드는 그대로 둔다). */
    fun showReady(stage: Int) {
        if (phase != TankPhase.READY) return
        val s = TankStartChoice.checkpoint(stage)
        if (game.engine.startStage == s) return
        game = TankGame(0uL, s)
    }

    // 입력

    /** 판 위 한 점(u)을 가리킴. 도는 판이고 얼지 않았을 때만 겨눔을 바꾼다. */
    fun hover(x: Int, y: Int, frozen: Boolean) {
        if (!isRunning || frozen) return
        if (aimX == x && aimY == y) return
        aimX = x
        aimY = y
    }

    /** 누름 — 도는 판이면 그 점으로 겨눈 뒤 발사, 시작 · 결과 카드면 시작([hit] = 든 단추). */
    fun click(
        x: Int, y: Int, hit: TankStartChoice.Button?, checkpoint: Int, frozen: Boolean,
        seed: ULong, best: Int, blocked: Boolean,
    ): List<TankScreenNote> {
        if (isRunning) {
            if (frozen) return emptyList()
            aimX = x
            aimY = y
            applyAim()
            game.pressFire()
            return emptyList()
        }
        if (frozen || blocked) return emptyList()
        return start(TankStartChoice.startStage(hit, checkpoint), seed, best)
    }

    /** 키 · 막대 입력. [mineDelta] = 그 사이 늘어난 지뢰 누름 수. 도는 판이면 지뢰, 시작 · 결과 카드면 시작(기본 = 이어하기 자리). */
    fun keys(
        moveBits: Int, mineDelta: Int, checkpoint: Int, frozen: Boolean,
        seed: ULong, best: Int, blocked: Boolean,
    ): List<TankScreenNote> {
        val bits = if (frozen || !isRunning) 0 else moveBits and 15
        if (game.moveBits != bits) game.moveBits = bits
        if (mineDelta <= 0 || frozen) return emptyList()
        if (isRunning) {
            repeat(minOf(mineDelta, 4)) { game.pressMine() }
            return emptyList()
        }
        if (blocked) return emptyList()
        return start(TankStartChoice.startStage(null, checkpoint), seed, best)
    }

    /** 정지 · 창 나감 · 판 접기 — 누르고 있던 이동과 남은 누름을 버린다. */
    fun releaseAll() {
        game.releaseAll()
    }

    // 시간

    /** 프레임 하나. 얼어 있거나 판이 안 돌면 아무것도 안 한다. */
    fun frame(dt: Double, frozen: Boolean): List<TankScreenNote> {
        if (!isRunning || frozen) return emptyList()
        applyAim()
        val d = if (dt.isFinite()) minOf(maxOf(dt, 0.0), TankGame.maxFrameSeconds) else 0.0
        clock += d
        game.step(d)
        noteHulls()
        var list = effects
        if (game.frameFx.isNotEmpty()) list = list + game.frameFx.map { Effect(it.kind, it.x, it.y, clock) }
        effects = list.filter { clock - it.born <= effectLife(it.kind) }
        return collectNotes()
    }

    /** 허브의 끝내기(창 닫힘 · 게임 바꿈 · [그만두기] · 정지 상한 · 로그아웃) — 그때까지 깬 판으로 결과. */
    fun interrupt(): List<TankScreenNote> {
        if (!isRunning) return emptyList()
        game.interrupt()
        game.releaseAll()
        return collectNotes()
    }

    // 속

    private fun applyAim() {
        val ax = aimX ?: return
        val ay = aimY ?: return
        if (game.engine.tanks.isEmpty()) return
        val me = game.engine.tanks[0]
        val k = TankMath.index(ax - me.x, ay - me.y, me.aim)
        if (game.aim != k) game.aim = k
    }

    private fun collectNotes(): List<TankScreenNote> {
        val notes = mutableListOf<TankScreenNote>()
        if (TankEvents.has(game.frameEvents, TankEvents.checkpoint)) notes += TankScreenNote.Checkpoint(game.engine.stage)
        val score = game.engine.score
        if (score != reportedScore) {
            reportedScore = score
            notes += TankScreenNote.Score(score)
        }
        if (game.engine.phase == TankPhase.RESULT && !reportedFinish) {
            reportedFinish = true
            aimX = null
            aimY = null
            notes += TankScreenNote.Finished(score)
            notes += TankScreenNote.Playing(false)
        }
        return notes
    }

    /** 처음 각: 나는 위, 적은 나를 겨누는 쪽의 **가까운 축**(차체는 4방향으로 서 있다가 움직이면 그 쪽을 본다). */
    private fun seedHullAngles() {
        for ((slot, t) in game.engine.tanks.withIndex()) {
            hullAngles[slot] = if (slot == 0) -PI_VALUE / 2 else axisAngle(t.aim)
        }
    }

    private fun noteHulls() {
        val now = game.engine.tanks
        val before = game.previous.tanks
        // 판을 새로 깔았으면(다음 판 · 맞고 다시) 처음 각으로.
        if (game.previous.stage != game.engine.stage || game.previous.attempt != game.engine.attempt || before.size > now.size) {
            hullAngles.clear()
            seedHullAngles()
            return
        }
        for (slot in now.indices) {
            if (slot >= before.size) {
                hullAngles[slot] = angleOfAim(now[slot].aim)
                continue
            }
            val dx = now[slot].x - before[slot].x
            val dy = now[slot].y - before[slot].y
            if (dx == 0 && dy == 0) continue
            hullAngles[slot] = angle(dx, dy)
        }
    }
}
