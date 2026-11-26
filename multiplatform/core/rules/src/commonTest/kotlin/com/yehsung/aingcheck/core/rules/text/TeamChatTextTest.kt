// 계약: server-contract.md §3-6(team_chat_send · team_chat_send_photo 상태값) · §13-7(last) (g1)
// 〔판 10 · WP-12〕 대화방 보내기 상태값 → 문구 · 효과(방 닫기 · 숨김 · 사진 새 이름) · 미리보기 글자.
package com.yehsung.aingcheck.core.rules.text

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TeamChatTextTest {
    // 없으면: 서버 상태값 하나가 일반 실패로 접히거나(금칙어 · 폭주 · 조용한 시간 · 정지), not_member 에 방이 안 닫히고, not_enabled 에 입구가 남는다.
    @Test
    fun sendStatusesMapToTheirSentences() {
        val cases = listOf(
            "forbidden_word" to "쓸 수 없는 말이 들어 있어요",
            "flood" to "잠시 뒤에 다시 보내 주세요",
            "blackout" to MessageNoticeText.blackout,
            "suspended" to "이용이 정지돼 지금은 대화방에 글을 보낼 수 없어요 · 제보는 지금도 보낼 수 있어요",
            "too_long" to MessageNoticeText.tooLong(200),
            "not_text" to MessageNoticeText.notText,
            "not_member" to TeamChatText.closedNotMember,
            "not_enabled" to TeamChatText.notEnabled,
            "slow_down" to MessageNoticeText.invalid,
        )
        for ((status, sentence) in cases) assertEquals(sentence, TeamChatText.sendEffect(status).notice, status)
        assertNull(TeamChatText.sendEffect("ok").notice)
        assertNull(TeamChatText.sendEffect("ok", photo = true).notice)
        assertTrue(TeamChatText.sendEffect("not_member").closesRoom)
        assertTrue(TeamChatText.sendEffect("not_enabled").hidesEntries)
        assertFalse(TeamChatText.sendEffect("flood").closesRoom)
        assertEquals(MessageNoticeText.invalid, TeamChatText.sendEffect(null).notice, "상태값 없음 = 일반 실패")
    }

    // 없으면: 글 보내기가 사진 전용 상태값(invalid_photo)을 아는 척하거나, 사진 보내기가 그 값에 새 이름을 짓지 않는다.
    @Test
    fun invalidPhotoOnlyForPhotoSends() {
        val photo = TeamChatText.sendEffect("invalid_photo", photo = true)
        assertEquals("사진을 보내지 못했어요 · 다시 보내 주세요", photo.notice)
        assertTrue(photo.renewsPhoto)
        val text = TeamChatText.sendEffect("invalid_photo", photo = false)
        assertEquals(MessageNoticeText.invalid, text.notice)
        assertFalse(text.renewsPhoto)
    }

    // 없으면: 대화방 줄 미리보기가 빈칸이거나 클라가 이름을 지어낸다(탈퇴한 사람은 서버 글 '탈퇴한 사용자' 그대로).
    @Test
    fun previewUsesServerTextOnly() {
        assertEquals("가: 안녕", TeamChatText.preview("가", "안녕"))
        assertEquals("탈퇴한 사용자: 사진", TeamChatText.preview("탈퇴한 사용자", "사진"))
        assertEquals("안녕", TeamChatText.preview(null, "안녕"))
        assertEquals(TeamChatText.emptyPreview, TeamChatText.preview("가", null))
        assertEquals("우리 대화방, 안 읽은 글 3개, 알림 끔", TeamChatText.rowAccessibility("우리", 3, muted = true))
        assertEquals("우리 대화방", TeamChatText.rowAccessibility("우리", 0, muted = false))
    }

    // 〔다듬기 3〕 대화방 글 신고는 그룹 길 신고 표 그대로(아이폰 1.0.20) — 제목 '이 글을 신고할까요?' · 1:1 접수 문구('신고를 접수했어요 …')가 아니다.
    @Test
    fun reportStatuses() {
        assertEquals("이 글을 신고할까요?", TeamChatText.reportTitle)
        assertEquals("신고를 받았어요 · 운영자가 확인해요", TeamChatText.reportNotice("ok"))
        assertEquals("오늘은 더 신고할 수 없어요", TeamChatText.reportNotice("rate_limit"))
        assertEquals("지금은 할 수 없어요", TeamChatText.reportNotice("invalid"))
        for (other in listOf("invalid_reason", "too_long", "unauthorized", "not_enabled", "brand_new_word", null)) {
            assertEquals("잠시 뒤 다시 시도해 주세요", TeamChatText.reportNotice(other), "$other")
        }
        // 기준선: 1:1 신고 접수 문구는 판 9 그대로 남아 있다(다른 글자).
        assertEquals("신고를 접수했어요 · 24시간 안에 확인할게요", BlockReportText.reportSentNotice)
    }
}
