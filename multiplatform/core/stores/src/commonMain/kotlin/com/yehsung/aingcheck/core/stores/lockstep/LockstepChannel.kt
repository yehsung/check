// 원본: Sources/CheckCore/LockstepChannel.swift · LiveLockstepChannel.swift @ 4cec2889(ios-soccer-1206) — Android
//
// 되감기 입력 채널(둘째 소켓) — 추상화 · 해석 · 메모리 구현 · 소켓 구현. 정본: NET §3.6 · CONTRACT-bump-soccer §7.
// 토픽 `ls:<게임>:<판 uuid 소문자>` · 이벤트 `in` · 조인 `private:true` · `broadcast.self:false` · `broadcast.ack:false`(`RealtimeFrame.join`).
// `poke:` 에는 싣지 않는다. REST 보내기는 없다. 승패는 서버 최종 보고만 — 장은 입력만 나른다.
//
// 네 층(1:1 언덕 `HillDuelFrameChannel` 과 같은 꼴):
//   · [LockstepChannel]          — 스토어가 보는 유일한 추상화. 결과는 [LockstepChannel.onEvent] 로만 온다(반환 없음).
//   · [LockstepChannelWire]      — 들어온 글자 · broadcast 한 건 → 사건(순수). 소켓 구현과 메모리 구현이 같은 해석을 쓴다.
//   · [MemoryLockstepHub]/[MemoryLockstepChannel] — 시험 · 모의용 메모리 소켓. 보낸 장을 **Phoenix 봉투 글자로** 만들어 상대 쪽에서 같은 해석으로 푼다.
//   · [SocketLockstepChannel]    — 진짜 소켓. 글자 층 [BroadcastFrameSocket](core:net — 25초 하트비트 · 세대 번호 · 실패 시 Closed) 위에
//     토픽 검사([LockstepTopic.isValid]) · 장 해석만 얹는다(1:1 언덕 `SocketHillDuelFrameChannel` 과 같은 자리 — 소켓은 시험 프로세스에서 안 선다).
package com.yehsung.aingcheck.core.stores.lockstep

import com.yehsung.aingcheck.core.net.realtime.BroadcastFrameSocket
import com.yehsung.aingcheck.core.net.realtime.BroadcastSocketEvent
import com.yehsung.aingcheck.core.net.realtime.RealtimeFrame
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.lockstep.LockstepTopic
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWire
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireDecoded
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireRejection
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

/** 입력 채널에서 올라오는 사건. */
sealed interface LockstepChannelEvent {
    /** 소켓 · 채널 사건(열림 · join · 거절 · 닫힘 · 하트비트). */
    data class Transport(val event: RealtimeTransportEvent) : LockstepChannelEvent

    /** 모양을 통과한 상대 장 한 장(누가 · 어느 걸음인지는 세션이 본다). */
    data class Frame(val frame: LockstepWireFrame) : LockstepChannelEvent

    /** 우리 토픽의 `in` 이었지만 모양이 깨졌다(로그용 — 아무것도 바꾸지 않는다). */
    data class Rejected(val reason: LockstepWireRejection) : LockstepChannelEvent
}

/** 되감기 입력 소켓의 **유일한** 추상화. 모든 메서드가 부수효과 명령이고 반환이 없다. */
interface LockstepChannel {
    var onEvent: ((LockstepChannelEvent) -> Unit)?

    /** 이 토픽으로 private join 을 연다(열려 있으면 닫고 새로). [LockstepTopic.isValid] 가 아니면 열지 않고 Closed 를 낸다. */
    fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String)

    /** join 된 채널에 장 한 장(`in`). 열려 있지 않으면 버린다(`ack:false` — 다음 장이 다시 싣는다). */
    fun send(frame: LockstepWireFrame)

    /** 판 중 세션 토큰이 바뀌었다(안 보내면 만료 때 채널이 닫힌다). */
    fun pushAccessToken(token: String)
    fun disconnect()
}

/** 들어온 글자 · broadcast → 사건(순수). */
object LockstepChannelWire {
    /** 장 → broadcast 본문(정본 글자 [LockstepWire.encode] 를 객체로 — 칸 순서 그대로). */
    fun payload(frame: LockstepWireFrame): JsonObject = Json.parseToJsonElement(LockstepWire.encode(frame)).jsonObject

    /** broadcast 이름 · 본문 → 사건. 우리 이름(`in`)이 아니면 null. */
    fun event(broadcastEvent: String, payload: JsonObject, wireVersion: Long = LockstepWireFrame.version): LockstepChannelEvent? {
        if (broadcastEvent != LockstepWireFrame.event) return null
        return when (val d = LockstepWire.decode(payload, wireVersion)) {
            is LockstepWireDecoded.Ok -> LockstepChannelEvent.Frame(d.frame)
            is LockstepWireDecoded.Rejected -> LockstepChannelEvent.Rejected(d.reason)
        }
    }

    /** 글자 한 건 → 우리 토픽의 `in` 은 Frame/Rejected, 그 밖의 broadcast 는 null, 조인 응답 · 오류 · 닫힘 · 하트비트 응답은 Transport. */
    fun event(text: String, topic: String, joinRef: String?, wireVersion: Long = LockstepWireFrame.version): LockstepChannelEvent? {
        val broadcast = RealtimeFrame.decodeBroadcastPayload(text, topic)
        if (broadcast != null) return event(broadcast.first, broadcast.second, wireVersion)
        val event = RealtimeFrame.decode(text, topic, joinRef) ?: return null
        if (event is RealtimeTransportEvent.Broadcast) return null
        return LockstepChannelEvent.Transport(event)
    }

    /** 보낼 Phoenix 글자(메모리 구현 · 시험 공용 — 소켓 구현은 글자 층이 같은 꼴로 만든다). */
    fun outgoingText(frame: LockstepWireFrame, topic: String, ref: String, joinRef: String): String =
        RealtimeFrame.broadcast(topic, LockstepWireFrame.event, payload(frame), ref, joinRef)
}

/**
 * 진짜 소켓 위의 입력 채널. 글자 층([socket])이 없으면(시험 프로세스) 조립 지점이 이 채널을 만들지 않는다.
 * [game] 에 기본값을 두지 않는다 — 판 17~19 에서 탱크 조립이 게임을 안 넘겨 기본값(축구)으로 만들어졌고, 탱크 토픽을 스스로 거절해 판이 시작되지 않았다(12-23).
 */
class SocketLockstepChannel(private val socket: BroadcastFrameSocket, private val game: String) : LockstepChannel {
    override var onEvent: ((LockstepChannelEvent) -> Unit)? = null

    /** 받는 장 판(축구 1 · 탱크 2 — `TankDuelLockstep.game` 이면 2). */
    val wireVersion: Long = if (game == TankDuelLockstep.game) LockstepWireFrame.wideVersion else LockstepWireFrame.version

    init {
        socket.onEvent = { event ->
            when (event) {
                is BroadcastSocketEvent.Transport -> onEvent?.invoke(LockstepChannelEvent.Transport(event.event))
                is BroadcastSocketEvent.Broadcast -> LockstepChannelWire.event(event.event, event.payload, wireVersion)?.let { onEvent?.invoke(it) }
            }
        }
    }

    override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) {
        if (!LockstepTopic.isValid(topic, game)) {
            socket.disconnect()
            onEvent?.invoke(LockstepChannelEvent.Transport(RealtimeTransportEvent.Closed(null)))
            return
        }
        socket.connect(projectURL, apiKey, accessToken, topic)
    }

    override fun send(frame: LockstepWireFrame) = socket.send(LockstepWireFrame.event, LockstepChannelWire.payload(frame))
    override fun pushAccessToken(token: String) = socket.pushAccessToken(token)
    override fun disconnect() = socket.disconnect()
}

// MARK: 메모리 구현(시험 · 모의)

/** 메모리 '서버'. 같은 토픽에 붙은 **다른** 채널에게만 건넨다(`self:false`). 건넴은 [deliver] 를 부를 때만 — 시험이 순서 · 잃음을 쥔다. */
class MemoryLockstepHub {
    data class Envelope(val from: Int, val topic: String, val text: String)

    private val members = LinkedHashMap<Int, Pair<String, MemoryLockstepChannel>>()
    private var nextID = 0

    /** 아직 안 건넨 글자(보낸 순서). */
    val inFlight: MutableList<Envelope> = mutableListOf()

    /** 건넨 글자 수 · 받을 사람이 없어 사라진 수. */
    var delivered = 0
        private set
    var orphaned = 0
        private set

    internal fun join(channel: MemoryLockstepChannel, topic: String): Int {
        nextID += 1
        members[nextID] = topic to channel
        return nextID
    }

    internal fun leave(id: Int) {
        members.remove(id)
    }

    internal fun post(from: Int, topic: String, text: String) {
        inFlight += Envelope(from, topic, text)
    }

    /** 날고 있는 글자를 건넨다. [keep] 이 false 인 글자는 버린다(잃음). [limit] 만큼만(없으면 전부). */
    fun deliver(limit: Int? = null, keep: (Envelope) -> Boolean = { true }) {
        val n = minOf(limit ?: inFlight.size, inFlight.size)
        val batch = inFlight.take(n)
        repeat(n) { inFlight.removeAt(0) }
        for (env in batch) {
            if (!keep(env)) continue
            var got = false
            for ((id, m) in members.entries.toList()) {
                if (id != env.from && m.first == env.topic) {
                    m.second.incoming(env.text)
                    got = true
                }
            }
            if (got) delivered += 1 else orphaned += 1
        }
    }

    /** 날고 있는 글자 순서를 바꾼다(시험 — 뒤바뀐 도착). */
    fun reorderInFlight(order: List<Int>) {
        require(order.sorted() == inFlight.indices.toList()) { "순서표가 날고 있는 글자와 맞지 않는다" }
        val copy = order.map { inFlight[it] }
        inFlight.clear()
        inFlight.addAll(copy)
    }
}

/** 메모리 채널 하나. 보내기는 Phoenix broadcast 글자를 만들어 허브에 싣고, 받기는 [LockstepChannelWire.event] 로 푼다. */
/** [wireVersion] = 받는 장 판(축구 1 · 탱크 2). */
class MemoryLockstepChannel(private val hub: MemoryLockstepHub, val wireVersion: Long = LockstepWireFrame.version) : LockstepChannel {
    override var onEvent: ((LockstepChannelEvent) -> Unit)? = null
    private var memberID: Int? = null
    private var topic: String? = null
    private var joinRef: String? = null
    private var refCounter = 0

    /** 마지막으로 받은 토큰(시험 확인용). */
    var lastToken: String? = null
        private set
    var sentCount = 0
        private set

    val isJoined: Boolean get() = memberID != null

    override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) {
        disconnect()
        if (!LockstepTopic.isValid(topic)) {
            onEvent?.invoke(LockstepChannelEvent.Transport(RealtimeTransportEvent.Closed(null)))
            return
        }
        lastToken = accessToken
        this.topic = topic
        refCounter = 1
        joinRef = "1"
        onEvent?.invoke(LockstepChannelEvent.Transport(RealtimeTransportEvent.Opened))
        memberID = hub.join(this, topic)
        onEvent?.invoke(LockstepChannelEvent.Transport(RealtimeTransportEvent.Joined))
    }

    override fun send(frame: LockstepWireFrame) {
        val id = memberID ?: return
        val t = topic ?: return
        val j = joinRef ?: return
        refCounter += 1
        hub.post(id, t, LockstepChannelWire.outgoingText(frame, t, refCounter.toString(), j))
        sentCount += 1
    }

    override fun pushAccessToken(token: String) {
        lastToken = token
    }

    override fun disconnect() {
        memberID?.let { hub.leave(it) }
        memberID = null
        topic = null
        joinRef = null
    }

    /** 시험: 소켓이 서버 쪽에서 닫혔다(채널은 허브를 떠나고 Closed 를 낸다). */
    fun simulateClose(code: Long? = null) {
        memberID?.let { hub.leave(it) }
        memberID = null
        onEvent?.invoke(LockstepChannelEvent.Transport(RealtimeTransportEvent.Closed(code)))
    }

    /** 허브가 건넨 글자 → 사건. */
    internal fun incoming(text: String) {
        val t = topic ?: return
        val event = LockstepChannelWire.event(text, t, joinRef, wireVersion) ?: return
        onEvent?.invoke(event)
    }
}
