// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §0 · §2-2 ~ §2-5 · 대표 결정 #d_3wiDGkXmO7pY
// 〔판 13 · 반응〕 그룹 대화방 반응 스토어: 스위치 꺼짐 호출 0 · 바로 칠하고 답으로 바꿈 · 실패 되돌림 + 한 줄 · 404/not_enabled 문 닫힘 ·
// 한 글 한 번에 하나 · team_chat_update 1초 합치기 → team_chat_items(받아 둔 id · 내림차순 · 100개) · 돌려주지 않은 id 빼기 · 404 면 첫 쪽 ·
// 누른 사람 시트.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class TeamChatReactionStoreTest {
    private val me = StoreHarness.ME

    private val group =
        """{"team_id":"$TEAM_A","name":"우리 팀","role":"member","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private val sender =
        """{"user_id":"$OTHER","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun msg(id: Long, reactions: String = "[]", hidden: Boolean = false, hiddenKind: String? = null): String =
        """{"message_id":$id,"from":$sender,"from_deleted":false,"body":"글 $id","photo":null,"created_at":"2026-12-01T00:00:0${id % 10}Z",""" +
            """"hidden":$hidden,"hidden_kind":${hiddenKind?.let { "\"$it\"" } ?: "null"},"reactions":$reactions}"""

    private fun page(vararg items: String): Reply = Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}],"next":null}""")

    private fun reactOK(id: Long, reactions: String): Reply =
        Reply.Json("""{"status":"ok","message_id":$id,"changed":true,"reactions":$reactions}""")

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")

    private class Env(val h: StoreHarness, val store: TeamChatStore) {
        fun body(r: RecordedRequest): JsonObject = SwiftJson.parse(r.bodyText).jsonObject
        fun all(rpc: String): List<RecordedRequest> = h.server.requests.filter { it.rpcName == rpc }
        fun count(rpc: String): Int = all(rpc).size
    }

    private suspend fun TestScope.make(bootstrap: String = bootOn, route: (RecordedRequest) -> Reply? = { null }): Env {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> Reply.Json("""{"status":"ok","mode":"group","teams":[$group],"requests_out":[]}""")
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                else -> route(r)
            }
        }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$bootstrap}""")
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        store.coalesceSeconds = 1.0
        h.signIn(me)
        return Env(h, store)
    }

    // ---------------------------------------------------------------- 문

    // 없으면: 운영 스위치(chat_reactions_on)가 꺼진 날에도 칩을 누르면 team_chat_react 가 나가 not_enabled 를 받거나 · 칩이 잠깐 바뀌었다 되돌아간다.
    @Test
    fun switchOffDrawsChipsButSendsNothing(): Unit = runTest {
        val e = make(bootstrap = ServerModeFixtures.appBootstrapGroup, route = { r ->
            if (r.rpcName == "team_chat_page") page(msg(1, """[{"key":"heart","count":2,"mine":false}]""")) else null
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertFalse(e.store.reactionsOn)
        val row = e.store.rows(TEAM_A).single()
        assertEquals(listOf(ChatReactionKind.Heart), row.reactions.map { it.kind }, "받은 칩은 그린다(계약 §0)")
        assertFalse(e.store.canReact(TEAM_A, row))
        assertNull(e.store.react(TEAM_A, 1, "heart"))
        assertNull(e.store.openReactionPeople(TEAM_A, 1, "heart"))
        advanceUntilIdle()
        assertEquals(0, e.count("team_chat_react"))
        assertEquals(0, e.count("team_chat_reaction_people"))
        assertEquals(2, e.store.rows(TEAM_A).single().reactions.single().count)
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 누르기

    // 없으면: 누른 뒤 서버 답을 기다리는 동안 칩이 그대로라 두 번 누르거나 · p_on 이 거꾸로 실리거나(내 칩을 다시 눌러도 달기) · 답의 반응을 버린다.
    @Test
    fun tapPaintsAtOnceThenTakesTheServerAnswer(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(7, """[{"key":"thumbs_up","count":1,"mine":false}]"""))
                "team_chat_react" -> Reply.Gate(gate, reactOK(7, """[{"key":"thumbs_up","count":2,"mine":true},{"key":"wow","count":1,"mine":false}]"""))
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.store.reactionsOn, "이번 실행 app_bootstrap 의 chat_reactions=true")
        assertNotNull(e.store.react(TEAM_A, 7, "thumbs_up"))
        runCurrent()
        val painted = e.store.rows(TEAM_A).single()
        assertEquals(listOf(2L to true), painted.reactions.map { it.count to it.mine }, "답 전에 바로 칠한다")
        assertFalse(e.store.canReact(TEAM_A, painted), "답을 기다리는 글은 다시 못 누른다")
        assertNull(e.store.react(TEAM_A, 7, "heart"))
        val body = e.body(e.all("team_chat_react").single())
        assertEquals(TEAM_A, body["p_team_id"]!!.jsonPrimitive.content)
        assertEquals(7L, body["p_message_id"]!!.jsonPrimitive.long)
        assertEquals("thumbs_up", body["p_key"]!!.jsonPrimitive.content)
        assertEquals("true", body["p_on"]!!.jsonPrimitive.content)
        gate.complete(Unit)
        advanceUntilIdle()
        val settled = e.store.rows(TEAM_A).single()
        assertEquals(listOf(ChatReactionKind.ThumbsUp, ChatReactionKind.Wow), settled.reactions.map { it.kind }, "답의 반응으로 바꾼다")
        assertTrue(e.store.canReact(TEAM_A, settled))
        assertEquals("thumbs_up", e.store.myReactionKey(7))
        assertNull(e.store.notice)
        e.h.assertClean()
    }

    // 없으면: 내 칩을 다시 눌러도 p_on:true 로 가 반응이 지워지지 않는다 · 다른 칩을 누르면 앞 반응이 그대로 남아 둘로 보인다.
    @Test
    fun tappingMineSendsOffAndAnotherKeySwitches(): Unit = runTest {
        var reply = """[]"""
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(3, """[{"key":"heart","count":2,"mine":true},{"key":"sad","count":1,"mine":false}]"""))
                "team_chat_react" -> reactOK(3, reply)
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        reply = """[{"key":"heart","count":1,"mine":false},{"key":"sad","count":1,"mine":false}]"""
        e.store.react(TEAM_A, 3, "heart")
        advanceUntilIdle()
        assertEquals("false", e.body(e.all("team_chat_react").last())["p_on"]!!.jsonPrimitive.content, "내 칩 다시 누름 = 떼기")
        assertNull(e.store.myReactionKey(3))
        reply = """[{"key":"heart","count":1,"mine":false},{"key":"sad","count":2,"mine":true}]"""
        e.store.react(TEAM_A, 3, "sad")
        runCurrent()
        assertEquals("true", e.body(e.all("team_chat_react").last())["p_on"]!!.jsonPrimitive.content)
        advanceUntilIdle()
        assertEquals("sad", e.store.myReactionKey(3))
        e.h.assertClean()
    }

    // 없으면: 실패한 누름이 칩에 남아 서버와 다르게 보이거나 · 까닭 없이 되돌아간다.
    @Test
    fun failuresRevertAndSayWhy(): Unit = runTest {
        val statuses = ArrayDeque(listOf("flood", "blackout", "suspended", "weird", "not_found"))
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(5, """[{"key":"laugh","count":1,"mine":false}]"""))
                "team_chat_items" -> Reply.Json("""{"status":"ok","items":[${msg(5, """[{"key":"laugh","count":1,"mine":false}]""")}]}""")
                "team_chat_react" -> Reply.Json("""{"status":"${statuses.removeFirst()}","retry_after_seconds":30}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val expected = listOf(
            ChatReactionText.flood, MessageNoticeText.blackout, MessageNoticeText.suspended, ChatReactionText.failedOn, ChatReactionText.notFound,
        )
        for (line in expected) {
            e.store.react(TEAM_A, 5, "heart")
            advanceUntilIdle()
            assertEquals(listOf(1L to false), e.store.rows(TEAM_A).single().reactions.map { it.count to it.mine }, "되돌린다($line)")
            assertEquals(line, e.store.notice)
            assertTrue(e.store.reactionsOn, "문은 열린 채($line)")
        }
        assertEquals(1, e.count("team_chat_items"), "없는 글이면 받아 둔 글을 다시 읽는다")
        e.h.assertClean()
    }

    // 없으면: 서버를 되돌린 날(함수 없음 404) · 스위치를 끈 날(not_enabled) 칩을 누를 때마다 실패 한 줄이 뜬다.
    @Test
    fun missingFunctionOrNotEnabledClosesTheDoor(): Unit = runTest {
        for (answer in listOf<Reply>(Reply.missingFunction, Reply.Json("""{"status":"not_enabled"}"""))) {
            val e = make(route = { r ->
                when (r.rpcName) {
                    "team_chat_page" -> page(msg(2))
                    "team_chat_react" -> answer
                    else -> null
                }
            })
            e.store.open(TEAM_A)
            advanceUntilIdle()
            e.store.react(TEAM_A, 2, "check")
            advanceUntilIdle()
            assertFalse(e.store.reactionsOn, "문을 닫는다($answer)")
            assertEquals(ChatReactionText.closed, e.store.notice)
            assertEquals(emptyList(), e.store.rows(TEAM_A).single().reactions)
            assertNull(e.store.react(TEAM_A, 2, "check"))
            advanceUntilIdle()
            assertEquals(1, e.count("team_chat_react"))
            e.store.reset()
            assertTrue(e.store.reactionsDoorClosed.not(), "로그아웃이 문을 되연다")
            e.h.assertClean()
        }
    }

    // ---------------------------------------------------------------- 실시간 team_chat_update

    // 없으면: 다른 사람이 반응을 달아도 방을 다시 열 때까지 안 바뀌거나 · 신호마다 따로 읽어 몰린다 · 지워진 글이 남는다 · 위로 불러온 지난 글은 안 바뀐다.
    @Test
    fun updateSignalsCoalesceIntoOneItemsReadOfHeldIDs(): Unit = runTest {
        val first = (150L downTo 101L).map { msg(it) }
        // 받아 둔 글은 110개(첫 쪽 50 + 지난 쪽 60) — 다시 읽기는 가장 새 100개만 묻는다(계약 §2-5 p_ids 100개까지).
        val older = (100L downTo 41L).map { msg(it) }
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" ->
                    if (r.bodyText.contains("p_before")) Reply.Json("""{"status":"ok","items":[${older.joinToString(",")}],"next":null}""")
                    else Reply.Json("""{"status":"ok","items":[${first.joinToString(",")}],"next":101}""")
                "team_chat_items" -> {
                    // 120 은 이제 안 보이는 글(돌려주지 않음) · 60 은 반응이 붙었다 · 130 은 그룹장이 가렸다.
                    val items = (150L downTo 51L).filter { it != 120L }.map {
                        when (it) {
                            60L -> msg(60, """[{"key":"wow","count":3,"mine":false}]""")
                            130L -> msg(130, hidden = true, hiddenKind = "leader")
                            else -> msg(it)
                        }
                    }
                    Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}]}""")
                }
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.loadOlder(TEAM_A)
        advanceUntilIdle()
        assertEquals(110, e.store.messages.size)
        val unread = e.count("team_chat_unread")
        repeat(4) { e.store.handleUpdateSignal() }
        advanceTimeBy(900)
        runCurrent()
        assertEquals(0, e.count("team_chat_items"), "1초 창 안에는 아직")
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_items"))
        assertEquals(unread + 1, e.count("team_chat_unread"), "가림은 안 읽은 수를 바꾼다")
        val ids = e.body(e.all("team_chat_items").single())["p_ids"]!!.jsonArray.map { it.jsonPrimitive.long }
        assertEquals((150L downTo 51L).toList(), ids, "받아 둔 id 를 내림차순 100개")
        val rows = e.store.rows(TEAM_A).associateBy { it.messageID }
        assertNull(rows[120L], "돌려주지 않은 id 는 뺀다")
        assertTrue((41L..50L).all { it in rows }, "묻지 않은 옛 글(100개 밖)은 그대로 둔다")
        assertEquals(3L, rows.getValue(60).reactions.single().count, "위로 불러온 지난 글도 바뀐다")
        assertTrue(rows.getValue(130).isHidden)
        assertEquals(0, e.count("team_chat_react"))
        e.h.assertClean()
    }

    // 없으면: team_chat_items 가 없는 서버(되돌림)에서 신호마다 실패만 하고 아무것도 맞추지 못한다 · 닫힌 방에서도 읽는다.
    @Test
    fun itemsMissingFallsBackToFirstPageAndClosedRoomReadsNothing(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(9))
                "team_chat_items" -> Reply.missingFunction
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val pages = e.count("team_chat_page")
        e.store.handleUpdateSignal()
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_items"))
        assertEquals(pages + 1, e.count("team_chat_page"), "함수가 없으면 첫 쪽으로 대신")
        e.store.handleUpdateSignal()
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_items"), "이번 실행 동안은 다시 묻지 않는다")
        assertEquals(pages + 2, e.count("team_chat_page"))
        e.store.close(TEAM_A)
        advanceUntilIdle()
        val after = e.count("team_chat_page")
        e.store.handleUpdateSignal()
        advanceUntilIdle()
        assertEquals(after, e.count("team_chat_page"), "닫힌 방은 안 읽은 수만")
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 누른 사람

    // 없으면: 칩을 길게 눌러도 아무 일이 없거나 · 모르는 키 묶음이 이름 없이 서거나 · 실패하면 시트가 빈 채로 멈춘다.
    @Test
    fun peopleSheetLoadsOnceKeepsKnownKeysAndRetries(): Unit = runTest {
        var fail = true
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(4, """[{"key":"heart","count":2,"mine":true}]"""))
                "team_chat_reaction_people" ->
                    if (fail) Reply.serverDown
                    else Reply.Json(
                        """{"status":"ok","message_id":4,"items":[{"key":"fire","count":1,"people":[$sender]},""" +
                            """{"key":"heart","count":2,"people":[$sender]},{"key":"thumbs_up","count":1,"people":[$sender]}]}""",
                    )
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.openReactionPeople(TEAM_A, 4, "heart")
        assertTrue(e.store.reactionPeople!!.loading, "열자마자 '불러오는 중'")
        advanceUntilIdle()
        assertTrue(e.store.reactionPeople!!.failed)
        fail = false
        e.store.retryReactionPeople()
        advanceUntilIdle()
        val state = e.store.reactionPeople!!
        assertEquals(listOf("thumbs_up", "heart"), state.groups.map { it.key }, "모르는 키는 빼고 표 차례")
        assertEquals("heart", state.focusKey)
        assertEquals(TEAM_A, e.body(e.all("team_chat_reaction_people").last())["p_team_id"]!!.jsonPrimitive.content)
        e.store.closeReactionPeople()
        assertNull(e.store.reactionPeople)
        assertEquals(2, e.count("team_chat_reaction_people"))
        e.h.assertClean()
    }

    companion object {
        const val TEAM_A = "11111111-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
    }
}
