// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-2 · §2-3 · §2-5 · §3-1 · §3-2 (서버 12-06 03:33 운영 · 반응 스위치 꺼짐)
// 〔판 13 · 반응〕 얇은 함수 — null = 함수 없는 서버(404 · PGRST202) → 스토어가 반응 문을 닫는다(되돌리기 대비).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.ChatReactResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatHideResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatItemsResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatReactionPeople
import com.yehsung.aingcheck.core.wire.models.MessageReactRequest
import com.yehsung.aingcheck.core.wire.models.MessageReactionsRequest
import com.yehsung.aingcheck.core.wire.models.MessageReactionsResponse
import com.yehsung.aingcheck.core.wire.models.TeamChatHideRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatItemsRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatReactRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatReactionPeopleRequest

/** 반응 RPC 경로. */
object ChatReactionRPCPaths {
    const val teamChatReact = "/rest/v1/rpc/team_chat_react"
    const val teamChatReactionPeople = "/rest/v1/rpc/team_chat_reaction_people"
    const val teamChatItems = "/rest/v1/rpc/team_chat_items"
    const val messageReact = "/rest/v1/rpc/message_react"
    const val messageReactions = "/rest/v1/rpc/message_reactions"

    /** 〔판 13 · A46〕 그룹장 · 부그룹장 가리기(§2-6). */
    const val teamChatHide = "/rest/v1/rpc/team_chat_hide"
}

/** 〔판 13 · A46〕 `team_chat_hide(p_team_id, p_message_id, p_hidden)` — null = 함수 없는 서버(404) → 스토어가 가리기 메뉴를 닫는다. */
suspend fun SupabaseWorkService.hideGroupChat(accessToken: String, teamID: String, messageID: Long, hidden: Boolean): GroupChatHideResponse? =
    groupLayerRPC(
        ChatReactionRPCPaths.teamChatHide,
        encode(TeamChatHideRequest.serializer(), TeamChatHideRequest(teamID, messageID, hidden)),
        accessToken, GroupChatHideResponse.serializer(),
    )

/** `team_chat_react(p_team_id, p_message_id, p_key, p_on)` — `p_on` 은 늘 싣는다(떼기와 달기를 서버 기본값에 맡기지 않는다). */
suspend fun SupabaseWorkService.reactGroupChat(accessToken: String, teamID: String, messageID: Long, key: String, on: Boolean): ChatReactResponse? =
    groupLayerRPC(
        ChatReactionRPCPaths.teamChatReact,
        encode(TeamChatReactRequest.serializer(), TeamChatReactRequest(teamID, messageID, key, on)),
        accessToken, ChatReactResponse.serializer(),
    )

/** `team_chat_reaction_people(p_team_id, p_message_id)` — 칩을 길게 눌렀을 때만 부른다. */
suspend fun SupabaseWorkService.fetchGroupChatReactionPeople(accessToken: String, teamID: String, messageID: Long): GroupChatReactionPeople? =
    groupLayerRPC(
        ChatReactionRPCPaths.teamChatReactionPeople,
        encode(TeamChatReactionPeopleRequest.serializer(), TeamChatReactionPeopleRequest(teamID, messageID)),
        accessToken, GroupChatReactionPeople.serializer(),
    )

/** `team_chat_items(p_team_id, p_ids)` — [ids] 는 서로 다른 100개까지(부르는 쪽이 자른다). */
suspend fun SupabaseWorkService.fetchGroupChatItems(accessToken: String, teamID: String, ids: List<Long>): GroupChatItemsResponse? =
    groupLayerRPC(
        ChatReactionRPCPaths.teamChatItems,
        encode(TeamChatItemsRequest.serializer(), TeamChatItemsRequest(teamID, ids)),
        accessToken, GroupChatItemsResponse.serializer(),
    )

/** `message_react(p_message_id, p_key, p_on)` — 1:1 글 id 는 uuid 글자(소문자). */
suspend fun SupabaseWorkService.reactMessage(accessToken: String, messageID: String, key: String, on: Boolean): ChatReactResponse? =
    groupLayerRPC(
        ChatReactionRPCPaths.messageReact,
        encode(MessageReactRequest.serializer(), MessageReactRequest(messageID, key, on)),
        accessToken, ChatReactResponse.serializer(),
    )

/** `message_reactions(p_peer, p_ids)` — 받아 둔 글의 반응만(100개까지). */
suspend fun SupabaseWorkService.fetchMessageReactions(accessToken: String, peerID: String, ids: List<String>): MessageReactionsResponse? =
    groupLayerRPC(
        ChatReactionRPCPaths.messageReactions,
        encode(MessageReactionsRequest.serializer(), MessageReactionsRequest(peerID, ids)),
        accessToken, MessageReactionsResponse.serializer(),
    )
