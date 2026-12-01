// 〔다음 판 · 대표 12-01 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐"〕 그룹 대화방 카톡 꼴 묶음 규칙(TeamChatRules.arrange):
// 얼굴 · 별명은 같은 사람 묶음의 첫 말에만 · 시각은 같은 사람 · 같은 분 묶음의 마지막 말풍선에만 · 보낸 사람 id 를 모르면 묶지 않음 ·
// 시각을 모르면 찍지 않고 분 묶음을 끊음 · created_at 이 created_epoch_ms 보다 먼저. 아이폰 · 맥과 같은 규칙이다(인계 chat-avatars-1201.md) —
// 맥 · 아이폰 공용 GroupChatRuns.swift 의 시험 표(HANDOFF-chat-avatars-1201.md)를 macRunsTableParity 가 글자 그대로 옮겨 잰다.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.GroupChatMessage
import com.yehsung.aingcheck.core.wire.models.PersonCard
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class TeamChatArrangeTest {
    private fun person(id: String, name: String) = PersonCard(id, name, character = "fox")

    private fun m(id: Long, from: String?, at: String?, deleted: Boolean = false, epochMs: Long? = null, name: String = "가나") =
        GroupChatMessage(
            messageId = id,
            from = from?.let { person(it, name) },
            fromDeleted = deleted,
            body = "글 $id",
            createdAt = at,
            createdEpochMs = epochMs,
        )

    /** UTC 2026-12-01 04:mm:ss = KST 13:mm:ss. */
    private fun t(mmss: String) = "2026-12-01T04:$mmss" + "Z"

    private fun arrange(vararg ms: GroupChatMessage) = TeamChatRules.arrange(ms.map { TeamChatRules.row(it, ME) })

    // 없으면: 같은 사람이 이어 보낸 말마다 얼굴 · 별명이 서거나(지금 아이폰처럼 줄마다 별명), 다른 사람 말 뒤에도 얼굴이 빠지거나, 내 말에 얼굴이 선다.
    @Test
    fun faceAndNameOnlyOnFirstOfSameSpeakerRun() {
        val rows = arrange(
            m(1, GA, t("05:01")), m(2, GA, t("05:20")), m(3, NA, t("05:30"), name = "나다"),
            m(4, ME.uppercase(), t("06:00")), m(5, ME, t("06:10")), m(6, GA, t("07:00")),
        )
        assertEquals(listOf(true, false, true, false, false, true), rows.map { it.showsSender })
        assertEquals(listOf(true, false, true, true, false, true), rows.map { it.startsRun }, "내 말도 묶음 첫 줄에 여백(얼굴은 없음)")
        assertEquals(listOf(false, false, false, true, true, false), rows.map { it.isMine }, "내 id 는 대소문자를 가리지 않는다")
    }

    // 없으면: 같은 분에 이어 보낸 말마다 시각이 찍히거나, 분이 바뀌었는데 앞 말의 시각이 빠지거나, 분이 바뀌었다고 얼굴이 다시 선다.
    @Test
    fun timeOnlyOnLastBubbleOfSameMinuteRun() {
        val rows = arrange(
            m(1, GA, t("05:01")), m(2, GA, t("05:59")), m(3, GA, t("06:00")),
            m(4, NA, t("06:10"), name = "나다"), m(5, ME, t("06:20")), m(6, ME, t("06:40")),
        )
        assertEquals(listOf(null, "13:05", "13:06", "13:06", null, "13:06"), rows.map { it.timeText })
        assertEquals(listOf(true, false, false, true, false, false), rows.map { it.showsSender }, "분이 바뀌어도 같은 사람이면 얼굴은 첫 말에만")
    }

    // 없으면: 어제 13:05 와 오늘 13:05 가 한 분으로 묶여 어제 말의 시각이 사라진다.
    @Test
    fun sameClockOnDifferentDaysIsNotOneMinute() {
        val rows = arrange(m(1, GA, "2026-11-30T04:05:10Z"), m(2, GA, "2026-12-01T04:05:20Z"))
        assertEquals(listOf("13:05", "13:05"), rows.map { it.timeText })
        assertEquals(listOf(true, false), rows.map { it.showsSender })
    }

    // 없으면: 탈퇴한 사람 둘이 한 사람처럼 묶여 둘째 말의 얼굴 · 별명이 사라진다. id 가 남아 있어도(from_deleted) 모르는 사람으로 센다(맥 규칙 ④).
    @Test
    fun unknownSendersAreNeverMerged() {
        val rows = arrange(
            m(1, null, t("05:01"), deleted = true), m(2, null, t("05:02"), deleted = true),
            m(3, GA, t("05:03"), deleted = true), m(4, GA, t("05:04"), deleted = true),
        )
        assertEquals(listOf(true, true, true, true), rows.map { it.showsSender })
        assertEquals(listOf("13:05", "13:05", "13:05", "13:05"), rows.map { it.timeText })
        assertTrue(rows.all { it.senderName == TeamChatText.deletedUser && it.sender == null && it.senderKey == null }, "탈퇴한 사람은 기본 그림 · '탈퇴한 사용자'")
    }

    // 없으면: 시각 칸이 빈 줄에 '09:00' 같은 가짜 시각이 서거나, 그 줄을 건너 앞뒤 말이 한 분으로 묶여 앞 말의 시각이 빠진다.
    @Test
    fun missingTimeShowsNoClockAndBreaksTheMinuteRun() {
        val rows = arrange(m(1, GA, t("05:01")), m(2, GA, null), m(3, GA, t("05:30")))
        assertEquals(listOf("13:05", null, "13:05"), rows.map { it.timeText })
        assertEquals(listOf(true, false, false), rows.map { it.showsSender })
    }

    // 없으면: 화면이 그리는 칸(created_at)과 다른 칸(epoch)으로 묶음을 갈라 맥 · 아이폰과 시각 자리가 어긋나거나, created_at 이 없을 때 시각을 잃는다.
    @Test
    fun createdAtWinsThenEpochFallback() {
        val both = TeamChatRules.row(m(1, GA, t("05:01"), epochMs = 1_796_101_140_000L), ME)
        assertEquals("13:05", TeamChatRules.arrange(listOf(both)).single().timeText, "created_at 먼저(맥 GroupChatRuns.sentAt)")
        assertEquals(1_796_101_140.0, TeamChatRules.row(m(2, GA, null, epochMs = 1_796_101_140_000L), ME).sentAt, "created_at 이 없으면 epoch")
        assertEquals(1_796_101_140.0, TeamChatRules.row(m(3, GA, "시각 아님", epochMs = 1_796_101_140_000L), ME).sentAt, "못 읽으면 epoch")
        assertEquals(null, TeamChatRules.row(m(4, GA, "시각 아님"), ME).sentAt, "둘 다 없으면 시각 없음")
    }

    /** 맥 표 한 줄의 재료(보낸 사람 id · 내 말인가 · 시각) — 맥 `GroupChatRunInput(senderID:isMine:sentAt:)` 의 짝. */
    private fun input(sender: String?, mine: Boolean, hhmmss: String?) = TeamChatRowModel(
        messageID = 0, isMine = mine, sender = null, senderName = "", isDeletedSender = false, isHidden = false, body = null, photo = null,
        photoUnshowable = false, createdAt = null, canReport = false, canBlock = false,
        senderKey = TeamChatRules.normalizedID(sender),
        sentAt = hhmmss?.let { requireNotNull(SwiftISO8601.parse("2026-12-01T${it}Z")).timeIntervalSince1970 },
    )

    // 없으면: 안드로이드만 맥 · 아이폰과 다른 말풍선에 얼굴 · 시각을 붙인다(세 기기 같은 규칙 — 맥 HANDOFF-chat-avatars-1201.md 시험 표 여섯 줄 그대로).
    @Test
    fun macRunsTableParity() {
        fun check(inputs: List<TeamChatRowModel>, sender: String, time: String) {
            val marks = TeamChatRules.arrange(inputs)
            fun flags(text: String) = text.split(" ").map { it == "T" }
            assertEquals(flags(sender), marks.map { it.showsSender }, "showsSender $sender")
            assertEquals(flags(time), marks.map { it.showsTime }, "showsTime $time")
        }
        check(listOf(input("a", false, "11:35:01"), input("a", false, "11:35:10"), input("a", false, "11:35:20"), input("a", false, "11:35:59")), "T F F F", "F F F T")
        check(listOf(input("a", false, "10:00:10"), input("a", false, "10:00:59"), input("a", false, "10:01:00"), input("a", false, "10:03:00")), "T F F F", "F T T T")
        check(listOf(input("A0", false, "09:00:00"), input("b1", false, "09:00:05"), input("a0", false, "09:00:06"), input("A0", false, "09:00:07")), "T T T F", "T T F T")
        check(listOf(input(ME, true, "12:00:01"), input(ME, true, "12:00:30"), input(null, true, null), input("x", false, "12:00:40")), "F F F T", "F T T T")
        check(listOf(input(null, false, "08:00:00"), input(null, false, "08:00:01"), input("a", false, "08:00:02")), "T T T", "T T T")
        check(listOf(input("same", false, "07:00:00"), input("same", true, "07:00:01")), "T F", "T T")
    }

    private companion object {
        const val ME = "aaaaaaaa-0000-4000-8000-000000000001"
        const val GA = "bbbbbbbb-0000-4000-8000-000000000002"
        const val NA = "cccccccc-0000-4000-8000-000000000003"
    }
}
