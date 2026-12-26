// 〔대표 — 대화방에서 앞 메시지의 시각과 다음 사진이 붙어 보인다〕 윗말에 시각이 보이면 같은 사람이 이어 보낸 말이라도 묶음 사이만큼 띄운다(아이폰 · 맥과 같은 규칙).
// 시각이 없는 같은 분 묶음 안은 좁은 그대로다. 1:1(MessagesConversationRules.items)과 그룹 대화방(TeamChatRules.arrange)이 한 규칙을 쓴다.
// 실제 화면의 칸은 ui 의 ChatTimeGapDesktopTest 가 잰다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.stores.teamchat.TeamChatOutgoing
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatRowModel
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatRules
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupChatMessage
import com.yehsung.aingcheck.core.wire.models.GroupChatPhoto
import com.yehsung.aingcheck.core.wire.models.MessageHistoryEntry
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.core.wire.models.PersonCard
import kotlin.test.Test
import kotlin.test.assertEquals

class ChatTimeGapTest {
    private enum class Kind { text, sticker, photo }

    private fun body(kind: Kind): String = when (kind) {
        Kind.text -> "글"
        Kind.sticker -> "[아잉:기쁨]"
        Kind.photo -> ""
    }

    // ---------------------------------------------------------------- 1:1

    private fun direct(id: String, mine: Boolean, at: Double, kind: Kind = Kind.text) = MessageEntry(
        MessageHistoryEntry(
            id = id, peerUserID = PEER, peerName = "민트", peerAvatarURL = null, body = body(kind), createdAt = SwiftDate(BASE + at), isMine = mine,
            photo = if (kind == Kind.photo) MessagePhotoAttachment("$PEER/$FILE.jpg", 640, 480) else null,
        ),
    )

    private fun pending(id: String, state: MessagesPendingOutgoing.State, at: Double = 300.0) =
        MessagesPendingOutgoing(id, PEER, "보내는 말", SwiftDate(BASE + at), state)

    private fun items(entries: List<MessageEntry>, pending: List<MessagesPendingOutgoing> = emptyList()): List<MessagesConversationItem> =
        MessagesConversationRules.items(entries, emptyList(), emptyMap(), pending, receiptsAvailable = true, now = SwiftDate(BASE + 300))

    /** 말마다 '묶음 사이만큼 띄우는가'(날짜 줄은 뺀다). */
    private fun gaps(items: List<MessagesConversationItem>): List<Boolean> = items.mapNotNull {
        when (it) {
            is MessagesConversationItem.bubble -> it.line.opensGap
            is MessagesConversationItem.pending -> it.opensGap
            is MessagesConversationItem.day, is MessagesConversationItem.poke -> null
        }
    }

    // 없으면: 분이 바뀌어 윗말에 시각이 섰는데 아래 사진이 그 글자에 붙는다 — 또는 같은 분에 이어 보낸 말까지 벌어진다.
    @Test
    fun directEveryPairOpensOnlyUnderAVisibleTime() {
        for (mine in listOf(true, false)) for (above in Kind.entries) for (below in Kind.entries) {
            val at = "내 말 $mine · $above → $below"
            assertEquals(listOf(false, true), gaps(items(listOf(direct("a", mine, 0.0, above), direct("b", mine, 60.0, below)))), "$at (윗말에 시각)")
            assertEquals(listOf(false, false), gaps(items(listOf(direct("a", mine, 0.0, above), direct("b", mine, 5.0, below)))), "$at (같은 분)")
        }
    }

    // 없으면: 말한 쪽이 바뀐 자리가 좁아지거나, 날짜 줄 아래 첫 말이 날짜 줄 여백에 더해 또 벌어진다.
    @Test
    fun directSpeakerChangeStaysOpenAndDayLineAddsNothing() {
        assertEquals(listOf(false, true, true), gaps(items(listOf(direct("a", true, 0.0), direct("b", false, 5.0), direct("c", true, 60.0)))))
        val overnight = items(listOf(direct("a", true, -86_400.0), direct("b", true, 0.0)))
        assertEquals(2, overnight.count { it is MessagesConversationItem.day }, "준비: 날짜 줄이 둘이 아니다")
        assertEquals(listOf(false, false), gaps(overnight), "날짜 줄은 제 여백이 있다")
    }

    // 없으면: 보내는 중인 말이 윗말의 시각에 붙었다가 이력이 온 뒤에야 벌어진다 — 또는 보내는 중 줄끼리 벌어진다.
    @Test
    fun directPendingOpensUnderTheLastBubbleOnly() {
        val waiting = listOf(
            pending("p1", MessagesPendingOutgoing.State.failed), pending("p2", MessagesPendingOutgoing.State.sending), pending("p3", MessagesPendingOutgoing.State.queued),
        )
        for (mine in listOf(true, false)) {
            assertEquals(listOf(false, true, false, false), gaps(items(listOf(direct("a", mine, 0.0)), waiting)), "윗말이 내 말 $mine")
        }
        assertEquals(listOf(false, false, false), gaps(items(emptyList(), waiting)), "날짜 줄 바로 아래")
    }

    /** 말마다 곁에 선 시각(없으면 null · 날짜 줄은 뺀다). */
    private fun times(items: List<MessagesConversationItem>): List<String?> = items.mapNotNull {
        when (it) {
            is MessagesConversationItem.bubble -> listOf(it.line.clockText.takeIf { _ -> it.line.showsTime })
            is MessagesConversationItem.pending -> listOf(it.timeText)
            is MessagesConversationItem.day, is MessagesConversationItem.poke -> null
        }
    }.flatten()

    // 없으면: 같은 분에 이어 보낼 때마다 새 말이 넓게 섰다가 다 보내지면 좁아져 줄이 튄다.
    @Test
    fun directSendingRowStandsWhereTheSentOneWill() {
        val moving = listOf(MessagesPendingOutgoing.State.queued, MessagesPendingOutgoing.State.sending, MessagesPendingOutgoing.State.sent(1))
        for (mine in listOf(true, false)) for (above in Kind.entries) for (at in listOf(5.0, 60.0)) {
            val landed = items(listOf(direct("a", mine, 0.0, above), direct("b", true, at)))
            for (state in moving) {
                val sending = items(listOf(direct("a", mine, 0.0, above)), listOf(pending("p", state, at)))
                assertEquals(gaps(landed), gaps(sending), "칸 · 윗말이 내 말 $mine · $above · ${at}초 뒤 · $state")
                assertEquals(times(landed), times(sending), "시각 · 윗말이 내 말 $mine · $above · ${at}초 뒤 · $state")
            }
        }
        val two = listOf(pending("p1", MessagesPendingOutgoing.State.sending, 5.0), pending("p2", MessagesPendingOutgoing.State.queued, 6.0))
        assertEquals(listOf(false, false, false), gaps(items(listOf(direct("a", true, 0.0)), two)))
        assertEquals(listOf(null, null, "14:05"), times(items(listOf(direct("a", true, 0.0)), two)), "시각은 마지막 말 하나에만")
    }

    // 없으면: 보내지 못한 줄이 윗말의 시각을 가져가 아무 데도 시각이 없거나, 되돌아온 시각에 느낌표 줄이 붙는다.
    @Test
    fun aFailedRowGivesTheTimeBack() {
        val failed = items(listOf(direct("a", true, 0.0)), listOf(pending("p", MessagesPendingOutgoing.State.failed, 5.0)))
        assertEquals(listOf("14:05", null), times(failed), "1:1 시각")
        assertEquals(listOf(false, true), gaps(failed), "1:1 칸")
        val rows = arrayOf(room(1, ME, 0.0), local(-1, 5.0, TeamChatOutgoing.State.Failed))
        assertEquals(listOf(true, false), roomTimes(*rows), "그룹 시각")
        assertEquals(listOf(true, true), roomGaps(*rows), "그룹 칸")
    }

    // ---------------------------------------------------------------- 그룹 대화방

    private fun room(id: Long, from: String, at: Double?, kind: Kind = Kind.text): TeamChatRowModel = TeamChatRules.row(
        GroupChatMessage(
            messageId = id, from = PersonCard(from, "가나", character = "fox"), fromDeleted = false,
            body = body(kind).takeIf { it.isNotEmpty() }, photo = if (kind == Kind.photo) GroupChatPhoto("$PEER/$from/$FILE.jpg", 640, 480) else null,
            createdEpochMs = at?.let { ((BASE + it) * 1000).toLong() },
        ),
        ME,
    )

    private fun local(id: Long, at: Double, state: TeamChatOutgoing.State): TeamChatRowModel =
        TeamChatRules.row(TeamChatOutgoing(localID = id, teamID = "t", body = "보내는 말", clientMessageID = "c$id", sentAt = BASE + at, state = state), ME)

    private fun roomGaps(vararg rows: TeamChatRowModel): List<Boolean> = TeamChatRules.arrange(rows.toList()).map { it.opensGap }

    private fun roomTimes(vararg rows: TeamChatRowModel): List<Boolean> = TeamChatRules.arrange(rows.toList()).map { it.timeVisible }

    // 없으면: 그룹 대화방에서 보내는 중과 다 보내졌을 때의 칸이 달라져 줄이 튄다.
    @Test
    fun roomSendingRowStandsWhereTheSentOneWill() {
        val moving = listOf(TeamChatOutgoing.State.Queued, TeamChatOutgoing.State.Sending, TeamChatOutgoing.State.Sent(2, 1))
        for (from in listOf(ME, PEER)) for (above in Kind.entries) for (at in listOf(5.0, 60.0)) for (state in moving) {
            val label = "$from · $above · ${at}초 뒤 · $state"
            assertEquals(roomGaps(room(1, from, 0.0, above), room(2, ME, at)), roomGaps(room(1, from, 0.0, above), local(-1, at, state)), "칸 · $label")
            assertEquals(roomTimes(room(1, from, 0.0, above), room(2, ME, at)), roomTimes(room(1, from, 0.0, above), local(-1, at, state)), "시각 · $label")
        }
    }

    // 없으면: 그룹 대화방만 윗말의 시각과 아래 사진이 붙는다.
    @Test
    fun roomEveryPairOpensOnlyUnderAVisibleTime() {
        for (from in listOf(ME, PEER)) for (above in Kind.entries) for (below in Kind.entries) {
            val at = "$from · $above → $below"
            assertEquals(listOf(true, true), roomGaps(room(1, from, 0.0, above), room(2, from, 60.0, below)), "$at (윗말에 시각)")
            assertEquals(listOf(true, false), roomGaps(room(1, from, 0.0, above), room(2, from, 5.0, below)), "$at (같은 분)")
        }
    }

    // 없으면: 시각을 몰라 글자가 없는 줄 · 시각 자리에 느낌표가 선 줄 아래까지 벌어진다.
    @Test
    fun roomNeedsATimeThatIsActuallyDrawn() {
        assertEquals(listOf(true, false), roomGaps(room(1, PEER, null), room(2, PEER, 0.0)), "시각을 모르는 줄")
        assertEquals(
            listOf(true, true, false), roomGaps(room(1, ME, 0.0), local(-1, 60.0, TeamChatOutgoing.State.Failed), local(-2, 120.0, TeamChatOutgoing.State.Sending)),
            "보내지 못한 줄",
        )
        assertEquals(listOf(true, false, true), roomGaps(room(1, ME, 0.0), local(-1, 5.0, TeamChatOutgoing.State.Sending), local(-2, 60.0, TeamChatOutgoing.State.Queued)))
    }

    private companion object {
        /** 분이 막 시작한 때(60 으로 나누어떨어진다) — 14:05 KST. */
        const val BASE = 1_789_621_500.0
        const val ME = "aaaaaaaa-0000-4000-8000-000000000001"
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val FILE = "0f8fad5b-d9cb-469f-a165-70867728950e"
    }
}
