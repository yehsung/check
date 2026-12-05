// 〔판 13 · A05〕 1:1 대화마다 알림 끄기 전선(계약 A05-message-mute-contract.md). 합성 JSON.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.MessageMuteSetRequest
import com.yehsung.aingcheck.core.wire.models.MessageMuteSetResponse
import com.yehsung.aingcheck.core.wire.models.MessageMutesMineResponse
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class MessageMuteModelsDecodeTest {
    // 없으면: 본문 키가 계약(p_peer_id · p_muted)과 달라 PostgREST 가 함수를 못 찾고(404) 종이 영영 숨는다.
    @Test
    fun setBodyIsExactlyTheContractKeys() {
        assertEquals("""{"p_muted":true,"p_peer_id":"u1"}""", sortedBody(MessageMuteSetRequest.serializer(), MessageMuteSetRequest("u1", true)))
        assertEquals("""{"p_muted":false,"p_peer_id":"u1"}""", sortedBody(MessageMuteSetRequest.serializer(), MessageMuteSetRequest("u1", false)))
    }

    @Test
    fun setAnswerReadsEachFieldAndSurvivesWrongShapes() {
        assertEquals(MessageMuteSetResponse("ok", "u1", true), decodeWire(MessageMuteSetResponse.serializer(), """{"status":"ok","peer_id":"u1","muted":true}"""))
        assertEquals(MessageMuteSetResponse("ok", "u1", false), decodeWire(MessageMuteSetResponse.serializer(), """{"status":"ok","peer_id":"u1","muted":false}"""))
        assertEquals(MessageMuteSetResponse("not_found"), decodeWire(MessageMuteSetResponse.serializer(), """{"status":"not_found"}"""))
        // 칸 하나가 깨져도 그 칸만 null.
        val odd = decodeWire(MessageMuteSetResponse.serializer(), """{"status":"ok","peer_id":5,"muted":"yes"}""")
        assertEquals("ok", odd.status)
        assertNull(odd.peerId)
        assertNull(odd.muted)
    }

    @Test
    fun mineReadsPeerIdsAndDropsNonText() {
        assertEquals(listOf("a", "b"), decodeWire(MessageMutesMineResponse.serializer(), """{"status":"ok","peer_ids":["a","b"]}""").peerIds)
        assertEquals(emptyList(), decodeWire(MessageMutesMineResponse.serializer(), """{"status":"ok","peer_ids":[]}""").peerIds)
        assertEquals(listOf("a"), decodeWire(MessageMutesMineResponse.serializer(), """{"status":"ok","peer_ids":["a",1,null,{"x":1}]}""").peerIds)
        assertNull(decodeWire(MessageMutesMineResponse.serializer(), """{"status":"ok"}""").peerIds)
        assertNull(decodeWire(MessageMutesMineResponse.serializer(), """{"status":"ok","peer_ids":"a"}""").peerIds)
        assertEquals("unauthorized", decodeWire(MessageMutesMineResponse.serializer(), """{"status":"unauthorized"}""").status)
    }
}
