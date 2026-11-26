// 〔판 10 · 다듬기 3〕 그룹 길 신고 한 벌(아이폰 1.0.20 report-profile-alignment.md · 서버 초안 report_target):
//  ① 이유는 서버 CHECK 넷 · 화면 글자는 1:1 신고와 같다(명세 ◇ 다섯이 아니다).
//  ② '기타'일 때만 직접 적기 · 200 유니코드 스칼라(서버 char_length) · 넘치면 보내지 않고 안내(자르지 않는다) · 빈 글은 null.
//  ③ 결과 표(ok · rate_limit · invalid · 그 밖) · legacy 1:1 문구(판 9 — Swift 골든)는 그대로.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GroupReportRulesTest {
    // 없으면: 명세 ◇ 다섯('욕설·혐오' · '성적인 내용' · '광고·스팸' · '사칭' · '그 밖')이 서버에 가서 셋이 invalid_reason 이 된다.
    @Test
    fun reasonsAreTheFourServerValuesWithOneToOneLabels() {
        assertEquals(listOf("spam", "harassment", "inappropriate", "other"), GroupReportRules.reasons.map { it.rawValue })
        assertEquals(listOf("스팸", "욕설·괴롭힘", "부적절한 내용", "기타"), GroupReportRules.reasons.map(GroupReportRules::label))
        // 1:1 신고 시트 · 운영자 화면과 같은 글자(같은 열거).
        assertEquals(ContentReportReason.entries.map { it.label }, GroupReportRules.reasons.map(GroupReportRules::label))
    }

    @Test
    fun detailFieldOnlyForOtherAndPlaceholder() {
        assertEquals("직접 적기", GroupReportText.detailPlaceholder)
        assertTrue(GroupReportRules.showsDetail(ContentReportReason.other))
        for (reason in listOf(ContentReportReason.spam, ContentReportReason.harassment, ContentReportReason.inappropriate, null)) {
            assertFalse(GroupReportRules.showsDetail(reason), "$reason")
            // 칸이 없는 이유면 숨은 글은 싣지 않고(null) · 길이도 막지 않는다.
            assertNull(GroupReportRules.detailPayload(reason, "숨은 글"), "$reason")
            assertTrue(GroupReportRules.isDetailWithinLimit(reason, "가".repeat(500)), "$reason")
        }
    }

    // 없으면: 200자를 넘긴 글이 잘려 나가거나(사용자가 모르는 채 내용이 바뀐다) 서버 too_long 으로만 알게 된다.
    @Test
    fun twoHundredScalarsIsTheLimitAndOverflowIsNeverTruncated() {
        val other = ContentReportReason.other
        val exact = "가".repeat(200)
        val over = "가".repeat(201)
        assertTrue(GroupReportRules.isDetailWithinLimit(other, exact))
        assertEquals(exact, GroupReportRules.detailPayload(other, exact), "200자는 그대로 싣는다")
        assertFalse(GroupReportRules.isDetailWithinLimit(other, over))
        assertEquals("자세한 내용은 200자까지예요", GroupReportRules.overflowNotice(other, over))
        assertNull(GroupReportRules.overflowNotice(other, exact))
        assertFalse(GroupReportRules.canSubmit(other, over, isSending = false), "넘친 글을 보낼 수 있다")
        assertTrue(GroupReportRules.canSubmit(other, exact, isSending = false))
        // 자르지 않는다: 넘친 글의 payload 도 원문 그대로다(보내는 문은 overflowNotice 가 먼저 막는다).
        assertEquals(over, GroupReportRules.detailPayload(other, over))
        // 눈금은 유니코드 스칼라(UTF-16 이 아니다) — 이모지 200개(UTF-16 400칸)는 상한 안, 201개는 넘침. 1:1 과 같은 셈.
        val emoji = "😀".repeat(200)
        assertEquals(400, emoji.length)
        assertTrue(GroupReportRules.isDetailWithinLimit(other, emoji))
        assertFalse(GroupReportRules.isDetailWithinLimit(other, emoji + "😀"))
        assertEquals(ContentReportDetail.isWithinLimit(emoji + "😀"), GroupReportRules.isDetailWithinLimit(other, emoji + "😀"))
        assertEquals("200/200", GroupReportRules.counterText(emoji))
        assertEquals("0/200", GroupReportRules.counterText(""))
    }

    @Test
    fun emptyOrBlankDetailIsNullAndTrimmed() {
        val other = ContentReportReason.other
        assertNull(GroupReportRules.detailPayload(other, ""))
        assertNull(GroupReportRules.detailPayload(other, "   \n  "))
        assertEquals("방 이름이 이상해요", GroupReportRules.detailPayload(other, "  방 이름이 이상해요 \n"))
        // 빈 '기타'도 보낼 수 있다(직접 적기는 선택).
        assertTrue(GroupReportRules.canSubmit(other, "", isSending = false))
        assertFalse(GroupReportRules.canSubmit(null, "", isSending = false), "이유 없이 보냈다")
        assertFalse(GroupReportRules.canSubmit(ContentReportReason.spam, "", isSending = true), "보내는 중에 또 보냈다")
    }

    // 없으면: invalid 가 '이미 사라진 글이에요' 같은 1:1 문구로 · rate_limit 이 화면마다 다른 말로 · 모르는 낱말이 성공으로 접힌다.
    @Test
    fun resultTextTable() {
        assertEquals("신고를 받았어요 · 운영자가 확인해요", GroupReportText.result("ok"))
        assertEquals("오늘은 더 신고할 수 없어요", GroupReportText.result("rate_limit"))
        assertEquals("지금은 할 수 없어요", GroupReportText.result("invalid"))
        for (status in listOf("invalid_reason", "too_long", "unauthorized", "brand_new_word", "", null)) {
            assertEquals("잠시 뒤 다시 시도해 주세요", GroupReportText.result(status), "$status")
            assertEquals("잠시 뒤 다시 시도해 주세요", GroupReportText.refusal(status), "$status")
        }
        assertNull(GroupReportText.refusal("ok"))
        assertEquals("지금은 할 수 없어요", GroupReportText.refusal("invalid"))
        // 던져진 오류: 취소는 말하지 않는다 · 연결은 1:1 과 같은 줄 · 그 밖은 '잠시 뒤 …'.
        assertNull(GroupReportText.failure(BlockReportFailure.cancelled))
        assertEquals("신고를 보내지 못했어요 — 연결을 확인하고 다시 시도해 주세요", GroupReportText.failure(BlockReportFailure.network))
        assertEquals("잠시 뒤 다시 시도해 주세요", GroupReportText.failure(BlockReportFailure.rejected))
        assertEquals("잠시 뒤 다시 시도해 주세요", GroupReportText.failure(BlockReportFailure.serverNotReady))
    }

    @Test
    fun sheetTitlesAndPersonButtons() {
        assertEquals("구름님을 신고할까요?", GroupReportText.profileTitle("구름"))
        assertEquals("이 그룹을 신고할까요?", GroupReportText.groupTitle)
        assertEquals("이 글을 신고할까요?", GroupReportText.messageTitle)
        assertEquals("신고하고 차단", GroupReportText.reportAndBlock)
        assertEquals("신고한 뒤 차단해요 · 차단하면 서로 메시지를 주고받을 수 없어요", GroupReportText.reportAndBlockNote)
        assertEquals(listOf("메시지 보내기", "신고", "차단"), listOf(GroupReportText.sendMessage, GroupReportText.report, GroupReportText.block))
    }

    // 없으면: 그룹 표를 고치다 legacy 1:1 문구(판 9 — Swift 골든이 잠근 것)까지 바뀐다(DV-09).
    @Test
    fun legacyOneToOneTextsAreUnchanged() {
        assertEquals("신고를 접수했어요 · 24시간 안에 확인할게요", BlockReportText.reportSentNotice)
        assertEquals("이미 사라진 글이에요", BlockReportText.reportTargetGone)
        assertEquals("이미 떠났거나 신고할 수 없는 사람이에요", BlockReportText.reportPersonGone)
        assertEquals("신고하기", BlockReportText.reportTitle)
        assertEquals("자세히 (선택)", BlockReportText.reportDetailHeader)
        assertEquals("무슨 일이 있었는지 적어 주세요", BlockReportText.reportDetailPlaceholder)
        assertEquals(180, BlockReportRules.counterThreshold)
    }
}
