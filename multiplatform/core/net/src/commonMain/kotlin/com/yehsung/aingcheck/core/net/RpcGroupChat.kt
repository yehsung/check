// 계약: server-contract.md §3-6 · §1-11 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-4
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.messages.PrivateStorage
import com.yehsung.aingcheck.core.wire.models.GroupChatPage
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoPath
import com.yehsung.aingcheck.core.wire.models.GroupChatSendResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatUnreadList
import com.yehsung.aingcheck.core.wire.models.RPCStatusResponse
import com.yehsung.aingcheck.core.wire.models.TeamChatMarkReadRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatPageRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatSendPhotoRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatSendRequest

// 그룹 대화방(얇은 함수 — null = 함수 없는 서버 → 화면 숨김). legacy 면 모든 함수가 `not_enabled`.
// 사진은 지금 비공개 저장소 길(uploadPrivateObject)에 버킷·경로만 바꿔 올린다 — Storage 라 '함수 없음'이 없다(버킷이 없으면
// DatabaseSchemaMissing 으로 던진다).

/** 대화방 RPC 경로(계약 §3-6). */
object GroupChatRPCPaths {
    const val teamChatSend = "/rest/v1/rpc/team_chat_send"
    const val teamChatSendPhoto = "/rest/v1/rpc/team_chat_send_photo"
    const val teamChatPage = "/rest/v1/rpc/team_chat_page"
    const val teamChatMarkRead = "/rest/v1/rpc/team_chat_mark_read"
    const val teamChatUnread = "/rest/v1/rpc/team_chat_unread"
}

/** `team_chat_send(p_team_id, p_body, p_client_message_id)` — [clientMessageID] 는 클라가 만든 uuid(재시도에 같은 값). */
suspend fun SupabaseWorkService.sendGroupChat(accessToken: String, teamID: String, body: String, clientMessageID: String): GroupChatSendResponse? =
    groupLayerRPC(
        GroupChatRPCPaths.teamChatSend,
        encode(TeamChatSendRequest.serializer(), TeamChatSendRequest(teamID, body, clientMessageID)),
        accessToken, GroupChatSendResponse.serializer(),
    )

/** `team_chat_send_photo(…)` — 여섯 키를 늘 싣는다(글이 없으면 `"p_body": null` — [TeamChatSendPhotoRequest] 머리 주석). */
suspend fun SupabaseWorkService.sendGroupChatPhoto(
    accessToken: String,
    teamID: String,
    photoPath: String,
    width: Long,
    height: Long,
    body: String?,
    clientMessageID: String,
): GroupChatSendResponse? =
    groupLayerRPC(
        GroupChatRPCPaths.teamChatSendPhoto,
        encode(TeamChatSendPhotoRequest.serializer(), TeamChatSendPhotoRequest(teamID, photoPath, width, height, body, clientMessageID)),
        accessToken, GroupChatSendResponse.serializer(),
    )

/** `team_chat_page(p_team_id, p_before, p_limit)` — null 은 키를 빼서 서버 기본값(최신부터 · 50줄). 다음 쪽은 `page.nextBefore`. */
suspend fun SupabaseWorkService.fetchGroupChatPage(accessToken: String, teamID: String, before: Long? = null, limit: Long? = null): GroupChatPage? =
    groupLayerRPC(
        GroupChatRPCPaths.teamChatPage, encode(TeamChatPageRequest.serializer(), TeamChatPageRequest(teamID, before, limit)),
        accessToken, GroupChatPage.serializer(),
    )

/** `team_chat_mark_read(p_team_id, p_up_to)` — 안 읽은 수 커서만 옮긴다(읽음 표시 없음). */
suspend fun SupabaseWorkService.markGroupChatRead(accessToken: String, teamID: String, upTo: Long): RPCStatusResponse? =
    groupLayerRPC(
        GroupChatRPCPaths.teamChatMarkRead, encode(TeamChatMarkReadRequest.serializer(), TeamChatMarkReadRequest(teamID, upTo)),
        accessToken, RPCStatusResponse.serializer(),
    )

/** `team_chat_unread()` — 그룹별 안 읽은 수(배지). */
suspend fun SupabaseWorkService.fetchGroupChatUnread(accessToken: String): GroupChatUnreadList? =
    groupLayerRPC(GroupChatRPCPaths.teamChatUnread, groupLayerEmptyBody(), accessToken, GroupChatUnreadList.serializer())

/**
 * 대화방 사진 한 장을 올리고 그 경로를 돌려준다(`team-chat-photos/<team>/<나>/<fileID>.jpg`, 소문자). [fileID] 는 시도마다 새 uuid(같은 경로를
 * 덮지 않는다 — x-upsert 없음). 돌려준 경로를 [sendGroupChatPhoto] 의 photoPath 로 싣는다.
 */
suspend fun SupabaseWorkService.uploadGroupChatPhoto(accessToken: String, teamID: String, userID: String, jpeg: ByteArray, fileID: String): String =
    uploadPrivateObject(
        GroupChatPhotoPath.bucket, GroupChatPhotoPath.objectPath(teamID, userID, fileID), jpeg, PrivateStorage.jpegContentType, accessToken,
    )
