// 계약: server-contract.md §3-2 team_mine · §5-1 team · §13-6 A·B · §13-7 · checkcore-group-layer.md §1-2 · §1-3 · §4-2 (g1)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.session.ProfileRefreshResult
import com.yehsung.aingcheck.core.session.SessionProfile
import com.yehsung.aingcheck.core.session.VanishedSelection
import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * 내 그룹 소속 스토어(WP-03 · 앱에 하나). **값의 주인은 세션 프로필**이다(`SessionProfile.groups` · `selectedGroupID` — 로그인 직후 읽기 ·
 * 고르기 · 다시 읽기가 모두 `SessionStore` 에서 적힌다). 이 스토어는 그 값을 화면이 읽는 상태로 비추고, 다시 읽을 때를 정하고, 한 줄 알림을 쥔다.
 *
 * - 읽기 합본(`SessionStore.refreshProfile`): `team_mine` 먼저(두 모드 같은 모양 — 계약 §13-6 A·B). **legacy 동안만** 함수 없음 · `not_enabled` 이면
 *   옛 길(`fetchOwnMembership` — memberships 끼워 읽기)로 한 번 접는다. group 에서는 `team_mine` 만.
 * - 다시 읽기: 로그인 직후(세션이 스스로 — 여기서 또 부르지 않는다) · 앞으로 올 때([appDidBecomeActive]) · 실시간 `team`([handleTeamSignal]) ·
 *   `app_config` 뒤 서버 문 재확인이 끝났을 때([serverGateDidChange]). 겹치면 하나로 합치고 끝난 뒤 한 번 더 돈다(늦게 온 변경을 놓치지 않게).
 * - 고른 그룹: 계정별 기기 저장(A-10), 기본 = 처음 든 그룹. 지금 탭 칩과 순위 탭 칩이 이 값 하나를 함께 쓴다(B안). 고른 그룹이 사라지면 첫 그룹이나
 *   개인으로 돌아가고, **그룹 화면 문이 열려 있을 때만** 한 줄 알림([notice])을 세운다(legacy 에서는 그룹이 보이지 않는다).
 * - 내가 낸 대기 중 요청([requestsOut] — §13-7)은 뒤 WP(그룹 찾기 · 코드 들어가기)가 '승인 기다리는 중'을 그리는 재료로 내보낸다.
 *
 * 세션의 소속 고리(`SessionStore.onProfileApplied`)는 이 스토어가 쥔다 — 앱에 하나만 만든다.
 */
class GroupsStore(val context: SessionContext, parentScope: CoroutineScope) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    /** 내 그룹(처음 든 그룹 먼저). 개인 · 아직 모름이면 빈 목록([hasLoaded] 로 가른다). */
    var groups: List<GroupSummary> by mutableStateOf(emptyList())
        private set

    /** 고른 그룹(null = 개인 또는 아직 모름). 지금 탭 · 순위 탭이 함께 쓴다. */
    var selectedGroupID: String? by mutableStateOf(null)
        private set

    /** 내가 낸 대기 중 가입 요청(`team_mine.requests_out`). */
    var requestsOut: List<GroupOutgoingRequest> by mutableStateOf(emptyList())
        private set

    /** 〔판 14 · CONTRACT-GGL §3-3〕 내게 걸린 게임 막힘 합계(`team_mine.blocked_games` — 스위치 꺼짐이면 서버가 싣지 않아 빈 목록). */
    var blockedGames: List<GroupBlockedGame> by mutableStateOf(emptyList())
        private set

    /**
     * 〔판 14 · 그룹 게임 잠그기〕 게임 입구 · 미션 · 로비가 같이 읽는 막힘(스위치 ∧ [blockedGames]). 그룹 실시간 신호 · 앞으로 옴 · 게임 탭 열기 때
     * `team_mine` 을 다시 읽으면 이 값이 새로 선다(§5).
     */
    val gameBlocks: GameBlocks get() = GameBlocks.of(context.serverGate.state.teamGameBlocksOn, blockedGames)

    /** 이 세션에서 소속을 한 번이라도 읽었다. */
    var hasLoaded: Boolean by mutableStateOf(false)
        private set

    var isRefreshing: Boolean by mutableStateOf(false)
        private set

    /** 마지막 다시 읽기가 실패했다(받아 둔 값은 그대로 — 깜박임 없음). */
    var lastRefreshFailed: Boolean by mutableStateOf(false)
        private set

    /** 한 줄 알림(고른 그룹이 사라짐). 화면이 닫을 수 있다([dismissNotice]). */
    var notice: String? by mutableStateOf(null)
        private set

    /** 고른 그룹 한 줄. */
    val selectedGroup: GroupSummary? get() = selectedGroupID?.let { id -> groups.firstOrNull { it.teamId == id } }

    /** 읽었고 그룹이 없다(개인). */
    val isPersonal: Boolean get() = hasLoaded && groups.isEmpty()

    /** 그룹 화면 문(`mode == group && features.groups_ui` — WBS §1-2). 닫혀 있으면 그룹 입구를 모두 숨긴다. */
    val isOpen: Boolean get() = context.serverGate.groupsOpen

    /** 대화방 문(위 + `features.team_chat`). */
    val chatOpen: Boolean get() = context.serverGate.chatOpen

    private var refreshJob: Job? = null
    private var rerunQueued = false

    init {
        context.sessionStore.onProfileApplied = { profile, vanished -> profileDidApply(profile, vanished) }
        mirror(context.sessionStore.profile)
    }

    /**
     * 다시 읽는다(로그인 상태에서만). 도는 중이면 그 바퀴가 끝난 뒤 한 번 더 돈다(그 사이 온 `team` 신호를 놓치지 않게). 값은 세션 고리로 들어온다.
     * 로그아웃 · 계정이 바뀌면 세션이 늦은 답을 버린다.
     */
    fun refresh(): Job? {
        if (!context.sessionStore.isSignedIn) return null
        refreshJob?.takeIf { it.isActive }?.let { running ->
            rerunQueued = true
            return running
        }
        val job = scope.launch {
            isRefreshing = true
            try {
                do {
                    rerunQueued = false
                    val result = context.sessionStore.refreshProfile()
                    if (result != ProfileRefreshResult.Skipped) lastRefreshFailed = result == ProfileRefreshResult.Failed
                } while (rerunQueued)
            } finally {
                isRefreshing = false
            }
        }
        refreshJob = job
        return job
    }

    /** 앞으로 왔다(로그인 직후 활성화는 세션이 이미 읽으니 조립이 여기로 보내지 않는다). */
    fun appDidBecomeActive() {
        refresh()
    }

    /** 실시간 `team`(들어옴 · 나감 · 내보냄 · 역할 · 요청 · 승인 · 거절 · 해산 · 설정 — 계약 §5-1). 본문은 믿지 않고 다시 읽는다. */
    fun handleTeamSignal() {
        refresh()
    }

    /** 서버 문 재확인이 끝났다(`app_config` 방송 — 켜는 날 · 되돌리는 날). 모드가 바뀌었을 수 있어 다시 읽는다(WBS §1-1). */
    fun serverGateDidChange() {
        refresh()
    }

    /** 그룹을 고른다(내 목록에 있는 그룹만). 값은 세션에 남고 고리로 비친다. */
    fun select(teamID: String): Boolean = context.sessionStore.selectGroup(teamID)

    /**
     * 〔판 10 · WP-22〕 코드 바꾸기 답의 새 초대를 그 그룹 줄에 적는다(team_mine 다시 읽기 없음 — 계약 §13-7 11-26). 값은 세션에 남고 고리로 비친다.
     * 목록에 없는 그룹이면 false.
     */
    fun applyRotatedInvite(teamID: String, invite: GroupInvite): Boolean = context.sessionStore.applyGroupInvite(teamID, invite)

    fun dismissNotice() {
        notice = null
    }

    /**
     * 〔WP-08〕 그룹 화면이 닫히며 남기는 한 줄(내가 나감 · 해산 · 내보내짐 — 지금 탭에 남는다). [replace] 가 거짓이면 이미 선 한 줄
     * (고른 그룹이 사라졌다는 더 자세한 줄 · 내가 나간 줄)을 덮지 않는다.
     */
    fun postNotice(text: String, replace: Boolean = true) {
        if (replace || notice == null) notice = text
    }

    /** 로그아웃(세대 바뀜) — 비춘 값 · 알림을 비우고 도는 읽기를 멈춘다. 세션 고리는 그대로 쥔다(다음 계정도 같은 스토어). */
    fun reset() {
        refreshJob?.cancel()
        refreshJob = null
        rerunQueued = false
        isRefreshing = false
        lastRefreshFailed = false
        notice = null
        mirror(null)
    }

    private fun profileDidApply(profile: SessionProfile, vanished: VanishedSelection?) {
        mirror(profile)
        if (vanished != null && isOpen) notice = GroupsText.selectionVanished(vanished)
    }

    private fun mirror(profile: SessionProfile?) {
        groups = profile?.groups ?: emptyList()
        selectedGroupID = profile?.selectedGroupID
        requestsOut = profile?.requestsOut ?: emptyList()
        blockedGames = profile?.blockedGames ?: emptyList()
        hasLoaded = profile?.groupsLoaded == true
    }
}
