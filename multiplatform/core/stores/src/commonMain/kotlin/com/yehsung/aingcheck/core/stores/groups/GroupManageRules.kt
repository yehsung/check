// 계약: server-contract.md §3-2 '역할별로 할 수 있는 것'(◇ — GR-07 · PR-04 · GR-10) · §1-2 이름 1~20자 · MV-02 ⑤(admin_managed) ·
// §13-6 B · §13-7(invite_by_members) · checkcore-group-layer.md §3-3 '역할별 단추' (g1) · 화면 자리 layout-B.md(B안)
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함 · 정지된 사람에게 team_transfer_owner = invalid)
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary

/** 그룹원 한 줄에 걸 수 있는 일(그룹원 화면의 줄 메뉴). */
enum class GroupMemberAction { MakeDeputy, RemoveDeputy, TransferOwner, Kick }

/**
 * 〔판 10 · WP-08〕 역할표(계약 §3-2) — **단추를 보일지**만 정한다. 판정의 주인은 서버다(`forbidden` → team_mine 다시 읽기).
 *
 * | 일 | 그룹장 | 부그룹장 | 그룹원 |
 * |---|---|---|---|
 * | 주간 목표 · 가입 요청 받기/거절 · 코드 바꾸기 | ○ | ○ | × |
 * | 내보내기 | ○(부그룹장·그룹원) | ○ 그룹원만 | × |
 * | 코드 꺼내 초대 | ○ | ○ | `invite_by_members` 일 때(서버가 `invite` 를 줄 때) |
 * | 이름 · 공개 · 승인제 · 그룹원 초대 허용 · 부그룹장 지정/해제 · 넘기기 · 해산 | ○ | × | × |
 * | 나가기 · 나에게만 적용(내 설정) | ○ | ○ | ○ |
 *
 * 운영자 관리 그룹(소마 — `admin_managed`)은 역할과 상관없이 **읽기만 + 내 설정 + 나가기**(MV-02 ⑤ · B안 '톱니 관리 부분 · 초대 없음').
 * **정지된 사람**(`ServerGate.isSuspended` — 계약 §2 SF-07 '개인 기능 + 제보 탭만')도 역할과 상관없이 내 설정 + 나가기만(그룹장 나가기의 넘기기 흐름은
 * 나가기 몫이라 남는다). 서버도 관리 RPC 를 `suspended` 로 거절한다.
 * 모르는 역할은 그룹원으로 접는다(단추를 숨기는 쪽).
 */
data class GroupPermissions(
    val role: String,
    val adminManaged: Boolean,
    /** 서버가 이 사람에게 초대(`team_mine.invite`)를 줬다 — 그룹장·부그룹장, `invite_by_members` 면 그룹원도(legacy 는 모두). */
    val hasInvite: Boolean,
    /** 정지 중(`me.suspended != null`) — 관리 · 초대 단추를 모두 숨긴다. */
    val suspended: Boolean = false,
) {
    private val isOwner: Boolean get() = role == GroupRole.owner && !adminManaged && !suspended
    private val isStaff: Boolean get() = role != GroupRole.member && !adminManaged && !suspended

    /** 이름 · 공개 · 승인제 · 그룹원 초대 허용(그룹장). */
    val canEditProfile: Boolean get() = isOwner
    val canEditGoal: Boolean get() = isStaff
    val canManageRequests: Boolean get() = isStaff
    val canRotateCode: Boolean get() = isStaff
    val canAppointDeputy: Boolean get() = isOwner
    val canTransferOwner: Boolean get() = isOwner
    val canDisband: Boolean get() = isOwner

    /** 〔WP-14〕 이 그룹의 지난 확성기를 내린다(`team_megaphone_hide` — 그룹장 · 부그룹장, 설정 톱니 '확성기 내리기'). */
    val canHideMegaphones: Boolean get() = isStaff

    /** 누군가를 내보낼 수 있다(부그룹장은 그룹원만 — [canKick]). */
    val canKickSomeone: Boolean get() = isStaff

    /** 초대 코드 · 링크 공유(운영자 관리 그룹은 초대 없음 · 정지면 초대 입구를 끈다 — WP-04 groupEntriesOpen). */
    val canShareInvite: Boolean get() = hasInvite && !adminManaged && !suspended

    /** 누구나 — 운영자 관리 그룹도. */
    val canLeave: Boolean get() = true
    val canEditMyPrefs: Boolean get() = true

    /** 톱니 아래 '그룹 관리' 몫(그룹장 · 부그룹장, 운영자 관리 그룹 아님). */
    val showsManageSection: Boolean get() = isStaff

    /**
     * 〔판 13 · 그룹 사진 CONTRACT §4 · §8-4 · 소마 #d_juIw4xHqPWH9〕 그룹 사진 칸이 서나 — **역할만 본다**. 소마(운영자 관리 켜짐 · 꺼짐 모두)도
     * 그룹장 · 부그룹장이면 참이고, 정지여도 칸은 선다(단추만 끈다). [isStaff] 를 쓰지 않는다(그것은 소마 · 정지에 거짓이다).
     */
    val canEditGroupPhoto: Boolean get() = role == GroupRole.owner || role == GroupRole.deputy

    fun canKick(targetRole: String?, isSelf: Boolean): Boolean {
        if (isSelf || !isStaff) return false
        val target = GroupRole.resolve(targetRole)
        return if (isOwner) target != GroupRole.owner else target == GroupRole.member
    }

    fun canSetRole(targetRole: String?, isSelf: Boolean): Boolean =
        isOwner && !isSelf && GroupRole.resolve(targetRole) != GroupRole.owner

    fun canTransferTo(isSelf: Boolean): Boolean = isOwner && !isSelf

    /**
     * 한 줄 메뉴(보일 것만, 이 순서). 〔WP-22〕 [targetSuspended] = 정지된 다른 그룹원(board `suspended`) — 부그룹장 지정 · 그룹장 넘기기를 빼고
     * (서버도 정지된 사람에게 넘기기는 `invalid` — §13-7 11-26) 해제 · 내보내기만 남는다(아이폰 `GroupsRules.memberActions` 와 같음).
     */
    fun memberActions(targetRole: String?, isSelf: Boolean, targetSuspended: Boolean = false): List<GroupMemberAction> = buildList {
        val target = GroupRole.resolve(targetRole)
        if (canSetRole(targetRole, isSelf)) {
            if (target == GroupRole.deputy) add(GroupMemberAction.RemoveDeputy) else if (!targetSuspended) add(GroupMemberAction.MakeDeputy)
        }
        if (canTransferTo(isSelf) && !targetSuspended) add(GroupMemberAction.TransferOwner)
        if (canKick(targetRole, isSelf)) add(GroupMemberAction.Kick)
    }

    companion object {
        fun of(summary: GroupSummary?, suspended: Boolean = false): GroupPermissions = GroupPermissions(
            role = GroupRole.resolve(summary?.role),
            adminManaged = summary?.adminManaged == true,
            hasInvite = summary?.invite != null,
            suspended = suspended,
        )
    }
}

/** 그룹 이름 규칙(계약 §1-2 — 앞뒤 공백 자르기 · 1~20자 · 금칙어 없음). 서버가 다시 잰다(`name_invalid`). */
object GroupNameRule {
    const val MAX: Int = 20

    fun normalized(raw: String): String = TextScalars.trimmingWhitespacesAndNewlines(raw)

    /** 서버 `char_length` 와 같은 셈(유니코드 스칼라 — 서로게이트 짝은 하나). */
    fun length(text: String): Int {
        var n = 0
        var i = 0
        while (i < text.length) {
            val high = text[i]
            i += if (high.isHighSurrogate() && i + 1 < text.length && text[i + 1].isLowSurrogate()) 2 else 1
            n += 1
        }
        return n
    }

    fun isValid(raw: String): Boolean = length(normalized(raw)) in 1..MAX
}

/** 주간 목표 범위(계약 §1-2 teams.weekly_goal_hours 1~168). */
object GroupGoalRule {
    val range: LongRange = 1L..168L
    const val DEFAULT: Long = 60
}

/** 그룹원 명단 순서: 그룹장 → 부그룹장 → 그룹원, 같은 역할 안은 서버 순서. */
object GroupRosterOrder {
    private fun rank(role: String?): Int = when (GroupRole.resolve(role)) {
        GroupRole.owner -> 0
        GroupRole.deputy -> 1
        else -> 2
    }

    fun sorted(members: List<GroupBoardMember>): List<GroupBoardMember> =
        members.withIndex().sortedWith(compareBy({ rank(it.value.role) }, { it.index })).map { it.value }

    /** 그룹장을 넘길 사람 후보(나를 뺀 모두 — 부그룹장 먼저). 〔WP-22〕 정지된 사람은 뺀다(서버가 `invalid` 로 거절 — §13-7 11-26). */
    fun successors(members: List<GroupBoardMember>, myUserID: String?): List<GroupBoardMember> =
        sorted(members).filter { it.userId != myUserID && !it.suspended }
}
