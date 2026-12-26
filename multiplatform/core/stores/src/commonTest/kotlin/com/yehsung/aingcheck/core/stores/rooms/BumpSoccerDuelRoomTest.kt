// 원본: 아이폰 Sources/CheckCore/DuelRooms.swift(`DuelRoomGame.bumpSoccer` · `join` 의 축구 몫 room_gone) · GamesChessText.swift(BusyGame.bumpSoccer)
//   @ ios-soccer-1206 c8f9640c — Android 12-08(1:1 대기방에 박치기 축구 · 한 사람 한 판 막기 글)
package com.yehsung.aingcheck.core.stores.rooms

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelText
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomBody
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomCall
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomText
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomsResponse
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

private class SoccerRoomScript(val join: String, val roomsJson: String) : DuelRoomServing {
    val calls = mutableListOf<DuelRoomCall>()
    override suspend fun call(call: DuelRoomCall): DuelRoomsResponse {
        calls += call
        val text = when (call.rpcName) {
            "duel_room_join" -> join
            "duel_rooms_list" -> roomsJson
            else -> throw kotlinx.coroutines.CancellationException("대본 없음")
        }
        return SwiftJson.decode(DuelRoomsResponse.serializer(), text)
    }
    fun count(rpc: String) = calls.count { it.rpcName == rpc }
}

@OptIn(ExperimentalCoroutinesApi::class)
class BumpSoccerDuelRoomTest {
    private fun roomsJson(game: String) =
        """{"status":"ok","stakes":[0,3],"door_open":true,"rooms":[{"id":"r-bump-1","game":"$game","stake":0,"status":"open","created_ms":1,""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b1","display_name":"민수"}}]}"""

    private fun TestScope.store(script: DuelRoomServing): DuelRoomStore {
        val job = SupervisorJob()
        backgroundScope.coroutineContext[Job]!!.invokeOnCompletion { job.cancel() }
        return DuelRoomStore(CoroutineScope(coroutineContext.minusKey(Job) + job), script, clockMs = { 1_794_293_541_576.0 })
    }

    /** 서버 게임 id `bump_soccer` · 제목은 아이폰 글자 그대로 · 본문 p_game. */
    @Test
    fun wireKnowsBumpSoccerRooms() {
        assertEquals(DuelRoomGame.bumpSoccer, DuelRoomGame.of("bump_soccer"))
        assertEquals("1:1 박치기 축구", DuelRoomGame.bumpSoccer.title)
        assertEquals("""{"p_game":"bump_soccer","p_protocol":1}""", SwiftJson.encode(DuelRoomBody.serializer(), DuelRoomCall.list(DuelRoomGame.bumpSoccer).body))
        val list = SwiftJson.decode(DuelRoomsResponse.serializer(), roomsJson("bump_soccer"))
        assertEquals(DuelRoomGame.bumpSoccer, list.rooms!!.single().game)
    }

    /**
     * 축구 몫 거절(server_busy …)은 `room_gone` + `reason` 으로 오지만 **방은 열려 있다**(계약 §9) — 까닭 글을 띄우고 줄을 지우지 않는다.
     * 같은 응답이 다른 게임 방이면 공용 '방이 닫혔어요' + 줄 지움(기준선이 다른 입력). `host_…` 이면 축구도 닫힘.
     */
    /**
     * 〔판 14 · 대표 #d_ln8ChyZNC6hy〕 없으면: 축구 방 참가가 축구 몫 `room_gone` + `game_blocked` 로 거절될 때 그룹 이름 없는 한 줄만 남고
     * 막힘을 다시 읽지 않는다(판 14 공용 거절 문을 비껴간다). 고리가 없으면(꺼짐 · Windows) 이름 없는 공용 한 줄 — 판 13 그대로.
     */
    @Test
    fun soccerRoomGoneGameBlockedGoesThroughTheBlockDoor() = runTest {
        val refusedBody = """{"status":"room_gone","reason":"game_blocked"}"""
        val s = store(SoccerRoomScript(refusedBody, roomsJson("bump_soccer")))
        var refused = 0
        val asked = mutableListOf<String>()
        s.gameBlockHook = object : com.yehsung.aingcheck.core.stores.games.GameBlockHook {
            override fun reason(key: String): String? { asked += key; return "구름 그룹이 막아 둔 게임이에요" }
            override fun serverRefused() { refused += 1 }
        }
        s.refresh(DuelRoomGame.bumpSoccer)
        s.join(s.rooms(DuelRoomGame.bumpSoccer).first())
        assertEquals("구름 그룹이 막아 둔 게임이에요", s.notice)
        assertEquals(1, refused, "거절 뒤 막힘을 다시 읽지 않았다")
        assertEquals(listOf("bump_soccer"), asked.distinct())

        val bare = store(SoccerRoomScript(refusedBody, roomsJson("bump_soccer")))
        bare.refresh(DuelRoomGame.bumpSoccer)
        bare.join(bare.rooms(DuelRoomGame.bumpSoccer).first())
        assertEquals(com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback, bare.notice)
    }

    /** 탱크 방의 몫 거절은 탱크 글로 말한다 — 없으면 문이 닫힌 탱크 방에 다른 게임 이름이 뜬다. 다른 까닭 글은 두 게임이 같다(기준선). */
    @Test
    fun tankRoomRefusalSpeaksOfTheTank() = runTest {
        for ((reason, line) in listOf("unsupported_client" to TankDuelText.updateRequired, "server_busy" to TankDuelText.serverBusy)) {
            val s = store(SoccerRoomScript("""{"status":"room_gone","reason":"$reason"}""", roomsJson("tank_duel")))
            s.refresh(DuelRoomGame.tankDuel)
            s.join(s.rooms(DuelRoomGame.tankDuel).first())
            assertEquals(line, s.notice)
            assertEquals(1, s.rooms(DuelRoomGame.tankDuel).size, "열린 방 줄을 지웠다")
        }
        assertEquals(BumpSoccerDuelText.serverBusy, TankDuelText.serverBusy)
    }

    @Test
    fun soccerRoomGoneWithReasonKeepsTheRoomOpen() = runTest {
        val busy = """{"status":"room_gone","reason":"server_busy"}"""
        val soccer = SoccerRoomScript(busy, roomsJson("bump_soccer"))
        val s = store(soccer)
        s.refresh(DuelRoomGame.bumpSoccer)
        s.join(s.rooms(DuelRoomGame.bumpSoccer).first())
        assertEquals(BumpSoccerDuelText.serverBusy, s.notice)
        assertEquals(1, s.rooms(DuelRoomGame.bumpSoccer).size, "열린 방 줄을 지웠다")
        assertEquals(2, soccer.count("duel_rooms_list"), "까닭 뒤에 목록을 다시 읽지 않았다")

        val gomoku = SoccerRoomScript(busy, roomsJson("gomoku"))
        val g = store(gomoku)
        g.refresh(DuelRoomGame.gomoku)
        val before = g.rooms(DuelRoomGame.gomoku).size
        g.join(g.rooms(DuelRoomGame.gomoku).first())
        assertEquals(DuelRoomText.notice(DuelRoomStatus.roomGone), g.notice)
        assertEquals(1, before)

        val closed = SoccerRoomScript("""{"status":"room_gone","reason":"host_left"}""", """{"status":"ok","rooms":[]}""")
        val c = store(closed)
        c.refresh(DuelRoomGame.bumpSoccer)
        assertEquals(DuelRoomText.notice(DuelRoomStatus.roomGone), run {
            // 목록이 빈 대본이라 방 줄을 손으로 만든다(같은 꼴).
            val room = SwiftJson.decode(DuelRoomsResponse.serializer(), roomsJson("bump_soccer")).rooms!!.single()
            c.join(room)
            c.notice
        })
    }

    /** 한 사람 한 판 막기 글(아이폰 GamesChessTextTests 와 같은 글자). */
    @Test
    fun busyTextSaysSoccerDuel() {
        assertEquals("아잉 박치기 축구", GamesBusyGame.bumpSoccer.gameName)
        assertEquals("아잉 박치기 축구 대결 중이에요", GamesBusyText.busyTitle(GamesBusyGame.bumpSoccer))
        assertEquals("아잉 박치기 축구 대결이 끝나면 오목을 신청할 수 있어요", GamesBusyText.busyHint(GamesBusyGame.bumpSoccer, GamesBusyGame.gomoku))
        assertTrue(GamesBusyGame.entries.contains(GamesBusyGame.bumpSoccer))
    }

    // 없으면: 축구를 안 싣는 앱에 옛 축구 방이 오면 목록을 못 읽거나(모르는 게임) 참가 거절에서 꺼진다. 막힘 문 · 다시 읽기는 그대로다.
    @Test
    fun theShippedAppReadsOldSoccerRooms() = runTest {
        likeTheShippedApp {
            val script = SoccerRoomScript("""{"status":"room_gone","reason":"server_busy"}""", roomsJson("bump_soccer"))
            val s = store(script)
            s.refresh(DuelRoomGame.bumpSoccer)
            assertEquals(1, s.rooms(DuelRoomGame.bumpSoccer).size)
            s.join(s.rooms(DuelRoomGame.bumpSoccer).first())
            assertEquals(DuelRoomText.notice(DuelRoomStatus.invalid, 0L), s.notice, "축구 글이 없으니 공용 글로 말한다")
            assertTrue(script.count("duel_rooms_list") <= 2, "목록을 거듭 읽는다: ${script.calls.map { it.rpcName }}")

            // 1:1 탱크 방의 몫 거절은 그대로다(기준선 — 축구만 빠진다).
            val tank = store(SoccerRoomScript("""{"status":"room_gone","reason":"server_busy"}""", roomsJson("tank_duel")))
            tank.refresh(DuelRoomGame.tankDuel)
            tank.join(tank.rooms(DuelRoomGame.tankDuel).first())
            assertEquals(TankDuelText.serverBusy, tank.notice)

            assertEquals(GamesBusyGame.bumpSoccer.rawValue, GamesBusyGame.bumpSoccer.gameName, "축구 글 대신 열쇠말만 남는다")
            assertEquals("bumpSoccer", GamesBusyGame.bumpSoccer.rawValue)
        }
    }
}
