// 계약: server-contract.md §3-2 team_mine(최대 5 · 처음 든 그룹 먼저 · pending_requests · chat_unread) · team_request_cancel · §13-7 requests_out ·
//       checkcore-group-layer.md §3-3 (g1) · WBS WP-07 '내 그룹 목록' · layout-B.md('내 그룹 2/5' 시트 — 내 그룹 · 그룹 더하기)
// 〔판 10 · WP-07〕 내 그룹 목록 화면의 상태: 줄 모양(역할 배지 · 가입 요청 수 · 안 읽은 글) · 고르기 · 승인 기다리는 요청 거두기 · 코드 칸.
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.normalizeInviteCode
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.GroupVisibility
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 내 그룹 한 줄의 보여 줄 값(순수 — 화면은 그리기만). */
data class GroupListRow(
    val teamID: String,
    val name: String,
    /** '그룹장' · '부그룹장'(그룹원은 null — 배지 없음). */
    val roleBadge: String?,
    /** '공개' · '비공개'. */
    val visibilityBadge: String?,
    val approvalBadge: String?,
    val operatorBadge: String?,
    /** '3명 · 주 40시간'. */
    val detail: String,
    /** '가입 요청 2'(그룹장 · 부그룹장 · 0 이면 null). */
    val pendingRequests: String?,
    /** '새 글 4'(대화방 문이 열렸을 때 · 0 이면 null). */
    val chatUnread: String?,
    val isSelected: Boolean,
    /** 〔판 13 · 그룹 사진 #6〕 team_mine `photo_path`(없거나 가렸으면 null — 첫 글자 네모). */
    val photoPath: String? = null,
)

/** 줄 만들기 규칙(순수 — 시험이 잰다). */
object GroupListRules {
    fun rows(groups: List<GroupSummary>, selectedID: String?, chatOpen: Boolean): List<GroupListRow> = groups.map { g ->
        val role = GroupRole.resolve(g.role)
        val detail = listOfNotNull(g.memberCount?.let(GroupListText::memberCount), g.weeklyGoalHours?.let(GroupListText::goalPerWeek)).joinToString(" · ")
        GroupListRow(
            teamID = g.teamId,
            name = GroupListText.name(g.name),
            roleBadge = GroupListText.roleBadge(role),
            visibilityBadge = when (g.visibility) {
                GroupVisibility.public -> GroupListText.publicBadge
                GroupVisibility.private -> GroupListText.privateBadge
                else -> null
            },
            approvalBadge = if (g.joinPolicy == GroupJoinPolicy.approval) GroupListText.approvalBadge else null,
            operatorBadge = if (g.adminManaged == true) GroupListText.operatorBadge else null,
            detail = detail,
            pendingRequests = g.pendingRequests?.takeIf { it > 0 && GroupRole.canManageRequests(role) }?.let(GroupListText::pendingRequests),
            chatUnread = g.chatUnread?.takeIf { it > 0 && chatOpen }?.let(GroupListText::chatUnread),
            isSelected = g.teamId == selectedID,
            photoPath = g.photoPath,
        )
    }

    /** 내가 낸 대기 중 요청 줄 이름. */
    fun requestName(request: GroupOutgoingRequest): String = GroupListText.name(request.name)
}

/**
 * 내 그룹 목록 화면(WP-07 — 화면마다 하나). 값은 그룹 스토어(소속 · 고른 그룹 · 내 요청)가 쥐고, 이 스토어는 화면이 떴을 때 다시 읽기 ·
 * 고르기 · 요청 거두기 · 코드 칸을 맡는다. 문이 닫혀 있으면(legacy) 아무것도 부르지 않는다.
 */
class GroupListStore(val groups: GroupsStore) {
    /** 그룹 더하기의 코드 칸(화면이 쓴다). [들어가기] 는 코드 시트를 연다. */
    var code: String by mutableStateOf("")

    /** 요청 거두기 결과 한 줄. */
    var notice: GroupCancelResult? by mutableStateOf(null)
        private set

    private var cancelling: Set<String> by mutableStateOf(emptySet())

    private val context get() = groups.context

    val normalizedCode: String get() = normalizeInviteCode(code)

    fun isCancelling(teamID: String): Boolean = teamID in cancelling

    fun rows(): List<GroupListRow> = GroupListRules.rows(groups.groups, groups.selectedGroupID, groups.chatOpen)

    /** 화면이 떴다 — 가입 요청 수 · 안 읽은 글이 낡지 않게 한 번 다시 읽는다(문이 열렸을 때만). */
    fun appear(): Job? = if (groups.isOpen) groups.refresh() else null

    fun select(teamID: String): Boolean = groups.select(teamID)

    /** 승인 기다리는 요청 [요청 거두기]. */
    fun cancelRequest(teamID: String): Job? {
        if (!groups.isOpen || teamID in cancelling) return null
        val generation = context.generation
        cancelling = cancelling + teamID
        notice = null
        return groups.scope.launch {
            val result = groups.cancelOutgoingRequest(teamID)
            if (generation != context.generation) return@launch
            cancelling = cancelling - teamID
            notice = result
        }
    }

    fun dismissNotice() {
        notice = null
    }
}
