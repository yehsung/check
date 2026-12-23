// 원본: Sources/CheckCore/SupabaseWorkModels.swift:1-343·1060-1416(팀·인증·세션 행) · CheckCore/CheckWorkInsights.swift:732-770(TeamLeagueWeekNavigator.clamp) @ 1b8260d
@file:OptIn(kotlin.time.ExperimentalTime::class)

package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.foundation.time.KST
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.DayOfWeek
import kotlinx.datetime.LocalDate
import kotlinx.datetime.atStartOfDayIn
import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.minus
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.time.Instant

// ---------------------------------------------------------------- 팀원 상태(조립 결과 — 전선 타입이 아니다)

/** Swift `MemberPresence` — 진실은 서버 원장(하트비트 last_seen_at), 초침은 클라 파생 표시. */
sealed interface MemberPresence {
    data object ActiveWorking : MemberPresence
    data class StaleWorking(val frozenDurationSeconds: Long) : MemberPresence
    data object OffWork : MemberPresence
}

/** Swift `WorkStatus`(근무중/근무종료). */
enum class WorkStatus { working, offWork }

/** Swift `OpenSessionFact` — 서버 work_sessions 에 실재하는 열린 행 하나(id 는 소문자, 시작시각과 **같은 행**에서 온다). */
data class OpenSessionFact(val id: String, val startedAt: SwiftDate)

/** Swift `StatusDeviceClaim`(work_status_devices 한 행). 모르면 약하다 — openedSession 기본 false. */
data class StatusDeviceClaim(
    val deviceID: String,
    val sessionID: String?,
    val lastSeenAt: SwiftDate?,
    val openedSession: Boolean = false,
)

/**
 * Swift `TeamMemberStatus`.
 *
 * 〔판 10 · WP-06〕 그룹 현황(`team_status_board` — 계약 §3-3 · §13-6 K)에서 온 줄은 [boardFetchedAt] 이 있다(checkcore-group-layer.md §3-4 변환표).
 * 그 줄은 마지막 신호 시각을 싣지 않는다([lastSeenAt] · [updatedAt] = null — SF-03) — 끊김은 서버 판정 [serverStale] 이 정하고, 숫자
 * ([todayDurationSeconds] · [weeklyDurationSeconds])는 응답 `now` 까지 열린 몫을 넣은 서버 값이다. 맨 뒤 칸은 모두 기본값이 있다 — 옛 GET 넷 길 ·
 * 맥 · 윈도우 동결 코드는 그대로 컴파일되고 그대로 판정한다.
 */
data class TeamMemberStatus(
    val id: String,
    val name: String,
    val status: WorkStatus,
    val updatedAt: SwiftDate?,
    val currentSessionStartedAt: SwiftDate?,
    val weeklyDurationSeconds: Long = 0,
    val todayDurationSeconds: Long = 0,
    val avatarURL: SwiftURL? = null,
    val lastSeenAt: SwiftDate? = null,
    val activeSessionID: String? = null,
    val deviceClaims: List<StatusDeviceClaim> = emptyList(),
    val openSession: OpenSessionFact? = null,
    // ---- 〔판 10 · WP-06〕 그룹 현황 줄 칸(옛 길은 기본값) ----
    /** board 응답을 **이 기기가 받은** 시각(null = 옛 GET 넷 길). 숫자에 지역 경과를 더하는 기준이자 끊긴 줄의 멈춘 경과 기준이다. */
    val boardFetchedAt: SwiftDate? = null,
    /** 서버가 정한 끊김(마지막 신호 90초 넘게 없음 — §13-6 K). board 줄만. */
    val serverStale: Boolean? = null,
    /** 이 그룹에 근무가 보이나(`work.visible` — 보이기 끔 · 차단 사이 · 정지면 false, 근무 칸 null). false 면 명단에 이름·캐릭터만(A-13). */
    val workVisible: Boolean = true,
    /** 그룹 역할(owner · deputy · member — 열린 낱말). */
    val role: String? = null,
    val character: String? = null,
    /** board 가 실은 상태메시지(원문 — 표시는 `StatusMessage.display`). 옛 길은 사람 목록에서 찾는다. */
    val statusMessage: String? = null,
    /** 센터 서버값(board 는 소마 그룹 안에서만 싣는다 — RG-01). 옛 길은 사람 목록에서 찾는다. */
    val center: String? = null,
    val focusMode: Boolean? = null,
    /** 운영자 계정(`badge == "operator"` — SF-13). */
    val isOperator: Boolean = false,
    /**
     * 〔판 10 · WP-22〕 이용 정지된 **다른** 그룹원(board `suspended` — 계약 §13-7 11-26). 내 줄은 정지여도 false(내 카드 · 근무 그대로). true 면
     * [workVisible] 도 false 이고 근무 중으로 세지 않는다 — 명단은 이름 · 캐릭터 · 배지 + '이용 정지' 꼬리표만. 옛 길은 늘 false.
     */
    val suspended: Boolean = false,
) {
    /** 그룹 현황(`team_status_board`)에서 온 줄인가. */
    val isFromGroupBoard: Boolean get() = boardFetchedAt != null

    /**
     * seen = lastSeenAt ?? updatedAt. seen 이 없으면 살아 있다고 본다. 90초(하트비트 30초의 3배)를 넘으면 동결.
     * 〔판 10〕 board 줄: 서버 끊김이거나, 받은 지 90초가 넘었는데 [now] 가 그 뒤를 가리키면(뒤 요청이 실패해 화면 시각으로 판정할 때) 끊김 —
     * 멈춘 경과는 받은 시각까지다.
     */
    fun presence(now: SwiftDate): MemberPresence {
        if (status != WorkStatus.working) return MemberPresence.OffWork
        val fetched = boardFetchedAt
        if (fetched != null) {
            val stale = serverStale == true || now.timeIntervalSince(fetched) > STALE_PRESENCE_SECONDS
            if (!stale) return MemberPresence.ActiveWorking
            return MemberPresence.StaleWorking(maxOf(0L, swiftInt(fetched.timeIntervalSince(currentSessionStartedAt ?: fetched))))
        }
        val seen = lastSeenAt ?: updatedAt ?: return MemberPresence.ActiveWorking
        if (!(now.timeIntervalSince(seen) > STALE_PRESENCE_SECONDS)) return MemberPresence.ActiveWorking
        val frozen = maxOf(0L, swiftInt(seen.timeIntervalSince(currentSessionStartedAt ?: seen)))
        return MemberPresence.StaleWorking(frozen)
    }

    fun currentDurationSeconds(now: SwiftDate): Long {
        val started = currentSessionStartedAt
        if (status != WorkStatus.working || started == null) return 0
        val p = presence(now)
        if (p is MemberPresence.StaleWorking) return p.frozenDurationSeconds
        return maxOf(0L, swiftInt(now.timeIntervalSince(started)))
    }

    fun liveWeeklyDurationSeconds(now: SwiftDate): Long = weeklyDurationSeconds + currentWeeklyContributionSeconds(now)

    fun liveTodayDurationSeconds(now: SwiftDate): Long = todayDurationSeconds + currentDurationSeconds(now)

    /** 진행 세션의 이번 주 기여 — 주 시작(KST 월 0시) 이전 구간은 귀속하지 않는다. stale 이면 마지막 신호로 클램프. */
    private fun currentWeeklyContributionSeconds(now: SwiftDate): Long {
        val started = currentSessionStartedAt
        if (status != WorkStatus.working || started == null) return 0
        val clippedStart = maxOf(started, TeamWeeklyGoal.koreanWeekStart(now))
        val end = if (presence(now) is MemberPresence.StaleWorking) lastSeenAt ?: updatedAt ?: started else now
        return maxOf(0L, swiftInt(end.timeIntervalSince(clippedStart)))
    }

    fun hasMetWeeklyGoal(goalSeconds: Long, now: SwiftDate): Boolean =
        goalSeconds > 0 && liveWeeklyDurationSeconds(now) >= goalSeconds

    companion object {
        const val STALE_PRESENCE_SECONDS: Double = 90.0
    }
}

/** Swift `Int(x: Double)` — 0 쪽으로 자른다(Kotlin `toLong()` 과 같다, 유한값 전제). */
fun swiftInt(x: Double): Long = x.toLong()

/** Swift `TeamJoinPreview`(lookup_team_by_code 결과). */
data class TeamJoinPreview(val teamID: String, val name: String, val weeklyGoalHours: Long, val memberCount: Long)

/**
 * Swift `TeamLeaderboardEntry`. `isPastWeek` 는 `TeamLeagueWeekNavigator`(W1-c insights)의 키 파싱을 쓰므로 그쪽에 둔다.
 *
 * 〔판 10 · WP-10〕 맨 뒤 네 칸은 `team_league` 봉투(계약 §3-3 · checkcore §3-4 `LeagueRow` → `TeamLeaderboardEntry`)에서만 온다 — 옛 길
 * (`team_weekly_leaderboard`)이면 모두 null 이고 지금 계산(총합 ÷ 인원 · 평균 정렬 · 내 팀 하나)이 그대로 돈다.
 * [memberCount] 는 봉투에서 `visible_members`(그 주 보이기 켠 사람 수)다. [center] 는 봉투에 없다(센터 칸 없음).
 */
data class TeamLeaderboardEntry(
    val id: String,
    val name: String,
    val weeklyGoalHours: Long,
    val totalSeconds: Long,
    val workingCount: Long,
    val memberCount: Long,
    val center: String? = null,
    val weekStart: String? = null,
    val participantCount: Long? = null,
    /** 서버가 내 그룹이라고 한 줄(여러 줄일 수 있다). null = 옛 길(내 팀 id 로 가른다). */
    val isMine: Boolean? = null,
    /** 서버 순위(정렬 정본). null = 옛 길(평균 정렬). */
    val rank: Long? = null,
    /** 그 주 보이기 켠 사람 수(봉투 원값 — [memberCount] 와 같다). */
    val visibleMembers: Long? = null,
    /** 서버가 센 1인당 평균(초) — 있으면 이것이 정본이다(클라가 총합 ÷ 인원을 다시 재지 않는다). */
    val avgSeconds: Long? = null,
    /** 〔판 10 · WP-10 검토〕 봉투 `name_hidden`(운영자가 이름을 가림). null = 칸 없음(옛 길 · 옛 봉투) — 그때만 빈 이름으로 가른다. */
    val nameHidden: Boolean? = null,
    /** 〔판 13 · 그룹 사진〕 봉투 `photo_path`(없거나 가렸으면 null). 옛 길(`team_weekly_leaderboard`)은 늘 null. */
    val photoPath: String? = null,
) {
    /** 1인당 평균(초). 봉투 줄은 서버 값, 옛 길은 총합 ÷ 인원(인원 0 이면 0). 정렬·게이지·% 의 단일 기준. */
    val averageSeconds: Long get() = avgSeconds ?: if (memberCount > 0) totalSeconds / memberCount else 0

    /** `team_league` 봉투에서 온 줄인가(서버 순위 · 서버 평균 · is_mine). */
    val isLeagueEnvelopeRow: Boolean get() = rank != null || avgSeconds != null || isMine != null

    val goal: TeamWeeklyGoal get() = TeamWeeklyGoal(workedSeconds = averageSeconds, goalSeconds = weeklyGoalHours * 3600)

    /** 내 그룹 줄인가 — 서버 `is_mine` 이 있으면 그것, 없으면(옛 길) 내 그룹 id 모음에 드는가. */
    fun isMine(myTeamIDs: Set<String>): Boolean = isMine ?: (id in myTeamIDs)

    /**
     * 〔판 10 · WP-10 검토〕 '이름을 가린 그룹'으로 그리는가(신고 깃발도 없다). 정본은 서버 깃발 [nameHidden] — 깃발이 있으면 이름 칸이 비었는지는 보지 않는다.
     * 다만 내 그룹 줄(서버 `is_mine` — 깃발은 봉투에서만 오고 봉투 줄은 늘 `is_mine` 을 든다)은 서버가 가린 이름도 그대로 싣는다(그룹원이 알고
     * 그룹장이 바꾸게 — 초안 G04 `case when mine or name_hidden_at is null`)라 이름이 있으면 그 이름을 그린다. 깃발이 없을 때만(옛 길 · 옛 봉투)
     * 빈 이름으로 가른다.
     */
    val showsHiddenName: Boolean
        get() = when (nameHidden) {
            true -> isMine != true || name.isEmpty()
            false -> false
            null -> name.isEmpty()
        }
}

/** 리그 정렬 단일 규약: 평균 내림차순, 동률이면 이름 오름차순(Swift `localizedStandardCompare` — [Collation] 으로 받는다). */
fun List<TeamLeaderboardEntry>.sortedByAverageDescending(collation: Collation): List<TeamLeaderboardEntry> =
    sortedWith { l, r ->
        if (l.averageSeconds != r.averageSeconds) r.averageSeconds.compareTo(l.averageSeconds)
        else collation.compare(l.name, r.name)
    }

/**
 * 〔판 10 · WP-10〕 리그 정렬: **서버 순위가 정본**(작은 순위 먼저 — 순위가 없는 줄은 뒤), 같은 순위 · 순위 없음끼리는 위 평균 규약.
 * 옛 길(순위 전부 null)이면 [sortedByAverageDescending] 과 같다.
 */
fun List<TeamLeaderboardEntry>.sortedForLeague(collation: Collation): List<TeamLeaderboardEntry> =
    sortedWith { l, r ->
        val lr = l.rank
        val rr = r.rank
        when {
            lr != null && rr != null && lr != rr -> lr.compareTo(rr)
            lr != null && rr == null -> -1
            lr == null && rr != null -> 1
            l.averageSeconds != r.averageSeconds -> r.averageSeconds.compareTo(l.averageSeconds)
            else -> collation.compare(l.name, r.name)
        }
    }

/** 총합 0 인 팀은 숨기되 내 팀은 남긴다(정렬은 위 규약). */
fun List<TeamLeaderboardEntry>.filteredForDisplay(myTeamID: String?, collation: Collation): List<TeamLeaderboardEntry> =
    filteredForDisplay(setOfNotNull(myTeamID), collation)

/** 〔판 10 · WP-10〕 총합 0 인 그룹은 숨기되 **내 그룹 줄(여러 줄)** 은 남긴다. 정렬은 [sortedForLeague](옛 길이면 평균 규약과 같다). */
fun List<TeamLeaderboardEntry>.filteredForDisplay(myTeamIDs: Set<String>, collation: Collation): List<TeamLeaderboardEntry> =
    filter { it.totalSeconds != 0L || it.isMine(myTeamIDs) }.sortedForLeague(collation)

/** 표시 목록 + 문구를 가르는 사실 둘(`myTeamMissing` 은 원본이 비었으면 false — 통신 실패를 과거 사실로 바꾸지 않는다). */
fun List<TeamLeaderboardEntry>.leagueDisplay(myTeamID: String?, collation: Collation): TeamLeagueDisplay =
    leagueDisplay(setOfNotNull(myTeamID), collation)

/**
 * 〔판 10 · WP-10〕 내 그룹이 여럿인 판(checkcore §3-4 `leagueDisplay(myTeamIDs:)`). 줄의 `is_mine` 이 있으면 그것을 쓴다.
 * `myTeamMissing` = 원본이 있고 · 내가 그룹에 들어 있는데 · 내 줄이 하나도 없다(개인이면 늘 false).
 */
fun List<TeamLeaderboardEntry>.leagueDisplay(myTeamIDs: Set<String>, collation: Collation): TeamLeagueDisplay =
    TeamLeagueDisplay(
        entries = filteredForDisplay(myTeamIDs, collation),
        unfilteredCount = size.toLong(),
        myTeamMissing = isNotEmpty() && myTeamIDs.isNotEmpty() && none { it.isMine(myTeamIDs) },
    )

/** Swift `TeamLeagueDisplay`. */
data class TeamLeagueDisplay(val entries: List<TeamLeaderboardEntry>, val unfilteredCount: Long, val myTeamMissing: Boolean)

/**
 * Swift `TeamLeaderboardPage`. `supportsWeekOffset` 거짓 = 주 인자를 모르는 옛 서버(이번 주로 폴백).
 * 〔판 10 · WP-10〕 [envelopeWeekStart] = `team_league` 봉투의 `week_start`(줄이 비어도 서버가 답한 주를 안다). 옛 길이면 null.
 */
data class TeamLeaderboardPage(
    val entries: List<TeamLeaderboardEntry>,
    val requestedWeekOffset: Long,
    val supportsWeekOffset: Boolean,
    val envelopeWeekStart: String? = null,
    /** 봉투 `min_visible`(바깥 그룹이 리그에 뜨는 최소 보이기 켠 사람 수). 옛 길이면 null. */
    val minVisible: Long? = null,
) {
    val serverWeekStart: String? get() = envelopeWeekStart ?: entries.firstNotNullOfOrNull { it.weekStart }

    /** `team_league` 봉투에서 왔는가. */
    val fromLeagueEnvelope: Boolean get() = envelopeWeekStart != null || entries.any { it.isLeagueEnvelopeRow }
}

/**
 * 〔판 10 · WP-10〕 `team_league` 봉투 → 지금 도메인(checkcore §3-4 표): id=teamId · name · weeklyGoalHours · totalSeconds · workingCount ·
 * memberCount=visibleMembers · weekStart=봉투 week_start + isMine · rank · visibleMembers · avgSeconds. 센터는 없다. 주 인자는 늘 안다.
 */
fun LeaguePage.toLeaderboardPage(requestedWeekOffset: Long): TeamLeaderboardPage {
    val start = weekStart
    return TeamLeaderboardPage(
        entries = rows.orEmpty().map { row ->
            TeamLeaderboardEntry(
                id = row.teamId,
                name = row.name ?: "",
                weeklyGoalHours = row.weeklyGoalHours ?: 0,
                totalSeconds = row.totalSeconds ?: 0,
                workingCount = row.workingCount ?: 0,
                memberCount = row.visibleMembers ?: 0,
                center = null,
                weekStart = start,
                // legacy 봉투만 참여 인원을 싣는다(group 줄은 null → 과거 주도 보이기 켠 사람 수로 말한다).
                participantCount = row.participantCount,
                isMine = row.isMine ?: false,
                rank = row.rank,
                visibleMembers = row.visibleMembers,
                avgSeconds = row.avgSeconds,
                nameHidden = row.nameHidden,
                photoPath = row.photoPath,
            )
        },
        requestedWeekOffset = requestedWeekOffset,
        supportsWeekOffset = true,
        envelopeWeekStart = start,
        minVisible = minVisible,
    )
}

/** Swift `TeamLeagueWeekNavigator.maxWeeksBack`·`clamp` 의 와이어 몫(주 인자는 0~6 으로 접어 보낸다). */
object TeamLeagueWeekClamp {
    const val maxWeeksBack: Long = 6
    fun clamp(offset: Long): Long = minOf(maxOf(offset, 0L), maxWeeksBack)
}

// ---------------------------------------------------------------- 주간 목표 · KST 달력

/** Swift `TeamWeeklyGoal`(KST 월요일 시작 · 기본 60시간). */
data class TeamWeeklyGoal private constructor(val workedSeconds: Long, val goalSeconds: Long) {
    val progress: Double get() = minOf(1.0, workedSeconds.toDouble() / goalSeconds.toDouble())
    val isComplete: Boolean get() = workedSeconds >= goalSeconds
    val remainingSeconds: Long get() = maxOf(0L, goalSeconds - workedSeconds)

    companion object {
        const val defaultGoalSeconds: Long = 60L * 60 * 60
        const val defaultGoalHours: Long = defaultGoalSeconds / 3600

        operator fun invoke(workedSeconds: Long, goalSeconds: Long = defaultGoalSeconds): TeamWeeklyGoal =
            TeamWeeklyGoal(maxOf(0L, workedSeconds), maxOf(1L, goalSeconds))

        /** KST 월요일 0시(Swift `kstCalendar.dateInterval(of: .weekOfYear)` · firstWeekday = 2). */
        fun koreanWeekStart(date: SwiftDate): SwiftDate {
            val day = kstDate(date)
            val monday = day.minus(DatePeriod(days = day.dayOfWeek.isoDayNumber - DayOfWeek.MONDAY.isoDayNumber))
            return SwiftDate(monday.atStartOfDayIn(KST).epochSeconds.toDouble())
        }

        /** KST 그날 0시. */
        fun koreanDayStart(date: SwiftDate): SwiftDate = SwiftDate(kstDate(date).atStartOfDayIn(KST).epochSeconds.toDouble())

        internal fun kstDate(date: SwiftDate): LocalDate {
            val seconds = kotlin.math.floor(date.timeIntervalSince1970)
            val nanos = ((date.timeIntervalSince1970 - seconds) * 1e9).toInt()
            return Instant.fromEpochSeconds(seconds.toLong(), nanos).toLocalDateTime(KST).date
        }
    }
}

private fun pad(n: Int, width: Int): String = n.toString().padStart(width, '0')

/** Swift `TokenUsageMonthKey.current` — KST 'YYYY-MM'. */
object TokenUsageMonthKey {
    fun current(now: SwiftDate): String = TeamWeeklyGoal.kstDate(now).let { "${pad(it.year, 4)}-${pad(it.month.ordinal + 1, 2)}" }
}

/** Swift `TokenUsageDayKey.current` — KST 'YYYY-MM-DD'. */
object TokenUsageDayKey {
    fun current(now: SwiftDate): String =
        TeamWeeklyGoal.kstDate(now).let { "${pad(it.year, 4)}-${pad(it.month.ordinal + 1, 2)}-${pad(it.day, 2)}" }
}

// ---------------------------------------------------------------- 인증 요청·응답

@Serializable
data class SignInRequest(
    @SerialName("email") val email: String,
    @SerialName("password") val password: String,
)

/** 가입 본문. `data` 는 사전이라 키가 snake 변환을 타지 않는다(`display_name`·`center` 를 그대로 쓴다). */
@Serializable
data class SignUpRequest(
    @SerialName("email") val email: String,
    @SerialName("password") val password: String,
    @SerialName("data") val data: Map<String, String>,
)

@Serializable
data class InviteCodeRequest(@SerialName("code") val code: String)

@Serializable
data class CreateTeamRequest(
    @SerialName("team_name") val teamName: String,
    @SerialName("goal_hours") val goalHours: Long,
)

@Serializable
data class SetTeamGoalRequest(@SerialName("goal_hours") val goalHours: Long)

@Serializable
data class PasswordResetRequest(@SerialName("email") val email: String)

@Serializable
data class VerifyOTPRequest(
    @SerialName("email") val email: String,
    @SerialName("token") val token: String,
    @SerialName("type") val type: String,
)

@Serializable
data class UpdatePasswordRequest(@SerialName("password") val password: String)

@Serializable
data class RefreshSessionRequest(@SerialName("refresh_token") val refreshToken: String)

/** Swift `ResendOTPRequest`(SupabaseWorkServiceSignUpOTP.swift). */
@Serializable
data class ResendOTPRequest(
    @SerialName("type") val type: String,
    @SerialName("email") val email: String,
)

/** Swift `SignInResponse`: Decodable. */
@Serializable
data class SignInResponse(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String? = null,
    @SerialName("user") val user: AuthUser,
)

/** Swift `AuthUser`: Decodable. */
@Serializable
data class AuthUser(
    @SerialName("id") val id: String,
    @SerialName("identities") val identities: List<AuthUserIdentity>? = null,
)

/** Swift `AuthUserIdentity`: Decodable. */
@Serializable
data class AuthUserIdentity(
    @SerialName("id") val id: String? = null,
)

/** Swift `ProfileRow`: Decodable. */
@Serializable
data class ProfileRow(
    @SerialName("display_name") val displayName: String,
    @SerialName("email") val email: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
)

/** Swift `WorkStatusRow`: Decodable. */
@Serializable
data class WorkStatusRow(
    @SerialName("user_id") val userId: String,
    @SerialName("status") val status: String,
    @SerialName("updated_at") val updatedAt: String? = null,
    @SerialName("last_seen_at") val lastSeenAt: String? = null,
    @SerialName("active_session_id") val activeSessionId: String? = null,
    @SerialName("profiles") val profiles: ProfileRow? = null,
)

/** Swift `WorkSessionRow`: Decodable. */
@Serializable
data class WorkSessionRow(
    @SerialName("id") val id: String? = null,
    @SerialName("user_id") val userId: String,
    @SerialName("started_at") val startedAt: String,
    @SerialName("ended_at") val endedAt: String? = null,
    @SerialName("duration_seconds") val durationSeconds: Long? = null,
    /** 〔판 16 다음 · 미룬 B47〕 저절로 끝난 까닭(sleep · away · long_session · abandoned · phone_no_reply · 손으로 끝냈으면 null). 칸을 물을 때만 온다. */
    @SerialName("auto_closed_reason") val autoClosedReason: String? = null,
)

/**
 * Swift `SignUpResponse` — 세션이 없을 수 있다(확인 메일). `user` 칸이 없으면 **같은 객체**를 사용자로 읽는다(GoTrue 판마다 다르다).
 */
@Serializable(with = SignUpResponse.Serializer::class)
data class SignUpResponse(
    val accessToken: String? = null,
    val refreshToken: String? = null,
    val user: AuthUser,
) {
    object Serializer : SwiftDecodableSerializer<SignUpResponse>("SignUpResponse") {
        override fun deserialize(decoder: Decoder): SignUpResponse {
            val c = SwiftDecoding.keyed(decoder)
            return SignUpResponse(
                accessToken = c.stringIfPresent("access_token"),
                refreshToken = c.stringIfPresent("refresh_token"),
                user = c.decodeIfPresent("user", AuthUser.serializer()) ?: c.decodeSelf(AuthUser.serializer()),
            )
        }
    }
}

@Serializable
data class TeamJoinPreviewRow(
    @SerialName("team_id") val teamId: String,
    @SerialName("name") val name: String,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long,
    @SerialName("member_count") val memberCount: Long,
)

@Serializable
data class JoinTeamRow(
    @SerialName("team_id") val teamId: String,
    @SerialName("name") val name: String,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long,
)

@Serializable
data class CreateTeamRow(
    @SerialName("team_id") val teamId: String,
    @SerialName("name") val name: String,
    @SerialName("invite_code") val inviteCode: String,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long,
)

@Serializable
data class InviteCodeRow(@SerialName("invite_code") val inviteCode: String)

@Serializable
data class SetTeamGoalRow(@SerialName("weekly_goal_hours") val weeklyGoalHours: Long)

@Serializable
data class TeamLeaderboardRequest(@SerialName("p_week_offset") val pWeekOffset: Long)

/** Swift `TeamLeaderboardRow`: Decodable. */
@Serializable
data class TeamLeaderboardRow(
    @SerialName("team_id") val teamId: String,
    @SerialName("team_name") val teamName: String,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long,
    @SerialName("total_seconds") val totalSeconds: Long,
    @SerialName("working_count") val workingCount: Long,
    @SerialName("member_count") val memberCount: Long? = null,
    @SerialName("center") val center: String? = null,
    @SerialName("week_start") val weekStart: String? = null,
    @SerialName("participant_count") val participantCount: Long? = null,
)

/** Swift `MembershipRow`: Decodable. */
@Serializable
data class MembershipRow(
    @SerialName("team_id") val teamId: String,
    @SerialName("role") val role: String? = null,
    @SerialName("teams") val teams: MembershipTeamRow? = null,
)

/** Swift `MembershipTeamRow`: Decodable. */
@Serializable
data class MembershipTeamRow(
    @SerialName("name") val name: String,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long? = null,
)

/** Swift `WorkStatusDeviceRow`: Decodable, Equatable. */
@Serializable
data class WorkStatusDeviceRow(
    @SerialName("user_id") val userId: String,
    @SerialName("device_id") val deviceId: String,
    @SerialName("session_id") val sessionId: String? = null,
    @SerialName("last_seen_at") val lastSeenAt: String? = null,
    @SerialName("opened_session") val openedSession: Boolean? = null,
)

/**
 * Swift `SupabaseErrorResponse`: Decodable. 〔판 10 · WP-20〕 공용 층 07977584 가 더한 `code`(PostgREST SQLSTATE · PGRSTxxx · `AING_UPDATE_REQUIRED`)를
 * 같은 규칙으로 **느슨하게** 읽는다 — 글자면 그대로, 정수(GoTrue `{"code":400,…}`)면 숫자 글자, 그 밖은 null. 엄하게 받으면 GoTrue 본문의 디코드가
 * 통째로 깨져 위 칸들(msg 등)까지 잃는다. 앞 다섯 칸은 지금처럼 엄하게(decodeIfPresent) 읽는다 — 디코드 성패가 한 글자도 갈리지 않게.
 * 문지기 판정(ServiceErrorClassifier.isUpdateRequired)은 이 칸이 아니라 본문 원문의 글자 `code` 를 본다(정수 code 는 어느 쪽이든 거절이 아니다).
 */
@Serializable(with = SupabaseErrorResponse.Serializer::class)
data class SupabaseErrorResponse(
    val message: String? = null,
    val msg: String? = null,
    val error: String? = null,
    val errorDescription: String? = null,
    val errorCode: String? = null,
    val code: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<SupabaseErrorResponse>("SupabaseErrorResponse") {
        override fun deserialize(decoder: Decoder): SupabaseErrorResponse {
            val c = SwiftDecoding.keyed(decoder)
            return SupabaseErrorResponse(
                message = c.stringIfPresent("message"),
                msg = c.stringIfPresent("msg"),
                error = c.stringIfPresent("error"),
                errorDescription = c.stringIfPresent("error_description"),
                errorCode = c.stringIfPresent("error_code"),
                // Swift: `try? decodeIfPresent(String)` → 아니면 `try? decodeIfPresent(Int)` 를 숫자 글자로 → 아니면 nil.
                code = com.yehsung.aingcheck.core.wire.json.swiftTry { c.stringIfPresent("code") }
                    ?: com.yehsung.aingcheck.core.wire.json.swiftTry { c.longIfPresent("code") }?.toString(),
            )
        }
    }
}

/**
 * Swift `AvatarUpdateRequest` — nil 이어도 **키를 싣는다**(`{"avatar_url": null}` = 사진 지우기). encodeIfPresent 가 아니다.
 */
// INV-SupabaseWorkModels-acf4f87b 이식: nil 일 때 키를 빼면 안 된다 — 직접 짠 직렬화기가 null 을 싣는다.
@Serializable(with = AvatarUpdateRequest.Serializer::class)
data class AvatarUpdateRequest(val avatarUrl: String?) {
    object Serializer : KSerializer<AvatarUpdateRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AvatarUpdateRequest")
        override fun serialize(encoder: Encoder, value: AvatarUpdateRequest) {
            (encoder as JsonEncoder).encodeJsonElement(
                JsonObject(mapOf("avatar_url" to (value.avatarUrl?.let { JsonPrimitive(it) } ?: JsonNull))),
            )
        }
        override fun deserialize(decoder: Decoder): AvatarUpdateRequest =
            throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }
}
