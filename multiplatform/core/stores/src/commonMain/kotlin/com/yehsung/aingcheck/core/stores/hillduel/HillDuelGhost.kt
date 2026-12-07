// 원본: Sources/CheckCore/HillDuelGhost.swift @ bb540cd4(feat/hill-drive-1206) — Android
//
// 아잉 언덕 드라이브 1:1 — 상대 **유령 차** 재생(설계서 §9.3 · 계약 §7 · 규칙 9). 시계를 바깥에서 받는 순수 값 묶음이라 시험이 시계를 쥐고 두드린다.
//  · 받은 프레임(200ms마다 한 장)을 걸음(`t`) 순으로 쌓고, 재생 머리(상대 걸음 단위)를 화면 시간으로 민다.
//  · 머리의 목표 = 최신 프레임 걸음 + (지금 − 도착) × 120 − **30걸음(250ms 늦춤)**. 늦춘 만큼 프레임 두 장 사이를 늘 보간할 수 있다.
//  · 머리가 목표보다 3걸음 넘게 뒤면 1.5배로 따라잡고, 앞서면 0.5배로 늦춘다. 0.6초(72걸음) 넘게 어긋나면 그 자리로 건너뛴다.
//  · 최신 프레임보다 앞으로는 안 간다(외삽 없음) — 프레임이 끊기면 마지막 자리에 선다.
//  · 위치는 직선 보간, 각은 짧은 쪽(4096칸 원)으로 보간. **상태가 바뀌는 두 장 사이 · 순간 이동(넘어진 뒤 뒤로)**은 보간하지 않는다.
//  · 걸음이 거꾸로인 장 · 번호(`u`)가 이미 본 것 이하인데 걸음도 앞서지 않는 장은 버린다(순서 늦은 프레임). 번호가 작아도 걸음이 앞서면
//    받는다 — 상대 앱을 다시 켜면 번호가 1 부터 다시 센다.
//  · 마지막 도착이 1초 넘게 지나면 [isStale] — 화면은 유령을 0.2 로 흐리게 하고 '연결 확인 중' 을 띄운다.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

class HillDuelGhost {
    data class Sample(val frame: HillDuelFrame, val arrival: Double)

    /** 그릴 자세(세계 m, y 위 · 각 라디안 반시계 +). */
    data class Pose(val x: Double, val y: Double, val angle: Double, val status: HillGame.DuelStatus, val distance: Int)

    private val buffer = ArrayList<Sample>()
    val samples: List<Sample> get() = buffer.toList()

    /** 재생 머리(상대 엔진 걸음). 첫 프레임 전 null. */
    var playhead: Double? = null
        private set
    var lastAdvance: Double? = null
        private set
    var lastArrival: Double? = null
        private set
    var lastSeq: Int = 0
        private set
    var crashCount: Int = 0
        private set
    var lastStatus: HillGame.DuelStatus? = null
        private set

    val latest: HillDuelFrame? get() = buffer.lastOrNull()?.frame

    /**
     * 프레임 한 장을 받는다. 걸음이 거꾸로면 버리고, 번호가 이미 본 것 이하인데 걸음도 앞서지 않으면 버린다(늦게 온 장). 받았으면 true.
     * 번호가 작아도 **걸음이 앞선 장은 받는다** — 상대 앱이 죽었다 다시 켜지면 번호(`u`)가 1 부터 다시 세는데, 번호만 보면 남은 판 내내
     * 유령이 '연결 확인 중'에 멈춘다(12-07 검토). 다시 켠 엔진은 출발부터 다시 굴러 금방 앞 걸음을 넘는다. 순서 늦은 장은 걸음이 뒤라 그대로 버려진다.
     */
    fun receive(frame: HillDuelFrame, now: Double): Boolean {
        val newest = buffer.lastOrNull()?.frame
        if (newest != null && frame.tick < newest.tick) return false
        if (frame.seq <= lastSeq && (newest == null || frame.tick <= newest.tick)) return false
        lastSeq = frame.seq
        if (lastStatus == HillGame.DuelStatus.running && frame.status == HillGame.DuelStatus.respawning) crashCount += 1
        lastStatus = frame.status
        buffer.add(Sample(frame, now))
        while (buffer.size > KEEP) buffer.removeAt(0)
        lastArrival = now
        return true
    }

    /** 머리가 지금 있어야 할 걸음(최신 프레임 걸음 + 흐른 시간 − 늦춤). */
    fun target(now: Double): Double? {
        val last = buffer.lastOrNull() ?: return null
        val since = max(0.0, now - last.arrival)
        return last.frame.tick + since * STEPS_PER_SECOND - DELAY_TICKS
    }

    /** 화면 한 프레임 — 머리를 민다. 첫 부름은 목표 자리에 선다. */
    fun advance(now: Double) {
        val target = target(now) ?: return
        val first = buffer.first().frame
        val last = buffer.last().frame
        val dt = lastAdvance?.let { max(0.0, min(0.25, now - it)) } ?: 0.0
        lastAdvance = now
        var head = playhead ?: target
        val lag = target - head
        val rate = if (lag > 3) CATCH_UP_RATE else if (lag < -3) SLOW_DOWN_RATE else 1.0
        head += dt * STEPS_PER_SECOND * rate
        if (abs(target - head) > JUMP_LAG_TICKS) head = target
        playhead = min(max(head, first.tick.toDouble()), last.tick.toDouble())
    }

    fun isStale(now: Double): Boolean {
        val arrival = lastArrival ?: return false
        return now - arrival > STALE_SECONDS
    }

    /** 지금 머리 자리의 자세(프레임이 없으면 null). */
    fun pose(): Pose? {
        val head = playhead ?: return null
        val firstSample = buffer.firstOrNull() ?: return null
        val i = buffer.indexOfLast { it.frame.tick.toDouble() <= head }
        if (i < 0) return pose(firstSample.frame)
        val a = buffer[i].frame
        if (i + 1 >= buffer.size) return pose(a)
        val b = buffer[i + 1].frame
        val span = (b.tick - a.tick).toDouble()
        if (span <= 0) return pose(b)
        val dx = (b.xCentimeters - a.xCentimeters).toDouble() / 100
        val dy = (b.yCentimeters - a.yCentimeters).toDouble() / 100
        // 상태가 바뀌는 두 장 · 순간 이동은 보간하지 않는다 — 앞 장을 들고 있다가 뒷 장으로 건너뛴다.
        if (a.status != b.status || sqrt(dx * dx + dy * dy) > span * MAX_METERS_PER_TICK + 1) return pose(a)
        val f = min(max((head - a.tick) / span, 0.0), 1.0)
        val turn = HillDuelFrame.ANGLE_STEPS.toDouble()
        var delta = ((b.angle4096 - a.angle4096) % HillDuelFrame.ANGLE_STEPS).toDouble()
        if (delta > turn / 2) delta -= turn
        if (delta < -turn / 2) delta += turn
        val angleUnits = a.angle4096 + delta * f
        return Pose(
            x = a.xCentimeters.toDouble() / 100 + dx * f, y = a.yCentimeters.toDouble() / 100 + dy * f,
            angle = angleUnits / turn * 2 * PI, status = a.status, distance = a.distance,
        )
    }

    companion object {
        /** 재생 늦춤(걸음) = 250ms × 120. */
        const val DELAY_TICKS: Int = 30

        /** 이만큼(초) 프레임이 안 오면 흐리게. */
        const val STALE_SECONDS: Double = 1.0
        const val CATCH_UP_RATE: Double = 1.5
        const val SLOW_DOWN_RATE: Double = 0.5

        /** 이만큼(걸음) 넘게 어긋나면 건너뛴다(0.6초). */
        const val JUMP_LAG_TICKS: Double = 72.0

        /** 쌓아 두는 프레임 수(약 5초). */
        const val KEEP: Int = 24

        /** 한 걸음에 차가 갈 수 있는 거리(m)의 넉넉한 상한 — 이보다 멀리 떨어진 두 장은 순간 이동으로 본다. */
        const val MAX_METERS_PER_TICK: Double = 0.25
        const val STEPS_PER_SECOND: Double = HillGame.stepsPerSecond.toDouble()

        fun pose(frame: HillDuelFrame): Pose = Pose(
            x = frame.xCentimeters.toDouble() / 100, y = frame.yCentimeters.toDouble() / 100,
            angle = frame.angle4096.toDouble() / HillDuelFrame.ANGLE_STEPS * 2 * PI, status = frame.status, distance = frame.distance,
        )
    }
}
