// 원본: Tests/checkTests/V03xxTugStoreTests.swift @ feat/aing-tug(맥 줄다리기 스토어 시험을 옮김) — Android
//
// 아잉 줄다리기 와이어 · 스토어 계약. **모양이 아니라 결과를 잰다.** 서버 응답은 하네스에서 RPC 를 실제로 부른 원문(Tests/checkTests/Fixtures/tug-rpc —
// 맥 시험과 같은 파일, 사람 · 판 번호는 지어낸 값)과 서버 `tug__state` 모양으로 손으로 쓴 한 장을 넣는다. 단언마다 결함 변이에서 갈리는 기준선을 둔다.
package com.yehsung.aingcheck.core.stores.tug

import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.decodeFixture
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.games.TugActionResponse
import com.yehsung.aingcheck.core.wire.games.TugEndReason
import com.yehsung.aingcheck.core.wire.games.TugLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TugRPCStatus
import com.yehsung.aingcheck.core.wire.games.TugRankingResponse
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val FIX = "Tests/checkTests/Fixtures/tug-rpc"
private const val ME = "00000000-0000-4000-8000-000000000001"
private const val PEER = "00000000-0000-4000-8000-000000000002"

private fun action(name: String): TugActionResponse = decodeFixture(FIX, name, TugActionResponse.serializer())
private fun actionJSON(json: String): TugActionResponse = SwiftJson.decode(TugActionResponse.serializer(), json)

/** 손으로 쓴 state 한 장(서버 `tug__state` 모양 — 맥 시험 `tsState` 와 같은 글자). 시각은 서버 ms. */
private fun stateJSON(
    status: String = "active", nowMs: Double, startMs: Double? = null, meReady: Boolean = true, opReady: Boolean = true, meSeq: Int = 1,
    meHits: List<Int?> = emptyList(), opHits: List<Int?> = emptyList(), result: String? = null, winner: String? = null, reason: String? = null,
    finalPos: Int? = null,
): String {
    fun arr(a: List<Int?>) = "[" + a.joinToString(",") { it?.toString() ?: "null" } + "]"
    fun zeros(n: Int) = "[" + List(n) { "0" }.joinToString(",") + "]"
    fun str(v: String?) = v?.let { "\"$it\"" } ?: "null"
    val start = startMs?.let { it.toLong().toString() } ?: "null"
    val final = finalPos?.let { """{"pos": $it, "decided_beat": 7}""" } ?: "null"
    return """
    {"status": "ok", "state": {"match_id": "aaaaaaaa-0000-4000-8000-0000000000aa", "status": "$status", "stake": 3,
      "server_now_ms": ${nowMs.toLong()}, "start_at_ms": $start, "beats": 41, "line": 15, "duration_ms": 20000,
      "report_ms": 1000, "countdown_ms": 3000,
      "me": {"id": "$ME", "display_name": "시험사용자1", "ready": $meReady, "seq": $meSeq, "hits": ${arr(meHits)}, "extras": ${zeros(meHits.size)}},
      "opponent": {"id": "$PEER", "display_name": "시험사용자2", "ready": $opReady, "seq": 1, "hits": ${arr(opHits)}, "extras": ${zeros(opHits.size)}},
      "result": ${str(result)}, "winner": ${str(winner)}, "end_reason": ${str(reason)}, "final": $final, "my_device": null,
      "frames": {"on": true, "topic": "tug:aaaaaaaa-0000-4000-8000-0000000000aa"}, "ruby_balance": 27}}
    """.trimIndent()
}

@OptIn(ExperimentalCoroutinesApi::class)
class TugStoreTest {
    private class Rig(val store: TugStore, val server: DuelStubServer) {
        var up: Double = 100.0
        var now: SwiftDate = SwiftDate(1_800_000_000.0)
    }

    private fun TestScope.rig(me: String = ME, duels: Boolean = true): Rig {
        val server = DuelStubServer(this)
        lateinit var rig: Rig
        val clock = { rig.now }
        val host = FakeDuelHost(server.service(clock), me, AppConfig(duelsEnabled = duels), clock)
        val store = TugStore(host, storeScope(), clock)
        rig = Rig(store, server)
        store.loopStepSeconds = 3_600.0
        store.outgoingPollSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.makeFrameChannel = { null }
        store.uptime = { rig.up }
        return rig
    }

    // MARK: 기권(판 22 · 아이폰 V1032ResignNoticeTests 와 같은 규칙)

    @Test
    fun resignSaysWhetherItReachedTheServer() = runTest {
        val r = rig()
        assertTrue(r.store.resign(), "판이 없으면 기권할 것도 없다")
        val nowMs = r.now.timeIntervalSince1970 * 1000
        r.store.applyState(actionJSON(stateJSON(nowMs = nowMs, startMs = nowMs - 5_000)).state!!)
        r.server.queue(
            "tug_resign", StubReply.Offline,
            StubReply.Json(stateJSON(status = "finished", nowMs = nowMs, startMs = nowMs - 5_000, result = "opponent_win", winner = PEER, reason = "resign")),
        )
        assertFalse(r.store.resign(), "끊겼는데 갔다고 한다")
        assertFalse(r.store.match!!.isFinished, "못 닿은 기권이 판을 끝냈다")
        assertEquals(TugNoticeText.checkConnection, r.store.notice)
        assertTrue(r.store.resign())
        assertTrue(r.store.match!!.isFinished)
        assertEquals(TugOutcome.loss, r.store.match!!.outcome)
        assertEquals(2, r.server.count("tug_resign"))
    }

    // MARK: 와이어

    @Test
    fun lobbyAndReportDecode() {
        val lobby = decodeFixture(FIX, "lobby", TugLobbyResponse.serializer())
        assertEquals(TugRPCStatus.ok, lobby.status)
        assertEquals(listOf(3L, 5L, 10L), lobby.stakes)
        val invite = lobby.me!!.incoming!!.single()
        assertEquals(ME, invite.from?.id)
        assertEquals(3L, invite.stake)
        assertEquals(27L, lobby.me!!.rubyBalance)
        assertTrue((lobby.users ?: emptyList()).size >= 3 && lobby.users!!.all { it.capable == true })
        val light = decodeFixture(FIX, "lobby_light", TugLobbyResponse.serializer())
        assertEquals(emptyList(), light.users)
        assertNull(light.me?.wins, "가벼운 로비는 전적을 싣지 않는다")
        assertEquals(PEER, light.me?.outgoing?.to?.id)

        val state = action("report_playing").state!!
        assertTrue(state.isActive && state.startAtMs != null)
        assertEquals("tug:" + state.matchId, state.frames?.activeTopic)
        assertEquals(listOf(0L, 20L, -30L, 55L), state.me?.hits)
        assertEquals(listOf(40L, null, -90L, 150L, 10L), state.opponent?.hits, "배열 안 null 이 살아남는다")
        val finished = action("report_finished").state!!
        assertTrue(finished.isFinished)
        assertEquals("challenger_win", finished.result)
        assertEquals(TugEndReason.pull, finished.endReason)
        assertEquals(16L, finished.final?.pos)
        assertEquals(-16L, action("state_finished_loser").state!!.final?.pos, "상대 시점은 부호가 반대")
        val invalid = action("challenge_invalid")
        assertEquals(TugRPCStatus.invalid, invalid.status)
        val ranking = decodeFixture(FIX, "ranking", TugRankingResponse.serializer())
        assertEquals(1L, ranking.rows?.first()?.rank)
        assertTrue(ranking.rows!!.all { it.points == (it.wins ?: 0) - (it.losses ?: 0) })
    }

    @Test
    fun statusVocabulary() {
        assertEquals(TugRPCStatus.suspended, actionJSON("""{"status":"suspended"}""").status)
        assertEquals(TugRPCStatus.unknown, actionJSON("""{"status":"brand_new"}""").status, "모르는 값은 unknown")
        assertTrue(TugNoticeText.status(TugRPCStatus.suspended)?.contains("정지") == true)
    }

    // MARK: 받은 신청

    @Test
    fun invitesSurfaceOnceAndDropWhenBlockedOrExpired() = runTest {
        val r = rig(me = PEER)
        r.server.respondWith("tug_lobby") { _, _ -> StubReply.Json(com.yehsung.aingcheck.core.stores.gomoku.fixtureText(FIX, "lobby")) }
        val arrived = mutableListOf<String>()
        r.store.onInviteArrived = { arrived += it.matchId ?: "" }
        r.store.refreshLobby()
        settle()
        assertTrue(r.store.hasIncomingInvite)
        assertEquals(1, arrived.size)
        r.store.refreshLobby()
        settle()
        assertEquals(1, arrived.size, "같은 신청은 한 번만 알린다")
        r.store.hiddenPeerIDs = setOf(ME)
        assertFalse(r.store.hasIncomingInvite, "차단한 사람의 신청은 안 보인다")
        r.store.hiddenPeerIDs = emptySet()
        assertTrue(r.store.hasIncomingInvite, "기준선: 차단을 풀면 다시 보인다")
        r.now = SwiftDate(r.now.timeIntervalSince1970 + 61)
        r.store.pruneExpiredInvites()
        assertFalse(r.store.hasIncomingInvite, "1분이 지나면 걷힌다")
    }

    @Test
    fun duelsFlagOffSendsNoChallengeOrAccept() = runTest {
        val r = rig(duels = false)
        r.store.challenge(PEER)
        r.store.respond("aaaaaaaa-0000-4000-8000-000000000001", accept = true)
        settle()
        assertEquals(0, r.server.count("tug_challenge"))
        assertEquals(0, r.server.count("tug_respond"), "판돈 깃발이 꺼진 빌드는 신청 · 수락을 내지 않는다")
        r.store.respond("aaaaaaaa-0000-4000-8000-000000000001", accept = false)
        settle()
        assertEquals(1, r.server.count("tug_respond"), "기준선: 거절은 깃발과 무관하게 나간다")
    }

    // MARK: 판 흐름

    @Test
    fun reportFlowReadyThenClosedBeats() = runTest {
        val r = rig()
        val nowMs = r.now.timeIntervalSince1970 * 1000
        r.server.respondWith("tug_report") { _, index ->
            StubReply.Json(
                if (index == 0) stateJSON(nowMs = nowMs, startMs = nowMs + 3000, meSeq = 1)
                else stateJSON(nowMs = nowMs + 5300, startMs = nowMs + 3000, meSeq = 2, meHits = listOf(0, 0, 0, 0), opHits = listOf(null, null, null, null, null)),
            )
        }
        var started = 0
        r.store.onMatchStarted = { started += 1 }
        r.store.applyState(actionJSON(stateJSON(nowMs = nowMs, meReady = false, opReady = false, meSeq = 0)).state!!)
        assertEquals(1, started)
        assertEquals(TugScreen.waiting, r.store.snapshot(r.up).screen)
        r.store.tick()
        settle()
        assertEquals(0, r.server.count("tug_report"), "화면이 안 보이면 준비하지 않는다")
        r.store.isWindowVisible = true
        r.store.tick()
        settle()
        assertEquals(1, r.server.count("tug_report"))
        val ready = r.server.bodies("tug_report")[0]
        assertEquals(0, ready["p_hits"]!!.jsonArray.size)
        assertEquals(1, ready["p_seq"]!!.jsonPrimitive.int)
        assertEquals(103.0, r.store.startUptime)
        assertEquals(TugScreen.countdown, r.store.snapshot(r.up).screen)
        for (k in 0 until 4) {
            r.up = 103.0 + TugRules.beatTimes[k] / 1000.0
            assertTrue(r.store.press())
        }
        r.up = 103.0 + 2.3
        r.store.tick()
        settle()
        assertEquals(2, r.server.count("tug_report"))
        val report = r.server.bodies("tug_report")[1]
        assertEquals(setOf("p_protocol", "p_match_id", "p_seq", "p_hits", "p_extras", "p_round"), report.keys)
        assertEquals(List(4) { JsonPrimitive(0) }, report["p_hits"]!!.jsonArray.toList())
        assertEquals(2, report["p_seq"]!!.jsonPrimitive.int)
        val shot = r.store.snapshot(r.up)
        assertEquals(TugScreen.playing, shot.screen)
        assertEquals(12, shot.myPower)
        assertEquals(0, shot.opponentPower)
        assertEquals(12, shot.position)
        assertEquals(TugRules.Grade.great, shot.lastGrade)
        assertEquals(18, shot.remainingSeconds)
    }

    @Test
    fun resumeAppendsOnServerPrefixKeepingNulls() = runTest {
        val r = rig()
        val nowMs = r.now.timeIntervalSince1970 * 1000
        r.server.respondWith("tug_report") { _, _ -> StubReply.Json(stateJSON(nowMs = nowMs, startMs = nowMs - 3000, meSeq = 4, meHits = listOf(10, null, 30))) }
        r.up = 50.0
        r.store.isWindowVisible = true
        r.store.applyState(actionJSON(stateJSON(nowMs = nowMs, startMs = nowMs - 2000, meSeq = 3, meHits = listOf(10, null, 30))).state!!)
        r.up += 1.3
        r.store.press()
        r.store.tick()
        settle()
        assertEquals(1, r.server.count("tug_report"))
        val body = r.server.lastBody("tug_report")
        val hits = body["p_hits"]!!.jsonArray
        assertEquals(6, hits.size)
        assertEquals(JsonPrimitive(10), hits[0])
        assertEquals(JsonNull, hits[1], "앞 세 박자는 서버 값 그대로 — null 도 null 로")
        assertEquals(JsonPrimitive(30), hits[2])
        assertEquals(4, body["p_seq"]!!.jsonPrimitive.int)
    }

    @Test
    fun framesOnlyExtendTheOpponentPrefix() = runTest {
        val r = rig()
        r.store.applyState(actionJSON(stateJSON(nowMs = 1.0, startMs = 0.0, opHits = listOf(0, 10))).state!!)
        r.store.applyFrame(TugFrame(sender = "someone-else", seq = 1, hits = listOf(0, 10, 20), extras = listOf(0, 0, 0)))
        assertEquals(listOf<Int?>(0, 10), r.store.match?.opponentHits)
        r.store.applyFrame(TugFrame(sender = PEER, seq = 1, hits = listOf(5, 10, 20), extras = listOf(0, 0, 0)))
        assertEquals(listOf<Int?>(0, 10), r.store.match?.opponentHits, "앞부분이 다르면 버린다")
        r.store.applyFrame(TugFrame(sender = PEER.uppercase(), seq = 2, hits = listOf(0, 10, null), extras = listOf(0, 0, 0)))
        assertEquals(listOf(0, 10, null), r.store.match?.opponentHits)
        r.store.applyState(actionJSON(stateJSON(nowMs = 2.0, startMs = 0.0, meSeq = 2, opHits = listOf(0, 10))).state!!)
        assertEquals(listOf(0, 10, null), r.store.match?.opponentHits, "보고 응답이 짧아도 되감지 않는다")
    }

    @Test
    fun finishedMatchSettlesOnceAndStaysFolded() = runTest {
        val r = rig()
        var finished = 0
        r.store.onMatchFinished = { finished += 1 }
        r.store.applyState(actionJSON(stateJSON(nowMs = 1.0, startMs = 0.0)).state!!)
        val done = actionJSON(
            stateJSON(status = "finished", nowMs = 2.0, startMs = 0.0, meSeq = 3, result = "challenger_win", winner = ME, reason = "pull", finalPos = 16),
        ).state!!
        r.store.applyState(done)
        r.store.applyState(done)
        assertEquals(1, finished, "미션 꼬리는 한 번")
        assertEquals(TugOutcome.win, r.store.match?.outcome)
        assertEquals(3L, r.store.match?.rubyDelta)
        assertEquals(TugEndReason.pull, r.store.match?.endReason)
        val shot = r.store.snapshot(r.up)
        assertEquals(TugScreen.finished, shot.screen)
        assertEquals(15, shot.position, "줄 자리는 선까지만")
        r.store.backToLobby()
        assertNull(r.store.match)
        assertEquals(TugStore.ApplyOutcome.ignored, r.store.applyState(done), "접은 판은 다시 안 뜬다")
    }

    // MARK: 연습판

    @Test
    fun practiceWinsOnBeatLosesWhenIdleAndNeverCountsMissions() = runTest {
        val r = rig()
        r.up = 10.0
        r.store.practiceSeed = { 7uL }
        r.store.practiceLevel = TugBotLevel.easy
        var finished = 0
        r.store.onMatchFinished = { finished += 1 }
        r.store.startPractice()
        assertTrue(r.store.match?.isPractice == true)
        assertEquals(TugScreen.countdown, r.store.snapshot(r.up).screen)
        assertFalse(r.store.press(), "카운트다운 중에는 안 센다")
        for (k in 0 until TugRules.beats) {
            r.up = 13.0 + TugRules.beatTimes[k] / 1000.0
            r.store.press()
            r.up += 0.3
            r.store.tick()
            if (r.store.match?.isFinished == true || r.store.match?.roundNo != 1) break
        }
        // 세 판 두 판(12-11) — 첫 판을 끌어오면 다음 판으로 넘어간다(끝까지는 TugRoundsTest 가 잰다).
        assertEquals(listOf(TugOutcome.win), r.store.match?.roundResults)
        assertTrue((r.store.match?.roundPos?.firstOrNull() ?: 0) >= TugRules.line)
        assertEquals(0, finished, "연습판은 미션 · 전적이 없다")
        assertEquals(0, r.server.calls.size, "연습판은 서버에 아무것도 보내지 않는다")
        r.store.practiceLevel = TugBotLevel.hard
        r.store.startPractice()
        r.up += 3 + 21
        r.store.tick()
        assertEquals(listOf(TugOutcome.loss), r.store.match?.roundResults, "안 누르면 진다")
    }
}
