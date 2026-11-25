// 원본: Sources/CheckCore/Megaphone.swift @ 1b8260d (요청·응답 모양 · 결과 · 본문 판정 · 문구 · 정보 · 보내기 전 판정 · request_id 쥐기 —
//       @MainActor 스토어 MegaphoneStore 의 배선 · 세대 · 비동기는 메시지 스토어 갈래(W2-b)가 이 규칙 위에 옮긴다. HTTP 래퍼는 W1-d)
// 확성기 배너(main a6791165 · b056075b — 계약 docs/plan/megaphone-banner-contract.md C1 · C4): 앱 전체에 한 번에 하나 — 누가 보내면 그 뒤
// 5분은 아무도 못 보낸다(info 의 global_* 키 · 전송 cooldown 의 scope). 작성 화면 문구 explainer · reach 는 a6791165 문구(계약 C4 — 받는 쪽
// 화면에 배너로 뜬다)다. 이 레인 골든(옛 Swift 기준선)은 아직 옛 문구라 MessageGoldenChecks 의 '기준선 뒤 문구' 표가 그 둘만 갈아 잰다.
// 〔판 10 · WP-14〕 그룹 확성기(계약 §3-8 · §13-6 F · §1-1 megaphone_team_cooldown_s 300 · megaphone_user_cooldown_s 600 · checkcore §3-7 · §4-5):
//   group 모드는 `p_team_id`(내가 든 그룹 하나)를 싣고 legacy 는 키를 싣지 않는다(판 9 와 같은 바이트). 그룹 대기('team')는 사람당으로 접지 않고
//   '이 그룹 다음 확성기까지 N분'으로 말한다. 새 상태값 not_member · forbidden_word(group) · suspended(두 모드)는 일반 실패로 접지 않는다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.rules.format.SharedText
import com.yehsung.aingcheck.core.rules.format.swiftKeyed
import kotlin.math.ceil
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * `send_megaphone(p_body, p_request_id, p_team_id)` 본문(Swift 합성 인코딩 + convertToSnakeCase — 앞 두 키는 언제나 실린다).
 * 〔판 10〕 [pTeamId] 는 값이 있을 때만 키(계약 §13-6 F — legacy 본문은 판 9 와 한 바이트도 다르지 않다).
 */
data class SendMegaphoneRequest(val pBody: String, val pRequestId: String, val pTeamId: String? = null) {
    fun body(): JsonObject = JsonObject(
        linkedMapOf<String, JsonElement>("p_body" to JsonPrimitive(pBody), "p_request_id" to JsonPrimitive(pRequestId)).also { map ->
            pTeamId?.let { map["p_team_id"] = JsonPrimitive(it) }
        },
    )
}

/** `megaphone_info()` 응답. 칸은 모두 선택(Swift `decodeIfPresent` — 모양이 틀린 칸은 **전체** 디코드 실패). */
data class MegaphoneInfoResponse(
    val status: String? = "ok",
    val enabled: Boolean? = true,
    val price: Long? = null,
    val cooldownSeconds: Long? = null,
    val cooldownRemainingSeconds: Long? = null,
    val recipients: Long? = null,
    val maxLength: Long? = null,
    val rubyBalance: Long? = null,
    /** 앱 전체에 한 번에 하나: 누가 보내면 그 뒤 이만큼은 아무도 못 보낸다(서버 300). 옛 서버엔 없다. */
    val globalCooldownSeconds: Long? = null,
    /** 앱 전체 대기의 남은 초. [cooldownRemainingSeconds] 는 이미 **사람당·전체 중 긴 쪽**이다(옛 앱이 그대로 맞는 시간을 말하게). */
    val globalCooldownRemainingSeconds: Long? = null,
    /** 지금 막는 쪽: `"self"`(사람당) · `"global"`(앱 전체) · `"team"`(그 그룹 — group 모드) · null(안 막힘 · 옛 서버). */
    val cooldownScope: String? = null,
    /** 〔판 10〕 이 정보가 어느 그룹 것인가(group 모드 `megaphone_info(p_team_id)` 가 돌려준 값 — legacy 는 없다). */
    val teamId: String? = null,
    /** 〔판 10〕 그룹 대기의 설계값(서버 `megaphone_team_cooldown_s` 300 — group 모드만). */
    val teamCooldownSeconds: Long? = null,
    /** 〔판 10〕 그 그룹 대기의 남은 초. [cooldownRemainingSeconds] 는 이미 **사람당·그룹 중 긴 쪽**이다. */
    val teamCooldownRemainingSeconds: Long? = null,
) {
    companion object {
        fun decode(element: JsonElement): MegaphoneInfoResponse {
            val k = swiftKeyed(element)
            return MegaphoneInfoResponse(
                status = k.stringIfPresent("status"), enabled = k.boolIfPresent("enabled"), price = k.intIfPresent("price"),
                cooldownSeconds = k.intIfPresent("cooldownSeconds"), cooldownRemainingSeconds = k.intIfPresent("cooldownRemainingSeconds"),
                recipients = k.intIfPresent("recipients"), maxLength = k.intIfPresent("maxLength"), rubyBalance = k.intIfPresent("rubyBalance"),
                globalCooldownSeconds = k.intIfPresent("globalCooldownSeconds"),
                globalCooldownRemainingSeconds = k.intIfPresent("globalCooldownRemainingSeconds"),
                cooldownScope = k.stringIfPresent("cooldownScope"),
                // 〔판 10〕 새 칸은 관대하게(모양이 틀려도 그 칸만 null — 옛 칸 디코드를 새 칸이 깨지 않게).
                teamId = k.lossyString("teamId"),
                teamCooldownSeconds = k.lossyInt("teamCooldownSeconds"),
                teamCooldownRemainingSeconds = k.lossyInt("teamCooldownRemainingSeconds"),
            )
        }
    }
}

/** 확성기 대기가 누구 몫인가. 서버 어휘 `'self'` 는 Swift 의 `.self` 와 겹쳐 `.personal` 로 옮겼다(Kotlin 도 같은 이름). */
enum class MegaphoneCooldownScope {
    /** 사람당(보낸 사람 본인 10분). */
    personal,

    /** 앱 전체(누가 보내면 그 뒤 5분은 아무도). */
    global,

    /** 〔판 10〕 그 그룹(그룹마다 5분에 하나 — group 모드). 사람당으로 접지 않는다(WP-14 회귀). */
    team;

    /** 남과 나눠 쓰는 대기인가(앱 전체 · 그룹 — checkcore `isShared`). */
    val isShared: Boolean get() = this != personal

    companion object {
        /** 서버 문자열 → 값. 모르는 값·null 은 사람당(옛 서버가 말하던 유일한 대기다). */
        fun of(serverValue: String?): MegaphoneCooldownScope = when (serverValue) {
            "global" -> global
            "team" -> team
            else -> personal
        }
    }
}

/** `send_megaphone` 응답. status 만 필수(없으면 디코드 실패), 나머지는 선택. */
data class MegaphoneSendResponse(
    val status: String,
    val megaphoneId: String? = null,
    val recipients: Long? = null,
    val price: Long? = null,
    val rubyBalance: Long? = null,
    val duplicate: Boolean? = null,
    val need: Long? = null,
    val have: Long? = null,
    val maxLength: Long? = null,
    val retryAfterSeconds: Long? = null,
    val cooldownSeconds: Long? = null,
    /** cooldown 응답이 어느 쪽에 막혔는가: `"self"`(사람당) · `"global"`(앱 전체) · `"team"`(그 그룹). 옛 서버엔 없다(= 사람당). */
    val scope: String? = null,
) {
    companion object {
        fun decode(element: JsonElement): MegaphoneSendResponse {
            val k = swiftKeyed(element)
            return MegaphoneSendResponse(
                status = k.string("status"), megaphoneId = k.stringIfPresent("megaphoneId"), recipients = k.intIfPresent("recipients"),
                price = k.intIfPresent("price"), rubyBalance = k.intIfPresent("rubyBalance"), duplicate = k.boolIfPresent("duplicate"),
                need = k.intIfPresent("need"), have = k.intIfPresent("have"), maxLength = k.intIfPresent("maxLength"),
                retryAfterSeconds = k.intIfPresent("retryAfterSeconds"), cooldownSeconds = k.intIfPresent("cooldownSeconds"),
                // 〔판 10〕 group 모드 서버는 같은 값을 `cooldown_scope` 로도 싣는다(계약 글자) — `scope` 가 없을 때만 그 칸을 본다.
                scope = k.stringIfPresent("scope") ?: k.lossyString("cooldownScope"),
            )
        }
    }
}

/** 보내기 결과(서버 status 의 번역). 모르는 status 는 [failed]. */
sealed interface MegaphoneSendOutcome {
    data class sent(val recipients: Long, val duplicate: Boolean) : MegaphoneSendOutcome
    data class insufficient(val need: Long?, val have: Long?) : MegaphoneSendOutcome
    data class cooldown(val retryAfterSeconds: Long?, val scope: MegaphoneCooldownScope = MegaphoneCooldownScope.personal) : MegaphoneSendOutcome
    data object noRecipients : MegaphoneSendOutcome
    data object empty : MegaphoneSendOutcome
    data class tooLong(val maxLength: Long?) : MegaphoneSendOutcome
    data object notText : MegaphoneSendOutcome
    data object disabled : MegaphoneSendOutcome
    data object blackout : MegaphoneSendOutcome
    data object unavailable : MegaphoneSendOutcome
    data object failed : MegaphoneSendOutcome

    /** 〔판 10〕 그 그룹에 없다(group 모드 — 나갔거나 내보내졌다). 소속을 다시 읽는다. */
    data object notMember : MegaphoneSendOutcome

    /** 〔판 10〕 금칙어(group 모드). 글은 입력칸에 남는다. */
    data object forbiddenWord : MegaphoneSendOutcome

    /** 〔판 10〕 정지된 계정(두 모드). */
    data object suspended : MegaphoneSendOutcome

    companion object {
        fun from(response: MegaphoneSendResponse): MegaphoneSendOutcome = when (response.status) {
            "ok" -> sent(response.recipients ?: 0, response.duplicate ?: false)
            "insufficient" -> insufficient(response.need, response.have)
            "cooldown" -> cooldown(response.retryAfterSeconds, MegaphoneCooldownScope.of(response.scope))
            "no_recipients" -> noRecipients
            "empty" -> empty
            "too_long" -> tooLong(response.maxLength)
            "not_text" -> notText
            "disabled" -> disabled
            "blackout" -> blackout
            "not_member" -> notMember
            "forbidden_word" -> forbiddenWord
            "suspended" -> suspended
            else -> failed
        }

        /** throw 로 온 실패 중 결과를 아는 것만 — 함수 없음([BlockReportRules.isMissingFunction])이면 [unavailable], 아니면 null. */
        fun fromError(isMissingFunction: Boolean): MegaphoneSendOutcome? = if (isMissingFunction) unavailable else null
    }
}

/** 확성기 본문 — 메시지 본문 규칙(정규화 · 보이는 글자 · 코드포인트 눈금)을 그대로 쓰되 상한만 앞머리 몫을 뺀다. */
object MegaphoneBody {
    /** 서버가 받는 사람 메시지 앞에 붙이는 머리("📢 "). */
    const val prefix: String = "📢 "
    val maxLength: Int get() = MessageBody.maxLength - prefix.codePointCountCompat()

    fun length(raw: String): Int = MessageBody.length(raw)

    fun validate(raw: String, maxLength: Int? = null): MessageBodyValidation =
        com.yehsung.aingcheck.core.wire.MessageBody.validate(raw, RulesWireTextRules, (maxLength ?: this.maxLength).toLong()).toRules()

    /** 서비스 래퍼의 사전 판정(Swift `sendMegaphone` 앞머리) — 빈/긴 본문은 서버를 부르지 않고 이 응답으로 끝낸다. 보낼 수 있으면 null. */
    fun localRefusal(raw: String): MegaphoneSendResponse? = when (val v = validate(raw)) {
        is MessageBodyValidation.empty -> MegaphoneSendResponse(status = "empty", maxLength = maxLength.toLong())
        is MessageBodyValidation.tooLong -> MegaphoneSendResponse(status = "too_long", maxLength = v.maxLength.toLong())
        is MessageBodyValidation.ok -> null
    }
}

object MegaphoneText {
    const val title = "확성기"
    const val icon = "📢"
    val badgeTitle: String get() = "$icon $title"
    const val explainer = "앱 사용자 모두의 화면에 크게 떠요 · 집중 중인 사람은 빼요"
    const val placeholder = "모두에게 할 말을 적어 주세요"
    const val sendButton = "보내기"
    const val cancelButton = "취소"
    fun sent(recipients: Long): String = "보냈어요 · ${recipients}명에게"
    fun alreadySent(recipients: Long): String = "이미 보냈어요 · ${recipients}명에게"
    fun shortfall(need: Long?, have: Long?): String = SharedText.shortfallNotice(need, have)
    fun cooldown(seconds: Long): String = "${cooldownMinutes(seconds)}분 뒤에 다시 보낼 수 있어요"
    /** 앱 전체 대기(누가 보내면 그 뒤 5분). 분 단위 올림. */
    fun globalCooldown(seconds: Long): String = "다음 확성기까지 ${cooldownMinutes(seconds)}분"

    /** 〔판 10〕 그 그룹 대기(그룹마다 5분에 하나). 분 단위 올림. 사람당 문구로 접지 않는다. */
    fun teamCooldown(seconds: Long): String = "이 그룹 다음 확성기까지 ${cooldownMinutes(seconds)}분"

    /**
     * 작성 화면·거절 한 줄의 대기 문구. 사람당·앱 전체·그룹 중 **더 긴 쪽**을 말하고, 같으면 나눠 쓰는 쪽(그룹 → 앱 전체) 문구다. 모두 0 이하면 null.
     * [remaining] 은 지금 막는 전체 남은 초(= 긴 쪽 — 서버 `cooldown_remaining_seconds` 와 같은 뜻), [globalRemaining] 은 그중 앱 전체 몫,
     * [teamRemaining] 은 그중 그룹 몫(〔판 10〕 group 모드만 — legacy 는 늘 0 이라 판 9 와 같은 문구).
     */
    fun cooldownLine(remaining: Long, globalRemaining: Long, teamRemaining: Long = 0): String? {
        val total = maxOf(remaining, globalRemaining, teamRemaining)
        if (total <= 0) return null
        return when {
            teamRemaining >= total -> teamCooldown(total)
            globalRemaining >= total -> globalCooldown(total)
            else -> cooldown(total)
        }
    }

    /** 남은 초 → 분(올림, 최소 1). 음수는 0 으로. */
    fun cooldownMinutes(seconds: Long): Long = maxOf(1L, (maxOf(0L, seconds) + 59) / 60)
    const val noRecipients = "받을 사람이 없어요"
    const val unavailable = "지금은 보낼 수 없어요"
    const val empty = "보낼 말을 적어 주세요"
    fun tooLong(maxLength: Long?): String = "확성기는 ${maxLength ?: MegaphoneBody.maxLength.toLong()}자까지예요. 줄여서 보내 주세요"
    val notText: String get() = MessageNoticeText.notText
    val blackout: String get() = MessageNoticeText.blackout
    const val connection = "연결이 불안정해요. 잠시 후 다시 시도해 주세요"
    const val failed = "보내지 못했어요. 잠시 후 다시 시도해 주세요"
    const val loadingInfo = "받을 사람을 세는 중이에요"
    const val infoFailed = "받을 사람 수를 못 읽었어요"
    fun reach(recipients: Long): String = "지금 보내면 ${recipients}명의 화면에 떠요"
    fun confirm(price: Long, recipients: Long): String = "루비 ${price}개로 ${recipients}명에게 보낼까요?"
    fun counter(length: Int, maxLength: Int): String = "$length/$maxLength"

    // ── 〔판 10 · WP-14〕 그룹 확성기(group 모드만 — legacy 화면은 위 문구 그대로) ──
    /** 작성 시트 설명(group). */
    const val groupExplainer = "고른 그룹 사람들 화면에 크게 떠요 · 집중 중인 사람은 빼요"
    /** 입력칸 안내(group). */
    const val groupPlaceholder = "그룹 사람들에게 할 말을 적어 주세요"
    /** 보낼 그룹 고르기 머리. */
    const val groupPickerTitle = "보낼 그룹"
    /** 결과를 모르는 요청을 쥔 동안(같은 id 로 다시 물어야 한다) 그룹 고르기를 잠근 까닭. */
    const val groupLocked = "보낸 결과를 확인하는 동안에는 그룹을 바꿀 수 없어요"
    /** group 모드의 개인(든 그룹 없음) — 📢 를 끈 까닭. */
    const val personal = "그룹에 들어가면 보낼 수 있어요"
    /** 내 그룹을 아직 못 읽었다(group 모드 — 고를 그룹을 모른다). */
    const val loadingGroups = "내 그룹을 불러오는 중이에요"
    /** `not_member` — 그 그룹에 없다(나갔거나 내보내졌다). 소속을 다시 읽는다. */
    const val notMember = "그 그룹에 없어요"
    /** `forbidden_word`(group) — 1:1 메시지와 같은 문장. 글은 입력칸에 남는다. */
    val forbiddenWord: String get() = MessageNoticeText.forbiddenWord
    /** `suspended`(두 모드) — 보내기 입구를 미리 끌 때와 서버가 거절할 때 같은 문장. */
    const val suspended = "계정이 정지돼 지금은 확성기를 보낼 수 없어요"
    /** 확인 질문(group) — 값(가격 · 받는 사람)은 서버 `megaphone_info(p_team_id)` 그대로. */
    fun confirmGroup(price: Long, groupName: String, recipients: Long): String = "루비 ${price}개로 '$groupName' ${recipients}명에게 보낼까요?"

    /** 보내기 결과 → (문구, 오류인가). [MegaphoneRules.cooldownSecondsAfter] 로 정한 남은 초를 받는다. */
    fun notice(outcome: MegaphoneSendOutcome, cooldownLeft: Long): Pair<String, Boolean> = when (outcome) {
        is MegaphoneSendOutcome.sent -> (if (outcome.duplicate) alreadySent(outcome.recipients) else sent(outcome.recipients)) to false
        is MegaphoneSendOutcome.insufficient -> shortfall(outcome.need, outcome.have) to true
        is MegaphoneSendOutcome.cooldown -> when (outcome.scope) {
            MegaphoneCooldownScope.global -> globalCooldown(cooldownLeft)
            MegaphoneCooldownScope.team -> teamCooldown(cooldownLeft)
            MegaphoneCooldownScope.personal -> cooldown(cooldownLeft)
        } to true
        MegaphoneSendOutcome.noRecipients -> noRecipients to true
        MegaphoneSendOutcome.empty -> empty to true
        is MegaphoneSendOutcome.tooLong -> tooLong(outcome.maxLength) to true
        MegaphoneSendOutcome.notText -> notText to true
        MegaphoneSendOutcome.disabled -> unavailable to true
        MegaphoneSendOutcome.blackout -> blackout to true
        MegaphoneSendOutcome.unavailable -> unavailable to true
        MegaphoneSendOutcome.failed -> failed to true
        MegaphoneSendOutcome.notMember -> notMember to true
        MegaphoneSendOutcome.forbiddenWord -> forbiddenWord to true
        MegaphoneSendOutcome.suspended -> suspended to true
    }
}

/** 확성기 정보(가격 · 받는 사람 · 상한 · 쿨다운). 시각은 1970 기준 초(Swift Date). */
data class MegaphoneInfo(
    val enabled: Boolean,
    val price: Long,
    val recipients: Long,
    val maxLength: Long,
    val cooldownSeconds: Long,
    val cooldownEndsAt: Double?,
    /** 앱 전체 대기의 설계값(서버가 말해 준 값 · 모르면 null). */
    val globalCooldownSeconds: Long? = null,
    /** 앱 전체 대기가 끝나는 시각(없으면 null). [cooldownEndsAt] 과 둘 중 늦은 쪽까지 막힌다. */
    val globalCooldownEndsAt: Double? = null,
    /** 〔판 10〕 그룹 대기의 설계값(group 모드 — 서버가 말해 준 값 · 모르면 null). */
    val teamCooldownSeconds: Long? = null,
    /** 〔판 10〕 그룹 대기가 끝나는 시각(없으면 null). 사람당 · 앱 전체와 함께 늦은 쪽까지 막힌다. */
    val teamCooldownEndsAt: Double? = null,
) {
    /** 지금 남은 대기(초, 올림) — 사람당·앱 전체·그룹 중 긴 쪽. 없으면 0. */
    fun cooldownRemaining(now: Double): Long =
        maxOf(secondsLeft(cooldownEndsAt, now), globalCooldownRemaining(now), teamCooldownRemaining(now))

    /** 그중 앱 전체 몫(초, 올림). 없으면 0. */
    fun globalCooldownRemaining(now: Double): Long = secondsLeft(globalCooldownEndsAt, now)

    /** 〔판 10〕 그중 그룹 몫(초, 올림). 없으면 0(legacy 는 늘 0). */
    fun teamCooldownRemaining(now: Double): Long = secondsLeft(teamCooldownEndsAt, now)

    /** 지금 막혀 있으면 그 한 줄(더 긴 쪽 · 같으면 나눠 쓰는 쪽 문구), 아니면 null. */
    fun cooldownLine(now: Double): String? =
        MegaphoneText.cooldownLine(cooldownRemaining(now), globalCooldownRemaining(now), teamCooldownRemaining(now))

    private fun secondsLeft(ends: Double?, now: Double): Long {
        val left = (ends ?: return 0) - now
        return if (left > 0) ceil(left).toLong() else 0
    }

    companion object {
        /** `applyInfo` 의 값 부분 — status 'ok' 이고 가격·받는 사람이 있을 때만(아니면 null = 못 읽음). */
        fun from(response: MegaphoneInfoResponse, now: Double): MegaphoneInfo? {
            if (response.status != "ok") return null
            val price = response.price ?: return null
            val recipients = response.recipients ?: return null
            val left = maxOf(0L, response.cooldownRemainingSeconds ?: 0)
            // 앱 전체 몫: 새 키가 있으면 그 값, 없고 scope 만 'global' 이면 남은 시간 전부가 앱 전체 몫이다(옛 서버는 둘 다 없다 = 0).
            val globalLeft = maxOf(0L, response.globalCooldownRemainingSeconds ?: (if (response.cooldownScope == "global") left else 0))
            // 〔판 10〕 그룹 몫: 같은 규칙(새 칸 → scope 'team' 이면 남은 시간 전부). legacy 서버는 둘 다 없다 = 0.
            val teamLeft = maxOf(0L, response.teamCooldownRemainingSeconds ?: (if (response.cooldownScope == "team") left else 0))
            return MegaphoneInfo(
                enabled = response.enabled ?: true,
                price = price,
                recipients = maxOf(0L, recipients),
                maxLength = response.maxLength ?: MegaphoneBody.maxLength.toLong(),
                cooldownSeconds = response.cooldownSeconds ?: MegaphoneRules.defaultCooldownSeconds,
                cooldownEndsAt = if (left > 0) now + left.toDouble() else null,
                globalCooldownSeconds = response.globalCooldownSeconds,
                globalCooldownEndsAt = if (globalLeft > 0) now + globalLeft.toDouble() else null,
                teamCooldownSeconds = response.teamCooldownSeconds,
                teamCooldownEndsAt = if (teamLeft > 0) now + teamLeft.toDouble() else null,
            )
        }
    }
}

/** 보내기 실패 뒤처리. notice 가 null 이면 문구를 남기지 않는다(오류 표시도 없음). */
data class MegaphoneFailureEffect(val notice: String?, val dropRequestID: Boolean, val serverUnavailable: Boolean, val endsConfirm: Boolean)

/** 보내기 전 판정(Swift `MegaphoneStore.requestSend` 의 순서 그대로) — 화면 상태가 아니라 값만. */
sealed interface MegaphoneSendGate {
    /** 아무 일도 하지 않는다(보내는 중 · 세션 없음). */
    data object ignore : MegaphoneSendGate
    /** 안내만 남긴다. [reloadInfo] 면 정보를 다시 읽는다. */
    data class notice(val text: String, val isError: Boolean, val reloadInfo: Boolean = false) : MegaphoneSendGate
    /** 확인 질문으로 넘어간다. */
    data object confirm : MegaphoneSendGate
}

object MegaphoneRules {
    const val defaultCooldownSeconds: Long = 600

    /**
     * 〔판 10 · WP-14〕 보내기 입구를 미리 끌 까닭(null = 막지 않는다). 순서: 정지(두 모드 — 서버 문 `me.suspended`) → group 모드에서 든 그룹이 없다(개인)
     * → group 모드인데 내 그룹을 아직 못 읽었거나 고른 그룹이 없다. legacy 는 정지만 본다(판 9 화면 그대로).
     */
    fun scopeBlock(groupMode: Boolean, groupsLoaded: Boolean, groupCount: Int, suspended: Boolean, teamID: String?): String? = when {
        suspended -> MegaphoneText.suspended
        !groupMode -> null
        groupsLoaded && groupCount == 0 -> MegaphoneText.personal
        teamID == null -> MegaphoneText.loadingGroups
        else -> null
    }

    /**
     * 확인 단계로 갈 수 있는가. 검사 순서가 문구를 정한다: 함수 없음 → 본문(빈 → 긺) → 정보 모름(못 읽었으면 오류, 읽는 중이면 안내 + 다시 읽기)
     * → 꺼짐 → 쿨다운 → 받는 사람 0 → 루비 부족(잔액을 알 때만).
     */
    fun requestSend(
        isSending: Boolean,
        hasSession: Boolean,
        serverUnavailable: Boolean,
        draft: String,
        info: MegaphoneInfo?,
        infoFailed: Boolean,
        rubyBalance: Long?,
        now: Double,
        /** 〔판 10〕 [scopeBlock] 의 값(정지 · 개인 · 그룹 모름). 있으면 무엇보다 먼저 그 한 줄로 막는다. */
        scopeBlock: String? = null,
    ): MegaphoneSendGate {
        if (isSending || !hasSession) return MegaphoneSendGate.ignore
        if (scopeBlock != null) return MegaphoneSendGate.notice(scopeBlock, true)
        if (serverUnavailable) return MegaphoneSendGate.notice(MegaphoneText.unavailable, true)
        val maxLength = (info?.maxLength ?: MegaphoneBody.maxLength.toLong()).toInt()
        when (val v = MegaphoneBody.validate(draft, maxLength)) {
            MessageBodyValidation.empty -> return MegaphoneSendGate.notice(MegaphoneText.empty, true)
            is MessageBodyValidation.tooLong -> return MegaphoneSendGate.notice(MegaphoneText.tooLong(v.maxLength.toLong()), true)
            is MessageBodyValidation.ok -> Unit
        }
        if (info == null) {
            return MegaphoneSendGate.notice(if (infoFailed) MegaphoneText.infoFailed else MegaphoneText.loadingInfo, infoFailed, reloadInfo = true)
        }
        if (!info.enabled) return MegaphoneSendGate.notice(MegaphoneText.unavailable, true)
        info.cooldownLine(now)?.let { return MegaphoneSendGate.notice(it, true) }
        if (info.recipients <= 0) return MegaphoneSendGate.notice(MegaphoneText.noRecipients, true)
        if (rubyBalance != null && rubyBalance < info.price) {
            return MegaphoneSendGate.notice(MegaphoneText.shortfall(info.price, rubyBalance), true)
        }
        return MegaphoneSendGate.confirm
    }

    /** 정보 줄(작성 창 위 한 줄) — 함수 없음 → 정보 모름 → 꺼짐 → 쿨다운 → 받는 사람 0 → 도달 수. */
    fun infoLine(serverUnavailable: Boolean, info: MegaphoneInfo?, infoFailed: Boolean, now: Double, scopeBlock: String? = null): String {
        if (scopeBlock != null) return scopeBlock
        if (serverUnavailable) return MegaphoneText.unavailable
        if (info == null) return if (infoFailed) MegaphoneText.infoFailed else MegaphoneText.loadingInfo
        if (!info.enabled) return MegaphoneText.unavailable
        info.cooldownLine(now)?.let { return it }
        if (info.recipients <= 0) return MegaphoneText.noRecipients
        return MegaphoneText.reach(info.recipients)
    }

    /** 정보 응답 뒤 루비 미러 — 정보를 받아들였고(ok · 가격 · 받는 사람) 응답에 잔액이 있을 때만 바꾼다. */
    fun rubyAfterInfo(response: MegaphoneInfoResponse, accepted: MegaphoneInfo?, current: Long?): Long? =
        if (accepted != null && response.rubyBalance != null) response.rubyBalance else current

    /** 보내기 응답 뒤 루비 미러 — 어떤 결과든 응답에 잔액이 있으면 그 값(서버 값만 믿는다). */
    fun rubyAfterSend(response: MegaphoneSendResponse, current: Long?): Long? = response.rubyBalance ?: current

    /** throw 로 끝난 보내기의 뒤처리(C§4 #26). 취소는 말없이 id 를 쥐고, 함수 없음은 id 를 버리고 막고, 그 밖(결과 모름)은 id 를 쥔 채 확인 단계에 남는다. */
    fun afterSendFailure(error: ServiceErrorFacts): MegaphoneFailureEffect = when {
        error == ServiceErrorFacts.cancelled -> MegaphoneFailureEffect(notice = null, dropRequestID = false, serverUnavailable = false, endsConfirm = false)
        BlockReportRules.isMissingFunction(error) ->
            MegaphoneFailureEffect(notice = MegaphoneText.unavailable, dropRequestID = true, serverUnavailable = true, endsConfirm = true)
        else -> MegaphoneFailureEffect(notice = MegaphoneText.connection, dropRequestID = false, serverUnavailable = false, endsConfirm = false)
    }

    /** cooldown 응답 뒤 남은 초: 서버가 준 값 → 아는 정보의 그 쪽(사람당 · 앱 전체 · 그룹) 쿨다운 → 기본 600, 최소 1. */
    fun cooldownSecondsAfter(outcome: MegaphoneSendOutcome.cooldown, info: MegaphoneInfo?): Long {
        val fallback = when (outcome.scope) {
            MegaphoneCooldownScope.global -> info?.globalCooldownSeconds
            MegaphoneCooldownScope.team -> info?.teamCooldownSeconds
            MegaphoneCooldownScope.personal -> info?.cooldownSeconds
        }
        return maxOf(1L, outcome.retryAfterSeconds ?: fallback ?: defaultCooldownSeconds)
    }

    /** 보낸 뒤의 정보 갱신(Swift `apply`): 새로 보냈으면 지금부터 쿨다운, cooldown 이면 남은 초, 받는 사람 0 · 꺼짐 반영. */
    fun infoAfter(outcome: MegaphoneSendOutcome, info: MegaphoneInfo?, now: Double): MegaphoneInfo? {
        val known = info ?: return null
        return when (outcome) {
            is MegaphoneSendOutcome.sent -> if (outcome.duplicate) {
                known
            } else {
                val global = known.globalCooldownSeconds?.takeIf { it > 0 }
                val team = known.teamCooldownSeconds?.takeIf { it > 0 }
                known.copy(
                    cooldownEndsAt = now + known.cooldownSeconds.toDouble(),
                    globalCooldownEndsAt = global?.let { now + it.toDouble() } ?: known.globalCooldownEndsAt,
                    teamCooldownEndsAt = team?.let { now + it.toDouble() } ?: known.teamCooldownEndsAt,
                )
            }
            is MegaphoneSendOutcome.cooldown -> {
                val ends = now + cooldownSecondsAfter(outcome, known).toDouble()
                // 〔판 10 · WP-14 회귀〕 그룹 대기는 그룹 칸에 — 사람당 칸으로 접으면 문구가 '다시 보낼 수 있어요'(내 탓)로 바뀐다.
                when (outcome.scope) {
                    MegaphoneCooldownScope.global -> known.copy(globalCooldownEndsAt = ends)
                    MegaphoneCooldownScope.team -> known.copy(teamCooldownEndsAt = ends)
                    MegaphoneCooldownScope.personal -> known.copy(cooldownEndsAt = ends)
                }
            }
            MegaphoneSendOutcome.noRecipients -> known.copy(recipients = 0)
            MegaphoneSendOutcome.disabled -> known.copy(enabled = false)
            else -> known
        }
    }
}

/**
 * 확성기 request_id 쥐기(C§4 #26) — 결과를 모르는 실패(오프라인 · 5xx · 응답 해석 실패 · 취소)면 **쥔 채** 확인 단계에 남아 다시 누르면
 * 같은 id 로 묻는다(서버가 이미 처리했을 수 있다 — 두 번 깎이지 않게). 함수 없음이면 서버에서 아무것도 안 돌았으니 버린다.
 */
class MegaphoneRequestID {
    var pending: String? = null
        private set

    /** 보낼 id — 쥔 것이 있으면 그것, 없으면 새로 만들어 쥔다(접지 않는다 — 소문자 uuid 는 생성기 몫, Swift 와 같다). */
    fun begin(make: () -> String): String {
        pending?.let { return it }
        val made = make()
        pending = made
        return made
    }

    /** 서버가 답을 줬다(어떤 status 든) — 그 id 를 버린다. 그 사이 다른 id 를 쥐었으면 건드리지 않는다. */
    fun settle(requestID: String) {
        if (pending == requestID) pending = null
    }

    /** throw 로 끝났다. 함수 없음이면 버리고, 그 밖(결과 모름 · 취소)은 쥔다. */
    fun failed(isMissingFunction: Boolean) {
        if (isMissingFunction) pending = null
    }

    /** 로그아웃 · 계정 전환. */
    fun reset() {
        pending = null
    }
}
