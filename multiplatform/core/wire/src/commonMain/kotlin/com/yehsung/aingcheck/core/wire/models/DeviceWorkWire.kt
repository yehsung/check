// 원본: Sources/CheckMobileKit/Session/MobileDeviceService.swift:1-100 · Session/MobilePhoneWorkService.swift:1-107 · Me/MeProfileService.swift:1-9 · Me/MeAILimitsService.swift:38-51 · CheckCore/TodoSync.swift:20-210(전선 몫) · Achievements.swift:262-273 · WeeklyWorkReward.swift:362-380 · Megaphone.swift:27-35 @ 1b8260d
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.json.swiftTry
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// ---------------------------------------------------------------- 기기 등록 · 릴리스(폰)

/**
 * `client_release(p_platform)` 응답. 앞 다섯 칸은 Swift `ClientReleaseResponse` 그대로다.
 * 뒤 세 칸(`latest_version`·`download_url`·`updated_at`)은 서버가 마이그레이션 20261101100000 부터 더 주는 칸으로 **Kotlin 에만** 있다
 * (Swift 에 없어 Swift 골든 덤프와 맞출 때는 뺀다 — 디코드 골든·요청 골든 시험). 옛 서버(세 칸 없음)면 null 이다.
 * 시각은 이 파일의 다른 서버 시각 칸(`started_at`·`ended_at`)처럼 원문 문자열로 둔다.
 *
 * 판 10(계약 판 1 — server-contract.md §3-1 · §13-2 ◇41·◇42 · checkcore-group-layer.md §2-3 `ClientRelease`): `contract`·`mode`·`gate`·
 * `server_bundle`·`features`(app_bootstrap 과 같은 일곱 칸)를 더 받는다(서버는 모두 null 아님으로 준다). 이 칸들은 **lossy** 다 — 새 칸 하나가
 * 모양이 틀려도 앞 칸(min_build 막기 판정)을 잃지 않는다. 앞 여덟 칸은 예전 합성 직렬화기와 같은 엄격함(`decodeIfPresent` — 없음·null 은 null,
 * 타입이 다르면 던진다)을 그대로 지킨다. 낱말(`mode`·`gate`)은 글자로 받는다(모르는 모드 = legacy · `probe` = off — [GateMode]).
 * 로그인 뒤에는 `app_bootstrap` 값이 이긴다(◇42).
 */
@Serializable(with = ClientReleaseResponse.Serializer::class)
data class ClientReleaseResponse(
    val status: String? = null,
    val platform: String? = null,
    val minBuild: Long? = null,
    val latestBuild: Long? = null,
    val notes: String? = null,
    val latestVersion: String? = null,
    val downloadUrl: String? = null,
    val updatedAt: String? = null,
    /** 계약 판(지금 1). 〔판 10〕 */
    val contract: Long? = null,
    /** 일반 쪽 모드 `legacy`|`group`(로그인 전 판정 — 로그인 뒤에는 app_bootstrap 이 이긴다). 〔판 10〕 */
    val mode: String? = null,
    /** 옛 판 문지기 `off`|`probe`|`block`(새 판은 probe = off). 〔판 10〕 */
    val gate: String? = null,
    /** 로그인 전 기능 문(◇42 — `app_bootstrap.features` 와 같은 일곱 칸, 소셜 단추는 여기 `social_login`). 〔판 10〕 */
    val features: AppBootstrap.Features? = null,
    /** 최상위 `social_login`(◇42 전 초안 꼴 — `features.social_login` 이 없을 때만 읽는 예비). 〔판 10〕 */
    val socialLogin: Boolean? = null,
    /** 서버 묶음 표시(◇41). 〔판 10〕 */
    val serverBundle: Long? = null,
) {
    object Serializer : KSerializer<ClientReleaseResponse> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("ClientReleaseResponse")

        override fun deserialize(decoder: Decoder): ClientReleaseResponse {
            val c = SwiftDecoding.keyed(decoder)
            return ClientReleaseResponse(
                status = c.stringIfPresent("status"),
                platform = c.stringIfPresent("platform"),
                minBuild = c.longIfPresent("min_build"),
                latestBuild = c.longIfPresent("latest_build"),
                notes = c.stringIfPresent("notes"),
                latestVersion = c.stringIfPresent("latest_version"),
                downloadUrl = c.stringIfPresent("download_url"),
                updatedAt = c.stringIfPresent("updated_at"),
                contract = c.lossyLong("contract"),
                mode = c.lossyString("mode"),
                gate = c.lossyString("gate"),
                features = c.lossy("features", AppBootstrap.Features.Serializer),
                socialLogin = c.lossyBool("social_login"),
                serverBundle = c.lossyLong("server_bundle"),
            )
        }

        override fun serialize(encoder: Encoder, value: ClientReleaseResponse) {
            (encoder as JsonEncoder).encodeJsonElement(
                jsonObjectOfPresent(
                    "status" to value.status?.let(::JsonPrimitive),
                    "platform" to value.platform?.let(::JsonPrimitive),
                    "min_build" to value.minBuild?.let(::JsonPrimitive),
                    "latest_build" to value.latestBuild?.let(::JsonPrimitive),
                    "notes" to value.notes?.let(::JsonPrimitive),
                    "latest_version" to value.latestVersion?.let(::JsonPrimitive),
                    "download_url" to value.downloadUrl?.let(::JsonPrimitive),
                    "updated_at" to value.updatedAt?.let(::JsonPrimitive),
                    "contract" to value.contract?.let(::JsonPrimitive),
                    "mode" to value.mode?.let(::JsonPrimitive),
                    "gate" to value.gate?.let(::JsonPrimitive),
                    "features" to value.features?.toJson(),
                    "social_login" to value.socialLogin?.let(::JsonPrimitive),
                    "server_bundle" to value.serverBundle?.let(::JsonPrimitive),
                ),
            )
        }
    }
}

/** 판 10 이름(checkcore-group-layer.md §2-3 `ClientRelease`) — 옛 이름은 그대로 둔다(데스크톱 · 골든 시험이 부른다). */
typealias ClientRelease = ClientReleaseResponse

/** 값이 있는 칸만 실은 객체(합성 인코더의 `explicitNulls = false` 와 같은 꼴 — 직접 짠 직렬화기들이 함께 쓴다). */
internal fun jsonObjectOfPresent(vararg entries: Pair<String, JsonElement?>): JsonObject =
    JsonObject(LinkedHashMap<String, JsonElement>().apply { for ((k, v) in entries) if (v != null) put(k, v) })

/**
 * Swift `PushPrefs` — 읽을 때 칸마다 lossy, 없으면 **true**(알림은 기본 켬). 쓸 때는 앞 셋을 언제나 싣는다.
 *
 * 〔판 10 · WP-18〕 `team_chat`(그룹 대화방 — 계약 §5-2 거르기 1 ◇ · checkcore-group-layer.md §3-2 · §8 `PushPrefs.teamChat`): 받을 때 키가 없으면
 * null(= 켜짐 — [isTeamChatOn]), **보낼 때 null 이면 키를 뺀다** — 대화방 스위치를 누른 적 없는 저장은 판 9 와 같은 바이트(세 키)다. 누르면 그 값을 싣는다.
 */
@Serializable(with = PushPrefs.Serializer::class)
data class PushPrefs(
    val message: Boolean = true,
    val gomokuInvite: Boolean = true,
    val feedbackReply: Boolean = true,
    /** 그룹 대화방 알림. null = 서버가 모른다(키 없음) = 켜짐. */
    val teamChat: Boolean? = null,
    /**
     * 〔판 16 다음 · A09〕 신고 검토 마침(`report_done`). 앱에 따로 줄이 없다 — '제보 답장' 줄이 [feedbackReply] 와 함께 쓴다(아이폰 1.0.27 `PushPrefs.reportDone` 과 같다).
     * null 이면 키째 뺀다(지금 바이트 그대로 — 계약 골든 setPushPrefs). 운영 `set_push_prefs` 는 12-18 부터 이 키를 저장한다.
     */
    val reportDone: Boolean? = null,
) {
    /** 그룹 대화방 알림이 켜져 있는가(키가 없으면 켜짐). */
    val isTeamChatOn: Boolean get() = teamChat ?: true

    object Serializer : KSerializer<PushPrefs> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("PushPrefs")
        override fun deserialize(decoder: Decoder): PushPrefs {
            val c = SwiftDecoding.keyed(decoder)
            return PushPrefs(
                message = c.lossyBool("message") ?: true,
                gomokuInvite = c.lossyBool("gomoku_invite") ?: true,
                feedbackReply = c.lossyBool("feedback_reply") ?: true,
                teamChat = c.lossyBool("team_chat"),
                reportDone = c.lossyBool("report_done"),
            )
        }
        override fun serialize(encoder: Encoder, value: PushPrefs) {
            (encoder as JsonEncoder).encodeJsonElement(
                jsonObjectOfPresent(
                    "message" to JsonPrimitive(value.message),
                    "gomoku_invite" to JsonPrimitive(value.gomokuInvite),
                    "feedback_reply" to JsonPrimitive(value.feedbackReply),
                    "team_chat" to value.teamChat?.let(::JsonPrimitive),
                    "report_done" to value.reportDone?.let(::JsonPrimitive),
                ),
            )
        }
    }
}

@Serializable
data class RegisterDeviceResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("device_id") val deviceId: String? = null,
    @SerialName("push_prefs") val pushPrefs: PushPrefs? = null,
    /** 〔판 14 · A45〕 `unauthorized` 의 까닭 — `device_removed`(다른 기기에서 이 설치를 뺐음) · `session_ended`(이 로그인이 이미 끝남). */
    @SerialName("reason") val reason: String? = null,
)

@Serializable
data class UnregisterDeviceResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("removed") val removed: Boolean? = null,
)

@Serializable
data class SetPushPrefsResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("push_prefs") val pushPrefs: PushPrefs? = null,
)

/**
 * register_device 본문(iOS 모양 — `p_platform` 은 주입한다: C§3.2 C-2 "MobileDeviceRPC.platform = ios → AppInfo.platform").
 * nil 칸은 키를 뺀다(합성 인코더). Android 는 서버 ① 뒤 `register_device_fcm`(K5) 하나로 간다 — W2-a 몫.
 */
@Serializable
data class RegisterDeviceRequest(
    @SerialName("p_installation_id") val pInstallationId: String,
    @SerialName("p_platform") val pPlatform: String,
    @SerialName("p_app_build") val pAppBuild: Long,
    @SerialName("p_app_version") val pAppVersion: String? = null,
    @SerialName("p_apns_token") val pApnsToken: String? = null,
    @SerialName("p_apns_env") val pApnsEnv: String? = null,
)

@Serializable
data class InstallationRequest(@SerialName("p_installation_id") val pInstallationId: String)

@Serializable
data class SetPushPrefsRequest(
    @SerialName("p_installation_id") val pInstallationId: String,
    @SerialName("p_prefs") val pPrefs: PushPrefs,
)

@Serializable
data class ClientReleaseRequest(@SerialName("p_platform") val pPlatform: String)

// ---------------------------------------------------------------- 폰 근무(work_phone_* — 본문에 시각·길이를 싣지 않는다, C§4 #12)

@Serializable
data class PhoneWorkSessionInfo(
    @SerialName("id") val id: String? = null,
    @SerialName("started_at") val startedAt: String? = null,
    @SerialName("ended_at") val endedAt: String? = null,
    @SerialName("origin") val origin: String? = null,
    @SerialName("reason") val reason: String? = null,
)

@Serializable
data class PhoneWorkWallet(@SerialName("ruby_balance") val rubyBalance: Long? = null)

/**
 * Swift `PhoneWorkResponse` — 칸마다 lossy(`try?`).
 * 〔판 10 · WP-06〕 [resumed](계약 §3-3 `work_phone_start` 〔유지+〕 · §8 #3): 5분 안에 다시 시작해 서버가 **같은 세션**(같은 id · 옛 started_at)을 되열었으면
 * `status:'ok'` + `resumed:true`. 새 status 를 만들지 않는다(옛 폰은 이 칸을 버린다). 칸이 없거나 이상하면 null = 새로 시작.
 */
@Serializable(with = PhoneWorkResponse.Serializer::class)
data class PhoneWorkResponse(
    val status: String? = null,
    val session: PhoneWorkSessionInfo? = null,
    val last: PhoneWorkSessionInfo? = null,
    val serverNow: String? = null,
    val checkAt: String? = null,
    val checkAfterSeconds: Long? = null,
    val graceSeconds: Long? = null,
    val wallet: PhoneWorkWallet? = null,
    val resumed: Boolean? = null,
) {
    object Serializer : SwiftDecodableSerializer<PhoneWorkResponse>("PhoneWorkResponse") {
        override fun deserialize(decoder: Decoder): PhoneWorkResponse {
            val c = SwiftDecoding.keyed(decoder)
            return PhoneWorkResponse(
                status = c.lossyString("status"),
                session = c.lossy("session", PhoneWorkSessionInfo.serializer()),
                last = c.lossy("last", PhoneWorkSessionInfo.serializer()),
                serverNow = c.lossyString("server_now"),
                checkAt = c.lossyString("check_at"),
                checkAfterSeconds = c.lossyLong("check_after_seconds"),
                graceSeconds = c.lossyLong("grace_seconds"),
                wallet = c.lossy("wallet", PhoneWorkWallet.serializer()),
                resumed = c.lossyBool("resumed"),
            )
        }
    }
}

/**
 * 응답의 뜻(Swift `PhoneWorkOutcome` — MobilePhoneWorkService.swift:68-97). 스토어(W2-f NowStorePhoneWork)가 이것으로만 가른다.
 * 모르는 status 는 [Failed] — 지어내지 않는다.
 */
sealed interface PhoneWorkOutcome {
    /**
     * 근무 중(시작 ok · 이미 근무 중 · touch ok). [alreadyWorking] = 시작을 눌렀는데 이미 열린 세션이 있었다.
     * 〔판 10〕 [resumed] = 시작 ok 인데 서버가 5분 안의 같은 세션을 되열었다(경과는 옛 started_at 부터 — 계약 §8 #3).
     */
    data class Working(val session: PhoneWorkSessionInfo, val alreadyWorking: Boolean, val resumed: Boolean = false) : PhoneWorkOutcome
    /** 종료가 닫았다. */
    data class Stopped(val session: PhoneWorkSessionInfo?) : PhoneWorkOutcome
    /** 근무 중이 아니다. [last] = 최근 12시간 안에 닫힌 내 폰 세션. */
    data class NotWorking(val last: PhoneWorkSessionInfo?) : PhoneWorkOutcome
    /** 종료가 가리킨 세션이 지금 열린 세션이 아니다. */
    data object Mismatch : PhoneWorkOutcome
    data object NoTeam : PhoneWorkOutcome
    data object Unauthorized : PhoneWorkOutcome
    data object Failed : PhoneWorkOutcome

    companion object {
        fun from(response: PhoneWorkResponse): PhoneWorkOutcome = when (response.status) {
            // 종료 응답은 ended_at 이 찍힌 세션을 싣는다. 시작 · touch 는 열린 세션이다.
            "ok" -> response.session?.let {
                if (it.endedAt == null) Working(it, alreadyWorking = false, resumed = response.resumed == true) else Stopped(it)
            } ?: Failed
            "already_working" -> response.session?.let { Working(it, alreadyWorking = true) } ?: Failed
            "not_working" -> NotWorking(response.last)
            "mismatch" -> Mismatch
            "no_team" -> NoTeam
            "unauthorized" -> Unauthorized
            else -> Failed
        }
    }
}

/** stop 본문 — 세션 id 는 소문자(nil 이면 키를 뺀다). start·touch 는 `{}`. */
@Serializable
data class PhoneWorkStopRequest(@SerialName("p_session_id") val pSessionId: String? = null)

// ---------------------------------------------------------------- 나(프로필 카드 · AI 리밋 읽기)

@Serializable
data class MeProfileCardRow(
    @SerialName("display_name") val displayName: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
)

/** Swift `AILimitPrefsServerRow`(`ai_limits_prefs?select=main_device_id` 한 행). */
@Serializable
data class AILimitPrefsServerRow(@SerialName("main_device_id") val mainDeviceId: String? = null)

/** Swift `AILimitServerRow`(ai_limits GET 행 — 폰은 읽기만, C§3.2 E-2). 정규화·접기는 W2-c `MeAILimitsService`. */
@Serializable
data class AILimitServerRow(
    @SerialName("device_id") val deviceId: String? = null,
    @SerialName("device_label") val deviceLabel: String? = null,
    @SerialName("provider") val provider: String,
    @SerialName("five_hour_percent") val fiveHourPercent: Double? = null,
    @SerialName("five_hour_resets_at") val fiveHourResetsAt: String? = null,
    @SerialName("weekly_percent") val weeklyPercent: Double? = null,
    @SerialName("weekly_resets_at") val weeklyResetsAt: String? = null,
    @SerialName("plan_label") val planLabel: String? = null,
    @SerialName("observed_at") val observedAt: String,
)

// ---------------------------------------------------------------- 할 일 동기화 전선(TodoSync.swift 의 와이어 몫 — LWW 병합은 W1-c)

/**
 * Swift `TodoSyncWireItem` — 읽을 때는 칸마다 lossy, 쓸 때는 **키 7개를 언제나**(nil 은 null — 모양이 갈리면 서버 검증이
 * 한쪽만 거절한다). 이 타입은 키를 그대로(`created_at_ms`) 쓴다 — 응답은 키 변환 없는 JSONDecoder 로 읽는다.
 */
@Serializable(with = TodoSyncWireItem.Serializer::class)
data class TodoSyncWireItem(
    val id: String?,
    val title: String?,
    val createdAtMs: Long?,
    val updatedAtMs: Long?,
    val completedAtMs: Long?,
    val deletedAtMs: Long?,
    val originDayKey: String?,
) {
    fun toJson(): JsonObject = JsonObject(
        mapOf(
            "id" to str(id), "title" to str(title),
            "created_at_ms" to num(createdAtMs), "updated_at_ms" to num(updatedAtMs),
            "completed_at_ms" to num(completedAtMs), "deleted_at_ms" to num(deletedAtMs),
            "origin_day_key" to str(originDayKey),
        ),
    )

    object Serializer : KSerializer<TodoSyncWireItem> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("TodoSyncWireItem")
        override fun deserialize(decoder: Decoder): TodoSyncWireItem {
            val c = SwiftDecoding.keyedPlain(decoder)
            return TodoSyncWireItem(
                id = c.lossyString("id"),
                title = c.lossyString("title"),
                createdAtMs = c.lossyLong("created_at_ms"),
                updatedAtMs = c.lossyLong("updated_at_ms"),
                completedAtMs = c.lossyLong("completed_at_ms"),
                deletedAtMs = c.lossyLong("deleted_at_ms"),
                originDayKey = c.lossyString("origin_day_key"),
            )
        }
        override fun serialize(encoder: Encoder, value: TodoSyncWireItem) = (encoder as JsonEncoder).encodeJsonElement(value.toJson())
    }
}

private fun str(v: String?) = v?.let { JsonPrimitive(it) } ?: JsonNull
private fun num(v: Long?) = v?.let { JsonPrimitive(it) } ?: JsonNull

/**
 * Swift `TodoSyncRequest.rpcBody()` — `p_changes` + `p_since_ms` 를 **언제나** 싣는다(첫 동기화의 since 는 null 이어도 키가 있어야
 * 서버가 full 로 간다 — C§4 #10 · G §2-3 W1-d ⑥).
 */
data class TodoSyncRequest(val changes: List<TodoSyncWireItem>, val sinceMs: Long?) {
    fun rpcBody(): JsonObject = JsonObject(
        mapOf("p_changes" to JsonArray(changes.map { it.toJson() }), "p_since_ms" to num(sinceMs)),
    )
}

@Serializable(with = TodoSyncRejection.Serializer::class)
data class TodoSyncRejection(val id: String?, val reason: String?) {
    object Serializer : SwiftDecodableSerializer<TodoSyncRejection>("TodoSyncRejection") {
        override fun deserialize(decoder: Decoder): TodoSyncRejection {
            val c = SwiftDecoding.keyedPlain(decoder)
            return TodoSyncRejection(id = c.lossyString("id"), reason = c.lossyString("reason"))
        }
    }
}

/** Swift `TodoSyncResponse` — 칸마다 lossy. 병합 가능 판정(`mergeableResult`)은 W1-c(TodoItem 이 그쪽에 있다). */
@Serializable(with = TodoSyncResponse.Serializer::class)
data class TodoSyncResponse(
    val status: String? = null,
    val items: List<TodoSyncWireItem>? = null,
    val watermarkMs: Long? = null,
    val rejected: List<TodoSyncRejection>? = null,
    val full: Boolean? = null,
    val max: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<TodoSyncResponse>("TodoSyncResponse") {
        override fun deserialize(decoder: Decoder): TodoSyncResponse {
            val c = SwiftDecoding.keyedPlain(decoder)
            return TodoSyncResponse(
                status = c.lossyString("status"),
                items = c.lossy("items", ListSerializer(TodoSyncWireItem.serializer())),
                watermarkMs = c.lossyLong("watermark_ms"),
                rejected = c.lossy("rejected", ListSerializer(TodoSyncRejection.serializer())),
                full = c.lossyBool("full"),
                max = c.lossyLong("max"),
            )
        }
    }
}

// ---------------------------------------------------------------- W1-c 응답 타입을 받는 RPC 의 **요청** 모양

/** achievement_claim · daily_mission_claim 본문 — key 가 nil 이어도 `{"p_key": null}`(= 받을 수 있는 것 전부). */
fun achievementClaimBody(key: String?): JsonObject = JsonObject(mapOf("p_key" to str(key)))

/** weekly_work_claim 본문 — 두 키를 언제나(nil 은 null). */
fun weeklyWorkClaimBody(weekStart: String?, hours: Long?): JsonObject =
    JsonObject(mapOf("p_week_start" to str(weekStart), "p_hours" to num(hours)))

/** `send_megaphone` 본문. 〔판 10 · WP-14〕 [pTeamId] 는 group 모드에서만 — null 이면 키째 빠진다(`explicitNulls = false` · 판 9 와 같은 바이트). */
@Serializable
data class SendMegaphoneRequest(
    @SerialName("p_body") val pBody: String,
    @SerialName("p_request_id") val pRequestId: String,
    @SerialName("p_team_id") val pTeamId: String? = null,
)

/** 〔판 10 · WP-14〕 `megaphone_info(p_team_id)` 본문 — teamID 가 null 이면 `{}`(지금 `EmptyBody()` 와 같은 바이트 · checkcore §3-7). */
@Serializable
data class MegaphoneInfoRequest(@SerialName("p_team_id") val pTeamId: String? = null)

@Suppress("unused")
private val keepSwiftTry = swiftTry { 0 }
