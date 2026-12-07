// 계약: server-contract.md §3-6 · §1-11 · §13-6 I · §13-7 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-5 · §8
//   픽스처: checkcore 초안 ContractDecodeTests.swift(chat — bigint id · 정수/글자 커서 · 사진 경로) · 계약 §3-6 칸 — 전부 합성.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.GroupChatLastMessage
import com.yehsung.aingcheck.core.wire.models.GroupChatMention
import com.yehsung.aingcheck.core.wire.models.GroupChatPage
import com.yehsung.aingcheck.core.wire.models.GroupChatPhoto
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoPath
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoRefusal
import com.yehsung.aingcheck.core.wire.models.GroupChatPhotoText
import com.yehsung.aingcheck.core.wire.models.GroupChatSendResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatUnreadList
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.TeamChatMarkReadRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatPageRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatSendPhotoRequest
import com.yehsung.aingcheck.core.wire.models.TeamChatSendRequest
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GroupChatModelsDecodeTest {
    // 없으면: 글 id 가 2^53 을 넘는 bigint 에서 반올림되거나(Double 경유), 탈퇴한 사람 글(from null)이 사라진다. 커서 12 → 다음 p_before 12.
    @Test
    fun chatPageSwiftDraftFixture() {
        val page = decodeWire(
            GroupChatPage.serializer(),
            """{"status":"ok","items":[{"message_id":9007199254740991,"from":null,"from_deleted":true,"body":"안녕","photo":null,"created_at":"2026-12-01T00:00:00Z","hidden":false}],"next":12}""",
        )
        val m = page.items!!.single()
        assertEquals(9_007_199_254_740_991L, m.messageId)
        assertNull(m.from)
        assertEquals(true, m.fromDeleted)
        assertEquals("안녕", m.body)
        assertNull(m.photo)
        assertEquals(false, m.hidden)
        assertEquals(JsonPrimitive(12), page.next)
        assertEquals(12L, page.nextBefore)
    }

    // 없으면: 그룹 밖 보낸 사람(사진·상태 null) · 사진 글 · 가린 글 · 글자로 온 id 중 하나가 쪽 전체를 깨뜨린다. id 없는 줄만 버린다.
    @Test
    fun chatRowsAreLossy() {
        val page = decodeWire(
            GroupChatPage.serializer(),
            """{"status":"ok","items":[
              {"message_id":9223372036854775807,"from":{"user_id":"u1","display_name":"가","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":"operator"},
               "from_deleted":false,"body":null,"photo":{"path":"t1/u1/f1.jpg","width":640,"height":480},"created_at":"2026-12-01T00:00:00.123456+00:00","created_epoch_ms":1796083200123,"hidden":false},
              {"message_id":"123","body":"글자 id","hidden":true},
              {"body":"id 없음"},
              {"message_id":1.5,"body":"정수 아님"}],"next":"opaque"}""",
        )
        val items = assertNotNull(page.items)
        assertEquals(listOf(Long.MAX_VALUE, 123L), items.map { it.id })
        val photo = items[0]
        assertEquals(PersonCard(userId = "u1", displayName = "가", character = "fox", badge = "operator"), photo.from)
        assertEquals(GroupChatPhoto("t1/u1/f1.jpg", 640, 480), photo.photo)
        assertEquals(1_796_083_200_123L, photo.createdEpochMs)
        assertEquals(true, items[1].hidden)
        assertEquals(JsonPrimitive("opaque"), page.next)
        assertNull(page.nextBefore, "글자 커서가 정수가 아니면 p_before 로 못 쓴다")
        assertEquals(34L, decodeWire(GroupChatPage.serializer(), """{"status":"ok","items":[],"next":"34"}""").nextBefore)
        assertNull(decodeWire(GroupChatPage.serializer(), """{"status":"ok","items":[],"next":null}""").next)
    }

    // 없으면: 보내기 응답의 bigint id · 모르는 상태값(접기) · 안 읽은 수 줄 이름이 어긋난다.
    @Test
    fun sendResponseAndUnread() {
        assertEquals(
            GroupChatSendResponse("ok", 42L, "2026-12-01T00:00:00Z", null),
            decodeWire(GroupChatSendResponse.serializer(), """{"status":"ok","message_id":42,"created_at":"2026-12-01T00:00:00Z"}"""),
        )
        val flood = decodeWire(GroupChatSendResponse.serializer(), """{"status":"flood"}""")
        assertEquals(RPCStatus.flood, RPCStatus.recognized(flood.status, RPCStatusWords.teamChatSend))
        val unknown = decodeWire(GroupChatSendResponse.serializer(), """{"status":"slow_down"}""")
        assertNull(RPCStatus.recognized(unknown.status, RPCStatusWords.teamChatSend))
        val unread = decodeWire(GroupChatUnreadList.serializer(), """{"status":"ok","items":[{"team_id":"t1","unread":4},{"unread":2},{"team_id":"t2","unread":"many"}]}""")
        assertEquals(listOf("t1" to 4L, "t2" to null), unread.items?.map { it.teamId to it.unread })
    }

    // 없으면: §13-7(11-26 더함) team_chat_unread 줄의 `last`(마지막 글 미리보기)가 버려져 메시지 탭 대화방 줄이 빈다. 탈퇴한 사람 글은
    // 서버 글자("탈퇴한 사용자") 그대로, last null · id 없는 last 는 그 칸만 null, 줄은 남는다.
    @Test
    fun unreadRowsCarryLastMessage() {
        val unread = decodeWire(
            GroupChatUnreadList.serializer(),
            """{"status":"ok","items":[
              {"team_id":"t1","unread":2,"last":{"message_id":9007199254740993,"from_display_name":"가","preview":"사진","created_at":"2026-12-01T00:00:00.123456+00:00"}},
              {"team_id":"t2","unread":0,"last":null},
              {"team_id":"t3","unread":1,"last":{"message_id":"77","from_display_name":"탈퇴한 사용자","preview":"안녕"}},
              {"team_id":"t4","unread":1,"last":{"preview":"id 없음"}}]}""",
        )
        val items = assertNotNull(unread.items)
        assertEquals(listOf("t1", "t2", "t3", "t4"), items.map { it.teamId })
        assertEquals(GroupChatLastMessage(9_007_199_254_740_993L, "가", "사진", "2026-12-01T00:00:00.123456+00:00"), items[0].last)
        assertNull(items[1].last)
        assertEquals(GroupChatLastMessage(77L, "탈퇴한 사용자", "안녕"), items[2].last)
        assertNull(items[3].last)
        assertNull(decodeWire(GroupChatUnreadList.serializer(), """{"status":"ok","items":[{"team_id":"t1","unread":3}]}""").items?.single()?.last, "옛 모양(last 없음)")
    }

    // 없으면: G10(계약 §13-7 11-26) 덧칸이 버려지거나, 11-27 전 서버(키 없음) · 꼴이 틀린 값이 줄 · 응답 전체를 깨뜨린다.
    @Test
    fun g10ChatFieldsAreLenient() {
        val limited = decodeWire(GroupChatSendResponse.serializer(), """{"status":"invalid_photo","reason":"rate_limited","retry_after_seconds":1800}""")
        assertEquals("invalid_photo", limited.status)
        assertEquals("rate_limited", limited.reason)
        assertEquals(1800L, limited.retryAfterSeconds)
        assertEquals(GroupChatPhotoRefusal.RateLimited(1800L), limited.photoRefusal)
        val used = decodeWire(GroupChatSendResponse.serializer(), """{"status":"invalid_photo","reason":"used"}""")
        assertEquals("used", used.reason)
        assertNull(used.retryAfterSeconds)
        assertEquals(GroupChatPhotoRefusal.Used, used.photoRefusal)
        val old = decodeWire(GroupChatSendResponse.serializer(), """{"status":"invalid_photo"}""")
        assertNull(old.reason, "11-27 전 서버")
        assertNull(old.photoRefusal, "사유 없음 = 갈래 없음(옛 서버)")
        val bent = decodeWire(GroupChatSendResponse.serializer(), """{"status":"invalid_photo","reason":7,"retry_after_seconds":"soon"}""")
        assertEquals("invalid_photo", bent.status, "꼴이 틀린 덧칸은 그 칸만 null")
        assertNull(bent.reason)
        assertNull(bent.retryAfterSeconds)

        val unread = decodeWire(
            GroupChatUnreadList.serializer(),
            """{"status":"ok","quiet_hours":true,"items":[
              {"team_id":"t1","unread":2,"muted":true,"last":{"message_id":9,"from_display_name":"나","preview":"안녕","from_user_id":"aa000000-0000-4000-8000-0000000000a1","mine":true}},
              {"team_id":"t2","unread":1,"muted":"yes","last":{"message_id":10,"from_display_name":"탈퇴한 사용자","preview":"글","from_user_id":null,"mine":false}},
              {"team_id":"t3","unread":0}]}""",
        )
        assertEquals(true, unread.quietHours)
        val items = assertNotNull(unread.items)
        assertEquals(listOf(true, null, null), items.map { it.muted }, "꼴이 틀린 muted 는 그 칸만 null")
        assertEquals("aa000000-0000-4000-8000-0000000000a1", items[0].last?.fromUserId)
        assertEquals(true, items[0].last?.mine)
        assertNull(items[1].last?.fromUserId, "탈퇴한 사람 글")
        assertEquals(false, items[1].last?.mine)
        val before = decodeWire(GroupChatUnreadList.serializer(), """{"status":"ok","items":[{"team_id":"t1","unread":3,"last":{"message_id":1,"preview":"a"}}]}""")
        assertNull(before.quietHours, "11-27 전 서버")
        assertNull(before.items?.single()?.muted)
        assertNull(before.items?.single()?.last?.mine)
    }

    // 없으면: 사진 글 본문의 `p_body` 가 Swift(checkcore §8 — 값이 있을 때만)와 다른 바이트로 나간다 · 글이 있을 때 키가 빠진다(§13-7 서명은 p_body 기본값 null).
    @Test
    fun requestBodies() {
        assertEquals(
            """{"p_client_message_id":"c1","p_height":480,"p_photo_path":"t1/u1/f1.jpg","p_team_id":"t1","p_width":640}""",
            sortedBody(TeamChatSendPhotoRequest.serializer(), TeamChatSendPhotoRequest("t1", "t1/u1/f1.jpg", 640, 480, null, "c1")),
        )
        assertEquals(
            """{"p_body":"설명","p_client_message_id":"c1","p_height":480,"p_photo_path":"t1/u1/f1.jpg","p_team_id":"t1","p_width":640}""",
            sortedBody(TeamChatSendPhotoRequest.serializer(), TeamChatSendPhotoRequest("t1", "t1/u1/f1.jpg", 640, 480, "설명", "c1")),
        )
        assertEquals("""{"p_body":"안녕","p_client_message_id":"c1","p_team_id":"t1"}""", sortedBody(TeamChatSendRequest.serializer(), TeamChatSendRequest("t1", "안녕", "c1")))
        // 〔판 13 · 멘션〕 부른 사람이 있을 때만 p_mentions(없으면 키째 빠져 예전 바이트 — 옛 서버도 같은 함수).
        assertEquals(
            """{"p_body":"@가 안녕","p_client_message_id":"c1","p_mentions":["u1","u2"],"p_team_id":"t1"}""",
            sortedBody(TeamChatSendRequest.serializer(), TeamChatSendRequest("t1", "@가 안녕", "c1", listOf("u1", "u2"))),
        )
        assertEquals("""{"p_team_id":"t1"}""", sortedBody(TeamChatPageRequest.serializer(), TeamChatPageRequest("t1")))
        assertEquals("""{"p_before":120,"p_limit":30,"p_team_id":"t1"}""", sortedBody(TeamChatPageRequest.serializer(), TeamChatPageRequest("t1", 120, 30)))
        assertEquals("""{"p_team_id":"t1","p_up_to":9007199254740993}""", sortedBody(TeamChatMarkReadRequest.serializer(), TeamChatMarkReadRequest("t1", 9_007_199_254_740_993L)))
    }

    // 없으면(판 13 · 멘션 — MENTION-contract §2 · §3): 부른 자리 · 나를 부른 글 · 안 읽은 멘션 수가 버려져 강조 · 노란 테두리 · '@' 표시가 안 서거나,
    //   꼴이 틀린 원소 하나 · 옛 서버(칸 없음) · too_many_mentions 가 쪽 · 응답 전체를 깨뜨린다.
    @Test
    fun mentionFieldsAreReadLeniently() {
        val page = decodeWire(
            GroupChatPage.serializer(),
            """{"status":"ok","items":[
              {"message_id":1,"body":"@킹예성 회의 3시 @민 지","mentions":[{"user_id":"u1","start":0,"length":4},{"user_id":"u2","start":12,"length":4},
                {"user_id":"u3","start":"x","length":2},{"start":1,"length":2},{"user_id":"u4","start":3}],"mentions_me":true},
              {"message_id":2,"body":"옛 서버"},
              {"message_id":3,"body":"가림","hidden":true,"mentions":[],"mentions_me":false},
              {"message_id":4,"body":"꼴이 틀림","mentions":"oops","mentions_me":"yes"}],"next":null}""",
        )
        val items = assertNotNull(page.items)
        assertEquals(listOf(1L, 2L, 3L, 4L), items.map { it.messageId }, "멘션 칸이 깨져도 줄은 남는다")
        assertEquals(listOf(GroupChatMention("u1", 0, 4), GroupChatMention("u2", 12, 4)), items[0].mentions, "꼴이 틀린 원소만 버린다")
        assertEquals(true, items[0].mentionsMe)
        assertEquals(emptyList(), items[1].mentions)
        assertNull(items[1].mentionsMe)
        assertEquals(false, items[2].mentionsMe)
        assertEquals(emptyList(), items[3].mentions)
        assertNull(items[3].mentionsMe)

        val sent = decodeWire(GroupChatSendResponse.serializer(), """{"status":"ok","message_id":5,"mentions":[{"user_id":"u1","start":0,"length":4}]}""")
        assertEquals(listOf(GroupChatMention("u1", 0, 4)), sent.mentions)
        assertEquals(emptyList(), decodeWire(GroupChatSendResponse.serializer(), """{"status":"ok","message_id":5}""").mentions)
        val tooMany = decodeWire(GroupChatSendResponse.serializer(), """{"status":"too_many_mentions","max_mentions":10}""")
        assertEquals(RPCStatus.tooManyMentions, RPCStatus.recognized(tooMany.status, RPCStatusWords.teamChatSend))

        val unread = decodeWire(
            GroupChatUnreadList.serializer(),
            """{"status":"ok","items":[{"team_id":"t1","unread":3,"mentions_unread":2,"last":{"message_id":9,"preview":"@나","mentions_me":true}},
              {"team_id":"t2","unread":1},{"team_id":"t3","unread":1,"mentions_unread":"two"}]}""",
        )
        val rows = assertNotNull(unread.items)
        assertEquals(listOf(2L, null, null), rows.map { it.mentionsUnread })
        assertEquals(true, rows[0].last?.mentionsMe)
    }

    // 없으면: 사진 경로가 대문자 uuid 로 만들어져 서버 정책(경로의 team_id·uid 글자 비교)에 막힌다. checkcore 초안 골든과 같은 글자.
    @Test
    fun photoPathIsLowercase() {
        assertEquals(
            "t/u/00000000-0000-0000-0000-000000000001.jpg",
            GroupChatPhotoPath.objectPath("T", "U", "00000000-0000-0000-0000-000000000001"),
        )
        assertEquals("team-chat-photos", GroupChatPhotoPath.bucket)
        assertEquals(5L * 1024 * 1024, GroupChatPhotoPath.maxBytes)
    }

    // 없으면: 사진 거절 사유 갈래가 맥(공용 층 6물결 `GroupChatPhotoRefusal`)과 갈려 같은 답에 한 기기는 새 이름 · 다른 기기는 같은 이름으로 다시 올리거나,
    // 한도에 남은 초가 없을 때 '0분 뒤에' 같은 글이 나온다. 표는 Swift `init?(reason:retryAfterSeconds:)` 그대로.
    @Test
    fun photoRefusalMatchesSwiftTable() {
        assertNull(GroupChatPhotoRefusal.of(null, 30))
        assertNull(GroupChatPhotoRefusal.of("", 30), "빈 사유 = 사유 없음")
        assertEquals(GroupChatPhotoRefusal.BadPath, GroupChatPhotoRefusal.of("bad_path", null))
        assertEquals(GroupChatPhotoRefusal.BadSize, GroupChatPhotoRefusal.of("bad_size", null))
        assertEquals(GroupChatPhotoRefusal.Missing, GroupChatPhotoRefusal.of("missing", 30))
        assertEquals(GroupChatPhotoRefusal.Used, GroupChatPhotoRefusal.of("used", null))
        assertEquals(GroupChatPhotoRefusal.Other("too_many"), GroupChatPhotoRefusal.of("too_many", null))
        assertEquals(GroupChatPhotoRefusal.RateLimited(60), GroupChatPhotoRefusal.of("rate_limited", null), "남은 초가 없으면 60")
        assertEquals(GroupChatPhotoRefusal.RateLimited(1), GroupChatPhotoRefusal.of("rate_limited", 0), "1 아래는 1")
        assertEquals(GroupChatPhotoRefusal.RateLimited(1), GroupChatPhotoRefusal.of("rate_limited", -5))
        assertEquals(GroupChatPhotoRefusal.RateLimited(1199), GroupChatPhotoRefusal.of("rate_limited", 1199))
    }

    // 없으면: 세 기기 공용 문구(맥 `GroupChatPhotoText.rateLimited`)와 글자 · 분 올림이 갈린다(59초 → 1분 · 61초 → 2분 · 없음 → 1분).
    @Test
    fun photoRateLimitedTextRoundsUpToMinutes() {
        fun t(n: Long) = "한 시간에 보낼 수 있는 사진을 다 보냈어요 · ${n}분 뒤에 다시 보내 주세요"
        assertEquals(t(1), GroupChatPhotoText.rateLimited(1))
        assertEquals(t(1), GroupChatPhotoText.rateLimited(59))
        assertEquals(t(1), GroupChatPhotoText.rateLimited(60))
        assertEquals(t(2), GroupChatPhotoText.rateLimited(61))
        assertEquals(t(20), GroupChatPhotoText.rateLimited(1200))
        assertEquals(t(60), GroupChatPhotoText.rateLimited(3600))
        assertEquals(t(1), GroupChatPhotoText.rateLimited(0), "0 · 음수는 1초로")
        assertEquals(t(1), GroupChatPhotoText.rateLimited(-30))
        val missing = assertNotNull(GroupChatPhotoRefusal.of("rate_limited", null) as? GroupChatPhotoRefusal.RateLimited)
        assertEquals(t(1), GroupChatPhotoText.rateLimited(missing.retryAfterSeconds), "retry_after_seconds 없음 → 60초 → 1분")
        assertTrue(GroupChatPhotoText.rateLimited(Long.MAX_VALUE).endsWith("분 뒤에 다시 보내 주세요"), "넘치지 않는다")
    }
}
