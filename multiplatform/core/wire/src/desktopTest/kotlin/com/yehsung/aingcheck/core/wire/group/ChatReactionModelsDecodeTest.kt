// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §0 · §2-1 ~ §2-5 · §3-2
// 〔판 13 · 반응 · 가리기〕 글 줄의 reactions · hidden_kind · 반응 답 · 누른 사람 · 받아 둔 글 · 1:1 반응 읽기 · 기능 표시를 너그럽게 읽는다.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ChatReactResponse
import com.yehsung.aingcheck.core.wire.models.ChatReaction
import com.yehsung.aingcheck.core.wire.models.GroupChatItemsResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatPage
import com.yehsung.aingcheck.core.wire.models.GroupChatReactionPeople
import com.yehsung.aingcheck.core.wire.models.MessageReactionsResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class ChatReactionModelsDecodeTest {
    // 없으면: 반응 칸 하나가 깨지면 글 줄째 사라지거나(쪽이 빔) · 옛 서버(칸 없음)에서 반응을 못 읽어 넘어진다 · 가린 까닭을 몰라 문구가 하나뿐이다.
    @Test
    fun messageRowsReadReactionsAndHiddenKindLeniently() {
        val page = decodeWire(
            GroupChatPage.serializer(),
            """{"status":"ok","items":[
              {"message_id":1,"body":"a","hidden":false,"hidden_kind":null,"reactions":[{"key":"thumbs_up","count":2,"mine":true},
                {"key":"heart","count":"x"},{"count":1},{"key":"sad","count":1}]},
              {"message_id":2,"body":"옛 서버"},
              {"message_id":3,"body":null,"hidden":true,"hidden_kind":"leader","reactions":[]},
              {"message_id":4,"body":"꼴 틀림","reactions":"oops","hidden_kind":7}],"next":null}""",
        )
        val items = assertNotNull(page.items)
        assertEquals(listOf(1L, 2L, 3L, 4L), items.map { it.messageId })
        assertEquals(listOf(ChatReaction("thumbs_up", 2, true), ChatReaction("sad", 1, false)), items[0].reactions, "꼴이 틀린 원소만 버린다 · mine 없으면 거짓")
        assertNull(items[0].hiddenKind)
        assertEquals(emptyList(), items[1].reactions)
        assertEquals("leader", items[2].hiddenKind)
        assertEquals(emptyList(), items[3].reactions)
        assertNull(items[3].hiddenKind)
    }

    // 없으면: 누른 뒤 답의 반응으로 칠하지 못하거나 · flood 의 기다릴 초를 버린다 · 상태값을 '그 밖'으로 접는다.
    @Test
    fun reactAnswersAndWords() {
        val ok = decodeWire(ChatReactResponse.serializer(), """{"status":"ok","message_id":42,"changed":false,"reactions":[{"key":"wow","count":1,"mine":true}]}""")
        assertEquals(RPCStatus.ok, ok.status)
        assertEquals(false, ok.changed)
        assertEquals(listOf(ChatReaction("wow", 1, true)), ok.reactions)
        val flood = decodeWire(ChatReactResponse.serializer(), """{"status":"flood","retry_after_seconds":12}""")
        assertEquals(12L, flood.retryAfterSeconds)
        assertNull(flood.reactions)
        val bad = decodeWire(ChatReactResponse.serializer(), """{"status":"invalid_key","keys":["thumbs_up"]}""")
        assertEquals(RPCStatus.invalidKey, RPCStatus.recognized(bad.status, RPCStatusWords.teamChatReact))
        for (w in listOf("unauthorized", "not_enabled", "invalid_key", "suspended", "not_member", "blackout", "not_found", "flood", "ok")) {
            assertEquals(w, RPCStatus.recognized(w, RPCStatusWords.teamChatReact), w)
        }
        assertNull(RPCStatus.recognized("not_member", RPCStatusWords.messageReact), "1:1 에는 not_member 가 없다")
    }

    // 없으면: 누른 사람 시트가 사람 카드 하나가 깨지면 통째로 빈다 · 받아 둔 글 다시 읽기의 한도(100)를 모른다 · 1:1 의 대문자 id 가 받아 둔 글과 안 맞는다.
    @Test
    fun peopleItemsAndDirectReactions() {
        val people = decodeWire(
            GroupChatReactionPeople.serializer(),
            """{"status":"ok","message_id":42,"items":[{"key":"heart","count":2,"people":[{"user_id":"u1","display_name":"가"},{"display_name":"깨짐"}]},{"count":1}]}""",
        )
        val g = assertNotNull(people.items).single()
        assertEquals("heart", g.key)
        assertEquals(2L, g.count)
        assertEquals(listOf("u1"), g.people.map { it.userId })

        val items = decodeWire(GroupChatItemsResponse.serializer(), """{"status":"invalid","max_ids":100}""")
        assertEquals(100L, items.maxIds)
        assertEquals(GroupChatItemsResponse.maxIDs.toLong(), items.maxIds)

        val direct = decodeWire(
            MessageReactionsResponse.serializer(),
            """{"status":"ok","items":[{"message_id":"AB-1","reactions":[{"key":"check","count":1,"mine":false}]},{"message_id":"cd-2","reactions":[]},{"reactions":[]}]}""",
        )
        assertEquals(listOf("ab-1", "cd-2"), assertNotNull(direct.items).map { it.messageId })
        assertEquals(emptyList(), direct.items!![1].reactions, "반응 없는 글도 빈 배열(칩 지우기용)")
    }

    // 없으면: 스위치 칸(chat_reactions · team_chat_hide)을 못 읽어 켜는 날에도 입구가 안 선다 · 저장본에 다른 이름으로 남는다.
    @Test
    fun bootstrapFeatureKeys() {
        val boot = decodeWire(
            AppBootstrap.serializer(),
            """{"status":"ok","mode":"group","features":{"team_chat":true,"chat_reactions":true,"team_chat_hide":false}}""",
        )
        assertEquals(true, boot.features?.chatReactions)
        assertEquals(false, boot.features?.teamChatHide)
        val json = boot.features!!.toJson()
        assertEquals("true", json["chat_reactions"].toString())
        assertEquals("false", json["team_chat_hide"].toString())
        val old = decodeWire(AppBootstrap.serializer(), """{"status":"ok","mode":"group","features":{"team_chat":true,"chat_reactions":"yes"}}""")
        assertNull(old.features?.chatReactions)
        assertNull(old.features?.teamChatHide)
    }
}
