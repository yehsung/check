// 계약: server-contract.md §3-1 `my_account()` · `set_rank_visibility(p_board, p_scope, p_on)` · §1-8(token_usage_global · minigame_global ·
//       duel_rank_group · duel_rank_global) · §13-6 A(legacy 에서도 ok — legacy 순위에는 효과 없음) · §13-6 H(need_opt_in 은 클라가 내 스위치로) ·
//       §13-7(rank:{token:{group,global}, minigame:{…}, duel:{…}} — group = 옛 token_usage_public · minigame_public · duel_rank_group) (g1)
//       · WBS WP-10 '설정 스위치' · checkcore-group-layer.md §8(RankVisibility · SetRankVisibilityResponse)
package com.yehsung.aingcheck.core.stores.rankings

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMyAccount
import com.yehsung.aingcheck.core.net.setRankVisibility
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.wire.models.RankSwitchPair
import com.yehsung.aingcheck.core.wire.models.RankVisibility
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * 순위 스위치 여섯의 지금 값과 저장(앱에 하나 — 순위 탭 스토어가 쥐고, 나 탭 설정 · 게임 탭 대결 순위가 같은 값을 본다).
 *
 * - 읽기: `my_account().rank`(§13-7). **새 칸 이름을 기존 profiles select 문자열에 넣지 않는다**(G01 전 서버가 없는 열을 400 으로 거절 — ◇ 함정).
 *   그룹 쪽 토큰 · 미니게임 값은 지금처럼 profiles GET 이 정본이고(설정 화면이 읽는다), 여기 값은 그 둘을 덧그리지 않는다.
 * - 쓰기: '전체 순위 공개'(token · minigame) · 대결 한 쌍(group · global)은 **`set_rank_visibility` 만**(PATCH 금지). 그룹 쪽 토큰 · 미니게임은 지금
 *   PATCH(`{token_usage_public}` · `{minigame_public}`)가 그대로 가고, 성공하면 [noteSaved] 로 이 값만 맞춘다.
 * - 낙관 반영 → 실패면 되돌림 + [notice] 한 줄. 성공 응답의 `rank` 가 있으면 그것이 정본(여섯 칸 통째로 바꾼다).
 * - legacy 에서는 부르는 쪽이 이 스토어를 쓰지 않는다(전체 스위치 · 대결 한 쌍 숨김 — 판 9 와 같은 호출만).
 */
class RankSwitchesStore(val context: SessionContext, parentScope: CoroutineScope) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    /** 마지막으로 안 값(null = 아직 모름 · 함수 없음). */
    var rank: RankVisibility? by mutableStateOf(null)
        private set

    var isLoading: Boolean by mutableStateOf(false)
        private set

    /** 마지막 읽기가 실패했다(받아 둔 값은 그대로). */
    var loadFailed: Boolean by mutableStateOf(false)
        private set

    /** 서버에 `my_account` · `set_rank_visibility` 가 없다(G01 전) — 전체 스위치 · 켜기 안내를 숨긴다. */
    var unavailable: Boolean by mutableStateOf(false)
        private set

    /** 저장 실패 한 줄(화면이 닫을 수 있다). */
    var notice: String? by mutableStateOf(null)
        private set

    /** 저장이 떠 있는 칸(`"token.global"` 꼴). */
    var saving: Set<String> by mutableStateOf(emptySet())
        private set

    private var loadedAt: SwiftDate? = null
    private var loadSerial = 0

    /** 칸마다 쓰기 순번 — 늦게 온 읽기가 방금 바꾼 스위치를 되돌리지 않게. */
    private var writeSerial = 0

    /** 그 판 · 범위의 지금 값(모르면 null). */
    fun value(board: String, scope: String): Boolean? = rank?.pair(board)?.let { if (scope == RankScope.global) it.global else it.group }

    /** 그 판 '전체 순위 공개'를 **켜지 않았다고 안다**(§13-6 H — 켜기 안내를 띄울 때). 모르면 false(지어내지 않는다 — 판이 빈 배열이면 빈 표 문구). */
    fun knowsGlobalOff(board: String): Boolean = value(board, RankScope.global) == false

    fun isSaving(board: String, scope: String): Boolean = key(board, scope) in saving

    /** 읽은 적 없거나 낡았으면 다시 읽는다(작업 발사). */
    fun refreshIfStale(): Job? {
        if (!context.sessionStore.isSignedIn || isLoading || unavailable) return null
        val at = loadedAt
        if (at != null && !loadFailed && context.clock.now().timeIntervalSince(at) < staleSeconds) return null
        isLoading = true
        return scope.launch { refresh() }
    }

    /** `my_account()` 를 읽어 [rank] 를 세운다. */
    suspend fun refresh() {
        if (!context.sessionStore.isSignedIn) return
        loadSerial += 1
        val serial = loadSerial
        val generation = context.generation
        val writeStamp = writeSerial
        isLoading = true
        try {
            val account = context.withSessionRetry { s -> context.service.fetchMyAccount(s.accessToken) }
            if (generation != context.generation || serial != loadSerial) return
            if (account == null) {
                unavailable = true
                loadFailed = false
                return
            }
            loadFailed = false
            loadedAt = context.clock.now()
            // 읽는 사이 사용자가 스위치를 바꿨으면 그 값은 저장 응답이 맞춘다(옛 값으로 되돌리지 않는다).
            if (writeStamp == writeSerial && saving.isEmpty()) account.rank?.let { rank = it }
        } catch (error: Throwable) {
            if (generation != context.generation || serial != loadSerial) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            loadFailed = true
        } finally {
            if (serial == loadSerial) isLoading = false
        }
    }

    /** 저장 한 건(낙관 반영을 세운 순간의 값들). */
    private class Pending(val board: String, val scope: String, val on: Boolean, val key: String, val previous: RankVisibility?, val generation: Int, val serial: Int)

    /** 낙관 반영을 **곧바로** 세운다(스위치가 누른 순간 움직이게) — 망은 [finish] 가 낸다. */
    private fun begin(board: String, scope: String, on: Boolean): Pending {
        val k = key(board, scope)
        val pending = Pending(board, scope, on, k, rank, context.generation, ++writeSerial)
        rank = with(board, scope, on)
        notice = null
        saving = saving + k
        return pending
    }

    /**
     * `set_rank_visibility(board, scope, on)` — 낙관 반영 · 실패면 되돌림. 성공이면 true. 그룹 쪽 토큰 · 미니게임은 이 길이 아니라 PATCH 다
     * (부르는 쪽 [com.yehsung.aingcheck.core.stores.me.setRankSwitch] 가 가른다).
     */
    suspend fun set(board: String, scope: String, on: Boolean): Boolean = outlivingTheScreen { setToEnd(board, scope, on) }

    private suspend fun setToEnd(board: String, scope: String, on: Boolean): Boolean {
        if (!context.sessionStore.isSignedIn) return false
        return finish(begin(board, scope, on))
    }

    /** 화면 사건 자리(설정 스위치) — 낙관 반영은 지금, 저장은 이 스토어의 일로. */
    fun save(board: String, scope: String, on: Boolean): Job? {
        if (!context.sessionStore.isSignedIn) return null
        val pending = begin(board, scope, on)
        return this.scope.launch { finish(pending) }
    }

    private suspend fun finish(p: Pending): Boolean {
        try {
            val response = context.withSessionRetry { s -> context.service.setRankVisibility(s.accessToken, p.board, p.scope, p.on) }
            if (p.generation != context.generation) return false
            if (response == null) {
                unavailable = true
                if (p.serial == writeSerial) rank = p.previous
                notice = RankingsText.switchSaveFailed
                return false
            }
            if (!RPCStatus.isOK(response.status)) {
                if (p.serial == writeSerial) rank = p.previous
                notice = RankingsText.switchSaveFailed
                return false
            }
            if (p.serial == writeSerial) response.rank?.let { rank = it }
            return true
        } catch (error: Throwable) {
            if (p.generation != context.generation) return false
            if (p.serial == writeSerial) rank = p.previous
            // 취소는 실패 문구 없이 되돌리기만(사용자가 떠난 것이다).
            if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) notice = RankingsText.switchSaveFailed
            return false
        } finally {
            saving = saving - p.key
        }
    }

    /** 다른 길(그룹 쪽 PATCH)로 저장이 끝났다 — 이 값만 맞춘다(서버 호출 없음). */
    fun noteSaved(board: String, scope: String, on: Boolean) {
        if (rank == null) return
        writeSerial += 1
        rank = with(board, scope, on)
    }

    fun dismissNotice() {
        notice = null
    }

    /** 로그아웃 · 계정 바뀜. */
    fun reset() {
        loadSerial += 1
        writeSerial += 1
        rank = null
        isLoading = false
        loadFailed = false
        unavailable = false
        notice = null
        saving = emptySet()
        loadedAt = null
    }

    private fun with(board: String, scope: String, on: Boolean): RankVisibility {
        val base = rank ?: RankVisibility()
        val pair = base.pair(board) ?: RankSwitchPair()
        val next = if (scope == RankScope.global) pair.copy(global = on) else pair.copy(group = on)
        return when (board) {
            RankBoardKind.token -> base.copy(token = next)
            RankBoardKind.minigame -> base.copy(minigame = next)
            else -> base.copy(duel = next)
        }
    }

    private fun key(board: String, scope: String): String = "$board.$scope"

    companion object {
        /** 이만큼 지난 값은 화면이 보일 때 다시 읽는다. */
        const val staleSeconds: Double = 30.0
    }
}

/** 판 이름 → 그 판의 스위치 한 쌍. */
fun RankVisibility.pair(board: String): RankSwitchPair? = when (board) {
    RankBoardKind.token -> token
    RankBoardKind.minigame -> minigame
    RankBoardKind.duel -> duel
    else -> null
}
