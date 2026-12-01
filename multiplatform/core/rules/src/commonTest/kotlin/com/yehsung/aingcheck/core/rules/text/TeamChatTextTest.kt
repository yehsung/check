// 계약: server-contract.md §3-6(team_chat_send · team_chat_send_photo 상태값) · §13-7(last) (g1)
// 〔판 10 · WP-12〕 대화방 보내기 상태값 → 문구 · 효과(방 닫기 · 숨김 · 사진 새 이름) · 미리보기 글자.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoRefusal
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
            "forbidden_word" to "쓸 수 없는 낱말이 들어 있어요",
            "flood" to "너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요",
            "blackout" to MessageNoticeText.blackout,
            "suspended" to "이용이 잠시 멈춘 계정이에요",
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

    // 〔다음 판 · 대표 #d_F8gVAH3dMZEJ "글 맞추기"〕 없으면: 서버가 금칙어 · 정지 · 너무 빨리로 거절할 때 안드로이드 글이 맥 · 아이폰(CheckCore 19d489cf ·
    // 맥 WorkTimerStoreGroupChat)과 갈리거나, 같은 거절을 1:1 · 대화방 · 확성기가 서로 다른 글로 말한다. 글자는 맥 · 아이폰 원문 그대로.
    @Test
    fun refusalWordingMatchesMacAndIphoneAcrossSendPaths() {
        assertEquals("쓸 수 없는 낱말이 들어 있어요", MessageNoticeText.forbiddenWord)
        assertEquals("이용이 잠시 멈춘 계정이에요", MessageNoticeText.suspended)
        assertEquals(MessageNoticeText.forbiddenWord, TeamChatText.sendEffect("forbidden_word").notice, "대화방 금칙어 = 1:1 글")
        assertEquals(MessageNoticeText.forbiddenWord, TeamChatText.sendEffect("forbidden_word", photo = true).notice, "대화방 사진도 같은 글")
        assertEquals(MessageNoticeText.suspended, TeamChatText.sendEffect("suspended").notice, "대화방 정지 = 1:1 글")
        assertEquals(MessageNoticeText.suspended, TeamChatText.suspended, "입구가 닫힌 쓰기 칸 위 줄도 같은 글")
        assertEquals("너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요", TeamChatText.sendEffect("flood").notice)
        assertEquals(MessageNoticeText.forbiddenWord, MegaphoneText.forbiddenWord, "확성기 금칙어 = 1:1 글")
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

    // 없으면: 한 시간 60장 거절(invalid_photo + reason rate_limited — 계약 §13-7 11-26 · G10)이 '다시 보내 주세요'로 보여 바로 다시 눌러도
    // 같은 거절을 받거나, 세 기기 공용 문구(맥 `GroupChatPhotoText.rateLimited` — 'N분 뒤에')와 글자가 갈린다. 글 보내기는 사유가 와도
    // invalid_photo 를 모른다. 〔WP-20 다시 뽑기 3〕 사유별 이름 처리는 맥 `handleGroupChatPhotoRefusal` 표 그대로.
    @Test
    fun photoRateLimitedReasonSaysWaitInsteadOfRetry() {
        val limited = TeamChatText.sendEffect("invalid_photo", photo = true, refusal = GroupChatPhotoRefusal.of("rate_limited", 1200))
        assertEquals("한 시간에 보낼 수 있는 사진을 다 보냈어요 · 20분 뒤에 다시 보내 주세요", limited.notice)
        assertEquals(TeamChatText.photoRateLimited(1200), limited.notice)
        assertTrue(limited.keepsPhotoName, "올라간 파일이 없다 — 같은 이름으로 다시 올린다")
        assertFalse(limited.renewsPhoto)
        val noSeconds = TeamChatText.sendEffect("invalid_photo", photo = true, refusal = GroupChatPhotoRefusal.of("rate_limited", null))
        assertEquals("한 시간에 보낼 수 있는 사진을 다 보냈어요 · 1분 뒤에 다시 보내 주세요", noSeconds.notice, "남은 초가 없으면 60초 → 1분")
        assertEquals(MessageNoticeText.invalid, TeamChatText.sendEffect("invalid_photo", photo = false, refusal = GroupChatPhotoRefusal.of("rate_limited", 60)).notice)
        assertEquals(
            TeamChatText.flood,
            TeamChatText.sendEffect("flood", photo = true, refusal = GroupChatPhotoRefusal.of("rate_limited", 60)).notice,
            "사유는 invalid_photo 에만",
        )
    }

    // 없으면: 사유마다 사진 이름 처리가 맥과 갈린다 — 서버가 '파일 없음'이라 했는데 새 이름을 지어 같은 사진이 두 장 올라가거나, 경로 · 크기 ·
    // 이미 붙은 사진인데 같은 이름을 다시 써 같은 거절을 받는다. 올리기가 거절된 뒤(403)의 '파일 없음' · 사유 없음은 '잠시 뒤에'(맥 photoUploadRefused).
    @Test
    fun photoRefusalNamingMatchesMac() {
        fun effect(reason: String?, uploadRefused: Boolean) =
            TeamChatText.sendEffect("invalid_photo", photo = true, refusal = GroupChatPhotoRefusal.of(reason, null), uploadRefused = uploadRefused)
        val missingAfterUpload = effect("missing", uploadRefused = false)
        assertEquals(TeamChatText.invalidPhoto, missingAfterUpload.notice)
        assertTrue(missingAfterUpload.keepsPhotoName, "올렸는데 없다 — 같은 이름으로 다시 올린다")
        assertFalse(missingAfterUpload.renewsPhoto)
        val missingAfterRefusal = effect("missing", uploadRefused = true)
        assertEquals("사진을 올리지 못했어요 · 잠시 뒤에 보내 주세요", missingAfterRefusal.notice)
        assertEquals(TeamChatText.photoUploadRefused, missingAfterRefusal.notice)
        assertTrue(missingAfterRefusal.keepsPhotoName)
        for (reason in listOf("bad_path", "bad_size", "used", "something_new")) {
            for (refused in listOf(false, true)) {
                val e = effect(reason, refused)
                assertEquals(TeamChatText.invalidPhoto, e.notice, "reason=$reason uploadRefused=$refused")
                assertTrue(e.renewsPhoto, "새 이름: reason=$reason")
                assertFalse(e.keepsPhotoName, "reason=$reason")
            }
        }
        val oldServer = effect(null, uploadRefused = false)
        assertEquals(TeamChatText.invalidPhoto, oldServer.notice, "사유 없음(옛 서버) · 올렸다 — 새 이름")
        assertTrue(oldServer.renewsPhoto)
        val oldServerRefused = effect(null, uploadRefused = true)
        assertEquals(TeamChatText.photoUploadRefused, oldServerRefused.notice, "사유 없음 · 올리기 거절 — '잠시 뒤에' · 이름 그대로")
        assertTrue(oldServerRefused.keepsPhotoName)
        assertFalse(oldServerRefused.renewsPhoto)
        assertEquals(TeamChatText.invalidPhoto, effect("", uploadRefused = false).notice, "빈 사유 = 사유 없음")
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

    // 〔다음 판 · 아잉이 이모티콘〕 없으면: 메시지 탭 대화방 줄 미리보기가 '[아잉:기쁨]' 날것 토큰으로 보이거나, 토큰이 섞인 평범한 글까지 바뀐다.
    @Test
    fun previewFoldsStickerTokenOnly() {
        assertEquals("가: 아잉이 기쁨", TeamChatText.preview("가", "[아잉:기쁨]"))
        assertEquals("아잉이 놀람", TeamChatText.preview(null, "[아잉:놀람]"))
        assertEquals("가: [아잉:기쁨] 좋아요", TeamChatText.preview("가", "[아잉:기쁨] 좋아요"), "토큰과 통째로 같을 때만")
        assertEquals("가: [아잉:없는것]", TeamChatText.preview("가", "[아잉:없는것]"))
    }

    // 〔다음 판 · 아이폰 대화방 줄〕 없으면: 내 글 미리보기가 내 별명으로 보이거나(아이폰 · 맥은 '나: …') · 빈 방 글이 아이폰과 다르다.
    @Test
    fun previewUsesMeForMyOwnLastMessage() {
        assertEquals("나: 안녕", TeamChatText.preview("새벽", "안녕", mine = true))
        assertEquals("나: 아잉이 기쁨", TeamChatText.preview("새벽", "[아잉:기쁨]", mine = true))
        assertEquals("아직 글이 없어요 · 첫 인사를 남겨 보세요", TeamChatText.preview("새벽", null, mine = true))
        assertEquals("2개", TeamChatText.sectionCount(2))
        assertEquals("80명", TeamChatText.memberCount(80))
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
