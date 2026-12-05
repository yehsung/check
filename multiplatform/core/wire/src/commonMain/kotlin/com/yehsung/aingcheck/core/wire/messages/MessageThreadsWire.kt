// 대화 목록 30일(다음 판 · 대표 "모바일 앱에서 24시간 지난 대화방은 표시를 안해버리는데 이것도 해결해줘" 12-05).
//
// 폰 대화 목록은 24시간 머리(`message_history_with_pokes` — 서버가 p_hours 를 1~24 로 자른다)만으로 줄을 세워, 마지막 말이 하루 지난 1:1 이
// 목록에서 통째로 사라졌다(대화 자체는 서버에 30일 남는다 — 대표 #d_IKem7qxZXc5b). 서버에는 상대마다 마지막 말 한 줄을 주는
// `message_threads(p_limit)`(20261114101000 · G05 20261127100500 에서 끝 칸 셋 더함)가 이미 있다 — 30일 안 · 차단 사이 뺌 · 내가 보낸 확성기 뺌.
// 이 파일은 그 요청 · 응답 모양만 둔다. 지키는 것: ① 24시간 머리는 그대로(점 · 읽음 · 배지는 머리가 정한다) ② 칸 하나가 깨져도 그 칸만 null
// ③ 본문을 로그로 흘리지 않는다.
package com.yehsung.aingcheck.core.wire.messages

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** `message_threads` 요청 — 키를 언제나 싣는다(PostgREST 는 키 집합으로 함수를 고른다). 서버가 1~300 으로 자른다. */
@Serializable(with = MessageThreadsRequest.Serializer::class)
data class MessageThreadsRequest(val pLimit: Int) {
    object Serializer : KSerializer<MessageThreadsRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("MessageThreadsRequest")
        override fun serialize(encoder: Encoder, value: MessageThreadsRequest) {
            (encoder as JsonEncoder).encodeJsonElement(JsonObject(linkedMapOf("p_limit" to JsonPrimitive(value.pLimit))))
        }
        override fun deserialize(decoder: Decoder): MessageThreadsRequest = throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }

    companion object {
        /** 한 번에 받는 상대 수(서버 기본 100 · 상한 300). 24시간 머리 상한(200줄)보다 넉넉히. */
        const val defaultLimit: Int = 200
    }
}

/** 응답 한 행(G05 열두 칸). **칸마다 따로 읽는다**(한 칸이 깨져도 그 칸만 null). */
@Serializable(with = MessageThreadRow.Serializer::class)
data class MessageThreadRow(
    val peerUserId: String? = null,
    val peerDisplayName: String? = null,
    val peerAvatarUrl: String? = null,
    val lastMessageId: String? = null,
    val lastBody: String? = null,
    val lastHasPhoto: Boolean? = null,
    val lastIsMine: Boolean? = null,
    val lastEpochMs: Long? = null,
    /** 서버가 30일 안에서 센 안 읽음 — **옮기지 않는다**(점 · 배지는 24시간 머리가 정한다). */
    val unread: Long? = null,
    val canSend: Boolean? = null,
    val fromDeleted: Boolean? = null,
    val peerDeleted: Boolean? = null,
) {
    object Serializer : SwiftDecodableSerializer<MessageThreadRow>("MessageThreadRow") {
        override fun deserialize(decoder: Decoder): MessageThreadRow {
            val c = SwiftDecoding.keyed(decoder)
            return MessageThreadRow(
                peerUserId = c.lossyString("peer_user_id"),
                peerDisplayName = c.lossyString("peer_display_name"),
                peerAvatarUrl = c.lossyString("peer_avatar_url"),
                lastMessageId = c.lossyString("last_message_id"),
                lastBody = c.lossyString("last_body"),
                lastHasPhoto = c.lossyBool("last_has_photo"),
                lastIsMine = c.lossyBool("last_is_mine"),
                lastEpochMs = c.lossyLong("last_epoch_ms") ?: c.lossyString("last_epoch_ms")?.toLongOrNull(),
                unread = c.lossyLong("unread"),
                canSend = c.lossyBool("can_send"),
                fromDeleted = c.lossyBool("from_deleted"),
                peerDeleted = c.lossyBool("peer_deleted"),
            )
        }
    }
}

/**
 * 대화 목록 30일 한 줄(옮긴 뒤) — 상대 하나의 마지막 말. 24시간 머리에 그 상대가 없을 때만 목록 줄이 된다(머리가 이긴다).
 * [lastBody] 는 정규화한 미리보기 재료(사진만이면 [MessagePhotoWire.photoFallbackBody]).
 */
data class MessageThreadSummary(
    val peerUserID: String,
    val peerName: String,
    val peerAvatarURL: String?,
    val lastMessageID: String,
    val lastBody: String,
    val lastIsMine: Boolean,
    val lastAt: SwiftDate,
    val canSend: Boolean? = null,
    val fromDeleted: Boolean? = null,
    val peerDeleted: Boolean? = null,
)
