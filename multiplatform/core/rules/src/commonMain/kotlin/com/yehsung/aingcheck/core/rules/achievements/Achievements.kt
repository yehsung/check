// 원본: Sources/CheckCore/Achievements.swift @ 1b8260d (서비스 래퍼 `extension SupabaseWorkService` 는 net(W1-d) 몫)
// 원본: Sources/CheckCore/Achievements.swift:152 @ 1ca907fa (streakDays) · :267 (HeaderStreakCopy)
// 원본: Sources/CheckCore/Achievements.swift @ e4995a3a (캐릭터 보상 미션 characterMissions · achievement_character_claim — 맥 0.3.81)
// 원본: Sources/CheckCore/Achievements.swift @ b72e9bc0 (기간 이벤트 미션 eventMissions — 맥 0.4.0 · 안드로이드 판 13)
package com.yehsung.aingcheck.core.rules.achievements

import com.yehsung.aingcheck.core.rules.format.SwiftDecodingError
import com.yehsung.aingcheck.core.rules.format.SwiftKeyed
import com.yehsung.aingcheck.core.rules.format.SwiftValue
import com.yehsung.aingcheck.core.rules.format.parseSwiftInt
import com.yehsung.aingcheck.core.rules.text.TextScalars
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 도전 미션(일회성 업적) — v0.3.58. 값(보상·목표·제목·순서)은 **응답이 말한다** — 이 파일에 50/20/10 … 을 적지 않는다.
// INV-Achievements-d802c464 이식: **받기 버튼으로 받는다** — 달성(achieved)과 지급(claimed)이 갈린다. 달성은 서버가 적고 루비는 사람이
// [받기]를 누를 때만 움직인다. 달성한 보상은 사라지지 않는다(받을 때까지 기다린다). 3시간 루비만 자동 지급(이 파일 밖).
// 이 파일이 지키는 것: ① 디코드가 통째로 죽지 않는다 ② "받았다"는 서버가 넣은 행(claimed_now)으로만 ③ 한 줄은 한 계열(seriesRows).

/**
 * `achievements_status()` · `achievement_claim(p_key)` · `daily_mission_claim(p_key)` 응답(같은 모양 — 받기 응답에만 claimed_now 가 찬다).
 * INV-Achievements-1621c9d5 이식: **칸 하나 때문에 throw 하지 않는다** — 최상위가 객체가 아닐 때만 [SwiftDecodingError].
 */
data class AchievementStatus(
    /** 서버가 도전 미션을 연 시각(epoch ms). 진단용. */
    val launchAtMs: Long? = null,
    /** 미션 전부(서버 순서 그대로). 같은 키가 둘이면 앞의 것만 — [of] 가 거른다. */
    val missions: List<Mission> = emptyList(),
    val reportedClaimableCount: Long? = null,
    val reportedClaimableRuby: Long? = null,
    /** 이 호출이 장부에 **실제로 넣은** 지급(받기 응답만). */
    val claimedNow: List<Claim> = emptyList(),
    /** 정산 뒤 루비 잔량. null = 안 알려 줬다(스토어는 잔량을 건드리지 않는다). */
    val rubyBalance: Long? = null,
    val serverNowMs: Long? = null,
    /** 일일 미션(v0.3.64 — 최상위 `daily`). **null = 이 서버엔 일일 미션이 없다**(옛 서버 · 칸이 객체가 아님). */
    val daily: DailyMissionStatus? = null,
    /**
     * 지금 연속 근무일(최상위 `streak_days` — 폰 칩 전용). **null = 이 서버는 안 알려 준다**(키 없음 · 모양이 틀림) — 칩을 숨긴다.
     * 미션 줄의 `progress` 로 대신하지 마라: 서버가 target 에서 자르고 달성 뒤에는 target 에 고정한다(30일을 넘긴 사람은 2일째여도 30).
     */
    val streakDays: Long? = null,
    /**
     * 캐릭터 보상 미션(맥 0.3.81 · 최상위 `character_missions` — 개발에 찌든 아잉이 '누적 근무 100시간'). 줄마다 [Mission.characterID] 가 있다.
     * 받기는 루비 미션과 다른 RPC(`achievement_character_claim`)다. 키 없음 · 모양이 틀림 → 빈 목록(루비 미션은 산다).
     */
    val characterMissions: List<Mission> = emptyList(),
    /**
     * 기간 이벤트 미션(크리스마스 근무 미션 → 순록 아잉이 — 최상위 `event_missions`, [EventMission]). 키가 없는 서버 · 기간 밖은 빈 목록.
     * 누적 미션([claimableCount] · [sectionRows])과 **따로** 센다 — 미션 화면 맨 위 묶음이 그리고, 배지는 스토어가 (그릴 수 있는 줄만) 더한다.
     */
    val eventMissions: List<EventMission> = emptyList(),
) {
    /** 줄 하나가 그리는 상태 — 미달성 → [받기] → 받음, 이 순서로만. */
    enum class RowState { inProgress, claimable, claimed }

    /** 미션 하나(한 단계). 생성은 [Mission.of] 로만 — 값을 자르는 규칙이 거기 있다. */
    data class Mission(
        val key: String,
        val series: String,
        val tier: Long,
        val title: String,
        val detail: String,
        val reward: Long,
        val target: Long,
        val progress: Long,
        val achieved: Boolean,
        val claimed: Boolean,
        val achievedAtMs: Long?,
        val claimedAtMs: Long?,
        val sort: Long,
        /** 캐릭터 보상 줄이면 그 캐릭터 id(빈 글자는 null). 루비 미션은 null. */
        val characterID: String? = null,
    ) {
        val id: String get() = key

        /** 채웠고 아직 안 받았다 — [받기] 버튼이 서는 줄. */
        val isClaimable: Boolean get() = achieved && !claimed

        val state: RowState
            get() = when {
                claimed -> RowState.claimed
                achieved -> RowState.claimable
                else -> RowState.inProgress
            }

        /** 진행 막대 0…1. 채웠으면 1(달성은 끈적하다). */
        val fraction: Double get() = if (achieved) 1.0 else minOf(1.0, maxOf(0.0, progress.toDouble() / target.toDouble()))

        /** 받은 것으로 굳힌 사본(늦게 온 옛 응답이 받은 줄을 [받기]로 되돌리지 않게). */
        internal fun markedClaimed(previous: Mission): Mission = of(
            key = key, series = series, tier = tier, title = title, detail = detail, reward = reward, target = target,
            progress = progress, achieved = true, claimed = true,
            achievedAtMs = achievedAtMs ?: previous.achievedAtMs, claimedAtMs = claimedAtMs ?: previous.claimedAtMs, sort = sort,
            characterID = characterID,
        )

        companion object {
            /** Swift 생성자 규칙: 계열이 비면 키 · 보상 음수 → 0 · 목표 최소 1 · 진행은 0…목표 · 받았으면 채운 것이다. */
            fun of(
                key: String, series: String? = null, tier: Long = 1, title: String, detail: String = "", reward: Long = 0,
                target: Long = 1, progress: Long = 0, achieved: Boolean = false, claimed: Boolean = false,
                achievedAtMs: Long? = null, claimedAtMs: Long? = null, sort: Long = Long.MAX_VALUE, characterID: String? = null,
            ): Mission {
                val clampedTarget = maxOf(1L, target)
                return Mission(
                    key = key,
                    series = series?.takeIf { it.isNotEmpty() } ?: key,
                    tier = tier,
                    title = title,
                    detail = detail,
                    reward = maxOf(0L, reward),
                    target = clampedTarget,
                    progress = minOf(maxOf(0L, progress), clampedTarget),
                    achieved = achieved || claimed,
                    claimed = claimed,
                    achievedAtMs = achievedAtMs,
                    claimedAtMs = claimedAtMs,
                    sort = sort,
                    characterID = characterID?.takeIf { it.isNotEmpty() },
                )
            }
        }
    }

    /** 이 호출이 넣은 지급 한 건(`claimed_now`). 보상 음수 → 0. */
    data class Claim(val key: String, val title: String, val reward: Long) {
        companion object {
            fun of(key: String, title: String, reward: Long): Claim = Claim(key, title, maxOf(0L, reward))
        }
    }

    // MARK: 파생(순수)

    /** 받을 수 있는 미션 — 계열로 접기 **전**이다. */
    val claimable: List<Mission> get() = missions.filter { it.isClaimable }

    /** 받을 수 있는 캐릭터 보상 줄(맥 0.3.81). */
    val characterClaimable: List<Mission> get() = characterMissions.filter { it.isClaimable }

    /** 배지 · 절 머리의 "받을 보상 N개" — 줄에서 센다(서버 숫자와 갈리면 줄이 이긴다). 캐릭터 보상 줄도 센다. */
    val claimableCount: Int get() = claimable.size + characterClaimable.size

    val claimableRuby: Long get() = claimable.sumOf { it.reward }

    /**
     * 화면의 줄 — **계열마다 한 줄**: ① [받기]가 있는 가장 낮은 단계 → ② 아직 안 받은 가장 낮은 단계 → ③ 가장 높은 단계(받음).
     * 받을 수 있는 보상이 위 단계에 **가려지면 안 된다**. 줄 순서는 계열의 가장 작은 sort · 같으면 키.
     */
    val seriesRows: List<Mission>
        get() {
            val groups = LinkedHashMap<String, MutableList<Mission>>()
            for (mission in missions) groups.getOrPut(mission.series) { ArrayList() } += mission
            val rows = groups.values.mapNotNull { group ->
                val tiers = group.sortedWith(compareBy<Mission>({ it.tier }, { it.sort }).thenBy(SWIFT_STRING) { it.key })
                val shown = tiers.firstOrNull { it.isClaimable } ?: tiers.firstOrNull { !it.claimed } ?: tiers.lastOrNull() ?: return@mapNotNull null
                Triple(tiers.minOf { it.sort }, shown.key, shown)
            }
            return rows.sortedWith(compareBy<Triple<Long, String, Mission>> { it.first }.thenBy(SWIFT_STRING) { it.second }).map { it.third }
        }

    /** 누적 미션 절의 줄 — 계열 줄([seriesRows]) 다음 캐릭터 보상 줄(sort · 키 순). */
    val sectionRows: List<Mission>
        get() = seriesRows + characterMissions.sortedWith(compareBy<Mission> { it.sort }.thenBy(SWIFT_STRING) { it.key })

    /** 이벤트 묶음의 줄(서버 `sort` 순 · 같으면 키 순). */
    val eventRows: List<EventMission>
        get() = eventMissions.sortedWith(compareBy<EventMission> { it.sort }.thenBy(SWIFT_STRING) { it.key })

    /** 받을 수 있는 이벤트 줄(이벤트 묶음 머리 "받을 보상 N개"). */
    val eventClaimable: List<EventMission> get() = eventMissions.filter { it.isClaimable }

    fun series(ofKey: String): String? = missions.firstOrNull { it.key == ofKey }?.series

    val claimedNowRuby: Long get() = claimedNow.sumOf { it.reward }

    /**
     * `previous`(같은 사람의 지난 응답) 위에 이 응답을 얹는다 — **받음은 되돌아가지 않는다**(받기 두 건의 답이 순서를 바꿔 와도
     * 방금 받은 줄에 [받기]가 다시 서지 않게). 일일은 같은 kst_day 안에서만([DailyMissionStatus.merged]).
     */
    fun merged(previous: AchievementStatus?): AchievementStatus {
        if (previous == null) return this
        val mergedDaily = daily?.merged(previous.daily)
        val claimedBefore = LinkedHashMap<String, Mission>()
        for (mission in previous.missions) if (mission.claimed && mission.key !in claimedBefore) claimedBefore[mission.key] = mission
        // 캐릭터 보상 줄(맥 0.3.81)도 같은 규약 — 받은 캐릭터 줄에 [받기]가 다시 서지 않게.
        val characterClaimedBefore = LinkedHashMap<String, Mission>()
        for (mission in previous.characterMissions) if (mission.claimed && mission.key !in characterClaimedBefore) characterClaimedBefore[mission.key] = mission
        // 이벤트 줄도 같은 규약 — 받은 순록 줄에 [받기]가 다시 서지 않게(겹친 받기 · 늦게 온 조회).
        val eventClaimedBefore = previous.eventMissions.filter { it.claimed }.map { it.key }.toSet()
        return copy(
            daily = mergedDaily,
            eventMissions = if (eventClaimedBefore.isEmpty()) eventMissions else eventMissions.map { mission ->
                if (mission.claimed || mission.key !in eventClaimedBefore) mission else mission.markedClaimed()
            },
            missions = if (claimedBefore.isEmpty()) missions else missions.map { mission ->
                val before = claimedBefore[mission.key]
                if (mission.claimed || before == null) mission else mission.markedClaimed(before)
            },
            characterMissions = if (characterClaimedBefore.isEmpty()) characterMissions else characterMissions.map { mission ->
                val before = characterClaimedBefore[mission.key]
                if (mission.claimed || before == null) mission else mission.markedClaimed(before)
            },
        )
    }

    companion object {
        /** Swift 문자열 비교(키는 ASCII 라 UTF-16 순서와 같다). */
        internal val SWIFT_STRING: Comparator<String> = Comparator { a, b -> a.compareTo(b) }

        /** Swift `init(...)` — 같은 키는 앞의 것만. */
        fun of(
            launchAtMs: Long? = null, missions: List<Mission> = emptyList(), reportedClaimableCount: Long? = null,
            reportedClaimableRuby: Long? = null, claimedNow: List<Claim> = emptyList(), rubyBalance: Long? = null,
            serverNowMs: Long? = null, daily: DailyMissionStatus? = null, streakDays: Long? = null,
            characterMissions: List<Mission> = emptyList(),
            eventMissions: List<EventMission> = emptyList(),
        ): AchievementStatus {
            val seen = HashSet<String>()
            val seenCharacter = HashSet<String>()
            val seenEvent = HashSet<String>()
            return AchievementStatus(launchAtMs, missions.filter { seen.add(it.key) }, reportedClaimableCount, reportedClaimableRuby,
                claimedNow, rubyBalance, serverNowMs, daily, streakDays,
                characterMissions.filter { it.characterID != null && seenCharacter.add(it.key) },
                eventMissions.filter { seenEvent.add(it.key) })
        }

        /** 관대한 디코드(서비스 디코더 — 키는 convertFromSnakeCase). 최상위가 객체가 아니면 [SwiftDecodingError]. */
        fun decode(element: JsonElement): AchievementStatus {
            val c = SwiftKeyed(SwiftValue.obj(element))
            return of(
                launchAtMs = AchievementLossy.int(c, "launchAtMs"),
                missions = AchievementLossy.list(c, "missions")?.mapNotNull(::lossyMission) ?: emptyList(),
                reportedClaimableCount = AchievementLossy.int(c, "claimableCount"),
                reportedClaimableRuby = AchievementLossy.int(c, "claimableRuby"),
                claimedNow = AchievementLossy.list(c, "claimedNow")?.mapNotNull(::lossyClaim) ?: emptyList(),
                rubyBalance = AchievementLossy.int(c, "rubyBalance"),
                serverNowMs = AchievementLossy.int(c, "serverNowMs"),
                // 일일 칸 하나가 깨져도 누적 미션은 산다(객체가 아니면 null = 일일 없음).
                daily = c.element("daily")?.takeIf { it !is JsonNull }?.let { DailyMissionStatus.decodeOrNull(it) },
                streakDays = AchievementLossy.int(c, "streakDays"),
                // 캐릭터 보상 미션(맥 0.3.81). 줄 하나가 깨져도 나머지 · 루비 미션은 산다.
                characterMissions = AchievementLossy.list(c, "characterMissions")?.mapNotNull(::lossyCharacterMission) ?: emptyList(),
                // 기간 이벤트 미션. 항목 하나가 깨져도 나머지 · 다른 칸은 산다(키가 없거나 배열이 아니면 빈 목록).
                eventMissions = AchievementLossy.list(c, "eventMissions")?.mapNotNull(EventMission::lossy) ?: emptyList(),
            )
        }

        /** 캐릭터 보상 줄 — 키 · 제목 · characterId 가 다 있어야 한다(그 행만 버린다). 계열은 키 · 단계 1 · 보상 0. */
        private fun lossyCharacterMission(element: JsonElement): Mission? {
            val obj = element as? JsonObject ?: return null
            val c = SwiftKeyed(obj)
            val key = c.lossyString("key")?.takeIf { it.isNotEmpty() } ?: return null
            val title = c.lossyString("title")?.let(TextScalars::trimmingWhitespacesAndNewlines)?.takeIf { it.isNotEmpty() } ?: return null
            val characterID = c.lossyString("characterId")?.takeIf { it.isNotEmpty() } ?: return null
            val achievedAtMs = AchievementLossy.int(c, "achievedAtMs")
            val claimedAtMs = AchievementLossy.int(c, "claimedAtMs")
            return Mission.of(
                key = key,
                series = key,
                tier = 1,
                title = title,
                detail = c.lossyString("detail") ?: "",
                reward = 0,
                target = AchievementLossy.int(c, "target") ?: 1,
                progress = AchievementLossy.int(c, "progress") ?: 0,
                achieved = c.lossyBool("achieved") ?: (achievedAtMs != null),
                claimed = c.lossyBool("claimed") ?: (claimedAtMs != null),
                achievedAtMs = achievedAtMs,
                claimedAtMs = claimedAtMs,
                sort = AchievementLossy.int(c, "sort") ?: Long.MAX_VALUE,
                characterID = characterID,
            )
        }

        /** 키나 제목이 없는(또는 빈) 미션은 null — 그 행만 버린다. 받음/달성 칸이 없거나 틀리면 시각으로, 둘 다 없으면 **아니다**. */
        private fun lossyMission(element: JsonElement): Mission? {
            val obj = element as? JsonObject ?: return null
            val c = SwiftKeyed(obj)
            val key = c.lossyString("key")?.takeIf { it.isNotEmpty() } ?: return null
            val title = c.lossyString("title")?.let(TextScalars::trimmingWhitespacesAndNewlines)?.takeIf { it.isNotEmpty() } ?: return null
            val achievedAtMs = AchievementLossy.int(c, "achievedAtMs")
            val claimedAtMs = AchievementLossy.int(c, "claimedAtMs")
            val claimed = c.lossyBool("claimed") ?: (claimedAtMs != null)
            return Mission.of(
                key = key,
                series = c.lossyString("series"),
                tier = AchievementLossy.int(c, "tier") ?: 1,
                title = title,
                detail = c.lossyString("detail") ?: "",
                reward = AchievementLossy.int(c, "reward") ?: 0,
                target = AchievementLossy.int(c, "target") ?: 1,
                progress = AchievementLossy.int(c, "progress") ?: 0,
                achieved = c.lossyBool("achieved") ?: (achievedAtMs != null),
                claimed = claimed,
                achievedAtMs = achievedAtMs,
                claimedAtMs = claimedAtMs,
                sort = AchievementLossy.int(c, "sort") ?: Long.MAX_VALUE,
            )
        }

        private fun lossyClaim(element: JsonElement): Claim? {
            val obj = element as? JsonObject ?: return null
            val c = SwiftKeyed(obj)
            val key = c.lossyString("key")?.takeIf { it.isNotEmpty() } ?: return null
            return Claim.of(key, c.lossyString("title") ?: "", AchievementLossy.int(c, "reward") ?: 0)
        }
    }
}

/** 관대한 디코드 부품(Swift `AchievementLossyNumber` · `achievementLossyList` — DailyMissions 도 같은 부품을 쓴다). */
internal object AchievementLossy {
    /**
     * 숫자면 정수로(소수는 0 쪽으로 버림 — |v| < 9e15 일 때만), 글자 숫자("23")도 받는다(앞뒤 `.whitespaces` 를 지우고 Swift `Int(글자)`).
     * 칸이 없거나 null 이거나 아무것도 아니면 null.
     */
    fun int(c: SwiftKeyed, key: String): Long? {
        val value = c.element(key) ?: return null
        if (value is JsonNull) return null
        return number(value)
    }

    fun number(value: JsonElement): Long? {
        try {
            return SwiftValue.int(value)
        } catch (e: SwiftDecodingError) {
            // 다음 꼴로.
        }
        try {
            val d = SwiftValue.double(value)
            if (d.isFinite() && kotlin.math.abs(d) < 9.0e15) return d.toLong()
        } catch (e: SwiftDecodingError) {
            // 다음 꼴로.
        }
        val text = (value as? JsonPrimitive)?.takeIf { it.isString }?.content ?: return null
        return parseSwiftInt(TextScalars.trimmingWhitespaces(text))
    }

    /** 배열이 아니면 null, 배열이면 원소들(원소마다 따로 읽는 것은 부르는 쪽). */
    fun list(c: SwiftKeyed, key: String): List<JsonElement>? {
        if (!c.contains(key)) return null
        return c.element(key) as? JsonArray
    }
}

/** 받기 실패 문구(맥 · 폰 · Android 한 벌). */
object AchievementNoticeText {
    const val claimFailed = "받지 못했어요. 잠시 후 다시 시도해 주세요"
    /** 실패한 **그 줄** 안의 문장(버튼 옆 보조 문장 자리 — 버튼이 남으니 다시 누르는 것이 재시도다). */
    const val claimFailedRow = "받지 못했어요 · 다시 눌러 주세요"
}

/**
 * 연속 근무 칩의 문구(순수 — 값으로 검증한다). 숫자는 서버 `streak_days` 그대로다 — 폰은 `achievements_status`(맥은 `ultra_wallet_sync`, 폰은
 * 금지 호출 · 같은 날짜 규칙). 판정은 서버가 한다.
 */
object HeaderStreakCopy {
    const val icon: String = "flame.fill"

    /** 화면 글자. **0일도 그린다**(사장님 예시가 "연속 0일 근무!"다). */
    fun text(days: Long): String = "연속 ${maxOf(0L, days)}일 근무!"

    /** 톡백 문구. 느낌표를 읽지 않게 뺀다. */
    fun accessibilityLabel(days: Long): String = "연속 ${maxOf(0L, days)}일 근무"
}

/** `achievement_claim(p_key)` · `daily_mission_claim(p_key)` 본문 — **키를 언제나 싣는다**(null = 받을 것 전부). */
data class AchievementClaimRequest(val pKey: String?) {
    fun body(): JsonObject = JsonObject(mapOf("p_key" to (pKey?.let { JsonPrimitive(it) } ?: JsonNull)))
}

/**
 * `achievement_character_claim(p_key, p_protocol)` 본문(맥 0.3.81). 키 둘을 **언제나** 싣는다 — 서버가 능력 번호로 그림 없는 클라를 거른다
 * (`needs_update`). 번호는 그림이 실재하는 캐릭터로 정한 상점 번호(`ShopWire.protocolVersion`)다.
 */
data class AchievementCharacterClaimRequest(val pKey: String, val pProtocol: Int) {
    fun body(): JsonObject = JsonObject(mapOf("p_key" to JsonPrimitive(pKey), "p_protocol" to JsonPrimitive(pProtocol)))
}

/** `achievement_character_claim` 응답 — 상태 모양 + 결과 어휘(`status`) + 받은 캐릭터(`claimed_now[].character_id`). */
data class AchievementCharacterClaimResponse(
    val status: AchievementStatus,
    val outcome: Outcome?,
    val claimedCharacterIDs: List<String> = emptyList(),
) {
    enum class Outcome(val wire: String) {
        ok("ok"), already("already"), notMet("not_met"), hidden("hidden"), unknownKey("unknown_key"), needsUpdate("needs_update");

        companion object {
            fun fromWire(raw: String?): Outcome? = entries.firstOrNull { it.wire == raw }
        }
    }

    companion object {
        /** 관대한 디코드(서비스 디코더 — 키는 convertFromSnakeCase). 최상위가 객체가 아니면 [SwiftDecodingError]. */
        fun decode(element: JsonElement): AchievementCharacterClaimResponse {
            val state = AchievementStatus.decode(element)
            val c = SwiftKeyed(SwiftValue.obj(element))
            val ids = AchievementLossy.list(c, "claimedNow")?.mapNotNull { e ->
                (e as? JsonObject)?.let { SwiftKeyed(it).lossyString("characterId") }?.takeIf { it.isNotEmpty() }
            } ?: emptyList()
            return AchievementCharacterClaimResponse(state, Outcome.fromWire(c.lossyString("status")), ids)
        }
    }
}
