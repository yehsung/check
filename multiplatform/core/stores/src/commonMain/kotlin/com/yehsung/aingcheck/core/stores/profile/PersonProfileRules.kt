// 계약: server-contract.md §3-3 team_status_board(members[] — person__card + role + work · suspended §13-7) · team_person_ranking(p_week_offset 0) ·
//       §3-5 app_user_directory(team_ids) · list_blocks · 결재 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로"(아이폰 · 안드로이드 같은 모양)
//
// 〔다음 판 · 프로필 12-05〕 사람을 누르면 뜨는 프로필 시트의 판정 한 곳(순수 — 스토어 · 네트워크 없음). 인계: .claude/profile-1205/handoff-android.md §2 · §5.
// 입력은 값만 받는다(맥락 그룹 board 의 그 사람 줄과 받은 상태, 차단 목록과 받은 상태, 순위 줄, 디렉터리 team id, 내 그룹, 게이트, 연 자리, 지금 시각).
// 시트(ui PersonProfileSheet)는 이 결과를 그리기만 한다.
//
// 판정은 두 축이다.
//  - 단추 · ⋯ 축(모양): 탈퇴 → 나 → (board 받는 중 · 실패) → 정지 → 내가 차단 → 같은 그룹 아님 → 보통. '나'는 근무 상태와 상관없이 이긴다.
//    정지 · 내가 차단 · 같은 그룹 아님은 board 와 차단 목록을 다 받은 뒤에만 정한다 — 빈 board 를 '같은 그룹 아님'이나 '근무 숨김'으로 읽지 않는다.
//  - 근무 줄 축: 근무 숨김(`workVisible == false` — `work == null` 로 가르지 않는다) → 연결 끊김 → 쉬는 중 → 근무 중. '나'도 근무 줄은 이 축으로 그린다.
package com.yehsung.aingcheck.core.stores.profile

import com.yehsung.aingcheck.core.rules.text.StatusMessage
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.now.NowFormat
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTimeMath
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.WorkStatus

/** 프로필을 연 자리(인계 §3 여섯 입구). 자리마다 [메시지 보내기] 길 · 알림 한 줄 · 차단 길이 다르다(§4). */
enum class PersonProfileOrigin {
    /** 그룹원 화면 사람 줄. */
    Members,
    /** 지금 탭 근무 중 절의 같은 그룹 줄. */
    NowWorking,
    /** 지금 탭 [전체 보기] 명단 줄. */
    Roster,
    /** 순위 탭 '내 그룹' 사람별 줄. */
    Rankings,
    /** 그룹 대화방 얼굴 · 별명. */
    TeamChat,
    /** 1:1 대화 머리 얼굴 · 이름표. [메시지 보내기]는 시트만 닫는다(이미 그 대화다). */
    Conversation,
}

/** 받기 상태(board · 순위). */
enum class PersonProfileLoad { Loading, Failed, Loaded }

/** 프로필이 기준으로 삼는 그룹(인계 §2 '그룹 맥락'). */
sealed interface PersonProfileContext {
    /** 이 그룹 board 로 그린다. */
    data class Group(val teamID: String) : PersonProfileContext
    /** 아직 고르지 못했다(디렉터리를 받는 중) — board 받는 중과 같이 판정을 미룬다. */
    data object Pending : PersonProfileContext
    /** 나와 겹치는 그룹이 없다 — '같은 그룹 아님'(디렉터리를 **받은 뒤** 겹침이 없을 때만). */
    data object Outside : PersonProfileContext
    /**
     * 〔검토 B-6 · 아이폰 덧붙임 8〕 이 시트가 부른 디렉터리 받기가 실패해 고를 수 없다 — '같은 그룹 아님'으로 접지 않고 받기 실패 모양
     * ('프로필을 불러오지 못했어요' + 다시 시도)으로 그린다. 같은 그룹 사람이 잠깐의 끊김 때문에 모르는 사람처럼 보이고 신고도 못 하는 일을 막는다.
     */
    data object Failed : PersonProfileContext
}

/** 차단 목록 재료(`list_blocks` + 이번 실행에서 막 차단한 사람). id 는 비교할 때 소문자로 접는다. */
data class PersonProfileBlocks(
    val loaded: Boolean,
    val loading: Boolean,
    val failed: Boolean,
    val blockedIDs: Set<String>,
    val hiddenIDs: Set<String>,
)

/** 내 그룹 한 칸(이름 · 근무 보이기 · 목표). [GroupSummary] 에서 만든다 — 시험이 손으로 만들 수 있게 평평하게 둔다. */
data class PersonProfileMyGroup(
    val teamID: String,
    val name: String?,
    val showWork: Boolean = true,
    val weeklyGoalHours: Long? = null,
    /** 〔판 13 · 그룹 사진〕 team_mine `photo_path`. */
    val photoPath: String? = null,
) {
    companion object {
        fun of(summary: GroupSummary): PersonProfileMyGroup =
            PersonProfileMyGroup(summary.teamId, summary.name, summary.prefs?.showWork != false, summary.weeklyGoalHours, summary.photoPath)
    }
}

/** 판정 입력. */
data class PersonProfileInput(
    val userID: String,
    val myUserID: String?,
    val origin: PersonProfileOrigin,
    /** 그룹 화면 문(`serverGate.groupsOpen`). 꺼져 있으면 프로필을 열지 않는다. */
    val gateOpen: Boolean,
    /** 탈퇴한 사람(`isPeerDeleted` · 대화방 `sender == null`). 열지 않는다. */
    val deleted: Boolean,
    /** 연 자리가 넘긴 이름 · 사진 · 캐릭터(board 를 받기 전 · 같은 그룹 아님일 때 쓴다). */
    val fallbackName: String,
    val fallbackAvatarURL: String? = null,
    val fallbackCharacter: String? = null,
    val context: PersonProfileContext,
    /** 맥락 그룹 board 받기 상태와 그 사람 줄(받았는데 없으면 null). [PersonProfileContext.Group] 일 때만 읽는다. */
    val boardLoad: PersonProfileLoad = PersonProfileLoad.Loading,
    val member: TeamMemberStatus? = null,
    /** board 를 이 기기가 받은 시각 · 끊김 판정 시각(`NowStore.presenceJudgedAt`과 같은 뜻). */
    val fetchedAt: SwiftDate? = null,
    val presenceAt: SwiftDate? = null,
    val blocks: PersonProfileBlocks,
    /** 차단 해제가 도는 중(`unblockingUserIDs`). */
    val unblocking: Boolean = false,
    /** 이번 주 순위 줄(정렬 전이어도 된다). 받는 중 · 실패는 [rankLoad]. */
    val rankLoad: PersonProfileLoad = PersonProfileLoad.Loading,
    val rankRows: List<PersonRankRow> = emptyList(),
    /** 맥락 그룹 주간 목표(시간). null = 모른다 → 막대 없음(기본값으로 메우지 않는다). */
    val goalHours: Long? = null,
    /** 내 그룹(세션 `groups` 순서 그대로). */
    val myGroups: List<PersonProfileMyGroup> = emptyList(),
    /** 이 사람의 디렉터리 team id(null = 디렉터리를 아직 못 받음). 받았는데 이 사람이 없으면 빈 집합. */
    val directoryTeamIDs: Set<String>? = null,
    /** 디렉터리에 이 사람 줄이 있나(null = 모름). 근무 숨김일 때 상태메시지를 보일지(인계 §6-1). */
    val inDirectory: Boolean? = null,
    /** 메시지 쪽 집중 판정(`isPeerFocused`). board `focus_mode` 와 둘 중 하나라도 참이면 '집중 중'. */
    val focusedElsewhere: Boolean = false,
    val now: SwiftDate,
)

/** 단추 · ⋯ 축의 모양. */
enum class PersonProfileShape { Loading, Failed, Me, Suspended, Blocked, Outside, Normal }

/** 근무 줄 축. */
enum class PersonProfileWork { Hidden, Stale, Resting, Working }

/** 무대 모양: 표정과 발밑 빛. [Quiet] = 웃는 얼굴 · 빛 없음(숨김 · 정지 · 차단 · 같은 그룹 아님 · 모름). [Resting] = 웃는 얼굴(Plain) · 빛 없음. */
enum class PersonProfileStage { Working, Lost, Resting, Quiet }

/** 이름 아래 꼬리표(역할 · 센터 · 집중과 따로 — 정지 · 차단). */
enum class PersonProfileTag { Suspended, Blocked }

enum class PersonProfileMenuItem { Report, Block, ReportAndBlock, Unblock }

/** 아래 큰 단추. */
enum class PersonProfileMainButton { None, Message, CloseOnly, EditProfile }

/** 순위 칸. */
sealed interface PersonProfileRankTile {
    data object Loading : PersonProfileRankTile
    data class Shown(val rank: Int, val count: Int) : PersonProfileRankTile
}

/** 세 칸(오늘 · 이번 주 · 이번 주 순위). [rank] 가 null 이면 순위 칸을 뺀다(두 칸). [goalProgress] 가 null 이면 막대 없음. */
data class PersonProfileTiles(
    val todaySeconds: Int,
    val weekSeconds: Int,
    val goalProgress: Double?,
    val goalReached: Boolean,
    val rank: PersonProfileRankTile?,
)

data class PersonProfileSharedGroup(
    val teamID: String,
    val name: String,
    val isContext: Boolean,
    /** 〔판 13 · 그룹 사진 #13〕 칩 앞 표지(없거나 가렸으면 null — 첫 글자 네모). */
    val photoPath: String? = null,
)

data class PersonProfileModel(
    /** 입구가 프로필을 열 수 있나(게이트 · 탈퇴). 거짓이면 나머지는 읽지 않는다. */
    val opens: Boolean,
    val shape: PersonProfileShape,
    val name: String,
    val avatarURL: String?,
    /** board 가 실은 캐릭터(없으면 연 자리 값). 화면이 앱 착용표 → 아잉 순서로 메운다. */
    val characterID: String?,
    val stage: PersonProfileStage,
    val role: String?,
    val center: String?,
    val focused: Boolean,
    val tag: PersonProfileTag?,
    val statusMessage: String?,
    val work: PersonProfileWork?,
    val workLine: String?,
    val tiles: PersonProfileTiles?,
    /** 나 + 그 그룹에 내 근무 보이기를 껐으면 세 칸 대신 이 한 줄. */
    val myWorkHiddenLine: String?,
    /** board 받는 중 한 줄 · 실패 '다시 시도' 한 줄. */
    val loadingLine: Boolean,
    val retryLine: Boolean,
    /** 맥락 그룹(역할 · 근무 · 순위의 기준). 순위 칸 읽는 말에 이름을 넣는다. */
    val contextGroupName: String?,
    val sharedGroups: List<PersonProfileSharedGroup>,
    val mainButton: PersonProfileMainButton,
    val mainEnabled: Boolean,
    val menu: List<PersonProfileMenuItem>,
    val menuEnabled: Boolean,
)

/** 프로필 글자(아이폰 인계와 같은 낱말). */
object PersonProfileText {
    const val today = "오늘"
    const val week = "이번 주"
    const val rank = "이번 주 순위"
    fun rankValue(rank: Int): String = "${rank}위"
    fun rankOf(count: Int): String = "${count}명 중"
    const val sharedGroups = "같이 있는 그룹"
    const val editProfile = "내 프로필 고치기"
    /** 줄 · 얼굴을 누르면 무엇이 되는지(TalkBack 누름 이름). */
    const val openHint = "프로필 보기"
    /** 아이폰 `GroupsText.myRowHidden` 과 같은 글자. */
    const val myWorkHidden = "이 그룹엔 근무를 안 보여요"
    const val loading = "불러오는 중…"
    const val failed = "프로필을 불러오지 못했어요"
    const val retry = "다시 시도"

    /** "근무 중 · 2시간 13분째" · 1분 안이면 "근무 중 · 방금 시작했어요". */
    fun workingLine(elapsedSeconds: Int): String =
        if (elapsedSeconds < 60) "${NowText.teamRosterWorking} · ${NowText.teamRosterJustStarted}"
        else "${NowText.teamRosterWorking} · ${NowFormat.hoursMinutesText(elapsedSeconds)}째"

    fun todayAccessibility(seconds: Int): String = "오늘 근무 ${NowFormat.spokenDuration(seconds)}"
    fun weekAccessibility(seconds: Int): String = "이번 주 근무 ${NowFormat.spokenDuration(seconds)}"
    fun rankAccessibility(groupName: String?, rank: Int, count: Int): String =
        listOfNotNull(groupName?.takeIf { it.isNotEmpty() }, "이번 주 순위 ${rank}위, ${count}명 중").joinToString(" ")
}

object PersonProfileRules {
    /** 대소문자를 무시한 같은 사람인가. */
    fun sameID(a: String?, b: String?): Boolean = a != null && b != null && a.equals(b, ignoreCase = true)

    /** 입구가 누름을 달까(게이트 · 탈퇴 · 이름 모름). Windows(재료 없음)는 부르는 쪽이 null 로 거른다. */
    fun opens(gateOpen: Boolean, deleted: Boolean, userID: String?): Boolean = gateOpen && !deleted && !userID.isNullOrEmpty()

    /**
     * 맥락 그룹 고르기(인계 §2 '그룹 맥락' · 아이폰 2-2 (b)). [opened] = 연 자리의 그룹(1:1 머리는 null). [absent] = board 를 받았는데 이 사람이 없던 그룹.
     * - 연 그룹이 있고 [absent] 가 아니면 그 그룹.
     * - 아니면 다시 고른다: ① 지금 탭 board(고른 그룹)에 이 사람이 있으면 그 그룹 ② 디렉터리 겹침 중 고른 그룹 ③ 내 그룹 순서로 겹치는 첫 그룹.
     *   디렉터리를 아직 못 받았으면 [PersonProfileContext.Pending](이 시트가 부른 받기가 실패했으면 [PersonProfileContext.Failed] — 지어내지 않는다).
     */
    fun context(
        opened: String?,
        absent: Set<String>,
        selectedGroupID: String?,
        myGroupIDs: List<String>,
        directoryTeamIDs: Set<String>?,
        directoryFailed: Boolean,
        nowBoardGroupID: String? = null,
        nowBoardHasPerson: Boolean = false,
    ): PersonProfileContext {
        val gone = absent.map { it.lowercase() }.toSet()
        if (opened != null && opened.lowercase() !in gone) return PersonProfileContext.Group(opened)
        val mine = myGroupIDs.filter { it.lowercase() !in gone }
        if (nowBoardHasPerson && nowBoardGroupID != null) {
            mine.firstOrNull { sameID(it, nowBoardGroupID) }?.let { return PersonProfileContext.Group(it) }
        }
        val directory = directoryTeamIDs?.map { it.lowercase() }?.toSet()
            ?: return if (directoryFailed) PersonProfileContext.Failed else PersonProfileContext.Pending
        val overlap = mine.filter { it.lowercase() in directory }
        val pick = overlap.firstOrNull { sameID(it, selectedGroupID) } ?: overlap.firstOrNull()
        return pick?.let { PersonProfileContext.Group(it) } ?: PersonProfileContext.Outside
    }

    /** 내가 차단했나: 막 차단함 → 차단 · 목록을 받았으면 목록 · 받기에 실패했으면 막 차단한 사람만으로 · 그 밖(받는 중 · 아직)은 모름(null). */
    fun blocked(userID: String, blocks: PersonProfileBlocks): Boolean? {
        val id = userID.lowercase()
        if (blocks.hiddenIDs.any { it.lowercase() == id }) return true
        if (blocks.loaded && !blocks.loading) return blocks.blockedIDs.any { it.lowercase() == id }
        if (blocks.failed && !blocks.loading) return false
        return null
    }

    /** 근무 줄 축(board 줄이 있을 때). */
    fun work(member: TeamMemberStatus, presenceAt: SwiftDate): PersonProfileWork = when {
        !member.workVisible || member.suspended -> PersonProfileWork.Hidden
        member.status != WorkStatus.working -> PersonProfileWork.Resting
        NowTimeMath.isStale(member, presenceAt) -> PersonProfileWork.Stale
        else -> PersonProfileWork.Working
    }

    fun stage(work: PersonProfileWork?): PersonProfileStage = when (work) {
        PersonProfileWork.Working -> PersonProfileStage.Working
        PersonProfileWork.Stale -> PersonProfileStage.Lost
        PersonProfileWork.Resting -> PersonProfileStage.Resting
        PersonProfileWork.Hidden, null -> PersonProfileStage.Quiet
    }

    /** "N위" = `rank`(없으면 정렬한 차례), "M명 중" = 받은 줄 수. 줄에 없으면 null(칸을 뺀다). */
    fun rank(userID: String, rows: List<PersonRankRow>): PersonProfileRankTile.Shown? {
        val ordered = rows.withIndex().sortedWith(compareBy({ it.value.rank ?: Long.MAX_VALUE }, { it.index })).map { it.value }
        val index = ordered.indexOfFirst { sameID(it.person.userId, userID) }
        if (index < 0) return null
        return PersonProfileRankTile.Shown((ordered[index].rank ?: (index + 1).toLong()).toInt(), ordered.size)
    }

    /** 주간 목표 막대: 시간 → 초(`maxOf(1, 시간) * 3600`). 목표를 모르면 null. */
    fun goal(weekSeconds: Int, goalHours: Long?): TeamWeeklyGoal? =
        goalHours?.let { TeamWeeklyGoal(weekSeconds.toLong(), maxOf(1L, it) * 3600L) }

    /** 같이 있는 그룹 = (디렉터리 team id ∪ 맥락 그룹) ∩ 내 그룹. 맥락 그룹을 맨 앞에, 나머지는 내 그룹 순서. */
    fun sharedGroups(contextGroupID: String?, directoryTeamIDs: Set<String>?, myGroups: List<PersonProfileMyGroup>): List<PersonProfileSharedGroup> {
        val ids = (directoryTeamIDs.orEmpty() + listOfNotNull(contextGroupID)).map { it.lowercase() }.toSet()
        val shared = myGroups.filter { it.teamID.lowercase() in ids }
        val (first, rest) = shared.partition { sameID(it.teamID, contextGroupID) }
        return (first + rest).map { PersonProfileSharedGroup(it.teamID, GroupManageText.displayName(it.name), sameID(it.teamID, contextGroupID), it.photoPath) }
    }

    fun model(input: PersonProfileInput): PersonProfileModel {
        val opens = opens(input.gateOpen, input.deleted, input.userID)
        val isMe = sameID(input.userID, input.myUserID)
        val blocked = blocked(input.userID, input.blocks)
        val context = input.context
        val contextID = (context as? PersonProfileContext.Group)?.teamID
        val contextGroup = contextID?.let { id -> input.myGroups.firstOrNull { sameID(it.teamID, id) } }
        val load = when (context) {
            is PersonProfileContext.Group -> input.boardLoad
            PersonProfileContext.Pending -> PersonProfileLoad.Loading
            PersonProfileContext.Failed -> PersonProfileLoad.Failed
            PersonProfileContext.Outside -> PersonProfileLoad.Loaded
        }
        // 받았는데 그 사람이 없는 순간(다시 고르기 직전)은 받는 중과 같다 — 시트가 맥락을 다시 고른다.
        val member = if (context is PersonProfileContext.Group && load == PersonProfileLoad.Loaded) input.member else null
        val waiting = load == PersonProfileLoad.Loading || (context is PersonProfileContext.Group && load == PersonProfileLoad.Loaded && member == null)
        val failed = !waiting && load == PersonProfileLoad.Failed
        val messageButton = if (input.origin == PersonProfileOrigin.Conversation) PersonProfileMainButton.CloseOnly else PersonProfileMainButton.Message
        val normalMenu = listOf(PersonProfileMenuItem.Report, PersonProfileMenuItem.Block, PersonProfileMenuItem.ReportAndBlock)
        val presenceAt = input.presenceAt ?: input.now

        val shape = when {
            isMe -> PersonProfileShape.Me
            waiting -> PersonProfileShape.Loading
            failed -> PersonProfileShape.Failed
            member?.suspended == true -> PersonProfileShape.Suspended
            blocked == true -> PersonProfileShape.Blocked
            context is PersonProfileContext.Outside -> PersonProfileShape.Outside
            else -> PersonProfileShape.Normal
        }
        // 근무 줄 축은 나 · 보통만(board 줄이 있을 때).
        val work = if (member != null && (shape == PersonProfileShape.Me || shape == PersonProfileShape.Normal)) work(member, presenceAt) else null
        val showsWorkDetails = work != null && work != PersonProfileWork.Hidden
        val myHidden = shape == PersonProfileShape.Me && contextGroup?.showWork == false

        val tiles = if (showsWorkDetails && !myHidden && member != null) {
            val fetchedAt = input.fetchedAt ?: input.now
            val today = NowTimeMath.todaySeconds(member, fetchedAt, input.now, presenceAt)
            val week = NowTimeMath.weekSeconds(member, fetchedAt, input.now, presenceAt)
            val goal = goal(week, input.goalHours)
            val rank = when (input.rankLoad) {
                PersonProfileLoad.Loading -> PersonProfileRankTile.Loading
                PersonProfileLoad.Failed -> null
                PersonProfileLoad.Loaded -> rank(input.userID, input.rankRows)
            }
            PersonProfileTiles(today, week, goal?.progress, goal?.isComplete == true, rank)
        } else null

        val workLine = when (work) {
            PersonProfileWork.Working -> PersonProfileText.workingLine(NowTimeMath.elapsedSeconds(member!!, input.now, presenceAt))
            PersonProfileWork.Stale -> NowText.connectionLost
            PersonProfileWork.Resting -> NowText.teamRosterResting
            PersonProfileWork.Hidden, null -> null
        }

        // 보이는 칸: 나 · 보통은 board 값. 받는 중 · 실패는 연 자리가 넘긴 이름 · 얼굴. 정지 · 차단 · 같은 그룹 아님은 이름 · 캐릭터만(사진 없음 — 아이폰과 같다).
        val rich = shape == PersonProfileShape.Me || shape == PersonProfileShape.Normal
        val name = member?.name?.takeIf { it.isNotEmpty() } ?: input.fallbackName
        val avatar = when (shape) {
            PersonProfileShape.Me, PersonProfileShape.Normal -> member?.avatarURL?.absoluteString
            // 내가 차단한 사람은 받는 중 · 실패에서도 사진을 보이지 않는다(차단 모양과 같게 — 검토 D).
            PersonProfileShape.Loading, PersonProfileShape.Failed -> if (blocked == true) null else input.fallbackAvatarURL
            PersonProfileShape.Suspended, PersonProfileShape.Blocked, PersonProfileShape.Outside -> null
        }
        // 근무 숨김이면 '보이기 끔'만 상태메시지를 보인다 — 서로 차단한 사이는 사람 목록(디렉터리)에서 빠지므로 디렉터리에 있을 때만(인계 §6-1).
        val statusMessage = if (rich && member != null && (work != PersonProfileWork.Hidden || isMe || input.inDirectory == true)) {
            StatusMessage.display(member.statusMessage)
        } else null
        val tag = when (shape) {
            PersonProfileShape.Suspended -> PersonProfileTag.Suspended
            PersonProfileShape.Blocked -> PersonProfileTag.Blocked
            PersonProfileShape.Failed -> if (blocked == true) PersonProfileTag.Blocked else null
            else -> null
        }

        val (main, mainEnabled) = when (shape) {
            PersonProfileShape.Me -> PersonProfileMainButton.EditProfile to true
            PersonProfileShape.Loading -> messageButton to false
            PersonProfileShape.Failed -> if (blocked == true) PersonProfileMainButton.None to false else messageButton to (blocked == false)
            PersonProfileShape.Suspended, PersonProfileShape.Blocked -> PersonProfileMainButton.None to false
            PersonProfileShape.Outside ->
                if (input.origin == PersonProfileOrigin.Conversation) PersonProfileMainButton.CloseOnly to true else PersonProfileMainButton.None to false
            PersonProfileShape.Normal -> messageButton to (blocked == false)
        }
        val menu = when (shape) {
            PersonProfileShape.Me -> emptyList()
            PersonProfileShape.Loading -> normalMenu
            PersonProfileShape.Failed -> if (blocked == true) listOf(PersonProfileMenuItem.Unblock) else normalMenu
            // 정지됐고 내가 이미 차단한 사람은 [차단 해제]만(꺼진 [차단]만 남지 않게 — 검토 D).
            PersonProfileShape.Suspended, PersonProfileShape.Outside ->
                if (blocked == true) listOf(PersonProfileMenuItem.Unblock) else listOf(PersonProfileMenuItem.Block)
            PersonProfileShape.Blocked -> listOf(PersonProfileMenuItem.Unblock)
            PersonProfileShape.Normal -> normalMenu
        }
        val menuEnabled = when (shape) {
            PersonProfileShape.Me, PersonProfileShape.Loading -> false
            PersonProfileShape.Blocked -> !input.unblocking
            PersonProfileShape.Failed, PersonProfileShape.Suspended, PersonProfileShape.Outside ->
                if (blocked == true) !input.unblocking else blocked == false
            else -> blocked == false
        }

        return PersonProfileModel(
            opens = opens,
            shape = shape,
            name = name,
            avatarURL = avatar,
            characterID = member?.character ?: input.fallbackCharacter,
            stage = stage(work),
            role = if (rich) member?.role else null,
            center = if (rich) member?.center else null,
            focused = rich && (member?.focusMode == true || input.focusedElsewhere),
            tag = tag,
            statusMessage = statusMessage,
            work = work,
            workLine = workLine,
            tiles = tiles,
            myWorkHiddenLine = if (myHidden && member != null) PersonProfileText.myWorkHidden else null,
            loadingLine = shape == PersonProfileShape.Loading || (shape == PersonProfileShape.Me && waiting),
            retryLine = shape == PersonProfileShape.Failed || (shape == PersonProfileShape.Me && failed),
            contextGroupName = contextGroup?.name,
            sharedGroups = if (shape == PersonProfileShape.Normal) sharedGroups(contextID, input.directoryTeamIDs, input.myGroups) else emptyList(),
            mainButton = main,
            mainEnabled = mainEnabled,
            menu = menu,
            menuEnabled = menuEnabled,
        )
    }
}
