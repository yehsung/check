// 원본: Sources/CheckMobileKit/Now/NowModels.swift @ 1b8260d
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.rules.text.Graphemes
import com.yehsung.aingcheck.core.rules.todo.TodoRules
import com.yehsung.aingcheck.core.stores.messages.MessagesTime
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.models.MemberPresence
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import com.yehsung.aingcheck.core.wire.models.swiftInt
import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.toLocalDateTime

// 지금 탭의 값·순수 계산·문구(SPEC-ios §3.2). 화면 없이 값으로 검증한다.

/** 새 버전 안내 한 줄의 표시 규칙(원본: Sources/CheckMobileKit/Now/NowModels.swift:9-19 @ 1a5eeca6). 차단(`minBuild`)과 따로 논다 — 이 줄은 막지 않고 알리기만 한다. */
object NowUpdateNoticeRule {
    /**
     * 서버 최신 빌드가 이 빌드보다 높고, 그 빌드를 아직 닫지 않았을 때만 보인다.
     * 최신 빌드가 null(`client_release` 를 못 받음)이면 모르는 것이라 안 보인다. 이 빌드가 더 높으면(내부 시험판이 앞선 경우) 안 보인다.
     * 닫은 값과 비교는 같음뿐이다: 더 새 빌드가 나오면 닫은 기록과 달라져 다시 뜬다.
     */
    fun isVisible(latestBuild: Long?, currentBuild: Long, dismissedBuild: Long?): Boolean {
        if (latestBuild == null || latestBuild <= currentBuild) return false
        return dismissedBuild != latestBuild
    }
}

/** 지금 탭 문구. 맥과 뜻이 같은 문장은 맥 글자 그대로 옮겼다. */
object NowText {
    const val title = "지금"

    const val updateNoticeTitle = "새 버전이 나왔어요"
    const val updateNoticeAction = "업데이트"

    /** 닫기(X)의 톡백 이름. 눈에 보이는 글자는 없다. */
    const val updateNoticeDismiss = "새 버전 안내 닫기"

    const val workingOnMac = "맥에서 근무 중"
    const val workingOnPhone = "폰에서 근무 중"
    /** Windows 앱은 어디서나 'PC' 라 부른다(사용자 결정 2026-10-30). */
    const val workingOnWindows = "PC에서 근무 중"
    const val working = "근무 중"
    const val notWorking = "근무 안 함"
    fun sessionSince(time: String): String = "이번 세션 ${time}부터"
    const val offSubtitle = "오늘 누적"
    const val staleSubtitle = "연결 끊김 · 마지막 신호에서 멈췄어요"
    const val weekPrefix = "이번 주"
    fun goalSuffix(hours: Int): String = "/ ${hours}시간"
    const val connectionLost = "연결 끊김"
    const val todayLabel = "오늘 누적"
    const val noTeamTitle = "팀에 속해 있지 않아요"
    const val noTeamBody = "팀 코드로 합류하거나 새 팀을 만들면 근무 시간과 주간 목표가 여기에 보여요"

    /**
     * 〔판 10 · WP-13〕 그룹 화면 문이 닫힌 동안 받은 초대 링크(팀이 있을 때 — A-30 · 계약 ◇39 '곧 열려요' 중립 한 줄).
     * 〔WP-19〕 문이 닫힌 동안에만 서는 줄이라 '그룹' 낱말을 쓰지 않는다(DV-09 — legacy 는 판 9 낱말).
     */
    const val inviteLinkSoon = "초대 링크는 곧 열려요"
    const val loadFailed = "지금 상태를 불러오지 못했어요. 아래로 당겨 다시 시도해 주세요"
    const val networkFailed = MobileLoadText.checkConnection

    const val goalEdit = "주간 목표 수정"
    const val goalSheetTitle = "주간 목표"
    const val goalStepperLabel = "1인당 주간 목표"
    const val goalExplain = "팀 전체의 1인당 목표가 함께 바뀌어요. 팀원 누구나 바꿀 수 있어요."
    const val goalSave = "목표 저장"
    const val goalSaved = "주간 목표 변경됨"
    const val goalFailed = "목표 변경 실패"
    const val close = "닫기"

    const val todoTitle = "오늘 할 일"
    const val todoPlaceholder = "할 일 추가"
    const val todoEditPlaceholder = "할 일 수정"
    const val todoAdd = "추가"
    const val todoEmptyTitle = "오늘 할 일이 비어 있어요"
    const val todoEmptyHint = "위 칸에 적고 완료를 누르면 추가돼요"
    const val todoDeleted = "삭제됨"
    const val todoUndo = "되돌리기"
    const val todoMarkDone = "완료로 표시"
    const val todoMarkUndone = "완료 취소"
    const val todoDelete = "삭제"
    const val todoEdit = "수정"
    fun todoOldSection(count: Int): String = "오래된 항목 ($count)"
    const val todoOldTitle = "오래된 항목"
    fun todoRemaining(count: Int): String = "남은 ${count}개"
    fun todoCounter(current: Int): String = "$current/${TodoRules.maxTitleLength}"

    const val statusUnavailableTitle = "내 상태를 불러오지 못했어요"
    const val workingUnavailable = "근무 중인 사람을 불러오지 못했어요"
    const val retry = MobileLoadText.retry

    /** 머리글. 모를 때(null)는 숫자를 숨긴다 — 불러오지 못했는데 "0"이면 아무도 일하지 않는다는 말이 된다. */
    fun workingTitle(count: Int?): String = if (count == null) "지금 근무 중" else "지금 근무 중 $count"
    const val ourTeam = "우리 팀"
    const val otherTeams = "다른 팀"
    const val workingEmpty = "지금 근무 중인 사람이 없어요"
    fun peopleCount(count: Int): String = "${count}명"
    // 우리 팀 전체 명단(원본: Sources/CheckMobileKit/Now/NowTeamRoster.swift:24 @ 23b91326).
    const val teamRosterSeeAll = "전체 보기"
    /** 우리 팀 묶음이 없는 자리(우리 팀에 근무 중인 사람이 없다)의 절 머리 링크 — "우리 팀" 줄이 없어 무엇의 전체인지 글자로 말한다. */
    const val teamRosterSeeAllInHeader = "우리 팀 전체 보기"
    const val teamRosterWorking = "근무 중"
    const val teamRosterResting = "쉬는 중"
    /** 〔판 10 · WP-22〕 정지된 다른 그룹원 줄의 꼬리표(그룹 관리 명단과 같은 글자 — group 모드 현황에만 온다). */
    const val teamRosterSuspended = com.yehsung.aingcheck.core.stores.groups.GroupManageText.suspendedMember
    /** 서버가 이름을 안 줬을 때(코어 `assembleTeamStatuses` 의 폴백과 같은 글자). */
    const val teamMemberFallbackName = "팀원"
    const val teamRosterEmpty = "아직 명단에 보일 팀원이 없어요"
    const val teamRosterUnavailable = "팀 명단을 불러오지 못했어요"

    // 〔판 10 · WP-19〕 글자 규칙(대표 DV-09): 그룹 화면 문이 열렸으면([group] = `ServerGateState.groupWording`) '그룹' 낱말, 닫힌 동안(legacy)은
    // 위 판 9 글자 그대로. 맥(`groupWording`) · 아이폰 1.0.20 · 위젯('이 그룹 · 다른 그룹')과 같은 낱말.

    /** 고른 그룹 묶음 · 명단 머리(그룹 이름을 모를 때의 자리 — 위젯 [이 그룹] 과 같은 말). */
    const val thisGroup = "이 그룹"
    fun ourLabel(group: Boolean): String = if (group) thisGroup else ourTeam
    fun rosterSeeAllInHeader(group: Boolean): String = if (group) "$thisGroup 전체 보기" else teamRosterSeeAllInHeader
    fun memberFallbackName(group: Boolean): String = if (group) "그룹원" else teamMemberFallbackName
    fun rosterEmpty(group: Boolean): String = if (group) "아직 명단에 보일 그룹원이 없어요" else teamRosterEmpty
    fun rosterUnavailable(group: Boolean): String = if (group) "그룹 명단을 불러오지 못했어요" else teamRosterUnavailable
    const val teamRosterNoTeamBody = "지금 탭에서 팀 코드로 합류하거나 새 팀을 만들 수 있어요"
    /** "아잉 데모팀 · 1인당 주 40시간". */
    fun teamRosterSummary(teamName: String?, goalHours: Int): String {
        val goal = "1인당 주 ${goalHours}시간"
        return if (teamName.isNullOrEmpty()) goal else "$teamName · $goal"
    }
    /** 줄 오른쪽 "주 24시간 48분"(맥 `primaryDetail` 의 "주 N시간"과 같은 말). */
    fun teamRosterWeek(seconds: Int): String = "주 ${NowFormat.hoursMinutesText(seconds)}"
    const val teamRosterJustStarted = "방금 시작했어요"
    /** 근무 중인 줄 부제 "지금 3시간 20분째". 1분이 안 됐으면 "0분째"라 하지 않는다. */
    fun teamRosterElapsed(seconds: Int): String =
        if (seconds < 60) teamRosterJustStarted else "지금 ${NowFormat.hoursMinutesText(seconds)}째"
    /** 팀 만든 직후 참여코드 카드의 닫기(맥 `CreatedTeamCodeCard` — 제목 · 안내 · 복사는 가입 화면 글자 `SignUpText`). */
    const val createdTeamConfirm = "확인"
    const val workingFooter = "근무는 맥·PC나 이 탭 맨 위 버튼으로 시작하고 끝내요"
    const val workingFooterMacOnly = "근무 시작과 종료는 맥 앱에서 해요"
    fun staleLastSeen(relative: String?): String = if (relative == null) connectionLost else "$connectionLost · 마지막 확인 $relative"
    fun talkTo(name: String): String = "${name}에게 말 걸기"

    fun expandedSubtitle(date: String, teamName: String?): String = if (teamName.isNullOrEmpty()) date else "$date · $teamName"
    fun collapsedSubtitle(clock: String, percent: Int): String = "$clock · 이번 주 $percent%"

    const val workStart = "근무 시작"
    const val workStop = "근무 종료"
    const val workStopConfirmTitle = "근무를 끝낼까요?"
    fun workStopConfirmMessage(origin: NowWorkOrigin): String = when (origin) {
        NowWorkOrigin.mac -> "맥에서 연 근무도 지금 끝나요. 지금까지의 시간은 그대로 기록돼요."
        NowWorkOrigin.windows -> "PC에서 연 근무도 지금 끝나요. 지금까지의 시간은 그대로 기록돼요."
        NowWorkOrigin.phone, NowWorkOrigin.unknown -> "지금까지의 시간은 그대로 기록돼요."
    }
    const val workStarted = "근무를 시작했어요"
    const val workStopped = "근무를 끝냈어요"
    const val alreadyWorking = "이미 근무 중이에요"
    const val alreadyWorkingOnMac = "이미 맥에서 근무 중이에요"
    const val alreadyStopped = "이미 근무가 끝나 있어요"
    const val workChanged = "근무 상태가 바뀌었어요. 다시 확인해 주세요"
    const val startFailed = "근무를 시작하지 못했어요. 잠시 후 다시 시도해 주세요"
    const val stopFailed = "근무를 끝내지 못했어요. 잠시 후 다시 시도해 주세요"
    const val workUnavailable = "지금은 폰에서 근무를 시작할 수 없어요"
    const val workNeedsTeam = "팀에 들어가면 근무를 시작할 수 있어요"

    /** 〔WP-19〕 서버가 '소속 없음'으로 근무 시작을 거절했다 — 그룹 화면 문이 열렸으면 '그룹' 낱말(DV-09), 아니면 판 9 글자. */
    fun workNeeds(group: Boolean): String = if (group) "그룹에 들어가면 근무를 시작할 수 있어요" else workNeedsTeam
    fun phoneWorkCaption(checkAfterSeconds: Int?): String =
        "폰을 잠가도 근무는 이어져요 · ${NowFormat.hoursMinutesText(checkAfterSeconds ?: 9_000)} 동안 앱을 안 열면 확인 알림을 보내요"
    const val macWorkCaption = "맥에서 연 근무예요 · 여기서 끝낼 수도 있어요"
    const val pcWorkCaption = "PC에서 연 근무예요 · 여기서 끝낼 수도 있어요"
    const val pushOffWarning = "알림이 꺼져 있어 확인 알림 없이 근무가 끝날 수 있어요"

    /** 〔판 16 · 12-18 24번 · #d_No2YTDbLRzGz〕 앱 알림은 켜져 있는데 '근무 확인' 알림 종류만 꺼졌다(안드로이드 채널) — 같은 경고 자리 한 줄. */
    const val workCheckOffWarning = "확인 알림이 꺼져 있어 근무가 저절로 끝날 수 있어요"

    /** 〔판 16 · 12-18 2번 · #d_xFMCxcpAnMct〕 '아직 근무 중이에요?'에 답하는 신호를 끝내 못 보냈다(다시 보내기는 계속 — 아이폰과 같은 글). */
    const val workCheckUnsent = "근무 확인을 보내지 못했어요. 연결되면 다시 보낼게요"

    /** 〔B4〕 설정 '근무' 묶음 머리(폰). 주간 목표 줄이 있으면 이 묶음 안에 선다. */
    const val settingsWorkSection = "근무"

    /**
     * 〔B4〕 설정 '근무' 묶음 설명 줄(폰 — 지금 탭 근무 단추 아래에서 옮겼다). 확인 알림까지의 시간은 서버 값이라(근무 중에만 안다) 숫자를 쓰지 않는다.
     */
    val settingsWorkFooter: List<String> = listOf(
        "폰에서 연 근무는 폰을 잠가도 이어지고, 앱을 오래 열지 않으면 확인 알림을 보내요",
        "맥 · PC에서 연 근무도 지금 탭에서 끝낼 수 있어요",
    )
    /**
     * 〔판 16 · 12-18 기능 조사 13번 · #d_MUNlmJyt8KUW〕 근무가 저절로 끝난 '언제 · 왜' 한 줄(지금 탭 근무 단추 아래 — 근무 안 함일 때만).
     * 글은 서버 계약(맥 0.4.8 WorkEndNote) 그대로 · 모르는 까닭은 아이폰과 같게 '…에 근무가 저절로 끝났어요'로 접는다.
     */
    fun autoEnded(reason: String, time: String): String = when (reason) {
        "sleep" -> "잠자기로 ${time}에 자동 종료됐어요"
        "away" -> "자리 비움으로 ${time}에 자동 종료됐어요"
        "long_session" -> "장시간 미확인으로 ${time}에 자동 종료됐어요"
        "abandoned" -> "연결이 끊겨 ${time}에 자동 종료됐어요"
        "phone_no_reply" -> "확인 알림에 답이 없어 ${time}에 자동 종료됐어요"
        else -> "${time}에 근무가 저절로 끝났어요"
    }

    fun idleClosed(time: String?): String =
        if (time == null) "앱을 오래 열지 않아 근무를 끝냈어요" else "앱을 오래 열지 않아 ${time}에 근무를 끝냈어요"

    /** 〔판 16 · 12-18 20번 · #d_vnQh4V5j2mGO〕 든 그룹 없이 가입 요청이 살아 있으면 개인 카드 맨 위 한 줄(아이폰과 같은 글). */
    fun pendingJoin(name: String, others: Int): String =
        if (others <= 0) "$name 그룹 승인 기다리는 중" else "$name 그룹 외 ${others}곳 승인 기다리는 중"

    /** 요청한 그룹 이름을 하나도 모를 때(아이폰이 정한 글). */
    fun pendingJoinUnnamed(count: Int): String = "그룹 ${count}곳 승인 기다리는 중"

    // ---------------------------------------------------------------- 〔판 10 · WP-06〕 그룹 모드(B안 — layout-B.md)

    /** 5분 안에 다시 시작해 서버가 같은 세션을 되열었다(계약 §8 #3 · `resumed:true`) — 시간은 처음 시작부터 이어 센다.
     *  글은 아이폰 `NowText.workResumed`(0e30cf38) · 맥 0.3.89 `quickResumeNotice` 와 같다. */
    const val workResumed = "방금 끝낸 근무에 이어서 기록해요"

    /** 근무 중 목록 둘째 묶음 머리(내 다른 그룹 사람 — `app_user_directory`). 첫 묶음 머리는 고른 그룹 이름이다. */
    const val otherGroups = "내 다른 그룹"

    /** 고른 그룹 이름을 모를 때(서버가 비웠다 — 운영자가 가린 이름 등). */
    const val unnamedGroup = "이름 없는 그룹"

    /** 목표 없는 내 카드(개인 — PR-04)의 이번 주 줄 "이번 주 24.8시간". */
    fun weekLineNoGoal(weekSeconds: Int): String = "이번 주 ${NowFormat.hoursOneDecimal(weekSeconds)}시간"

    /** 상태 카드 목표 머리 "주말 스터디 목표 · 1인당 주 20시간"(B안 그림 ①). */
    fun groupGoalCaption(groupName: String, goalHours: Int): String = "$groupName 목표 · 1인당 주 ${goalHours}시간"

    /** 주간 목표 시트 안내(group — 그룹장·부그룹장만 · 그룹 전체 1인당). */
    const val goalExplainGroup = "그룹 전체의 1인당 목표가 함께 바뀌어요. 그룹장·부그룹장만 바꿀 수 있어요."

    /** 서버가 목표 바꾸기를 거절했다(`forbidden` — 역할이 바뀌었을 수 있어 소속을 다시 읽는다). */
    const val goalForbidden = "그룹장·부그룹장만 바꿀 수 있어요"

    // ---- 그룹 고르기 칩 · 고른 그룹 카드 · 개인 안내 카드 ----

    /** 그룹이 없는 사람의 칩(고른 채로만 — 그룹이 있으면 이 칩은 없다, B안 보완). */
    const val personalChip = "개인"
    const val addGroupChip = "그룹"
    const val addGroupChipLabel = "그룹 더하기"
    /** 〔다음 판〕 카드 그룹 이름(▾) 단추의 누르기 설명(TalkBack — 아이폰 `GroupsText.pickerHint`). */
    const val pickerHint = "그룹 바꾸기"

    /** 칩 톡백 "호두 연구소, 안 읽은 대화 12개". */
    fun groupChipSpoken(name: String, unread: Long): String = if (unread > 0) "$name, 안 읽은 대화 ${unread}개" else name

    const val personalGuideTitle = "그룹에 들면 같이 일하는 사람이 여기 보여요"
    const val personalGuideBody = "근무 · 할 일 · 게임은 그룹 없이도 그대로 돼요"
    const val personalGuideCreate = "만들기"
    const val personalGuideFind = "찾기"
    const val personalGuideCode = "코드"

    const val roleOwner = "그룹장"
    const val roleDeputy = "부그룹장"
    const val adminManaged = "운영자 관리"
    const val visibilityPublic = "공개"
    const val visibilityPrivate = "비공개"

    /** 고른 그룹 카드 둘째 줄 "6명 · 공개 · 그룹 평균 15시간 40분". 평균을 모르면 뺀다. */
    fun groupCardSummary(memberCount: Long?, visibility: String?, averageSeconds: Int?): String = listOfNotNull(
        memberCount?.let { "${it}명" },
        visibility,
        averageSeconds?.let { "그룹 평균 ${NowFormat.hoursMinutesText(it)}" },
    ).joinToString(" · ")

    /** 카드 셋째 줄 "3명 근무 중". */
    fun groupWorkingCount(count: Int): String = "${count}명 근무 중"
    const val groupNobodyWorking = "지금 근무 중인 사람이 없어요"
    /** [대화방 n] 은 WP-12 `TeamChatEntryButton`(TeamChatText.entryButton) · [초대] 는 초대 시트(WP-08 — 공유 글은 GroupManageText.shareText). */
    const val groupInviteButton = "초대"

    /** 그룹 한 줄 알림(나가게 됐어요 · 나왔어요 · 해산했어요)의 닫기 X(톡백). */
    const val groupNoticeDismiss = "알림 닫기"
    const val groupRankingButton = "순위"
    const val groupSettings = "그룹 설정"
    fun groupOpenDetail(name: String): String = "$name 그룹 화면 열기"
}

/**
 * 내 열린 근무를 어디서 열었는가(서버 `work_phone_*` 응답의 origin). 팀 상태 GET 에는 이 칸이 없다.
 * `windows` — 서버(B M3 ③)가 Windows 앱이 연 근무에 싣는 값(G §8-1 D:675 · §8-7 W2-f, 조정자 패치 W2-f 0003). 옛 iOS 는 모르는 값을
 * `.mac` 으로 접지만 Android 는 제 갈래로 읽는다. 이 빌드가 모르는 값은 W2-f `PhoneWorkController.originOf` 가 mac 으로 접는다.
 */
enum class NowWorkOrigin(val rawValue: String) {
    phone("phone"), mac("mac"), windows("windows"),

    /** 아직 모른다(생존 신호 응답 전) — "근무 중"으로만 말한다. */
    unknown("unknown"),
    ;

    companion object {
        /**
         * 서버 출처 글자(`work_phone_*` 의 origin · 〔판 10〕 `my_work_state.open_session.source`) → 출처. 이 빌드가 아는 값(센티넬 `unknown` 빼고)은
         * 그 출처로, 그 밖(모르는 값 · 없음 · 대소문자가 다른 글자 · `"unknown"` 글자)은 **mac** 으로 접는다 — 이 폰이 연 근무가 아니라는 뜻이다
         * (W2-f `PhoneWorkController.originOf` 가 이 함수 하나를 쓴다).
         */
        fun fromServer(raw: String?): NowWorkOrigin = entries.firstOrNull { it != unknown && it.rawValue == raw } ?: mac
    }
}

/** 폰 RPC 가 알려 준 내 열린 세션(시작 · touch 응답). 값은 폰 근무 갈래(W2-f `NowStorePhoneWork`)가 채운다. */
data class NowPhoneSession(
    /** 열린 행 id(소문자). */
    val id: String,
    val origin: NowWorkOrigin,
    val checkAt: SwiftDate? = null,
    val checkAfterSeconds: Int? = null,
) {
    /**
     * 〔판 16 · 12-18 기능 조사 5번 · #d_MLDlyb896lxD〕 폰이 연 근무가 늦어도 끝나는 때 — 다음 확인 시각 + 10분(서버가 그때 답 없는 근무를 닫는다).
     * 위젯이 이 시각에서 센 시간을 멈춘다(아이폰 `NowPhoneSession.latestEnd` 와 같은 값). 폰이 연 근무가 아니거나 확인 시각을 모르면 null.
     */
    val latestEnd: SwiftDate?
        get() = if (origin == NowWorkOrigin.phone) checkAt?.addingTimeInterval(CHECK_GRACE_SECONDS) else null

    companion object {
        const val CHECK_GRACE_SECONDS: Double = 600.0
    }
}

/**
 * `fetchOwnMembership` 의 결과(주 팀 하나). 〔판 10 · WP-06〕 group 모드에서는 **고른 그룹**(세션 프로필 `team_mine` 줄)에서 만든다 —
 * [role] 은 열린 낱말(`GroupRole.resolve` 를 지난 값), [adminManaged] = 운영자 관리 그룹(목표 연필 · 초대 없음). legacy 는 늘 false.
 */
data class NowMembership(val teamID: String, val teamName: String, val goalHours: Int, val role: String, val adminManaged: Boolean = false)

/**
 * 내 상태 카드 한 장의 값(시각 `now` 기준 — 화면이 1초마다 다시 만든다).
 * 〔판 10 · WP-06〕 [hasGoal] = false 면 목표 없는 카드(개인 — PR-04): 화면은 목표 고리·%·막대를 그리지 않고 [weekLine] 은 시간만 말한다.
 * 그때 [goalHours] 는 0 이다(목표 계산 값은 쓰지 않는다).
 */
data class NowMyCard(
    val isWorking: Boolean,
    val isStale: Boolean,
    val sessionStartedAt: SwiftDate?,
    val todaySeconds: Int,
    val weekSeconds: Int,
    val goalHours: Int,
    val origin: NowWorkOrigin = NowWorkOrigin.unknown,
    val hasGoal: Boolean = true,
) {
    val goalSeconds: Int get() = maxOf(1, goalHours) * 3600

    val stateText: String
        get() {
            if (!isWorking) return NowText.notWorking
            return when (origin) {
                NowWorkOrigin.phone -> NowText.workingOnPhone
                NowWorkOrigin.mac -> NowText.workingOnMac
                NowWorkOrigin.windows -> NowText.workingOnWindows
                NowWorkOrigin.unknown -> NowText.working
            }
        }
    val progress: Double get() = TeamWeeklyGoal(weekSeconds.toLong(), goalSeconds.toLong()).progress
    val isGoalComplete: Boolean get() = weekSeconds >= goalSeconds
    val percent: Int get() = NowFormat.percent(weekSeconds, goalSeconds)

    /** "이번 주 24.8시간 · 목표 40시간 · 62%". 목표 없는 카드는 "이번 주 24.8시간". */
    val weekLine: String
        get() = if (!hasGoal) NowText.weekLineNoGoal(weekSeconds) else "이번 주 ${NowFormat.hoursOneDecimal(weekSeconds)}시간 · 목표 ${goalHours}시간 · $percent%"
}

/** "지금 근무 중" 한 줄. 우리 팀은 경과 시간이 있고, 다른 팀은 근무 여부만 있다. */
data class NowWorkingPerson(
    val id: String,
    val name: String,
    val avatarURL: SwiftURL?,
    /** 센터 서버값(표시는 `CenterLabel` 한 곳). */
    val center: String?,
    val isTeammate: Boolean,
    val startedAt: SwiftDate?,
    val elapsedSeconds: Int?,
    val isStale: Boolean,
    val lastSeenAt: SwiftDate? = null,
    /** 상태메시지 — 이미 `StatusMessage.display` 를 지난 값(null = 줄을 그리지 않는다). */
    val statusMessage: String? = null,
    /** 줄이 실은 착용 캐릭터(사진이 없을 때 얼굴 힌트 — 캐릭터 표가 오기 전에도 이니셜이 아니게). 다른 그룹 줄은 null. */
    val character: String? = null,
)

/**
 * 폰이 세는 오늘·이번 주(서버 세션 시각 기준). **오늘은 KST 자정으로 자른다.**
 * 신호 끊김 판정 시각 `presenceAt` 은 화면 시각 `now` 와 따로 받는다(스토어가 고른다 — `NowStore.presenceJudgedAt`).
 */
object NowTimeMath {
    fun todaySeconds(member: TeamMemberStatus, fetchedAt: SwiftDate, now: SwiftDate, presenceAt: SwiftDate? = null): Int {
        val dayStart = TeamWeeklyGoal.koreanDayStart(now)
        val closed = if (TeamWeeklyGoal.koreanDayStart(fetchedAt) == dayStart) member.todayDurationSeconds else 0L
        if (member.isFromGroupBoard) return serverSeconds(closed, member.status == WorkStatus.working && !isStale(member, presenceAt ?: now), fetchedAt, dayStart, now)
        return (maxOf(0L, closed) + currentContribution(member, dayStart, now, presenceAt)).toInt()
    }

    fun weekSeconds(member: TeamMemberStatus, fetchedAt: SwiftDate, now: SwiftDate, presenceAt: SwiftDate? = null): Int {
        val weekStart = TeamWeeklyGoal.koreanWeekStart(now)
        val closed = if (TeamWeeklyGoal.koreanWeekStart(fetchedAt) == weekStart) member.weeklyDurationSeconds else 0L
        if (member.isFromGroupBoard) return serverSeconds(closed, member.status == WorkStatus.working && !isStale(member, presenceAt ?: now), fetchedAt, weekStart, now)
        return (maxOf(0L, closed) + currentContribution(member, weekStart, now, presenceAt)).toInt()
    }

    /**
     * 〔판 10 · WP-06〕 서버 초(그룹 현황 줄 · `my_work_state` — 응답 `now` 까지 열린 몫이 이미 들어 있다, 계약 §13-6 K·L) + 지역 경과.
     * **근무 중이고 끊기지 않았을 때만** 받은 뒤로 흐른 시간을 더한다(끊겼으면 서버 값에서 멈춘다 — WBS WP-06 · Q-06). 기준은 이 기기가 받은 시각
     * [fetchedAt] 이다(서버 `now` 와 이 기기 시계의 차이를 숫자에 싣지 않게). 날 · 주가 바뀌었으면 서버 값은 지난 칸이라 0 부터 [windowStart] 뒤 몫만 센다.
     */
    fun serverSeconds(closedSeconds: Long, liveAndFresh: Boolean, fetchedAt: SwiftDate, windowStart: SwiftDate, now: SwiftDate): Int {
        val live = if (liveAndFresh) maxOf(0L, swiftInt(now.timeIntervalSince(maxOf(fetchedAt, windowStart)))) else 0L
        return (maxOf(0L, closedSeconds) + live).toInt()
    }

    /** 진행 세션의 [windowStart, 끝] 기여. 끝은 살아 있으면 now, 신호가 끊겼으면 마지막 신호. */
    fun currentContribution(member: TeamMemberStatus, windowStart: SwiftDate, now: SwiftDate, presenceAt: SwiftDate? = null): Long {
        val started = member.currentSessionStartedAt
        if (member.status != WorkStatus.working || started == null) return 0
        val end = if (isStale(member, presenceAt ?: now)) member.lastSeenAt ?: member.updatedAt ?: started else now
        return maxOf(0L, swiftInt(minOf(end, now).timeIntervalSince(maxOf(started, windowStart))))
    }

    /** 진행 세션 경과(초). 끊겼으면 마지막 신호에서 멈춘 값, 아니면 now 까지. */
    fun elapsedSeconds(member: TeamMemberStatus, now: SwiftDate, presenceAt: SwiftDate? = null): Int {
        val started = member.currentSessionStartedAt
        if (member.status != WorkStatus.working || started == null) return 0
        val presence = member.presence(presenceAt ?: now)
        if (presence is MemberPresence.StaleWorking) return presence.frozenDurationSeconds.toInt()
        return maxOf(0L, swiftInt(now.timeIntervalSince(started))).toInt()
    }

    fun isStale(member: TeamMemberStatus, now: SwiftDate): Boolean = member.presence(now) is MemberPresence.StaleWorking
}

/** 우리 팀 상태를 화면이 어떻게 그릴지(loading 스피너 · failed "불러오지 못했어요" · loaded). */
enum class NowLoadState { loading, failed, loaded }

/**
 * 〔판 16 · 12-18 7번 · #d_WJWEMxsoQfXr〕 근무 단추 아래 안내가 맞는 상태. 세운 뒤 근무 상태가 바뀌었는데(맥에서 끝냄 포함) 바뀐 상태가 그 글과
 * 어긋나거나, KST 날짜가 넘어가면 보이지 않는다(아이폰과 같은 규칙). true = 근무 중에 맞는 글 · false = 근무 안 함에 맞는 글 · null = 상태가 바뀌면 걷는 글.
 * 세울 때 카드가 아직 옛 상태여도(곧 새로 읽힌다) 새로 읽은 상태가 글과 맞으면 그대로 둔다.
 */
/**
 * 〔판 16 · 12-18 20번〕 개인 카드 맨 위 한 줄 — 가장 최근 가입 요청의 그룹 이름(이름 없는 요청은 건너뜀) · 둘 이상이면 '외 N곳'.
 * 이름을 하나도 모르면 '그룹 N곳 승인 기다리는 중'. 요청이 없으면 null.
 */
object NowPendingJoin {
    fun line(requests: List<com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest>): String? {
        if (requests.isEmpty()) return null
        val latest = requests.filter { !it.name.isNullOrBlank() }.maxByOrNull { it.createdAt.orEmpty() }
            ?: return NowText.pendingJoinUnnamed(requests.size)
        return NowText.pendingJoin(latest.name!!.trim(), requests.size - 1)
    }
}

object NowWorkNoticeRules {
    private val whileWorking: Set<String> = setOf(NowText.workStarted, NowText.workResumed, NowText.alreadyWorking, NowText.alreadyWorkingOnMac, NowText.stopFailed)
    private val whileIdle: Set<String> = setOf(
        NowText.workStopped, NowText.alreadyStopped, NowText.startFailed, NowText.workNeedsTeam, NowText.workNeeds(true), NowText.idleClosed(null),
    )
    private val idleClosedPrefix = "앱을 오래 열지 않아 "

    fun expectedOpen(text: String): Boolean? = when {
        text in whileWorking -> true
        text in whileIdle || text.startsWith(idleClosedPrefix) -> false
        else -> null
    }

    /** 지금 보여도 되는가. [seenOpen] = 세울 때의 근무 상태. */
    fun visible(expectedOpen: Boolean?, setDay: String?, seenOpen: Boolean, isOpen: Boolean, today: String): Boolean =
        (setDay == null || setDay == today) && (isOpen == seenOpen || expectedOpen == isOpen)
}

object NowFormat {
    private fun pad2(n: Int): String = n.toString().padStart(2, '0')

    /** 시·분·초 "3:25:07". */
    fun clock(seconds: Int): String {
        val s = maxOf(0, seconds)
        return "${s / 3600}:${pad2((s % 3600) / 60)}:${pad2(s % 60)}"
    }

    /** 시:분 "2:05". */
    fun hoursMinutes(seconds: Int): String {
        val s = maxOf(0, seconds)
        return "${s / 3600}:${pad2((s % 3600) / 60)}"
    }

    /** 소수 한 자리 시간 "24.8". **내림**이다. */
    fun hoursOneDecimal(seconds: Int): String {
        val tenths = maxOf(0, seconds) * 10 / 3600
        return "${tenths / 10}.${tenths % 10}"
    }

    /** 목표 퍼센트(맥 `GoalPercentFormatter.percent` — 반올림 · 0~999). */
    fun percent(workedSeconds: Int, goalSeconds: Int): Int {
        val worked = maxOf(0, workedSeconds)
        val goal = maxOf(1, goalSeconds)
        val raw = com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero(worked.toDouble() / goal.toDouble() * 100).toInt()
        return minOf(999, maxOf(0, raw))
    }

    /** "24시간 48분" · "48분" · "3시간"(내림). */
    fun hoursMinutesText(seconds: Int): String {
        val s = maxOf(0, seconds)
        val hours = s / 3600
        val minutes = (s % 3600) / 60
        if (hours == 0) return "${minutes}분"
        if (minutes == 0) return "${hours}시간"
        return "${hours}시간 ${minutes}분"
    }

    /** 시각 "10:20"(KST 24시간). */
    fun clockTime(date: SwiftDate): String {
        val t = MessagesTime.instant(date.timeIntervalSince1970).toLocalDateTime(MessagesTime.kst)
        return "${t.hour}:${pad2(t.minute)}"
    }

    /** 머리 날짜 "9월 17일 목요일"(KST). */
    fun longDate(date: SwiftDate): String {
        val d = MessagesTime.localDate(date.timeIntervalSince1970, MessagesTime.kst)
        val weekdays = listOf("일", "월", "화", "수", "목", "금", "토")
        val weekday = weekdays[d.dayOfWeek.isoDayNumber % 7] + "요일"
        return "${d.month.ordinal + 1}월 ${d.day}일 $weekday"
    }

    /** VoiceOver 용 "3시간 25분". */
    fun spokenDuration(seconds: Int): String {
        val s = maxOf(0, seconds)
        val hours = s / 3600
        val minutes = (s % 3600) / 60
        if (hours == 0) return "${minutes}분"
        return "${hours}시간 ${minutes}분"
    }
}

/** 할 일 입력(맥 `TodoDraftInput` 과 같은 규칙). */
object NowTodoDraft {
    /** 새 입력을 반영할지. 지우는 방향은 늘 통과, 늘리는 방향은 100자(코드 포인트 1000)까지 — 넘으면 **변경을 되돌린다**. */
    fun accepted(current: String, proposed: String): String {
        if (Graphemes.count(proposed) <= Graphemes.count(current) && codePoints(proposed) <= codePoints(current)) return proposed
        return if (TodoRules.titleFitsLimits(proposed)) proposed else current
    }

    /** 카운터 "92/100". 90자 전에는 null. */
    fun counterText(text: String): String? {
        val count = Graphemes.count(text)
        if (count < TodoRules.counterVisibleFrom) return null
        return NowText.todoCounter(count)
    }

    private fun codePoints(text: String): Int {
        var n = 0
        var i = 0
        while (i < text.length) {
            if (text[i].isHighSurrogate() && i + 1 < text.length && text[i + 1].isLowSurrogate()) i += 2 else i += 1
            n += 1
        }
        return n
    }
}
