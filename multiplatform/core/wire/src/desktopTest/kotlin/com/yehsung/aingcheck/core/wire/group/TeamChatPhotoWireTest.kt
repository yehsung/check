// 계약: server-contract.md §1-11(team-chat-photos — `<team_id>/<uid>/<uuid>.jpg`) (g1)
// 〔판 10 · WP-12〕 대화방 사진 경로 검사기: 세 마디 · 소문자 uuid 만, 두 마디(1:1 모양)는 거절.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.messages.MessagePhotoWire
import com.yehsung.aingcheck.core.wire.messages.TeamChatPhotoWire
import com.yehsung.aingcheck.core.wire.models.GroupChatPhoto
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TeamChatPhotoWireTest {
    private val team = "11111111-1111-4111-8111-111111111111"
    private val user = "22222222-2222-4222-8222-222222222222"
    private val file = "abcdef12-3456-4789-8abc-def012345678"

    // 없으면: 1:1 사진 모양(두 마디)이나 대문자 경로가 대화방 버킷 서명 요청으로 나가거나, 서버가 준 정상 경로를 못 그린다.
    @Test
    fun threeLowercaseSegmentsOnly() {
        assertTrue(TeamChatPhotoWire.isServerShaped("$team/$user/$file.jpg"))
        assertTrue(TeamChatPhotoWire.isServerShaped("$team/$user/$file.png"), "다른 기기가 올린 확장자(1:1 과 같은 목록)")
        val bad = listOf(
            "$user/$file.jpg", // 두 마디(1:1 모양)
            "$team/$user/x/$file.jpg", // 네 마디
            "AAAAAAAA-1111-4111-8111-111111111111/$user/$file.jpg", // 대문자 그룹 id
            "$team/$user/${file.uppercase()}.jpg",
            "$team/$user/$file.gif",
            "$team/$user/$file",
            "$team//$file.jpg",
            "$team/../$file.jpg",
            "team-1/$user/$file.jpg",
            "",
        )
        for (p in bad) assertFalse(TeamChatPhotoWire.isServerShaped(p), p)
        assertTrue(MessagePhotoWire.isServerShaped("$user/$file.jpg"), "1:1 검사기는 두 마디를 그대로 받는다(서로 섞이지 않음)")
        assertFalse(MessagePhotoWire.isServerShaped("$team/$user/$file.jpg"))
    }

    // 없으면: 대문자 id 로 올릴 경로를 만들어 정책에 막히거나, 남의 폴더 경로를 내 사진으로 친다.
    @Test
    fun uploadPathIsLowercaseAndOwned() {
        val path = TeamChatPhotoWire.uploadPath(team.uppercase(), user.uppercase(), file.uppercase())
        assertEquals("$team/$user/$file.jpg", path)
        assertTrue(TeamChatPhotoWire.belongsTo(path, team, user))
        assertFalse(TeamChatPhotoWire.belongsTo(path, team, "33333333-3333-4333-8333-333333333333"))
        assertEquals(5L * 1024 * 1024, TeamChatPhotoWire.maxUploadBytes)
        assertEquals("team-chat-photos", TeamChatPhotoWire.bucket)
    }

    // 없으면: 모양 틀린 사진 칸이 그대로 서명 요청으로 나가거나, 크기 0 · 거대 크기가 말풍선 셈을 깨뜨린다.
    @Test
    fun attachmentValidatesShapeAndSize() {
        assertEquals(MessagePhotoAttachment("$team/$user/$file.jpg", 640, 480), TeamChatPhotoWire.attachment(GroupChatPhoto("$team/$user/$file.jpg", 640, 480)))
        assertNull(TeamChatPhotoWire.attachment(GroupChatPhoto("t1/u1/f1.jpg", 640, 480)))
        assertNull(TeamChatPhotoWire.attachment(GroupChatPhoto("$team/$user/$file.jpg", 0, 480)))
        assertNull(TeamChatPhotoWire.attachment(GroupChatPhoto("$team/$user/$file.jpg", 640, null)))
        assertNull(TeamChatPhotoWire.attachment(null))
    }
}
