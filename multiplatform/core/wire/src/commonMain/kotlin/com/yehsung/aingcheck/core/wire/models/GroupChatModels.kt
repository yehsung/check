// 계약: server-contract.md §3-6 · §1-11(team-chat-photos) · §13-6 I · §13-7 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-5 · §8
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.messages.PrivateStorage
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 그룹 대화방. legacy 모드면 모든 함수가 not_enabled. 글 id 는 **bigint 정수**(Long — 1:1 메시지의 uuid 와 형이 다르다).
// 본문 200자 · 1분 60통은 대화방만 따로 센다(flood) · 조용한 시간에는 보내기만 blackout · 읽음 표시 없음 · 들어온 뒤 글만 · 30일.

/**
 * `team_chat_send` · `team_chat_send_photo`. status: ok · not_member · too_long · not_text · forbidden_word · flood · blackout · suspended · not_enabled(+ invalid_photo).
 * 〔WP-20 · G10〕 `invalid_photo` 에 `reason`(bad_path · bad_size · missing · rate_limited · used) · `rate_limited` 이면 `retry_after_seconds`(≥ 1)가
 * 붙는다(계약 §13-7 11-26 · 서버 20261128101000). 11-27 전 서버는 두 칸이 없다 — 둘 다 느슨하게(없거나 꼴이 틀리면 null) 읽는다.
 * 〔WP-20 다시 뽑기 3〕 Swift CheckCore `GroupChatSendResponse` 가 공용 층 6물결(cc60e5cf)부터 같은 이름 · 같은 뜻으로 싣는다(`reason` ·
 * `retryAfterSeconds` · 계산 칸 `photoRefusal`). Swift 는 칸 꼴이 틀리면 응답 전체 디코드가 실패하고 Kotlin 은 그 칸만 null 이다(느슨하게 — 그대로 둠).
 */
@Serializable(with = GroupChatSendResponse.Serializer::class)
data class GroupChatSendResponse(
    val status: String? = null,
    val messageId: Long? = null,
    val createdAt: String? = null,
    /** ISO 소수초 함정을 피하는 epoch 칸 — 계약에 없는 제안 칸(Q33). 있으면 이것을 정본으로. */
    val createdEpochMs: Long? = null,
    /** `invalid_photo` 의 사유(낱말 그대로 — 갈래는 [photoRefusal]). null = 옛 서버 · 다른 상태값. */
    val reason: String? = null,
    /** `reason == rate_limited` 일 때 다시 올릴 수 있기까지 초. */
    val retryAfterSeconds: Long? = null,
    /**
     * 〔판 13 · 멘션 #d_KTgASmLvh9MM〕 `ok`(새 글 · 멱등 재생 모두)에 붙는 부른 자리(쪽의 [GroupChatMessage.mentions] 와 같은 꼴). 12-06 전 서버 · 다른
     * 상태값은 빈 배열. 안드로이드는 ok 뒤 첫 쪽을 다시 받아 그 줄로 칠하므로 읽기만 한다. Swift 공용 층에는 아직 없다(Kotlin 먼저).
     */
    val mentions: List<GroupChatMention> = emptyList(),
    /** 〔판 16 다음 · 답장 계약 §1〕 ok · 멱등 재생 응답의 원글 요약(답장이 아니면 null). */
    val replyTo: ChatReplyTo? = null,
) {
    /** 사진 거절 사유(칸이 없으면 null — 옛 서버). Swift `GroupChatSendResponse.photoRefusal` 과 같은 계산 칸(덤프에 안 실린다 — 뒷받침 칸 없음). */
    val photoRefusal: GroupChatPhotoRefusal? get() = GroupChatPhotoRefusal.of(reason, retryAfterSeconds)

    object Serializer : SwiftDecodableSerializer<GroupChatSendResponse>("GroupChatSendResponse") {
        override fun deserialize(decoder: Decoder): GroupChatSendResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatSendResponse(
                status = c.lossyString("status"),
                messageId = c.lossyBigint("message_id"),
                createdAt = c.lossyString("created_at"),
                createdEpochMs = c.lossyBigint("created_epoch_ms"),
                reason = c.lossyString("reason"),
                retryAfterSeconds = c.lossyLong("retry_after_seconds"),
                mentions = c.lossyRows("mentions", GroupChatMention.serializer()).orEmpty(),
                replyTo = c.lossy("reply_to", ChatReplyTo.serializer()),
            )
        }
    }
}

/**
 * `invalid_photo` 의 사유(G10 · 계약 §13-7 · server-drafts/notes/g10-notes.md '앱이 쓰는 법'). 상태값은 그대로 `invalid_photo` 다.
 * 〔WP-20 다시 뽑기 3〕 Swift CheckCore `GroupChatPhotoRefusal`(6물결 cc60e5cf)과 같은 갈래 · 같은 규칙(빈 낱말 = 사유 없음 · 한도의 남은 초가 없으면 60).
 */
sealed interface GroupChatPhotoRefusal {
    /** 경로 꼴 · 그룹 · 사람이 틀림 — 같은 사진을 새 이름으로. */
    data object BadPath : GroupChatPhotoRefusal

    /** 가로세로가 틀림 — 같은 사진을 새 이름으로. */
    data object BadSize : GroupChatPhotoRefusal

    /** 파일이 없다(한도는 아님) — 같은 이름으로 다시 올린다. */
    data object Missing : GroupChatPhotoRefusal

    /** 그 그룹 · 내 폴더에 한 시간 올리기 한도(올리기 정책과 같은 셈) — 남은 초 뒤에. 바로 다시 보내도 같은 거절이다. */
    data class RateLimited(val retryAfterSeconds: Long) : GroupChatPhotoRefusal

    /** 다른 글에 이미 붙은 사진 — 새 이름으로. */
    data object Used : GroupChatPhotoRefusal

    /** 이 판이 모르는 사유. */
    data class Other(val reason: String) : GroupChatPhotoRefusal

    companion object {
        /** Swift `GroupChatPhotoRefusal(reason:retryAfterSeconds:)` — 사유가 없거나 빈 글자면 null. */
        fun of(reason: String?, retryAfterSeconds: Long?): GroupChatPhotoRefusal? {
            if (reason.isNullOrEmpty()) return null
            return when (reason) {
                "bad_path" -> BadPath
                "bad_size" -> BadSize
                "missing" -> Missing
                "rate_limited" -> RateLimited(maxOf(1L, retryAfterSeconds ?: 60L))
                "used" -> Used
                else -> Other(reason)
            }
        }
    }
}

/** 대화방 사진 거절 문구(세 기기 같은 글자 — 맥이 먼저 둔다 · Swift CheckCore `GroupChatPhotoText`). */
object GroupChatPhotoText {
    /**
     * 한 시간 올리기 한도. 남은 시간은 분으로 올린다(59초 → 1분 · 60초 → 1분 · 61초 → 2분). 한도 수(60)는 서버가 바꿀 수 있어 글에 넣지 않는다.
     * Swift `max(1, (max(1, s) + 59) / 60)` 그대로 — Long 이 넘치지 않게 s 를 위에서 한 번 묶는 것만 더했다(서버 값은 ≥ 1 의 작은 수).
     */
    fun rateLimited(retryAfterSeconds: Long): String {
        val seconds = retryAfterSeconds.coerceIn(1L, Long.MAX_VALUE - 59)
        val minutes = maxOf(1L, (seconds + 59) / 60)
        return "한 시간에 보낼 수 있는 사진을 다 보냈어요 · ${minutes}분 뒤에 다시 보내 주세요"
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
    /**
     * 〔판 13 · 멘션 #d_KTgASmLvh9MM · MENTION-contract §2〕 이 글에서 부른 자리(`body` 기준 UTF-16 · start 오름차순). 늘 배열 — 옛 서버 · 가린 글 · 칸이
     * 깨졌으면 빈 배열. 꼴이 틀린 원소 하나는 그 원소만 버린다(나머지는 칠한다). 탈퇴한 사람은 서버가 빼고 보낸다.
     */
    val mentions: List<GroupChatMention> = emptyList(),
    /** 이 글이 나를 불렀다(노란 테두리). 가린 글은 false. 옛 서버는 null. */
    val mentionsMe: Boolean? = null,
    /**
     * 〔판 13 · 반응 · REACTIONS-HIDE-contract §2-1〕 달린 반응(내 시점 · 차단 사이 뺀 수). 늘 배열 — 옛 서버 · 가린 글 · 칸이 깨졌으면 빈 배열.
     * 꼴이 틀린 원소 하나는 그 원소만 버린다. 모르는 키는 화면이 그리지 않는다(core/rules ChatReactionRules.chips).
     */
    val reactions: List<ChatReaction> = emptyList(),
    /** 〔판 13 · A46〕 가린 까닭: `leader`(그룹장 · 부그룹장) · `admin`(운영자) · 안 가린 글은 null. 옛 서버도 null(= 운영자 문구). */
    val hiddenKind: String? = null,
    /** 〔판 16 다음 · 답장 계약 §2〕 답장이면 원글 요약(아니면 null — 옛 서버 · 보통 글 · 지운/가린 답장 글). 원글 id 는 숫자 글자다. */
    val replyTo: ChatReplyTo? = null,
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
                mentions = c.lossyRows("mentions", GroupChatMention.serializer()).orEmpty(),
                mentionsMe = c.lossyBool("mentions_me"),
                reactions = c.lossyRows("reactions", ChatReaction.serializer()).orEmpty(),
                hiddenKind = c.lossyString("hidden_kind"),
                replyTo = c.lossy("reply_to", ChatReplyTo.serializer()),
            )
        }
    }
}

/**
 * 〔판 13 · 멘션〕 글 속 부른 자리 하나 `{user_id, start, length}` — `@` 부터 이름 끝까지, `body` 기준 **UTF-16** 단위(Kotlin String 오프셋 그대로).
 * 셋 가운데 하나라도 없거나 꼴이 틀리면 이 원소를 버린다(던져서 [lossyRows] 가 걸러 낸다). 범위가 본문 안인지는 그리는 쪽이 본다.
 */
@Serializable(with = GroupChatMention.Serializer::class)
data class GroupChatMention(val userId: String, val start: Int, val length: Int) {
    object Serializer : SwiftDecodableSerializer<GroupChatMention>("GroupChatMention") {
        override fun deserialize(decoder: Decoder): GroupChatMention {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatMention(userId = c.string("user_id"), start = c.decode("start", Int.serializer()), length = c.decode("length", Int.serializer()))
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

/**
 * `team_chat_unread()` — 배지. 읽음 표시는 없고 안 읽은 수 커서만.
 * 〔WP-20 · G10〕 봉투 `quiet_hours`(지금 내가 조용한 시간인가 — 맥 앱 안 말풍선용, 계약 §13-7 11-26). 안드로이드는 앱 안 대화방 알림이 없어(푸시는
 * 서버가 거른다) 읽기만 한다. 11-27 전 서버는 키가 없다(null). Swift CheckCore `GroupChatUnreadList.quietHours`(6물결 cc60e5cf)와 같은 이름 · 꼴.
 */
@Serializable(with = GroupChatUnreadList.Serializer::class)
data class GroupChatUnreadList(val status: String? = null, val items: List<GroupChatUnreadItem>? = null, val quietHours: Boolean? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatUnreadList>("GroupChatUnreadList") {
        override fun deserialize(decoder: Decoder): GroupChatUnreadList {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatUnreadList(
                status = c.lossyString("status"),
                items = c.lossyRows("items", GroupChatUnreadItem.serializer()),
                quietHours = c.lossyBool("quiet_hours"),
            )
        }
    }
}

/**
 * 그룹 하나의 배지 줄. [last] = 내가 볼 수 있는 마지막 글(§13-7 11-26 더함 — 메시지 탭 맨 위 대화방 줄의 미리보기). 없으면 null.
 * 〔WP-20 · G10〕 [muted] = 서버가 센 `chat_muted ∨ notify_muted`(§5-2 3번과 같은 뜻). 안드로이드는 `team_mine` 의 prefs 로 같은 값을 이미 그려
 * 읽기만 한다. 11-27 전 서버는 키가 없다(null). Swift CheckCore `GroupChatUnreadItem.muted`(6물결)와 같은 이름 · 꼴.
 */
@Serializable(with = GroupChatUnreadItem.Serializer::class)
data class GroupChatUnreadItem(
    val teamId: String,
    val unread: Long? = null,
    val last: GroupChatLastMessage? = null,
    val muted: Boolean? = null,
    /** 〔판 13 · 멘션 · 계약 §3〕 안 읽은 글(내 글 뺌) 가운데 나를 부른 글 수 — `unread` 와 같은 기준. 알림 끈 방도 센다. 옛 서버는 null. */
    val mentionsUnread: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupChatUnreadItem>("GroupChatUnreadItem") {
        override fun deserialize(decoder: Decoder): GroupChatUnreadItem {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatUnreadItem(
                teamId = c.string("team_id"),
                unread = c.lossyLong("unread"),
                last = c.lossy("last", GroupChatLastMessage.serializer()),
                muted = c.lossyBool("muted"),
                mentionsUnread = c.lossyLong("mentions_unread"),
            )
        }
    }
}

/**
 * `team_chat_unread.items[].last` `{message_id, from_display_name, preview, created_at}`(§13-7). 들어오기 전 글 · 차단한 사람 글 · 가린 글은
 * 서버가 이미 뺐다. `preview` = 앞 40자(사진만이면 "사진"), 탈퇴한 사람 글은 `from_display_name` = "탈퇴한 사용자" — 클라는 글자를 짓지 않고
 * 그대로 그린다. `message_id`(bigint)가 없거나 깨지면 `last` 전체를 null 로 본다.
 * 〔WP-20 · G10〕 `from_user_id`(uuid · 탈퇴면 null) · `mine`(내 글인가 — 다른 기기에서 쓴 내 글 포함). 안드로이드는 대화방 줄 미리보기를 서버 글
 * 그대로 그리고 앱 안 새 글 알림이 없어(푸시는 서버가 보낸 사람에게 안 보낸다) 읽기만 한다. 11-27 전 서버는 키가 없다(null).
 * Swift CheckCore `GroupChatLastMessage.fromUserId` · `mine`(6물결)과 같은 이름 · 꼴. id 없는 `last` 를 null 로 보는 판정도 공용 층 9물결(956374f0 —
 * `GroupChatUnreadItem.init(from:)`)부터 Swift 와 같다(Swift 모양은 `messageId` 옵셔널 그대로, 목록에서 id 없는 last 를 버린다).
 */
@Serializable(with = GroupChatLastMessage.Serializer::class)
data class GroupChatLastMessage(
    val messageId: Long,
    val fromDisplayName: String? = null,
    val preview: String? = null,
    val createdAt: String? = null,
    val fromUserId: String? = null,
    val mine: Boolean? = null,
    /** 〔판 13 · 멘션 · 계약 §3〕 이 마지막 글이 나를 불렀는가. 옛 서버는 null. */
    val mentionsMe: Boolean? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupChatLastMessage>("GroupChatLastMessage") {
        override fun deserialize(decoder: Decoder): GroupChatLastMessage {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatLastMessage(
                messageId = c.requiredBigint("message_id"),
                fromDisplayName = c.lossyString("from_display_name"),
                preview = c.lossyString("preview"),
                createdAt = c.lossyString("created_at"),
                fromUserId = c.lossyString("from_user_id"),
                mine = c.lossyBool("mine"),
                mentionsMe = c.lossyBool("mentions_me"),
            )
        }
    }
}

// ---------------------------------------------------------------- 요청 본문

/**
 * `team_chat_send(p_team_id, p_body, p_client_message_id[, p_mentions])` — 앞 셋은 기본값 없음. id 는 클라가 만든 uuid(재시도에 같은 값 = 멱등).
 * 〔판 13 · 멘션 · MENTION-contract §1〕 `p_mentions`(부른 그룹원 id · 서로 다른 것 10개까지)는 **값이 있을 때만** 키를 싣는다 — null 이면 키째 빠져
 * (SwiftJson `explicitNulls = false`) 멘션 없는 글은 예전과 같은 바이트다. 서버 기본값이 null 이라 같은 함수 · 같은 뜻.
 */
@Serializable
data class TeamChatSendRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_body") val pBody: String,
    @SerialName("p_client_message_id") val pClientMessageId: String,
    @SerialName("p_mentions") val pMentions: List<String>? = null,
    /** 〔판 16 다음 · 답장 계약 §1〕 원글 id(bigint) — 답장일 때만 키를 싣는다(null 이면 키째 빠짐). */
    @SerialName("p_reply_to") val pReplyTo: Long? = null,
)

/**
 * `team_chat_send_photo` — §3-6 꼴은 PostgreSQL 이 만들 수 없어 **§13-7(11-26)이 서명을 고쳤다**: `(p_team_id uuid, p_photo_path text,
 * p_width int, p_height int, p_client_message_id uuid, p_body text default null)`.
 * 〔WP-12 검토〕 `p_body` 는 **값이 있을 때만** 키를 싣는다(checkcore-group-layer.md §8 `TeamChatSendPhotoRequest` 줄 · §13-6 F '새 키는 값이 있을
 * 때만' — Swift 요청 바이트와 같게). 기본값이 null 이라 키를 빼도 같은 함수 · 같은 뜻이다. 대화방 사진은 설명 없이 보낸다(키 없음).
 * 바이트는 시험 GroupChatModelsDecodeTest.requestBodies 가 잡고 있다.
 */
@Serializable(with = TeamChatSendPhotoRequest.Serializer::class)
data class TeamChatSendPhotoRequest(
    val pTeamId: String,
    val pPhotoPath: String,
    val pWidth: Long,
    val pHeight: Long,
    val pBody: String?,
    val pClientMessageId: String,
    /** 〔판 16 다음 · 답장〕 원글 id(bigint) — 답장일 때만 키를 싣는다. */
    val pReplyTo: Long? = null,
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
                        "p_client_message_id" to JsonPrimitive(value.pClientMessageId),
                    ).apply {
                        value.pBody?.let { put("p_body", JsonPrimitive(it)) }
                        value.pReplyTo?.let { put("p_reply_to", JsonPrimitive(it)) }
                    },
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
