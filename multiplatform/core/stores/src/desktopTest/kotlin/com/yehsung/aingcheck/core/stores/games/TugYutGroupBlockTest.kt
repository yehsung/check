// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §6-1 · CHANGE-1211 §5 · §6(v2)
// 〔판 14 · 윷놀이 · 줄다리기 합침 · GGL v2〕 두 게임도 그룹 게임 잠그기의 같은 문을 지난다(두 스토어 코드는 판 14 에서 손대지 않는다 — 글 · 고리만 바뀐다):
// 로비 사람 줄 `game_blocked`(맨 뒤 · '이 게임 못 함' · 신청 · 부르기 막음) · 서버 거절(그룹 이름을 붙이고 다시 읽기 · 옛 이름 target_game_blocked 도 같은 글) ·
// 컴퓨터 연습판은 막지 않는다(v2). 고리가 없으면(Windows · 옛 조립) 이름 없는 한 줄.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TugRPCStatus
import com.yehsung.aingcheck.core.wire.games.YutLobbyResponse
import com.yehsung.aingcheck.core.wire.games.YutRPCStatus
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val ME = "00000000-0000-4000-8000-000000000001"
private const val A = "00000000-0000-4000-8000-00000000000a"
private const val B = "00000000-0000-4000-8000-00000000000b"
private const val C = "00000000-0000-4000-8000-00000000000c"
private const val REASON = "구름 그룹 사람끼리는 할 수 없는 게임이에요"

@OptIn(ExperimentalCoroutinesApi::class)
class TugYutGroupBlockTest {
    private class Hook(var reason: String?) : GameBlockHook {
        var refused = 0
        val asked = mutableListOf<String>()
        override fun reason(key: String): String? { asked += key; return reason }
        override fun serverRefused() { refused += 1 }
    }

    private fun TestScope.tug(): Pair<TugStore, DuelStubServer> {
        val server = DuelStubServer(this)
        val clock = { SwiftDate(1_800_000_000.0) }
        val store = TugStore(FakeDuelHost(server.service(clock), ME, AppConfig(duelsEnabled = true), clock), storeScope(), clock)
        store.loopStepSeconds = 3_600.0
        store.outgoingPollSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.makeFrameChannel = { null }
        store.uptime = { 100.0 }
        return store to server
    }

    private fun TestScope.yut(): Pair<YutStore, DuelStubServer> {
        val server = DuelStubServer(this)
        val clock = { SwiftDate(1_795_627_290.0) }
        val store = YutStore(FakeDuelHost(server.service(clock), ME, AppConfig(duelsEnabled = false), clock), storeScope(), clock)
        store.pollStepSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.practiceDelaySeconds = 3_600.0
        return store to server
    }

    // 서버 로비 차례: 막힌 A 가 맨 앞에 와도 앱은 맨 뒤로 보낸다.
    private val tugLobby = """{"status":"ok","stakes":[3,5,10],"me":{"ruby_balance":30},"users":[
        {"id":"$A","display_name":"막힌 사람","capable":true,"in_match":false,"game_blocked":true},
        {"id":"$B","display_name":"보통 사람","capable":true,"in_match":false,"game_blocked":false},
        {"id":"$C","display_name":"옛 서버 사람","capable":true,"in_match":false}]}"""

    private val yutLobby = """{"status":"ok","me":{},"users":[
        {"user_id":"$A","display_name":"막힌 사람","capable":true,"game_blocked":true},
        {"user_id":"$B","display_name":"보통 사람","capable":true}]}"""

    // 없으면: 줄다리기 로비에서 그룹이 막은 사람에게 신청 단추가 켜져 서버 거절만 받거나, 막힌 사람이 맨 앞에 서서 고를 사람을 가린다.
    @Test
    fun tugLobbyPutsBlockedPeopleLastAndUnchallengeable() = runTest {
        val (store, server) = tug()
        server.respondWith("tug_lobby") { _, _ -> StubReply.Json(tugLobby) }
        store.refreshLobby()
        settle()
        assertEquals(listOf(B, C, A), store.visibleUsers.map { it.id }, "막힌 사람은 빼지 않고 맨 뒤 · 나머지는 서버 차례")
        val blocked = store.visibleUsers.last()
        assertFalse(blocked.canBeChallenged)
        assertEquals(GameBlockText.lobbyUserBlocked, TugNoticeText.userStatus(blocked))
        assertTrue(store.visibleUsers.first().canBeChallenged)
        assertTrue(store.visibleUsers[1].canBeChallenged, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
    }

    // 없으면: 윷놀이 방장이 그룹이 막은 사람을 부를 수 있어 보이거나 맨 앞에 선다.
    @Test
    fun yutLobbyMarksBlockedPeopleAndSortsThemLast() = runTest {
        val wire = SwiftJson.decode(YutLobbyResponse.serializer(), yutLobby)
        assertEquals(true, wire.users!!.first().gameBlocked)
        assertNull(wire.users!!.last().gameBlocked)
        val (store, server) = yut()
        server.respondWith("yut_lobby") { _, _ -> StubReply.Json(yutLobby) }
        store.refreshLobby()
        settle()
        assertEquals(listOf(B, A), store.visibleUsers.map { it.userId })
        assertEquals(GameBlockText.lobbyUserBlocked, YutNoticeText.userStatus(store.visibleUsers.last()))
        assertFalse(store.visibleUsers.last().canBeInvited, "막힌 사람은 [부르기]가 꺼진다")
        assertTrue(store.visibleUsers.first().canBeInvited, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
        assertEquals("부를 수 있어요", YutNoticeText.userStatus(store.visibleUsers.first()))
    }

    // 없으면: 서버가 '내 그룹이 막음'으로 거절해도 이름 없는 한 줄(또는 빈 줄)만 남고 막힘을 다시 읽지 않아 다른 입구가 열린 채다.
    @Test
    fun tugRefusalNamesMyGroupAndRefetchesBlocks() = runTest {
        val (store, server) = tug()
        val hook = Hook(REASON)
        store.gameBlockHook = hook
        server.respondWith("tug_challenge") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        store.challenge(B)
        settle()
        assertEquals(REASON, store.notice)
        assertEquals(1, hook.refused)
        assertEquals(listOf("tug"), hook.asked.distinct())

        server.respondWith("tug_challenge") { _, _ -> StubReply.Json("""{"status":"target_game_blocked"}""") }
        store.challenge(B)
        settle()
        assertEquals(REASON, store.notice, "v2 — 옛 이름 target_game_blocked 도 같은 글(그룹 이름)")
    }

    // 고리가 없는 조립(Windows · 판 13 조립)도 거절 글은 나온다 — 이름 없는 한 줄.
    @Test
    fun withoutAHookTheRefusalStaysNameless() = runTest {
        val (store, server) = tug()
        server.respondWith("tug_challenge") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        store.challenge(B)
        settle()
        assertEquals(GameBlockText.blockedFallback, store.notice)
        assertEquals(TugRPCStatus.gameBlocked, SwiftJson.decode(com.yehsung.aingcheck.core.wire.games.TugActionResponse.serializer(), """{"status":"game_blocked"}""").status)
    }

    // 없으면: 윷놀이 방 만들기 거절이 이름 없는 한 줄로 남는다 · 다시 읽지 않는다.
    @Test
    fun yutRefusalNamesMyGroupAndRefetchesBlocks() = runTest {
        val (store, server) = yut()
        val hook = Hook(REASON)
        store.gameBlockHook = hook
        server.respondWith("yut_create") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        store.createRoom(isPublic = false)
        settle()
        assertEquals(REASON, store.notice)
        assertEquals(1, hook.refused)
        assertEquals(GameBlockText.targetBlocked, YutNoticeText.status(YutRPCStatus.targetGameBlocked))
    }

    // 〔GGL v2〕 없으면(v1 이 남으면): 그룹이 고른 게임의 컴퓨터 연습판이 서지 않는다 — v2 는 혼자 · 컴퓨터 상대를 막지 않는다.
    @Test
    fun practiceIsNeverGroupBlocked() = runTest {
        val (tug, _) = tug()
        tug.gameBlockHook = Hook(REASON)
        tug.startPractice()
        assertTrue(tug.match?.isPractice == true, "그룹 이름을 아는 고리가 있어도 연습판이 선다")

        val (yut, _) = yut()
        yut.gameBlockHook = Hook(REASON)
        yut.startPractice()
        assertNotNull(yut.practice)
    }
}
