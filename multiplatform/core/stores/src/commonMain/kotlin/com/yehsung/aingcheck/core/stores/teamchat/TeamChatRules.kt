// 계약: server-contract.md §3-6(team_chat_page · next 커서 · hidden · from_deleted) · §13-6 I(사람 카드 · 탈퇴한 사람) · §13-7(last) ·
//       checkcore-group-layer.md §3-5 (g1) · 화면 자리 layout-B.md(B안 — 알림 끈 방은 배지 숫자에서 뺌)
// 〔판 10 · WP-12〕 그룹 대화방 순수 규칙(스토어 · 화면 · 시험이 같은 답을 낸다).
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.ChatReactionChip
import com.yehsung.aingcheck.core.rules.text.ChatReactionRules
import com.yehsung.aingcheck.core.rules.text.MessageThreadBuilder
import com.yehsung.aingcheck.core.rules.text.TeamChatHideRules
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.messages.MessagesConversationRules
import com.yehsung.aingcheck.core.stores.messages.MessagesTime
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.messages.TeamChatPhotoWire
import com.yehsung.aingcheck.core.wire.models.GroupChatMention
import com.yehsung.aingcheck.core.wire.models.GroupChatMessage
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.core.wire.models.PersonCard
import kotlinx.datetime.TimeZone
import kotlin.math.floor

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
    /**
     * 길게 누르기 [차단](남의 글 · 보낸 사람이 남아 있을 때). 〔판 14 · 아이폰과 맞추기〕 그룹장 · 부그룹장이 가린 자리표에는 없다 —
     * 아이폰 1.0.24 처럼 그 자리표 메뉴는 [다시 보이기]뿐이다. 운영자가 가린 자리표는 예전 그대로 [차단]만.
     */
    val canBlock: Boolean,
    /** 묶음 열쇠 — 보낸 사람 id(앞뒤 공백 걷고 소문자). 탈퇴한 사람(from_deleted · from 없음)은 null = 앞뒤와 묶지 않는다(맥 · 아이폰 규칙 ④). */
    val senderKey: String? = null,
    /** 보낸 시각(1970 기준 초) — created_at 이 먼저(화면이 그리는 칸), 없으면 created_epoch_ms. 모르면 null. */
    val sentAt: Double? = null,
    /** 같은 사람 묶음의 첫 말(앞 줄이 없거나 다른 사람). [TeamChatRules.arrange] 가 채운다. */
    val startsRun: Boolean = true,
    /** 시각 자리를 갖는가 — 같은 사람 · 같은 분으로 이어진 말의 마지막(맥 `GroupChatRunMark.showsTime` 과 같은 값 · 시각을 몰라도 참일 수 있다). */
    val showsTime: Boolean = true,
    /** 말풍선 옆 시각("13:05" — KST 24시간제). [showsTime] 이고 시각을 알 때만 있다(나머지는 null). */
    val timeText: String? = null,
    /** 위를 묶음 사이만큼 띄운다([MessagesConversationRules.opensGap] — 1:1 과 한 규칙). [TeamChatRules.arrange] 가 채운다. */
    val opensGap: Boolean = true,
    /**
     * 〔판 13 · 멘션〕 본문에서 부른 자리(서버 `mentions` 가운데 [body] 안에 맞는 것 — [TeamChatMentionRules.validRanges]). 가린 글 · 글 없는 줄은 빈 목록.
     * 그리는 쪽이 그린 글자 자리로 옮긴다([TeamChatMentionRules.drawnRanges]).
     */
    val mentions: List<GroupChatMention> = emptyList(),
    /** 〔판 13 · 멘션〕 이 글이 나를 불렀다(서버 `mentions_me` — 노란 테두리). 내 글 · 가린 글은 false. */
    val mentionsMe: Boolean = false,
    /** 〔판 13 · 반응〕 말풍선 밑 칩(아는 키 · 수 1 이상 · 서버 차례). 가린 글은 빈 목록. 누른 뒤 답을 기다리는 동안은 바로 칠한 값. */
    val reactions: List<ChatReactionChip> = emptyList(),
    /** 〔판 13 · 반응〕 반응을 달 수 있는 줄인가(가린 글 자리표 · 보여 줄 수 없는 사진 자리 아님). 문(스위치)은 스토어가 따로 본다. */
    val canReact: Boolean = false,
    /** 〔판 13 · A46〕 그룹장 · 부그룹장이 가린 자리표(`hidden_kind:'leader'` — '그룹장이 가린 글이에요' · [다시 보이기] 자리). 운영자 가림은 거짓. */
    val hiddenByLeader: Boolean = false,
    /** 〔판 16 다음 · 답장〕 답장이면 원글 요약(서버 `reply_to`). 가린 글 자리표 · 지운 글 자리표는 null(자리표만 그린다 — 계약 §2). */
    val replyTo: com.yehsung.aingcheck.core.wire.models.ChatReplyTo? = null,
    /** 〔판 20〕 아직 서버 줄이 아닌 내 글의 상태(보내는 중 · 보내지 못함). null = 서버가 준 줄. */
    val outgoing: TeamChatOutgoing.State? = null,
) {
    /** 보내지 못한 글 — 시각 자리에 느낌표 · [다시 보내기], 길게 누르면 [복사] · [지우기]. */
    val sendFailed: Boolean get() = outgoing == TeamChatOutgoing.State.Failed

    /** 말풍선 옆에 시각 글자가 실제로 보이는가 — 보내지 못한 글은 그 자리에 느낌표가 선다. */
    val timeVisible: Boolean get() = timeText != null && !sendFailed

    /** 얼굴 · 별명을 세우는 줄 — 남의 말 묶음의 첫 말에만(내 말은 언제나 없음). 이어진 말은 얼굴 자리만큼 들여 줄을 맞춘다. */
    val showsSender: Boolean get() = !isMine && startsRun
}

/**
 * 〔판 20 · 대표 #d_slXtli4QPfdV〕 누른 순간부터 서버 줄이 올 때까지 방 끝에 서는 내 글. 답을 못 받거나 거절되면 [State.Failed] 로 남는다 — 사라지는 길은
 * 사람이 지움 · 로그아웃 · 앱을 끔 셋뿐이다. [localID] 는 음수(서버 글 id 와 겹치지 않는다).
 */
data class TeamChatOutgoing(
    val localID: Long,
    val teamID: String,
    /** 서버로 보내는 그 글자. */
    val body: String,
    val clientMessageID: String,
    /** 1970 기준 초. 다시 보내면 그때로 바뀐다. */
    val sentAt: Double,
    val state: State = State.Queued,
    val reply: com.yehsung.aingcheck.core.wire.models.ChatReplyTo? = null,
    val mentions: List<String> = emptyList(),
    /** 입력칸에서 보낼 때 고른 사람(거절되면 글과 함께 칸으로 되돌린다). null = 이모티콘 — 칸을 건드리지 않는다. */
    val picked: List<TeamChatPickedMention>? = null,
    /** 답을 못 받고 끝난 시각 — 실은 들어갔을 수 있어, 10분 안에 똑같이 다시 치면 같은 번호를 쓴다. 서버가 거절한 글은 null. */
    val unansweredAt: Double? = null,
    /** 처음 보낼 때 알던 가장 최근 글 id — 그보다 앞선 글은 이 글일 수 없다(방을 나갔다 와도 앞서 보낸 같은 글과 짝짓지 않게). */
    val afterID: Long = 0,
) {
    sealed interface State {
        /** 앞 글의 답을 기다린다(아직 안 나갔다). 화면은 [Sending] 과 같다. */
        data object Queued : State
        data object Sending : State
        data object Failed : State

        /** 서버가 받았다 — 이보다 나중에 부른 쪽이 오거나 그 줄이 보이면 걷는다. */
        data class Sent(val messageID: Long?, val serial: Int) : State
    }
}

/** 메시지 탭 맨 위 대화방 줄. */
data class TeamChatRoomRow(
    val teamID: String,
    val name: String,
    val unread: Long,
    /** 방 알림 끔(`chat_muted`) 또는 그룹 알림 끔(`notify_muted`) — 회색 배지 · 탭 배지에서 뺌. */
    val muted: Boolean,
    val preview: String,
    /** 마지막 글 시각(1:1 목록 줄과 같은 글꼴 — 오늘 "13:58" · 어제 "어제" · 그 전 "9월 8일"). 마지막 글이 없으면 null. */
    val timeText: String? = null,
    /** 그룹 인원(team_mine `member_count` — 줄 이름 뒤 'N명'). 모르면 null. */
    val memberCount: Long? = null,
    /** 〔판 13 · 그룹 사진〕 team_mine `photo_path`(없거나 가렸으면 null — 첫 글자 네모). */
    val photoPath: String? = null,
    /** 〔판 13 · 멘션〕 안 읽은 글 가운데 나를 부른 글 수(> 0 이면 줄에 '@' 표시 — 알림 끈 방도). [TeamChatStore.mentionsUnread]. */
    val mentionsUnread: Long = 0,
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
        // 〔판 13 · A46〕 그룹장 · 부그룹장이 가린 글은 '그룹장이 가린 글이에요' — 운영자 가림 · 칸 없음 · 모르는 값은 지금 글 그대로.
        val byLeader = TeamChatHideRules.isLeaderHidden(hidden, message.hiddenKind)
        val body = when {
            byLeader -> TeamChatHideText.leaderHiddenBody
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
            canBlock = !isMine && !deleted && !byLeader,
            senderKey = if (deleted) null else normalizedID(sender?.userId),
            sentAt = sentAt(message),
            mentions = if (hidden || body == null) emptyList() else TeamChatMentionRules.validRanges(body, message.mentions),
            mentionsMe = !hidden && !isMine && message.mentionsMe == true,
            reactions = if (hidden) emptyList() else ChatReactionRules.chips(message.reactions),
            canReact = !hidden && !photoUnshowable,
            hiddenByLeader = byLeader,
            replyTo = if (hidden) null else message.replyTo,
        )
    }

    /**
     * 보낸 시각(초). 맥 `GroupChatRuns.sentAt` 과 같은 차례 — 화면이 '시:분'으로 그리는 칸(created_at)을 먼저 보고(그린 시각과 묶음 경계가 어긋나지 않게),
     * 그 칸이 없거나 못 읽을 때만 created_epoch_ms.
     */
    fun sentAt(message: GroupChatMessage): Double? =
        message.createdAt?.let { SwiftISO8601.parse(it)?.timeIntervalSince1970 } ?: message.createdEpochMs?.let { it / 1000.0 }

    /** 〔판 20〕 아직 서버 줄이 아닌 내 글 한 줄(보내는 중 · 보내지 못함). */
    fun row(item: TeamChatOutgoing, me: String?): TeamChatRowModel = TeamChatRowModel(
        messageID = item.localID, isMine = true, sender = null, senderName = "", isDeletedSender = false, isHidden = false, body = item.body, photo = null,
        photoUnshowable = false, createdAt = null, canReport = false, canBlock = false, senderKey = normalizedID(me), sentAt = item.sentAt,
        replyTo = item.reply, outgoing = item.state,
    )

    /**
     * 방의 최근 쪽([incoming] · [startedSerial] 로 띄운 것)을 반영한 뒤 남길 내 글. 서버가 받은 글은 그 줄이 왔거나 더 나중에 띄운 쪽이면 걷고, 답은 못 받았지만
     * 실은 들어간 글은 **처음 나타난** 내 글(같은 글자 · 10분 안)과 하나씩 짝지어 걷는다(1:1 `MessagesPendingRules.reconcile` 과 같다). 안 나간 글은 짝짓지 않는다.
     * [known] = 이미 알던 줄 · 다른 글로 확정된 줄의 id.
     */
    fun outgoingLeft(
        outgoing: List<TeamChatOutgoing>, teamID: String, known: Set<Long>, incoming: List<GroupChatMessage>, me: String?, startedSerial: Int,
    ): List<TeamChatOutgoing> {
        val claimed = HashSet<Long>()
        return outgoing.filter { item ->
            if (item.teamID != teamID || item.state == TeamChatOutgoing.State.Queued) return@filter true
            val sent = item.state as? TeamChatOutgoing.State.Sent
            if (sent != null) return@filter startedSerial <= sent.serial && incoming.none { it.messageId == sent.messageID }
            val twin = incoming.firstOrNull { m ->
                m.messageId > item.afterID && m.messageId !in known && m.messageId !in claimed && m.body == item.body && m.photo == null &&
                    normalizedID(m.from?.userId) != null && normalizedID(m.from?.userId) == normalizedID(me) &&
                    sentAt(m)?.let { kotlin.math.abs(it - item.sentAt) <= com.yehsung.aingcheck.core.stores.messages.MessagesPendingRules.bodyMatchWindowSeconds } == true
            } ?: return@filter true
            claimed += twin.messageId
            false
        }
    }

    /** id 비교 꼴(앞뒤 공백 · 줄바꿈 걷고 소문자 · 비면 null) — 맥 `GroupChatRuns.normalized`. */
    fun normalizedID(id: String?): String? = id?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }

    /**
     * 카톡 꼴 묶음(대표 12-01 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐" — 아이폰 · 맥과 같은 규칙):
     * - 같은 사람이 이어 보낸 말(사이에 다른 사람 말이 없음)은 한 묶음 — 얼굴 · 별명은 첫 말에만([TeamChatRowModel.showsSender]).
     *   내 말끼리도 한 묶음이다(얼굴은 없지만 묶음 사이 여백을 같은 규칙으로 준다).
     * - 시각은 같은 사람 · **같은 분**으로 이어진 말의 마지막 말풍선에만. 분이 바뀌면 그 앞 말에도 시각이 선다(얼굴은 그대로 첫 말에만).
     *   같은 분 = 1970 기준 초를 60 으로 나눈 몫이 같다(날짜가 달라도 '13:05' 끼리 묶이지 않게 — KST 는 정시 차라 분 경계가 같다).
     *   보내지 못한 내 말에는 시각이 서지 않으니(느낌표) 윗말이 제 시각을 지킨다(1:1 과 같다).
     * - 탈퇴한 사람(id 를 모름)의 줄은 앞뒤와 묶지 않는다. 시각을 모르는 줄은 같은 분으로 잇지 않는다(늘 제 시각 자리 — 그릴 글자는 없다).
     * - 방금 차단한 사람 글은 이 함수 **앞에서** 걸러진다 — 그 사이에 있던 같은 사람 말은 다시 한 묶음이 된다.
     * 정본은 맥 · 아이폰 공용 `Sources/CheckCore/Group/GroupChatRuns.swift`(규칙 넷) — 그 파일의 시험 표를 TeamChatArrangeTest 가 그대로 잰다.
     * [rows] 는 화면 순서(오래된 → 최근).
     */
    fun arrange(rows: List<TeamChatRowModel>, zone: TimeZone = MessagesTime.kst): List<TeamChatRowModel> {
        val marked = mark(rows, zone)
        return marked.mapIndexed { index, row ->
            row.copy(opensGap = MessagesConversationRules.opensGap(startsRun = row.startsRun, timeAbove = marked.getOrNull(index - 1)?.timeVisible == true))
        }
    }

    private fun mark(rows: List<TeamChatRowModel>, zone: TimeZone): List<TeamChatRowModel> =
        rows.mapIndexed { index, row ->
            val previous = rows.getOrNull(index - 1)
            val next = rows.getOrNull(index + 1)
            val at = row.sentAt
            val continuesInMinute = next != null && !next.sendFailed && sameSpeaker(row, next) && at != null && next.sentAt?.let { minute(it) == minute(at) } == true
            row.copy(
                startsRun = previous == null || !sameSpeaker(previous, row),
                showsTime = !continuesInMinute,
                timeText = if (at != null && !continuesInMinute) MessageThreadBuilder.clockText(at, zone) else null,
            )
        }

    /** 같은 사람의 말인가 — 내 말끼리, 또는 보낸 사람 id 가 같은 남의 말끼리(id 를 모르면 아니다). */
    fun sameSpeaker(a: TeamChatRowModel, b: TeamChatRowModel): Boolean =
        if (a.isMine || b.isMine) a.isMine && b.isMine else a.senderKey != null && a.senderKey == b.senderKey

    private fun minute(seconds: Double): Long = floor(seconds / 60.0).toLong()

    /** 탭 배지 몫: 알림 끈 방은 뺀다(B안 보완). 음수는 0. */
    fun badge(rooms: List<TeamChatRoomRow>): Int = rooms.filter { !it.muted }.sumOf { maxOf(0L, it.unread) }.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
}

/** 〔판 13 · 반응〕 누른 사람 시트(그룹 — 칩 길게 누르기). [groups] 는 서버 답(아는 키만 · 표 차례). */
data class TeamChatReactionPeopleState(
    val teamID: String,
    val messageID: Long,
    /** 길게 누른 칩의 키(시트가 그 묶음을 맨 위에 둔다). */
    val focusKey: String?,
    val loading: Boolean = true,
    val failed: Boolean = false,
    val groups: List<com.yehsung.aingcheck.core.wire.models.GroupChatReactionPeopleGroup> = emptyList(),
)
