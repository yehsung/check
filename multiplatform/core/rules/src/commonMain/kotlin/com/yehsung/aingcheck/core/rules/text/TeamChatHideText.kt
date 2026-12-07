// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-1 · §2-6 · 아이폰 인계 .claude/phone-1024/HANDOFF-A46-ios-1206.md §2(세 기기 같은 글자)
// 〔판 13 · A46〕 그룹장 · 부그룹장 대화방 글 가리기 — 글자 · 답 갈래(순수). 세 기기 가운데 아이폰 1.0.24 가 처음 — 글자는 그 표 그대로다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.RPCStatus

/** 가리기 글자(아이폰 1.0.24 표 그대로 — 세 기기 같은 글). */
object TeamChatHideText {
    /** 그룹장 · 부그룹장이 가린 자리표(`hidden_kind:'leader'`). 운영자 가림(`admin` · 칸 없음 · 모르는 값)은 [TeamChatText.hiddenBody] 그대로. */
    const val leaderHiddenBody = "그룹장이 가린 글이에요"

    const val hideAction = "가리기"
    const val unhideAction = "다시 보이기"

    const val hideConfirmTitle = "이 글을 가릴까요?"
    const val hideConfirmBody = "그룹원 모두에게 ‘그룹장이 가린 글이에요’로 보여요. 그룹장 · 부그룹장은 다시 보이게 할 수 있어요."
    const val unhideConfirmTitle = "이 글을 다시 보이게 할까요?"
    const val unhideConfirmBody = "그룹원 모두에게 원래 글이 다시 보여요."
    const val cancel = "취소"

    const val hidden = "글을 가렸어요"
    const val unhidden = "글을 다시 보이게 했어요"
    const val forbiddenHide = "이 글은 가릴 수 없어요"
    const val forbiddenUnhide = "이 글은 다시 보이게 할 수 없어요"
    const val adminDecided = "운영자가 확인한 글이라 가릴 수 없어요"
    const val adminHidden = "운영자가 가린 글이라 다시 보이게 할 수 없어요"
    const val notFound = "찾을 수 없는 글이에요"
    const val suspended = "이용이 정지된 계정이라 할 수 없어요"
    const val closed = "지금은 글을 가릴 수 없어요"
    const val failedHide = "가리지 못했어요 · 잠시 뒤 다시 해 주세요"
    const val failedUnhide = "다시 보이게 하지 못했어요 · 잠시 뒤 다시 해 주세요"
}

/** 가리기 · 다시 보이기 답이 화면에 남기는 것. */
data class TeamChatHideEffect(
    val notice: String,
    val isError: Boolean,
    /** 이번 로그인 동안 가리기 메뉴를 닫는다(함수 없음 404 · `not_enabled`). */
    val closesDoor: Boolean = false,
    /** 다시 보이기가 `admin_hidden` — 그 자리표를 운영자 가림으로 바꾼다(메뉴가 사라진다). */
    val becomesAdminHidden: Boolean = false,
)

object TeamChatHideRules {
    /** 서버 `hidden_kind` 가 그룹장 가림인가(그 밖 · 칸 없음 · 모르는 값은 운영자 가림). */
    const val leaderKind = "leader"
    const val adminKind = "admin"

    fun isLeaderHidden(hidden: Boolean, hiddenKind: String?): Boolean = hidden && hiddenKind == leaderKind

    /** `team_chat_hide` 의 답 → 한 줄 · 문 닫기. [hide] 는 가리기(true) · 다시 보이기(false). [serverMissing] = 함수 없음(404 · PGRST202). */
    fun effect(status: String?, hide: Boolean, serverMissing: Boolean = false): TeamChatHideEffect {
        if (serverMissing) return TeamChatHideEffect(TeamChatHideText.closed, isError = true, closesDoor = true)
        return when (status) {
            RPCStatus.ok -> TeamChatHideEffect(if (hide) TeamChatHideText.hidden else TeamChatHideText.unhidden, isError = false)
            RPCStatus.notEnabled -> TeamChatHideEffect(TeamChatHideText.closed, isError = true, closesDoor = true)
            RPCStatus.suspended -> TeamChatHideEffect(TeamChatHideText.suspended, isError = true)
            RPCStatus.forbidden -> TeamChatHideEffect(if (hide) TeamChatHideText.forbiddenHide else TeamChatHideText.forbiddenUnhide, isError = true)
            RPCStatus.notFound -> TeamChatHideEffect(TeamChatHideText.notFound, isError = true)
            RPCStatus.adminDecided -> TeamChatHideEffect(
                if (hide) TeamChatHideText.adminDecided else TeamChatHideText.failedUnhide, isError = true,
            )
            RPCStatus.adminHidden -> TeamChatHideEffect(
                if (hide) TeamChatHideText.failedHide else TeamChatHideText.adminHidden, isError = true, becomesAdminHidden = !hide,
            )
            else -> TeamChatHideEffect(if (hide) TeamChatHideText.failedHide else TeamChatHideText.failedUnhide, isError = true)
        }
    }
}
