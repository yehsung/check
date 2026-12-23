// 원본: Sources/CheckCore/LockstepWire.swift @ fbf6b878 + 12-18 v2(탱크 1:1 — games/tank-duel-3dev-1218 bb6be887d) · LockstepChannel.swift 의 LockstepTopic
package com.yehsung.aingcheck.core.rules.lockstep

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 되감기 입력 장(frame) 부호화 v1 · v2 — 실시간 1:1 공용(아잉 박치기 축구 v1 · 아잉 탱크 1:1 v2). 정본 NET.md §3.6 · 골든 `bump-soccer/wire`.
 *
 * v2(12-18, 탱크 1:1): 글자 모양 · 규칙은 v1 과 같고 `"v":2` 이며 **갈래 0 값이 0…8191**(이동 4비트 + 겨눔 8비트 + 겨눔 유효 1비트)이다.
 * 갈래 1 은 v1 과 같이 0…3. `ls:tank_duel:` 토픽에서만 쓴다 — 축구 장은 v1 그대로. 골든 `tank-duel/wire`.
 *
 *   {"v":1,"s":<자리 0|1>,"q":<장 번호>,"c":<지금 걸음>,"m":<앞섬×10 정수>,"e":<받은 상대 q, 없으면 -1>,"h":<그 뒤 ms 정수>,
 *    "a":[<갈래0 받은 끝>,<갈래1 받은 끝>],"g":[[<시작0>,<끝0>,"<RLE>"],[<시작1>,<끝1>,"<드문>"]],"k":[<체크포인트 걸음>,"<지문 16진 16자>"]}
 *
 * · 글자는 이 순서 · 사이 띄움 없음 · ASCII 만.
 * · 갈래 0(누르고 있기): RLE = `값` 또는 `값x길이`(길이 ≥ 2). 갈래 1(새 누름): 드문 = 0 아닌 칸만 `칸차:값`.
 * · 한 갈래 최대 128칸. 넘치면 오래된 것부터 128칸만 싣는다.
 * · 받는 쪽은 조용히 맞추지 않는다 — 규칙 밖이면 장 전체를 버리고 까닭을 돌려준다. 모르는 칸은 무시한다.
 */

/** 갈래 하나의 이어진 입력 칸. `start` 걸음부터 `values.size` 칸(값 0…3). */
data class LockstepWireRun(val start: Long, val values: List<Int>) {
    /** 끝 걸음(빈 갈래면 start − 1). */
    val end: Long get() = start + values.size - 1
}

/** 1초 체크포인트(확정 걸음 c 뒤 상태 지문). */
data class LockstepCheckpoint(val tick: Long, val fingerprint: ULong)

/** 입력 장 하나(풀린 값). 갈래는 늘 둘 — 축구: 0 = 좌·우, 1 = 점프·차기. */
data class LockstepWireFrame(
    val side: Long,
    val seq: Long,
    val cur: Long,
    val lead10: Long,
    val echo: Long,
    val holdMs: Long,
    val acks: List<Long>,
    val held: LockstepWireRun,
    val edge: LockstepWireRun,
    val checkpoint: LockstepCheckpoint? = null,
    /** 이 장의 판(`v`, 1 · 2). */
    val wireVersion: Long = version,
) {
    companion object {
        /** v1(축구). 받는 쪽은 1 · 2 만 읽고, 세션은 자기 판과 다른 장을 버린다. */
        const val version: Long = 1
        /** 넓은 장(탱크 1:1 — 갈래 0 값 0…8191). */
        const val wideVersion: Long = 2
        /** broadcast 이벤트 이름. */
        const val event: String = "in"
        const val maxValues: Int = 128
    }
}

/** 장을 버린 까닭(로그 · 시험용 — 화면에는 안 보인다). */
enum class LockstepWireRejection { notObject, version, field, range, runLength, rle, sparse, checkpoint }

/** 풀기 결과 — 장 하나 또는 버린 까닭 하나. */
sealed interface LockstepWireDecoded {
    data class Ok(val frame: LockstepWireFrame) : LockstepWireDecoded
    data class Rejected(val reason: LockstepWireRejection) : LockstepWireDecoded
}

object LockstepWire {
    /** 칸 값 상한(2비트) — v1 두 갈래 · v2 갈래 1. */
    const val maxValue: Int = 3
    /** v2 갈래 0 값 상한(13비트). */
    const val wideHeldMax: Int = 8_191

    /** 장 판의 갈래 0 상한(모르는 판은 v1 값). */
    fun heldMax(version: Long): Int = if (version == LockstepWireFrame.wideVersion) wideHeldMax else maxValue
    /** 정수 칸의 크기 상한(±2^40). */
    const val magnitudeLimit: Long = 1L shl 40

    // 쓰기

    /** 장 → 글자(정본 바이트). 갈래가 128칸을 넘으면 오래된 것부터 128칸만 싣는다. */
    fun encode(frame: LockstepWireFrame): String {
        val held = clipped(frame.held)
        val edge = clipped(frame.edge)
        require(frame.acks.size == 2) { "받은 끝은 갈래마다 하나 — 둘" }
        val out = StringBuilder()
        out.append("{\"v\":").append(frame.wireVersion).append(",\"s\":").append(frame.side).append(",\"q\":").append(frame.seq)
            .append(",\"c\":").append(frame.cur).append(",\"m\":").append(frame.lead10).append(',')
        out.append("\"e\":").append(frame.echo).append(",\"h\":").append(frame.holdMs).append(",\"a\":[").append(frame.acks[0]).append(',')
            .append(frame.acks[1]).append("],")
        out.append("\"g\":[[").append(held.start).append(',').append(held.end).append(",\"").append(rle(held.values)).append("\"],[")
            .append(edge.start).append(',').append(edge.end).append(",\"").append(sparse(edge.values)).append("\"]]")
        val k = frame.checkpoint
        if (k != null) out.append(",\"k\":[").append(k.tick).append(",\"").append(hex16(k.fingerprint)).append("\"]")
        out.append('}')
        return out.toString()
    }

    fun clipped(run: LockstepWireRun): LockstepWireRun =
        if (run.values.size <= LockstepWireFrame.maxValues) run else LockstepWireRun(run.start, run.values.take(LockstepWireFrame.maxValues))

    /** 같은 값 이어짐 묶기: `값` 또는 `값x길이`(길이 ≥ 2). */
    fun rle(values: List<Int>): String {
        val parts = mutableListOf<String>()
        var i = 0
        while (i < values.size) {
            var j = i
            while (j + 1 < values.size && values[j + 1] == values[i]) j += 1
            val n = j - i + 1
            parts += if (n == 1) "${values[i]}" else "${values[i]}x$n"
            i = j + 1
        }
        return parts.joinToString(",")
    }

    /** 0 아닌 칸만 `칸차:값`. */
    fun sparse(values: List<Int>): String =
        values.withIndex().filter { it.value != 0 }.joinToString(",") { "${it.index}:${it.value}" }

    /** 64비트 → 소문자 16진 16자. */
    fun hex16(v: ULong): String = v.toString(16).padStart(16, '0')

    // 읽기

    /** 글자 → 장. 규칙 밖이면 까닭. `wireVersion` 은 이 채널이 받는 장 판(축구 1 · 탱크 2) — 다른 판은 `version` 으로 버린다. */
    fun decode(text: String, wireVersion: Long = LockstepWireFrame.version): LockstepWireDecoded {
        val obj = try {
            Json.parseToJsonElement(text) as? JsonObject
        } catch (_: Exception) {
            null
        } ?: return LockstepWireDecoded.Rejected(LockstepWireRejection.notObject)
        return decode(obj, wireVersion)
    }

    /** broadcast 본문 객체 → 장(소켓 길). 글자 길도 이 함수를 거친다 — 두 길이 같은 검사를 쓴다. */
    fun decode(p: JsonObject, wireVersion: Long = LockstepWireFrame.version): LockstepWireDecoded {
        fun reject(r: LockstepWireRejection) = LockstepWireDecoded.Rejected(r)
        val v = int(p["v"]) ?: return reject(if (p["v"] == null) LockstepWireRejection.field else LockstepWireRejection.version)
        if (v != wireVersion || (v != LockstepWireFrame.version && v != LockstepWireFrame.wideVersion)) return reject(LockstepWireRejection.version)
        val s = int(p["s"])
        val q = int(p["q"])
        val c = int(p["c"])
        val m = int(p["m"])
        val e = int(p["e"])
        val h = int(p["h"])
        val a = p["a"] as? JsonArray
        val g = p["g"] as? JsonArray
        if (s == null || q == null || c == null || m == null || e == null || h == null || a == null || a.size != 2 || g == null || g.size != 2) {
            return reject(LockstepWireRejection.field)
        }
        val a0 = int(a[0])
        val a1 = int(a[1])
        val g0 = g[0] as? JsonArray
        val g1 = g[1] as? JsonArray
        if (a0 == null || a1 == null || g0 == null || g1 == null || g0.size != 3 || g1.size != 3) return reject(LockstepWireRejection.field)
        val s0 = int(g0[0])
        val e0 = int(g0[1])
        val c0 = string(g0[2])
        val s1 = int(g1[0])
        val e1 = int(g1[1])
        val c1 = string(g1[2])
        if (s0 == null || e0 == null || c0 == null || s1 == null || e1 == null || c1 == null) return reject(LockstepWireRejection.field)
        if (!(s == 0L || s == 1L) || q < 0 || c < 0 || e < -1 || h < 0 || a0 < 0 || a1 < 0) return reject(LockstepWireRejection.range)
        val n0 = runLength(s0, e0)
        val n1 = runLength(s1, e1)
        if (n0 == null || n1 == null) return reject(LockstepWireRejection.runLength)
        val v0 = unrle(c0, n0, heldMax(v)) ?: return reject(LockstepWireRejection.rle)
        val v1 = unsparse(c1, n1) ?: return reject(LockstepWireRejection.sparse)
        var checkpoint: LockstepCheckpoint? = null
        val kAny = p["k"]
        if (kAny != null) {
            val k = kAny as? JsonArray
            val kt = k?.takeIf { it.size == 2 }?.let { int(it[0]) }
            val ks = k?.takeIf { it.size == 2 }?.let { string(it[1]) }
            if (kt == null || ks == null) return reject(LockstepWireRejection.field)
            if (kt < 1) return reject(LockstepWireRejection.range)
            val fp = parseHex16(ks) ?: return reject(LockstepWireRejection.checkpoint)
            checkpoint = LockstepCheckpoint(kt, fp)
        }
        return LockstepWireDecoded.Ok(
            LockstepWireFrame(s, q, c, m, e, h, listOf(a0, a1), LockstepWireRun(s0, v0), LockstepWireRun(s1, v1), checkpoint, v),
        )
    }

    /** 길이 0…128 · 시작 ≥ 1. */
    private fun runLength(start: Long, end: Long): Int? {
        if (start < 1) return null
        val n = end - start + 1
        if (n < 0 || n > LockstepWireFrame.maxValues) return null
        return n.toInt()
    }

    private val INTEGER = Regex("""-?(0|[1-9][0-9]*)""")

    /** JSON 정수 하나. 소수 · 참거짓 · 글자 · null · 크기 상한 밖은 null(Swift `JSONSerialization` + NSNumber 검사와 같은 판정). */
    fun int(any: JsonElement?): Long? {
        val p = any as? JsonPrimitive ?: return null
        if (p.isString) return null
        val text = p.content
        if (!INTEGER.matches(text)) return null
        val value = text.toLongOrNull() ?: return null
        if (value > magnitudeLimit || value < -magnitudeLimit) return null
        return value
    }

    private fun string(any: JsonElement?): String? {
        val p = any as? JsonPrimitive ?: return null
        return if (p.isString) p.content else null
    }

    /** 앞 0 · 부호 없는 10진 숫자(0 하나는 됨). */
    private fun digits(s: String): Long? {
        if (s.isEmpty() || s.length > 6 || !s.all { it in '0'..'9' }) return null
        if (s.length > 1 && s[0] == '0') return null
        return s.toLong()
    }

    /** RLE 풀기. 토큰 = 값(0…maxValue — v1 은 한 자리 0…3) 또는 `값x길이`(길이 ≥ 2). 풀어 낸 길이가 count 와 달라도 null. */
    fun unrle(s: String, count: Int, maxValue: Int = LockstepWire.maxValue): List<Int>? {
        val out = ArrayList<Int>(count)
        if (s.isNotEmpty()) {
            for (tok in s.split(",")) {
                val parts = tok.split("x")
                if (parts.size != 1 && parts.size != 2) return null
                val v = digits(parts[0]) ?: return null
                if (v > maxValue) return null
                var n = 1L
                if (parts.size == 2) {
                    val c = digits(parts[1]) ?: return null
                    if (c < 2) return null
                    n = c
                }
                if (out.size + n > count) return null
                repeat(n.toInt()) { out += v.toInt() }
            }
        }
        return if (out.size == count) out else null
    }

    /** 드문 풀기. 토큰 = `칸차:값`, 칸차 0…count−1 오름차순, 값 1…3. */
    fun unsparse(s: String, count: Int): List<Int>? {
        val out = MutableList(count) { 0 }
        if (s.isEmpty()) return out
        var last = -1L
        for (tok in s.split(",")) {
            val parts = tok.split(":")
            if (parts.size != 2) return null
            val i = digits(parts[0]) ?: return null
            val v = digits(parts[1]) ?: return null
            if (i <= last || i >= count || v < 1 || v > maxValue) return null
            out[i.toInt()] = v.toInt()
            last = i
        }
        return out
    }

    /** 소문자 16진 16자 → 64비트. */
    fun parseHex16(s: String): ULong? {
        if (s.length != 16 || !s.all { it in '0'..'9' || it in 'a'..'f' }) return null
        return s.toULong(16)
    }
}

/** 입력 토픽 — `ls:<game>:<uuid 소문자>`(서버 `state.frames.topic` 과 같은 글자). */
object LockstepTopic {
    const val prefix: String = "ls:"

    private val UUID = Regex("""[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}""")

    /** game 은 소문자 · 숫자 · `_` 만(1…32자), uuid 는 36자 꼴이어야 한다. 아니면 null. */
    fun make(game: String, matchID: String): String? {
        if (!isGame(game) || !UUID.matches(matchID)) return null
        return "$prefix$game:${matchID.lowercase()}"
    }

    /** 열어도 되는 토픽인가(게임을 주면 그 게임만). */
    fun isValid(topic: String, game: String? = null): Boolean {
        if (!topic.startsWith(prefix)) return false
        val parts = topic.removePrefix(prefix).split(":")
        if (parts.size != 2 || !isGame(parts[0])) return false
        if (game != null && parts[0] != game) return false
        val id = parts[1]
        return id.length == 36 && id == id.lowercase() && UUID.matches(id)
    }

    private fun isGame(g: String): Boolean = g.isNotEmpty() && g.length <= 32 && g.all { it in 'a'..'z' || it in '0'..'9' || it == '_' }
}
