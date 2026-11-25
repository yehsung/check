// 계약: server-contract.md §3-6 · §1-11(team-chat-photos) · §13-6 I · §13-7 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-5 · §8
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.messages.PrivateStorage
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 그룹 대화방. legacy 모드면 모든 함수가 not_enabled. 글 id 는 **bigint 정수**(Long — 1:1 메시지의 uuid 와 형이 다르다).
// 본문 200자 · 1분 60통은 대화방만 따로 센다(flood) · 조용한 시간에는 보내기만 blackout · 읽음 표시 없음 · 들어온 뒤 글만 · 30일.

/** `team_chat_send` · `team_chat_send_photo`. status: ok · not_member · too_long · not_text · forbidden_word · flood · blackout · suspended · not_enabled(+ invalid_photo). */
@Serializable(with = GroupChatSendResponse.Serializer::class)
data class GroupChatSendResponse(
    val status: String? = null,
    val messageId: Long? = null,
    val createdAt: String? = null,
    /** ISO 소수초 함정을 피하는 epoch 칸 — 계약에 없는 제안 칸(Q33). 있으면 이것을 정본으로. */
    val createdEpochMs: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupChatSendResponse>("GroupChatSendResponse") {
        override fun deserialize(decoder: Decoder): GroupChatSendResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatSendResponse(
                status = c.lossyString("status"),
                messageId = c.lossyBigint("message_id"),
                createdAt = c.lossyString("created_at"),
                createdEpochMs = c.lossyBigint("created_epoch_ms"),
            )
        }
    }
}

/** `team_chat_page(p_team_id, p_before, p_limit)`. status: ok · not_member. `next` 는 불투명(bigint 로 적혀 있지만 글자도 받는다). */
@Serializable(with = GroupChatPage.Serializer::class)
data class GroupChatPage(
    val status: String? = null,
    val items: List<GroupChatMessage>? = null,
    val next: JsonPrimitive? = null,
) {
    /** 다음 쪽 `p_before`. */
    val nextBefore: Long? get() = ServerCursor.long(next)

    object Serializer : SwiftDecodableSerializer<GroupChatPage>("GroupChatPage") {
        override fun deserialize(decoder: Decoder): GroupChatPage {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatPage(
                status = c.lossyString("status"),
                items = c.lossyRows("items", GroupChatMessage.serializer()),
                next = c.lossyCursor("next"),
            )
        }
    }
}

/** 글 한 줄. 보낸 사람(person__card)이 탈퇴했으면 `from = null` + `fromDeleted = true` → '탈퇴한 사용자'(§13-6 I). */
@Serializable(with = GroupChatMessage.Serializer::class)
data class GroupChatMessage(
    val messageId: Long,
    val from: PersonCard? = null,
    val fromDeleted: Boolean? = null,
    val body: String? = null,
    val photo: GroupChatPhoto? = null,
    val createdAt: String? = null,
    val createdEpochMs: Long? = null,
    /** 운영자가 가린 글. body·photo 를 null 로 주는지는 Q33 — 클라는 hidden 이면 본문을 그리지 않는다. */
    val hidden: Boolean? = null,
) {
    val id: Long get() = messageId

    object Serializer : SwiftDecodableSerializer<GroupChatMessage>("GroupChatMessage") {
        override fun deserialize(decoder: Decoder): GroupChatMessage {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatMessage(
                messageId = c.requiredBigint("message_id"),
                from = c.lossy("from", PersonCard.serializer()),
                fromDeleted = c.lossyBool("from_deleted"),
                body = c.lossyString("body"),
                photo = c.lossy("photo", GroupChatPhoto.serializer()),
                createdAt = c.lossyString("created_at"),
                createdEpochMs = c.lossyBigint("created_epoch_ms"),
                hidden = c.lossyBool("hidden"),
            )
        }
    }
}

/** 사진 칸(모양 Q33 — 제안 `{path, width, height}`). 경로로 서명 주소를 받아 GET(비공개 저장소 길). */
@Serializable(with = GroupChatPhoto.Serializer::class)
data class GroupChatPhoto(val path: String? = null, val width: Long? = null, val height: Long? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatPhoto>("GroupChatPhoto") {
        override fun deserialize(decoder: Decoder): GroupChatPhoto {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatPhoto(path = c.lossyString("path"), width = c.lossyLong("width"), height = c.lossyLong("height"))
        }
    }
}

/** `team_chat_unread()` — 배지. 읽음 표시는 없고 안 읽은 수 커서만. */
@Serializable(with = GroupChatUnreadList.Serializer::class)
data class GroupChatUnreadList(val status: String? = null, val items: List<GroupChatUnreadItem>? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatUnreadList>("GroupChatUnreadList") {
        override fun deserialize(decoder: Decoder): GroupChatUnreadList {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatUnreadList(status = c.lossyString("status"), items = c.lossyRows("items", GroupChatUnreadItem.serializer()))
        }
    }
}

/** 그룹 하나의 배지 줄. [last] = 내가 볼 수 있는 마지막 글(§13-7 11-26 더함 — 메시지 탭 맨 위 대화방 줄의 미리보기). 없으면 null. */
@Serializable(with = GroupChatUnreadItem.Serializer::class)
data class GroupChatUnreadItem(val teamId: String, val unread: Long? = null, val last: GroupChatLastMessage? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatUnreadItem>("GroupChatUnreadItem") {
        override fun deserialize(decoder: Decoder): GroupChatUnreadItem {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatUnreadItem(
                teamId = c.string("team_id"),
                unread = c.lossyLong("unread"),
                last = c.lossy("last", GroupChatLastMessage.serializer()),
            )
        }
    }
}

/**
 * `team_chat_unread.items[].last` `{message_id, from_display_name, preview, created_at}`(§13-7). 들어오기 전 글 · 차단한 사람 글 · 가린 글은
 * 서버가 이미 뺐다. `preview` = 앞 40자(사진만이면 "사진"), 탈퇴한 사람 글은 `from_display_name` = "탈퇴한 사용자" — 클라는 글자를 짓지 않고
 * 그대로 그린다. `message_id`(bigint)가 없거나 깨지면 `last` 전체를 null 로 본다.
 */
@Serializable(with = GroupChatLastMessage.Serializer::class)
data class GroupChatLastMessage(
    val messageId: Long,
    val fromDisplayName: String? = null,
    val preview: String? = null,
    val createdAt: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupChatLastMessage>("GroupChatLastMessage") {
        override fun deserialize(decoder: Decoder): GroupChatLastMessage {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatLastMessage(
                messageId = c.requiredBigint("message_id"),
                fromDisplayName = c.lossyString("from_display_name"),
                preview = c.lossyString("preview"),
                createdAt = c.lossyString("created_at"),
            )
        }
    }
}

// ---------------------------------------------------------------- 요청 본문

/** `team_chat_send(p_team_id, p_body, p_client_message_id)` — 셋 다 기본값 없음. id 는 클라가 만든 uuid(재시도에 같은 값 = 멱등). */
@Serializable
data class TeamChatSendRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_body") val pBody: String,
    @SerialName("p_client_message_id") val pClientMessageId: String,
)

/**
 * `team_chat_send_photo(p_team_id, p_photo_path, p_width, p_height, p_body default null, p_client_message_id)`.
 * 계약 서명은 기본값 있는 `p_body` 뒤에 기본값 없는 `p_client_message_id` 가 와서 PostgreSQL 이 그대로는 만들 수 없다(report_target Q8 과 같은 꼴).
 * report_target 은 §13-6 J 가 고쳐 적었지만 이 함수는 §13 에 답이 없다 — 서버가 어느 쪽으로 고쳐도(p_body 기본값을 두고 순서 바꾸기 ·
 * 기본값 빼기) 맞도록 **여섯 키를 늘 싣는다**(글이 없으면 `"p_body": null`). 새 함수라 옛 서버의 PGRST202 걱정(checkcore P6 의 까닭)이 없다.
 * 서명이 고정되어 p_body 기본값이 남으면 그때 '값 있을 때만'으로 바꿔도 된다(시험 GroupLayerRpcRequestTest 가 이 바이트를 잡고 있다).
 */
@Serializable(with = TeamChatSendPhotoRequest.Serializer::class)
data class TeamChatSendPhotoRequest(
    val pTeamId: String,
    val pPhotoPath: String,
    val pWidth: Long,
    val pHeight: Long,
    val pBody: String?,
    val pClientMessageId: String,
) {
    object Serializer : KSerializer<TeamChatSendPhotoRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("TeamChatSendPhotoRequest")
        override fun serialize(encoder: Encoder, value: TeamChatSendPhotoRequest) {
            (encoder as JsonEncoder).encodeJsonElement(
                JsonObject(
                    linkedMapOf(
                        "p_team_id" to JsonPrimitive(value.pTeamId),
                        "p_photo_path" to JsonPrimitive(value.pPhotoPath),
                        "p_width" to JsonPrimitive(value.pWidth),
                        "p_height" to JsonPrimitive(value.pHeight),
                        "p_body" to (value.pBody?.let { JsonPrimitive(it) } ?: JsonNull),
                        "p_client_message_id" to JsonPrimitive(value.pClientMessageId),
                    ),
                ),
            )
        }
        override fun deserialize(decoder: Decoder): TeamChatSendPhotoRequest = throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }
}

/** `team_chat_page` — 서버 기본값: 앞 커서 null(최신부터) · 50줄. */
@Serializable
data class TeamChatPageRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_before") val pBefore: Long? = null,
    @SerialName("p_limit") val pLimit: Long? = null,
)

@Serializable
data class TeamChatMarkReadRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_up_to") val pUpTo: Long)

/** 대화방 사진 버킷·경로(계약 §1-11). 비공개 · 5MB · `<team_id>/<uid>/<uuid>.jpg`(소문자 — 서버 정책이 경로의 team_id·uid 를 글자 그대로 견준다). 확장자 목록은 Q33. */
object GroupChatPhotoPath {
    const val bucket = "team-chat-photos"
    const val maxBytes: Long = 5L * 1024 * 1024

    fun objectPath(teamID: String, userID: String, fileID: String): String =
        PrivateStorage.objectPath(listOf(teamID, userID), fileID, "jpg")
}
