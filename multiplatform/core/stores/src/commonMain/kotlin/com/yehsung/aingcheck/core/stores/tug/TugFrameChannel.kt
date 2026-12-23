// 원본: Sources/CheckCore/TugFrameChannel.swift @ 4df0b18a(feat/aing-tug — 아잉 줄다리기 판 방송) — Android
//
// 세 층(1:1 길건너 프레임과 같다): ① [TugFrameChannel] — 스토어가 보는 유일한 추상화(시험은 스텁) ② [TugFrameWire] · [TugFrame] — 해석(순수)
// ③ 라이브 = [SocketTugFrameChannel](글자 층 [BroadcastFrameSocket] 위 — 소켓은 core:net 에, 프레임 뜻은 여기).
// 지키는 것: 조인은 언제나 private · broadcast.self:false · `poke:` 토픽에 싣지 않는다(`tug:` 밖은 열지 않는다) · REST 전송 없음.
// 방송은 **표시 전용**이다 — 승패 · 루비 · 판정은 보고(서버)만 근거로 삼는다.
package com.yehsung.aingcheck.core.stores.tug

import com.yehsung.aingcheck.core.net.realtime.BroadcastFrameSocket
import com.yehsung.aingcheck.core.net.realtime.BroadcastSocketEvent
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.wire.games.TugWire
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.abs

/** 방송 소켓에서 올라오는 사건. */
sealed interface TugFrameChannelEvent {
    data class Transport(val event: RealtimeTransportEvent) : TugFrameChannelEvent
    data class Frame(val frame: TugFrame) : TugFrameChannelEvent
    data class Rejected(val rejection: TugFrameRejection) : TugFrameChannelEvent
}

/** 판 방송 소켓의 **유일한** 추상화. */
interface TugFrameChannel {
    var onEvent: ((TugFrameChannelEvent) -> Unit)?
    /** 이 토픽으로 private join 을 연다. `tug:` 로 시작하지 않으면 열지 않고 Closed 를 낸다. */
    fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String)
    fun send(event: String, payload: JsonObject)
    fun disconnect()
}

object TugFrameWire {
    /** broadcast 이름 · 본문 → 사건. 우리 이름(`frame`)이 아니면 null. */
    fun event(broadcastEvent: String, payload: JsonObject): TugFrameChannelEvent? {
        if (broadcastEvent != TugFrame.EVENT) return null
        return when (val decoded = TugFrame.decode(payload)) {
            is TugFrame.Decoded.Ok -> TugFrameChannelEvent.Frame(decoded.frame)
            is TugFrame.Decoded.Rejected -> TugFrameChannelEvent.Rejected(decoded.rejection)
        }
    }

    /** 열어도 되는 토픽인가 — `tug:` 로 시작하고 그 뒤가 비지 않았다. */
    fun isFrameTopic(topic: String): Boolean = topic.startsWith(TugWire.frameTopicPrefix) && topic.length > TugWire.frameTopicPrefix.length
}

/** 진짜 소켓 위의 방송 채널. 글자 층([socket])이 없으면(시험 프로세스) 조립 지점이 이 채널을 만들지 않는다. */
class SocketTugFrameChannel(private val socket: BroadcastFrameSocket) : TugFrameChannel {
    override var onEvent: ((TugFrameChannelEvent) -> Unit)? = null

    init {
        socket.onEvent = { event ->
            when (event) {
                is BroadcastSocketEvent.Transport -> onEvent?.invoke(TugFrameChannelEvent.Transport(event.event))
                is BroadcastSocketEvent.Broadcast -> TugFrameWire.event(event.event, event.payload)?.let { onEvent?.invoke(it) }
            }
        }
    }

    override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) {
        if (!TugFrameWire.isFrameTopic(topic)) {
            socket.disconnect()
            onEvent?.invoke(TugFrameChannelEvent.Transport(RealtimeTransportEvent.Closed(null)))
            return
        }
        socket.connect(projectURL, apiKey, accessToken, topic)
    }

    override fun send(event: String, payload: JsonObject) = socket.send(event, payload)
    override fun disconnect() = socket.disconnect()
}

enum class TugFrameRejection {
    /** 칸이 없다 · 타입이 다르다 · 길이가 다르다. */
    malformed,
    /** `v` 가 1 이 아니다. */
    unknownVersion,
    /** 어긋남 ±250 밖 · 더 누른 수 0…30 밖. */
    outOfRange,
}

/**
 * 판 방송 한 장(이벤트 `frame`, 형식 버전 1) — **표시 전용**. 받는 쪽은 상대 줄 힘을 곧바로 그린다.
 *   `v` 1 · `u` 보낸 사람 uuid · `s` 보낸 쪽 마지막 보고 seq · `n` 박자 수 · `h` 어긋남(null = 안 누름) · `e` 더 누른 수.
 * 맥 `TugFrame` 과 같은 글자(맥 ↔ 폰이 같은 토픽에서 서로 읽는다).
 */
data class TugFrame(
    val sender: String,
    val seq: Int,
    val hits: List<Int?>,
    val extras: List<Int>,
    val version: Int = FORMAT_VERSION,
    /** 판 번호(세 판 두 판 — 다른 판의 방송은 받지 않는다). 없는 본문은 1. */
    val round: Int = 1,
) {
    /** 송신 본문. **키 이름을 바꾸지 마라** — 받는 쪽 [decode] · 맥 `TugFrame.decode` 와 한 짝이다. */
    val payload: JsonObject
        get() = JsonObject(
            linkedMapOf(
                "v" to JsonPrimitive(version), "u" to JsonPrimitive(sender), "s" to JsonPrimitive(seq), "n" to JsonPrimitive(hits.size),
                "r" to JsonPrimitive(round),
                "h" to JsonArray(hits.map { h -> h?.let { JsonPrimitive(it) } ?: JsonNull }),
                "e" to JsonArray(extras.map { JsonPrimitive(it) }),
            ),
        )

    sealed interface Decoded {
        data class Ok(val frame: TugFrame) : Decoded
        data class Rejected(val rejection: TugFrameRejection) : Decoded
    }

    companion object {
        const val EVENT = "frame"
        const val FORMAT_VERSION = 1

        /** 받은 본문 → 프레임. 모양만 본다(모르는 키는 무시 — 운영 realtime 이 `id` 를 덧붙인다). */
        fun decode(payload: JsonObject): Decoded {
            val version = integer(payload["v"]) ?: return Decoded.Rejected(TugFrameRejection.malformed)
            if (version != FORMAT_VERSION.toLong()) return Decoded.Rejected(TugFrameRejection.unknownVersion)
            val sender = (payload["u"] as? JsonPrimitive)?.takeIf { it.isString }?.content
            val seq = integer(payload["s"])
            val rawHits = payload["h"] as? JsonArray
            val rawExtras = payload["e"] as? JsonArray
            if (sender.isNullOrEmpty() || seq == null || seq < 0 || rawHits == null || rawExtras == null ||
                rawHits.size != rawExtras.size || rawHits.size > TugRules.beats
            ) return Decoded.Rejected(TugFrameRejection.malformed)
            val hits = mutableListOf<Int?>()
            val extras = mutableListOf<Int>()
            for (i in rawHits.indices) {
                val h = rawHits[i]
                if (h is JsonNull) {
                    hits.add(null)
                } else {
                    val value = integer(h)
                    if (value == null || abs(value) > TugRules.maxOffsetMs) return Decoded.Rejected(TugFrameRejection.outOfRange)
                    hits.add(value.toInt())
                }
                val extra = integer(rawExtras[i])
                if (extra == null || extra !in 0..TugRules.maxExtras.toLong()) return Decoded.Rejected(TugFrameRejection.outOfRange)
                extras.add(extra.toInt())
            }
            val round = if (payload["r"] == null) 1L else integer(payload["r"])
            if (round == null || round < 1) return Decoded.Rejected(TugFrameRejection.malformed)
            return Decoded.Ok(TugFrame(sender, seq.toInt(), hits, extras, version.toInt(), round.toInt()))
        }

        /** JSON **정수**만 읽는다(불리언 · 소수 · 문자열은 null — 길건너 프레임과 같은 판정). */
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
