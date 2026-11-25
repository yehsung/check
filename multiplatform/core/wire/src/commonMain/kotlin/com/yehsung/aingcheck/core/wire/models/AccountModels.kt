// 계약: server-contract.md §3-1 · §3-11 · §3-12 · §13-5 · §13-6 J (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-2 · §8
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 가입 메타 · 별명 · 나이·약관 · 내 계정 · 집중 모드(폰) · 순위 스위치 · 신고 · 공지.
// checkcore §3-2 의 PushPrefs(team_chat 칸) · RegisterDeviceRequest/Response 는 이미 DeviceWorkWire.kt 에 있다 — 이 WP 는 새 파일만 만들어서
// 그 모델은 건드리지 않는다(PushPrefs 의 team_chat 칸 더하기는 다음 WP 몫). ClientRelease · AppBootstrap 은 WP-01 몫.

// ---------------------------------------------------------------- 가입(GoTrue signup 메타)

/**
 * GoTrue `/auth/v1/signup` 본문의 `data`. **center 를 싣지 않는다**(G06 부터 서버가 버림). 키 `age_14` 는 이름으로 박는다
 * (Swift 인코더의 convertToSnakeCase 는 `age14` 를 "age14" 로 두기 때문에 CodingKeys 로 박았다 — 같은 바이트).
 * 켜는 날부터 새 가입은 구글·애플로만(§13-5) — 이 본문은 켜기 전 이메일 가입용이다.
 */
@Serializable
data class SignUpMetadata(
    @SerialName("display_name") val displayName: String,
    @SerialName("age_14") val age14: Boolean = true,
    @SerialName("terms_version") val termsVersion: String,
)

@Serializable
data class SignUpWithTermsRequest(
    @SerialName("email") val email: String,
    @SerialName("password") val password: String,
    @SerialName("data") val data: SignUpMetadata,
)

// ---------------------------------------------------------------- 별명 · 나이 · 약관 · 계정

/** `check_display_name(p_name)`(anon·auth · 문지기 허용 경로). status: ok · taken · forbidden_word · impersonation · invalid. 서버 0.2초 — 디바운스 뒤 한 번. */
@Serializable(with = DisplayNameCheckResponse.Serializer::class)
data class DisplayNameCheckResponse(val status: String? = null) {
    object Serializer : SwiftDecodableSerializer<DisplayNameCheckResponse>("DisplayNameCheckResponse") {
        override fun deserialize(decoder: Decoder): DisplayNameCheckResponse =
            DisplayNameCheckResponse(status = SwiftDecoding.keyed(decoder).lossyString("status"))
    }
}

@Serializable
data class DisplayNameRequest(@SerialName("p_name") val pName: String)

/** `complete_profile(…)` — 소셜 첫 로그인의 별명·나이·약관. status: ok · taken · forbidden_word · impersonation · invalid · age_required · terms_required. */
@Serializable(with = CompleteProfileResponse.Serializer::class)
data class CompleteProfileResponse(val status: String? = null, val displayName: String? = null) {
    object Serializer : SwiftDecodableSerializer<CompleteProfileResponse>("CompleteProfileResponse") {
        override fun deserialize(decoder: Decoder): CompleteProfileResponse {
            val c = SwiftDecoding.keyed(decoder)
            return CompleteProfileResponse(status = c.lossyString("status"), displayName = c.lossyString("display_name"))
        }
    }
}

/** 세 인자 모두 기본값 없음 → 늘 싣는다. */
@Serializable
data class CompleteProfileRequest(
    @SerialName("p_display_name") val pDisplayName: String,
    @SerialName("p_age_confirmed") val pAgeConfirmed: Boolean,
    @SerialName("p_terms_version") val pTermsVersion: String,
)

/** `confirm_age(p_terms_version default null)` — null 이면 키째 빠진다(`{}`). 응답은 [RPCStatusResponse]. */
@Serializable
data class ConfirmAgeRequest(@SerialName("p_terms_version") val pTermsVersion: String? = null)

/** `my_account()` — 계정 화면 · 삭제 안내 · 그룹 만들기 입구. */
@Serializable(with = MyAccount.Serializer::class)
data class MyAccount(
    val status: String? = null,
    val userId: String? = null,
    val displayName: String? = null,
    val displayNamePending: Boolean? = null,
    /** `email` · `google` · `apple`(auth.identities.provider — 값 목록은 계약에 없음). */
    val providers: List<String>? = null,
    val createdAt: String? = null,
    val ageConfirmed: Boolean? = null,
    val canCreateTeam: Boolean? = null,
    /** null = 정지 아님. */
    val suspended: Suspension? = null,
    val isAdmin: Boolean? = null,
    /** 제안 칸(Q19) — 순위 스위치 여섯의 지금 값. §13-6 H 는 클라가 이 값으로 '켜면 보여요'를 판단한다고 적었다. */
    val rank: RankVisibility? = null,
    /** 제안 칸(Q23) — 내가 동의한 약관 판. */
    val termsVersion: String? = null,
) {
    val signedInWithApple: Boolean get() = providers?.contains("apple") == true

    object Serializer : SwiftDecodableSerializer<MyAccount>("MyAccount") {
        override fun deserialize(decoder: Decoder): MyAccount {
            val c = SwiftDecoding.keyed(decoder)
            return MyAccount(
                status = c.lossyString("status"),
                userId = c.lossyString("user_id"),
                displayName = c.lossyString("display_name"),
                displayNamePending = c.lossyBool("display_name_pending"),
                providers = c.lossyStrings("providers"),
                createdAt = c.lossyString("created_at"),
                ageConfirmed = c.lossyBool("age_confirmed"),
                canCreateTeam = c.lossyBool("can_create_team"),
                suspended = c.lossy("suspended", Suspension.serializer()),
                isAdmin = c.lossyBool("is_admin"),
                rank = c.lossy("rank", RankVisibility.serializer()),
                termsVersion = c.lossyString("terms_version"),
            )
        }
    }
}

/** `set_focus_mode(p_on)` — **폰만**(맥은 지금처럼 PATCH profiles). status: ok · denied. */
@Serializable(with = FocusModeResponse.Serializer::class)
data class FocusModeResponse(val status: String? = null, val focusMode: Boolean? = null) {
    object Serializer : SwiftDecodableSerializer<FocusModeResponse>("FocusModeResponse") {
        override fun deserialize(decoder: Decoder): FocusModeResponse {
            val c = SwiftDecoding.keyed(decoder)
            return FocusModeResponse(status = c.lossyString("status"), focusMode = c.lossyBool("focus_mode"))
        }
    }
}

@Serializable
data class OnOffRequest(@SerialName("p_on") val pOn: Boolean)

// ---------------------------------------------------------------- 순위 스위치

/** 판마다 그룹·전체 한 쌍(모양은 Q19 제안 `{token:{group,global}, minigame:{…}, duel:{…}}`). */
@Serializable(with = RankVisibility.Serializer::class)
data class RankVisibility(val token: RankSwitchPair? = null, val minigame: RankSwitchPair? = null, val duel: RankSwitchPair? = null) {
    object Serializer : SwiftDecodableSerializer<RankVisibility>("RankVisibility") {
        override fun deserialize(decoder: Decoder): RankVisibility {
            val c = SwiftDecoding.keyed(decoder)
            return RankVisibility(
                token = c.lossy("token", RankSwitchPair.serializer()),
                minigame = c.lossy("minigame", RankSwitchPair.serializer()),
                duel = c.lossy("duel", RankSwitchPair.serializer()),
            )
        }
    }
}

@Serializable(with = RankSwitchPair.Serializer::class)
data class RankSwitchPair(val group: Boolean? = null, val global: Boolean? = null) {
    object Serializer : SwiftDecodableSerializer<RankSwitchPair>("RankSwitchPair") {
        override fun deserialize(decoder: Decoder): RankSwitchPair {
            val c = SwiftDecoding.keyed(decoder)
            return RankSwitchPair(group = c.lossyBool("group"), global = c.lossyBool("global"))
        }
    }
}

/** `set_rank_visibility(p_board, p_scope, p_on)`. status: ok · invalid. 반환 '…현재 값' 모양은 Q19 — `rank` 로 받아 본다. */
@Serializable(with = SetRankVisibilityResponse.Serializer::class)
data class SetRankVisibilityResponse(val status: String? = null, val rank: RankVisibility? = null) {
    object Serializer : SwiftDecodableSerializer<SetRankVisibilityResponse>("SetRankVisibilityResponse") {
        override fun deserialize(decoder: Decoder): SetRankVisibilityResponse {
            val c = SwiftDecoding.keyed(decoder)
            return SetRankVisibilityResponse(status = c.lossyString("status"), rank = c.lossy("rank", RankVisibility.serializer()))
        }
    }
}

/** 세 인자 모두 기본값 없음. board ∈ [RankBoardKind] · scope ∈ [RankScope]. */
@Serializable
data class SetRankVisibilityRequest(
    @SerialName("p_board") val pBoard: String,
    @SerialName("p_scope") val pScope: String,
    @SerialName("p_on") val pOn: Boolean,
)

// ---------------------------------------------------------------- 신고(report_target)

/** `report_target(p_kind)` 의 kind. */
object ReportTargetKind {
    const val teamChat = "team_chat"
    const val teamName = "team_name"
    const val profile = "profile"
    const val duelMatch = "duel_match"
    const val duelRoom = "duel_room"
}

/**
 * `report_target` 본문 — **여섯 키를 늘 싣는다**(없는 값은 JSON null).
 * 계약 §3-11 은 `(p_kind, p_target_user default null, p_ref default null, p_team_id default null, p_reason, p_detail default null)` 로 적어
 * 기본값 있는 인자 뒤에 기본값 없는 `p_reason` 이 와서 그대로는 만들 수 없고(Q8), §13-6 J 는 `(p_kind, p_reason, p_target_user default null,
 * p_ref default null, p_team_id default null, p_detail default null)` 로 고정했다. PostgREST 는 본문 키 집합으로 함수를 고르는데, 여섯 키를
 * 다 실으면 어느 서명이든(기본값이 있든 없든) 맞는다 — 기본값이 모두 null 이라 null 을 싣는 것과 빼는 것이 같은 값이다.
 * `p_ref` 의 kind 별 뜻(team_chat = message_id 글자 · duel_match = match_id …)과 상한은 G05·G07 때 더해진다.
 */
@Serializable(with = ReportTargetRequest.Serializer::class)
data class ReportTargetRequest(
    val pKind: String,
    val pTargetUser: String?,
    val pRef: String?,
    val pTeamId: String?,
    val pReason: String,
    val pDetail: String?,
) {
    object Serializer : KSerializer<ReportTargetRequest> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("ReportTargetRequest")
        override fun serialize(encoder: Encoder, value: ReportTargetRequest) {
            fun text(v: String?): JsonElement = v?.let { JsonPrimitive(it) } ?: JsonNull
            (encoder as JsonEncoder).encodeJsonElement(
                JsonObject(
                    linkedMapOf(
                        "p_kind" to JsonPrimitive(value.pKind),
                        "p_target_user" to text(value.pTargetUser),
                        "p_ref" to text(value.pRef),
                        "p_team_id" to text(value.pTeamId),
                        "p_reason" to JsonPrimitive(value.pReason),
                        "p_detail" to text(value.pDetail),
                    ),
                ),
            )
        }
        override fun deserialize(decoder: Decoder): ReportTargetRequest = throw UnsupportedOperationException("요청 본문은 읽지 않는다")
    }
}

/**
 * `report_target` 응답. status 는 report_content 와 같은 어휘 + invalid(§13-6 J). `report_id` 는 §13-6 J 의 반환 칸 —
 * checkcore 모델에는 없다(더하기만 함).
 */
@Serializable(with = ReportTargetResponse.Serializer::class)
data class ReportTargetResponse(val status: String? = null, val reportId: String? = null) {
    object Serializer : SwiftDecodableSerializer<ReportTargetResponse>("ReportTargetResponse") {
        override fun deserialize(decoder: Decoder): ReportTargetResponse {
            val c = SwiftDecoding.keyed(decoder)
            return ReportTargetResponse(status = c.lossyString("status"), reportId = c.lossyString("report_id"))
        }
    }
}

// ---------------------------------------------------------------- 공지(app_notice_feed)

/** `app_notice_feed(p_platform)` — **반환 모양 미정**(Q32). 옛 공지 카드 한 장의 `items` 배열 + `team_ids` 로 본다. */
@Serializable(with = AppNoticeFeed.Serializer::class)
data class AppNoticeFeed(val status: String? = null, val items: List<AppNoticeItem>? = null) {
    object Serializer : SwiftDecodableSerializer<AppNoticeFeed>("AppNoticeFeed") {
        override fun deserialize(decoder: Decoder): AppNoticeFeed {
            val c = SwiftDecoding.keyed(decoder)
            return AppNoticeFeed(status = c.lossyString("status"), items = c.lossyRows("items", AppNoticeItem.serializer()))
        }
    }
}

/** 공지 한 장(지금 맥 `AppNotice` 칸 + 그룹 대상). `team_ids` null = 모두에게. */
@Serializable(with = AppNoticeItem.Serializer::class)
data class AppNoticeItem(
    val v: Long? = null,
    val id: String? = null,
    val title: String? = null,
    val body: String? = null,
    val linkUrl: String? = null,
    val linkLabel: String? = null,
    val teamIds: List<String>? = null,
) {
    object Serializer : SwiftDecodableSerializer<AppNoticeItem>("AppNoticeItem") {
        override fun deserialize(decoder: Decoder): AppNoticeItem {
            val c = SwiftDecoding.keyed(decoder)
            return AppNoticeItem(
                v = c.lossyLong("v"),
                id = c.lossyString("id"),
                title = c.lossyString("title"),
                body = c.lossyString("body"),
                linkUrl = c.lossyString("link_url"),
                linkLabel = c.lossyString("link_label"),
                teamIds = c.lossyStrings("team_ids"),
            )
        }
    }
}

/** `{p_platform}` — app_notice_feed(기본값 없음). 안드로이드는 `"android"`. */
@Serializable
data class PlatformRequest(@SerialName("p_platform") val pPlatform: String)
