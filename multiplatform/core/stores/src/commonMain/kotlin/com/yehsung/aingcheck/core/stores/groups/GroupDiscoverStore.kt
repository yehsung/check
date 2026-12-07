// 계약: server-contract.md §3-2 team_public_list(p_query, p_limit=30, p_after) · team_join_public(p_team_id) · team_request_cancel · §3-11 report_target ·
//       §13-6 A(legacy = not_enabled) · §13-6 J(report_target 기본값 인자는 값이 있을 때만 키) · §13-7(requests_out · requested 에도 team_id) ·
//       checkcore-group-layer.md §3-3 · §4-2 (g1) · WBS WP-07 '공개 찾기' · 가정 A-25 · A-27
// 〔판 10 · WP-07〕 공개 그룹 찾기: 입력 멈춤 검색 · 쪽 넘김(next → p_after) · 줄마다 [들어가기] · 승인 기다리는 중 + [요청 거두기] · '그룹 이름 신고'.
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.fetchPublicGroups
import com.yehsung.aingcheck.core.net.joinPublicGroup
import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.PublicGroupItem
import com.yehsung.aingcheck.core.wire.models.PublicGroupPage
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonPrimitive
import kotlin.coroutines.cancellation.CancellationException

/** 공개 목록 한 줄의 모양(줄 끝 단추가 갈린다). */
enum class PublicGroupRowState {
    /** [들어가기](승인제면 [가입 요청 보내기]). */
    Joinable,

    /** 들어가는 중. */
    Joining,

    /** 이미 든 그룹(배지만). */
    Member,

    /** 승인 기다리는 중 + [요청 거두기]. */
    Requested,
}

/**
 * 공개 그룹 찾기(WP-07 — 화면마다 하나). 목록 · 쪽 넘김 · 검색어는 이 스토어가, 소속(든 그룹 · 내가 낸 요청)은 그룹 스토어가 쥔다.
 *
 * - 문: 그룹 화면 문이 닫혀 있으면(legacy) **부르지 않는다**(`team_public_list` 0회). 정지면 입구가 꺼져 부르지 않는다. 서버가 `not_enabled` 거나
 *   함수가 없으면 [notEnabled] — 화면은 '아직'이라고 말한다.
 * - 검색: [queryChanged] 는 [DEBOUNCE_MILLIS] 입력 멈춤 뒤 처음 쪽부터 다시 읽는다. 앞뒤 공백을 자르고 비면 `p_query` 키를 뺀다(서버 기본값).
 * - 쪽 넘김: 받은 `next` 를 **받은 꼴 그대로** `p_after` 로(불투명 커서). `next` 가 없으면 끝. 검색어가 바뀌면 날아가 있는 쪽 답은 버린다.
 * - 줄 상태: 든 그룹(`team_mine` · 줄의 `is_member`) · 내가 낸 요청(`requests_out` · 줄의 `requested` + 방금 보낸 것 — 방금 거둔 것은 뺀다) · 들어가는 중.
 * - 신고: `report_target(p_kind='team_name', p_reason, p_team_id)` — 기본값 있는 칸은 값이 있을 때만(키 셋). 함수가 없으면 신고 단추를 숨긴다.
 */
class GroupDiscoverStore(val groups: GroupsStore, private val debounceMillis: Long = DEBOUNCE_MILLIS) {
    /** 칸 글(화면이 쓴다). */
    var query: String by mutableStateOf("")
        private set

    var items: List<PublicGroupItem> by mutableStateOf(emptyList())
        private set

    /** 다음 쪽 커서(null = 끝). */
    var next: JsonPrimitive? by mutableStateOf(null)
        private set

    /** 지금 목록이 어떤 검색어의 것인가(null = 검색어 없음). 빈 목록 문구가 쓴다. */
    var loadedQuery: String? by mutableStateOf(null)
        private set

    var hasLoaded: Boolean by mutableStateOf(false)
        private set
    var isLoading: Boolean by mutableStateOf(false)
        private set
    var isLoadingMore: Boolean by mutableStateOf(false)
        private set
    var loadFailed: Boolean by mutableStateOf(false)
        private set
    var loadMoreFailed: Boolean by mutableStateOf(false)
        private set

    /** 서버가 아직 공개 찾기를 열지 않았다(`not_enabled` · 함수 없음). */
    var notEnabled: Boolean by mutableStateOf(false)
        private set

    /** 신고 단추(서버에 `report_target` 이 없으면 숨긴다). */
    var reportAvailable: Boolean by mutableStateOf(true)
        private set

    /** 줄마다 결과 한 줄(들어가기 · 요청 거두기 실패 · 막힘). */
    var rowNotices: Map<String, String> by mutableStateOf(emptyMap())
        private set

    /** 화면 위 한 줄(들어옴 · 신고 결과). */
    var notice: String? by mutableStateOf(null)
        private set
    var noticeIsError: Boolean by mutableStateOf(false)
        private set

    /** 방금 들어간 그룹의 '이 그룹에 내 근무가 보여요 [끄기]'(A-27). */
    var showWork: GroupShowWorkLine? by mutableStateOf(null)
        private set

    private var joining: Set<String> by mutableStateOf(emptySet())
    private var cancelling: Set<String> by mutableStateOf(emptySet())

    /** 방금 요청을 보낸 그룹(소속 다시 읽기가 오기 전에도 '승인 기다리는 중'). */
    private var localRequested: Set<String> by mutableStateOf(emptySet())

    /** 방금 거둔 요청(다시 읽기 전 낡은 `requests_out` 이 줄을 되살리지 않게). */
    private var localCancelled: Set<String> by mutableStateOf(emptySet())

    private val context get() = groups.context
    private var loadGeneration = 0
    private var debounceJob: Job? = null

    /** 화면 문(그룹 화면 문 · 정지 아님). */
    val isOpen: Boolean get() = groups.entriesOpen

    val hasMore: Boolean get() = next != null

    fun isCancelling(teamID: String): Boolean = teamID in cancelling

    fun rowState(item: PublicGroupItem): PublicGroupRowState {
        val id = item.teamId
        return when {
            groups.groups.any { it.teamId == id } -> PublicGroupRowState.Member
            id in joining -> PublicGroupRowState.Joining
            id in localRequested -> PublicGroupRowState.Requested
            id !in localCancelled && (item.requested == true || groups.requestsOut.any { it.teamId == id }) -> PublicGroupRowState.Requested
            // 목록을 받을 때 이미 든 그룹(소속 다시 읽기가 아직 못 따라왔을 때) — [들어가기] 대신 배지.
            item.isMember == true -> PublicGroupRowState.Member
            else -> PublicGroupRowState.Joinable
        }
    }

    /** 화면이 떴다 — 처음이면 읽는다. */
    fun appear(): Job? = if (!hasLoaded && !isLoading) reload() else null

    /** 검색 칸이 바뀌었다 — 입력 멈춤 뒤 처음 쪽부터. 자른 값이 같으면 아무것도 안 한다. */
    fun queryChanged(text: String) {
        val before = normalizedQuery(query)
        query = text
        if (normalizedQuery(text) == before) return
        debounceJob?.cancel()
        loadGeneration += 1
        val generation = loadGeneration
        debounceJob = groups.scope.launch {
            delay(debounceMillis)
            if (generation == loadGeneration) performLoad(generation, after = null)
        }
    }

    /** 처음 쪽부터 다시(당겨서 새로 · [다시 시도]). */
    fun reload(): Job? {
        debounceJob?.cancel()
        loadGeneration += 1
        val generation = loadGeneration
        return groups.scope.launch { performLoad(generation, after = null) }.also { debounceJob = it }
    }

    /** 다음 쪽(`next` → `p_after`). 끝이거나 도는 중이면 null. */
    fun loadMore(): Job? {
        val cursor = next ?: return null
        if (isLoading || isLoadingMore) return null
        val generation = loadGeneration
        return groups.scope.launch { performLoad(generation, after = cursor) }
    }

    private suspend fun performLoad(generation: Int, after: JsonPrimitive?) {
        if (!isOpen) return
        val q = normalizedQuery(query)
        val service = context.service
        val sessionGeneration = context.generation
        val more = after != null
        if (more) {
            isLoadingMore = true
            loadMoreFailed = false
        } else {
            isLoading = true
            loadFailed = false
        }
        var page: PublicGroupPage? = null
        var failed = false
        try {
            page = context.withSessionRetry { s -> service.fetchPublicGroups(s.accessToken, query = q, after = after) }
        } catch (error: Throwable) {
            if (error is CancellationException) currentCoroutineContext().ensureActive()
            failed = groupFailureMessage(error, GroupListText.discoverFailed) != null
        }
        if (generation != loadGeneration || sessionGeneration != context.generation) {
            if (more) isLoadingMore = false
            return
        }
        if (more) isLoadingMore = false else isLoading = false
        if (failed) {
            if (more) loadMoreFailed = true else loadFailed = true
            return
        }
        if (page == null || page.status == RPCStatus.notEnabled) {
            notEnabled = true
            hasLoaded = true
            if (!more) {
                items = emptyList()
                next = null
            }
            return
        }
        if (!RPCStatus.isOK(page.status)) {
            // invalid(낡은 커서) · 모르는 낱말 — 받은 목록은 두고 실패만 말한다.
            if (more) loadMoreFailed = true else loadFailed = true
            return
        }
        notEnabled = false
        val rows = page.items ?: emptyList()
        if (more) {
            val seen = items.map { it.teamId }.toHashSet()
            items = items + rows.filter { seen.add(it.teamId) }
        } else {
            items = rows
            loadedQuery = q
        }
        next = page.next
        hasLoaded = true
    }

    /** 줄 [들어가기] — `team_join_public(p_team_id)`. */
    fun join(item: PublicGroupItem): Job? {
        val teamID = item.teamId
        if (!isOpen || rowState(item) != PublicGroupRowState.Joinable) return null
        val service = context.service
        val generation = context.generation
        joining = joining + teamID
        rowNotices = rowNotices - teamID
        return groups.scope.launch {
            val outcome = try {
                GroupJoinRules.outcome(context.withSessionRetry { s -> service.joinPublicGroup(s.accessToken, teamID) }, groups.teamsLimit, teamID)
            } catch (error: Throwable) {
                if (error is CancellationException) currentCoroutineContext().ensureActive()
                groupFailureMessage(error, GroupListText.joinFailed)?.let { GroupJoinOutcome.Failed(it) }
            }
            if (generation != context.generation) return@launch
            when (outcome) {
                is GroupJoinOutcome.Joined -> {
                    groups.adoptGroup(outcome.teamID)
                    if (generation != context.generation) return@launch
                    showWork = GroupShowWorkLine.of(groups, outcome.teamID)
                    setNotice(GroupJoinRules.message(outcome, item.name), isError = false)
                }
                is GroupJoinOutcome.AlreadyMember -> {
                    groups.adoptGroup(outcome.teamID ?: teamID)
                    setNotice(GroupJoinRules.message(outcome, item.name), isError = false)
                }
                is GroupJoinOutcome.Requested -> {
                    localRequested = localRequested + teamID
                    localCancelled = localCancelled - teamID
                    rowNotices = rowNotices + (teamID to GroupListText.requested)
                    groups.refresh()
                }
                is GroupJoinOutcome.Refused -> rowNotices = rowNotices + (teamID to outcome.message)
                is GroupJoinOutcome.Failed -> rowNotices = rowNotices + (teamID to outcome.message)
                null -> Unit
            }
            joining = joining - teamID
        }
    }

    /** 줄 [요청 거두기]. */
    fun cancelRequest(item: PublicGroupItem): Job? {
        val teamID = item.teamId
        if (teamID in cancelling || rowState(item) != PublicGroupRowState.Requested) return null
        val generation = context.generation
        cancelling = cancelling + teamID
        return groups.scope.launch {
            val result = groups.cancelOutgoingRequest(teamID)
            if (generation != context.generation) return@launch
            cancelling = cancelling - teamID
            if (result == null) return@launch
            if (result.cancelled) {
                // 줄이 [들어가기]로 돌아가는 것이 곧 결과다. 이미 처리된 요청(not_found)만 위에 한 줄.
                localRequested = localRequested - teamID
                localCancelled = localCancelled + teamID
                rowNotices = rowNotices - teamID
                if (result.message != GroupListText.requestCancelled) setNotice(result.message, isError = false)
            } else {
                rowNotices = rowNotices + (teamID to result.message)
            }
        }
    }

    /**
     * '그룹 이름 신고' — `report_target('team_name', p_reason, p_team_id[, p_detail])`. 보냈으면(ok) true — 시트는 그때만 닫는다.
     * 〔다듬기 3〕 이유는 서버 넷 · '기타'면 직접 적기(200자 — 넘치면 보내지 않음, [GroupReportRules]) · 결과 문구는 [GroupReportText] 표.
     * 왕복은 그룹 스토어 범위에서 돈다(시트가 닫혀도 결과 한 줄은 선다).
     */
    /**
     * 〔판 13 · 그룹 사진 CONTRACT §8-5-2 · §8-5-3 · §8-7〕 이 줄에서 신고할 수 있는 것. 이름 가린 줄은 [그룹 이름]을 빼고 사진이 보이면 [그룹 사진]만,
     * 내 그룹 줄은 사진 신고를 달지 않는다(자기 그룹 신고는 그룹 설정 [이 그룹 신고]로만) — 그래서 남는 사진은 늘 남의 그룹 것이라 photoMine 은 거짓.
     */
    fun reportTargets(item: PublicGroupItem, photoGateOpen: Boolean = context.serverGate.teamPhotoOpen): List<GroupReportTarget> =
        // 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 내 그룹 줄에는 깃발이 아예 없다(이름 신고도 — 자기 그룹 신고는 그룹 설정 [이 그룹 신고]로만).
        if (rowState(item) == PublicGroupRowState.Member) {
            emptyList()
        } else {
            GroupReportRules.targets(
                nameReportable = item.nameHidden != true,
                photoPath = item.photoPath,
                photoGateOpen = photoGateOpen,
                photoMine = false,
            )
        }

    suspend fun report(item: PublicGroupItem, reason: ContentReportReason, detail: String = "", kind: String = ReportTargetKind.teamName): Boolean {
        if (!reportAvailable) return false
        if (context.serverGate.isSuspended) {
            setNotice(BlockReportText.reportSuspended, isError = true)
            return false
        }
        GroupReportRules.overflowNotice(reason, detail)?.let {
            setNotice(it, isError = true)
            return false
        }
        val service = context.service
        val generation = context.generation
        val payload = GroupReportRules.detailPayload(reason, detail)
        return groups.scope.async {
            val message = try {
                val response = context.withSessionRetry { s ->
                    service.reportTarget(s.accessToken, kind = kind, teamID = item.teamId, reason = reason.rawValue, detail = payload)
                }
                if (generation != context.generation) return@async false
                if (response == null) {
                    reportAvailable = false
                    GroupReportText.retryLater
                } else {
                    GroupReportText.result(response.status)
                }
            } catch (error: Throwable) {
                if (error is CancellationException) currentCoroutineContext().ensureActive()
                groupFailureMessage(error, GroupReportText.retryLater) ?: return@async false
            }
            if (generation != context.generation) return@async false
            val sent = message == GroupReportText.done
            setNotice(message, isError = !sent)
            sent
        }.await()
    }

    fun dismissNotice() {
        notice = null
        noticeIsError = false
    }

    /** 화면을 떠난다 — 날아가 있는 검색을 멈춘다(값은 둔다). */
    fun close() {
        debounceJob?.cancel()
        loadGeneration += 1
        isLoading = false
        isLoadingMore = false
    }

    private fun setNotice(text: String, isError: Boolean) {
        notice = text
        noticeIsError = isError
    }

    companion object {
        /** 검색 입력 멈춤. */
        const val DEBOUNCE_MILLIS: Long = 400

        /** 보낼 검색어: 앞뒤 공백 · 줄바꿈을 자르고 비면 null(= `p_query` 키 없음 — 서버 기본값). 서버가 40자에서 자른다. */
        fun normalizedQuery(raw: String): String? = TextScalars.trimmingWhitespacesAndNewlines(raw).takeIf { it.isNotEmpty() }
    }
}
