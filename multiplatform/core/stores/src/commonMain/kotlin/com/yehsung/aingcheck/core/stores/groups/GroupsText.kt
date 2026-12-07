// 계약: server-contract.md §3-2 team_mine · checkcore-group-layer.md §3-3 (g1) · 화면 자리 layout-B.md(B안)
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.session.VanishedSelection

/** 그룹 소속 문구(WP-03 몫 — 나 탭 '내 그룹' 줄 · 고른 그룹이 사라졌을 때 한 줄). 그룹 화면 글자는 각 화면 WP 가 이 파일 옆에 더한다. */
object GroupsText {
    /** 나 탭 줄 머리(B안 '나 탭 내 그룹 줄'). */
    const val myGroups = "내 그룹"

    /** 그룹이 없을 때(개인). */
    const val noGroupsYet = "아직 든 그룹이 없어요"

    /** 이름을 모르는 그룹(서버가 이름을 비웠을 때 — 운영자가 가린 이름 등). */
    const val unnamedGroup = "이름 없는 그룹"

    /** 나 탭 줄 머리(굵게): 그룹 수까지('내 그룹 3개') — 좁은 칸에서 잘리는 것은 꼬리(이름)뿐이라 수는 늘 보인다. 그룹이 없으면 '내 그룹'. */
    fun myGroupsTitle(count: Int): String = if (count > 0) "$myGroups ${count}개" else myGroups

    /** 나 탭 줄 꼬리: 고른 그룹 이름(길면 화면이 말줄임). 그룹이 없으면 [noGroupsYet]. */
    fun myGroupsSummary(selectedName: String?, count: Int): String {
        if (count <= 0) return noGroupsYet
        return selectedName?.takeIf { it.isNotEmpty() } ?: unnamedGroup
    }

    /**
     * 고른 그룹이 목록에서 사라졌다(내보내짐 · 해산 · 나감 — WP-08 '그룹에서 나가게 됐어요'와 같은 말).
     * 첫 그룹으로 바꿨으면 그 이름을, 그룹이 없으면 개인으로 돌아왔다고 알린다.
     */
    /** 〔판 14 · B43〕 남이 나를 내보냈거나(또는 신호를 놓쳐 까닭을 모름) — 어느 화면이든 한 번(아이폰 1.0.24 GroupsText.removedNotice 와 같은 말). */
    fun removedNotice(name: String?): String =
        name?.takeIf { it.isNotEmpty() }?.let { "‘$it’ 그룹에서 나가게 됐어요" } ?: "그룹에서 나가게 됐어요"

    /** 〔판 14 · B43〕 그룹이 해산됐다(그룹원 모두 — 아이폰 1.0.24 GroupsText.disbandedNotice 와 같은 말). */
    fun disbandedNotice(name: String?): String =
        name?.takeIf { it.isNotEmpty() }?.let { "‘$it’ 그룹이 해산됐어요" } ?: "그룹이 해산됐어요"

    fun selectionVanished(vanished: VanishedSelection): String {
        val left = vanished.name?.takeIf { it.isNotEmpty() }?.let { "‘$it’ 그룹에서 나가게 됐어요" } ?: "고른 그룹에서 나가게 됐어요"
        val next = if (vanished.replacementID == null) {
            "개인으로 돌아왔어요"
        } else {
            "‘${vanished.replacementName?.takeIf { it.isNotEmpty() } ?: unnamedGroup}’ 그룹을 보여 드려요"
        }
        return "$left · $next"
    }
}
