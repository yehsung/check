// 계약: server-contract.md §3-6 · §1-11 · §5-1 team_chat · §13-6 A·I · §13-7(last · team_chat_send_photo 서명) · checkcore-group-layer.md §3-5 · §4-4 (g1)
// 〔판 10 · WP-12〕 그룹 대화방 스토어: legacy · team_chat 꺼짐 호출 0 · 쪽 넘김 · 중복 · mark_read 최댓값 · 보내기 상태값 · 모호한 실패 같은 id ·
// 서버 status 면 id 버림 · not_member 닫힘 + team_mine · unread 지도 · 알림 끈 방 배지 제외 · last 미리보기 · 사진 경로 · 5MB · 서명 거절 자리 ·
// 실시간 1초 합치기 · 방 알림 끄기 · 신고 · 차단 · 직접 GET 0 · 로그아웃 비움.
package com.yehsung.aingcheck.core.stores.teamchat

import kotlinx.coroutines.CompletableDeferred
import com.yehsung.aingcheck.core.stores.messages.MessagesOlderRowState
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class TeamChatStoreTest {
    private val me = StoreHarness.ME

    private fun group(id: String, name: String, chatMuted: Boolean = false, notifyMuted: Boolean = false, chatUnread: Int = 0): String =
        """{"team_id":"$id","name":"$name","role":"member","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":$notifyMuted,"chat_muted":$chatMuted,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":$chatUnread,"invite_by_members":false}"""

    private fun mine(vararg rows: String): Reply = Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""")

    private fun msg(id: Long, from: String? = OTHER, body: String? = "글 $id", hidden: Boolean = false, photo: String? = null, deleted: Boolean = false, at: String? = null): String {
        val sender = if (from == null) "null" else
            """{"user_id":"$from","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val b = if (body == null) "null" else "\"$body\""
        val p = if (photo == null) "null" else """{"path":"$photo","width":640,"height":480}"""
        return """{"message_id":$id,"from":$sender,"from_deleted":$deleted,"body":$b,"photo":$p,"created_at":"${at ?: "2026-12-01T00:00:0${id % 10}Z"}","hidden":$hidden}"""
    }

    private fun page(ids: List<String>, next: Long? = null, status: String = "ok"): Reply =
        Reply.Json("""{"status":"$status","items":[${ids.joinToString(",")}],"next":${next ?: "null"}}""")

    private fun ok(extra: String = ""): Reply = Reply.Json("""{"status":"ok"$extra}""")

    private class Env(val h: StoreHarness, val groups: GroupsStore, val store: TeamChatStore) {
        fun chatCalls(): List<RecordedRequest> = h.server.requests.filter { (it.rpcName ?: "").startsWith("team_chat_") || it.path.contains("team-chat-photos") }
        fun body(r: RecordedRequest): JsonObject = SwiftJson.parse(r.bodyText).jsonObject
        fun last(rpc: String): RecordedRequest = h.server.requests.last { it.rpcName == rpc }
        fun count(rpc: String): Int = h.server.requests.count { it.rpcName == rpc }
    }

    /**
     * 하네스(group 이면 지난 실행의 app_bootstrap 저장본을 심어 로그인 직후부터 group) + 그룹 · 대화방 스토어. [route] 가 null 을 돌려주면 하네스 기본.
     * [bootstrap] 을 주면 그 본문으로 app_bootstrap 에 답한다(기능 문을 바꿀 때).
     */
    private suspend fun TestScope.make(
        mode: TestServerMode = TestServerMode.group,
        teamMine: () -> Reply = { mine(group(TEAM_A, "우리 팀")) },
        bootstrap: String? = null,
        route: (RecordedRequest) -> Reply? = { null },
    ): Env {
        val h = StoreHarness(this) { r ->
            when {
                r.rpcName == ServerModeFixtures.TEAM_MINE && mode == TestServerMode.group -> teamMine()
                r.rpcName == ServerModeFixtures.APP_BOOTSTRAP && bootstrap != null -> Reply.Json(bootstrap)
                else -> route(r)
            }
        }
        h.serverMode = mode
        if (mode == TestServerMode.group) {
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${bootstrap ?: ServerModeFixtures.appBootstrapGroup}}""")
        }
        val groups = GroupsStore(h.context, h.storeScope)
        var n = 0
        val store = TeamChatStore(h.context, groups, h.storeScope, makeClientID = { n += 1; "c0000000-0000-4000-8000-00000000000$n" })
        store.photoComputeContext = EmptyCoroutineContext
        store.coalesceSeconds = 1.0
        h.signIn(me)
        return Env(h, groups, store)
    }

    // ---------------------------------------------------------------- 문(legacy · team_chat 꺼짐 = 숨김 · 호출 0)

    // 없으면: 켜는 날 전(legacy)에 team_chat_* 가 나가 not_enabled 를 받거나 · 메시지 탭에 빈 대화방 절이 선다.
    @Test
    fun legacyHidesEntriesAndMakesZeroCalls(): Unit = runTest {
        val e = make(mode = TestServerMode.legacy)
        e.store.listDidAppear()
        e.store.appDidBecomeActive()
        e.store.sessionDidSignIn()
        e.store.handleSignal()
        e.store.open(TEAM_A)
        e.store.setDraft("안녕", TEAM_A)
        assertFalse(e.store.send(TEAM_A))
        e.store.requestPhoto("$TEAM_A/$OTHER/$FILE.jpg")
        e.store.setRoomMuted(TEAM_A, true)
        advanceUntilIdle()
        assertFalse(e.store.gateOpen)
        assertFalse(e.store.entriesVisible)
        assertEquals(emptyList(), e.store.rooms)
        assertEquals(0, e.store.badgeCount)
        assertEquals(emptyList(), e.chatCalls().map { it.key })
        assertEquals(0, e.count("team_set_my_prefs"))
        e.h.assertClean()
    }

    // 없으면: group 모드라도 features.team_chat=false 인 날 대화방 호출이 나간다(서버는 not_enabled — 기능 문이 정본).
    @Test
    fun groupModeWithTeamChatOffMakesZeroCalls(): Unit = runTest {
        val off = ServerModeFixtures.appBootstrapGroup.replace("\"team_chat\":true", "\"team_chat\":false")
        val e = make(bootstrap = off)
        assertTrue(e.groups.isOpen, "그룹 화면 문은 열림")
        e.store.listDidAppear()
        e.store.handleSignal()
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertFalse(e.store.entriesVisible)
        assertEquals(emptyList(), e.chatCalls().map { it.key })
        e.h.assertClean()
    }

    // 없으면: 문은 열렸는데 서버가 not_enabled(되돌리기 · 판 어긋남)로 답할 때 입구가 남아 헛조회가 이어진다.
    @Test
    fun notEnabledFromServerHidesEntries(): Unit = runTest {
        val e = make(route = { r -> if (r.rpcName == "team_chat_unread") Reply.Json("""{"status":"not_enabled"}""") else null })
        assertTrue(e.store.entriesVisible)
        e.store.listDidAppear()
        advanceUntilIdle()
        assertTrue(e.store.serverUnavailable)
        assertFalse(e.store.entriesVisible)
        assertEquals(0, e.store.badgeCount)
        e.h.assertClean()
    }

    // 없으면: 개인(그룹 0)에게 빈 '그룹 대화방' 절이 선다.
    @Test
    fun personalHasNoEntries(): Unit = runTest {
        val e = make(teamMine = { mine() })
        assertFalse(e.store.entriesVisible)
        assertEquals(emptyList(), e.store.rooms)
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 방: 쪽 넘김 · 중복 · 정렬 · 읽음 커서

    // 없으면: 위로 올릴 때 같은 쪽을 또 받거나(p_before 빠짐) · 겹친 줄이 두 번 · 순서가 뒤집혀 최신 글이 위에 선다.
    @Test
    fun pagingDedupesAndSortsNewestLast(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> if (r.bodyText.contains("p_before")) page(listOf(msg(3), msg(2), msg(1)), next = null) else page(listOf(msg(5), msg(4), msg(3)), next = 3)
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(listOf(3L, 4L, 5L), e.store.messages.map { it.messageId })
        assertEquals(3L, e.store.nextBefore)
        val first = e.body(e.h.server.requests.first { it.rpcName == "team_chat_page" })
        assertEquals(setOf("p_team_id"), first.keys, "첫 쪽은 서버 기본값(p_before · p_limit 키 없음)")
        e.store.loadOlder(TEAM_A)
        advanceUntilIdle()
        assertEquals(listOf(1L, 2L, 3L, 4L, 5L), e.store.messages.map { it.messageId }, "id 3 은 한 번")
        assertEquals(JsonPrimitive(3), e.body(e.last("team_chat_page"))["p_before"])
        assertNull(e.store.nextBefore, "next null = 더 이전 글 없음")
        assertNull(e.store.loadOlder(TEAM_A), "커서가 없으면 부르지 않는다")
        e.h.assertClean()
    }

    // 〔다음 판 12-05 · 대표 "지난 대화 더보기 버튼을 없애고 … 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩"〕 단추가 없어 화면이 위 끝 근처를
    //   지날 때마다 부른다. 없으면: 받는 중에 같은 쪽을 겹쳐 부르거나 · 실패를 저절로 되풀이하거나 · 끝에서 또 부른다. 쪽 크기는 서버 기본(50 — p_limit 키 없음).
    @Test
    fun repeatedScrollTriggersLoadEachOlderPageOnce(): Unit = runTest {
        val olderGate = kotlinx.coroutines.CompletableDeferred<Unit>()
        var olderReply: () -> Reply = { Reply.Gate(olderGate, page(listOf(msg(4), msg(3)), next = 3)) }
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> if (r.bodyText.contains("p_before")) olderReply() else page(listOf(msg(7), msg(6), msg(5)), next = 5)
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        assertNull(e.store.olderRowState, "방을 읽기 전인데 맨 위 줄이 섰다")
        e.store.open(TEAM_A)
        advanceUntilIdle()
        // 〔아이폰 1.0.23 과 맞춤〕 맨 위 줄 상태 — 쉬는 중(저절로 부른다) → 받는 중 → 실패(누를 때만) → 끝.
        assertEquals(MessagesOlderRowState.button, e.store.olderRowState)
        assertNotNull(e.store.loadOlder(TEAM_A))
        assertEquals(MessagesOlderRowState.loading, e.store.olderRowState)
        assertFalse(e.store.olderRowState!!.autoLoads, "받는 중인데 저절로 부를 수 있다고 한다")
        repeat(3) { assertNull(e.store.loadOlder(TEAM_A), "받는 중에 겹쳐 불렀다") }
        runCurrent()
        assertEquals(1, e.h.server.requests.count { it.rpcName == "team_chat_page" && it.bodyText.contains("p_before") })
        assertFalse(e.body(e.last("team_chat_page")).containsKey("p_limit"), "쪽 크기를 앱이 정했다(서버 기본 50 이어야 한다)")
        olderGate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf(3L, 4L, 5L, 6L, 7L), e.store.messages.map { it.messageId })
        assertEquals(3L, e.store.nextBefore)

        // 실패 — 저절로 되풀이하지 않는다(화면은 olderFailed 면 부르지 않고 '다시 시도' 줄만 둔다). 눌러서 다시는 된다.
        olderReply = { Reply.Json("""{"message":"boom"}""", 500) }
        e.store.loadOlder(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.store.olderFailed)
        assertEquals(MessagesOlderRowState.failed, e.store.olderRowState)
        assertFalse(e.store.olderRowState!!.autoLoads, "실패를 저절로 되풀이한다")
        assertEquals("이전 대화를 못 불러왔어요 · 다시 시도", e.store.olderRowState!!.title, "1:1 · 아이폰과 다른 실패 글")
        olderReply = { page(listOf(msg(2), msg(1)), next = null) }
        assertNotNull(e.store.loadOlder(TEAM_A), "다시 시도가 막혔다")
        advanceUntilIdle()
        assertFalse(e.store.olderFailed)
        assertEquals(listOf(1L, 2L, 3L, 4L, 5L, 6L, 7L), e.store.messages.map { it.messageId })
        assertNull(e.store.nextBefore)
        assertEquals(MessagesOlderRowState.end, e.store.olderRowState)
        assertEquals("더 이전 대화가 없어요", e.store.olderRowState!!.title)
        val calls = e.h.server.requests.count { it.rpcName == "team_chat_page" }
        assertNull(e.store.loadOlder(TEAM_A), "끝인데 또 불렀다")
        advanceUntilIdle()
        assertEquals(calls, e.h.server.requests.count { it.rpcName == "team_chat_page" })
    }

    // 없으면: 읽음 커서가 첫 줄 id 로 가거나(안 읽은 수가 남음) · 같은 값으로 거듭 나간다.
    @Test
    fun markReadSendsMaxIDOnceAndOnNewMessages(): Unit = runTest {
        var items = listOf(msg(7), msg(9), msg(8))
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(items)
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":0}]}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_mark_read"))
        assertEquals(JsonPrimitive(9), e.body(e.last("team_chat_mark_read"))["p_up_to"])
        e.store.loadLatest(TEAM_A)
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_mark_read"), "새 글이 없으면 다시 안 보낸다")
        items = listOf(msg(10), msg(9))
        e.store.handleSignal()
        advanceUntilIdle()
        assertEquals(2, e.count("team_chat_mark_read"))
        assertEquals(JsonPrimitive(10), e.body(e.last("team_chat_mark_read"))["p_up_to"])
        assertEquals(listOf(7L, 8L, 9L, 10L), e.store.messages.map { it.messageId })
        e.h.assertClean()
    }

    // 없으면: 오래 떠나 있다 돌아와 첫 쪽(50줄)과 지금 줄 사이에 빈 구간이 생겨도 이어 붙여, 그 사이 글이 영원히 안 보인다.
    @Test
    fun gapAfterLongAbsenceReplacesRows(): Unit = runTest {
        assertTrue(TeamChatRules.isGap(listOf(m(1), m(2)), listOf(m(60), m(61)), firstPageHasOlder = true))
        assertFalse(TeamChatRules.isGap(listOf(m(1), m(2)), listOf(m(2), m(3)), firstPageHasOlder = true))
        assertFalse(TeamChatRules.isGap(listOf(m(1), m(2)), listOf(m(60)), firstPageHasOlder = false))
        assertEquals(listOf(1L, 2L, 3L), TeamChatRules.merge(listOf(m(3), m(1)), listOf(m(2), m(1))).map { it.messageId })
    }

    private fun m(id: Long) = com.yehsung.aingcheck.core.wire.models.GroupChatMessage(messageId = id, body = "b$id")

    // ---------------------------------------------------------------- 보내기

    // 없으면: 서버 상태값이 일반 실패로 접히거나, 답을 받은 뒤에도 id 를 쥐어 다음 글이 서버 중복 거르기에 먹힌다.
    @Test
    fun sendStatusesShowSentencesAndDropTheID(): Unit = runTest {
        var status = "ok"
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_send" -> Reply.Json("""{"status":"$status","message_id":1}""")
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val expected = mapOf(
            "forbidden_word" to "쓸 수 없는 낱말이 들어 있어요",
            "flood" to "너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요",
            "blackout" to MessageNoticeText.blackout,
            "suspended" to TeamChatText.suspended,
            "too_long" to MessageNoticeText.tooLong(200),
            "not_text" to MessageNoticeText.notText,
            "weird_new_word" to MessageNoticeText.invalid,
        )
        val ids = mutableListOf<String>()
        for ((s, sentence) in expected) {
            status = s
            e.store.setDraft("안녕", TEAM_A)
            assertTrue(e.store.send(TEAM_A))
            advanceUntilIdle()
            assertEquals(sentence, e.store.notice, s)
            assertEquals(emptyList(), e.store.outgoing, "칸으로 돌아온 글이 줄에도 남았다($s)")
            assertEquals("안녕", e.store.draft(TEAM_A), "거절이면 글이 남는다($s)")
            ids += e.body(e.last("team_chat_send"))["p_client_message_id"]!!.jsonPrimitive.content
        }
        assertEquals(ids.size, ids.toSet().size, "답을 받은 뒤엔 매번 새 id")
        assertTrue(ids.all { it == it.lowercase() }, "소문자 uuid")
        e.h.assertClean()
    }

    private fun sendIDs(e: Env): List<String> =
        e.h.server.requests.filter { it.rpcName == "team_chat_send" }.map { e.body(it)["p_client_message_id"]!!.jsonPrimitive.content }

    private fun sendTexts(e: Env): List<String> =
        e.h.server.requests.filter { it.rpcName == "team_chat_send" }.map { e.body(it)["p_body"]!!.jsonPrimitive.content }

    /** 방 하나 · 차례로 답하는 보내기 · 바꿀 수 있는 최근 쪽. */
    private suspend fun TestScope.room(replies: ArrayDeque<Reply>, items: () -> List<String> = { listOf(msg(1)) }): Env {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_send" -> replies.removeFirst()
                "team_chat_page" -> page(items())
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        return e
    }

    // 〔판 20 · 대표 #d_slXtli4QPfdV〕 없으면: 답이 오기 전에 친 글이 지워지거나 · 답을 못 받은 글이 사라지거나 · 다시 보낼 때 새 id 라 두 통이 된다.
    @Test
    fun anUnansweredTextStaysWithResendAndTheSameID(): Unit = runTest {
        var pageItems = listOf(msg(1))
        val e = room(ArrayDeque(listOf(Reply.Offline, Reply.serverDown, Reply.Offline, Reply.Offline, Reply.Json("""{"status":"ok","message_id":2}"""))), { pageItems })
        val pagesBefore = e.count("team_chat_page")
        e.store.setDraft("  모호해  ", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        assertEquals("", e.store.draft(TEAM_A), "누른 그 자리에서 칸이 빈다")
        assertEquals(listOf("모호해"), e.store.outgoing.map { it.body }, "1:1 과 같은 정규화(앞뒤 공백)")
        assertEquals(TeamChatOutgoing.State.Queued, e.store.rows(TEAM_A).last().outgoing, "'보내는 중' 줄이 끝에 선다")
        e.store.setDraft("이어 친 글", TEAM_A)
        advanceUntilIdle()
        assertEquals(2, sendIDs(e).size, "답을 못 받으면 한 번 더")
        assertTrue(e.store.rows(TEAM_A).last().sendFailed)
        assertNull(e.store.notice, "느낌표 줄이 말한다 — 문구를 겹쳐 세우지 않는다")
        assertEquals("이어 친 글", e.store.draft(TEAM_A), "치던 글을 건드렸다")
        // 방을 나갔다 와도 남는다 · 똑같이 다시 치면 그 줄이 다시 나간다.
        e.store.close(TEAM_A)
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.store.rows(TEAM_A).last().sendFailed, "방을 나갔다 오니 못 보낸 글이 사라졌다")
        assertEquals("이어 친 글", e.store.draft(TEAM_A))
        e.store.setDraft("모호해", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        assertEquals(1, e.store.outgoing.size, "똑같이 다시 친 글이 두 줄이 됐다")
        pageItems = listOf(msg(2, from = me, body = "모호해"), msg(1))
        assertTrue(e.store.resendFailed(e.store.outgoing.single().localID))
        advanceUntilIdle()
        assertEquals(1, sendIDs(e).toSet().size, "다섯 번 모두 같은 id")
        assertEquals(emptyList(), e.store.outgoing)
        assertEquals(listOf(1L, 2L), e.store.rows(TEAM_A).map { it.messageID }, "한 줄만 남는다")
        assertEquals(pagesBefore + 2, e.count("team_chat_page"), "다시 열 때 · ok 뒤 첫 쪽 다시")
        e.h.assertClean()
    }

    // 없으면: 앞 글의 답을 기다리는 동안 다음 글을 못 보내거나 · 두 글이 나란히 나가 차례가 뒤집힌다.
    @Test
    fun rapidSendsGoOutOneByOneInOrder(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        val e = room(ArrayDeque(listOf(Reply.Gate(gate, Reply.Json("""{"status":"ok","message_id":2}""")), Reply.Json("""{"status":"ok","message_id":3}"""), Reply.Json("""{"status":"ok","message_id":4}"""))))
        for (text in listOf("하나", "둘", "셋")) {
            e.store.setDraft(text, TEAM_A)
            assertTrue(e.store.send(TEAM_A), text)
        }
        runCurrent()
        assertEquals(listOf("하나"), sendTexts(e))
        assertEquals(listOf("하나", "둘", "셋"), e.store.rows(TEAM_A).drop(1).map { it.body })
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("하나", "둘", "셋"), sendTexts(e))
        assertEquals(3, sendIDs(e).toSet().size)
        assertFalse(e.store.isSending)
        e.h.assertClean()
    }

    // 없으면: 답만 잃고 실은 들어간 글이 두 줄로 보이거나 · 반대로 앞서 보낸 같은 글과 짝지어 못 보낸 글이 조용히 사라진다.
    @Test
    fun aLandedTextLeavesOneRowButAnEarlierTwinDoesNotSwallowIt(): Unit = runTest {
        var pageItems = listOf(msg(1))
        val e = room(ArrayDeque(listOf(Reply.Json("""{"status":"ok","message_id":2}"""), Reply.Offline, Reply.Offline)), { pageItems })
        // 쪽의 시각을 하네스 시계(2026-09-17 14:05 KST)에 맞춘다(짝짓기는 10분 안만 본다).
        fun mine(id: Long) = msg(id, from = me, body = "ㅋㅋ", at = "2026-09-17T05:05:00Z")
        e.store.setDraft("ㅋㅋ", TEAM_A)
        pageItems = listOf(mine(2), msg(1))
        e.store.send(TEAM_A)
        e.store.setDraft("ㅋㅋ", TEAM_A)
        e.store.send(TEAM_A)
        advanceUntilIdle()
        e.store.close(TEAM_A)
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(listOf(false, false, true), e.store.rows(TEAM_A).map { it.sendFailed }, "앞서 보낸 같은 글이 못 보낸 글을 삼켰다")
        pageItems = listOf(mine(3), mine(2), msg(1))
        e.store.loadLatest(TEAM_A)
        advanceUntilIdle()
        assertEquals(listOf(1L, 2L, 3L), e.store.rows(TEAM_A).map { it.messageID }, "실은 들어간 글이 두 줄이다")
        assertEquals(emptyList(), e.store.outgoing)
    }

    // 없으면: 치는 중에 앞 글이 거절되면 치던 글이 덮이거나 앞 글이 사라진다 · 지운 글의 까닭이 남는다.
    @Test
    fun aRefusalWhileTypingKeepsBothTexts(): Unit = runTest {
        val e = room(ArrayDeque(listOf(Reply.Json("""{"status":"flood"}"""))))
        e.store.setDraft("앞 글", TEAM_A)
        e.store.send(TEAM_A)
        e.store.setDraft("치는 중", TEAM_A)
        advanceUntilIdle()
        assertEquals("치는 중", e.store.draft(TEAM_A))
        val row = e.store.rows(TEAM_A).last()
        assertTrue(row.sendFailed && row.body == "앞 글")
        assertEquals("너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요", e.store.notice)
        assertFalse(row.canReport || row.canBlock || row.canReact)
        e.store.discardFailed(row.messageID)
        assertEquals(listOf(1L), e.store.rows(TEAM_A).map { it.messageID })
        assertNull(e.store.notice)
    }

    // 없으면: 200자를 넘는 글을 잘라 보내거나(사람이 쓴 글이 사라짐) · 그대로 서버에 보내 too_long 을 받는다.
    /** 〔판 16 · 12-18 10번〕 처음 불러오기가 실패하면 [다시 시도]가 같은 방을 다시 받는다(방을 나갔다 들어오지 않아도). */
    @Test
    fun aFailedFirstLoadCanBeRetriedInPlace(): Unit = runTest {
        var fail = true
        val e = make(route = { r -> if (r.rpcName == "team_chat_page") (if (fail) Reply.Offline else page(listOf(msg(1)))) else null })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.store.loadFailed)
        assertFalse(e.store.roomLoaded)
        fail = false
        e.store.retryRoom()
        advanceUntilIdle()
        assertFalse(e.store.loadFailed)
        assertTrue(e.store.roomLoaded)
        assertEquals(listOf(1L), e.store.messages.map { it.messageId })
        val calls = e.count("team_chat_page")
        e.store.retryRoom()
        advanceUntilIdle()
        assertEquals(calls, e.count("team_chat_page"), "불러온 뒤에는 아무 일도 없다")
    }

    @Test
    fun overLengthIsBlockedNotTruncated(): Unit = runTest {
        val e = make(route = { r -> if (r.rpcName == "team_chat_page") page(emptyList()) else null })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val long = "가".repeat(201)
        e.store.setDraft(long, TEAM_A)
        assertFalse(e.store.canSend(TEAM_A))
        assertFalse(e.store.send(TEAM_A))
        assertEquals(TeamChatText.tooLong, e.store.notice)
        assertEquals(long, e.store.draft(TEAM_A), "자르지 않는다")
        e.store.setDraft("   ", TEAM_A)
        assertFalse(e.store.send(TEAM_A), "빈 글")
        assertEquals(0, e.count("team_chat_send"))
        e.h.assertClean()
    }

    // 없으면: 그룹에서 내보내진 뒤에도 방이 열려 있고 · 내 그룹 목록이 옛 값으로 남는다.
    @Test
    fun notMemberClosesRoomAndRereadsTeamMine(): Unit = runTest {
        var pageStatus = "ok"
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(1)), status = pageStatus)
                "team_chat_mark_read" -> ok()
                "team_chat_send" -> Reply.Json("""{"status":"not_member"}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val mines = e.count(ServerModeFixtures.TEAM_MINE)
        e.store.setDraft("안녕", TEAM_A)
        e.store.send(TEAM_A)
        advanceUntilIdle()
        assertEquals(TEAM_A, e.store.closedTeamID)
        assertNull(e.store.openTeamID)
        assertEquals(TeamChatText.closedNotMember, e.store.notice)
        assertEquals(mines + 1, e.count(ServerModeFixtures.TEAM_MINE), "team_mine 다시")
        // 쪽 읽기도 같다.
        pageStatus = "not_member"
        e.store.open(TEAM_A)
        assertNull(e.store.closedTeamID, "다시 열면 닫힘 표시를 걷는다")
        advanceUntilIdle()
        assertEquals(TEAM_A, e.store.closedTeamID)
        assertEquals(mines + 2, e.count(ServerModeFixtures.TEAM_MINE))
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 안 읽은 수 · 배지 · 미리보기

    // 없으면: 알림 끈 방(방 · 그룹)의 수가 탭 배지에 더해지거나 · `last` 미리보기가 버려지거나 · 그룹 순서가 서버 순서와 어긋난다.
    @Test
    fun unreadMapPreviewAndMutedRoomsExcludedFromBadge(): Unit = runTest {
        val e = make(
            teamMine = { mine(group(TEAM_A, "가 팀"), group(TEAM_B, "나 팀", chatMuted = true), group(TEAM_C, "다 팀", notifyMuted = true)) },
            route = { r ->
                if (r.rpcName == "team_chat_unread") {
                    Reply.Json(
                        """{"status":"ok","items":[{"team_id":"$TEAM_A","unread":3,"last":{"message_id":9,"from_display_name":"가나","preview":"안녕","created_at":"2026-12-01T00:00:00Z"}},""" +
                            """{"team_id":"$TEAM_B","unread":5,"last":{"message_id":4,"from_display_name":"탈퇴한 사용자","preview":"사진"}},{"team_id":"$TEAM_C","unread":2,"last":null}]}""",
                    )
                } else {
                    null
                }
            },
        )
        e.store.listDidAppear()
        advanceUntilIdle()
        val rooms = e.store.rooms
        assertEquals(listOf(TEAM_A, TEAM_B, TEAM_C), rooms.map { it.teamID })
        assertEquals(listOf(3L, 5L, 2L), rooms.map { it.unread })
        assertEquals(listOf(false, true, true), rooms.map { it.muted })
        assertEquals("가나: 안녕", rooms[0].preview)
        assertEquals("탈퇴한 사용자: 사진", rooms[1].preview, "서버 글자 그대로")
        assertEquals(TeamChatText.emptyPreview, rooms[2].preview)
        assertEquals(3, e.store.badgeCount, "알림 끈 방 둘(5 · 2)은 배지에서 뺀다")
        e.h.assertClean()
    }

    // 없으면: 대화방 절을 연 뒤 앞으로 와서 team_mine 을 다시 읽어도 배지가 옛 team_chat_unread 값에 머문다.
    @Test
    fun newerTeamMineChatUnreadWinsOverOlderUnreadFetch(): Unit = runTest {
        var unreadOnMine = 0
        val e = make(
            teamMine = { mine(group(TEAM_A, "가 팀", chatUnread = unreadOnMine)) },
            route = { r -> if (r.rpcName == "team_chat_unread") Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":4}]}""") else null },
        )
        assertEquals(0, e.store.badgeCount)
        e.store.listDidAppear()
        advanceUntilIdle()
        assertEquals(4, e.store.badgeCount)
        unreadOnMine = 7
        e.groups.refresh()
        advanceUntilIdle()
        assertEquals(7, e.store.badgeCount, "team_mine 이 더 새 값")
        e.h.assertClean()
    }

    // 없으면: 신호가 몰릴 때마다 조회가 나가 실시간 예산(§13-1 #9)을 태우거나, 열린 방이 새 글을 이어 읽지 않는다.
    @Test
    fun realtimeSignalsCoalesceToOneUnreadAndOneRoomRead(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val pages = e.count("team_chat_page")
        repeat(5) { e.store.handleSignal() }
        advanceTimeBy(900)
        runCurrent()
        assertEquals(0, e.count("team_chat_unread"), "1초 창 안에는 아직")
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_unread"))
        assertEquals(pages + 1, e.count("team_chat_page"), "열린 방 이어 읽기 한 번")
        e.store.close(TEAM_A)
        advanceUntilIdle()
        assertEquals(2, e.count("team_chat_unread"), "〔검토〕 방을 나오면 안 읽은 수를 한 번 다시")
        e.store.handleSignal()
        advanceUntilIdle()
        assertEquals(3, e.count("team_chat_unread"))
        assertEquals(pages + 1, e.count("team_chat_page"), "방이 닫혀 있으면 안 읽은 수만")
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 사진

    // 없으면: 사진이 남의 폴더 · 대문자 경로로 올라가 403 · RPC 에 다른 경로가 실림 · 파일 이름과 멱등 키가 갈린다.
    @Test
    fun photoUploadsToTeamFolderThenSendsPhotoRPC(): Unit = runTest {
        val jpeg = ByteArray(1000) { 7 }
        val e = make(route = { r ->
            when {
                r.path.startsWith("/storage/v1/object/team-chat-photos/") -> Reply.Json("{}")
                r.rpcName == "team_chat_send_photo" -> Reply.Json("""{"status":"ok","message_id":5}""")
                r.rpcName == "team_chat_page" -> page(emptyList())
                else -> null
            }
        })
        e.store.photoEncoder = PhotoEncoding { EncodedPhoto(jpeg, 640, 480) }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.preparePhoto(byteArrayOf(1, 2), TEAM_A)
        advanceUntilIdle()
        val draft = e.store.photoDraft(TEAM_A)!!
        assertTrue(e.store.sendPhoto(TEAM_A))
        advanceUntilIdle()
        val path = "$TEAM_A/$me/${draft.id}.jpg"
        val upload = e.h.server.requests.single { it.path.startsWith("/storage/v1/object/team-chat-photos/") }
        assertEquals("/storage/v1/object/team-chat-photos/$path", upload.path)
        assertEquals("POST", upload.method)
        assertFalse(upload.headers.keys.any { it.equals("x-upsert", true) })
        val rpc = e.body(e.last("team_chat_send_photo"))
        assertEquals(setOf("p_team_id", "p_photo_path", "p_width", "p_height", "p_client_message_id"), rpc.keys, "설명 없음 = p_body 키 없음(checkcore §8)")
        assertEquals(path, rpc["p_photo_path"]!!.jsonPrimitive.content)
        assertEquals(draft.id, rpc["p_client_message_id"]!!.jsonPrimitive.content, "파일 이름 = 멱등 키")
        assertNull(e.store.photoDraft(TEAM_A))
        assertEquals(TeamChatPhotoState.loaded, e.store.photoState(path), "내 사진은 받지 않고 올린 바이트로")
        e.h.assertClean()
    }

    // 없으면: 5MB 넘는 사진을 올려 저장소가 끊는 데 왕복을 쓰거나 조용히 사라진다.
    @Test
    fun photoOverFiveMegabytesNeverUploads(): Unit = runTest {
        val e = make(route = { r -> if (r.rpcName == "team_chat_page") page(emptyList()) else null })
        e.store.photoEncoder = PhotoEncoding { EncodedPhoto(ByteArray(5 * 1024 * 1024 + 1), 4000, 3000) }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.preparePhoto(byteArrayOf(1), TEAM_A)
        advanceUntilIdle()
        assertNull(e.store.photoDraft(TEAM_A))
        assertEquals(TeamChatText.photoTooLarge, e.store.notice)
        assertEquals(0, e.h.server.requests.count { it.path.contains("team-chat-photos") })
        e.h.assertClean()
    }

    // 없으면: 사진 올리기 뒤 RPC 가 끊기면 다시 [보내기]가 새 이름으로 또 올려 같은 사진이 두 장 · 서버가 답한 뒤 같은 이름을 다시 써 중복에 먹힌다.
    @Test
    fun photoAmbiguousRpcKeepsNameServerStatusRenewsIt(): Unit = runTest {
        val replies = ArrayDeque(listOf(Reply.Offline, Reply.Json("""{"status":"invalid_photo"}"""), Reply.Json("""{"status":"ok","message_id":5}""")))
        val e = make(route = { r ->
            when {
                r.path.startsWith("/storage/v1/object/team-chat-photos/") -> Reply.Json("{}")
                r.rpcName == "team_chat_send_photo" -> replies.removeFirst()
                r.rpcName == "team_chat_page" -> page(emptyList())
                else -> null
            }
        })
        e.store.photoEncoder = PhotoEncoding { EncodedPhoto(ByteArray(10), 10, 10) }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.preparePhoto(byteArrayOf(1), TEAM_A)
        advanceUntilIdle()
        val first = e.store.photoDraft(TEAM_A)!!.id
        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals(TeamChatText.connection, e.store.notice)
        assertEquals(first, e.store.photoDraft(TEAM_A)?.id, "결과 모름 — 같은 이름")
        assertTrue(e.store.photoDraft(TEAM_A)!!.uploaded)
        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals(1, e.h.server.requests.count { it.path.startsWith("/storage/v1/object/team-chat-photos/") }, "올린 파일은 다시 안 올린다")
        assertEquals(TeamChatText.invalidPhoto, e.store.notice)
        val renewed = e.store.photoDraft(TEAM_A)!!
        assertNotEquals(first, renewed.id, "서버가 답했다 — 새 이름")
        assertFalse(renewed.uploaded)
        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals(2, e.h.server.requests.count { it.path.startsWith("/storage/v1/object/team-chat-photos/") })
        assertNull(e.store.photoDraft(TEAM_A))
        e.h.assertClean()
    }

    // 없으면: 한 시간 60장에 걸려 올리기가 403 이고 RPC 가 invalid_photo + reason rate_limited(계약 §13-7 11-26 · G10)로 답해도 '다시 보내 주세요'가
    // 떠 바로 다시 눌러 같은 거절을 받는다 · 세 기기 공용 'N분 뒤에'(맥 GroupChatPhotoText.rateLimited)와 글자가 갈린다.
    // 〔WP-20 다시 뽑기 3〕 맥과 같은 표: 한도 · 올리기 거절 뒤 사유 없는 옛 서버 답은 둘 다 이름 그대로(올라간 적이 없다 — 같은 이름으로 다시 올린다).
    @Test
    fun photoHourlyLimitSaysWaitNotRetry(): Unit = runTest {
        val replies = ArrayDeque(listOf(
            Reply.Json("""{"status":"invalid_photo","reason":"rate_limited","retry_after_seconds":1200}"""),
            Reply.Json("""{"status":"invalid_photo"}"""),
        ))
        val e = make(route = { r ->
            when {
                r.path.startsWith("/storage/v1/object/team-chat-photos/") -> Reply.Json("""{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}""", 403)
                r.rpcName == "team_chat_send_photo" -> replies.removeFirst()
                r.rpcName == "team_chat_page" -> page(emptyList())
                else -> null
            }
        })
        e.store.photoEncoder = PhotoEncoding { EncodedPhoto(ByteArray(10), 10, 10) }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.preparePhoto(byteArrayOf(1), TEAM_A)
        advanceUntilIdle()
        val first = e.store.photoDraft(TEAM_A)!!.id
        assertTrue(e.store.sendPhoto(TEAM_A))
        advanceUntilIdle()
        assertEquals(TeamChatText.photoRateLimited(1200), e.store.notice)
        assertEquals("한 시간에 보낼 수 있는 사진을 다 보냈어요 · 20분 뒤에 다시 보내 주세요", e.store.notice)
        val kept = assertNotNull(e.store.photoDraft(TEAM_A), "고른 사진은 남는다")
        assertEquals(first, kept.id, "한도 — 이름 그대로(맥 markGroupChatPhotoDraft(uploaded: false))")
        assertFalse(kept.uploaded)
        assertTrue(e.store.sendPhoto(TEAM_A))
        advanceUntilIdle()
        assertEquals(TeamChatText.photoUploadRefused, e.store.notice, "올리기 거절 + 사유 없는 옛 서버 답 — '잠시 뒤에'(맥 photoUploadRefused)")
        assertEquals("사진을 올리지 못했어요 · 잠시 뒤에 보내 주세요", e.store.notice)
        assertEquals(first, e.store.photoDraft(TEAM_A)?.id, "올라간 적이 없다 — 이름 그대로")
        val uploads = e.h.server.requests.filter { it.path.startsWith("/storage/v1/object/team-chat-photos/") }
        assertEquals(listOf("/storage/v1/object/team-chat-photos/$TEAM_A/$me/$first.jpg"), uploads.map { it.path }.distinct(), "같은 이름으로 다시 올렸다")
        assertEquals(2, uploads.size)
        assertEquals(2, e.count("team_chat_send_photo"))
        e.h.assertClean()
    }

    // 없으면: 올린 뒤 서버가 '파일 없음'(missing)이라 해도 새 이름을 지어 같은 사진이 두 장 올라가거나, 이미 다른 글에 붙은 사진(used) · 경로 · 크기
    // 거절에 같은 이름을 다시 써 같은 거절을 받는다. 〔WP-20 다시 뽑기 3〕 맥 handleGroupChatPhotoRefusal(공용 층 6물결) 표 그대로.
    @Test
    fun photoRefusalReasonDecidesSameOrNewName(): Unit = runTest {
        val replies = ArrayDeque(listOf(
            Reply.Json("""{"status":"invalid_photo","reason":"missing"}"""),
            Reply.Json("""{"status":"invalid_photo","reason":"used"}"""),
            Reply.Json("""{"status":"invalid_photo","reason":"bad_size"}"""),
            Reply.Json("""{"status":"ok","message_id":5}"""),
        ))
        val e = make(route = { r ->
            when {
                r.path.startsWith("/storage/v1/object/team-chat-photos/") -> Reply.Json("{}")
                r.rpcName == "team_chat_send_photo" -> replies.removeFirst()
                r.rpcName == "team_chat_page" -> page(emptyList())
                else -> null
            }
        })
        e.store.photoEncoder = PhotoEncoding { EncodedPhoto(ByteArray(10), 10, 10) }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.preparePhoto(byteArrayOf(1), TEAM_A)
        advanceUntilIdle()
        val first = e.store.photoDraft(TEAM_A)!!.id
        fun uploadedPaths() = e.h.server.requests.filter { it.path.startsWith("/storage/v1/object/team-chat-photos/") }.map { it.path }

        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals(TeamChatText.invalidPhoto, e.store.notice)
        val afterMissing = e.store.photoDraft(TEAM_A)!!
        assertEquals(first, afterMissing.id, "missing — 같은 이름으로 다시 올린다")
        assertFalse(afterMissing.uploaded, "다음 [보내기]가 다시 올린다")

        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals(List(2) { "/storage/v1/object/team-chat-photos/$TEAM_A/$me/$first.jpg" }, uploadedPaths(), "missing 뒤엔 같은 경로로 한 번 더 올렸다")
        assertEquals(first, e.body(e.last("team_chat_send_photo"))["p_client_message_id"]!!.jsonPrimitive.content, "같은 키")
        assertEquals(TeamChatText.invalidPhoto, e.store.notice)
        val afterUsed = e.store.photoDraft(TEAM_A)!!
        assertNotEquals(first, afterUsed.id, "used — 새 이름")
        assertFalse(afterUsed.uploaded)

        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals("/storage/v1/object/team-chat-photos/$TEAM_A/$me/${afterUsed.id}.jpg", uploadedPaths().last())
        val afterBadSize = e.store.photoDraft(TEAM_A)!!
        assertNotEquals(afterUsed.id, afterBadSize.id, "bad_size — 새 이름")

        e.store.sendPhoto(TEAM_A)
        advanceUntilIdle()
        assertEquals("/storage/v1/object/team-chat-photos/$TEAM_A/$me/${afterBadSize.id}.jpg", uploadedPaths().last())
        assertNull(e.store.photoDraft(TEAM_A))
        assertEquals(4, e.count("team_chat_send_photo"))
        assertEquals(4, uploadedPaths().size)
        e.h.assertClean()
    }

    // 없으면: 서명 거절(들어오기 전 글 · 차단 사이)이 '다시' 단추로 그려져 누를 때마다 거절을 또 받는다 · 모양 틀린 경로로 서명을 구한다.
    @Test
    fun signRefusalBecomesPlaceholderWithoutRetries(): Unit = runTest {
        val refused = "$TEAM_A/$OTHER/$FILE.jpg"
        val flaky = "$TEAM_A/$OTHER/${FILE.replace('a', 'b')}.jpg"
        var flakyStatus = 500
        val e = make(route = { r ->
            when {
                r.method == "POST" && r.path == "/storage/v1/object/sign/team-chat-photos/$refused" -> Reply.Json("""{"message":"denied"}""", 403)
                r.method == "POST" && r.path == "/storage/v1/object/sign/team-chat-photos/$flaky" ->
                    if (flakyStatus == 500) Reply.Json("""{"message":"boom"}""", 500) else Reply.Json("""{"signedURL":"/object/sign/team-chat-photos/$flaky?token=t"}""")
                r.method == "GET" && r.path == "/storage/v1/object/sign/team-chat-photos/$flaky" -> Reply.Json("JPEG")
                else -> null
            }
        })
        e.store.requestPhoto(refused)
        advanceUntilIdle()
        assertEquals(TeamChatPhotoState.refused, e.store.photoState(refused))
        e.store.retryPhoto(refused)
        e.store.requestPhoto(refused)
        advanceUntilIdle()
        assertEquals(1, e.h.server.requests.count { it.path.endsWith(refused) }, "거절은 다시 묻지 않는다")
        e.store.requestPhoto(flaky)
        advanceUntilIdle()
        assertEquals(TeamChatPhotoState.failed, e.store.photoState(flaky))
        flakyStatus = 200
        e.store.retryPhoto(flaky)
        advanceUntilIdle()
        assertEquals(TeamChatPhotoState.loaded, e.store.photoState(flaky))
        e.store.requestPhoto("$OTHER/$FILE.jpg")
        assertEquals(TeamChatPhotoState.refused, e.store.photoState("$OTHER/$FILE.jpg"), "두 마디(1:1 모양) = 요청 없이 자리")
        assertEquals(0, e.h.server.requests.count { it.path.endsWith("$OTHER/$FILE.jpg") && !it.path.contains(TEAM_A) })
        e.h.assertClean()
    }

    // 없으면: 받는 도중 뒤로 갔다 왔거나 인터넷이 끊겼다 이어져도 그룹 사진이 누를 때까지 '못 보임'이다 — 또는 못 받는 사진을 끝없이 다시 묻는다.
    @Test
    fun interruptedPhotosAreAskedOnceMoreAfterReturn(): Unit = runTest {
        val path = "$TEAM_A/$OTHER/$FILE.jpg"
        val e = make(route = { r ->
            when {
                r.method == "POST" && r.path == "/storage/v1/object/sign/team-chat-photos/$path" -> Reply.Json("""{"message":"boom"}""", 500)
                r.rpcName == "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                else -> null
            }
        })
        fun asks() = e.h.server.requests.count { it.path.endsWith(path) }
        // ① 날고 있는 사이 앱이 앞으로 왔고, 실패는 그 뒤에 온다.
        e.store.requestPhoto(path)
        assertEquals(TeamChatPhotoState.loading, e.store.photoState(path))
        e.store.appDidBecomeActive()
        advanceUntilIdle()
        assertNull(e.store.photoState(path), "보이는 말풍선이 다시 부탁할 수 있어야 한다")
        val one = asks()
        e.store.requestPhoto(path)
        advanceUntilIdle()
        assertEquals(TeamChatPhotoState.failed, e.store.photoState(path), "두 번째도 못 받았으면 실패로 남는다(고리 없음)")
        assertEquals(2 * one, asks())
        // ② 망이 돌아왔다 — 실패만 잊고, 스토어가 혼자 묻지는 않는다.
        e.store.retryInterruptedPhotos()
        advanceUntilIdle()
        assertNull(e.store.photoState(path))
        assertEquals(2 * one, asks())
    }

    // ---------------------------------------------------------------- 줄 모양

    // 없으면: 탈퇴한 사람 글에 빈 이름 · 남의 사진이 서거나, 가린 글 본문이 그대로 보이거나, 사진 없는 사람이 빈 동그라미가 된다.
    @Test
    fun rowsShowDeletedHiddenAndCharacterFallback(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(
                    msg(1, from = null, deleted = true, body = "잘 있어요"),
                    msg(2, hidden = true, body = "나쁜 말"),
                    msg(3, from = me, body = "내 글"),
                    msg(4, body = null, photo = "t1/u1/f1.jpg"),
                ))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val (deleted, hidden, mine, badPhoto) = e.store.rows(TEAM_A)
        assertEquals(TeamChatText.deletedUser, deleted.senderName)
        assertTrue(deleted.isDeletedSender)
        assertNull(deleted.sender, "기본 그림(사진 · 캐릭터 없음)")
        assertTrue(deleted.canReport, "글 id 로 신고는 된다")
        assertFalse(deleted.canBlock)
        assertEquals(TeamChatText.hiddenBody, hidden.body)
        assertFalse(hidden.canReport)
        assertTrue(mine.isMine)
        assertFalse(mine.canReport)
        assertFalse(mine.canBlock)
        assertEquals("fox", hidden.sender?.character, "avatar_url null 이면 캐릭터 · 머리글자(PersonAvatar)")
        assertNull(hidden.sender?.avatarUrl)
        assertTrue(badPhoto.photoUnshowable, "모양 틀린 사진 칸 = '사진을 보여 줄 수 없어요' 자리")
        assertNull(badPhoto.photo)
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 방 알림 끄기 · 신고 · 차단

    // 없으면: 방 알림 끄기가 그룹 전체 알림을 끄거나(notify_muted) · 끈 뒤 team_mine 을 안 읽어 다른 화면이 옛 값을 그린다.
    @Test
    fun muteRoomSetsChatMutedAndRereadsTeamMine(): Unit = runTest {
        var muted = false
        val e = make(
            teamMine = { mine(group(TEAM_A, "가 팀", chatMuted = muted)) },
            route = { r -> if (r.rpcName == "team_set_my_prefs") { muted = true; ok(""","prefs":{"chat_muted":true}""") } else null },
        )
        val mines = e.count(ServerModeFixtures.TEAM_MINE)
        assertFalse(e.store.isRoomMuted(TEAM_A))
        e.store.setRoomMuted(TEAM_A, true)
        advanceUntilIdle()
        assertEquals("""{"p_patch":{"chat_muted":true},"p_team_id":"$TEAM_A"}""", sorted(e.last("team_set_my_prefs").bodyText))
        assertTrue(e.store.isRoomMuted(TEAM_A))
        assertTrue(e.store.isEffectivelyMuted(TEAM_A))
        assertFalse(e.store.isGroupMuted(TEAM_A))
        assertEquals(TeamChatText.mutedNotice, e.store.notice)
        assertEquals(mines + 1, e.count(ServerModeFixtures.TEAM_MINE))
        e.h.assertClean()
    }

    // 없으면: 신고가 1:1 report_content 로 가거나, 글 id · 그룹이 빠져 운영자가 어느 방 글인지 모른다.
    @Test
    fun reportUsesReportTargetTeamChat(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(41)))
                "team_chat_mark_read" -> ok()
                "report_target" -> Reply.Json("""{"status":"ok","report_id":"r1"}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val row = e.store.rows(TEAM_A).single()
        assertFalse(e.store.report(TEAM_A, row, null, ""), "사유 없음")
        assertEquals(0, e.count("report_target"))
        assertTrue(e.store.report(TEAM_A, row, ContentReportReason.spam, "  "))
        assertEquals(
            """{"p_kind":"team_chat","p_reason":"spam","p_ref":"41","p_target_user":"$OTHER","p_team_id":"$TEAM_A"}""",
            sorted(e.last("report_target").bodyText),
        )
        assertEquals(0, e.count("report_content"))
        assertEquals("신고를 받았어요 · 운영자가 확인해요", e.store.notice)
        // 〔다듬기 3〕 직접 적기는 '기타'일 때만 · 200자 넘침은 보내지 않는다.
        assertTrue(e.store.report(TEAM_A, row, ContentReportReason.harassment, "숨은 글"))
        assertFalse("p_detail" in e.last("report_target").bodyText, "'기타'가 아닌데 직접 적기를 실었다")
        assertFalse(e.store.report(TEAM_A, row, ContentReportReason.other, "가".repeat(201)))
        assertEquals(2, e.count("report_target"), "200자를 넘긴 글을 보냈다")
        assertEquals("자세한 내용은 200자까지예요", e.store.notice)
        assertTrue(e.store.report(TEAM_A, row, ContentReportReason.other, " 사진이 이상해요 "))
        assertEquals("사진이 이상해요", kotlinx.serialization.json.Json.parseToJsonElement(e.last("report_target").bodyText).jsonObject["p_detail"]?.jsonPrimitive?.content)
        e.h.assertClean()
    }

    // 〔WP-17 검토〕 없으면: 정지된 계정이 시트를 지나지 않는 길(같은 스토어 문)로 신고를 보낸다 — 시트의 제보 탭 안내와 짝인 스토어 판정.
    // 기준선은 위 reportUsesReportTargetTeamChat(정지 아님 · 같은 글 · 같은 사유면 보낸다).
    @Test
    fun suspendedAccountReportSendsNothing(): Unit = runTest {
        val suspendedBoot = ServerModeFixtures.appBootstrapGroup.replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"욕설\"}")
        assertNotEquals(ServerModeFixtures.appBootstrapGroup, suspendedBoot, "픽스처 모양이 바뀌었다")
        val e = make(bootstrap = suspendedBoot, route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(41)))
                "team_chat_mark_read" -> ok()
                "report_target" -> Reply.Json("""{"status":"ok","report_id":"r1"}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.h.context.serverGate.isSuspended, "시험 조립: 정지여야 한다")
        val row = e.store.rows(TEAM_A).single()
        assertFalse(e.store.report(TEAM_A, row, ContentReportReason.spam, ""))
        advanceUntilIdle()
        assertEquals(0, e.count("report_target"), "정지된 계정이 신고를 보냈다")
        assertEquals(com.yehsung.aingcheck.core.rules.text.BlockReportText.reportSuspended, e.store.notice)
    }

    // 없으면: 차단한 사람 글이 서버 답까지 방에 남거나, 실패해도 감춘 채로 남는다.
    @Test
    fun blockHidesSenderAndReloads(): Unit = runTest {
        var blockReply: Reply = Reply.Json("", 204)
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(1), msg(2, from = me)))
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "block_user" -> blockReply
                else -> null
            }
        })
        val blocked = mutableListOf<String>()
        e.store.onBlocked = { blocked += it }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val pages = e.count("team_chat_page")
        assertTrue(e.store.block(TEAM_A, OTHER.uppercase(), "가나"))
        assertEquals(listOf(2L), e.store.rows(TEAM_A).map { it.messageID }, "곧바로 감춘다")
        advanceUntilIdle()
        assertEquals(1, e.count("block_user"))
        assertEquals(pages + 1, e.count("team_chat_page"), "서버가 차단 사이 글을 뺀 첫 쪽")
        assertEquals(TeamChatText.blocked("가나"), e.store.notice)
        assertEquals(listOf(OTHER), blocked, "〔검토〕 서버가 받은 뒤 한 번 · 소문자 — 조립이 1:1 차단 숨김에 잇는다")
        assertFalse(e.store.block(TEAM_A, me, "나"), "나 자신은 차단하지 않는다")
        // 실패하면 알리지 않는다(1:1 쪽을 걷지 않는다).
        blockReply = Reply.serverDown
        assertTrue(e.store.block(TEAM_A, THIRD, "다라"))
        advanceUntilIdle()
        assertEquals(listOf(OTHER), blocked)
        e.h.assertClean()
    }

    // 〔다음 판 · 카톡 꼴〕 없으면: 화면이 묶음 규칙을 거치지 않은 줄을 받거나, 차단으로 사이 글이 빠져도 앞뒤 같은 사람 말이 따로 얼굴을 세운다.
    @Test
    fun rowsAreArrangedAfterHidingBlockedSender(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(1), msg(2, from = THIRD), msg(3)))
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "block_user" -> Reply.Json("", 204)
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val before = e.store.rows(TEAM_A)
        assertEquals(listOf(true, true, true), before.map { it.showsSender })
        assertEquals(listOf("09:00", "09:00", "09:00"), before.map { it.timeText }, "말한 사람이 바뀌면 같은 분이어도 시각을 찍는다")
        assertTrue(e.store.block(TEAM_A, THIRD, "다라"))
        for (rows in listOf(e.store.rows(TEAM_A), run { advanceUntilIdle(); e.store.rows(TEAM_A) })) {
            assertEquals(listOf(1L, 3L), rows.map { it.messageID })
            assertEquals(listOf(true, false), rows.map { it.showsSender }, "가운데 사람이 빠지면 앞뒤 같은 사람 말은 한 묶음")
            assertEquals(listOf(null, "09:00"), rows.map { it.timeText })
        }
        e.h.assertClean()
    }

    // 〔다음 판 · 아잉이 이모티콘 #d_BsLT4asPOLPq〕 없으면: 이모티콘이 1:1 과 다른 글자로 나가거나 · 쓰던 초안이 지워지거나 · 보내는 중에 두 번 나가거나 ·
    // 결과를 모르는 실패 뒤 새 id 로 다시 보내 두 통이 된다.
    @Test
    fun stickerSendsTokenKeepsDraftAndStaysWhenUnanswered(): Unit = runTest {
        val replies = ArrayDeque(listOf(Reply.Offline, Reply.Offline, Reply.Json("""{"status":"ok","message_id":2}""")))
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_send" -> replies.removeFirst()
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        assertFalse(e.store.sendSticker(AingSticker.joy, TEAM_A), "방이 안 열렸으면 보내지 않는다")
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.setDraft("쓰던 글", TEAM_A)
        assertTrue(e.store.canSendSticker(TEAM_A))
        assertTrue(e.store.sendSticker(AingSticker.joy, TEAM_A))
        assertFalse(e.store.canSendSticker(TEAM_A), "보내는 중")
        assertFalse(e.store.sendSticker(AingSticker.heart, TEAM_A), "보내는 중엔 요청 없이 거짓")
        advanceUntilIdle()
        assertTrue(e.store.resendFailed(e.store.outgoing.single().localID), "보내지 못한 이모티콘이 사라졌다")
        advanceUntilIdle()
        val sends = e.h.server.requests.filter { it.rpcName == "team_chat_send" }.map { e.body(it) }
        assertEquals(List(3) { "[아잉:기쁨]" }, sends.map { it["p_body"]!!.jsonPrimitive.content }, "1:1 과 같은 토큰 글자")
        assertEquals(1, sends.map { it["p_client_message_id"]!!.jsonPrimitive.content }.toSet().size, "결과 모를 실패 뒤 같은 이모티콘 = 같은 id")
        assertEquals("쓰던 글", e.store.draft(TEAM_A), "입력칸 초안은 그대로")
        assertEquals(emptyList(), e.store.outgoing)
        assertNull(e.store.notice)
        e.h.assertClean()
    }

    // 〔다음 판 · 메시지 목록 대화방 줄〕 없으면: 대화방 줄에 마지막 글 시각이 없거나(1:1 줄과 다름) · 이모티콘 미리보기가 '[아잉:하트]' 날것으로 보인다.
    @Test
    fun roomRowShowsLastTimeAndStickerPreview(): Unit = runTest {
        var lastAt = "2026-09-17T04:58:00Z" // 데모 시계 2026-09-17 14:05 KST 의 같은 날 13:58
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_unread" -> Reply.Json(
                    """{"status":"ok","items":[{"team_id":"$TEAM_A","unread":2,"last":{"message_id":9,"from_display_name":"가나","preview":"[아잉:하트]","created_at":"$lastAt"}}]}""",
                )
                else -> null
            }
        })
        e.store.listDidAppear()
        advanceUntilIdle()
        val row = e.store.rooms.single()
        assertEquals("가나: 아잉이 하트", row.preview)
        assertEquals("13:58", row.timeText)
        lastAt = "2026-09-16T04:58:00Z"
        e.store.listDidAppear()
        advanceUntilIdle()
        assertEquals("어제", e.store.rooms.single().timeText, "1:1 목록과 같은 글꼴(오늘 시:분 · 어제 · 날짜)")
    }

    // 〔판 14 · F16〕 없으면: 그룹 대화방 줄이 1:1 목록과 다른 규칙으로 시각을 쓴다 — 지난해 글에 해가 안 붙거나(9월 16일이 올해처럼) · 기기 시계가 느려
    // 글 시각이 내일 날짜로 오면 날짜가 서거나 · 올해 지난 날이 'N일 전'으로 선다(세 기기 공용 정답표 Tests/checkTests/Fixtures/chat-list-time/cases.tsv).
    @Test
    fun roomRowTimeFollowsTheSharedListRule(): Unit = runTest {
        var lastAt = ""
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_unread" -> Reply.Json(
                    """{"status":"ok","items":[{"team_id":"$TEAM_A","unread":1,"last":{"message_id":9,"from_display_name":"가나","preview":"안녕","created_at":"$lastAt"}}]}""",
                )
                else -> null
            }
        })
        // 데모 시계 2026-09-17 14:05 KST.
        for ((at, want) in listOf(
            "2026-09-17T15:30:00Z" to "00:30", // 한국 시각 9월 18일 00:30 — 기기 시계가 느려 앞선 글: 오늘 시각
            "2026-09-10T04:58:00Z" to "9월 10일", // 올해 지난 날
            "2025-09-16T04:58:00Z" to "2025. 9. 16.", // 지난해 — 해 붙임
            "2025-12-31T15:00:00Z" to "1월 1일", // 한국 시각 2026-01-01 00:00 — 올해 첫날(세계 표준시로는 지난해)
            "2025-12-31T14:59:59Z" to "2025. 12. 31.", // 한국 시각 2025-12-31 23:59:59 — 지난해 마지막 1초
        )) {
            lastAt = at
            e.store.listDidAppear()
            advanceUntilIdle()
            assertEquals(want, e.store.rooms.single().timeText, at)
        }
    }

    // 〔다음 판 · 아이폰 [모두 읽음]〕 없으면: 메시지 탭 [모두 읽음]이 대화방을 못 읽음으로 두거나 · 안 읽은 게 없는 방까지 부르거나 · 같은 커서를 두 번 보내거나 ·
    // 서버가 거절해도 0 으로 남아 안 읽은 글이 사라진다. 내 글 미리보기는 '나: …' · 줄에 인원.
    @Test
    fun markAllRoomsReadMovesUnreadRoomsToTheirLastMessage(): Unit = runTest {
        var unread = """{"status":"ok","items":[{"team_id":"$TEAM_A","unread":2,"last":{"message_id":9,"from_display_name":"가나","preview":"안녕","mine":true}},""" +
            """{"team_id":"$TEAM_B","unread":0,"last":{"message_id":4,"from_display_name":"다라","preview":"끝"}}]}"""
        var markReply: Reply = ok()
        val e = make(teamMine = { mine(group(TEAM_A, "우리 팀"), group(TEAM_B, "둘째")) }, route = { r ->
            when (r.rpcName) {
                "team_chat_unread" -> Reply.Json(unread)
                "team_chat_mark_read" -> markReply
                else -> null
            }
        })
        e.store.listDidAppear()
        advanceUntilIdle()
        assertEquals("나: 안녕", e.store.rooms[0].preview)
        assertEquals(3L, e.store.rooms[0].memberCount)
        assertEquals(1, e.store.markAllRoomsRead())
        assertEquals(listOf(0L, 0L), e.store.rooms.map { it.unread }, "곧바로 0")
        advanceUntilIdle()
        assertEquals(1, e.count("team_chat_mark_read"), "안 읽은 게 없는 방은 부르지 않는다")
        val body = e.body(e.last("team_chat_mark_read"))
        assertEquals(TEAM_A, body["p_team_id"]!!.jsonPrimitive.content)
        assertEquals("9", body["p_up_to"]!!.jsonPrimitive.content, "그 방 마지막 글까지")
        assertEquals(0, e.store.markAllRoomsRead(), "같은 커서를 두 번 보내지 않는다")
        // 새 글 하나 · 서버가 거절 → 커서를 되돌리고 안 읽은 수를 다시 묻는다(1 이 돌아온다).
        unread = """{"status":"ok","items":[{"team_id":"$TEAM_A","unread":1,"last":{"message_id":10,"from_display_name":"가나","preview":"또"}}]}"""
        markReply = Reply.serverDown
        e.store.listDidAppear()
        advanceUntilIdle()
        val unreadCalls = e.count("team_chat_unread")
        assertEquals(1, e.store.markAllRoomsRead())
        assertEquals(0L, e.store.rooms[0].unread)
        advanceUntilIdle()
        assertEquals(unreadCalls + 1, e.count("team_chat_unread"), "실패하면 다시 센다")
        assertEquals(1L, e.store.rooms[0].unread)
        assertEquals("가나: 또", e.store.rooms[0].preview)
    }

    // ---------------------------------------------------------------- 그물 · 로그아웃

    // 없으면: 대화방 표를 직접 GET 해(정책 0 → 빈 배열 · 켜는 날 회수) 화면이 비거나 금지 호출 그물에 걸린다.
    @Test
    fun noDirectTableReadsAndResetClearsEverything(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(listOf(msg(1)), next = 1)
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":2}]}""")
                else -> null
            }
        })
        e.store.listDidAppear()
        e.store.open(TEAM_A)
        e.store.setDraft("남은 글", TEAM_A)
        advanceUntilIdle()
        assertEquals(0, e.h.server.requests.count { it.path.startsWith("/rest/v1/team_chat_") }, "team_chat_messages · team_chat_reads 직접 GET 0")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(e.h.server.requests, TestServerMode.group))
        e.store.reset()
        assertNull(e.store.openTeamID)
        assertEquals(emptyList(), e.store.messages)
        assertEquals(emptyMap(), e.store.unreadItems)
        assertEquals("", e.store.draft(TEAM_A))
        assertNull(e.store.nextBefore)
        assertNull(e.store.notice)
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 〔검토〕 겹침 · 수명 · 계정

    // 없으면: 이전 쪽 읽기가 도는 사이 첫 쪽이 빈 구간으로 새로 서면, 늦게 온 옛 쪽이 새 첫 쪽 앞에 붙고 커서가 옛 쪽 것(null)으로 바뀌어
    // 그 사이 글(6~97)이 영영 안 보인다(실시간 · 보낸 뒤 첫 쪽과 위로 올리기가 겹칠 때).
    @Test
    fun olderPageInFlightDuringGapResetIsDropped(): Unit = runTest {
        val olderGate = kotlinx.coroutines.CompletableDeferred<Unit>()
        var latest = listOf(msg(5), msg(4), msg(3))
        var latestNext: Long? = 3
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" ->
                    if (r.bodyText.contains("p_before")) Reply.Gate(olderGate, page(listOf(msg(2), msg(1)), next = null)) else page(latest, next = latestNext)
                "team_chat_mark_read" -> ok()
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(3L, e.store.nextBefore)
        e.store.loadOlder(TEAM_A)
        runCurrent()
        assertTrue(e.store.isLoadingOlder, "옛 커서(3)로 이전 쪽이 도는 중")
        latest = listOf(msg(100), msg(99), msg(98))
        latestNext = 98
        e.store.loadLatest(TEAM_A)
        runCurrent()
        assertEquals(listOf(98L, 99L, 100L), e.store.messages.map { it.messageId }, "빈 구간 — 첫 쪽으로 새로 선다")
        assertEquals(98L, e.store.nextBefore)
        assertFalse(e.store.isLoadingOlder)
        olderGate.complete(Unit)
        runCurrent()
        assertEquals(listOf(98L, 99L, 100L), e.store.messages.map { it.messageId }, "옛 커서의 쪽은 버린다(구멍 없음)")
        assertEquals(98L, e.store.nextBefore, "커서는 새 첫 쪽의 것")
        assertNotNull(e.store.loadOlder(TEAM_A), "새 커서로 다시 올릴 수 있다")
        runCurrent()
        assertEquals(JsonPrimitive(98), e.body(e.last("team_chat_page"))["p_before"])
        e.h.assertClean()
    }

    // 없으면: 지금 탭 카드 · 그룹 화면에서 연 방을 읽고 나와도, 그 사이 다시 읽은 team_mine 의 읽기 전 chat_unread 가 '더 새 값'으로 남아
    // 메시지 탭 배지가 다음 목록 열기까지 옛 수에 머문다.
    @Test
    fun leavingARoomRereadsUnreadSoTheBadgeDropsAfterReading(): Unit = runTest {
        var serverUnread = 4
        var mineUnread = 4
        val e = make(
            teamMine = { mine(group(TEAM_A, "가 팀", chatUnread = mineUnread)) },
            route = { r ->
                when (r.rpcName) {
                    "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":$serverUnread}]}""")
                    "team_chat_page" -> page(listOf(msg(9)))
                    "team_chat_mark_read" -> {
                        serverUnread = 0
                        ok()
                    }
                    else -> null
                }
            },
        )
        e.store.listDidAppear()
        advanceUntilIdle()
        assertEquals(4, e.store.badgeCount)
        // 새 글 하나 — 앞으로 와서 team_mine 을 다시 읽었다(그 값이 더 새 값).
        mineUnread = 5
        serverUnread = 5
        e.groups.refresh()
        advanceUntilIdle()
        assertEquals(5, e.store.badgeCount, "team_mine 이 더 새 값(읽기 전)")
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(0, e.store.badgeCount, "열린 방은 0")
        e.store.close(TEAM_A)
        advanceUntilIdle()
        assertEquals(0, e.store.badgeCount, "읽고 나오면 0 — team_mine 의 읽기 전 값(5)으로 돌아가지 않는다")
        e.h.assertClean()
    }

    // 없으면: 뒤에 있는 동안(실시간 끊김) 온 글이 앞으로 와도 배지 · 열린 방에 안 붙는다 · 앞으로 옴 · 로그인 · 목록이 한 순간에 겹치면 세 번 묻는다.
    @Test
    fun foregroundRereadsUnreadAndOpenRoomOnce(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val pages = e.count("team_chat_page")
        val unreads = e.count("team_chat_unread")
        e.store.appDidBecomeActive()
        e.store.sessionDidSignIn()
        e.store.listDidAppear()
        advanceUntilIdle()
        assertEquals(unreads + 1, e.count("team_chat_unread"), "겹친 부름은 한 번")
        assertEquals(pages + 1, e.count("team_chat_page"), "열린 방 첫 쪽 이어 읽기")
        e.h.assertClean()
    }

    // 없으면: 로그아웃 사슬을 거치지 않고 다른 계정으로 바꿔 타면(같은 그룹) 앞 계정의 `last` 미리보기가 다음 사람 줄에 보이고, 앞 계정의 읽음 커서
    // 때문에 다음 사람이 방을 열어도 mark_read 가 안 나가 안 읽은 수가 영영 남는다.
    @Test
    fun accountSwitchWithoutSignOutDropsThePreviousOwnersValues(): Unit = runTest {
        var firstOwner = true
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_unread" ->
                    if (firstOwner) {
                        Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":2,"last":{"message_id":9,"from_display_name":"가나","preview":"비밀"}}]}""")
                    } else {
                        Reply.Json("""{"status":"ok","items":[{"team_id":"$TEAM_A","unread":1,"last":null}]}""")
                    }
                "team_chat_page" -> page(listOf(msg(9)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.listDidAppear()
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals("가나: 비밀", e.store.rooms.single().preview)
        val marks = e.count("team_chat_mark_read")
        firstOwner = false
        e.h.signInAs(SECOND_USER)
        assertEquals(TeamChatText.emptyPreview, e.store.rooms.single().preview, "앞 계정의 미리보기가 새지 않는다")
        assertEquals(emptyList(), e.store.rows(TEAM_A), "앞 계정의 글도 그리지 않는다")
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(marks + 1, e.count("team_chat_mark_read"), "다음 사람의 읽음 커서는 새로 — 같은 id 라도 보낸다")
        e.h.assertClean()
    }

    private fun sorted(body: String): String {
        fun canon(e: kotlinx.serialization.json.JsonElement): kotlinx.serialization.json.JsonElement = when (e) {
            is JsonObject -> JsonObject(e.entries.sortedBy { it.key }.associate { it.key to canon(it.value) })
            else -> e
        }
        return canon(SwiftJson.parse(body)).toString()
    }

    // ---------------------------------------------------------------- 〔판 13 · 멘션〕 MENTION-contract.md · #d_KTgASmLvh9MM

    private fun boardMember(id: String, name: String?): String =
        """{"user_id":"$id","display_name":${name?.let { "\"$it\"" } ?: "null"},"avatar_url":null,"character":"fox","status_message":null,""" +
            """"role":"member","center":null,"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false}}"""

    private fun board(vararg members: String): Reply = Reply.Json(
        """{"status":"ok","team":{"team_id":"$TEAM_A","name":"우리 팀","weekly_goal_hours":40,"member_count":${members.size},"my_role":"member"},""" +
            """"members":[${members.joinToString(",")}]}""",
    )

    // 없으면: 고른 사람이 p_mentions 로 안 가 불린 사람에게 알림이 없거나 · 손으로 친 '@이름' · 지운 이름까지 불리거나 · 멘션 없는 글에도 새 키가 실려
    //   옛 서버(함수 서명 없음 → 404)에서 모든 글 보내기가 깨진다 · 보낸 뒤 고른 사람이 다음 글로 새어 나간다.
    @Test
    fun sendCarriesPickedMentionsOnlyAndForgetsThemAfterOk(): Unit = runTest {
        var next = 1L
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_status_board" -> board(boardMember(me, "나"), boardMember(OTHER, "가나"), boardMember(THIRD, "민트"))
                "team_chat_send" -> Reply.Json("""{"status":"ok","message_id":${++next},"mentions":[{"user_id":"$OTHER","start":0,"length":3}]}""")
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.loadMentionRoster(TEAM_A)
        advanceUntilIdle()
        assertEquals(listOf("가나", "민트"), e.store.mentionCandidates(TEAM_A, "").map { it.name }, "나는 뺀다")
        val gana = e.store.mentionCandidates(TEAM_A, "가").single()
        assertTrue(e.store.pickMention(TEAM_A, gana, "@가"))
        e.store.setDraft("@가나 회의해요 @민트", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        val sent = e.body(e.last("team_chat_send"))
        assertEquals(kotlinx.serialization.json.JsonArray(listOf(JsonPrimitive(OTHER))), sent["p_mentions"], "고른 사람만(손으로 친 '@민트'는 글자로만)")
        assertEquals("", e.store.draft(TEAM_A))
        assertEquals(emptyList(), e.store.pickedMentionsIn(TEAM_A), "보낸 뒤 고른 사람을 비운다")
        assertNull(e.store.notice)

        e.store.setDraft("@가나 또", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        assertFalse("p_mentions" in e.body(e.last("team_chat_send")), "고르지 않았으면 키 없음 — 예전 바이트")

        assertTrue(e.store.pickMention(TEAM_A, gana, ""))
        e.store.setDraft("이름을 지웠어요", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        assertFalse("p_mentions" in e.body(e.last("team_chat_send")), "고른 뒤 '@가나' 를 지웠으면 싣지 않는다")
        assertEquals(1, e.count("team_status_board"))
        e.h.assertClean()
    }

    // 없으면: 서버가 too_many_mentions 로 거절하면 일반 실패 글이 뜨고(무엇을 고칠지 모름) · 11번째 사람을 고를 수 있어 글 전체가 거절된다.
    @Test
    fun tooManyMentionsSaysTheLimitAndPickingStopsAtTen(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_send" -> Reply.Json("""{"status":"too_many_mentions","max_mentions":10}""")
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        var body = ""
        for (i in 0 until 10) {
            val c = TeamChatMentionCandidate("u-$i", "사람$i", null, null)
            assertTrue(e.store.pickMention(TEAM_A, c, body), "$i 번째")
            body += "@사람$i "
        }
        assertFalse(e.store.pickMention(TEAM_A, TeamChatMentionCandidate("u-new", "새사람", null, null), body), "11번째 새 사람은 안 된다")
        assertEquals(TeamChatText.tooManyMentions, e.store.notice)
        assertTrue(e.store.pickMention(TEAM_A, TeamChatMentionCandidate("u-3", "사람3", null, null), body), "이미 부른 사람은 된다")
        e.store.setDraft(body.trim(), TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        assertEquals(10, (e.body(e.last("team_chat_send"))["p_mentions"] as kotlinx.serialization.json.JsonArray).size)
        assertEquals(TeamChatText.tooManyMentions, e.store.notice, "서버 거절 글")
        assertEquals(body.trim(), e.store.draft(TEAM_A), "거절이면 글이 남는다")
        assertEquals(10, e.store.pickedMentionsIn(TEAM_A).size, "고른 사람도 남는다")
        e.h.assertClean()
    }

    // 없으면: '@' 를 칠 때마다 명단을 다시 받거나(80명 방) · 그룹원이 바뀌어도(실시간 team 신호) 옛 명단이 남거나 · 방 밖에서 · 문이 닫혀도 부른다 ·
    //   차단한 사람이 목록에 뜬다(계약 §5).
    @Test
    fun rosterLoadsOnceRefreshesAfterGroupsChangeAndHidesBlocked(): Unit = runTest {
        var members = listOf(boardMember(OTHER, "가나"), boardMember(THIRD, "민트"))
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_status_board" -> board(*members.toTypedArray())
                "team_chat_page" -> page(listOf(msg(1)))
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        assertNull(e.store.loadMentionRoster(TEAM_A), "방이 열리지 않았으면 부르지 않는다")
        advanceUntilIdle()
        assertEquals(0, e.count("team_status_board"))
        var blockLoads = 0
        e.store.loadBlockedPeers = { blockLoads += 1 }
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.loadMentionRoster(TEAM_A)
        e.store.loadMentionRoster(TEAM_A)
        advanceUntilIdle()
        e.store.loadMentionRoster(TEAM_A)
        advanceUntilIdle()
        assertEquals(1, e.count("team_status_board"), "한 방문에 한 번")
        assertTrue(blockLoads >= 1, "차단 목록도 받게 한다")
        e.store.blockedPeerIDs = { setOf(THIRD.uppercase()) }
        assertEquals(listOf("가나"), e.store.mentionCandidates(TEAM_A, "").map { it.name }, "차단한 사람은 뺀다")
        members = listOf(boardMember(OTHER, "가나"), boardMember(SECOND_USER, "새 사람"))
        e.store.teamMembersMayHaveChanged()
        assertEquals(emptyList(), e.store.mentionCandidates(TEAM_A, ""), "실시간 team 신호 — 옛 명단을 버린다")
        e.store.loadMentionRoster(TEAM_A)
        advanceUntilIdle()
        assertEquals(2, e.count("team_status_board"), "신호 뒤 다음 '@' 에서 다시")
        assertEquals(listOf("가나", "새 사람"), e.store.mentionCandidates(TEAM_A, "").map { it.name })
        e.store.close(TEAM_A)
        e.store.open(TEAM_A)
        advanceUntilIdle()
        e.store.loadMentionRoster(TEAM_A)
        advanceUntilIdle()
        assertEquals(3, e.count("team_status_board"), "방을 다시 열면 새로(별명이 바뀌었을 수 있다)")
        e.store.block(TEAM_A, OTHER, "가나")
        assertEquals(listOf("새 사람"), e.store.mentionCandidates(TEAM_A, "").map { it.name }, "이 방에서 막 차단한 사람도 뺀다")
        e.store.reset()
        assertEquals(emptyMap(), e.store.mentionRoster)
        assertEquals(emptyMap(), e.store.pickedMentions)
    }

    // 없으면: 서버가 준 부른 자리 · 나를 부른 글이 줄에 안 실려 강조 · 노란 테두리가 안 서거나, 가린 글 · 내 글에 테두리가 선다.
    @Test
    fun rowsCarryValidMentionsAndMentionsMe(): Unit = runTest {
        val sender = """{"user_id":"$OTHER","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val mine = """{"user_id":"$me","display_name":"나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val items = listOf(
            """{"message_id":1,"from":$sender,"body":"@나 회의","mentions":[{"user_id":"$me","start":0,"length":2},{"user_id":"x","start":40,"length":2}],"mentions_me":true,"hidden":false}""",
            """{"message_id":2,"from":$sender,"body":"가린 글","mentions":[{"user_id":"$me","start":0,"length":2}],"mentions_me":true,"hidden":true}""",
            """{"message_id":3,"from":$mine,"body":"@가나 안녕","mentions":[{"user_id":"$OTHER","start":0,"length":3}],"mentions_me":true}""",
            """{"message_id":4,"from":$sender,"body":"옛 서버 글"}""",
        )
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(items)
                "team_chat_mark_read" -> ok()
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val rows = e.store.rows(TEAM_A).associateBy { it.messageID }
        assertEquals(listOf(me), rows.getValue(1).mentions.map { it.userId }, "본문 밖 자리는 버린다")
        assertTrue(rows.getValue(1).mentionsMe)
        assertEquals(emptyList(), rows.getValue(2).mentions, "가린 글은 칠하지 않는다")
        assertFalse(rows.getValue(2).mentionsMe)
        assertEquals(listOf(OTHER), rows.getValue(3).mentions.map { it.userId })
        assertFalse(rows.getValue(3).mentionsMe, "내 글엔 테두리 없음")
        assertEquals(emptyList(), rows.getValue(4).mentions)
        assertFalse(rows.getValue(4).mentionsMe)
        e.h.assertClean()
    }

    // 없으면: 알림 끈 방에서 나를 부른 글이 와도 목록 줄에 아무 표시가 없거나 · 읽은 뒤에도 '@' 가 남는다.
    @Test
    fun roomRowsShowUnreadMentionsEvenWhenMuted(): Unit = runTest {
        var unread = """[{"team_id":"$TEAM_A","unread":3,"mentions_unread":2},{"team_id":"$TEAM_B","unread":1,"mentions_unread":5,"muted":true},""" +
            """{"team_id":"$TEAM_C","unread":4}]"""
        val e = make(
            teamMine = { mine(group(TEAM_A, "에이"), group(TEAM_B, "비", chatMuted = true), group(TEAM_C, "씨")) },
            route = { r ->
                when (r.rpcName) {
                    "team_chat_unread" -> Reply.Json("""{"status":"ok","items":$unread}""")
                    else -> null
                }
            },
        )
        e.groups.refresh()
        advanceUntilIdle()
        e.store.listDidAppear()
        advanceUntilIdle()
        val rooms = e.store.rooms.associateBy { it.teamID }
        assertEquals(2L, rooms.getValue(TEAM_A).mentionsUnread)
        assertEquals(1L, rooms.getValue(TEAM_B).mentionsUnread, "알림 끈 방도 · 안 읽은 수를 넘지 않는다")
        assertEquals(0L, rooms.getValue(TEAM_C).mentionsUnread, "옛 서버(칸 없음)")
        unread = """[{"team_id":"$TEAM_A","unread":0,"mentions_unread":2}]"""
        e.store.refreshUnread()
        advanceUntilIdle()
        assertEquals(0L, e.store.rooms.first { it.teamID == TEAM_A }.mentionsUnread, "다 읽었으면 없다")
        e.h.assertClean()
    }

    private companion object {
        const val TEAM_A = "11111111-1111-4111-8111-111111111111"
        const val TEAM_B = "aaaaaaaa-1111-4111-8111-111111111111"
        const val TEAM_C = "cccccccc-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
        const val THIRD = "33333333-3333-4333-8333-333333333333"
        const val SECOND_USER = "44444444-4444-4444-8444-444444444444"
        const val FILE = "abcdef12-3456-4789-8abc-def012345678"
    }
}
