// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §1 · §2-2 · §3-1 · 대표 결정 #d_3wiDGkXmO7pY
// 〔판 13 · 반응〕 키 표 · 칩 거르기 · 누르기 규칙(p_on · 바로 칠할 값) · 상태값 → 문구.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.models.ChatReaction
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ChatReactionRulesTest {
    // 없으면: 하트가 몇몇 글꼴에서 검은 글자로 보이거나(FE0F 빠짐) · 칩 · 고르개 차례가 세 기기에서 다르다 · 키 글자가 서버와 어긋난다.
    @Test
    fun tableIsTheSixDecidedEmojisInOrder() {
        assertEquals(listOf("thumbs_up", "heart", "laugh", "wow", "sad", "check"), ChatReactionKind.entries.map { it.key })
        assertEquals(listOf("좋아요", "하트", "웃음", "놀람", "슬픔", "확인"), ChatReactionKind.entries.map { it.label })
        val points = ChatReactionKind.entries.map { k -> codePoints(k.emoji).joinToString(" ") { "U+" + it.toString(16).uppercase() } }
        assertEquals(listOf("U+1F44D", "U+2764 U+FE0F", "U+1F602", "U+1F62E", "U+1F622", "U+2705"), points)
        assertNull(ChatReactionKind.of("fire"))
        assertNull(ChatReactionKind.of(null))
    }

    private fun codePoints(s: String): List<Int> {
        val out = mutableListOf<Int>()
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (c.isHighSurrogate() && i + 1 < s.length) {
                out += ((c.code - 0xD800) shl 10) + (s[i + 1].code - 0xDC00) + 0x10000
                i += 2
            } else {
                out += c.code
                i += 1
            }
        }
        return out
    }

    // 없으면: 나중에 더한 키(옛 앱이 모르는 키)가 빈 칩으로 서거나 · 0 이 칩으로 남는다 · 같은 키가 둘 그려진다.
    @Test
    fun chipsDropUnknownZeroAndDuplicateKeys() {
        val chips = ChatReactionRules.chips(
            listOf(
                ChatReaction("thumbs_up", 2, true), ChatReaction("fire", 3), ChatReaction("heart", 0),
                ChatReaction("sad", 1), ChatReaction("sad", 9),
            ),
        )
        assertEquals(listOf(Triple(ChatReactionKind.ThumbsUp, 2L, true), Triple(ChatReactionKind.Sad, 1L, false)), chips.map { Triple(it.kind, it.count, it.mine) })
    }

    // 없으면: 내 칩을 다시 눌러도 달기로 가거나 · 다른 칩을 누르면 앞 반응이 남아 둘이 내 것으로 보인다 · 새 칩이 엉뚱한 자리에 선다.
    @Test
    fun tapFollowsTheContract() {
        // 내 반응 없음 → 그 키 달기(새 칩은 표 차례 자리에).
        val add = ChatReactionRules.tap(listOf(ChatReaction("sad", 1)), "heart")
        assertTrue(add.on)
        assertEquals(listOf(ChatReaction("heart", 1, true), ChatReaction("sad", 1)), add.optimistic)
        // 내 칩 다시 누름 → 떼기(0 이면 칩이 사라진다).
        val off = ChatReactionRules.tap(listOf(ChatReaction("heart", 1, true), ChatReaction("sad", 1)), "heart")
        assertFalse(off.on)
        assertEquals("heart", off.key)
        assertEquals(listOf(ChatReaction("sad", 1)), off.optimistic)
        val offKeep = ChatReactionRules.tap(listOf(ChatReaction("heart", 3, true)), "heart")
        assertEquals(listOf(ChatReaction("heart", 2, false)), offKeep.optimistic)
        // 다른 키 → 그 키로 달기(앞 내 반응은 1 빠진다 — 서버가 바꾼다).
        val switch = ChatReactionRules.tap(listOf(ChatReaction("thumbs_up", 1, true), ChatReaction("check", 2)), "check")
        assertTrue(switch.on)
        assertEquals(listOf(ChatReaction("check", 3, true)), switch.optimistic)
        assertEquals("check", ChatReactionRules.mineKey(switch.optimistic))
        assertNull(ChatReactionRules.mineKey(listOf(ChatReaction("check", 0, true))))
    }

    // 없으면: 되돌린 서버(404) · 스위치 끈 날에 누를 때마다 실패 문구만 뜨거나 · 그룹을 나갔는데 방이 열린 채다 · 모르는 낱말이 빈 줄이 된다.
    @Test
    fun statusesBecomeSentences() {
        assertNull(ChatReactionRules.effect("ok", on = true).notice)
        assertEquals(ChatReactionEffect(ChatReactionText.closed, closesDoor = true), ChatReactionRules.effect(null, on = true, serverMissing = true))
        assertEquals(ChatReactionEffect(ChatReactionText.closed, closesDoor = true), ChatReactionRules.effect("not_enabled", on = false))
        assertEquals(ChatReactionEffect(TeamChatText.closedNotMember, closesRoom = true), ChatReactionRules.effect("not_member", on = true))
        assertEquals(MessageNoticeText.suspended, ChatReactionRules.effect("suspended", on = true).notice)
        assertEquals(MessageNoticeText.blackout, ChatReactionRules.effect("blackout", on = true).notice)
        assertEquals(ChatReactionText.notFound, ChatReactionRules.effect("not_found", on = true).notice)
        assertEquals(ChatReactionText.flood, ChatReactionRules.effect("flood", on = true).notice)
        assertEquals(ChatReactionText.failedOn, ChatReactionRules.effect("invalid_key", on = true).notice)
        assertEquals(ChatReactionText.failedOff, ChatReactionRules.effect(null, on = false).notice)
    }

    // 없으면: TalkBack 이 칩을 '❤️ 3' 처럼 그림 이름으로 읽거나 · 내가 누른 칩인지 모른다.
    @Test
    fun accessibilityWords() {
        assertEquals("하트 3명, 나도 누름", ChatReactionText.chipAccessibility(ChatReactionChip(ChatReactionKind.Heart, 3, true)))
        assertEquals("좋아요 1명", ChatReactionText.chipAccessibility(ChatReactionChip(ChatReactionKind.ThumbsUp, 1, false)))
        assertEquals("웃음, 내 반응", ChatReactionText.pickerAccessibility(ChatReactionKind.Laugh, true))
        assertEquals("❤️ 하트 3명", ChatReactionText.peopleHeader(ChatReactionKind.Heart, 3))
        assertEquals(
            "반응 하트 3명, 나도 누름, 확인 1명",
            ChatReactionText.rowAccessibilityTail(listOf(ChatReactionChip(ChatReactionKind.Heart, 3, true), ChatReactionChip(ChatReactionKind.Check, 1, false))),
        )
        assertNull(ChatReactionText.rowAccessibilityTail(emptyList()))
    }
}
