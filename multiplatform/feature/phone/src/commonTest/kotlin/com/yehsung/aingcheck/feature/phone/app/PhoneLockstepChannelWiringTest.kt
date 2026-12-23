// 원본: 없음(안드로이드 전용 회귀 시험 — 12-23 운영에서 탱크 1:1 이 시작되지 않은 고장)
//
// 앱이 **실제로 엮는** 입력 채널(PhoneAppModel 의 makeChannel)을 잰다. 시험이 채널을 따로 만들지 않는다 — 앞 시험들은 모두 메모리 채널로 바꿔 끼워서
// 탱크 조립이 게임 이름을 안 넘긴 것(판 17~19 · 기본값 축구 → 탱크 토픽을 스스로 거절)을 못 봤다. 가짜는 글자 층(소켓) 하나뿐이다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.BroadcastFrameSocket
import com.yehsung.aingcheck.core.net.realtime.BroadcastSocketEvent
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannel
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannelEvent
import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneLockstepChannelWiringTest {
    private companion object {
        const val TANK = "ls:tank_duel:dddddddd-0000-4000-8000-0000000000d7"
        const val SOCCER = "ls:bump_soccer:dddddddd-0000-4000-8000-0000000000d7"
    }

    /** 글자 층 가짜: 부른 것만 적는다. */
    private class RecordingSocket : BroadcastFrameSocket {
        override var onEvent: ((BroadcastSocketEvent) -> Unit)? = null
        val topics = mutableListOf<String>()
        val sent = mutableListOf<Pair<String, JsonObject>>()
        override fun connect(projectURL: String, apiKey: String, accessToken: String, topic: String) { topics += topic }
        override fun send(event: String, payload: JsonObject) { sent += event to payload }
        override fun pushAccessToken(token: String) = Unit
        override fun disconnect() = Unit
    }

    private class Rig(val socket: RecordingSocket, val channel: LockstepChannel) {
        val events = mutableListOf<LockstepChannelEvent>()
        init { channel.onEvent = { events += it } }
        fun connect(topic: String) = channel.connect("https://stub.invalid", "anon", "token", topic)

        /** 핑 한 장을 보내고, 소켓에 실린 그 본문을 상대가 보낸 것처럼 돌려준다. */
        fun echo(wireVersion: Long): LockstepChannelEvent {
            channel.send(assertNotNull(LockstepPinger(0, wireVersion).next(0.0)))
            val (name, payload) = socket.sent.last()
            socket.onEvent?.invoke(BroadcastSocketEvent.Broadcast(name, payload))
            return events.last()
        }
    }

    private fun TestScope.rig(make: (PhoneAppModel) -> LockstepChannel?): Rig {
        val socket = RecordingSocket()
        val h = PhoneHarness(this, appConfig = AppConfig(duelsEnabled = true), frameSocketFactory = { socket })
        return Rig(socket, assertNotNull(make(h.app), "앱이 입력 채널을 안 만들었다"))
    }

    /** 탱크: 탱크 토픽이 소켓까지 가고(닫힘 없음), 받는 장은 판 2 다. 축구 토픽은 거절한다(기준선). */
    @Test
    fun tankChannelBuiltByTheAppOpensTheTankTopic() = runTest {
        val r = rig { assertNotNull(it.tankDuel).makeChannel() }
        r.connect(TANK)
        assertEquals(listOf(TANK), r.socket.topics, "탱크 토픽이 소켓까지 안 갔다 — 판이 '상대와 연결을 재는 중'에서 멈춘다")
        assertTrue(r.events.isEmpty(), "열기도 전에 닫혔다: ${r.events}")
        assertIs<LockstepChannelEvent.Frame>(r.echo(LockstepWireFrame.wideVersion), "탱크 장(판 2)을 못 읽는다")
        assertIs<LockstepChannelEvent.Rejected>(r.echo(LockstepWireFrame.version), "축구 장(판 1)을 탱크가 받았다")
        r.connect(SOCCER)
        assertEquals(listOf(TANK), r.socket.topics, "탱크 채널이 축구 토픽을 열었다")
        assertEquals(LockstepChannelEvent.Transport(RealtimeTransportEvent.Closed(null)), r.events.last())
    }

    /** 축구: 같은 것을 거꾸로. */
    @Test
    fun soccerChannelBuiltByTheAppOpensTheSoccerTopic() = runTest {
        val r = rig { assertNotNull(it.bumpSoccer).makeChannel() }
        r.connect(SOCCER)
        assertEquals(listOf(SOCCER), r.socket.topics)
        assertIs<LockstepChannelEvent.Frame>(r.echo(LockstepWireFrame.version))
        assertIs<LockstepChannelEvent.Rejected>(r.echo(LockstepWireFrame.wideVersion))
        r.connect(TANK)
        assertEquals(listOf(SOCCER), r.socket.topics, "축구 채널이 탱크 토픽을 열었다")
    }
}
