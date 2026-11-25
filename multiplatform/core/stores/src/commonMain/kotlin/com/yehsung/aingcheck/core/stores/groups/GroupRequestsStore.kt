// 계약: server-contract.md §3-2 team_requests(p_team_id) → {status, items[{request_id, user: person__card, created_at}]} ·
// team_request_decide(p_request_id, p_approve) → ok · forbidden · not_found · full · limit_teams(+ 초안 G04: invalid = 요청한 사람 정지 · suspended = 내가 정지) ·
// §13-6 I(그룹 밖 = 별명·캐릭터만) ·
// checkcore-group-layer.md §3-3 · §4-2 (g1)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.decideJoinRequest
import com.yehsung.aingcheck.core.net.fetchJoinRequests
import com.yehsung.aingcheck.core.wire.models.GroupJoinRequest
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 목록 화면의 불러오기 상태. */
enum class GroupLoadState { Idle, Loading, Loaded, Failed }

/**
 * 〔판 10 · WP-08〕 받은 가입 요청(그룹장 · 부그룹장). 줄마다 별명 · 캐릭터 · 시각과 [받기]/[거절].
 *
 * - `full` '인원이 꽉 차서 받을 수 없어요' · `limit_teams` '그 사람은 이미 그룹이 5개예요' — 그 줄 아래 한 줄로 남는다(줄은 남긴다).
 * - `not_found`(다른 그룹장 · 부그룹장이 먼저 처리 · 요청 거둠 · 만료) → 줄을 빼고 '이미 처리된 요청이에요'.
 * - `forbidden`(역할이 바뀜) → team_mine 다시 + 한 줄.
 * - 받거나 거절하면 team_mine 을 다시 읽는다(`pending_requests` · `member_count`).
 */
class GroupRequestsStore(groups: GroupsStore, teamID: String) : GroupScopedStore(groups, teamID) {
    var items: List<GroupJoinRequest> by mutableStateOf(emptyList())
        private set

    var loadState: GroupLoadState by mutableStateOf(GroupLoadState.Idle)
        private set

    /** 처리 중인 요청 id. */
    var deciding: Set<String> by mutableStateOf(emptySet())
        private set

    /** 줄 아래 한 줄(요청 id → 글). */
    var rowNotices: Map<String, String> by mutableStateOf(emptyMap())
        private set

    var notice: String? by mutableStateOf(null)
        private set

    var noticeIsError: Boolean by mutableStateOf(false)
        private set

    /**
     * 〔WP-18〕 목록 읽기가 `forbidden` 으로 끝났다(역할을 잃음 — 그룹장 · 부그룹장이 아니다). 가입 요청 화면 목적지는 이 값을 보고 그룹 상세로 돌아간다
     * (가입 요청 푸시를 눌러 왔어도 빈 목록에 머물지 않는다). 다음 읽기가 ok 면 내린다.
     */
    var forbidden: Boolean by mutableStateOf(false)
        private set

    private var loadJob: Job? = null

    /** 불러온다(겹치면 하나). 문이 닫혀 있으면 부르지 않는다. */
    fun load(): Job? {
        loadJob?.takeIf { it.isActive }?.let { return it }
        if (!isAvailable) return null
        if (loadState != GroupLoadState.Loaded) loadState = GroupLoadState.Loading
        val job = scope.launch {
            val result = call { fetchJoinRequests(it, teamID) }
            val response = (result as? GroupCall.Done)?.value
            when (response?.status) {
                RPCStatus.ok -> {
                    forbidden = false
                    items = response.items.orEmpty()
                    val live = items.map { it.requestId }.toSet()
                    rowNotices = rowNotices.filterKeys { it in live }
                    loadState = GroupLoadState.Loaded
                }
                RPCStatus.forbidden -> {
                    items = emptyList()
                    forbidden = true
                    loadState = GroupLoadState.Failed
                    say(GroupManageText.requestsForbidden, error = true)
                    refreshGroups()
                }
                else -> if (result !is GroupCall.Stale && result !is GroupCall.Closed && loadState != GroupLoadState.Loaded) loadState = GroupLoadState.Failed
            }
        }
        loadJob = job
        return job
    }

    fun accept(requestID: String): Job? = decide(requestID, approve = true)
    fun reject(requestID: String): Job? = decide(requestID, approve = false)

    private fun decide(requestID: String, approve: Boolean): Job? {
        if (requestID in deciding || !isAvailable) return null
        if (isSuspended) {
            say(GroupManageText.suspended, error = true)
            return null
        }
        val row = items.firstOrNull { it.requestId == requestID } ?: return null
        val name = personName(row)
        deciding = deciding + requestID
        rowNotices = rowNotices - requestID
        notice = null
        return writeScope.launch {
            val result = call { decideJoinRequest(it, requestID, approve) }
            deciding = deciding - requestID
            when ((result as? GroupCall.Done)?.value?.status) {
                RPCStatus.ok -> {
                    items = items.filterNot { it.requestId == requestID }
                    say(if (approve) GroupManageText.accepted(name) else GroupManageText.rejected(name), error = false)
                    refreshGroups()
                    reloadAfterChange()
                }
                RPCStatus.full -> rowNotices = rowNotices + (requestID to GroupManageText.requestFull)
                RPCStatus.limitTeams -> rowNotices = rowNotices + (requestID to GroupManageText.requestLimitTeams)
                RPCStatus.invalid -> rowNotices = rowNotices + (requestID to GroupManageText.requestUnavailable)
                RPCStatus.notFound -> {
                    items = items.filterNot { it.requestId == requestID }
                    say(GroupManageText.requestGone, error = false)
                    refreshGroups()
                    reloadAfterChange()
                }
                RPCStatus.forbidden -> {
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                }
                RPCStatus.suspended -> say(GroupManageText.suspended, error = true)
                else -> if (result !is GroupCall.Stale) rowNotices = rowNotices + (requestID to failureText(result))
            }
        }
    }

    /**
     * 처리 뒤 목록을 새로 읽는다 — 처리 **전에** 떠난 읽기가 늦게 와 방금 뺀 줄을 되살리지 않게 그 읽기는 멈춘다(화면이 닫혔으면 읽기 스코프가 멈춰 있어
     * 아무것도 안 한다).
     */
    private fun reloadAfterChange() {
        loadJob?.cancel()
        loadJob = null
        load()
    }

    private fun say(text: String, error: Boolean) {
        notice = text
        noticeIsError = error
    }

    companion object {
        /** 줄 이름(별명 → 없으면 '알 수 없는 사람'). */
        fun personName(row: GroupJoinRequest): String = row.user?.displayName?.takeIf { it.isNotEmpty() } ?: GroupManageText.unknownPerson
    }
}
