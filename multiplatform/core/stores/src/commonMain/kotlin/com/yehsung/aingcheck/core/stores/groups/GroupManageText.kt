// 계약: server-contract.md §3-2(역할표 · team_update · team_rotate_code · team_requests · team_request_decide · team_set_role · team_transfer_owner ·
// team_kick · team_leave · team_disband · team_set_my_prefs) · §1-1 team_disband_grace_days · §13-6 B · §13-7 · checkcore-group-layer.md §3-3 (g1) ·
// 화면 자리 layout-B.md(B안 — 그룹 화면 · 톱니 '나에게만 적용' · 초대 시트)
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.ServerInstant
import kotlin.math.ceil

/** 〔판 10 · WP-08〕 그룹 상세 · 설정 · 초대 · 가입 요청 · 그룹원 · 나가기 · 해산 · 내 설정 글자(해요체 · '그룹'/'그룹장'/'부그룹장'/'그룹원'). */
object GroupManageText {
    /** 해산 뒤 지우기까지(계약 §1-1 `team_disband_grace_days` 기본 7 — 서버가 값을 내려주지 않아 글자에 박는다). */
    const val DISBAND_GRACE_DAYS: Int = 7

    // ---------------------------------------------------------------- 역할 · 머리

    const val owner = "그룹장"
    const val deputy = "부그룹장"
    const val member = "그룹원"
    const val me = "나"
    const val adminManagedBadge = "운영자 관리"

    /**
     * 〔판 10 · WP-22〕 정지된 다른 그룹원 줄의 꼬리표(board `suspended` — 계약 §13-7 11-26). 아이폰 `GroupsText.suspendedMember` 와 같은 글자.
     * group 모드 현황에만 오는 칸이라 legacy(판 9 '팀' 화면)에는 나오지 않는다.
     */
    const val suspendedMember = "이용 정지"
    const val unnamed = "이름 없는 그룹"

    /** 역할 배지(모르는 역할 = 그룹원). */
    fun roleLabel(role: String?): String = when (GroupRole.resolve(role)) {
        GroupRole.owner -> owner
        GroupRole.deputy -> deputy
        else -> member
    }

    fun displayName(name: String?): String = name?.takeIf { it.isNotEmpty() } ?: unnamed

    const val back = "뒤로"
    const val close = "닫기"
    const val cancel = "취소"
    const val settingsTitle = "그룹 설정"

    // ---------------------------------------------------------------- 상세(정보)

    fun membersLine(count: Long?, cap: Long?): String =
        if (cap != null) "${count ?: 0} / ${cap}명" else "${count ?: 0}명"

    fun goalLine(hours: Long?): String = hours?.let { "1인당 주 ${it}시간" } ?: "목표 없음"

    const val infoMembers = "인원"
    const val infoGoal = "주간 목표"
    const val infoVisibility = "공개"
    const val infoJoinPolicy = "들어오는 방식"
    const val infoInviteByMembers = "그룹원 초대"
    const val publicGroup = "공개 그룹"
    const val privateGroup = "비공개 그룹"
    const val approvalOn = "승인 받고 들이기"
    const val approvalOff = "코드·링크로 바로"
    const val inviteByMembersOn = "그룹원도 초대해요"
    const val inviteByMembersOff = "그룹장·부그룹장만"

    const val adminManagedNote = "운영자가 관리하는 그룹이에요 · 설정은 운영자만 바꿀 수 있어요"
    /**
     * 〔판 13 · F25 · 대표 #d_omVfQ263wPhw〕 운영자가 이름을 가린 그룹 — 그룹 상세 · 설정 한 줄(아이폰 1.0.24 GroupsText.nameHiddenNote 와 같은 글).
     * 이름을 바꿔도 가림은 안 풀린다(서버 `team_update` 는 name_hidden_at 을 두고 이름만 바꾼다) — '바꾸면 다시 보여요'라고 하지 않는다.
     */
    const val nameHiddenNote = "운영자가 이 그룹 이름을 가렸어요 · 그룹 밖에서는 이름이 보이지 않아요"

    const val rowInvite = "초대하기"
    const val rowRequests = "가입 요청"
    const val rowMembers = "그룹원"
    const val rowSettings = "그룹 설정"

    fun countDetail(n: Long?): String? = n?.takeIf { it > 0 }?.toString()

    const val showWorkOnLine = "이 그룹에 내 근무가 보여요"
    const val showWorkOffLine = "이 그룹에 내 근무가 안 보여요"
    const val turnOff = "끄기"
    const val turnOn = "켜기"

    // ---------------------------------------------------------------- 나에게만 적용(그룹별 내 설정)

    const val myPrefsTitle = "나에게만 적용"
    const val showWorkTitle = "이 그룹에 내 근무 보이기"
    const val showWorkDetail = "근태 관리용이 아니에요 · 끄면 이 그룹 현황·순위에서 내 근무가 빠져요"
    const val notifyMutedTitle = "이 그룹 알림 끄기"
    const val notifyMutedDetail = "소리·말풍선·푸시가 울리지 않아요 · 대화방 알림도 함께 꺼져요"
    const val chatMutedTitle = "대화방 알림 끄기"
    const val chatMutedDetail = "이 그룹 대화방의 새 글 알림만 꺼요"
    const val chatMutedCoveredDetail = "그룹 알림이 꺼져 있어 대화방 알림도 지금은 울리지 않아요"
    const val prefsFailed = "설정을 바꾸지 못해 되돌렸어요 · 다시 시도해 주세요"
    const val leaveAction = "그룹 나가기"

    // ---------------------------------------------------------------- 그룹 관리(그룹장 · 부그룹장)

    const val manageTitle = "그룹 관리"
    const val nameTitle = "그룹 이름"
    const val nameSave = "이름 저장"
    const val nameInvalid = "그룹 이름은 1~20자로 써 주세요"
    const val visibilityTitle = "공개 그룹"
    const val visibilityDetail = "공개 그룹은 찾기 목록·리그에 보여요 · 끄면 코드·링크로만 들어와요"
    // 〔B11b〕 공개 줄 → 확인 시트(아이폰 GroupsText 와 같은 글).
    const val visibilityRow = "공개 / 비공개"
    const val visibilityPublic = "공개"
    const val visibilityPrivate = "비공개"
    const val makePublicTitle = "공개로 바꿀까요?"
    const val makePublicBody = "공개 목록·검색에 나오고, 근무를 보이는 사람이 3명 이상이면 이번 주부터 리그에 이름·인원·1인당 평균 근무 시간·근무 중 인원이 보여요."
    const val makePrivateTitle = "비공개로 바꿀까요?"
    const val makePrivateBody = "코드·링크로만 들어올 수 있고, 리그에서도 지난 주 기록까지 빠져요."
    const val makePublic = "공개로 바꾸기"
    const val makePrivate = "비공개로 바꾸기"
    const val joinPolicyTitle = "승인 받고 들이기"
    const val joinPolicyDetail = "들어오려면 그룹장·부그룹장이 받아 줘야 해요"
    const val inviteByMembersTitle = "그룹원도 초대하기"
    const val inviteByMembersDetail = "끄면 그룹장·부그룹장만 초대 코드를 볼 수 있어요"
    const val goalTitle = "주간 목표(1인당)"
    /** 〔판 22〕 그룹 설정 줄 — 이름과 오른쪽 글로 나눈다(시트 제목은 [goalTitle] 그대로). */
    const val goalRow = "주간 목표"
    fun goalRowDetail(hours: Long): String = "1인당 주 ${goalHours(hours)}"
    const val goalDetail = "그룹원 모두에게 같이 바뀌어요"
    const val goalSave = "목표 저장"
    fun goalHours(hours: Long): String = "${hours}시간"
    const val rowCode = "초대 코드"
    const val rowManageMembers = "그룹원 관리"
    /** 〔WP-14〕 설정 톱니 → 이 그룹의 지난 확성기(남의 줄에 [내리기]) — layout-B '확성기 내리기'. */
    const val rowMegaphones = "확성기 내리기"

    /** 〔판 13 · 그룹 사진 CONTRACT §8-5-2〕 그룹 설정 맨 아래 신고 줄(아이폰 `GroupsText.reportGroup` 과 같은 글자). */
    const val reportGroupRow = "이 그룹 신고"
    /** 그룹원 관리 줄 보조 글자 — 그 역할이 할 수 있는 일만(부그룹장은 그룹원 내보내기뿐). */
    fun manageMembersDetail(isOwner: Boolean): String = if (isOwner) "부그룹장 · 내보내기 · 그룹장 넘기기" else "그룹원 내보내기"
    fun capNote(count: Long?, cap: Long?): String = "인원 ${membersLine(count, cap)} · 인원 한도는 운영자만 바꿀 수 있어요"
    const val disbandAction = "그룹 해산하기"

    const val saved = "바꿨어요"
    const val forbidden = "이 일을 할 권한이 없어요 · 그룹 정보를 다시 불러왔어요"
    const val invalidValue = "바꿀 수 없는 값이에요"
    const val failed = "잠시 뒤에 다시 시도해 주세요"
    const val checkConnection = "연결을 확인하고 다시 시도해 주세요"

    /** 정지된 사람이 관리 일을 하려 했다(서버 `suspended` · 계약 §2 SF-07 '개인 기능 + 제보 탭만'). */
    const val suspended = "이용이 정지돼 지금은 그룹을 관리할 수 없어요"

    // ---------------------------------------------------------------- 초대

    // 〔판 22〕 '막은 게임' 화면을 저장하지 않고 나갈 때.
    const val gameBlocksAskSave = "바꾼 것을 저장할까요?"
    const val gameBlocksSave = "저장"
    const val gameBlocksDiscard = "저장 안 함"
    const val inviteTitle = "그룹 초대"
    const val inviteCodeLabel = "초대 코드"
    const val copy = "복사"
    const val copied = "코드를 복사했어요"
    const val shareLink = "초대 링크 보내기"
    const val rotate = "코드 바꾸기"
    const val inviteUnavailable = "이 그룹은 초대 코드를 쓰지 않아요"
    const val inviteStaffOnly = "그룹장·부그룹장만 초대할 수 있어요"
    const val inviteSuspended = "이용이 정지돼 지금은 초대할 수 없어요"
    const val inviteApprovalNote = "승인 받고 들이기가 켜져 있어 그룹장·부그룹장이 받아 줘야 들어와요"
    fun inviteMembersLine(count: Long?, cap: Long?): String = "인원 ${membersLine(count, cap)}"
    const val rotateTitle = "새 코드 만들기"
    const val rotateDetail = "새 코드를 만들면 지금 코드와 링크는 더 쓸 수 없어요"
    const val expiryTitle = "만료"
    const val usesTitle = "사용 횟수"
    const val rotateConfirm = "새 코드 만들기"
    const val rotated = "새 코드로 바꿨어요"

    /** 만료 고르기(일 — null = 없음). */
    val expiryChoices: List<Int?> = listOf(null, 1, 7, 30)

    /** 횟수 고르기(null = 제한 없음). */
    val usesChoices: List<Long?> = listOf(null, 10L, 50L)

    fun expiryChoiceLabel(days: Int?): String = days?.let { "${it}일" } ?: "없음"

    fun usesChoiceLabel(uses: Long?): String = uses?.let { "${it}번" } ?: "제한 없음"

    /** 만료 줄: 없음 · 오늘 · N일 뒤 · 지났음. 남은 시간은 올려 센다(23시간 = 1일 뒤). */
    fun expiryLine(expiresAt: String?, now: SwiftDate): String {
        val at = ServerInstant.parse(expiresAt) ?: return "만료 없음"
        val left = at.timeIntervalSince(now)
        if (left <= 0) return "만료된 코드예요"
        if (left < 86_400.0) return "오늘 만료돼요"
        return "${ceil(left / 86_400.0).toLong()}일 뒤 만료"
    }

    /** 횟수 줄: 'M번 중 k번 썼어요' · '횟수 제한 없음 · k번 썼어요'. */
    fun usesLine(maxUses: Long?, uses: Long?): String {
        val used = uses ?: 0
        return if (maxUses != null) "${maxUses}번 중 ${used}번 썼어요" else "횟수 제한 없음 · ${used}번 썼어요"
    }

    /** 공유 글. 링크는 **서버가 준 값 그대로**(◇38 — 주소를 짓지 않는다). 링크가 없으면 코드만. */
    fun shareText(groupName: String?, link: String?, code: String?): String = buildString {
        append("아잉체크 ‘${displayName(groupName)}’ 그룹에 초대해요")
        if (!link.isNullOrEmpty()) append("\n").append(link)
        if (!code.isNullOrEmpty()) append("\n초대 코드 ").append(code)
    }

    // ---------------------------------------------------------------- 가입 요청

    const val requestsTitle = "가입 요청"
    const val accept = "받기"
    const val reject = "거절"
    const val requestsEmptyTitle = "기다리는 요청이 없어요"
    const val requestsEmptyDetail = "승인 받고 들이기가 켜진 그룹에 들어오려는 사람이 여기 보여요"
    const val requestFull = "인원이 꽉 차서 받을 수 없어요"
    const val requestLimitTeams = "그 사람은 이미 그룹이 5개예요"
    /** `invalid` — 요청한 사람이 정지 중이라 지금은 들일 수 없다(서버는 요청을 대기로 남긴다 · SF-07). */
    const val requestUnavailable = "지금은 이 사람을 받을 수 없어요"
    const val requestGone = "이미 처리된 요청이에요"
    const val requestsForbidden = "가입 요청은 그룹장·부그룹장만 볼 수 있어요"
    const val requestsFailed = "요청을 불러오지 못했어요"
    const val unknownPerson = "알 수 없는 사람"
    fun accepted(name: String): String = "‘$name’님을 받았어요"
    fun rejected(name: String): String = "‘$name’님의 요청을 거절했어요"

    // ---------------------------------------------------------------- 그룹원

    const val membersTitle = "그룹원"
    const val membersFailed = "그룹원을 불러오지 못했어요"
    const val makeDeputy = "부그룹장으로 지정"
    const val removeDeputy = "부그룹장 해제"
    const val transferOwner = "그룹장 넘기기"
    const val kick = "내보내기"
    const val memberGone = "이미 그룹에 없는 사람이에요"
    fun memberActionsTitle(name: String): String = "‘$name’님"
    fun makeDeputyConfirmTitle(name: String): String = "‘$name’님을 부그룹장으로 지정할까요?"
    const val makeDeputyConfirmBody = "주간 목표 · 가입 요청 · 초대 코드 · 그룹원 내보내기를 함께 맡아요"
    fun removeDeputyConfirmTitle(name: String): String = "‘$name’님을 부그룹장에서 해제할까요?"
    const val removeDeputyConfirmBody = "그룹원으로 돌아가요"
    // 〔B5 · 12-11〕 확인 시트 글은 아이폰 GroupsText 와 같은 말(인계 ios-to-android-1211 대조) — 내보내기 · 넘기기 · 나가기 · 해산.
    fun transferConfirmTitle(name: String): String = "${name}님에게 그룹장을 넘길까요?"
    const val transferConfirmBody = "넘기면 나는 부그룹장이 돼요."
    /** 넘기기 확인 시트의 단추(아이폰 transferButton). 메뉴 줄은 [transferOwner] 그대로. */
    const val transferConfirm = "넘기기"
    fun kickConfirmTitle(name: String): String = "${name}님을 내보낼까요?"
    fun kickConfirmBody(name: String): String = "${name}님 근무 기록은 남고 이 그룹에서만 빠져요. 다시 들어오려면 초대 코드가 필요해요."
    fun madeDeputy(name: String): String = "‘$name’님을 부그룹장으로 지정했어요"
    fun removedDeputy(name: String): String = "‘$name’님을 그룹원으로 바꿨어요"
    fun transferred(name: String): String = "‘$name’님에게 그룹장을 넘겼어요"
    fun kicked(name: String): String = "‘$name’님을 내보냈어요"

    // ---------------------------------------------------------------- 나가기 · 해산

    fun leaveConfirmTitle(name: String?): String = "${displayName(name)}에서 나갈까요?"
    const val leaveConfirmBody = "나가도 내 근무 기록은 남아요. 이 그룹 대화방과 순위에서 빠지고, 다른 그룹을 함께 쓰지 않는 사람과는 지난 대화만 읽을 수 있어요. 그 사람과 걸려 있던 대결 신청은 닫혀요."
    /** 운영자가 관리하는 그룹에서 나갈 때(아이폰 adminLeaveBody). */
    const val adminLeaveBody = "운영자가 관리하는 그룹이라 초대 코드로 다시 들어올 수 없어요. 다시 들어오려면 운영자에게 요청해야 해요."
    const val leaveConfirm = "나가기"
    /** 혼자 남은 그룹장(아이폰 ownerAlone*). */
    const val soleOwnerLeaveTitle = "혼자 남은 그룹이라 나가면 해산돼요"
    const val soleOwnerLeaveBody = "7일 뒤 완전히 지워져요."
    const val soleOwnerLeaveConfirm = "나가고 해산"
    /** 그룹원이 있는 그룹장의 첫 시트(아이폰 ownerMustTransfer · 단추 transferOwner — 주 단추 → 넘길 사람 고르기). */
    const val ownerMustTransferTitle = "그룹장은 그룹장을 넘긴 뒤에 나갈 수 있어요"
    const val ownerMustTransfer = "먼저 그룹장을 넘겨 주세요"
    const val pickSuccessor = "그룹장을 넘길 사람을 골라 주세요 · 넘긴 뒤 바로 나가요"
    const val noSuccessor = "넘길 사람이 없어요"
    fun transferAndLeaveTitle(name: String): String = "‘$name’님에게 그룹장을 넘기고 나갈까요?"
    /** 넘기고 바로 나가기(안드로이드만 있는 길 — 아이폰은 넘기기만 하고 다시 나가기를 누른다). */
    const val transferAndLeaveBody = "넘기면 나는 부그룹장이 돼요 · 되돌리려면 새 그룹장이 다시 넘겨 줘야 해요"
    const val transferAndLeaveConfirm = "넘기고 나가기"
    fun disbandConfirmTitle(name: String?): String = displayName(name).let { "$it${com.yehsung.aingcheck.core.stores.me.MeText.particle(it, "을", "를")} 해산할까요?" }
    const val disbandConfirmBody = "모든 사람이 이 그룹에서 빠지고 리그·공개 목록에서도 바로 빠져요. 대화방도 닫혀요. 7일 뒤 완전히 지워지고, 근무 기록은 각자에게 남아요."
    const val disbandConfirm = "해산"

    // ---------------------------------------------------------------- 화면이 닫히며 남기는 한 줄(GroupsStore.notice)

    fun leftNotice(name: String?): String = "‘${displayName(name)}’ 그룹에서 나왔어요"
    fun disbandedNotice(name: String?): String = "‘${displayName(name)}’ 그룹을 해산했어요 · ${DISBAND_GRACE_DAYS}일 뒤 지워져요"
    fun soleOwnerDisbandedNotice(name: String?): String =
        "혼자 남은 그룹이라 ‘${displayName(name)}’ 그룹을 해산했어요 · ${DISBAND_GRACE_DAYS}일 뒤 지워져요"

    /** 내보내짐 · 해산(실시간 `team` → team_mine 에서 사라짐). GroupsText.selectionVanished 와 같은 말. */
    fun goneNotice(name: String?): String =
        name?.takeIf { it.isNotEmpty() }?.let { "‘$it’ 그룹에서 나가게 됐어요" } ?: "그룹에서 나가게 됐어요"
}
