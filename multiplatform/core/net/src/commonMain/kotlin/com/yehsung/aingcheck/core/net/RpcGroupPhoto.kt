// 계약: .claude/group-photo-1206/CONTRACT.md §2-2 · §2-3 (team_photo_begin · team_set_photo · team_remove_photo · Storage team-photos)
// 〔판 13 · 그룹 사진〕 얇은 함수 — RpcGroups.kt 와 같은 규칙(T? · null = 그 서버에 함수가 없다 · 상태는 응답 status).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import com.yehsung.aingcheck.core.wire.models.GroupPhotoBeginResponse
import com.yehsung.aingcheck.core.wire.models.GroupPhotoResponse
import com.yehsung.aingcheck.core.wire.models.TeamIDRequest
import com.yehsung.aingcheck.core.wire.models.TeamSetPhotoRequest

/** 그룹 사진 RPC 경로. */
object GroupPhotoRPCPaths {
    const val teamPhotoBegin = "/rest/v1/rpc/team_photo_begin"
    const val teamSetPhoto = "/rest/v1/rpc/team_set_photo"
    const val teamRemovePhoto = "/rest/v1/rpc/team_remove_photo"
}

/** `team_photo_begin(p_team_id)` — 서버가 올릴 경로를 내준다(앱이 짓지 않는다). 없음 → null. */
suspend fun SupabaseWorkService.beginGroupPhoto(accessToken: String, teamID: String): GroupPhotoBeginResponse? =
    groupLayerRPC(
        GroupPhotoRPCPaths.teamPhotoBegin,
        encode(TeamIDRequest.serializer(), TeamIDRequest(teamID)),
        accessToken, GroupPhotoBeginResponse.serializer(),
    )

/** `team_set_photo(p_team_id, p_path)` — 올린 파일을 그룹 사진으로 적는다. 없음 → null. */
suspend fun SupabaseWorkService.setGroupPhoto(accessToken: String, teamID: String, path: String): GroupPhotoResponse? =
    groupLayerRPC(
        GroupPhotoRPCPaths.teamSetPhoto,
        encode(TeamSetPhotoRequest.serializer(), TeamSetPhotoRequest(teamID, path)),
        accessToken, GroupPhotoResponse.serializer(),
    )

/** `team_remove_photo(p_team_id)` — 첫 글자 표지로 되돌린다. 파일은 서버 청소가 지운다(앱은 Storage 를 지우지 않는다). 없음 → null. */
suspend fun SupabaseWorkService.removeGroupPhoto(accessToken: String, teamID: String): GroupPhotoResponse? =
    groupLayerRPC(
        GroupPhotoRPCPaths.teamRemovePhoto,
        encode(TeamIDRequest.serializer(), TeamIDRequest(teamID)),
        accessToken, GroupPhotoResponse.serializer(),
    )

/**
 * Storage 올리기 POST `/storage/v1/object/team-photos/<path>`. **x-upsert 없음 · cache-control 없음**(계약 §2-2 — 같은 경로를 덮지 않는다).
 * 경로는 [GroupPhotoPath.isServerShaped] 꼴만 받는다(평평한 경로라 [uploadPrivateObject] 를 쓰면 모두 invalidPath 로 떨어진다).
 * 실패는 [privateStorageError] 로 읽어 던진다 — 409·duplicate = [PrivateStorageError.alreadyExists], 413 = tooLarge, 400 본문 statusCode 403 = forbidden.
 */
suspend fun SupabaseWorkService.uploadGroupPhoto(accessToken: String, path: String, jpeg: ByteArray) {
    if (!GroupPhotoPath.isServerShaped(path)) throw PrivateStorageError.invalidPath
    if (jpeg.isEmpty() || jpeg.size > GroupPhotoPath.bucketLimitBytes) throw PrivateStorageError.tooLarge
    val r = rawRequest(GroupPhotoPath.objectEndpoint(path), "POST", emptyList(), jpeg, GroupPhotoPath.contentType, accessToken, null, emptyMap())
    if (r.statusCode !in 200..299) throw privateStorageError(r.statusCode, r.body, PrivateStorageOperation.upload)
}
