// 화면 자리: layout-B.md(B안) ① 지금 탭 칩 줄 · 고른 그룹 카드 [초대] · 계약 server-contract.md §3-2 team_mine.invite · §13-2 ◇38 (g1)
// 〔판 10 · WP-06 검토〕 칩 · [초대] 판정(순수 — 화면 없이 잰다): 그룹이 하나라도 있으면 그룹 칩(B안 — WBS §6 A-05 '2개 이상'을 대신함) · '개인' 칩은
// 그룹 0 일 때만 · [초대]는 서버가 실어 준 invite.link 가 있을 때만(운영자 관리 그룹은 없음) · 공유 글은 받은 링크 그대로(주소를 짓지 않는다).
package com.yehsung.aingcheck.android.screens.now

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class NowGroupRulesTest {
    private val link = "https://aing-check.vercel.app/g/ABCD2345"

    @Test
    fun chipsShowForAnyGroupAndPersonalOnlyWithoutGroups() {
        val one = listOf(GroupSummary("g-1", name = "주말 스터디"))
        assertTrue(NowGroupRules.showsGroupChips(one))
        assertFalse(NowGroupRules.showsPersonalChip(one))
        assertFalse(NowGroupRules.showsGroupChips(emptyList()))
        assertTrue(NowGroupRules.showsPersonalChip(emptyList()))
    }

    @Test
    fun inviteFollowsTheServerLinkOnly() {
        val member = GroupSummary("g-1", name = "주말 스터디", role = "member", invite = GroupInvite(code = "ABCD2345", link = link))
        assertEquals(link, NowGroupRules.inviteLink(member), "invite_by_members 그룹원 — 서버가 실어 준 링크")
        assertEquals("아잉체크 「주말 스터디」 그룹에 초대해요\n$link\n초대 코드: ABCD2345", NowGroupRules.inviteShareText(member))

        assertNull(NowGroupRules.inviteLink(GroupSummary("g-1", role = "owner")), "링크가 없으면 [초대] 없음(주소를 짓지 않는다)")
        assertNull(NowGroupRules.inviteLink(GroupSummary("g-1", role = "owner", invite = GroupInvite(code = "ABCD2345", link = ""))))
        val admin = GroupSummary("g-9", name = "소마 15기", role = "owner", adminManaged = true, invite = GroupInvite(code = "SOMA0015", link = link))
        assertFalse(NowGroupRules.showsInvite(admin), "운영자 관리 그룹은 [초대] 없음(B안)")
        assertEquals(
            "아잉체크 「${NowText.unnamedGroup}」 그룹에 초대해요\n$link",
            NowGroupRules.inviteShareText(GroupSummary("g-2", invite = GroupInvite(link = link))),
            "이름 · 코드가 비면 기본 이름 · 코드 줄 없음",
        )
    }
}
