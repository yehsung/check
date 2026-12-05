// 계약: .claude/feature-survey-1206/server/A05-message-mute-contract.md (서버 안정화 12-06 · 결재 #d_2V3yhtqpN0GN "지금 하기")
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

// 〔판 13 · A05〕 1:1 대화마다 알림 끄기. 서버는 받는 사람이 끈 상대의 1:1 메시지 푸시만 거른다(글 · 안 읽은 수 · 목록 · 실시간은 그대로).
// 응답 칸은 전부 lossy — 칸 하나가 깨져도 그 칸만 null.

/** `message_mute_set` 본문 `{p_peer_id, p_muted}`. */
@Serializable
data class MessageMuteSetRequest(
    @SerialName("p_peer_id") val pPeerId: String,
    @SerialName("p_muted") val pMuted: Boolean,
)

/** `message_mute_set` 응답 — `ok`(+ `peer_id` · `muted`) · `unauthorized` · `invalid` · `not_found`. 같은 값을 다시 보내도 ok(멱등). */
@Serializable(with = MessageMuteSetResponse.Serializer::class)
data class MessageMuteSetResponse(val status: String? = null, val peerId: String? = null, val muted: Boolean? = null) {
    object Serializer : SwiftDecodableSerializer<MessageMuteSetResponse>("MessageMuteSetResponse") {
        override fun deserialize(decoder: Decoder): MessageMuteSetResponse {
            val c = SwiftDecoding.keyed(decoder)
            return MessageMuteSetResponse(status = c.lossyString("status"), peerId = c.lossyString("peer_id"), muted = c.lossyBool("muted"))
        }
    }
}

/** `message_mutes_mine` 응답 `{status, peer_ids}` — 내가 알림을 끈 상대 전부(끈 순서). 글자가 아닌 원소는 버린다. */
@Serializable(with = MessageMutesMineResponse.Serializer::class)
data class MessageMutesMineResponse(val status: String? = null, val peerIds: List<String>? = null) {
    object Serializer : SwiftDecodableSerializer<MessageMutesMineResponse>("MessageMutesMineResponse") {
        override fun deserialize(decoder: Decoder): MessageMutesMineResponse {
            val c = SwiftDecoding.keyed(decoder)
            return MessageMutesMineResponse(status = c.lossyString("status"), peerIds = c.lossyStrings("peer_ids"))
        }
    }
}
