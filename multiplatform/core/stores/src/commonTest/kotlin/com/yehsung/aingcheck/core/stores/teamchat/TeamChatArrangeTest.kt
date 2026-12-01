// 〔다음 판 · 대표 12-01 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐"〕 그룹 대화방 카톡 꼴 묶음 규칙(TeamChatRules.arrange):
// 얼굴 · 별명은 같은 사람 묶음의 첫 말에만 · 시각은 같은 사람 · 같은 분 묶음의 마지막 말풍선에만 · 보낸 사람 id 를 모르면 묶지 않음 ·
// 시각을 모르면 찍지 않고 분 묶음을 끊음 · created_epoch_ms 가 created_at 보다 먼저. 아이폰 · 맥과 같은 규칙이다(인계 chat-avatars-1201.md).
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.TeamChatText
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

    // 없으면: id 가 빠진 탈퇴한 사람 둘이 한 사람처럼 묶여 둘째 말의 얼굴 · 별명이 사라진다. id 가 남은 탈퇴한 사람은 그 사람끼리 묶는다.
    @Test
    fun unknownSendersAreNeverMerged() {
        val rows = arrange(
            m(1, null, t("05:01"), deleted = true), m(2, null, t("05:02"), deleted = true),
            m(3, GA, t("05:03"), deleted = true), m(4, GA, t("05:04"), deleted = true),
        )
        assertEquals(listOf(true, true, true, false), rows.map { it.showsSender })
        assertEquals(listOf("13:05", "13:05", null, "13:05"), rows.map { it.timeText })
        assertTrue(rows.all { it.senderName == TeamChatText.deletedUser && it.sender == null }, "탈퇴한 사람은 기본 그림 · '탈퇴한 사용자'")
    }

    // 없으면: 시각 칸이 빈 줄에 '09:00' 같은 가짜 시각이 서거나, 그 줄을 건너 앞뒤 말이 한 분으로 묶여 앞 말의 시각이 빠진다.
    @Test
    fun missingTimeShowsNoClockAndBreaksTheMinuteRun() {
        val rows = arrange(m(1, GA, t("05:01")), m(2, GA, null), m(3, GA, t("05:30")))
        assertEquals(listOf("13:05", null, "13:05"), rows.map { it.timeText })
        assertEquals(listOf(true, false, false), rows.map { it.showsSender })
    }

    // 없으면: 서버가 정수 ms 를 함께 줘도 글자 시각을 읽어(소수초 · 시간대 해석 갈림) 시각이 어긋난다.
    @Test
    fun epochMillisWinsOverText() {
        val row = TeamChatRules.row(m(1, GA, t("05:01"), epochMs = 1_796_101_140_000L), ME)
        assertEquals(1_796_101_140.0, row.sentAt)
        assertEquals("13:59", TeamChatRules.arrange(listOf(row)).single().timeText)
        assertEquals(null, TeamChatRules.row(m(2, GA, "시각 아님"), ME).sentAt, "못 읽는 글자는 시각 없음")
    }

    private companion object {
        const val ME = "aaaaaaaa-0000-4000-8000-000000000001"
        const val GA = "bbbbbbbb-0000-4000-8000-000000000002"
        const val NA = "cccccccc-0000-4000-8000-000000000003"
    }
}
