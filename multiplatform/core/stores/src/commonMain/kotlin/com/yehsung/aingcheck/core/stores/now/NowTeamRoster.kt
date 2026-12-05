// 원본: Sources/CheckMobileKit/Now/NowTeamRoster.swift:1 @ 23b91326 (NowTeamRosterRow · NowTeamRoster · NowTeamRosterRules)
//
// 우리 팀 전체 명단(지금 탭 [전체 보기] → push). 값 · 순수 계산만 둔다(문구는 [NowText] · 화면은 androidApp `TeamRosterScreen`).
// 정본은 iOS 다 — 양쪽 폰이 같아야 한다. iOS 는 맥 `TeamPanel` 을 견본으로 했다: 쉬는 사람까지 전원 · 근무 중 먼저 · 그 안은 이름순 · 사람마다 주간 누적과 목표 막대.
// 다만 시간은 맥 공식이 아니라 [NowTimeMath] 로 센다 — 이 화면의 내 줄이 지금 탭 내 카드와 다른 숫자를 말하면 안 된다(끊김 판정 시각도 [NowStore.presenceJudgedAt]).
//
// 서버 요청을 더하지 않는다: 재료는 지금 탭이 이미 받아 둔 `teamMembers` · `directory` 다.
//
// 〔판 10 · WP-06〕 그룹 현황 줄(`team_status_board`): 센터 · 상태메시지는 서버가 실은 값만(사람 목록으로 메우지 않는다 — RG-01). 이 그룹에 근무를
//   보이지 않는 사람(보이기 끔 · 차단 사이 · 정지 — `work.visible=false`)은 **이름 · 캐릭터만**: 시간 · 목표 막대 · 근무/쉬는 중 글자가 없다(A-13).
// 〔판 10 · WP-22〕 정지된 다른 그룹원(board `suspended` — 계약 §13-7 11-26)도 근무 칸이 없고, 이름 옆에 '이용 정지' 꼬리표가 붙는다([NowTeamRosterRow.suspended]).
//   정지된 내 줄은 그대로(내 카드 · 근무). 판정은 어댑터([NowBoardAdapter.isSuspendedOther])가 한 번 — 이 파일은 받은 값을 옮긴다.
//
// ★ 차단: **명단에서 빼지 않는다.** 차단 확인 시트가 "순위판·팀 현황의 이름은 그대로 남아요"라고 약속했고 맥 팀 카드도 빼지 않는다.
//   대신 ① 그 사람이 쓴 문장(상태메시지)은 보이지 않는다 — 서버가 서로 차단한 사람을 사람 목록에서 빼므로 보통은 재료부터 없고, 방금 차단해 옛 목록을 쥔 창만
//   `hiddenPeerIDs` 가 막는다. ② 이 화면에는 말 거는 단추가 없다 — 〔프로필 12-05〕 줄은 프로필 시트만 열고, 대화는 프로필의 [메시지 보내기]를
//   거쳐서만 열린다(내가 차단한 사람은 프로필이 '차단한 사람' 모양으로 거른다 — 메시지 단추 없음).
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.rules.text.StatusMessage
import com.yehsung.aingcheck.core.stores.messages.MobileRelativeTime
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryRow
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.WorkStatus

/** 명단 한 줄의 값(시각 `now` 기준). */
data class NowTeamRosterRow(
    val id: String,
    val name: String,
    val avatarURL: SwiftURL?,
    /** 센터 서버값(표시는 `CenterLabel` 한 곳). */
    val center: String?,
    val isMe: Boolean,
    /** 근무 중인가(`status == working` — 끊긴 사람도 여기다. 맥 정렬과 같은 기준). */
    val isWorking: Boolean,
    val isStale: Boolean,
    /**
     * 근무 중이고 **시작 시각을 알 때만**: 이번 세션 경과(끊겼으면 마지막 신호에서 멈춘 값). 근무 중인데 열린 세션 행이 안 왔으면
     * (다른 팀에 열린 세션 · 부분 응답) null 이다 — 0 으로 두면 몇 시간째 일하는 사람이 "방금 시작했어요"가 된다.
     */
    val elapsedSeconds: Int?,
    /** 끊긴 줄 부제 "마지막 확인 N분 전". */
    val lastSeenAt: SwiftDate?,
    /** 이미 `StatusMessage.display` 를 지난 값(null = 줄을 그리지 않는다). */
    val statusMessage: String?,
    val weekSeconds: Int,
    /** 1인당 목표 진행(0~1). */
    val goalProgress: Double,
    val isGoalMet: Boolean,
    /** 〔판 10〕 이 그룹에 근무가 보이나. false 면 이름 · 캐릭터만 그린다(시간 · 막대 · 상태 글자 없음). 옛 길은 늘 true. */
    val workVisible: Boolean = true,
    /** 〔판 10〕 그룹 현황이 실은 캐릭터(없으면 화면이 기본 얼굴). */
    val character: String? = null,
    /** 〔판 10 · WP-22〕 정지된 다른 그룹원 — 이름 · 캐릭터 · 배지 + '이용 정지' 꼬리표만(근무 칸 없음, [workVisible] 도 false). 내 줄 · 옛 길은 늘 false. */
    val suspended: Boolean = false,
) {
    /** 톡백 한 줄: "민트, 근무 중, 3시간 20분째, 이번 주 9시간 0분". 화면 글자와 같은 사실을 말한다(줄이 자식을 합치므로 이 문장이 전부다). */
    fun spokenSummary(now: SwiftDate): String {
        val parts = mutableListOf(name)
        if (isMe) parts += "나"
        // 〔WP-22〕 정지된 그룹원은 이름 + '이용 정지'(화면 꼬리표와 같은 사실).
        if (suspended) parts += NowText.teamRosterSuspended
        // 근무가 보이지 않는 그룹원은 이름만 말한다(쉬는 중이라고도 말하지 않는다 — 모르는 것을 지어내지 않게).
        if (!workVisible || suspended) return parts.joinToString(", ")
        val elapsed = elapsedSeconds
        when {
            isStale -> parts += NowText.staleLastSeen(lastSeenAt?.let { MobileRelativeTime.text(it, now) })
            isWorking -> {
                parts += NowText.teamRosterWorking
                if (elapsed != null) parts += if (elapsed < 60) NowText.teamRosterJustStarted else "${NowFormat.spokenDuration(elapsed)}째"
            }
            else -> parts += NowText.teamRosterResting
        }
        parts += "${NowText.weekPrefix} ${NowFormat.spokenDuration(weekSeconds)}"
        if (statusMessage != null) parts += "상태메시지 $statusMessage"
        return parts.joinToString(", ")
    }
}

/** 명단 전체(근무 중 · 쉬는 중 두 묶음). */
data class NowTeamRoster(
    val working: List<NowTeamRosterRow>,
    val resting: List<NowTeamRosterRow>,
) {
    val isEmpty: Boolean get() = working.isEmpty() && resting.isEmpty()
    val count: Int get() = working.size + resting.size
}

object NowTeamRosterRules {
    /** 표시 이름. 서버 이름이 비었거나 공백뿐이면 폴백 — 이니셜도 이름도 없는 빈 줄을 그리지 않는다. 〔WP-19〕 [group] 이면 '그룹원'(DV-09). */
    fun displayName(raw: String, group: Boolean = false): String {
        val trimmed = raw.trim()
        return trimmed.ifEmpty { NowText.memberFallbackName(group) }
    }

    /**
     * 맥 `TeamPanel.sortedMembers` 와 같은 순서: 근무 중 먼저, 그 안은 이름순(`localizedStandardCompare`).
     * 같은 이름은 id 로 고정한다 — 새로고침마다 두 줄이 자리를 바꾸지 않게.
     */
    fun compare(lhs: NowTeamRosterRow, rhs: NowTeamRosterRow, collation: Collation): Int = when {
        lhs.isWorking != rhs.isWorking -> if (lhs.isWorking) -1 else 1
        else -> collation.compare(lhs.name, rhs.name).takeIf { it != 0 } ?: lhs.id.compareTo(rhs.id)
    }

    fun build(
        members: List<TeamMemberStatus>,
        directory: List<PokeDirectoryRow>,
        hiddenPeerIDs: Set<String>,
        me: String?,
        goalHours: Int,
        fetchedAt: SwiftDate,
        now: SwiftDate,
        presenceAt: SwiftDate,
        collation: Collation,
        /** 〔WP-19〕 그룹 화면 문이 열렸다(이름 없는 줄의 폴백 낱말). */
        group: Boolean = false,
    ): NowTeamRoster {
        val directoryByID = LinkedHashMap<String, PokeDirectoryRow>()
        for (row in directory) if (row.userId !in directoryByID) directoryByID[row.userId] = row
        val goalSeconds = maxOf(1, goalHours) * 3600
        val rows = members.map { member ->
            val entry = directoryByID[member.id]
            // 〔WP-22〕 정지된 다른 그룹원은 근무 칸이 없다(어댑터가 이미 쉬는 중 · 안 보임으로 둔다 — 여기서도 근무 중으로 세지 않는다).
            val suspended = member.suspended
            val visible = member.workVisible && !suspended
            val isWorking = !suspended && member.status == WorkStatus.working
            val isStale = isWorking && NowTimeMath.isStale(member, presenceAt)
            val week = if (visible) NowTimeMath.weekSeconds(member, fetchedAt, now, presenceAt) else 0
            val board = member.isFromGroupBoard
            NowTeamRosterRow(
                id = member.id,
                name = displayName(member.name, group),
                // board 줄의 사진은 서버가 정한 값만(null = 안 보여 줌 — person__card). 사람 목록으로 메우는 것은 옛 길뿐.
                avatarURL = if (board) member.avatarURL else member.avatarURL ?: SwiftURL.parse(entry?.avatarUrl),
                center = if (board) member.center else entry?.center,
                isMe = me != null && member.id == me,
                isWorking = isWorking,
                isStale = isStale,
                elapsedSeconds = if (isWorking && member.currentSessionStartedAt != null) NowTimeMath.elapsedSeconds(member, now, presenceAt) else null,
                lastSeenAt = if (isStale) member.lastSeenAt ?: member.updatedAt else null,
                statusMessage = if (!visible || member.id in hiddenPeerIDs) null else StatusMessage.display(if (board) member.statusMessage else entry?.statusMessage),
                weekSeconds = week,
                goalProgress = TeamWeeklyGoal(week.toLong(), goalSeconds.toLong()).progress,
                isGoalMet = visible && week >= goalSeconds,
                workVisible = visible,
                character = member.character,
                suspended = suspended,
            )
        }.sortedWith { l, r -> compare(l, r, collation) }
        return NowTeamRoster(working = rows.filter { it.isWorking }, resting = rows.filter { !it.isWorking })
    }
}
