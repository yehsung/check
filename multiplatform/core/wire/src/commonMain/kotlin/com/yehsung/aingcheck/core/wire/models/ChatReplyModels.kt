// 계약: .claude/mobile-dev-1217/reply-1218/CONTRACT-reply-server.md §2 · 원본: 아이폰 Sources/CheckCore/ChatReplyWire.swift(f8d26f93b)
// 〔판 16 다음 · 답장하기 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)"〕 읽기 `reply_to` — 답장이면 원글 요약, 아니면 null.
// 원글 요약은 읽을 때마다 서버가 원글에서 꺼낸다 — 기기는 오래 저장하지 않는다.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

/** 원글 종류. 모르는 종류는 [unknown](글이 있으면 그 글 · 없으면 '지난 메시지예요'). */
enum class ChatReplyKind(val rawValue: String) {
    text("text"), photo("photo"), sticker("sticker"), unknown("");

    companion object {
        fun of(raw: String?): ChatReplyKind? = raw?.let { r -> entries.firstOrNull { it.rawValue == r && it != unknown } ?: unknown }
    }
}

/**
 * `reply_to` 한 벌. [messageID] 는 1:1 uuid · 그룹 숫자를 **글자로**(서버가 숫자로 줘도 글자로 읽는다).
 * 원글 id 를 못 읽으면 통째로 null 이다(어느 글에 답했는지 모르면 그리지 않는다).
 */
@Serializable(with = ChatReplyTo.Serializer::class)
data class ChatReplyTo(
    val messageID: String,
    val userID: String? = null,
    val name: String? = null,
    val mine: Boolean = false,
    val kind: ChatReplyKind? = null,
    val preview: String? = null,
    val gone: Boolean = false,
) {
    object Serializer : SwiftDecodableSerializer<ChatReplyTo>("ChatReplyTo") {
        override fun deserialize(decoder: Decoder): ChatReplyTo {
            val c = SwiftDecoding.keyed(decoder)
            val id = (c.lossyString("message_id") ?: c.lossyLong("message_id")?.toString())?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("reply_to.message_id 없음")
            return ChatReplyTo(
                messageID = id,
                userID = c.lossyString("user_id"),
                name = c.lossyString("name"),
                mine = c.lossyBool("mine") ?: false,
                kind = ChatReplyKind.of(c.lossyString("kind")),
                preview = c.lossyString("preview"),
                gone = c.lossyBool("gone") ?: false,
            )
        }
    }
}
