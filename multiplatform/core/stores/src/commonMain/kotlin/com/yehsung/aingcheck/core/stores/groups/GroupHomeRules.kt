// 계약: server-contract.md §3-3 team_status_board(p_team_id) — team.week_seconds_total · members[].work(visible · is_working · working_since · week_seconds · stale) · suspended
// 정본: .claude/mobile-design-1207/spec/SCREENS.md §6 '그룹 화면'(시안 a-group) · 아이폰 `Groups/GroupHomeViews.swift`(평균 · 목표 % · 순위 · 근무 숨긴 내 줄)
//
// 〔새 디자인 2단계 · 그룹 화면〕 그룹 화면의 무대(근무 중 최대 셋) · 이번 주 그룹 평균 · 이번 주 순위. 재료는 그룹원 화면과 같은 `team_status_board` 한 벌
// ([GroupMembersStore]) — 서버 요청을 더 만들지 않는다. 시간 셈은 지금 탭과 같은 길([NowBoardAdapter] → [NowTeamRosterRules] → [NowTimeMath]) —
// 같은 사람의 이번 주 시간이 지금 탭 · 명단 · 그룹 화면에서 다르게 보이지 않게.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.now.NowBoardAdapter
import com.yehsung.aingcheck.core.stores.now.NowFormat
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRow
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRules
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember

/** 순위 한 줄. [rank] 가 null 이면 근무를 숨긴 내 줄(숫자 · 시간 없이 회색 한 줄 — 아이폰 PR-02 ◇). */
data class GroupRankLine(val row: NowTeamRosterRow, val rank: Int?)

/** 상태 줄의 색 갈래(화면이 색을 고른다). */
enum class GroupRankStatusKind { Working, Stale, Resting }

/** 그룹 화면 한 벌(받은 board · 시각 `now` 기준). */
data class GroupHome(
    /** 이번 주 순위: 근무를 보인 사람만(이번 주 시간 많은 순) + 근무를 숨긴 나(맨 뒤, [GroupRankLine.rank] null). */
    val ranking: List<GroupRankLine>,
    /** 이번 주 그룹 평균(보인 사람 수로 나눈 초). 보인 사람이 없으면 null. */
    val averageSeconds: Int?,
    /** 무대에 설 사람: 지금 근무 중(끊김 아님) · 순위 순 · 최대 [GroupHomeRules.STAGE_MAX]. 0명이면 무대 없이 카드만. */
    val stage: List<NowTeamRosterRow>,
)

object GroupHomeRules {
    /** 무대에 서는 최대 인원(시안 a-group — 판 뒤 셋). */
    const val STAGE_MAX = 3

    fun build(
        members: List<GroupBoardMember>,
        serverWeekTotal: Long?,
        me: String?,
        goalHours: Int,
        loadedAt: SwiftDate,
        now: SwiftDate,
        presenceAt: SwiftDate,
        collation: Collation = NaturalKoNameCollation,
    ): GroupHome {
        val statuses = members.map { NowBoardAdapter.member(it, loadedAt, me) }
        val roster = NowTeamRosterRules.build(
            members = statuses, directory = emptyList(), hiddenPeerIDs = emptySet(), me = me, goalHours = goalHours,
            fetchedAt = loadedAt, now = now, presenceAt = presenceAt, collation = collation, group = true,
        )
        val rows = roster.working + roster.resting
        val shown = rows.filter { it.workVisible && !it.suspended }
            .sortedWith { l, r ->
                when {
                    l.weekSeconds != r.weekSeconds -> r.weekSeconds.compareTo(l.weekSeconds)
                    else -> collation.compare(l.name, r.name).takeIf { it != 0 } ?: l.id.compareTo(r.id)
                }
            }
        val ranked = ArrayList<GroupRankLine>(shown.size + 1)
        shown.forEachIndexed { index, row ->
            // 같은 분(화면에 같은 "h:mm")이면 같은 순위 — 앞 줄 순위를 잇는다(1 · 1 · 3).
            val previous = ranked.lastOrNull()
            val rank = if (previous != null && previous.row.weekSeconds / 60 == row.weekSeconds / 60) previous.rank else index + 1
            ranked += GroupRankLine(row, rank)
        }
        rows.firstOrNull { it.isMe && !it.workVisible && !it.suspended }?.let { ranked += GroupRankLine(it, null) }
        return GroupHome(
            ranking = ranked,
            averageSeconds = NowBoardAdapter.averageWeekSeconds(statuses, serverWeekTotal),
            stage = shown.filter { it.isWorking && !it.isStale }.take(STAGE_MAX),
        )
    }

    /** 목표 대비 %(반올림 · 0~999 — 100 을 넘을 수 있다). 목표나 평균을 모르면 null(아이폰 `GroupsRules.goalPercent`). */
    fun goalPercent(averageSeconds: Int?, goalHours: Long?): Int? {
        if (averageSeconds == null || goalHours == null || goalHours <= 0) return null
        return NowFormat.percent(averageSeconds, (goalHours * 3600).toInt())
    }

    /** 순위 줄 아래 상태 글(근무를 보이지 않는 줄은 없음). 근무 중 = "근무 중 · 1시간 20분째"(시작 시각을 모르면 "근무 중"). */
    fun status(row: NowTeamRosterRow): Pair<String, GroupRankStatusKind>? = when {
        !row.workVisible || row.suspended -> null
        row.isStale -> NowText.connectionLost to GroupRankStatusKind.Stale
        row.isWorking -> (row.elapsedSeconds?.let(PersonProfileText::workingLine) ?: NowText.teamRosterWorking) to GroupRankStatusKind.Working
        else -> NowText.teamRosterResting to GroupRankStatusKind.Resting
    }

    /** 줄 오른쪽 값 "26:05"(이번 주 시:분). */
    fun value(row: NowTeamRosterRow): String = NowFormat.hoursMinutes(row.weekSeconds)

    /** 화면 읽기 한 문장: "1위, 다나, 근무 중, 1시간 20분째, 이번 주 26시간 5분". 숨긴 내 줄 = "나, 이 그룹엔 근무를 안 보여요". */
    fun spoken(line: GroupRankLine, now: SwiftDate): String {
        val rank = line.rank ?: return "${GroupHomeText.me}, ${PersonProfileText.myWorkHidden}"
        return "${rank}위, ${line.row.spokenSummary(now)}"
    }
}

/** 그룹 화면 글(아이폰 `GroupsText` 와 같은 말). */
object GroupHomeText {
    const val me = "나"
    const val weekRankingTitle = "이번 주 순위"
    const val groupAverageTitle = "이번 주 그룹 평균"
    const val rankingEmpty = "이번 주 근무를 보인 사람이 아직 없어요"
    const val chat = "대화방"
    const val invite = "초대"
    const val notifyOn = "알림 켬"
    const val notifyOff = "알림 꺼짐"
    const val unknownAverage = "–"

    /** "/ 목표 40시간" · 목표가 없으면 null. */
    fun goalSuffix(hours: Long?): String? = hours?.takeIf { it > 0 }?.let { "/ 목표 ${it}시간" }

    /** 순위 머리 오른쪽 "6명" — 누르면 그룹원 화면. */
    fun membersCount(count: Long?): String = "${count ?: 0}명"

    /** 무대 · 머리 아래 한 줄 "6명 · 공개" (+ 역할은 화면이 강조색으로 덧붙인다). */
    fun infoLine(memberCount: Long?, isPublic: Boolean, adminManaged: Boolean): String =
        "${memberCount ?: 0}명 · ${if (adminManaged) GroupManageText.adminManagedBadge else if (isPublic) GroupListText.publicBadge else GroupListText.privateBadge}"

    /** 알림 단추의 읽는 말(누르면 바뀌는 것까지). */
    fun notifySpoken(muted: Boolean): String = if (muted) "$notifyOff, 누르면 이 그룹 알림을 켜요" else "$notifyOn, 누르면 이 그룹 알림을 꺼요"
}
