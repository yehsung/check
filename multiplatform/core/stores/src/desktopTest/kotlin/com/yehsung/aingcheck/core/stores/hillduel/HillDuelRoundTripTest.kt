// 원본: Tests/checkTests/V04xxHillDuelRoundTripTests.swift @ 0e7a0174 · bb540cd4(feat/hill-drive-1206 — 맥 1:1 왕복 시험) — Android
//
// 아잉 언덕 드라이브 1:1 — **가짜 서버 + 진짜 스토어 둘** 왕복 시험(메모 stub-tests-hide-roundtrip-bugs).
// 스텁 시험은 서버가 무엇을 적는지 모른다: 시간 하한으로 깎인 거리 · 카운트다운 중 안 적힘 · 250ms 하한 · 결승 뒤 굳음 · 15초 침묵 패 · 판정 순서.
// 그래서 여기 가짜 서버는 계약(CONTRACT-hill-duel.md §2 · §4.5 · §5)의 규칙을 그대로 **계산**하고, 두 사람의 진짜 스토어가 같은 가상 시계 위에서
// 신청 → 수락 → 준비 → 3-2-1 → 경주 → 결과까지 서로 겨룬다(초인종은 시험이 handleSignal 로 울린다). 서버 정규화도 흉내 낸다: uuid 는 대소문자
// 없이 받아 소문자로 돌려준다 · 적힌 거리는 서버 값이 이긴다 · seq 는 늘기만.
// 시험 DB 는 쓰지 않는다(이 갈래 규칙) — 여기서 재는 것은 "앱이 서버의 답을 믿고 끝까지 가는가"다.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.longOrNull
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** 두 스토어 · 가짜 서버가 함께 보는 가상 시계. */
private class HdrClock {
    var wall: Double = HD_WALL0
    var up: Double = 9_000.0
    val nowMs: Long get() = (wall * 1_000).roundToLong()
    fun advance(seconds: Double) {
        wall += seconds
        up += seconds
    }
}

/** 계약대로 계산하는 가짜 hill_duel 서버(한 판 · 두 사람). 맥 `HDRServer` 와 같은 식. */
private class HdrServer(val clock: HdrClock, users: List<String>, val minMsPerM: Long) {
    class Player {
        var readyAt: Long? = null
        var seq = 0L
        var dist = 0L
        var goalAt: Long? = null
        var outAt: Long? = null
        var lastSeen: Long? = null
        var lastWrite: Long? = null

        /** 판 중(시작 뒤 · 결승/연료 끝 전) 두 보고 사이 가장 긴 틈(ms). */
        var maxGap = 0L
    }

    class Match(val id: String, val challenger: String, val opponent: String, val stake: Long, val createdAt: Long) {
        var status = "pending"
        var acceptedAt: Long? = null
        var startAt: Long? = null
        var finishedAt: Long? = null
        var result: String? = null
        var winner: String? = null
        var endReason: String? = null
        val players = LinkedHashMap<String, Player>()
    }

    data class Report(val user: String, val at: Long, val seq: Long, val dist: Long, val out: Boolean, val written: Boolean, val stale: Boolean = false)

    val goalM = 1_000L
    val limitS = 180L
    val seed = HD_SEED
    var match: Match? = null
        private set
    val ruby = LinkedHashMap<String, Long>().also { m -> users.forEach { m[it] = 50 } }
    var staleCount = 0
        private set
    var requestCount = 0
        private set
    val reports = mutableListOf<Report>()

    private fun obj(vararg pairs: Pair<String, Any?>): JsonObject = JsonObject(pairs.associate { (k, v) -> k to el(v) })
    private fun el(v: Any?): JsonElement = when (v) {
        null -> JsonNull
        is JsonElement -> v
        is String -> JsonPrimitive(v)
        is Number -> JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        is List<*> -> JsonArray(v.map { el(it) })
        else -> error("모르는 값 $v")
    }

    fun handle(caller: String, rpc: String, args: JsonObject): StubReply? {
        requestCount += 1
        val now = clock.nowMs
        settle(now)
        fun s(key: String) = (args[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
        fun l(key: String) = (args[key] as? JsonPrimitive)?.longOrNull
        fun b(key: String) = (args[key] as? JsonPrimitive)?.booleanOrNull
        val body: JsonElement = when (rpc) {
            HillDuelWire.doorRPC -> JsonPrimitive(1)
            HillDuelWire.RPC.lobby -> lobby(caller, b("p_users") ?: true, now)
            HillDuelWire.RPC.challenge -> {
                val opponent = (s("p_opponent") ?: "").lowercase()
                val id = "dddddddd-0000-4000-8000-0000000000dd"
                match = Match(id, caller, opponent, l("p_stake") ?: 0, now)
                obj("status" to "ok", "match_id" to id, "expires_at_ms" to now + 60_000, "server_now_ms" to now)
            }
            HillDuelWire.RPC.respond -> respond(caller, s("p_match_id"), b("p_accept") ?: false, now)
            HillDuelWire.RPC.report -> report(caller, s("p_match_id"), l("p_seq") ?: 0, l("p_dist_m") ?: 0, b("p_out") ?: false, now)
            HillDuelWire.RPC.state -> {
                val m = match
                if (m == null || m.id != s("p_match_id")?.lowercase() || (caller != m.challenger && caller != m.opponent)) {
                    obj("status" to "not_found")
                } else {
                    obj("status" to "ok", "state" to state(caller, now))
                }
            }
            HillDuelWire.RPC.ranking -> obj("status" to "ok", "server_now_ms" to now, "rows" to emptyList<Any>())
            else -> return null
        }
        return StubReply.Json(body.toString())
    }

    private fun lobby(caller: String, users: Boolean, now: Long): JsonObject {
        val incoming = mutableListOf<JsonObject>()
        var outgoing: JsonObject? = null
        var active: String? = null
        match?.let { m ->
            if (m.status == "pending" && now < m.createdAt + 60_000) {
                val row = obj(
                    "match_id" to m.id, "stake" to m.stake, "expires_at_ms" to m.createdAt + 60_000, "terrain_version" to 2, "physics_version" to 4,
                    "from" to obj("id" to m.challenger, "display_name" to "도전자", "character" to "fox"),
                    "to" to obj("id" to m.opponent, "display_name" to "받는사람", "character" to "aing"),
                )
                if (m.opponent == caller) incoming += row
                if (m.challenger == caller) outgoing = row
            }
            if (m.status == "active" && (m.challenger == caller || m.opponent == caller)) active = m.id
        }
        val others = ruby.keys.filter { it != caller }.sorted().map { id ->
            obj("id" to id, "display_name" to "상대", "avatar_url" to null, "character" to "fox", "is_working" to true, "in_match" to false, "capable" to true, "focus_mode" to false)
        }
        // 가벼운 로비(p_users=false)는 전적 셋이 null(계약 §4.1).
        val record: Long? = if (users) 0 else null
        return obj(
            "status" to "ok", "server_now_ms" to now, "stakes" to listOf(3, 5, 10), "goal_m" to goalM, "limit_s" to limitS,
            "terrain_version" to 2, "physics_version" to 4,
            "me" to obj(
                "ruby_balance" to (ruby[caller] ?: 0), "wins" to record, "losses" to record, "draws" to record,
                "active_match_id" to active, "incoming" to incoming, "outgoing" to outgoing,
            ),
            "users" to if (users) others else emptyList(),
        )
    }

    private fun respond(caller: String, id: String?, accept: Boolean, now: Long): JsonObject {
        val m = match
        if (m == null || m.id != id?.lowercase() || m.opponent != caller) return obj("status" to "not_found")
        if (m.status != "pending") return obj("status" to "not_pending", "match_status" to m.status)
        if (!accept) {
            m.status = "declined"
            return obj("status" to "ok", "accepted" to false, "server_now_ms" to now)
        }
        m.status = "active"
        m.acceptedAt = now
        m.players[m.challenger] = Player()
        m.players[m.opponent] = Player()
        ruby[m.challenger] = (ruby[m.challenger] ?: 0) - m.stake
        ruby[m.opponent] = (ruby[m.opponent] ?: 0) - m.stake
        return obj("status" to "ok", "accepted" to true, "state" to state(caller, now))
    }

    private fun report(caller: String, id: String?, seq: Long, dist: Long, out: Boolean, now: Long): JsonObject {
        val m = match
        val p = m?.players?.get(caller)
        if (m == null || m.id != id?.lowercase() || p == null) return obj("status" to "not_found")
        // 서버 ⑧ 단조 가드(계약 §4.5 끝 줄 · hill_duel_report ⑧): seq 는 앞섰는데 거리가 줄면 같은 기기 → stale — 안 적고 last_seen 도 안 늘린다.
        // 앱을 다시 켜 엔진이 출발부터 다시 구른 뒤 엔진 거리를 그대로 보내면 여기 걸려 침묵 패로 간다(12-07 검토 — 그전 가짜 서버엔 이 가드가 없었다).
        if (m.status != "active" || seq <= p.seq || dist < p.dist) {
            staleCount += 1
            reports += Report(caller, now, seq, dist, out, false, stale = true)
            return obj("status" to "stale", "state" to state(caller, now))
        }
        p.seq = seq
        val start = m.startAt
        if (start != null && now >= start && p.goalAt == null && p.outAt == null) {
            p.maxGap = max(p.maxGap, now - max(p.lastSeen ?: start, start))
        }
        p.lastSeen = now
        var written = false
        if (p.readyAt == null) {
            p.readyAt = now // 첫 보고 = 준비(거리는 안 적힘)
            if (m.startAt == null && m.players.values.all { it.readyAt != null }) m.startAt = now + 3_000
        } else if (start != null && now >= start && p.goalAt == null && p.outAt == null && now <= start + limitS * 1_000 + 3_000 &&
            (p.lastWrite?.let { now - it >= 250 } ?: true)
        ) {
            val end = start + limitS * 1_000
            val floor = (min(now, end) - start) / minMsPerM
            p.dist = min(goalM, max(p.dist, min(dist, floor)))
            p.lastWrite = now
            written = true
            if (p.dist >= goalM && now <= end) p.goalAt = now
            if (out && now <= end) p.outAt = now
        }
        reports += Report(caller, now, seq, dist, out, written)
        settle(now)
        return obj("status" to "ok", "state" to state(caller, now))
    }

    // MARK: 판정(계약 §2 순서)

    private fun settle(now: Long) {
        val m = match ?: return
        if (m.status != "active") return
        val start = m.startAt
        if (start == null) {
            val accepted = m.acceptedAt
            if (accepted != null && now > accepted + 30_000) finish(m, now, null, "no_show")
            return
        }
        val end = start + limitS * 1_000
        val ids = listOf(m.challenger, m.opponent)
        val goals = ids.mapNotNull { id -> m.players[id]?.goalAt?.takeIf { it <= end }?.let { id to it } }
        if (goals.isNotEmpty()) {
            val best = goals.minOf { it.second }
            val firsts = goals.filter { it.second == best }
            finish(m, now, if (firsts.size == 1) firsts[0].first else null, "goal")
            return
        }
        if (ids.all { id -> m.players[id]?.outAt?.let { it <= end } == true }) {
            finish(m, now, farther(m), "fuel")
            return
        }
        val t = min(now, end)
        val silent = ids.filter { id ->
            val p = m.players[id] ?: return@filter false
            p.goalAt == null && p.outAt == null && t - max(p.lastSeen ?: start, start) > 15_000
        }
        if (silent.isNotEmpty()) {
            finish(m, now, if (silent.size == 1) ids.first { it != silent[0] } else null, "disconnect")
            return
        }
        if (now > end + 3_000) finish(m, now, farther(m), "time")
    }

    private fun farther(m: Match): String? {
        val a = m.players[m.challenger]?.dist ?: 0
        val b = m.players[m.opponent]?.dist ?: 0
        return if (a == b) null else if (a > b) m.challenger else m.opponent
    }

    private fun finish(m: Match, now: Long, winner: String?, reason: String) {
        m.status = "finished"
        m.finishedAt = now
        m.winner = winner
        m.endReason = reason
        m.result = if (winner == null) "draw" else if (winner == m.challenger) "challenger_win" else "opponent_win"
        if (winner != null && reason != "no_show") {
            ruby[winner] = (ruby[winner] ?: 0) + 2 * m.stake
        } else {
            ruby[m.challenger] = (ruby[m.challenger] ?: 0) + m.stake
            ruby[m.opponent] = (ruby[m.opponent] ?: 0) + m.stake
        }
    }

    // MARK: state(부르는 사람 시점 — 서버 hill_duel__state 의 칸 그대로)

    private fun state(caller: String, now: Long): JsonObject {
        val m = match ?: return JsonObject(emptyMap())
        val peer = if (caller == m.challenger) m.opponent else m.challenger
        fun person(id: String): JsonObject {
            val p = m.players[id] ?: Player()
            return obj(
                "id" to id, "display_name" to if (id == m.challenger) "도전자" else "받는사람", "avatar_url" to null, "character" to "fox",
                "ready" to (p.readyAt != null), "seq" to p.seq, "dist_m" to p.dist, "goal_at_ms" to p.goalAt, "out_at_ms" to p.outAt,
                "last_seen_ms" to p.lastSeen,
            )
        }
        val end = m.startAt?.let { it + limitS * 1_000 }
        val final = if (m.status == "finished") obj("me_m" to (m.players[caller]?.dist ?: 0), "opponent_m" to (m.players[peer]?.dist ?: 0)) else null
        return obj(
            "match_id" to m.id, "status" to m.status, "stake" to m.stake, "seed" to if (m.acceptedAt == null) null else seed,
            "terrain_version" to 2, "physics_version" to 4, "goal_m" to goalM, "limit_s" to limitS, "server_now_ms" to now,
            "accepted_at_ms" to m.acceptedAt, "ready_deadline_ms" to m.acceptedAt?.plus(30_000), "start_at_ms" to m.startAt,
            "end_at_ms" to end, "grace_end_ms" to end?.plus(3_000), "finished_at_ms" to m.finishedAt, "report_ms" to 1_000,
            "checkpoint_ms" to 3_000, "silence_ms" to 15_000, "countdown_ms" to 3_000, "frame_ms" to 200, "me" to person(caller),
            "opponent" to person(peer), "result" to m.result, "winner" to m.winner, "end_reason" to m.endReason, "final" to final,
            "my_device" to "this", "frames" to null, "ruby_balance" to (ruby[caller] ?: 0),
        )
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class HillDuelRoundTripTest {
    private val a = "0000000a-0000-4000-8000-00000000000a"
    private val b = "0000000b-0000-4000-8000-00000000000b"

    private class Side(val store: HillDuelStore, val host: FakeDuelHost)

    private fun TestScope.side(server: HdrServer, clock: HdrClock, userID: String): Side {
        val stub = DuelStubServer(this)
        for (rpc in HillDuelWire.RPC.all + HillDuelWire.doorRPC) stub.respondWith(rpc) { body, _ -> server.handle(userID, rpc, body) }
        val wall = { SwiftDate(clock.wall) }
        val host = FakeDuelHost(stub.service(wall), userID, AppConfig(duelsEnabled = true), wall)
        val store = HillDuelStore(host, storeScope(), wall)
        // 가속만 밟는 대본(1,000 m 결승)은 고전 코스 판에서 잰다 — 묘기 코스는 HillStuntGoldenTest.
        store.course = HillGame.Course.classic
        store.uptime = { clock.up }
        store.loopStepSeconds = 3_600.0
        store.pollStepSeconds = 3_600.0
        store.outgoingPollSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.appBuild = { 1 }
        store.makeFrameChannel = { null }
        return Side(store, host)
    }

    /**
     * 없으면(스텁만 있으면 초록으로 지나가는 결함):
     *  · 엔진이 결승인데 서버가 시간 하한으로 깎아 적으면 앱이 '결승 보냈음'으로 멈춰 영영 결승이 안 선다(1초마다 다시 보내야 한다).
     *  · 연료가 떨어진 쪽이 p_out 없이 보고를 끊으면 15초 침묵 패가 된다 · 멈춰 선 차가 보고를 아끼면 침묵 패가 된다.
     *  · 대문자로 보낸 상대 id · 서버가 소문자로 돌려준 winner 를 앱이 그대로 비교하면 이긴 사람이 '졌어요'를 본다.
     */
    @Test
    fun fullRaceAgainstTheContractServer() = runTest {
        val clock = HdrClock()
        val server = HdrServer(clock, listOf(a, b), minMsPerM = 100)
        val sa = side(server, clock, a)
        val sb = side(server, clock, b)
        val storeA = sa.store
        val storeB = sb.store
        var finishedA = 0
        var finishedB = 0
        var startedA = 0
        val invitesB = mutableListOf<String>()
        storeA.onMatchFinished = { finishedA += 1 }
        storeB.onMatchFinished = { finishedB += 1 }
        storeA.onMatchStarted = { startedA += 1 }
        storeB.onInviteArrived = { invitesB += it.matchId ?: "" }

        // 문 · 로비 · 신청(상대 id 를 대문자로 — 서버가 소문자로 받는다).
        storeA.refreshDoor(force = true)
        storeB.refreshDoor(force = true)
        assertTrue(storeA.doorOpen && storeB.doorOpen)
        storeA.isWindowVisible = true
        storeA.loadLobby(users = true)
        storeA.challenge(b.uppercase())
        assertEquals(b, storeA.outgoing?.to?.id, "보낸 신청이 로비에 섰다(소문자)")

        // B 에게 초인종 → 로비 → 받은 신청 → 수락(창이 열린다 · 준비 문이 열린다).
        storeB.handleSignal()
        settle()
        assertTrue(storeB.hasIncomingInvite)
        assertEquals(1, invitesB.size)
        val invite = storeB.visibleInvites.first()
        storeB.respond(invite.matchId!!, accept = true)
        settle()
        assertEquals(HD_SEED, storeB.match?.seed)
        assertTrue(storeB.isWindowVisible && storeB.game != null)
        storeA.handleSignal()
        settle()
        assertTrue(storeA.match != null && storeA.game != null)
        assertEquals(1, startedA)
        assertEquals(47L, sa.host.rubyBalance, "수락 순간 양쪽 −판돈 3")
        assertEquals(47L, sb.host.rubyBalance)

        // 가상 시계로 달린다(50ms 걸음). A 는 3-2-1 동안 가속을 밟아 두고 놓지 않는다 · B 는 아무것도 안 누른다.
        var engineGoalAt: Double? = null
        var outAtB: Double? = null
        var startUp: Double? = null
        var elapsed = 0.0
        while (elapsed < 260 && !(storeA.match?.isFinished == true && storeB.match?.isFinished == true)) {
            storeA.tick()
            storeB.tick()
            if (storeA.acceptsPedals && !storeA.gasHeld) storeA.pedal(gas = true, down = true)
            if (startUp == null) startUp = storeA.startUptime
            val s = startUp
            if (engineGoalAt == null && storeA.game?.endReason == HillGame.EndReason.goal && s != null) engineGoalAt = clock.up - s
            if (outAtB == null && storeB.game?.endReason == HillGame.EndReason.outOfCoffee && s != null) outAtB = clock.up - s
            settle()
            clock.advance(0.05)
            elapsed += 0.05
        }

        val m = assertNotNull(server.match)
        val start = assertNotNull(m.startAt)
        val goalA = assertNotNull(m.players[a]?.goalAt, "서버에 A 결승이 안 섰다")
        assertEquals("finished", m.status)
        assertEquals("goal", m.endReason)
        assertEquals(a, m.winner)
        // 엔진은 85.36초(10,243걸음)에 결승 — 맥 엔진과 같은 판 · 같은 입력이면 같은 걸음(세 기기 같은 길).
        val engineGoal = assertNotNull(engineGoalAt)
        assertTrue(abs(engineGoal - 10_243.0 / 120) < 0.06, "엔진 결승 ${engineGoal}초")
        assertTrue(goalA - start in 100_000..101_300, "서버 결승 ${goalA - start}ms — 하한 뒤 1초 안에 다시 보내 섰어야 한다")
        assertTrue((goalA - start) / 1_000.0 - engineGoal > 14, "★ 기준선: 엔진 결승과 서버 결승이 갈렸다(하한이 실제로 깎았다)")
        val resent = server.reports.count { it.user == a && it.dist == 1_000L }
        assertTrue(resent >= 14, "결승 거리 보고를 하한이 풀릴 때까지 다시 보냈다 — ${resent}번")
        // B 는 30초에 커피가 떨어졌고 p_out 으로 곧바로 알렸다 → 그 뒤 침묵해도 지지 않는다.
        val outB = assertNotNull(m.players[b]?.outAt)
        assertTrue(abs((outB - start) / 1_000.0 - 30) < 0.5, "B 연료 끝 ${outB - start}ms")
        assertTrue(abs((outAtB ?: 0.0) - 30) < 0.1)
        // 침묵: 판 중 두 보고 사이 가장 긴 틈 — 15초 패와 멀다(방송이 없으니 1초마다).
        assertTrue((m.players[a]?.maxGap ?: Long.MAX_VALUE) <= 1_400, "가장 긴 틈 A ${m.players[a]?.maxGap}ms")
        assertTrue((m.players[b]?.maxGap ?: Long.MAX_VALUE) <= 1_400, "가장 긴 틈 B ${m.players[b]?.maxGap}ms")
        assertEquals(0, server.staleCount, "seq 는 늘기만 — 서버가 stale 을 ${server.staleCount}번 돌려줬다")

        // 두 앱의 결과가 서버와 같다(winner 는 소문자 uuid).
        val matchA = assertNotNull(storeA.match)
        val matchB = assertNotNull(storeB.match)
        assertEquals(HillDuelOutcome.win, matchA.outcome)
        assertEquals(HillDuelEndReason.goal, matchA.endReason)
        assertEquals(3L, matchA.rubyDelta)
        assertEquals(1_000, matchA.finalMe)
        assertEquals(0, matchA.finalOpponent)
        assertEquals(HillDuelOutcome.loss, matchB.outcome)
        assertEquals(-3L, matchB.rubyDelta)
        assertEquals(1_000, matchB.finalOpponent)
        assertEquals(53L, sa.host.rubyBalance, "승자 +2×판돈")
        assertEquals(47L, sb.host.rubyBalance)
        assertEquals(53L, server.ruby[a])
        assertEquals(47L, server.ruby[b])
        assertEquals(1, finishedA, "판 끝 알림(미션 새로 읽기)은 한 번씩")
        assertEquals(1, finishedB)
        assertEquals(2, storeA.game?.crashCount, "같은 씨앗 · 같은 입력 = 맥 엔진 시험과 같은 판(넘어짐 둘)")
        assertEquals(HillDuelScreen.finished, storeA.snapshot(clock.up).screen)
        assertTrue(!storeA.gasHeld, "끝나면 페달을 놓는다")
    }

    /** 없으면: 넘어져 멈춘 3초 · 결승 뒤 상대를 기다리는 동안 보고를 멈춘 쪽이 15초 침묵으로 진다 — 또는 거꾸로, 정말 끊긴 쪽이 안 진다. */
    @Test
    fun silentSideLosesByDisconnect() = runTest {
        val clock = HdrClock()
        val server = HdrServer(clock, listOf(a, b), minMsPerM = 45)
        val storeA = side(server, clock, a).store
        val storeB = side(server, clock, b).store
        storeA.isWindowVisible = true
        storeA.refreshDoor(force = true)
        storeA.challenge(b)
        storeB.isWindowVisible = true
        storeB.refreshDoor(force = true)
        storeB.loadLobby(users = true)
        val invite = storeB.visibleInvites.first()
        storeB.respond(invite.matchId!!, accept = true)
        settle()
        storeA.handleSignal()
        settle()
        assertTrue(storeA.game != null)
        // 둘 다 준비 · 시작 뒤 5초까지는 둘 다 돈다. 그 뒤 B 의 앱이 사라진다(tick 을 더 안 부른다 — 판 루프는 1시간 박자라 안 돈다).
        var elapsed = 0.0
        var bGone = false
        while (elapsed < 60 && storeA.match?.isFinished != true) {
            storeA.tick()
            if (!bGone) storeB.tick()
            val s = storeA.startUptime
            if (s != null && clock.up - s > 5) bGone = true
            settle()
            clock.advance(0.05)
            elapsed += 0.05
        }
        val m = assertNotNull(server.match)
        assertEquals("disconnect", m.endReason)
        assertEquals(a, m.winner)
        val finishedAt = assertNotNull(m.finishedAt)
        val start = assertNotNull(m.startAt)
        val lastB = assertNotNull(m.players[b]?.lastSeen)
        assertTrue(lastB - start in 4_001..5_999, "B 는 시작 뒤 5초 언저리까지 보고했다 — ${lastB - start}ms")
        assertTrue(finishedAt - lastB in 15_001..16_200, "B 의 마지막 보고 + 15초 뒤(다음 A 보고에서) 닫혀야 한다 — ${finishedAt - lastB}ms")
        assertEquals(HillDuelOutcome.win, storeA.match?.outcome)
        assertEquals(HillDuelEndReason.disconnect, storeA.match?.endReason)
        // ★ 기준선: A 는 같은 동안 페달을 안 밟아 0 m 인데도 지지 않았다(거리가 아니라 보고가 침묵을 막는다).
        assertEquals(0, storeA.game?.score)
    }

    /**
     * 없으면(12-07 안드로이드 1:1 검토): 판 중에 앱이 죽었다 다시 켜지면 새 엔진은 출발선부터 손 뗀 채 다시 굴러 서버에 적힌 거리보다 짧다.
     * 그 거리를 그대로 보내면 서버 단조 가드가 `stale`(안 적힘 · last_seen 안 늘어남)로 돌려 — 1초마다 보고해도 — 15초 뒤 **침묵 패**가 되고,
     * 커피가 떨어져도 `p_out` 이 안 적힌다. 계약 §4.5: `p_dist_m` 은 줄지 않는다 · 다시 켜면 `me.seq + 1` 부터.
     */
    @Test
    fun restartedAppKeepsItsServerDistanceAndDoesNotLoseBySilence() = runTest {
        val clock = HdrClock()
        val server = HdrServer(clock, listOf(a, b), minMsPerM = 100)
        val storeA = side(server, clock, a).store
        val storeB = side(server, clock, b).store
        storeA.isWindowVisible = true
        storeA.refreshDoor(force = true)
        storeA.challenge(b)
        storeB.isWindowVisible = true
        storeB.refreshDoor(force = true)
        storeB.loadLobby(users = true)
        storeB.respond(storeB.visibleInvites.first().matchId!!, accept = true)
        settle()
        storeA.handleSignal()
        settle()
        assertTrue(storeA.game != null && storeB.game != null)

        // 둘 다 가속을 밟고 출발 뒤 20초를 달린다.
        var elapsed = 0.0
        while (elapsed < 60) {
            storeA.tick()
            storeB.tick()
            if (storeA.acceptsPedals && !storeA.gasHeld) storeA.pedal(gas = true, down = true)
            if (storeB.acceptsPedals && !storeB.gasHeld) storeB.pedal(gas = true, down = true)
            settle()
            val s = storeA.startUptime
            if (s != null && clock.up - s >= 20) break
            clock.advance(0.05)
            elapsed += 0.05
        }
        val m = assertNotNull(server.match)
        val start = assertNotNull(m.startAt)
        val before = assertNotNull(m.players[b]).dist
        assertTrue(before > 50, "B 는 20초 동안 서버에 ${before} m 를 적었다")
        val seqBefore = assertNotNull(m.players[b]).seq

        // B 의 앱이 죽는다(옛 스토어는 더 안 돈다) → 1초 뒤 다시 켠 앱: 새 스토어가 로비의 active_match_id 로 판을 되찾는다. 손가락은 아직 안 올렸다.
        // 다시 뜨는 1초를 흘린다 — 옛 앱의 마지막 보고가 바로 이 순간에 적혔을 수 있어, 같은 순간을 경계로 자르면 옛 보고(앞 번호 · 시간 하한에
        // 잘리기 전 거리)가 '다시 켠 뒤' 보고에 섞여 seq · 줄지 않음 검사가 제품과 상관없이 빨개진다(맥 04c89848 · 아이폰 같은 시험에서 옛 보고
        // seq 22 · 246 m 가 첫 장으로 잡혀 빨강). 이 판은 옛 앱 마지막 보고가 경계 50ms 앞이라 초록이었을 뿐 같은 덫(12-07 탐침: 마지막 23000 · 경계 23050).
        clock.advance(1.0)
        val restartAt = clock.nowMs
        val revived = side(server, clock, b).store
        revived.loadLobby(users = true)
        settle()
        assertEquals(m.id, revived.match?.id, "다시 켠 앱이 진행 판을 되찾았다")
        val engine = assertNotNull(revived.game)
        revived.tick()
        settle()
        // ★ 기준선: 다시 켠 엔진의 거리는 서버 거리보다 짧다 — 엔진 거리를 그대로 보냈다면 서버가 stale 로 돌려줬을 값이다.
        assertTrue(engine.score < before, "다시 켠 엔진 ${engine.score} m · 서버 ${before} m")
        val firstAfter = assertNotNull(server.reports.firstOrNull { it.user == b && it.at >= restartAt }, "다시 켠 앱이 보고하지 않았다")
        assertEquals(seqBefore + 1, firstAfter.seq, "다시 켜면 state.me.seq + 1 부터(계약 §4.5)")
        assertTrue(firstAfter.dist >= before, "다시 켠 앱이 서버 거리보다 짧게 보냈다 — ${firstAfter.dist} < $before")

        // A 는 계속 밟고 · 다시 켠 B 는 손을 안 댄다 → B 는 출발 30초에 커피가 떨어지고 A 가 결승에 먼저 닿는다.
        while (elapsed < 260 && !(storeA.match?.isFinished == true && revived.match?.isFinished == true)) {
            storeA.tick()
            revived.tick()
            if (storeA.acceptsPedals && !storeA.gasHeld) storeA.pedal(gas = true, down = true)
            settle()
            clock.advance(0.05)
            elapsed += 0.05
        }
        val afterRestart = server.reports.filter { it.user == b && it.at >= restartAt }
        assertEquals(0, afterRestart.count { it.stale }, "다시 켠 앱의 보고가 stale 로 버려졌다 — ${afterRestart.count { it.stale }}번")
        assertEquals("finished", m.status)
        assertEquals("goal", m.endReason, "다시 켠 B 가 침묵 패(disconnect)로 판을 닫았다")
        assertEquals(a, m.winner)
        val outB = assertNotNull(m.players[b]?.outAt, "다시 켠 B 의 커피 끝(p_out)이 서버에 안 적혔다")
        assertTrue(abs((outB - start) / 1_000.0 - 30) < 1.5, "B 커피 끝 ${outB - start}ms")
        assertEquals(before, m.players[b]?.dist, "커피 끝은 서버 거리 그대로 굳는다(줄지 않는다)")
        assertEquals(HillDuelOutcome.loss, revived.match?.outcome)
        assertEquals(HillDuelEndReason.goal, revived.match?.endReason)
        assertEquals(before.toInt(), revived.match?.finalMe)
    }
}
