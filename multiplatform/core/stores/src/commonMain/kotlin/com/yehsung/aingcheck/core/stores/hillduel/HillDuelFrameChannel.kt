// 원본: Sources/CheckCore/HillDuelFrameChannel.swift @ bb540cd4(feat/hill-drive-1206 — 언덕 1:1 판 방송) — Android
//
// 세 층(줄다리기 · 1:1 길건너 프레임과 같다): ① [HillDuelFrameChannel] — 스토어가 보는 유일한 추상화(시험은 스텁) ② [HillDuelFrameWire] · [HillDuelFrame]
// — 해석(순수) ③ 라이브 = [SocketHillDuelFrameChannel](글자 층 [BroadcastFrameSocket] 위 — 소켓은 core:net 에, 프레임 뜻은 여기).
// 지키는 것: 조인은 언제나 private · broadcast.self:false · `poke:` 토픽에 싣지 않는다(`hill_duel:` 밖은 열지 않는다) · REST 전송 없음.
// 방송은 **표시 전용**이다(유령 · 진행 막대) — 승패 · 루비는 서버 보고(hill_duel_report)만 정한다.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.net.realtime.BroadcastFrameSocket
import com.yehsung.aingcheck.core.net.realtime.BroadcastSocketEvent
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.minigame.hill.HillFixed
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.abs

/** 방송 소켓에서 올라오는 사건. */
sealed interface HillDuelFrameChannelEvent {
    data class Transport(val event: RealtimeTransportEvent) : HillDuelFrameChannelEvent
    data class Frame(val frame: HillDuelFrame) : HillDuelFrameChannelEvent
    /** 우리 토픽의 `frame` 이었지만 모양이 깨졌다(로그용 — 아무것도 바꾸지 않는다). */
    data class Rejected(val rejection: HillDuelFrameRejection) : HillDuelFrameChannelEvent
}

/** 판 방송 소켓의 **유일한** 추상화. 모든 메서드가 "부수효과를 명령한다"이고 반환이 없다. */
interface HillDuelFrameChannel {
    var onEvent: ((HillDuelFrameChannelEvent) -> Unit)?

    /** 이 토픽으로 private join 을 연다(열려 있으면 닫고 새로). `hill_duel:` 로 시작하지 않으면 열지 않고 Closed 를 낸다. */
    fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String)

    /** join 된 채널에 broadcast 한 건. 열려 있지 않으면 버린다. */
    fun send(event: String, payload: JsonObject)

    /** 열린 채널에 새 토큰을 밀어 넣는다(판 중 세션 토큰이 바뀌었다 — 규칙 8). */
    fun pushAccessToken(token: String)
    fun disconnect()
}

object HillDuelFrameWire {
    /** broadcast 이름 · 본문 → 사건. 우리 이름(`frame`)이 아니면 null. */
    fun event(broadcastEvent: String, payload: JsonObject): HillDuelFrameChannelEvent? {
        if (broadcastEvent != HillDuelFrame.EVENT) return null
        return when (val decoded = HillDuelFrame.decode(payload)) {
            is HillDuelFrame.Decoded.Ok -> HillDuelFrameChannelEvent.Frame(decoded.frame)
            is HillDuelFrame.Decoded.Rejected -> HillDuelFrameChannelEvent.Rejected(decoded.rejection)
        }
    }

    fun isFrameTopic(topic: String): Boolean = HillDuelWire.isFrameTopic(topic)
}

/** 진짜 소켓 위의 방송 채널. 글자 층([socket])이 없으면(시험 프로세스) 조립 지점이 이 채널을 만들지 않는다. */
class SocketHillDuelFrameChannel(private val socket: BroadcastFrameSocket) : HillDuelFrameChannel {
    override var onEvent: ((HillDuelFrameChannelEvent) -> Unit)? = null

    init {
        socket.onEvent = { event ->
            when (event) {
                is BroadcastSocketEvent.Transport -> onEvent?.invoke(HillDuelFrameChannelEvent.Transport(event.event))
                is BroadcastSocketEvent.Broadcast -> HillDuelFrameWire.event(event.event, event.payload)?.let { onEvent?.invoke(it) }
            }
        }
    }

    override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) {
        if (!HillDuelFrameWire.isFrameTopic(topic)) {
            socket.disconnect()
            onEvent?.invoke(HillDuelFrameChannelEvent.Transport(RealtimeTransportEvent.Closed(null)))
            return
        }
        socket.connect(projectURL, apiKey, accessToken, topic)
    }

    override fun send(event: String, payload: JsonObject) = socket.send(event, payload)
    override fun pushAccessToken(token: String) = socket.pushAccessToken(token)
    override fun disconnect() = socket.disconnect()
}

enum class HillDuelFrameRejection {
    /** 칸이 없다 · 타입이 다르다. */
    malformed,

    /** `v` 가 1 이 아니다. */
    unknownVersion,

    /** 칸 범위 밖(각 · 상태 · 거리 · 걸음). */
    outOfRange,
}

/**
 * 판 방송 한 장(이벤트 `frame`, 형식 버전 1 · 계약 §7) — **표시 전용**. 약 80바이트, 200ms(5 Hz)마다.
 *   `v` 1 · `u` 보낸 쪽 프레임 번호(판마다 1 부터 늘기만) · `t` 엔진 걸음 · `x` · `y` 차체 중심 세계 좌표(cm, 내림) ·
 *   `a` 차체 각(한 바퀴 4096칸) · `d` 거리(m) · `st` 0 달림 | 1 넘어짐 멈춤 | 2 커피 끝 | 3 결승.
 * 맥 · 아이폰 `HillDuelFrame` 과 같은 글자 · 같은 변환(x = (cx · 100) >> 24, a = (a & 0xFFFFFF) >> 12) — 세 기기가 같은 토픽에서 서로 읽는다.
 */
data class HillDuelFrame(
    val seq: Int,
    val tick: Int,
    val xCentimeters: Long,
    val yCentimeters: Long,
    val angle4096: Int,
    val distance: Int,
    val status: HillGame.DuelStatus,
    val version: Int = FORMAT_VERSION,
) {
    /** 송신 본문. **키 이름을 바꾸지 마라** — 받는 쪽 [decode] · 맥 `HillDuelFrame.decode` 와 한 짝이다. */
    val payload: JsonObject
        get() = JsonObject(
            linkedMapOf(
                "v" to JsonPrimitive(version), "u" to JsonPrimitive(seq), "t" to JsonPrimitive(tick),
                "x" to JsonPrimitive(xCentimeters), "y" to JsonPrimitive(yCentimeters), "a" to JsonPrimitive(angle4096),
                "d" to JsonPrimitive(distance), "st" to JsonPrimitive(status.rawValue),
            ),
        )

    sealed interface Decoded {
        data class Ok(val frame: HillDuelFrame) : Decoded
        data class Rejected(val rejection: HillDuelFrameRejection) : Decoded
    }

    companion object {
        const val EVENT = "frame"
        const val FORMAT_VERSION = 1
        const val MAX_TICK = 40_000
        const val MAX_CENTIMETERS = 2_000_000_000L
        const val ANGLE_STEPS = 4_096
        const val MAX_DISTANCE = 100_000

        /** 지금 판 한 장 → 프레임(보내는 쪽). Q24 m → cm 는 산술 시프트(음수도 내림), 각은 위 12비트. */
        fun of(game: HillGame, seq: Int): HillDuelFrame {
            val car = game.car
            return HillDuelFrame(
                seq = seq, tick = game.tick,
                xCentimeters = (car.cx * 100) shr 24, yCentimeters = (car.cy * 100) shr 24,
                angle4096 = ((car.a and HillFixed.turnMask) shr 12).toInt(), distance = game.score, status = game.duelStatus,
            )
        }

        /** 받은 본문 → 프레임. 모양만 본다(모르는 키는 무시 — 운영 realtime 이 `id` 를 덧붙인다). */
        fun decode(payload: JsonObject): Decoded {
            val version = integer(payload["v"]) ?: return Decoded.Rejected(HillDuelFrameRejection.malformed)
            if (version != FORMAT_VERSION.toLong()) return Decoded.Rejected(HillDuelFrameRejection.unknownVersion)
            val seq = integer(payload["u"])
            val tick = integer(payload["t"])
            val x = integer(payload["x"])
            val y = integer(payload["y"])
            val a = integer(payload["a"])
            val d = integer(payload["d"])
            val st = integer(payload["st"])
            if (seq == null || tick == null || x == null || y == null || a == null || d == null || st == null) {
                return Decoded.Rejected(HillDuelFrameRejection.malformed)
            }
            val status = HillGame.DuelStatus.entries.firstOrNull { it.rawValue.toLong() == st }
            if (seq < 0 || seq > Int.MAX_VALUE || tick !in 0..MAX_TICK.toLong() || abs(x) > MAX_CENTIMETERS || abs(y) > MAX_CENTIMETERS ||
                a !in 0 until ANGLE_STEPS.toLong() || d !in 0..MAX_DISTANCE.toLong() || status == null
            ) return Decoded.Rejected(HillDuelFrameRejection.outOfRange)
            return Decoded.Ok(HillDuelFrame(seq.toInt(), tick.toInt(), x, y, a.toInt(), d.toInt(), status, version.toInt()))
        }

        /** JSON **정수**만 읽는다(불리언 · 소수 · 문자열은 null — 길건너 · 줄다리기 프레임과 같은 판정). */
        internal fun integer(value: JsonElement?): Long? {
            val p = value as? JsonPrimitive ?: return null
            if (p.isString) return null
            val c = p.content
            if (c == "true" || c == "false" || c == "null") return null
            if (c.contains('.') || c.contains('e') || c.contains('E')) return null
            return c.toLongOrNull()
        }
    }
}
