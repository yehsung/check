// 원본: Sources/CheckCore/TankDuelLockstep.swift @ games/tank-duel-3dev-1218(12-18)
package com.yehsung.aingcheck.core.rules.lockstep

import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEnd
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEvents
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelInputLatch
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelResult
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelRules

/*
 * 아잉 탱크 1:1 — 되감기 세션에 엔진 붙이기 · 자리 돌리기 · 판 행 · 최종 보고. 입력 장은 v2(갈래 0 값 0…8191).
 *   갈래 0(누르고 있기, D)  = `packed % 8192` — 이동 4비트 + 겨눔 8비트 + 겨눔 유효 1비트
 *   갈래 1(새 누름, De)     = `packed / 8192` — 1 쏘기 · 2 지뢰
 * 통신 값(판 행 `state.net` 정본): 60Hz · D 2…5 · De D+2 · W 10 · 20Hz 보내기. 토픽 `ls:tank_duel:<판 uuid 소문자>`.
 * 자리 1 화면은 판을 180° 돌려 두 사람 모두 왼쪽 아래에서 시작하는 것처럼 본다(엔진 값은 그대로 — 그리기와 입력만 돌린다).
 */

class TankDuelLockstepEngine(val engine: TankDuelEngine) : LockstepEngine<TankDuelLockstepEngine> {
    override fun lockstepStep(left: LockstepTickInput, right: LockstepTickInput): Int {
        engine.step(TankDuelLockstep.engineInput(left), TankDuelLockstep.engineInput(right))
        return engine.events
    }

    override val lockstepEndTick: Long? get() = engine.endTick?.toLong()

    override fun lockstepFingerprint(): ULong = engine.fingerprint

    /** 상대 탱크 자리(pt — 칸 하나 = [TankDuelLockstep.pointsPerCell]). 포탄은 매끄럽게 하지 않는다. */
    override fun lockstepSmoothedPoints(mySide: Int): List<LockstepPoint> {
        if (engine.tanks.size != 2 || (mySide != 0 && mySide != 1)) return listOf(LockstepPoint(0.0, 0.0))
        val peer = engine.tanks[1 - mySide]
        return listOf(LockstepPoint(TankDuelLockstep.points(peer.x), TankDuelLockstep.points(peer.y)))
    }

    override fun lockstepCopy(): TankDuelLockstepEngine = TankDuelLockstepEngine(engine.copy())

    override fun equals(other: Any?): Boolean = other is TankDuelLockstepEngine && engine == other.engine
    override fun hashCode(): Int = engine.hashCode()
}

typealias TankDuelSession = LockstepSession<TankDuelLockstepEngine>

object TankDuelLockstep {
    /** 대결 머리(서버 · 토픽 게임 글자 · 게임 스위치 키). */
    const val game: String = "tank_duel"
    const val smoothPeer: Int = 0
    /** 매끄럽게 하는 점의 단위(맥 혼자 판 칸 크기 22pt). */
    const val pointsPerCell: Double = 22.0

    fun points(units: Int): Double = units.toDouble() * pointsPerCell / TankConst.cell.toDouble()

    // 통신 값
    const val tickHz: Long = 60
    const val sendHz: Long = 20
    const val rollbackMax: Long = 10

    /** 왕복 → D · De(60Hz · 20Hz 보내기 · 깊이 6 · D 2…5 · De D+2). */
    fun delays(rttP90Ms: Long): Pair<Long, Long> = LockstepDelays.choose(rttP90Ms, sendHz, tickHz, LockstepDelayPolicy.tank)

    /** 판 행 `state.net` → 세션 설정(장 v2 · 60Hz · 체크포인트 60걸음). 값이 없거나 범위 밖이면 null. */
    fun config(inputDelay: Long?, edgeDelay: Long?, rollbackMax: Long?, sendHz: Long?): LockstepConfig? {
        val c = LockstepConfig.matchRow(inputDelay, edgeDelay, rollbackMax, sendHz) ?: return null
        return c.copy(
            tickHz = tickHz, checkpointEvery = tickHz, wireVersion = LockstepWireFrame.wideVersion, resyncGapTicks = 30,
            syncMaxSlowPerStep = 2, smoothSnapPoints = 3 * pointsPerCell,
        )
    }

    /** 설계 추천 값(D 2 · De 4 · W 10 · 20Hz) — 시험 · 모의용. */
    val standardConfig: LockstepConfig = config(2, 4, rollbackMax, sendHz)!!

    // 입력

    fun tickInput(input: TankDuelInput): LockstepTickInput {
        val p = input.packed
        return LockstepTickInput(held = p and 8_191, edge = (p shr 13) and 3)
    }

    fun engineInput(t: LockstepTickInput): TankDuelInput = TankDuelInput.ofPacked((t.held and 8_191) or ((t.edge and 3) shl 13))

    // 판 행

    /** 판 행 규칙 값 → 규칙. 하나라도 없거나 범위 밖이면 null. */
    fun rules(
        targetScore: Long?, regulationTicks: Long?, overtimeTicks: Long?, startIntroTicks: Long?, pointTicks: Long?, respawnTicks: Long?,
        overtimeIntroTicks: Long?, turretStep: Long?, shellBounces: Long?, fireCool: Long?, maxShells: Long?,
    ): TankDuelRules? {
        if (targetScore == null || regulationTicks == null || overtimeTicks == null || startIntroTicks == null || pointTicks == null ||
            respawnTicks == null || overtimeIntroTicks == null || turretStep == null || shellBounces == null || fireCool == null ||
            maxShells == null
        ) {
            return null
        }
        if (targetScore !in 1L..20L || regulationTicks !in 600L..36_000L || overtimeTicks !in 0L..7_200L || startIntroTicks !in 1L..600L ||
            pointTicks !in 1L..600L || respawnTicks !in 1L..600L || overtimeIntroTicks !in 1L..600L || turretStep !in 1L..128L ||
            shellBounces !in 0L..8L || fireCool !in 1L..600L || maxShells !in 1L..8L
        ) {
            return null
        }
        return TankDuelRules(
            targetScore.toInt(), regulationTicks.toInt(), overtimeTicks.toInt(), startIntroTicks.toInt(), pointTicks.toInt(),
            respawnTicks.toInt(), overtimeIntroTicks.toInt(), turretStep.toInt(), shellBounces.toInt(), fireCool.toInt(), maxShells.toInt(),
        )
    }

    /** 엔진 판 번호(서버 `tank_duel_engine_version()` — 신청 · 수락 인자). 엔진 규칙 · 지문이 바뀌면 올린다. */
    const val engineVersion: Long = 1

    /** 통신 판 번호(서버 `tank_duel_net_protocol()`). 장 모양 v2 와 다른 수 — 서버와 맞춘 판 번호. */
    const val netProtocol: Long = 1

    /** 판 행 → 엔진 시작 상태. seed 는 서버 bigint(음수면 비트 그대로). */
    fun newDuel(seed: Long, rules: TankDuelRules): TankDuelEngine = TankDuelEngine(seed.toULong(), rules)

    fun session(seat: TankDuelSeat, seed: Long, rules: TankDuelRules?, config: LockstepConfig?): TankDuelSession? {
        if (rules == null || config == null || config.wireVersion != LockstepWireFrame.wideVersion) return null
        return LockstepSession(TankDuelLockstepEngine(newDuel(seed, rules)), seat.side, config)
    }

    /** 입력 토픽 — `ls:tank_duel:<판 uuid 소문자>`. */
    fun topic(matchID: String): String? = LockstepTopic.make(game, matchID)
}

/** 내 자리(0 L · 1 R)와 화면 돌리기. 자리 1 은 판을 180° 돌려 본다. */
data class TankDuelSeat(val side: Int) {
    init {
        require(side == 0 || side == 1) { "자리는 0 · 1" }
    }

    companion object {
        val left = TankDuelSeat(0)
        val right = TankDuelSeat(1)
    }

    val rotated: Boolean get() = side == 1

    /** 화면 이동 비트 → 엔진 이동 비트(돌린 자리는 위↔아래 · 왼↔오른). */
    fun engineMove(screen: Int): Int {
        if (!rotated) return screen and 15
        var e = 0
        if (screen and TankInput.up != 0) e = e or TankInput.down
        if (screen and TankInput.down != 0) e = e or TankInput.up
        if (screen and TankInput.left != 0) e = e or TankInput.right
        if (screen and TankInput.right != 0) e = e or TankInput.left
        return e
    }

    /** 화면 방향(0…255) ↔ 엔진 방향 — 180° 는 128 더하기. */
    fun engineAim(screen: Int): Int = if (rotated) (screen + 128) and 255 else screen and 255
    fun screenAim(engine: Int): Int = engineAim(engine)

    fun screenX(engine: Int): Int = if (rotated) TankConst.width - engine else engine
    fun screenY(engine: Int): Int = if (rotated) TankConst.height - engine else engine

    fun screenPoint(engine: LockstepPoint): LockstepPoint {
        if (!rotated) return engine
        return LockstepPoint(TankDuelLockstep.points(TankConst.width) - engine.x, TankDuelLockstep.points(TankConst.height) - engine.y)
    }

    /** 어긋남(차이)은 부호만 뒤집는다. */
    fun screenOffset(engine: LockstepPoint): LockstepPoint = if (rotated) LockstepPoint(-engine.x, -engine.y) else engine

    /** 화면 칸 번호 → 엔진 칸 번호(같은 식이 양쪽으로). */
    fun engineCell(screen: Int): Int = if (rotated) TankConst.cellCount - 1 - screen else screen

    fun engineInput(screenMove: Int, screenAim: Int?, fire: Boolean, mine: Boolean): TankDuelInput =
        TankDuelInput(engineMove(screenMove), screenAim?.let { engineAim(it) }, fire, mine)

    fun isMe(slot: Int): Boolean = slot == side
}

/** 서버 `tank_duel_report(kind:'final')` 의 `p_final`(축구 보고와 같은 모양 — 점수 칸 이름만 `scores`). */
data class TankDuelReport(
    val winnerSide: String,
    val scoreL: Long,
    val scoreR: Long,
    val endTick: Long,
    val fingerprint: String,
    val chain: String,
    /** "target" · "time" · "golden" — 연장 끝 비김도 "golden"(winner "draw"). */
    val reason: String,
    val lateP50: Long?,
    val lateP95: Long?,
) {
    fun agrees(other: TankDuelReport): Boolean =
        winnerSide == other.winnerSide && scoreL == other.scoreL && scoreR == other.scoreR && endTick == other.endTick &&
            fingerprint == other.fingerprint && chain == other.chain && reason == other.reason

    companion object {
        fun of(final: LockstepFinal<TankDuelLockstepEngine>): TankDuelReport? {
            val r = final.state.engine.result ?: return null
            if (r.end == TankDuelEnd.resign) return null
            return TankDuelReport(
                winnerSide = when (r.winner) {
                    0 -> "L"
                    1 -> "R"
                    else -> "draw"
                },
                scoreL = r.scores[0].toLong(), scoreR = r.scores[1].toLong(), endTick = final.endTick,
                fingerprint = LockstepWire.hex16(final.fingerprint), chain = LockstepWire.hex16(final.chain),
                reason = reasonName(r.end), lateP50 = final.lateP50, lateP95 = final.lateP95,
            )
        }

        fun reasonName(e: TankDuelEnd): String = when (e) {
            TankDuelEnd.target -> "target"
            TankDuelEnd.time -> "time"
            TankDuelEnd.golden -> "golden"
            TankDuelEnd.draw -> "golden"
            TankDuelEnd.resign -> "resign"
        }
    }
}

/** 하트비트(`beat`) 재료 — 확정 걸음 · 확정 점수 · 최근 사슬 · 깃발. */
data class TankDuelBeat(
    val confirmedTick: Long,
    val scoreL: Long,
    val scoreR: Long,
    val checkpointTick: Long?,
    val chain: String?,
    /** "desync" 또는 null. */
    val flag: String?,
) {
    companion object {
        fun of(s: TankDuelSession): TankDuelBeat {
            val c = s.confirmedState.engine
            val so = s.chainSoFar
            return TankDuelBeat(
                confirmedTick = s.confirmedTick, scoreL = c.scores[0].toLong(), scoreR = c.scores[1].toLong(), checkpointTick = so?.first,
                chain = so?.let { LockstepWire.hex16(it.second) }, flag = if (s.desyncTick == null) null else "desync",
            )
        }
    }
}

// ── 화면 조각(Swift TankDuelPlay.swift 의 TankDuelSeat · LockstepSession 확장) ──

/** 서버 `left_user` 와 내 id 로 자리(대소문자 무시). */
fun TankDuelSeat.Companion.of(leftUser: String, me: String): TankDuelSeat = TankDuelSeat(if (leftUser.lowercase() == me.lowercase()) 0 else 1)

val TankDuelSeat.other: TankDuelSeat get() = TankDuelSeat(1 - side)

fun TankDuelSeat.myScore(engine: TankDuelEngine): Long = engine.scores[side].toLong()

fun TankDuelSeat.theirScore(engine: TankDuelEngine): Long = engine.scores[1 - side].toLong()

/** 엔진 결과 → 내 기준 결과. 안 끝났으면 null. */
fun TankDuelSeat.outcome(result: TankDuelResult?): TankDuelOutcome? {
    if (result == null) return null
    val w = result.winner ?: return TankDuelOutcome.draw
    return if (w == side) TankDuelOutcome.win else TankDuelOutcome.loss
}

/** 확정 사건 한 걸음 → 점수를 낸 쪽이 나인가(점수 없음 null). 맞은 쪽의 상대가 점수를 얻는다(엔진 scoreHit: scorer = hit0 ? 1 : 0). */
fun TankDuelSeat.scoredByMe(events: Int): Boolean? {
    if (events and TankDuelEvents.point == 0) return null
    return (if (events and TankDuelEvents.hit0 != 0) 1 else 0) == side
}

/** 다음 걸음 엔진 입력([engine] = 그 걸음 직전 예측 상태 — 마우스 겨눔을 내 탱크 자리에서 잰다). 새 누름은 여기서 하나 쓴다. */
fun TankDuelInputLatch.next(engine: TankDuelEngine, seat: TankDuelSeat): TankDuelInput {
    val me = engine.tanks[seat.side]
    val x = aimScreenX
    val y = aimScreenY
    val d = aimScreenDirection
    val aim: Int? = if (x != null && y != null) {
        TankMath.index(seat.screenX(x) - me.x, seat.screenY(y) - me.y, me.aimTarget)
    } else {
        d?.let { seat.engineAim(it) }
    }
    val fire = pendingFire > 0
    val mine = pendingMine > 0
    consumePresses(fire, mine)
    return TankDuelInput(seat.engineMove(move.bits), aim, fire, mine)
}

/** 1:1 화면의 프레임 한 번(축구 `frame(now, inbox, seat, latch)` 와 같은 규칙 — 보이는 멈춤 중이면 끝에 새 누름을 버린다). */
fun TankDuelSession.frame(now: Double, inbox: List<LockstepWireFrame>, seat: TankDuelSeat, latch: TankDuelInputLatch): LockstepFrameOutput {
    val out = frame(now, inbox) { _, e -> TankDuelLockstep.tickInput(latch.next(e.engine, seat)) }
    if (waitLevel(now) != LockstepWaitLevel.none && (out.stalled || out.advanced == 0L)) latch.dropPresses()
    return out
}
