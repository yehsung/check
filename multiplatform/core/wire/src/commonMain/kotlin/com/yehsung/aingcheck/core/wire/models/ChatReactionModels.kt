// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §1 · §2-1 ~ §2-5 · §3(서버 12-06 03:33 운영 · 반응 스위치 `chat_reactions_on` 꺼짐)
// 대표 결정 #d_3wiDGkXmO7pY "흔한 이모지 여섯으로 만들기" + 메모 "1대1 메세지에도 ㄱ".
// 〔판 13 · 반응〕 그룹 대화방 · 1:1 메시지 이모지 반응의 선 모양. 세 기기 가운데 안드로이드가 먼저다(Swift 공용 층에는 아직 없다).
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.encoding.Decoder

/**
 * 글 하나에 달린 반응 한 종류(§2-1): 영문 키 · 수 · 내가 눌렀나. 서버가 표 차례(👍 ❤️ 😂 😮 😢 ✅)로 준다. 보는 사람과 차단 사이인 사람의 반응은
 * 서버가 수에서 뺀다. 모르는 키는 화면이 그리지 않는다(키는 더하기만 한다 — 옛 앱 대비). 꼴이 틀린 원소 하나는 그 원소만 버린다.
 */
@Serializable(with = ChatReaction.Serializer::class)
data class ChatReaction(val key: String, val count: Long, val mine: Boolean = false) {
    object Serializer : SwiftDecodableSerializer<ChatReaction>("ChatReaction") {
        override fun deserialize(decoder: Decoder): ChatReaction {
            val c = SwiftDecoding.keyed(decoder)
            return ChatReaction(
                key = c.string("key"),
                count = c.decode("count", Long.serializer()),
                mine = c.lossyBool("mine") ?: false,
            )
        }
    }
}

/**
 * `team_chat_react` · `message_react` 의 답(§2-2 · §3-1). `ok` 면 [reactions] 가 그 글의 반응 전부(내 시점) — 화면은 이것으로 바로 칠한다.
 * 상태값: unauthorized → not_enabled → invalid_key → suspended → not_member → blackout → not_found → flood(`retry_after_seconds`) → ok.
 */
@Serializable(with = ChatReactResponse.Serializer::class)
data class ChatReactResponse(
    val status: String? = null,
    val changed: Boolean? = null,
    val reactions: List<ChatReaction>? = null,
    val retryAfterSeconds: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<ChatReactResponse>("ChatReactResponse") {
        override fun deserialize(decoder: Decoder): ChatReactResponse {
            val c = SwiftDecoding.keyed(decoder)
            return ChatReactResponse(
                status = c.lossyString("status"),
                changed = c.lossyBool("changed"),
                reactions = c.lossyRows("reactions", ChatReaction.serializer()),
                retryAfterSeconds = c.lossyLong("retry_after_seconds"),
            )
        }
    }
}

/** `team_chat_react(p_team_id, p_message_id, p_key, p_on)` — [pOn] true = 내 반응을 이 키로(다른 키였으면 바뀜) · false = 내 반응이 이 키일 때만 뗌. */
@Serializable
data class TeamChatReactRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_message_id") val pMessageId: Long,
    @SerialName("p_key") val pKey: String,
    @SerialName("p_on") val pOn: Boolean,
)

/** `team_chat_reaction_people(p_team_id, p_message_id)` — 누른 사람(§2-3). */
@Serializable
data class TeamChatReactionPeopleRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_message_id") val pMessageId: Long)

/** 누른 사람 답 — 키마다 먼저 누른 사람부터 100명까지. 차단 사이는 빠진다(수도 같은 기준). 상태값: unauthorized · not_enabled · not_member · not_found. */
@Serializable(with = GroupChatReactionPeople.Serializer::class)
data class GroupChatReactionPeople(val status: String? = null, val items: List<GroupChatReactionPeopleGroup>? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatReactionPeople>("GroupChatReactionPeople") {
        override fun deserialize(decoder: Decoder): GroupChatReactionPeople {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatReactionPeople(status = c.lossyString("status"), items = c.lossyRows("items", GroupChatReactionPeopleGroup.serializer()))
        }
    }
}

/** 한 키의 누른 사람들 — 카드는 `team_chat_page` 의 `from` 과 같은 person__card(그룹 밖이면 별명과 캐릭터만). */
@Serializable(with = GroupChatReactionPeopleGroup.Serializer::class)
data class GroupChatReactionPeopleGroup(val key: String, val count: Long? = null, val people: List<PersonCard> = emptyList()) {
    object Serializer : SwiftDecodableSerializer<GroupChatReactionPeopleGroup>("GroupChatReactionPeopleGroup") {
        override fun deserialize(decoder: Decoder): GroupChatReactionPeopleGroup {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatReactionPeopleGroup(
                key = c.string("key"),
                count = c.lossyLong("count"),
                people = c.lossyRows("people", PersonCard.serializer()).orEmpty(),
            )
        }
    }
}

/** `team_chat_items(p_team_id, p_ids)` — 받아 둔 글 다시 읽기(§2-5, 서로 다른 id 100개까지). */
@Serializable
data class TeamChatItemsRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_ids") val pIds: List<Long>)

/**
 * 받아 둔 글 다시 읽기 답 — [items] 는 `team_chat_page` 줄과 같은 꼴(id 내림차순). **돌려주지 않은 id = 더는 보이지 않는 글**(30일 · 차단 등).
 * 가린 글은 자리표(`hidden:true`)로 온다. 상태값: unauthorized · not_enabled · not_member · invalid(`max_ids:100`).
 */
@Serializable(with = GroupChatItemsResponse.Serializer::class)
data class GroupChatItemsResponse(val status: String? = null, val items: List<GroupChatMessage>? = null, val maxIds: Long? = null) {
    object Serializer : SwiftDecodableSerializer<GroupChatItemsResponse>("GroupChatItemsResponse") {
        override fun deserialize(decoder: Decoder): GroupChatItemsResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatItemsResponse(
                status = c.lossyString("status"),
                items = c.lossyRows("items", GroupChatMessage.serializer()),
                maxIds = c.lossyLong("max_ids"),
            )
        }
    }

    companion object {
        /** 한 번에 물을 수 있는 id 수(서버 `max_ids`). */
        const val maxIDs = 100
    }
}

// ---------------------------------------------------------------- 1:1 (§3)

/** `message_react(p_message_id, p_key, p_on)` — 1:1 글 id 는 uuid 글자. */
@Serializable
data class MessageReactRequest(
    @SerialName("p_message_id") val pMessageId: String,
    @SerialName("p_key") val pKey: String,
    @SerialName("p_on") val pOn: Boolean,
)

/** `message_reactions(p_peer, p_ids)` — 받아 둔 글의 반응만 다시 읽기(100개까지). */
@Serializable
data class MessageReactionsRequest(@SerialName("p_peer") val pPeer: String, @SerialName("p_ids") val pIds: List<String>)

/** 1:1 반응 읽기 답 — 그 대화의 30일 안 글만 · 반응이 없는 글도 빈 배열(칩 지우기용) · 차단 사이면 빈 목록. */
@Serializable(with = MessageReactionsResponse.Serializer::class)
data class MessageReactionsResponse(val status: String? = null, val items: List<MessageReactionsItem>? = null) {
    object Serializer : SwiftDecodableSerializer<MessageReactionsResponse>("MessageReactionsResponse") {
        override fun deserialize(decoder: Decoder): MessageReactionsResponse {
            val c = SwiftDecoding.keyed(decoder)
            return MessageReactionsResponse(status = c.lossyString("status"), items = c.lossyRows("items", MessageReactionsItem.serializer()))
        }
    }

    companion object {
        const val maxIDs = 100
    }
}

@Serializable(with = MessageReactionsItem.Serializer::class)
data class MessageReactionsItem(val messageId: String, val reactions: List<ChatReaction> = emptyList()) {
    object Serializer : SwiftDecodableSerializer<MessageReactionsItem>("MessageReactionsItem") {
        override fun deserialize(decoder: Decoder): MessageReactionsItem {
            val c = SwiftDecoding.keyed(decoder)
            return MessageReactionsItem(
                messageId = c.string("message_id").lowercase(),
                reactions = c.lossyRows("reactions", ChatReaction.serializer()).orEmpty(),
            )
        }
    }
}

/**
 * 〔판 13 · A46〕 `team_chat_hide` 의 답(§2-6): `{status, message_id, hidden, changed, hidden_kind}` — 이미 그 상태면 `changed:false`
 * (이미 운영자가 가린 글을 가리면 `hidden_kind:'admin'`). 상태값: unauthorized → not_enabled → suspended → forbidden → not_found →
 * 가리기 admin_decided / 풀기 admin_hidden → ok · 드물게 invalid.
 */
@Serializable(with = GroupChatHideResponse.Serializer::class)
data class GroupChatHideResponse(
    val status: String? = null,
    val messageId: Long? = null,
    val hidden: Boolean? = null,
    val changed: Boolean? = null,
    val hiddenKind: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupChatHideResponse>("GroupChatHideResponse") {
        override fun deserialize(decoder: Decoder): GroupChatHideResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupChatHideResponse(
                status = c.lossyString("status"),
                messageId = c.lossyLong("message_id"),
                hidden = c.lossyBool("hidden"),
                changed = c.lossyBool("changed"),
                hiddenKind = c.lossyString("hidden_kind"),
            )
        }
    }
}

/** `team_chat_hide(p_team_id, p_message_id, p_hidden)` — [pHidden] 은 늘 싣는다(true 가리기 · false 다시 보이기 — 서버 기본값에 맡기지 않는다). */
@Serializable
data class TeamChatHideRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_message_id") val pMessageId: Long,
    @SerialName("p_hidden") val pHidden: Boolean,
)
