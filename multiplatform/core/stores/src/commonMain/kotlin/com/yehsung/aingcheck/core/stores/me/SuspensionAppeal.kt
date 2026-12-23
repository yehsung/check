// 〔판 16 다음 · 미룬 A15 · 대표 #d_OMdWyn3EUDJx〕 이용 정지 이의 신청 — 세 기기 같은 글(아이폰 CheckCore SuspensionAppeal.swift d18ff46ea 가 먼저 정함).
// 대표 답: "막힐 때 뜨는 한 줄 옆과 제보 화면 맨 위에만 단추(새 띠 없음 · 이의는 제보 주고받기로) · 세 기기 · 서버 그대로".
//  - 정지로 막혔다는 한 줄([blockedLines]) 옆에 [이의 신청]. 누르면 나 탭 제보 화면이 열리고 종류는 '요청', 글 머리에 [draftPrefix].
//  - 제보 화면 맨 위에도 정지 중일 때만 [feedbackLine] + [이의 신청] 한 줄.
//  - 서버는 그대로다 — 이의는 평범한 제보로 가고, 관리 화면이 '정지 중 · 이의일 수 있음'을 이미 단다.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.wire.models.FeedbackKind

object SuspensionAppeal {
    /** 단추 글. */
    const val action: String = "이의 신청"

    /** 제보 화면 맨 위 한 줄(정지 중일 때만). */
    const val feedbackLine: String = "이용이 정지된 계정이에요 · 잘못 막혔다면 알려 주세요"

    /** 제보 글 머리 — 관리 화면에서 이의를 한눈에 가르는 표식. */
    const val draftPrefix: String = "이용 정지 이의: "

    /** 이의는 '요청' 제보로 간다(버그가 아니다). */
    val feedbackKind: FeedbackKind = FeedbackKind.request

    /**
     * '정지로 막혔다' 한 줄 — 이 글이 안내 줄로 뜨면 옆에 [이의 신청]을 단다.
     * 메시지 · 대결(여러 게임이 같은 글) — 아이폰 coreBlockedLines 와 같다. 그룹 쪽은 안드로이드 글(그룹 입구 · 만들기 · 들어가기 · 관리 · 초대 · 글 가리기).
     */
    val blockedLines: Set<String> = setOf(
        MessageNoticeText.suspended,
        DuelGroupText.suspended,
        TeamChatHideText.suspended,
        GroupListText.suspendedEntries,
        GroupListText.createSuspended,
        GroupListText.joinSuspended,
        GroupManageText.suspended,
        GroupManageText.inviteSuspended,
    )

    /** 이의 글을 채운다. 이미 머리가 있으면 그대로(두 번 눌러도 한 번), 쓰던 글이 있으면 머리 뒤에 잇는다(지우지 않는다). */
    fun prefilled(draft: String): String {
        val head = draftPrefix.trim()
        val rest = draft.trim()
        if (rest.startsWith(head)) return draft
        return if (rest.isEmpty()) draftPrefix else draftPrefix + rest
    }
}

/** [이의 신청]을 눌렀다 — 종류 '요청' · 머리 채우기 · 제보 화면이 쓰기 칸으로 가도록 한 번 표시. */
fun MeStore.startSuspensionAppeal() {
    feedbackKind = SuspensionAppeal.feedbackKind
    feedbackDraft = SuspensionAppeal.prefilled(feedbackDraft)
    feedbackAppealFocusPending = true
}
