// 원본: Sources/CheckCore/LockstepPing.swift @ 4cec2889(ios-soccer-1206) + 맥 5dbb33d8(12-08 — 참을성 시계는 상대 핑을 처음 받은 때부터) — Android
//
// 준비 전 왕복 재기(계약 §6-2 "판 채널에 붙어 핑 10번(broadcast 메아리)" → 준비 보고 `p_rtt_ms` = 왕복 p90).
// broadcast 는 `self:false` 라 내 장이 나에게 돌아오지 않는다 — 메아리는 **상대가** 실어 준다. 입력 장 v1 모양(`in`) 그대로 '빈 장'을 핑으로 쓴다:
//   핑 = {s: 내 자리, q: 핑 번호(1부터), c: 0, m: 0, e: 받은 상대 핑 번호(없으면 −1), h: 그 뒤 ms, a: [0, 0], g: 빈 두 갈래}
// **받은 끝 `a` 가 [0, 0]** 인 장은 핑이다 — 세션 장은 받은 끝이 언제나 D · De(≥ 4) 이상이라 섞이지 않는다. 핑은 세션에 넣지 않는다.
// 표본 = 지금 − 그 핑을 보낸 때 − h(상대가 들고 있던 시간). 10개 모이면 p90 으로 준비를 낸다. 판이 서기 전까지는 다 모은 뒤에도 느리게 계속 보낸다.
// 참을성 시계(8초)는 **상대 핑을 처음 받은 때** 연다(12-08). 상대가 늦게 들어온 시간은 참을성을 깎지 않는다. 상대가 끝내 안 보이면 준비를
// 내지 않는다(서버 30초 준비 안 함 — 판돈은 돌려준다).
package com.yehsung.aingcheck.core.stores.lockstep

import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import com.yehsung.aingcheck.core.rules.lockstep.LockstepDelays
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireRun

/** [wireVersion] = 핑 장의 판(축구 1 · 탱크 2 — 세션 장과 같은 판으로 보낸다). */
class LockstepPinger(side: Int, val wireVersion: Long = LockstepWireFrame.version) {
    val side: Long = side.toLong()
    var seq: Long = 0
        private set
    val samplesMs: MutableList<Long> = mutableListOf()

    /** 보낸 핑 시각(q → 초). */
    private val sentAt = LinkedHashMap<Long, Double>()

    /** 마지막으로 받은 상대 핑 번호 · 받은 때. */
    private var lastPeerSeq: Long = -1
    private var lastPeerAt: Double? = null
    private var nextSendAt: Double? = null

    /**
     * 참을성 시계를 연 때 = 상대 핑을 처음 받은 때(12-08). 핑은 판 채널에 붙어 있어야만 받으니 '내가 붙음'도 함께 뜻한다.
     * 옛 시계는 내 첫 핑부터 셌다 — 내가 먼저 붙고 상대가 7초 뒤 들어오면 1초 만에 메아리 없음(8000)으로 준비해 멀쩡한 연결에 느린 연결 카드가 섰다.
     */
    var startedAt: Double? = null
        private set

    val isComplete: Boolean get() = samplesMs.size >= SAMPLES_WANTED

    /** 준비에 실을 왕복(ms) — 10개 모였거나 상대가 보인 뒤 참을성이 다 됐을 때만. 아니면 null(더 기다린다). */
    fun readyRTT(now: Double): Long? {
        if (isComplete) return LockstepDelays.p90(samplesMs) ?: FALLBACK_RTT_MS
        val started = startedAt ?: return null
        if (now - started < PATIENCE_SECONDS) return null
        return LockstepDelays.p90(samplesMs) ?: FALLBACK_RTT_MS
    }

    /** 보낼 핑(때가 아니면 null). */
    fun next(now: Double): LockstepWireFrame? {
        val due = nextSendAt
        if (due != null && now < due - 0.0005) return null
        nextSendAt = now + if (isComplete) IDLE_INTERVAL else INTERVAL
        seq += 1
        sentAt[seq] = now
        if (sentAt.size > 64) sentAt.keys.minOrNull()?.let { sentAt.remove(it) }
        val hold = lastPeerAt?.let { roundedHalfAwayFromZero(minOf(maxOf((now - it) * 1_000, 0.0), 600_000.0)).toLong() } ?: 0L
        val empty = LockstepWireRun(1, emptyList())
        return LockstepWireFrame(
            side = side, seq = seq, cur = 0, lead10 = 0, echo = lastPeerSeq, holdMs = if (lastPeerSeq >= 0) hold else 0,
            acks = listOf(0, 0), held = empty, edge = empty, wireVersion = wireVersion,
        )
    }

    /**
     * 상대 핑 하나(내 자리에서 온 장 · 핑 아닌 장은 무시). 메아리는 **마지막으로 받은** 상대 번호다(가장 큰 번호가 아니라 — 상대가 판 전에
     * 앱을 다시 켜면 핑 번호가 1 부터 다시 시작한다). 같은 번호 두 번은 처음 받은 때를 둔다.
     */
    fun receive(f: LockstepWireFrame, now: Double) {
        if (!isPing(f) || f.side != 1 - side || f.wireVersion != wireVersion) return
        if (startedAt == null) startedAt = now
        if (f.seq != lastPeerSeq) {
            lastPeerSeq = f.seq
            lastPeerAt = now
        }
        if (f.echo >= 1) {
            val at = sentAt.remove(f.echo) ?: return
            val ms = roundedHalfAwayFromZero((now - at) * 1_000 - f.holdMs.toDouble()).toLong()
            samplesMs += minOf(maxOf(ms, 0L), 60_000L)
        }
    }

    companion object {
        /** 준비에 쓰는 표본 수(계약 §6-2). */
        const val SAMPLES_WANTED = 10

        /** 핑 간격(초) — 모으는 동안 · 다 모은 뒤. */
        const val INTERVAL: Double = 0.1
        const val IDLE_INTERVAL: Double = 0.25

        /** 상대 핑을 처음 받고 이만큼 지나도 10개가 안 모이면 모인 것으로 낸다(하나도 없으면 [FALLBACK_RTT_MS]). */
        const val PATIENCE_SECONDS: Double = 8.0

        /**
         * 표본이 하나도 없을 때 준비에 싣는 왕복(ms) — 상대가 보인 뒤 8초 동안 메아리가 하나도 안 왔으니 왕복은 적어도 8초다(느린 연결로 보고 경고).
         * 잰 값이 아니라 느린 연결 카드는 이 값에 'ms' 대신 '응답이 없어요' 를 쓴다(12-08). 계약 범위 0~60000 안.
         */
        const val FALLBACK_RTT_MS: Long = 8_000

        /** 핑 장인가(받은 끝 [0, 0]). */
        fun isPing(f: LockstepWireFrame): Boolean = f.acks.size == 2 && f.acks[0] == 0L && f.acks[1] == 0L
    }
}
