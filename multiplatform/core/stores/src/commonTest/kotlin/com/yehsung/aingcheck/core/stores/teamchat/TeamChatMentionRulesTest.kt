// 계약: .claude/chat-asks-1206/server/MENTION-contract.md §1 · §2 · §5 · 대표 결재 #d_KTgASmLvh9MM
// 〔판 13 · 멘션〕 순수 규칙: '@검색어' 찾기 · 고르기 목록 거르기 · 이름 넣기 · 보낼 id · 10명 상한 · 서버 자리 → 그린 글 자리.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.ChatMarkdownPieces
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupChatMention
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TeamChatMentionRulesTest {
    private fun member(id: String, name: String?) = GroupBoardMember(userId = id, displayName = name, avatarUrl = null, character = "fox")

    private val roster = listOf(
        member(ME, "나"),
        member(KING, "킹예성"),
        member(KING2, "킹예성2"),
        member(MINT, "민트"),
        member(NONAME, null),
        member(SPACE, "민 지"),
        member(BLOCKED, "차단된사람"),
    )

    // 없으면: '@' 를 쳐도 목록이 안 뜨거나 · 메일 주소 · 줄 넘김 · 긴 글에서 엉뚱하게 뜬다.
    @Test
    fun activeQueryFindsTheAtBeforeTheCursor() {
        assertEquals(TeamChatMentionQuery(0, 1, ""), TeamChatMentionRules.activeQuery("@", 1))
        assertEquals(TeamChatMentionQuery(3, 6, "킹예"), TeamChatMentionRules.activeQuery("회의 @킹예", 6))
        assertEquals(TeamChatMentionQuery(0, 3, "민 "), TeamChatMentionRules.activeQuery("@민 ", 3), "띄어쓰기가 든 별명도 이어 찾는다")
        assertNull(TeamChatMentionRules.activeQuery("me@mail.com", 6), "글자 바로 뒤 '@'(메일 꼴)는 부르기가 아니다")
        assertNull(TeamChatMentionRules.activeQuery("@킹\n안녕", 5), "줄을 넘으면 끝")
        assertNull(TeamChatMentionRules.activeQuery("안녕", 2))
        assertNull(TeamChatMentionRules.activeQuery("@" + "가".repeat(TeamChatMentionRules.maxQueryLength + 1), TeamChatMentionRules.maxQueryLength + 2))
        assertEquals("가".repeat(TeamChatMentionRules.maxQueryLength), TeamChatMentionRules.activeQuery("@" + "가".repeat(24), 25)?.text)
        assertEquals(TeamChatMentionQuery(8, 9, ""), TeamChatMentionRules.activeQuery("@킹예성 안녕 @", 9), "커서에 가까운 '@' 가 이긴다")
        assertNull(TeamChatMentionRules.activeQuery("@킹", 9), "커서가 글 밖이면 없다")
    }

    // 없으면: 목록에 내가 · 차단한 사람 · 별명 없는 사람이 뜨거나, 이름 앞부분이 맞는 사람이 뒤로 밀린다.
    @Test
    fun candidatesDropMeBlockedAndNamelessAndPutPrefixFirst() {
        val all = TeamChatMentionRules.candidates(roster, ME.uppercase(), setOf(BLOCKED), "")
        assertEquals(listOf("킹예성", "킹예성2", "민트", "민 지"), all.map { it.name }, "빈 검색어 = 모두(명단 차례)")
        assertEquals(listOf("킹예성", "킹예성2"), TeamChatMentionRules.candidates(roster, ME, setOf(BLOCKED), "킹").map { it.name })
        assertEquals(listOf("민트", "민 지"), TeamChatMentionRules.candidates(roster, ME, emptySet(), "민").map { it.name })
        assertEquals(listOf("킹예성2"), TeamChatMentionRules.candidates(roster, ME, emptySet(), "2").map { it.name })
        // 앞이 맞는 사람이 먼저(명단에서는 '민트'가 뒤에 있어도).
        val ordered = listOf(member(KING, "가민"), member(MINT, "민트"))
        assertEquals(listOf("민트", "가민"), TeamChatMentionRules.candidates(ordered, ME, emptySet(), "민").map { it.name })
        assertEquals(emptyList(), TeamChatMentionRules.candidates(roster, ME, emptySet(), "없는이름"))
        assertEquals(KING, all.first().userID, "id 는 소문자")
        // 같은 사람이 명단에 두 번 와도 한 줄.
        assertEquals(1, TeamChatMentionRules.candidates(listOf(member(KING, "킹예성"), member(KING.uppercase(), "킹예성")), ME, emptySet(), "").size)
    }

    // 없으면: 고른 이름이 '@검색어' 를 다 바꾸지 못하거나 · 띄어쓰기가 두 번 들어가거나 · 커서가 엉뚱한 자리로 간다.
    @Test
    fun insertReplacesTheQueryAndPlacesTheCursorAfterTheSpace() {
        val q = TeamChatMentionRules.activeQuery("회의 @킹", 5)!!
        assertEquals("회의 @킹예성 " to 8, TeamChatMentionRules.insert("회의 @킹", q, "킹예성"))
        val mid = TeamChatMentionRules.activeQuery("@킹 안녕", 2)!!
        assertEquals("@킹예성 안녕" to 5, TeamChatMentionRules.insert("@킹 안녕", mid, "킹예성"), "뒤가 이미 띄어쓰기면 한 칸만")
        val tail = TeamChatMentionRules.activeQuery("@킹안녕", 2)!!
        assertEquals("@킹예성 안녕" to 5, TeamChatMentionRules.insert("@킹안녕", tail, "킹예성"))
    }

    // 없으면: 고른 뒤 글자를 지운 사람까지 불리거나 · 손으로 친 '@이름'이 불리거나 · 같은 사람이 두 번 · 11명이 나간다(서버 too_many_mentions).
    @Test
    fun mentionsToSendKeepOnlyPickedNamesStillInTheBody() {
        val picked = listOf(TeamChatPickedMention(KING, "킹예성"), TeamChatPickedMention(MINT, "민트"), TeamChatPickedMention(KING, "킹예성"))
        assertEquals(listOf(KING, MINT), TeamChatMentionRules.mentionsToSend("@킹예성 @민트 회의", picked))
        assertEquals(listOf(MINT), TeamChatMentionRules.mentionsToSend("@민트 회의", picked), "지운 이름은 빠진다")
        assertEquals(emptyList(), TeamChatMentionRules.mentionsToSend("@민 지 회의", picked), "손으로 친 이름은 싣지 않는다")
        val many = (0 until 12).map { TeamChatPickedMention("u-$it", "사람$it") }
        val body = many.joinToString(" ") { "@" + it.name }
        assertEquals(TeamChatMentionRules.maxMentions, TeamChatMentionRules.mentionsToSend(body, many).size)
        assertEquals(listOf(KING), TeamChatMentionRules.mentionsToSend("@킹예성", listOf(TeamChatPickedMention(KING.uppercase(), "킹예성"))), "소문자로")
    }

    // 없으면: 10명을 넘게 고를 수 있거나(서버가 글 전체를 거절) · 이미 부른 사람을 다시 고르는 것까지 막힌다.
    @Test
    fun canPickStopsAtTenNewPeopleButAllowsAlreadyPresentOnes() {
        val ten = (0 until 10).map { TeamChatPickedMention("u-$it", "사람$it") }
        val body = ten.joinToString(" ") { "@" + it.name }
        assertFalse(TeamChatMentionRules.canPick(body, ten, "u-new"))
        assertTrue(TeamChatMentionRules.canPick(body, ten, "u-3"), "이미 남은 사람은 수가 늘지 않는다")
        assertTrue(TeamChatMentionRules.canPick(body.substringAfter(" "), ten, "u-new"), "한 명 지우면 다시 된다")
    }

    // 없으면: 서버 자리가 본문 밖 · '@' 아닌 자리 · 겹친 자리면 엉뚱한 글자가 칠해지거나 앱이 죽는다.
    @Test
    fun validRangesDropOutOfBoundsNonAtAndOverlapping() {
        val body = "@킹예성 회의 @민트"
        val ranges = listOf(
            GroupChatMention(MINT, 8, 3),
            GroupChatMention(KING, 0, 4),
            GroupChatMention("x", 1, 3), // '@' 아님 · 앞과 겹침
            GroupChatMention("y", 9, 5), // 본문 밖
            GroupChatMention("z", 0, 0), // 길이 0
            GroupChatMention("w", -1, 2),
        )
        assertEquals(listOf(KING, MINT), TeamChatMentionRules.validRanges(body, ranges).map { it.userId }, "start 차례")
        // '@' 아닌 자리 — 다른 자리와 겹치지 않아도 버린다(위 "x" 는 겹침으로도 빠져 '@' 판정만은 재지 못한다).
        assertEquals("회의", body.substring(5, 7))
        assertEquals(listOf(KING, MINT), TeamChatMentionRules.validRanges(body, listOf(GroupChatMention(KING, 0, 4), GroupChatMention("v", 5, 2), GroupChatMention(MINT, 8, 3))).map { it.userId })
    }

    // 없으면: 굵게 · 링크 · 이모티콘 글자를 그리며 글자 자리가 밀려 엉뚱한 글자가 칠해진다(계약 §2 '앱이 본문을 바꿔 그리면 자리를 옮긴다').
    @Test
    fun drawnRangesFollowMarkdownAndStickerFallback() {
        fun drawn(body: String, styles: Boolean = true) = ChatMarkdownPieces.drawn(ChatMarkdownPieces.pieces(AingStickerText.preview(body), styles))

        // 그린 글이 본문과 같으면 자리 그대로(이모지 = UTF-16 둘).
        val plain = "😀 @킹예성 안녕"
        assertEquals(listOf(TeamChatMention(KING, 3, 7)), TeamChatMentionRules.drawnRanges(plain, drawn(plain), listOf(GroupChatMention(KING, 3, 4))))
        assertEquals("@킹예성", plain.substring(3, 7))

        // 굵게 기호가 빠지면 앞으로 당겨진다.
        val bold = "**공지** @킹예성 @민트"
        val d = drawn(bold)
        assertEquals("공지 @킹예성 @민트", d)
        val got = TeamChatMentionRules.drawnRanges(bold, d, listOf(GroupChatMention(KING, 7, 4), GroupChatMention(MINT, 12, 3)))
        assertEquals(listOf("@킹예성", "@민트"), got.map { d.substring(it.start, it.end) })

        // 같은 이름이 두 번 — 몇 번째인지 그대로 따라간다.
        val twice = "**a** @민트 그리고 @민트"
        val dt = drawn(twice)
        val second = TeamChatMentionRules.drawnRanges(twice, dt, listOf(GroupChatMention(MINT, twice.lastIndexOf("@민트"), 3)))
        assertEquals(listOf(dt.lastIndexOf("@민트")), second.map { it.start })

        // 이름이 그린 글에서 사라졌으면(링크 주소 속) 칠하지 않는다.
        val link = "[보기](https://a.example/@mint) @mint"
        val dl = drawn(link)
        assertEquals(1, Regex("@mint").findAll(dl).count(), "주소는 그리지 않는다: $dl")
        val inURL = link.indexOf("@mint")
        assertEquals(emptyList(), TeamChatMentionRules.drawnRanges(link, dl, listOf(GroupChatMention(MINT, inURL, 5))), "본문 · 그린 글의 수가 다르면 버린다")

        // 서식 스위치가 꺼진 방(링크만 모드)은 기호가 글자로 남는다 — 자리 그대로.
        val off = drawn(bold, styles = false)
        assertEquals(bold, off)
        assertEquals(listOf(TeamChatMention(KING, 7, 11)), TeamChatMentionRules.drawnRanges(bold, off, listOf(GroupChatMention(KING, 7, 4))))
    }

    private companion object {
        const val ME = "00000000-0000-4000-8000-000000000001"
        const val KING = "aaaaaaaa-0000-4000-8000-000000000002"
        const val KING2 = "aaaaaaaa-0000-4000-8000-000000000003"
        const val MINT = "bbbbbbbb-0000-4000-8000-000000000004"
        const val NONAME = "cccccccc-0000-4000-8000-000000000005"
        const val SPACE = "dddddddd-0000-4000-8000-000000000006"
        const val BLOCKED = "eeeeeeee-0000-4000-8000-000000000007"
    }
}
