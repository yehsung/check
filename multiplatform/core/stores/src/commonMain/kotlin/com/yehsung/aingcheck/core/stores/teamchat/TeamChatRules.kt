// 계약: server-contract.md §3-6(team_chat_page · next 커서 · hidden · from_deleted) · §13-6 I(사람 카드 · 탈퇴한 사람) · §13-7(last) ·
//       checkcore-group-layer.md §3-5 (g1) · 화면 자리 layout-B.md(B안 — 알림 끈 방은 배지 숫자에서 뺌)
// 〔판 10 · WP-12〕 그룹 대화방 순수 규칙(스토어 · 화면 · 시험이 같은 답을 낸다).
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.wire.messages.TeamChatPhotoWire
import com.yehsung.aingcheck.core.wire.models.GroupChatMessage
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.core.wire.models.PersonCard

/** 방 줄 하나의 그릴 값(서버 줄 → 화면). 글자는 서버 값만 — 클라가 차단 · 보이기를 다시 계산하지 않는다(checkcore P9). */
data class TeamChatRowModel(
    val messageID: Long,
    val isMine: Boolean,
    /** 보낸 사람(탈퇴면 null). */
    val sender: PersonCard?,
    /** 이름 — 탈퇴면 '탈퇴한 사용자'. */
    val senderName: String,
    val isDeletedSender: Boolean,
    val isHidden: Boolean,
    /** 그릴 글(가린 글이면 '운영자가 가린 글이에요' · 사진만이면 null). */
    val body: String?,
    /** 그릴 사진(서버 모양 경로 · 크기 범위 안). */
    val photo: MessagePhotoAttachment?,
    /** 사진 칸은 왔는데 모양이 틀렸다 — '사진을 보여 줄 수 없어요' 자리. */
    val photoUnshowable: Boolean,
    val createdAt: String?,
    /** 길게 누르기 [신고](남의 글 · 가리지 않은 글). 탈퇴한 사람 글도 글 id 로 신고할 수 있다. */
    val canReport: Boolean,
    /** 길게 누르기 [차단](남의 글 · 보낸 사람이 남아 있을 때). */
    val canBlock: Boolean,
)

/** 메시지 탭 맨 위 대화방 줄. */
data class TeamChatRoomRow(
    val teamID: String,
    val name: String,
    val unread: Long,
    /** 방 알림 끔(`chat_muted`) 또는 그룹 알림 끔(`notify_muted`) — 회색 배지 · 탭 배지에서 뺌. */
    val muted: Boolean,
    val preview: String,
)

object TeamChatRules {
    /** 쪽 하나가 받는 줄 수(서버 기본 50 — 키를 빼서 서버 기본값을 쓴다). */
    const val pageLimit = 50

    /** message_id 로 중복을 지우고 오름차순(가장 최근 글이 마지막 = 화면 아래)으로. 같은 id 면 **나중에 받은 줄**이 이긴다(가림 · 탈퇴 반영). */
    fun merge(existing: List<GroupChatMessage>, incoming: List<GroupChatMessage>): List<GroupChatMessage> {
        val byID = LinkedHashMap<Long, GroupChatMessage>()
        for (m in existing) byID[m.messageId] = m
        for (m in incoming) byID[m.messageId] = m
        return byID.values.sortedBy { it.messageId }
    }

    /**
     * 첫 쪽을 다시 받았을 때(보낸 뒤 · 실시간 · 다시 들어옴) 지금 줄과 이을 수 없는가 — 첫 쪽이 꽉 찼고(더 오래된 글이 있다) 그 가장 오래된 id 가
     * 지금 가장 최근 id 보다 크면 사이에 받지 않은 글이 있다. 그러면 지금 줄을 버리고 첫 쪽으로 새로 선다(커서도 첫 쪽의 것).
     */
    fun isGap(existing: List<GroupChatMessage>, firstPage: List<GroupChatMessage>, firstPageHasOlder: Boolean): Boolean {
        if (existing.isEmpty() || firstPage.isEmpty() || !firstPageHasOlder) return false
        return firstPage.minOf { it.messageId } > existing.maxOf { it.messageId }
    }

    /** 읽음 커서로 보낼 값(받은 줄의 가장 큰 id). 줄이 없으면 null(보내지 않는다). */
    fun maxID(rows: List<GroupChatMessage>): Long? = rows.maxOfOrNull { it.messageId }

    fun row(message: GroupChatMessage, me: String?): TeamChatRowModel {
        val sender = message.from
        val deleted = sender == null || message.fromDeleted == true
        val isMine = !deleted && me != null && sender?.userId?.lowercase() == me.lowercase()
        val hidden = message.hidden == true
        val photo = if (hidden) null else TeamChatPhotoWire.attachment(message.photo)
        val photoUnshowable = !hidden && message.photo != null && photo == null
        val body = when {
            hidden -> TeamChatText.hiddenBody
            else -> message.body?.takeIf { it.isNotEmpty() }
        }
        val name = if (deleted) TeamChatText.deletedUser else sender?.displayName?.takeIf { it.isNotEmpty() } ?: TeamChatText.deletedUser
        return TeamChatRowModel(
            messageID = message.messageId,
            isMine = isMine,
            sender = if (deleted) null else sender,
            senderName = name,
            isDeletedSender = deleted,
            isHidden = hidden,
            body = body,
            photo = photo,
            photoUnshowable = photoUnshowable,
            createdAt = message.createdAt,
            canReport = !isMine && !hidden,
            canBlock = !isMine && !deleted,
        )
    }

    /** 탭 배지 몫: 알림 끈 방은 뺀다(B안 보완). 음수는 0. */
    fun badge(rooms: List<TeamChatRoomRow>): Int = rooms.filter { !it.muted }.sumOf { maxOf(0L, it.unread) }.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
}
