// 계약: server-contract.md §3-2 · §5-1 team · §13-6 A(legacy = not_enabled) · checkcore-group-layer.md §1-2 · §4-2 (g1) · WBS §1-2 '그룹 화면' 문
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** 그룹 RPC 한 번의 결과(스토어 안에서만 — 화면은 스토어 칸을 읽는다). */
sealed interface GroupCall<out T> {
    data class Done<T>(val value: T) : GroupCall<T>

    /** 함수 없는 서버(404 · PGRST202 — 얇은 래퍼가 null). group 모드에서는 일반 실패로 그린다. */
    data object Missing : GroupCall<Nothing>

    /** 그룹 화면 문이 닫혀 있다(legacy · 기능 꺼짐) — **부르지 않았다**(legacy 호출 0, §13-6 A). */
    data object Closed : GroupCall<Nothing>

    /** 세션이 바뀌었다(로그아웃 · 계정 바뀜) — 늦게 온 답은 버린다. */
    data object Stale : GroupCall<Nothing>

    /** 오프라인 · 5xx · 해석 실패. */
    data class Failed(val error: Throwable) : GroupCall<Nothing>
}

/**
 * 〔판 10 · WP-08〕 그룹 하나를 다루는 화면 스토어의 바탕(상세 · 설정 · 가입 요청 · 그룹원). 화면이 열릴 때 만들고 닫힐 때 [close].
 *
 * - 값의 주인은 [GroupsStore](= 세션 프로필의 `team_mine`)다. 이 스토어는 그 줄([summary])을 읽고, 쓰기 뒤에는 `team_mine` 을 다시 읽게 한다.
 * - **문**: 그룹 화면 문([GroupsStore.isOpen] — `mode == group && features.groups_ui`)이 닫혀 있으면 아무것도 부르지 않는다([GroupCall.Closed]).
 * - **닫기**: 읽었는데 내 목록에 이 그룹이 없다(내보내짐 · 해산 · 나감 — 실시간 `team` → team_mine) 또는 문이 닫혔다 → [isGone].
 *   화면은 닫히며 [noteGone] 으로 한 줄을 남긴다(내가 나간 것이면 나간 쪽 글이 이미 섰다).
 */
abstract class GroupScopedStore(val groups: GroupsStore, val teamID: String) {
    val context: SessionContext get() = groups.context

    /** 읽기(명단 · 요청 목록) — 화면이 닫히면 멈춘다. */
    val scope: CoroutineScope =
        CoroutineScope(groups.scope.coroutineContext + SupervisorJob(groups.scope.coroutineContext[Job]))

    /** 쓰기(설정 · 내 설정 · 코드 · 나가기 · 해산 · 받기 · 역할) — 앱 수명 스코프. 누르고 바로 뒤로 가도 서버 왕복과 team_mine 다시 읽기가 끝까지 간다. */
    protected val writeScope: CoroutineScope get() = groups.scope

    /** 내 목록의 이 그룹 한 줄(없으면 null — 아직 안 읽었거나 사라졌다). */
    val summary: GroupSummary? get() = groups.groups.firstOrNull { it.teamId == teamID }

    /** 역할표(보일 단추) — 정지는 지금 서버 문 값. 화면은 모은 문 상태로 [permissions] 를 불러 정지가 바뀔 때 다시 그린다. */
    val permissions: GroupPermissions get() = GroupPermissions.of(summary, context.serverGate.isSuspended)

    /** 화면용 역할표 — [gate] 는 화면이 모은 서버 문(StateFlow) 값. */
    fun permissions(gate: ServerGateState): GroupPermissions = GroupPermissions.of(summary, gate.isSuspended)

    /** 정지 중이라 관리 일을 부르지 않는다(서버도 `suspended`). */
    protected val isSuspended: Boolean get() = context.serverGate.isSuspended

    /** 그룹 화면 문. 서버 문 상태는 StateFlow 라 화면은 [goneWhen] 에 모은 값을 넘긴다. */
    val isAvailable: Boolean get() = groups.isOpen

    /** 마지막으로 본 이름(사라진 뒤의 한 줄에 쓴다). */
    var knownName: String? = summary?.name
        protected set

    /** 내가 나가기 · 해산을 끝냈다(사라짐을 '나가게 됐어요'로 다시 알리지 않는다). */
    protected var selfExit: Boolean = false

    /** 화면을 닫을 때인가 — [gateOpen] 은 화면이 모은 서버 문(`groupsOpen`). */
    fun goneWhen(gateOpen: Boolean): Boolean = !gateOpen || (groups.hasLoaded && summary == null)

    val isGone: Boolean get() = goneWhen(isAvailable)

    /**
     * 화면이 사라짐을 보고 닫히기 직전에 부른다. 문이 열린 채 목록에서 빠졌으면(내보내짐 · 해산) '그룹에서 나가게 됐어요' 한 줄 —
     * 이미 선 한 줄(고른 그룹이 사라졌다는 자세한 줄 · 내가 나간 줄)은 덮지 않는다. 문이 닫힌 것(되돌리는 날)은 나가게 된 것이 아니라 말하지 않는다.
     */
    fun noteGone() {
        if (selfExit || !isAvailable || !groups.hasLoaded || summary != null) return
        groups.postNotice(GroupManageText.goneNotice(knownName), replace = false)
    }

    /** 이름을 기억해 둔다(쓰기 전에 — 성공 뒤 사라져도 한 줄에 이름이 남게). */
    protected fun rememberName() {
        summary?.name?.let { knownName = it }
    }

    /** 화면이 닫혔다. 도는 읽기를 멈춘다(쓰기 · 내 목록 다시 읽기 · 한 줄 남기기는 [writeScope] 에서 끝까지 간다). */
    fun close() {
        scope.cancel()
    }

    /**
     * 얇은 RPC 한 번: 문 → 세대 캡처 → 세션 재시도 → 세대 가드. 문이 닫혀 있으면 부르지 않는다.
     */
    protected suspend fun <T> call(block: suspend SupabaseWorkService.(accessToken: String) -> T?): GroupCall<T> {
        if (!isAvailable) return GroupCall.Closed
        val generation = context.generation
        val value = try {
            context.withSessionRetry { s -> context.service.block(s.accessToken) }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            return if (generation != context.generation) GroupCall.Stale else GroupCall.Failed(e)
        }
        if (generation != context.generation) return GroupCall.Stale
        return if (value == null) GroupCall.Missing else GroupCall.Done(value)
    }

    /** 내 목록(team_mine)을 다시 읽는다 — 쓰기 뒤 · `forbidden` 뒤(역할이 바뀌었을 수 있다). */
    protected fun refreshGroups(): Job? = groups.refresh()

    /** 나가기 · 해산 성공: 다시 읽고 끝난 뒤 한 줄을 남긴다(앱 수명 스코프 — 화면이 먼저 닫혀도 끝까지 간다). */
    protected fun finishSelfExit(notice: String) {
        selfExit = true
        // 앞뒤로 두 번: 먼저 세워 두면 다른 화면의 '나가게 됐어요'가 덮지 않고, 다시 읽기가 고른 그룹이 사라졌다는 줄을 세운 뒤 한 번 더 덮는다.
        groups.postNotice(notice)
        val job = refreshGroups()
        groups.scope.launch {
            job?.join()
            groups.postNotice(notice)
        }
    }

    /** 실패 한 줄(연결 · 그 밖). */
    protected fun failureText(call: GroupCall<*>): String = when (call) {
        is GroupCall.Failed -> GroupManageText.checkConnection
        else -> GroupManageText.failed
    }

    /** 늦게 바뀐 값을 걷어도 되나: 다시 읽기가 성공했거나 team_mine 이 이미 그 값을 들고 왔다(실패했으면 저장한 값을 그대로 보인다). */
    protected fun caughtUp(summaryMatches: Boolean): Boolean = summaryMatches || !groups.lastRefreshFailed
}
