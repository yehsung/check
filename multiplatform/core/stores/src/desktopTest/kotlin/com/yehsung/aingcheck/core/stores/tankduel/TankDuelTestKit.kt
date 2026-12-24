// 원본: Tests/checkTests/V04xxTankDuelSupport.swift(BSDServer · bsdStore · BSDDelivery · bsdAcceptedPair · bsdBot) ·
//       V04xxTankDuelRoundTripTests.swift(bsrRun) @ 4cec2889(ios-soccer-1206) — Android
//
// 아잉 탱크 1:1 시험 받침 — **계약을 계산하는 가짜 서버** + 가상 시계 + 호스트 + 스토어 조립. 가짜 서버는 CONTRACT-bump-soccer.md
// §2 · §4.5 · §5 를 그대로 **계산**한다: 첫 보고 = 준비 · 둘째 준비에 큰 왕복으로 D/De 와 느린 연결(> 300) · 느린 연결 [계속] 둘이면 +3초 시작 ·
// [그만두기]나 15초 무응답이면 slow_link · 30초 안 준비 없으면 no_show · 하트비트 간격 > 4초면 (간격 − 3초)를 자리 비움에 더함 · 합 15초면
// disconnect · 두 최종 보고를 늦음 값만 빼고 견줌(같으면 정산 · 다르면 void_dispute) · seq 는 늘기만(아니면 stale). 시험 DB 는 쓰지 않는다.
// 두 스토어는 각자 스텁 서버(MockEngine — 시험 디스패처)를 갖고, 두 스텁이 이 가짜 서버 하나에 부르는 사람 id 를 붙여 넘긴다.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepChannel
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.longOrNull

internal const val BSD_A = "0000000a-0000-4000-8000-00000000000a"
internal const val BSD_B = "0000000b-0000-4000-8000-00000000000b"
internal const val BSD_MATCH = "5ccee000-0000-4000-8000-00000000b0b0"

/** 가상 시계(벽시계 · 단조 시계가 함께 간다). */
internal class BsdClock {
    var wall: Double = 1_900_000_000.0
    var up: Double = 5_000.0
    val nowMs: Long get() = (wall * 1000).toLong()
    fun advance(seconds: Double) {
        wall += seconds
        up += seconds
    }
}

/** 값 → JSON(시험 몸 짜기). */
internal fun bsdJson(v: Any?): JsonElement = when (v) {
    null -> JsonNull
    is JsonElement -> v
    is String -> JsonPrimitive(v)
    is Boolean -> JsonPrimitive(v)
    is Number -> JsonPrimitive(v)
    is Map<*, *> -> JsonObject(v.entries.associate { (k, x) -> k.toString() to bsdJson(x) })
    is List<*> -> JsonArray(v.map { bsdJson(it) })
    else -> error("json? $v")
}

internal fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
internal fun JsonObject.long(key: String): Long? = (this[key] as? JsonPrimitive)?.takeIf { !it.isString }?.longOrNull
internal fun JsonObject.bool(key: String): Boolean? = (this[key] as? JsonPrimitive)?.booleanOrNull

internal class BsdServer(val clock: BsdClock, val seed: Long = 20_261_207, regulationTicks: Long = 1_800, overtimeTicks: Long = 600) {
    class Player {
        var readyAt: Long? = null
        var rtt: Long? = null
        var seq: Long = 0
        var lastSeen: Long? = null
        var awayMs: Long = 0
        var awayFrom: Long? = null
        var final: JsonObject? = null
        var slow: String? = null
        var beats = 0
        var platform: String? = null
        var maxGap: Long = 0
    }

    class Match(val id: String, val challenger: String, val opponent: String, val stake: Long, val createdAt: Long) {
        var status = "pending"
        var acceptedAt: Long? = null
        var startAt: Long? = null
        var finishedAt: Long? = null
        var result: String? = null
        var winner: String? = null
        var endReason: String? = null
        var endNote: String? = null
        var goals: Pair<Long, Long>? = null
        var slowDeadline: Long? = null
        var slowRTT: Long? = null
        var slowOK = false
        var delay: Pair<Long, Long>? = null
        val players = LinkedHashMap<String, Player>()
    }

    data class Call(val user: String, val rpc: String, val kind: String?, val at: Long, val args: JsonObject, val status: String)

    val rules: Map<String, Any?> = mapOf(
        "tick_hz" to 60, "regulation_ticks" to regulationTicks, "overtime_ticks" to overtimeTicks, "target_score" to 3, "start_intro_ticks" to 60,
        "point_ticks" to 45, "respawn_ticks" to 45, "overtime_intro_ticks" to 90, "turret_step" to 6, "shell_bounces" to 3, "fire_cool" to 60,
        "max_shells" to 5, "cap_seconds" to 235,
    )

    /** 이 사람의 최종 보고 지문을 바꿔 적는다(두 보고가 다름). */
    var tamperFinalOf: String? = null
    var otherDeviceFor: Set<String> = emptySet()
    var framesOff = false
    var challengeRefusal: String? = null
    /** 〔판 14〕 수락(p_accept=true) 거절 이름(`game_blocked` · `target_game_blocked`). 거절(decline)은 늘 받는다(§4-2). */
    var respondRefusal: String? = null
    /** 〔판 14〕 로비 사람 줄을 바꿔 싣는다(부르는 사람 → 줄들) — `game_blocked` 칸 시험. null = 둘(A · B) 그대로. */
    var usersFor: ((String) -> List<Map<String, Any?>>)? = null
    var match: Match? = null
        private set
    var requestCount = 0
        private set
    val log = mutableListOf<Call>()

    fun calls(user: String? = null, rpc: String? = null, kind: String? = null): List<Call> =
        log.filter { (user == null || it.user == user) && (rpc == null || it.rpc == rpc) && (kind == null || it.kind == kind) }

    fun handle(caller: String, rpc: String, args: JsonObject): String? {
        requestCount += 1
        val now = clock.nowMs
        settle(now)
        val obj: Any? = when (rpc) {
            TankDuelWire.doorRPC -> 1
            "tank_duel_lobby" -> lobby(caller, now)
            "tank_duel_challenge" -> challengeRefusal?.let { mapOf("status" to it, "server_now_ms" to now) } ?: run {
                val opponent = (args.str("p_opponent") ?: "").lowercase()
                match = Match(BSD_MATCH, caller, opponent, args.long("p_stake") ?: 0, now)
                mapOf("status" to "ok", "match_id" to BSD_MATCH, "expires_at_ms" to now + 60_000, "server_now_ms" to now)
            }
            "tank_duel_cancel" -> {
                val m = match
                if (m != null && m.status == "pending" && m.challenger == caller) m.status = "cancelled"
                mapOf("status" to "ok", "server_now_ms" to now)
            }
            "tank_duel_respond" -> respond(caller, args.str("p_match_id"), args.bool("p_accept") ?: false, now)
            "tank_duel_report" -> report(caller, args, now)
            "tank_duel_state" -> {
                val m = match
                if (m == null || m.id != args.str("p_match_id")?.lowercase() || (m.challenger != caller && m.opponent != caller)) {
                    mapOf("status" to "not_found")
                } else {
                    mapOf("status" to "ok", "state" to state(caller, now))
                }
            }
            "tank_duel_resign" -> resign(caller, args.str("p_match_id"), args.str("p_reason"), now)
            "tank_duel_ranking" -> mapOf("status" to "ok", "server_now_ms" to now, "rows" to emptyList<Any>(), "me" to mapOf("wins" to 0))
            else -> return null
        }
        val status = ((obj as? Map<*, *>)?.get("status") as? String) ?: "-"
        log += Call(caller, rpc, args.str("p_kind"), now, args, status)
        return bsdJson(obj).toString()
    }

    private fun name(id: String, m: Match): String = if (id == m.challenger) "도전자" else "받는사람"

    private fun lobby(caller: String, now: Long): Map<String, Any?> {
        val incoming = mutableListOf<Any>()
        var outgoing: Any? = null
        var active: Any? = null
        val m = match
        if (m != null) {
            if (m.status == "pending" && now < m.createdAt + 60_000) {
                val row = mapOf(
                    "match_id" to m.id, "stake" to m.stake, "expires_at_ms" to m.createdAt + 60_000, "engine_version" to 1, "net_protocol" to 1,
                    "from" to mapOf("id" to m.challenger, "display_name" to name(m.challenger, m), "character" to "fox"),
                    "to" to mapOf("id" to m.opponent, "display_name" to name(m.opponent, m), "character" to "aing"),
                )
                if (m.opponent == caller) incoming += row
                if (m.challenger == caller) outgoing = row
            }
            if (m.status == "active" && (m.challenger == caller || m.opponent == caller)) active = m.id
        }
        val users = usersFor?.invoke(caller) ?: listOf(BSD_A, BSD_B).filter { it != caller }.map {
            mapOf("id" to it, "display_name" to if (it == BSD_A) "도전자" else "받는사람", "character" to "fox", "capable" to true,
                "is_working" to false, "in_match" to false)
        }
        return mapOf(
            "status" to "ok", "server_now_ms" to now, "stakes" to listOf(0), "engine_version" to 1, "net_protocol" to 1, "rules" to rules,
            "me" to mapOf("ruby_balance" to 50, "wins" to 2, "losses" to 1, "draws" to 0, "active_match_id" to active, "incoming" to incoming,
                "outgoing" to outgoing, "dispute_hold" to false),
            "users" to users,
        )
    }

    private fun respond(caller: String, id: String?, accept: Boolean, now: Long): Map<String, Any?> {
        val m = match
        if (m == null || m.id != id?.lowercase() || m.opponent != caller) return mapOf("status" to "not_found")
        if (m.status != "pending") return mapOf("status" to "not_pending", "state" to state(caller, now))
        if (accept) respondRefusal?.let { return mapOf("status" to it) }
        if (!accept) {
            m.status = "declined"
            return mapOf("status" to "ok", "state" to state(caller, now))
        }
        m.status = "active"
        m.acceptedAt = now
        m.players[m.challenger] = Player()
        m.players[m.opponent] = Player()
        return mapOf("status" to "ok", "state" to state(caller, now))
    }

    private fun report(caller: String, args: JsonObject, now: Long): Map<String, Any?> {
        val m = match
        val p = m?.players?.get(caller)
        if (m == null || m.id != args.str("p_match_id")?.lowercase() || p == null) return mapOf("status" to "not_found")
        if (m.status != "active") return mapOf("status" to "ok", "state" to state(caller, now))
        val seq = args.long("p_seq") ?: 0
        if (seq <= p.seq) return mapOf("status" to "stale", "state" to state(caller, now))
        p.seq = seq
        val kind = args.str("p_kind") ?: ""
        if (p.readyAt == null) {
            // 첫 보고 = 준비(계약 §4.5).
            p.readyAt = now
            p.rtt = args.long("p_rtt_ms") ?: 0
            p.platform = args.str("p_platform")
            val all = m.players.values
            if (all.all { it.readyAt != null }) {
                val rtt = all.maxOf { it.rtt ?: 0 }
                m.delay = TankDuelLockstep.delays(rtt)
                if (rtt > 300) {
                    m.slowDeadline = now + 15_000
                    m.slowRTT = rtt
                } else {
                    start(m, now)
                }
            }
            return mapOf("status" to "ok", "state" to state(caller, now))
        }
        when (kind) {
            "slow_ok", "slow_no" -> {
                p.slow = if (kind == "slow_ok") "ok" else "no"
                if (kind == "slow_no") {
                    finish(m, now, null, "slow_link")
                } else if (m.players.values.all { it.slow == "ok" } && m.startAt == null) {
                    m.slowOK = true
                    m.slowDeadline = null
                    start(m, now)
                }
            }
            "beat", "final", "away" -> {
                val start = m.startAt
                if (start != null && now >= start && p.final == null) {
                    val gap = now - (p.lastSeen ?: start)
                    p.maxGap = maxOf(p.maxGap, gap)
                    val from = p.awayFrom
                    if (from != null) {
                        p.awayMs += now - from
                        p.awayFrom = null
                    } else if (gap > 4_000) {
                        p.awayMs += gap - 3_000
                    }
                    p.lastSeen = now
                    if (kind == "beat") p.beats += 1
                    if (kind == "away") p.awayFrom = now
                }
                if (kind == "final") {
                    var fin = args["p_final"] as? JsonObject
                    if (start == null || now < start || fin == null) return mapOf("status" to "invalid")
                    if (tamperFinalOf == caller) fin = JsonObject(fin + ("fp" to JsonPrimitive("ffffffffffffffff")))
                    p.final = fin
                    compareFinals(m, now)
                }
            }
        }
        settle(now)
        return mapOf("status" to "ok", "state" to state(caller, now))
    }

    private fun start(m: Match, now: Long) {
        m.startAt = now + 3_000
        for (p in m.players.values) p.lastSeen = m.startAt
    }

    /** 두 최종 보고를 늦음 값만 빼고 견준다 — 같으면 그대로 정산, 다르면 void_dispute. */
    private fun compareFinals(m: Match, now: Long) {
        val a = m.players[m.challenger]?.final ?: return
        val b = m.players[m.opponent]?.final ?: return
        fun key(f: JsonObject) = f - "late_p50" - "late_p95"
        if (key(a) != key(b)) {
            finish(m, now, null, "void_dispute")
            return
        }
        val scores = (a["scores"] as JsonArray).map { (it as JsonPrimitive).longOrNull ?: 0 }
        m.goals = scores[0] to scores[1]
        val left = leftUser(m)
        val right = if (left == m.challenger) m.opponent else m.challenger
        val winner = when (a.str("winner_side")) {
            "L" -> left
            "R" -> right
            else -> null
        }
        finish(m, now, winner, a.str("reason") ?: "target")
    }

    private fun leftUser(m: Match): String = if (seed and 1L == 0L) m.challenger else m.opponent

    private fun settle(now: Long) {
        val m = match ?: return
        if (m.status == "pending" && now >= m.createdAt + 60_000) {
            m.status = "expired"
            return
        }
        if (m.status != "active") return
        val start = m.startAt
        if (start == null) {
            val deadline = m.slowDeadline
            val accepted = m.acceptedAt
            if (deadline != null) {
                if (now >= deadline) finish(m, now, null, "slow_link")
            } else if (accepted != null && now >= accepted + 30_000) {
                finish(m, now, null, "no_show")
            }
            return
        }
        if (now < start) return
        val over = m.players.filter { (_, p) -> p.final == null && awayTotal(p, start, now) >= 15_000 }.keys.toList()
        when {
            over.size == 2 -> finish(m, now, null, "disconnect")
            over.size == 1 -> finish(m, now, if (over[0] == m.challenger) m.opponent else m.challenger, "disconnect")
            now >= start + 180_000 -> finish(m, now, null, "void_cap")
        }
    }

    /** 자리 비움 합(ms) — 적힌 값 + 지금 열린 틈(away 뒤면 전부 · 아니면 4초 넘는 틈의 − 3초). */
    private fun awayTotal(p: Player, start: Long, now: Long): Long {
        p.awayFrom?.let { return p.awayMs + (now - it) }
        val gap = now - (p.lastSeen ?: start)
        return p.awayMs + if (gap > 4_000) gap - 3_000 else 0
    }

    private fun resign(caller: String, id: String?, reason: String?, now: Long): Map<String, Any?> {
        val m = match
        if (m == null || m.id != id?.lowercase() || m.players[caller] == null) return mapOf("status" to "not_found")
        if (m.status != "active") return mapOf("status" to "not_active", "state" to state(caller, now))
        if (reason != null && reason != "lost_state") return mapOf("status" to "invalid")
        // 서버 초안 12-07 K4 막음 그대로: 보낸 사람의 final 이 이미 있으면 기권을 받지 않고 state 를 그대로 돌려준다.
        if (m.players[caller]?.final != null) return mapOf("status" to "final_sent", "state" to state(caller, now))
        finish(m, now, if (caller == m.challenger) m.opponent else m.challenger, "resign")
        m.endNote = reason
        return mapOf("status" to "ok", "state" to state(caller, now))
    }

    private fun finish(m: Match, now: Long, winner: String?, reason: String) {
        m.status = "finished"
        m.finishedAt = now
        m.winner = winner
        m.endReason = reason
        m.result = if (winner == null) "draw" else if (winner == m.challenger) "challenger_win" else "opponent_win"
    }

    /** state(부르는 사람 시점 — 계약 §5 칸 그대로). */
    fun state(caller: String, now: Long): Map<String, Any?> {
        val m = match ?: return emptyMap()
        val peer = if (caller == m.challenger) m.opponent else m.challenger
        val start = m.startAt
        fun person(id: String): Map<String, Any?> {
            val p = m.players[id] ?: Player()
            val away = start?.let { awayTotal(p, it, maxOf(now, it)) } ?: 0
            return mapOf(
                "id" to id, "display_name" to name(id, m), "avatar_url" to null, "character" to if (id == m.challenger) "fox" else "aing",
                "platform" to p.platform, "ready" to (p.readyAt != null), "seq" to p.seq, "away_ms" to away,
                "away_left_ms" to maxOf(0, 15_000 - away), "final_sent" to (p.final != null),
            )
        }
        val accepted = m.acceptedAt != null
        val left = leftUser(m)
        val net = m.delay?.let { (d, de) ->
            mapOf("input_delay" to d, "edge_delay" to de, "rollback_max" to 10, "send_hz" to 20, "heartbeat_ms" to 3_000, "report_floor_ms" to 250,
                "final_grace_ms" to 10_000, "away_budget_ms" to 15_000, "stall_ms" to 15_000, "slow_link_rtt_ms" to 300)
        }
        val slow = m.slowDeadline?.takeIf { m.startAt == null }?.let {
            mapOf("rtt_ms" to (m.slowRTT ?: 0), "deadline_ms" to it, "me" to m.players[caller]?.slow, "opponent" to m.players[peer]?.slow)
        }
        val device = if (otherDeviceFor.contains(caller)) "other" else "this"
        val frames = if (m.status == "active" && accepted && device == "this" && !framesOff) {
            mapOf("on" to true, "topic" to "ls:tank_duel:${m.id}", "event" to "in", "send_hz" to 20)
        } else {
            null
        }
        return mapOf(
            "match_id" to m.id, "status" to m.status, "stake" to m.stake, "mode" to "group", "seed" to if (accepted) seed else null,
            "left_user" to if (accepted) left else null, "my_seat" to if (accepted) (if (caller == left) "L" else "R") else null,
            "engine_version" to 1, "net_protocol" to 1, "rules" to rules, "net" to net, "server_now_ms" to now,
            "accepted_at_ms" to m.acceptedAt, "ready_deadline_ms" to m.acceptedAt?.plus(30_000), "start_at_ms" to m.startAt,
            "cap_at_ms" to m.startAt?.plus(180_000), "finished_at_ms" to m.finishedAt, "countdown_ms" to 3_000, "slow_link" to slow,
            "slow_link_ok" to m.slowOK, "me" to person(caller), "opponent" to person(peer), "result" to m.result, "winner" to m.winner,
            "end_reason" to m.endReason, "end_note" to m.endNote, "score_l" to m.goals?.first, "score_r" to m.goals?.second,
            "my_device" to device, "frames" to frames, "ruby_balance" to 50,
        )
    }
}

/** 두 스토어 + 가짜 서버 + 메모리 허브. 폴링 · 루프 박자는 늘려 두고 시험이 [tick] 을 직접 부른다. */
internal class BsdRig(val scope: TestScope, val clock: BsdClock, val server: BsdServer, val hub: MemoryLockstepHub) {
    val stubs = mutableListOf<DuelStubServer>()
    val channels = mutableMapOf<String, MutableList<MemoryLockstepChannel>>()

    /** 이 사람의 보고 답을 이만큼(가상 초) 늦춘다(멎은 보고 흉내). */
    val stallFor = mutableMapOf<String, Double>()

    /** (사람, RPC) 가 이 안에 있으면 서버에 닿지 않고 전송 실패(12-08: 다시 켠 앱이 `lost_state` 기권 답을 기다리는 창을 열려고). */
    val offline = mutableSetOf<Pair<String, String>>()

    /** [offline] 과 같되 30초를 기다린 끝에 실패한다(답을 못 받는 연결). */
    val slowOffline = mutableSetOf<Pair<String, String>>()

    fun store(user: String): TankDuelStore {
        val stub = DuelStubServer(scope)
        for (rpc in TankDuelWire.RPC.all + TankDuelWire.doorRPC) {
            stub.respondWith(rpc) { body, _ ->
                if ((user to rpc) in offline) return@respondWith StubReply.Offline
                if ((user to rpc) in slowOffline) return@respondWith StubReply.Delayed(30.0, StubReply.Offline)
                val reply = server.handle(user, rpc, body)?.let { StubReply.Json(it) }
                val hold = stallFor[user]
                if (reply != null && hold != null && rpc == TankDuelWire.RPC.report) StubReply.Delayed(hold, reply) else reply
            }
        }
        stubs += stub
        val wall = { SwiftDate(clock.wall) }
        val host = FakeDuelHost(stub.service(wall), user, AppConfig(duelsEnabled = true), wall)
        val store = TankDuelStore(host, scope.storeScope(), wall)
        store.uptime = { clock.up }
        store.loopStepSeconds = 3_600.0
        store.pollStepSeconds = 3_600.0
        store.outgoingPollSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.frameRetryDelaySeconds = 0.2
        store.appBuild = { 1 }
        store.makeChannel = { MemoryLockstepChannel(hub, LockstepWireFrame.wideVersion).also { channels.getOrPut(user) { mutableListOf() } += it } }
        return store
    }
}

/** 늦게 건네는 허브 걸음(`lag` 걸음 전에 보낸 글자만 건넨다 — 0 이면 바로). [keep] 이 false 면 잃는다 · [reorder] 면 한 걸음 묶음을 뒤집어 건넨다. */
internal class BsdDelivery(val hub: MemoryLockstepHub, var lag: Int = 0) {
    private val posted = ArrayDeque<Int>()
    private var queued = 0
    var keep: (MemoryLockstepHub.Envelope) -> Boolean = { true }
    var reorder = false

    fun step() {
        val fresh = hub.inFlight.size - queued
        posted.addLast(fresh)
        queued += fresh
        while (posted.size > lag) {
            val n = posted.removeFirst()
            if (reorder && n > 1) hub.reorderInFlight((n - 1 downTo 0).toList() + (n until hub.inFlight.size).toList())
            hub.deliver(n, keep)
            queued -= n
        }
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
internal fun TestScope.bsdSettle() {
    runCurrent()
}

/** 둘을 판까지 데려간다: 문 · 신청 · 받은 신청 · 수락 · A 초인종. 반환 = 받은 신청 id. */
internal suspend fun TestScope.bsdAcceptedPair(a: TankDuelStore, b: TankDuelStore): String {
    a.refreshDoor(force = true)
    b.refreshDoor(force = true)
    a.isWindowVisible = true
    b.isWindowVisible = true
    a.loadLobby(users = true)
    a.challenge(BSD_B.uppercase())
    b.loadLobby(users = true)
    val invite = b.visibleInvites.firstOrNull() ?: error("B 에게 받은 신청이 안 섰다")
    b.respond(invite.matchId, accept = true)
    a.handleSignal()
    bsdSettle()
    check(a.match != null) { "A 판이 안 섰다" }
    return invite.matchId
}

/** 간단한 사람 흉내(화면 방향): 상대 쪽으로 포탑을 돌리고, 45걸음마다 축을 바꿔 움직이며, 6걸음마다 쏜다. */
internal fun bsdBot(store: TankDuelStore, step: Int, kicks: Boolean = true) {
    if (!store.takesKeys) return
    val session = store.session ?: return
    val seat = store.match?.seat ?: return
    val e = session.engine.engine
    val me = e.tanks[seat.side]
    val peer = e.tanks[1 - seat.side]
    val dx = seat.screenX(peer.x) - seat.screenX(me.x)
    val dy = seat.screenY(peer.y) - seat.screenY(me.y)
    store.aim(screenDirection = TankMath.index(dx, dy, seat.screenAim(me.aimTarget)))
    val bits = when ((step / 45 + seat.side) % 4) {
        0 -> if (dx > 0) 8 else 4
        1 -> if (dy > 0) 2 else 1
        2 -> if (dx > 0) 4 else 8
        else -> if (dy > 0) 1 else 2
    }
    for (bit in listOf(1, 2, 4, 8)) store.setMove(bit, bit == bits)
    if (kicks && step % 6 == 0) store.pressFire()
}

/** 판 돌리기: 걸음마다 봇 → 스토어 tick → 허브 걸음 → 가라앉힘 → [each] → 시계 1/30초. [on] 이 거짓인 스토어는 그 걸음에 멈춰 있다(얼음). */
@OptIn(ExperimentalCoroutinesApi::class)
internal fun TestScope.bsdRun(
    clock: BsdClock,
    net: BsdDelivery,
    stores: List<TankDuelStore>,
    steps: Int,
    bots: Boolean = true,
    kicks: List<Boolean> = listOf(true),
    on: (step: Int, index: Int) -> Boolean = { _, _ -> true },
    each: ((Int) -> Unit)? = null,
    until: (() -> Boolean)? = null,
): Int {
    for (step in 0 until steps) {
        for ((i, s) in stores.withIndex()) {
            if (!on(step, i)) continue
            if (bots) bsdBot(s, step, kicks[minOf(i, kicks.size - 1)])
            s.tick()
        }
        net.step()
        runCurrent()
        each?.invoke(step)
        if (until?.invoke() == true) return step
        clock.advance(1.0 / 30)
        advanceTimeBy(33)
        runCurrent()
    }
    return steps
}
