// 계약: server-contract.md §3-3 · §13-6 I·K·L (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-4 · §8
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함, G04b)
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

// 그룹 현황 · 리그 · 사람별 순위 · 내 근무(폰). 판정은 서버 한 곳(DV-02): null 칸 = 안 보여 줌 — 클라가 차단·보이기를 다시 셈하지 않는다.
// 지금 도메인(`TeamMemberStatus` · `TeamLeaderboardEntry`)으로 바꾸는 변환은 이 층에 두지 않는다(스토어 WP 몫 — checkcore §3-4 표).

// ---------------------------------------------------------------- team_status_board

/** `team_status_board(p_team_id)` 응답(= 맥 `work_tick_v2.board`). status: ok · not_member · not_enabled. */
@Serializable(with = GroupBoard.Serializer::class)
data class GroupBoard(
    val status: String? = null,
    val team: GroupBoardTeam? = null,
    /** KST 월요일 'YYYY-MM-DD'. */
    val weekStart: String? = null,
    val now: String? = null,
    val members: List<GroupBoardMember>? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupBoard>("GroupBoard") {
        override fun deserialize(decoder: Decoder): GroupBoard {
            val c = SwiftDecoding.keyed(decoder)
            return GroupBoard(
                status = c.lossyString("status"),
                team = c.lossy("team", GroupBoardTeam.serializer()),
                weekStart = c.lossyString("week_start"),
                now = c.lossyString("now"),
                members = c.lossyRows("members", GroupBoardMember.serializer()),
            )
        }
    }
}

@Serializable(with = GroupBoardTeam.Serializer::class)
data class GroupBoardTeam(
    val teamId: String,
    val name: String? = null,
    val weeklyGoalHours: Long? = null,
    val memberCount: Long? = null,
    val myRole: String? = null,
    /** 그룹 목표 고리의 '그룹 이번 주 합' — 계약에 없는 제안 칸(Q17). 없으면 화면이 보이는 줄의 합으로 대신한다. */
    val weekSecondsTotal: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupBoardTeam>("GroupBoardTeam") {
        override fun deserialize(decoder: Decoder): GroupBoardTeam {
            val c = SwiftDecoding.keyed(decoder)
            return GroupBoardTeam(
                teamId = c.string("team_id"),
                name = c.lossyString("name"),
                weeklyGoalHours = c.lossyLong("weekly_goal_hours"),
                memberCount = c.lossyLong("member_count"),
                myRole = c.lossyString("my_role"),
                weekSecondsTotal = c.lossyLong("week_seconds_total"),
            )
        }
    }
}

/**
 * 현황 한 사람 — person__card 여덟 키를 **펼쳐서** 싣고 role · work 를 더한 꼴(계약 §3-3 예 · §13-6 I). 보이기를 끈 사람 · 차단 사이 ·
 * 정지된 사람도 이름은 남는다(`work.visible=false` 또는 `work` 없음). 그룹 관리 명단(역할·내보내기·넘기기)도 이 줄을 쓴다(§13-6 K).
 *
 * 〔판 10 · WP-22〕 [suspended](§13-7 11-26 G04b — 모든 줄에 온다, 없으면 false). 그리기 규칙(아이폰 · 맥 · 안드로이드 같음):
 * - `suspended && 내가 아님` → 이름 · 캐릭터 · 배지 + '이용 정지' 꼬리표만, 근무 칸 없음(근무 중/쉬는 중 · 시간 · 사진 · 상태메시지 · 집중 · 센터 없음).
 * - `!suspended && work.visible == false` → 지금처럼 '근무 안 보이기'(고른 사람 · 차단 사이).
 * - 정지된 내가 보는 내 줄 → 내 카드 · 근무 그대로.
 * - `work == null` 로 가르지 않는다(서버는 늘 객체를 싣고, 안 보이면 안의 값이 null).
 */
@Serializable(with = GroupBoardMember.Serializer::class)
data class GroupBoardMember(
    val userId: String,
    val displayName: String? = null,
    val avatarUrl: String? = null,
    val character: String? = null,
    val statusMessage: String? = null,
    val role: String? = null,
    val center: String? = null,
    val focusMode: Boolean? = null,
    val badge: String? = null,
    val work: MemberWork? = null,
    /** 〔판 10 · WP-22〕 이용 정지된 사람(없으면 false — 디코드 기본값). 위 그리기 규칙을 따른다. */
    val suspended: Boolean = false,
) {
    val id: String get() = userId

    val card: PersonCard
        get() = PersonCard(userId, displayName, avatarUrl, character, statusMessage, focusMode, center, badge)

    object Serializer : SwiftDecodableSerializer<GroupBoardMember>("GroupBoardMember") {
        override fun deserialize(decoder: Decoder): GroupBoardMember {
            val c = SwiftDecoding.keyed(decoder)
            val card = PersonCard.Serializer.read(c)
            return GroupBoardMember(
                userId = card.userId,
                displayName = card.displayName,
                avatarUrl = card.avatarUrl,
                character = card.character,
                statusMessage = card.statusMessage,
                role = c.lossyString("role"),
                center = card.center,
                focusMode = card.focusMode,
                badge = card.badge,
                work = c.lossy("work", MemberWork.serializer()),
                suspended = c.lossyBool("suspended") ?: false,
            )
        }
    }
}

/**
 * 근무 칸. `visible == false`(그 그룹에 보이기 끔 · 차단 사이 · 정지)면 나머지는 null. 숫자는 응답 `now` 까지 열린 세션 몫을 넣은 값이다
 * (§13-6 K). `stale` = 마지막 신호가 90초 넘게 없음(시각 자체는 안 줌, SF-03). 내 줄은 늘 visible.
 */
@Serializable(with = MemberWork.Serializer::class)
data class MemberWork(
    val visible: Boolean? = null,
    val isWorking: Boolean? = null,
    val workingSince: String? = null,
    val todaySeconds: Long? = null,
    val weekSeconds: Long? = null,
    val stale: Boolean? = null,
) {
    /** 없거나 null 이면 '안 보임'으로 그린다(지어내지 않는다). */
    val isVisible: Boolean get() = visible == true

    object Serializer : SwiftDecodableSerializer<MemberWork>("MemberWork") {
        override fun deserialize(decoder: Decoder): MemberWork {
            val c = SwiftDecoding.keyed(decoder)
            return MemberWork(
                visible = c.lossyBool("visible"),
                isWorking = c.lossyBool("is_working"),
                workingSince = c.lossyString("working_since"),
                todaySeconds = c.lossyLong("today_seconds"),
                weekSeconds = c.lossyLong("week_seconds"),
                stale = c.lossyBool("stale"),
            )
        }
    }
}

// ---------------------------------------------------------------- team_league

/** `team_league(p_week_offset 0~6)`. status: ok · invalid. **센터 칸 없음.** legacy = 지금 `team_weekly_leaderboard` 를 같은 봉투로. */
@Serializable(with = LeaguePage.Serializer::class)
data class LeaguePage(
    val status: String? = null,
    val weekStart: String? = null,
    /** 바깥 그룹이 리그에 뜨는 최소 '보이기 켠 사람' 수. */
    val minVisible: Long? = null,
    val rows: List<LeagueRow>? = null,
) {
    object Serializer : SwiftDecodableSerializer<LeaguePage>("LeaguePage") {
        override fun deserialize(decoder: Decoder): LeaguePage {
            val c = SwiftDecoding.keyed(decoder)
            return LeaguePage(
                status = c.lossyString("status"),
                weekStart = c.lossyString("week_start"),
                minVisible = c.lossyLong("min_visible"),
                rows = c.lossyRows("rows", LeagueRow.serializer()),
            )
        }
    }
}

@Serializable(with = LeagueRow.Serializer::class)
data class LeagueRow(
    val teamId: String,
    val name: String? = null,
    val visibleMembers: Long? = null,
    val avgSeconds: Long? = null,
    val totalSeconds: Long? = null,
    val workingCount: Long? = null,
    val weeklyGoalHours: Long? = null,
    /** 내 그룹마다 참(여러 줄일 수 있다). 클라가 '내 팀 하나'로 다시 가르지 않는다. */
    val isMine: Boolean? = null,
    val rank: Long? = null,
    /**
     * 〔판 10 · WP-10 검토〕 legacy 봉투에만 실리는 옛 칸(서버 초안 G04 team_league legacy 갈래 — `team_weekly_leaderboard` 의 참여 인원).
     * group 모드 줄에는 없다(null). 있으면 과거 주 글이 판 9 그대로('5명 중 4명 참여')다.
     */
    val participantCount: Long? = null,
    /**
     * 〔판 10 · WP-10 검토〕 운영자가 이름을 가린 그룹인가(서버 초안 G04 team_league — `name_hidden_at is not null`, 모든 줄에 실림). 바깥 줄은 `name` 이
     * null 이고, 내 그룹 줄은 이름이 그대로 온다(그룹장이 바꾸게). null = 칸 없음(옛 봉투 · legacy 봉투 일부).
     */
    val nameHidden: Boolean? = null,
    /** 〔판 13 · 그룹 사진 CONTRACT §2-4〕 없거나 가렸으면 null. */
    val photoPath: String? = null,
) {
    val id: String get() = teamId

    object Serializer : SwiftDecodableSerializer<LeagueRow>("LeagueRow") {
        override fun deserialize(decoder: Decoder): LeagueRow {
            val c = SwiftDecoding.keyed(decoder)
            return LeagueRow(
                teamId = c.string("team_id"),
                name = c.lossyString("name"),
                visibleMembers = c.lossyLong("visible_members"),
                avgSeconds = c.lossyLong("avg_seconds"),
                totalSeconds = c.lossyLong("total_seconds"),
                workingCount = c.lossyLong("working_count"),
                weeklyGoalHours = c.lossyLong("weekly_goal_hours"),
                isMine = c.lossyBool("is_mine"),
                rank = c.lossyLong("rank"),
                participantCount = c.lossyLong("participant_count"),
                nameHidden = c.lossyBool("name_hidden"),
                photoPath = c.lossyString("photo_path"),
            )
        }
    }
}

// ---------------------------------------------------------------- team_person_ranking

/**
 * `team_person_ranking(p_team_id, p_week_offset 0~6)`. status: ok · not_member · invalid. 내가 들어온 주보다 앞선 주는 `rows: []`
 * (not_member 아님). `week_start` 는 §13-6 I 에서 더해졌다.
 */
@Serializable(with = PersonRankPage.Serializer::class)
data class PersonRankPage(val status: String? = null, val weekStart: String? = null, val rows: List<PersonRankRow>? = null) {
    object Serializer : SwiftDecodableSerializer<PersonRankPage>("PersonRankPage") {
        override fun deserialize(decoder: Decoder): PersonRankPage {
            val c = SwiftDecoding.keyed(decoder)
            return PersonRankPage(
                status = c.lossyString("status"),
                weekStart = c.lossyString("week_start"),
                rows = c.lossyRows("rows", PersonRankRow.serializer()),
            )
        }
    }
}

/**
 * 사람별 순위 한 줄. 계약 §13-6 I 는 `{person:{…}, week_seconds, rank}`(중첩)로 고정했지만, 펼친 꼴(person__card 칸이 줄에 바로)도
 * 읽는다(checkcore Q16) — `person` 이 객체로 읽히면 그것, 아니면 줄 자체에서 사람 칸을 읽는다(그래도 `user_id` 가 없으면 줄을 버린다).
 */
@Serializable(with = PersonRankRow.Serializer::class)
data class PersonRankRow(val person: PersonCard, val weekSeconds: Long? = null, val rank: Long? = null) {
    val id: String get() = person.userId

    object Serializer : SwiftDecodableSerializer<PersonRankRow>("PersonRankRow") {
        override fun deserialize(decoder: Decoder): PersonRankRow {
            val c = SwiftDecoding.keyed(decoder)
            return PersonRankRow(
                person = c.lossy("person", PersonCard.serializer()) ?: PersonCard.Serializer.read(c),
                weekSeconds = c.lossyLong("week_seconds"),
                rank = c.lossyLong("rank"),
            )
        }
    }
}

/** `{p_team_id, p_week_offset?}` — team_person_ranking(서버 기본값 0). */
@Serializable
data class TeamWeekRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_week_offset") val pWeekOffset: Long? = null)

/** `{p_week_offset?}` — team_league(서버 기본값 0). */
@Serializable
data class WeekOffsetRequest(@SerialName("p_week_offset") val pWeekOffset: Long? = null)

// ---------------------------------------------------------------- my_work_state(폰 '지금'·'나' 탭)

/**
 * `my_work_state()` — 두 모드 같은 모양(§13-6 L). 맥은 부르지 않는다(`work_tick_v2.me`). `presence` ∈ working · off_work,
 * today·week 는 열린 몫 포함. [weekStart] · [stale] · [serverNow] 는 계약 §13-6 L · 서버 초안 G02 에 있고 checkcore 모델에는 없는 칸이다(더하기만 함).
 */
@Serializable(with = MyWorkState.Serializer::class)
data class MyWorkState(
    val status: String? = null,
    val openSession: MyOpenSession? = null,
    val todaySeconds: Long? = null,
    val weekSeconds: Long? = null,
    val presence: String? = null,
    val weekStart: String? = null,
    /** 열린 세션의 마지막 신호가 10분 넘게 없음(서버 방치 마감 기준). */
    val stale: Boolean? = null,
    val serverNow: String? = null,
    /**
     * 〔판 16 · 12-18 기능 조사 13번〕 가장 최근에 끝난 근무가 저절로 끝났으면 그 시각 · 까닭(서버 계약 .claude/server-13-autoend-1218/CONTRACT-last-auto-end.md).
     * 근무 중 · 손으로 끝냄 · 되살린 근무 · 12시간 넘음이면 서버가 null. 옛 서버(운영 반영 전)는 칸이 없다 — null.
     */
    val lastAutoEnd: MyLastAutoEnd? = null,
) {
    object Serializer : SwiftDecodableSerializer<MyWorkState>("MyWorkState") {
        override fun deserialize(decoder: Decoder): MyWorkState {
            val c = SwiftDecoding.keyed(decoder)
            return MyWorkState(
                status = c.lossyString("status"),
                openSession = c.lossy("open_session", MyOpenSession.serializer()),
                todaySeconds = c.lossyLong("today_seconds"),
                weekSeconds = c.lossyLong("week_seconds"),
                presence = c.lossyString("presence"),
                weekStart = c.lossyString("week_start"),
                stale = c.lossyBool("stale"),
                serverNow = c.lossyString("server_now"),
                lastAutoEnd = c.lossy("last_auto_end", MyLastAutoEnd.serializer()),
            )
        }
    }

    companion object {
        const val presenceWorking = "working"
        const val presenceOffWork = "off_work"
    }
}

/** 〔판 16 · 13번〕 `last_auto_end` — `ended_at`(timestamptz, +00:00) · `reason`(sleep · away · long_session · abandoned · phone_no_reply · 늘 수 있다). 칸마다 너그럽게. */
@Serializable(with = MyLastAutoEnd.Serializer::class)
data class MyLastAutoEnd(val endedAt: String? = null, val reason: String? = null) {
    object Serializer : SwiftDecodableSerializer<MyLastAutoEnd>("MyLastAutoEnd") {
        override fun deserialize(decoder: Decoder): MyLastAutoEnd {
            val c = SwiftDecoding.keyed(decoder)
            return MyLastAutoEnd(endedAt = c.lossyString("ended_at"), reason = c.lossyString("reason"))
        }
    }
}

/** 열린 세션. `source` ∈ mac · phone · windows(§13-6 L) — 모르는 값은 원문 그대로 들고, 화면은 아는 값만 가른다. */
@Serializable(with = MyOpenSession.Serializer::class)
data class MyOpenSession(val id: String, val startedAt: String? = null, val source: String? = null) {
    object Serializer : SwiftDecodableSerializer<MyOpenSession>("MyOpenSession") {
        override fun deserialize(decoder: Decoder): MyOpenSession {
            val c = SwiftDecoding.keyed(decoder)
            return MyOpenSession(id = c.string("id"), startedAt = c.lossyString("started_at"), source = c.lossyString("source"))
        }
    }

    companion object {
        const val sourceMac = "mac"
        const val sourcePhone = "phone"
        const val sourceWindows = "windows"
    }
}
