// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-6 · 아이폰 인계 .claude/phone-1024/HANDOFF-A46-ios-1206.md §2(세 기기 같은 글자)
// 〔판 13 · A46〕 가리기 답 갈래 · 글자 — 아이폰 1.0.24 표 그대로.
package com.yehsung.aingcheck.core.rules.text

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class TeamChatHideRulesTest {
    // 없으면: 세 기기 가운데 안드로이드만 다른 글로 말하거나 · 거절 까닭이 서로 바뀌어 나온다.
    @Test
    fun answersBecomeTheIphoneSentences() {
        fun line(status: String?, hide: Boolean, missing: Boolean = false) = TeamChatHideRules.effect(status, hide, missing)
        assertEquals("글을 가렸어요", line("ok", true).notice)
        assertEquals("글을 다시 보이게 했어요", line("ok", false).notice)
        assertFalse(line("ok", true).isError)
        assertEquals("이 글은 가릴 수 없어요", line("forbidden", true).notice)
        assertEquals("이 글은 다시 보이게 할 수 없어요", line("forbidden", false).notice)
        assertEquals("운영자가 확인한 글이라 가릴 수 없어요", line("admin_decided", true).notice)
        assertEquals("운영자가 가린 글이라 다시 보이게 할 수 없어요", line("admin_hidden", false).notice)
        assertEquals("찾을 수 없는 글이에요", line("not_found", true).notice)
        assertEquals("이용이 정지된 계정이라 할 수 없어요", line("suspended", false).notice)
        assertEquals("가리지 못했어요 · 잠시 뒤 다시 해 주세요", line("invalid", true).notice)
        assertEquals("다시 보이게 하지 못했어요 · 잠시 뒤 다시 해 주세요", line(null, false).notice)
        for (closing in listOf(line("not_enabled", true), line(null, true, missing = true))) {
            assertEquals("지금은 글을 가릴 수 없어요", closing.notice)
            assertTrue(closing.closesDoor)
        }
        assertFalse(line("forbidden", true).closesDoor)
        assertTrue(line("admin_hidden", false).becomesAdminHidden, "다시 보이기가 admin_hidden 이면 운영자 자리표로")
        assertFalse(line("admin_hidden", true).becomesAdminHidden)
        assertFalse(line("forbidden", false).becomesAdminHidden)
    }

    // 없으면: 운영자가 가린 글(admin · 칸 없음 · 모르는 값)에도 '그룹장이 가린 글이에요'와 [다시 보이기]가 선다.
    @Test
    fun onlyLeaderKindIsTheLeaderPlaceholder() {
        assertTrue(TeamChatHideRules.isLeaderHidden(true, "leader"))
        assertFalse(TeamChatHideRules.isLeaderHidden(true, "admin"))
        assertFalse(TeamChatHideRules.isLeaderHidden(true, null))
        assertFalse(TeamChatHideRules.isLeaderHidden(true, "moderator"))
        assertFalse(TeamChatHideRules.isLeaderHidden(false, "leader"), "안 가린 글")
        assertEquals("그룹장이 가린 글이에요", TeamChatHideText.leaderHiddenBody)
        assertEquals("이 글을 가릴까요?", TeamChatHideText.hideConfirmTitle)
        assertEquals("그룹원 모두에게 ‘그룹장이 가린 글이에요’로 보여요. 그룹장 · 부그룹장은 다시 보이게 할 수 있어요.", TeamChatHideText.hideConfirmBody)
        assertEquals("이 글을 다시 보이게 할까요?", TeamChatHideText.unhideConfirmTitle)
        assertEquals("그룹원 모두에게 원래 글이 다시 보여요.", TeamChatHideText.unhideConfirmBody)
    }
}
