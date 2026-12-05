// 계약: server-contract.md §3-5 report_target('profile') · block_user · §13-7 '신고는 차단보다 먼저'
//
// 〔다음 판 · 프로필 12-05〕 프로필 시트의 신고 · 차단 길 한 곳(인계 .claude/profile-1205/handoff-android.md §4 알림 표). 시트(ui)는 결과대로 닫고 한 줄을 세운다.
//  - 신고하고 차단: 신고가 ok 로 돌아온 뒤에만 차단한다(차단한 뒤에는 서버가 신고를 '닿을 수 없는 사람'으로 버린다). 거절 · 실패면 차단하지 않고 시트에 남는다.
//  - 대화방에서 연 프로필은 방의 차단 길(`TeamChatStore.block` — 방에서 그 사람 말을 걷고 1:1 차단 거울까지)을 쓰고, 알림은 방 한 줄(`blocked(name)`)만.
//  - 1:1 머리에서 차단하면 목록으로 나간다(그 대화는 이미 숨었다). 신고만이면 대화 화면이 이미 그 글을 그린다 — 한 줄 없음.
package com.yehsung.aingcheck.core.stores.profile

import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.messages.submitProfileReport
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.models.ContentReportReason

object PersonProfileActions {
    /** 시트를 닫은 뒤 할 일. [line] = 연 화면에 세울 한 줄(null = 없음) · [leave] = 1:1 머리에서 목록으로 나가기. */
    data class Close(val line: String?, val leave: Boolean = false)

    /** 신고 · 신고하고 차단. 보냈으면 닫을 결과, 거절 · 실패 · 넘침이면 null(시트에 남는다 — 신고 시트가 사유 줄을 그린다). */
    suspend fun report(
        messages: MessagesStore,
        teamChat: TeamChatStore?,
        origin: PersonProfileOrigin,
        roomID: String?,
        userID: String,
        name: String,
        reason: ContentReportReason,
        detail: String,
        andBlock: Boolean,
    ): Close? {
        if (andBlock && origin == PersonProfileOrigin.TeamChat && teamChat != null && roomID != null) {
            if (!messages.submitProfileReport(userID, reason, detail, alsoBlock = false)) return null
            // 방 차단이 서지 못하면(다른 차단이 도는 중 · 문이 닫힘) 1:1 차단 길로 넘긴다 — 신고만 되고 말없이 닫히지 않게(검토 D).
            if (!teamChat.block(roomID, userID, name)) messages.blockPeer(userID)
            return Close(null)
        }
        if (!messages.submitProfileReport(userID, reason, detail, alsoBlock = andBlock)) return null
        return if (origin == PersonProfileOrigin.Conversation) Close(null, leave = andBlock) else Close(GroupReportText.done)
    }

    /** 차단(확인 시트를 지난 뒤). 성공 알림은 없다(다시 열면 '차단한 사람' 모양) — 대화방은 방 알림, 1:1 머리는 목록으로. */
    fun block(messages: MessagesStore, teamChat: TeamChatStore?, origin: PersonProfileOrigin, roomID: String?, userID: String, name: String): Close {
        if (origin == PersonProfileOrigin.TeamChat && teamChat != null && roomID != null) {
            if (!teamChat.block(roomID, userID, name)) messages.blockPeer(userID)
            return Close(null)
        }
        messages.blockPeer(userID)
        return Close(null, leave = origin == PersonProfileOrigin.Conversation)
    }
}
