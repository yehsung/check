// 계약: server-contract.md §3-6 · §1-11 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-4
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.messages.PrivateStorage
import com.yehsung.aingcheck.core.wire.messages.TeamChatPhotoWire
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

/**
 * `team_chat_send(p_team_id, p_body, p_client_message_id[, p_mentions])` — [clientMessageID] 는 클라가 만든 uuid(재시도에 같은 값).
 * 〔판 13 · 멘션〕 [mentions] 가 비면 `p_mentions` 키를 싣지 않는다(예전 바이트 그대로).
 */
suspend fun SupabaseWorkService.sendGroupChat(
    accessToken: String,
    teamID: String,
    body: String,
    clientMessageID: String,
    mentions: List<String> = emptyList(),
    replyTo: Long? = null,
): GroupChatSendResponse? {
    suspend fun post(reply: Long?) = groupLayerRPC(
        GroupChatRPCPaths.teamChatSend,
        encode(TeamChatSendRequest.serializer(), TeamChatSendRequest(teamID, body, clientMessageID, mentions.takeIf { it.isNotEmpty() }, reply)),
        accessToken, GroupChatSendResponse.serializer(),
    )
    // 〔판 16 다음 · 답장〕 p_reply_to 를 모르는 서버(함수 못 찾음 = null)면 한 번 키 없이 — 대화방을 숨기지 않게.
    return post(replyTo) ?: if (replyTo != null) post(null) else null
}

/** `team_chat_send_photo(…)` — `p_body` 는 글이 있을 때만 키(§13-7 고친 서명의 기본값 null — [TeamChatSendPhotoRequest] 머리 주석). */
suspend fun SupabaseWorkService.sendGroupChatPhoto(
    accessToken: String,
    teamID: String,
    photoPath: String,
    width: Long,
    height: Long,
    body: String?,
    clientMessageID: String,
    replyTo: Long? = null,
): GroupChatSendResponse? {
    suspend fun post(reply: Long?) = groupLayerRPC(
        GroupChatRPCPaths.teamChatSendPhoto,
        encode(TeamChatSendPhotoRequest.serializer(), TeamChatSendPhotoRequest(teamID, photoPath, width, height, body, clientMessageID, reply)),
        accessToken, GroupChatSendResponse.serializer(),
    )
    return post(replyTo) ?: if (replyTo != null) post(null) else null
}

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
 * 〔WP-12〕 올리기 전 두 가지를 스스로 막는다(요청을 내지 않는다): 경로가 세 마디 소문자 uuid 모양이 아니면 [PrivateStorageError.invalidPath] ·
 * 5MB([TeamChatPhotoWire.maxUploadBytes])를 넘으면 [PrivateStorageError.tooLarge].
 */
suspend fun SupabaseWorkService.uploadGroupChatPhoto(accessToken: String, teamID: String, userID: String, jpeg: ByteArray, fileID: String): String {
    val path = TeamChatPhotoWire.uploadPath(teamID, userID, fileID)
    if (!TeamChatPhotoWire.isServerShaped(path)) throw PrivateStorageError.invalidPath
    if (jpeg.size.toLong() > TeamChatPhotoWire.maxUploadBytes) throw PrivateStorageError.tooLarge
    return uploadPrivateObject(GroupChatPhotoPath.bucket, path, jpeg, PrivateStorage.jpegContentType, accessToken)
}

/**
 * 〔WP-12〕 대화방 사진 바이트를 받는다: `POST /storage/v1/object/sign/team-chat-photos/<path>` → 받은 서명 URL 을 **머리글 · 토큰 없이** GET
 * (계약 §13-1 #1b). 읽기 판정은 서버 `team_chat_photo_readable`(들어오기 전 글 · 차단 사이 · 가린 글이면 서명 거절 400/403/404 →
 * [PrivateStorageError.forbidden] · [PrivateStorageError.objectMissing] · InvalidResponse(400)). 경로가 서버 모양이 아니면 요청을 내지 않는다.
 * 서명 URL 은 비밀이다 — 로그에 남기지 않는다.
 */
suspend fun SupabaseWorkService.fetchGroupChatPhotoData(accessToken: String, path: String): ByteArray {
    if (!TeamChatPhotoWire.isServerShaped(path)) throw PrivateStorageError.invalidPath
    return downloadPrivateObjectViaSignedURL(TeamChatPhotoWire.bucket, path, TeamChatPhotoWire.signedURLSeconds, accessToken)
}
