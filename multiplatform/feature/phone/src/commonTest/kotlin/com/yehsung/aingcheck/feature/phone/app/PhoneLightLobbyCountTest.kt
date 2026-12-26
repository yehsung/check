// 〔판 23 · 가벼운 로비〕 앱을 켜고 · 게임 탭을 열고 · 나갔다 돌아올 때 여섯 게임의 로비를 몇 번, 어떤 본문으로 읽는지 센다.
// 전적이 카드에 보이는 넷(체스 · 테트리스 · 큐브 · 뒤집기)만 전적을 모를 때 전체로 읽고, 그것도 게임 탭을 처음 열 때 한 번뿐이어야 한다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneLightLobbyCountTest {
    private val games = listOf("chess", "tetris", "rummy", "reversi", "mahjong", "yut")
    private val withRecord = setOf("chess", "tetris", "rummy", "reversi")
    private val nowMs = 1_789_621_500_000L

    /** 여섯 로비가 읽는 키를 한 몸에. 가벼운 요청이면 서버처럼 전적이 null 이다. */
    private fun lobby(light: Boolean): String {
        val n = if (light) "null" else "0"
        val record = if (light) "null" else """{"games":0,"wins":0,"losses":0,"draws":0,"firsts":0,"seconds":0,"thirds":0,"fourths":0,"avg_rank":null}"""
        return """{"status":"ok","server_now_ms":$nowMs,"stakes":[3,5,10],"me":{"ruby_balance":10,"wins":$n,"losses":$n,"draws":$n,"games":$n,"record":$record,""" +
            """"room":null,"active_match_id":null,"incoming":[],"outgoing":null},"users":[],"matches":[],"public_rooms":[],"invites":[]}"""
    }

    private fun route(r: RecordedRequest): Reply? {
        val rpc = r.rpcName ?: return null
        return when {
            rpc in games.map { "${it}_lobby" } -> Reply.Json(lobby(light = r.bodyText.contains("p_users")))
            rpc == "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
            rpc == "app_user_directory" || rpc == "message_blocks" || rpc == "my_blocked_users" || rpc == "blocked_users" -> Reply.Json("[]")
            rpc == "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
            else -> null
        }
    }

    /** 이 걸음에서 나간 로비: 게임 → (전체 수, 가벼운 수). */
    private fun PhoneHarness.step(name: String, scope: TestScope, act: () -> Unit): Map<String, Pair<Int, Int>> {
        markRequests()
        act()
        scope.advanceTimeBy(3_000)
        scope.runCurrent()
        val counts = games.associateWith { game ->
            val sent = appRequests.filter { it.rpcName == "${game}_lobby" }
            sent.count { !it.bodyText.contains("p_users") } to sent.count { it.bodyText.contains("p_users") }
        }
        println("LOBBY-COUNT $name 전체 ${counts.values.sumOf { it.first }} · 가벼움 ${counts.values.sumOf { it.second }} $counts")
        return counts
    }

    private fun full(counts: Map<String, Pair<Int, Int>>) = counts.filterValues { it.first > 0 }.mapValues { it.value.first }

    @Test
    fun recordsAreReadInFullOnceWhenTheGamesTabFirstOpens() = runTest {
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = true, reversiEnabled = true)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        val opened = h.step("앱 켜기", this) {
            h.app.games.appDidBecomeActive()
            h.app.realtime.appDidBecomeActive()
            transport.emit(RealtimeTransportEvent.Opened)
            transport.emit(RealtimeTransportEvent.Joined)
        }
        assertEquals(emptyMap(), full(opened), "앱을 켜기만 했는데 전체 로비를 읽었다")
        assertEquals(withRecord.associateWith { 1 }, full(h.step("게임 탭 처음", this) { h.app.games.hubDidAppear() }), "처음 여는 게임 탭")
        assertEquals(emptyMap(), full(h.step("게임 탭 곧바로 다시", this) { h.app.games.hubDidAppear() }))
        repeat(2) { round ->
            h.clockShift += 120.0
            val back = h.step("나갔다 돌아옴 ${round + 1}", this) {
                h.app.games.appDidEnterBackground()
                h.app.games.appDidBecomeActive()
            }
            assertEquals(emptyMap(), full(back), "돌아올 때마다 전체 로비를 읽는다")
            h.clockShift += 120.0
            assertEquals(emptyMap(), full(h.step("게임 탭 다시 ${round + 1}", this) { h.app.games.hubDidAppear() }), "전적을 아는데 또 전체로 읽는다")
        }
    }
}
