// 계약: .claude/feature-survey-1218/deferred/server/A06-chat-unsend-contract.md §2 (서버 12-18 운영 · 스위치 chat_unsend_on 꺼짐)
// 〔판 16 다음 · 미룬 A06 · 대표 #d_x50CopV21vH0〕 보낸 글 · 사진을 보낸 뒤 10분 안에 지운다 — 자리에 '지운 글이에요'.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

/** `message_unsend(p_message_id uuid)` — 1:1 글 id(소문자 uuid 글자). */
@Serializable
data class MessageUnsendRequest(@SerialName("p_message_id") val pMessageId: String)

/** `team_chat_unsend(p_team_id uuid, p_message_id bigint)` — 대화방 글 id. */
@Serializable
data class TeamChatUnsendRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_message_id") val pMessageId: Long,
)

/**
 * 두 함수의 답(같은 꼴): ok `{message_id, changed, body:"지운 글이에요"}`(이미 지운 글이면 changed:false) · too_late `{minutes:10}` ·
 * not_found · not_member · not_enabled · unauthorized · invalid.
 */
@Serializable(with = ChatUnsendResponse.Serializer::class)
data class ChatUnsendResponse(
    val status: String? = null,
    val changed: Boolean? = null,
    val body: String? = null,
    val minutes: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<ChatUnsendResponse>("ChatUnsendResponse") {
        override fun deserialize(decoder: Decoder): ChatUnsendResponse {
            val c = SwiftDecoding.keyed(decoder)
            return ChatUnsendResponse(
                status = c.lossyString("status"),
                changed = c.lossyBool("changed"),
                body = c.lossyString("body"),
                minutes = c.lossyLong("minutes"),
            )
        }
    }
}
