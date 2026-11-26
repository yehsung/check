// 계약: server-contract.md §3-2(team_join · team_join_public · team_request_cancel · team_set_my_prefs) · §1-1 teams_per_user_max · §13-7(requested 에도 team_id ·
//       requests_out) · checkcore-group-layer.md §3-3 · §4-2 (g1) · WBS WP-07 · 가정 A-27('이 그룹에 내 근무가 보여요 [끄기]'를 들어갈 때마다)
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member — 11-26 서버 안정화 더함, G04b) · 〔WP-22〕 미리보기의 '이미 든 그룹'
// 〔판 10 · WP-07〕 코드로 들어가기 · 공개 목록 들어가기 · 만들기가 함께 쓰는 조각: 들어가기 결과 접기 · 들어간 뒤 소속 다시 읽기와 고르기 ·
//   내 요청 거두기 · '이 그룹에 내 근무가 보여요 [끄기]' 한 줄.
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.cancelJoinRequest
import com.yehsung.aingcheck.core.net.setMyGroupPrefs
import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.models.GroupJoinResponse
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupPreviewResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException

/** 한 사람 그룹 수 상한(계약 §1-1 `teams_per_user_max` 기본값 — 서버가 `app_bootstrap.limits.teams_max` 를 주면 그 값). */
const val DEFAULT_TEAMS_MAX: Long = 5

/** 한 사람 그룹 수 상한(서버 값이 먼저 — 목록 머리 '2/5' · `limit_teams` 문구). */
val GroupsStore.teamsLimit: Long
    get() = context.serverGate.state.bootstrap?.limits?.teamsMax?.takeIf { it > 0 } ?: DEFAULT_TEAMS_MAX

/** 그룹 입구(만들기 · 찾기 · 코드)를 열어 둘까 — 그룹 화면 문이 열렸고 정지가 아닐 때(WP-04 `ServerGate.groupEntriesOpen`). */
val GroupsStore.entriesOpen: Boolean get() = context.serverGate.groupEntriesOpen

/** 정지 중인가(그룹 입구를 끈 까닭 한 줄 — [GroupListText.suspendedEntries]). */
val GroupsStore.isSuspended: Boolean get() = context.serverGate.isSuspended

/** 들어가기 한 번의 결과(코드 · 공개 목록 공용 — `team_join` · `team_join_public` 상태 10종 + 서버 함수 없음 · 연결 실패). */
sealed interface GroupJoinOutcome {
    /** 들어왔다(`ok`). 소속을 다시 읽고 그 그룹을 골랐다. */
    data class Joined(val teamID: String) : GroupJoinOutcome

    /** 이미 든 그룹(`already_member`) — 그 그룹으로 바꿨다(team_id 가 없으면 바꾸지 못한다). */
    data class AlreadyMember(val teamID: String?) : GroupJoinOutcome

    /** 승인제 — 요청을 보냈다(`requested`, §13-7 team_id 함께). [요청 거두기]는 그 id 로. */
    data class Requested(val teamID: String?) : GroupJoinOutcome

    /** 서버가 막았다(not_found · expired · used_up · full · limit_teams · suspended · not_enabled · 모르는 낱말). */
    data class Refused(val status: String?, val message: String) : GroupJoinOutcome

    /** 결과를 모른다(연결 · 5xx) 또는 서버에 함수가 없다. */
    data class Failed(val message: String) : GroupJoinOutcome
}

/**
 * 〔판 10 · WP-22〕 미리보기가 '이미 든 그룹'이다(`team_preview` ok + `team.is_member == true` — 계약 §13-7 11-26). [teamID] = 서버 `team.id`
 * (소문자로 맞춤) — [열기] 가 그 그룹 화면을 연다. 서버가 id 를 안 줬으면(빈 글자 포함) null = 그룹 목록을 연다(이름 · 내 목록으로 짐작하지 않는다).
 */
data class GroupAlreadyMember(val teamID: String?)

/** 들어가기 응답 접기(순수 — 시험이 상태 10종을 잰다). */
object GroupJoinRules {
    /**
     * 〔판 10 · WP-22〕 미리보기 답 → '이미 든 그룹'(아니면 null). 판정은 `status == ok && team.is_member == true` 하나 — 코드가 만료 · 횟수 다 씀 ·
     * 가득 · 운영자 관리여도 서버가 그룹원에게는 ok + is_member 로 준다. anon 답(id · is_member 없음)은 늘 null(지금 그대로).
     */
    fun alreadyMember(response: GroupPreviewResponse?): GroupAlreadyMember? {
        val team = response?.team ?: return null
        if (!RPCStatus.isOK(response.status) || team.isMember != true) return null
        val id = team.id?.let { TextScalars.trimmingWhitespacesAndNewlines(it).lowercase() }?.takeIf { it.isNotEmpty() }
        return GroupAlreadyMember(id)
    }

    /**
     * @param response null = 그 서버에 함수가 없다(얇은 래퍼 규칙) → '아직'.
     * @param fallbackTeamID 공개 목록 줄의 id(응답에 team_id 가 빠진 판을 견딘다). 코드 들어가기는 null.
     */
    fun outcome(response: GroupJoinResponse?, teamsMax: Long, fallbackTeamID: String? = null): GroupJoinOutcome {
        if (response == null) return GroupJoinOutcome.Failed(GroupListText.joinNotEnabled)
        val teamID = response.teamId ?: fallbackTeamID
        return when (val status = RPCStatus.recognized(response.status, RPCStatusWords.teamJoin)) {
            RPCStatus.ok -> if (teamID == null) GroupJoinOutcome.Failed(GroupListText.joinFailed) else GroupJoinOutcome.Joined(teamID)
            RPCStatus.alreadyMember -> GroupJoinOutcome.AlreadyMember(teamID)
            RPCStatus.requested -> GroupJoinOutcome.Requested(teamID)
            else -> GroupJoinOutcome.Refused(status ?: response.status, GroupListText.joinFailure(response.status, teamsMax))
        }
    }

    /** 결과 한 줄(들어옴은 이름을 넣는다). */
    fun message(outcome: GroupJoinOutcome, joinedName: String?): String = when (outcome) {
        is GroupJoinOutcome.Joined -> GroupListText.joined(GroupListText.name(joinedName))
        is GroupJoinOutcome.AlreadyMember -> GroupListText.alreadyMember
        is GroupJoinOutcome.Requested -> GroupListText.requested
        is GroupJoinOutcome.Refused -> outcome.message
        is GroupJoinOutcome.Failed -> outcome.message
    }

    /** 결과가 안내(들어옴 · 이미 듦 · 요청 보냄)인가 — 화면 색(안내 ↔ 오류). */
    fun isPositive(outcome: GroupJoinOutcome): Boolean =
        outcome is GroupJoinOutcome.Joined || outcome is GroupJoinOutcome.AlreadyMember || outcome is GroupJoinOutcome.Requested
}

/** 요청 거두기 결과. */
data class GroupCancelResult(val message: String, val isError: Boolean, val cancelled: Boolean)

/** 연결 실패(취소는 null — 아무 말도 하지 않는다). 지금 문맥이 취소됐으면 다시 던진다. */
internal suspend fun groupFailureMessage(error: Throwable, fallback: String): String? {
    if (error is CancellationException) currentCoroutineContext().ensureActive()
    return when (AuthErrorRules.classify(error)) {
        AuthErrorDisposition.cancelled -> null
        AuthErrorDisposition.transient -> GroupListText.network
        AuthErrorDisposition.fatal -> fallback
    }
}

/**
 * 들어간(또는 이미 든) 그룹을 받아들인다: 소속을 다시 읽고(`team_mine`) 그 그룹을 고른다 — 지금 탭 · 순위 탭이 그 그룹을 본다(B안).
 * 다시 읽기가 실패하면 목록에 없어 고르지 못한다(false) — 다음 다시 읽기(앞으로 올 때 · `team` 신호)가 채운다.
 */
internal suspend fun GroupsStore.adoptGroup(teamID: String): Boolean {
    refresh()?.join()
    return select(teamID)
}

/** 내 대기 요청 거두기(`team_request_cancel(p_team_id)`). ok · not_found 면 소속을 다시 읽는다(`requests_out` 이 빠진다). */
internal suspend fun GroupsStore.cancelOutgoingRequest(teamID: String): GroupCancelResult? {
    val service = context.service
    val response = try {
        context.withSessionRetry { s -> service.cancelJoinRequest(s.accessToken, teamID) }
    } catch (error: Throwable) {
        val message = groupFailureMessage(error, GroupListText.cancelFailed) ?: return null
        return GroupCancelResult(message, isError = true, cancelled = false)
    }
    return when (RPCStatus.recognized(response?.status, RPCStatusWords.teamRequestCancel)) {
        RPCStatus.ok -> {
            refresh()
            GroupCancelResult(GroupListText.requestCancelled, isError = false, cancelled = true)
        }
        RPCStatus.notFound -> {
            refresh()
            GroupCancelResult(GroupListText.requestGone, isError = false, cancelled = true)
        }
        else -> GroupCancelResult(GroupListText.cancelFailed, isError = true, cancelled = false)
    }
}

/**
 * '이 그룹에 내 근무가 보여요 [끄기]' 한 줄(A-27 — 공개 · 비공개 모두, 들어갈 때마다 · 만들 때). 값은 그 그룹의 `prefs.show_work`(없으면 켜짐 —
 * 서버 기본값 true). [toggle] 은 낙관 반영 → `team_set_my_prefs(p_team_id, {show_work})` → 실패면 되돌리고 한 줄.
 */
class GroupShowWorkLine internal constructor(val teamID: String, private val groups: GroupsStore, initial: Boolean) {
    var showWork: Boolean by mutableStateOf(initial)
        private set
    var isSaving: Boolean by mutableStateOf(false)
        private set
    var failure: String? by mutableStateOf(null)
        private set

    val text: String get() = if (showWork) GroupListText.showWorkOn else GroupListText.showWorkOff
    val actionTitle: String get() = if (showWork) GroupListText.turnOff else GroupListText.turnOn

    fun toggle(): Job? {
        if (isSaving) return null
        val context = groups.context
        val service = context.service
        val generation = context.generation
        val wanted = !showWork
        showWork = wanted
        isSaving = true
        failure = null
        return groups.scope.launch {
            var ok = false
            var applied = wanted
            try {
                val response = context.withSessionRetry { s -> service.setMyGroupPrefs(s.accessToken, teamID, GroupPrefs(showWork = wanted)) }
                if (response != null && RPCStatus.isOK(response.status)) {
                    ok = true
                    applied = response.prefs?.showWork ?: wanted
                }
            } catch (error: Throwable) {
                if (error is CancellationException) currentCoroutineContext().ensureActive()
            } finally {
                if (generation == context.generation) {
                    isSaving = false
                    if (ok) {
                        showWork = applied
                    } else {
                        showWork = !wanted
                        failure = GroupListText.showWorkFailed
                    }
                }
            }
            if (ok && generation == context.generation) groups.refresh()
        }
    }

    companion object {
        /** 지금 소속에서 그 그룹의 값으로 세운다(없으면 켜짐). */
        fun of(groups: GroupsStore, teamID: String): GroupShowWorkLine =
            GroupShowWorkLine(teamID, groups, groups.groups.firstOrNull { it.teamId == teamID }?.prefs?.showWork ?: true)
    }
}
