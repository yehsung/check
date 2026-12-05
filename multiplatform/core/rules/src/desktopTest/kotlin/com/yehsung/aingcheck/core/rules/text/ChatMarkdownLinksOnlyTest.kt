// 〔판 13 · 대표 #d_CJxxRfAyalfw "세 기기 새 판이 다 나온 날 한꺼번에 켜기" · 계약 MARKDOWN-SWITCH §2-4〕 코어 '링크만' 모드.
// 그룹 대화방 서버 스위치가 꺼졌을 때: 굵게(`**`) · 제목(`#`)은 글자 그대로, 링크(맨 주소 · `[글](주소)`)는 그대로 링크다. 1:1(기본 styles=true)은 그대로.
package com.yehsung.aingcheck.core.rules.text

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class ChatMarkdownLinksOnlyTest {
    private fun shown(pieces: List<ChatMarkdownPiece>): String = pieces.joinToString("") { it.text }

    // 없으면('링크만' 모드 없음): 꺼짐일 때 굵게 · 제목을 걷을 길이 없어 그룹 말풍선이 늘 서식으로 그려진다.
    @Test
    fun boldAndHeadingStayAsTextButLinksStillWork() {
        val body = "# 공지\n오늘 **회의** 자료는 https://docs.example/a 에 [시안](https://figma.example/x)"
        val off = ChatMarkdownPieces.pieces(body, styles = false)
        assertEquals("# 공지\n오늘 **회의** 자료는 https://docs.example/a 에 시안 (figma.example)", shown(off))
        assertTrue(off.none { it.isBold }, "꺼짐인데 굵게 조각이 있다")
        assertTrue(off.none { it.line is ChatMarkdownLineKind.heading }, "꺼짐인데 제목 줄이 있다")
        assertEquals(
            listOf("https://docs.example/a", "https://figma.example/x"),
            off.mapNotNull { it.link?.absoluteString }.distinct(),
            "꺼짐이어도 링크는 링크다",
        )

        val on = ChatMarkdownPieces.pieces(body)
        assertEquals("공지\n오늘 회의 자료는 https://docs.example/a 에 시안 (figma.example)", shown(on))
        assertTrue(on.any { it.isBold })
        assertTrue(on.any { it.line is ChatMarkdownLineKind.heading })
    }

    // 굵게 기호에 싸인 주소: 꺼짐이면 기호는 글자, 주소는 꼬리 '**' 없이 링크.
    @Test
    fun addressWrappedInStarsIsStillTheSameLink() {
        val off = ChatMarkdownPieces.pieces("**https://a.example/x**", styles = false)
        assertEquals("**https://a.example/x**", shown(off))
        assertEquals(listOf("https://a.example/x"), off.mapNotNull { it.link?.absoluteString })
        assertFalse(off.any { it.isBold })
    }

    @Test
    fun parseLinesKeepHashAsTextWhenStylesOff() {
        val lines = ChatMarkdown.parse("## 제목\n\n본문", styles = false)
        assertEquals(listOf(ChatMarkdownLineKind.paragraph, ChatMarkdownLineKind.blank, ChatMarkdownLineKind.paragraph), lines.map { it.kind })
        assertEquals("## 제목", lines[0].text)
        // 기본(1:1)은 그대로 제목.
        assertEquals(ChatMarkdownLineKind.heading(2), ChatMarkdown.parse("## 제목").first().kind)
    }
}
