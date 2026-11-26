// 계약: server-contract.md §3-2 · §3-8(team_megaphone_hide) · §13-2 ◇31·◇39 · §13-6 A (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §1-1 · §4-2 · §4-5
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.EmptyBody
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupCreateResponse
import com.yehsung.aingcheck.core.wire.models.GroupDisbandResponse
import com.yehsung.aingcheck.core.wire.models.GroupJoinRequestList
import com.yehsung.aingcheck.core.wire.models.GroupJoinResponse
import com.yehsung.aingcheck.core.wire.models.GroupLeaveResponse
import com.yehsung.aingcheck.core.wire.models.GroupList
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupPrefsResponse
import com.yehsung.aingcheck.core.wire.models.GroupPreviewResponse
import com.yehsung.aingcheck.core.wire.models.GroupRotateCodeResponse
import com.yehsung.aingcheck.core.wire.models.GroupUpdateResponse
import com.yehsung.aingcheck.core.wire.models.PublicGroupPage
import com.yehsung.aingcheck.core.wire.models.RPCStatusResponse
import com.yehsung.aingcheck.core.wire.models.ServerCursor
import com.yehsung.aingcheck.core.wire.models.TeamCodeRequest
import com.yehsung.aingcheck.core.wire.models.TeamCreateRequest
import com.yehsung.aingcheck.core.wire.models.TeamIDRequest
import com.yehsung.aingcheck.core.wire.models.TeamMegaphoneHideRequest
import com.yehsung.aingcheck.core.wire.models.TeamMemberRequest
import com.yehsung.aingcheck.core.wire.models.TeamPatchRequest
import com.yehsung.aingcheck.core.wire.models.TeamPublicListRequest
import com.yehsung.aingcheck.core.wire.models.TeamRequestDecideRequest
import com.yehsung.aingcheck.core.wire.models.TeamRotateCodeRequest
import com.yehsung.aingcheck.core.wire.models.TeamSetRoleRequest
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.json.JsonPrimitive

// 그룹 RPC 얇은 함수(checkcore §4-2 의 이름을 Kotlin 으로). 규칙(checkcore §0 #2 · P3):
//  · **얇은 함수는 `T?` 를 돌려준다 — null = 그 서버에 함수가 없다**(404 · PGRST202). 상태값은 응답의 `status` 로 본다.
//    그 밖 오류(401 · 5xx · 네트워크 · 디코드)는 지금처럼 던진다.
//  · 래퍼는 모드를 모른다 — legacy 의 `not_enabled` 를 옛 길로 접는 합본(`loadMyGroups` · `joinGroupOrTeam` …)은 스토어 WP 몫이다.
//  · 경로 상수는 이 파일에 둔다(SupabaseWorkService.kt 에 두지 않는다 — 뜨거운 파일).
//  · 본문의 새 인자는 값이 있을 때만 키를 싣는다(서버 기본값을 쓰게). 이 파일의 함수는 기본값 없는 인자가 늘 값이 있다.

/** 그룹 RPC 경로(계약 §3-2 · §3-8). */
object GroupRPCPaths {
    const val teamMine = "/rest/v1/rpc/team_mine"
    const val teamPreview = "/rest/v1/rpc/team_preview"
    const val teamPublicList = "/rest/v1/rpc/team_public_list"
    const val teamCreate = "/rest/v1/rpc/team_create"
    const val teamJoin = "/rest/v1/rpc/team_join"
    const val teamJoinPublic = "/rest/v1/rpc/team_join_public"
    const val teamRequestCancel = "/rest/v1/rpc/team_request_cancel"
    const val teamRequests = "/rest/v1/rpc/team_requests"
    const val teamRequestDecide = "/rest/v1/rpc/team_request_decide"
    const val teamLeave = "/rest/v1/rpc/team_leave"
    const val teamKick = "/rest/v1/rpc/team_kick"
    const val teamSetRole = "/rest/v1/rpc/team_set_role"
    const val teamTransferOwner = "/rest/v1/rpc/team_transfer_owner"
    const val teamDisband = "/rest/v1/rpc/team_disband"
    const val teamUpdate = "/rest/v1/rpc/team_update"
    const val teamRotateCode = "/rest/v1/rpc/team_rotate_code"
    const val teamSetMyPrefs = "/rest/v1/rpc/team_set_my_prefs"
    const val teamMegaphoneHide = "/rest/v1/rpc/team_megaphone_hide"
}

// ---------------------------------------------------------------- 이 층 공용 몸통

/**
 * 얇은 RPC 한 번(POST). 함수가 없는 서버(404 · PGRST202 — [ServiceErrorClassifier.isMissingFunction])면 **null**, 그 밖 오류는 던진다.
 * [accessToken] 이 null 이면 anon 키로 부른다(로그인 전 — `team_preview` · `check_display_name`, 문지기 허용 경로 ◇31).
 */
internal suspend fun <T> SupabaseWorkService.groupLayerRPC(
    path: String,
    body: ByteArray,
    accessToken: String?,
    response: DeserializationStrategy<T>,
): T? {
    val data = try {
        send(path, "POST", emptyList(), body, accessToken, null)
    } catch (e: SupabaseWorkServiceError) {
        if (ServiceErrorClassifier.isMissingFunction(e)) return null
        throw e
    }
    return decode(response, data)
}

/** 인자 없는 RPC 의 본문 `{}`(PostgREST 는 본문 키 집합으로 함수를 고른다). */
internal fun SupabaseWorkService.groupLayerEmptyBody(): ByteArray = encode(EmptyBody.serializer(), EmptyBody())

// ---------------------------------------------------------------- 내 그룹 · 미리보기 · 찾기

/** `team_mine()` — 내 그룹 목록(legacy 에서도 같은 모양, §13-6 B). 없음 → null. */
suspend fun SupabaseWorkService.fetchGroups(accessToken: String): GroupList? =
    groupLayerRPC(GroupRPCPaths.teamMine, groupLayerEmptyBody(), accessToken, GroupList.serializer())

/**
 * `team_preview(p_code)` — 초대 미리보기(**anon 가능** · 문지기 허용 경로). legacy 면 어떤 코드에도 `not_enabled`(◇39).
 * [accessToken] 은 로그인한 숨김 계정의 앱 안 미리보기(Phase B)에만 준다 — checkcore 서명(`previewGroup(code:)`)에 더한 기본값 인자.
 * 〔판 10 · WP-22〕 토큰을 주면 답의 `team` 에 `id` · `is_member` 가 더 온다(§13-7 11-26) — anon(토큰 없음)에는 없다.
 * 코드는 지금 `lookup_team_by_code` 와 같은 정규화(대문자 · 공백·하이픈 제거)를 거친다(서버도 같은 규칙으로 다시 접는다).
 */
suspend fun SupabaseWorkService.previewGroup(code: String, accessToken: String? = null): GroupPreviewResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamPreview, encode(TeamCodeRequest.serializer(), TeamCodeRequest(normalizeInviteCode(code))),
        accessToken, GroupPreviewResponse.serializer(),
    )

/** `team_public_list(p_query, p_limit, p_after)` — null 인자는 키를 빼서 서버 기본값(null · 30 · 처음). [after] 는 받은 `next` 그대로. */
suspend fun SupabaseWorkService.fetchPublicGroups(
    accessToken: String,
    query: String? = null,
    limit: Long? = null,
    after: JsonPrimitive? = null,
): PublicGroupPage? =
    groupLayerRPC(
        GroupRPCPaths.teamPublicList,
        encode(TeamPublicListRequest.serializer(), TeamPublicListRequest(query, limit, ServerCursor.of(after))),
        accessToken, PublicGroupPage.serializer(),
    )

// ---------------------------------------------------------------- 만들기 · 들어가기 · 요청

/** `team_create(…)` — null 인자는 키를 빼서 서버 기본값(목표 60 · public · open). [requestID] 는 두 번 눌림 막기(재시도에 같은 uuid). */
suspend fun SupabaseWorkService.createGroup(
    accessToken: String,
    name: String,
    weeklyGoalHours: Long? = null,
    visibility: String? = null,
    joinPolicy: String? = null,
    requestID: String,
): GroupCreateResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamCreate,
        encode(TeamCreateRequest.serializer(), TeamCreateRequest(name, weeklyGoalHours, visibility, joinPolicy, requestID)),
        accessToken, GroupCreateResponse.serializer(),
    )

/** `team_join(p_code)` — 코드·링크로 들어가기(승인제면 `requested`). 코드는 [previewGroup] 과 같은 정규화. */
suspend fun SupabaseWorkService.joinGroup(accessToken: String, code: String): GroupJoinResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamJoin, encode(TeamCodeRequest.serializer(), TeamCodeRequest(normalizeInviteCode(code))),
        accessToken, GroupJoinResponse.serializer(),
    )

/** `team_join_public(p_team_id)` — 공개 목록에서 들어가기. */
suspend fun SupabaseWorkService.joinPublicGroup(accessToken: String, teamID: String): GroupJoinResponse? =
    groupLayerRPC(GroupRPCPaths.teamJoinPublic, teamIDBody(teamID), accessToken, GroupJoinResponse.serializer())

/** `team_request_cancel(p_team_id)` — 내 요청 거두기. */
suspend fun SupabaseWorkService.cancelJoinRequest(accessToken: String, teamID: String): RPCStatusResponse? =
    groupLayerRPC(GroupRPCPaths.teamRequestCancel, teamIDBody(teamID), accessToken, RPCStatusResponse.serializer())

/** `team_requests(p_team_id)` — 받은 요청(그룹장·부그룹장). */
suspend fun SupabaseWorkService.fetchJoinRequests(accessToken: String, teamID: String): GroupJoinRequestList? =
    groupLayerRPC(GroupRPCPaths.teamRequests, teamIDBody(teamID), accessToken, GroupJoinRequestList.serializer())

/** `team_request_decide(p_request_id, p_approve)`. */
suspend fun SupabaseWorkService.decideJoinRequest(accessToken: String, requestID: String, approve: Boolean): RPCStatusResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamRequestDecide,
        encode(TeamRequestDecideRequest.serializer(), TeamRequestDecideRequest(requestID, approve)),
        accessToken, RPCStatusResponse.serializer(),
    )

// ---------------------------------------------------------------- 나가기 · 관리

/** `team_leave(p_team_id)` — 그룹장은 넘긴 뒤에만(혼자면 해산). */
suspend fun SupabaseWorkService.leaveGroup(accessToken: String, teamID: String): GroupLeaveResponse? =
    groupLayerRPC(GroupRPCPaths.teamLeave, teamIDBody(teamID), accessToken, GroupLeaveResponse.serializer())

/** `team_kick(p_team_id, p_user_id)`. */
suspend fun SupabaseWorkService.kickMember(accessToken: String, teamID: String, userID: String): RPCStatusResponse? =
    groupLayerRPC(GroupRPCPaths.teamKick, memberBody(teamID, userID), accessToken, RPCStatusResponse.serializer())

/** `team_set_role(p_team_id, p_user_id, p_role)` — deputy ↔ member([com.yehsung.aingcheck.core.wire.models.GroupRole]). */
suspend fun SupabaseWorkService.setMemberRole(accessToken: String, teamID: String, userID: String, role: String): RPCStatusResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamSetRole, encode(TeamSetRoleRequest.serializer(), TeamSetRoleRequest(teamID, userID, role)),
        accessToken, RPCStatusResponse.serializer(),
    )

/** `team_transfer_owner(p_team_id, p_user_id)` — 옛 그룹장은 부그룹장. */
suspend fun SupabaseWorkService.transferOwnership(accessToken: String, teamID: String, userID: String): RPCStatusResponse? =
    groupLayerRPC(GroupRPCPaths.teamTransferOwner, memberBody(teamID, userID), accessToken, RPCStatusResponse.serializer())

/** `team_disband(p_team_id)`. */
suspend fun SupabaseWorkService.disbandGroup(accessToken: String, teamID: String): GroupDisbandResponse? =
    groupLayerRPC(GroupRPCPaths.teamDisband, teamIDBody(teamID), accessToken, GroupDisbandResponse.serializer())

/** `team_update(p_team_id, p_patch)` — 주간 목표 바꾸기도 이것(`GroupPatch(weeklyGoalHours = N)`). 패치의 null 칸은 키가 빠진다(= 안 바꿈). */
suspend fun SupabaseWorkService.updateGroup(accessToken: String, teamID: String, patch: GroupPatch): GroupUpdateResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamUpdate,
        encode(TeamPatchRequest.serializer(GroupPatch.serializer()), TeamPatchRequest(teamID, patch)),
        accessToken, GroupUpdateResponse.serializer(),
    )

/**
 * `team_rotate_code(p_team_id, p_expires_at, p_max_uses)` — null 은 키를 빼서 '만료 없음 · 횟수 없음'. 시각은 초 단위 UTC ISO.
 * 〔판 10 · WP-22〕 답의 `invite`(team_mine.invite 와 같은 모양 — §13-7 11-26)로 새 코드 · 링크 · 만료 · 횟수를 바로 쓴다.
 */
suspend fun SupabaseWorkService.rotateInviteCode(
    accessToken: String,
    teamID: String,
    expiresAt: SwiftDate? = null,
    maxUses: Long? = null,
): GroupRotateCodeResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamRotateCode,
        encode(TeamRotateCodeRequest.serializer(), TeamRotateCodeRequest(teamID, expiresAt?.let { formatDate(it) }, maxUses)),
        accessToken, GroupRotateCodeResponse.serializer(),
    )

/** `team_set_my_prefs(p_team_id, p_patch)` — 키 넷만(show_work · notify_muted · chat_muted · celebrate). null 칸은 안 바꿈. */
suspend fun SupabaseWorkService.setMyGroupPrefs(accessToken: String, teamID: String, patch: GroupPrefs): GroupPrefsResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamSetMyPrefs,
        encode(TeamPatchRequest.serializer(GroupPrefs.serializer()), TeamPatchRequest(teamID, patch)),
        accessToken, GroupPrefsResponse.serializer(),
    )

/** `team_megaphone_hide(p_megaphone_id)` — 그 그룹의 그룹장·부그룹장이 확성기를 내린다(checkcore §4-5 `hideGroupMegaphone`). 없음 → 단추 숨김. */
suspend fun SupabaseWorkService.hideGroupMegaphone(accessToken: String, megaphoneID: String): RPCStatusResponse? =
    groupLayerRPC(
        GroupRPCPaths.teamMegaphoneHide, encode(TeamMegaphoneHideRequest.serializer(), TeamMegaphoneHideRequest(megaphoneID)),
        accessToken, RPCStatusResponse.serializer(),
    )

private fun SupabaseWorkService.teamIDBody(teamID: String): ByteArray = encode(TeamIDRequest.serializer(), TeamIDRequest(teamID))

private fun SupabaseWorkService.memberBody(teamID: String, userID: String): ByteArray =
    encode(TeamMemberRequest.serializer(), TeamMemberRequest(teamID, userID))
