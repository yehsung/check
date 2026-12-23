// 계약: server-contract.md §3-1 · §13-2 ◇41·◇42 · §13-7 · checkcore-group-layer.md §2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 칸 대응: checkcore-group-layer.md §8(`AppBootstrap` · `.Release` · `.Features` · `.Me` · `.Limits` · `Suspension` · `AppBootstrapRequest`).
// 이 파일의 최상위 이름은 둘뿐이다 — `AppBootstrap` · `AppBootstrapRequest`. 모드 낱말(`ServerMode`) · 문지기 낱말(`GateMode`) · 정지(`Suspension`)는
// 계약 층 `ServerTypes.kt` 한 벌을 쓴다(checkcore §9-1 자리 — WP-01·WP-02 를 합친 뒤 그쪽으로 접었다).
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
 * `app_bootstrap(p_platform, p_build, p_version)` 응답 — 모드 · 기능 문 · 내 상태를 한 번에(계약 §3-1 · §13-7). 새 판이 실행 · 로그인 직후 ·
 * 앞으로 올 때 · 5분마다 · 실시간 `app_config` 신호 · 426 직후에 부른다(§7-2). **모든 칸이 옵셔널이고 lossy** 다 — 한 칸의 모양이 틀려도 나머지를
 * 읽는다(계약 §0-4 "칸 더하기만" — 모르는 키는 버린다). 낱말(`mode`·`gate`·`status`)은 글자 그대로, 시각(`switch_at`)도 원문 글자다.
 * 함수가 없는 서버(404 · PGRST202)는 [legacyFallback] 으로 본다(checkcore-group-layer.md §1-3 · §4-1 `loadBootstrap`).
 */
@Serializable(with = AppBootstrap.Serializer::class)
data class AppBootstrap(
    val status: String? = null,
    val contract: Long? = null,
    /** 그 사람의 모드 `legacy`|`group`(숨김 계정은 Phase B 부터 group). 모르면 legacy — [ServerMode.resolve]. */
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
        /**
         * 〔판 13 · #d_CJxxRfAyalfw〕 그룹 대화방 굵게 · 제목 스위치(`chat_group_format` — 계약 MARKDOWN-SWITCH). 참일 때만 그린다. 판정은
         * [ServerGateState.chatGroupFormatOn](이번 실행에 받은 app_bootstrap 만 · 저장본 · client_release 는 보지 않는다).
         */
        val chatGroupFormat: Boolean? = null,
        /**
         * 〔판 13 · 그룹 사진 CONTRACT §2-5〕 `team_photo`(= app_config.team_photo_enabled). 참일 때만 그룹 사진 바꾸기 입구 · 사진 신고 고르기가 선다.
         * 보기에는 문이 없다(사진 경로가 오면 그린다). 없는 키 = 꺼짐. 자리 인자로 만드는 시험이 있어 **맨 끝**에 둔다.
         */
        val teamPhoto: Boolean? = null,
        /**
         * 〔판 13 · 반응 REACTIONS-HIDE-contract §0〕 `chat_reactions`(그룹 모드 ∧ 서버 스위치 `chat_reactions_on`). 참일 때만 반응 칩 누르기 · [반응 달기]가 선다.
         * 뜻은 [com.yehsung.aingcheck.core.session.app.ServerGateState.chatReactionsOn]. 자리 인자 시험 때문에 **맨 끝**에 둔다.
         */
        val chatReactions: Boolean? = null,
        /** 〔판 13 · A46〕 `team_chat_hide` — 참이면 그룹장 · 부그룹장에게 [가리기] 메뉴(그룹 모드). 맨 끝. */
        val teamChatHide: Boolean? = null,
        /**
         * 〔판 14 · CONTRACT-GGL §1〕 `team_game_blocks`(그룹 모드 ∧ 서버 `app_config.team_game_blocks_on`) — 참일 때만 그룹 설정 '막은 게임' 칸 ·
         * 게임 입구 자물쇠 · 미션 자물쇠를 그린다. 못 읽음 · 키 없음 · 참/거짓 아님 = 꺼짐. 맨 끝.
         */
        val teamGameBlocks: Boolean? = null,
        /** 〔판 16 다음 · A06〕 `chat_unsend`(그룹 모드 ∧ 서버 `app_config.chat_unsend_on`) — 참일 때만 내 글 [지우기](10분 안). 맨 끝. */
        val chatUnsend: Boolean? = null,
        /** 〔판 16 다음 · 답장〕 `chat_reply`(그룹 모드 ∧ 서버 `app_config.chat_reply_on`) — 참일 때만 [답장] 메뉴 · 입력칸 띠. 받은 답장은 문과 상관없이 그린다. 맨 끝. */
        val chatReply: Boolean? = null,
    ) {
        fun toJson(): JsonObject = jsonObjectOfPresent(
            "groups_ui" to groupsUi?.let(::JsonPrimitive),
            "team_chat" to teamChat?.let(::JsonPrimitive),
            "global_rank" to globalRank?.let(::JsonPrimitive),
            "social_login" to socialLogin?.let(::JsonPrimitive),
            "stake_free" to stakeFree?.let(::JsonPrimitive),
            "person_work" to personWork?.let(::JsonPrimitive),
            "avatar_folder" to avatarFolder?.let(::JsonPrimitive),
            "chat_group_format" to chatGroupFormat?.let(::JsonPrimitive),
            "team_photo" to teamPhoto?.let(::JsonPrimitive),
            "chat_reactions" to chatReactions?.let(::JsonPrimitive),
            "team_chat_hide" to teamChatHide?.let(::JsonPrimitive),
            "team_game_blocks" to teamGameBlocks?.let(::JsonPrimitive),
            "chat_unsend" to chatUnsend?.let(::JsonPrimitive),
            "chat_reply" to chatReply?.let(::JsonPrimitive),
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
                    chatGroupFormat = c.lossyBool("chat_group_format"),
                    teamPhoto = c.lossyBool("team_photo"),
                    chatReactions = c.lossyBool("chat_reactions"),
                    teamChatHide = c.lossyBool("team_chat_hide"),
                    teamGameBlocks = c.lossyBool("team_game_blocks"),
                    chatUnsend = c.lossyBool("chat_unsend"),
                    chatReply = c.lossyBool("chat_reply"),
                )
            }
            override fun serialize(encoder: Encoder, value: Features) {
                (encoder as JsonEncoder).encodeJsonElement(value.toJson())
            }
        }
    }

    /**
     * `me` — 내 상태. `suspended` null = 정지 아님(계약 층 [Suspension] — `my_account.suspended` 와 같은 타입). `terms_version` = 내가 동의한
     * 약관 판(없으면 null — §13-7, 쓰는 곳은 가입 WP).
     */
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
        /**
         * 함수가 없는 서버(404 · PGRST202)의 값(checkcore-group-layer.md §2-3 "없으면 .legacyFallback") — 계약 0 · legacy · 문지기 off ·
         * 문 전부 꺼짐. 판정 쪽은 이 값과 "받은 적 없음(null)"을 같게 다룬다.
         */
        val legacyFallback: AppBootstrap = AppBootstrap(
            contract = 0,
            mode = ServerMode.legacy,
            gate = GateMode.off,
            features = Features(
                groupsUi = false, teamChat = false, globalRank = false, socialLogin = false, stakeFree = false,
                personWork = false, avatarFolder = false, teamPhoto = false,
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
