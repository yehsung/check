// 계약: server-contract.md §3-2(team_create · team_public_list · team_preview · team_join · team_join_public · team_request_cancel) · §1-1 상한 · §1-2 이름 ·
//       §13-5(만들기 자격 — 중립 문구) · §13-2 ◇38(링크는 서버 값 그대로) · ◇39(이름 가림) · §13-7 · checkcore-group-layer.md §3-3 (g1) · WBS WP-07 · layout-B.md
// 계약: server-contract.md §13-7 (team_preview team.is_member — 11-26 서버 안정화 더함) · 〔WP-22〕 '이미 든 그룹이에요 [열기]' = 아이폰 GroupsText.alreadyMember · open
// 〔판 10 · WP-07〕 그룹 화면 ① 글자(목록 · 만들기 · 공개 찾기 · 코드로 들어가기). WP-03 의 [GroupsText] 옆에 둔다(그 파일은 소속 줄 몫).
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords

/**
 * 그룹 화면 ① 글자. 상태값 → 문구는 이 파일의 함수가 정한다(화면은 다시 해석하지 않는다). 모르는 낱말 · null 은 일반 실패로 접는다.
 * '팀'이 아니라 '그룹'(DV-07). 상한 숫자는 서버(`app_bootstrap.limits`)가 준 값을 받아 쓰고, 없으면 계약 기본값(§1-1).
 */
object GroupListText {
    // ---------------------------------------------------------------- 공통

    /** 이름을 모르는 그룹(운영자가 가린 이름 — `name:null`, ◇39 · 목록 줄 `name_hidden`). */
    const val hiddenName: String = "이름을 가린 그룹"
    const val back: String = "뒤로"
    const val close: String = "닫기"

    /** 그룹 화면 문이 닫혀 있다(legacy · 기능 꺼짐 — 입구는 숨기지만 링크 · 저장된 경로로 들어온 경우). 새 RPC 를 부르지 않는다. */
    const val closedTitle: String = "그룹 기능은 곧 열려요"
    const val closedBody: String = "열리면 여기서 그룹을 만들고 찾고 코드로 들어갈 수 있어요"

    /** 정지(`me.suspended`) — 그룹 입구(만들기 · 찾기 · 코드)를 끈다. 내 그룹은 그대로 본다. */
    const val suspendedEntries: String = "이용이 정지돼 그룹 만들기 · 찾기 · 들어가기를 쓸 수 없어요"

    const val network: String = "연결을 확인하고 다시 시도해 주세요"

    /** 그룹 이름(가린 이름은 [hiddenName]). */
    fun name(raw: String?, hidden: Boolean? = null): String =
        if (hidden == true) hiddenName else raw?.takeIf { it.isNotEmpty() } ?: hiddenName

    fun memberCount(count: Long): String = "${count}명"
    fun goalPerWeek(hours: Long): String = "주 ${hours}시간"

    // ---------------------------------------------------------------- 내 그룹 목록(B안 '내 그룹 2/5')

    const val listTitle: String = "내 그룹"

    /** 머리 오른쪽 '2/5'(상한은 서버 `limits.teams_max`). */
    fun listCount(count: Int, max: Long): String = "$count/$max"
    const val emptyTitle: String = "아직 든 그룹이 없어요"
    const val emptyBody: String = "그룹에 들면 같이 일하는 사람이 여기 보여요"
    const val loading: String = "불러오는 중"
    const val loadFailed: String = "그룹 목록을 새로 불러오지 못했어요"
    const val retry: String = "다시 시도"

    /** 고른 그룹 표시(지금 탭 · 순위 탭이 이 그룹을 본다). */
    const val selected: String = "보는 중"
    const val select: String = "이 그룹 보기"

    fun roleBadge(role: String?): String? = when (GroupRole.resolve(role)) {
        GroupRole.owner -> "그룹장"
        GroupRole.deputy -> "부그룹장"
        else -> null
    }

    const val publicBadge: String = "공개"
    const val privateBadge: String = "비공개"
    const val approvalBadge: String = "승인제"
    const val operatorBadge: String = "운영자 관리"

    /** 그룹장 · 부그룹장에게만(`pending_requests` — 그룹원은 서버가 0). */
    fun pendingRequests(count: Long): String = "가입 요청 $count"

    /** 대화방 안 읽은 글(대화방 문이 열렸을 때만). */
    fun chatUnread(count: Long): String = "새 글 $count"

    /** 그룹 수가 상한에 닿았다 — 입구는 열어 두고(판정은 서버 `limit_teams`) 한 줄로 미리 알린다. */
    fun limitReached(max: Long): String = "그룹은 ${max}개까지 들 수 있어요 · 더 들려면 한 그룹에서 나가 주세요"

    const val addSection: String = "그룹 더하기"
    const val codePlaceholder: String = "받은 초대 코드나 링크"
    const val enter: String = "들어가기"
    const val findPublic: String = "공개 그룹 찾기"
    const val findPublicDetail: String = "이름으로 찾아 들어가요"
    const val createNew: String = "새 그룹 만들기"
    const val createNewDetail: String = "내가 그룹장이 돼요"

    /** 내가 낸 대기 중 요청(`team_mine.requests_out` — §13-7). */
    const val pendingSection: String = "승인 기다리는 중"
    const val cancelRequest: String = "요청 거두기"
    const val requestCancelled: String = "요청을 거뒀어요"
    const val requestGone: String = "이미 처리된 요청이에요"
    const val cancelFailed: String = "요청을 거두지 못했어요 · 잠시 뒤 다시 해 주세요"

    // ---------------------------------------------------------------- 만들기

    const val createTitle: String = "새 그룹 만들기"
    const val nameLabel: String = "그룹 이름"
    const val namePlaceholder: String = "그룹 이름 (1~20자)"

    /** 이름 글자 수(앞뒤 공백을 자른 스칼라 수 — 서버 `char_length` 와 같은 눈금). */
    fun nameCount(count: Int): String = "$count/${GroupNameRules.MAX_LENGTH}"
    const val nameRequired: String = "그룹 이름을 써 주세요"
    const val nameTooLong: String = "그룹 이름은 20자까지 쓸 수 있어요"
    const val nameHasControl: String = "그룹 이름에 쓸 수 없는 글자가 있어요"
    const val weeklyGoal: String = "1인당 주간 목표"
    fun goalHours(hours: Long): String = "${hours}시간"
    const val visibilityPublic: String = "공개 그룹"
    const val visibilityPublicDetail: String = "공개 그룹 찾기와 리그에 보여요"
    const val visibilityPrivate: String = "비공개 그룹"
    const val visibilityPrivateDetail: String = "코드 · 링크로만 들어오고 리그에서도 빠져요"
    const val approval: String = "승인 받고 들이기"
    const val approvalDetail: String = "그룹장 · 부그룹장이 받아 줘야 들어와요"

    /** PR-05 두 줄(만들기 화면 아래). */
    const val notAttendance: String = "근태 관리용이 아니에요 · 그룹마다 내 근무를 보여 줄지 각자 정해요"
    const val leagueNotice: String = "회사 그룹이면 이름 · 인원 · 1인당 평균이 리그에 보일 수 있어요"
    const val createButton: String = "만들기"

    /** `can_create_team=false` — §13-5 뒤 새 가입은 모두 소셜이라 이유를 말하지 않는 중립 한 줄(이메일 가입 안내 문구는 쓰지 않는다). */
    const val createUnavailable: String = "지금은 그룹을 만들 수 없어요"

    const val createNotEnabled: String = "아직 그룹을 만들 수 없어요 · 곧 열려요"
    const val createLimitCreated: String = "그룹은 5개까지 만들 수 있어요 · 만든 그룹을 해산하면 다시 만들 수 있어요"
    const val createLimitDaily: String = "그룹은 하루 3개까지 만들 수 있어요 · 내일 다시 해 주세요"
    const val createNameInvalid: String = "쓸 수 없는 이름이에요 · 1~20자로 다시 써 주세요"
    const val createSuspended: String = "이용이 정지돼 지금은 그룹을 만들 수 없어요"
    const val createFailed: String = "그룹을 만들지 못했어요 · 잠시 뒤 다시 해 주세요"

    /** 결과를 모른다(오프라인 · 5xx · 시간 넘김) — 같은 요청 id 로 다시 보내면 서버가 만든 그룹을 그대로 돌려준다(두 개 생기지 않는다). */
    const val createAmbiguous: String = "연결이 끊겨 결과를 모르겠어요 · 다시 누르면 이어서 만들어요"

    /** `team_create` 상태 → 한 줄(ok 는 null — 만든 카드로 간다). 모르는 낱말 · null 은 [createFailed]. */
    fun createFailure(status: String?, teamsMax: Long): String? = when (RPCStatus.recognized(status, RPCStatusWords.teamCreate)) {
        RPCStatus.ok -> null
        RPCStatus.notAllowed -> createUnavailable
        RPCStatus.limitTeams -> limitTeams(teamsMax)
        RPCStatus.limitCreated -> createLimitCreated
        RPCStatus.limitDaily -> createLimitDaily
        RPCStatus.nameInvalid -> createNameInvalid
        RPCStatus.suspended -> createSuspended
        RPCStatus.notEnabled -> createNotEnabled
        else -> createFailed
    }

    // 만든 뒤(공유 카드)
    const val createdTitle: String = "그룹을 만들었어요"
    const val createdBody: String = "코드나 링크를 보내 그룹원을 불러 보세요"
    const val inviteCode: String = "초대 코드"
    const val copyCode: String = "코드 복사"
    const val copied: String = "복사됨"
    const val shareInvite: String = "초대 보내기"
    const val openGroup: String = "그룹 보기"

    /**
     * 공유 글. **링크는 서버가 준 값 그대로**(◇38 — `team_mine.invite.link`), 없으면 코드만 싣는다(주소를 짓지 않는다).
     */
    fun shareText(groupName: String, code: String, link: String?): String {
        val lines = mutableListOf("아잉체크 ‘$groupName’ 그룹에 들어와요", "초대 코드: $code")
        link?.takeIf { it.isNotEmpty() }?.let { lines += it }
        return lines.joinToString("\n")
    }

    // ---------------------------------------------------------------- 이 그룹에 내 근무 보이기(A-27 — 들어갈 때마다 · 만들 때)

    const val showWorkOn: String = "이 그룹에 내 근무가 보여요"
    const val showWorkOff: String = "이 그룹에는 내 근무가 보이지 않아요"
    const val turnOff: String = "끄기"
    const val turnOn: String = "켜기"
    const val showWorkFailed: String = "바꾸지 못했어요 · 잠시 뒤 다시 해 주세요"

    // ---------------------------------------------------------------- 공개 찾기

    const val discoverTitle: String = "공개 그룹 찾기"
    const val searchPlaceholder: String = "그룹 이름으로 찾기"
    const val discoverEmpty: String = "아직 공개 그룹이 없어요"
    fun discoverNoMatch(query: String): String = "‘$query’ 그룹을 찾지 못했어요"
    const val discoverNotEnabled: String = "아직 공개 그룹을 찾을 수 없어요 · 곧 열려요"
    const val discoverFailed: String = "공개 그룹을 불러오지 못했어요"
    const val loadMore: String = "더 보기"
    const val memberBadge: String = "든 그룹"
    const val waiting: String = "승인 기다리는 중"

    const val reportName: String = "그룹 이름 신고"
    /** 〔다듬기 3〕 제목 · 결과 문구는 그룹 길 신고 한 벌([GroupReportText] — 아이폰 1.0.20 과 같은 글자). */
    const val reportTitle: String = GroupReportText.groupTitle
    const val reportBody: String = "운영자가 살펴보고 필요하면 이름을 가려요 · 이유를 골라 주세요"
    const val reportCancel: String = "그만두기"
    const val reportDone: String = GroupReportText.done
    const val reportRateLimited: String = GroupReportText.rateLimited
    const val reportFailed: String = GroupReportText.retryLater

    /** `report_target` 상태 → 한 줄(ok 는 [reportDone]) — [GroupReportText.result] 표 그대로. */
    fun reportResult(status: String?): String = GroupReportText.result(status)

    // ---------------------------------------------------------------- 코드로 들어가기

    const val joinTitle: String = "코드로 들어가기"
    const val joinHelp: String = "받은 초대 코드를 넣으면 어떤 그룹인지 먼저 보여 드려요"
    const val checking: String = "확인 중"
    const val joinButton: String = "들어가기"
    const val requestButton: String = "가입 요청 보내기"

    /** 공개 목록 줄의 승인제 단추(좁은 줄 — 이름이 덜 잘리게). */
    const val requestShort: String = "가입 요청"

    /** 미리보기 요약 '그룹 <이름> · N명 · 주 N시간'(가린 이름은 '이름을 가린 그룹'). 칸이 빠지면 그 조각만 뺀다. */
    fun previewLine(preview: GroupPreview): String {
        val parts = mutableListOf(if (preview.nameHidden == true || preview.name.isNullOrEmpty()) hiddenName else "그룹 ${preview.name}")
        preview.memberCount?.let { parts += memberCount(it) }
        preview.weeklyGoalHours?.let { parts += goalPerWeek(it) }
        return parts.joinToString(" · ")
    }

    /** 승인제 그룹이면 미리보기 아래 한 줄. */
    fun previewPolicy(preview: GroupPreview): String? =
        if (preview.joinPolicy == GroupJoinPolicy.approval) "승인을 받아야 들어가요 · 요청을 보내면 그룹장이 받아 줘요" else null

    const val notFound: String = "코드를 확인해 주세요"
    const val expired: String = "만료된 코드예요"
    const val usedUp: String = "사용 횟수가 끝난 코드예요"
    const val full: String = "인원이 꽉 찼어요"
    fun limitTeams(max: Long): String = "그룹은 ${max}개까지 들 수 있어요"
    const val requested: String = "가입 요청을 보냈어요 · 받아 주면 알려 드려요"
    fun joined(name: String): String = "‘$name’ 그룹에 들어왔어요"
    /** 이미 든 그룹(`team_preview` ok + is_member · `team_join` already_member). 〔WP-22〕 아이폰 `GroupsText.alreadyMember` 와 같은 글자. */
    const val alreadyMember: String = "이미 든 그룹이에요"

    /** 〔WP-22〕 이미 든 그룹을 여는 단추(아이폰 `GroupsText.open`). */
    const val open: String = "열기"
    const val joinSuspended: String = "이용이 정지돼 지금은 그룹에 들어갈 수 없어요"
    const val joinNotEnabled: String = "아직 그룹에 들어갈 수 없어요 · 곧 열려요"
    const val joinFailed: String = "들어가지 못했어요 · 잠시 뒤 다시 해 주세요"

    /** `team_preview` 의 ok 아닌 상태(6종 + 모름). null 응답(함수 없는 서버)은 [joinNotEnabled]. */
    fun previewFailure(status: String?): String = when (RPCStatus.recognized(status, RPCStatusWords.teamPreview)) {
        RPCStatus.notFound -> notFound
        RPCStatus.expired -> expired
        RPCStatus.usedUp -> usedUp
        RPCStatus.full -> full
        RPCStatus.notEnabled -> joinNotEnabled
        else -> notFound
    }

    /** `team_join` · `team_join_public` 의 막힌 상태 → 한 줄(ok · requested · already_member 는 결과 화면이 따로 그린다). */
    fun joinFailure(status: String?, teamsMax: Long): String = when (RPCStatus.recognized(status, RPCStatusWords.teamJoin)) {
        RPCStatus.notFound -> notFound
        RPCStatus.expired -> expired
        RPCStatus.usedUp -> usedUp
        RPCStatus.full -> full
        RPCStatus.limitTeams -> limitTeams(teamsMax)
        RPCStatus.suspended -> joinSuspended
        RPCStatus.notEnabled -> joinNotEnabled
        else -> joinFailed
    }
}
