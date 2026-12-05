// 12-06 얼굴 규칙(#d_ZyQZSTg31DEm · 인계 .claude/face-rule-1206/handoff-android.md 같이-2): 메시지 탭 '지금 근무 중 · 바로 말 걸기' 띠는 그룹 현황 줄이 실은
// 착용 캐릭터를 얼굴 힌트로 옮긴다 — 사진 없는 그룹원이 캐릭터 표가 오기 전에 이니셜로 보이지 않게. 다른 그룹 줄은 값이 없어 null.
package com.yehsung.aingcheck.core.stores.messages

import kotlin.test.Test
import kotlin.test.assertEquals

class WorkingFaceHintTest {
    @Test
    fun theWorkingStripCarriesTheRowsCharacter() {
        val board = MessagesPresenceRules.board(
            nowWorking = listOf(
                MessagesPresenceRules.Working("u-mint", "민트", null, null, isStale = false, character = "fox"),
                MessagesPresenceRules.Working("u-lime", "라임", null, null, isStale = true),
            ),
            teamMemberIDs = setOf("u-mint", "u-lime"),
            nowDirectory = null,
            messagesDirectory = null,
            me = "u-me",
            collation = NaturalKoNameCollation,
        )
        assertEquals(listOf("u-mint" to "fox", "u-lime" to null), board.working.map { it.id to it.character })
    }
}
