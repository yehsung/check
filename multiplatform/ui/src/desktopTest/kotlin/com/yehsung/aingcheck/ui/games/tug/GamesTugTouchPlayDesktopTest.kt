@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// 아잉 줄다리기를 진짜 폰 화면(GamesTugScreen — 로비 → 판 · 프레임 시계 켬)에 **손가락을 넣어** 둔다. 기존 GamesTugMatchDesktopTest 는
// 멈춘 장면 셋을 그렸을 뿐 [당기기]를 누르지 않았다. 여기서는 누름이 스토어 장부(pressLog) · 판 셈(내 힘 · 줄 자리)까지 가는지 잰다.
//  ① 연습 한 판(세 판 두 판) 끝까지 — 손가락만으로: 로비 [연습 시작] → 3-2-1 → 박자마다 [당기기] 톡 → 판 사이 쉼 → 다음 판도 같은 손가락 →
//     끝 카드 → [다시] → 판 중 [기권] → 끝 카드 → [로비로]. 누르고 있기는 한 번으로 센다.
//  ② 1:1 서버 판 — 박자에 맞춘 [당기기]가 서버 보고(p_hits)에 실린다.
package com.yehsung.aingcheck.ui.games.tug

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.stores.games.GamesContext
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.tug.TugScreen
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.wire.games.TugStatePayload
import com.yehsung.aingcheck.core.wire.games.TugWire
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GamesTugTouchPlayDesktopTest {
    private companion object {
        const val W = 390
        const val H = 900
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000d2"
        const val MATCH = "aaaaaaaa-0000-4000-8000-000000001221"
    }

    private class Tug(val ui: DesktopComposeUiTest, val rig: BoardGameRig, val tug: TugStore) {
        val shot get() = tug.snapshot(tug.uptime())
        fun frame() {
            ui.mainClock.advanceTimeByFrame()
            rig.testScope.testScheduler.advanceTimeBy(16)
            rig.settle()
        }

        fun frames(n: Int) = repeat(n) { frame() }
        fun exists(tag: String): Boolean = ui.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        fun tap(tag: String) {
            ui.onNodeWithTag(tag, useUnmergedTree = true).performTouchInput { click(center) }
            frames(2)
        }
    }

    private fun DesktopComposeUiTest.tug(configure: com.yehsung.aingcheck.ui.games.gomoku.RpcStub.() -> Unit = {}): Tug {
        val rig = BoardGameRig(me = ME, configure = configure)
        val store = TugStore(rig.host, rig.scope, rig.clock).also {
            it.outgoingPollSeconds = 3_600.0
            it.lobbyPollSeconds = 3_600.0
            it.makeFrameChannel = { null }
            it.practiceSeed = { 20_261_221uL }
            it.uptime = { 1_000.0 + mainClock.currentTime / 1000.0 }
        }
        val ctx = object : GamesContext by rig.context {
            override val tug: TugStore get() = store
        }
        val games = GamesStore(ctx)
        games.appDidBecomeActive()
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesTugScreen(games, store, ME, 60, Modifier.fillMaxSize()) } }
        val t = Tug(this, rig, store)
        t.frames(3)
        return t
    }

    /** 지금 판의 다음 박자에 맞춰 [당기기]를 톡 — 이미 친 박자는 건너뛴다. 친 박자 번호를 돌려준다(없으면 null). */
    private fun Tug.tapOnBeat(done: MutableSet<Pair<Int, Int>>): Int? {
        val s = shot
        if (s.screen != TugScreen.playing || s.waitingForResult) return null
        val e = s.elapsedMs ?: return null
        val k = TugRules.beatTimes.indexOfFirst { kotlin.math.abs(it - e) <= 12 }
        if (k < 0 || (s.roundNo to k) in done) return null
        done += s.roundNo to k
        ui.onNodeWithTag(TugTags.PULL, useUnmergedTree = true).performTouchInput { click(center) }
        return k
    }

    // MARK: ① 연습 한 판 끝까지 — 손가락만으로

    @Test
    fun aWholePracticeMatchPlayedOnlyWithFingers() = runDesktopComposeUiTest(W, H) {
        val t = tug()
        assertNull(t.tug.match)
        onNodeWithTag(TugTags.PRACTICE, useUnmergedTree = true).performScrollTo()
        t.tap(TugTags.PRACTICE)
        val m = assertNotNull(t.tug.match, "[연습 시작]을 눌렀는데 판이 안 섰다")
        assertTrue(m.isPractice)
        assertEquals(TugScreen.countdown, t.shot.screen)
        // 3-2-1 동안 누름은 받지 않는다(장부 그대로).
        t.tap(TugTags.PULL)
        assertTrue(t.tug.pressLog.presses.isEmpty(), "3-2-1 에 누른 [당기기]가 장부에 들어갔다")
        val done = mutableSetOf<Pair<Int, Int>>()
        val perRound = HashMap<Int, Int>()
        var heldChecked = false
        var frame = 0
        val limit = 60 * 120
        while (frame < limit && t.tug.match?.isFinished == false) {
            val before = t.tug.pressLog.presses.size
            val k = t.tapOnBeat(done)
            if (k != null) {
                t.frame()
                frame += 1
                val round = t.shot.roundNo
                assertTrue(t.tug.pressLog.presses.size == before + 1 || t.shot.roundNo != round, "박자 $k 에 [당기기]를 눌렀는데 장부에 안 들어갔다(판 $round)")
                perRound[round] = (perRound[round] ?: 0) + 1
                // 첫 판 여섯째 박자: 박자에 맞춰 누른 손가락을 떼지 않고 일곱째 · 여덟째 박자를 지나도 한 번만 센다.
                if (!heldChecked && round == 1 && k == 4) {
                    heldChecked = true
                    while ((t.shot.elapsedMs ?: 0) < TugRules.beatTimes[5] - 8 && t.shot.screen == TugScreen.playing) { t.frame(); frame += 1 }
                    val n = t.tug.pressLog.presses.size
                    onNodeWithTag(TugTags.PULL, useUnmergedTree = true).performTouchInput { down(center) }
                    while ((t.shot.elapsedMs ?: 0) < TugRules.beatTimes[7] + 60 && t.shot.screen == TugScreen.playing) { t.frame(); frame += 1 }
                    onNodeWithTag(TugTags.PULL, useUnmergedTree = true).performTouchInput { up() }
                    assertEquals(n + 1, t.tug.pressLog.presses.size, "누르고 있기(박자 셋을 지남)를 한 번으로 세지 않았다")
                    done += 1 to 5
                    done += 1 to 6
                    done += 1 to 7
                    perRound[1] = (perRound[1] ?: 0) + 1
                }
                continue
            }
            t.frame()
            frame += 1
        }
        assertTrue(heldChecked, "누르고 있기 확인을 못 했다")
        val fin = assertNotNull(t.tug.match)
        assertTrue(fin.isFinished, "${limit}장 안에 연습 판이 안 끝났다(판 ${fin.roundNo} · ${fin.roundResults})")
        assertTrue(fin.roundResults.size >= 2, "세 판 두 판인데 판이 ${fin.roundResults.size}번만 열렸다")
        for (r in 1..fin.roundResults.size) assertTrue((perRound[r] ?: 0) >= 5, "판 $r 에서 손가락 [당기기]가 거의 안 들어갔다: ${perRound[r]}")
        t.frames(3)
        onNodeWithTag(TugTags.RESULT, useUnmergedTree = true).assertExists()
        println("TUG-PRACTICE 끝 — ${fin.outcome} · 판 결과 ${fin.roundResults} · 판마다 누름 $perRound · 누르고 있기 한 번 확인 $heldChecked · ${frame}장")
        // [다시] → 새 연습판 → 판 중 [기권] → 끝 카드 → [로비로].
        t.tap(TugTags.AGAIN)
        val again = assertNotNull(t.tug.match, "[다시]를 눌렀는데 판이 없다")
        assertTrue(again.isPractice && !again.isFinished, "[다시] 판이 새 판이 아니다")
        t.frames(200)
        assertEquals(TugScreen.playing, t.shot.screen)
        t.tap(TugTags.RESIGN)
        assertEquals(true, t.tug.match?.isFinished, "연습판 [기권]을 눌렀는데 판이 안 끝났다")
        t.tap(TugTags.BACK_TO_LOBBY)
        assertNull(t.tug.match, "[로비로]를 눌렀는데 판이 남았다")
        t.rig.close()
    }

    // MARK: ② 1:1 서버 판 — [당기기]가 서버 보고에 실린다

    @Test
    fun onlinePullOnTheBeatReachesTheServerReport() = runDesktopComposeUiTest(W, H) {
        val t = tug {
            respondWith(TugWire.RPC.report) { _, _ -> """{"status":"ok"}""" }
        }
        val nowMs = t.rig.clock().timeIntervalSince1970 * 1000
        val state = """
        {"match_id": "$MATCH", "status": "active", "stake": 3,
         "server_now_ms": ${nowMs.toLong()}, "accepted_at_ms": ${(nowMs - 8000).toLong()}, "start_at_ms": ${(nowMs + 200).toLong()},
         "beats": 41, "line": 15, "duration_ms": 20000, "report_ms": 1000, "countdown_ms": 3000,
         "rounds": 3, "round_no": 1, "round_break_ms": 4000, "round_results": [],
         "me": {"id": "$ME", "display_name": "나", "ready": true, "seq": 1, "hits": [], "extras": []},
         "opponent": {"id": "$PEER", "display_name": "솜사탕", "ready": true, "seq": 1, "hits": [], "extras": []},
         "result": null, "winner": null, "end_reason": null, "final": null, "my_device": "this", "frames": null, "ruby_balance": 120}
        """.trimIndent()
        t.tug.applyState(SwiftJson.decode(TugStatePayload.serializer(), state))
        t.frames(3)
        val done = mutableSetOf<Pair<Int, Int>>()
        var tapped = 0
        var frame = 0
        while (frame < 60 * 4 && tapped < 4) {
            if (t.tapOnBeat(done) != null) tapped += 1
            t.frame()
            frame += 1
        }
        assertEquals(4, tapped, "4초 안에 박자 넷을 못 쳤다(화면 ${t.shot.screen})")
        t.frames(90)
        assertTrue(t.rig.server.count(TugWire.RPC.report) >= 1, "박자에 맞춰 [당기기]를 눌렀는데 서버 보고가 없다")
        val hits = t.rig.server.last(TugWire.RPC.report).body["p_hits"] as JsonArray
        val landed = hits.count { it !is JsonNull }
        assertTrue(landed >= 3, "서버 보고의 내 박자에 누름이 안 실렸다: $hits")
        println("TUG-ONLINE 보고 ${t.rig.server.count(TugWire.RPC.report)}번 · 마지막 p_hits $hits")
        t.rig.close()
    }
}
