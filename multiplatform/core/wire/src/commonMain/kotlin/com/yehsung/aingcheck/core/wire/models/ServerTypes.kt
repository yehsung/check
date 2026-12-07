// 계약: server-contract.md §2-1 · §3 공통 규칙 · §13-6 A·I (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §1-1 · §3-1 · §8
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.json.SwiftDecodingErrorKind
import com.yehsung.aingcheck.core.wire.json.SwiftDecodingException
import com.yehsung.aingcheck.core.wire.json.SwiftKeyed
import com.yehsung.aingcheck.core.wire.json.SwiftNumbers
import com.yehsung.aingcheck.core.wire.json.lossyList
import com.yehsung.aingcheck.core.wire.json.swiftTry
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 그룹 개편 공용 원자(CheckCore Group/ServerTypes.swift 와 같은 자리) — 열린 낱말 · 시각 · 커서 · 사람 줄 · {status} 응답.
// 규칙(checkcore §8): 서버 낱말은 **String 으로 받는다**(enum 으로 받으면 모르는 값에 응답 전체가 깨진다). 아래 object 들은 아는 낱말 상수와
// 접기 함수만 준다 — 모르는 모드 = legacy · 모르는 역할 = member · 모르는 status = 일반 실패(화면이 `else` 갈래로). 시각은 원문 글자,
// 대화방 글 id·커서는 Long(커서는 글자일 수도 있어 JsonPrimitive), uuid 는 String.
// GateMode(`off`·`probe`·`block`)도 여기 둔다(checkcore §9-1 자리 — WP-01 `AppBootstrapModels.kt` 에서 옮겨 접음). `Suspension` 은 이 파일 한 벌을
// `app_bootstrap.me.suspended` · `my_account.suspended` 가 함께 쓴다(서버 문 계정별 저장본 때문에 쓰기 길도 있다).

// ---------------------------------------------------------------- 열린 낱말

/**
 * RPC 응답 봉투의 `status`(계약 §3 공통 규칙 + 함수별 상태 열). 화면은 [recognized] 로 '그 함수가 아는 낱말'만 가르고
 * 나머지(모르는 낱말 · null)는 일반 실패 문구로 접는다. 함수별 낱말 묶음은 [RPCStatusWords].
 */
object RPCStatus {
    // 공통(계약 §3 머리)
    const val ok = "ok"
    const val unauthorized = "unauthorized"
    const val invalid = "invalid"
    const val notEnabled = "not_enabled"
    const val suspended = "suspended"
    const val forbidden = "forbidden"
    // 〔판 13 · A46 · REACTIONS-HIDE §2-6〕 team_chat_hide — 운영자가 문제없다고 푼 글(그룹장이 다시 못 가림) · 운영자가 가린 글(그룹장이 못 풂).
    const val adminDecided = "admin_decided"
    const val adminHidden = "admin_hidden"
    // 〔판 14 · CONTRACT-GGL §4-1〕 내가 든 그룹이 이 게임을 막았다 · 상대가 이 게임을 할 수 없다(그룹 이름 · 까닭은 오지 않는다).
    const val gameBlocked = "game_blocked"
    const val targetGameBlocked = "target_game_blocked"
    const val notMember = "not_member"
    const val flood = "flood"
    const val blackout = "blackout"
    const val tooLong = "too_long"
    const val notText = "not_text"
    const val forbiddenWord = "forbidden_word"

    /** 〔판 13 · 멘션 · MENTION-contract §1〕 `team_chat_send(_photo)` — 서로 다른 `p_mentions` id 가 11개 이상(`max_mentions: 10`). */
    const val tooManyMentions = "too_many_mentions"

    // 그룹 만들기·들어가기·관리(§3-2)
    const val requested = "requested"
    const val alreadyMember = "already_member"
    const val notFound = "not_found"
    const val expired = "expired"
    const val usedUp = "used_up"
    const val full = "full"
    const val limitTeams = "limit_teams"
    const val limitCreated = "limit_created"
    const val limitDaily = "limit_daily"
    const val nameInvalid = "name_invalid"
    const val notAllowed = "not_allowed"
    const val ownerMustTransfer = "owner_must_transfer"

    // 계정(§3-1)
    const val taken = "taken"
    const val impersonation = "impersonation"
    const val ageRequired = "age_required"
    const val termsRequired = "terms_required"
    const val denied = "denied"

    // 신고(§3-11 · report_content 와 같은 어휘 — checkcore AccountModels 주석)
    const val invalidReason = "invalid_reason"
    const val rateLimit = "rate_limit"

    // 대화방(§3-6)
    const val invalidPhoto = "invalid_photo"

    /** 〔판 13 · 반응 REACTIONS-HIDE-contract §2-2〕 `team_chat_react` · `message_react` — 여섯 키 밖(`keys` 로 허용 키를 준다). */
    const val invalidKey = "invalid_key"

    /**
     * 〔판 13 · 그룹 사진 CONTRACT §2-3〕 `team_photo_begin` 의 하루 한도. **[rateLimit](`rate_limit` — report_target 낱말)과 글자가 다르다** — 그것을 쓰면
     * 한도가 '그 밖' 문구로 샌다.
     */
    const val rateLimited = "rate_limited"

    /** 계약 §3 공통 상태값(모든 auth RPC 가 낼 수 있음). */
    val common: Set<String> = setOf(ok, unauthorized, invalid, notEnabled, suspended, forbidden, notMember, flood, blackout, tooLong, notText, forbiddenWord)

    fun isOK(raw: String?): Boolean = raw == ok

    /** [raw] 가 [words] 안이면 그대로, 아니면(모르는 낱말 · null) null — 화면은 null 을 **일반 실패**로 접는다. */
    fun recognized(raw: String?, words: Set<String>): String? = raw?.takeIf { it in words }
}

/**
 * 함수별로 아는 status 낱말(계약 §3-1 · §3-2 · §3-3 · §3-6 · §3-8 · §3-11 의 상태 열). §13-6 A 가 'legacy 에서는 `not_enabled`' 라 적은
 * 함수에는 `not_enabled` 를 더했다(§3-2 표에는 빠져 있음).
 */
object RPCStatusWords {
    private val S = RPCStatus

    // §3-1 계정
    val checkDisplayName: Set<String> = setOf(S.ok, S.taken, S.forbiddenWord, S.impersonation, S.invalid)
    val completeProfile: Set<String> = checkDisplayName + setOf(S.ageRequired, S.termsRequired)
    val confirmAge: Set<String> = setOf(S.ok)
    val myAccount: Set<String> = setOf(S.ok)
    val setFocusMode: Set<String> = setOf(S.ok, S.denied)
    val setRankVisibility: Set<String> = setOf(S.ok, S.invalid)
    val appNoticeFeed: Set<String> = setOf(S.ok)

    // §3-11 신고 — report_content 와 같음 + invalid(§13-6 J)
    val reportTarget: Set<String> = setOf(S.ok, S.invalid, S.invalidReason, S.tooLong, S.rateLimit, S.unauthorized)

    // §3-2 그룹
    val teamMine: Set<String> = setOf(S.ok)
    val teamPreview: Set<String> = setOf(S.ok, S.notFound, S.expired, S.usedUp, S.full, S.notEnabled)
    val teamPublicList: Set<String> = setOf(S.ok, S.notEnabled)
    val teamCreate: Set<String> =
        setOf(S.ok, S.notAllowed, S.limitTeams, S.limitCreated, S.limitDaily, S.nameInvalid, S.suspended, S.notEnabled)
    val teamJoin: Set<String> =
        setOf(S.ok, S.requested, S.alreadyMember, S.notFound, S.expired, S.usedUp, S.full, S.limitTeams, S.suspended, S.notEnabled)
    val teamJoinPublic: Set<String> = teamJoin
    val teamRequestCancel: Set<String> = setOf(S.ok, S.notFound, S.notEnabled)
    val teamRequests: Set<String> = setOf(S.ok, S.forbidden, S.notEnabled)
    val teamRequestDecide: Set<String> = setOf(S.ok, S.forbidden, S.notFound, S.full, S.limitTeams, S.notEnabled)
    val teamLeave: Set<String> = setOf(S.ok, S.ownerMustTransfer, S.notMember, S.notEnabled)
    val teamKick: Set<String> = setOf(S.ok, S.forbidden, S.notMember, S.notEnabled)
    val teamSetRole: Set<String> = setOf(S.ok, S.forbidden, S.invalid, S.notEnabled)
    val teamTransferOwner: Set<String> = setOf(S.ok, S.forbidden, S.notMember, S.notEnabled)
    val teamDisband: Set<String> = setOf(S.ok, S.forbidden, S.notEnabled)
    val teamUpdate: Set<String> = setOf(S.ok, S.forbidden, S.nameInvalid, S.invalid, S.notEnabled)
    val teamRotateCode: Set<String> = setOf(S.ok, S.forbidden, S.notEnabled)
    val teamSetMyPrefs: Set<String> = setOf(S.ok, S.notMember, S.notEnabled)

    // 〔판 13 · 그룹 사진 CONTRACT §2-3〕 rate_limited 는 begin 에만, invalid_photo 는 set 에만. remove 의 invalid 는 받아도 해가 없어 넣었다.
    val teamPhotoBegin: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.forbidden, S.suspended, S.rateLimited)
    val teamSetPhoto: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.forbidden, S.suspended, S.invalid, S.invalidPhoto)
    val teamRemovePhoto: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.forbidden, S.suspended, S.invalid)

    // §3-8 확성기(새 함수 하나)
    val teamMegaphoneHide: Set<String> = setOf(S.ok, S.forbidden)

    // §3-3 현황·리그·사람별 순위·내 근무
    val teamStatusBoard: Set<String> = setOf(S.ok, S.notMember, S.notEnabled)
    val teamLeague: Set<String> = setOf(S.ok, S.invalid)
    val teamPersonRanking: Set<String> = setOf(S.ok, S.notMember, S.invalid, S.notEnabled)
    val myWorkState: Set<String> = setOf(S.ok, S.unauthorized)

    // §3-6 대화방(legacy = not_enabled)
    val teamChatSend: Set<String> =
        setOf(S.ok, S.notMember, S.tooLong, S.notText, S.tooManyMentions, S.forbiddenWord, S.flood, S.blackout, S.suspended, S.notEnabled)
    val teamChatSendPhoto: Set<String> = teamChatSend + S.invalidPhoto
    val teamChatPage: Set<String> = setOf(S.ok, S.notMember, S.notEnabled)
    val teamChatMarkRead: Set<String> = setOf(S.ok, S.notEnabled)
    val teamChatUnread: Set<String> = setOf(S.ok, S.notEnabled)

    /** 〔판 13 · 반응〕 REACTIONS-HIDE-contract §2-2 · §2-3 · §2-5 · §3-1 · §3-2. */
    val teamChatReact: Set<String> =
        setOf(S.ok, S.unauthorized, S.notEnabled, S.invalidKey, S.suspended, S.notMember, S.blackout, S.notFound, S.flood)
    val teamChatReactionPeople: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.notMember, S.notFound)
    val teamChatItems: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.notMember, S.invalid)
    val messageReact: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.invalidKey, S.suspended, S.blackout, S.notFound, S.flood)
    val messageReactions: Set<String> = setOf(S.ok, S.unauthorized, S.notEnabled, S.invalid)
}

/** 〔판 13 · 그룹 사진 CONTRACT §2-3 · §8-1 8〕 거절 `reason` 낱말. 모르는 reason 은 '그 밖'으로 접는다. */
object GroupPhotoReason {
    const val role = "role"
    const val photoLocked = "photo_locked"
    const val badPath = "bad_path"
    const val missing = "missing"
    const val used = "used"
    const val expired = "expired"
    const val badFile = "bad_file"
}

/** `team_mine.mode`(= `app_bootstrap.mode`). **모르는 값·없음 = legacy**(지금 화면 그대로가 안전한 쪽). */
object ServerMode {
    const val legacy = "legacy"
    const val group = "group"

    fun resolve(raw: String?): String = if (raw == group) group else legacy
    fun isGroup(raw: String?): Boolean = raw == group
}

/**
 * 옛 판 문지기 낱말(계약 §13-2 ◇42 — `off` · `probe` · `block`, 글자로 받는다). **새 판은 `probe` 를 `off` 로 본다**(◇30 — 시험 머리글이 붙은
 * 요청만 막는 운영 확인용). 모르는 값·없음도 off — 막기 판정은 이 낱말이 아니라 426 · min_build 로 한다(`UpdateGate.decide`).
 */
object GateMode {
    const val off: String = "off"
    const val probe: String = "probe"
    const val block: String = "block"

    /** `block` 일 때만 block, 그 밖(`probe` · null · 모르는 값)은 off. */
    fun normalized(raw: String?): String = if (raw == block) block else off
}

/**
 * 그룹 안 역할. `deputy` 는 group 모드에서만 생긴다. **모르는 값 = 그룹원**(단추를 숨기는 쪽 — 판정은 서버 `forbidden`).
 * 할 수 있는 일 표는 계약 §3-2 '역할별로 할 수 있는 것'.
 */
object GroupRole {
    const val owner = "owner"
    const val deputy = "deputy"
    const val member = "member"

    fun resolve(raw: String?): String = when (raw) {
        owner, deputy -> raw
        else -> member
    }

    /** 주간 목표 바꾸기 — 그룹장·부그룹장. */
    fun canEditGoal(raw: String?): Boolean = resolve(raw) != member

    /** 가입 요청 승인·코드 바꾸기 — 그룹장·부그룹장. */
    fun canManageRequests(raw: String?): Boolean = resolve(raw) != member

    /** 이름·공개·승인제·초대 허용 · 부그룹장 지정·넘기기·해산 — 그룹장만. */
    fun canEditSettings(raw: String?): Boolean = resolve(raw) == owner
}

/** 그룹 공개(`visibility`). */
object GroupVisibility {
    const val public = "public"
    const val private = "private"
}

/** 들어오는 방식(`join_policy`). */
object GroupJoinPolicy {
    const val open = "open"
    const val approval = "approval"
}

/** 순위 범위(`p_scope`). 키를 안 실으면 legacy 규칙. */
object RankScope {
    const val group = "group"
    const val global = "global"
}

/** `set_rank_visibility(p_board)` 의 판. */
object RankBoardKind {
    const val token = "token"
    const val minigame = "minigame"
    const val duel = "duel"
}

// ---------------------------------------------------------------- 시각 · 커서

/** 서버 timestamptz 원문 → 날짜. 소수초(마이크로초) 있는/없는 꼴 · `Z` · `+00:00` 모두(Swift `parseDate` 와 같은 한 벌). */
object ServerInstant {
    fun parse(raw: String?): SwiftDate? = raw?.let { SwiftISO8601.parse(it) }
}

/**
 * 목록의 불투명 커서 `next`(`team_public_list` 는 text, `team_chat_page` 는 bigint 로 적혀 있다). **받은 꼴 그대로** 들고 다시 넘긴다.
 * 글자·수만 받는다(불 · null · 객체는 커서가 아님 → null).
 */
object ServerCursor {
    private val asciiInteger = Regex("^-?[0-9]{1,19}$")

    fun of(element: JsonElement?): JsonPrimitive? {
        val p = element as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return p
        return if (SwiftNumbers.isJsonNumber(p.content)) p else null
    }

    /** 대화방 `p_before`(bigint)로 넘길 값. 수면 그 값, 글자면 ASCII 정수로 읽어 본다(못 읽으면 null). */
    fun long(cursor: JsonPrimitive?): Long? {
        val c = of(cursor) ?: return null
        return if (c.isString) c.content.takeIf { asciiInteger.matches(it) }?.toLongOrNull() else SwiftNumbers.int64(c.content)
    }
}

// ---------------------------------------------------------------- 사람 줄 · 정지 · {status}

/**
 * 사람 한 줄의 보여 줄 칸(계약 §2-1 `person__card` · §13-6 I). 새 함수의 중첩 객체(`team_requests.items[].user` ·
 * `team_chat_page.items[].from` · `team_person_ranking.rows[].person`)는 여덟 키가 늘 있고, **그룹 밖이면** avatar_url · status_message ·
 * focus_mode · center 값만 null. 화면은 사진·상태메시지가 null 인 줄을 늘 그릴 수 있어야 한다. `user_id` 만 필수(없으면 그 줄을 버린다).
 */
@Serializable(with = PersonCard.Serializer::class)
data class PersonCard(
    val userId: String,
    val displayName: String? = null,
    val avatarUrl: String? = null,
    val character: String? = null,
    val statusMessage: String? = null,
    val focusMode: Boolean? = null,
    val center: String? = null,
    /** null · `'operator'`(운영자 계정 — 흉내 낸 별명과 구별). */
    val badge: String? = null,
) {
    val isOperator: Boolean get() = badge == OPERATOR_BADGE

    object Serializer : SwiftDecodableSerializer<PersonCard>("PersonCard") {
        override fun deserialize(decoder: Decoder): PersonCard = read(SwiftDecoding.keyed(decoder))

        /** 같은 객체에서 읽기(현황 줄 `GroupBoardMember` · 펼친 `PersonRankRow` 가 쓴다). */
        internal fun read(c: SwiftKeyed): PersonCard = PersonCard(
            userId = c.string("user_id"),
            displayName = c.lossyString("display_name"),
            avatarUrl = c.lossyString("avatar_url"),
            character = c.lossyString("character"),
            statusMessage = c.lossyString("status_message"),
            focusMode = c.lossyBool("focus_mode"),
            center = c.lossyString("center"),
            badge = c.lossyString("badge"),
        )
    }

    companion object {
        const val OPERATOR_BADGE = "operator"
    }
}

/**
 * 정지(`suspended`). 칸이 null 이면 정지 아님. `until` null = 무기한(제안 Q29 — 계약 미확정). 시각은 원문 글자.
 * 읽기는 칸마다 lossy. 쓰기([toJson])는 값이 있는 칸만 싣는다 — 서버 문 계정별 저장본(`AppBootstrap.Me.toJson`)이 같은 직렬화기로 다시 읽는다.
 */
@Serializable(with = Suspension.Serializer::class)
data class Suspension(val until: String? = null, val reason: String? = null) {
    fun toJson(): JsonObject = jsonObjectOfPresent("until" to until?.let(::JsonPrimitive), "reason" to reason?.let(::JsonPrimitive))

    object Serializer : SwiftDecodableSerializer<Suspension>("Suspension") {
        override fun deserialize(decoder: Decoder): Suspension {
            val c = SwiftDecoding.keyed(decoder)
            return Suspension(until = c.lossyString("until"), reason = c.lossyString("reason"))
        }

        override fun serialize(encoder: Encoder, value: Suspension) {
            (encoder as JsonEncoder).encodeJsonElement(value.toJson())
        }
    }
}

/** `{status}` 만 오는 응답 공용(confirm_age · team_request_cancel · team_kick · team_chat_mark_read …). */
@Serializable(with = RPCStatusResponse.Serializer::class)
data class RPCStatusResponse(val status: String? = null) {
    val isOK: Boolean get() = RPCStatus.isOK(status)

    object Serializer : SwiftDecodableSerializer<RPCStatusResponse>("RPCStatusResponse") {
        override fun deserialize(decoder: Decoder): RPCStatusResponse =
            RPCStatusResponse(status = SwiftDecoding.keyed(decoder).lossyString("status"))
    }
}

// ---------------------------------------------------------------- lossy 도우미(이 층의 모델 파일들이 쓴다)

/** 배열 칸을 줄마다 lossy 로 읽는다(깨진 줄만 버림 — 필수 id 가 없는 줄 포함). 칸이 없거나 null 이거나 배열이 아니면 null. */
internal fun <T : Any> SwiftKeyed.lossyRows(key: String, row: DeserializationStrategy<T>): List<T>? {
    val element = raw(key) ?: return null
    if (element is JsonNull) return null
    return swiftTry { decoder(key).lossyList(row) }
}

/** 글자 배열 칸(`providers` · `team_ids`). 글자가 아닌 원소는 버린다. */
internal fun SwiftKeyed.lossyStrings(key: String): List<String>? = lossyRows(key, String.serializer())

/** 불투명 커서 칸(`next`). */
internal fun SwiftKeyed.lossyCursor(key: String): JsonPrimitive? = ServerCursor.of(raw(key))

/** bigint id 칸 — 수 또는 ASCII 정수 글자(jsonb 가 글자로 내보내는 판도 견딘다). 없거나 못 읽으면 null. */
internal fun SwiftKeyed.lossyBigint(key: String): Long? = lossyLong(key) ?: ServerCursor.long(raw(key) as? JsonPrimitive)

/** 필수 bigint id(대화방 `message_id`). 못 읽으면 그 줄을 버리도록 던진다. */
internal fun SwiftKeyed.requiredBigint(key: String): Long =
    lossyBigint(key) ?: throw SwiftDecodingException(SwiftDecodingErrorKind.keyNotFound, "$path.$key", "bigint id 가 없다")
