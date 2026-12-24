// 원본: Sources/CheckMobileKit/Rankings/RankingsText.swift · Sources/CheckCore/SupabaseWorkModels.swift:248-258(TeamLeaderboardEntry.isPastWeek) ·
//       Sources/CheckCore/SupabaseWorkModels.swift:504-565(TokenBoardEntry.toolUsageLabel · detailTooltip) ·
//       Sources/CheckMobileKit/Components/MobileComponentRules.swift:1-33(MobileLoadKnowledge) @ 1b8260d
package com.yehsung.aingcheck.core.stores.rankings

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.rules.format.MenuBarStatusFormatter
import com.yehsung.aingcheck.core.rules.format.TokenNumberFormatter
import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import com.yehsung.aingcheck.core.rules.insights.TeamLeagueWeekNavigator
import com.yehsung.aingcheck.core.rules.insights.TokenBoardMonthNavigator
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePrizePolicy
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry

/** 순위 탭 세그먼트(Swift `AingRoute.RankingsBoard` — 라우트 타입은 앱 셸 몫이라 스토어는 같은 세 값만 든다). */
enum class RankingsBoard(val rawValue: String) {
    league("league"), tokens("tokens"), minigame("minigame");

    companion object {
        fun fromRaw(raw: String): RankingsBoard? = entries.firstOrNull { it.rawValue == raw }
    }
}

/**
 * 행이 **스스로** 과거 주인지 판정한다(Swift `TeamLeaderboardEntry.isPastWeek(now:)`). 서버 `week_start` 를 모르면(옛 서버) 이번 주로 본다 —
 * 틀릴 때 덜 나쁜 쪽이 이번 주다. 경계는 KST 월요일(같은 달력).
 */
fun TeamLeaderboardEntry.isPastWeek(now: SwiftDate): Boolean {
    val key = weekStart ?: return false
    val start = TeamLeagueWeekNavigator.date(key) ?: return false
    return start < TeamWeeklyGoal.koreanWeekStart(now).timeIntervalSince1970
}

/** 토큰 보드 행의 글자(와이어 `TokenBoardEntry` 는 숫자만 든다 — 글자는 숫자 표기 규칙(W1-c)을 쓰는 이 층에서 만든다). */
object TokenBoardText {
    /**
     * 이름 밑 캡션 한 줄: "누가 어떤 AI 를 얼마나 썼는지". 0 이 아닌 쪽만 ` · ` 로 잇는다 — 둘 다 0 이면 **null**(줄 자체를 그리지 않는다).
     * Codex 는 `codexEffective`(서버가 계정 우선 규칙으로 계산한 값)를 쓴다 — 굵은 총합(`total`)이 서버에서 같은 규칙으로 계산되므로.
     */
    // INV-SupabaseWorkModels-bf12f84b 이식: 안티그래비티는 이 줄에 넣지 않는다(v0.3.12) — ① 폭(캡션 자리 121pt 에 세 이름이 안 든다)
    //   ② 계약(순위판 RPC 에 안티그래비티 내역 칸이 없다 — 잔차로만 안다). 그래서 "캡션 합 == 굵은 총합"은 안티그래비티가 0 일 때만 성립하고,
    //   그 차이를 설명하는 자리는 폭 제한이 없는 [detailTooltip] 하나다(세 값 합 == 총합). 시험 RankingsTokenCaptionTest.
    fun toolUsageLabel(entry: TokenBoardEntry): String? {
        val parts = ArrayList<String>(2)
        if (entry.claudeTotal > 0) parts += "Claude ${TokenNumberFormatter.compactKorean(entry.claudeTotal)}"
        if (entry.codexEffective > 0) parts += "Codex ${TokenNumberFormatter.compactKorean(entry.codexEffective)}"
        return if (parts.isEmpty()) null else parts.joinToString(" · ")
    }

    /**
     * 〔판 20 · 대표 12-22 "숫자 전부 표시"〕 폰 순위 줄의 도구 글 — (이름, 전체 숫자) 도구마다 한 줄. 넣는 도구와 순서는 [toolUsageLabel] 과 같다
     * (안티그래비티는 여전히 [detailTooltip] 만). 둘 다 0 이면 빈 목록.
     */
    fun toolUsageLines(entry: TokenBoardEntry): List<Pair<String, String>> {
        val lines = ArrayList<Pair<String, String>>(2)
        if (entry.claudeTotal > 0) lines += "Claude" to TokenNumberFormatter.grouped(entry.claudeTotal)
        if (entry.codexEffective > 0) lines += "Codex" to TokenNumberFormatter.grouped(entry.codexEffective)
        return lines
    }

    /** 툴팁(길게 누르기 · 보이스오버 자세히): 정확한 값. 0 인 종류는 줄을 만들지 않는다. 안티그래비티는 잔차로 여기만 선다. */
    fun detailTooltip(entry: TokenBoardEntry): String {
        val parts = ArrayList<String>(3)
        if (entry.claudeTotal > 0) parts += "Claude ${TokenNumberFormatter.grouped(entry.claudeTotal)}"
        if (entry.codexEffective > 0) parts += "Codex ${TokenNumberFormatter.grouped(entry.codexEffective)}"
        if (entry.antigravityEffective > 0) parts += "안티그래비티 ${TokenNumberFormatter.grouped(entry.antigravityEffective)}"
        return parts.joinToString(" · ")
    }
}

/** 조회 결과를 화면에 **사실로 말해도 되는가**(Swift `MobileLoadKnowledge` — 탭 공통). */
object MobileLoadKnowledge {
    enum class Placeholder { rows, empty, failed, loading }

    /** 개수(0 포함)를 안다. */
    fun knowsCount(hasRows: Boolean, hasLoaded: Boolean, lastFailed: Boolean): Boolean = hasRows || (hasLoaded && !lastFailed)

    fun placeholder(hasRows: Boolean, hasLoaded: Boolean, lastFailed: Boolean): Placeholder = when {
        hasRows -> Placeholder.rows
        knowsCount(hasRows, hasLoaded, lastFailed) -> Placeholder.empty
        lastFailed -> Placeholder.failed
        else -> Placeholder.loading
    }
}

/** 순위 탭 문구와 순수 서식. 맥과 뜻이 같은 문장은 **맥 문장 그대로** 옮겼다. */
object RankingsText {
    /** 〔판 10 · WP-19〕 [group] = 그룹 화면 문이 열렸다(`ServerGateState.groupWording` — DV-09). 닫힌 동안은 판 9 '팀 리그' 그대로. */
    fun segmentTitle(board: RankingsBoard, group: Boolean = false): String = when (board) {
        RankingsBoard.league -> if (group) "그룹 리그" else "팀 리그"
        RankingsBoard.tokens -> "AI 토큰"
        RankingsBoard.minigame -> "미니게임"
    }

    /** 큰 제목 아래 한 줄: 판마다 기간과 마감을 말한다. 미니게임은 보는 표를 따른다 — [역대] 표는 오늘 판이 아니고 자정에 마감하지도 않는다. */
    fun boardSubtitle(board: RankingsBoard, miniGameScope: MiniGameBoardScope = MiniGameBoardScope.today): String = when (board) {
        RankingsBoard.league -> "이번 주 · 월요일 0시에 새로 시작해요"
        RankingsBoard.tokens -> "이번 달 · 1일에 새로 시작해요"
        RankingsBoard.minigame -> if (miniGameScope == MiniGameBoardScope.allTime) "역대 · 마감 없이 이어져요" else "오늘 · 자정에 마감해요"
    }

    const val loading = "불러오는 중…"
    const val retry = MobileLoadText.retry

    // ---------------------------------------------------------------- 팀 리그 · 그룹 리그
    // 〔판 10 · WP-19〕 글자 규칙(대표 DV-09 — 가정 A-15 를 버림): 그룹 화면 문이 닫힌 동안(legacy)은 판 9 글자('팀') 한 글자도 안 바뀌고,
    // 열리면([group] = `ServerGateState.groupWording`) '그룹' 낱말. 맥(`groupWording`) · 아이폰 1.0.20 과 같다. 내 줄 칩은 '우리 팀' ↔ '내 그룹'.

    fun leagueTitle(weekKey: String, now: SwiftDate, group: Boolean = false): String =
        "${if (group) "그룹" else "팀"}별 ${TeamLeagueWeekNavigator.displayTitle(weekKey, now.timeIntervalSince1970)}"
    fun leagueWeekName(weekKey: String, now: SwiftDate): String = TeamLeagueWeekNavigator.displayTitle(weekKey, now.timeIntervalSince1970)
    const val leagueCaption = "1인당 평균 근무시간 순이에요"
    const val leagueFilteredOut = "아직 이번 주 근무한 팀이 없어요"
    const val leagueFilteredOutGroup = "아직 이번 주 근무한 그룹이 없어요"
    const val leagueFailed = "리그를 불러오지 못했어요"
    const val myTeamChip = "우리 팀"

    /** 〔WP-19〕 group 의 내 줄 칩(맥 `myChipText` · 아이폰 `GroupsText.myGroupChip` 과 같은 글자 — 여러 그룹이면 내 그룹 줄마다). */
    const val myGroupChip = "내 그룹"
    fun myChip(group: Boolean): String = if (group) myGroupChip else myTeamChip

    /** 〔판 10〕 비공개인 내 그룹 줄 칩(바깥에는 안 보이고 우리끼리만 본다 — B안 '비공개 내 그룹은 우리만 봐요'). */
    const val privateOursChip = "우리만 봐요"

    /** 〔판 10〕 리그 머리 한 줄(group — 계약 §3-3 '여러 그룹 근무는 그룹마다' 안내는 화면 몫). */
    const val leagueMultiGroupNote = "여러 그룹에 든 사람의 근무는 그룹마다 잡혀요"

    fun leagueAverage(entry: TeamLeaderboardEntry): String = "평균 ${MenuBarStatusFormatter.hoursMinutes(entry.averageSeconds)}"

    /**
     * "각자 목표 40시간 · 총 51시간 12분 · 4명 · 2명 근무중". 과거 주는 마지막 조각이 참여 인원으로 갈린다('근무중' 조각이 사라진다).
     * 〔판 10〕 group 모드 `team_league` 줄은 참여 인원 칸이 없다 — 과거 주도 그 주 보이기 켠 사람 수(`N명`)로 말한다('참여 인원 모름'을 만들지 않는다).
     * legacy 봉투는 옛 참여 인원을 함께 싣는다 — 그때는 판 9 글 그대로.
     */
    fun leagueCaption(entry: TeamLeaderboardEntry, now: SwiftDate): String {
        val total = MenuBarStatusFormatter.hoursMinutes(entry.totalSeconds)
        if (!entry.isPastWeek(now)) {
            return "각자 목표 ${entry.weeklyGoalHours}시간 · 총 $total · ${entry.memberCount}명 · ${entry.workingCount}명 근무중"
        }
        return "각자 목표 ${entry.weeklyGoalHours}시간 · 총 $total · ${leaguePastMembers(entry)}"
    }

    /** 과거 주 인원 조각: 참여 인원을 모르는 봉투 줄(group)은 `N명`, 그 밖(옛 길 · legacy 봉투)은 참여 인원 글. */
    private fun leaguePastMembers(entry: TeamLeaderboardEntry): String =
        if (entry.isLeagueEnvelopeRow && entry.participantCount == null) leagueMembers(entry) else leagueParticipation(entry)

    /**
     * 〔판 10 · WP-10 검토〕 리그 줄에 그릴 그룹 이름. 가렸는지는 서버 깃발 `name_hidden` 이 정한다([TeamLeaderboardEntry.showsHiddenName] — 깃발이 없을
     * 때만 빈 이름으로 가른다). 가린 바깥 그룹은 '이름을 가린 그룹'(서버가 이름을 실어 보냈어도 그리지 않는다).
     */
    fun leagueName(entry: TeamLeaderboardEntry): String = if (entry.showsHiddenName) GroupListText.hiddenName else entry.name

    /** "5명 중 4명 참여" · participantCount 가 없으면 "5명 중 참여 인원 모름"(workingCount 로 대신하지 않는다). */
    fun leagueParticipation(entry: TeamLeaderboardEntry): String =
        entry.participantCount?.let { "${entry.memberCount}명 중 ${it}명 참여" } ?: "${entry.memberCount}명 중 참여 인원 모름"

    const val leagueAverageHint = "1인당 평균"

    fun leagueValue(entry: TeamLeaderboardEntry): String =
        if (entry.averageSeconds > 0) MenuBarStatusFormatter.hoursMinutes(entry.averageSeconds) else noValue

    fun leaguePercentText(entry: TeamLeaderboardEntry): String = if (entry.averageSeconds > 0) "${leaguePercent(entry)}%" else noValue

    fun leagueMembers(entry: TeamLeaderboardEntry): String = "${entry.memberCount}명"

    fun leagueWorking(entry: TeamLeaderboardEntry): String {
        if (entry.workingCount > 0) return "${entry.workingCount}명 근무 중"
        return if (entry.totalSeconds > 0) "근무 중 없음" else "이번 주 기록 없음"
    }

    fun leagueGoal(entry: TeamLeaderboardEntry): String = "목표 ${entry.weeklyGoalHours}시간"

    /** 부제 한 줄. 과거 주는 '근무 중' 조각을 **아예 뺀다**(값이 0 인지 따지지 않고 주 판정으로 끊는다). `team_league` 줄은 참여 인원 대신 인원. */
    fun leagueSubtitle(entry: TeamLeaderboardEntry, now: SwiftDate): String {
        if (!entry.isPastWeek(now)) return listOf(leagueMembers(entry), leagueWorking(entry), leagueGoal(entry)).joinToString(" · ")
        return listOf(leaguePastMembers(entry), leagueGoal(entry)).joinToString(" · ")
    }

    enum class LeagueBarKind { done, gauge, accent }

    fun leagueBarKind(entry: TeamLeaderboardEntry, isMyTeam: Boolean): LeagueBarKind = when {
        entry.goal.isComplete -> LeagueBarKind.done
        isMyTeam -> LeagueBarKind.gauge
        else -> LeagueBarKind.accent
    }

    const val noValue = "—"

    /** 게이지 퍼센트(0~100 클램프된 진행률을 반올림 — Swift `rounded()` 는 0 에서 먼 쪽). */
    fun leaguePercent(entry: TeamLeaderboardEntry): Int = roundedHalfAwayFromZero(entry.goal.progress * 100).toInt()

    /** 빈 목록 문구(맥 `LeaderboardEmptyMessage.text` 와 같은 갈림 + 폰의 진행중·실패 구분). */
    fun leagueEmpty(hasLoaded: Boolean, isLoading: Boolean, hasFailed: Boolean, unfilteredCount: Int, isPastWeek: Boolean = false, group: Boolean = false): String {
        if (!isPastWeek) {
            val filteredOut = if (group) leagueFilteredOutGroup else leagueFilteredOut
            if (unfilteredCount > 0) return filteredOut
            if (hasFailed) return leagueFailed
            if (!hasLoaded || isLoading) return loading
            return filteredOut
        }
        if (isLoading) return loading
        if (hasFailed) return leaguePastFailed
        if (!hasLoaded) return loading
        return if (group) leaguePastFilteredOutGroup else leaguePastFilteredOut
    }

    const val leaguePastFilteredOut = "그 주엔 근무한 팀이 없었어요"
    const val leaguePastFilteredOutGroup = "그 주엔 근무한 그룹이 없었어요"
    const val leaguePastFailed = "순위를 불러오지 못했어요"
    fun leagueFailedText(isPastWeek: Boolean): String = if (isPastWeek) leaguePastFailed else leagueFailed
    const val leagueWeekBasis = "인원은 그 주 기준이에요"
    const val leagueMyTeamMissing = "그 주엔 아직 우리 팀이 없었어요"
    const val leagueMyGroupMissing = "그 주엔 아직 내 그룹이 없었어요"

    fun leagueWeekNote(isPastWeek: Boolean, myTeamMissing: Boolean, group: Boolean = false): String? {
        if (!isPastWeek) return null
        return if (myTeamMissing) (if (group) leagueMyGroupMissing else leagueMyTeamMissing) else leagueWeekBasis
    }

    // ---------------------------------------------------------------- 〔판 10 · WP-10〕 범위 · 사람별 · 전체 순위 켜기

    /** 범위 고르기 두 칸(B안 순위 탭 맨 위). */
    const val scopeAll = "전체"
    const val scopeGroup = "내 그룹"

    /** 토큰 · 미니게임 [내 그룹] 칸의 첫 칩(내 모든 그룹 — `p_team_id` 없음, 가정 A-11). */
    const val allGroupsChip = "모든 그룹"

    fun scopeTitle(scope: RankingsScope): String = when (scope) {
        RankingsScope.all -> scopeAll
        RankingsScope.group -> scopeGroup
    }

    /** 사람별 순위 머리 한 줄(근태 관리 아님 · 보이기를 끄면 순위에서도 빠짐 — PR-05). */
    const val peopleNote = "근태 관리용이 아니에요 · 이 그룹에 근무를 안 보이게 하면 순위에도 안 올라요"

    /** 사람별 순위 제목(그룹 이름 · 주). */
    fun peopleTitle(groupName: String?, weekKey: String, now: SwiftDate): String {
        val week = TeamLeagueWeekNavigator.displayTitle(weekKey, now.timeIntervalSince1970)
        val name = groupName?.takeIf { it.isNotEmpty() } ?: scopeGroup
        return "$name · $week"
    }

    /** `rows:[]` 이고 내가 그 그룹에 들어오기 전 주(계약 §3-3 — 들어온 주보다 앞선 주는 빈 줄). */
    const val peopleBeforeJoin = "들어오기 전 주는 볼 수 없어요"

    /** `rows:[]` 그 밖(그 주에 보이는 근무가 없음). */
    const val peopleEmpty = "아직 기록이 없어요"
    const val peopleFailed = "순위를 불러오지 못했어요"

    /** not_member(나가게 됐거나 내보내짐) — 소속을 다시 읽는다. */
    const val peopleNotMember = "이 그룹 순위를 볼 수 없어요"

    /** 그룹이 없는 사람이 [내 그룹] 을 골랐다. */
    const val peopleNoGroup = "그룹에 들면 같이 일하는 사람 순위가 여기 보여요"

    /** 사람별 빈 자리 문구(실패 → 불러오는 중 → 들어오기 전 / 기록 없음). */
    fun peopleEmptyText(hasLoaded: Boolean, isLoading: Boolean, hasFailed: Boolean, notMember: Boolean, beforeJoin: Boolean): String {
        if (notMember) return peopleNotMember
        if (hasFailed && !isLoading) return peopleFailed
        if (!hasLoaded || isLoading) return loading
        return if (beforeJoin) peopleBeforeJoin else peopleEmpty
    }

    /** [status] = 폰 사람 줄 상태 글('근무 중 · 1시간 20분째' — 읽을 때는 쉼표). */
    fun peopleRowAccessibility(rank: Int, name: String, seconds: Long, isMe: Boolean, status: String? = null): String {
        val parts = arrayListOf("${rank}위", name)
        if (isMe) parts += meChip
        if (!status.isNullOrEmpty()) parts += status.replace(" · ", ", ")
        parts += peopleValue(seconds)
        return parts.joinToString(", ")
    }

    fun peopleValue(seconds: Long): String = if (seconds > 0) MenuBarStatusFormatter.hoursMinutes(seconds) else noValue

    /** '전체 순위 공개'를 안 켠 사람이 [전체] 를 골랐다(§13-6 H — 서버는 빈 배열, 안내는 내 스위치로). */
    const val optInTitle = "전체 순위는 켠 사람끼리 봐요"
    const val optInBody = "전체 순위 공개를 켜면 켠 사람끼리 볼 수 있어요"
    const val optInButton = "켜기"
    const val optInSaving = "켜는 중…"
    /** 〔폰 · 아이폰 GroupsText.optInBody 와 같은 글〕 켜면 다른 그룹 사람에게 무엇이 보이는지(고르기 전에 읽어야 하는 말). Windows 는 [optInBody] 그대로. */
    const val optInBodyPhone = "'전체 순위 공개'를 켜면 다른 그룹 사람과 함께 순위에 나와요. 다른 그룹 사람에게는 별명·캐릭터만 보여요."
    /** 〔폰〕 카드 맨 아래 설정 안내(아이폰 GroupsText.optInSettingsHint 와 같은 글). */
    const val optInSettingsHint = "나 → 설정 → 순위 공개에서도 바꿀 수 있어요"

    /** 순위 공개 스위치 저장 실패(낙관 반영을 되돌린 뒤). */
    const val switchSaveFailed = "순위 공개 설정을 저장하지 못했어요 — 잠시 뒤 다시 시도해 주세요"

    /** 미니게임 상금 줄 아래(group — 대표 결정 ⚑1: 상금은 '전체 순위 공개'를 켠 사람끼리). */
    const val prizeAmongGlobal = "상금은 전체 순위를 켠 사람끼리 겨뤄요"

    /**
     * 어제 1등 머리 — group 모드에서는 보고 있는 범위를 함께 말한다. 서버(G05 `minigame_yesterday_winner`)는 [전체] 면 상금 1등(전체 순위를 켠
     * 사람끼리, ⚑1), [내 그룹] 이면 그 범위에서 보이는 1등을 준다(상금을 받았는지는 `awarded`) — 내 그룹 1등을 '전체 순위를 켠 사람끼리'의 1등이라고
     * 말하지 않는다. legacy 는 판 9 그대로.
     */
    fun yesterdayChampionTitle(groupMode: Boolean, scope: RankingsScope = RankingsScope.all): String = when {
        !groupMode -> yesterdayChampion
        scope == RankingsScope.all -> "$yesterdayChampion · 전체 순위를 켠 사람끼리"
        else -> "$yesterdayChampion · $scopeGroup"
    }

    const val previousWeek = "이전 주"
    const val nextWeek = "다음 주"
    const val noEarlierWeek = "6주 전까지만 볼 수 있어요"
    const val noLaterWeek = "이번 주가 가장 최근이에요"
    const val noLaterMonth = "이번 달이 가장 최근이에요"

    // ---------------------------------------------------------------- AI 토큰

    fun tokenTitle(month: String, now: SwiftDate): String = "${TokenBoardMonthNavigator.displayTitle(month, now.timeIntervalSince1970)} AI 토큰 소모량"

    const val tokenNoUploads = "아직 이번 달 소모량을 올린 사용자가 없어요"
    const val tokenNoPastRecords = "이 달에는 기록이 없어요"
    const val tokenFailed = "순위를 불러오지 못했어요"
    const val meChip = "나"
    const val privateChip = "비공개"
    const val previousMonth = "이전 달"
    const val nextMonth = "다음 달"

    fun tokenEmpty(hasLoaded: Boolean, isLoading: Boolean, hasFailed: Boolean, isCurrentMonth: Boolean): String {
        if (!hasLoaded) return if (hasFailed && !isLoading) tokenFailed else loading
        return if (isCurrentMonth) tokenNoUploads else tokenNoPastRecords
    }

    fun tokenTotal(entry: TokenBoardEntry): String = "${TokenNumberFormatter.grouped(entry.total)} 토큰"

    /** 행 오른쪽 끝 큰 숫자 — **억/만 한 단위 체계**(이름 밑 도구 줄과 같은 축약). */
    fun tokenTotalCompact(entry: TokenBoardEntry): String = TokenNumberFormatter.compactKorean(entry.total)

    fun tokenTodayCompact(entry: TokenBoardEntry, todayKey: String): String =
        "오늘 +${TokenNumberFormatter.compactKorean(entry.todayDelta(todayKey))}"

    /** 〔판 20〕 폰 순위 줄 오른쪽 큰 숫자 — 줄이지 않은 전체 숫자(단위 글 없음). */
    fun tokenTotalNumber(entry: TokenBoardEntry): String = TokenNumberFormatter.grouped(entry.total)

    /** 〔판 20〕 폰 순위 줄의 '오늘' 줄 — 이름과 전체 숫자("+180,000,000"). */
    const val tokenTodayTitle = "오늘"
    fun tokenTodayNumber(entry: TokenBoardEntry, todayKey: String): String = "+${TokenNumberFormatter.grouped(entry.todayDelta(todayKey))}"

    /** 비교 막대 길이(1등 = 1). 1등이 0 이면 전부 0. */
    fun tokenBarFraction(total: Long, top: Long): Double {
        if (top <= 0) return 0.0
        return minOf(1.0, maxOf(0.0, total.toDouble() / top.toDouble()))
    }

    fun tokenToday(entry: TokenBoardEntry, todayKey: String): String = "오늘 +${TokenNumberFormatter.grouped(entry.todayDelta(todayKey))} 토큰"

    // ---------------------------------------------------------------- 미니게임

    const val miniGameRankTitle = "오늘 순위"

    // ---------------------------------------------------------------- 〔새 디자인 3단계 · 인계 stage3-4-1211 §1〕 폰 순위 탭(두 폰 같은 글)

    /** 판 고르기 세 칸. 근무 판 이름은 '근무' 하나(옛 '팀 리그' · '그룹 리그' 대신). */
    fun boardTitle(board: RankingsBoard): String = when (board) {
        RankingsBoard.league -> "근무"
        RankingsBoard.tokens -> "AI 토큰"
        RankingsBoard.minigame -> "미니게임"
    }

    /** 기간 줄(판 위 13/500): 근무 전체 '이번 주 · 1인당 평균'. 지난 주는 '11월 30일 주 · 1인당 평균'. */
    fun leaguePeriod(weekKey: String, now: SwiftDate): String = "${leagueWeekName(weekKey, now)} · $leagueAverageHint"

    /** 그룹을 고른 근무 판: '이번 주 · 6명'(그룹 인원 — 모르면 주만). */
    fun peoplePeriod(weekKey: String, now: SwiftDate, members: Long?): String {
        val week = leagueWeekName(weekKey, now)
        return if (members != null && members > 0) "$week · ${members}명" else week
    }

    /** AI 토큰: '12월 · 이번 달' · 지난달은 '11월'. */
    fun tokenPeriod(month: String, now: SwiftDate, isCurrent: Boolean): String {
        val name = TokenBoardMonthNavigator.displayTitle(month, now.timeIntervalSince1970)
        if (name.isBlank()) return "이번 달"
        return if (isCurrent) "$name · 이번 달" else name
    }

    /** 〔B11d〕 머리 오른쪽 범위 알약의 읽는 이름 · 누르기 설명('순위 범위, 전체'). */
    const val scopeMenuLabel = "순위 범위"
    const val scopeMenuHint = "범위 바꾸기"

    /** 미니게임 맨 아래 한 줄의 앞(상금 글의 짧은 꼴 — 루비 그림 · 금액은 화면이 잇는다). */
    const val prizeShortLead = "자정에 1·2·3등"

    /** 금액 '20·10·5'. */
    val prizeAmounts: String get() = rubyPrizes.joinToString("·")

    /** 참여 인원 꼬리('6명 참여') — 인원을 모르면 null. */
    fun prizePlayers(knowsPlayerCount: Boolean, players: Int): String? = if (knowsPlayerCount) "${players}명 참여" else null
    const val miniGameEmpty = "아직 기록이 없어요 — 첫 기록의 주인공이 되세요"
    const val miniGameFailed = "순위를 불러오지 못했어요"
    const val yesterdayChampion = "어제 1등"

    /** 자정 상품(루비). 값은 [MiniGamePrizePolicy] 한 곳(게임 탭과 같은 값 · 서버 `ruby_prize_amounts()` 와 짝). */
    val rubyPrizes: List<Int> = MiniGamePrizePolicy.rubyPrizes

    /** 자정 상품 정족수. 값은 [MiniGamePrizePolicy] 한 곳(서버 `minigame_prize_quorum()` 과 짝). */
    const val prizeQuorum = MiniGamePrizePolicy.quorum
    val prizeCaption: String get() = "자정에 1·2·3등에게 루비 ${rubyPrizes[0]}·${rubyPrizes[1]}·${rubyPrizes[2]}"
    val awardedChip: String get() = "루비 +${rubyPrizes[0]} 받음"

    fun quorumCaption(players: Int): String {
        if (players >= prizeQuorum) return "오늘 ${players}명 참여 · 지급 조건 충족"
        if (players == 0) return "오늘은 아직 아무도 안 했어요 · ${prizeQuorum}명부터 지급"
        return "오늘 ${players}명 참여 · ${prizeQuorum}명부터 지급"
    }

    /** "953점" — 자리수 구분 없이(만점 "1,000점" 방지). 언덕 드라이브만 거리 "1,985 m"(`MiniGameKind.scoreText` 한 벌). */
    fun score(value: Long, kind: MiniGameKind): String = kind.scoreText(value)

    fun miniGameEmptyText(hasLoaded: Boolean, hasFailed: Boolean): String {
        if (hasFailed && !hasLoaded) return miniGameFailed
        if (!hasLoaded) return loading
        return miniGameEmpty
    }

    fun miniGameRowAccessibility(rank: Int, entry: MiniGameBoardEntry, isMe: Boolean, kind: MiniGameKind, dayCaption: String? = null): String {
        val parts = arrayListOf("${rank}위", entry.name)
        entry.center?.let { parts += "${it}센터" }
        parts += score(entry.bestScore, kind)
        dayCaption?.let { parts += "$it 기록" }
        if (isMe) parts += meChip
        return parts.joinToString(", ")
    }

    fun tokenRowAccessibility(rank: Int, entry: TokenBoardEntry, isMe: Boolean, isPrivate: Boolean, todayKey: String?): String {
        val parts = arrayListOf("${rank}위", entry.name)
        if (isMe) parts += meChip
        if (isPrivate) parts += privateChip
        parts += tokenTotal(entry)
        TokenBoardText.toolUsageLines(entry).forEach { (tool, number) -> parts += "$tool $number 토큰" }
        if (todayKey != null) parts += tokenToday(entry, todayKey)
        return parts.joinToString(", ")
    }

    /** 행 보이스오버 한 줄. **주 이름은 넣지 않는다**(보조 줄이 한 번만 한다). */
    fun leagueRowAccessibility(
        rank: Int,
        entry: TeamLeaderboardEntry,
        isMyTeam: Boolean,
        now: SwiftDate,
        privateOurs: Boolean = false,
        group: Boolean = false,
    ): String {
        val parts = arrayListOf("${rank}위", leagueName(entry))
        if (isMyTeam) parts += myChip(group)
        if (privateOurs) parts += privateOursChip
        parts += leagueAverage(entry)
        parts += "목표 대비 ${leaguePercent(entry)}%"
        parts += leagueCaption(entry, now)
        return parts.joinToString(", ")
    }
}

/**
 * 〔판 10 · WP-10〕 순위 범위(B안 순위 탭 맨 위 [전체 | 내 그룹]). 판마다 따로 기억한다 — 리그는 [all](= 그룹 리그) · 토큰 · 미니게임은 [group]
 * (= 내 모든 그룹, 가정 A-11)이 처음 값이다. legacy 에서는 보이지 않고 쓰이지도 않는다(판 9 본문).
 *  · 리그: [all] = 그룹 리그(`team_league`) · [group] = 고른 그룹 사람별(`team_person_ranking`).
 *  · 토큰 · 미니게임: [all] = `p_scope:'global'`(내가 켜야 보인다) · [group] = `p_scope:'group'`(+ 고른 그룹이면 `p_team_id`).
 */
@Suppress("EnumEntryName")
enum class RankingsScope(val rawValue: String) {
    all("all"), group("group");

    companion object {
        fun fromRaw(raw: String?): RankingsScope? = entries.firstOrNull { it.rawValue == raw }
    }
}
