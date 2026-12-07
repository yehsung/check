// 계약: server-contract.md §3-8 · §13-6 A · §13-7(그룹 함수의 정지) · WBS WP-14 · 가정 A-10 · A-19 · layout-B.md(확성기 그룹 고르기 · 지난 확성기) (g1)
// 〔판 10 · WP-14〕 메시지 스토어가 확성기 두 스토어(작성 · 지난 확성기)에 대는 범위 재료와, 화면이 묻는 판정 몇 개. 판정의 정본은
// MegaphoneGroupScope.kt(순수) · MegaphoneRules.scopeBlock(rules)이고, 여기는 세션 · 서버 문 값을 그 모양으로 옮기기만 한다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MegaphoneFeedItem
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.stores.groups.GroupsText
import kotlinx.coroutines.launch

/**
 * 지금 확성기 범위. 모드는 서버 문(`app_bootstrap.mode` — 모르면 legacy), 그룹은 세션 프로필(`team_mine` — 처음 든 그룹 먼저), 기본 그룹은 지금 탭 고른 그룹,
 * 정지는 서버 문 `me.suspended`(두 모드 — [com.yehsung.aingcheck.core.session.app.ServerGate.sendEntriesOpen] 의 짝).
 */
val MessagesStore.megaphoneScope: MegaphoneScope
    get() {
        val gate = context.serverGate.state
        val suspended = !gate.sendEntriesOpen
        if (!gate.isGroupMode) return MegaphoneScope(groupMode = false, suspended = suspended)
        val profile = context.sessionStore.profile
        val groups = profile?.groups.orEmpty().map { group ->
            MegaphoneGroupChoice(
                group.teamId, group.name?.ifEmpty { null } ?: GroupsText.unnamedGroup, group.role,
                adminManaged = group.adminManaged == true, photoPath = group.photoPath,
            )
        }
        return MegaphoneScope(
            groupMode = true,
            groupsLoaded = profile?.groupsLoaded == true,
            groups = groups,
            preferredTeamID = profile?.selectedGroupID,
            suspended = suspended,
        )
    }

/**
 * 두 확성기 스토어에 범위 재료를 꽂는다(MessagesStore 가 만들 때 한 번). `not_member` 를 들으면 소속(team_mine)을 다시 읽고 범위를 다시 맞춘다 —
 * 지금 탭 · 순위 탭이 쓰는 세션 프로필 하나를 다시 읽으므로 그 칩들도 함께 바뀐다.
 */
internal fun MessagesStore.wireMegaphoneScope() {
    megaphone.scopeProvider = { megaphoneScope }
    megaphone.onGroupsStale = {
        scope.launch {
            context.sessionStore.refreshProfile()
            megaphone.syncScope()
            megaphoneFeed.retainTeams(megaphoneScope.groups.mapTo(HashSet()) { it.teamID })
        }
    }
    megaphoneFeed.groupMode = { context.serverGate.state.isGroupMode }
}

/** 메시지 목록 📢 를 끈 까닭(정지 · group 모드의 개인). null 이면 켠다 — 누르면 시트가 같은 한 줄을 보인다. */
val MessagesStore.megaphoneEntryBlock: String?
    get() {
        val s = megaphoneScope
        return when {
            s.suspended -> MegaphoneText.suspended
            s.isPersonal -> MegaphoneText.personal
            else -> null
        }
    }

/** 지난 확성기 그룹 칩(group 모드이고 든 그룹이 있을 때 — 첫 칩 [내 그룹 전부]는 화면이 붙인다). legacy 면 null(칩 없음). */
val MessagesStore.megaphoneFeedChips: List<MegaphoneGroupChoice>?
    get() {
        val s = megaphoneScope
        return if (s.groupMode && s.groups.isNotEmpty()) s.groups else null
    }

/** 줄 그룹 꼬리표 — [내 그룹 전부] 칩에서 그 줄의 그룹 이름(서버가 `team_id` 를 실었을 때만). */
fun MessagesStore.megaphoneGroupTag(item: MegaphoneFeedItem): String? {
    if (megaphoneFeed.teamID != null) return null
    val s = megaphoneScope
    if (!s.groupMode) return null
    return s.group(item.teamID)?.name
}

/**
 * 그 줄에 [내리기]를 세우는가: group 모드 · 정지 아님 · 서버에 함수가 있음 · 남의 줄(탈퇴한 사람 글 포함) · 그 줄의 그룹에서 내가 그룹장·부그룹장
 * · 운영자 관리 그룹(소마)이 아님(그룹 설정 '확성기 내리기' 줄과 같은 판정 — [MegaphoneGroupChoice.canHideMegaphones]).
 * 판정의 정본은 서버(`forbidden`)다 — 이 값은 단추를 세울지만 정한다.
 */
fun MessagesStore.canGroupHideMegaphone(item: MegaphoneFeedItem): Boolean {
    val s = megaphoneScope
    if (!s.groupMode || s.suspended || megaphoneFeed.groupHideUnavailable || item.isOwn) return false
    // 서버가 is_mine 을 잘못 말해도 내 id 면 내 줄(지난 확성기 ··· 메뉴와 같은 겹 확인).
    val me = context.sessionStore.userID
    if (me != null && item.senderID?.lowercase() == me.lowercase()) return false
    return s.group(item.teamID)?.canHideMegaphones == true
}
