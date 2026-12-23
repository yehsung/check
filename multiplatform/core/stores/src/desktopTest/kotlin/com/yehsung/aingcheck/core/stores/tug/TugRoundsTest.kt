// 원본: Tests/checkTests/V1026TugRoundsTests.swift @ games/tug-rounds-core 6385c04b(맥 · 아이폰 공용 코어) — Android
//
// 아잉 줄다리기 세 판 두 판(대표 #d_6SQBVdnxN5ur "한 판 20초 그대로, 세 판 중 두 판 이기기" · #d_kH9fVK4xqz7l "비긴 판도 한 판으로 치고,
// 세 판 끝나 같으면 비김") — 와이어(프로토콜 2) · 판 넘김 · 보고 판 번호 · 방송 판 번호 · 늦은 응답 · 끝 · 연습판 세 판.
// 규칙 표(rounds.tsv)는 core/rules TugRulesTableTest.roundsMatchTable 이 잰다.
package com.yehsung.aingcheck.core.stores.tug

import com.yehsung.aingcheck.core.rules.tug.TugBot
import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.rules.tug.TugPressLog
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TugActionResponse
import com.yehsung.aingcheck.core.wire.games.TugEndReason
import com.yehsung.aingcheck.core.wire.games.TugReportRequest
import com.yehsung.aingcheck.core.wire.games.TugStatePayload
import com.yehsung.aingcheck.core.wire.games.TugWire
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

private const val ME = "00000000-0000-4000-8000-000000000001"
private const val PEER = "00000000-0000-4000-8000-000000000002"

private fun actionJSON(json: String): TugActionResponse = SwiftJson.decode(TugActionResponse.serializer(), json)

/** 서버 `tug__state`(프로토콜 2) 모양 한 장 — 맥 시험 `trState` 와 같은 글자. round_results 는 보는 사람 쪽(me · op · draw). */
private fun roundState(
    status: String = "active", nowMs: Double, startMs: Double?, meSeq: Int, round: Int, results: List<String> = emptyList(),
    meHits: List<Int?> = emptyList(), opHits: List<Int?> = emptyList(), result: String? = null, winner: String? = null,
    reason: String? = null, finalPos: Int? = null,
): String {
    fun arr(a: List<Int?>) = "[" + a.joinToString(",") { it?.toString() ?: "null" } + "]"
    fun zeros(n: Int) = "[" + List(n) { "0" }.joinToString(",") + "]"
    fun str(v: String?) = v?.let { "\"$it\"" } ?: "null"
    val start = startMs?.toLong()?.toString() ?: "null"
    val final = finalPos?.let { """{"pos": $it, "decided_beat": 4}""" } ?: "null"
    val res = "[" + results.joinToString(",") { "\"$it\"" } + "]"
    val reasons = "[" + results.joinToString(",") { "\"pull\"" } + "]"
    val beats = "[" + results.joinToString(",") { "4" } + "]"
    val pos = "[" + results.joinToString(",") { if (it == "me") "15" else if (it == "op") "-15" else "0" } + "]"
    return """
    {"status": "ok", "state": {"match_id": "aaaaaaaa-0000-4000-8000-0000000000bb", "status": "$status", "stake": 5,
      "server_now_ms": ${nowMs.toLong()}, "start_at_ms": $start, "beats": 41, "line": 15, "duration_ms": 20000,
      "report_ms": 1000, "countdown_ms": 3000, "rounds": 3, "round_no": $round, "round_break_ms": 4000,
      "round_results": $res, "round_reasons": $reasons, "round_beats": $beats, "round_pos": $pos,
      "me": {"id": "$ME", "display_name": "시험사용자1", "ready": true, "seq": $meSeq, "hits": ${arr(meHits)}, "extras": ${zeros(meHits.size)}},
      "opponent": {"id": "$PEER", "display_name": "시험사용자2", "ready": true, "seq": 1, "hits": ${arr(opHits)}, "extras": ${zeros(opHits.size)}},
      "result": ${str(result)}, "winner": ${str(winner)}, "end_reason": ${str(reason)}, "final": $final, "my_device": null,
      "frames": {"on": true, "topic": "tug:aaaaaaaa-0000-4000-8000-0000000000bb"}, "ruby_balance": 20}}
    """.trimIndent()
}

@OptIn(ExperimentalCoroutinesApi::class)
class TugRoundsTest {
    private class Rig(val store: TugStore, val server: DuelStubServer) {
        var up: Double = 100.0
        /** 벽시계는 단조 시계와 같이 간다(up 100 = 1_800_000_000 초). */
        val now: SwiftDate get() = SwiftDate(1_800_000_000.0 + (up - 100.0))
    }

    private fun TestScope.rig(): Rig {
        val server = DuelStubServer(this)
        lateinit var rig: Rig
        val clock = { rig.now }
        val host = FakeDuelHost(server.service(clock), ME, AppConfig(duelsEnabled = true), clock)
        val store = TugStore(host, storeScope(), clock)
        rig = Rig(store, server)
        store.loopStepSeconds = 3_600.0
        store.outgoingPollSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.makeFrameChannel = { null }
        store.uptime = { rig.up }
        return rig
    }

    private val t0Ms = 1_800_000_000_000.0

    @Test
    fun wireCarriesRoundsAndReportRound() {
        val state = actionJSON(roundState(nowMs = 1.0, startMs = 0.0, meSeq = 3, round = 2, results = listOf("op"))).state!!
        assertEquals(3L, state.rounds)
        assertEquals(2, state.currentRound)
        assertEquals(4000L, state.roundBreakMs)
        assertEquals(listOf("op"), state.roundResults)
        assertEquals(listOf(-15L), state.roundPos)
        assertEquals(1, SwiftJson.decode(TugStatePayload.serializer(), """{"match_id": "m", "status": "active"}""").currentRound, "판 칸이 없는 응답은 한 판")
        val done = actionJSON(roundState(status = "finished", nowMs = 1.0, startMs = 0.0, meSeq = 3, round = 2, results = listOf("me", "me"),
            result = "challenger_win", winner = ME, reason = "rounds", finalPos = 15)).state!!
        assertEquals(TugEndReason.rounds, done.endReason)
        assertEquals(2L, TugWire.protocolVersion)

        val body = SwiftJson.encodeToElement(TugReportRequest.serializer(),
            TugReportRequest(pMatchId = "m", pSeq = 2L, pHits = listOf(0L, null), pExtras = listOf(0L, 0L), pRound = 3L)).jsonObject
        assertEquals(setOf("p_protocol", "p_match_id", "p_seq", "p_hits", "p_extras", "p_round"), body.keys)
        assertEquals(3, body["p_round"]!!.jsonPrimitive.int)
        assertEquals(2, body["p_protocol"]!!.jsonPrimitive.int)

        val frame = TugFrame(PEER, 4, listOf(0, null), listOf(0, 1), round = 2)
        assertEquals(TugFrame.Decoded.Ok(frame), TugFrame.decode(frame.payload))
        val legacy = JsonObject(frame.payload.filterKeys { it != "r" })
        assertEquals(1, (TugFrame.decode(legacy) as TugFrame.Decoded.Ok).frame.round, "판 번호 없는 방송 = 1")
        assertEquals(TugFrame.Decoded.Rejected(TugFrameRejection.malformed), TugFrame.decode(JsonObject(frame.payload + ("r" to JsonPrimitive(0)))))
        assertEquals(TugFrame.Decoded.Rejected(TugFrameRejection.malformed), TugFrame.decode(JsonObject(frame.payload + ("r" to JsonPrimitive(true)))))

        assertTrue(TugNoticeText.reasonText(TugEndReason.rounds, null).contains("비겼어요"))
        assertTrue(TugNoticeText.reasonText(TugEndReason.rounds, true) != TugNoticeText.reasonText(TugEndReason.rounds, false))
        assertEquals("1 : 0", TugNoticeText.roundScore(1, 0))
        assertEquals("2판째", TugNoticeText.roundLabel(2))
    }

    @Test
    fun nextRoundResetsBookkeepingAndDropsOldRound() = runTest {
        val r = rig()
        r.server.respondWith("tug_report") { _, _ ->
            StubReply.Json(roundState(nowMs = t0Ms + 30_000, startMs = t0Ms + 28_000, meSeq = 6, round = 2, results = listOf("me"), meHits = listOf(0, 0, 0)))
        }
        r.store.isWindowVisible = true
        r.store.applyState(actionJSON(roundState(nowMs = t0Ms, startMs = t0Ms - 3000, meSeq = 2, round = 1, opHits = listOf(null, null))).state!!)
        assertEquals(97.0, r.store.startUptime)
        assertEquals(1, r.store.match?.roundNo)
        assertEquals(3, r.store.match?.rounds)
        for (k in 0 until 5) {
            r.up = 97.0 + TugRules.beatTimes[k] / 1000.0
            assertTrue(r.store.press())
        }
        r.store.applyFrame(TugFrame(PEER, 2, listOf(null, null, null), listOf(0, 0, 0), round = 1))
        assertEquals(3, r.store.match?.opponentHits?.size)
        // 판 1 이 끝나고 판 2 가 4초 뒤 시작(서버 t0 + 10초 → 단조 110 · 지금 106).
        r.up = 106.0
        r.store.applyState(actionJSON(roundState(nowMs = t0Ms + 6000, startMs = t0Ms + 10_000, meSeq = 4, round = 2, results = listOf("me"))).state!!)
        assertEquals(2, r.store.match?.roundNo)
        assertEquals(listOf(TugOutcome.win), r.store.match?.roundResults)
        assertEquals(1, r.store.match?.myRoundWins)
        assertEquals(110.0, r.store.startUptime)
        assertEquals(TugPressLog(), r.store.pressLog)
        assertEquals(-1, r.store.lastReportedBeats)
        assertTrue(r.store.match?.opponentHits?.isEmpty() == true, "앞 판의 방송 박자를 다음 판에 이어 붙이지 않는다")
        var shot = r.store.snapshot(r.up)
        assertEquals(TugScreen.countdown, shot.screen)
        assertTrue(shot.isRoundBreak)
        assertEquals(TugOutcome.win, shot.lastRoundOutcome)
        assertTrue(shot.roundNo == 2 && shot.myRoundWins == 1 && shot.opponentRoundWins == 0 && shot.rounds == 3)
        assertFalse(r.store.press(), "쉼 동안 누름은 받지 않는다")
        // 앞 판의 늦은 응답 · 방송은 버린다.
        assertEquals(TugStore.ApplyOutcome.ignored, r.store.applyState(actionJSON(roundState(nowMs = t0Ms + 6100, startMs = t0Ms - 3000, meSeq = 4,
            round = 1, meHits = listOf(0, 0, 0, 0, 0))).state!!))
        assertEquals(2, r.store.match?.roundNo)
        assertEquals(110.0, r.store.startUptime)
        r.store.applyFrame(TugFrame(PEER, 3, listOf(0, 0, 0, 0), listOf(0, 0, 0, 0), round = 1))
        assertTrue(r.store.match?.opponentHits?.isEmpty() == true, "앞 판 방송은 버린다")
        r.store.applyFrame(TugFrame(PEER, 3, listOf(10), listOf(0), round = 2))
        assertEquals(listOf<Int?>(10), r.store.match?.opponentHits)
        // 판 2: 박자 셋을 누르고 보고하면 p_round = 2.
        for (k in 0 until 3) {
            r.up = 110.0 + TugRules.beatTimes[k] / 1000.0
            assertTrue(r.store.press())
        }
        r.up = 110.0 + 1.8
        r.store.tick()
        settle()
        assertEquals(1, r.server.count("tug_report"))
        val body = r.server.lastBody("tug_report")
        assertEquals(2, body["p_round"]!!.jsonPrimitive.int)
        assertEquals(List(3) { JsonPrimitive(0) }, body["p_hits"]!!.jsonArray.toList())
        assertEquals(5, body["p_seq"]!!.jsonPrimitive.int)
        shot = r.store.snapshot(r.up)
        assertEquals(TugScreen.playing, shot.screen)
        assertFalse(shot.isRoundBreak)
    }

    @Test
    fun lateReportResponseDoesNotCountForTheNextRound() = runTest {
        val r = rig()
        r.server.respondWith("tug_report") { _, _ ->
            StubReply.Json(roundState(nowMs = t0Ms + 1000, startMs = t0Ms - 3000, meSeq = 3, round = 1, meHits = listOf(0, 0, 0, 0, 0)))
        }
        r.store.isWindowVisible = true
        r.store.applyState(actionJSON(roundState(nowMs = t0Ms, startMs = t0Ms - 3000, meSeq = 2, round = 1)).state!!)
        for (k in 0 until 5) {
            r.up = 97.0 + TugRules.beatTimes[k] / 1000.0
            assertTrue(r.store.press())
        }
        r.up = 97.0 + 3.2
        r.store.tick()
        // 보고가 서버에 가 있는 동안(아직 안 돌았다) 판 2 상태가 먼저 닿았다.
        r.store.applyState(actionJSON(roundState(nowMs = t0Ms + 200, startMs = t0Ms + 6000, meSeq = 3, round = 2, results = listOf("me"))).state!!)
        assertEquals(-1, r.store.lastReportedBeats)
        settle()
        assertEquals(1, r.server.count("tug_report"))
        assertEquals(1, r.server.lastBody("tug_report")["p_round"]!!.jsonPrimitive.int, "보낸 것은 판 1 보고")
        assertEquals(-1, r.store.lastReportedBeats, "앞 판 응답은 판 2 의 보고 셈을 건드리지 않는다")
        assertEquals(2, r.store.match?.roundNo)
    }

    @Test
    fun finishedRoundsMatchCarriesResultAndRuby() = runTest {
        val r = rig()
        var finished = 0
        r.store.onMatchFinished = { finished += 1 }
        r.store.applyState(actionJSON(roundState(nowMs = 1.0, startMs = 0.0, meSeq = 2, round = 3, results = listOf("me", "op"))).state!!)
        r.store.applyState(actionJSON(roundState(status = "finished", nowMs = 2.0, startMs = 0.0, meSeq = 4, round = 3,
            results = listOf("me", "op", "draw"), result = "draw", reason = "rounds", finalPos = 0)).state!!)
        assertEquals(TugOutcome.draw, r.store.match?.outcome)
        assertEquals(0L, r.store.match?.rubyDelta)
        assertEquals(TugEndReason.rounds, r.store.match?.endReason)
        assertEquals(1, finished)
        assertEquals(listOf(TugOutcome.win, TugOutcome.loss, TugOutcome.draw), r.store.match?.roundResults)

        val o = rig()
        o.store.applyState(actionJSON(roundState(status = "finished", nowMs = 2.0, startMs = 0.0, meSeq = 4, round = 2,
            results = listOf("me", "me"), result = "challenger_win", winner = ME, reason = "rounds", finalPos = 15)).state!!)
        assertEquals(TugOutcome.win, o.store.match?.outcome)
        assertEquals(5L, o.store.match?.rubyDelta)
        assertEquals(2, o.store.match?.myRoundWins)
    }

    @Test
    fun practicePlaysBestOfThree() = runTest {
        val r = rig()
        r.up = 10.0
        r.store.practiceSeed = { 7uL }
        r.store.practiceLevel = TugBotLevel.easy
        var finished = 0
        r.store.onMatchFinished = { finished += 1 }
        r.store.startPractice()
        assertEquals(3, r.store.match?.rounds)
        var roundsPlayed = 0
        while (r.store.match?.isFinished == false && roundsPlayed < 3) {
            val round = r.store.match?.roundNo
            val start = r.store.startUptime ?: 0.0
            for (k in 0 until TugRules.beats) {
                r.up = start + TugRules.beatTimes[k] / 1000.0
                r.store.press()
                r.up += 0.3
                r.store.tick()
                if (r.store.match?.isFinished == true || r.store.match?.roundNo != round) break
            }
            roundsPlayed += 1
            if (r.store.match?.isFinished == false) {
                assertEquals(r.up + TugRules.roundBreakMs / 1000.0, r.store.startUptime, "다음 판은 4초 쉼 뒤")
                assertTrue(r.store.snapshot(r.up).isRoundBreak)
                assertEquals(TugOutcome.win, r.store.snapshot(r.up).lastRoundOutcome)
                assertEquals(TugPressLog(), r.store.pressLog)
                assertTrue(r.store.practicePresses != TugBot.presses(TugBotLevel.easy, 7uL), "컴퓨터 누름은 판마다 새로")
            }
        }
        assertEquals(2, roundsPlayed)
        assertEquals(TugOutcome.win, r.store.match?.outcome)
        assertEquals(TugEndReason.rounds, r.store.match?.endReason)
        assertEquals(listOf(TugOutcome.win, TugOutcome.win), r.store.match?.roundResults)
        assertEquals(0, finished, "연습판은 미션 · 전적이 없다")
        assertEquals(0, r.server.calls.size)

        r.store.practiceLevel = TugBotLevel.hard
        r.store.startPractice()
        r.up += 3 + 21
        r.store.tick()
        assertFalse(r.store.match?.isFinished == true)
        assertEquals(listOf(TugOutcome.loss), r.store.match?.roundResults)
        assertEquals(2, r.store.match?.roundNo)
        r.up += 4 + 21
        r.store.tick()
        assertEquals(TugOutcome.loss, r.store.match?.outcome)
        assertEquals(listOf(TugOutcome.loss, TugOutcome.loss), r.store.match?.roundResults, "안 누르면 두 판 내리 진다")
    }
}
