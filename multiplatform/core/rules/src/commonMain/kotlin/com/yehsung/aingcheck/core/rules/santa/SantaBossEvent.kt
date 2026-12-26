// 원본: Sources/CheckCore/SantaBossEvent.swift @ bdf194765(맥 가지 games/santa-boss-mac-1221 — 산타 보스전 공용 코어)
//
// 산타 보스전(12-21 · 대표 #d_xIXSZZGqxebN 3D 영화 화풍 → #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기").
// 산타 아잉이를 눈덩이로 잡으면 내 캐릭터가 되는 기간 행사. 게임은 세 기기가 **같은 HTML 한 벌**(`santa-boss.html` — 그림 내장 · 외부 요청 0)을
// 웹뷰로 띄우고, 서버 호출 · 표(token)는 앱이 쥔다. 약속 전문은 `.claude/xmas-game-1221/santa-web/BRIDGE.md`,
// 서버는 `xmas-aing/santa-boss-1221/README-1221.md` '앱 약속'.
//
// 이 파일(공용 규칙 — 안드로이드 · Windows 공용, 화면은 안드로이드만)이 지키는 것(맥과 같은 값 — 시험 SantaBossEventTest):
//  ① 응답 읽기 — `event_boss_state` · `event_boss_start` · `event_boss_clear` 응답을 너그럽게(모르는 낱말 = net).
//  ② 입구 판정 — state 'open' ∧ off false ∧ needs_update false ∧ 게임 스위치에 `santa_boss` 없음.
//  ③ 다리 글(웹 ↔ 앱 JSON) — 순수 함수. 웹은 표를 모른다.
//  ④ 'M월 D일까지' — ends_at 을 KST 로(00:00 정각이면 하루 앞 날짜).
//  ⑤ 요청 본문 — p_key · p_protocol(· p_token · p_stats).
package com.yehsung.aingcheck.core.rules.santa

import com.yehsung.aingcheck.core.rules.character.ReindeerAingEvent
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.character.BuiltInCharacterIds
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** 세 기기 같은 글자(바꾸면 세 기기를 같이 바꾼다 — 맥 `SantaBossCopy`). */
object SantaBossCopy {
    const val title = "산타 보스전"
    // 12-21 세 기기 함께 줄임(버그 개선 — 맥 실제 화면에서 'M월 D일까지'와 한 줄에 서면 긴 글이 잘렸다 · 대표 규칙 r_eoxzJ 꼭 필요한 것만).
    const val subtitle = "잡으면 내 캐릭터가 돼요"
    const val subtitleOwned = "이미 잡았어요"
    const val play = "도전"
    /** 잠긴 산타 칸(능력 번호 15 — 상점 · 고르기) 자물쇠 옆 짧은 줄 · 누를 때 안내. */
    const val lockedCaption = "산타 보스전"
    const val lockedHint = "산타 보스를 잡으면 받아요"
    /** 행사가 끝난 뒤([SantaBoss.endsAt] ~) — 이제 얻는 길이 없다. 무엇의 보상이었는지만 말한다(순록과 같은 글). */
    const val lockedHintAfter = ReindeerAingEvent.lockedHintAfter
    /** 잠긴 산타 칸의 얻는 길 — 날짜로 고른다(순록 `ReindeerAingEvent.lockedHint` 와 같은 꼴). */
    fun lockedHint(now: SwiftDate): String = if (SantaBoss.isOver(now)) lockedHintAfter else lockedHint
    /** 잡은 뒤 안내줄(폰 미션 화면 이벤트 묶음 아래). */
    fun received(name: String): String = "${name}를 잡았어요! 이제 내 캐릭터예요"
    /** [도전] 톡백. */
    const val playAccessibility = "$title $play"
}

object SantaBoss {
    /** 서버 행사 키(`event_boss_defs.key`). */
    const val eventKey = "xmas2026_santa"
    /** 잡으면 받는 캐릭터. */
    const val characterID = BuiltInCharacterIds.santaAingID
    /** 앱 번들 안 게임 파일(안드로이드 assets). */
    const val assetName = "santa-boss.html"
    /** 웹 → 앱 통로 이름(안드로이드 `addJavascriptInterface` — 웹이 `SantaAndroid.post(글)` 을 부른다). */
    const val androidInterfaceName = "SantaAndroid"
    /** 잡기 망 오류 때 같은 표로 다시 보내는 간격(밀리초) — 두 번(맥 `clearRetryDelays` 1초 · 3초). */
    val clearRetryDelaysMs: List<Long> = listOf(1_000L, 3_000L)
    /** 판 화면 바탕(웹 띠와 같은 #0e1030). */
    const val backgroundArgb: Long = 0xFF0E1030
    /** 행사 끝 2027-01-07 00:00 KST(제외) — 서버 `ends_at`. 이 순간부터 잠긴 칸 글자가 '보상이에요'로 바뀐다. */
    val endsAt: SwiftDate = SwiftDate.fromEpochMillis(1_799_247_600_000L)
    fun isOver(now: SwiftDate): Boolean = now >= endsAt
}

/** `event_boss_state` · `start` · `clear` 응답의 상태 부분. */
data class SantaBossState(
    val phase: Phase,
    val off: Boolean = false,
    val characterID: String = SantaBoss.characterID,
    val startsAt: SwiftDate? = null,
    val endsAt: SwiftDate? = null,
    val owned: Boolean = false,
    val tries: Int = 0,
    val needsUpdate: Boolean = false,
    val serverNow: SwiftDate? = null,
) {
    @Suppress("EnumEntryName")
    enum class Phase { none, soon, open, ended;
        companion object { fun of(raw: String?): Phase = entries.firstOrNull { it.name == raw } ?: none }
    }

    /** 입구를 세우는가(서버 상태만 — 게임 스위치는 [isEntryOpen]). */
    val isOpen: Boolean get() = phase == Phase.open && !off && !needsUpdate

    /** 입구 판정(BRIDGE §4-3): 서버 상태 open ∧ off 아님 ∧ 업데이트 필요 아님 ∧ 게임 스위치에 santa_boss 없음. */
    fun isEntryOpen(isSwitchedOff: (String) -> Boolean): Boolean = isOpen && !isSwitchedOff(GameSwitchKeys.santaBoss)
}

/** 응답 한 통(상태 + 이 호출의 결과 낱말 + 시작 표). */
data class SantaBossResponse(
    val status: String,
    val state: SantaBossState,
    val token: String? = null,
    val claimedCharacterIDs: List<String> = emptyList(),
)

object SantaBossWire {
    private val json = Json { isLenient = false }

    /** 서버 응답 글(JSON)을 읽는다. 최상위가 객체가 아니면 null. */
    fun parse(text: String): SantaBossResponse? = runCatching { json.parseToJsonElement(text) }.getOrNull()?.let(::parse)

    /** 서버 응답(최상위 객체)을 읽는다. 객체가 아니면 null. 칸이 없거나 모양이 틀리면 안전한 쪽(없음 · 꺼짐 아님 · 0)으로. */
    fun parse(element: JsonElement): SantaBossResponse? {
        val o = element as? JsonObject ?: return null
        val state = SantaBossState(
            phase = SantaBossState.Phase.of(string(o["state"])),
            off = bool(o["off"]) ?: false,
            characterID = string(o["character_id"])?.takeIf { it.isNotEmpty() } ?: SantaBoss.characterID,
            startsAt = date(string(o["starts_at"])),
            endsAt = date(string(o["ends_at"])),
            owned = bool(o["owned"]) ?: false,
            tries = int(o["tries"]) ?: 0,
            needsUpdate = bool(o["needs_update"]) ?: false,
            serverNow = date(string(o["server_now"])),
        )
        val claimed = (o["claimed_now"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonObject)?.let { e -> string(e["character_id"]) } }.filter { it.isNotEmpty() }
        val token = string(o["token"])?.takeIf { it.isNotEmpty() }
        return SantaBossResponse(status = string(o["status"]) ?: "", state = state, token = token, claimedCharacterIDs = claimed)
    }

    internal fun string(e: JsonElement?): String? = (e as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content

    internal fun bool(e: JsonElement?): Boolean? {
        val p = e as? JsonPrimitive ?: return null
        if (p is JsonNull || p.isString) return null
        return when (p.content) { "true" -> true; "false" -> false; else -> null }
    }

    /** 수 · 숫자 글자 둘 다(맥 `int` — Int · NSNumber · String). 소수는 버림. 불은 수가 아니다. */
    internal fun int(e: JsonElement?): Int? {
        val p = e as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return p.content.trim().toIntOrNull()
        if (p.content == "true" || p.content == "false") return null
        p.content.toLongOrNull()?.let { return it.coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt() }
        return p.content.toDoubleOrNull()?.takeIf { it.isFinite() }?.toLong()?.coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong())?.toInt()
    }

    /** "2026-12-24T18:00:00+09:00" · "…T18:00:00.123+09:00" 둘 다. */
    fun date(raw: String?): SwiftDate? {
        val text = raw?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return SwiftISO8601.parse(text)
    }

    /** 시작 실패 낱말 → 웹에 넘길 낱말(웹이 아는 넷 + net). 모르는 낱말은 net. */
    fun startFailureStatus(status: String): String = if (status in startFailures) status else "net"

    /** 잡기 낱말 → 웹에 넘길 낱말(서버 낱말 그대로 · 빈 글 · 모르는 낱말은 net). */
    fun clearStatus(status: String): String = if (status in clearWords) status else "net"

    private val startFailures = setOf("not_open", "closed", "game_off", "needs_update")
    private val clearWords = setOf("ok", "already", "bad_token", "too_fast", "expired", "closed", "hidden", "not_open", "needs_update")

    /** KST 는 서머타임이 없다(UTC+9 고정) — 날짜 라이브러리 없이 센다. */
    private const val KST_OFFSET_SECONDS = 9L * 3600L

    /** 'M월 D일까지'(KST). 끝 시각이 00:00 정각이면 그 앞날까지다(1월 5일 00:00 → '1월 4일까지'). 모르면 빈 글. */
    fun untilLabel(endsAt: SwiftDate?): String {
        endsAt ?: return ""
        val raw = endsAt.timeIntervalSince1970
        if (!raw.isFinite()) return ""
        var local = kotlin.math.floor(raw).toLong() + KST_OFFSET_SECONDS
        if (local.mod(86_400L) == 0L) local -= 1
        val (_, month, day) = civilFromDays(local.floorDiv(86_400L))
        return "${month}월 ${day}일까지"
    }

    /** 1970-01-01 부터 센 날 → (년, 월, 일) — 그레고리력(H. Hinnant civil_from_days). */
    internal fun civilFromDays(days: Long): Triple<Long, Int, Int> {
        val z = days + 719_468L
        val era = z.floorDiv(146_097L)
        val doe = z - era * 146_097L
        val yoe = (doe - doe / 1_460L + doe / 36_524L - doe / 146_096L) / 365L
        val doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
        val mp = (5L * doy + 2L) / 153L
        val d = (doy - (153L * mp + 2L) / 5L + 1L).toInt()
        val m = (if (mp < 10L) mp + 3L else mp - 9L).toInt()
        val y = yoe + era * 400L + if (m <= 2) 1L else 0L
        return Triple(y, m, d)
    }

    /** `event_boss_state(p_key, p_protocol)` · `event_boss_start(p_key, p_protocol)` 본문. */
    fun requestBody(protocolNumber: Int, key: String = SantaBoss.eventKey): JsonObject = buildJsonObject {
        put("p_key", key)
        put("p_protocol", protocolNumber)
    }

    /** `event_boss_clear(p_key, p_token, p_protocol, p_stats)` 본문 — 통계는 이름 순(맥 sortedKeys 와 같은 글). */
    fun clearBody(token: String, protocolNumber: Int, stats: Map<String, Int>, key: String = SantaBoss.eventKey): JsonObject = buildJsonObject {
        put("p_key", key)
        put("p_protocol", protocolNumber)
        put("p_stats", buildJsonObject { stats.keys.sorted().forEach { k -> put(k, stats.getValue(k)) } })
        put("p_token", token)
    }
}

// MARK: - 다리(웹 ↔ 앱) — BRIDGE.md §3

object SantaBossBridge {
    /** 웹 → 앱. */
    sealed interface Inbound {
        data object Ready : Inbound
        data class Start(val req: Int) : Inbound
        data class Clear(val stats: Map<String, Int>) : Inbound
        data object Close : Inbound
    }

    private val statKeys = setOf("hits", "shots", "hearts", "client_ms")
    private const val STAT_MAX = 100_000_000

    /** 웹이 보낸 글 한 줄 → 메시지. 모르는 글은 null(무시). */
    fun parse(text: String): Inbound? {
        val o = runCatching { Json.parseToJsonElement(text) }.getOrNull() as? JsonObject ?: return null
        return when (SantaBossWire.string(o["t"])) {
            "ready" -> Inbound.Ready
            "close" -> Inbound.Close
            "start" -> Inbound.Start(SantaBossWire.int(o["req"]) ?: 0)
            "clear" -> {
                val stats = LinkedHashMap<String, Int>()
                (o["stats"] as? JsonObject)?.forEach { (k, v) ->
                    if (k in statKeys) SantaBossWire.int(v)?.let { stats[k] = it.coerceIn(0, STAT_MAX) }
                }
                Inbound.Clear(stats)
            }
            else -> null
        }
    }

    /** 앱 → 웹 `boot` — 키는 이름 순(맥 sortedKeys 와 같은 글). */
    fun boot(platform: String, touch: Boolean, owned: Boolean, tries: Int, until: String): String = buildJsonObject {
        put("owned", owned)
        put("platform", platform)
        put("t", "boot")
        put("touch", touch)
        put("tries", tries)
        put("until", until)
    }.toString()

    fun started(req: Int, ok: Boolean, status: String?, tries: Int?, owned: Boolean?): String = buildJsonObject {
        put("ok", ok)
        if (owned != null) put("owned", owned)
        put("req", req)
        if (status != null && !ok) put("status", status)
        put("t", "started")
        if (tries != null) put("tries", tries)
    }.toString()

    fun cleared(status: String, owned: Boolean): String = buildJsonObject {
        put("owned", owned)
        put("status", status)
        put("t", "cleared")
    }.toString()

    const val pause: String = """{"t":"pause"}"""

    /** 앱 → 웹 한 줄 스크립트(`SantaBoss.onHost(<JSON>)`). JSON 은 JS 식으로 그대로 들어간다. */
    fun script(message: String): String = "window.SantaBoss&&window.SantaBoss.onHost($message);"
}
