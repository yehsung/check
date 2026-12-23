// 글 대조표: .claude/mobile-dev-1217/reply-1218/STRINGS-reply.md · 계약 CONTRACT-reply-server.md §1 · §2
// 〔판 16 다음 · 답장〕 라벨은 원글 쓴 사람 기준 · 미리보기 한 줄 · 사진/이모티콘/지난 글 · 서버 reply_to 읽기(1:1 은 글자 id · 그룹은 숫자 id).
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ChatReplyKind
import com.yehsung.aingcheck.core.wire.models.ChatReplyTo
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ChatReplyTextTest {
    // 없으면: 남의 글에 답한 줄이 '나에게 답장'으로 · 탈퇴한 사람이 '님에게 답장'으로 보인다.
    @Test
    fun labelFollowsTheOriginalAuthor() {
        assertEquals("나에게 답장", ChatReplyText.label(mine = true, name = "가나"))
        assertEquals("가나님에게 답장", ChatReplyText.label(mine = false, name = " 가나 "))
        assertEquals("탈퇴한 사용자에게 답장", ChatReplyText.label(mine = false, name = null))
        assertEquals("탈퇴한 사용자에게 답장", ChatReplyText.label(mine = false, name = "  "))
    }

    // 없으면: 여러 줄 원글이 띠를 몇 줄로 밀거나 · 사진 원글이 빈 줄로 · 사라진 원글이 옛 글로 보인다.
    @Test
    fun previewIsOneLineAndFallsBack() {
        val q = ChatReplyRules.quote("m1", "u", "가나", false, "첫 줄\n\n  둘째   줄", hasPhoto = false)
        assertEquals(ChatReplyKind.text, q.kind)
        assertEquals("첫 줄 둘째 줄", ChatReplyText.preview(q))
        val photo = ChatReplyRules.quote("m2", "u", "가나", false, "", hasPhoto = true)
        assertEquals("사진", ChatReplyText.preview(photo))
        val sticker = ChatReplyRules.quote("m3", "u", "가나", false, "[아잉:기쁨]", hasPhoto = false)
        assertEquals(ChatReplyKind.sticker, sticker.kind)
        assertEquals("지난 메시지예요", ChatReplyText.preview(q.copy(gone = true, preview = "옛 글")))
        assertEquals(80, ChatReplyRules.quote("m4", null, null, true, "가".repeat(200), false).preview?.length)
        assertEquals("가나님에게 답장, 첫 줄 둘째 줄", ChatReplyText.spoken(q))
    }

    // 없으면: 지운 글 자리표 · 가린 글 · 스위치 꺼진 날에 [답장]이 선다.
    @Test
    fun canReplyGuards() {
        assertTrue(ChatReplyRules.canReply(true, delivered = true, isPlaceholder = false))
        assertFalse(ChatReplyRules.canReply(false, delivered = true, isPlaceholder = false))
        assertFalse(ChatReplyRules.canReply(true, delivered = false, isPlaceholder = false))
        assertFalse(ChatReplyRules.canReply(true, delivered = true, isPlaceholder = true))
        assertFalse(ChatReplyRules.canReply(true, delivered = true, isPlaceholder = false, isHidden = true))
        assertTrue(ChatReplyRules.isUnavailable("reply_unavailable"))
        assertFalse(ChatReplyRules.isUnavailable("ok"))
    }

    // 없으면: 그룹 원글 id(숫자)를 못 읽어 답장이 보통 글로 보이거나 · 모르는 kind 에 줄 전체가 깨진다.
    @Test
    fun wireReadsStringAndNumericIDs() {
        val dm = SwiftJson.decode(
            ChatReplyTo.serializer(),
            """{"message_id":"abc","user_id":"u1","name":"가나","mine":false,"kind":"photo","preview":null,"gone":false}""",
        )
        assertEquals("abc", dm.messageID)
        assertEquals(ChatReplyKind.photo, dm.kind)
        val group = SwiftJson.decode(ChatReplyTo.serializer(), """{"message_id":42,"mine":true,"kind":"voice","gone":true}""")
        assertEquals("42", group.messageID)
        assertEquals(ChatReplyKind.unknown, group.kind)
        assertTrue(group.gone)
        assertNull(group.name)
    }
}
