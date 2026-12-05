// 〔판 10 · WP-19〕 글자 규칙(대표 DV-09 #d_rqHKpxTJvoil — 가정 A-15 를 버림): legacy(그룹 화면 문 닫힘)는 판 9 글자 그대로, 문이 열리면 '그룹' 낱말.
// 기대값은 글자 리터럴이다(상수로 기대값을 쓰지 않는다 — 문구가 바뀌어도 거울로 초록이 되지 않게). legacy 기대값은 판 9(53052003) 원문이다.
package com.yehsung.aingcheck.core.stores

import com.yehsung.aingcheck.core.rules.insights.TeamLeagueWeekNavigator
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRules
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class WP19WordingTest {
    /** 2026-09-24 14:05 KST(목). */
    private val thursday = SwiftISO8601.parse("2026-09-24T05:05:00Z")!!
    private val thisWeek = TeamLeagueWeekNavigator.key(0, thursday.timeIntervalSince1970)
    private val entry = TeamLeaderboardEntry("t", "새벽 커피단", 40, 184_320, 3, 5)

    /** 같은 자리의 (legacy, group) 글자 쌍. */
    private fun pairs(): List<Pair<String, String>> = listOf(
        RankingsText.segmentTitle(RankingsBoard.league) to RankingsText.segmentTitle(RankingsBoard.league, group = true),
        RankingsText.leagueTitle(thisWeek, thursday) to RankingsText.leagueTitle(thisWeek, thursday, group = true),
        RankingsText.myChip(false) to RankingsText.myChip(true),
        RankingsText.leagueEmpty(true, false, false, 0) to RankingsText.leagueEmpty(true, false, false, 0, group = true),
        RankingsText.leagueEmpty(true, false, false, 0, isPastWeek = true) to RankingsText.leagueEmpty(true, false, false, 0, isPastWeek = true, group = true),
        RankingsText.leagueWeekNote(isPastWeek = true, myTeamMissing = true)!! to RankingsText.leagueWeekNote(isPastWeek = true, myTeamMissing = true, group = true)!!,
        RankingsText.leagueRowAccessibility(1, entry, true, thursday) to RankingsText.leagueRowAccessibility(1, entry, true, thursday, group = true),
        NowText.ourLabel(false) to NowText.ourLabel(true),
        NowText.rosterSeeAllInHeader(false) to NowText.rosterSeeAllInHeader(true),
        NowText.memberFallbackName(false) to NowText.memberFallbackName(true),
        NowText.rosterEmpty(false) to NowText.rosterEmpty(true),
        NowText.rosterUnavailable(false) to NowText.rosterUnavailable(true),
        NowText.workNeeds(false) to NowText.workNeeds(true),
        MeText.displayNameHelpText(false) to MeText.displayNameHelpText(true),
        MeText.avatarRoleNoteText(false) to MeText.avatarRoleNoteText(true),
        SignUpText.inviteCodeLabel(false) to SignUpText.inviteCodeLabel(true),
        SignUpText.inviteCodeHelpText(false) to SignUpText.inviteCodeHelpText(true),
        BlockReportText.blockConfirmScopeNoteText(false) to BlockReportText.blockConfirmScopeNoteText(true),
    )

    @Test
    fun legacyIsPan9WordForWord(): Unit {
        assertEquals("팀 리그", RankingsText.segmentTitle(RankingsBoard.league))
        assertEquals("팀별 이번 주", RankingsText.leagueTitle(thisWeek, thursday))
        assertEquals("우리 팀", RankingsText.myChip(false))
        assertEquals("아직 이번 주 근무한 팀이 없어요", RankingsText.leagueEmpty(true, false, false, 0))
        assertEquals("그 주엔 근무한 팀이 없었어요", RankingsText.leagueEmpty(true, false, false, 0, isPastWeek = true))
        assertEquals("그 주엔 아직 우리 팀이 없었어요", RankingsText.leagueWeekNote(isPastWeek = true, myTeamMissing = true))
        assertEquals("우리 팀", NowText.ourLabel(false))
        assertEquals("우리 팀 전체 보기", NowText.rosterSeeAllInHeader(false))
        assertEquals("팀원", NowText.memberFallbackName(false))
        assertEquals("아직 명단에 보일 팀원이 없어요", NowText.rosterEmpty(false))
        assertEquals("팀 명단을 불러오지 못했어요", NowText.rosterUnavailable(false))
        assertEquals("팀에 들어가면 근무를 시작할 수 있어요", NowText.workNeeds(false))
        assertEquals("팀 목록과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요.", MeText.displayNameHelpText(false))
        // 12-06 얼굴 규칙 문구는 그룹 문이 열린 동안만(legacy 는 판 9 프로필 세 줄 그대로).
        assertEquals("사진과 별명은 메시지·순위에서 다른 사람에게 보여요. 사진이 없으면 착용 캐릭터가 대신 보여요.", MeText.avatarRoleNoteText(false))
        assertEquals("내 화면에는 캐릭터가 나와요", MeText.characterRoleTitleText(false))
        assertEquals("지금·나 탭, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.", MeText.characterRoleNoteText(false))
        assertEquals("순위판·팀 현황의 이름은 그대로 남아요.", BlockReportText.blockConfirmScopeNoteText(false))
        assertEquals("팀 코드 (선택)", SignUpText.inviteCodeLabel(false))
        assertEquals("팀원", NowTeamRosterRules.displayName("  "))
    }

    @Test
    fun legacyHasNoGroupWordAndGroupHasNoTeamWord(): Unit {
        for ((legacy, group) in pairs()) {
            assertFalse("그룹" in legacy, "legacy 에 '그룹' 낱말: $legacy")
            assertFalse("팀" in group, "group 에 '팀' 낱말: $group")
            assertTrue("그룹" in group || "초대 코드" in group, "group 은 그룹 낱말: $group")
        }
        // 문이 닫힌 동안에만 서는 줄 — '그룹' 낱말 없이.
        assertFalse("그룹" in NowText.inviteLinkSoon)
    }

    @Test
    fun groupWordsMatchMacAndPhone(): Unit {
        assertEquals("그룹 리그", RankingsText.segmentTitle(RankingsBoard.league, group = true))
        assertEquals("그룹별 이번 주", RankingsText.leagueTitle(thisWeek, thursday, group = true))
        assertEquals("내 그룹", RankingsText.myChip(true), "맥 myChipText · 아이폰 GroupsText.myGroupChip")
        assertEquals("그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요.", MeText.displayNameHelpText(true), "맥 DisplayNameSettingsCopy")
        assertEquals("이 그룹 전체 보기", NowText.rosterSeeAllInHeader(true))
        assertEquals("그룹원", NowTeamRosterRules.displayName("", group = true))
        assertEquals("초대 코드 (선택)", SignUpText.inviteCodeLabel(true))
    }
}
