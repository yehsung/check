// 계약: server-contract.md §3-2 team_preview(p_code)(anon·auth · 문지기 허용 경로) · team_join(p_code) · team_request_cancel(p_team_id) · §13-2 ◇39(legacy =
//       not_enabled · 운영자 관리 그룹 = expired · 가린 이름 = name:null + name_hidden:true) · §13-7(requested 에도 team_id) · checkcore-group-layer.md §3-3 ·
//       §4-2 (g1) · WBS WP-07 '코드 들어가기 시트' · 가정 A-27
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member — 11-26 서버 안정화 더함, G04b)
// 〔판 10 · WP-07〕 코드로 들어가기: 코드 정규화 → 입력 멈춤 뒤 `team_preview` → 요약 → `team_join` → 상태 10종 문구 · requested 면 [요청 거두기].
// 〔판 10 · WP-22〕 미리보기가 ok + is_member 면 들어가기 대신 '이미 든 그룹이에요 [열기]'(그 id 로 그룹 화면). 초대 링크(`/g/<code>`)도 이 스토어라 같은 규칙.
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.joinGroup
import com.yehsung.aingcheck.core.net.normalizeInviteCode
import com.yehsung.aingcheck.core.net.previewGroup
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException

/**
 * 코드로 들어가기 시트(WP-07 — 화면마다 하나). 링크(`/g/<code>` — WP-13) · 목록 화면 코드 칸이 [initialCode] 를 채워 연다.
 *
 * - 문: 그룹 화면 문이 닫혀 있으면(legacy) 미리보기 · 들어가기를 **부르지 않는다**(새 RPC 0회). 정지면 입구가 꺼져 부르지 않는다.
 * - 미리보기: 칸이 바뀌면 [DEBOUNCE_MILLIS] 입력 멈춤 뒤 한 번(마지막 입력 우선 — 늦은 답은 버린다). 로그인한 앱 안이라 사람 토큰으로 부른다(숨김 계정의
 *   Phase B 미리보기가 열리는 길 — ◇39. 켜는 날 뒤에는 anon 과 같은 답).
 * - 들어가기: 미리보기가 ok 일 때만. ok → 소속 다시 읽기 · 그 그룹 고르기 · '내 근무 보이기' 한 줄, already_member → 그 그룹으로 바꿈,
 *   requested → 안내 + [요청 거두기], 그 밖 → 까닭 한 줄.
 * - 〔WP-22〕 이미 든 그룹: 미리보기가 `ok` + `team.is_member == true`(§13-7 11-26 — 만료 · 횟수 다 씀 · 가득 · 운영자 관리 코드여도)면 [alreadyMember] 를
 *   세우고 들어가기를 끈다. [열기] 는 서버 `team.id` 로 그 그룹을 연다 — 이름이나 내 목록으로 짐작하지 않는다. id 가 없으면 그룹 목록. 내 목록이 아직
 *   그 그룹을 모르면(다른 기기에서 막 들어옴) 소속을 한 번 다시 읽는다(그동안 [alreadyMemberPending] — 그룹 화면이 열리자마자 '사라진 그룹'으로 닫히지 않게).
 */
class GroupJoinStore(val groups: GroupsStore, initialCode: String? = null, private val debounceMillis: Long = DEBOUNCE_MILLIS) {
    /** 칸 글(화면이 쓴다 — 정규화는 화면이 조합 중이 아닐 때 되쓴다). */
    var code: String by mutableStateOf(initialCode ?: "")
        private set

    var preview: GroupPreview? by mutableStateOf(null)
        private set

    /** 미리보기 실패 한 줄(확인 중이면 null — [isChecking]). */
    var previewFailure: String? by mutableStateOf(null)
        private set

    var isChecking: Boolean by mutableStateOf(false)
        private set
    var isJoining: Boolean by mutableStateOf(false)
        private set
    var isCancelling: Boolean by mutableStateOf(false)
        private set

    /** 들어가기 결과(한 줄은 [resultMessage]). 칸을 고치면 지운다. */
    var outcome: GroupJoinOutcome? by mutableStateOf(null)
        private set

    /** 요청 거두기 결과 한 줄. */
    var cancelNotice: GroupCancelResult? by mutableStateOf(null)
        private set

    /** 들어간 그룹의 '이 그룹에 내 근무가 보여요 [끄기]'(A-27). */
    var showWork: GroupShowWorkLine? by mutableStateOf(null)
        private set

    /** 〔WP-22〕 미리보기가 '이미 든 그룹'(ok + is_member). 칸을 고치면 지운다. */
    var alreadyMember: GroupAlreadyMember? by mutableStateOf(null)
        private set

    private val context get() = groups.context
    private var previewGeneration = 0
    private var debounceJob: Job? = null

    /** 미리보기 · 들어가기 이름(가린 이름이면 '이름을 가린 그룹'). */
    private var previewName: String? = null

    val normalizedCode: String get() = normalizeInviteCode(code)

    /** 들어가기 단추를 켤까(미리보기 ok · 결과가 들어옴 · 요청 보냄이 아님 · 〔WP-22〕 이미 든 그룹이 아님). */
    val canJoin: Boolean
        get() = groups.entriesOpen && preview != null && alreadyMember == null && !isJoining && !isChecking &&
            outcome !is GroupJoinOutcome.Joined && outcome !is GroupJoinOutcome.Requested

    /** 〔WP-22〕 이미 든 그룹인데 내 목록이 아직 그 그룹을 몰라 소속을 다시 읽는 중([열기]가 잠깐 기다린다). */
    val alreadyMemberPending: Boolean
        get() {
            val id = alreadyMember?.teamID ?: return false
            return groups.isRefreshing && groups.groups.none { it.teamId.equals(id, ignoreCase = true) }
        }

    val resultMessage: String? get() = outcome?.let { GroupJoinRules.message(it, previewName) }

    /**
     * 화면이 떴다(또는 서버 문이 바뀌었다 — 켜는 날 · 정지 풀림) — 채워 온 코드가 있고 아직 요약 · 결과가 없으면 바로 미리본다(링크 · 목록 화면 코드 칸).
     * 문이 닫혀 있던 동안의 '아직' 줄은 문이 열리면 다시 묻는다.
     */
    fun appear(): Job? = if (normalizedCode.isNotEmpty() && preview == null && outcome == null && !isChecking) previewNow() else null

    /** 칸이 바뀌었다. 정규화 값이 같으면 아무것도 안 한다. 다르면 앞 결과를 지우고 입력 멈춤 뒤 미리본다. */
    fun codeChanged(text: String) {
        val before = normalizeInviteCode(code)
        code = text
        if (normalizeInviteCode(text) == before) return
        previewGeneration += 1
        debounceJob?.cancel()
        clearResult()
        if (normalizeInviteCode(text).isEmpty()) {
            isChecking = false
            return
        }
        val generation = previewGeneration
        debounceJob = groups.scope.launch {
            delay(debounceMillis)
            if (generation == previewGeneration) performPreview(generation)
        }
    }

    /** 바로 미리본다([확인] · 처음 뜰 때). */
    fun previewNow(): Job? {
        debounceJob?.cancel()
        previewGeneration += 1
        clearResult()
        if (normalizedCode.isEmpty()) return null
        val generation = previewGeneration
        return groups.scope.launch { performPreview(generation) }.also { debounceJob = it }
    }

    private suspend fun performPreview(generation: Int) {
        if (!context.serverGate.groupsOpen) {
            previewFailure = GroupListText.joinNotEnabled
            return
        }
        if (context.serverGate.isSuspended) {
            previewFailure = GroupListText.joinSuspended
            return
        }
        val code = normalizedCode
        val service = context.service
        val sessionGeneration = context.generation
        isChecking = true
        try {
            val response = context.withSessionRetry { s -> service.previewGroup(code, s.accessToken) }
            if (generation != previewGeneration || sessionGeneration != context.generation) return
            val team = response?.team
            if (response != null && RPCStatus.isOK(response.status) && team != null) {
                preview = team
                previewName = if (team.nameHidden == true) null else team.name
                previewFailure = null
                val member = GroupJoinRules.alreadyMember(response)
                alreadyMember = member
                // 내 목록이 아직 그 그룹을 모르면 한 번 다시 읽는다(그룹 화면이 '사라진 그룹'으로 바로 닫히지 않게). 짐작은 하지 않는다 — 여는 것은 서버 id.
                val id = member?.teamID
                if (id != null && groups.groups.none { it.teamId.equals(id, ignoreCase = true) }) groups.refresh()
            } else {
                preview = null
                alreadyMember = null
                previewFailure = if (response == null) GroupListText.joinNotEnabled else GroupListText.previewFailure(response.status)
            }
        } catch (error: Throwable) {
            if (error is CancellationException) currentCoroutineContext().ensureActive()
            if (generation != previewGeneration || sessionGeneration != context.generation) return
            preview = null
            alreadyMember = null
            previewFailure = groupFailureMessage(error, GroupListText.notFound)
        } finally {
            if (generation == previewGeneration) isChecking = false
        }
    }

    /** [들어가기] / [가입 요청 보내기]. */
    fun join(): Job? {
        if (!canJoin) return null
        val code = normalizedCode
        val service = context.service
        val generation = context.generation
        val codeGeneration = previewGeneration
        isJoining = true
        cancelNotice = null
        return groups.scope.launch {
            var result: GroupJoinOutcome
            try {
                val response = context.withSessionRetry { s -> service.joinGroup(s.accessToken, code) }
                result = GroupJoinRules.outcome(response, groups.teamsLimit)
            } catch (error: Throwable) {
                if (error is CancellationException) currentCoroutineContext().ensureActive()
                if (generation != context.generation) return@launch
                isJoining = false
                result = groupFailureMessage(error, GroupListText.joinFailed)?.let { GroupJoinOutcome.Failed(it) } ?: return@launch
                outcome = result
                return@launch
            }
            if (generation != context.generation) return@launch
            when (result) {
                is GroupJoinOutcome.Joined -> {
                    groups.adoptGroup(result.teamID)
                    if (generation != context.generation) return@launch
                    showWork = GroupShowWorkLine.of(groups, result.teamID)
                }
                is GroupJoinOutcome.AlreadyMember -> result.teamID?.let { groups.adoptGroup(it) }
                is GroupJoinOutcome.Requested -> groups.refresh()
                else -> Unit
            }
            if (generation != context.generation) return@launch
            isJoining = false
            // 그 사이 칸을 고쳤으면 결과는 앞 코드의 것 — 그래도 서버에서 일어난 일이라 보인다(소속은 이미 다시 읽었다).
            if (codeGeneration != previewGeneration) previewName = null
            outcome = result
        }
    }

    /** requested 뒤 [요청 거두기]. */
    fun cancelRequest(): Job? {
        val requested = outcome as? GroupJoinOutcome.Requested ?: return null
        val teamID = requested.teamID ?: return null
        if (isCancelling) return null
        val generation = context.generation
        isCancelling = true
        return groups.scope.launch {
            val result = groups.cancelOutgoingRequest(teamID)
            if (generation != context.generation) return@launch
            isCancelling = false
            if (result == null) return@launch
            cancelNotice = result
            if (result.cancelled) outcome = null
        }
    }

    /** 화면을 떠난다 — 날아가 있는 미리보기 답을 버린다(값은 둔다). */
    fun close() {
        debounceJob?.cancel()
        previewGeneration += 1
        isChecking = false
    }

    private fun clearResult() {
        preview = null
        alreadyMember = null
        previewName = null
        previewFailure = null
        outcome = null
        cancelNotice = null
        showWork = null
    }

    companion object {
        /** 코드 미리보기 입력 멈춤(가입 화면 `TeamFieldRules.PREVIEW_DEBOUNCE_MILLIS` 와 같은 값). */
        const val DEBOUNCE_MILLIS: Long = 500
    }
}
