// 계약: server-contract.md §3-1 · §13-2 ◇41·◇42 · §13-7 · checkcore-group-layer.md §2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 칸 대응: checkcore-group-layer.md §8(`AppBootstrap` · `.Release` · `.Features` · `.Me` · `.Limits` · `Suspension` · `AppBootstrapRequest`).
// 이 파일의 최상위 이름은 셋뿐이다 — `GateMode` · `AppBootstrap` · `AppBootstrapRequest`. 모드 낱말(`ServerMode`)·`Suspension` 은 계약 층(WP-02
// `ServerTypes.kt`)이 최상위로 두므로 여기서는 `AppBootstrap` 안에 둔다(합칠 때 같은 이름 두 벌이 생기지 않게 — 합친 뒤 한쪽으로 접는다).
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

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
 * `app_bootstrap(p_platform, p_build, p_version)` 응답 — 모드 · 기능 문 · 내 상태를 한 번에(계약 §3-1 · §13-7). 새 판이 실행 · 로그인 직후 ·
 * 앞으로 올 때 · 5분마다 · 실시간 `app_config` 신호 · 426 직후에 부른다(§7-2). **모든 칸이 옵셔널이고 lossy** 다 — 한 칸의 모양이 틀려도 나머지를
 * 읽는다(계약 §0-4 "칸 더하기만" — 모르는 키는 버린다). 낱말(`mode`·`gate`·`status`)은 글자 그대로, 시각(`switch_at`)도 원문 글자다.
 * 함수가 없는 서버(404 · PGRST202)는 [legacyFallback] 으로 본다(checkcore-group-layer.md §1-3 · §4-1 `loadBootstrap`).
 */
@Serializable(with = AppBootstrap.Serializer::class)
data class AppBootstrap(
    val status: String? = null,
    val contract: Long? = null,
    /** 그 사람의 모드 `legacy`|`group`(숨김 계정은 Phase B 부터 group). 모르면 legacy — [normalizedMode]. */
    val mode: String? = null,
    /** 문지기 `off`|`probe`|`block` — [GateMode.normalized]. */
    val gate: String? = null,
    val switchAt: String? = null,
    /** 서버 묶음 표시(◇41 — G00=0 · G01=1 …). */
    val serverBundle: Long? = null,
    val release: Release? = null,
    val features: Features? = null,
    val me: Me? = null,
    val limits: Limits? = null,
) {
    /** `release` — 막기 판정(`min_build`)과 새 판 안내 · 지금 시행 약관 판(`terms_version` — §13-7). */
    @Serializable(with = Release.Serializer::class)
    data class Release(
        val minBuild: Long? = null,
        val latestBuild: Long? = null,
        val latestVersion: String? = null,
        val downloadUrl: String? = null,
        val termsVersion: String? = null,
    ) {
        fun toJson(): JsonObject = jsonObjectOfPresent(
            "min_build" to minBuild?.let(::JsonPrimitive),
            "latest_build" to latestBuild?.let(::JsonPrimitive),
            "latest_version" to latestVersion?.let(::JsonPrimitive),
            "download_url" to downloadUrl?.let(::JsonPrimitive),
            "terms_version" to termsVersion?.let(::JsonPrimitive),
        )

        object Serializer : KSerializer<Release> {
            override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap.Release")
            override fun deserialize(decoder: Decoder): Release {
                val c = SwiftDecoding.keyed(decoder)
                return Release(
                    minBuild = c.lossyLong("min_build"),
                    latestBuild = c.lossyLong("latest_build"),
                    latestVersion = c.lossyString("latest_version"),
                    downloadUrl = c.lossyString("download_url"),
                    termsVersion = c.lossyString("terms_version"),
                )
            }
            override fun serialize(encoder: Encoder, value: Release) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /**
     * `features` — 기기별 문 일곱(§13-2 ◇41·◇42 — `client_release.features` 도 같은 칸이라 이 타입을 같이 쓴다). **없는 키 = 꺼짐**(판정은 세션
     * `GroupGates` 가 접는다). `person_work`(server_bundle ≥ 2 — 사람 키 근무 쓰기) · `avatar_folder`(≥ 6 — `<uid>/…` 아바타 경로).
     */
    @Serializable(with = Features.Serializer::class)
    data class Features(
        val groupsUi: Boolean? = null,
        val teamChat: Boolean? = null,
        val globalRank: Boolean? = null,
        val socialLogin: Boolean? = null,
        val stakeFree: Boolean? = null,
        val personWork: Boolean? = null,
        val avatarFolder: Boolean? = null,
    ) {
        fun toJson(): JsonObject = jsonObjectOfPresent(
            "groups_ui" to groupsUi?.let(::JsonPrimitive),
            "team_chat" to teamChat?.let(::JsonPrimitive),
            "global_rank" to globalRank?.let(::JsonPrimitive),
            "social_login" to socialLogin?.let(::JsonPrimitive),
            "stake_free" to stakeFree?.let(::JsonPrimitive),
            "person_work" to personWork?.let(::JsonPrimitive),
            "avatar_folder" to avatarFolder?.let(::JsonPrimitive),
        )

        object Serializer : KSerializer<Features> {
            override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap.Features")
            override fun deserialize(decoder: Decoder): Features {
                val c = SwiftDecoding.keyed(decoder)
                return Features(
                    groupsUi = c.lossyBool("groups_ui"),
                    teamChat = c.lossyBool("team_chat"),
                    globalRank = c.lossyBool("global_rank"),
                    socialLogin = c.lossyBool("social_login"),
                    stakeFree = c.lossyBool("stake_free"),
                    personWork = c.lossyBool("person_work"),
                    avatarFolder = c.lossyBool("avatar_folder"),
                )
            }
            override fun serialize(encoder: Encoder, value: Features) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /** 정지(`me.suspended`). null 칸 = 정지 아님. `until` null 의 뜻은 Q29(무기한 제안). 시각은 원문 글자. */
    @Serializable(with = Suspension.Serializer::class)
    data class Suspension(val until: String? = null, val reason: String? = null) {
        fun toJson(): JsonObject = jsonObjectOfPresent("until" to until?.let(::JsonPrimitive), "reason" to reason?.let(::JsonPrimitive))

        object Serializer : KSerializer<Suspension> {
            override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap.Suspension")
            override fun deserialize(decoder: Decoder): Suspension {
                val c = SwiftDecoding.keyed(decoder)
                return Suspension(until = c.lossyString("until"), reason = c.lossyString("reason"))
            }
            override fun serialize(encoder: Encoder, value: Suspension) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /** `me` — 내 상태. `suspended` null = 정지 아님. `terms_version` = 내가 동의한 약관 판(없으면 null — §13-7, 쓰는 곳은 가입 WP). */
    @Serializable(with = Me.Serializer::class)
    data class Me(
        val canCreateTeam: Boolean? = null,
        val ageConfirmed: Boolean? = null,
        val displayNamePending: Boolean? = null,
        val tokenConsentNeeded: Boolean? = null,
        val suspended: Suspension? = null,
        val isAdmin: Boolean? = null,
        val termsVersion: String? = null,
    ) {
        fun toJson(): JsonObject = jsonObjectOfPresent(
            "can_create_team" to canCreateTeam?.let(::JsonPrimitive),
            "age_confirmed" to ageConfirmed?.let(::JsonPrimitive),
            "display_name_pending" to displayNamePending?.let(::JsonPrimitive),
            "token_consent_needed" to tokenConsentNeeded?.let(::JsonPrimitive),
            "suspended" to suspended?.toJson(),
            "is_admin" to isAdmin?.let(::JsonPrimitive),
            "terms_version" to termsVersion?.let(::JsonPrimitive),
        )

        object Serializer : KSerializer<Me> {
            override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap.Me")
            override fun deserialize(decoder: Decoder): Me {
                val c = SwiftDecoding.keyed(decoder)
                return Me(
                    canCreateTeam = c.lossyBool("can_create_team"),
                    ageConfirmed = c.lossyBool("age_confirmed"),
                    displayNamePending = c.lossyBool("display_name_pending"),
                    tokenConsentNeeded = c.lossyBool("token_consent_needed"),
                    suspended = c.lossy("suspended", Suspension.Serializer),
                    isAdmin = c.lossyBool("is_admin"),
                    termsVersion = c.lossyString("terms_version"),
                )
            }
            override fun serialize(encoder: Encoder, value: Me) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /** `limits` — 표시만(클라는 상한을 가정하지 않는다, Q25). */
    @Serializable(with = Limits.Serializer::class)
    data class Limits(val teamsMax: Long? = null, val teamMemberCapDefault: Long? = null) {
        fun toJson(): JsonObject = jsonObjectOfPresent(
            "teams_max" to teamsMax?.let(::JsonPrimitive),
            "team_member_cap_default" to teamMemberCapDefault?.let(::JsonPrimitive),
        )

        object Serializer : KSerializer<Limits> {
            override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap.Limits")
            override fun deserialize(decoder: Decoder): Limits {
                val c = SwiftDecoding.keyed(decoder)
                return Limits(teamsMax = c.lossyLong("teams_max"), teamMemberCapDefault = c.lossyLong("team_member_cap_default"))
            }
            override fun serialize(encoder: Encoder, value: Limits) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /** 값이 있는 칸만 실은 JSON(계정별 마지막 성공값 저장 — 같은 직렬화기로 다시 읽는다). */
    fun toJson(): JsonObject = jsonObjectOfPresent(
        "status" to status?.let(::JsonPrimitive),
        "contract" to contract?.let(::JsonPrimitive),
        "mode" to mode?.let(::JsonPrimitive),
        "gate" to gate?.let(::JsonPrimitive),
        "switch_at" to switchAt?.let(::JsonPrimitive),
        "server_bundle" to serverBundle?.let(::JsonPrimitive),
        "release" to release?.toJson(),
        "features" to features?.toJson(),
        "me" to me?.toJson(),
        "limits" to limits?.toJson(),
    )

    object Serializer : KSerializer<AppBootstrap> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("AppBootstrap")
        override fun deserialize(decoder: Decoder): AppBootstrap {
            val c = SwiftDecoding.keyed(decoder)
            return AppBootstrap(
                status = c.lossyString("status"),
                contract = c.lossyLong("contract"),
                mode = c.lossyString("mode"),
                gate = c.lossyString("gate"),
                switchAt = c.lossyString("switch_at"),
                serverBundle = c.lossyLong("server_bundle"),
                release = c.lossy("release", Release.Serializer),
                features = c.lossy("features", Features.Serializer),
                me = c.lossy("me", Me.Serializer),
                limits = c.lossy("limits", Limits.Serializer),
            )
        }
        override fun serialize(encoder: Encoder, value: AppBootstrap) {
            (encoder as JsonEncoder).encodeJsonElement(value.toJson())
        }
    }

    companion object {
        /** 모드 낱말(계약 §0-2). 계약 층의 `ServerMode`(WP-02)와 같은 글자다 — 합친 뒤 그쪽 하나로 접는다. */
        const val MODE_LEGACY: String = "legacy"
        const val MODE_GROUP: String = "group"

        /** 모드 정규화: `group` 일 때만 group, 그 밖(null · 모르는 값)은 legacy(P2 — 받은 적 없거나 새 낱말이면 그룹 화면은 숨은 채). */
        fun normalizedMode(raw: String?): String = if (raw == MODE_GROUP) MODE_GROUP else MODE_LEGACY

        /**
         * 함수가 없는 서버(404 · PGRST202)의 값(checkcore-group-layer.md §2-3 "없으면 .legacyFallback") — 계약 0 · legacy · 문지기 off ·
         * 문 전부 꺼짐. 판정 쪽은 이 값과 "받은 적 없음(null)"을 같게 다룬다.
         */
        val legacyFallback: AppBootstrap = AppBootstrap(
            contract = 0,
            mode = MODE_LEGACY,
            gate = GateMode.off,
            features = Features(
                groupsUi = false, teamChat = false, globalRank = false, socialLogin = false, stakeFree = false,
                personWork = false, avatarFolder = false,
            ),
        )
    }
}

/** `app_bootstrap` 요청 — 세 키 언제나(계약 §3-1 서명 그대로). `p_build` 는 Android versionCode(머리글 build 와 같은 축), `p_version` 은 versionName. */
@Serializable
data class AppBootstrapRequest(
    @SerialName("p_platform") val pPlatform: String,
    @SerialName("p_build") val pBuild: Long,
    @SerialName("p_version") val pVersion: String,
)
