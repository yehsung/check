// 원본: Sources/CheckCore/LockstepSession.swift @ fbf6b878(feat/bump-soccer-1206)
package com.yehsung.aingcheck.core.rules.lockstep

import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerChain
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.sqrt

/*
 * 되감기(rollback) 세션 — 실시간 1:1 공용. 정본 NET.md §2.9(클라 규칙) · §3.6(장). Swift 와 같은 규칙 · 같은 실수 연산 순서다
 * (더하기 · 곱하기 · 나누기 · floor · sqrt 는 IEEE 그대로라 두 기기가 같은 시각에 같은 걸음을 간다 — 골든 `bump-soccer/lockstep` 짝 판).
 * 반올림은 Swift `.rounded()`(0.5 는 0 에서 먼 쪽)와 같게 [roundedHalfAwayFromZero] 만 쓴다. `pow` 는 그리기 어긋남 줄이기에만 쓴다
 * (보이는 것만 — 걸음 · 지문에는 안 들어간다). 그래서 이 파일은 minigame 패키지 밖에 있다(초월함수 자물쇠).
 *
 * · 두 기기가 같은 정수 엔진([LockstepEngine])을 각자 돌리고 입력만 주고받는다. 판정은 확정 상태(두 입력을 다 아는 걸음)로만.
 * · 입력 두 갈래: 0 = 누르고 있기(지연 D, 예측 '마지막 값'), 1 = 새 누름(지연 De, 예측 '없음'). 1…D · 1…De 걸음은 둘 다 0 으로 확정.
 * · 늦게 온 입력도 버리지 않는다. 쓴 예측과 다르면 그 걸음으로 되돌려 지금까지 다시 계산한다.
 * · 지금 걸음 − 확정 걸음 > W 면 앞으로 가지 않는다(멈춤). 0.25초 넘게 막히면 시계도 멈춘다.
 * · 1초(120걸음)마다 확정 상태 지문 → 사슬. 상대 체크포인트와 다르면 [LockstepSession.desyncTick].
 * · '골!' 같은 사건은 확정된 걸음의 것만 `confirmed` 로 내보낸다.
 * 이 파일은 소켓을 모른다. 시계도 받기만 한다: `now` = 판 시작(서버 `start_at`)부터 지난 초.
 *
 * Swift 는 엔진 · 세션이 값 타입이다. Kotlin 은 엔진에 [LockstepEngine.lockstepCopy] 를 두고, 고리에 사본만 넣는다.
 * 사건은 비트(Int)다 — 0 이 '없음', 합은 `or`.
 */

/** 한 자리 한 걸음 입력(두 갈래, 값 0…3). */
data class LockstepTickInput(val held: Int = 0, val edge: Int = 0) {
    companion object {
        val none = LockstepTickInput()
    }
}

/** 그리기 매끄럽게 할 점 하나(pt, 엔진 자리 기준 — 화면 뒤집기 전). */
data class LockstepPoint(val x: Double, val y: Double) {
    companion object {
        val zero = LockstepPoint(0.0, 0.0)
    }
}

/** 되감기 세션이 모는 엔진. 사본([lockstepCopy])은 깊은 복사여야 하고 `==` 는 저장 칸 전부를 견줘야 한다(강제 되감기 시험 ②). */
interface LockstepEngine<E : LockstepEngine<E>> {
    /** 한 걸음. 자리 0(L) · 1(R) 입력. 끝난 판에서는 아무것도 안 바꾼다. 반환: 사건 비트. */
    fun lockstepStep(left: LockstepTickInput, right: LockstepTickInput): Int

    /** 끝난 걸음(진행 중이면 null). */
    val lockstepEndTick: Long?

    fun lockstepFingerprint(): ULong

    /** 되감기로 튄 만큼 매끄럽게 그릴 점들(pt). 순서는 엔진이 정하고 늘 같아야 한다(축구: 공 · 상대 몸). */
    fun lockstepSmoothedPoints(mySide: Int): List<LockstepPoint>

    fun lockstepCopy(): E
}

/** 음성 대조 전용 결함. 앱은 늘 [none]. */
data class LockstepFaults(val disableRollback: Boolean = false, val dropLateBeyond: Long = 0, val flipLocalEvery: Long = 0) {
    companion object {
        val none = LockstepFaults()
    }
}

/** 세션 값. D · De · W · 보내기 빈도는 판 행(서버 `state.net`)이 정본이다. */
data class LockstepConfig(
    val inputDelay: Long,
    val edgeDelay: Long,
    val rollbackMax: Long,
    val sendHz: Long,
    val tickHz: Long = 120,
    val maxTicksPerFrame: Long = 4,
    val maxValuesPerRun: Int = LockstepWireFrame.maxValues,
    val checkpointEvery: Long = 120,
    val checkpointRepeats: Int = 3,
    val stallDilateSeconds: Double = 0.25,
    val syncIntervalSeconds: Double = 0.5,
    val syncMaxSlowPerStep: Long = 3,
    val resyncGapTicks: Long = 60,
    val smoothKeepPer60Hz: Double = 0.7,
    val smoothSnapPoints: Double = 64.0,
    val smoothFastKeepPer60Hz: Double = 0.3,
    val smoothFastUntilPoints: Double = 1.0,
    val remoteHorizonTicks: Long = 1_024,
    val faults: LockstepFaults = LockstepFaults.none,
    /** 입력 장 판(`v`). 1 = 축구(갈래 0 값 0…3), 2 = 탱크(갈래 0 값 0…8191). 다른 판 장은 받지 않는다(12-18). */
    val wireVersion: Long = LockstepWireFrame.version,
) {
    /** 갈래 0 · 1 값 상한(장 판에 따라). */
    val heldMax: Int get() = LockstepWire.heldMax(wireVersion)
    val edgeMax: Int get() = LockstepWire.maxValue

    init {
        require(inputDelay >= 1 && edgeDelay >= inputDelay && rollbackMax >= 1 && sendHz >= 1) { "되감기 값이 범위 밖" }
    }

    /** 걸음 상태를 들고 있는 고리 칸 수(W + 한 프레임 앞으로 + 여유). */
    val ringSize: Int get() = (rollbackMax + maxTicksPerFrame + 8).toInt()

    companion object {
        /** NET 추천 값(D4 · De8 · W20 · 30Hz). */
        val standard = LockstepConfig(4, 8, 20, 30)

        /** 판 행 `state.net` → 설정. 없거나 범위 밖이면 null. 범위: D 1…30 · De D…40 · W 1…64 · 보내기 1…120Hz. */
        fun matchRow(inputDelay: Long?, edgeDelay: Long?, rollbackMax: Long?, sendHz: Long?): LockstepConfig? {
            if (inputDelay == null || edgeDelay == null || rollbackMax == null || sendHz == null) return null
            if (inputDelay !in 1L..30L || edgeDelay !in inputDelay..40L || rollbackMax !in 1L..64L || sendHz !in 1L..120L) return null
            return LockstepConfig(inputDelay, edgeDelay, rollbackMax, sendHz)
        }
    }
}

/** 왕복 → 입력 지연 D · De 를 고르는 값(게임마다). 축구 120Hz = D 4…10 · De D+4 · 깊이 12, 탱크 60Hz = D 2…5 · De D+2 · 깊이 6. */
data class LockstepDelayPolicy(val minInputDelay: Long, val maxInputDelay: Long, val edgeExtra: Long, val targetDepth: Long) {
    companion object {
        val soccer = LockstepDelayPolicy(minInputDelay = 4, maxInputDelay = 10, edgeExtra = 4, targetDepth = 12)
        val tank = LockstepDelayPolicy(minInputDelay = 2, maxInputDelay = 5, edgeExtra = 2, targetDepth = 6)
    }
}

/** 준비 때 잰 왕복으로 D · De 고르기(서버와 같은 정수 식). */
object LockstepDelays {
    const val minInputDelay: Long = 4
    const val maxInputDelay: Long = 10
    const val edgeExtra: Long = 4
    const val targetDepth: Long = 12
    const val slowLinkRTTMs: Long = 300

    /** (D, De). */
    fun choose(rttP90Ms: Long, sendHz: Long = 30, tickHz: Long = 120, policy: LockstepDelayPolicy = LockstepDelayPolicy.soccer): Pair<Long, Long> {
        val rtt = minOf(maxOf(0L, rttP90Ms), 60_000L)
        val num = (rtt * sendHz + 1_000) * tickHz
        val den = 2_000 * sendHz
        val need = (num + den - 1) / den
        val d = minOf(maxOf(need - policy.targetDepth, policy.minInputDelay), policy.maxInputDelay)
        return d to d + policy.edgeExtra
    }

    /** 핑 왕복 표본 → p90(오름차순 `samples[int(0.9·n) − 1]`, 한 개면 그것). 없으면 null. */
    fun p90(samplesMs: List<Long>): Long? {
        if (samplesMs.isEmpty()) return null
        val sorted = samplesMs.sorted()
        val i = maxOf(0, sorted.size * 9 / 10 - 1)
        return sorted[i]
    }

    fun isSlowLink(rttP90Ms: Long): Boolean = rttP90Ms > slowLinkRTTMs
}

/** 서버 `start_at_ms` → 이 기기 시계로 본 '판 시작부터 지난 초'. */
class LockstepStartClock(startAtMs: Long, serverNowMs: Long, receivedAt: Double, roundTrip: Double) {
    val localStart: Double

    init {
        val serverAtReceive = serverNowMs.toDouble() / 1_000 + maxOf(0.0, roundTrip) / 2
        val offset = serverAtReceive - receivedAt
        localStart = startAtMs.toDouble() / 1_000 - offset
    }

    fun seconds(localNow: Double): Double = localNow - localStart
}

/** 기다림 표시 단계(0.3초 작은 표시 · 1.5초 가림막). */
enum class LockstepWaitLevel(val rawValue: Int) {
    none(0), hint(1), curtain(2);

    companion object {
        const val hintSeconds: Double = 0.3
        const val curtainSeconds: Double = 1.5
        const val awayGapSeconds: Double = 4.0
        const val awayGraceSeconds: Double = 3.0

        /** 틈 하나(초)가 서버 식으로 몇 초 자리 비움인가. */
        fun serverAway(gap: Double): Double = if (gap > awayGapSeconds) gap - awayGraceSeconds else 0.0
    }
}

/** 프레임 한 번의 결과. */
class LockstepFrameOutput {
    /** 이번에 확정된 걸음의 (걸음, 사건 비트) — 사건 있는 걸음만. */
    val confirmed: MutableList<Pair<Long, Int>> = mutableListOf()
    /** 이번에 앞으로 새로 계산한 걸음들의 사건 합(예측). */
    var predicted: Int = 0
    var outgoing: LockstepWireFrame? = null
    var rollbackDepth: Long = 0
    var advanced: Long = 0
    var stalled: Boolean = false
}

/** 판 끝 확정 보고(서버 `final` 의 재료). */
class LockstepFinal<E : LockstepEngine<E>>(
    val endTick: Long,
    val fingerprint: ULong,
    val chain: ULong,
    val checkpointCount: Int,
    val state: E,
    val lateP50: Long?,
    val lateP95: Long?,
    val rttMs: Long?,
)

/** 세션이 잰 값(로그 · 운영 숫자 · 모의 시험). */
class LockstepStats {
    var frames = 0
    var rollbacks = 0
    var rollbackTicks = 0L
    var maxRollbackDepth = 0L
    var forwardTicks = 0L
    var stallFrames = 0
    var longestStallSeconds = 0.0
    var framesSent = 0
    var framesReceived = 0
    var foreignFrames = 0
    var overflowFrames = 0
    var beyondHorizon = 0
    var droppedLate = 0
    var maxPop = 0.0
    var popsOver8 = 0
    var desyncs = 0
    val rollbackDepthCounts: MutableList<Int> = mutableListOf()

    /** 되감기 깊이 백분위(오름차순 ⌈p·n/100⌉ 번째). 되감기가 없으면 null. */
    fun rollbackDepthPercentile(p: Int): Long? {
        val n = rollbackDepthCounts.sum()
        if (n <= 0) return null
        val need = maxOf(1, (p * n + 99) / 100)
        var acc = 0
        for ((depth, c) in rollbackDepthCounts.withIndex()) {
            acc += c
            if (acc >= need) return depth.toLong()
        }
        return (rollbackDepthCounts.size - 1).toLong()
    }
}

/** 내 입력 한 갈래(보낸 값 그대로). */
class LockstepLocalStream(val delay: Long) {
    /** 칸 = 걸음(0 칸은 안 씀). */
    val values: MutableList<Int> = MutableList(delay.toInt() + 1) { 0 }
    var hi: Long = delay
        private set
    var peerAck: Long = 0

    internal fun append(tick: Long, v: Int) {
        check(tick == hi + 1) { "내 입력은 걸음 순서대로만 정한다" }
        values += v
        hi = tick
    }

    fun value(tick: Long): Int = if (tick in 1..hi) values[tick.toInt()] else 0
}

/** 상대 입력 한 갈래. */
class LockstepRemoteStream(val delay: Long, val holdsLast: Boolean) {
    /** −1 = 아직 모름. */
    private val values: MutableList<Int> = MutableList(delay.toInt() + 1) { if (it == 0) -1 else 0 }
    var contig: Long = delay
        private set
    var maxKnown: Long = delay
        private set

    fun known(t: Long): Int? {
        if (t < 1 || t >= values.size) return null
        val v = values[t.toInt()]
        return if (v < 0) null else v
    }

    /** 예측: 누르고 있기는 k 앞에서 아는 가장 늦은 값, 새 누름은 0. */
    fun predict(k: Long): Int {
        if (!holdsLast) return 0
        var t = minOf(maxKnown, k - 1)
        while (t > 0 && values[t.toInt()] < 0) t -= 1
        return if (t > 0) values[t.toInt()] else 0
    }

    fun value(k: Long): Int = known(k) ?: predict(k)

    val slotCount: Int get() = values.size

    /** 처음 아는 값이면 적고 true. */
    internal fun store(t: Long, v: Int): Boolean {
        if (t < 1) return false
        while (values.size <= t) values += -1
        if (values[t.toInt()] >= 0) return false
        values[t.toInt()] = v
        if (t > maxKnown) maxKnown = t
        while (contig + 1 < values.size && values[(contig + 1).toInt()] >= 0) contig += 1
        return true
    }
}

/** 한 기기의 되감기 세션. 소켓 · 타이머 · 화면은 바깥이 쥐고, 이 값에 [frame] 을 부른다. */
class LockstepSession<E : LockstepEngine<E>>(start: E, val side: Int, val config: LockstepConfig = LockstepConfig.standard) {
    init {
        require(side == 0 || side == 1) { "자리는 0 · 1" }
    }

    val peerSide: Int get() = 1 - side

    /** 예측 상태(걸음 [tick] 까지 계산 — 그리기는 이것). 바깥은 읽기만 한다. */
    var engine: E = start.lockstepCopy()
        private set
    var tick: Long = 0
        private set
    var confirmedTick: Long = 0
        private set

    val localHeld = LockstepLocalStream(config.inputDelay)
    val localEdge = LockstepLocalStream(config.edgeDelay)
    val remoteHeld = LockstepRemoteStream(config.inputDelay, holdsLast = true)
    val remoteEdge = LockstepRemoteStream(config.edgeDelay, holdsLast = false)

    private val ringSize = config.ringSize
    private val ring: MutableList<E> = MutableList(ringSize) { start.lockstepCopy() }
    private val ringEvents = IntArray(ringSize)
    private val ringTick = LongArray(ringSize) { -1L }.also { it[0] = 0 }
    private val usedHeld: MutableList<Int> = mutableListOf(0)
    private val usedEdge: MutableList<Int> = mutableListOf(0)
    private var rollbackFrom: Long? = null

    // 시간 맞추기
    private var slow: Long = 0
    private var lastSyncAt = Double.NEGATIVE_INFINITY
    private var stallSince: Double? = null
    private var lastFrameAt: Double? = null

    // 보내기 · 받기
    private var seq: Long = 0
    private val sentSeq = LongArray(256) { -1L }
    private val sentAtTime = DoubleArray(256)
    private var nextSendAt: Double? = null
    var lastPeerSeq: Long = -1
        private set
    private var lastPeerRecvAt: Double? = null
    private var peerCur: Long = 0
    private var peerCurAt: Double = 0.0
    private var peerLead: Double = 0.0
    /** 왕복 어림(초, 지수 평균 7/8). */
    var rtt: Double? = null
        private set

    // 체크포인트 · 사슬
    val chain = BumpSoccerChain()
    var lastCheckpoint: LockstepCheckpoint? = null
        private set
    private val myCheckpoints = HashMap<Long, ULong>()
    private val peerCheckpoints = HashMap<Long, ULong>()
    private var checkpointRepeatsLeft = 0
    var desyncTick: Long? = null
        private set

    var final: LockstepFinal<E>? = null
        private set

    // 그리기 매끄럽게
    var smoothOffsets: MutableList<LockstepPoint> = mutableListOf()
        private set
    var smoothFast: MutableList<Boolean> = mutableListOf()
        private set

    // 자리 비움 어림(판정은 서버 — 화면 N 어림용)
    private data class Gap(val from: Double, val to: Double)

    private var linkUp = true
    private var linkDownSince: Double? = null
    private var peerQuietSince: Double? = null
    private var awayMe: Double = 0.0
    private var meGap: Gap? = null
    private var awayPeer: Double = 0.0
    private var lastResume: Double? = null

    // 늦음(갈래 0, 걸음): 칸 = 늦음 + LATE_OFFSET
    private val lateCounts = IntArray(1_280)
    private var lateTotal = 0

    val stats = LockstepStats()

    // 읽기

    /** 확정 상태(걸음 [confirmedTick] 뒤)의 사본. */
    val confirmedState: E get() = state(confirmedTick).lockstepCopy()

    /** 판 끝이 확정됐고 상대도 내 입력을 끝 걸음까지 받았다 — 장 보내기를 멈춰도 된다. */
    val isPeerCaughtUp: Boolean
        get() {
            val f = final ?: return false
            return minOf(localHeld.peerAck, localEdge.peerAck) >= f.endTick
        }

    val remoteContig: Long get() = minOf(remoteHeld.contig, remoteEdge.contig)

    val retainedSlots: Int
        get() = localHeld.values.size + localEdge.values.size + remoteHeld.slotCount + remoteEdge.slotCount + usedHeld.size + usedEdge.size +
            ring.size + myCheckpoints.size + peerCheckpoints.size

    /** 다가오는 새 누름(준비 동작 그림): (걸음, 값) 오름차순. */
    fun upcomingEdges(seat: Int): List<Pair<Long, Int>> {
        val out = mutableListOf<Pair<Long, Int>>()
        if (seat == side) {
            if (localEdge.hi <= tick) return out
            for (t in (tick + 1)..localEdge.hi) if (localEdge.value(t) != 0) out += t to localEdge.value(t)
        } else {
            if (remoteEdge.maxKnown <= tick) return out
            for (t in (tick + 1)..remoteEdge.maxKnown) {
                val v = remoteEdge.known(t)
                if (v != null && v != 0) out += t to v
            }
        }
        return out
    }

    fun waitLevel(now: Double): LockstepWaitLevel {
        if (final != null) return LockstepWaitLevel.none
        val since = stallSince ?: return LockstepWaitLevel.none
        val d = now - since
        if (d >= LockstepWaitLevel.curtainSeconds) return LockstepWaitLevel.curtain
        if (d >= LockstepWaitLevel.hintSeconds) return LockstepWaitLevel.hint
        return LockstepWaitLevel.none
    }

    val lastResumeAt: Double? get() = lastResume

    /** 자리 비움 어림(초) — 틈마다 서버 식으로 센다(L3). */
    fun awaySeconds(seat: Int, now: Double): Double {
        if (seat == side) {
            var t = awayMe
            var open = meGap
            val s = linkDownSince
            if (s != null) {
                val a = maxOf(s, 0.0)
                val g = open
                if (g != null && a <= g.to) {
                    open = Gap(minOf(g.from, a), maxOf(g.to, now))
                } else {
                    if (g != null) t += LockstepWaitLevel.serverAway(g.to - g.from)
                    open = if (now > a) Gap(a, now) else null
                }
            }
            val g = open
            if (g != null) t += LockstepWaitLevel.serverAway(g.to - g.from)
            return t
        }
        var t = awayPeer
        if (linkUp && final == null) t += LockstepWaitLevel.serverAway(now - peerQuietBase)
        return t
    }

    private val peerQuietBase: Double get() = maxOf(peerQuietSince ?: 0.0, 0.0)

    private fun foldPeerQuiet(until: Double) {
        if (linkUp && final == null) awayPeer += LockstepWaitLevel.serverAway(until - peerQuietBase)
        peerQuietSince = maxOf(peerQuietSince ?: until, until)
    }

    private fun addAwayMe(from: Double, to: Double) {
        val s = maxOf(from, 0.0)
        if (to <= s) return
        val g = meGap
        if (g != null && s <= g.to) {
            meGap = Gap(minOf(g.from, s), maxOf(g.to, to))
            return
        }
        if (g != null) awayMe += LockstepWaitLevel.serverAway(g.to - g.from)
        meGap = Gap(s, to)
    }

    fun peerSilence(now: Double): Double? = lastPeerRecvAt?.let { now - it }

    /** 내 연결(판 채널) 상태를 알린다 — 끊긴 동안은 내 자리 비움으로 어림한다. */
    fun setLink(up: Boolean, now: Double) {
        if (up == linkUp) return
        if (up) {
            linkUp = true
            linkDownSince?.let { addAwayMe(it, now) }
            linkDownSince = null
            peerQuietSince = now
        } else {
            foldPeerQuiet(now)
            linkUp = false
            linkDownSince = now
        }
    }

    /** 지금까지의 사슬(하트비트 `p_chk_tick` · `p_chain`). */
    val chainSoFar: Pair<Long, ULong>? get() = lastCheckpoint?.let { it.tick to chain.value }

    fun latePercentile(p: Int): Long? {
        if (lateTotal <= 0) return null
        val need = (lateTotal * p + 99) / 100
        var acc = 0
        for ((i, c) in lateCounts.withIndex()) {
            acc += c
            if (acc >= maxOf(1, need)) return (i - LATE_OFFSET).toLong()
        }
        return (lateCounts.size - 1 - LATE_OFFSET).toLong()
    }

    // 받기

    /** 상대 장 하나를 받는다(되감기는 다음 [frame] 에서). 내 자리에서 온 장 · 모양이 틀린 장은 무시. */
    fun receive(f: LockstepWireFrame, now: Double) {
        if (f.side != peerSide.toLong() || f.acks.size != 2) {
            stats.foreignFrames += 1
            return
        }
        if (f.wireVersion != config.wireVersion) {   // 다른 게임 · 다른 판 장(토픽이 갈라 두지만 한 번 더)
            stats.foreignFrames += 1
            return
        }
        stats.framesReceived += 1
        if (f.seq > lastPeerSeq) {
            foldPeerQuiet(now)
            lastPeerSeq = f.seq
            lastPeerRecvAt = now
            peerCur = f.cur
            peerCurAt = now
            val w = config.rollbackMax.toDouble()
            peerLead = minOf(maxOf(f.lead10.toDouble() / 10, -w), w)
        }
        if (f.echo >= 0) {
            val i = (f.echo % sentSeq.size).toInt()
            if (sentSeq[i] == f.echo) {
                val sample = maxOf(0.0, now - sentAtTime[i] - f.holdMs.toDouble() / 1_000)
                rtt = rtt?.let { it * 0.875 + sample * 0.125 } ?: sample
            }
        }
        localHeld.peerAck = maxOf(localHeld.peerAck, minOf(f.acks[0], localHeld.hi))
        localEdge.peerAck = maxOf(localEdge.peerAck, minOf(f.acks[1], localEdge.hi))
        apply(f.held, 0)
        apply(f.edge, 1)
        val k = f.checkpoint
        if (k != null && peerCheckpoints[k.tick] == null) {
            peerCheckpoints[k.tick] = k.fingerprint
            val mine = myCheckpoints[k.tick]
            if (mine != null && mine != k.fingerprint && desyncTick == null) {
                desyncTick = k.tick
                stats.desyncs += 1
            }
        }
    }

    private fun apply(run: LockstepWireRun, stream: Int) {
        for ((j, raw) in run.values.withIndex()) {
            val t = run.start + j
            val v = minOf(raw, if (stream == 0) config.heldMax else config.edgeMax)
            val isKnown = if (stream == 0) remoteHeld.known(t) != null else remoteEdge.known(t) != null
            if (t < 1 || isKnown) continue
            if (t > tick + config.remoteHorizonTicks) {
                stats.beyondHorizon += 1
                continue
            }
            if (config.faults.dropLateBeyond > 0 && t < tick - config.faults.dropLateBeyond) {
                stats.droppedLate += 1
                val used = if (t <= tick) (if (stream == 0) usedHeld[t.toInt()] else usedEdge[t.toInt()]) else null
                val fake = used ?: (if (stream == 0) remoteHeld.predict(t) else remoteEdge.predict(t))
                if (stream == 0) remoteHeld.store(t, fake) else remoteEdge.store(t, fake)
                continue
            }
            if (stream == 0) {
                remoteHeld.store(t, v)
                val late = maxOf(minOf(tick - t, (lateCounts.size - 1 - LATE_OFFSET).toLong()), (-LATE_OFFSET).toLong()).toInt()
                lateCounts[late + LATE_OFFSET] += 1
                lateTotal += 1
            } else {
                remoteEdge.store(t, v)
            }
            if (t <= tick && !config.faults.disableRollback) {
                val used = if (stream == 0) usedHeld[t.toInt()] else usedEdge[t.toInt()]
                if (used != v) rollbackFrom = minOf(rollbackFrom ?: t, t)
            }
        }
    }

    // 한 프레임

    /**
     * 화면 프레임마다 한 번. 받은 장 → 되감기 → 시간 맞추기 · 앞으로 → 확정(사건 · 체크포인트 · 끝) → 보내기.
     * [local] 은 앞으로 가는 걸음마다 불린다(걸음 k, k 직전 예측 상태) → 그 순간 내 입력. 걸음이 0개인 프레임에는 불리지 않는다.
     */
    fun frame(now: Double, inbox: List<LockstepWireFrame> = emptyList(), local: (Long, E) -> LockstepTickInput): LockstepFrameOutput {
        val out = LockstepFrameOutput()
        stats.frames += 1
        val last = lastFrameAt
        if (last != null) {
            val dt = now - last
            if (dt > LockstepWaitLevel.curtainSeconds) {
                addAwayMe(last, now)
                foldPeerQuiet(last)
                peerQuietSince = now
            }
            if (dt > 0) decaySmoothing(dt)
        }
        lastFrameAt = now
        for (f in inbox) receive(f, now)

        // 1) 되감기
        val k0 = rollbackFrom
        if (k0 != null) {
            rollbackFrom = null
            if (final == null && k0 <= tick) out.rollbackDepth = rollback(k0)
        }

        // 2) 시간 맞추기 · 앞으로
        if (final == null) advance(now, local, out)

        // 3) 확정
        confirm(out)

        // 4) 그리기 어긋남이 너무 크면 빠르게 따라붙기(L2)
        val snap = config.smoothSnapPoints
        for (i in smoothOffsets.indices) {
            val o = smoothOffsets[i]
            if (o.x * o.x + o.y * o.y > snap * snap) smoothFast[i] = true
        }

        // 5) 보내기(시간 기준)
        if (shouldSend(now)) out.outgoing = makeFrame(now)
        return out
    }

    private fun state(k: Long): E {
        val i = (k % ringSize).toInt()
        check(ringTick[i] == k) { "되감기 고리에 걸음 $k 상태가 없다(W 밖)" }
        return ring[i]
    }

    private fun rollback(k0: Long): Long {
        val pre = engine.lockstepSmoothedPoints(side)
        engine = state(k0 - 1).lockstepCopy()
        for (k in k0..tick) stepTick(k)
        val depth = tick - k0 + 1
        stats.rollbacks += 1
        stats.rollbackTicks += depth
        stats.maxRollbackDepth = maxOf(stats.maxRollbackDepth, depth)
        val di = depth.toInt()
        while (stats.rollbackDepthCounts.size <= di) stats.rollbackDepthCounts += 0
        stats.rollbackDepthCounts[di] += 1
        val post = engine.lockstepSmoothedPoints(side)
        if (smoothOffsets.size != post.size) {
            smoothOffsets = MutableList(post.size) { LockstepPoint.zero }
            smoothFast = MutableList(post.size) { false }
        }
        for (i in 0 until minOf(pre.size, post.size)) {
            val o = smoothOffsets[i]
            smoothOffsets[i] = LockstepPoint(o.x + (pre[i].x - post[i].x), o.y + (pre[i].y - post[i].y))
        }
        if (pre.isNotEmpty() && post.isNotEmpty()) {
            val a = pre[0]
            val b = post[0]
            val d = sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
            stats.maxPop = maxOf(stats.maxPop, d)
            if (d > 8) stats.popsOver8 += 1
        }
        return depth
    }

    private fun decaySmoothing(dt: Double) {
        if (smoothOffsets.isEmpty()) return
        val keep = config.smoothKeepPer60Hz.pow(dt * 60)
        val fastKeep = config.smoothFastKeepPer60Hz.pow(dt * 60)
        val until = config.smoothFastUntilPoints
        for (i in smoothOffsets.indices) {
            val k = if (smoothFast[i]) fastKeep else keep
            val o = LockstepPoint(smoothOffsets[i].x * k, smoothOffsets[i].y * k)
            smoothOffsets[i] = o
            if (smoothFast[i] && o.x * o.x + o.y * o.y < until * until) smoothFast[i] = false
        }
    }

    /** 걸음 k 하나(쓴 상대 입력을 적고, 상태 · 사건을 고리에). */
    private fun stepTick(k: Long): Int {
        val rh = remoteHeld.value(k)
        val re = remoteEdge.value(k)
        val ki = k.toInt()
        if (ki < usedHeld.size) {
            usedHeld[ki] = rh
            usedEdge[ki] = re
        } else {
            check(ki == usedHeld.size) { "걸음은 하나씩" }
            usedHeld += rh
            usedEdge += re
        }
        var mine = LockstepTickInput(localHeld.value(k), localEdge.value(k))
        if (config.faults.flipLocalEvery > 0 && side == 0 && k % config.faults.flipLocalEvery == 0L) {
            mine = mine.copy(held = mine.held xor 1)
        }
        val theirs = LockstepTickInput(rh, re)
        val ev = if (side == 0) engine.lockstepStep(mine, theirs) else engine.lockstepStep(theirs, mine)
        val i = (k % ringSize).toInt()
        ring[i] = engine.lockstepCopy()
        ringEvents[i] = ev
        ringTick[i] = k
        return ev
    }

    private fun advance(now: Double, local: (Long, E) -> LockstepTickInput, out: LockstepFrameOutput) {
        val hz = config.tickHz.toDouble()
        var target = floor(now * hz).toLong() - slow
        val rtt = rtt
        if (rtt != null && now - lastSyncAt > config.syncIntervalSeconds) {
            val estPeer = peerCur.toDouble() + (now - peerCurAt + rtt / 2) * hz
            val myLead = tick.toDouble() - estPeer
            val diff = (myLead - peerLead) / 2
            if (diff >= 1) {
                val n = minOf(diff.toLong(), config.syncMaxSlowPerStep)
                slow += n
                target -= n
                lastSyncAt = now
            }
        }
        if (target - tick > config.resyncGapTicks) {
            slow += target - tick - 2
            target = tick + 2
        }
        var stalled = false
        while (tick < target && out.advanced < config.maxTicksPerFrame) {
            val k = tick + 1
            if (k - remoteContig > config.rollbackMax) {
                stalled = true
                break
            }
            val inp = local(k, engine)
            localHeld.append(k + config.inputDelay, minOf(inp.held, config.heldMax))
            localEdge.append(k + config.edgeDelay, minOf(inp.edge, config.edgeMax))
            out.predicted = out.predicted or stepTick(k)
            tick = k
            out.advanced += 1
        }
        stats.forwardTicks += out.advanced
        out.stalled = stalled
        if (stalled) {
            stats.stallFrames += 1
            if (stallSince == null) stallSince = now
            val s = stallSince
            if (s != null && now - s >= config.stallDilateSeconds) slow += maxOf(0L, target - tick)
        } else if (out.advanced > 0) {
            // 멈춤은 한 걸음이라도 실제로 나아간 프레임에서만 풀린다(120Hz · 144Hz 화면의 0걸음 프레임은 멈춤을 그대로 둔다).
            val s = stallSince
            if (s != null) {
                val d = now - s
                stats.longestStallSeconds = maxOf(stats.longestStallSeconds, d)
                if (d >= LockstepWaitLevel.curtainSeconds) lastResume = now
                stallSince = null
            }
        }
    }

    private fun confirm(out: LockstepFrameOutput) {
        if (final != null) return
        val newConf = minOf(remoteContig, tick)
        if (newConf <= confirmedTick) return
        var k = confirmedTick + 1
        while (k <= newConf) {
            val st = state(k)
            val ev = ringEvents[(k % ringSize).toInt()]
            if (ev != 0) out.confirmed += k to ev
            val end = st.lockstepEndTick
            if (k % config.checkpointEvery == 0L && (end == null || k <= end)) {
                val fp = st.lockstepFingerprint()
                chain.add(fp)
                lastCheckpoint = LockstepCheckpoint(k, fp)
                myCheckpoints[k] = fp
                checkpointRepeatsLeft = config.checkpointRepeats
                val theirs = peerCheckpoints[k]
                if (theirs != null && theirs != fp && desyncTick == null) {
                    desyncTick = k
                    stats.desyncs += 1
                }
            }
            if (final == null && end != null && end <= k) {
                final = LockstepFinal(
                    endTick = end, fingerprint = st.lockstepFingerprint(), chain = chain.value, checkpointCount = chain.count,
                    state = st.lockstepCopy(), lateP50 = latePercentile(50), lateP95 = latePercentile(95),
                    rttMs = rtt?.let { roundedHalfAwayFromZero(it * 1_000).toLong() },
                )
                confirmedTick = k
                return
            }
            k += 1
        }
        confirmedTick = newConf
    }

    // 보내기

    private fun shouldSend(now: Double): Boolean {
        val period = 1 / config.sendHz.toDouble()
        val next = nextSendAt
        if (next == null) {
            nextSendAt = now + period
            return true
        }
        if (now < next - 0.0005) return false
        var n = next + period
        if (n <= now) n = now + period
        nextSendAt = n
        return true
    }

    private fun run(s: LockstepLocalStream, ack: Long): Pair<LockstepWireRun, Boolean> {
        val start = maxOf(ack + 1, 1L)
        var hi = s.hi
        var overflow = false
        if (hi - start + 1 > config.maxValuesPerRun) {
            hi = start + config.maxValuesPerRun - 1
            overflow = true
        }
        val values = if (start <= hi) (start..hi).map { s.value(it) } else emptyList()
        return LockstepWireRun(start, values) to overflow
    }

    /** 내 앞섬(걸음): 지금 걸음 − 어림한 상대 걸음. 왕복을 모르면 0. */
    fun myLead(now: Double): Double {
        val rtt = rtt ?: return 0.0
        return tick.toDouble() - (peerCur.toDouble() + (now - peerCurAt + rtt / 2) * config.tickHz.toDouble())
    }

    private fun makeFrame(now: Double): LockstepWireFrame {
        val (held, o0) = run(localHeld, localHeld.peerAck)
        val (edge, o1) = run(localEdge, localEdge.peerAck)
        if (o0 || o1) stats.overflowFrames += 1
        seq += 1
        val si = (seq % sentSeq.size).toInt()
        sentSeq[si] = seq
        sentAtTime[si] = now
        val lead10 = minOf(maxOf(roundedHalfAwayFromZero(myLead(now) * 10), -10_000.0), 10_000.0).toLong()
        val hold = lastPeerRecvAt?.let { roundedHalfAwayFromZero(minOf(maxOf((now - it) * 1_000, 0.0), 600_000.0)).toLong() } ?: 0L
        var cp: LockstepCheckpoint? = null
        val lastCp = lastCheckpoint
        if (checkpointRepeatsLeft > 0 && lastCp != null) {
            cp = lastCp
            checkpointRepeatsLeft -= 1
        }
        stats.framesSent += 1
        return LockstepWireFrame(
            side = side.toLong(), seq = seq, cur = tick, lead10 = lead10, echo = lastPeerSeq,
            holdMs = if (lastPeerSeq >= 0) hold else 0, acks = listOf(remoteHeld.contig, remoteEdge.contig),
            held = held, edge = edge, checkpoint = cp, wireVersion = config.wireVersion,
        )
    }

    private companion object {
        const val LATE_OFFSET: Int = 256
    }
}
