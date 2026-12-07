// 계약: server-contract.md §3-8(send_megaphone · megaphone_info · megaphone_feed · team_megaphone_hide) · §13-6 F · §1-1 · checkcore-group-layer.md §3-7 · §4-5 (g1)
// 〔판 10 · WP-14〕 확성기의 '보낼 그룹' 재료 — 서버 문 모드 · 내 그룹 · 지금 탭 고른 그룹 · 정지를 한 값으로 묶는다. 스토어(MegaphoneStore ·
// MegaphoneFeedStore)는 이 값만 보고 판정한다(세션 · 서버 문을 직접 읽지 않는다 — 시험이 값으로 바꿔 끼운다). 채우는 곳은 MessagesStore 하나다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.stores.groups.GroupPermissions
import com.yehsung.aingcheck.core.wire.models.GroupRole

/**
 * 고를 수 있는 그룹 한 줄(내 그룹 — team_mine 순서). [role] 은 서버 낱말 그대로(모르면 그룹원). [adminManaged] 는 운영자 관리 그룹(소마 — MV-02 ⑤).
 */
data class MegaphoneGroupChoice(
    val teamID: String,
    val name: String,
    val role: String? = null,
    val adminManaged: Boolean = false,
    /** 〔판 13 · 그룹 사진 #14〕 칩 앞 표지(폰만 그린다 — Windows 는 [groupPhotosShown] 거짓). */
    val photoPath: String? = null,
) {
    /**
     * 이 그룹의 확성기를 내릴 수 있는가(그룹장 · 부그룹장 — 계약 §3-8 `team_megaphone_hide`, 판정은 서버 `forbidden`). 단추 판정은 그룹 설정 톱니의
     * '확성기 내리기' 줄과 **같은 한 곳**([GroupPermissions.canHideMegaphones])이다 — 운영자 관리 그룹(소마)은 역할과 상관없이 관리 단추가 없다
     * (layout-B '운영자 관리 그룹은 톱니(관리 부분) 없음' · 소마 확성기는 운영자가 웹 관리 화면에서 내린다). 정지는 부르는 쪽([MegaphoneScope.suspended])이 본다.
     */
    val canHideMegaphones: Boolean
        get() = GroupPermissions(role = GroupRole.resolve(role), adminManaged = adminManaged, hasInvite = false).canHideMegaphones
}

/**
 * 확성기 범위 한 벌. [groupMode] 는 서버 문 모드(`mode == group` — checkcore P2: 확성기 그룹 고르기는 features 밖 G 전용 동작이라 모드로 가른다).
 * legacy 면 그룹 칸은 쓰지 않는다(`p_team_id` 키 없음 · 고르기 없음 · 판 9 문구).
 */
data class MegaphoneScope(
    val groupMode: Boolean,
    /** 내 그룹을 한 번이라도 읽었다(빈 목록이 '개인'인지 '아직 모름'인지 가른다). */
    val groupsLoaded: Boolean = false,
    val groups: List<MegaphoneGroupChoice> = emptyList(),
    /** 지금 탭에서 고른 그룹(A-10 — 확성기 기본값). */
    val preferredTeamID: String? = null,
    /** 정지(서버 문 `me.suspended` — 두 모드). 보내기 · 내리기 입구를 끈다. */
    val suspended: Boolean = false,
) {
    fun group(teamID: String?): MegaphoneGroupChoice? = teamID?.let { id -> groups.firstOrNull { it.teamID == id } }

    /** group 모드의 개인(읽었고 든 그룹이 없다) — 📢 를 끈다. */
    val isPersonal: Boolean get() = groupMode && groupsLoaded && groups.isEmpty()

    companion object {
        /** legacy(켜는 날 전 · 서버 문 모름) — 판 9 그대로. */
        val legacy: MegaphoneScope = MegaphoneScope(groupMode = false)
    }
}

/** '보낼 그룹' 고르기 규칙(순수). */
object MegaphoneGroupRules {
    /**
     * 작성 시트가 쓸 그룹. legacy 면 언제나 null. [locked](결과 모르는 요청 id 를 쥠)이면 지금 값을 지킨다(다른 그룹으로 다시 보내지 않게).
     * 아니면: ([followPreferred] — 시트를 새로 열 때: 기본은 언제나 지금 탭 고른 그룹 A-10) 지금 탭 고른 그룹 → 지금 값이 내 목록에 있으면 그대로
     * → 지금 탭 고른 그룹 → 첫 그룹 → 없음.
     */
    fun resolve(scope: MegaphoneScope, current: String?, locked: Boolean, followPreferred: Boolean = false): String? {
        if (!scope.groupMode) return null
        if (locked) return current
        if (followPreferred) scope.group(scope.preferredTeamID)?.let { return it.teamID }
        if (scope.group(current) != null) return current
        scope.group(scope.preferredTeamID)?.let { return it.teamID }
        return scope.groups.firstOrNull()?.teamID
    }

    /** 고르기 칩을 세우는가(그룹이 둘 이상). 하나면 이름만 고정해 보인다. */
    fun showsChoices(scope: MegaphoneScope): Boolean = scope.groupMode && scope.groups.size >= 2
}
