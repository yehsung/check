// 계약: .claude/feature-survey-1218/deferred/server/A06-chat-unsend-contract.md §2
// 〔판 16 다음 · A06〕 얇은 함수 — null = 함수 없는 서버(404 · PGRST202) → 스토어가 [지우기]를 닫는다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.ChatUnsendResponse
import com.yehsung.aingcheck.core.wire.models.MessageUnsendRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatUnsendRequest

object ChatUnsendRPCPaths {
    const val messageUnsend = "/rest/v1/rpc/message_unsend"
    const val teamChatUnsend = "/rest/v1/rpc/team_chat_unsend"
}

/** `message_unsend(p_message_id)` — 1:1 글 하나를 '지운 글이에요'로. */
suspend fun SupabaseWorkService.unsendMessage(accessToken: String, messageID: String): ChatUnsendResponse? =
    groupLayerRPC(
        ChatUnsendRPCPaths.messageUnsend,
        encode(MessageUnsendRequest.serializer(), MessageUnsendRequest(messageID.lowercase())),
        accessToken, ChatUnsendResponse.serializer(),
    )

/** `team_chat_unsend(p_team_id, p_message_id)` — 대화방 글 하나를 '지운 글이에요'로. */
suspend fun SupabaseWorkService.unsendGroupChat(accessToken: String, teamID: String, messageID: Long): ChatUnsendResponse? =
    groupLayerRPC(
        ChatUnsendRPCPaths.teamChatUnsend,
        encode(TeamChatUnsendRequest.serializer(), TeamChatUnsendRequest(teamID, messageID)),
        accessToken, ChatUnsendResponse.serializer(),
    )
