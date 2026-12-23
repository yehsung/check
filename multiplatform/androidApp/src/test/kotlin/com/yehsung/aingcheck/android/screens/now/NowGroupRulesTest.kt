// 화면 자리: layout-B.md(B안) ① 지금 탭 칩 줄 · 고른 그룹 카드 [초대] · 계약 server-contract.md §3-2 team_mine.invite · §13-2 ◇38 (g1)
// 〔판 10 · WP-06 검토 · 합친 뒤〕 칩 · [초대] 판정(순수 — 화면 없이 잰다): 그룹이 하나라도 있으면 그룹 칩(B안 — WBS §6 A-05 '2개 이상'을 대신함) ·
// '개인' 칩은 그룹 0 일 때만 · [초대](→ WP-08 초대 시트)는 시트 · 상세 [초대하기]와 같은 역할표(서버가 invite 를 실어 줌 ∧ 운영자 관리 아님 ∧ 정지 아님) ·
// [+ 그룹] 은 정지면 없음(WP-04 groupEntriesOpen).
package com.yehsung.aingcheck.android.screens.now

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.wire.models.GroupInvite
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class NowGroupRulesTest {
    private val link = "https://aing-check.vercel.app/g/ABCD2345"

    // 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 없으면: 팝업 줄 차례가 아이폰 · 맥과 다르거나(team_mine 순서 → '+ 그룹') · 고른 그룹 체크가 틀리거나 ·
    // 그룹 하나일 때 팝업이 없거나 · 그룹 0 인데 빈 팝업이 선다.
    @Test
    fun pickerEntriesFollowTeamMineOrderThenAddGroup() {
        val a = GroupSummary("g-a", name = "주말 스터디")
        val b = GroupSummary("g-b", name = "")
        assertEquals(
            listOf(NowGroupPickerEntry.Group("g-a", "주말 스터디", true), NowGroupPickerEntry.Group("g-b", NowText.unnamedGroup, false), NowGroupPickerEntry.AddGroup),
            NowGroupRules.pickerEntries(listOf(a, b), "g-a", entriesOpen = true),
        )
        assertEquals(listOf(NowGroupPickerEntry.Group("g-a", "주말 스터디", true), NowGroupPickerEntry.AddGroup), NowGroupRules.pickerEntries(listOf(a), "g-a", true), "하나여도 같은 팝업")
        assertEquals(emptyList(), NowGroupRules.pickerEntries(emptyList(), null, true), "0개면 팝업 없음")
        assertEquals(listOf(false, false), NowGroupRules.pickerEntries(listOf(a, b), null, true).filterIsInstance<NowGroupPickerEntry.Group>().map { it.isSelected }, "고른 것 없음")
    }

    @Test
    fun inviteFollowsTheInviteSheetRoleRules() {
        val invite = GroupInvite(code = "ABCD2345", link = link)
        val owner = GroupSummary("g-1", name = "주말 스터디", role = "owner", invite = invite)
        val deputy = GroupSummary("g-1", role = "deputy", invite = invite)
        val memberWithInvite = GroupSummary("g-1", role = "member", invite = invite)
        assertTrue(NowGroupRules.showsInvite(owner, entriesOpen = true, suspended = false), "그룹장")
        assertTrue(NowGroupRules.showsInvite(deputy, entriesOpen = true, suspended = false), "부그룹장")
        assertTrue(NowGroupRules.showsInvite(memberWithInvite, entriesOpen = true, suspended = false), "invite_by_members 그룹원 — 서버가 invite 를 실어 줬다")
        // 시트가 코드 · 링크를 서버 값 그대로 보인다 — 링크가 비어도 코드로 초대할 수 있어 단추는 선다(시트와 같은 판정).
        assertTrue(NowGroupRules.showsInvite(GroupSummary("g-1", role = "owner", invite = GroupInvite(code = "ABCD2345")), entriesOpen = true, suspended = false))

        assertFalse(NowGroupRules.showsInvite(GroupSummary("g-1", role = "member"), entriesOpen = true, suspended = false), "그룹원 · 초대 허용 끔(invite 없음)")
        val admin = GroupSummary("g-9", name = "호두 연구소", role = "owner", adminManaged = true, invite = invite)
        assertFalse(NowGroupRules.showsInvite(admin, entriesOpen = true, suspended = false), "운영자 관리 그룹은 [초대] 없음(B안)")
        assertFalse(NowGroupRules.showsInvite(owner, entriesOpen = false, suspended = true), "정지 — 초대 입구를 끈다(WP-04)")
        assertFalse(NowGroupRules.showsInvite(owner, entriesOpen = true, suspended = true), "정지 깃발만으로도 끈다(역할표)")
        assertFalse(NowGroupRules.showsInvite(owner, entriesOpen = false, suspended = false), "그룹 입구 문이 닫힘")
    }

    @Test
    fun addGroupHidesWhenEntriesAreClosed() {
        assertTrue(NowGroupRules.showsAddGroup(entriesOpen = true))
        assertFalse(NowGroupRules.showsAddGroup(entriesOpen = false), "정지면 [+ 그룹] 없음")
        assertEquals(
            listOf(NowGroupPickerEntry.Group("g-a", "주말 스터디", true)),
            NowGroupRules.pickerEntries(listOf(GroupSummary("g-a", name = "주말 스터디")), "g-a", entriesOpen = false),
            "정지면 팝업에 '+ 그룹' 없음(그룹 고르기는 그대로)",
        )
    }
}
