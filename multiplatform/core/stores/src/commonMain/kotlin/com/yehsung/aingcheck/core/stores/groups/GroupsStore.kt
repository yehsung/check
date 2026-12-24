// 계약: server-contract.md §3-2 team_mine · §5-1 team · §13-6 A·B · §13-7 · checkcore-group-layer.md §1-2 · §1-3 · §4-2 (g1)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.net.realtime.TeamChangeSignal
import com.yehsung.aingcheck.core.session.ProfileRefreshResult
import com.yehsung.aingcheck.core.wire.models.ServerMode
import com.yehsung.aingcheck.core.session.SessionProfile
import com.yehsung.aingcheck.core.session.VanishedSelection
import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.session.context.SessionContext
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

    /**
     * 〔판 14 · GGL v2〕 내 그룹들이 막은 게임(스위치 ∧ 그룹마다 `team_mine.teams[].game_blocks`) — 서버 `game_blocked` 거절 글에 어느 그룹인지 붙이는 데만 쓴다.
     * 입구를 미리 잠그지 않는다(막힘은 상대와의 쌍 판정이라 서버만 안다). 그룹 실시간 신호 · 앞으로 옴 · 거절 뒤 다시 읽기로 [groups] 가 새로 선다.
     */
    val gameBlocks: GameBlocks
        get() = GameBlocks.of(context.serverGate.state.teamGameBlocksOn, groups.map { GameBlocks.Group(it.name, it.gameBlocks) })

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

    /**
     * 〔판 14 · B43 · #d_oyD6razea9xz〕 내 그룹이 끝났다는 한 줄 — 내보내짐 '‘주말 스터디’ 그룹에서 나가게 됐어요' · 해산 '‘주말 스터디’ 그룹이 해산됐어요'.
     * 위 [notice](지금 탭 한 줄)와 따로 둔다: 그룹 화면은 그 순간 닫히므로 셸이 탭 막대 위 덮개로 **어느 화면이든** 한 번 그린다(4초 · 눌러 닫기).
     * 판정은 [noteTeamChange] · [profileDidApply] 한 곳(아이폰 1.0.24 GroupsSync.noticeDepartures 와 같은 규칙).
     */
    var departureNotice: String? by mutableStateOf(null)
        private set

    /** 내 그룹이 끝난 까닭(실시간 `team` 본문). 내보냄 · 해산은 한 줄, 다른 기기에서 내가 나간 것은 띄우지 않는다. */
    enum class Departure { kicked, disbanded, leftElsewhere }

    /** `team` 신호 본문이 말해 준 까닭(그룹 id 소문자 → 까닭). 그 그룹이 목록에서 빠지는 읽기가 한 줄을 고르며 지운다. */
    private val departures = mutableMapOf<String, Departure>()

    /** 이 기기에서 내가 나가기 · 해산하러 보낸 그룹(소문자) — 목록에서 빠져도 위 한 줄을 띄우지 않는다(그 자리 한 줄이 이미 말했다). */
    private val selfDepartedIDs = mutableSetOf<String>()

    /**
     * 〔판 14 · 그룹 사진 필수 공통 §2〕 만든 직후 올리지 못한 사진(그룹 id 소문자 → 384 JPEG). 그룹 화면 띠 [다시 올리기]가 고르기 없이 이것을 올린다.
     * 앱이 켜져 있는 동안만 들고(디스크에 두지 않는다) 로그아웃 · 계정 바뀜([reset])이면 버린다 — 앱을 다시 켜면 띠는 '사진 없음'이 된다.
     */
    private val heldPhotos = mutableStateMapOf<String, ByteArray>()

    /** 이 그룹을 위해 들고 있는 사진(없으면 null). */
    fun heldPhoto(teamID: String): ByteArray? = heldPhotos[teamID.lowercase()]

    fun holdPhoto(teamID: String, jpeg: ByteArray) {
        heldPhotos[teamID.lowercase()] = jpeg
    }

    /** 사진이 올라갔다(어느 길로든) — 들고 있던 것을 버린다. */
    internal fun releasePhoto(teamID: String) {
        heldPhotos.remove(teamID.lowercase())
    }

    /**
     * 〔판 22 · 설정 줄이기〕 '막은 게임' 화면에서 고르고 아직 저장하지 않은 값(그룹 id 소문자 → 키). 화면이 아니라 여기에 두는 까닭: 뒤로 말고 다른 길(탭 다시 누르기 ·
     * 알림)로 나가도 고른 것이 남는다. 저장하거나 [저장 안 함]이거나 로그아웃([reset])이면 없다.
     */
    private val gameBlocksDrafts = mutableStateMapOf<String, List<String>>()

    /** 서버가 마지막으로 알려 준 이 그룹의 막은 게임(저장 중 덮개는 섞지 않는다 — 저장이 안 되면 고른 것이 남아야 한다). */
    fun savedGameBlocks(teamID: String): List<String> =
        GameBlockKeys.normalized(groups.firstOrNull { it.teamId.equals(teamID, ignoreCase = true) }?.gameBlocks)

    fun gameBlocksDraft(teamID: String): List<String>? = gameBlocksDrafts[teamID.lowercase()]

    /** 고른 값을 적는다. 저장된 값과 같아지면(되돌림 포함) 초안도 없다 — 뒤로 갈 때 묻지 않는다. null = 버림. */
    fun editGameBlocks(teamID: String, keys: List<String>?) {
        val next = keys?.let(GameBlockKeys::normalized)
        if (next == null || next == savedGameBlocks(teamID)) gameBlocksDrafts.remove(teamID.lowercase()) else gameBlocksDrafts[teamID.lowercase()] = next
    }

    /** 저장된 값과 다르게 고른 것이 있는가. 그사이 저장된 값이 같은 값으로 바뀌었으면 없다. */
    fun hasUnsavedGameBlocks(teamID: String): Boolean = gameBlocksDraft(teamID)?.let { it != savedGameBlocks(teamID) } ?: false

    /** 지금 비춘 목록의 주인 · 모드(앞 목록과 견줄 때 — 계정이 바뀌었거나 legacy 꼴이면 견주지 않는다). */
    private var mirroredUserID: String? = null
    private var mirroredMode: String? = null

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

    /** 〔B43〕 덮개가 4초 뒤 · 눌렀을 때 지운다. [text] 를 주면 그 글일 때만(사이에 새 글이 섰으면 그대로). */
    fun dismissDepartureNotice(text: String? = null) {
        if (text == null || departureNotice == text) departureNotice = null
    }

    /**
     * 〔B43〕 `team` 신호 본문(전송자의 onTeamChange — 같은 프레임의 초인종보다 먼저 온다). **적기만 한다** — 다시 읽기는 초인종([handleTeamSignal])이
     * 그대로 시키고, 그 읽기에서 그룹이 빠지면 [profileDidApply] 가 여기 적힌 까닭으로 한 줄을 고른다.
     * 내보냄 · 나감은 **나**일 때만(다른 그룹원 일이면 그룹원 수만 바뀐다). 해산은 그룹원 모두에게 온다(user_id 없음).
     */
    fun noteTeamChange(signal: TeamChangeSignal) {
        val teamID = signal.teamId?.lowercase()?.takeIf { it.isNotEmpty() } ?: return
        val me = context.sessionStore.userID?.lowercase()
        val isMe = me != null && signal.userId?.lowercase() == me
        when (signal.change) {
            TeamChangeSignal.disbanded -> departures[teamID] = Departure.disbanded
            TeamChangeSignal.kicked -> if (isMe) departures[teamID] = Departure.kicked
            TeamChangeSignal.left -> if (isMe) departures[teamID] = Departure.leftElsewhere
        }
    }

    /**
     * 〔B43〕 이 기기에서 나가기 · 해산을 **보내기 전에** 적는다 — 서버가 지우는 순간 `team` 신호 → 다시 읽기가 이 답보다 먼저 올 수 있다.
     * 실패하면 [forgetSelfDeparture] 로 거둔다.
     */
    fun noteSelfDeparture(teamID: String) {
        selfDepartedIDs += teamID.lowercase()
    }

    fun forgetSelfDeparture(teamID: String) {
        selfDepartedIDs -= teamID.lowercase()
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
        departureNotice = null
        departures.clear()
        selfDepartedIDs.clear()
        heldPhotos.clear()
        gameBlocksDrafts.clear()
        mirror(null)
    }

    private fun profileDidApply(profile: SessionProfile, vanished: VanishedSelection?) {
        val previous = groups
        val sameOwner = mirroredUserID != null && mirroredUserID == profile.userID
        val previousMode = mirroredMode
        mirror(profile)
        if (vanished != null && isOpen) notice = GroupsText.selectionVanished(vanished)
        if (sameOwner) noticeDepartures(previous, previousMode, profile)
    }

    /**
     * 〔B43〕 앞 목록에 있던 그룹이 이번 목록에서 빠졌으면 한 줄(어느 화면이든 한 번). **group 모드 목록끼리만** 견준다 — legacy 꼴(켜는 날 · 되돌리는 날)은
     * 그룹이 다 빠진 것처럼 보여도 내 그룹의 끝이 아니다. 이 기기에서 내가 나간 · 해산한 그룹은 그 자리 한 줄이 이미 말했으므로 건너뛴다.
     * 신호를 놓쳤으면(백그라운드 · 끊김) 까닭을 모르니 '나가게 됐어요'(해산에도 참인 말). 그룹이 아직 목록에 있으면 적힌 까닭을 지우지 않는다
     * (신호보다 먼저 떠난 읽기가 옛 목록을 들고 올 수 있다 — 그 뒤 한 번 더 읽는다).
     */
    private fun noticeDepartures(previous: List<GroupSummary>, previousMode: String?, profile: SessionProfile) {
        if (previous.isEmpty() || !profile.groupsLoaded) return
        if (!ServerMode.isGroup(previousMode) || !ServerMode.isGroup(profile.groupsMode)) return
        val now = profile.groups.map { it.teamId.lowercase() }.toSet()
        var text: String? = null
        for (summary in previous) {
            val id = summary.teamId.lowercase()
            if (id in now) continue
            val reason = departures.remove(id)
            val mine = selfDepartedIDs.remove(id)
            if (mine || reason == Departure.leftElsewhere) continue
            text = text ?: if (reason == Departure.disbanded) GroupsText.disbandedNotice(summary.name) else GroupsText.removedNotice(summary.name)
        }
        if (text != null) departureNotice = text
    }

    private fun mirror(profile: SessionProfile?) {
        mirroredUserID = profile?.userID
        mirroredMode = profile?.groupsMode
        groups = profile?.groups ?: emptyList()
        selectedGroupID = profile?.selectedGroupID
        requestsOut = profile?.requestsOut ?: emptyList()
        hasLoaded = profile?.groupsLoaded == true
    }
}
